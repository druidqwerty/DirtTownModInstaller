#include "gui.h"

#include "engine.h"
#include "i18n.h"
#include "util.h"
#include "version.h"

#include <algorithm>
#include <atomic>
#include <filesystem>
#include <memory>
#include <mutex>
#include <sstream>
#include <string>
#include <thread>
#include <vector>

#include <windows.h>
#include <commctrl.h>
#include <objbase.h>
#include <shobjidl.h>
#include <uxtheme.h>

namespace dtinst {

namespace fs = std::filesystem;

namespace {

constexpr UINT WM_APP_LOG = WM_APP + 10;
constexpr UINT WM_APP_PROGRESS = WM_APP + 11;
constexpr UINT WM_APP_REFRESH_DONE = WM_APP + 12;
constexpr UINT WM_APP_OP_DONE = WM_APP + 13;

enum ControlId : int {
    IDC_TITLE = 1001,
    IDC_SUBTITLE = 1002,
    IDC_BTN_LANG = 1003,
    IDC_BTN_REFRESH = 1004,

    IDC_LBL_GAMEDIR = 1010,
    IDC_EDT_GAMEDIR = 1011,
    IDC_BADGE_GAMEDIR = 1012,
    IDC_BTN_BROWSE_GAME = 1013,

    IDC_LBL_WSDIR = 1020,
    IDC_EDT_WSDIR = 1021,
    IDC_BADGE_WSDIR = 1022,
    IDC_BTN_BROWSE_WS = 1023,

    IDC_LBL_PROFDIR = 1030,
    IDC_EDT_PROFDIR = 1031,
    IDC_BADGE_PROFDIR = 1032,
    IDC_BTN_BROWSE_PROF = 1033,

    IDC_LBL_SOURCE = 1040,
    IDC_CMB_SOURCE = 1041,

    IDC_LIST_MODS = 1050,

    IDC_BTN_INSTALL = 1060,
    IDC_BTN_UNINSTALL = 1061,
    IDC_BTN_SUBSCRIBE = 1062,
    IDC_BTN_AUTHOR_ALL = 1063,
    IDC_BTN_ROLLBACK = 1064,
    IDC_CHK_BACKUP_SAVES = 1065,

    IDC_PROGRESS = 1070,
    IDC_LBL_STAGE = 1071,

    IDC_GRP_DETAILS = 1080,
    IDC_EDT_DETAILS = 1081,
    IDC_GRP_LOG = 1082,
    IDC_EDT_LOG = 1083,

    // Rollback dialog controls
    IDC_RB_LIST = 2001,
    IDC_RB_CHK_SAVES = 2002,
    IDC_RB_BTN_RESTORE = 2003,
    IDC_RB_BTN_CLOSE = 2004
};

struct ProgressPayload {
    int percent = 0;
    std::string stage;
};

struct RefreshDonePayload {
    bool ok = false;
    std::string error;
    EngineContext updatedCtx;
    std::vector<ModEvaluation> evals;
};

struct OpDonePayload {
    bool allOk = true;
    bool hadForeignBlocked = false;
    std::vector<std::string> foreignBlockedIds;
    std::string summary;
    EngineContext updatedCtx;
    std::vector<ModEvaluation> evals;
};

UINT GetWindowDpiSafe(HWND hwnd) {
    HMODULE hUser32 = GetModuleHandleW(L"user32.dll");
    if (hUser32) {
        using GetDpiFn = UINT(WINAPI*)(HWND);
        auto fn = reinterpret_cast<GetDpiFn>(GetProcAddress(hUser32, "GetDpiForWindow"));
        if (fn && hwnd) {
            UINT d = fn(hwnd);
            if (d >= 96) return d;
        }
    }
    HDC hdc = GetDC(hwnd);
    UINT d = hdc ? static_cast<UINT>(GetDeviceCaps(hdc, LOGPIXELSX)) : 96;
    if (hdc) ReleaseDC(hwnd, hdc);
    return d >= 96 ? d : 96;
}

HFONT CreateUiFont(UINT dpi, int ptSize, bool bold, const wchar_t* face = L"Segoe UI") {
    LOGFONTW lf{};
    lf.lfHeight = -MulDiv(ptSize, static_cast<int>(dpi), 72);
    lf.lfWeight = bold ? FW_SEMIBOLD : FW_NORMAL;
    lf.lfQuality = CLEARTYPE_QUALITY;
    wcsncpy_s(lf.lfFaceName, face, _TRUNCATE);
    return CreateFontIndirectW(&lf);
}

bool BrowseForFolder(HWND owner, const std::wstring& title, const fs::path& initialDir, fs::path& outPath) {
    IFileOpenDialog* dlg = nullptr;
    HRESULT hr = CoCreateInstance(CLSID_FileOpenDialog, nullptr, CLSCTX_INPROC_SERVER, IID_PPV_ARGS(&dlg));
    if (FAILED(hr) || !dlg) return false;

    DWORD opts = 0;
    dlg->GetOptions(&opts);
    dlg->SetOptions(opts | FOS_PICKFOLDERS | FOS_FORCEFILESYSTEM | FOS_PATHMUSTEXIST);
    dlg->SetTitle(title.c_str());

    if (!initialDir.empty()) {
        IShellItem* initItem = nullptr;
        if (SUCCEEDED(SHCreateItemFromParsingName(initialDir.c_str(), nullptr, IID_PPV_ARGS(&initItem))) && initItem) {
            dlg->SetFolder(initItem);
            initItem->Release();
        }
    }

    bool ok = false;
    if (SUCCEEDED(dlg->Show(owner))) {
        IShellItem* item = nullptr;
        if (SUCCEEDED(dlg->GetResult(&item)) && item) {
            PWSTR pszPath = nullptr;
            if (SUCCEEDED(item->GetDisplayName(SIGDN_FILESYSPATH, &pszPath)) && pszPath) {
                outPath = fs::path(pszPath);
                CoTaskMemFree(pszPath);
                ok = true;
            }
            item->Release();
        }
    }
    dlg->Release();
    return ok;
}

struct RollbackDialogState {
    Lang lang = Lang::Ru;
    UINT dpi = 96;
    HFONT font = nullptr;
    std::vector<BackupManifest> backups;
    bool accepted = false;
    fs::path selectedBackupDir;
    bool restoreSaves = true;

