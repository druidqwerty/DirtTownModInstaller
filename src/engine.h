#pragma once

#include "catalog.h"
#include "i18n.h"
#include "net.h"
#include "paths.h"
#include "vdf.h"

#include <filesystem>
#include <functional>
#include <map>
#include <string>
#include <vector>

namespace dtinst {

struct EngineContext {
    DetectedPaths paths;
    Catalog catalog;
    AppWorkshopAcf acf;
    InstalledState state;

    InstallSource source = InstallSource::WorkshopLocal;
    Lang lang = Lang::Ru;
    bool offline = false;
    bool backupSaves = true;
    bool allowForeign = false;
    bool dryRun = false;
    bool skipProcessCheck = false;

    std::map<std::string, SteamPublishedFile> steamDetails;
    std::map<std::string, GitHubReleaseInfo> githubReleases;

    std::function<void(const std::string&)> onLog;
    std::function<void(int percent, const std::string& stage)> onProgress;
};

struct OperationResult {
    bool success = false;
    bool skipped = false;
    bool foreignBlocked = false;
    std::string message;
    std::filesystem::path backupDir;
    std::vector<std::string> warnings;
};

// Loads embedded catalog, optionally queries online catalog/Steam/GitHub, reads ACF & state, evaluates all mods.
bool RefreshAll(EngineContext& ctx, std::vector<ModEvaluation>& outEvals, std::string& err);

// Pure offline/deterministic evaluation using ctx.catalog, ctx.acf, ctx.state, ctx.steamDetails, ctx.githubReleases.
void EvaluateAllMods(const EngineContext& ctx, std::vector<ModEvaluation>& outEvals);

// Evaluates a single mod specification.
ModEvaluation EvaluateSingleMod(const EngineContext& ctx, const ModSpec& spec);

// Checks if dirttown.exe or DirtRadio.exe is currently running.
bool AreGameProcessesRunning(std::string& runningNames);

// Transactional install/update with backup, SHA-256 verification, foreign-file guard, and automatic rollback on error.
OperationResult InstallOrUpdateMod(EngineContext& ctx, const std::string& modId);

// Safe uninstall with backup, foreign-file guard, and protected-file preservation.
OperationResult UninstallMod(EngineContext& ctx, const std::string& modId);

// Lists available backups sorted newest-first.
std::vector<BackupManifest> ListBackups(const std::filesystem::path& stateDir);

// Byte-exact rollback with SHA-256 integrity verification.
OperationResult RollbackBackup(EngineContext& ctx, const std::filesystem::path& backupDir, bool restoreSaves);

// Helper: status enum to localized display string.
std::string FormatModStatus(ModStatusKind st, Lang lang);
std::string FormatInstallType(InstallType t, Lang lang);

} // namespace dtinst
