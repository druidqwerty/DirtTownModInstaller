[![Support on Boosty](https://raw.githubusercontent.com/druidqwerty/DirtTownModInstaller/546f5bd9c95763cec7a40e2a69d65faba80bbc9e/docs/banner.png)](https://boosty.to/lrgpp)

Free and open source. The code is written by an AI; the direction, the testing and the time are mine. If the mod made your game better: [support on Boosty](https://boosty.to/lrgpp).

# Dirt Town Mod Installer `v2.1.0`

First-class **offline local bundle** support for the unified All-in-One [DirtTownModPack](https://github.com/druidqwerty/DirtTownModPack/releases/latest) archive (`PACK_MANIFEST.json` + `SHA256SUMS.txt`), plus updated catalog metadata for 40 Character Skins outfits and 8 Mercedes-Benz G 350 d expedition units.

## What's New in `v2.1.0`
- **Automatic Offline Local Bundle detection (`Find-LocalBundleInfo`):**
  - Automatically detects a sibling `PACK_MANIFEST.json` next to `DirtTownModInstaller.bat` (or an explicit `--bundle-dir <path>`) and defaults to `--source bundle` when no explicit `--source` is passed.
  - Skips GitHub and Steam network requests in `bundle` mode for instant offline startup, and never persists `'bundle'` into `config.json`.
  - Fails cleanly with a clear RU/EN message if `--source bundle` is requested without a valid bundle present.
- **Fail-closed bundle integrity verification:**
  - Validates every mod `root` path (`Test-SafeRelativePath` + `Test-PathStartsWithDir`), merges `mods.<id>.sha256` with root `SHA256SUMS.txt`, flags `HashConflict` if they disagree on any file, and aborts fail-closed on missing bundle, missing mod, hash conflict, mutated file on disk, or missing required binary SHA-256.
  - Reuses full atomic copy, protected config preservation, backup manifest creation, post-copy SHA-256 verification, auto-rollback, and `g350d_pack` Steam Workshop duplicate protection (`--install all` skips `g350d_pack` when `3862313240` is subscribed; single `--install g350d_pack` blocks unless `--force-local-native`).
- **Dashboard & Interactive Menu:**
  - Displays `Local Bundle Archive (Pack <ver>, offline)` / `Локальный архив (Pack <ver>, оффлайн)` and `Pack <tag>` versions.
  - Option `[5]` cycles `bundle -> github -> workshop -> bundle` when a valid local bundle is present (keeps `github <-> workshop` standalone).
  - Option `[3] -> [B]` uses `bundle` when `$Ctx.Source -eq 'bundle'` and `$Ctx.Offline`, otherwise `github`.
- **Catalog & Docs Parity:** synced embedded `catalog.json` and disk `catalog.json` with 40 Character Skins outfits and 8 W464 G 350 d expedition units (Station Wagon 4.5, High Trail, Snowcat, Expedition 6x6, 6x6 Crane, 6x6 Heavy Tipper, Plow, Expedition Ramp Trailer).

---

Бесплатно, исходники открыты. Код пишет нейросеть, а с меня — постановка задач, тесты и время. Если мод сделал игру лучше: [поддержать на Boosty](https://boosty.to/lrgpp).

# Dirt Town Mod Installer `v2.1.0`

Полноценная поддержка **оффлайн-установки из локального архива** для единого пака [DirtTownModPack](https://github.com/druidqwerty/DirtTownModPack/releases/latest) (`PACK_MANIFEST.json` + `SHA256SUMS.txt`), а также актуализированный каталог для 40 образов Character Skins и 8 единиц техники Mercedes-Benz G 350 d.

## Что нового в `v2.1.0`
- **Автоматическое обнаружение локального архива (`Find-LocalBundleInfo`):**
  - Автоматически находит `PACK_MANIFEST.json` рядом с `DirtTownModInstaller.bat` (или по флагу `--bundle-dir <path>`) и выбирает источник `bundle` по умолчанию, если `--source` не задан явно.
  - В режиме `bundle` пропускает сетевые запросы к GitHub/Steam для мгновенного оффлайн-старта и никогда не записывает `'bundle'` в `config.json`.
  - При явном `--source bundle` без валидного архива завершается с понятным двуязычным сообщением об ошибке.
- **Жёсткая проверка целостности (fail-closed):**
  - Проверяет каждый путь `root` (`Test-SafeRelativePath` + `Test-PathStartsWithDir`), объединяет `mods.<id>.sha256` и корневой `SHA256SUMS.txt`, выставляет `HashConflict` при любом расхождении хэшей и прерывает установку без изменения файлов игры при подмене, конфликте, отсутствии мода или отсутствии обязательного SHA-256.
  - Сохраняет все защитные механизмы: атомарную запись, сохранение личных конфигов, авто-бэкап, проверку SHA-256 после записи, авто-откат и защиту от дубля `g350d_pack` при подписке в Steam Workshop (`--install all` пропускает `g350d_pack`, одиночная установка блокируется без `--force-local-native`).
- **Интерфейс и интерактивное меню:**
  - Показывает источник `Локальный архив (Pack <ver>, оффлайн)` и версии `Pack <tag>`.
  - Пункт `[5]` циклически переключает `bundle -> github -> workshop -> bundle` при наличии локального архива (иначе `github <-> workshop`).
  - Пункт `[3] -> [B]` использует `bundle` в оффлайн-режиме локального архива и `github` в остальных случаях.
- **Актуальный каталог и документация:** синхронизированы встроенный и дисковый `catalog.json` — 40 образов Character Skins и 8 единиц техники W464 G 350 d (Station Wagon 4.5, High Trail, Snowcat, Expedition 6x6, 6x6 Crane / КМУ, 6x6 Heavy Tipper / самосвал, Plow / отвал, Expedition Ramp Trailer / экспедиционный прицеп).

Copyright (c) 2026 druidqwerty. MIT License.
