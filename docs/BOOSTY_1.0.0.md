Title / Заголовок: Dirt Town Mod Installer — Safe .bat Manager & Launch Rescue for druidqwerty's Mods / Установщик модов Dirt Town (druidqwerty) — текстовый .bat и починка запуска

[![Support on Boosty](https://raw.githubusercontent.com/druidqwerty/DirtTownModInstaller/546f5bd9c95763cec7a40e2a69d65faba80bbc9e/docs/banner.png)](https://boosty.to/lrgpp)

---

## English

Free and open source. The code is written by an AI; the direction, the testing and the time are mine. If the mod made your game better: [support on Boosty](https://boosty.to/lrgpp).

**Dirt Town Mod Installer (`v2.0.1`)** is a single-file, 100% readable plain-text Windows **`.bat`** installer and launch rescue tool (`DirtTownModInstaller.bat`, **zero `.exe` binaries**, zero obfuscation, stock Windows 10/11 PowerShell 5.1+) built exclusively to install, verify, update, repair, and safely roll back **druidqwerty**'s mods for **Dirt Town (`AppID 5275590`)**.

> **Why GitHub Releases?** Dirt Town's Steam Workshop rules prohibit executables, installers, DLLs, and OS scripts. All three DLL/EXE mods (`Mod Economy`, `Dirt Town Radio`, `Character Skins`) are **guide-only** on Steam Workshop, so `DirtTownModInstaller.bat` acts as the unified GitHub Releases installer for all author mods — every single line of code is readable in Notepad and verified with `SHA256SUMS.txt` + SLSA Build Provenance.

### Supported Mods (Strictly Author's Mods Only)
Verifies `creator == 76561198068633311` and `consumer_app_id == 5275590` — foreign Workshop subscriptions are never shown or touched:
- **[Dirt Town: Mod Economy (`3862247526`, guide-only WS)](https://steamcommunity.com/sharedfiles/filedetails/?id=3862247526)** (`VERSION.dll` + `mod_shop_prices.toml`, GitHub Releases) — preserves `mod_shop_prices.local.toml` and backups.
- **[Dirt Town: Character Skins Pack (`3862873969`, guide-only WS)](https://steamcommunity.com/sharedfiles/filedetails/?id=3862873969)** (`dxgi.dll` + `character_skins/`, 20 3D outfits + F8 Wardrobe, GitHub Releases) — detects broken `dxgi.dll v1.0.0`, preserves `character_skins_config.toml`.
- **[Dirt Town Radio (`3862616563`, guide-only WS)](https://steamcommunity.com/sharedfiles/filedetails/?id=3862616563)** (`WINMM.dll` + `DirtRadio.exe` strictly as a pair, GitHub Releases) — checks `.NET 8 Desktop` & `WebView2` runtimes and preserves `%LOCALAPPDATA%\DirtTownRadio\*`.
- **[Mercedes-Benz G 350 d | Station Wagon 4.5 Pack (`3862313240`)](https://steamcommunity.com/sharedfiles/filedetails/?id=3862313240)** — detects Steam Workshop auto-management, blocks accidental duplicate `mods\dq_g350d_45` installs (even from GitHub), and never deletes an existing local copy automatically.
- **Auto-discovers future Dirt Town mods** published by `druidqwerty`, with full offline support via embedded `catalog.json`.

### Key Safety Features & Rescue Tool
- **Auto-detection & `staging4` branch guard:** detects Steam, Dirt Town, `appmanifest_5275590.acf` (`BetaKey == "staging4"`), Workshop, and saves automatically; warns clearly before installing DLL mods on non-`staging4` branches.
- **Diagnose & Repair Launch (`[3]`):** detects non-`staging4`, broken `dxgi.dll v1.0.0`, foreign DLLs, duplicate `mods\dq_g350d_45`, and missing `.NET 8` / `WebView2`; offers **Safe Clean** (backup + 100% vanilla launch restore), **Update broken mods from GitHub**, or **Rollback last backup**.
- **Dual install source with guide-only awareness:** defaults to **GitHub Releases** (always latest CI-attested builds), with optional switch `[5]` to **Local Steam Workshop** (guide-only DLL/EXE mods display `WS <id> (guide)` and clearly route installs to GitHub Releases).
- **Automatic SHA-256 backups & byte-exact Rollback (`[4]`):** backs up affected game files + optional `saves/` and `player/` before every operation, verifies SHA-256 before and after restore, blocks stale Workshop cache downgrades, foreign DLL overwrites, Zip-Slip archives, and active `dirttown.exe` / `DirtRadio.exe` processes.
- **Bilingual RU/EN interactive menu + full CLI** (`--status`, `--diagnose`, `--repair-clean`, `--install`, `--uninstall`, `--rollback`, `--offline`, `--dry-run`).

### How to Run
- **GitHub Releases:** Download **`DirtTownModInstaller.bat`** (or the `.zip`) from [GitHub Releases](https://github.com/druidqwerty/DirtTownModInstaller/releases/latest) and double-click it from any folder (spaces, Cyrillic, `&`, `'`, `()` fully supported).
- **GitHub (source, releases, `SHA256SUMS.txt` & SLSA Build Provenance):** https://github.com/druidqwerty/DirtTownModInstaller

Copyright (c) 2026 druidqwerty. MIT License.

---

## Русский

Бесплатно, исходники открыты. Код пишет нейросеть, а с меня — постановка задач, тесты и время. Если мод сделал игру лучше: [поддержать на Boosty](https://boosty.to/lrgpp).

**Dirt Town Mod Installer (`v2.0.1`)** — однофайловый, полностью читаемый текстовый **`.bat`**-установщик и инструмент восстановления запуска (`DirtTownModInstaller.bat`, **без `.exe`**, без обфускации, работает на стандартной Windows 10/11 PowerShell 5.1+), созданный строго для установки, проверки, обновления, починки и безопасного отката модов **druidqwerty** для **Dirt Town (`AppID 5275590`)**.

> **Почему GitHub Releases?** Правила Steam Workshop Dirt Town запрещают исполняемые файлы, установщики, DLL и системные скрипты. Все три DLL/EXE-мода (`Mod Economy`, `Dirt Town Radio`, `Character Skins`) в Steam Workshop переведены в режим **guide-only** (только текстовый гайд), поэтому `DirtTownModInstaller.bat` выступает единым установщиком всех модов автора с GitHub Releases — весь код можно открыть в Блокноте и проверить по `SHA256SUMS.txt` + SLSA Build Provenance.

### Поддерживаемые моды (строго только моды автора)
Проверяет `creator == 76561198068633311` и `consumer_app_id == 5275590` — чужие подписки Workshop никогда не показываются и не затрагиваются:
- **[Dirt Town: Mod Economy (`3862247526`, guide-only WS)](https://steamcommunity.com/sharedfiles/filedetails/?id=3862247526)** (`VERSION.dll` + `mod_shop_prices.toml`, GitHub Releases) — сохраняет личный `mod_shop_prices.local.toml` и бэкапы.
- **[Набор скинов персонажей (`3862873969`, guide-only WS)](https://steamcommunity.com/sharedfiles/filedetails/?id=3862873969)** (`dxgi.dll` + `character_skins/`, 20 3D-образов + Гардероб F8, GitHub Releases) — распознаёт проблемный `dxgi.dll v1.0.0` и сохраняет `character_skins_config.toml`.
- **[Dirt Town Radio (`3862616563`, guide-only WS)](https://steamcommunity.com/sharedfiles/filedetails/?id=3862616563)** (`WINMM.dll` + `DirtRadio.exe` строго парой, GitHub Releases) — проверяет `.NET 8 Desktop` и `WebView2`, не трогает `%LOCALAPPDATA%\DirtTownRadio\*`.
- **[Mercedes-Benz G 350 d | Пак Station Wagon 4.5 (`3862313240`)](https://steamcommunity.com/sharedfiles/filedetails/?id=3862313240)** — распознаёт автозагрузку из Steam Workshop, блокирует установку дубля `mods\dq_g350d_45` при активной подписке (даже с GitHub) и никогда не удаляет локальную копию сам.
- **Автообнаружение новых модов автора** и полная работа оффлайн за счёт встроенного `catalog.json`.

### Безопасность и инструмент починки запуска
- **Автопоиск путей и контроль ветки `staging4`:** находит Steam, Dirt Town, `appmanifest_5275590.acf` (`BetaKey == "staging4"`), Workshop и сейвы; предупреждает и просит подтверждения перед установкой DLL-модов на другой ветке.
- **Диагностика и починка запуска (`[3]`):** проверяет ветку `staging4`, проблемный `dxgi.dll v1.0.0`, чужие DLL, дубликат `mods\dq_g350d_45`, `.NET 8` и `WebView2`; предлагает **Safe Clean** (бэкап + возврат к 100% ванильному запуску), обновление проблемных модов с GitHub или откат последнего бэкапа.
- **Два источника установки и поддержка guide-only:** по умолчанию **GitHub Releases** (всегда актуальные CI-сборки), с переключением `[5]` на **Локальный Steam Workshop** (guide-only DLL/EXE-моды отображаются как `WS <id> (гайд)` и направляют установку на GitHub Releases).
- **Авто-бэкапы с SHA-256 и побайтовый откат (`[4]`):** бэкапит затрагиваемые файлы игры + опционально `saves/` и `player/` перед каждой операцией, проверяет SHA-256 до и после отката, блокирует даунгрейд на старый кэш Workshop, перезапись чужих DLL, Zip-Slip и работу при запущенных `dirttown.exe` / `DirtRadio.exe`.
- **Двуязычное меню RU/EN + полный CLI** (`--status`, `--diagnose`, `--repair-clean`, `--install`, `--uninstall`, `--rollback`, `--offline`, `--dry-run`).

### Как запустить
- **GitHub Releases:** скачайте **`DirtTownModInstaller.bat`** (или `.zip`) с [GitHub Releases](https://github.com/druidqwerty/DirtTownModInstaller/releases/latest) и запустите двойным кликом из любой папки (пробелы, кириллица, `&`, `'`, `()` полностью поддерживаются).
- **GitHub (исходный код, релизы, `SHA256SUMS.txt` и SLSA Build Provenance):** https://github.com/druidqwerty/DirtTownModInstaller

Copyright (c) 2026 druidqwerty. Лицензия MIT.
