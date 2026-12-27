[![Support on Boosty](https://raw.githubusercontent.com/druidqwerty/DirtTownModInstaller/546f5bd9c95763cec7a40e2a69d65faba80bbc9e/docs/banner.png)](https://boosty.to/lrgpp)

Free and open source. The code is written by an AI; the direction, the testing and the time are mine. If the mod made your game better: [support on Boosty](https://boosty.to/lrgpp).

# Dirt Town Mod Installer v2.2.1

**Check the whole selection before installing from an offline pack.** Previously, a missing Fast Load in an older pack could leave other mods installed even though the command failed. Now `--install all` and `[1] → [A]` stop before the first game or profile write. With pack 1.0.1, select included mods individually or switch to a complete pack. Steam-managed G 350 d remains skipped by default.

- Checks every selected file against its own mod manifest and the pack checksum list. A damaged adjacent manifest no longer triggers an automatic online fallback. Repair follows the selected bundle.
- Rollback verifies the backup, original paths and current files first. It refuses to replace a changed loader or delete a modified file. Keep backups and the installer state together; use `--restore-saves` only to intentionally restore saves. Backups remain per mod, not one transaction for every mod.
- Safe Clean reports skipped foreign loaders. Diagnostics catch missing wardrobe metadata or meshes. Uninstall preserves untracked assets when an install record is available.
- Both languages now list all five mods. Remote catalog descriptions cannot change installation paths or protections.
- G 350 d 1.3.1 → 1.3.2: a verified upgrade backs up and removes the original installer-tracked `g350d_park.wav`. Modified or untracked copies stay in place. Rollback restores the removed sound.

Copyright (c) 2026 druidqwerty. MIT License.

---

Бесплатно, исходники открыты. Код пишет нейросеть, а с меня — постановка задач, тесты и время. Если мод сделал игру лучше: [поддержать на Boosty](https://boosty.to/lrgpp).

# Dirt Town Mod Installer v2.2.1

**До установки из локального архива проверяется весь выбранный набор.** Раньше при отсутствии Fast Load в старом паке команда завершалась ошибкой, но другие моды уже могли установиться. Теперь `--install all` и `[1] → [A]` останавливаются до первой записи в игру или профиль. Для пака 1.0.1 выбирайте имеющиеся моды по одному или используйте полный набор. При подписке на G 350 d установщик по умолчанию пропускает его.

- Каждый выбранный файл сверяется со списком своего мода и контрольными суммами пака. При повреждённом соседнем манифесте автоматического перехода в интернет нет. Починка использует выбранный локальный архив.
- Перед откатом проверяются копия, исходные пути и текущие файлы. Установщик не заменит другой загрузчик и не удалит изменённый файл. Храните копии вместе с данными установщика. Включайте `--restore-saves` только для намеренного восстановления сейвов. Копии создаются отдельно для каждого мода, а не для пака целиком.
- Safe Clean сообщает о пропущенных чужих загрузчиках. Диагностика замечает отсутствие описания или моделей гардероба. Если есть запись об установке, удаление мода сохраняет посторонние файлы в папках ресурсов.
- Справка на обоих языках перечисляет все пять модов. Удалённый каталог больше не меняет пути установки и защитные проверки.
- G 350 d 1.3.1 → 1.3.2: при подтверждённом обновлении оригинальный `g350d_park.wav`, записанный установщиком, сохраняется в резервной копии и удаляется. Изменённые или неучтённые копии остаются. Откат возвращает удалённый звук.

Copyright (c) 2026 druidqwerty. MIT License.
