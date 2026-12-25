#pragma once

#include "net.h"

#include <cstdint>
#include <filesystem>
#include <map>
#include <string>
#include <string_view>
#include <vector>

namespace dtinst {

enum class InstallType {
    GameRootFiles,
    GameRootAndDir,
    NativeWorkshopMod,
    SelfTool,
    DiscoveredRemote
};

enum class InstallSource {
    WorkshopLocal,
    GitHubReleases
};

enum class FileCheckKind {
    Ok,
    Differs,
    Missing,
    ForeignConflict,
    UserModifiedConfig
};

enum class ModStatusKind {
    InstalledUpToDate,
    InstalledStaleWorkshopCache,
    UpdateAvailable,
    ReadyToInstall,
    ManagedBySteam,
    InstalledLocal,
    NotSubscribed,
    ConflictForeign,
    DiscoveredNewMod,
    SelfUpToDate,
    SelfUpdateAvailable
};

struct ModSpec {
    std::string id;
    std::string nameEn;
    std::string nameRu;
    std::string descriptionEn;
    std::string descriptionRu;
    std::string workshopId; // "" or "0" means unpublished placeholder
    std::string githubRepo;
    InstallType installType = InstallType::GameRootFiles;
    std::vector<std::string> files;
    std::vector<std::string> directories;
    std::vector<std::string> textConfigFiles;
    std::vector<std::string> protectedFiles;
    std::string requiresBranch;
    bool requiresPairUpdate = false;
    bool allowPrerelease = false;
    bool checkDotnet8Desktop = false;
    bool checkWebView2 = false;
    std::string nativeModFolder;
    std::map<std::string, std::vector<std::string>> binaryMarkers;
    std::string notesEn;
    std::string notesRu;

    bool HasWorkshopId() const;
    bool IsTextConfig(std::string_view relPath) const;
};

struct Catalog {
    int schemaVersion = 1;
    std::string authorName;
    std::string authorSteamId64;
    std::uint32_t appId = 5275590;
    std::string catalogUrl;
    std::vector<ModSpec> mods;

    const ModSpec* FindById(std::string_view id) const;
    const ModSpec* FindByWorkshopId(std::string_view wid) const;
};

struct FileEntryStatus {
    std::string relPath;
    bool isTextConfig = false;
    FileCheckKind kind = FileCheckKind::Missing;
    std::string gameSha256;
    std::string sourceSha256;
    std::string detail;
};

struct ModEvaluation {
    ModSpec spec;
    ModStatusKind status = ModStatusKind::NotSubscribed;

    bool workshopDownloaded = false;
    bool workshopInAcf = false;
    bool workshopStale = false;
    bool workshopCacheMatchesGame = false;
    std::int64_t workshopAcfTimeUpdated = 0;
    std::string workshopManifest;

    bool steamApiVerified = false;
    SteamPublishedFile steamInfo;

    GitHubReleaseInfo githubInfo;

    bool installedInGame = false;
    bool hasForeignConflict = false;
    bool userConfigModified = false;
    bool localDuplicateWarning = false; // For native_workshop_mod when both Workshop & mods\<folder> exist

    std::string inGameVersionLabel;
    std::string availableVersionLabel;
    std::string workshopLabel;
    std::vector<FileEntryStatus> fileStatuses;
    std::vector<std::string> warnings;
};

struct InstalledFileRecord {
    std::string sha256;
    std::string normSha256;
    std::uint64_t size = 0;
};

struct InstalledModRecord {
    std::string modId;
    std::string source; // "workshop" or "github"
    std::string versionTag;
    std::int64_t sourceTimeUpdated = 0;
    std::int64_t installedAt = 0;
    std::map<std::string, InstalledFileRecord> files; // normalized relative path -> hash info
};

struct InstalledState {
    int schemaVersion = 1;
    std::map<std::string, InstalledModRecord> mods;
};

struct BackupFileRecord {
    std::string targetRoot; // "game" or "profile"
    std::string relPath;
    std::string backupRelPath;
    std::string sha256;
    std::uint64_t size = 0;
};

struct BackupManifest {
    std::string id;
    std::string timestamp;
    std::string action;
    std::string modId;
    std::string gameDir;
    std::string profileDir;
    bool includesSaves = false;
    std::vector<BackupFileRecord> savedFiles;
    std::vector<std::string> createdGameFiles;
    std::vector<std::string> createdProfileFiles;
    std::vector<std::string> createdGameDirs;
    std::vector<std::string> createdProfileDirs;
    std::filesystem::path backupDir;
};

std::string InstallTypeToString(InstallType t);
InstallType ParseInstallType(std::string_view s);

bool LoadEmbeddedCatalog(Catalog& out, std::string& err);
bool ParseCatalogJson(std::string_view jsonText, Catalog& out, std::string& err);
bool MergeRemoteCatalog(Catalog& base, std::string_view remoteJson, std::string& err);

bool LoadInstalledState(const std::filesystem::path& stateFile, InstalledState& out, std::string& err);
bool SaveInstalledState(const std::filesystem::path& stateFile, const InstalledState& state, std::string& err);

bool LoadBackupManifest(const std::filesystem::path& backupDir, BackupManifest& out, std::string& err);
bool SaveBackupManifest(const std::filesystem::path& backupDir, const BackupManifest& manifest, std::string& err);

} // namespace dtinst
