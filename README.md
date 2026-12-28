[![Support on Boosty](https://raw.githubusercontent.com/druidqwerty/DirtTownModInstaller/546f5bd9c95763cec7a40e2a69d65faba80bbc9e/docs/banner.png)](https://boosty.to/lrgpp)

Free and open source. The code is written by an AI; the direction, the testing and the time are mine. If the mod made your game better: [support on Boosty](https://boosty.to/lrgpp).

# Dirt Town Mod Installer (`druidqwerty`)

**v2.3.0 · Dirt Town (`AppID 5275590`) · Plain-Text Single-File `.bat` (Zero `.exe`)** — [Русский](#русский)

## English

A single-file, 100% readable, plain-text Windows batch installer and launch rescue tool (`DirtTownModInstaller.bat`) built exclusively for **druidqwerty**'s (`SteamID64 76561198068633311`) mods for **Dirt Town**. Works out of the box on stock Windows 10 and Windows 11 (Windows PowerShell 5.1+) with **zero `.exe` binaries**, zero obfuscation, and zero third-party runtimes.

> **Why GitHub Releases (not Steam Workshop)?** Dirt Town's Steam Workshop rules prohibit DLLs, `.exe` executables, installers, and OS scripts, so `DirtTownModInstaller.bat` is distributed directly via [GitHub Releases](https://github.com/druidqwerty/DirtTownModInstaller/releases/latest) (and bundled inside the [All-in-One Offline Mod Pack](https://github.com/druidqwerty/DirtTownModPack/releases/latest)) where every single line of code can be inspected in Notepad before running. All four DLL/EXE mods (`Mod Economy`, `Dirt Town Radio`, `Character Skins`, `Fast Load`) are **guide-only** on Steam Workshop and are installed from a local offline bundle or GitHub Releases through this single unified installer.

### What It Manages (Strictly Author's Mods Only)
- **[Dirt Town: Mod Economy (`3862247526`, guide-only WS)](https://steamcommunity.com/sharedfiles/filedetails/?id=3862247526)** ([GitHub](https://github.com/druidqwerty/DirtTownModEconomy)) — `VERSION.dll` + `mod_shop_prices.toml`, installed from Local Bundle or GitHub Releases; preserves `mod_shop_prices.local.toml`, `.bak`, and logs.
- **[Dirt Town Radio (`3862616563`, guide-only WS)](https://steamcommunity.com/sharedfiles/filedetails/?id=3862616563)** ([GitHub](https://github.com/druidqwerty/DirtTownRadio)) — `WINMM.dll` + `DirtRadio.exe` updated strictly as a pair from Local Bundle or GitHub Releases; checks `.NET 8 Desktop Runtime x64` and `WebView2 Runtime`, preserves `%LOCALAPPDATA%\DirtTownRadio\*`.
- **[Dirt Town: Character Skins Pack (`3862873969`, guide-only WS)](https://steamcommunity.com/sharedfiles/filedetails/?id=3862873969)** ([GitHub](https://github.com/druidqwerty/DirtTownCharacterSkins)) — `dxgi.dll` + `character_skins/` (**40 detailed 3D outfits** + F8 Wardrobe), installed from Local Bundle or GitHub Releases; detects broken `dxgi.dll v1.0.0`, preserves `character_skins_config.toml`.
- **[Dirt Town: Fast Load (`3864281015`, guide-only WS)](https://steamcommunity.com/sharedfiles/filedetails/?id=3864281015)** ([GitHub](https://github.com/druidqwerty/DirtTownFastLoad)) — `WinPixEventRuntime.dll` (~4× faster mod preview rendering + per-item hardlink cache, `data_stamp` disk cache `4.6s -> <1ms`, `PackMmap` + RAM LRU, GPU stall skip), installed from Local Bundle or GitHub Releases; preserves `fast_load_config.toml`, `fast_load_data_stamp.cache`, and logs.
- **[Mercedes-Benz G 350 d | Station Wagon 4.5 Pack (`3862313240`)](https://steamcommunity.com/sharedfiles/filedetails/?id=3862313240)** ([GitHub](https://github.com/druidqwerty/DirtTownG350d)) — native Format 2 mod with **8 W464 G 350 d expedition units** (Station Wagon 4.5, High Trail, Snowcat, Expedition 6x6, 6x6 Crane, 6x6 Heavy Tipper, Plow, Expedition Ramp Trailer); detects Steam Workshop auto-management, blocks accidental duplicate `mods\dq_g350d_45` installs while subscribed (from both GitHub and local bundle), and never deletes an existing local copy automatically.
- **Auto-discovery of future author mods** via public Steam Workshop API with strict `creator == 76561198068633311` and `consumer_app_id == 5275590` verification (foreign subscribed items are never listed or touched), plus full offline resilience via embedded `catalog.json`.

### Features and safeguards
- **First-class Offline Local Bundle support (`v2.1.0`):** drop `DirtTownModInstaller.bat` inside the extracted [All-in-One Mod Pack](https://github.com/druidqwerty/DirtTownModPack/releases/latest) (next to `PACK_MANIFEST.json`) or pass `--bundle-dir <path>` / `--source bundle`. Automatically starts in instant offline `Local Bundle Archive (Pack <ver>, offline)` mode with zero network requests, cross-checks `PACK_MANIFEST.json` against root `SHA256SUMS.txt` (fail-closed on hash mismatch, conflict, missing required binary hash, or unsafe path), and never persists `bundle` into `config.json`.
- **Auto-detection & `staging5` branch guard:** automatically finds Steam, Dirt Town (`dirttown.exe` + `data.pack`), `appmanifest_5275590.acf` (`BetaKey == "staging5"` + `buildid`), Workshop (`5275590`), and saves (`%APPDATA%\Dirt Town\<account_id>`). Prominently warns and blocks CLI DLL installs if Dirt Town is not on Steam beta branch `staging5` (including legacy `staging4` and `public`; override with `--allow-non-staging5`, `--force-branch`, or legacy alias `--allow-non-staging4`).
- **Triple install source with guide-only protection:** automatically selects **Local Bundle** when a sibling `PACK_MANIFEST.json` is present, otherwise defaults to **GitHub Releases** (always latest CI-attested builds with `SHA256SUMS.txt`). Optional switch `[5]` cycles `Local Bundle -> GitHub Releases -> Local Steam Workshop` (or `GitHub <-> Workshop` standalone); guide-only DLL/EXE items show `WS <id> (guide)`, never trigger false stale-cache warnings, and offer to install from GitHub Releases instead of failing with `Missing required file`.
- **Diagnose & Repair Launch (`[3]`):** checks `staging5`, running processes, installed DLLs (including broken `dxgi.dll v1.0.0` detection), duplicate `mods\dq_g350d_45`, and `.NET 8` / `WebView2`. Offers **Safe Clean** (back up and remove recognized author loaders; other loaders may remain), **Update broken/outdated mods** (from GitHub Releases, or from Local Bundle whenever selected), or **Rollback last backup**.
- **Automatic SHA-256 backups & byte-exact Rollback (`[4]`):** backs up affected game files and optional `saves/` + `player/` to `%LOCALAPPDATA%\DirtTownModInstaller\backups\` before every operation, verifies SHA-256 before and after restore, and triggers automatic rollback on copy failure.
- **Strict protections:** refuses to run while `dirttown.exe` or `DirtRadio.exe` is running, blocks unknown DLLs by default (avoid `--allow-foreign`), blocks stale Steam Workshop cache downgrades, blocks Zip-Slip (`../` or rooted paths) during ZIP extraction, and works from any folder path (including spaces, Cyrillic, `&`, `'`, `()`, `%`).
- **Interactive RU/EN menu + full CLI:** auto-detects Windows UI language (`[L]` toggles RU/EN anytime), never installs everything silently without your selection.

### Before installing or rolling back
- **G 350 d 1.3.1 → 1.3.2:** the installer backs up and removes the obsolete `g350d_park.wav` only when the verified new inventory matches, the previous install and profile are recorded and the sound still matches the original SHA-256. Modified or untracked copies stay in place. Rolling back the update restores a removed sound.
- **Bundle mode:** `--install all` and `[1] → [A]` check each selected mod before writing game or profile files. The pack needs schema 1, `PACK_MANIFEST.json`, root `SHA256SUMS.txt` and matching per-mod inventories. An older pack such as 1.0.1 lacks Fast Load: select an included mod by ID or use the complete pack. A Steam-managed G 350 d is skipped by default. A damaged sibling manifest stops automatic source selection rather than going online. Use only trusted bundles: internal checksums detect corruption, not publisher identity.
- **Recovery:** each mod has a separate backup; a late disk error can leave earlier mods installed. Roll back in reverse order, using the original game/profile paths. If another loader or edited file now occupies a target, move it to a safe place first. Old backups without recorded output hashes may require the original installer state. Saves are restored only with explicit consent (`--restore-saves`). Put custom prices in `mod_shop_prices.local.toml`, not the replaceable default price table.
- New remote entries are informational until included in the installer. The local catalog controls destinations, loader checks and protected files. With an installation record, uninstall leaves untracked files in asset directories alone. Back up manually installed directories before uninstalling.

### How to Use
1. **Standalone (online updates):** download **`DirtTownModInstaller.bat`** (or the `.zip`) from [GitHub Releases](https://github.com/druidqwerty/DirtTownModInstaller/releases/latest), or
   **All-in-One Offline Bundle:** download and extract the complete pack from [DirtTownModPack Releases](https://github.com/druidqwerty/DirtTownModPack/releases/latest) — `DirtTownModInstaller.bat` inside automatically detects the sibling `PACK_MANIFEST.json`.
2. Optional: open `DirtTownModInstaller.bat` in Notepad to inspect the plain-text code.
3. Double-click **`DirtTownModInstaller.bat`** from any folder and follow the interactive menu.

### CLI Mode (Automation / Scripting)
```bat
DirtTownModInstaller.bat --status [--offline] [--lang en|ru] [--bundle-dir <path>]
DirtTownModInstaller.bat --diagnose
DirtTownModInstaller.bat --repair-clean
DirtTownModInstaller.bat --install <id|all> [--source github|workshop|bundle] [--bundle-dir <path>] [--dry-run]
DirtTownModInstaller.bat --uninstall character_skins
DirtTownModInstaller.bat --rollback <backup_id_or_path> [--restore-saves]
```

### Run Automated Tests
```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File tests\test_bat_installer.ps1 -NoNetwork
```

Copyright (c) 2026 druidqwerty. MIT License.

---

## Русский

Бесплатно, исходники открыты. Код пишет нейросеть, а с меня — постановка задач, тесты и время. Если мод сделал игру лучше: [поддержать на Boosty](https://boosty.to/lrgpp).

Однофайловый, полностью читаемый текстовый `.bat`-установщик и инструмент восстановления запуска (`DirtTownModInstaller.bat`), созданный строго для модов **druidqwerty** (`SteamID64 76561198068633311`) для **Dirt Town**. Работает на штатной Windows 10 и Windows 11 (Windows PowerShell 5.1+) — **без `.exe`-файлов**, без обфускации и без сторонних зависимостей.

> **Почему GitHub Releases (а не Steam Workshop)?** Правила Steam Workshop Dirt Town запрещают DLL, `.exe`, установщики и системные скрипты, поэтому `DirtTownModInstaller.bat` распространяется напрямую через [GitHub Releases](https://github.com/druidqwerty/DirtTownModInstaller/releases/latest) (а также входит в единый оффлайн-архив [DirtTownModPack](https://github.com/druidqwerty/DirtTownModPack/releases/latest)) — файл можно открыть в Блокноте и проверить каждую строку перед запуском. Все четыре DLL/EXE-мода (`Mod Economy`, `Dirt Town Radio`, `Character Skins`, `Fast Load`) в Steam Workshop работают в режиме **guide-only** (только текстовый гайд) и ставятся из локального архива или с GitHub Releases через этот единый установщик.

### Какие моды поддерживаются (строго только моды автора)
- **[Экономика модов / Mod Economy (`3862247526`, guide-only WS)](https://steamcommunity.com/sharedfiles/filedetails/?id=3862247526)** ([GitHub](https://github.com/druidqwerty/DirtTownModEconomy)) — `VERSION.dll` + `mod_shop_prices.toml`, ставится из локального архива или с GitHub Releases; сохраняет личный `mod_shop_prices.local.toml`, `.bak` и логи.
- **[Радио Dirt Town / Dirt Town Radio (`3862616563`, guide-only WS)](https://steamcommunity.com/sharedfiles/filedetails/?id=3862616563)** ([GitHub](https://github.com/druidqwerty/DirtTownRadio)) — `WINMM.dll` + `DirtRadio.exe` (обновляются строго парой из локального архива или с GitHub Releases), проверяет `.NET 8 Desktop Runtime x64` и `WebView2 Runtime`, не трогает `%LOCALAPPDATA%\DirtTownRadio\*`.
- **[Набор скинов персонажей (`3862873969`, guide-only WS)](https://steamcommunity.com/sharedfiles/filedetails/?id=3862873969)** ([GitHub](https://github.com/druidqwerty/DirtTownCharacterSkins)) — `dxgi.dll` + `character_skins/` (**40 детальных 3D-образов** + Гардероб по F8), ставится из локального архива или с GitHub Releases; распознаёт устаревший проблемный `dxgi.dll v1.0.0`, сохраняет `character_skins_config.toml`.
- **[Ускоритель загрузки / Dirt Town: Fast Load (`3864281015`, guide-only WS)](https://steamcommunity.com/sharedfiles/filedetails/?id=3864281015)** ([GitHub](https://github.com/druidqwerty/DirtTownFastLoad)) — `WinPixEventRuntime.dll` (ускорение генерации превью модов ~в 4 раза + попредметный hardlink-кэш, кэш `data_stamp` `4,6 с -> <1 мс`, `PackMmap` + LRU и пропуск простоев GPU), ставится из локального архива или с GitHub Releases; сохраняет `fast_load_config.toml`, `fast_load_data_stamp.cache` и логи.
- **[Mercedes-Benz G 350 d | Пак Station Wagon 4.5 (`3862313240`)](https://steamcommunity.com/sharedfiles/filedetails/?id=3862313240)** ([GitHub](https://github.com/druidqwerty/DirtTownG350d)) — нативный мод формата 2 с **8 единицами техники W464 G 350 d** (Station Wagon 4.5, High Trail, Snowcat, Expedition 6x6, 6x6 Crane / КМУ, 6x6 Heavy Tipper / самосвал, Plow / отвал, Expedition Ramp Trailer / экспедиционный прицеп); определяет подключение через Steam Workshop, блокирует случайную установку дубля `mods\dq_g350d_45` при активной подписке (как с GitHub, так и из локального архива) и никогда не удаляет существующую локальную копию сам.
- **Автообнаружение будущих модов автора** со строгой проверкой `creator == 76561198068633311` и `consumer_app_id == 5275590` (чужие подписки Workshop никогда не показываются и не затрагиваются) + полная работа оффлайн за счёт встроенного `catalog.json`.

### Безопасность и возможности
- **Полноценная оффлайн-установка из локального архива (`v2.1.0`):** при запуске рядом с `PACK_MANIFEST.json` (из распакованного архива [DirtTownModPack](https://github.com/druidqwerty/DirtTownModPack/releases/latest)) или с флагами `--bundle-dir <path>` / `--source bundle` установщик мгновенно запускается в режиме `Локальный архив (Pack <ver>, оффлайн)` без сетевых запросов, сверяет `PACK_MANIFEST.json` с `SHA256SUMS.txt` (fail-closed при подмене, конфликте хэшей, отсутствии обязательного SHA-256 или небезопасном пути) и никогда не записывает `bundle` в `config.json`.
- **Автопоиск и контроль ветки `staging5`:** автоматически находит Steam, папку Dirt Town (`dirttown.exe` + `data.pack`), `appmanifest_5275590.acf` (`BetaKey == "staging5"` + `buildid`), Workshop (`5275590`) и сейвы (`%APPDATA%\Dirt Town\<account_id>`). Предупреждает и блокирует CLI-установку DLL-модов, если игра не на бета-ветке Steam `staging5` (включая устаревшую `staging4` и `public`; обход: `--allow-non-staging5`, `--force-branch` или совместимый алиас `--allow-non-staging4`).
- **Три источника установки и защита guide-only:** при наличии локального `PACK_MANIFEST.json` по умолчанию выбирается **Локальный архив**, иначе — **GitHub Releases** (всегда актуальные CI-сборки с `SHA256SUMS.txt`). Переключатель `[5]` циклически меняет `Локальный архив -> GitHub Releases -> Локальный Steam Workshop` (или `GitHub <-> Workshop` без архива); guide-only DLL/EXE-моды отображаются как `WS <id> (гайд)`, не дают ложных предупреждений об устаревшем кэше и предлагают установку напрямую с GitHub Releases вместо ошибки `отсутствует обязательный файл`.
- **Диагностика и починка запуска (`[3]`):** проверяет ветку `staging5`, запущенные процессы, DLL-загрузчики (включая обнаружение проблемного `dxgi.dll v1.0.0`), дубликат `mods\dq_g350d_45`, `.NET 8` и `WebView2`. Предлагает **Safe Clean** (резервная копия и удаление распознанных загрузчиков автора; другие загрузчики могут остаться), **Обновление проблемных модов** (с GitHub Releases или из выбранного локального архива) или **Откат последнего бэкапа**.
- **Авто-бэкапы и побайтовый откат (`[4]`):** сохраняет затрагиваемые файлы игры и опционально `saves/` + `player/` в `%LOCALAPPDATA%\DirtTownModInstaller\backups\` перед каждой операцией, проверяет SHA-256 до и после восстановления, делает авто-откат при сбое записи.
- **Жёсткие защитные барьеры:** блокирует работу при запущенных `dirttown.exe` / `DirtRadio.exe`, по умолчанию не перезаписывает и не удаляет неизвестные DLL (не включайте `--allow-foreign`), блокирует даунгрейд на устаревший кэш Workshop, защищает распаковку от Zip-Slip (`../`), работает из любой папки (пробелы, кириллица, `&`, `'`, `()`, `%`).
- **Интерактивное меню RU/EN + CLI:** язык определяется по Windows (`[L]` переключает RU/EN в любой момент), ничего не устанавливается без явного выбора пользователя.

### Перед установкой и откатом
- **G 350 d 1.3.1 → 1.3.2:** установщик переносит устаревший `g350d_park.wav` в резервную копию и удаляет его только при точном совпадении проверенного состава новой версии, наличии записи прежней установки и подтверждении профиля и исходного SHA-256. Изменённый или неучтённый звук остаётся. Откат обновления возвращает удалённый файл.
- **Локальный архив:** `--install all` и `[1] → [A]` проверяют все выбранные моды до записи в игру или профиль. Нужны `PACK_MANIFEST.json` формата 1, корневой `SHA256SUMS.txt` и совпадающие списки файлов каждого мода. В старом паке 1.0.1 нет Fast Load: установите нужные моды по одному или возьмите полный набор. При подписке на G 350 d установщик пропустит его. Если соседний манифест повреждён, автоматического перехода к сети не будет. Внутренние суммы выявляют повреждения, но не подтверждают авторство архива.
- **Восстановление:** на каждый мод создаётся отдельная копия. При ошибке диска ранее установленные моды могут остаться. Откатывайте их в обратном порядке с исходными путями игры и профиля. Если файл после установки изменился или его заменил другой загрузчик, предварительно перенесите его в безопасное место. Для старых копий без хэшей установленных файлов может потребоваться исходная запись установщика. Сейвы возвращаются только с явного согласия (`--restore-saves`). Личные цены храните в `mod_shop_prices.local.toml`, а не в заменяемой таблице по умолчанию.
- Пока новый мод не вошёл во встроенный каталог, удалённая запись о нём только информационная. Пути, защиту загрузчиков и настроек определяет сам установщик. При наличии записи об установке удаление пропускает посторонние файлы в папках ресурсов. Перед удалением вручную поставленных модов сохраните копии этих папок.

### Как запустить
1. **Отдельный установщик (онлайн-обновления):** скачайте **`DirtTownModInstaller.bat`** (или `.zip`) с [GitHub Releases](https://github.com/druidqwerty/DirtTownModInstaller/releases/latest), либо
   **Единый оффлайн-архив (All-in-One):** скачайте и распакуйте полный пак с [DirtTownModPack Releases](https://github.com/druidqwerty/DirtTownModPack/releases/latest) — `DirtTownModInstaller.bat` внутри сам обнаружит `PACK_MANIFEST.json`.
2. При желании откройте `DirtTownModInstaller.bat` в Блокноте и просмотрите исходный текст.
3. Запустите **`DirtTownModInstaller.bat`** двойным кликом из любой папки и выберите нужное действие в меню.

Copyright (c) 2026 druidqwerty. Лицензия MIT.
