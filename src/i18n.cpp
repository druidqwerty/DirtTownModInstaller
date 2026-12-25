#include "i18n.h"

#include <windows.h>

namespace dtinst {

Lang DetectDefaultLanguage() {
    LANGID id = GetUserDefaultUILanguage();
    WORD primary = PRIMARYLANGID(id);
    if (primary == LANG_RUSSIAN || primary == LANG_UKRAINIAN || primary == LANG_BELARUSIAN) {
        return Lang::Ru;
    }
    return Lang::En;
}

const Strings& GetStrings(Lang lang) {
    static const Strings kRu = {
        Lang::Ru,
        "Dirt Town Mod Installer — Моды druidqwerty",
        "Автономный установщик модов автора druidqwerty (SteamID 76561198068633311) для Dirt Town",
        "EN / RU",
        "Обновить",

        "Папка Dirt Town:",
        "Папка Workshop (5275590):",
        "Профиль / сейвы:",
        "Источник установки:",
        "Обзор...",
        "Локальный Steam Workshop (приоритетно)",
        "GitHub Releases (актуальная версия онлайн)",
        "OK",
        "Не найден",
        "Не указан",

        "Мод",
        "Тип",
        "Подписка / Workshop",
        "В игре",
        "Доступно",
        "Статус",

        "Файлы в корень игры",
        "Корень + папка ассетов",
        "Нативный Workshop (Format 2)",
        "Установщик (этот инструмент)",
        "Новый мод автора (Steam)",

        "Установлен (актуален)",
        "Актуален (кэш Workshop устарел — обновите через Steam или GitHub)",
        "Доступно обновление",
        "Скачан в Workshop — не установлен",
        "Автоматически через Steam",
        "Установлен локально (mods)",
        "Не подписан",
        "Конфликт / чужой файл",
        "Обнаружен новый мод автора",
        "Актуальная версия",
        "Доступно обновление установщика",

        "Установить / Обновить выбранные",
        "Удалить выбранные",
        "Подписаться в Steam",
        "Все моды автора в Steam",
        "Откат (Бэкапы)...",
        "Бэкап сейвов перед изменением",

        "Детали и состав файлов выбранного мода",
        "Журнал операций",
        "Выберите мод в списке, чтобы увидеть описание, примечания и пофайловый статус.",

        "OK",
        "Отличается",
        "Отсутствует",
        "ЧУЖОЙ ФАЙЛ",
        "Изменён пользователем",

        "Откат из резервной копии (Бэкапы)",
        "Восстановить выбранный бэкап",
        "Также восстановить сейвы (saves/ и player/)",
        "Закрыть",
        "Резервных копий пока нет. Они создаются автоматически перед каждой операцией.",
        "Отметьте галочками хотя бы один мод в списке.",
        "Обнаружен запущенный процесс dirttown.exe или DirtRadio.exe.\nЗакройте игру и радио перед изменением файлов!",
        "Удалить выбранные моды из папки игры?\nПеред удалением будет создана резервная копия.",
        "Обнаружен чужой/неизвестный системный файл (например сторонний VERSION.dll / WINMM.dll / dxgi.dll).\nПерезапись заблокирована для безопасности. Вы уверены, что хотите принудительно перезаписать его (с бэкапом)?",
        "Восстановить состояние файлов из выбранной резервной копии?",
        "Операция успешно завершена.",
        "Операция завершена с ошибками. Подробности смотрите в журнале.",
        "Дождитесь завершения текущей операции.",
        "Этот мод ещё не опубликован в Steam Workshop (ID не задан). Вы можете открыть его страницу на GitHub."
    };

    static const Strings kEn = {
        Lang::En,
        "Dirt Town Mod Installer — druidqwerty Mods",
        "Standalone installer exclusively for druidqwerty's Dirt Town mods (SteamID 76561198068633311)",
        "RU / EN",
        "Refresh",

        "Dirt Town folder:",
        "Workshop folder (5275590):",
        "Profile / saves:",
        "Install source:",
        "Browse...",
        "Local Steam Workshop (Priority)",
        "GitHub Releases (Latest Online)",
        "OK",
        "Missing",
        "Not set",

        "Mod",
        "Type",
        "Workshop / Sub",
        "In Game",
        "Available",
        "Status",

        "Game root files",
        "Root + assets folder",
        "Native Workshop (Format 2)",
        "Installer (This App)",
        "New author mod (Steam)",

        "Installed (Up to date)",
        "Up to date (Workshop cache stale — update via Steam or GitHub)",
        "Update available",
        "Downloaded in Workshop — Ready to install",
        "Managed by Steam Workshop",
        "Installed locally (mods)",
        "Not subscribed",
        "Conflict / Foreign file",
        "Discovered new author mod",
        "Up to date",
        "Installer update available",

        "Install / Update Selected",
        "Uninstall Selected",
        "Subscribe on Steam",
        "All Author Mods on Steam",
        "Rollback (Backups)...",
        "Backup saves before changes",

        "Selected Mod Details & File Status",
        "Operation Log",
        "Select a mod in the list to inspect its description, compatibility notes, and per-file SHA-256 status.",

        "OK",
        "Differs",
        "Missing",
        "FOREIGN FILE",
        "User modified",

        "Rollback from Backup",
        "Restore Selected Backup",
        "Also restore saves (saves/ and player/)",
        "Close",
        "No backups yet. A backup is created automatically before every install, update, or uninstall.",
        "Check at least one mod in the list first.",
        "dirttown.exe or DirtRadio.exe is currently running.\nPlease close the game and radio before modifying files!",
        "Uninstall selected mods from the game folder?\nA backup will be created automatically before removal.",
        "A foreign/unknown proxy file was detected (e.g. third-party VERSION.dll / WINMM.dll / dxgi.dll).\nOverwrite is blocked for safety. Force overwrite with backup anyway?",
        "Restore files from the selected backup?",
        "Operation completed successfully.",
        "Operation finished with errors. See the log below for details.",
        "Please wait for the current operation to finish.",
        "This mod is not published to Steam Workshop yet (no Workshop ID). Opening GitHub repository instead."
    };

    return (lang == Lang::Ru) ? kRu : kEn;
}

} // namespace dtinst
