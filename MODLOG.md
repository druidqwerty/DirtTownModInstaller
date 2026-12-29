# MODLOG — Dirt Town Mod Installer (`druidqwerty`)

- **Game:** Dirt Town (`AppID 5275590`)
- **Author:** druidqwerty (`SteamID64 76561198068633311`)
- **Repository:** `https://github.com/druidqwerty/DirtTownModInstaller`

---

## v3.0.0 — 2026-12-29 · Glass, standalone console and five updated projects

- Integrated reference checks for Mod Economy 1.3.0, Character Skins 1.3.0 (48 outfits), Radio 0.5.0-preview.1, Fast Load 1.1.0 and G 350 d 1.4.0 (revision 11). Uses current releases rather than pinning downloads. Radio stays a preview and the companion is written before the loader.
- Fixed a reproducible false up-to-date result for a current DLL with old prices or wardrobe data. Check all 529 Field Crew resources for the known build. Recognize manual G 350 d installs; support direct migration from 1.3.1 to 1.4.0 under the original asset ownership and backup rules.
- GitHub is the only online delivery source. Local archives remain supported. Steam metadata is for game discovery and legacy conflict detection only. A stale ACF entry without files no longer blocks a local install. Both Workshop locations and changed vehicle files are surfaced without modifying them.
- Local integration: used official release ZIPs, with a local transport mirror and a synthetic game/profile. Previous set 500 files, updated set 588/588 SHA-256, full rollback 507/507 previous files including seven test markers. Separately checked live GitHub metadata. No live game run. See [release notes](docs/RELEASE_v3.0.0.md).

## 3.0.0-dev.1 — 2026-12-29 · local work only

- Separate clone of the 2.3.0 tag. Unchanged mod catalog; integration of refreshed mod versions and publication explicitly deferred.
- Added portable native Windows desktop entry points: Glass (WPF) and Console (no WPF dependency). Both use the same embedded PowerShell engine. Standalone BAT remains readable and functional.
- Added offline-first status, selectable sets, import/export of data-only loadouts, review before changes, diagnostics, local integrity reports, backup history and optional software rendering. See [GLASS.md](docs/GLASS.md).
- Added a writer mutex, local state token for stale plans, stricter verification of the mounted Steam install directory and player profile, and process rechecks around writes. `--verify-files` compares only recorded files; it does not repair or authenticate them.
- Verification on isolated synthetic game/profile/bundle folders: PowerShell 5.1 engine 36/36 groups, console EXE 20/20, headless WPF 40/40 assertions, real EXE via Windows UI Automation 9/9 in each of normal and software modes. Two independent local builds matched byte for byte. `modkit check` with a private registry passed. No game launch, live download or production release. New mod builds remain untested here.

## v2.3.0 — 2026-12-28 (Switched branch guard to mandatory Steam `staging5`)

- Bumped `$script:AppVersion` and header comment to `2.3.0` (UTF-8 without BOM, CRLF, zero `.exe`/`.dll` binaries).
- Updated `catalog.json` and `$script:EmbeddedCatalogJson` 1-to-1 for Dirt Town 0.2.0 `d92831bb5c11` (build `20263610013`, Steam `buildid 27700264`):
  - `mod_economy`, `dirt_radio`, `character_skins`, `fast_load`: `requires_branch: "staging5"` and updated EN/RU notes.
  - `g350d_pack`: clarified in EN/RU notes that Format 2 mod is verified on current `staging5`.
  - `mod_installer`: replaced `staging4` -> `staging5` in EN/RU descriptions.
- Switched branch detection, pending switch checks, DLL install guard, dashboard status, `Invoke-Diagnose` (`pending_staging5_switch`, `non_staging5`), and all EN/RU messages from `IsStaging4` / `staging4` to `IsStaging5` / `staging5`.
- Added `--allow-non-staging5` CLI flag and kept `--allow-non-staging4` as a backward-compatible alias for `--force-branch`.
- Updated `README.md`, `docs/BOOSTY_1.0.0.md`, and added `docs/RELEASE_v2.3.0.md` (matching `.github/workflows/release.yml`).
- Updated `tests/test_bat_installer.ps1` fixtures to `staging5` (`buildid 27700264`) and added checks verifying that legacy `staging4` is now blocked by branch guard unless `--allow-non-staging5` (or alias `--allow-non-staging4`) is passed.

## v2.2.1 — 2026-12-27 (Bundle preflight and safer recovery)

