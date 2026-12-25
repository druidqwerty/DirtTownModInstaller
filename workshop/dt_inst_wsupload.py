"""Dirt Town Mod Installer Steam Workshop uploader (AppID 5275590).

Uses G:\\Steam\\steamapps\\common\\Dirt Town\\steam_api64.dll (ISteamUGC v018).
POLICY CHECK: strictly allows only root-level DirtTownModInstaller.exe
(verified against --expected-exe-sha256) and root README.txt / LICENSE / SHA256SUMS.txt / catalog.json.
Supports --create-only to reserve a Workshop ID before embedding it in catalog.json.
"""
import ctypes as C
import hashlib
import os
import sys
import time

APP_ID = 5275590
CREATE_ITEM_RESULT = 3403         # CreateItemResult_t::k_iCallback
SUBMIT_ITEM_UPDATE_RESULT = 3404  # SubmitItemUpdateResult_t::k_iCallback
E_RESULT_OK = 1
VISIBILITY = {"public": 0, "friendsOnly": 1, "private": 2, "unlisted": 3}

FORBIDDEN_EXTS = {
    ".dll", ".bat", ".cmd", ".ps1", ".vbs", ".scr", ".com",
    ".msi", ".hta", ".js", ".jse", ".wsf", ".wsh", ".lnk", ".pif",
    ".sys", ".drv", ".ocx", ".cpl", ".reg", ".jar", ".pyz",
}
ALLOWED_ROOT_DOCS = {"readme.txt", "readme.md", "license", "sha256sums.txt", "catalog.json"}


class CreateItemResult(C.Structure):
    _fields_ = [("result", C.c_int32), ("item", C.c_uint64), ("legal", C.c_bool)]


class SubmitItemUpdateResult(C.Structure):
    _fields_ = [("result", C.c_int32), ("legal", C.c_bool), ("item", C.c_uint64)]


def fail(msg):
    print("FAILED:", msg, flush=True)
    sys.exit(1)


def read_page(path):
    page, lines = {"id": None, "title": "", "visibility": "public"}, []
    with open(path, encoding="utf-8") as f:
        for raw in f:
            line = raw.rstrip("\r\n")
            if not line or line.startswith("#") or line.startswith("//"):
                continue
            key, _, val = line.partition("=")
            if key == "description":
                lines.append(val)
            elif key in ("id", "title", "visibility"):
                page[key] = val.strip()
    page["description"] = "\n".join(lines)
    title_bytes = len(page["title"].encode("utf-8"))
    if title_bytes > 128:
        fail(f"{path}: title too long ({title_bytes} bytes > 128 UTF-8 limit)")
    byte_len = len(page["description"].encode("utf-8"))
    if byte_len > 7999:
        fail(f"{path}: description too long ({byte_len} bytes > 7999 UTF-8 limit)")
    print(f"Loaded {os.path.basename(path)}: title_bytes={title_bytes}, desc_bytes={byte_len}", flush=True)
    return page


def verify_content_policy(content_dir, expected_exe_sha256=None):
    found_exe = None
    for root, _, files in os.walk(content_dir):
        for fn in files:
            full_path = os.path.join(root, fn)
            rel = os.path.relpath(full_path, content_dir).replace("\\", "/")
            rel_low = rel.lower()
            ext = os.path.splitext(fn)[1].lower()

            if rel_low == "dirttownmodinstaller.exe":
                raw = open(full_path, "rb").read()
                if len(raw) < 0x100 or raw[:2] != b"MZ":
                    fail(f"INVALID EXE: {full_path} is not a valid PE binary")
                sha = hashlib.sha256(raw).hexdigest().upper()
                if expected_exe_sha256 and sha != expected_exe_sha256.upper():
                    fail(f"DirtTownModInstaller.exe SHA-256 mismatch: got {sha}, expected {expected_exe_sha256.upper()}")
                found_exe = (full_path, len(raw), sha)
                continue

            if ext == ".exe" or ext in FORBIDDEN_EXTS:
                fail(f"POLICY VIOLATION: forbidden file {rel} in Workshop content!")

            if rel_low in ALLOWED_ROOT_DOCS:
                continue

            fail(f"POLICY VIOLATION: unexpected file in Workshop content: {rel}")

    if not found_exe:
        fail("Missing required root DirtTownModInstaller.exe in Workshop content!")
    print(
        f"Policy check PASS: DirtTownModInstaller.exe ({found_exe[1]} B, SHA-256={found_exe[2]}), zero forbidden files.",
        flush=True,
    )


