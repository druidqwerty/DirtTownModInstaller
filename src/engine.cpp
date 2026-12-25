#include "engine.h"
#include "sha256.h"
#include "util.h"
#include "version.h"
#include "zip.h"

#include <algorithm>
#include <set>

namespace dtinst {

namespace fs = std::filesystem;

namespace {

void Log(const EngineContext& ctx, const std::string& msg) {
    if (ctx.onLog) ctx.onLog(msg);
}

void Progress(const EngineContext& ctx, int pct, const std::string& stage) {
    if (ctx.onProgress) ctx.onProgress(pct, stage);
}

std::string PickLang(Lang lang, const std::string& ru, const std::string& en) {
    return (lang == Lang::Ru) ? ru : en;
}

bool IsFileProtected(const ModSpec& spec, std::string_view relPath) {
    std::string key = ToLowerAscii(NormalizeRelKey(relPath));
    for (const auto& p : spec.protectedFiles) {
        if (p.find('%') != std::string::npos) continue; // External AppData path
        if (ToLowerAscii(NormalizeRelKey(p)) == key) return true;
    }
    return false;
}

void CollectRelativeFilesUnderDir(const fs::path& rootDir,
                                  const std::string& relSubDir,
                                  std::set<std::string>& outRelPaths) {
    fs::path sub = rootDir / fs::path(Utf8ToWide(relSubDir));
    std::error_code ec;
    if (!fs::is_directory(sub, ec)) return;
    for (const auto& entry : fs::recursive_directory_iterator(sub, ec)) {
        if (!entry.is_regular_file(ec)) continue;
        fs::path rel = fs::relative(entry.path(), rootDir, ec);
        if (ec) continue;
        std::string norm = NormalizeRelKey(WideToUtf8(rel.wstring()));
        if (!norm.empty()) outRelPaths.insert(norm);
    }
}

std::map<std::string, std::string> ReadDirSha256Sums(const fs::path& dir) {
    fs::path p = dir / L"SHA256SUMS.txt";
    std::string text, err;
    if (!ReadFileText(p, text, err)) return {};
    return ParseSha256Sums(text);
}

std::string LookupExpectedHash(const std::map<std::string, std::string>& sums, const std::string& relPath) {
    std::string key = NormalizeRelKey(relPath);
    if (auto it = sums.find(key); it != sums.end()) return it->second;
    std::string lkey = ToLowerAscii(key);
    if (auto it = sums.find(lkey); it != sums.end()) return it->second;
    return {};
}

bool IsKnownModFile(const ModSpec& spec,
                    const std::string& relPath,
                    const fs::path& gameFilePath,
                    const std::string& gameHash,
                    const std::string& gameNormHash,
                    const std::string& wsHash,
                    const std::string& wsNormHash,
                    const std::string& ghHash,
                    const InstalledModRecord* stateRec,
                    bool isTextConfig) {
    if (!wsHash.empty() && gameHash == wsHash) return true;
    if (isTextConfig && !wsNormHash.empty() && gameNormHash == wsNormHash) return true;
    if (!ghHash.empty() && gameHash == ghHash) return true;

    if (stateRec) {
        if (auto it = stateRec->files.find(NormalizeRelKey(relPath)); it != stateRec->files.end()) {
            if (!it->second.sha256.empty() && gameHash == it->second.sha256) return true;
            if (isTextConfig && !it->second.normSha256.empty() && gameNormHash == it->second.normSha256) return true;
        }
    }

    // Check binary markers for native DLLs/EXEs so pre-installer manual installs are recognized safely!
    auto mit = spec.binaryMarkers.find(NormalizeRelKey(relPath));
    if (mit != spec.binaryMarkers.end() && !mit->second.empty()) {
        if (FileContainsAnyMarker(gameFilePath, mit->second)) {
            return true;
        }
    }

    // For text configs (.toml), never classify as foreign proxy conflict (treat as user-modified config instead)
    if (isTextConfig) return true;

    // For asset files inside mod-owned subdirectories (e.g. character_skins/...), treat as mod files
    std::string key = NormalizeRelKey(relPath);
    for (const auto& d : spec.directories) {
        std::string prefix = NormalizeRelKey(d) + "/";
        if (ToLowerAscii(key).rfind(ToLowerAscii(prefix), 0) == 0) {
            return true;
        }
    }

    return false;
}

fs::path CreateUniqueBackupDir(const fs::path& stateDir, const std::string& action, const std::string& modId) {
    fs::path base = stateDir / L"backups";
    std::error_code ec;
    fs::create_directories(base, ec);
    std::string stamp = FormatBackupTimestampNow();
    std::string stem = stamp + "_" + action + "_" + modId;
    fs::path dir = base / Utf8ToWide(stem);
    int suffix = 1;
    while (fs::exists(dir, ec)) {
        dir = base / Utf8ToWide(stem + "_" + std::to_string(suffix++));
    }
    fs::create_directories(dir, ec);
    return dir;
}

bool BackupSingleFile(const fs::path& srcFile,
                      const std::string& targetRoot,
                      const std::string& relPath,
                      const fs::path& backupDir,
                      BackupManifest& manifest,
                      std::string& err) {
    std::string hash;
    if (!Sha256File(srcFile, hash, err)) return false;

    std::string backupRel = "files/" + targetRoot + "/" + NormalizeRelKey(relPath);
    fs::path dstFile = backupDir / fs::path(Utf8ToWide(backupRel));
    if (!AtomicCopyFile(srcFile, dstFile, err)) return false;

    std::error_code ec;
    BackupFileRecord rec;
    rec.targetRoot = targetRoot;
    rec.relPath = NormalizeRelKey(relPath);
    rec.backupRelPath = backupRel;
    rec.sha256 = hash;
    rec.size = fs::file_size(srcFile, ec);
    manifest.savedFiles.push_back(std::move(rec));
    return true;
}

bool BackupProfileSaves(const fs::path& profileDir,
                        const fs::path& backupDir,
                        BackupManifest& manifest,
                        std::string& err) {
    std::error_code ec;
    if (profileDir.empty() || !fs::is_directory(profileDir, ec)) return true;

    bool anyBackedUp = false;
    for (const wchar_t* subName : {L"saves", L"player"}) {
        fs::path subDir = profileDir / subName;
        if (!fs::is_directory(subDir, ec)) continue;
        for (const auto& entry : fs::recursive_directory_iterator(subDir, ec)) {
            if (!entry.is_regular_file(ec)) continue;
            fs::path rel = fs::relative(entry.path(), profileDir, ec);
            if (ec) continue;
            std::string relStr = NormalizeRelKey(WideToUtf8(rel.wstring()));
            if (!BackupSingleFile(entry.path(), "profile", relStr, backupDir, manifest, err)) {
                return false;
            }
            anyBackedUp = true;
        }
    }
    manifest.includesSaves = anyBackedUp;
    return true;
}

bool IsProfileSavePath(const std::string& relPath) {
    std::string l = ToLowerAscii(NormalizeRelKey(relPath));
    return (l.rfind("saves/", 0) == 0 || l.rfind("player/", 0) == 0);
}

// Resolves source root inside an extracted ZIP (handles flat root OR single top-level wrapper folder)
fs::path LocateExtractedSourceRoot(const fs::path& extractDir, const ModSpec& spec) {
    std::error_code ec;
    auto hasExpected = [&](const fs::path& candidate) -> bool {
        if (spec.installType == InstallType::NativeWorkshopMod) {
            if (fs::is_regular_file(candidate / L"mod.toml", ec)) return true;
            if (!spec.nativeModFolder.empty() &&
                fs::is_regular_file(candidate / Utf8ToWide(spec.nativeModFolder) / L"mod.toml", ec)) {
                return true;
            }
            return false;
        }
        for (const auto& f : spec.files) {
            if (fs::is_regular_file(candidate / fs::path(Utf8ToWide(f)), ec)) return true;
        }
        for (const auto& d : spec.directories) {
            if (fs::is_directory(candidate / fs::path(Utf8ToWide(d)), ec)) return true;
        }
        return false;
    };

    if (hasExpected(extractDir)) {
        if (spec.installType == InstallType::NativeWorkshopMod && !spec.nativeModFolder.empty() &&
            fs::is_regular_file(extractDir / Utf8ToWide(spec.nativeModFolder) / L"mod.toml", ec)) {
            return extractDir / Utf8ToWide(spec.nativeModFolder);
        }
        return extractDir;
    }

    // Check one level of child directories
    for (const auto& entry : fs::directory_iterator(extractDir, ec)) {
        if (!entry.is_directory(ec)) continue;
        if (hasExpected(entry.path())) {
            if (spec.installType == InstallType::NativeWorkshopMod && !spec.nativeModFolder.empty() &&
                fs::is_regular_file(entry.path() / Utf8ToWide(spec.nativeModFolder) / L"mod.toml", ec)) {
                return entry.path() / Utf8ToWide(spec.nativeModFolder);
            }
            return entry.path();
        }
    }
    return extractDir;
}

void PruneEmptyDirsReverse(const fs::path& rootDir, const std::vector<std::string>& relDirs) {
    std::vector<std::string> sorted = relDirs;
    std::sort(sorted.begin(), sorted.end(), [](const std::string& a, const std::string& b) {
        return a.size() > b.size();
    });
    std::error_code ec;
    for (const auto& rd : sorted) {
        fs::path p = rootDir / fs::path(Utf8ToWide(rd));
        if (fs::is_directory(p, ec) && fs::is_empty(p, ec)) {
            fs::remove(p, ec);
        }
    }
}

} // namespace

bool AreGameProcessesRunning(std::string& runningNames) {
    runningNames.clear();
    bool game = IsProcessRunning(L"dirttown.exe");
    bool radio = IsProcessRunning(L"DirtRadio.exe");
    if (game) runningNames += "dirttown.exe";
    if (radio) {
        if (!runningNames.empty()) runningNames += ", ";
        runningNames += "DirtRadio.exe";
    }
    return game || radio;
}

std::string FormatModStatus(ModStatusKind st, Lang lang) {
    const auto& s = GetStrings(lang);
    switch (st) {
        case ModStatusKind::InstalledUpToDate: return s.stInstalledOk;
        case ModStatusKind::InstalledStaleWorkshopCache: return s.stInstalledStaleWs;
        case ModStatusKind::UpdateAvailable: return s.stUpdateAvailable;
        case ModStatusKind::ReadyToInstall: return s.stReadyToInstall;
        case ModStatusKind::ManagedBySteam: return s.stManagedBySteam;
        case ModStatusKind::InstalledLocal: return s.stInstalledLocal;
        case ModStatusKind::NotSubscribed: return s.stNotSubscribed;
        case ModStatusKind::ConflictForeign: return s.stConflictForeign;
        case ModStatusKind::DiscoveredNewMod: return s.stDiscoveredAuthor;
        case ModStatusKind::SelfUpToDate: return s.stSelfUpToDate;
        case ModStatusKind::SelfUpdateAvailable: return s.stSelfUpdateAvail;
    }
    return s.stNotSubscribed;
}

std::string FormatInstallType(InstallType t, Lang lang) {
    const auto& s = GetStrings(lang);
    switch (t) {
        case InstallType::GameRootFiles: return s.typeGameRoot;
        case InstallType::GameRootAndDir: return s.typeGameRootDir;
        case InstallType::NativeWorkshopMod: return s.typeNativeWorkshop;
        case InstallType::SelfTool: return s.typeSelfTool;
        case InstallType::DiscoveredRemote: return s.typeDiscovered;
    }
    return s.typeGameRoot;
}

bool RefreshAll(EngineContext& ctx, std::vector<ModEvaluation>& outEvals, std::string& err) {
    outEvals.clear();
    Progress(ctx, 5, PickLang(ctx.lang, "Загрузка каталога модов...", "Loading mod catalog..."));

    ValidatePaths(ctx.paths);

    if (!LoadEmbeddedCatalog(ctx.catalog, err)) {
        return false;
    }

    // Load installed state
    std::string stateErr;
    fs::path stateFile = ctx.paths.stateDir / L"installed_state.json";
    if (!LoadInstalledState(stateFile, ctx.state, stateErr)) {
        Log(ctx, PickLang(ctx.lang, "Предупреждение: не удалось прочитать installed_state.json: ",
                          "Warning: failed to read installed_state.json: ") + stateErr);
        ctx.state = InstalledState{};
    }

    // Parse local Steam appworkshop_5275590.acf
    ctx.acf = AppWorkshopAcf{};
    if (ctx.paths.workshopAcfFound) {
        std::string acfText, acfErr;
        if (ReadFileText(ctx.paths.workshopAcf, acfText, acfErr)) {
            if (!ParseAppWorkshopAcf(acfText, ctx.acf, acfErr)) {
                Log(ctx, PickLang(ctx.lang, "Предупреждение: ошибка парсинга appworkshop_5275590.acf: ",
                                  "Warning: appworkshop_5275590.acf parse error: ") + acfErr);
            }
        }
    }

    if (!ctx.offline) {
        // 1. Optional fresh remote catalog.json
        Progress(ctx, 15, PickLang(ctx.lang, "Проверка актуального catalog.json...", "Checking remote catalog.json..."));
        if (!ctx.catalog.catalogUrl.empty()) {
            HttpResponse catResp = HttpGet(ctx.catalog.catalogUrl, 5000);
            if (catResp.error.empty() && catResp.statusCode == 200) {
                std::string mergeErr;
                if (MergeRemoteCatalog(ctx.catalog, catResp.body, mergeErr)) {
                    Log(ctx, PickLang(ctx.lang, "Обновлён каталог модов из GitHub catalog.json.",
                                      "Updated mod catalog from GitHub catalog.json."));
                }
            }
        }

        // 2. Live author Workshop discovery + strict verification
        Progress(ctx, 35, PickLang(ctx.lang, "Проверка модов автора в Steam Workshop...",
                                   "Verifying author mods on Steam Workshop..."));
        std::vector<std::string> candidateIds;
        for (const auto& m : ctx.catalog.mods) {
            if (m.HasWorkshopId()) candidateIds.push_back(m.workshopId);
        }

        std::vector<std::string> scrapedIds;
        std::string scrapeErr;
        if (FetchAuthorWorkshopIds(kAuthorSteamId64, kDirtTownAppId, scrapedIds, scrapeErr)) {
            for (const auto& id : scrapedIds) {
                candidateIds.push_back(id);
            }
        } else {
            Log(ctx, PickLang(ctx.lang, "Оффлайн/таймаут Steam профиля (используется локальный каталог): ",
                              "Steam profile fetch skipped (using embedded catalog): ") + scrapeErr);
        }

        std::map<std::string, SteamPublishedFile> verified;
        std::string steamErr;
        if (FetchVerifiedSteamDetails(candidateIds, kAuthorSteamId64, kDirtTownAppId, verified, steamErr)) {
            ctx.steamDetails = std::move(verified);
            // Auto-discover any new author mod not yet in catalog.json
            for (const auto& [wid, pf] : ctx.steamDetails) {
                if (!ctx.catalog.FindByWorkshopId(wid)) {
                    ModSpec disc;
                    disc.id = "workshop_" + wid;
                    disc.nameEn = pf.title.empty() ? ("Workshop Mod " + wid) : pf.title;
                    disc.nameRu = disc.nameEn;
                    disc.descriptionEn = "Newly discovered Dirt Town mod by druidqwerty on Steam Workshop.";
                    disc.descriptionRu = "Новый мод автора druidqwerty, обнаруженный в Steam Workshop для Dirt Town.";
                    disc.workshopId = wid;
                    disc.installType = InstallType::DiscoveredRemote;
                    disc.notesEn = "Open in Steam to inspect and subscribe, or refresh catalog.json when supported.";
                    disc.notesRu = "Откройте страницу в Steam для просмотра и подписки.";
                    ctx.catalog.mods.push_back(std::move(disc));
                    Log(ctx, PickLang(ctx.lang, "Обнаружен новый мод автора в Steam Workshop: ",
                                      "Discovered new author mod on Steam Workshop: ") + wid);
                }
            }
        } else {
            Log(ctx, PickLang(ctx.lang, "Оффлайн/таймаут Steam API (работаем оффлайн): ",
                              "Steam API unavailable (continuing offline): ") + steamErr);
        }

        // 3. Optional GitHub releases check
        Progress(ctx, 65, PickLang(ctx.lang, "Проверка релизов GitHub...", "Checking GitHub Releases..."));
        for (const auto& m : ctx.catalog.mods) {
            if (m.githubRepo.empty()) continue;
            GitHubReleaseInfo rel;
            std::string ghErr;
            if (FetchGitHubLatestRelease(m.githubRepo, m.allowPrerelease, true, rel, ghErr)) {
                if (rel.found) {
                    ctx.githubReleases[m.id] = std::move(rel);
                }
            } else {
                Log(ctx, PickLang(ctx.lang, "GitHub недоступен для ", "GitHub unavailable for ") +
                             m.githubRepo + ": " + ghErr);
            }
        }
    } else {
        Log(ctx, PickLang(ctx.lang, "Автономный режим (--offline): сетевые запросы пропущены.",
                          "Offline mode (--offline): skipped network checks."));
    }

    Progress(ctx, 90, PickLang(ctx.lang, "Проверка файлов и SHA-256...", "Verifying files and SHA-256..."));
    EvaluateAllMods(ctx, outEvals);
    Progress(ctx, 100, PickLang(ctx.lang, "Готово.", "Ready."));
    return true;
}

ModEvaluation EvaluateSingleMod(const EngineContext& ctx, const ModSpec& spec) {
    ModEvaluation ev;
    ev.spec = spec;

    std::error_code ec;
    const InstalledModRecord* stateRec = nullptr;
    if (auto sit = ctx.state.mods.find(spec.id); sit != ctx.state.mods.end()) {
        stateRec = &sit->second;
    }

    // Workshop metadata from ACF
    fs::path wsModDir;
    if (spec.HasWorkshopId()) {
        if (auto it = ctx.acf.installed.find(spec.workshopId); it != ctx.acf.installed.end()) {
            ev.workshopInAcf = true;
            ev.workshopAcfTimeUpdated = it->second.timeUpdated;
            ev.workshopManifest = it->second.manifest;
        }
        if (auto dit = ctx.acf.details.find(spec.workshopId); dit != ctx.acf.details.end()) {
            ev.workshopInAcf = true;
            if (ev.workshopAcfTimeUpdated == 0) ev.workshopAcfTimeUpdated = dit->second.timeUpdated;
            if (dit->second.latestTimeUpdated > ev.workshopAcfTimeUpdated && ev.workshopAcfTimeUpdated > 0) {
                ev.workshopStale = true;
            }
        }
        if (!ctx.paths.workshopDir.empty()) {
            wsModDir = ctx.paths.workshopDir / Utf8ToWide(spec.workshopId);
            if (fs::is_directory(wsModDir, ec)) {
                ev.workshopDownloaded = true;
            }
        }
        if (auto stIt = ctx.steamDetails.find(spec.workshopId); stIt != ctx.steamDetails.end()) {
            ev.steamApiVerified = true;
            ev.steamInfo = stIt->second;
            if (ev.workshopAcfTimeUpdated > 0 && ev.steamInfo.timeUpdated > ev.workshopAcfTimeUpdated) {
                ev.workshopStale = true;
            }
        }
    }

    if (auto ghIt = ctx.githubReleases.find(spec.id); ghIt != ctx.githubReleases.end()) {
        ev.githubInfo = ghIt->second;
    }

    // Soft runtime dependency warnings (e.g. .NET 8 Desktop + WebView2 for DirtTownRadio)
    if (spec.checkDotnet8Desktop) {
        std::string ver;
        if (!CheckDotNet8DesktopRuntime(ver)) {
            ev.warnings.push_back(PickLang(
                ctx.lang,
                "Предупреждение: не найден .NET 8 Desktop Runtime x64 (нужен для DirtRadio.exe).",
                "Warning: .NET 8 Desktop Runtime x64 not found in registry (required for DirtRadio.exe)."));
        }
    }
    if (spec.checkWebView2) {
        std::string ver;
        if (!CheckWebView2Runtime(ver)) {
            ev.warnings.push_back(PickLang(
                ctx.lang,
                "Предупреждение: не найден Microsoft Edge WebView2 Runtime (нужен для DirtRadio.exe).",
                "Warning: Microsoft Edge WebView2 Runtime not found in registry (required for DirtRadio.exe)."));
        }
    }

    // Workshop display label
    if (!spec.HasWorkshopId()) {
        ev.workshopLabel = PickLang(ctx.lang, "Скоро в Workshop", "Pending Workshop ID");
    } else if (ev.workshopDownloaded) {
        ev.workshopLabel = "ID " + spec.workshopId + (ev.workshopStale
            ? PickLang(ctx.lang, " (кэш устарел)", " (stale cache)")
            : PickLang(ctx.lang, " (скачан)", " (downloaded)"));
    } else if (ev.workshopInAcf) {
        ev.workshopLabel = "ID " + spec.workshopId + PickLang(ctx.lang, " (подписка)", " (subscribed)");
    } else {
        ev.workshopLabel = "ID " + spec.workshopId + PickLang(ctx.lang, " (нет)", " (not sub)");
    }

    // Available label
    if (ev.githubInfo.found && !ev.githubInfo.tagName.empty()) {
        ev.availableVersionLabel = "GH " + ev.githubInfo.tagName;
    } else if (ev.steamApiVerified && ev.steamInfo.timeUpdated > 0) {
        ev.availableVersionLabel = "WS " + FormatUnixTime(ev.steamInfo.timeUpdated);
    } else if (ev.workshopAcfTimeUpdated > 0) {
        ev.availableVersionLabel = "WS " + FormatUnixTime(ev.workshopAcfTimeUpdated);
    } else {
        ev.availableVersionLabel = "-";
    }

    // --- Type 1: SelfTool ---
    if (spec.installType == InstallType::SelfTool) {
        ev.inGameVersionLabel = std::string("v") + kAppVersion;
        bool updateFound = false;
        if (ev.githubInfo.found && !ev.githubInfo.tagName.empty()) {
            if (CompareSemver(ev.githubInfo.tagName, kAppVersion) > 0) {
                updateFound = true;
            }
        } else if (ev.workshopStale) {
            updateFound = true;
        }
        ev.status = updateFound ? ModStatusKind::SelfUpdateAvailable : ModStatusKind::SelfUpToDate;
        return ev;
    }

    // --- Type 2: DiscoveredRemote ---
    if (spec.installType == InstallType::DiscoveredRemote) {
        ev.inGameVersionLabel = "-";
        ev.status = ModStatusKind::DiscoveredNewMod;
        return ev;
    }

    // --- Type 3: NativeWorkshopMod (e.g. g350d_pack) ---
    if (spec.installType == InstallType::NativeWorkshopMod) {
        fs::path localModDir = ctx.paths.profileDir.empty()
                                   ? fs::path{}
                                   : (ctx.paths.profileDir / L"mods" / Utf8ToWide(spec.nativeModFolder));
        bool hasLocalCopy = !localModDir.empty() &&
                            (fs::is_regular_file(localModDir / L"mod.toml", ec) ||
                             (fs::is_directory(localModDir, ec) && !fs::is_empty(localModDir, ec)));
        bool hasWsNative = ev.workshopInAcf ||
                           (!wsModDir.empty() && fs::is_regular_file(wsModDir / L"mod.toml", ec));

        if (hasWsNative) {
            ev.installedInGame = true;
            ev.status = ModStatusKind::ManagedBySteam;
            ev.inGameVersionLabel = PickLang(ctx.lang, "Steam Workshop", "Steam Workshop");
            if (hasLocalCopy) {
                ev.localDuplicateWarning = true;
                ev.warnings.push_back(PickLang(
                    ctx.lang,
                    "ВНИМАНИЕ: Обнаружена локальная копия в mods\\" + spec.nativeModFolder +
                        "! Не включайте одновременно Workshop и локальную копию в меню «Моды». "
                        "Инсталлятор НЕ удаляет локальную копию автоматически.",
                    "WARNING: Local copy detected in mods\\" + spec.nativeModFolder +
                        "! Do not enable both Workshop and local copy at the same time in Mods menu. "
                        "The installer NEVER removes your local copy automatically."));
            }
        } else if (hasLocalCopy) {
            ev.installedInGame = true;
            ev.inGameVersionLabel = (stateRec && !stateRec->versionTag.empty())
                                        ? ("Local " + stateRec->versionTag)
                                        : PickLang(ctx.lang, "Локально (mods)", "Local (mods)");
            if (ctx.source == InstallSource::GitHubReleases && ev.githubInfo.found &&
                stateRec && !stateRec->versionTag.empty() &&
                CompareSemver(ev.githubInfo.tagName, stateRec->versionTag) > 0) {
                ev.status = ModStatusKind::UpdateAvailable;
            } else {
                ev.status = ModStatusKind::InstalledLocal;
            }
        } else {
            ev.inGameVersionLabel = "-";
            ev.status = ModStatusKind::NotSubscribed;
        }
        return ev;
    }

    // --- Type 4 & 5: GameRootFiles & GameRootAndDir ---
    std::set<std::string> allRelFiles;
    for (const auto& f : spec.files) {
        allRelFiles.insert(NormalizeRelKey(f));
    }
    for (const auto& d : spec.directories) {
        if (ev.workshopDownloaded) CollectRelativeFilesUnderDir(wsModDir, d, allRelFiles);
        if (ctx.paths.gameDirValid) CollectRelativeFilesUnderDir(ctx.paths.gameDir, d, allRelFiles);
    }

    std::map<std::string, std::string> wsSums = ev.workshopDownloaded ? ReadDirSha256Sums(wsModDir)
                                                                      : std::map<std::string, std::string>{};

    bool anyRequiredMissing = false;
    bool allWsRequiredPresent = ev.workshopDownloaded;
    bool allMatchWorkshop = ev.workshopDownloaded;
    bool allMatchGitHubBinarySums = !ev.githubInfo.sha256Sums.empty();
    bool anyGitHubBinaryHashChecked = false;
    bool allMatchGitHubConfigSums = !ev.githubInfo.sha256Sums.empty();
    bool anyGitHubConfigHashChecked = false;
    bool allMatchState = (stateRec != nullptr && !stateRec->files.empty());
    std::int64_t newestGameMtime = 0;

    for (const auto& rel : allRelFiles) {
        FileEntryStatus fst;
        fst.relPath = rel;
        fst.isTextConfig = spec.IsTextConfig(rel);

        fs::path gameFile = ctx.paths.gameDir / fs::path(Utf8ToWide(rel));
        fs::path wsFile = wsModDir / fs::path(Utf8ToWide(rel));
        bool gameExists = ctx.paths.gameDirValid && fs::is_regular_file(gameFile, ec);
        bool wsExists = ev.workshopDownloaded && fs::is_regular_file(wsFile, ec);

        if (!wsExists) {
            allWsRequiredPresent = false;
            allMatchWorkshop = false;
        }

        std::string gameHash, gameNormHash, wsHash, wsNormHash, herr;
        if (gameExists) {
            Sha256File(gameFile, gameHash, herr);
            if (fst.isTextConfig) Sha256FileNormalizedLf(gameFile, gameNormHash, herr);
            fst.gameSha256 = gameHash;
            newestGameMtime = std::max(newestGameMtime, GetFileMtimeUnix(gameFile));
        }
        if (wsExists) {
            Sha256File(wsFile, wsHash, herr);
            if (fst.isTextConfig) Sha256FileNormalizedLf(wsFile, wsNormHash, herr);
            fst.sourceSha256 = wsHash;
            std::string wsExpected = LookupExpectedHash(wsSums, rel);
            if (!wsExpected.empty() && wsExpected != wsHash) {
                fst.detail = PickLang(ctx.lang, "Предупреждение: файл в Workshop отличается от SHA256SUMS.txt",
                                      "Warning: Workshop file differs from SHA256SUMS.txt");
            }
        }

        std::string ghHash = LookupExpectedHash(ev.githubInfo.sha256Sums, rel);
        if (!ghHash.empty()) {
            if (fst.isTextConfig) {
                anyGitHubConfigHashChecked = true;
                if (!gameExists || gameHash != ghHash) {
                    allMatchGitHubConfigSums = false;
                }
            } else {
                anyGitHubBinaryHashChecked = true;
                if (!gameExists || gameHash != ghHash) {
                    allMatchGitHubBinarySums = false;
                }
            }
            if (fst.sourceSha256.empty()) fst.sourceSha256 = ghHash;
        }

        if (stateRec) {
            auto sit = stateRec->files.find(rel);
            if (sit == stateRec->files.end() || !gameExists) {
                allMatchState = false;
            } else {
                bool match = (gameHash == sit->second.sha256) ||
                             (fst.isTextConfig && !sit->second.normSha256.empty() &&
                              gameNormHash == sit->second.normSha256);
                if (!match) allMatchState = false;
            }
        }

        if (!gameExists) {
            fst.kind = FileCheckKind::Missing;
            anyRequiredMissing = true;
            allMatchWorkshop = false;
        } else {
            bool known = IsKnownModFile(spec, rel, gameFile, gameHash, gameNormHash, wsHash, wsNormHash,
                                        ghHash, stateRec, fst.isTextConfig);
            if (!known) {
                fst.kind = FileCheckKind::ForeignConflict;
                fst.detail = PickLang(ctx.lang, "Не совпадает с хэшем/сигнатурой мода (чужой файл!)",
                                      "Does not match mod hash/signature (foreign file!)");
                ev.hasForeignConflict = true;
                allMatchWorkshop = false;
            } else {
                bool matchesWs = wsExists &&
                                 (gameHash == wsHash || (fst.isTextConfig && !wsNormHash.empty() && gameNormHash == wsNormHash));
                bool matchesGh = !ghHash.empty() && gameHash == ghHash;

                if (matchesWs) {
                    fst.kind = FileCheckKind::Ok;
                    if (fst.isTextConfig && gameHash != wsHash && gameNormHash == wsNormHash) {
                        fst.detail = PickLang(ctx.lang, "Совпадает (LF/CRLF нормализовано)",
                                              "Matches (LF/CRLF normalized)");
                    }
                } else if (matchesGh) {
                    fst.kind = FileCheckKind::Ok;
                    fst.detail = PickLang(ctx.lang, "Совпадает с последним релизом GitHub",
                                          "Matches latest GitHub release");
                    allMatchWorkshop = false;
                } else if (wsExists) {
                    allMatchWorkshop = false;
                    if (fst.isTextConfig) {
                        fst.kind = FileCheckKind::UserModifiedConfig;
                        fst.detail = PickLang(ctx.lang, "Конфиг изменён (перед заменой сохранится в бэкап)",
                                              "Config modified (will be backed up before update)");
                        ev.userConfigModified = true;
                    } else {
                        fst.kind = FileCheckKind::Differs;
                    }
                } else {
                    fst.kind = FileCheckKind::Ok;
                }
            }
        }

        ev.fileStatuses.push_back(std::move(fst));
    }

    // For GameRootAndDir, check that at least one asset exists in required subdirectories
    for (const auto& d : spec.directories) {
        std::set<std::string> gameDirFiles, wsDirFiles;
        if (ctx.paths.gameDirValid) CollectRelativeFilesUnderDir(ctx.paths.gameDir, d, gameDirFiles);
        if (ev.workshopDownloaded) CollectRelativeFilesUnderDir(wsModDir, d, wsDirFiles);
        if (gameDirFiles.empty()) anyRequiredMissing = true;
        if (wsDirFiles.empty()) allWsRequiredPresent = false;
    }

    if (ev.userConfigModified) {
        ev.warnings.push_back(PickLang(
            ctx.lang,
            "Локальный конфиг (.toml) был отредактирован пользователем. При обновлении он сохранится в бэкап; личные настройки лучше хранить в *.local.toml.",
            "Local .toml config was modified by user. Updates will back it up first; keep personal overrides in *.local.toml."));
    }

    if (ev.hasForeignConflict) {
        ev.status = ModStatusKind::ConflictForeign;
        ev.inGameVersionLabel = PickLang(ctx.lang, "Конфликт", "Conflict");
        return ev;
    }

    if (anyRequiredMissing) {
        ev.installedInGame = false;
        ev.inGameVersionLabel = "-";
        bool ghReady = (ctx.source == InstallSource::GitHubReleases && ev.githubInfo.found &&
                        !ev.githubInfo.zipDownloadUrl.empty());
        if (allWsRequiredPresent || ghReady) {
            ev.status = ModStatusKind::ReadyToInstall;
        } else {
            ev.status = ModStatusKind::NotSubscribed;
        }
        return ev;
    }

    // Require all binary (!isTextConfig) files listed in SHA256SUMS.txt to match so LF/CRLF or
    // user-edited .toml configs never invalidate GitHub release matching when binaries match.
    const bool anyGitHubHashChecked = anyGitHubBinaryHashChecked || anyGitHubConfigHashChecked;
    const bool allMatchGitHubSums = anyGitHubBinaryHashChecked
                                        ? allMatchGitHubBinarySums
                                        : (anyGitHubConfigHashChecked && allMatchGitHubConfigSums);

    // All required files are installed in the game folder
    ev.installedInGame = true;
    ev.workshopCacheMatchesGame = (allWsRequiredPresent && allMatchWorkshop);
    if (stateRec && !stateRec->versionTag.empty()) {
        ev.inGameVersionLabel = stateRec->versionTag;
    } else if (anyGitHubHashChecked && allMatchGitHubSums && !ev.githubInfo.tagName.empty()) {
        ev.inGameVersionLabel = ev.githubInfo.tagName;
    } else if (ev.workshopAcfTimeUpdated > 0 && allMatchWorkshop) {
        ev.inGameVersionLabel = FormatUnixTime(ev.workshopAcfTimeUpdated);
    } else {
        ev.inGameVersionLabel = PickLang(ctx.lang, "Установлен", "Installed");
    }

    // Detect stale Steam Workshop cache to PREVENT downgrading newer installed game files!
    bool gameNewerThanWorkshop = false;
    if (ev.workshopDownloaded && !allMatchWorkshop) {
        if (anyGitHubHashChecked && allMatchGitHubSums) {
            gameNewerThanWorkshop = true;
        } else if (stateRec && ev.workshopAcfTimeUpdated > 0 &&
                   stateRec->sourceTimeUpdated > ev.workshopAcfTimeUpdated && allMatchState) {
            gameNewerThanWorkshop = true;
        } else if (ev.workshopStale && ev.workshopAcfTimeUpdated > 0 &&
                   newestGameMtime > ev.workshopAcfTimeUpdated) {
            gameNewerThanWorkshop = true;
        } else if (stateRec && stateRec->source == "github" && allMatchState && ev.workshopStale) {
            gameNewerThanWorkshop = true;
        }
    }

    if (ctx.source == InstallSource::WorkshopLocal) {
        if (gameNewerThanWorkshop) {
            ev.status = ModStatusKind::InstalledStaleWorkshopCache;
            ev.warnings.push_back(PickLang(
                ctx.lang,
                "В игре уже стоит более новая версия, чем локальный кэш Steam Workshop. Даунгрейд заблокирован — обновите кэш в Steam или выберите источник GitHub.",
                "Game already has a newer version than your local Steam Workshop cache. Downgrade prevented — update Steam cache or switch source to GitHub."));
        } else if (allWsRequiredPresent && allMatchWorkshop) {
            if (ev.workshopStale) {
                ev.status = ModStatusKind::UpdateAvailable;
                ev.warnings.push_back(PickLang(
                    ctx.lang,
                    "Доступно обновление в Steam Workshop, но локальный кэш Steam ещё не обновился. Обновите кэш в Steam или переключите источник на GitHub Releases.",
                    "An update is available on Steam Workshop, but your local Steam cache is still outdated. Refresh the cache in Steam or switch source to GitHub Releases."));
            } else {
                ev.status = ModStatusKind::InstalledUpToDate;
            }
        } else if (allWsRequiredPresent) {
            // Only text config differed by user modification? Still offer update if binary differs, else up-to-date
            bool anyNonConfigDiff = false;
            for (const auto& f : ev.fileStatuses) {
                if (f.kind == FileCheckKind::Differs) {
                    anyNonConfigDiff = true;
                    break;
                }
            }
            ev.status = anyNonConfigDiff ? ModStatusKind::UpdateAvailable : ModStatusKind::InstalledUpToDate;
        } else {
            ev.status = ModStatusKind::InstalledUpToDate;
        }
    } else {
        // GitHubReleases source
        if (ev.githubInfo.found) {
            if (anyGitHubHashChecked && allMatchGitHubSums) {
                ev.status = ModStatusKind::InstalledUpToDate;
            } else if (stateRec && !stateRec->versionTag.empty() &&
                       CompareSemver(ev.githubInfo.tagName, stateRec->versionTag) <= 0 && allMatchState) {
                ev.status = ModStatusKind::InstalledUpToDate;
            } else {
                ev.status = ModStatusKind::UpdateAvailable;
            }
        } else if (allWsRequiredPresent && !allMatchWorkshop && !gameNewerThanWorkshop) {
            ev.status = ModStatusKind::UpdateAvailable;
        } else {
            ev.status = ModStatusKind::InstalledUpToDate;
        }
    }

    return ev;
}

void EvaluateAllMods(const EngineContext& ctx, std::vector<ModEvaluation>& outEvals) {
    outEvals.clear();
    outEvals.reserve(ctx.catalog.mods.size());
    for (const auto& spec : ctx.catalog.mods) {
        outEvals.push_back(EvaluateSingleMod(ctx, spec));
    }
}

OperationResult InstallOrUpdateMod(EngineContext& ctx, const std::string& modId) {
    OperationResult res;
    const ModSpec* specPtr = ctx.catalog.FindById(modId);
    if (!specPtr) {
        res.message = PickLang(ctx.lang, "Неизвестный ID мода: ", "Unknown mod ID: ") + modId;
        return res;
    }
    const ModSpec& spec = *specPtr;

    if (spec.installType == InstallType::SelfTool || spec.installType == InstallType::DiscoveredRemote) {
        res.success = true;
        res.skipped = true;
        res.message = PickLang(ctx.lang, "Этот элемент информационный — откройте страницу на Steam/GitHub.",
                               "This item is informational — open its Steam/GitHub page.");
        return res;
    }

    if (!ctx.dryRun && !ctx.skipProcessCheck) {
        std::string running;
        if (AreGameProcessesRunning(running)) {
            res.message = PickLang(ctx.lang, "Закройте запущенные процессы перед установкой: ",
                                   "Close running processes before installing: ") + running;
            return res;
        }
    }

    ValidatePaths(ctx.paths);
    if (spec.installType == InstallType::NativeWorkshopMod) {
        if (!ctx.paths.profileDirValid) {
            res.message = PickLang(ctx.lang, "Папка профиля Dirt Town не найдена.",
                                   "Dirt Town profile directory not found.");
            return res;
        }
    } else {
        if (!ctx.paths.gameDirValid) {
            res.message = PickLang(ctx.lang, "Папка Dirt Town (с dirttown.exe) не найдена.",
                                   "Dirt Town folder (containing dirttown.exe) not found.");
            return res;
        }
    }

    ModEvaluation preEval = EvaluateSingleMod(ctx, spec);
    res.warnings = preEval.warnings;

    // Native Workshop mod already managed by Steam -> skip copy safely, never delete local duplicate!
    if (spec.installType == InstallType::NativeWorkshopMod &&
        preEval.status == ModStatusKind::ManagedBySteam &&
        ctx.source == InstallSource::WorkshopLocal) {
        res.success = true;
        res.skipped = true;
        res.message = PickLang(
            ctx.lang,
            "Мод " + spec.nameRu + " уже подключён автоматически через Steam Workshop — копирование не требуется.",
            spec.nameEn + " is already managed automatically by Steam Workshop — no copy needed.");
        Log(ctx, res.message);
        return res;
    }

    // Prevent accidental downgrade from stale Workshop cache (strictly when game is newer than Workshop)
    if (ctx.source == InstallSource::WorkshopLocal &&
        preEval.status == ModStatusKind::InstalledStaleWorkshopCache) {
        res.success = true;
        res.skipped = true;
        res.message = PickLang(
            ctx.lang,
            "Пропущено: в игре уже установлена более свежая версия " + spec.nameRu +
                ", чем локальный кэш Steam Workshop. Даунгрейд заблокирован — обновите кэш в Steam или выберите источник GitHub.",
            "Skipped: game already has a newer version of " + spec.nameEn +
                " than local Steam Workshop cache. Downgrade prevented — update Steam cache or switch source to GitHub.");
        Log(ctx, res.message);
        return res;
    }

    // Stale Workshop cache still holding the same old version already in the game: do not claim "game is newer"
    if (ctx.source == InstallSource::WorkshopLocal &&
        preEval.status == ModStatusKind::UpdateAvailable &&
        preEval.workshopStale &&
        preEval.workshopCacheMatchesGame) {
        res.success = true;
        res.skipped = true;
        res.message = PickLang(
            ctx.lang,
            "Обновление " + spec.nameRu +
                " ещё не скачано клиентом Steam (локальный кэш Workshop устарел и совпадает с текущей версией в игре). Обновите кэш в Steam или переключите источник на GitHub Releases.",
            "Update for " + spec.nameEn +
                " has not been downloaded by Steam yet (local Workshop cache is stale and matches the version currently in game). Refresh cache in Steam or switch source to GitHub Releases.");
        Log(ctx, res.message);
        return res;
    }

    // Foreign file guard BEFORE touching disk
    if (preEval.hasForeignConflict && !ctx.allowForeign) {
        res.foreignBlocked = true;
        res.message = PickLang(
            ctx.lang,
            "ОСТАНОВЛЕНО: обнаружен чужой/неизвестный файл в папке игры для " + spec.nameRu +
                ". Ничего не изменено! Используйте подтверждение или --allow-foreign только если уверены.",
            "BLOCKED: foreign/unknown file detected in game folder for " + spec.nameEn +
                ". Nothing was modified! Confirm explicitly or pass --allow-foreign only if intended.");
        Log(ctx, res.message);
        return res;
    }

    // Prepare source directory (either local Workshop or downloaded+verified GitHub ZIP)
    fs::path sourceRoot;
    fs::path tempDownloadRoot;
    std::string sourceLabel = (ctx.source == InstallSource::WorkshopLocal) ? "workshop" : "github";
    std::string versionTag;
    std::int64_t sourceTimeUpdated = 0;
    std::map<std::string, std::string> expectedSums;

    auto cleanupTemp = [&]() {
        if (!tempDownloadRoot.empty()) {
            std::error_code ec;
            fs::remove_all(tempDownloadRoot, ec);
        }
    };

    std::error_code ec;
    if (ctx.source == InstallSource::WorkshopLocal) {
        if (!spec.HasWorkshopId()) {
            res.message = PickLang(ctx.lang,
                                   "У мода пока нет Steam Workshop ID — выберите источник GitHub Releases.",
                                   "Mod does not have a Steam Workshop ID yet — switch source to GitHub Releases.");
            return res;
        }
        sourceRoot = ctx.paths.workshopDir / Utf8ToWide(spec.workshopId);
        if (!fs::is_directory(sourceRoot, ec)) {
            res.message = PickLang(ctx.lang,
                                   "Мод не скачан в Steam Workshop (" + spec.workshopId + "). Подпишитесь в Steam или выберите GitHub.",
                                   "Mod is not downloaded in Steam Workshop (" + spec.workshopId + "). Subscribe on Steam or switch to GitHub.");
            return res;
        }
        expectedSums = ReadDirSha256Sums(sourceRoot);
        sourceTimeUpdated = preEval.workshopAcfTimeUpdated;
        versionTag = sourceTimeUpdated > 0 ? ("ws-" + std::to_string(sourceTimeUpdated)) : "workshop";
    } else {
        // GitHub Releases
        if (ctx.offline) {
            res.message = PickLang(ctx.lang, "Невозможно скачать с GitHub в режиме --offline.",
                                   "Cannot download from GitHub in --offline mode.");
            return res;
        }
        GitHubReleaseInfo gh = preEval.githubInfo;
        if (!gh.found) {
            std::string ghErr;
            if (!FetchGitHubLatestRelease(spec.githubRepo, spec.allowPrerelease, true, gh, ghErr) || !gh.found) {
                res.message = PickLang(ctx.lang, "Не удалось получить релиз GitHub для ",
                                       "Failed to fetch GitHub release for ") + spec.githubRepo + ": " + ghErr;
                return res;
            }
        }
        if (gh.zipDownloadUrl.empty()) {
            res.message = PickLang(ctx.lang, "В релизе GitHub не найден .zip архив для ",
                                   "No .zip asset found in GitHub release for ") + spec.githubRepo;
            return res;
        }

        tempDownloadRoot = ctx.paths.stateDir / L"tmp" /
                           Utf8ToWide(spec.id + "_" + FormatBackupTimestampNow());
        fs::create_directories(tempDownloadRoot, ec);
        fs::path zipPath = tempDownloadRoot / L"release.zip";
        fs::path extractDir = tempDownloadRoot / L"extracted";

        Log(ctx, PickLang(ctx.lang, "Загрузка ", "Downloading ") + gh.zipAssetName + " (" + gh.tagName + ")...");
        std::string dlErr;
        if (!HttpDownloadToFile(
                gh.zipDownloadUrl, zipPath, 15000,
                [&](std::uint64_t got, std::uint64_t total) {
                    if (total > 0) {
                        int pct = static_cast<int>((got * 60ULL) / total);
                        Progress(ctx, pct, "Downloading " + gh.zipAssetName);
                    }
                },
                dlErr)) {
            cleanupTemp();
            res.message = dlErr;
            return res;
        }

        // Verify ZIP hash against SHA256SUMS.txt if listed
        expectedSums = gh.sha256Sums;
        if (!gh.zipAssetName.empty()) {
            std::string expectedZipHash = LookupExpectedHash(expectedSums, gh.zipAssetName);
            if (!expectedZipHash.empty()) {
                std::string actualZipHash, herr;
                if (!Sha256File(zipPath, actualZipHash, herr) || actualZipHash != expectedZipHash) {
                    cleanupTemp();
                    res.message = PickLang(ctx.lang,
                                           "ОШИБКА SHA-256 архива " + gh.zipAssetName + "! Установка прервана.",
                                           "SHA-256 mismatch for archive " + gh.zipAssetName + "! Installation aborted.");
                    return res;
                }
                Log(ctx, PickLang(ctx.lang, "SHA-256 архива подтверждён: ", "Archive SHA-256 verified: ") +
                             actualZipHash.substr(0, 16) + "...");
            }
        }

        ZipExtractResult zres;
        std::string zerr;
        if (!ExtractZipArchive(zipPath, extractDir, ZipExtractOptions{}, zres, zerr)) {
            cleanupTemp();
            res.message = PickLang(ctx.lang, "Ошибка распаковки ZIP: ", "ZIP extraction failed: ") + zerr;
            return res;
        }
        sourceRoot = LocateExtractedSourceRoot(extractDir, spec);
        // Also merge SHA256SUMS.txt if present inside extracted archive
        auto innerSums = ReadDirSha256Sums(sourceRoot);
        for (const auto& [k, v] : innerSums) expectedSums.try_emplace(k, v);

        versionTag = gh.tagName;
        sourceTimeUpdated = GetCurrentUnixTime();
    }

    // Build exact copy plan: vector of {srcAbsPath, dstTargetRoot("game"|"profile"), dstRelPath}
    struct CopyItem {
        fs::path srcPath;
        std::string targetRoot; // "game" or "profile"
        std::string dstRelPath;
        std::string srcRelKey;
    };
    std::vector<CopyItem> plan;

    if (spec.installType == InstallType::NativeWorkshopMod) {
        if (!fs::is_regular_file(sourceRoot / L"mod.toml", ec)) {
            cleanupTemp();
            res.message = PickLang(ctx.lang, "В источнике не найден mod.toml для ",
                                   "mod.toml not found in source for ") + spec.id;
            return res;
        }
        for (const auto& entry : fs::recursive_directory_iterator(sourceRoot, ec)) {
            if (!entry.is_regular_file(ec)) continue;
            fs::path rel = fs::relative(entry.path(), sourceRoot, ec);
            if (ec) continue;
            std::string relStr = NormalizeRelKey(WideToUtf8(rel.wstring()));
            std::string dstRel = "mods/" + spec.nativeModFolder + "/" + relStr;
            plan.push_back({entry.path(), "profile", dstRel, relStr});
        }
    } else {
        // Required root files
        for (const auto& f : spec.files) {
            std::string rel = NormalizeRelKey(f);
            fs::path srcFile = sourceRoot / fs::path(Utf8ToWide(rel));
            if (!fs::is_regular_file(srcFile, ec)) {
                cleanupTemp();
                res.message = PickLang(ctx.lang, "В источнике отсутствует обязательный файл: ",
                                       "Missing required file in source: ") + rel;
                return res;
            }
            plan.push_back({srcFile, "game", rel, rel});
        }

        // Strict pair check (e.g. WINMM.dll + DirtRadio.exe)
        if (spec.requiresPairUpdate && plan.size() < spec.files.size()) {
            cleanupTemp();
            res.message = PickLang(ctx.lang, "Нарушена целостность пары файлов — установка отменена.",
                                   "Required paired files incomplete — installation aborted.");
            return res;
        }

        // Subdirectories (e.g. character_skins/)
        for (const auto& d : spec.directories) {
            fs::path srcSub = sourceRoot / fs::path(Utf8ToWide(d));
            if (!fs::is_directory(srcSub, ec)) {
                cleanupTemp();
                res.message = PickLang(ctx.lang, "В источнике отсутствует обязательная папка: ",
                                       "Missing required directory in source: ") + d;
                return res;
            }
            std::set<std::string> dirFiles;
            CollectRelativeFilesUnderDir(sourceRoot, d, dirFiles);
            if (dirFiles.empty()) {
                cleanupTemp();
                res.message = PickLang(ctx.lang, "Папка ассетов пуста в источнике: ",
                                       "Asset directory is empty in source: ") + d;
                return res;
            }
            for (const auto& rel : dirFiles) {
                if (IsFileProtected(spec, rel)) continue;
                plan.push_back({sourceRoot / fs::path(Utf8ToWide(rel)), "game", rel, rel});
            }
        }
    }

    // Verify source files against SHA256SUMS.txt if hashes exist
    std::map<std::string, std::string> sourceHashes;
    for (const auto& item : plan) {
        std::string actualHash, herr;
        if (!Sha256File(item.srcPath, actualHash, herr)) {
            cleanupTemp();
            res.message = herr;
            return res;
        }
        std::string exp = LookupExpectedHash(expectedSums, item.srcRelKey);
        if (!exp.empty() && actualHash != exp) {
            cleanupTemp();
            res.message = PickLang(ctx.lang, "Несовпадение SHA-256 для ", "SHA-256 mismatch for ") +
                          item.srcRelKey + " (expected " + exp.substr(0, 12) + ", got " + actualHash.substr(0, 12) + ")";
            return res;
        }
        sourceHashes[item.dstRelPath] = actualHash;
    }

    if (ctx.dryRun) {
        cleanupTemp();
        res.success = true;
        res.message = PickLang(ctx.lang, "[DRY-RUN] План установки " + spec.id + ": " + std::to_string(plan.size()) + " файл(ов).",
                               "[DRY-RUN] Install plan for " + spec.id + ": " + std::to_string(plan.size()) + " file(s).");
        Log(ctx, res.message);
        return res;
    }

    // Step 1: Create backup BEFORE any writes
    std::string actionName = preEval.installedInGame ? "update" : "install";
    fs::path backupDir = CreateUniqueBackupDir(ctx.paths.stateDir, actionName, spec.id);
    BackupManifest manifest;
    manifest.id = WideToUtf8(backupDir.filename().wstring());
    manifest.timestamp = FormatUnixTime(GetCurrentUnixTime());
    manifest.action = actionName;
    manifest.modId = spec.id;
    manifest.gameDir = WideToUtf8(ctx.paths.gameDir.wstring());
    manifest.profileDir = WideToUtf8(ctx.paths.profileDir.wstring());
    manifest.backupDir = backupDir;

    std::string berr;
    if (ctx.backupSaves && ctx.paths.profileDirValid) {
        if (!BackupProfileSaves(ctx.paths.profileDir, backupDir, manifest, berr)) {
            cleanupTemp();
            res.message = PickLang(ctx.lang, "Ошибка создания бэкапа сейвов: ", "Failed to backup saves: ") + berr;
            return res;
        }
    }

    std::set<std::string> createdGameDirSet;
    std::set<std::string> createdProfileDirSet;

    auto recordNewDirs = [&](const fs::path& baseRoot, const std::string& dstRel, std::set<std::string>& setOut) {
        fs::path cur = fs::path(Utf8ToWide(dstRel)).parent_path();
        while (!cur.empty()) {
            fs::path full = baseRoot / cur;
            if (!fs::exists(full, ec)) {
                setOut.insert(NormalizeRelKey(WideToUtf8(cur.wstring())));
            }
            cur = cur.parent_path();
        }
    };

    for (const auto& item : plan) {
        const fs::path& baseRoot = (item.targetRoot == "profile") ? ctx.paths.profileDir : ctx.paths.gameDir;
        fs::path dstAbs = baseRoot / fs::path(Utf8ToWide(item.dstRelPath));
        if (fs::is_regular_file(dstAbs, ec)) {
            if (!BackupSingleFile(dstAbs, item.targetRoot, item.dstRelPath, backupDir, manifest, berr)) {
                cleanupTemp();
                res.message = PickLang(ctx.lang, "Ошибка резервного копирования файла: ",
                                       "Failed to backup existing file: ") + berr;
                return res;
            }
        } else {
            if (item.targetRoot == "profile") {
                manifest.createdProfileFiles.push_back(item.dstRelPath);
                recordNewDirs(baseRoot, item.dstRelPath, createdProfileDirSet);
            } else {
                manifest.createdGameFiles.push_back(item.dstRelPath);
                recordNewDirs(baseRoot, item.dstRelPath, createdGameDirSet);
            }
        }
    }

    manifest.createdGameDirs.assign(createdGameDirSet.begin(), createdGameDirSet.end());
    manifest.createdProfileDirs.assign(createdProfileDirSet.begin(), createdProfileDirSet.end());

    if (!SaveBackupManifest(backupDir, manifest, berr)) {
        cleanupTemp();
        res.message = PickLang(ctx.lang, "Ошибка записи backup_manifest.json: ",
                               "Failed to write backup_manifest.json: ") + berr;
        return res;
    }
    res.backupDir = backupDir;
    Log(ctx, PickLang(ctx.lang, "Создана резервная копия: ", "Created backup: ") + manifest.id);

    // Step 2: Atomic copy + post-copy SHA-256 verification (auto-rollback on any error!)
    InstalledModRecord newRec;
    newRec.modId = spec.id;
    newRec.source = sourceLabel;
    newRec.versionTag = versionTag;
    newRec.sourceTimeUpdated = sourceTimeUpdated;
    newRec.installedAt = GetCurrentUnixTime();

    std::size_t copiedCount = 0;
    for (const auto& item : plan) {
        const fs::path& baseRoot = (item.targetRoot == "profile") ? ctx.paths.profileDir : ctx.paths.gameDir;
        fs::path dstAbs = baseRoot / fs::path(Utf8ToWide(item.dstRelPath));

        std::string cerr;
        bool ok = AtomicCopyFile(item.srcPath, dstAbs, cerr);
        std::string verifyHash;
        if (ok) {
            ok = Sha256File(dstAbs, verifyHash, cerr) && (verifyHash == sourceHashes[item.dstRelPath]);
            if (!ok && cerr.empty()) cerr = "Post-copy SHA-256 verification failed for " + item.dstRelPath;
        }
        if (!ok) {
            Log(ctx, PickLang(ctx.lang, "Сбой копирования — запускаю мгновенный откат: ",
                              "Copy failed — triggering automatic rollback: ") + cerr);
            RollbackBackup(ctx, backupDir, false);
            cleanupTemp();
            res.message = PickLang(ctx.lang, "Ошибка копирования (выполнен автоматический откат): ",
                                   "Copy error (automatic rollback completed): ") + cerr;
            return res;
        }

        InstalledFileRecord frec;
        frec.sha256 = verifyHash;
        if (spec.IsTextConfig(item.dstRelPath)) {
            std::string nhErr;
            Sha256FileNormalizedLf(dstAbs, frec.normSha256, nhErr);
        }
        frec.size = fs::file_size(dstAbs, ec);
        newRec.files[item.dstRelPath] = std::move(frec);

        ++copiedCount;
        int pct = 60 + static_cast<int>((copiedCount * 35ULL) / std::max<std::size_t>(1, plan.size()));
        Progress(ctx, pct, item.dstRelPath);
    }

    cleanupTemp();

    // Step 3: Persist installed_state.json
    ctx.state.mods[spec.id] = std::move(newRec);
    std::string serr;
    if (!SaveInstalledState(ctx.paths.stateDir / L"installed_state.json", ctx.state, serr)) {
        res.warnings.push_back("Warning: failed to update installed_state.json: " + serr);
    }

    res.success = true;
    res.message = PickLang(ctx.lang,
                           "Успешно установлено (" + spec.nameRu + "): " + std::to_string(plan.size()) + " файл(ов).",
                           "Successfully installed (" + spec.nameEn + "): " + std::to_string(plan.size()) + " file(s).");
    Log(ctx, res.message);
    return res;
}

OperationResult UninstallMod(EngineContext& ctx, const std::string& modId) {
    OperationResult res;
    const ModSpec* specPtr = ctx.catalog.FindById(modId);
    if (!specPtr) {
        res.message = PickLang(ctx.lang, "Неизвестный ID мода: ", "Unknown mod ID: ") + modId;
        return res;
    }
    const ModSpec& spec = *specPtr;

    if (spec.installType == InstallType::SelfTool || spec.installType == InstallType::DiscoveredRemote) {
        res.success = true;
        res.skipped = true;
        res.message = PickLang(ctx.lang, "Удаление не применимо к этому элементу.",
                               "Uninstall is not applicable to this item.");
        return res;
    }

    if (!ctx.dryRun && !ctx.skipProcessCheck) {
        std::string running;
        if (AreGameProcessesRunning(running)) {
            res.message = PickLang(ctx.lang, "Закройте запущенные процессы перед удалением: ",
                                   "Close running processes before uninstalling: ") + running;
            return res;
        }
    }

    ValidatePaths(ctx.paths);
    ModEvaluation ev = EvaluateSingleMod(ctx, spec);

    if (ev.hasForeignConflict && !ctx.allowForeign) {
        res.foreignBlocked = true;
        res.message = PickLang(ctx.lang,
                               "ОСТАНОВЛЕНО: обнаружен чужой файл — удаление заблокировано для безопасности.",
                               "BLOCKED: foreign file detected — uninstall aborted for safety.");
        return res;
    }

    struct RemoveItem {
        std::string targetRoot;
        std::string relPath;
        fs::path absPath;
    };
    std::vector<RemoveItem> toRemove;
    std::set<std::string> dirsToPruneSet;
    std::error_code ec;

    auto collectDirTreeForPrune = [&](const fs::path& baseRoot, const std::string& modRootRel,
                                      const std::set<std::string>& removedFiles) {
        std::string normRoot = NormalizeRelKey(modRootRel);
        if (normRoot.empty()) return;
        dirsToPruneSet.insert(normRoot);

        // Add all parent subdirectories of every removed file up to modRootRel
        for (const auto& f : removedFiles) {
            fs::path cur = fs::path(Utf8ToWide(NormalizeRelKey(f))).parent_path();
            while (!cur.empty()) {
                std::string curRel = NormalizeRelKey(WideToUtf8(cur.wstring()));
                if (curRel.empty()) break;
                dirsToPruneSet.insert(curRel);
                if (ToLowerAscii(curRel) == ToLowerAscii(normRoot)) break;
                cur = cur.parent_path();
            }
        }

        // Also include any nested subdirectories currently under modRootRel (pruned only if empty)
        fs::path rootAbs = baseRoot / fs::path(Utf8ToWide(normRoot));
        if (fs::is_directory(rootAbs, ec)) {
            for (const auto& entry : fs::recursive_directory_iterator(rootAbs, ec)) {
                if (!entry.is_directory(ec)) continue;
                fs::path rel = fs::relative(entry.path(), baseRoot, ec);
                if (ec) continue;
                std::string relStr = NormalizeRelKey(WideToUtf8(rel.wstring()));
                if (!relStr.empty()) dirsToPruneSet.insert(relStr);
            }
        }
    };

    if (spec.installType == InstallType::NativeWorkshopMod) {
        if (!ctx.paths.profileDirValid) {
            res.message = PickLang(ctx.lang, "Папка профиля не найдена.", "Profile folder not found.");
            return res;
        }
        std::string relDir = "mods/" + spec.nativeModFolder;
        std::set<std::string> files;
        CollectRelativeFilesUnderDir(ctx.paths.profileDir, relDir, files);
        for (const auto& f : files) {
            toRemove.push_back({"profile", f, ctx.paths.profileDir / fs::path(Utf8ToWide(f))});
        }
        if (!files.empty()) {
            collectDirTreeForPrune(ctx.paths.profileDir, relDir, files);
        }
    } else {
        if (!ctx.paths.gameDirValid) {
            res.message = PickLang(ctx.lang, "Папка Dirt Town не найдена.", "Dirt Town folder not found.");
            return res;
        }
        for (const auto& f : spec.files) {
            std::string rel = NormalizeRelKey(f);
            if (IsFileProtected(spec, rel)) continue;
            fs::path p = ctx.paths.gameDir / fs::path(Utf8ToWide(rel));
            if (fs::is_regular_file(p, ec)) {
                toRemove.push_back({"game", rel, p});
            }
        }
        for (const auto& d : spec.directories) {
            std::set<std::string> files;
            CollectRelativeFilesUnderDir(ctx.paths.gameDir, d, files);
            std::set<std::string> removedDirFiles;
            for (const auto& f : files) {
                if (IsFileProtected(spec, f)) continue;
                toRemove.push_back({"game", f, ctx.paths.gameDir / fs::path(Utf8ToWide(f))});
                removedDirFiles.insert(f);
            }
            collectDirTreeForPrune(ctx.paths.gameDir, d, removedDirFiles);
        }
    }

    std::vector<std::string> dirsToPrune(dirsToPruneSet.begin(), dirsToPruneSet.end());

    if (toRemove.empty()) {
        res.success = true;
        res.skipped = true;
        res.message = PickLang(ctx.lang, "Файлы мода уже отсутствуют.", "Mod files are already absent.");
        return res;
    }

    if (ctx.dryRun) {
        res.success = true;
        res.message = PickLang(ctx.lang, "[DRY-RUN] Будет удалено файлов: ", "[DRY-RUN] Would remove files: ") +
                      std::to_string(toRemove.size());
        return res;
    }

    // Backup before deletion
    fs::path backupDir = CreateUniqueBackupDir(ctx.paths.stateDir, "uninstall", spec.id);
    BackupManifest manifest;
    manifest.id = WideToUtf8(backupDir.filename().wstring());
    manifest.timestamp = FormatUnixTime(GetCurrentUnixTime());
    manifest.action = "uninstall";
    manifest.modId = spec.id;
    manifest.gameDir = WideToUtf8(ctx.paths.gameDir.wstring());
    manifest.profileDir = WideToUtf8(ctx.paths.profileDir.wstring());
    manifest.backupDir = backupDir;

    std::string berr;
    if (ctx.backupSaves && ctx.paths.profileDirValid) {
        if (!BackupProfileSaves(ctx.paths.profileDir, backupDir, manifest, berr)) {
            res.message = PickLang(ctx.lang, "Ошибка бэкапа сейвов: ", "Save backup error: ") + berr;
            return res;
        }
    }
    for (const auto& item : toRemove) {
        if (!BackupSingleFile(item.absPath, item.targetRoot, item.relPath, backupDir, manifest, berr)) {
            res.message = PickLang(ctx.lang, "Ошибка бэкапа перед удалением: ", "Backup error before uninstall: ") + berr;
            return res;
        }
    }
    if (!SaveBackupManifest(backupDir, manifest, berr)) {
        res.message = berr;
        return res;
    }
    res.backupDir = backupDir;

    for (const auto& item : toRemove) {
        if (!fs::remove(item.absPath, ec) && ec) {
            Log(ctx, PickLang(ctx.lang, "Ошибка удаления — откат: ", "Delete error — rolling back: ") + ec.message());
            RollbackBackup(ctx, backupDir, false);
            res.message = PickLang(ctx.lang, "Не удалось удалить файл (выполнен откат): ",
                                   "Failed to delete file (rolled back): ") + item.relPath;
            return res;
        }
    }

    if (spec.installType == InstallType::NativeWorkshopMod) {
        PruneEmptyDirsReverse(ctx.paths.profileDir, dirsToPrune);
    } else {
        PruneEmptyDirsReverse(ctx.paths.gameDir, dirsToPrune);
    }

    ctx.state.mods.erase(spec.id);
    std::string serr;
    SaveInstalledState(ctx.paths.stateDir / L"installed_state.json", ctx.state, serr);

    res.success = true;
    res.message = PickLang(ctx.lang,
                           "Удалено (" + spec.nameRu + "): " + std::to_string(toRemove.size()) +
                               " файл(ов). Личные настройки сохранены. Бэкап: " + manifest.id,
                           "Uninstalled (" + spec.nameEn + "): " + std::to_string(toRemove.size()) +
                               " file(s). Personal configs preserved. Backup: " + manifest.id);
    Log(ctx, res.message);
    return res;
}

std::vector<BackupManifest> ListBackups(const fs::path& stateDir) {
    std::vector<BackupManifest> list;
    fs::path base = stateDir / L"backups";
    std::error_code ec;
    if (!fs::is_directory(base, ec)) return list;

    for (const auto& entry : fs::directory_iterator(base, ec)) {
        if (!entry.is_directory(ec)) continue;
        BackupManifest m;
        std::string err;
        if (LoadBackupManifest(entry.path(), m, err)) {
            list.push_back(std::move(m));
        }
    }
    std::sort(list.begin(), list.end(), [](const BackupManifest& a, const BackupManifest& b) {
        return a.id > b.id; // YYYYMMDD-HHMMSS lexical descending = newest first
    });
    return list;
}

OperationResult RollbackBackup(EngineContext& ctx, const fs::path& backupDir, bool restoreSaves) {
    OperationResult res;

    if (!ctx.dryRun && !ctx.skipProcessCheck) {
        std::string running;
        if (AreGameProcessesRunning(running)) {
            res.message = PickLang(ctx.lang, "Закройте запущенные процессы перед откатом: ",
                                   "Close running processes before rollback: ") + running;
            return res;
        }
    }

    BackupManifest manifest;
    std::string err;
    if (!LoadBackupManifest(backupDir, manifest, err)) {
        res.message = PickLang(ctx.lang, "Не удалось прочитать бэкап: ", "Failed to read backup: ") + err;
        return res;
    }

    fs::path gameRoot = !ctx.paths.gameDir.empty() ? ctx.paths.gameDir : fs::path(Utf8ToWide(manifest.gameDir));
    fs::path profileRoot = !ctx.paths.profileDir.empty() ? ctx.paths.profileDir : fs::path(Utf8ToWide(manifest.profileDir));

    // Phase 1: Integrity verify every backup file to be restored BEFORE modifying anything
    std::vector<const BackupFileRecord*> filesToRestore;
    for (const auto& rec : manifest.savedFiles) {
        if (rec.targetRoot == "profile" && IsProfileSavePath(rec.relPath) && !restoreSaves) {
            continue;
        }
        fs::path srcInBackup = backupDir / fs::path(Utf8ToWide(rec.backupRelPath));
        std::string actualHash, herr;
        if (!Sha256File(srcInBackup, actualHash, herr)) {
            res.message = PickLang(ctx.lang, "Отсутствует файл в бэкапе: ", "Missing file in backup: ") + rec.backupRelPath;
            return res;
        }
        if (!rec.sha256.empty() && actualHash != rec.sha256) {
            res.message = PickLang(ctx.lang, "Повреждён SHA-256 в бэкапе для: ",
                                   "Corrupted backup SHA-256 for: ") + rec.relPath;
            return res;
        }
        filesToRestore.push_back(&rec);
    }

    if (ctx.dryRun) {
        res.success = true;
        res.message = PickLang(ctx.lang,
                               "[DRY-RUN] Откат восстановит " + std::to_string(filesToRestore.size()) +
                                   " файл(ов) и удалит " + std::to_string(manifest.createdGameFiles.size() + manifest.createdProfileFiles.size()) + " новых.",
                               "[DRY-RUN] Rollback would restore " + std::to_string(filesToRestore.size()) +
                                   " file(s) and remove " + std::to_string(manifest.createdGameFiles.size() + manifest.createdProfileFiles.size()) + " created.");
        return res;
    }

    // Phase 2: Byte-exact restore + post-restore SHA-256 verification
    for (const auto* rec : filesToRestore) {
        const fs::path& baseRoot = (rec->targetRoot == "profile") ? profileRoot : gameRoot;
        if (baseRoot.empty()) continue;

        std::string safeRel;
        if (!IsSafeRelativePath(rec->relPath, safeRel)) {
            res.message = "Unsafe relative path in backup manifest: " + rec->relPath;
            return res;
        }
        fs::path dstAbs = baseRoot / fs::path(Utf8ToWide(safeRel));
        fs::path srcAbs = backupDir / fs::path(Utf8ToWide(rec->backupRelPath));

        std::string cerr;
        if (!AtomicCopyFile(srcAbs, dstAbs, cerr)) {
            res.message = PickLang(ctx.lang, "Ошибка восстановления файла: ", "Restore copy error: ") + cerr;
            return res;
        }
        std::string restoredHash, herr;
        if (!Sha256File(dstAbs, restoredHash, herr) || (!rec->sha256.empty() && restoredHash != rec->sha256)) {
            res.message = PickLang(ctx.lang, "Ошибка проверки SHA-256 после восстановления: ",
                                   "Post-restore SHA-256 verification failed: ") + rec->relPath;
            return res;
        }
    }

    // Phase 3: Remove files and empty directories newly created by the rolled-back operation
    std::error_code ec;
    std::size_t removedNew = 0;
    for (const auto& rel : manifest.createdGameFiles) {
        std::string safeRel;
        if (!IsSafeRelativePath(rel, safeRel) || gameRoot.empty()) continue;
        fs::path p = gameRoot / fs::path(Utf8ToWide(safeRel));
        if (fs::is_regular_file(p, ec)) {
            fs::remove(p, ec);
            ++removedNew;
        }
    }
    for (const auto& rel : manifest.createdProfileFiles) {
        std::string safeRel;
        if (!IsSafeRelativePath(rel, safeRel) || profileRoot.empty()) continue;
        fs::path p = profileRoot / fs::path(Utf8ToWide(safeRel));
        if (fs::is_regular_file(p, ec)) {
            fs::remove(p, ec);
            ++removedNew;
        }
    }
    if (!gameRoot.empty()) PruneEmptyDirsReverse(gameRoot, manifest.createdGameDirs);
    if (!profileRoot.empty()) PruneEmptyDirsReverse(profileRoot, manifest.createdProfileDirs);

    // Clear stale installed_state entry for rolled-back mod so next Refresh re-evaluates honestly
    if (!manifest.modId.empty()) {
        ctx.state.mods.erase(manifest.modId);
        std::string serr;
        SaveInstalledState(ctx.paths.stateDir / L"installed_state.json", ctx.state, serr);
    }

    res.success = true;
    res.backupDir = backupDir;
    res.message = PickLang(
        ctx.lang,
        "Откат выполнен (" + manifest.id + "): восстановлено " + std::to_string(filesToRestore.size()) +
            " файл(ов), удалено новых: " + std::to_string(removedNew) + ".",
        "Rollback completed (" + manifest.id + "): restored " + std::to_string(filesToRestore.size()) +
            " file(s), removed newly created: " + std::to_string(removedNew) + ".");
    Log(ctx, res.message);
    return res;
}

} // namespace dtinst
