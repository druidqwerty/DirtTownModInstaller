#pragma once

#include <string>

namespace dtinst {

enum class Lang { Ru, En };

Lang DetectDefaultLanguage();

struct Strings {
    Lang lang = Lang::Ru;

    // App chrome
    const char* windowTitle;
    const char* headerSubtitle;
    const char* btnLangToggle;
    const char* btnRefresh;

    // Paths panel
    const char* lblGameDir;
    const char* lblWorkshopDir;
    const char* lblProfileDir;
    const char* lblSource;
    const char* btnBrowse;
    const char* srcWorkshop;
    const char* srcGitHub;
    const char* pathOk;
    const char* pathMissing;
    const char* pathNotFound;

    // ListView columns
    const char* colMod;
    const char* colType;
    const char* colWorkshop;
    const char* colInGame;
    const char* colAvailable;
    const char* colStatus;

    // Install types
    const char* typeGameRoot;
    const char* typeGameRootDir;
    const char* typeNativeWorkshop;
    const char* typeSelfTool;
    const char* typeDiscovered;

    // Status labels
    const char* stInstalledOk;
    const char* stInstalledStaleWs;
    const char* stUpdateAvailable;
    const char* stReadyToInstall;
    const char* stManagedBySteam;
    const char* stInstalledLocal;
    const char* stNotSubscribed;
    const char* stConflictForeign;
    const char* stDiscoveredAuthor;
    const char* stSelfUpToDate;
    const char* stSelfUpdateAvail;

    // Actions
    const char* btnInstallUpdate;
    const char* btnUninstall;
    const char* btnSubscribe;
    const char* btnAllAuthorMods;
    const char* btnRollback;
    const char* chkBackupSaves;

    // Details & log headers
    const char* grpDetails;
    const char* grpLog;
    const char* detailsSelectHint;

    // File status
    const char* fileOk;
    const char* fileDiff;
    const char* fileMissing;
    const char* fileForeign;
    const char* fileModifiedUser;

    // Dialogs & prompts
    const char* dlgRollbackTitle;
    const char* dlgRollbackRestore;
    const char* dlgRollbackRestoreSaves;
    const char* dlgRollbackClose;
    const char* dlgRollbackEmpty;
    const char* msgNoSelection;
    const char* msgGameRunning;
    const char* msgConfirmUninstall;
    const char* msgConfirmForeign;
    const char* msgConfirmRollback;
    const char* msgDoneOk;
    const char* msgDoneWithErrors;
    const char* msgBusyWait;
    const char* msgNoWorkshopId;
};

const Strings& GetStrings(Lang lang);

} // namespace dtinst
