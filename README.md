[![Support on Boosty](https://raw.githubusercontent.com/druidqwerty/DirtTownModInstaller/546f5bd9c95763cec7a40e2a69d65faba80bbc9e/docs/banner.png)](https://boosty.to/lrgpp)

Free and open source. The code is written by an AI; the direction, the testing and the time are mine. If the mod made your game better: [support on Boosty](https://boosty.to/lrgpp).

# Dirt Town Mod Installer (`druidqwerty`)

**v2.0.1 · Dirt Town (`AppID 5275590`) · Plain-Text Single-File `.bat` (Zero `.exe`)** — [Русский](#русский)

## English

A single-file, 100% readable, plain-text Windows batch installer and launch rescue tool (`DirtTownModInstaller.bat`) built exclusively for **druidqwerty**'s (`SteamID64 76561198068633311`) mods for **Dirt Town**. Works out of the box on stock Windows 10 and Windows 11 (Windows PowerShell 5.1+) with **zero `.exe` binaries**, zero obfuscation, and zero third-party runtimes.

> **Why GitHub Releases (not Steam Workshop)?** Dirt Town's Steam Workshop rules prohibit DLLs, `.exe` executables, installers, and OS scripts, so `DirtTownModInstaller.bat` is distributed directly via [GitHub Releases](https://github.com/druidqwerty/DirtTownModInstaller/releases/latest) where every single line of code can be inspected in Notepad before running. All three DLL/EXE mods (`Mod Economy`, `Dirt Town Radio`, `Character Skins`) are **guide-only** on Steam Workshop and are installed from GitHub Releases through this single unified installer.

### What It Manages (Strictly Author's Mods Only)
- **[Dirt Town: Mod Economy (`3862247526`, guide-only WS)](https://steamcommunity.com/sharedfiles/filedetails/?id=3862247526)** ([GitHub](https://github.com/druidqwerty/DirtTownModEconomy)) — `VERSION.dll` + `mod_shop_prices.toml`, installed from GitHub Releases; preserves `mod_shop_prices.local.toml`, `.bak`, and logs.
- **[Dirt Town Radio (`3862616563`, guide-only WS)](https://steamcommunity.com/sharedfiles/filedetails/?id=3862616563)** ([GitHub](https://github.com/druidqwerty/DirtTownRadio)) — `WINMM.dll` + `DirtRadio.exe` updated strictly as a pair from GitHub Releases; checks `.NET 8 Desktop Runtime x64` and `WebView2 Runtime`, preserves `%LOCALAPPDATA%\DirtTownRadio\*`.
- **[Dirt Town: Character Skins Pack (`3862873969`, guide-only WS)](https://steamcommunity.com/sharedfiles/filedetails/?id=3862873969)** ([GitHub](https://github.com/druidqwerty/DirtTownCharacterSkins)) — `dxgi.dll` + `character_skins/` (20 3D outfits + F8 Wardrobe), installed from GitHub Releases; detects broken `dxgi.dll v1.0.0`, preserves `character_skins_config.toml`.
- **[Mercedes-Benz G 350 d | Station Wagon 4.5 Pack (`3862313240`)](https://steamcommunity.com/sharedfiles/filedetails/?id=3862313240)** ([GitHub](https://github.com/druidqwerty/DirtTownG350d)) — native Format 2 mod; detects Steam Workshop auto-management, blocks accidental duplicate `mods\dq_g350d_45` installs while subscribed (even from GitHub), and never deletes an existing local copy automatically.
- **Auto-discovery of future author mods** via public Steam Workshop API with strict `creator == 76561198068633311` and `consumer_app_id == 5275590` verification (foreign subscribed items are never listed or touched), plus full offline resilience via embedded `catalog.json`.

### Key Features & Safety Guarantees
- **Auto-detection & `staging4` branch guard:** automatically finds Steam, Dirt Town (`dirttown.exe` + `data.pack`), `appmanifest_5275590.acf` (`BetaKey == "staging4"` + `buildid`), Workshop (`5275590`), and saves (`%APPDATA%\Dirt Town\<account_id>`). Prominently warns if Dirt Town is not on Steam beta branch `staging4` before installing DLL mods.
- **Dual install source with guide-only protection:** defaults to **GitHub Releases** (always latest CI-attested builds with `SHA256SUMS.txt`). Optional switch `[5]` selects **Local Steam Workshop** (for native mods like `G 350 d`); guide-only DLL/EXE items show `WS <id> (guide)`, never trigger false stale-cache warnings, and offer to install from GitHub Releases instead of failing with `Missing required file`.
- **Diagnose & Repair Launch (`[3]`):** checks `staging4`, running processes, installed DLLs (including broken `dxgi.dll v1.0.0` detection), duplicate `mods\dq_g350d_45`, and `.NET 8` / `WebView2`. Offers **Safe Clean** (backup + remove all mod DLLs to restore 100% vanilla launch), **Update broken/outdated mods from GitHub**, or **Rollback last backup**.
- **Automatic SHA-256 backups & byte-exact Rollback (`[4]`):** backs up affected game files and optional `saves/` + `player/` to `%LOCALAPPDATA%\DirtTownModInstaller\backups\` before every operation, verifies SHA-256 before and after restore, and triggers automatic rollback on copy failure.
- **Strict protections:** refuses to run while `dirttown.exe` or `DirtRadio.exe` is running, refuses to overwrite/delete unrecognized foreign DLLs, blocks stale Steam Workshop cache downgrades, blocks Zip-Slip (`../` or rooted paths) during ZIP extraction, and works from any folder path (including spaces, Cyrillic, `&`, `'`, `()`, `%`).
- **Interactive RU/EN menu + full CLI:** auto-detects Windows UI language (`[L]` toggles RU/EN anytime), never installs everything silently without your selection.

### How to Use
1. Download **`DirtTownModInstaller.bat`** (or the `.zip`) from [GitHub Releases](https://github.com/druidqwerty/DirtTownModInstaller/releases/latest).
2. Optional: open `DirtTownModInstaller.bat` in Notepad to inspect the plain-text code.
3. Double-click **`DirtTownModInstaller.bat`** from any folder and follow the interactive menu.

### CLI Mode (Automation / Scripting)
```bat
DirtTownModInstaller.bat --status [--offline] [--lang en|ru]
DirtTownModInstaller.bat --diagnose
DirtTownModInstaller.bat --repair-clean
DirtTownModInstaller.bat --install character_skins [--source github|workshop] [--dry-run]
DirtTownModInstaller.bat --uninstall character_skins
DirtTownModInstaller.bat --rollback <backup_id_or_path> [--restore-saves]
```

### Run Automated Tests
```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File tests\test_bat_installer.ps1
```

Copyright (c) 2026 druidqwerty. MIT License.

---

## Русский

Бесплатно, исходники открыты. Код пишет нейросеть, а с меня — постановка задач, тесты и время. Если мод сделал игру лучше: [поддержать на Boosty](https://boosty.to/lrgpp).

Однофайловый, полностью читаемый текстовый `.bat`-установщик и инструмент восстановления запуска (`DirtTownModInstaller.bat`), созданный строго для модов **druidqwerty** (`SteamID64 76561198068633311`) для **Dirt Town**. Работает на штатной Windows 10 и Windows 11 (Windows PowerShell 5.1+) — **без `.exe`-файлов**, без обфускации и без сторонних зависимостей.

> **Почему GitHub Releases (а не Steam Workshop)?** Правила Steam Workshop Dirt Town запрещают DLL, `.exe`, установщики и системные скрипты, поэтому `DirtTownModInstaller.bat` распространяется напрямую через [GitHub Releases](https://github.com/druidqwerty/DirtTownModInstaller/releases/latest) — файл можно открыть в Блокноте и проверить каждую строку перед запуском. Все три DLL/EXE-мода (`Mod Economy`, `Dirt Town Radio`, `Character Skins`) в Steam Workshop работают в режиме **guide-only** (только текстовый гайд) и ставятся с GitHub Releases через этот единый установщик.

### Какие моды поддерживаются (строго только моды автора)
- **[Экономика модов / Mod Economy (`3862247526`, guide-only WS)](https://steamcommunity.com/sharedfiles/filedetails/?id=3862247526)** ([GitHub](https://github.com/druidqwerty/DirtTownModEconomy)) — `VERSION.dll` + `mod_shop_prices.toml`, ставится с GitHub Releases; сохраняет личный `mod_shop_prices.local.toml`, `.bak` и логи.
- **[Радио Dirt Town / Dirt Town Radio (`3862616563`, guide-only WS)](https://steamcommunity.com/sharedfiles/filedetails/?id=3862616563)** ([GitHub](https://github.com/druidqwerty/DirtTownRadio)) — `WINMM.dll` + `DirtRadio.exe` (обновляются строго парой с GitHub Releases), проверяет `.NET 8 Desktop Runtime x64` и `WebView2 Runtime`, не трогает `%LOCALAPPDATA%\DirtTownRadio\*`.
- **[Набор скинов персонажей (`3862873969`, guide-only WS)](https://steamcommunity.com/sharedfiles/filedetails/?id=3862873969)** ([GitHub](https://github.com/druidqwerty/DirtTownCharacterSkins)) — `dxgi.dll` + `character_skins/` (20 3D-образов + Гардероб по F8), ставится с GitHub Releases; распознаёт устаревший проблемный `dxgi.dll v1.0.0`, сохраняет `character_skins_config.toml`.
- **[Mercedes-Benz G 350 d | Пак Station Wagon 4.5 (`3862313240`)](https://steamcommunity.com/sharedfiles/filedetails/?id=3862313240)** ([GitHub](https://github.com/druidqwerty/DirtTownG350d)) — нативный мод формата 2; определяет подключение через Steam Workshop, блокирует случайную установку дубля `mods\dq_g350d_45` при активной подписке (даже с GitHub) и никогда не удаляет существующую локальную копию сам.
- **Автообнаружение будущих модов автора** со строгой проверкой `creator == 76561198068633311` и `consumer_app_id == 5275590` (чужие подписки Workshop никогда не показываются и не затрагиваются) + полная работа оффлайн за счёт встроенного `catalog.json`.

### Безопасность и возможности
- **Автопоиск и контроль ветки `staging4`:** автоматически находит Steam, папку Dirt Town (`dirttown.exe` + `data.pack`), `appmanifest_5275590.acf` (`BetaKey == "staging4"` + `buildid`), Workshop (`5275590`) и сейвы (`%APPDATA%\Dirt Town\<account_id>`). Предупреждает и требует подтверждения, если игра не на бета-ветке Steam `staging4`.
- **Два источника установки и защита guide-only:** по умолчанию **GitHub Releases** (всегда актуальные CI-сборки с `SHA256SUMS.txt`). Переключатель `[5]` выбирает **Локальный Steam Workshop** (для нативных модов вроде `G 350 d`); guide-only DLL/EXE-моды отображаются как `WS <id> (гайд)`, не дают ложных предупреждений об устаревшем кэше и предлагают установку напрямую с GitHub Releases вместо ошибки `отсутствует обязательный файл`.
- **Диагностика и починка запуска (`[3]`):** проверяет ветку `staging4`, запущенные процессы, DLL-загрузчики (включая обнаружение проблемного `dxgi.dll v1.0.0`), дубликат `mods\dq_g350d_45`, `.NET 8` и `WebView2`. Предлагает **Safe Clean** (бэкап + удаление всех DLL-модов для 100% ванильного запуска), **Обновление проблемных модов с GitHub** или **Откат последнего бэкапа**.
- **Авто-бэкапы и побайтовый откат (`[4]`):** сохраняет затрагиваемые файлы игры и опционально `saves/` + `player/` в `%LOCALAPPDATA%\DirtTownModInstaller\backups\` перед каждой операцией, проверяет SHA-256 до и после восстановления, делает авто-откат при сбое записи.
- **Жёсткие защитные барьеры:** блокирует работу при запущенных `dirttown.exe` / `DirtRadio.exe`, не перезаписывает и не удаляет чужие DLL, блокирует даунгрейд на устаревший кэш Workshop, защищает распаковку от Zip-Slip (`../`), работает из любой папки (пробелы, кириллица, `&`, `'`, `()`, `%`).
- **Интерактивное меню RU/EN + CLI:** язык определяется по Windows (`[L]` переключает RU/EN в любой момент), ничего не устанавливается без явного выбора пользователя.

### Как запустить
1. Скачайте **`DirtTownModInstaller.bat`** (или `.zip`) с [GitHub Releases](https://github.com/druidqwerty/DirtTownModInstaller/releases/latest).
2. При желании откройте `DirtTownModInstaller.bat` в Блокноте и просмотрите исходный текст.
3. Запустите **`DirtTownModInstaller.bat`** двойным кликом из любой папки и выберите нужное действие в меню.

Copyright (c) 2026 druidqwerty. Лицензия MIT.
