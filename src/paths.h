#pragma once

#include <filesystem>
#include <string>

namespace dtinst {

struct DetectedPaths {
    std::filesystem::path steamRoot;
    std::filesystem::path gameDir;
    std::filesystem::path workshopDir;   // ...\steamapps\workshop\content\5275590
    std::filesystem::path workshopAcf;   // ...\steamapps\workshop\appworkshop_5275590.acf
    std::filesystem::path profileDir;    // %APPDATA%\Dirt Town\<accountid>
    std::filesystem::path stateDir;      // %LOCALAPPDATA%\DirtTownModInstaller

    bool gameDirValid = false;           // contains dirttown.exe
    bool workshopDirValid = false;       // directory exists or acf exists
    bool workshopAcfFound = false;       // appworkshop_5275590.acf exists
    bool profileDirValid = false;        // profile folder exists
};

// Infers Steam steamapps root if exePath is inside ...\steamapps\workshop\content\5275590\<wid>\...
bool InferSteamAppsFromExePath(const std::filesystem::path& exePath, std::filesystem::path& outSteamApps);

// Auto-detects all Dirt Town + Steam Workshop + Profile paths.
DetectedPaths AutoDetectPaths(const std::filesystem::path& exePathOverride = {});

// Re-validates paths (e.g., after user selects custom folders in GUI or CLI overrides).
void ValidatePaths(DetectedPaths& paths);

} // namespace dtinst
