[![Support on Boosty](https://raw.githubusercontent.com/druidqwerty/DirtTownModInstaller/546f5bd9c95763cec7a40e2a69d65faba80bbc9e/docs/banner.png)](https://boosty.to/lrgpp)

Free and open source. The code is written by an AI; the direction, the testing and the time are mine. If the mod made your game better: [support on Boosty](https://boosty.to/lrgpp).

# Dirt Town Mod Installer `v2.0.0`

Complete redesign from a compiled C++ `.exe` into a clean, self-contained, single-file, 100% plain-text **`.bat`** interactive menu installer & launch rescue tool (`DirtTownModInstaller.bat`) with **zero `.exe` binaries**.

> **Distribution Note:** Steam Workshop for Dirt Town prohibits DLLs, `.exe` executables, installers, and OS scripts, so `DirtTownModInstaller.bat` is distributed directly via GitHub Releases with `SHA256SUMS.txt` and SLSA Build Provenance. You can inspect every line in Notepad before running.

## What's New in `v2.0.0`
- **Zero `.exe` binaries — 100% plain-text hybrid `.bat` + PowerShell 5.1+:** works on stock Windows 10 & Windows 11 with zero obfuscation, zero base64 blobs, and safe execution from any folder path (spaces, Cyrillic, `&`, `'`, `()`, `%`).
- **`staging4` Branch Guard:** reads `appmanifest_5275590.acf` (`BetaKey` + `buildid`), displays `staging4 [OK]` or a prominent warning with Steam switch instructions, and requires explicit confirmation before installing DLL mods on non-`staging4` branches.
- **NEW Diagnose & Repair Launch (`[3]` / `--diagnose` / `--repair-clean`):** checks `staging4`, running processes, loader DLLs (`VERSION.dll`, `WINMM.dll`, `DirtRadio.exe`, `dxgi.dll`), detects broken/outdated `dxgi.dll v1.0.0`, checks duplicate `mods\dq_g350d_45` and `.NET 8` / `WebView2`, and offers one-step **Safe Clean** (backup + restore 100% vanilla launch), **Update broken/outdated mods from GitHub**, or **Rollback last backup**.
- **GitHub Releases as Default Source:** defaults to latest verified GitHub Releases (always up-to-date CI-attested builds like `DirtTownCharacterSkins v1.0.1+`), with optional switch `[5]` / `--source workshop` to local Steam Workshop folders.
- **Hardened Protections:** strict author-only filter (`creator == 76561198068633311`, `AppID == 5275590`), strict `g350d_pack` duplicate block even on GitHub source while `3862313240` is subscribed, foreign DLL block, stale Workshop cache downgrade block, Zip-Slip guard, atomic file replacement, automatic SHA-256 backups, and byte-exact Rollback (`[4]`).
- **Verified CI Pipeline:** automated PowerShell 5.1 test suite (`tests/test_bat_installer.ps1`), zero-binary release ZIP gate, `SHA256SUMS.txt`, and `actions/attest-build-provenance@v2`.

---

Бесплатно, исходники открыты. Код пишет нейросеть, а с меня — постановка задач, тесты и время. Если мод сделал игру лучше: [поддержать на Boosty](https://boosty.to/lrgpp).

Полный редизайн с компилируемого `.exe` на чистый, автономный, полностью читаемый текстовый **`.bat`**-установщик и инструмент восстановления запуска (`DirtTownModInstaller.bat`) — **без единого `.exe`**.

> **Важно о распространении:** правила Steam Workshop Dirt Town запрещают DLL, `.exe`, установщики и скрипты ОС, поэтому `DirtTownModInstaller.bat` распространяется напрямую через GitHub Releases с `SHA256SUMS.txt` и аттестацией SLSA Build Provenance. Перед запуском файл можно открыть в Блокноте и проверить весь код.

## Что нового в `v2.0.0`
- **Без `.exe` — 100% открытый текстовый `.bat` + PowerShell 5.1+:** работает на стандартных Windows 10/11 без обфускации и работает из любой папки (пробелы, кириллица, `&`, `'`, `()`, `%`).
- **Контроль ветки `staging4`:** читает `appmanifest_5275590.acf` (`BetaKey` + `buildid`), ярко предупреждает при запуске не на `staging4` с инструкцией переключения в Steam и не ставит DLL-моды без подтверждения.
- **НОВЫЙ инструмент «Диагностика и починка запуска» (`[3]` / `--diagnose` / `--repair-clean`):** проверяет ветку `staging4`, процессы, DLL-загрузчики, обнаруживает проблемный `dxgi.dll v1.0.0`, дубликат `mods\dq_g350d_45`, `.NET 8` / `WebView2` и предлагает **Safe Clean** (бэкап + возврат к 100% ванильному запуску), обновление проблемных модов с GitHub или откат последнего бэкапа.
- **GitHub Releases по умолчанию:** всегда свежие CI-сборки с `SHA256SUMS.txt` + переключение `[5]` на локальный Steam Workshop.
- **Усиленная защита:** строго только моды автора (`76561198068633311`, `AppID 5275590`), жёсткий запрет дубля `mods\dq_g350d_45` при активной подписке `3862313240` (даже с GitHub), защита чужих DLL и устаревшего кэша Workshop, защита от Zip-Slip, атомарное копирование, авто-бэкапы и побайтовый откат с проверкой SHA-256.

Copyright (c) 2026 druidqwerty. MIT License.