def init_steam():
    dll_dir = r"G:\Steam\steamapps\common\Dirt Town"
    os.environ["SteamAppId"] = str(APP_ID)
    os.environ["SteamGameId"] = str(APP_ID)
    os.add_dll_directory(dll_dir)
    api = C.CDLL(os.path.join(dll_dir, "steam_api64.dll"))
    u64, ptr = C.c_uint64, C.c_void_p
    for name, res, args in [
        ("SteamAPI_InitFlat", C.c_int, [C.c_char_p]),
        ("SteamAPI_RunCallbacks", None, []),
        ("SteamAPI_Shutdown", None, []),
        ("SteamAPI_SteamUGC_v018", ptr, []),
        ("SteamAPI_SteamUtils_v010", ptr, []),
        ("SteamAPI_ISteamUtils_GetAppID", C.c_uint32, [ptr]),
        ("SteamAPI_ISteamUGC_CreateItem", u64, [ptr, C.c_uint32, C.c_int]),
        ("SteamAPI_ISteamUGC_StartItemUpdate", u64, [ptr, C.c_uint32, u64]),
        ("SteamAPI_ISteamUGC_SetItemUpdateLanguage", C.c_bool, [ptr, u64, C.c_char_p]),
        ("SteamAPI_ISteamUGC_SetItemTitle", C.c_bool, [ptr, u64, C.c_char_p]),
        ("SteamAPI_ISteamUGC_SetItemDescription", C.c_bool, [ptr, u64, C.c_char_p]),
        ("SteamAPI_ISteamUGC_SetItemVisibility", C.c_bool, [ptr, u64, C.c_int]),
        ("SteamAPI_ISteamUGC_SetItemContent", C.c_bool, [ptr, u64, C.c_char_p]),
        ("SteamAPI_ISteamUGC_SetItemPreview", C.c_bool, [ptr, u64, C.c_char_p]),
        ("SteamAPI_ISteamUGC_SubmitItemUpdate", u64, [ptr, u64, C.c_char_p]),
        ("SteamAPI_ISteamUtils_IsAPICallCompleted", C.c_bool, [ptr, u64, C.POINTER(C.c_bool)]),
        ("SteamAPI_ISteamUtils_GetAPICallResult", C.c_bool, [ptr, u64, ptr, C.c_int, C.c_int, C.POINTER(C.c_bool)]),
        ("SteamAPI_ISteamUtils_GetAPICallFailureReason", C.c_int, [ptr, u64]),
    ]:
        fn = getattr(api, name)
        fn.restype, fn.argtypes = res, args

    err_buf = C.create_string_buffer(1024)
    init_res = api.SteamAPI_InitFlat(err_buf)
    if init_res != 0:
        fail(f"SteamAPI_InitFlat failed (code={init_res}): {err_buf.value.decode('utf-8', 'replace')}")
    ugc = api.SteamAPI_SteamUGC_v018()
    utils = api.SteamAPI_SteamUtils_v010()
    if not ugc or not utils or api.SteamAPI_ISteamUtils_GetAppID(utils) != APP_ID:
        api.SteamAPI_Shutdown()
        fail("SteamAPI AppID mismatch")
    return api, ugc, utils


