# Dirt Town Mod Installer (`druidqwerty`)

**v1.0.0 · Dirt Town (`AppID 5275590`) · Standalone Native Win32 x64** — [Русский](#русский)

## English

A single-file native Windows installer and mod manager exclusively for **druidqwerty**'s (`SteamID64 76561198068633311`) mods for **Dirt Town**. Built in C++20 with static MSVC runtime (`/MT`) and native Win32 UI — no .NET, Python, or WebView2 required.

### What it manages (strictly author's mods only)
- **Dirt Town: Mod Economy** (`VERSION.dll` + `mod_shop_prices.toml`, Workshop `3862247526`) — preserves `mod_shop_prices.local.toml` and `.bak`.
- **Dirt Town Radio** (`WINMM.dll` + `DirtRadio.exe` updated strictly as a pair, Workshop `3862616563`) — checks `.NET 8 Desktop Runtime` and `WebView2 Runtime` and preserves `%LOCALAPPDATA%\DirtTownRadio\*`.
- **Dirt Town: Character Skins Pack (20 Outfits)** (`dxgi.dll` + `character_skins/`, preserves `character_skins_config.toml`).
- **Mercedes-Benz G 350 d | Station Wagon 4.5 Pack** (native Format 2 mod, Workshop `3862313240`) — recognizes Steam Workshop auto-management, warns about duplicate local copies in `mods\dq_g350d_45` without ever deleting them automatically, or installs locally from GitHub Releases if unsubscribed.
- **Auto-discovery of new author mods** via Steam Workshop API with strict `creator == 76561198068633311` and `consumer_app_id == 5275590` verification, plus full offline resilience.

### Safety guarantees
- **Automatic backup before every install, update, or uninstall** in `%LOCALAPPDATA%\DirtTownModInstaller\backups\` (affected game files + optional profile `saves/` and `player/` backup with SHA-256 manifest).
- **One-click byte-exact Rollback** with pre- and post-restore SHA-256 verification and automatic rollback on copy failure.
- **Foreign file protection:** refuses to silently overwrite or delete unrecognized `VERSION.dll` / `WINMM.dll` / `dxgi.dll` loaders.
- **Stale Steam Workshop cache protection:** never downgrades newer installed game files to an outdated local Workshop cache.
- **Zero-trust ZIP extraction:** checks `SHA256SUMS.txt`, verifies CRC32, and blocks Zip Slip (`../`) paths.

### CLI Mode (automation / scripting)
```powershell
DirtTownModInstaller.exe --cli --status [--offline]
DirtTownModInstaller.exe --cli --install mod_economy [--source workshop|github] [--dry-run]
DirtTownModInstaller.exe --cli --uninstall mod_economy
DirtTownModInstaller.exe --cli --rollback <backup_dir> [--restore-saves]
```

### Build from source
```powershell
cmake -B build -G Ninja -DCMAKE_BUILD_TYPE=Release
cmake --build build
ctest --test-dir build --output-on-failure
```

© 2026 druidqwerty. MIT License.

---

## Русский

Автономный единый `.exe`-установщик и менеджер модов **druidqwerty** (`SteamID64 76561198068633311`) для **Dirt Town**. Написан на C++20 со статическим рантаймом (`/MT`) и нативным интерфейсом Win32 — не требует установки .NET, Python или WebView2.

### Какие моды поддерживаются (строго моды автора)
- **Экономика модов (Mod Economy)** (`VERSION.dll` + `mod_shop_prices.toml`, Workshop `3862247526`) — сохраняет личный `mod_shop_prices.local.toml` и бэкапы.
- **Радио Dirt Town (Dirt Town Radio)** (`WINMM.dll` + `DirtRadio.exe` обновляются строго парой, Workshop `3862616563`) — проверяет наличие `.NET 8 Desktop Runtime` и `WebView2 Runtime`, не трогает `%LOCALAPPDATA%\DirtTownRadio\*`.
- **Набор скинов персонажей (20 образов)** (`dxgi.dll` + `character_skins/`, сохраняет `character_skins_config.toml`).
- **Mercedes-Benz G 350 d | Пак Station Wagon 4.5** (нативный мод формата 2, Workshop `3862313240`) — распознаёт автоматическую загрузку через Steam Workshop, мягко предупреждает при наличии локальной копии `mods\dq_g350d_45` и никогда не удаляет её сам; при отсутствии подписки умеет установить с GitHub.
- **Автообнаружение новых модов автора** со строгой проверкой `creator == 76561198068633311` и `consumer_app_id == 5275590` (чужие подписки Workshop никогда не показываются и не затрагиваются). Полная работа без интернета за счёт встроенного `catalog.json`.

### Безопасность
- **Автоматический бэкап перед каждой операцией** в `%LOCALAPPDATA%\DirtTownModInstaller\backups\` (копия затрагиваемых файлов + бэкап `saves/` и `player/` по галочке, с SHA-256 манифестом).
- **Побайтовый откат (Rollback)** в 1 клик с проверкой SHA-256 и мгновенный авто-откат при ошибке записи.
- **Защита чужих файлов:** блокирует случайную перезапись чужих `VERSION.dll` / `WINMM.dll` / `dxgi.dll`.
- **Защита от устаревшего кэша Steam:** не откатывает свежую версию в игре на устаревший локальный кэш Workshop.
- **Проверка целостности:** сверяет `SHA256SUMS.txt` и CRC32 при загрузке с GitHub, блокирует Zip Slip (`../`).

© 2026 druidqwerty. Лицензия MIT.