- G 350 d 1.3.1 → 1.3.2: reproduced 54 files left after writing 53 using extracted baseline and candidate bundles in isolated temporary folders. Retire only `g350d_park.wav` with proven installer ownership, matching profile, old SHA-256 and exact 53-path inventory from a verified bundle or checksummed ZIP. Back it up before writing and restore it on rollback. Real fixture checks: clean upgrade, edited sound, untracked identical sound and unrelated file; all 53 destination hashes and all pre-upgrade hashes after rollback matched in each case.
- Reproduced incomplete previous-generation bundles with a four-mod fixture: `--install all` / `[1] → [A]` must reject missing Fast Load before touching the game or profile. Preflight now checks the whole selection, except Steam-managed native mods. It uses the normal dry-run plan, then revalidates when installing. Failure during the write phase stops further bundle installs; earlier successes still have separate backups.
- Enforced per-mod SHA-256 membership, root checksums, exact payload bytes, schema, AppID, author, repository and root. Do not share hashes across `GameFolder` mods. Reject duplicate conflicting sums, missing or extra assets and linked mod paths. Broken neighboring manifests no longer select GitHub implicitly. Bundle repair stays local. Require the specific release ZIP checksum for DLL installs. Remote catalog changes cannot redefine installation targets or guards.
- Verify backups before modifying files. Record expected output hashes and creation ticks, validate restore scope and original roots before writing, and block changed files (including foreign replacements). Legacy backups use installed-state hashes if available. Report actual automatic rollback results, including failures; roll back failed install-state writes. Default save restore remains off.
- Preserve untracked nested files on recorded installs. Diagnose missing wardrobe metadata/meshes, report skipped foreign loaders after Safe Clean, include Fast Load in help and correct menu ranges. Full catalog parity test; removed unverified co-op guarantee.
- Local verification: Windows PowerShell **5.1.26100.8457, 29/29 PASS** (`powershell.exe -NoProfile -NonInteractive -ExecutionPolicy Bypass -File tests\test_bat_installer.ps1 -NoNetwork`), including locked Radio pair, changed DLL, manifest tampering, legacy backup ordering, all five mods and simulated release archives. All three explicit content paths bypass Steam auto-discovery. Ran both the in-memory fixture and the loopback HTTP suite (29/29 each). Dedicated modkit registry passed. Checked three isolated upgrades with real G 350 d archives: original, modified and untracked sound; 53/53 new files matched and rollbacks restored every original file.

## v2.2.0 — 2026-12-27 (Added Dirt Town: Fast Load Support)

### Summary
- Bumped `$script:AppVersion` and header comment to `2.2.0` (UTF-8 without BOM, CRLF, zero `.exe`/`.dll` binaries).
- Added **`Dirt Town: Fast Load`** (`id: "fast_load"`, `WinPixEventRuntime.dll`, GitHub `druidqwerty/DirtTownFastLoad`, guide-only Steam Workshop `3864281015`) to both `catalog.json` and `$script:EmbeddedCatalogJson`:
  - `install_type: "game_root_files"`, `requires_branch: "staging4"`, `workshop_guide_only: true`.
  - Protects user files across updates, uninstalls, and Safe Clean: `fast_load_config.toml`, `fast_load_data_stamp.cache`, and `dirttown_fast_load.log`.
  - Configured verified `binary_markers` (`dirttown_fast_load.log`, `fast_load_config.toml`, `Dirt Town: Fast Load`) for foreign-DLL protection.
- Updated **`Invoke-Diagnose`**, **`Invoke-RepairClean`**, and **`Invoke-RollbackBackup` (`all_dlls`)** to include `WinPixEventRuntime.dll` (`fast_load`) and aligned the loader diagnostics column width (`PadRight(22)`).
- Updated dashboard/menu guide-only hints, `README.md`, `docs/BOOSTY_1.0.0.md`, and added `docs/RELEASE_v2.2.0.md`.
- Expanded `tests/test_bat_installer.ps1` (`Test 1`, `Test 9`, `Test 10`, `Test 13`, `Test 16`, `Test 17`, `Test 18`, plus dedicated **`Test 20`** covering `fast_load` GitHub install, `Invoke-Diagnose`, foreign `WinPixEventRuntime.dll` guard, and uninstall preserving protected configs/caches).

---

## v2.1.0 — 2026-12-26 (Offline Local Bundle Support)

