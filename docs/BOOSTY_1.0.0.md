Title / Заголовок: Dirt Town Mod Installer — 1-Click Manager for druidqwerty's Mods / Установщик модов Dirt Town (druidqwerty) в 1 клик

---

## English

Free and open source. The code is written by an AI; the direction, the testing and the time are mine. If the mod made your game better: [support on Boosty](https://boosty.to/lrgpp).

**Dirt Town Mod Installer (`v1.0.0`)** is a standalone native Windows utility (`DirtTownModInstaller.exe`, ~846 KiB, zero .NET/Python/WebView2 dependencies) built exclusively to install, verify, update, and safely roll back **druidqwerty**'s mods for **Dirt Town (`AppID 5275590`)**.

### Supported Mods (Strictly Author's Mods Only)
Verifies `creator == 76561198068633311` and `consumer_app_id == 5275590` — foreign Workshop subscriptions are never shown or touched:
- **[Dirt Town: Mod Economy (`3862247526`)](https://steamcommunity.com/sharedfiles/filedetails/?id=3862247526)** (`VERSION.dll` + `mod_shop_prices.toml`) — preserves `mod_shop_prices.local.toml` and backups.
- **[Dirt Town: Character Skins Pack (`3862873969`)](https://steamcommunity.com/sharedfiles/filedetails/?id=3862873969)** (`dxgi.dll` + `character_skins/`, 20 3D outfits + F8 Wardrobe) — preserves `character_skins_config.toml`.
- **[Dirt Town Radio (`3862616563`)](https://steamcommunity.com/sharedfiles/filedetails/?id=3862616563)** (`WINMM.dll` + `DirtRadio.exe` updated strictly as a pair) — checks .NET 8 Desktop & WebView2 runtimes and preserves `%LOCALAPPDATA%\DirtTownRadio\*`.
- **[Mercedes-Benz G 350 d | Station Wagon 4.5 Pack (`3862313240`)](https://steamcommunity.com/sharedfiles/filedetails/?id=3862313240)** — detects Steam Workshop auto-management, warns about duplicate local copies without ever deleting them, and supports local GitHub install if unsubscribed.
- **Auto-discovers future Dirt Town mods** published by `druidqwerty`, with full offline support via embedded `catalog.json`.

### Key Safety Features
- **Auto-detects Steam, Workshop, Dirt Town, and saves** with manual folder-picker fallback.
- **Dual install source:** installs from local Steam Workshop folders (primary) or verified GitHub Releases (alternative).
- **Automatic SHA-256 backups & 1-click byte-exact Rollback** (affected game files + optional `saves/` and `player/`).
- **Stale Steam cache & foreign DLL protection:** never downgrades newer installed game files, refuses to overwrite unrecognized foreign DLLs, and blocks operations while `dirttown.exe` or `DirtRadio.exe` is running.
- **Bilingual RU/EN GUI + CLI** (`--cli --status/--install/--uninstall/--rollback/--dry-run/--offline`).

### How to Run
- **Steam Workshop:** Subscribe to [Dirt Town Mod Installer (`3862873015`)](https://steamcommunity.com/sharedfiles/filedetails/?id=3862873015) and run `DirtTownModInstaller.exe` from `...\Steam\steamapps\workshop\content\5275590\3862873015\`.
- **GitHub Releases:** Download `DirtTownModInstaller.exe` (or the `.zip`) directly from [GitHub Releases](https://github.com/druidqwerty/DirtTownModInstaller/releases/latest).

- **Steam Workshop:** https://steamcommunity.com/sharedfiles/filedetails/?id=3862873015
- **GitHub (source, releases & SLSA Build Provenance):** https://github.com/druidqwerty/DirtTownModInstaller
- **CI `v1.0.0` SHA-256 (`DirtTownModInstaller.exe`):** `67525CE00A35F0DC4B98B5C8E33721450223AA7F9A21509D089ECC3AAA47747E` *(unsigned open-source Win32 executable; publicly built on GitHub Actions with SLSA Build Provenance)*.

Copyright (c) 2026 druidqwerty. MIT License.

---

## Русский

Бесплатно, исходники открыты. Код пишет нейросеть, а с меня — постановка задач, тесты и время. Если мод сделал игру лучше: [поддержать на Boosty](https://boosty.to/lrgpp).

**Dirt Town Mod Installer (`v1.0.0`)** — автономная нативная утилита для Windows (`DirtTownModInstaller.exe`, ~846 КБ, без зависимостей от .NET, Python или WebView2), созданная строго для установки, проверки, обновления и безопасного отката модов **druidqwerty** для **Dirt Town (`AppID 5275590`)**.

### Поддерживаемые моды (строго только моды автора)
Проверяет `creator == 76561198068633311` и `consumer_app_id == 5275590` — чужие подписки Workshop никогда не показываются и не затрагиваются:
- **[Dirt Town: Mod Economy (`3862247526`)](https://steamcommunity.com/sharedfiles/filedetails/?id=3862247526)** (`VERSION.dll` + `mod_shop_prices.toml`) — сохраняет личный `mod_shop_prices.local.toml` и бэкапы.
- **[Набор скинов персонажей (`3862873969`)](https://steamcommunity.com/sharedfiles/filedetails/?id=3862873969)** (`dxgi.dll` + `character_skins/`, 20 3D-образов + Гардероб F8) — сохраняет `character_skins_config.toml`.
- **[Dirt Town Radio (`3862616563`)](https://steamcommunity.com/sharedfiles/filedetails/?id=3862616563)** (`WINMM.dll` + `DirtRadio.exe` строго парой) — проверяет .NET 8 Desktop и WebView2, не трогает `%LOCALAPPDATA%\DirtTownRadio\*`.
- **[Mercedes-Benz G 350 d | Пак Station Wagon 4.5 (`3862313240`)](https://steamcommunity.com/sharedfiles/filedetails/?id=3862313240)** — распознаёт автозагрузку из Steam Workshop, предупреждает о дубле в `mods\dq_g350d_45` (никогда не удаляет сам) и умеет ставить локально с GitHub без подписки.
- **Автообнаружение новых модов автора** и полная работа оффлайн за счёт встроенного `catalog.json`.

### Гарантии безопасности
- **Автопоиск Steam, Workshop, Dirt Town и сейвов** с ручным выбором при необходимости.
- **Два источника установки:** из локальных папок Steam Workshop (основной) и с GitHub Releases (альтернативный).
- **Авто-бэкап с SHA-256 и побайтовый откат в 1 клик** (файлы игры + опционально `saves/` и `player/`).
- **Защита от устаревшего кэша Steam и чужих DLL:** не откатывает свежие файлы в игре на старый кэш Workshop, не перезаписывает чужие загрузчики и блокирует операции при запущенных `dirttown.exe` / `DirtRadio.exe`.
- **Двуязычный интерфейс RU/EN + CLI** (`--cli --status/--install/--uninstall/--rollback/--dry-run/--offline`).

### Как запустить
- **Steam Workshop:** подпишитесь на [Dirt Town Mod Installer (`3862873015`)](https://steamcommunity.com/sharedfiles/filedetails/?id=3862873015) и запустите `DirtTownModInstaller.exe` из `...\Steam\steamapps\workshop\content\5275590\3862873015\`.
- **GitHub Releases:** скачайте `DirtTownModInstaller.exe` (или `.zip`) с [GitHub Releases](https://github.com/druidqwerty/DirtTownModInstaller/releases/latest).

- **Steam Workshop:** https://steamcommunity.com/sharedfiles/filedetails/?id=3862873015
- **GitHub (исходный код, релизы и SLSA Build Provenance):** https://github.com/druidqwerty/DirtTownModInstaller
- **SHA-256 CI-сборки `v1.0.0` (`DirtTownModInstaller.exe`):** `67525CE00A35F0DC4B98B5C8E33721450223AA7F9A21509D089ECC3AAA47747E` *(неподписанный .exe с открытым кодом; публичная сборка в GitHub Actions с SLSA Build Provenance)*.

Copyright (c) 2026 druidqwerty. Лицензия MIT.