    HWND hList = nullptr;
    HWND hChkSaves = nullptr;
    HWND hBtnRestore = nullptr;
    HWND hBtnClose = nullptr;
};

int ScalePx(int px, UINT dpi) {
    return MulDiv(px, static_cast<int>(dpi), 96);
}

LRESULT CALLBACK RollbackWndProc(HWND hwnd, UINT msg, WPARAM wParam, LPARAM lParam) {
    auto* st = reinterpret_cast<RollbackDialogState*>(GetWindowLongPtrW(hwnd, GWLP_USERDATA));

    switch (msg) {
        case WM_CREATE: {
            auto* cs = reinterpret_cast<CREATESTRUCTW*>(lParam);
            st = reinterpret_cast<RollbackDialogState*>(cs->lpCreateParams);
            SetWindowLongPtrW(hwnd, GWLP_USERDATA, reinterpret_cast<LONG_PTR>(st));
            st->dpi = GetWindowDpiSafe(hwnd);
            st->font = CreateUiFont(st->dpi, 9, false);
            const auto& s = GetStrings(st->lang);

            auto S = [&](int px) { return ScalePx(px, st->dpi); };

            st->hList = CreateWindowExW(
                WS_EX_CLIENTEDGE, WC_LISTVIEWW, L"",
                WS_CHILD | WS_VISIBLE | LVS_REPORT | LVS_SINGLESEL | LVS_SHOWSELALWAYS,
                S(12), S(12), S(656), S(280), hwnd, reinterpret_cast<HMENU>(IDC_RB_LIST), nullptr, nullptr);
            ListView_SetExtendedListViewStyle(st->hList, LVS_EX_FULLROWSELECT | LVS_EX_GRIDLINES | LVS_EX_DOUBLEBUFFER);
            SendMessageW(st->hList, WM_SETFONT, reinterpret_cast<WPARAM>(st->font), TRUE);

            auto addCol = [&](int idx, const wchar_t* text, int w) {
                LVCOLUMNW col{};
                col.mask = LVCF_TEXT | LVCF_WIDTH | LVCF_SUBITEM;
                col.pszText = const_cast<LPWSTR>(text);
                col.cx = S(w);
                col.iSubItem = idx;
                ListView_InsertColumn(st->hList, idx, &col);
            };

            if (st->lang == Lang::Ru) {
                addCol(0, L"Резервная копия", 220);
                addCol(1, L"Операция", 85);
                addCol(2, L"Мод", 145);
                addCol(3, L"Файлов", 70);
                addCol(4, L"Сейвы", 90);
            } else {
                addCol(0, L"Backup ID", 220);
                addCol(1, L"Action", 85);
                addCol(2, L"Mod", 145);
                addCol(3, L"Files", 70);
                addCol(4, L"Saves", 90);
            }

            for (int i = 0; i < static_cast<int>(st->backups.size()); ++i) {
                const auto& b = st->backups[static_cast<std::size_t>(i)];
                std::wstring idW = Utf8ToWide(b.id);
                LVITEMW item{};
                item.mask = LVIF_TEXT;
                item.iItem = i;
                item.pszText = idW.data();
                ListView_InsertItem(st->hList, &item);

                std::wstring actW = Utf8ToWide(b.action);
                std::wstring modW = Utf8ToWide(b.modId);
                std::wstring cntW = std::to_wstring(b.savedFiles.size());
                std::wstring savW = b.includesSaves ? (st->lang == Lang::Ru ? L"Да" : L"Yes")
                                                    : (st->lang == Lang::Ru ? L"Нет" : L"No");
                ListView_SetItemText(st->hList, i, 1, actW.data());
                ListView_SetItemText(st->hList, i, 2, modW.data());
                ListView_SetItemText(st->hList, i, 3, cntW.data());
                ListView_SetItemText(st->hList, i, 4, savW.data());
            }
            if (!st->backups.empty()) {
                ListView_SetItemState(st->hList, 0, LVIS_SELECTED | LVIS_FOCUSED, LVIS_SELECTED | LVIS_FOCUSED);
            }

            st->hChkSaves = CreateWindowExW(
                0, L"BUTTON", Utf8ToWide(s.dlgRollbackRestoreSaves).c_str(),
                WS_CHILD | WS_VISIBLE | BS_AUTOCHECKBOX,
                S(12), S(304), S(420), S(24), hwnd, reinterpret_cast<HMENU>(IDC_RB_CHK_SAVES), nullptr, nullptr);
            SendMessageW(st->hChkSaves, WM_SETFONT, reinterpret_cast<WPARAM>(st->font), TRUE);
            SendMessageW(st->hChkSaves, BM_SETCHECK, BST_CHECKED, 0);

            st->hBtnRestore = CreateWindowExW(
                0, L"BUTTON", Utf8ToWide(s.dlgRollbackRestore).c_str(),
                WS_CHILD | WS_VISIBLE | BS_DEFPUSHBUTTON,
                S(12), S(340), S(250), S(32), hwnd, reinterpret_cast<HMENU>(IDC_RB_BTN_RESTORE), nullptr, nullptr);
            SendMessageW(st->hBtnRestore, WM_SETFONT, reinterpret_cast<WPARAM>(st->font), TRUE);
            EnableWindow(st->hBtnRestore, !st->backups.empty());

            st->hBtnClose = CreateWindowExW(
                0, L"BUTTON", Utf8ToWide(s.dlgRollbackClose).c_str(),
                WS_CHILD | WS_VISIBLE | BS_PUSHBUTTON,
                S(548), S(340), S(120), S(32), hwnd, reinterpret_cast<HMENU>(IDC_RB_BTN_CLOSE), nullptr, nullptr);
            SendMessageW(st->hBtnClose, WM_SETFONT, reinterpret_cast<WPARAM>(st->font), TRUE);
            return 0;
        }
        case WM_COMMAND: {
            if (!st) break;
            int id = LOWORD(wParam);
            if (id == IDC_RB_BTN_RESTORE) {
                int sel = ListView_GetNextItem(st->hList, -1, LVNI_SELECTED);
                if (sel >= 0 && sel < static_cast<int>(st->backups.size())) {
                    const auto& s = GetStrings(st->lang);
                    if (MessageBoxW(hwnd, Utf8ToWide(s.msgConfirmRollback).c_str(),
                                    Utf8ToWide(s.dlgRollbackTitle).c_str(),
                                    MB_YESNO | MB_ICONQUESTION) == IDYES) {
                        st->selectedBackupDir = st->backups[static_cast<std::size_t>(sel)].backupDir;
                        st->restoreSaves = (SendMessageW(st->hChkSaves, BM_GETCHECK, 0, 0) == BST_CHECKED);
                        st->accepted = true;
                        DestroyWindow(hwnd);
                    }
                }
                return 0;
            }
            if (id == IDC_RB_BTN_CLOSE || id == IDCANCEL) {
                DestroyWindow(hwnd);
                return 0;
            }
            break;
        }
        case WM_CLOSE:
            DestroyWindow(hwnd);
            return 0;
        case WM_DESTROY:
            if (st && st->font) {
                DeleteObject(st->font);
                st->font = nullptr;
            }
            return 0;
    }
    return DefWindowProcW(hwnd, msg, wParam, lParam);
}

bool ShowRollbackDialog(HWND owner, HINSTANCE hInst, Lang lang, const std::vector<BackupManifest>& backups,
                        fs::path& outBackupDir, bool& outRestoreSaves) {
    const auto& s = GetStrings(lang);
    if (backups.empty()) {
        MessageBoxW(owner, Utf8ToWide(s.dlgRollbackEmpty).c_str(), Utf8ToWide(s.dlgRollbackTitle).c_str(),
                    MB_OK | MB_ICONINFORMATION);
        return false;
    }

    static bool registered = false;
    if (!registered) {
        WNDCLASSEXW wc{};
        wc.cbSize = sizeof(wc);
        wc.lpfnWndProc = RollbackWndProc;
        wc.hInstance = hInst;
        wc.hCursor = LoadCursorW(nullptr, IDC_ARROW);
        wc.hbrBackground = reinterpret_cast<HBRUSH>(COLOR_BTNFACE + 1);
        wc.lpszClassName = L"DirtTownModInstallerRollbackDlg";
        RegisterClassExW(&wc);
        registered = true;
    }

    RollbackDialogState st;
    st.lang = lang;
    st.backups = backups;

    UINT dpi = GetWindowDpiSafe(owner);
    int dlgW = ScalePx(700, dpi);
    int dlgH = ScalePx(425, dpi);

    RECT rcOwner{};
    GetWindowRect(owner, &rcOwner);
    int x = rcOwner.left + ((rcOwner.right - rcOwner.left) - dlgW) / 2;
    int y = rcOwner.top + ((rcOwner.bottom - rcOwner.top) - dlgH) / 2;

    HWND hDlg = CreateWindowExW(
        WS_EX_DLGMODALFRAME,
        L"DirtTownModInstallerRollbackDlg",
        Utf8ToWide(s.dlgRollbackTitle).c_str(),
        WS_POPUP | WS_CAPTION | WS_SYSMENU | WS_VISIBLE,
        x, y, dlgW, dlgH, owner, nullptr, hInst, &st);
    if (!hDlg) return false;

    EnableWindow(owner, FALSE);
    MSG msg{};
    while (IsWindow(hDlg) && GetMessageW(&msg, nullptr, 0, 0) > 0) {
        if (!IsDialogMessageW(hDlg, &msg)) {
            TranslateMessage(&msg);
            DispatchMessageW(&msg);
        }
    }
    EnableWindow(owner, TRUE);
    SetForegroundWindow(owner);

    if (st.accepted) {
        outBackupDir = st.selectedBackupDir;
        outRestoreSaves = st.restoreSaves;
        return true;
    }
    return false;
}

class MainWindow {
public:
    explicit MainWindow(HINSTANCE hInst) : hInst_(hInst) {
        ctx_.lang = DetectDefaultLanguage();
        ctx_.paths = AutoDetectPaths();
    }

    ~MainWindow() {
        JoinWorker();
        DestroyFonts();
    }