### Summary
- Bumped `$script:AppVersion` and header comment to `2.1.0` (UTF-8 without BOM, CRLF, zero `.exe`/`.dll` binaries).
- Added **`Find-LocalBundleInfo -ScriptPath -BundleDirOverride`**:
  - Supports explicit `--bundle-dir <path>` or auto-detection of a sibling `PACK_MANIFEST.json` next to `DirtTownModInstaller.bat` with at least one of `GameFolder/` or `UserModsFolder/`.
  - Validates `app_id` (`5275590`), `author` (`druidqwerty`), and every mod's `root` and relative file paths with `Test-SafeRelativePath` + `Test-PathStartsWithDir`.
  - Loads root `SHA256SUMS.txt` if present, merges `mods.<id>.sha256` and root `SHA256SUMS.txt` (stripping `<root>/` prefix) into per-mod normalized `Sha256Sums`, and sets `HashConflict = $true` on any hash disagreement.
- **CLI & Default Source (`Invoke-Main`, `Show-CliHelp`, `Save-AppConfig`):**
  - Added `--source bundle` (`--source github|workshop|bundle`) and `--bundle-dir <path>` with bilingual RU/EN help.
  - Defaults `$Ctx.Source = 'bundle'` when a valid sibling or `--bundle-dir` bundle is detected and `--source` is not explicitly specified; fails cleanly in RU/EN when `--source bundle` is requested without a valid bundle.
  - Guarded `Save-AppConfig` and menu `[5]` so `'bundle'` is never persisted into `config.json`.
- **`Invoke-RefreshAll`:** skips GitHub and Steam network calls when `$Ctx.Source -eq 'bundle'` for instant offline startup, and populates `$Ctx.BundleInfo`.
- **`Test-IsKnownModFile` & `Invoke-EvaluateSingleMod`:**
  - Added `-BundleHash` / `-BundleNormHash` parameters to `Test-IsKnownModFile` (also wired in `Invoke-Diagnose` and `Invoke-RepairClean`) so local bundle files are recognized as author files.
  - Displays `Pack <tag>` as `AvailableVersionLabel` in `bundle` mode; accurately computes `ReadyToInstall`, `InstalledUpToDate`, `UpdateAvailable`, `InstalledLocal`, `ManagedBySteam` (+ duplicate warning), `ConflictForeign`, and `HasBrokenDxgi`.
- **`Invoke-InstallOrUpdateMod`:**
  - Implemented `$effectiveSource -eq 'bundle'` with strict fail-closed checks (missing bundle, missing mod, `HashConflict`, missing required SHA-256 hash in `PACK_MANIFEST.json`/`SHA256SUMS.txt`, mutated file on disk).
  - Reuses existing copy plan, SHA-256 verification, `--dry-run`, backup, atomic copy, post-copy verify, auto-rollback, `installed_state.json`, and `g350d_pack` Steam Workshop duplicate guard (`--install all` / `[1]->[A]` skips `g350d_pack` when `3862313240` is subscribed; single `--install g350d_pack` blocks unless `--force-local-native`).
- **Dashboard & Interactive Menu (`Show-StatusDashboard`, `Start-InteractiveMenu`):**
  - Displays `Локальный архив (Pack <ver>, оффлайн)` / `Local Bundle Archive (Pack <ver>, offline)` in `bundle` mode.
  - Cycles `[5]` through `bundle -> github -> workshop -> bundle` when a valid bundle is present (keeping `github <-> workshop` standalone).
  - Option `[3] -> [B]` keeps using `bundle` when `$Ctx.Source -eq 'bundle'` and `$Ctx.Offline`, otherwise switches to `github`.
- **Catalog & Docs Parity:** updated `g350d_pack` description in both `catalog.json` and `$script:EmbeddedCatalogJson` (8 W464 G 350 d expedition units) and synced `character_skins` to 40 outfits in `$script:EmbeddedCatalogJson`; updated `README.md`, `docs/BOOSTY_1.0.0.md`, and added `docs/RELEASE_v2.1.0.md`.
- **Automated Tests (`tests/test_bat_installer.ps1`):** added `Test 17` (sibling bundle auto-detection, `--status`, `--install all --offline`, protected configs, `[5]` cycle without saving `bundle`, rollback, missing-bundle error), `Test 18` (`bundle` mode `g350d_pack` Workshop duplicate guard), and `Test 19` (fail-closed tamper detection: mutated file, `SHA256SUMS.txt` vs `PACK_MANIFEST.json` conflict, missing required binary hash, unsafe `root` traversal).

