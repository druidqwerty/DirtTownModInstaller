# MODLOG — Dirt Town Mod Installer (`druidqwerty`)

- **Game:** Dirt Town (`AppID 5275590`)
- **Author:** druidqwerty (`SteamID64 76561198068633311`)
- **Repository:** `https://github.com/druidqwerty/DirtTownModInstaller`

---

## v1.0.0 — 2026-12-25 (Initial Public Release)

### Summary
- Built standalone single-file native Win32 x64 installer (`DirtTownModInstaller.exe`, C++20, MSVC `/MT`, Common Controls v6, PerMonitorV2 DPI, `WinHTTP`, `BCrypt` SHA-256, built-in RFC 1951 ZIP inflate + CRC32 + Zip-Slip guard; zero third-party runtimes such as .NET, Python, or WebView2 required).
- **Strict Author-Only Scope:** manages exclusively mods created/published by `druidqwerty` (`SteamID64 76561198068633311`) for Dirt Town (`AppID 5275590`), never listing or touching any other subscribed Workshop items:
  1. `Dirt Town: Mod Economy` (`3862247526`, `VERSION.dll` + `mod_shop_prices.toml`, protects `mod_shop_prices.local.toml` / `.bak`).
  2. `Dirt Town Radio` (`3862616563`, `WINMM.dll` + `DirtRadio.exe` updated strictly as a pair, checks `.NET 8 Desktop Runtime` + `WebView2`, protects `%LOCALAPPDATA%\DirtTownRadio\*`).
  3. `Dirt Town: Character Skins Pack (20 Outfits)` (`dxgi.dll` + `character_skins/`, protects `character_skins_config.toml`).
  4. `Mercedes-Benz G 350 d | Station Wagon 4.5 Pack` (`3862313240`, native Format 2 mod — detects Steam Workshop auto-management, warns on duplicate local `mods\dq_g350d_45` without ever deleting WIP local copies, supports local GitHub install when unsubscribed).
  5. `Dirt Town Mod Installer` (self-version check against GitHub Releases and Steam Workshop).
  - Auto-discovers any future Dirt Town mods published by `76561198068633311` via public Steam endpoints with strict `creator == 76561198068633311` and `consumer_app_id == 5275590` verification, plus full offline resilience via embedded `catalog.json`.
- **Auto-Detection & Manual Override:** detects Steam root (`HKCU\Software\Valve\Steam` + `libraryfolders.vdf`), Workshop (`steamapps\workshop\content\5275590`), `appworkshop_5275590.acf`, Dirt Town root (`dirttown.exe` + `data.pack`), and `%APPDATA%\Dirt Town\<account_id>` profile/saves directory, with manual folder pickers and persistent config.
- **Safety, Backups & Rollback:**
  - Refuses to proceed while `dirttown.exe` or `DirtRadio.exe` is running.
  - Refuses to overwrite or delete unrecognized foreign `VERSION.dll` / `WINMM.dll` / `dxgi.dll` files.
  - Protects against stale Steam Workshop cache downgrades (never silently overwrites newer game files with an older Workshop cache).
  - Creates timestamped SHA-256 backup manifests in `%LOCALAPPDATA%\DirtTownModInstaller\backups\` (affected game files + optional `saves/` and `player/` backup) before every install/update/uninstall, with 1-click byte-exact Rollback and automatic rollback on copy failure.
- Added full RU/EN GUI + CLI (`--cli --status/--install/--uninstall/--rollback/--dry-run/--offline`) and GitHub Actions CI workflow (`.github/workflows/release.yml`) with `ctest` and SLSA `actions/attest-build-provenance@v2`.

### Verification
- `ctest` (12/12 unit & integration tests PASS): SHA-256 & `SHA256SUMS.txt` parser, VDF/ACF parsing, ZIP deflate/CRC32/Zip-Slip guard, stale Workshop cache detection (newer game vs outdated game), text-config CRLF normalization, foreign DLL protection, atomic install + rollback, nested directory pruning on uninstall, live RU/EN language switching, and author-only filtering.
- Read-only CLI check against live Dirt Town environment: auto-detected all paths, filtered strictly 5 author mods out of 78 Workshop subscriptions, detected `mods\dq_g350d_45` WIP copy safely without modifying it.