def wait_call(api, utils, call, struct_cls, callback_id, label, timeout_sec=300):
    failed = C.c_bool()
    deadline = time.time() + timeout_sec
    while time.time() < deadline:
        api.SteamAPI_RunCallbacks()
        if api.SteamAPI_ISteamUtils_IsAPICallCompleted(utils, call, C.byref(failed)):
            if failed.value:
                reason = api.SteamAPI_ISteamUtils_GetAPICallFailureReason(utils, call)
                fail(f"{label}: Steam API call failed (reason={reason})")
            res = struct_cls()
            if not api.SteamAPI_ISteamUtils_GetAPICallResult(utils, call, C.byref(res), C.sizeof(res), callback_id, C.byref(failed)):
                fail(f"{label}: GetAPICallResult failed")
            return res
        time.sleep(0.25)
    fail(f"{label}: timed out waiting for Steam ({timeout_sec}s)")


def main():
    usage = "Usage: dt_inst_wsupload.py <workshop_dir> [<change_note>] [--create-only] [--desc-only] [--expected-exe-sha256 HEX]"
    if len(sys.argv) < 2:
        fail(usage)
    ws_dir = os.path.abspath(sys.argv[1])
    rest = sys.argv[2:]
    change_note = ""
    if rest and not rest[0].startswith("--"):
        change_note = rest[0]
        extra = rest[1:]
    else:
        extra = rest

    create_only = False
    desc_only = False
    expected_exe_sha256 = None
    i = 0
    while i < len(extra):
        if extra[i] == "--create-only":
            create_only = True
        elif extra[i] == "--desc-only":
            desc_only = True
        elif extra[i] == "--expected-exe-sha256" and i + 1 < len(extra):
            i += 1
            expected_exe_sha256 = extra[i].strip()
        else:
            fail(f"Unknown argument: {extra[i]}")
        i += 1

    id_file = os.path.join(ws_dir, "workshop_id.txt")
    wid = None
    if os.path.isfile(id_file):
        txt = open(id_file, encoding="utf-8").read().strip()
        if txt.isdigit():
            wid = int(txt)

    if create_only:
        if wid is not None:
            print(f"Workshop ID already reserved: {wid}", flush=True)
            return
        api, ugc, utils = init_steam()
        try:
            call = api.SteamAPI_ISteamUGC_CreateItem(ugc, APP_ID, 0)
            if not call:
                fail("CreateItem returned 0")
            res = wait_call(api, utils, call, CreateItemResult, CREATE_ITEM_RESULT, "CreateItem")
            if res.result != E_RESULT_OK:
                fail(f"CreateItem failed with EResult={res.result}")
            wid = int(res.item)
            os.makedirs(ws_dir, exist_ok=True)
            with open(id_file, "w", encoding="utf-8") as f:
                f.write(str(wid) + "\n")
            print(f"Reserved Workshop ID: {wid}", flush=True)
        finally:
            api.SteamAPI_Shutdown()
        return

    if not change_note:
        fail(usage)

    content_dir = os.path.join(ws_dir, "content")
    preview_path = os.path.join(ws_dir, "preview.png")
    en_path = os.path.join(ws_dir, "workshop_en.txt")
    ru_path = os.path.join(ws_dir, "workshop_ru.txt")

    if not desc_only:
        if not os.path.isdir(content_dir):
            fail(f"Missing content dir: {content_dir}")
        if not os.path.isfile(preview_path):
            fail(f"Missing preview: {preview_path}")
        if os.path.getsize(preview_path) >= 1024 * 1024:
            fail(f"preview.png >= 1 MiB ({os.path.getsize(preview_path)} bytes)")
        verify_content_policy(content_dir, expected_exe_sha256=expected_exe_sha256)

    en_page = read_page(en_path)
    ru_page = read_page(ru_path)

    if desc_only and wid is None:
        fail("--desc-only requires existing workshop_id.txt")

    api, ugc, utils = init_steam()
    try:
        if wid is None:
            call = api.SteamAPI_ISteamUGC_CreateItem(ugc, APP_ID, 0)
            if not call:
                fail("CreateItem returned 0")
            res = wait_call(api, utils, call, CreateItemResult, CREATE_ITEM_RESULT, "CreateItem")
            if res.result != E_RESULT_OK:
                fail(f"CreateItem failed with EResult={res.result}")
            wid = int(res.item)
            with open(id_file, "w", encoding="utf-8") as f:
                f.write(str(wid) + "\n")
            print(f"Created Workshop ID: {wid}", flush=True)

        def req_ok(ok, label):
            if not ok:
                fail(f"{label} returned False")

        upd = api.SteamAPI_ISteamUGC_StartItemUpdate(ugc, APP_ID, wid)
        if not upd:
            fail("StartItemUpdate(EN) returned 0")
        req_ok(api.SteamAPI_ISteamUGC_SetItemUpdateLanguage(ugc, upd, b"english"), "SetItemUpdateLanguage(EN)")
        req_ok(api.SteamAPI_ISteamUGC_SetItemTitle(ugc, upd, en_page["title"].encode("utf-8")), "SetItemTitle(EN)")
        req_ok(api.SteamAPI_ISteamUGC_SetItemDescription(ugc, upd, en_page["description"].encode("utf-8")), "SetItemDescription(EN)")
        req_ok(api.SteamAPI_ISteamUGC_SetItemVisibility(ugc, upd, VISIBILITY[en_page["visibility"]]), "SetItemVisibility")
        if not desc_only:
            req_ok(api.SteamAPI_ISteamUGC_SetItemContent(ugc, upd, content_dir.encode("utf-8")), "SetItemContent")
            req_ok(api.SteamAPI_ISteamUGC_SetItemPreview(ugc, upd, preview_path.encode("utf-8")), "SetItemPreview")
        print(f"Submitting EN update for WID={wid} (desc_only={desc_only})...", flush=True)
        call = api.SteamAPI_ISteamUGC_SubmitItemUpdate(ugc, upd, change_note.encode("utf-8"))
        res = wait_call(api, utils, call, SubmitItemUpdateResult, SUBMIT_ITEM_UPDATE_RESULT, "SubmitItemUpdate(EN)")
        if res.result != E_RESULT_OK:
            fail(f"SubmitItemUpdate(EN) failed with EResult={res.result}")
        print(f"EN update OK (WID={wid}, legal={res.legal})", flush=True)

        time.sleep(1.5)

        upd_ru = api.SteamAPI_ISteamUGC_StartItemUpdate(ugc, APP_ID, wid)
        if not upd_ru:
            fail("StartItemUpdate(RU) returned 0")
        req_ok(api.SteamAPI_ISteamUGC_SetItemUpdateLanguage(ugc, upd_ru, b"russian"), "SetItemUpdateLanguage(RU)")
        req_ok(api.SteamAPI_ISteamUGC_SetItemTitle(ugc, upd_ru, ru_page["title"].encode("utf-8")), "SetItemTitle(RU)")
        req_ok(api.SteamAPI_ISteamUGC_SetItemDescription(ugc, upd_ru, ru_page["description"].encode("utf-8")), "SetItemDescription(RU)")
        print(f"Submitting RU localization for WID={wid}...", flush=True)
        call_ru = api.SteamAPI_ISteamUGC_SubmitItemUpdate(ugc, upd_ru, change_note.encode("utf-8"))
        res_ru = wait_call(api, utils, call_ru, SubmitItemUpdateResult, SUBMIT_ITEM_UPDATE_RESULT, "SubmitItemUpdate(RU)")
        if res_ru.result != E_RESULT_OK:
            fail(f"SubmitItemUpdate(RU) failed with EResult={res_ru.result}")
        print(f"RU localization OK (WID={wid})", flush=True)
        print(f"SUCCESS: https://steamcommunity.com/sharedfiles/filedetails/?id={wid}", flush=True)
    finally:
        api.SteamAPI_Shutdown()


if __name__ == "__main__":
    main()