    int Run(int nCmdShow) {
        WNDCLASSEXW wc{};
        wc.cbSize = sizeof(wc);
        wc.lpfnWndProc = StaticWndProc;
        wc.hInstance = hInst_;
        wc.hCursor = LoadCursorW(nullptr, IDC_ARROW);
        wc.hIcon = LoadIconW(nullptr, IDI_APPLICATION);
        wc.hbrBackground = reinterpret_cast<HBRUSH>(COLOR_WINDOW + 1);
        wc.lpszClassName = L"DirtTownModInstallerMainWnd";
        if (!RegisterClassExW(&wc)) return 1;

        const auto& s = GetStrings(ctx_.lang);
        RECT workArea{};
        SystemParametersInfoW(SPI_GETWORKAREA, 0, &workArea, 0);
        int initW = std::min<int>(1120, static_cast<int>(workArea.right - workArea.left) - 40);
        int initH = std::min<int>(760, static_cast<int>(workArea.bottom - workArea.top) - 40);
        int posX = workArea.left + ((workArea.right - workArea.left) - initW) / 2;
        int posY = workArea.top + ((workArea.bottom - workArea.top) - initH) / 2;

        hwnd_ = CreateWindowExW(
            0, wc.lpszClassName, Utf8ToWide(s.windowTitle).c_str(),
            WS_OVERLAPPEDWINDOW | WS_CLIPCHILDREN,
            posX, posY, initW, initH, nullptr, nullptr, hInst_, this);
        if (!hwnd_) return 1;

        ShowWindow(hwnd_, nCmdShow);
        UpdateWindow(hwnd_);

        StartRefreshAsync();

        MSG msg{};
        while (GetMessageW(&msg, nullptr, 0, 0) > 0) {
            if (!IsDialogMessageW(hwnd_, &msg)) {
                TranslateMessage(&msg);
                DispatchMessageW(&msg);
            }
        }
        return static_cast<int>(msg.wParam);
    }

private:
    static LRESULT CALLBACK StaticWndProc(HWND hwnd, UINT msg, WPARAM wParam, LPARAM lParam) {
        MainWindow* self = nullptr;
        if (msg == WM_NCCREATE) {
            auto* cs = reinterpret_cast<CREATESTRUCTW*>(lParam);
            self = reinterpret_cast<MainWindow*>(cs->lpCreateParams);
            self->hwnd_ = hwnd;
            SetWindowLongPtrW(hwnd, GWLP_USERDATA, reinterpret_cast<LONG_PTR>(self));
        } else {
            self = reinterpret_cast<MainWindow*>(GetWindowLongPtrW(hwnd, GWLP_USERDATA));
        }
        if (self) return self->HandleMessage(msg, wParam, lParam);
        return DefWindowProcW(hwnd, msg, wParam, lParam);
    }

    int S(int px) const { return ScalePx(px, dpi_); }

    void RecreateFonts() {
        DestroyFonts();
        fontTitle_ = CreateUiFont(dpi_, 13, true);
        fontUi_ = CreateUiFont(dpi_, 9, false);
        fontBold_ = CreateUiFont(dpi_, 9, true);
        fontMono_ = CreateUiFont(dpi_, 9, false, L"Consolas");
    }

    void DestroyFonts() {
        auto del = [](HFONT& f) {
            if (f) {
                DeleteObject(f);
                f = nullptr;
            }
        };
        del(fontTitle_);
        del(fontUi_);
        del(fontBold_);
        del(fontMono_);
    }

    void ApplyFonts() {
        SendMessageW(hTitle_, WM_SETFONT, reinterpret_cast<WPARAM>(fontTitle_), TRUE);
        SendMessageW(hSubtitle_, WM_SETFONT, reinterpret_cast<WPARAM>(fontUi_), TRUE);
        SendMessageW(hBtnLang_, WM_SETFONT, reinterpret_cast<WPARAM>(fontUi_), TRUE);
        SendMessageW(hBtnRefresh_, WM_SETFONT, reinterpret_cast<WPARAM>(fontBold_), TRUE);

        HWND uiCtrls[] = {
            hLblGame_, hEdtGame_, hBadgeGame_, hBtnBrowseGame_,
            hLblWs_, hEdtWs_, hBadgeWs_, hBtnBrowseWs_,
            hLblProf_, hEdtProf_, hBadgeProf_, hBtnBrowseProf_,
            hLblSource_, hCmbSource_, hList_,
            hBtnInstall_, hBtnUninstall_, hBtnSubscribe_, hBtnAuthorAll_, hBtnRollback_,
            hChkBackupSaves_, hLblStage_, hGrpDetails_, hGrpLog_
        };
        for (HWND c : uiCtrls) {
            if (c) SendMessageW(c, WM_SETFONT, reinterpret_cast<WPARAM>(fontUi_), TRUE);
        }
        SendMessageW(hBtnInstall_, WM_SETFONT, reinterpret_cast<WPARAM>(fontBold_), TRUE);
        SendMessageW(hEdtDetails_, WM_SETFONT, reinterpret_cast<WPARAM>(fontMono_), TRUE);
        SendMessageW(hEdtLog_, WM_SETFONT, reinterpret_cast<WPARAM>(fontMono_), TRUE);
    }

    void CreateControls() {
        dpi_ = GetWindowDpiSafe(hwnd_);
        RecreateFonts();

        auto mk = [&](DWORD ex, const wchar_t* cls, const wchar_t* txt, DWORD style, int id) {
            return CreateWindowExW(ex, cls, txt, style | WS_CHILD | WS_VISIBLE,
                                   0, 0, 10, 10, hwnd_, reinterpret_cast<HMENU>(static_cast<INT_PTR>(id)), hInst_, nullptr);
        };

        hTitle_ = mk(0, L"STATIC", L"", SS_LEFT | SS_NOPREFIX, IDC_TITLE);
        hSubtitle_ = mk(0, L"STATIC", L"", SS_LEFT | SS_NOPREFIX, IDC_SUBTITLE);
        hBtnLang_ = mk(0, L"BUTTON", L"", BS_PUSHBUTTON | WS_TABSTOP, IDC_BTN_LANG);
        hBtnRefresh_ = mk(0, L"BUTTON", L"", BS_PUSHBUTTON | WS_TABSTOP, IDC_BTN_REFRESH);

        hLblGame_ = mk(0, L"STATIC", L"", SS_LEFT | SS_CENTERIMAGE, IDC_LBL_GAMEDIR);
        hEdtGame_ = mk(WS_EX_CLIENTEDGE, L"EDIT", L"", ES_AUTOHSCROLL | ES_READONLY, IDC_EDT_GAMEDIR);
        hBadgeGame_ = mk(0, L"STATIC", L"", SS_CENTER | SS_CENTERIMAGE, IDC_BADGE_GAMEDIR);
        hBtnBrowseGame_ = mk(0, L"BUTTON", L"", BS_PUSHBUTTON | WS_TABSTOP, IDC_BTN_BROWSE_GAME);

        hLblWs_ = mk(0, L"STATIC", L"", SS_LEFT | SS_CENTERIMAGE, IDC_LBL_WSDIR);
        hEdtWs_ = mk(WS_EX_CLIENTEDGE, L"EDIT", L"", ES_AUTOHSCROLL | ES_READONLY, IDC_EDT_WSDIR);
        hBadgeWs_ = mk(0, L"STATIC", L"", SS_CENTER | SS_CENTERIMAGE, IDC_BADGE_WSDIR);
        hBtnBrowseWs_ = mk(0, L"BUTTON", L"", BS_PUSHBUTTON | WS_TABSTOP, IDC_BTN_BROWSE_WS);

        hLblProf_ = mk(0, L"STATIC", L"", SS_LEFT | SS_CENTERIMAGE, IDC_LBL_PROFDIR);
        hEdtProf_ = mk(WS_EX_CLIENTEDGE, L"EDIT", L"", ES_AUTOHSCROLL | ES_READONLY, IDC_EDT_PROFDIR);
        hBadgeProf_ = mk(0, L"STATIC", L"", SS_CENTER | SS_CENTERIMAGE, IDC_BADGE_PROFDIR);
        hBtnBrowseProf_ = mk(0, L"BUTTON", L"", BS_PUSHBUTTON | WS_TABSTOP, IDC_BTN_BROWSE_PROF);

        hLblSource_ = mk(0, L"STATIC", L"", SS_LEFT | SS_CENTERIMAGE, IDC_LBL_SOURCE);
        hCmbSource_ = mk(0, L"COMBOBOX", L"", CBS_DROPDOWNLIST | WS_VSCROLL | WS_TABSTOP, IDC_CMB_SOURCE);

        hList_ = mk(WS_EX_CLIENTEDGE, WC_LISTVIEWW, L"",
                    LVS_REPORT | LVS_SHOWSELALWAYS | LVS_SINGLESEL | WS_TABSTOP, IDC_LIST_MODS);
        ListView_SetExtendedListViewStyle(
            hList_, LVS_EX_CHECKBOXES | LVS_EX_FULLROWSELECT | LVS_EX_DOUBLEBUFFER | LVS_EX_GRIDLINES);
        SetWindowTheme(hList_, L"Explorer", nullptr);

        for (int i = 0; i < 6; ++i) {
            LVCOLUMNW col{};
            col.mask = LVCF_TEXT | LVCF_WIDTH | LVCF_SUBITEM;
            col.pszText = const_cast<LPWSTR>(L"");
            col.cx = S(120);
            col.iSubItem = i;
            ListView_InsertColumn(hList_, i, &col);
        }

        hBtnInstall_ = mk(0, L"BUTTON", L"", BS_DEFPUSHBUTTON | WS_TABSTOP, IDC_BTN_INSTALL);
        hBtnUninstall_ = mk(0, L"BUTTON", L"", BS_PUSHBUTTON | WS_TABSTOP, IDC_BTN_UNINSTALL);
        hBtnSubscribe_ = mk(0, L"BUTTON", L"", BS_PUSHBUTTON | WS_TABSTOP, IDC_BTN_SUBSCRIBE);
        hBtnAuthorAll_ = mk(0, L"BUTTON", L"", BS_PUSHBUTTON | WS_TABSTOP, IDC_BTN_AUTHOR_ALL);
        hBtnRollback_ = mk(0, L"BUTTON", L"", BS_PUSHBUTTON | WS_TABSTOP, IDC_BTN_ROLLBACK);
        hChkBackupSaves_ = mk(0, L"BUTTON", L"", BS_AUTOCHECKBOX | WS_TABSTOP, IDC_CHK_BACKUP_SAVES);
        SendMessageW(hChkBackupSaves_, BM_SETCHECK, BST_CHECKED, 0);

        hProgress_ = mk(0, PROGRESS_CLASSW, L"", PBS_SMOOTH, IDC_PROGRESS);
        SendMessageW(hProgress_, PBM_SETRANGE, 0, MAKELPARAM(0, 100));
        hLblStage_ = mk(0, L"STATIC", L"", SS_LEFT | SS_CENTERIMAGE | SS_ENDELLIPSIS, IDC_LBL_STAGE);

        hGrpDetails_ = mk(0, L"BUTTON", L"", BS_GROUPBOX, IDC_GRP_DETAILS);
        hEdtDetails_ = mk(WS_EX_CLIENTEDGE, L"EDIT", L"",
                          ES_MULTILINE | ES_READONLY | ES_AUTOVSCROLL | WS_VSCROLL, IDC_EDT_DETAILS);

        hGrpLog_ = mk(0, L"BUTTON", L"", BS_GROUPBOX, IDC_GRP_LOG);
        hEdtLog_ = mk(WS_EX_CLIENTEDGE, L"EDIT", L"",
                      ES_MULTILINE | ES_READONLY | ES_AUTOVSCROLL | WS_VSCROLL, IDC_EDT_LOG);

        ApplyFonts();
        ApplyLocalization();
        UpdatePathWidgets();
    }

