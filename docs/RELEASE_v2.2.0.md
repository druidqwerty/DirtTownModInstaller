[![Support on Boosty](https://raw.githubusercontent.com/druidqwerty/DirtTownModInstaller/546f5bd9c95763cec7a40e2a69d65faba80bbc9e/docs/banner.png)](https://boosty.to/lrgpp)

Free and open source. The code is written by an AI; the direction, the testing and the time are mine. If the mod made your game better: [support on Boosty](https://boosty.to/lrgpp).

# Dirt Town Mod Installer `v2.2.0`

Added full 1-click install, update, diagnostics, Safe Clean, and rollback support for **[Dirt Town: Fast Load](https://github.com/druidqwerty/DirtTownFastLoad/releases/latest)** (`WinPixEventRuntime.dll`, guide-only Steam Workshop `3864281015`).

## What's New in `v2.2.0`
- **Added `Dirt Town: Fast Load` (`fast_load`):**
  - Added to both `catalog.json` and the embedded offline catalog in `DirtTownModInstaller.bat` (`druidqwerty/DirtTownFastLoad`, guide-only Steam Workshop `3864281015`, requires Steam branch `staging4`).
  - Installs/updates `WinPixEventRuntime.dll` with full `SHA256SUMS.txt` fail-closed verification, atomic copy, backup & byte-exact rollback, and foreign-DLL protection via verified `binary_markers` (`dirttown_fast_load.log`, `fast_load_config.toml`, `Dirt Town: Fast Load`).
  - Preserves user files across updates, uninstalls, and Safe Clean: `fast_load_config.toml`, `fast_load_data_stamp.cache`, and `dirttown_fast_load.log`.
- **Diagnostics & Safe Clean (`[3]` / `--diagnose` / `--repair-clean`):**
  - Recognizes and audits `WinPixEventRuntime.dll` alongside `VERSION.dll`, `WINMM.dll`, `DirtRadio.exe`, and `dxgi.dll`, cleanly removes it during **Safe Clean**, and restores state cleanly on `all_dlls` rollback.
- **Automated Tests:** expanded Windows PowerShell 5.1 test suite to **20/20** tests including dedicated `fast_load` coverage.

---

Бесплатно, исходники открыты. Код пишет нейросеть, а с меня — постановка задач, тесты и время. Если мод сделал игру лучше: [поддержать на Boosty](https://boosty.to/lrgpp).

# Dirt Town Mod Installer `v2.2.0`

Добавлена полная поддержка установки в 1 клик, обновления, диагностики, Safe Clean и отката для **[Dirt Town: Fast Load](https://github.com/druidqwerty/DirtTownFastLoad/releases/latest)** (`WinPixEventRuntime.dll`, guide-only Steam Workshop `3864281015`).

## Что нового в `v2.2.0`
- **Добавлен `Dirt Town: Fast Load` (`fast_load`):**
  - Добавлен в `catalog.json` и встроенный оффлайн-каталог `DirtTownModInstaller.bat` (`druidqwerty/DirtTownFastLoad`, guide-only Steam Workshop `3864281015`, требуется ветка Steam `staging4`).
  - Устанавливает/обновляет `WinPixEventRuntime.dll` со строгой проверкой `SHA256SUMS.txt` (fail-closed), атомарной заменой, авто-бэкапом, побайтовым откатом и защитой от чужих DLL по `binary_markers` (`dirttown_fast_load.log`, `fast_load_config.toml`, `Dirt Town: Fast Load`).
  - Сохраняет личные файлы при обновлениях, удалении и Safe Clean: `fast_load_config.toml`, `fast_load_data_stamp.cache` и `dirttown_fast_load.log`.
- **Диагностика и Safe Clean (`[3]` / `--diagnose` / `--repair-clean`):**
  - Проверяет `WinPixEventRuntime.dll` наряду с `VERSION.dll`, `WINMM.dll`, `DirtRadio.exe` и `dxgi.dll`, корректно очищает его в **Safe Clean** и сбрасывает состояние при откате `all_dlls`.
- **Автотесты:** набор тестов Windows PowerShell 5.1 расширен до **20/20**, включая отдельный сценарий для `fast_load`.

Copyright (c) 2026 druidqwerty. MIT License.
