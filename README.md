[![Support on Boosty](https://raw.githubusercontent.com/druidqwerty/DirtTownModInstaller/546f5bd9c95763cec7a40e2a69d65faba80bbc9e/docs/banner.png)](https://boosty.to/lrgpp)

Free and open source. The code is written by an AI; the direction, the testing and the time are mine. If the mod made your game better: [support on Boosty](https://boosty.to/lrgpp).

# Dirt Town Mod Installer (`druidqwerty`)

**v1.0.0 · Dirt Town (`AppID 5275590`) · Standalone Native Win32 x64** — [Русский](#русский)

## English

A single-file native Windows installer and mod manager exclusively for **druidqwerty**'s (`SteamID64 76561198068633311`) mods for **Dirt Town**. Built in C++20 with static MSVC runtime (`/MT`) and native Win32 UI — no .NET, Python, or WebView2 required.

### What It Manages (Strictly Author's Mods Only)
- **[Dirt Town: Mod Economy (`3862247526`)](https://steamcommunity.com/sharedfiles/filedetails/?id=3862247526)** (`VERSION.dll` + `mod_shop_prices.toml`) — preserves `mod_shop_prices.local.toml`, `.bak`, and player ledger.
- **[Dirt Town Radio (`3862616563`)](https://steamcommunity.com/sharedfiles/filedetails/?id=3862616563)** (`WINMM.dll` + `DirtRadio.exe` updated strictly as a pair) — checks `.NET 8 Desktop Runtime` and `WebView2 Runtime`, preserves `%LOCALAPPDATA%\DirtTownRadio\*`.
- **[Dirt Town: Character Skins Pack (`3862873969`)](https://steamcommunity.com/sharedfiles/filedetails/?id=3862873969)** (`dxgi.dll` + `character_skins/`, 20 3D outfits + F8 Wardrobe) — preserves `character_skins_config.toml`.
- **[Mercedes-Benz G 350 d | Station Wagon 4.5 Pack (`3862313240`)](https://steamcommunity.com/sharedfiles/filedetails/?id=3862313240)** (native Format 2 mod) — detects Steam Workshop auto-management, warns about duplicate local copies in `mods\dq_g350d_45` without ever deleting them automatically, or installs locally from GitHub Releases if unsubscribed.
- **Auto-discovery of future author mods** via public Steam Workshop API with strict `creator == 76561198068633311` and `consumer_app_id == 5275590` verification (foreign subscribed items are never listed or touched), plus full offline resilience via embedded `catalog.json`.

### Key Features & Safety Guarantees
- **Auto-detection with manual fallback:** finds Steam, Workshop (`5275590`), Dirt Town (`dirttown.exe`), and profile/saves (`%APPDATA%\Dirt Town\<account_id>`) automatically; supports manual folder pickers.
- **Dual install source:** installs directly from local Steam Workshop folders (primary) or downloads verified CI releases from GitHub Releases (alternative).
- **Automatic backup before every install, update, or uninstall** in `%LOCALAPPDATA%\DirtTownModInstaller\backups\` (affected game files + optional `saves/` and `player/` backup with SHA-256 manifest).
- **One-click byte-exact Rollback** with pre- and post-restore SHA-256 verification and automatic rollback on copy failure.
- **Foreign file protection:** refuses to silently overwrite or delete unrecognized `VERSION.dll` / `WINMM.dll` / `dxgi.dll` loaders, and refuses to modify files while `dirttown.exe` or `DirtRadio.exe` is running.
- **Stale Steam Workshop cache protection:** never downgrades newer installed game files to an outdated local Workshop cache.
- **Zero-trust ZIP extraction:** verifies `SHA256SUMS.txt`, checks CRC32, and blocks Zip Slip (`../`) paths.

### How to Use
1. **Option 1 (Steam Workshop):** Subscribe to [Dirt Town Mod Installer (`3862873015`)](https://steamcommunity.com/sharedfiles/filedetails/?id=3862873015), open `...\Steam\steamapps\workshop\content\5275590\3862873015\`, and run **`DirtTownModInstaller.exe`**.
2. **Option 2 (GitHub Releases):** Download **`DirtTownModInstaller.exe`** (or the `.zip`) from [GitHub Releases](https://github.com/druidqwerty/DirtTownModInstaller/releases/latest) and run it from any folder.

### Security & Transparency
- Standalone unsigned Win32 executable (~840 KiB, static C++20, zero obfuscation, zero telemetry) depending only on standard Windows DLLs (`KERNEL32`, `USER32`, `GDI32`, `COMCTL32`, `UxTheme`, `SHELL32`, `ADVAPI32`, `ole32`, `WINHTTP`, `bcrypt`).
- Windows SmartScreen or some antivirus engines may show a warning for unsigned open-source `.exe` tools; every release is publicly built on GitHub Actions with `SHA256SUMS.txt` and cryptographic **SLSA Build Provenance** (`actions/attest-build-provenance@v2`).

### CLI Mode (Automation / Scripting)
```powershell
DirtTownModInstaller.exe --cli --status [--offline]
DirtTownModInstaller.exe --cli --install character_skins [--source workshop|github] [--dry-run]
DirtTownModInstaller.exe --cli --uninstall character_skins
DirtTownModInstaller.exe --cli --rollback <backup_dir> [--restore-saves]
```

### Build from Source
```powershell
cmake -B build -G Ninja -DCMAKE_BUILD_TYPE=Release
cmake --build build
ctest --test-dir build --output-on-failure
```

Copyright (c) 2026 druidqwerty. MIT License.

---

## Русский

Бесплатно, исходники открыты. Код пишет нейросеть, а с меня — постановка задач, тесты и время. Если мод сделал игру лучше: [поддержать на Boosty](https://boosty.to/lrgpp).

Автономный единый `.exe`-установщик и менеджер модов **druidqwerty** (`SteamID64 76561198068633311`) для **Dirt Town**. Написан на C++20 со статическим рантаймом (`/MT`) и нативным интерфейсом Win32 — не требует установки .NET, Python или WebView2.

### Какие моды поддерживаются (строго только моды автора)
- **[Экономика модов / Mod Economy (`3862247526`)](https://steamcommunity.com/sharedfiles/filedetails/?id=3862247526)** (`VERSION.dll` + `mod_shop_prices.toml`) — сохраняет личный `mod_shop_prices.local.toml`, `.bak` и реестр покупок.
- **[Радио Dirt Town / Dirt Town Radio (`3862616563`)](https://steamcommunity.com/sharedfiles/filedetails/?id=3862616563)** (`WINMM.dll` + `DirtRadio.exe` обновляются строго парой) — проверяет `.NET 8 Desktop Runtime` и `WebView2 Runtime`, не трогает `%LOCALAPPDATA%\DirtTownRadio\*`.
- **[Набор скинов персонажей (`3862873969`)](https://steamcommunity.com/sharedfiles/filedetails/?id=3862873969)** (`dxgi.dll` + `character_skins/`, 20 3D-образов + Гардероб по F8) — сохраняет `character_skins_config.toml`.
- **[Mercedes-Benz G 350 d | Пак Station Wagon 4.5 (`3862313240`)](https://steamcommunity.com/sharedfiles/filedetails/?id=3862313240)** (нативный мод формата 2) — распознаёт автоматическую загрузку через Steam Workshop, мягко предупреждает при наличии локальной копии `mods\dq_g350d_45` (никогда не удаляет её сам), а без подписки умеет установить с GitHub.
- **Автообнаружение будущих модов автора** со строгой проверкой `creator == 76561198068633311` и `consumer_app_id == 5275590` (чужие подписки Workshop никогда не показываются и не затрагиваются). Полная работа без интернета за счёт встроенного `catalog.json`.

### Безопасность и возможности
- **Автопоиск путей** (Steam, Workshop `5275590`, папка Dirt Town и профиль/сейвы) с возможностью выбора вручную.
- **Два источника установки:** из локальных папок Steam Workshop (основной) и с GitHub Releases (альтернативный).
- **Автоматический бэкап перед каждой операцией** в `%LOCALAPPDATA%\DirtTownModInstaller\backups\` (копия затрагиваемых файлов + опциональный бэкап `saves/` и `player/` с SHA-256 манифестом).
- **Побайтовый откат (Rollback)** в 1 клик с проверкой SHA-256 и автоматический откат при сбое записи.
- **Защита чужих файлов и процессов:** не перезаписывает чужие `VERSION.dll` / `WINMM.dll` / `dxgi.dll`, не трогает файлы при запущенных `dirttown.exe` / `DirtRadio.exe`.
- **Защита от устаревшего кэша Steam:** не откатывает свежую установленную версию на устаревший локальный кэш Workshop.
- **Безопасная распаковка ZIP:** сверка `SHA256SUMS.txt`, проверка CRC32, защита от Zip Slip (`../`).

### Как запустить
1. **Способ 1 (Steam Workshop):** подпишитесь на [Dirt Town Mod Installer (`3862873015`)](https://steamcommunity.com/sharedfiles/filedetails/?id=3862873015), откройте `...\Steam\steamapps\workshop\content\5275590\3862873015\` и запустите **`DirtTownModInstaller.exe`**.
2. **Способ 2 (GitHub Releases):** скачайте **`DirtTownModInstaller.exe`** (или `.zip`) с [GitHub Releases](https://github.com/druidqwerty/DirtTownModInstaller/releases/latest) и запустите из любой папки.

### Прозрачность сборки
- Автономный неподписанный Win32-файл (~840 КБ, открытый C++20 без обфускации и телеметрии), использует только системные DLL Windows.
- SmartScreen или отдельные антивирусы могут предупреждать о неподписанном `.exe` с открытым кодом — каждый релиз собирается публично в GitHub Actions с `SHA256SUMS.txt` и криптографической аттестацией **SLSA Build Provenance** (`actions/attest-build-provenance@v2`).

Copyright (c) 2026 druidqwerty. Лицензия MIT.