    void ApplyLocalization() {
        const auto& s = GetStrings(ctx_.lang);
        SetWindowTextW(hwnd_, Utf8ToWide(s.windowTitle).c_str());

        std::string titleText = std::string(kAppName) + "  v" + kAppVersion;
        SetWindowTextW(hTitle_, Utf8ToWide(titleText).c_str());
        SetWindowTextW(hSubtitle_, Utf8ToWide(s.headerSubtitle).c_str());
        SetWindowTextW(hBtnLang_, Utf8ToWide(s.btnLangToggle).c_str());
        SetWindowTextW(hBtnRefresh_, Utf8ToWide(s.btnRefresh).c_str());

        SetWindowTextW(hLblGame_, Utf8ToWide(s.lblGameDir).c_str());
        SetWindowTextW(hLblWs_, Utf8ToWide(s.lblWorkshopDir).c_str());
        SetWindowTextW(hLblProf_, Utf8ToWide(s.lblProfileDir).c_str());
        SetWindowTextW(hLblSource_, Utf8ToWide(s.lblSource).c_str());

        std::wstring browseW = Utf8ToWide(s.btnBrowse);
        SetWindowTextW(hBtnBrowseGame_, browseW.c_str());
        SetWindowTextW(hBtnBrowseWs_, browseW.c_str());
        SetWindowTextW(hBtnBrowseProf_, browseW.c_str());

        int curSrc = (ctx_.source == InstallSource::GitHubReleases) ? 1 : 0;
        SendMessageW(hCmbSource_, CB_RESETCONTENT, 0, 0);
        SendMessageW(hCmbSource_, CB_ADDSTRING, 0, reinterpret_cast<LPARAM>(Utf8ToWide(s.srcWorkshop).c_str()));
        SendMessageW(hCmbSource_, CB_ADDSTRING, 0, reinterpret_cast<LPARAM>(Utf8ToWide(s.srcGitHub).c_str()));
        SendMessageW(hCmbSource_, CB_SETCURSEL, static_cast<WPARAM>(curSrc), 0);

        const char* cols[6] = {s.colMod, s.colType, s.colWorkshop, s.colInGame, s.colAvailable, s.colStatus};
        for (int i = 0; i < 6; ++i) {
            std::wstring wcol = Utf8ToWide(cols[i]);
            LVCOLUMNW col{};
            col.mask = LVCF_TEXT;
            col.pszText = wcol.data();
            ListView_SetColumn(hList_, i, &col);
        }

        SetWindowTextW(hBtnInstall_, Utf8ToWide(s.btnInstallUpdate).c_str());
        SetWindowTextW(hBtnUninstall_, Utf8ToWide(s.btnUninstall).c_str());
        SetWindowTextW(hBtnSubscribe_, Utf8ToWide(s.btnSubscribe).c_str());
        SetWindowTextW(hBtnAuthorAll_, Utf8ToWide(s.btnAllAuthorMods).c_str());
        SetWindowTextW(hBtnRollback_, Utf8ToWide(s.btnRollback).c_str());
        SetWindowTextW(hChkBackupSaves_, Utf8ToWide(s.chkBackupSaves).c_str());
        SetWindowTextW(hGrpDetails_, Utf8ToWide(s.grpDetails).c_str());
        SetWindowTextW(hGrpLog_, Utf8ToWide(s.grpLog).c_str());

        UpdatePathWidgets();
        PopulateListView(false);
        UpdateDetailsPane();
    }

    void UpdatePathWidgets() {
        ValidatePaths(ctx_.paths);
        const auto& s = GetStrings(ctx_.lang);
        SetWindowTextW(hEdtGame_, ctx_.paths.gameDir.wstring().c_str());
        SetWindowTextW(hEdtWs_, ctx_.paths.workshopDir.wstring().c_str());
        SetWindowTextW(hEdtProf_, ctx_.paths.profileDir.wstring().c_str());

        std::string gBadge = ctx_.paths.gameDirValid ? ("dirttown.exe: " + std::string(s.pathOk))
                                                     : ("dirttown.exe: " + std::string(s.pathMissing));
        std::string wBadge = ctx_.paths.workshopAcfFound
                                 ? ("ACF: " + std::string(s.pathOk))
                                 : (ctx_.paths.workshopDirValid ? "5275590: OK" : ("ACF: " + std::string(s.pathMissing)));
        std::string pBadge = ctx_.paths.profileDirValid ? s.pathOk : s.pathNotFound;

        SetWindowTextW(hBadgeGame_, Utf8ToWide(gBadge).c_str());
        SetWindowTextW(hBadgeWs_, Utf8ToWide(wBadge).c_str());
        SetWindowTextW(hBadgeProf_, Utf8ToWide(pBadge).c_str());
    }