### Verification
- `powershell.exe -NoProfile -ExecutionPolicy Bypass -File projects/dirttown-mod-installer/tests/test_bat_installer.ps1` (Windows PowerShell `5.1.26100.8457`): **19 passed, 0 failed** (`EXIT 0`).
- Hygiene check on `DirtTownModInstaller.bat`: `252175` bytes, UTF-8 without BOM (`BOM=False`), CRLF (`BARE_LF=0`), zero `.exe`/`.dll` files in repo (`BAD_BINS=0`).

---

## v2.0.1 — 2026-12-26 (Guide-Only Steam Workshop Compatibility)

### Summary
- Added boolean `workshop_guide_only` field to `catalog.json`, the embedded catalog in `DirtTownModInstaller.bat`, `Convert-RawModSpec` (defaults to `$false` for legacy JSON without the field), and `discovered_remote` entries:
  - `mod_economy` (`3862247526`): `true`
  - `dirt_radio` (`3862616563`): `true`
  - `character_skins` (`3862873969`): `true`
  - `g350d_pack` (`3862313240`): `false` (native Format 2 Steam Workshop mod)
  - `mod_installer`: `false`
- Updated `$script:AppVersion` and header comment to `2.0.1`.
- **`Invoke-EvaluateSingleMod`:**
  - Never marks guide-only mods as `WorkshopStale` and never compares game files against `README.txt`-only Workshop folders (`$useWsFiles = $ev.WorkshopDownloaded -and -not $isGuideOnly`).
  - Sets `$ev.WorkshopLabel = "WS <id> (гайд)"` / `"WS <id> (guide)"`.
  - Keeps preferring `GH <TagName>` for `AvailableVersionLabel` even when `Source -eq 'workshop'` (and shows `'-'` instead of a misleading guide-edit timestamp when offline).
  - Adds a clear warning when a guide-only mod is not installed under `Source -eq 'workshop'` noting that installation uses GitHub Releases.
- **`Invoke-InstallOrUpdateMod`:**
  - Non-interactive CLI (`--source workshop` on a guide-only mod) returns `$res.Success = $false` with a clear bilingual RU/EN explanation referencing `--source github` instead of failing with `Missing required file`.
  - Interactive menu prints the same warning in yellow and asks `[Y/n]` (null-safe via `Read-MenuLine`) whether to install directly from GitHub Releases for that mod only (cleanly cancelling on `n`/EOF, leaving global `$Ctx.Source` intact). Uses `$effectiveSource` consistently for source prep, stale-cache guards, and `installed_state.json`.
- **`Start-InteractiveMenu` (`[5]`) & `Show-StatusDashboard`:** added a short reminder that DLL mods (`Mod Economy`, `Dirt Town Radio`, `Character Skins`) on Steam Workshop are guide-only and install from GitHub Releases (`Wait-KeyContinue` after switching to `workshop` so the hint stays visible before `Clear-Host`).
- Updated `README.md`, `docs/BOOSTY_1.0.0.md`, and added `docs/RELEASE_v2.0.1.md`.
- Updated `tests/test_bat_installer.ps1` (adapted Tests 3, 4, 7, 8, 13 to guide-only v2.0.1 semantics using a local loopback mock GitHub ZIP server, keeping non-guide-only Workshop engine coverage in Test 4) and added **`Test 16`**.

### Verification
- `powershell.exe -NoProfile -ExecutionPolicy Bypass -File projects/dirttown-mod-installer/tests/test_bat_installer.ps1` (Windows PowerShell `5.1.26100.8457`): **16 passed, 0 failed** (`EXIT 0`).
- Encoding check on `DirtTownModInstaller.bat`: `226816` bytes, UTF-8 without BOM (`BOM=False`), CRLF (`BARE_LF=0`).

---

## v2.0.0 — 2026-12-26 (Plain-Text Single-File `.bat` Redesign + Launch Rescue Tool)

### Summary
- **Complete Redesign — Zero `.exe` Binaries:** replaced the compiled C++20 Win32 `.exe` (`CMakeLists.txt`, `src/`, `resources/`, `tests/test_installer.cpp`, deleted Workshop `3862873015` scripts) with a self-contained, 100% readable plain-text hybrid **`.bat` + Windows PowerShell 5.1+** installer (`DirtTownModInstaller.bat`, UTF-8 without BOM, CRLF, zero obfuscation, zero base64).
  - Distributed exclusively via **GitHub Releases** because Dirt Town Steam Workshop rules prohibit executables, DLLs, installers, and OS scripts.
  - Bulletproof batch header (`set "DTINST_SELF=%~f0"` + `DTINST_ARG_PACK` with `DisableDelayedExpansion`, `chcp 65001 >nul`, and `[System.IO.File]::ReadAllText($env:DTINST_SELF, [System.Text.UTF8Encoding]::new($false))`) handles arbitrary paths containing spaces, Cyrillic, `'`, `&`, `()`, and `%`.
