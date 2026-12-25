[![Support on Boosty](https://raw.githubusercontent.com/druidqwerty/DirtTownModInstaller/546f5bd9c95763cec7a40e2a69d65faba80bbc9e/docs/banner.png)](https://boosty.to/lrgpp)

Free and open source. The code is written by an AI; the direction, the testing and the time are mine. If the mod made your game better: [support on Boosty](https://boosty.to/lrgpp).

# Dirt Town Mod Installer `v1.0.0`

Initial public release of the standalone native Win32 mod installer & manager exclusively for **druidqwerty**'s Dirt Town (`AppID 5275590`) mods.

## Highlights
- **Zero runtime dependencies:** single ~840 KiB C++20 Win32 x64 executable (`/MT`), RU/EN GUI + CLI.
- **Strictly author-only scope (`SteamID64 76561198068633311`):** manages **Mod Economy (`3862247526`)**, **Dirt Town Radio (`3862616563`)**, **Character Skins Pack (`3862873969`)**, **Mercedes-Benz G 350 d Pack (`3862313240`)**, and self-updates (`3862873015`), plus auto-discovers future Dirt Town mods by `druidqwerty` without ever listing or touching other Workshop subscriptions.
- **Dual source & stale-cache guard:** installs from local Steam Workshop folders (primary) or GitHub Releases (alternative), verifies `SHA256SUMS.txt` + CRC32 + Zip-Slip guard, and never downgrades newer installed game files to an outdated local Workshop cache.
- **Full Save-Guard backups & 1-click Rollback:** creates timestamped SHA-256 backup manifests (game files + optional `saves/` and `player/`) before every install/update/uninstall and refuses to overwrite unrecognized foreign DLLs or modify files while Dirt Town is running.
- **Public CI Build + SLSA Build Provenance:** built and tested (`ctest` 12/12) on GitHub Actions with `SHA256SUMS.txt` and `actions/attest-build-provenance@v2`.

---

Бесплатно, исходники открыты. Код пишет нейросеть, а с меня — постановка задач, тесты и время. Если мод сделал игру лучше: [поддержать на Boosty](https://boosty.to/lrgpp).

Первый публичный релиз автономного нативного установщика и менеджера модов **druidqwerty** для **Dirt Town (`AppID 5275590`)**.

- **Без зависимостей:** один файл `DirtTownModInstaller.exe` (~840 КБ, C++20 Win32, RU/EN интерфейс + CLI).
- **Строго только моды автора (`76561198068633311`):** **Mod Economy (`3862247526`)**, **Dirt Town Radio (`3862616563`)**, **Набор скинов (`3862873969`)**, **Mercedes-Benz G 350 d (`3862313240`)** и автообнаружение новых модов автора (чужие подписки Workshop никогда не затрагиваются).
- **Полная безопасность:** бэкап файлов и сейвов с SHA-256 перед каждой операцией, откат в 1 клик, защита от устаревшего кэша Steam и чужих DLL, проверка `SHA256SUMS.txt` и SLSA Build Provenance.

Copyright (c) 2026 druidqwerty. MIT License.