    void LayoutControls() {
        RECT rc{};
        GetClientRect(hwnd_, &rc);
        int W = rc.right - rc.left;
        int H = rc.bottom - rc.top;
        if (W < 100 || H < 100) return;

        int pad = S(12);
        int innerW = W - pad * 2;
        int y = S(10);

        // Header
        int btnW = S(108);
        int btnH = S(30);
        MoveWindow(hBtnRefresh_, W - pad - btnW, y + S(4), btnW, btnH, TRUE);
        MoveWindow(hBtnLang_, W - pad - btnW * 2 - S(8), y + S(4), btnW, btnH, TRUE);
        int titleW = std::max(S(200), innerW - btnW * 2 - S(20));
        MoveWindow(hTitle_, pad, y, titleW, S(24), TRUE);
        MoveWindow(hSubtitle_, pad, y + S(25), titleW, S(18), TRUE);
        y += S(50);

        // Paths block (4 rows)
        int lblW = S(178);
        int browseW = S(96);
        int badgeW = S(138);
        int rowH = S(24);
        int rowGap = S(6);
        int editW = std::max(S(160), innerW - lblW - badgeW - browseW - S(20));

        auto placePathRow = [&](HWND lbl, HWND edt, HWND badge, HWND btn) {
            MoveWindow(lbl, pad, y, lblW, rowH, TRUE);
            MoveWindow(edt, pad + lblW + S(4), y, editW, rowH, TRUE);
            MoveWindow(badge, pad + lblW + S(4) + editW + S(6), y, badgeW, rowH, TRUE);
            MoveWindow(btn, W - pad - browseW, y - S(1), browseW, rowH + S(2), TRUE);
            y += rowH + rowGap;
        };
        placePathRow(hLblGame_, hEdtGame_, hBadgeGame_, hBtnBrowseGame_);
        placePathRow(hLblWs_, hEdtWs_, hBadgeWs_, hBtnBrowseWs_);
        placePathRow(hLblProf_, hEdtProf_, hBadgeProf_, hBtnBrowseProf_);

        // Source selector row
        MoveWindow(hLblSource_, pad, y, lblW, rowH, TRUE);
        MoveWindow(hCmbSource_, pad + lblW + S(4), y, std::min(S(420), innerW - lblW - S(4)), S(140), TRUE);
        y += rowH + S(10);

        // Bottom area sizing
        int actionBarH = S(66);
        int bottomPaneH = std::max(S(190), (H - y - actionBarH - pad * 2) * 44 / 100);
        int listH = std::max(S(155), H - y - actionBarH - bottomPaneH - pad * 2);

        MoveWindow(hList_, pad, y, innerW, listH, TRUE);

        // Adjust ListView column widths proportionally
        int lvUsable = std::max(S(600), innerW - S(26));
        int c0 = lvUsable * 23 / 100;
        int c1 = lvUsable * 15 / 100;
        int c2 = lvUsable * 15 / 100;
        int c3 = lvUsable * 11 / 100;
        int c4 = lvUsable * 12 / 100;
        int c5 = lvUsable - (c0 + c1 + c2 + c3 + c4);
        int widths[6] = {c0, c1, c2, c3, c4, c5};
        for (int i = 0; i < 6; ++i) ListView_SetColumnWidth(hList_, i, widths[i]);
        y += listH + S(8);

        // Action buttons row
        int actBtnH = S(30);
        int gap = S(8);
        int wInst = S(235);
        int wUninst = S(145);
        int wSub = S(162);
        int wAll = S(182);
        int wRb = std::max(S(130), innerW - (wInst + wUninst + wSub + wAll + gap * 4));
        int bx = pad;
        MoveWindow(hBtnInstall_, bx, y, wInst, actBtnH, TRUE); bx += wInst + gap;
        MoveWindow(hBtnUninstall_, bx, y, wUninst, actBtnH, TRUE); bx += wUninst + gap;
        MoveWindow(hBtnSubscribe_, bx, y, wSub, actBtnH, TRUE); bx += wSub + gap;
        MoveWindow(hBtnAuthorAll_, bx, y, wAll, actBtnH, TRUE); bx += wAll + gap;
        MoveWindow(hBtnRollback_, bx, y, wRb, actBtnH, TRUE);
        y += actBtnH + S(8);

        // Save backup checkbox + progress bar + stage label
        int chkW = S(270);
        int progW = S(220);
        MoveWindow(hChkBackupSaves_, pad, y, chkW, S(22), TRUE);
        MoveWindow(hProgress_, pad + chkW + S(8), y + S(2), progW, S(18), TRUE);
        int stageX = pad + chkW + S(8) + progW + S(10);
        MoveWindow(hLblStage_, stageX, y, std::max(S(80), W - pad - stageX), S(22), TRUE);
        y += S(28);

        // Details (left 54%) & Log (right 46%)
        int remH = std::max(S(130), H - y - pad);
        int leftW = (innerW - S(10)) * 54 / 100;
        int rightW = innerW - S(10) - leftW;
        int rightX = pad + leftW + S(10);

        MoveWindow(hGrpDetails_, pad, y, leftW, remH, TRUE);
        MoveWindow(hEdtDetails_, pad + S(10), y + S(20), leftW - S(20), remH - S(30), TRUE);

        MoveWindow(hGrpLog_, rightX, y, rightW, remH, TRUE);
        MoveWindow(hEdtLog_, rightX + S(10), y + S(20), rightW - S(20), remH - S(30), TRUE);
    }

    void AppendLog(const std::string& line) {
        std::string stamped = "[" + FormatUnixTime(GetCurrentUnixTime()).substr(11) + "] " + line + "\r\n";
        std::wstring w = Utf8ToWide(stamped);
        int len = GetWindowTextLengthW(hEdtLog_);
        SendMessageW(hEdtLog_, EM_SETSEL, static_cast<WPARAM>(len), static_cast<LPARAM>(len));
        SendMessageW(hEdtLog_, EM_REPLACESEL, FALSE, reinterpret_cast<LPARAM>(w.c_str()));
        SendMessageW(hEdtLog_, EM_SCROLLCARET, 0, 0);
    }

    void SetBusy(bool busy) {
        busy_ = busy;
        BOOL en = busy ? FALSE : TRUE;
        HWND ctrls[] = {
            hBtnRefresh_, hBtnLang_, hBtnBrowseGame_, hBtnBrowseWs_, hBtnBrowseProf_,
            hCmbSource_, hBtnInstall_, hBtnUninstall_, hBtnSubscribe_, hBtnAuthorAll_,
            hBtnRollback_, hChkBackupSaves_
        };
        for (HWND c : ctrls) {
            if (c) EnableWindow(c, en);
        }
    }

    void PopulateListView(bool autoCheckActionable) {
        // Remember previously checked IDs and selected ID if not auto-checking
        std::vector<std::string> prevChecked;
        std::string prevSelected;
        int selIdx = ListView_GetNextItem(hList_, -1, LVNI_SELECTED);
        if (selIdx >= 0 && selIdx < static_cast<int>(evals_.size())) {
            prevSelected = evals_[static_cast<std::size_t>(selIdx)].spec.id;
        }
        if (!autoCheckActionable) {
            int cnt = ListView_GetItemCount(hList_);
            for (int i = 0; i < cnt && i < static_cast<int>(evals_.size()); ++i) {
                if (ListView_GetCheckState(hList_, i)) {
                    prevChecked.push_back(evals_[static_cast<std::size_t>(i)].spec.id);
                }
            }
        }

        SendMessageW(hList_, WM_SETREDRAW, FALSE, 0);
        ListView_DeleteAllItems(hList_);

        int restoreSel = 0;
        for (int i = 0; i < static_cast<int>(evals_.size()); ++i) {
            const auto& ev = evals_[static_cast<std::size_t>(i)];
            const std::string& name = (ctx_.lang == Lang::Ru) ? ev.spec.nameRu : ev.spec.nameEn;
            std::wstring nameW = Utf8ToWide(name);

            LVITEMW item{};
            item.mask = LVIF_TEXT;
            item.iItem = i;
            item.pszText = nameW.data();
            ListView_InsertItem(hList_, &item);

            std::wstring col1 = Utf8ToWide(FormatInstallType(ev.spec.installType, ctx_.lang));
            std::wstring col2 = Utf8ToWide(ev.workshopLabel);
            std::wstring col3 = Utf8ToWide(ev.inGameVersionLabel);
            std::wstring col4 = Utf8ToWide(ev.availableVersionLabel);
            std::wstring col5 = Utf8ToWide(FormatModStatus(ev.status, ctx_.lang));

            ListView_SetItemText(hList_, i, 1, col1.data());
            ListView_SetItemText(hList_, i, 2, col2.data());
            ListView_SetItemText(hList_, i, 3, col3.data());
            ListView_SetItemText(hList_, i, 4, col4.data());
            ListView_SetItemText(hList_, i, 5, col5.data());

            bool shouldCheck = false;
            if (autoCheckActionable) {
                shouldCheck = (ev.status == ModStatusKind::ReadyToInstall ||
                               ev.status == ModStatusKind::UpdateAvailable);
            } else {
                shouldCheck = std::find(prevChecked.begin(), prevChecked.end(), ev.spec.id) != prevChecked.end();
            }
            ListView_SetCheckState(hList_, i, shouldCheck ? TRUE : FALSE);

            if (ev.spec.id == prevSelected) restoreSel = i;
        }

        if (!evals_.empty()) {
            ListView_SetItemState(hList_, restoreSel, LVIS_SELECTED | LVIS_FOCUSED, LVIS_SELECTED | LVIS_FOCUSED);
        }
        SendMessageW(hList_, WM_SETREDRAW, TRUE, 0);
        InvalidateRect(hList_, nullptr, TRUE);
        UpdateDetailsPane();
    }

