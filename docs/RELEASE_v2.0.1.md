[![Support on Boosty](https://raw.githubusercontent.com/druidqwerty/DirtTownModInstaller/546f5bd9c95763cec7a40e2a69d65faba80bbc9e/docs/banner.png)](https://boosty.to/lrgpp)

Free and open source. The code is written by an AI; the direction, the testing and the time are mine. If the mod made your game better: [support on Boosty](https://boosty.to/lrgpp).

# Dirt Town Mod Installer `v2.0.1`

Full compatibility release for **guide-only Steam Workshop** items across all three DLL/EXE mods (`Mod Economy`, `Dirt Town Radio`, `Character Skins`), while keeping the native Format 2 `Mercedes-Benz G 350 d` pack on Steam Workshop.

## What's New in `v2.0.1`
- **`workshop_guide_only` catalog flag:** added to `catalog.json` and the embedded catalog inside `DirtTownModInstaller.bat` (`true` for `mod_economy` `3862247526`, `dirt_radio` `3862616563`, `character_skins` `3862873969`; `false` for `g350d_pack` `3862313240` and `mod_installer`). Legacy remote catalogs without this field safely default to `false`.
- **Clean status & zero false warnings for guide-only Workshop items:** skips comparing game files against `README.txt`-only Workshop folders, never flags them as `WorkshopStale`, displays `WS <id> (guide)` / `WS <id> (гайд)`, prefers `GH <TagName>` when GitHub release metadata is available, and warns clearly if a guide-only mod is not installed under `--source workshop`.
- **Guided GitHub Releases fallback on install:**
  - Non-interactive CLI (`--install <id> --source workshop`) exits cleanly with a clear bilingual explanation referencing `--source github` instead of failing with `Missing required file`.
  - Interactive menu explains the guide-only Workshop restriction and prompts `[Y/n]` to install that mod directly from GitHub Releases (leaving the global source unchanged).
  - Source switch `[5]` and the dashboard display a short reminder while `Local Steam Workshop` is selected.
- **Unified GitHub Installer:** `DirtTownModInstaller.bat` is the single GitHub-distributed installer for all three DLL/EXE mods by `druidqwerty`.

---

Бесплатно, исходники открыты. Код пишет нейросеть, а с меня — постановка задач, тесты и время. Если мод сделал игру лучше: [поддержать на Boosty](https://boosty.to/lrgpp).

# Dirt Town Mod Installer `v2.0.1`

Обновление полной совместимости с **guide-only Steam Workshop** для всех трёх DLL/EXE-модов (`Mod Economy`, `Dirt Town Radio`, `Character Skins`). Нативный мод формата 2 `Mercedes-Benz G 350 d` (`3862313240`) по-прежнему остаётся в Steam Workshop.

## Что нового в `v2.0.1`
- **Поле `workshop_guide_only` в каталоге:** добавлено в `catalog.json` и встроенный каталог `DirtTownModInstaller.bat` (`true` для `mod_economy` `3862247526`, `dirt_radio` `3862616563`, `character_skins` `3862873969`; `false` для `g350d_pack` `3862313240` и `mod_installer`). Старые удалённые каталоги без этого поля безопасно трактуются как `false`.
- **Корректный статус без ложных предупреждений:** установщик не помечает guide-only моды как `WorkshopStale`, не сравнивает файлы игры с папкой Workshop, где лежит только `README.txt`, показывает метку `WS <id> (гайд)`, предпочитает версию `GH <TagName>` (если получена) и предупреждает при отсутствии мода в режиме `--source workshop`, что установка идёт с GitHub Releases.
- **Понятное перенаправление на GitHub Releases:**
  - В CLI (`--install <id> --source workshop`) выводится ясное двуязычное сообщение с подсказкой `--source github` вместо ошибки `отсутствует обязательный файл`.
  - В интерактивном меню выводится предупреждение с вопросом `[Y/n]`, установить ли мод напрямую с GitHub Releases (временно только для этого мода).
  - В пункте `[5]` переключения источника и на экране статуса при выборе Workshop выводится короткая подсказка о guide-only DLL-модах.
- **Единый установщик на GitHub:** `DirtTownModInstaller.bat` остаётся единым установщиком всех модов автора `druidqwerty` с GitHub Releases.

Copyright (c) 2026 druidqwerty. MIT License.
