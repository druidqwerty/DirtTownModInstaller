#include "paths.h"
#include "util.h"
#include "vdf.h"
#include "version.h"

#include <algorithm>
#include <cctype>
#include <set>
#include <vector>

#include <windows.h>

namespace dtinst {

namespace fs = std::filesystem;

namespace {

bool IsAllDigitsW(const std::wstring& s) {
    if (s.empty()) return false;
    for (wchar_t c : s) {
        if (c < L'0' || c > L'9') return false;
    }
    return true;
}

std::vector<fs::path> CollectCandidateSteamRoots() {
    std::vector<fs::path> roots;
    auto addUnique = [&](const std::string& p) {
        std::string trimmed = Trim(p);
        if (trimmed.empty()) return;
        fs::path fp(Utf8ToWide(trimmed));
        std::error_code ec;
        if (!fs::is_directory(fp, ec)) return;
        std::wstring norm = fp.lexically_normal().wstring();
        for (const auto& existing : roots) {
            if (_wcsicmp(existing.lexically_normal().c_str(), norm.c_str()) == 0) return;
        }
        roots.push_back(fp);
    };

    // 1. Registry keys
    addUnique(ReadRegistryString(HKEY_CURRENT_USER, L"Software\\Valve\\Steam", L"SteamPath"));
    addUnique(ReadRegistryString(HKEY_LOCAL_MACHINE, L"SOFTWARE\\WOW6432Node\\Valve\\Steam", L"InstallPath", KEY_WOW64_64KEY));
    addUnique(ReadRegistryString(HKEY_LOCAL_MACHINE, L"SOFTWARE\\Valve\\Steam", L"InstallPath", KEY_WOW64_64KEY));
    addUnique(ReadRegistryString(HKEY_LOCAL_MACHINE, L"SOFTWARE\\Valve\\Steam", L"InstallPath", KEY_WOW64_32KEY));

    // 2. Standard fallback paths
    static constexpr const char* kStdPaths[] = {
        "C:\\Program Files (x86)\\Steam",
        "C:\\Steam",
        "D:\\Steam",
        "E:\\Steam",
        "F:\\Steam",
        "G:\\Steam"
    };
    for (const char* sp : kStdPaths) {
        addUnique(sp);
    }
    return roots;
}

fs::path DetectBestProfileDir(const fs::path& steamRoot) {
    std::vector<fs::path> roamingRoots;
    auto addRoaming = [&](const fs::path& p) {
        if (p.empty()) return;
        std::wstring norm = p.lexically_normal().wstring();
        for (const auto& ex : roamingRoots) {
            if (_wcsicmp(ex.lexically_normal().c_str(), norm.c_str()) == 0) return;
        }
        roamingRoots.push_back(p);
    };

    // Prefer %APPDATA% (what Dirt Town itself uses), then KnownFolder RoamingAppData, then %USERPROFILE%\AppData\Roaming
    {
        wchar_t buf[4096]{};
        DWORD n = GetEnvironmentVariableW(L"APPDATA", buf, static_cast<DWORD>(std::size(buf)));
        if (n > 0 && n < std::size(buf)) addRoaming(fs::path(buf));
    }
    addRoaming(GetRoamingAppDataDir());
    {
        wchar_t buf[4096]{};
        DWORD n = GetEnvironmentVariableW(L"USERPROFILE", buf, static_cast<DWORD>(std::size(buf)));
        if (n > 0 && n < std::size(buf)) addRoaming(fs::path(buf) / L"AppData" / L"Roaming");
    }

    fs::path dtBase;
    std::error_code ec;
    for (const auto& r : roamingRoots) {
        fs::path cand = r / L"Dirt Town";
        if (fs::is_directory(cand, ec)) {
            dtBase = cand;
            break;
        }
    }
    if (dtBase.empty()) return {};

    // Read Steam loginusers.vdf for preferred active accountId32
    std::vector<std::uint32_t> preferredAccountIds;
    if (!steamRoot.empty()) {
        fs::path loginVdf = steamRoot / L"config" / L"loginusers.vdf";
        std::string vdfText, err;
        if (ReadFileText(loginVdf, vdfText, err)) {
            auto users = ParseLoginUsersVdf(vdfText);
            for (const auto& u : users) {
                preferredAccountIds.push_back(u.accountId32);
            }
        }
    }

    struct Candidate {
        fs::path dir;
        int score = 0;
        std::int64_t latestMtime = 0;
    };
    std::vector<Candidate> cands;

    for (const auto& entry : fs::directory_iterator(dtBase, ec)) {
        if (!entry.is_directory(ec)) continue;
        std::wstring fname = entry.path().filename().wstring();
        if (!IsAllDigitsW(fname)) continue;

        Candidate c;
        c.dir = entry.path();

        if (fs::is_directory(c.dir / L"saves", ec)) c.score += 40;
        if (fs::is_directory(c.dir / L"player", ec)) c.score += 30;
        if (fs::is_regular_file(c.dir / L"settings.machine.toml", ec)) {
            c.score += 20;
            c.latestMtime = std::max(c.latestMtime, GetFileMtimeUnix(c.dir / L"settings.machine.toml"));
        }
        if (fs::is_directory(c.dir / L"log", ec)) {
            for (const auto& le : fs::directory_iterator(c.dir / L"log", ec)) {
                c.latestMtime = std::max(c.latestMtime, GetFileMtimeUnix(le.path()));
            }
        }
        if (fs::is_directory(c.dir / L"saves", ec)) {
            for (const auto& se : fs::recursive_directory_iterator(c.dir / L"saves", ec)) {
                c.latestMtime = std::max(c.latestMtime, GetFileMtimeUnix(se.path()));
            }
        }

        // Boost if matching top active Steam account in loginusers.vdf
        std::uint32_t accId = static_cast<std::uint32_t>(std::wcstoul(fname.c_str(), nullptr, 10));
        for (std::size_t idx = 0; idx < preferredAccountIds.size(); ++idx) {
            if (preferredAccountIds[idx] == accId) {
                c.score += (idx == 0) ? 50 : 10;
                break;
            }
        }
        cands.push_back(std::move(c));
    }

    if (cands.empty()) return {};
    std::sort(cands.begin(), cands.end(), [](const Candidate& a, const Candidate& b) {
        if (a.score != b.score) return a.score > b.score;
        return a.latestMtime > b.latestMtime;
    });
    return cands.front().dir;
}

} // namespace

bool InferSteamAppsFromExePath(const fs::path& exePath, fs::path& outSteamApps) {
    outSteamApps.clear();
    if (exePath.empty()) return false;
    fs::path cur = exePath.parent_path();
    // Walk up looking for .../steamapps/workshop/content/5275590[/<wid>]
    std::vector<fs::path> chain;
    for (int i = 0; i < 8 && !cur.empty(); ++i) {
        chain.push_back(cur);
        fs::path parent = cur.parent_path();
        if (parent == cur) break;
        cur = parent;
    }

    for (std::size_t i = 0; i + 3 < chain.size(); ++i) {
        std::string p0 = ToLowerAscii(WideToUtf8(chain[i].filename().wstring()));
        std::string p1 = ToLowerAscii(WideToUtf8(chain[i + 1].filename().wstring()));
        std::string p2 = ToLowerAscii(WideToUtf8(chain[i + 2].filename().wstring()));
        std::string p3 = ToLowerAscii(WideToUtf8(chain[i + 3].filename().wstring()));
        if (p0 == kDirtTownAppIdStr && p1 == "content" && p2 == "workshop" && p3 == "steamapps") {
            outSteamApps = chain[i + 3];
            return true;
        }
    }
    return false;
}

void ValidatePaths(DetectedPaths& paths) {
    std::error_code ec;
    paths.gameDirValid = !paths.gameDir.empty() &&
                         fs::is_regular_file(paths.gameDir / L"dirttown.exe", ec);

    // Derive workshopAcf from workshopDir if not already set or pointing elsewhere
    if (!paths.workshopDir.empty()) {
        // Expected: <steamapps>\workshop\content\5275590 -> acf at <steamapps>\workshop\appworkshop_5275590.acf
        fs::path wsContent = paths.workshopDir.parent_path();
        fs::path wsRoot = wsContent.parent_path();
        fs::path candidateAcf = wsRoot / (L"appworkshop_" + Utf8ToWide(kDirtTownAppIdStr) + L".acf");
        if (fs::is_regular_file(candidateAcf, ec)) {
            paths.workshopAcf = candidateAcf;
        } else {
            // Also allow acf directly in workshopDir or its parent (useful in custom layouts / sandboxes)
            fs::path alt1 = paths.workshopDir / (L"appworkshop_" + Utf8ToWide(kDirtTownAppIdStr) + L".acf");
            fs::path alt2 = wsContent / (L"appworkshop_" + Utf8ToWide(kDirtTownAppIdStr) + L".acf");
            if (fs::is_regular_file(alt1, ec)) paths.workshopAcf = alt1;
            else if (fs::is_regular_file(alt2, ec)) paths.workshopAcf = alt2;
        }
    }

    paths.workshopAcfFound = !paths.workshopAcf.empty() && fs::is_regular_file(paths.workshopAcf, ec);
    paths.workshopDirValid = (!paths.workshopDir.empty() && fs::is_directory(paths.workshopDir, ec)) ||
                             paths.workshopAcfFound;
    paths.profileDirValid = !paths.profileDir.empty() && fs::is_directory(paths.profileDir, ec);
}

DetectedPaths AutoDetectPaths(const fs::path& exePathOverride) {
    DetectedPaths result;
    result.stateDir = GetLocalAppDataDir() / L"DirtTownModInstaller";

    std::error_code ec;
    const fs::path exePath = exePathOverride.empty() ? GetExecutablePath() : exePathOverride;

    // Step 1: If launched from inside ...\steamapps\workshop\content\5275590\<wid>\, derive directly!
    fs::path inferredSteamApps;
    if (InferSteamAppsFromExePath(exePath, inferredSteamApps)) {
        result.steamRoot = inferredSteamApps.parent_path();
        fs::path candGame = inferredSteamApps / L"common" / L"Dirt Town";
        fs::path candWs = inferredSteamApps / L"workshop" / L"content" / Utf8ToWide(kDirtTownAppIdStr);
        fs::path candAcf = inferredSteamApps / L"workshop" / (L"appworkshop_" + Utf8ToWide(kDirtTownAppIdStr) + L".acf");
        if (fs::is_regular_file(candGame / L"dirttown.exe", ec)) {
            result.gameDir = candGame;
        }
        if (fs::is_directory(candWs, ec) || fs::is_regular_file(candAcf, ec)) {
            result.workshopDir = candWs;
            result.workshopAcf = candAcf;
        }
    }

    // Step 2 & 3: Registry + Standard Steam paths + libraryfolders.vdf
    auto steamRoots = CollectCandidateSteamRoots();
    if (result.steamRoot.empty() && !steamRoots.empty()) {
        result.steamRoot = steamRoots.front();
    }

    std::vector<fs::path> libraryRoots;
    auto addLib = [&](const fs::path& p) {
        std::wstring norm = p.lexically_normal().wstring();
        for (const auto& ex : libraryRoots) {
            if (_wcsicmp(ex.lexically_normal().c_str(), norm.c_str()) == 0) return;
        }
        libraryRoots.push_back(p);
    };

    for (const auto& sr : steamRoots) {
        addLib(sr);
        fs::path vdfPath = sr / L"steamapps" / L"libraryfolders.vdf";
        std::string text, err;
        if (ReadFileText(vdfPath, text, err)) {
            auto libs = ParseLibraryFoldersVdf(text);
            // Prioritize libraries that explicitly list AppID 5275590
            for (const auto& lib : libs) {
                if (lib.apps.count(kDirtTownAppId) > 0) {
                    libraryRoots.insert(libraryRoots.begin(), fs::path(Utf8ToWide(lib.path)));
                }
            }
            for (const auto& lib : libs) {
                addLib(fs::path(Utf8ToWide(lib.path)));
            }
        }
    }

    for (const auto& lib : libraryRoots) {
        fs::path steamApps = lib / L"steamapps";
        if (result.gameDir.empty()) {
            fs::path candGame = steamApps / L"common" / L"Dirt Town";
            if (fs::is_regular_file(candGame / L"dirttown.exe", ec)) {
                result.gameDir = candGame;
            }
        }
        if (result.workshopDir.empty()) {
            fs::path candWs = steamApps / L"workshop" / L"content" / Utf8ToWide(kDirtTownAppIdStr);
            fs::path candAcf = steamApps / L"workshop" / (L"appworkshop_" + Utf8ToWide(kDirtTownAppIdStr) + L".acf");
            if (fs::is_directory(candWs, ec) || fs::is_regular_file(candAcf, ec)) {
                result.workshopDir = candWs;
                if (fs::is_regular_file(candAcf, ec)) result.workshopAcf = candAcf;
            }
        }
    }

    // If gameDir was found, also check its sibling workshop directory as fallback
    if (!result.gameDir.empty() && result.workshopDir.empty()) {
        fs::path steamApps = result.gameDir.parent_path().parent_path();
        fs::path candWs = steamApps / L"workshop" / L"content" / Utf8ToWide(kDirtTownAppIdStr);
        fs::path candAcf = steamApps / L"workshop" / (L"appworkshop_" + Utf8ToWide(kDirtTownAppIdStr) + L".acf");
        if (fs::is_directory(candWs, ec) || fs::is_regular_file(candAcf, ec)) {
            result.workshopDir = candWs;
            if (fs::is_regular_file(candAcf, ec)) result.workshopAcf = candAcf;
        }
    }

    // Step 4: Best Dirt Town profile directory
    result.profileDir = DetectBestProfileDir(result.steamRoot);

    ValidatePaths(result);
    return result;
}

} // namespace dtinst