    void UpdateDetailsPane() {
        const auto& s = GetStrings(ctx_.lang);
        int sel = ListView_GetNextItem(hList_, -1, LVNI_SELECTED);
        if (sel < 0 || sel >= static_cast<int>(evals_.size())) {
            SetWindowTextW(hEdtDetails_, Utf8ToWide(s.detailsSelectHint).c_str());
            return;
        }
        const auto& ev = evals_[static_cast<std::size_t>(sel)];
        std::ostringstream oss;
        oss << ((ctx_.lang == Lang::Ru) ? ev.spec.nameRu : ev.spec.nameEn) << "  [" << ev.spec.id << "]\r\n";
        oss << ((ctx_.lang == Lang::Ru) ? "Статус: " : "Status: ") << FormatModStatus(ev.status, ctx_.lang) << "\r\n";
        if (!ev.spec.githubRepo.empty()) {
            oss << "GitHub: https://github.com/" << ev.spec.githubRepo << "\r\n";
        }
        if (ev.spec.HasWorkshopId()) {
            oss << "Steam Workshop ID: " << ev.spec.workshopId;
            if (ev.steamApiVerified) oss << " (verified author 76561198068633311)";
            oss << "\r\n";
        }
        const std::string& desc = (ctx_.lang == Lang::Ru) ? ev.spec.descriptionRu : ev.spec.descriptionEn;
        if (!desc.empty()) oss << "\r\n" << desc << "\r\n";

        const std::string& notes = (ctx_.lang == Lang::Ru) ? ev.spec.notesRu : ev.spec.notesEn;
        if (!notes.empty()) {
            oss << "\r\n" << ((ctx_.lang == Lang::Ru) ? "Примечания: " : "Notes: ") << notes << "\r\n";
        }

        if (!ev.warnings.empty()) {
            oss << "\r\n";
            for (const auto& w : ev.warnings) {
                oss << "! " << w << "\r\n";
            }
        }

        if (!ev.spec.protectedFiles.empty()) {
            oss << "\r\n" << ((ctx_.lang == Lang::Ru) ? "Защищённые личные файлы: " : "Protected user files: ");
            for (std::size_t i = 0; i < ev.spec.protectedFiles.size(); ++i) {
                if (i > 0) oss << ", ";
                oss << ev.spec.protectedFiles[i];
            }
            oss << "\r\n";
        }

        if (!ev.fileStatuses.empty()) {
            oss << "\r\n" << ((ctx_.lang == Lang::Ru) ? "Состав файлов (" : "Files (")
                << ev.fileStatuses.size() << "):\r\n";
            std::size_t shown = 0;
            for (const auto& f : ev.fileStatuses) {
                if (shown >= 60) {
                    oss << "  ... +" << (ev.fileStatuses.size() - shown)
                        << ((ctx_.lang == Lang::Ru) ? " файлов\r\n" : " more files\r\n");
                    break;
                }
                const char* tag = s.fileMissing;
                switch (f.kind) {
                    case FileCheckKind::Ok: tag = s.fileOk; break;
                    case FileCheckKind::Differs: tag = s.fileDiff; break;
                    case FileCheckKind::Missing: tag = s.fileMissing; break;
                    case FileCheckKind::ForeignConflict: tag = s.fileForeign; break;
                    case FileCheckKind::UserModifiedConfig: tag = s.fileModifiedUser; break;
                }
                oss << "  [" << tag << "] " << f.relPath;
                if (!f.gameSha256.empty()) oss << "  (SHA256: " << f.gameSha256.substr(0, 10) << "...)";
                if (!f.detail.empty()) oss << " — " << f.detail;
                oss << "\r\n";
                ++shown;
            }
        }

        SetWindowTextW(hEdtDetails_, Utf8ToWide(oss.str()).c_str());
    }

    std::vector<std::string> GetCheckedModIds() const {
        std::vector<std::string> ids;
        int cnt = ListView_GetItemCount(hList_);
        for (int i = 0; i < cnt && i < static_cast<int>(evals_.size()); ++i) {
            if (ListView_GetCheckState(hList_, i)) {
                ids.push_back(evals_[static_cast<std::size_t>(i)].spec.id);
            }
        }
        return ids;
    }

    void JoinWorker() {
        if (worker_.joinable()) worker_.join();
    }

    void PostLogFromWorker(const std::string& msg) {
        auto* p = new std::string(msg);
        if (!PostMessageW(hwnd_, WM_APP_LOG, 0, reinterpret_cast<LPARAM>(p))) delete p;
    }

    void PostProgressFromWorker(int pct, const std::string& stage) {
        auto* p = new ProgressPayload{pct, stage};
        if (!PostMessageW(hwnd_, WM_APP_PROGRESS, 0, reinterpret_cast<LPARAM>(p))) delete p;
    }

    void StartRefreshAsync() {
        if (busy_) return;
        JoinWorker();
        SetBusy(true);
        EngineContext snap = ctx_;
        snap.onLog = [this](const std::string& m) { PostLogFromWorker(m); };
        snap.onProgress = [this](int p, const std::string& st) { PostProgressFromWorker(p, st); };

        worker_ = std::thread([this, snap = std::move(snap)]() mutable {
            auto* res = new RefreshDonePayload();
            res->ok = RefreshAll(snap, res->evals, res->error);
            snap.onLog = nullptr;
            snap.onProgress = nullptr;
            res->updatedCtx = std::move(snap);
            if (!PostMessageW(hwnd_, WM_APP_REFRESH_DONE, 0, reinterpret_cast<LPARAM>(res))) {
                delete res;
            }
        });
    }

    void StartBatchOpAsync(bool isUninstall, const std::vector<std::string>& modIds, bool allowForeignOverride) {
        if (busy_ || modIds.empty()) return;

        std::string running;
        if (AreGameProcessesRunning(running)) {
            const auto& s = GetStrings(ctx_.lang);
            MessageBoxW(hwnd_, Utf8ToWide(s.msgGameRunning).c_str(), Utf8ToWide(s.windowTitle).c_str(),
                        MB_OK | MB_ICONWARNING);
            return;
        }

        JoinWorker();
        SetBusy(true);

        EngineContext snap = ctx_;
        snap.backupSaves = (SendMessageW(hChkBackupSaves_, BM_GETCHECK, 0, 0) == BST_CHECKED);
        snap.allowForeign = allowForeignOverride;
        snap.onLog = [this](const std::string& m) { PostLogFromWorker(m); };
        snap.onProgress = [this](int p, const std::string& st) { PostProgressFromWorker(p, st); };

        worker_ = std::thread([this, snap = std::move(snap), isUninstall, modIds]() mutable {
            auto* res = new OpDonePayload();
            for (std::size_t idx = 0; idx < modIds.size(); ++idx) {
                const auto& mid = modIds[idx];
                OperationResult op = isUninstall ? UninstallMod(snap, mid) : InstallOrUpdateMod(snap, mid);
                if (op.foreignBlocked) {
                    res->hadForeignBlocked = true;
                    res->foreignBlockedIds.push_back(mid);
                    res->allOk = false;
                } else if (!op.success) {
                    res->allOk = false;
                    PostLogFromWorker("ERROR (" + mid + "): " + op.message);
                }
                for (const auto& w : op.warnings) {
                    PostLogFromWorker("WARN (" + mid + "): " + w);
                }
            }
            EvaluateAllMods(snap, res->evals);
            PostProgressFromWorker(100, snap.lang == Lang::Ru ? "Завершено." : "Done.");
            snap.onLog = nullptr;
            snap.onProgress = nullptr;
            res->updatedCtx = std::move(snap);
            if (!PostMessageW(hwnd_, WM_APP_OP_DONE, isUninstall ? 1 : 0, reinterpret_cast<LPARAM>(res))) {
                delete res;
            }
        });
    }

