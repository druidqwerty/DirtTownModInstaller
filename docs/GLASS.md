# Dirt Town Mod Installer 3.0.0 · Glass / Console / BAT

[English](#english) · [Русский](#русский) · [Build & package / Сборка и упаковка](#build)

## English

Run **one** file on Windows 10/11 x64. `DirtTownModInstaller.exe` opens Glass. `DirtTownModInstaller.Console.exe` opens the menu without WPF. `DirtTownModInstaller.bat` is readable and works without either EXE. Both EXEs embed the engine; a BAT next to them does not replace it.

The installer uses Windows PowerShell 5.1. The EXEs use .NET Framework 4.8/4.8.1; Glass also needs WPF. No separate .NET 8 Desktop or WebView2 installation is needed for the installer itself. **Radio** needs both and remains a preview. Use normal user permissions. If Glass has rendering problems, try `DirtTownModInstaller.exe --software` or the separate console.

### Verification

Download the chosen file and `SHA256SUMS.txt` from the **same** [GitHub release](https://github.com/druidqwerty/DirtTownModInstaller/releases). In PowerShell, compare the first command’s hash with the matching filename in the list. For the ZIP, check the ZIP before extracting. The optional second command uses GitHub CLI and the network to verify the build attestation against the project.

```powershell
Get-FileHash -Algorithm SHA256 -LiteralPath .\DirtTownModInstaller.exe
gh attestation verify .\DirtTownModInstaller.exe --repo druidqwerty/DirtTownModInstaller
```

A matching checksum detects a changed download; it does not identify the publisher. A GitHub attestation is not an Authenticode signature. Do not disable Windows protections.

### Review an installation

1. Close the game and radio. Check **Settings** after the first local scan. For DLL mods, Glass checks `dirttown.exe`, `data.pack` and the Steam manifest for the selected installation (AppID `5275590`, `staging5`, reference build `27700264`). Wait for any branch switch to finish. For a profile, select the numeric account folder containing `saves`, `player` or `settings.machine.toml`, not its parent.
2. **GitHub Releases** is the source for all five mods. Checking versions and reviewing a plan do not download mod archives. Versions may change before you confirm. Steam data is used locally for discovery, branch checks and legacy detection only. The installer never installs from Workshop.
3. **Legacy G 350 d:** back up custom files outside both mod folders. Remove the old subscription and its copy through Steam, press **F5**, then install or update just one local copy in the profile’s `mods\dq_g350d_45`. Steam no longer updates the old copy. The installer does not overwrite it.
4. Select mods and open **Review installation**. Check the source, folders and save backup option. If local files have changed since the scan, press **F5** and review again. Confirm only the intended changes. Wait until writing and verification finish before closing Glass.
5. To share a selection, save a set with **Ctrl+S**. Its JSON holds the schema, AppID and mod IDs, not files, paths or versions. **Ctrl+O** imports a selection without installing anything. Blocked entries are skipped.

**Offline:** only use a trusted older bundle you already have. Extract it first. Select the folder with `PACK_MANIFEST.json` (schema 1) and root `SHA256SUMS.txt`, or put the chosen installer beside the manifest. Select only mods present in that bundle. A broken manifest does not silently switch to GitHub. The installer ZIP and individual mod ZIPs are not bundles. `--offline` prevents online checks and downloads.

### Diagnose and undo

- **Diagnostics → Full diagnostics** checks the branch, processes, loaders, wardrobe, Radio pair, .NET 8 Desktop and WebView2. Review local paths before sharing an exported report.
- **Verify installed files** compares recorded files to local SHA-256 hashes without changing anything. It cannot verify unrecorded manual installs or user files. A missing record after rollback is not a successful check. Old records without folder information use the current paths.
- **Review cleanup** previews which recognized loaders would be backed up and removed. It leaves unrelated loaders and asset directories alone. For a full uninstall, open the mod’s details. Copy personal files out of manually managed folders first.
- **Backups** are per mod, not one transaction. If a later install fails, earlier ones can remain. Roll back newest first using the original game and profile locations. Default backup folder: `%LOCALAPPDATA%\DirtTownModInstaller\backups`. Restoring saves is off by default. Enable it only to replace current progress with the backed-up copy.

**Shortcuts:** F5 rescans locally; Ctrl+1/2/3 switches tabs; Ctrl+, opens settings; Esc dismisses a dialog or cancels a read-only scan, never a write.

### Console

With no arguments, use `1` to install (e.g. `1,4`), `2` to uninstall, `3` for diagnostics, `4` to roll back, `8` to refresh, `9` to verify files, `S` for status and `L` for language. `DirtTownModInstaller.exe --console` also opens the console. For automation use the console EXE or BAT directly; quote comma-separated IDs in BAT commands. These examples do not change the game or profile:

```bat
DirtTownModInstaller.Console.exe --snapshot --offline --lang en
DirtTownModInstaller.Console.exe --verify-files --lang en
DirtTownModInstaller.Console.exe --diagnose --offline
DirtTownModInstaller.bat --install-set "mod_economy,fast_load" --bundle-dir "D:\DirtPack" --source bundle --offline --strict-target --dry-run
```

`--snapshot` returns a single UTF-8 JSON line. `--online` requests release information; `--offline` takes priority. Supply the snapshot’s `stateToken` with `--expect-state` to reject a stale plan, not to authenticate it. Close other installer menus before writing: only one writer may run per Windows session. Exit codes: `0` command completed, `1` error or mismatch, `2` bad arguments, `3` no records for `--verify-files`. A completed diagnosis does not guarantee the game will start.

Copyright (c) 2026 druidqwerty. MIT License.

---

## Русский

В Windows 10/11 x64 запускайте **один** файл. `DirtTownModInstaller.exe` открывает Glass. `DirtTownModInstaller.Console.exe` запускает меню без WPF. `DirtTownModInstaller.bat` можно прочитать в Блокноте и использовать без обоих EXE. В каждом EXE своё встроенное ядро, соседний BAT его не заменяет.

Установщик использует Windows PowerShell 5.1. Для EXE нужен .NET Framework 4.8/4.8.1, для Glass также нужен WPF. Отдельные .NET 8 Desktop и WebView2 нужны **радио**, а не установщику. Радио пока в предварительной версии. Запускайте с обычными правами. При проблемах с отрисовкой попробуйте `DirtTownModInstaller.exe --software` или отдельную консоль.

### Проверка

Скачайте выбранный файл и `SHA256SUMS.txt` из **одного выпуска** на [GitHub](https://github.com/druidqwerty/DirtTownModInstaller/releases). В PowerShell сравните результат первой команды со строкой для этого файла. Если выбрали ZIP, проверьте сам архив до распаковки. Вторая команда необязательна: через GitHub CLI она проверяет происхождение сборки и требует сети.

```powershell
Get-FileHash -Algorithm SHA256 -LiteralPath .\DirtTownModInstaller.exe
gh attestation verify .\DirtTownModInstaller.exe --repo druidqwerty/DirtTownModInstaller
```

Совпадение хешей помогает обнаружить повреждение файла, но не удостоверяет автора. Подтверждение происхождения сборки на GitHub — не подпись Authenticode. Не отключайте защиту Windows.

### План установки

1. Закройте игру и радио. После локального поиска откройте настройки. Для DLL нужны `dirttown.exe`, `data.pack` и манифест Steam именно выбранной установки (AppID `5275590`, `staging5`, ориентир — сборка `27700264`). Дождитесь завершения смены ветки. Для профиля укажите числовую папку учётной записи с `saves`, `player` или `settings.machine.toml`, а не её родителя.
2. **GitHub Releases** — источник всех пяти модов. Проверка версий и просмотр плана не скачивают архивы модов. К моменту подтверждения версии могут измениться. Данные Steam используются только локально: поиск игры, сверка ветки и обнаружение старых копий. Из Workshop установщик ничего не устанавливает.
3. **Старый G 350 d:** скопируйте свои файлы за пределы обеих папок модов. Через Steam отмените прежнюю подписку и удалите её копию. Нажмите **F5** и поставьте или обновите единственную локальную копию в `mods\dq_g350d_45` профиля. Steam больше не обновляет старую копию, установщик её не заменяет.
4. Отметьте моды и откройте **«План установки»**. Сверьте источник, пути и настройку копирования сохранений. Если файлы уже изменились, нажмите **F5** и проверьте план заново. Подтвердите нужные изменения. До окончания записи и проверки окно закрыть нельзя.
5. **Ctrl+S** сохраняет набор для передачи другому игроку. В JSON только схема, AppID и идентификаторы модов, без файлов, путей и версий. **Ctrl+O** загружает выбор без установки. Заблокированные позиции пропускаются.

**Без сети:** подходит только старый доверенный архив, если он у вас уже есть. Распакуйте его и укажите папку с `PACK_MANIFEST.json` (схема 1) и корневым `SHA256SUMS.txt` либо положите установщик рядом с манифестом. Выбирайте только моды, которые там есть. При повреждённом манифесте автоматического перехода на GitHub не будет. ZIP установщика и ZIP отдельных модов для этого режима не подходят. `--offline` отключает сетевые проверки и загрузки.

### Диагностика и откат

- **«Диагностика» → «Полная диагностика»** проверяет ветку, процессы, загрузчики, гардероб, оба файла радио, .NET 8 Desktop и WebView2. Просмотрите локальные пути в отчёте перед отправкой.
- **«Сверить файлы по SHA-256»** сравнивает файлы с журналом установки без записи. Ручные установки и личные файлы вне журнала не проверяются. После отката запись может отсутствовать — это не означает успешную проверку. Для старых записей без привязки к папкам используются текущие пути.
- **«Проверить очистку»** показывает, какие распознанные загрузчики будут скопированы и удалены. Другие загрузчики и папки ресурсов останутся. Для удаления мода откройте его описание. Заранее скопируйте личные файлы из папок, которые устанавливали вручную.
- **«Копии»** создаются отдельно для каждого мода. Если установка прервалась, предыдущие моды могут остаться. Откатывайте по одному, начиная с последнего, не меняя пути игры и профиля. Папка по умолчанию — `%LOCALAPPDATA%\DirtTownModInstaller\backups`. Восстановление сохранений по умолчанию выключено. Включайте его только для замены текущего прогресса резервной копией.

**Клавиши:** F5 — локальная проверка; Ctrl+1/2/3 — вкладки; Ctrl+, — настройки; Esc — закрыть диалог или отменить проверку только для чтения. Запись не прерывается.

### Консоль

Без аргументов открывается меню: `1` — установка (например, `1,4`), `2` — удаление, `3` — диагностика, `4` — откат, `8` — обновить сведения, `9` — сверка файлов, `S` — статус, `L` — язык. `DirtTownModInstaller.exe --console` тоже открывает консоль. Для автоматизации используйте консольный EXE или BAT. Список идентификаторов в BAT заключайте в кавычки. Примеры без записи в игру и профиль:

```bat
DirtTownModInstaller.Console.exe --snapshot --offline --lang ru
DirtTownModInstaller.Console.exe --verify-files --lang ru
DirtTownModInstaller.Console.exe --diagnose --offline --lang ru
DirtTownModInstaller.bat --install-set "mod_economy,fast_load" --bundle-dir "D:\DirtPack" --source bundle --offline --strict-target --dry-run
```

`--snapshot` выводит одну строку JSON в UTF-8. `--online` запрашивает версии, `--offline` имеет приоритет. Передайте `stateToken` снимка через `--expect-state`, чтобы отклонить устаревший план. Это не проверка подлинности. В сеансе Windows допускается только одна операция записи: сначала закройте другие меню установщика. Коды выхода: `0` — команда выполнена, `1` — ошибка или расхождение, `2` — неверные аргументы, `3` — нет записей для `--verify-files`. Завершённая диагностика не гарантирует запуск игры.

## Build

**Maintainers / Разработчикам.** Windows x64, PowerShell 7.2+, Windows PowerShell 5.1, .NET Framework 4.8 and the .NET 8 SDK (compiler only). Run from an isolated source checkout with fresh sibling directories. Run suites sequentially; close the game and radio first. The WPF harness renders without showing a window. No mod downloads or live game are required.

Выполняйте команды по порядку в отдельной копии исходников, с новыми соседними папками. Закройте игру и радио. SDK нужен только для компиляции. Проверки используют тестовые данные, не требуют загрузки модов или запуска игры. Сценарий упаковки ничего не публикует.

```powershell
$ErrorActionPreference = 'Stop'
./scripts/build-desktop.ps1 -OutDir ../build -Tests
powershell.exe -NoProfile -NonInteractive -ExecutionPolicy Bypass -File ./tests/test_bat_installer.ps1 -NoNetwork
if ($LASTEXITCODE) { throw 'BAT checks failed' }
./tests/desktop/Test-Console.ps1 -OutDir ../build -Destination ../qa-console
$site = ./tests/desktop/New-Fixture.ps1 -Destination ../qa-glass
& ../build/GlassChecks.exe $site.Root
if ($LASTEXITCODE) { throw 'Glass checks failed' }
./scripts/pack-desktop.ps1 -BuildDir ../build -OutDir ../dist
```

`-BuildDir` must contain both built EXEs. `-OutDir` must be new and outside the checkout. The packer checks versions, architecture and embedded inputs, then writes only the two EXEs, standalone BAT, installer ZIP and `SHA256SUMS.txt`. The ZIP adds `README.md`, `docs/GLASS.md` and `LICENSE`. No fixtures, test harness or mod payloads are shipped. CI builds PRs without write permissions. Only an owner-pushed matching version tag can trigger attestation and publication.

В `-BuildDir` должны лежать оба собранных EXE. `-OutDir` — новая папка вне дерева исходников. После сверки версий, архитектуры и встроенных файлов упаковщик создаёт два EXE, отдельный BAT, ZIP установщика и `SHA256SUMS.txt`. В ZIP также входят `README.md`, `docs/GLASS.md` и `LICENSE`. Тесты и архивы модов не входят. У проверок PR нет прав записи. Для подтверждения происхождения и публикации нужен тег соответствующей версии, отправленный владельцем.

Artwork / Иллюстрации: original AI-generated illustrations by Gemini Helium via Antigravity, not game screenshots; original UI icons and wordmark. Иллюстрации созданы с помощью Gemini Helium в Antigravity, это не снимки игры. Значки и логотип разработаны для установщика. Development / Разработка: GPT-6.3-Astra via DSH.

Copyright (c) 2026 druidqwerty. MIT License. Лицензия MIT.
