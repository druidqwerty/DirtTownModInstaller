[![Support on Boosty](https://raw.githubusercontent.com/druidqwerty/DirtTownModInstaller/546f5bd9c95763cec7a40e2a69d65faba80bbc9e/docs/banner.png)](https://boosty.to/lrgpp)

Free and open source. The code is written by an AI; the direction, the testing and the time are mine. If the mod made your game better: [support on Boosty](https://boosty.to/lrgpp).

# Dirt Town Mod Installer v3.0.0 · Windows x64

**Glass** brings mod selection, installation review, diagnostics and backups into one window. The independent console and readable BAT use the same engine. All three support English and Russian.

### Which file should I download?

- **`DirtTownModInstaller.exe`** — Glass. Start here for a visual review before installing.
- **`DirtTownModInstaller.Console.exe`** — menu and command line without WPF.
- **`DirtTownModInstaller.bat`** — standalone text version. No EXE required.
- **`DirtTownModInstaller-v3.0.0.zip`** — all three options, README, guide and license. **No mod archives.**

Choose one download. Compare its SHA-256 with the matching entry in **`SHA256SUMS.txt`**. The tagged build uses GitHub build provenance attestations; these are not Windows code signatures. [Usage and verification](https://github.com/druidqwerty/DirtTownModInstaller/blob/v3.0.0/docs/GLASS.md#verification).

### What changes for players

- Check versions without downloading the mods. Save or import a selection as JSON, review paths and save backup settings, then confirm. Console users can select exact IDs with `--install-set` or read local status as JSON with `--snapshot`.
- **Verify installed files** (`--verify-files`) compares SHA-256 against installation records without making repairs. Roll back individual changes newest first. Restoring saves is separate and off by default.
- GitHub Releases supplies **all five mods**. A trusted old offline bundle is usable only if you already have it. Steam data is read locally to find Dirt Town, check `staging5` and detect old copies. Workshop is not an installation source.
- **G 350 d:** the old Workshop copy no longer receives updates. Back up personal files, remove the legacy subscription and its copy through Steam, then rescan with **F5**. Keep only one local copy in the profile’s `mods\dq_g350d_45`. The installer does not remove the old copy for you.

### Local integration check · 29 December 2026

Reference: Dirt Town `staging5`, build `27700264`. The five actual release archives used on the isolated test installation were:

| Mod | Release checked |
|---|---|
| Mod Economy | 1.3.0 · 279 prices and a purchase plan |
| Character Skins | 1.3.0 · Field Crew, 48 outfits in total |
| Dirt Town Radio | **0.5.0-preview.1**, still a preview · `WINMM.dll` and `DirtRadio.exe` together |
| Fast Load | 1.1.0 |
| Mercedes-Benz G 350 d Expedition | 1.4.0 · Field Assist, revision 11, 53 files |

The update matched **588/588 files**. Rollback restored **507/507 original files**, including **7 test markers**. These counts refer to the updated and original file sets respectively. This was a file-level integration check, **not a live game test**.

Copyright (c) 2026 druidqwerty. MIT License.

---

Бесплатно, исходники открыты. Код пишет нейросеть, а с меня — постановка задач, тесты и время. Если мод сделал игру лучше: [поддержать на Boosty](https://boosty.to/lrgpp).

# Dirt Town Mod Installer v3.0.0 · Windows x64

В **Glass** можно выбрать моды, просмотреть план установки, запустить диагностику и восстановить резервные копии в одном окне. Отдельная консоль и читаемый BAT работают на том же ядре. Все три варианта поддерживают русский и английский языки.

### Что скачать

- **`DirtTownModInstaller.exe`** — Glass. Удобно, если перед установкой хочется проверить всё в окне.
- **`DirtTownModInstaller.Console.exe`** — меню и командная строка без WPF.
- **`DirtTownModInstaller.bat`** — самостоятельный текстовый вариант, не требует EXE.
- **`DirtTownModInstaller-v3.0.0.zip`** — сразу три варианта, описание, руководство и лицензия. **Архивов модов внутри нет.**

Достаточно одного варианта. Сравните его SHA-256 со строкой для этого файла в **`SHA256SUMS.txt`**. Для сборки по тегу GitHub подтверждает происхождение файлов. Это не цифровая подпись Windows. [Запуск и проверка](https://github.com/druidqwerty/DirtTownModInstaller/blob/v3.0.0/docs/GLASS.md#проверка).

### Что изменилось для игроков

- Можно проверить версии без скачивания модов, сохранить или открыть набор в JSON, сверить пути и настройки копирования сохранений перед подтверждением. В консоли `--install-set` принимает список выбранных модов, а `--snapshot` возвращает локальный статус в JSON.
- **«Сверить файлы по SHA-256»** (`--verify-files`) сравнивает файлы с журналом установки без автоматических исправлений. Изменения откатываются по одному, начиная с последнего. Восстановление сохранений включается отдельно и по умолчанию выключено.
- **Все пять модов** загружаются с GitHub Releases. Старый доверенный офлайн-архив подходит, только если он у вас уже есть. Данные Steam используются локально для поиска игры, сверки `staging5` и обнаружения старых копий. Из Workshop моды не устанавливаются.
- **G 350 d:** старая копия из Workshop больше не обновляется. Сохраните личные файлы, через Steam отмените старую подписку и удалите её копию. Повторите поиск по **F5**. Оставьте одну локальную копию в `mods\dq_g350d_45` профиля. Установщик не удаляет прежнюю копию за вас.

### Локальная проверка обновления и отката · 29 декабря 2026 года

Ориентир — Dirt Town `staging5`, сборка `27700264`. На изолированном стенде использовали пять настоящих архивов выпусков:

| Мод | Проверенный выпуск |
|---|---|
| Mod Economy | 1.3.0 · 279 цен и план закупок |
| Character Skins | 1.3.0 · Field Crew, всего 48 образов |
| Dirt Town Radio | **0.5.0-preview.1**, пока предварительная версия · `WINMM.dll` и `DirtRadio.exe` парой |
| Fast Load | 1.1.0 |
| Mercedes-Benz G 350 d Expedition | 1.4.0 · Field Assist, ревизия 11, 53 файла |

После обновления совпали **588/588 файлов** нового состава. Откат вернул **507/507 исходных файлов**, включая **7 тестовых маркеров**. Проверяли работу установщика с файлами на стенде, **не запуск игры с модами**.

Copyright (c) 2026 druidqwerty. Лицензия MIT.
