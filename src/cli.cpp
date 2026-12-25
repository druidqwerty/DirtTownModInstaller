#include "cli.h"
#include "engine.h"
#include "util.h"
#include "version.h"

#include <cstdio>
#include <filesystem>
#include <iostream>

#include <windows.h>

namespace dtinst {

namespace fs = std::filesystem;

namespace {

void WriteOut(const std::string& line) {
    std::string msg = line + "\n";
    HANDLE hOut = GetStdHandle(STD_OUTPUT_HANDLE);
    if (hOut && hOut != INVALID_HANDLE_VALUE) {
        DWORD written = 0;
        WriteFile(hOut, msg.data(), static_cast<DWORD>(msg.size()), &written, nullptr);
    } else {
        std::fwrite(msg.data(), 1, msg.size(), stdout);
        std::fflush(stdout);
    }
}

void PrintUsage() {
    WriteOut(std::string(kAppName) + " v" + kAppVersion + " (author: " + kAuthorName +
             ", SteamID64: " + kAuthorSteamId64 + ", AppID: " + kDirtTownAppIdStr + ")");
    WriteOut("");
    WriteOut("Usage: DirtTownModInstaller.exe --cli <command> [options]");
    WriteOut("Commands:");
    WriteOut("  --status                  Show detected paths and status of all author mods");
    WriteOut("  --install <mod_id>        Install specified mod (with backup & SHA-256 check)");
    WriteOut("  --update <mod_id>         Update specified mod (with backup & SHA-256 check)");
    WriteOut("  --uninstall <mod_id>      Uninstall specified mod (preserving user configs)");
    WriteOut("  --rollback <backup_dir>   Restore files byte-for-byte from a backup directory");
    WriteOut("  --list-backups            List available backups in state directory");
    WriteOut("");
    WriteOut("Options:");
    WriteOut("  --game-dir <path>         Override Dirt Town game folder");
    WriteOut("  --workshop-dir <path>     Override Steam Workshop 5275590 content folder");
    WriteOut("  --profile-dir <path>      Override Dirt Town profile/saves folder");
    WriteOut("  --state-dir <path>        Override installer state & backups folder");
    WriteOut("  --source workshop|github  Select installation source (default: workshop)");
    WriteOut("  --offline                 Skip all network requests (embedded catalog only)");
    WriteOut("  --dry-run                 Simulate operation without writing any files");
    WriteOut("  --allow-foreign           Allow overwriting/removing unrecognized proxy DLLs");
    WriteOut("  --no-save-backup          Skip backing up saves/ and player/ before changes");
    WriteOut("  --restore-saves           Also restore saves/ and player/ during --rollback");
    WriteOut("  --lang ru|en              Select output language");
}

} // namespace

bool HasCliFlag(const std::vector<std::string>& args) {
    for (std::size_t i = 1; i < args.size(); ++i) {
        if (args[i] == "--cli" || args[i] == "--help" || args[i] == "-h") {
            return true;
        }
    }
    return false;
}

int RunCli(const std::vector<std::string>& args) {
    enum class Action { None, Status, Install, Update, Uninstall, Rollback, ListBackups, Help };
    Action action = Action::None;
    std::string targetArg;

    EngineContext ctx;
    ctx.paths = AutoDetectPaths();
    ctx.lang = DetectDefaultLanguage();
    bool restoreSavesOnRollback = false;

    auto requireNext = [&](std::size_t& idx, std::string& val) -> bool {
        if (idx + 1 >= args.size()) {
            WriteOut("Error: missing argument after " + args[idx]);
            return false;
        }
        val = args[++idx];
        return true;
    };

    for (std::size_t i = 1; i < args.size(); ++i) {
        const std::string& a = args[i];
        if (a == "--cli") {
            continue;
        } else if (a == "--help" || a == "-h") {
            action = Action::Help;
        } else if (a == "--status") {
            action = Action::Status;
        } else if (a == "--list-backups") {
            action = Action::ListBackups;
        } else if (a == "--install") {
            action = Action::Install;
            if (!requireNext(i, targetArg)) return 2;
        } else if (a == "--update") {
            action = Action::Update;
            if (!requireNext(i, targetArg)) return 2;
        } else if (a == "--uninstall") {
            action = Action::Uninstall;
            if (!requireNext(i, targetArg)) return 2;
        } else if (a == "--rollback") {
            action = Action::Rollback;
            if (!requireNext(i, targetArg)) return 2;
        } else if (a == "--game-dir") {
            std::string v;
            if (!requireNext(i, v)) return 2;
            ctx.paths.gameDir = fs::path(Utf8ToWide(v));
        } else if (a == "--workshop-dir") {
            std::string v;
            if (!requireNext(i, v)) return 2;
            ctx.paths.workshopDir = fs::path(Utf8ToWide(v));
            ctx.paths.workshopAcf.clear();
        } else if (a == "--profile-dir") {
            std::string v;
            if (!requireNext(i, v)) return 2;
            ctx.paths.profileDir = fs::path(Utf8ToWide(v));
        } else if (a == "--state-dir") {
            std::string v;
            if (!requireNext(i, v)) return 2;
            ctx.paths.stateDir = fs::path(Utf8ToWide(v));
        } else if (a == "--source") {
            std::string v;
            if (!requireNext(i, v)) return 2;
            std::string lv = ToLowerAscii(v);
            if (lv == "workshop") ctx.source = InstallSource::WorkshopLocal;
            else if (lv == "github") ctx.source = InstallSource::GitHubReleases;
            else {
                WriteOut("Error: unknown --source value: " + v + " (expected workshop|github)");
                return 2;
            }
        } else if (a == "--offline") {
            ctx.offline = true;
        } else if (a == "--dry-run") {
            ctx.dryRun = true;
        } else if (a == "--allow-foreign") {
            ctx.allowForeign = true;
        } else if (a == "--no-save-backup") {
            ctx.backupSaves = false;
        } else if (a == "--restore-saves") {
            restoreSavesOnRollback = true;
        } else if (a == "--lang") {
            std::string v;
            if (!requireNext(i, v)) return 2;
            std::string lv = ToLowerAscii(v);
            if (lv == "en") ctx.lang = Lang::En;
            else if (lv == "ru") ctx.lang = Lang::Ru;
            else {
                WriteOut("Error: unknown --lang value: " + v + " (expected ru|en)");
                return 2;
            }
        } else {
            WriteOut("Error: unknown option: " + a);
            return 2;
        }
    }

    if (action == Action::Help || action == Action::None) {
        PrintUsage();
        return (action == Action::Help) ? 0 : 2;
    }

    ctx.onLog = [](const std::string& line) {
        WriteOut("[LOG] " + line);
    };

    ValidatePaths(ctx.paths);

    if (action == Action::ListBackups) {
        auto list = ListBackups(ctx.paths.stateDir);
        WriteOut("Backups (" + std::to_string(list.size()) + "):");
        for (const auto& b : list) {
            WriteOut("  " + b.id + " | " + b.action + " | mod=" + b.modId +
                     " | saved=" + std::to_string(b.savedFiles.size()) +
                     " | saves=" + (b.includesSaves ? "yes" : "no"));
        }
        return 0;
    }

    if (action == Action::Rollback) {
        fs::path bdir(Utf8ToWide(targetArg));
        if (!fs::is_directory(bdir)) {
            bdir = ctx.paths.stateDir / L"backups" / Utf8ToWide(targetArg);
        }
        OperationResult res = RollbackBackup(ctx, bdir, restoreSavesOnRollback);
        WriteOut(res.message);
        return res.success ? 0 : 1;
    }

    std::vector<ModEvaluation> evals;
    std::string err;
    if (!RefreshAll(ctx, evals, err)) {
        WriteOut("Error: " + err);
        return 1;
    }

    if (action == Action::Status) {
        WriteOut(std::string("=== ") + kAppName + " v" + kAppVersion + " ===");
        WriteOut("Author: " + ctx.catalog.authorName + " (SteamID64=" + ctx.catalog.authorSteamId64 +
                 ", AppID=" + std::to_string(ctx.catalog.appId) + ")");
        WriteOut("GameDir:     " + WideToUtf8(ctx.paths.gameDir.wstring()) +
                 (ctx.paths.gameDirValid ? " [OK]" : " [MISSING]"));
        WriteOut("WorkshopDir: " + WideToUtf8(ctx.paths.workshopDir.wstring()) +
                 (ctx.paths.workshopDirValid ? " [OK]" : " [MISSING]") +
                 (ctx.paths.workshopAcfFound ? " [ACF OK]" : " [NO ACF]"));
        WriteOut("ProfileDir:  " + WideToUtf8(ctx.paths.profileDir.wstring()) +
                 (ctx.paths.profileDirValid ? " [OK]" : " [MISSING]"));
        WriteOut("StateDir:    " + WideToUtf8(ctx.paths.stateDir.wstring()));
        WriteOut("Mods (" + std::to_string(evals.size()) + "):");
        for (const auto& ev : evals) {
            const std::string& name = (ctx.lang == Lang::Ru) ? ev.spec.nameRu : ev.spec.nameEn;
            WriteOut("  - " + ev.spec.id + " | " + name +
                     " | type=" + InstallTypeToString(ev.spec.installType) +
                     " | wid=" + (ev.spec.HasWorkshopId() ? ev.spec.workshopId : "none") +
                     " | status=" + FormatModStatus(ev.status, ctx.lang));
            for (const auto& w : ev.warnings) {
                WriteOut("      WARN: " + w);
            }
        }
        return 0;
    }

    if (action == Action::Install || action == Action::Update) {
        OperationResult res = InstallOrUpdateMod(ctx, targetArg);
        WriteOut(res.message);
        for (const auto& w : res.warnings) WriteOut("WARN: " + w);
        return res.success ? 0 : 1;
    }

    if (action == Action::Uninstall) {
        OperationResult res = UninstallMod(ctx, targetArg);
        WriteOut(res.message);
        return res.success ? 0 : 1;
    }

    return 2;
}

} // namespace dtinst
