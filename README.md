[![Support on Boosty](https://raw.githubusercontent.com/druidqwerty/DirtTownModInstaller/546f5bd9c95763cec7a40e2a69d65faba80bbc9e/docs/banner.png)](https://boosty.to/lrgpp)

Free and open source. The code is written by an AI; the direction, the testing and the time are mine. If the mod made your game better: [support on Boosty](https://boosty.to/lrgpp).

# Dirt Town Mod Installer 3.0.0

**Windows 10/11 x64 · EN / RU** · [GitHub Releases](https://github.com/druidqwerty/DirtTownModInstaller/releases) · [Glass & CLI](docs/GLASS.md) · [Русский](#русский)

[![Glass · Preview / Пример интерфейса](https://raw.githubusercontent.com/druidqwerty/DirtTownModInstaller/v3.0.0/docs/glass-en.png)](https://github.com/druidqwerty/DirtTownModInstaller/releases/tag/v3.0.0)

## English

Choose which of **druidqwerty’s five Dirt Town mods** to install or update. Review the destination and backup settings before writing, check installed files against their recorded SHA-256 hashes, or undo a change from its backup.

### Choose one download

| File | Use it for |
|---|---|
| **`DirtTownModInstaller.exe`** | **Glass** — select mods, review the plan, diagnose launch problems and restore backups in a window. |
| `DirtTownModInstaller.Console.exe` | Interactive menu or command line, without WPF. |
| `DirtTownModInstaller.bat` | The same console engine in readable text. Inspect it in Notepad; neither EXE is required. |

Each runs on its own. For all three, extract **`DirtTownModInstaller-v3.0.0.zip`**. It contains the installer, this README, the guide and the MIT license, **not the five mod archives**. Compare your download with its line in `SHA256SUMS.txt` from the same release. [Verification and build instructions](docs/GLASS.md#verification).

### First run

1. Close Dirt Town and Dirt Town Radio. Start Glass outside the game folder. The first scan is local. Check the game and player folders; DLL mods require the installed **`staging5`** branch, not a pending switch. Reference: AppID `5275590`, build `27700264`.
2. Choose **GitHub Releases**, check for updates and tick only the mods you want. Open **Review installation**. Check the paths, preview warnings and whether saves will be backed up. **Download and install** fetches the releases available at that moment.
3. In **Diagnostics**, choose **Verify installed files**. This reads installation records, not every file on disk. A difference may be your own edit. Nothing is repaired automatically.

### Supported releases · 29 December 2026

These are the versions used for the local integration check, not version pins. Each project distributes its own files on GitHub.

| Mod | Version | What to know |
|---|---|---|
| [Mod Economy](https://github.com/druidqwerty/DirtTownModEconomy/releases) | 1.3.0 | 279 prices and a purchase plan. Keep personal prices in `mod_shop_prices.local.toml`. |
| [Character Skins Pack](https://github.com/druidqwerty/DirtTownCharacterSkins/releases) | 1.3.0 · Field Crew | 48 outfits in total. Press **F8** for the wardrobe. |
| [Dirt Town Radio](https://github.com/druidqwerty/DirtTownRadio/releases) | **0.5.0-preview.1** | Still a preview. `WINMM.dll` and `DirtRadio.exe` update together. Requires .NET 8 Desktop Runtime x64 and WebView2. |
| [Fast Load](https://github.com/druidqwerty/DirtTownFastLoad/releases) | 1.1.0 | Faster startup and cached previews. Keeps `fast_load_config.toml`. |
| [G 350 d Expedition](https://github.com/druidqwerty/DirtTownG350d/releases) | 1.4.0 · Field Assist | Revision 11, 53 files. Keep just one copy in the player profile under `mods\dq_g350d_45`. |

**Already have G 350 d from Workshop?** That copy no longer receives updates. Back up your files outside the mod folders, unsubscribe and remove the legacy copy through Steam, then press **F5** and install or update the local copy from GitHub. The installer does not replace or delete Workshop files. Steam data is read locally only to find the game, check the branch and identify old copies. Workshop is not a source for any mod.

**Offline:** if you already have a trusted old bundle, point the installer at its extracted folder with `PACK_MANIFEST.json` and `SHA256SUMS.txt`. Old bundles may lack mods or contain earlier versions. The installer ZIP is not a bundle. Use `--offline` for local checks without network access.

### Backups and Save-Guard

The installer itself can be added or removed without changing existing saves. Individual mods have their own removal rules. Keep a separate copy of your saves and any manually installed files. Each mod gets its own backup in `%LOCALAPPDATA%\DirtTownModInstaller\backups` by default. If a later mod fails, earlier changes may remain. Use **Backups** to roll them back newest first with the original folders. Restoring saves is a separate, optional step that replaces current progress.

Copyright (c) 2026 druidqwerty. MIT License.

---

## Русский

Бесплатно, исходники открыты. Код пишет нейросеть, а с меня — постановка задач, тесты и время. Если мод сделал игру лучше: [поддержать на Boosty](https://boosty.to/lrgpp).

Выберите, какие из **пяти модов druidqwerty для Dirt Town** поставить или обновить. До записи можно проверить папки и параметры резервного копирования, после — сверить файлы по SHA-256 или вернуть предыдущую версию.

[![Glass — пример выбора модов](https://raw.githubusercontent.com/druidqwerty/DirtTownModInstaller/v3.0.0/docs/glass-ru.png)](https://github.com/druidqwerty/DirtTownModInstaller/releases/tag/v3.0.0)

### Что скачать

На [GitHub Releases](https://github.com/druidqwerty/DirtTownModInstaller/releases) достаточно выбрать **один файл**:

| Файл | Для чего |
|---|---|
| **`DirtTownModInstaller.exe`** | **Glass** — окно с выбором модов, планом установки, диагностикой запуска и откатом. |
| `DirtTownModInstaller.Console.exe` | Интерактивное меню и командная строка без WPF. |
| `DirtTownModInstaller.bat` | То же консольное ядро в виде текста. Можно прочитать в Блокноте и запустить без обоих EXE. |

Все три варианта работают самостоятельно. Если нужны сразу три, распакуйте **`DirtTownModInstaller-v3.0.0.zip`**. Внутри только установщик, описание, руководство и лицензия MIT. **Пяти архивов модов в нём нет.** Сравните SHA-256 скачанного файла с соответствующей строкой в `SHA256SUMS.txt` того же выпуска. [Инструкция по проверке](docs/GLASS.md#проверка).

### Первый запуск

1. Закройте Dirt Town и радио. Запустите Glass вне папки игры. Первый поиск идёт без сети. Сверьте папки игры и профиля. Для DLL нужна установленная ветка **`staging5`**: дождитесь окончания перехода. Ориентир: AppID `5275590`, сборка `27700264`.
2. Выберите **GitHub Releases**, проверьте обновления и отметьте нужные моды. Откройте **«План установки»**. Сверьте пути, предупреждения и настройку копирования сохранений. Кнопка **«Скачать и установить»** загрузит версии, доступные на момент подтверждения.
3. В разделе **«Диагностика»** нажмите **«Сверить файлы по SHA-256»**. Проверка охватывает файлы из журнала установки, а не весь диск. Отличие может быть вашей правкой. Автоматически ничего не заменяется.

### Поддерживаемые выпуски · 29 декабря 2026 года

Эти версии использовали при локальной проверке. Установщик не фиксирует их навсегда: у каждого проекта свои выпуски на GitHub.

| Мод | Версия | Что важно |
|---|---|---|
| [Mod Economy](https://github.com/druidqwerty/DirtTownModEconomy/releases) | 1.3.0 | 279 цен и план закупок. Личные цены храните в `mod_shop_prices.local.toml`. |
| [Character Skins Pack](https://github.com/druidqwerty/DirtTownCharacterSkins/releases) | 1.3.0 · Field Crew | Всего 48 образов. Гардероб открывается по **F8**. |
| [Dirt Town Radio](https://github.com/druidqwerty/DirtTownRadio/releases) | **0.5.0-preview.1** | Пока предварительная версия. `WINMM.dll` и `DirtRadio.exe` обновляются парой. Нужны .NET 8 Desktop Runtime x64 и WebView2. |
| [Fast Load](https://github.com/druidqwerty/DirtTownFastLoad/releases) | 1.1.0 | Ускоряет запуск и кэширует превью. Настройки в `fast_load_config.toml` сохраняются. |
| [G 350 d Expedition](https://github.com/druidqwerty/DirtTownG350d/releases) | 1.4.0 · Field Assist | Ревизия 11, 53 файла. Оставьте только одну копию в профиле: `mods\dq_g350d_45`. |

**Уже есть G 350 d из Workshop?** Старая копия больше не обновляется. Сохраните свои файлы вне папок модов, отмените старую подписку и удалите её копию через Steam. Нажмите **F5** и установите или обновите локальную копию с GitHub. Установщик сам не заменяет и не удаляет файлы Workshop. Данные Steam нужны только для локального поиска игры, сверки ветки и обнаружения старых копий. Ни один мод из Workshop не устанавливается.

**Без сети:** если у вас уже есть старый доверенный архив, укажите распакованную папку с `PACK_MANIFEST.json` и `SHA256SUMS.txt`. В ней могут быть не все моды или более ранние версии. ZIP установщика для этого не подходит. Для локальных проверок без сети используйте `--offline`.

### Резервные копии и Save-Guard

Сам установщик можно добавить или удалить без изменения существующих сохранений. У каждого мода свои условия удаления. Заранее сохраните отдельно прогресс и файлы, установленные вручную. Для каждого мода создаётся своя копия, по умолчанию в `%LOCALAPPDATA%\DirtTownModInstaller\backups`. Если установка прервалась, предыдущие моды могут остаться. В разделе **«Копии»** откатывайте изменения от новых к старым, сохраняя исходные пути игры и профиля. Возврат сохранений требует отдельного подтверждения и заменяет текущий прогресс.

Copyright (c) 2026 druidqwerty. Лицензия MIT.