    void StartRollbackAsync(const fs::path& backupDir, bool restoreSaves) {
        if (busy_) return;
        std::string running;
        if (AreGameProcessesRunning(running)) {
            const auto& s = GetStrings(ctx_.lang);
            MessageBoxW(hwnd_, Utf8ToWide(s.msgGameRunning).c_str(), Utf8ToWide(s.windowTitle).c_str(),
                        MB_OK | MB_ICONWARNING);
            return;
        }

        JoinWorker();
        SetBusy(true);

        EngineContext snap = ctx_;
        snap.onLog = [this](const std::string& m) { PostLogFromWorker(m); };
        snap.onProgress = [this](int p, const std::string& st) { PostProgressFromWorker(p, st); };

        worker_ = std::thread([this, snap = std::move(snap), backupDir, restoreSaves]() mutable {
            auto* res = new OpDonePayload();
            PostProgressFromWorker(20, snap.lang == Lang::Ru ? "Проверка и восстановление бэкапа..." : "Verifying & restoring backup...");
            OperationResult op = RollbackBackup(snap, backupDir, restoreSaves);
            res->allOk = op.success;
            if (!op.success) PostLogFromWorker("ERROR (rollback): " + op.message);
            EvaluateAllMods(snap, res->evals);
            PostProgressFromWorker(100, snap.lang == Lang::Ru ? "Откат завершён." : "Rollback finished.");
            snap.onLog = nullptr;
            snap.onProgress = nullptr;
            res->updatedCtx = std::move(snap);
            if (!PostMessageW(hwnd_, WM_APP_OP_DONE, 2, reinterpret_cast<LPARAM>(res))) {
                delete res;
            }
        });
    }

    void HandleSubscribeSelected() {
        const auto& s = GetStrings(ctx_.lang);
        int sel = ListView_GetNextItem(hList_, -1, LVNI_SELECTED);
        if (sel < 0 || sel >= static_cast<int>(evals_.size())) {
            OpenUrlWithSteamFallback(std::string("steam://openurl/") + kAuthorWorkshopUrl, kAuthorWorkshopUrl);
            return;
        }
        const auto& ev = evals_[static_cast<std::size_t>(sel)];
        if (ev.spec.HasWorkshopId()) {
            std::string steamUrl = "steam://url/CommunityFilePage/" + ev.spec.workshopId;
            std::string httpsUrl = "https://steamcommunity.com/sharedfiles/filedetails/?id=" + ev.spec.workshopId;
            OpenUrlWithSteamFallback(steamUrl, httpsUrl);
            AppendLog("Opened Steam Workshop page for " + ev.spec.id + " (" + ev.spec.workshopId + ")");
        } else if (!ev.spec.githubRepo.empty()) {
            MessageBoxW(hwnd_, Utf8ToWide(s.msgNoWorkshopId).c_str(), Utf8ToWide(s.windowTitle).c_str(),
                        MB_OK | MB_ICONINFORMATION);
            OpenUrl("https://github.com/" + ev.spec.githubRepo);
        }
    }