- **Auto-Detection + `staging4` Branch Guard:** reads `appmanifest_5275590.acf` (`MountedConfig`/`UserConfig` `BetaKey` + `buildid`), displays `staging4 [OK]` or prominent warnings with Steam instructions, and blocks/requires explicit confirmation before installing DLL mods on non-`staging4` branches.
- **NEW Diagnose & Repair Launch (`[3]` / `--diagnose` / `--repair-clean`):**
  - Checks `dirttown.exe` + `data.pack`, `staging4` branch, running processes, loader DLLs (`VERSION.dll`, `WINMM.dll`, `DirtRadio.exe`, `dxgi.dll`), detects broken/outdated `dxgi.dll v1.0.0` (`07D34CF72FA5A52AD5E8C12BB3A50BA9367DB1F1A883E0D106EA6DD53FC4226D` and `9AD32635*`), duplicate `mods\dq_g350d_45`, and `.NET 8 Desktop Runtime` / `WebView2`.
  - Provides one-step **Safe Clean** (backup + remove all author mod DLLs to restore 100% vanilla launch while preserving personal configs and foreign DLLs), **Update broken/outdated mods from GitHub**, and **Rollback last backup**.
- **GitHub Releases Default Source + Hardened Protections:**
  - Defaults to **GitHub Releases** (switchable to local Steam Workshop via `[5]` / `--source workshop`).
  - Enforces strict author-only filtering (`creator == 76561198068633311`, `consumer_app_id == 5275590`), strict `g350d_pack` duplicate block even on GitHub source while `3862313240` is subscribed (override only via `--force-local-native` or explicit interactive confirmation; never auto-deletes existing `mods\dq_g350d_45`), foreign DLL protection, stale Workshop cache downgrade block, Zip-Slip guard, atomic `MoveFileExW` replacement, pre/post SHA-256 verification, EOF-safe interactive RU/EN menu, and full CLI flags.
- Updated `catalog.json` (removed deleted `3862873015` from `mod_installer.workshop_id`, set `files: ["DirtTownModInstaller.bat"]`), `.github/workflows/release.yml` (PowerShell 5.1 automated test run, zero-`.exe`/`.dll` ZIP gate, `SHA256SUMS.txt`, SLSA `actions/attest-build-provenance@v2`), `README.md`, `docs/RELEASE_v2.0.0.md`, and `docs/BOOSTY_1.0.0.md`.

### Verification
- `powershell -NoProfile -ExecutionPolicy Bypass -File tests\test_bat_installer.ps1` on Windows PowerShell `5.1.26100.8457`: **15/15 PASS (0 failed)** — UTF-8 no-BOM/CRLF/AST/zero-binary hygiene, launch from tricky path (`Тест & Проверка (1) 'O'Brien' %100%`), `staging4` vs public branch detection & guard + broken `dxgi.dll v1.0.0` detector, foreign DLL protection, Workshop install + `SHA256SUMS.txt` + protected configs + stale Workshop cache downgrade block, Zip-Slip rejection + compressed ZIP extraction, `g350d_pack` duplicate block, uninstall with nested directory pruning, backup & byte-exact rollback (game files + saves + tamper check), `--repair-clean` + rollback, strict author-only Steam API JSON filter + `catalog.json` parity, fail-closed GitHub `SHA256SUMS.txt` check (fetch error & empty sums), pending Steam `staging4` branch switch (`UserConfig=staging4`, empty `MountedConfig`), batch `--install all` / interactive `[1]->[A]` clean skip of Steam-subscribed `g350d_pack`, and EOF-safe submenu handling across `1, 2, 3, 4, 6, 7`.
- Read-only live verification (`DirtTownModInstaller.bat --status --offline`, `--diagnose --offline`, and redirected-stdin EOF check `< NUL` using temporary `--state-dir`): **EXIT 0**, auto-detected the game folder (`staging4 [OK]`, build `27634278`), Workshop `5275590`, the player profile, `.NET 8.0.33`, `WebView2 159.0.4402.78`, flagged live broken `dxgi.dll v1.0.0` (`07d34cf72fa5...`) and local `mods\dq_g350d_45` duplicate warning without touching game files.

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
