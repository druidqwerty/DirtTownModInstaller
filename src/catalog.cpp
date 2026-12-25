#include "catalog.h"
#include "embedded_catalog.h"
#include "json.h"
#include "util.h"
#include "version.h"

#include <algorithm>

namespace dtinst {

namespace fs = std::filesystem;

bool ModSpec::HasWorkshopId() const {
    return !workshopId.empty() && workshopId != "0";
}

bool ModSpec::IsTextConfig(std::string_view relPath) const {
    std::string key = ToLowerAscii(NormalizeRelKey(relPath));
    for (const auto& t : textConfigFiles) {
        if (ToLowerAscii(NormalizeRelKey(t)) == key) return true;
    }
    return false;
}

const ModSpec* Catalog::FindById(std::string_view id) const {
    for (const auto& m : mods) {
        if (m.id == id) return &m;
    }
    return nullptr;
}

const ModSpec* Catalog::FindByWorkshopId(std::string_view wid) const {
    if (wid.empty() || wid == "0") return nullptr;
    for (const auto& m : mods) {
        if (m.workshopId == wid) return &m;
    }
    return nullptr;
}

std::string InstallTypeToString(InstallType t) {
    switch (t) {
        case InstallType::GameRootFiles: return "game_root_files";
        case InstallType::GameRootAndDir: return "game_root_and_dir";
        case InstallType::NativeWorkshopMod: return "native_workshop_mod";
        case InstallType::SelfTool: return "self_tool";
        case InstallType::DiscoveredRemote: return "discovered_remote";
    }
    return "game_root_files";
}

InstallType ParseInstallType(std::string_view s) {
    if (s == "game_root_files") return InstallType::GameRootFiles;
    if (s == "game_root_and_dir") return InstallType::GameRootAndDir;
    if (s == "native_workshop_mod") return InstallType::NativeWorkshopMod;
    if (s == "self_tool") return InstallType::SelfTool;
    if (s == "discovered_remote") return InstallType::DiscoveredRemote;
    return InstallType::GameRootFiles;
}

namespace {

std::vector<std::string> ReadStringArray(const JsonValue& obj, std::string_view key) {
    std::vector<std::string> out;
    const JsonValue* v = obj.Find(key);
    if (!v || !v->IsArray()) return out;
    for (const auto& elem : v->AsArray()) {
        if (elem.IsString()) out.push_back(elem.AsString());
    }
    return out;
}

} // namespace

bool ParseCatalogJson(std::string_view jsonText, Catalog& out, std::string& err) {
    out = Catalog{};
    JsonValue root;
    if (!ParseJson(jsonText, root, err)) return false;
    if (!root.IsObject()) {
        err = "Catalog root must be a JSON object";
        return false;
    }

    out.schemaVersion = static_cast<int>(root.GetInt("schema_version", 1));
    out.authorName = root.GetString("author_name", kAuthorName);
    out.authorSteamId64 = root.GetString("author_steam_id64", kAuthorSteamId64);
    out.appId = static_cast<std::uint32_t>(root.GetInt("app_id", kDirtTownAppId));
    out.catalogUrl = root.GetString("catalog_url", kDefaultCatalogUrl);

    // Security guard: catalog MUST match druidqwerty + Dirt Town!
    if (out.authorSteamId64 != kAuthorSteamId64 || out.appId != kDirtTownAppId) {
        err = "Catalog author_steam_id64 or app_id mismatch";
        return false;
    }

    const JsonValue* modsVal = root.Find("mods");
    if (!modsVal || !modsVal->IsArray()) {
        err = "Catalog missing 'mods' array";
        return false;
    }

    for (const auto& m : modsVal->AsArray()) {
        if (!m.IsObject()) continue;
        ModSpec spec;
        spec.id = m.GetString("id");
        if (spec.id.empty()) continue;
        spec.nameEn = m.GetString("name_en", spec.id);
        spec.nameRu = m.GetString("name_ru", spec.nameEn);
        spec.descriptionEn = m.GetString("description_en");
        spec.descriptionRu = m.GetString("description_ru", spec.descriptionEn);
        spec.workshopId = m.GetString("workshop_id");
        if (spec.workshopId == "0") spec.workshopId.clear();
        spec.githubRepo = m.GetString("github_repo");
        spec.installType = ParseInstallType(m.GetString("install_type", "game_root_files"));
        spec.files = ReadStringArray(m, "files");
        spec.directories = ReadStringArray(m, "directories");
        spec.textConfigFiles = ReadStringArray(m, "text_config_files");
        spec.protectedFiles = ReadStringArray(m, "protected_files");
        spec.requiresBranch = m.GetString("requires_branch");
        spec.requiresPairUpdate = m.GetBool("requires_pair_update", false);
        spec.allowPrerelease = m.GetBool("allow_prerelease", false);
        spec.checkDotnet8Desktop = m.GetBool("check_dotnet8_desktop", false);
        spec.checkWebView2 = m.GetBool("check_webview2", false);
        spec.nativeModFolder = m.GetString("native_mod_folder");
        spec.notesEn = m.GetString("notes_en");
        spec.notesRu = m.GetString("notes_ru", spec.notesEn);

        if (const JsonValue* bm = m.Find("binary_markers"); bm && bm->IsObject()) {
            for (const auto& [fname, arrVal] : bm->AsObject()) {
                if (!arrVal.IsArray()) continue;
                std::vector<std::string> markers;
                for (const auto& mv : arrVal.AsArray()) {
                    if (mv.IsString()) markers.push_back(mv.AsString());
                }
                if (!markers.empty()) {
                    spec.binaryMarkers[NormalizeRelKey(fname)] = std::move(markers);
                }
            }
        }
        out.mods.push_back(std::move(spec));
    }
    return true;
}

bool LoadEmbeddedCatalog(Catalog& out, std::string& err) {
    std::string_view jsonView(reinterpret_cast<const char*>(kEmbeddedCatalogBytes), kEmbeddedCatalogSize);
    return ParseCatalogJson(jsonView, out, err);
}

bool MergeRemoteCatalog(Catalog& base, std::string_view remoteJson, std::string& err) {
    Catalog remote;
    if (!ParseCatalogJson(remoteJson, remote, err)) return false;

    for (const auto& rm : remote.mods) {
        bool updated = false;
        for (auto& bm : base.mods) {
            if (bm.id == rm.id) {
                bm = rm;
                updated = true;
                break;
            }
        }
        if (!updated) {
            base.mods.push_back(rm);
        }
    }
    return true;
}

bool LoadInstalledState(const fs::path& stateFile, InstalledState& out, std::string& err) {
    out = InstalledState{};
    std::error_code ec;
    if (!fs::exists(stateFile, ec)) {
        return true;
    }
    std::string text;
    if (!ReadFileText(stateFile, text, err)) return false;
    JsonValue root;
    if (!ParseJson(text, root, err)) return false;
    if (!root.IsObject()) return true;

    out.schemaVersion = static_cast<int>(root.GetInt("schema_version", 1));
    if (const JsonValue* mods = root.Find("mods"); mods && mods->IsObject()) {
        for (const auto& [modId, val] : mods->AsObject()) {
            if (!val.IsObject()) continue;
            InstalledModRecord rec;
            rec.modId = modId;
            rec.source = val.GetString("source");
            rec.versionTag = val.GetString("version_tag");
            rec.sourceTimeUpdated = val.GetInt("source_time_updated", 0);
            rec.installedAt = val.GetInt("installed_at", 0);
            if (const JsonValue* files = val.Find("files"); files && files->IsObject()) {
                for (const auto& [rel, fval] : files->AsObject()) {
                    if (!fval.IsObject()) continue;
                    InstalledFileRecord frec;
                    frec.sha256 = fval.GetString("sha256");
                    frec.normSha256 = fval.GetString("norm_sha256");
                    frec.size = static_cast<std::uint64_t>(std::max<std::int64_t>(0, fval.GetInt("size", 0)));
                    rec.files[NormalizeRelKey(rel)] = std::move(frec);
                }
            }
            out.mods[modId] = std::move(rec);
        }
    }
    return true;
}

bool SaveInstalledState(const fs::path& stateFile, const InstalledState& state, std::string& err) {
    JsonValue root = JsonValue::MakeObject();
    root.Set("schema_version", state.schemaVersion);
    JsonValue modsObj = JsonValue::MakeObject();
    for (const auto& [modId, rec] : state.mods) {
        JsonValue mObj = JsonValue::MakeObject();
        mObj.Set("source", rec.source);
        mObj.Set("version_tag", rec.versionTag);
        mObj.Set("source_time_updated", rec.sourceTimeUpdated);
        mObj.Set("installed_at", rec.installedAt);

        JsonValue fObj = JsonValue::MakeObject();
        for (const auto& [rel, frec] : rec.files) {
            JsonValue item = JsonValue::MakeObject();
            item.Set("sha256", frec.sha256);
            if (!frec.normSha256.empty()) item.Set("norm_sha256", frec.normSha256);
            item.Set("size", static_cast<std::int64_t>(frec.size));
            fObj.Set(rel, std::move(item));
        }
        mObj.Set("files", std::move(fObj));
        modsObj.Set(modId, std::move(mObj));
    }
    root.Set("mods", std::move(modsObj));
    return AtomicWriteText(stateFile, DumpJson(root, 2) + "\n", err);
}

bool LoadBackupManifest(const fs::path& backupDir, BackupManifest& out, std::string& err) {
    out = BackupManifest{};
    out.backupDir = backupDir;
    fs::path manifestPath = backupDir / L"backup_manifest.json";
    std::string text;
    if (!ReadFileText(manifestPath, text, err)) return false;

    JsonValue root;
    if (!ParseJson(text, root, err)) return false;
    if (!root.IsObject()) {
        err = "Invalid backup_manifest.json root";
        return false;
    }

    out.id = root.GetString("id", WideToUtf8(backupDir.filename().wstring()));
    out.timestamp = root.GetString("timestamp");
    out.action = root.GetString("action");
    out.modId = root.GetString("mod_id");
    out.gameDir = root.GetString("game_dir");
    out.profileDir = root.GetString("profile_dir");
    out.includesSaves = root.GetBool("includes_saves", false);

    if (const JsonValue* sf = root.Find("saved_files"); sf && sf->IsArray()) {
        for (const auto& item : sf->AsArray()) {
            if (!item.IsObject()) continue;
            BackupFileRecord rec;
            rec.targetRoot = item.GetString("target_root", "game");
            rec.relPath = item.GetString("rel_path");
            rec.backupRelPath = item.GetString("backup_rel_path");
            rec.sha256 = item.GetString("sha256");
            rec.size = static_cast<std::uint64_t>(std::max<std::int64_t>(0, item.GetInt("size", 0)));
            out.savedFiles.push_back(std::move(rec));
        }
    }
    out.createdGameFiles = ReadStringArray(root, "created_game_files");
    out.createdProfileFiles = ReadStringArray(root, "created_profile_files");
    out.createdGameDirs = ReadStringArray(root, "created_game_dirs");
    out.createdProfileDirs = ReadStringArray(root, "created_profile_dirs");
    return true;
}

bool SaveBackupManifest(const fs::path& backupDir, const BackupManifest& manifest, std::string& err) {
    JsonValue root = JsonValue::MakeObject();
    root.Set("id", manifest.id);
    root.Set("timestamp", manifest.timestamp);
    root.Set("action", manifest.action);
    root.Set("mod_id", manifest.modId);
    root.Set("game_dir", manifest.gameDir);
    root.Set("profile_dir", manifest.profileDir);
    root.Set("includes_saves", manifest.includesSaves);

    JsonValue sfArr = JsonValue::MakeArray();
    for (const auto& rec : manifest.savedFiles) {
        JsonValue item = JsonValue::MakeObject();
        item.Set("target_root", rec.targetRoot);
        item.Set("rel_path", rec.relPath);
        item.Set("backup_rel_path", rec.backupRelPath);
        item.Set("sha256", rec.sha256);
        item.Set("size", static_cast<std::int64_t>(rec.size));
        sfArr.Push(std::move(item));
    }
    root.Set("saved_files", std::move(sfArr));

    auto writeArr = [&](const char* key, const std::vector<std::string>& vec) {
        JsonValue arr = JsonValue::MakeArray();
        for (const auto& s : vec) arr.Push(s);
        root.Set(key, std::move(arr));
    };
    writeArr("created_game_files", manifest.createdGameFiles);
    writeArr("created_profile_files", manifest.createdProfileFiles);
    writeArr("created_game_dirs", manifest.createdGameDirs);
    writeArr("created_profile_dirs", manifest.createdProfileDirs);

    return AtomicWriteText(backupDir / L"backup_manifest.json", DumpJson(root, 2) + "\n", err);
}

} // namespace dtinst
