[![Support on Boosty](https://raw.githubusercontent.com/druidqwerty/DirtTownModInstaller/546f5bd9c95763cec7a40e2a69d65faba80bbc9e/docs/banner.png)](https://boosty.to/lrgpp)

Free and open source. The code is written by an AI; the direction, the testing and the time are mine. If the mod made your game better: [support on Boosty](https://boosty.to/lrgpp).

# Dirt Town Mod Installer v2.3.0

**Switched branch guard to Steam beta branch `staging5` (Dirt Town 0.2.0 `d92831bb5c11`, build `20263610013`, Steam `buildid 27700264`).**

- Updated `requires_branch` and EN/RU notes for `mod_economy`, `dirt_radio`, `character_skins`, and `fast_load` to `staging5` in both `catalog.json` and the embedded catalog; noted that `g350d_pack` (Format 2) is verified on `staging5`.
- Updated branch detection (`IsStaging5`, `PendingSwitch`), DLL install branch guard, dashboard status, `Invoke-Diagnose`, and CLI help/messages to require `staging5` — legacy `staging4` and `public` are now blocked by default for DLL installs.
- Added `--allow-non-staging5` as the primary CLI override flag (`--force-branch` and legacy `--allow-non-staging4` remain supported as compatible aliases).
- Expanded the Windows PowerShell 5.1 automated test suite to use `staging5` (`buildid 27700264`) and verify that `staging4` is blocked unless `--allow-non-staging5` (or alias `--allow-non-staging4`) is supplied.

Copyright (c) 2026 druidqwerty. MIT License.

---

Бесплатно, исходники открыты. Код пишет нейросеть, а с меня — постановка задач, тесты и время. Если мод сделал игру лучше: [поддержать на Boosty](https://boosty.to/lrgpp).

# Dirt Town Mod Installer v2.3.0

**Контроль ветки переведён на обязательную бета-ветку Steam `staging5` (Dirt Town 0.2.0 `d92831bb5c11`, build `20263610013`, Steam `buildid 27700264`).**

- В `catalog.json` и встроенном каталоге для `mod_economy`, `dirt_radio`, `character_skins` и `fast_load` обновлены `requires_branch` и описания на `staging5`; для `g350d_pack` (формат 2) указана проверка под `staging5`.
- Проверка ветки (`IsStaging5`, `PendingSwitch`), блокировка установки DLL-модов, статус в главном меню, `Invoke-Diagnose` и справка CLI переведены на `staging5` — устаревшая `staging4` и `public` теперь блокируются по умолчанию.
- Добавлен основной CLI-флаг обхода `--allow-non-staging5` (`--force-branch` и прежний `--allow-non-staging4` сохранены как совместимые алиасы).
- Автотесты Windows PowerShell 5.1 переведены на `staging5` (`buildid 27700264`) и дополнены проверкой, что ветка `staging4` блокируется без `--allow-non-staging5` (и что алиас `--allow-non-staging4` также работает).

Copyright (c) 2026 druidqwerty. MIT License.