    LRESULT HandleMessage(UINT msg, WPARAM wParam, LPARAM lParam) {
        switch (msg) {
            case WM_CREATE:
                CreateControls();
                LayoutControls();
                return 0;

            case WM_SIZE:
                LayoutControls();
                return 0;

            case WM_GETMINMAXINFO: {
                auto* mmi = reinterpret_cast<MINMAXINFO*>(lParam);
                mmi->ptMinTrackSize.x = S(940);
                mmi->ptMinTrackSize.y = S(640);
                return 0;
            }

            case WM_DPICHANGED: {
                dpi_ = HIWORD(wParam);
                RecreateFonts();
                ApplyFonts();
                const auto* suggested = reinterpret_cast<const RECT*>(lParam);
                SetWindowPos(hwnd_, nullptr, suggested->left, suggested->top,
                             suggested->right - suggested->left, suggested->bottom - suggested->top,
                             SWP_NOZORDER | SWP_NOACTIVATE);
                LayoutControls();
                return 0;
            }

            case WM_COMMAND: {
                int id = LOWORD(wParam);
                int code = HIWORD(wParam);
                switch (id) {
                    case IDC_BTN_LANG:
                        ctx_.lang = (ctx_.lang == Lang::Ru) ? Lang::En : Lang::Ru;
                        if (!busy_) {
                            EvaluateAllMods(ctx_, evals_);
                        }
                        ApplyLocalization();
                        return 0;

                    case IDC_BTN_REFRESH:
                        StartRefreshAsync();
                        return 0;

                    case IDC_BTN_BROWSE_GAME: {
                        fs::path chosen;
                        if (BrowseForFolder(hwnd_, L"Select Dirt Town folder (dirttown.exe)", ctx_.paths.gameDir, chosen)) {
                            ctx_.paths.gameDir = chosen;
                            UpdatePathWidgets();
                            EvaluateAllMods(ctx_, evals_);
                            PopulateListView(false);
                        }
                        return 0;
                    }

                    case IDC_BTN_BROWSE_WS: {
                        fs::path chosen;
                        if (BrowseForFolder(hwnd_, L"Select Steam Workshop 5275590 folder", ctx_.paths.workshopDir, chosen)) {
                            ctx_.paths.workshopDir = chosen;
                            ctx_.paths.workshopAcf.clear();
                            UpdatePathWidgets();
                            StartRefreshAsync();
                        }
                        return 0;
                    }

                    case IDC_BTN_BROWSE_PROF: {
                        fs::path chosen;
                        if (BrowseForFolder(hwnd_, L"Select Dirt Town profile folder", ctx_.paths.profileDir, chosen)) {
                            ctx_.paths.profileDir = chosen;
                            UpdatePathWidgets();
                            EvaluateAllMods(ctx_, evals_);
                            PopulateListView(false);
                        }
                        return 0;
                    }

                    case IDC_CMB_SOURCE:
                        if (code == CBN_SELCHANGE) {
                            LRESULT sel = SendMessageW(hCmbSource_, CB_GETCURSEL, 0, 0);
                            ctx_.source = (sel == 1) ? InstallSource::GitHubReleases : InstallSource::WorkshopLocal;
                            EvaluateAllMods(ctx_, evals_);
                            PopulateListView(false);
                        }
                        return 0;

                    case IDC_BTN_INSTALL: {
                        auto ids = GetCheckedModIds();
                        if (ids.empty()) {
                            const auto& s = GetStrings(ctx_.lang);
                            MessageBoxW(hwnd_, Utf8ToWide(s.msgNoSelection).c_str(),
                                        Utf8ToWide(s.windowTitle).c_str(), MB_OK | MB_ICONINFORMATION);
                            return 0;
                        }
                        StartBatchOpAsync(false, ids, false);
                        return 0;
                    }

                    case IDC_BTN_UNINSTALL: {
                        auto ids = GetCheckedModIds();
                        const auto& s = GetStrings(ctx_.lang);
                        if (ids.empty()) {
                            MessageBoxW(hwnd_, Utf8ToWide(s.msgNoSelection).c_str(),
                                        Utf8ToWide(s.windowTitle).c_str(), MB_OK | MB_ICONINFORMATION);
                            return 0;
                        }
                        if (MessageBoxW(hwnd_, Utf8ToWide(s.msgConfirmUninstall).c_str(),
                                        Utf8ToWide(s.windowTitle).c_str(),
                                        MB_YESNO | MB_ICONWARNING) == IDYES) {
                            StartBatchOpAsync(true, ids, false);
                        }
                        return 0;
                    }

                    case IDC_BTN_SUBSCRIBE:
                        HandleSubscribeSelected();
                        return 0;

                    case IDC_BTN_AUTHOR_ALL:
                        OpenUrlWithSteamFallback(std::string("steam://openurl/") + kAuthorWorkshopUrl,
                                                 kAuthorWorkshopUrl);
                        AppendLog("Opened druidqwerty's Dirt Town Steam Workshop catalog.");
                        return 0;

                    case IDC_BTN_ROLLBACK: {
                        auto backups = ListBackups(ctx_.paths.stateDir);
                        fs::path chosenDir;
                        bool restoreSaves = true;
                        if (ShowRollbackDialog(hwnd_, hInst_, ctx_.lang, backups, chosenDir, restoreSaves)) {
                            StartRollbackAsync(chosenDir, restoreSaves);
                        }
                        return 0;
                    }
                }
                break;
            }

            case WM_NOTIFY: {
                auto* nm = reinterpret_cast<NMHDR*>(lParam);
                if (nm && nm->idFrom == IDC_LIST_MODS) {
                    if (nm->code == LVN_ITEMCHANGED) {
                        auto* lv = reinterpret_cast<NMLISTVIEW*>(lParam);
                        if ((lv->uChanged & LVIF_STATE) && (lv->uNewState & LVIS_SELECTED)) {
                            UpdateDetailsPane();
                        }
                        return 0;
                    }
                    if (nm->code == NM_CUSTOMDRAW) {
                        auto* cd = reinterpret_cast<NMLVCUSTOMDRAW*>(lParam);
                        if (cd->nmcd.dwDrawStage == CDDS_PREPAINT) {
                            return CDRF_NOTIFYITEMDRAW;
                        }
                        if (cd->nmcd.dwDrawStage == CDDS_ITEMPREPAINT) {
                            return CDRF_NOTIFYSUBITEMDRAW;
                        }
                        if (cd->nmcd.dwDrawStage == (CDDS_ITEMPREPAINT | CDDS_SUBITEM)) {
                            if (cd->iSubItem == 5) {
                                std::size_t idx = static_cast<std::size_t>(cd->nmcd.dwItemSpec);
                                if (idx < evals_.size()) {
                                    switch (evals_[idx].status) {
                                        case ModStatusKind::InstalledUpToDate:
                                        case ModStatusKind::ManagedBySteam:
                                        case ModStatusKind::InstalledLocal:
                                        case ModStatusKind::SelfUpToDate:
                                            cd->clrText = RGB(16, 124, 16);
                                            break;
                                        case ModStatusKind::InstalledStaleWorkshopCache:
                                            cd->clrText = RGB(148, 98, 0);
                                            break;
                                        case ModStatusKind::UpdateAvailable:
                                        case ModStatusKind::ReadyToInstall:
                                        case ModStatusKind::SelfUpdateAvailable:
                                        case ModStatusKind::DiscoveredNewMod:
                                            cd->clrText = RGB(0, 90, 180);
                                            break;
                                        case ModStatusKind::ConflictForeign:
                                            cd->clrText = RGB(196, 30, 30);
                                            break;
                                        case ModStatusKind::NotSubscribed:
                                            cd->clrText = RGB(105, 105, 105);
                                            break;
                                    }
                                    return CDRF_NEWFONT;
                                }
                            }
                            return CDRF_DODEFAULT;
                        }
                    }
                }
                break;
            }

            case WM_APP_LOG: {
                std::unique_ptr<std::string> p(reinterpret_cast<std::string*>(lParam));
                if (p) AppendLog(*p);
                return 0;
            }

            case WM_APP_PROGRESS: {
                std::unique_ptr<ProgressPayload> p(reinterpret_cast<ProgressPayload*>(lParam));
                if (p) {
                    SendMessageW(hProgress_, PBM_SETPOS, static_cast<WPARAM>(std::clamp(p->percent, 0, 100)), 0);
                    SetWindowTextW(hLblStage_, Utf8ToWide(p->stage).c_str());
                }
                return 0;
            }

            case WM_APP_REFRESH_DONE: {
                std::unique_ptr<RefreshDonePayload> p(reinterpret_cast<RefreshDonePayload*>(lParam));
                JoinWorker();
                SetBusy(false);
                if (p) {
                    ctx_.catalog = std::move(p->updatedCtx.catalog);
                    ctx_.acf = std::move(p->updatedCtx.acf);
                    ctx_.state = std::move(p->updatedCtx.state);
                    ctx_.steamDetails = std::move(p->updatedCtx.steamDetails);
                    ctx_.githubReleases = std::move(p->updatedCtx.githubReleases);
                    evals_ = std::move(p->evals);
                    UpdatePathWidgets();
                    PopulateListView(true);
                    if (!p->ok && !p->error.empty()) {
                        AppendLog("ERROR: " + p->error);
                    }
                }
                return 0;
            }

            case WM_APP_OP_DONE: {
                std::unique_ptr<OpDonePayload> p(reinterpret_cast<OpDonePayload*>(lParam));
                bool wasUninstall = (wParam == 1);
                JoinWorker();
                SetBusy(false);
                if (p) {
                    ctx_.state = std::move(p->updatedCtx.state);
                    evals_ = std::move(p->evals);
                    PopulateListView(false);
                    const auto& s = GetStrings(ctx_.lang);
                    if (p->hadForeignBlocked && !p->foreignBlockedIds.empty()) {
                        if (MessageBoxW(hwnd_, Utf8ToWide(s.msgConfirmForeign).c_str(),
                                        Utf8ToWide(s.windowTitle).c_str(),
                                        MB_YESNO | MB_ICONWARNING) == IDYES) {
                            StartBatchOpAsync(wasUninstall, p->foreignBlockedIds, true);
                            return 0;
                        }
                    } else if (!p->allOk) {
                        MessageBoxW(hwnd_, Utf8ToWide(s.msgDoneWithErrors).c_str(),
                                    Utf8ToWide(s.windowTitle).c_str(), MB_OK | MB_ICONWARNING);
                    }
                }
                return 0;
            }

            case WM_CLOSE: {
                if (busy_) {
                    const auto& s = GetStrings(ctx_.lang);
                    MessageBoxW(hwnd_, Utf8ToWide(s.msgBusyWait).c_str(),
                                Utf8ToWide(s.windowTitle).c_str(), MB_OK | MB_ICONINFORMATION);
                    return 0;
                }
                DestroyWindow(hwnd_);
                return 0;
            }

            case WM_DESTROY:
                JoinWorker();
                PostQuitMessage(0);
                return 0;
        }
        return DefWindowProcW(hwnd_, msg, wParam, lParam);
    }

    HINSTANCE hInst_ = nullptr;
    HWND hwnd_ = nullptr;
    UINT dpi_ = 96;

    HFONT fontTitle_ = nullptr;
    HFONT fontUi_ = nullptr;
    HFONT fontBold_ = nullptr;
    HFONT fontMono_ = nullptr;

    HWND hTitle_ = nullptr;
    HWND hSubtitle_ = nullptr;
    HWND hBtnLang_ = nullptr;
    HWND hBtnRefresh_ = nullptr;

    HWND hLblGame_ = nullptr;
    HWND hEdtGame_ = nullptr;
    HWND hBadgeGame_ = nullptr;
    HWND hBtnBrowseGame_ = nullptr;

    HWND hLblWs_ = nullptr;
    HWND hEdtWs_ = nullptr;
    HWND hBadgeWs_ = nullptr;
    HWND hBtnBrowseWs_ = nullptr;

    HWND hLblProf_ = nullptr;
    HWND hEdtProf_ = nullptr;
    HWND hBadgeProf_ = nullptr;
    HWND hBtnBrowseProf_ = nullptr;

    HWND hLblSource_ = nullptr;
    HWND hCmbSource_ = nullptr;

    HWND hList_ = nullptr;

    HWND hBtnInstall_ = nullptr;
    HWND hBtnUninstall_ = nullptr;
    HWND hBtnSubscribe_ = nullptr;
    HWND hBtnAuthorAll_ = nullptr;
    HWND hBtnRollback_ = nullptr;
    HWND hChkBackupSaves_ = nullptr;

    HWND hProgress_ = nullptr;
    HWND hLblStage_ = nullptr;

    HWND hGrpDetails_ = nullptr;
    HWND hEdtDetails_ = nullptr;
    HWND hGrpLog_ = nullptr;
    HWND hEdtLog_ = nullptr;

    EngineContext ctx_;
    std::vector<ModEvaluation> evals_;
    std::thread worker_;
    bool busy_ = false;
};

} // namespace

int RunGui(HINSTANCE hInstance, int nCmdShow) {
    CoInitializeEx(nullptr, COINIT_APARTMENTTHREADED | COINIT_DISABLE_OLE1DDE);

    INITCOMMONCONTROLSEX icc{};
    icc.dwSize = sizeof(icc);
    icc.dwICC = ICC_LISTVIEW_CLASSES | ICC_PROGRESS_CLASS | ICC_STANDARD_CLASSES;
    InitCommonControlsEx(&icc);

    MainWindow win(hInstance);
    int code = win.Run(nCmdShow);

    CoUninitialize();
    return code;
}

} // namespace dtinst
