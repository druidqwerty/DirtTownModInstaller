@echo off
setlocal DisableDelayedExpansion
chcp 65001 >nul 2>&1
set "DTINST_SELF=%~f0"
set "DTINST_ARG_PACK="
:dtinst_arg_loop
if "%~1"=="" goto :dtinst_arg_done
set "DTINST_ARG_PACK=%DTINST_ARG_PACK%@@DTINST_ARG@@%~1"
shift
goto :dtinst_arg_loop
:dtinst_arg_done
powershell -NoProfile -ExecutionPolicy Bypass -Command "$ErrorActionPreference='Stop'; $raw=[System.IO.File]::ReadAllText($env:DTINST_SELF,[System.Text.UTF8Encoding]::new($false)); $idx=$raw.IndexOf([char]10+'###DTINST_PS_BEGIN###'); if($idx -lt 0){throw 'Payload marker not found.'}; & ([ScriptBlock]::Create($raw.Substring($idx+1)))"
set "DTINST_EC=%ERRORLEVEL%"
if "%DTINST_EC%"=="9009" (
    if exist "%SystemRoot%\System32\WindowsPowerShell\v1.0\powershell.exe" (
        "%SystemRoot%\System32\WindowsPowerShell\v1.0\powershell.exe" -NoProfile -ExecutionPolicy Bypass -Command "$ErrorActionPreference='Stop'; $raw=[System.IO.File]::ReadAllText($env:DTINST_SELF,[System.Text.UTF8Encoding]::new($false)); $idx=$raw.IndexOf([char]10+'###DTINST_PS_BEGIN###'); if($idx -lt 0){throw 'Payload marker not found.'}; & ([ScriptBlock]::Create($raw.Substring($idx+1)))"
        set "DTINST_EC=%ERRORLEVEL%"
    )
)
endlocal & exit /b %DTINST_EC%
###DTINST_PS_BEGIN###
# ==============================================================================
# Dirt Town Mod Installer v2.3.0 (druidqwerty)
# Plain-text, zero-obfuscation, PowerShell 5.1+ hybrid .bat mod manager & rescue tool
# Strictly author's mods only: creator == 76561198068633311, AppID == 5275590
# Source & CI Releases: https://github.com/druidqwerty/DirtTownModInstaller
# License: MIT
# ==============================================================================

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

try {
    [Console]::InputEncoding  = [System.Text.UTF8Encoding]::new($false)
    [Console]::OutputEncoding = [System.Text.UTF8Encoding]::new($false)
    $OutputEncoding = [System.Text.UTF8Encoding]::new($false)
} catch {}

try {
    [System.Net.ServicePointManager]::SecurityProtocol = [System.Net.ServicePointManager]::SecurityProtocol -bor [System.Net.SecurityProtocolType]::Tls12
} catch {
    try { [System.Net.ServicePointManager]::SecurityProtocol = [System.Net.SecurityProtocolType]::Tls12 } catch {}
}

Add-Type -AssemblyName System.IO.Compression
Add-Type -AssemblyName System.IO.Compression.FileSystem

if (-not ([System.Management.Automation.PSTypeName]'DTInstNative').Type) {
    Add-Type -TypeDefinition @"
using System;
using System.Runtime.InteropServices;
public static class DTInstNative {
    [DllImport("kernel32.dll", SetLastError = true, CharSet = CharSet.Unicode)]
    public static extern bool MoveFileExW(string lpExistingFileName, string lpNewFileName, uint dwFlags);
}
"@
}

# --- Constants ---
$script:AppVersion         = '2.3.0'
$script:AuthorName         = 'druidqwerty'
$script:AuthorSteamId64    = '76561198068633311'
$script:DirtTownAppId      = 5275590
$script:DirtTownAppIdStr   = '5275590'
$script:TmpCopySeq         = 0
$script:BrokenDxgiHashes   = @('07d34cf72fa5a52ad5e8c12bb3a50ba9367db1f1a883e0d106ea6dd53fc4226d')
$script:BrokenDxgiPrefixes = @('9ad32635')
$script:Utf8NoBom          = [System.Text.UTF8Encoding]::new($false)
$script:Latin1Encoding     = [System.Text.Encoding]::GetEncoding(28591)

$script:EmbeddedCatalogJson = @'
{
  "schema_version": 1,
  "author_name": "druidqwerty",
  "author_steam_id64": "76561198068633311",
  "app_id": 5275590,
  "catalog_url": "https://raw.githubusercontent.com/druidqwerty/DirtTownModInstaller/main/catalog.json",
  "mods": [
    {
      "id": "mod_economy",
      "name_en": "Dirt Town: Mod Economy",
      "name_ru": "Экономика модов (Mod Economy)",
      "description_en": "Makes modded vehicles, heavy machinery, and attachments purchasable in Forward Station Shop with balanced prices, 4-tab Economy Panel, Sell, Test Drive, and co-op sync.",
      "description_ru": "Делает всю модовую технику и навесное оборудование платными в магазине передовой станции: сбалансированные цены, панель «Экономика», продажа, тест-драйв и синхронизация в коопе.",
      "workshop_id": "3862247526",
      "workshop_guide_only": true,
      "github_repo": "druidqwerty/DirtTownModEconomy",
      "install_type": "game_root_files",
      "files": [
        "VERSION.dll",
        "mod_shop_prices.toml"
      ],
      "directories": [],
      "text_config_files": [
        "mod_shop_prices.toml"
      ],
      "protected_files": [
        "mod_shop_prices.local.toml",
        "mod_shop_prices.toml.bak",
        "mod_shop_prices.unlisted_export.toml",
        "dirttown_mod_economy.log"
      ],
      "requires_branch": "staging5",
      "requires_pair_update": false,
      "allow_prerelease": false,
      "check_dotnet8_desktop": false,
      "check_webview2": false,
      "native_mod_folder": "",
      "binary_markers": {
        "VERSION.dll": [
          "dirttown_mod_economy.log",
          "mod_shop_prices.toml",
          "mod_shop_prices.local.toml"
        ]
      },
      "notes_en": "Requires Steam beta branch 'staging5'. Keep your custom price overrides in mod_shop_prices.local.toml so updates never overwrite them.",
      "notes_ru": "Требуется тестовая ветка Steam «staging5». Личные правки цен храните в mod_shop_prices.local.toml — они сохраняются при обновлениях."
    },
    {
      "id": "dirt_radio",
      "name_en": "Dirt Town Radio",
      "name_ru": "Радио Dirt Town (Dirt Town Radio)",
      "description_en": "Synchronized in-cab Yandex Music radio for solo and private co-op. Launches automatically with Dirt Town, includes hotkeys, OSD overlay, and diagnostics.",
      "description_ru": "Синхронизированное радио Яндекс Музыки в кабине для одиночной игры и коопа. Автозапуск вместе с игрой, горячие клавиши, оверлей OSD и диагностика.",
      "workshop_id": "3862616563",
      "workshop_guide_only": true,
      "github_repo": "druidqwerty/DirtTownRadio",
      "install_type": "game_root_files",
      "files": [
        "WINMM.dll",
        "DirtRadio.exe"
      ],
      "directories": [],
      "text_config_files": [],
      "protected_files": [
        "%LOCALAPPDATA%\\DirtTownRadio\\*"
      ],
      "requires_branch": "staging5",
      "requires_pair_update": true,
      "allow_prerelease": true,
      "check_dotnet8_desktop": true,
      "check_webview2": true,
      "native_mod_folder": "",
      "binary_markers": {
        "WINMM.dll": [
          "radio_native.log",
          "DirtRadio.exe",
          "DirtTownRadio"
        ],
        "DirtRadio.exe": [
          "DirtTownRadio",
          "DirtRadio"
        ]
      },
      "notes_en": "Requires Steam beta branch 'staging5', .NET 8 Desktop Runtime x64, and Microsoft Edge WebView2 Runtime. WINMM.dll and DirtRadio.exe are always updated as a pair.",
      "notes_ru": "Требуется ветка Steam «staging5», .NET 8 Desktop Runtime x64 и Microsoft Edge WebView2 Runtime. WINMM.dll и DirtRadio.exe всегда обновляются строго парой."
    },
    {
      "id": "character_skins",
      "name_en": "Dirt Town: Character Skins Pack (40 Outfits)",
      "name_ru": "Набор скинов персонажей (40 образов)",
      "description_en": "Adds 40 detailed 3D crew outfits (construction, heavy machinery, rescue, expedition) with an in-game F8 Wardrobe selector and full compatibility with Mod Economy & Radio.",
      "description_ru": "Добавляет 40 детальных 3D-образов рабочих, операторов, спасателей и экспедиционников с внутриигровым гардеробом по F8. Полностью совместим с Mod Economy и Radio.",
      "workshop_id": "3862873969",
      "workshop_guide_only": true,
      "github_repo": "druidqwerty/DirtTownCharacterSkins",
      "install_type": "game_root_and_dir",
      "files": [
        "dxgi.dll"
      ],
      "directories": [
        "character_skins"
      ],
      "text_config_files": [
        "character_skins/skins.toml"
      ],
      "protected_files": [
        "character_skins_config.toml",
        "dirttown_character_skins.log"
      ],
      "requires_branch": "staging5",
      "requires_pair_update": false,
      "allow_prerelease": false,
      "check_dotnet8_desktop": false,
      "check_webview2": false,
      "native_mod_folder": "",
      "binary_markers": {
        "dxgi.dll": [
          "character_skins_config.toml",
          "dirttown_character_skins.log",
          "avatar/dtskins/"
        ]
      },
      "notes_en": "Requires Steam beta branch 'staging5'. Press F8 in-game to open the Wardrobe. Your selected outfit and settings in character_skins_config.toml are preserved across updates.",
      "notes_ru": "Требуется ветка Steam «staging5». Нажмите F8 в игре для открытия Гардероба. Выбранный скин и настройки в character_skins_config.toml сохраняются при обновлениях."
    },
    {
      "id": "fast_load",
      "name_en": "Dirt Town: Fast Load",
      "name_ru": "Ускоритель загрузки (Fast Load)",
      "description_en": "Accelerates mod preview rendering (~4x faster + per-item hardlink cache), startup data_stamp hashing (4.6s -> <1ms), data.pack mmap & RAM LRU caching, and skips read-only GPU stalls.",
      "description_ru": "Ускоряет генерацию превью модов (~в 4 раза быстрее + попредметный hardlink-кэш), хэширование data_stamp (4,6 с -> <1 мс), чтение data.pack (PackMmap + LRU) и убирает простои GPU.",
      "workshop_id": "3864281015",
      "workshop_guide_only": true,
      "github_repo": "druidqwerty/DirtTownFastLoad",
      "install_type": "game_root_files",
      "files": [
        "WinPixEventRuntime.dll"
      ],
      "directories": [],
      "text_config_files": [],
      "protected_files": [
        "fast_load_config.toml",
        "fast_load_data_stamp.cache",
        "dirttown_fast_load.log"
      ],
      "requires_branch": "staging5",
      "requires_pair_update": false,
      "allow_prerelease": false,
      "check_dotnet8_desktop": false,
      "check_webview2": false,
      "native_mod_folder": "",
      "binary_markers": {
        "WinPixEventRuntime.dll": [
          "dirttown_fast_load.log",
          "fast_load_config.toml",
          "Dirt Town: Fast Load"
        ]
      },
      "notes_en": "Requires Steam beta branch 'staging5'. Fully compatible with Mod Economy (VERSION.dll), Dirt Town Radio (WINMM.dll), and Character Skins (dxgi.dll). Personal settings in fast_load_config.toml are preserved across updates.",
      "notes_ru": "Требуется ветка Steam «staging5». Полностью совместим с Mod Economy (VERSION.dll), Dirt Town Radio (WINMM.dll) и Character Skins (dxgi.dll). Личные настройки в fast_load_config.toml сохраняются при обновлениях."
    },
    {
      "id": "g350d_pack",
      "name_en": "Mercedes-Benz G 350 d | Station Wagon 4.5 Pack",
      "name_ru": "Mercedes-Benz G 350 d | Пак Station Wagon 4.5",
      "description_en": "Eight detailed W464 G 350 d expedition units (Station Wagon 4.5, High Trail, Snowcat, Expedition 6x6, 6x6 Crane, 6x6 Heavy Tipper, Plow, Expedition Ramp Trailer) with opening doors/hood, 3D OM 656 engine bay, and first-person cabin.",
      "description_ru": "Восемь детальных единиц техники W464 G 350 d (Station Wagon 4.5, High Trail, Snowcat, Expedition 6x6, 6x6 Crane / КМУ, 6x6 Heavy Tipper / самосвал, Plow / отвал, Expedition Ramp Trailer / экспедиционный прицеп) с открываемыми дверями/капотом, 3D-дизелем OM 656 и салоном от 1-го лица.",
      "workshop_id": "3862313240",
      "workshop_guide_only": false,
      "github_repo": "druidqwerty/DirtTownG350d",
      "install_type": "native_workshop_mod",
      "files": [],
      "directories": [],
      "text_config_files": [],
      "protected_files": [],
      "requires_branch": "",
      "requires_pair_update": false,
      "allow_prerelease": false,
      "check_dotnet8_desktop": false,
      "check_webview2": false,
      "native_mod_folder": "dq_g350d_45",
      "binary_markers": {},
      "notes_en": "Native Dirt Town Format 2 mod, verified on the current Steam beta branch 'staging5'. When subscribed in Steam Workshop, the game loads it automatically (no manual copy needed). Never enable both Workshop and local mods\\dq_g350d_45 at the same time.",
      "notes_ru": "Нативный мод Dirt Town (формат 2), проверен под актуальной веткой Steam «staging5». При подписке в Steam Workshop игра подключает его сама (перенос не нужен). Не включайте одновременно Workshop и локальную копию в mods\\dq_g350d_45."
    },
    {
      "id": "mod_installer",
      "name_en": "Dirt Town Mod Installer (This Script)",
      "name_ru": "Установщик модов Dirt Town (этот скрипт)",
      "description_en": "Self-contained plain-text .bat interactive mod installer & rescue tool exclusively for druidqwerty's Dirt Town mods with SHA-256 verification, staging5 branch guard, save backups, and byte-exact rollback.",
      "description_ru": "Автономный текстовый .bat-установщик и инструмент восстановления запуска строго для модов druidqwerty для Dirt Town с проверкой SHA-256, контролем ветки staging5, бэкапом сейвов и побайтовым откатом.",
      "workshop_id": "",
      "workshop_guide_only": false,
      "github_repo": "druidqwerty/DirtTownModInstaller",
      "install_type": "self_tool",
      "files": [
        "DirtTownModInstaller.bat"
      ],
      "directories": [],
      "text_config_files": [],
      "protected_files": [],
      "requires_branch": "",
      "requires_pair_update": false,
      "allow_prerelease": false,
      "check_dotnet8_desktop": false,
      "check_webview2": false,
      "native_mod_folder": "",
      "binary_markers": {},
      "notes_en": "Distributed exclusively via GitHub Releases (Dirt Town Steam Workshop rules prohibit executables, installers, and OS scripts). Checks GitHub Releases for newer versions.",
      "notes_ru": "Распространяется исключительно через GitHub Releases (правила Steam Workshop Dirt Town запрещают исполняемые файлы, установщики и системные скрипты). Проверяет обновления на GitHub Releases."
    }
  ]
}
'@

# ==============================================================================
# 1. Localization & Output Helpers
# ==============================================================================

function Pick-Lang {
    param([string]$Lang, [string]$Ru, [string]$En)
    if ($Lang -eq 'ru') { return $Ru }
    return $En
}

function Write-ColorLine {
    param([string]$Text, [string]$Color = 'Gray')
    Write-Host $Text -ForegroundColor $Color
}

function Get-Prop {
    param($Obj, [string]$Name, $Default = $null)
    if ($null -eq $Obj) { return $Default }
    if ($Obj -is [System.Collections.IDictionary]) {
        if ($Obj.Contains($Name)) { return $Obj[$Name] }
        return $Default
    }
    $prop = $Obj.PSObject.Properties[$Name]
    if ($null -ne $prop) { return $prop.Value }
    return $Default
}

function Get-PropString {
    param($Obj, [string]$Name, [string]$Default = '')
    $v = Get-Prop $Obj $Name $null
    if ($null -eq $v) { return $Default }
    return [string]$v
}

function Get-PropBool {
    param($Obj, [string]$Name, [bool]$Default = $false)
    $v = Get-Prop $Obj $Name $null
    if ($null -eq $v) { return $Default }
    return [bool]$v
}

function Get-PropInt64 {
    param($Obj, [string]$Name, [int64]$Default = 0)
    $v = Get-Prop $Obj $Name $null
    if ($null -eq $v) { return $Default }
    [int64]$parsed = 0
    if ([int64]::TryParse([string]$v, [ref]$parsed)) { return $parsed }
    return $Default
}

function Get-PropStringArray {
    param($Obj, [string]$Name)
    $v = Get-Prop $Obj $Name $null
    $res = New-Object System.Collections.Generic.List[string]
    if ($null -ne $v) {
        foreach ($item in @($v)) {
            if ($null -ne $item) {
                $s = [string]$item
                if ($s.Length -gt 0) { $res.Add($s) }
            }
        }
    }
    return [string[]]$res.ToArray()
}

# ==============================================================================
# 2. Path, Hash, Atomic I/O, SemVer & Environment Helpers
# ==============================================================================

function Normalize-RelKey {
    param([string]$Rel)
    if ([string]::IsNullOrEmpty($Rel)) { return '' }
    $s = $Rel.Trim()
    while ($s.StartsWith('./') -or $s.StartsWith('.\')) {
        $s = $s.Substring(2)
    }
    return ($s -replace '\\', '/')
}

function Test-WindowsReservedName {
    param([string]$Component)
    $c = $Component.TrimEnd('.', ' ')
    $dotIdx = $c.IndexOf('.')
    if ($dotIdx -ge 0) { $c = $c.Substring(0, $dotIdx) }
    $u = $c.ToUpperInvariant()
    $reserved = @(
        'CON','PRN','AUX','NUL',
        'COM1','COM2','COM3','COM4','COM5','COM6','COM7','COM8','COM9',
        'LPT1','LPT2','LPT3','LPT4','LPT5','LPT6','LPT7','LPT8','LPT9'
    )
    return ($reserved -contains $u)
}

function Test-SafeRelativePath {
    param([string]$RelPath, [ref]$NormalizedOut)
    $NormalizedOut.Value = ''
    if ([string]::IsNullOrEmpty($RelPath)) { return $false }
    if ($RelPath[0] -eq '/' -or $RelPath[0] -eq '\') { return $false }
    for ($i = 0; $i -lt $RelPath.Length; $i++) {
        $ch = $RelPath[$i]
        $code = [int][char]$ch
        if ($code -lt 0x20 -or $ch -eq ':' -or $ch -eq '*' -or $ch -eq '?' -or
            $ch -eq '"' -or $ch -eq '<' -or $ch -eq '>' -or $ch -eq '|') {
            return $false
        }
    }
    $parts = New-Object System.Collections.Generic.List[string]
    $rawParts = $RelPath -split '[/\\]'
    foreach ($seg in $rawParts) {
        if ($seg.Length -eq 0) { continue }
        if ($seg -eq '.' -or $seg -eq '..') { return $false }
        if ($seg.EndsWith(' ') -or $seg.EndsWith('.')) { return $false }
        if (Test-WindowsReservedName $seg) { return $false }
        $parts.Add($seg)
    }
    if ($parts.Count -eq 0) { return $false }
    $NormalizedOut.Value = ($parts.ToArray() -join '/')
    return $true
}

function Test-PathStartsWithDir {
    param([string]$ChildPath, [string]$ParentDir)
    if ([string]::IsNullOrEmpty($ChildPath) -or [string]::IsNullOrEmpty($ParentDir)) { return $false }
    $absChild  = [System.IO.Path]::GetFullPath($ChildPath).TrimEnd('\')
    $absParent = [System.IO.Path]::GetFullPath($ParentDir).TrimEnd('\')
    if ($absChild.Equals($absParent, [System.StringComparison]::OrdinalIgnoreCase)) { return $true }
    $prefix = $absParent + '\'
    return $absChild.StartsWith($prefix, [System.StringComparison]::OrdinalIgnoreCase)
}

function Join-RelPath {
    param([string]$BaseDir, [string]$RelSlashPath)
    $winRel = ($RelSlashPath -replace '/', '\')
    return [System.IO.Path]::Combine($BaseDir, $winRel)
}

function Get-FileSha256 {
    param([string]$Path)
    $sha = [System.Security.Cryptography.SHA256]::Create()
    $fs = [System.IO.File]::Open($Path, [System.IO.FileMode]::Open, [System.IO.FileAccess]::Read, [System.IO.FileShare]::ReadWrite)
    try {
        $hashBytes = $sha.ComputeHash($fs)
        return ([System.BitConverter]::ToString($hashBytes) -replace '-', '').ToLowerInvariant()
    } finally {
        $fs.Dispose()
        $sha.Dispose()
    }
}

function Get-FileSha256NormalizedLf {
    param([string]$Path)
    $raw = [System.IO.File]::ReadAllBytes($Path)
    $ms = New-Object System.IO.MemoryStream($raw.Length)
    $sha = [System.Security.Cryptography.SHA256]::Create()
    try {
        for ($i = 0; $i -lt $raw.Length; $i++) {
            if ($raw[$i] -eq 13 -and ($i + 1) -lt $raw.Length -and $raw[$i + 1] -eq 10) {
                continue
            }
            $ms.WriteByte($raw[$i])
        }
        $ms.Position = 0
        $hashBytes = $sha.ComputeHash($ms)
        return ([System.BitConverter]::ToString($hashBytes) -replace '-', '').ToLowerInvariant()
    } finally {
        $ms.Dispose()
        $sha.Dispose()
    }
}

function Parse-Sha256Sums {
    param([string]$Text)
    $map = @{}
    if ([string]::IsNullOrEmpty($Text)) { return $map }
    $lines = $Text -split "`r?`n"
    foreach ($line in $lines) {
        $t = $line.Trim()
        if ($t.Length -eq 0 -or $t.StartsWith('#')) { continue }
        if ($t -match '^([0-9a-fA-F]{64})\s+\*?(.+)$') {
            $hex = $Matches[1].ToLowerInvariant()
            $rel = Normalize-RelKey $Matches[2]
            if ($rel.Length -gt 0) {
                if ($map.ContainsKey($rel) -and $map[$rel] -ne $hex) { throw "Conflicting SHA-256 entries: $rel" }
                $map[$rel] = $hex
                $lrel = $rel.ToLowerInvariant()
                if (-not $map.ContainsKey($lrel)) {
                    $map[$lrel] = $hex
                }
            }
        }
    }
    return $map
}

function Read-DirSha256Sums {
    param([string]$DirPath)
    if ([string]::IsNullOrEmpty($DirPath)) { return @{} }
    $p = [System.IO.Path]::Combine($DirPath, 'SHA256SUMS.txt')
    if (-not [System.IO.File]::Exists($p)) { return @{} }
    try {
        $txt = [System.IO.File]::ReadAllText($p, $script:Utf8NoBom)
        return (Parse-Sha256Sums $txt)
    } catch {
        return @{}
    }
}

function Get-ExpectedHash {
    param([hashtable]$Sums, [string]$RelPath)
    if ($null -eq $Sums -or $Sums.Count -eq 0) { return '' }
    $k = Normalize-RelKey $RelPath
    if ($Sums.ContainsKey($k)) { return [string]$Sums[$k] }
    $lk = $k.ToLowerInvariant()
    if ($Sums.ContainsKey($lk)) { return [string]$Sums[$lk] }
    return ''
}

function Test-IsBrokenDxgiHash {
    param([string]$Hash)
    if ([string]::IsNullOrEmpty($Hash)) { return $false }
    $lh = $Hash.ToLowerInvariant()
    if ($script:BrokenDxgiHashes -contains $lh) { return $true }
    foreach ($pref in $script:BrokenDxgiPrefixes) {
        if ($lh.StartsWith($pref, [System.StringComparison]::OrdinalIgnoreCase)) { return $true }
    }
    return $false
}

function Test-FileContainsAnyMarker {
    param([string]$Path, [string[]]$Markers)
    if ($null -eq $Markers -or @($Markers).Count -eq 0) { return $false }
    if (-not [System.IO.File]::Exists($Path)) { return $false }
    $fi = New-Object System.IO.FileInfo($Path)
    if ($fi.Length -le 0 -or $fi.Length -gt (64 * 1024 * 1024)) { return $false }
    try {
        $bytes = [System.IO.File]::ReadAllBytes($Path)
    } catch {
        return $false
    }
    $asciiText = $script:Latin1Encoding.GetString($bytes)
    $utf16Even = [System.Text.Encoding]::Unicode.GetString($bytes)
    $utf16Odd  = ''
    if ($bytes.Length -gt 2) {
        $utf16Odd = [System.Text.Encoding]::Unicode.GetString($bytes, 1, $bytes.Length - 1)
    }
    foreach ($m in $Markers) {
        if ([string]::IsNullOrEmpty($m)) { continue }
        if ($asciiText.IndexOf($m, [System.StringComparison]::Ordinal) -ge 0) { return $true }
        if ($utf16Even.IndexOf($m, [System.StringComparison]::Ordinal) -ge 0) { return $true }
        if ($utf16Odd.Length -gt 0 -and $utf16Odd.IndexOf($m, [System.StringComparison]::Ordinal) -ge 0) { return $true }
    }
    return $false
}

function Copy-FileAtomic {
    param([string]$SrcPath, [string]$DstPath)
    $parent = [System.IO.Path]::GetDirectoryName($DstPath)
    if (-not [string]::IsNullOrEmpty($parent) -and -not [System.IO.Directory]::Exists($parent)) {
        [void][System.IO.Directory]::CreateDirectory($parent)
    }
    $script:TmpCopySeq++
    $tmpPath = "$DstPath.dtinst.tmp.$PID.$($script:TmpCopySeq)"
    $srcStream = $null
    $dstStream = $null
    try {
        $srcStream = [System.IO.File]::Open($SrcPath, [System.IO.FileMode]::Open, [System.IO.FileAccess]::Read, [System.IO.FileShare]::ReadWrite)
        $dstStream = [System.IO.File]::Open($tmpPath, [System.IO.FileMode]::Create, [System.IO.FileAccess]::Write, [System.IO.FileShare]::None)
        $buf = New-Object byte[] (256 * 1024)
        while ($true) {
            $got = $srcStream.Read($buf, 0, $buf.Length)
            if ($got -le 0) { break }
            $dstStream.Write($buf, 0, $got)
        }
        $dstStream.Flush($true)
        $dstStream.Dispose(); $dstStream = $null
        $srcStream.Dispose(); $srcStream = $null

        # MOVEFILE_REPLACE_EXISTING (1) | MOVEFILE_WRITE_THROUGH (8) = 9
        $ok = [DTInstNative]::MoveFileExW($tmpPath, $DstPath, [uint32]9)
        if (-not $ok) {
            $winErr = [System.Runtime.InteropServices.Marshal]::GetLastWin32Error()
            throw "Atomic MoveFileExW failed for '$DstPath' (Win32 error $winErr)."
        }
    } catch {
        if ($null -ne $dstStream) { try { $dstStream.Dispose() } catch {} }
        if ($null -ne $srcStream) { try { $srcStream.Dispose() } catch {} }
        if ([System.IO.File]::Exists($tmpPath)) { try { [System.IO.File]::Delete($tmpPath) } catch {} }
        throw
    }
}

function Write-TextFileAtomic {
    param([string]$DstPath, [string]$Text)
    $parent = [System.IO.Path]::GetDirectoryName($DstPath)
    if (-not [string]::IsNullOrEmpty($parent) -and -not [System.IO.Directory]::Exists($parent)) {
        [void][System.IO.Directory]::CreateDirectory($parent)
    }
    $script:TmpCopySeq++
    $tmpPath = "$DstPath.dtinst.tmp.$PID.$($script:TmpCopySeq)"
    try {
        $bytes = $script:Utf8NoBom.GetBytes($Text)
        $fs = [System.IO.File]::Open($tmpPath, [System.IO.FileMode]::Create, [System.IO.FileAccess]::Write, [System.IO.FileShare]::None)
        try {
            $fs.Write($bytes, 0, $bytes.Length)
            $fs.Flush($true)
        } finally {
            $fs.Dispose()
        }
        $ok = [DTInstNative]::MoveFileExW($tmpPath, $DstPath, [uint32]9)
        if (-not $ok) {
            $winErr = [System.Runtime.InteropServices.Marshal]::GetLastWin32Error()
            throw "Atomic MoveFileExW failed for '$DstPath' (Win32 error $winErr)."
        }
    } catch {
        if ([System.IO.File]::Exists($tmpPath)) { try { [System.IO.File]::Delete($tmpPath) } catch {} }
        throw
    }
}

function Parse-Semver {
    param([string]$Value)
    $res = @{ Valid = $false; Major = 0; Minor = 0; Patch = 0; Pre = '' }
    if ([string]::IsNullOrWhiteSpace($Value)) { return $res }
    $s = $Value.Trim()
    if ($s.StartsWith('v') -or $s.StartsWith('V')) { $s = $s.Substring(1) }
    $plus = $s.IndexOf('+')
    if ($plus -ge 0) { $s = $s.Substring(0, $plus) }
    $dash = $s.IndexOf('-')
    if ($dash -ge 0) {
        $res.Pre = $s.Substring($dash + 1)
        $s = $s.Substring(0, $dash)
    }
    $parts = $s -split '\.'
    if ($parts.Length -eq 0 -or $parts.Length -gt 4) { return $res }
    $nums = @(0, 0, 0)
    for ($i = 0; $i -lt [Math]::Min(3, $parts.Length); $i++) {
        [int]$n = 0
        if (-not [int]::TryParse($parts[$i], [ref]$n)) { return $res }
        $nums[$i] = $n
    }
    $res.Major = $nums[0]
    $res.Minor = $nums[1]
    $res.Patch = $nums[2]
    $res.Valid = $true
    return $res
}

function Compare-Semver {
    param([string]$A, [string]$B)
    $sa = Parse-Semver $A
    $sb = Parse-Semver $B
    if (-not $sa.Valid -and -not $sb.Valid) { return [string]::CompareOrdinal($A, $B) }
    if ($sa.Valid -ne $sb.Valid) { if ($sa.Valid) { return 1 } else { return -1 } }
    if ($sa.Major -ne $sb.Major) { if ($sa.Major -lt $sb.Major) { return -1 } else { return 1 } }
    if ($sa.Minor -ne $sb.Minor) { if ($sa.Minor -lt $sb.Minor) { return -1 } else { return 1 } }
    if ($sa.Patch -ne $sb.Patch) { if ($sa.Patch -lt $sb.Patch) { return -1 } else { return 1 } }
    if ($sa.Pre -eq '' -and $sb.Pre -eq '') { return 0 }
    if ($sa.Pre -eq '') { return 1 }
    if ($sb.Pre -eq '') { return -1 }
    return [string]::CompareOrdinal($sa.Pre, $sb.Pre)
}

function Get-CurrentUnixTime {
    return [int64][Math]::Floor(([DateTime]::UtcNow - [DateTime]::new(1970, 1, 1, 0, 0, 0, [DateTimeKind]::Utc)).TotalSeconds)
}

function Get-FileMtimeUnix {
    param([string]$Path)
    if (-not [System.IO.File]::Exists($Path)) { return [int64]0 }
    try {
        $utc = [System.IO.File]::GetLastWriteTimeUtc($Path)
        return [int64][Math]::Floor(($utc - [DateTime]::new(1970, 1, 1, 0, 0, 0, [DateTimeKind]::Utc)).TotalSeconds)
    } catch {
        return [int64]0
    }
}

function Format-UnixTime {
    param([int64]$UnixSec)
    if ($UnixSec -le 0) { return '-' }
    try {
        $dt = [DateTime]::new(1970, 1, 1, 0, 0, 0, [DateTimeKind]::Utc).AddSeconds($UnixSec).ToLocalTime()
        return $dt.ToString('yyyy-MM-dd HH:mm')
    } catch {
        return '-'
    }
}

function Format-ByteSize {
    param([int64]$Bytes)
    if ($Bytes -lt 1024) { return "$Bytes B" }
    if ($Bytes -lt (1024 * 1024)) { return ('{0:N1} KB' -f ($Bytes / 1024.0)) }
    if ($Bytes -lt (1024 * 1024 * 1024)) { return ('{0:N2} MB' -f ($Bytes / (1024.0 * 1024.0))) }
    return ('{0:N2} GB' -f ($Bytes / (1024.0 * 1024.0 * 1024.0)))
}

function Get-RunningGameProcesses {
    $running = New-Object System.Collections.Generic.List[string]
    foreach ($pair in @(
        @{ Proc = 'dirttown';  Label = 'dirttown.exe' },
        @{ Proc = 'DirtRadio'; Label = 'DirtRadio.exe' }
    )) {
        try {
            $procs = @(Get-Process -Name $pair.Proc -ErrorAction SilentlyContinue)
            if ($procs.Count -gt 0) { $running.Add($pair.Label) }
        } catch {}
    }
    return [string[]]$running.ToArray()
}

function Read-RegistryStringValue {
    param([Microsoft.Win32.RegistryHive]$Hive, [Microsoft.Win32.RegistryView]$View, [string]$SubKey, [string]$ValueName)
    $baseKey = $null
    $key = $null
    try {
        $baseKey = [Microsoft.Win32.RegistryKey]::OpenBaseKey($Hive, $View)
        $key = $baseKey.OpenSubKey($SubKey, $false)
        if ($null -eq $key) { return '' }
        $v = $key.GetValue($ValueName, $null)
        if ($null -eq $v) { return '' }
        return [string]$v
    } catch {
        return ''
    } finally {
        if ($null -ne $key) { try { $key.Dispose() } catch {} }
        if ($null -ne $baseKey) { try { $baseKey.Dispose() } catch {} }
    }
}

function Test-DotNet8DesktopRuntime {
    param([ref]$DetectedVersion)
    $DetectedVersion.Value = ''
    $best = ''
    $subkeys = @(
        'SOFTWARE\dotnet\Setup\InstalledVersions\x64\sharedfx\Microsoft.WindowsDesktop.App',
        'SOFTWARE\WOW6432Node\dotnet\Setup\InstalledVersions\x64\sharedfx\Microsoft.WindowsDesktop.App'
    )
    $views = @([Microsoft.Win32.RegistryView]::Registry64, [Microsoft.Win32.RegistryView]::Registry32)
    foreach ($sk in $subkeys) {
        foreach ($vw in $views) {
            $baseKey = $null
            $key = $null
            try {
                $baseKey = [Microsoft.Win32.RegistryKey]::OpenBaseKey([Microsoft.Win32.RegistryHive]::LocalMachine, $vw)
                $key = $baseKey.OpenSubKey($sk, $false)
                if ($null -ne $key) {
                    foreach ($vn in @($key.GetValueNames())) {
                        if ($vn.StartsWith('8.')) {
                            if ($best -eq '' -or (Compare-Semver $vn $best) -gt 0) { $best = $vn }
                        }
                    }
                }
            } catch {} finally {
                if ($null -ne $key) { try { $key.Dispose() } catch {} }
                if ($null -ne $baseKey) { try { $baseKey.Dispose() } catch {} }
            }
        }
    }
    if ($best -eq '' -and -not [string]::IsNullOrEmpty($env:ProgramFiles)) {
        $dir = [System.IO.Path]::Combine($env:ProgramFiles, 'dotnet\shared\Microsoft.WindowsDesktop.App')
        if ([System.IO.Directory]::Exists($dir)) {
            foreach ($sub in [System.IO.Directory]::GetDirectories($dir)) {
                $name = [System.IO.Path]::GetFileName($sub)
                if ($name.StartsWith('8.')) {
                    if ($best -eq '' -or (Compare-Semver $name $best) -gt 0) { $best = $name }
                }
            }
        }
    }
    if ($best -ne '') {
        $DetectedVersion.Value = $best
        return $true
    }
    return $false
}

function Test-WebView2Runtime {
    param([ref]$DetectedVersion)
    $DetectedVersion.Value = ''
    $probes = @(
        @{ Hive = [Microsoft.Win32.RegistryHive]::LocalMachine; View = [Microsoft.Win32.RegistryView]::Registry64; Key = 'SOFTWARE\WOW6432Node\Microsoft\EdgeUpdate\Clients\{F3017226-FE2A-4295-8BDF-00C3A9A7E4C5}' },
        @{ Hive = [Microsoft.Win32.RegistryHive]::LocalMachine; View = [Microsoft.Win32.RegistryView]::Registry32; Key = 'SOFTWARE\Microsoft\EdgeUpdate\Clients\{F3017226-FE2A-4295-8BDF-00C3A9A7E4C5}' },
        @{ Hive = [Microsoft.Win32.RegistryHive]::LocalMachine; View = [Microsoft.Win32.RegistryView]::Registry64; Key = 'SOFTWARE\Microsoft\EdgeUpdate\Clients\{F3017226-FE2A-4295-8BDF-00C3A9A7E4C5}' },
        @{ Hive = [Microsoft.Win32.RegistryHive]::CurrentUser;  View = [Microsoft.Win32.RegistryView]::Default;    Key = 'Software\Microsoft\EdgeUpdate\Clients\{F3017226-FE2A-4295-8BDF-00C3A9A7E4C5}' }
    )
    foreach ($p in $probes) {
        $pv = Read-RegistryStringValue -Hive $p.Hive -View $p.View -SubKey $p.Key -ValueName 'pv'
        if (-not [string]::IsNullOrEmpty($pv) -and $pv -ne '0.0.0.0') {
            $DetectedVersion.Value = $pv
            return $true
        }
    }
    return $false
}

function Assert-ModPath {
    param([string]$Base, [string]$Relative)
    $safe = ''
    if (-not (Test-SafeRelativePath $Relative ([ref]$safe))) { throw "Unsafe mod path: $Relative" }
    $current = $Base
    foreach ($part in $safe.Split('/')) {
        $current = [IO.Path]::Combine($current, $part)
        try { $attributes = [IO.File]::GetAttributes($current) }
        catch [IO.FileNotFoundException] { break }
        catch [IO.DirectoryNotFoundException] { break }
        if ($attributes -band [IO.FileAttributes]::ReparsePoint) { throw "Linked mod path: $current" }
    }
}

function Get-ModTreeFiles {
    param([string]$Folder)
    $pending = New-Object 'System.Collections.Generic.Stack[string]'
    $pending.Push($Folder)
    while ($pending.Count) {
        $dir = $pending.Pop()
        if ([IO.File]::GetAttributes($dir) -band [IO.FileAttributes]::ReparsePoint) { throw "Linked folder: $dir" }
        foreach ($sub in [IO.Directory]::GetDirectories($dir)) { $pending.Push($sub) }
        foreach ($file in [IO.Directory]::GetFiles($dir)) {
            if ([IO.File]::GetAttributes($file) -band [IO.FileAttributes]::ReparsePoint) { throw "Linked file: $file" }
            $file
        }
    }
}

function Collect-RelativeFilesUnderDir {
    param([string]$RootDir, [string]$RelSubDir)
    $set = New-Object System.Collections.Generic.List[string]
    if ([string]::IsNullOrEmpty($RootDir) -or [string]::IsNullOrEmpty($RelSubDir)) { return @() }
    Assert-ModPath $RootDir $RelSubDir
    $sub = Join-RelPath $RootDir $RelSubDir
    if (-not [System.IO.Directory]::Exists($sub)) { return @() }
    $rootFull = [System.IO.Path]::GetFullPath($RootDir).TrimEnd('\') + '\'
    foreach ($f in (Get-ModTreeFiles $sub)) {
        $full = [System.IO.Path]::GetFullPath($f)
        if ($full.StartsWith($rootFull, [System.StringComparison]::OrdinalIgnoreCase)) {
            $rel = Normalize-RelKey ($full.Substring($rootFull.Length))
            if ($rel.Length -gt 0) { $set.Add($rel) }
        }
    }
    $arr = [string[]]$set.ToArray()
    [Array]::Sort($arr)
    return $arr
}

function Remove-EmptyDirsReverse {
    param([string]$RootDir, [string[]]$RelDirs)
    if ([string]::IsNullOrEmpty($RootDir) -or $null -eq $RelDirs -or @($RelDirs).Count -eq 0) { return }
    $unique = @($RelDirs | Sort-Object -Unique)
    $sorted = @($unique | Sort-Object -Property Length -Descending)
    foreach ($rd in $sorted) {
        $safe = ''
        if (-not (Test-SafeRelativePath $rd ([ref]$safe))) { continue }
        $full = Join-RelPath $RootDir $safe
        if ([System.IO.Directory]::Exists($full)) {
            try {
                $entries = [System.IO.Directory]::GetFileSystemEntries($full)
                if ($entries.Length -eq 0) {
                    [System.IO.Directory]::Delete($full, $false)
                }
            } catch {}
        }
    }
}

# ==============================================================================
# 3. Valve VDF / ACF Parser (libraryfolders.vdf, appmanifest, appworkshop, loginusers)
# ==============================================================================

function Skip-VdfWs {
    param([hashtable]$St)
    $text = $St.Text
    $len  = $St.Len
    $pos  = $St.Pos
    while ($pos -lt $len) {
        $ch = $text[$pos]
        if ($ch -eq ' ' -or $ch -eq "`t" -or $ch -eq "`r" -or $ch -eq "`n") {
            $pos++
        } elseif ($ch -eq '/' -and ($pos + 1) -lt $len -and $text[$pos + 1] -eq '/') {
            $pos += 2
            while ($pos -lt $len -and $text[$pos] -ne "`n") { $pos++ }
        } else {
            break
        }
    }
    $St.Pos = $pos
}

function Read-VdfToken {
    param([hashtable]$St)
    Skip-VdfWs $St
    $text = $St.Text
    $len  = $St.Len
    $pos  = $St.Pos
    if ($pos -ge $len) { return $null }
    $ch = $text[$pos]
    if ($ch -eq '{' -or $ch -eq '}') {
        $St.Pos = $pos + 1
        return @{ Text = [string]$ch; Quoted = $false }
    }
    if ($ch -eq '"') {
        $pos++
        $sb = New-Object System.Text.StringBuilder
        while ($pos -lt $len) {
            $c = $text[$pos]
            $pos++
            if ($c -eq '"') {
                $St.Pos = $pos
                return @{ Text = $sb.ToString(); Quoted = $true }
            }
            if ($c -eq '\' -and $pos -lt $len) {
                $n = $text[$pos]
                $pos++
                switch ($n) {
                    '\' { [void]$sb.Append('\') }
                    '"' { [void]$sb.Append('"') }
                    'n' { [void]$sb.Append("`n") }
                    't' { [void]$sb.Append("`t") }
                    'r' { [void]$sb.Append("`r") }
                    default { [void]$sb.Append('\'); [void]$sb.Append($n) }
                }
            } else {
                [void]$sb.Append($c)
            }
        }
        throw 'Unterminated quoted string in VDF'
    }
    $start = $pos
    while ($pos -lt $len) {
        $c = $text[$pos]
        if ($c -eq ' ' -or $c -eq "`t" -or $c -eq "`r" -or $c -eq "`n" -or $c -eq '{' -or $c -eq '}' -or $c -eq '"') { break }
        $pos++
    }
    $St.Pos = $pos
    return @{ Text = $text.Substring($start, $pos - $start); Quoted = $false }
}

function Read-VdfBlock {
    param([hashtable]$St, [bool]$ExpectClose, [int]$Depth)
    if ($Depth -gt 64) { throw 'VDF nesting depth exceeded' }
    $children = New-Object System.Collections.Generic.List[object]
    $text = $St.Text
    $len  = $St.Len
    while ($true) {
        Skip-VdfWs $St
        if ($St.Pos -ge $len) {
            if ($ExpectClose) { throw "Unexpected EOF before '}' in VDF" }
            break
        }
        if ($text[$St.Pos] -eq '}') {
            if (-not $ExpectClose) { throw "Unexpected '}' at top level of VDF" }
            $St.Pos = $St.Pos + 1
            break
        }
        $kTok = Read-VdfToken $St
        if ($null -eq $kTok) { break }
        if (-not $kTok.Quoted -and ($kTok.Text -eq '{' -or $kTok.Text -eq '}')) {
            throw 'Unexpected brace where VDF key expected'
        }
        Skip-VdfWs $St
        if ($St.Pos -ge $len) { throw "Unexpected EOF after VDF key: $($kTok.Text)" }
        if ($text[$St.Pos] -eq '{') {
            $St.Pos = $St.Pos + 1
            $sub = Read-VdfBlock -St $St -ExpectClose $true -Depth ($Depth + 1)
            $children.Add(@{ Key = $kTok.Text; Node = $sub })
        } else {
            $vTok = Read-VdfToken $St
            if ($null -eq $vTok) { throw "Missing value for VDF key: $($kTok.Text)" }
            if (-not $vTok.Quoted -and $vTok.Text -eq '{') {
                $sub = Read-VdfBlock -St $St -ExpectClose $true -Depth ($Depth + 1)
                $children.Add(@{ Key = $kTok.Text; Node = $sub })
            } else {
                $children.Add(@{ Key = $kTok.Text; Node = @{ IsSection = $false; Value = $vTok.Text } })
            }
        }
    }
    return @{ IsSection = $true; Children = $children }
}

function Parse-Vdf {
    param([string]$Text)
    if ($null -eq $Text) { return $null }
    $startPos = 0
    if ($Text.Length -gt 0 -and [int][char]$Text[0] -eq 0xFEFF) { $startPos = 1 }
    $st = @{ Text = $Text; Len = $Text.Length; Pos = $startPos }
    try {
        return (Read-VdfBlock -St $st -ExpectClose $false -Depth 0)
    } catch {
        return $null
    }
}

function Get-VdfChildCI {
    param($Node, [string]$Key)
    if ($null -eq $Node -or -not $Node.IsSection) { return $null }
    foreach ($entry in $Node.Children) {
        if ($entry.Key.Equals($Key, [System.StringComparison]::OrdinalIgnoreCase)) {
            return $entry.Node
        }
    }
    return $null
}

function Get-VdfStringCI {
    param($Node, [string]$Key, [string]$Default = '')
    $child = Get-VdfChildCI $Node $Key
    if ($null -eq $child -or $child.IsSection) { return $Default }
    return [string]$child.Value
}

function Get-VdfIntCI {
    param($Node, [string]$Key, [int64]$Default = 0)
    $s = Get-VdfStringCI $Node $Key ''
    if ($s -eq '') { return $Default }
    [int64]$v = 0
    if ([int64]::TryParse($s, [ref]$v)) { return $v }
    return $Default
}

function Parse-LibraryFoldersVdf {
    param([string]$Text)
    $result = New-Object System.Collections.Generic.List[object]
    $root = Parse-Vdf $Text
    if ($null -eq $root) { return @() }
    $libRoot = Get-VdfChildCI $root 'libraryfolders'
    if ($null -eq $libRoot -or -not $libRoot.IsSection) { return @() }
    foreach ($entry in $libRoot.Children) {
        if ($entry.Key -notmatch '^\d+$') { continue }
        $path = ''
        $apps = @{}
        if (-not $entry.Node.IsSection) {
            $path = $entry.Node.Value.Trim()
        } else {
            $path = (Get-VdfStringCI $entry.Node 'path' '').Trim()
            $appsNode = Get-VdfChildCI $entry.Node 'apps'
            if ($null -ne $appsNode -and $appsNode.IsSection) {
                foreach ($ae in $appsNode.Children) {
                    if ($ae.Key -match '^\d+$') { $apps[$ae.Key] = $true }
                }
            }
        }
        if ($path.Length -gt 0) {
            $result.Add(@{ Path = $path; Apps = $apps })
        }
    }
    return [object[]]$result.ToArray()
}

function Parse-AppWorkshopAcf {
    param([string]$Text)
    $out = @{ Valid = $false; AppId = 0; Installed = @{}; Details = @{} }
    $root = Parse-Vdf $Text
    if ($null -eq $root) { return $out }
    $appWs = Get-VdfChildCI $root 'AppWorkshop'
    if ($null -eq $appWs -or -not $appWs.IsSection) { return $out }
    $out.Valid = $true
    $out.AppId = Get-VdfIntCI $appWs 'appid' 0
    $inst = Get-VdfChildCI $appWs 'WorkshopItemsInstalled'
    if ($null -ne $inst -and $inst.IsSection) {
        foreach ($entry in $inst.Children) {
            if ($entry.Key -notmatch '^\d+$' -or -not $entry.Node.IsSection) { continue }
            $out.Installed[$entry.Key] = @{
                Size        = Get-VdfIntCI $entry.Node 'size' 0
                TimeUpdated = Get-VdfIntCI $entry.Node 'timeupdated' 0
                Manifest    = Get-VdfStringCI $entry.Node 'manifest' ''
            }
        }
    }
    $det = Get-VdfChildCI $appWs 'WorkshopItemDetails'
    if ($null -ne $det -and $det.IsSection) {
        foreach ($entry in $det.Children) {
            if ($entry.Key -notmatch '^\d+$' -or -not $entry.Node.IsSection) { continue }
            $out.Details[$entry.Key] = @{
                Manifest          = Get-VdfStringCI $entry.Node 'manifest' ''
                TimeUpdated       = Get-VdfIntCI $entry.Node 'timeupdated' 0
                TimeTouched       = Get-VdfIntCI $entry.Node 'timetouched' 0
                LatestTimeUpdated = Get-VdfIntCI $entry.Node 'latest_timeupdated' 0
                LatestManifest    = Get-VdfStringCI $entry.Node 'latest_manifest' ''
                SubscribedBy      = Get-VdfStringCI $entry.Node 'subscribedby' ''
            }
        }
    }
    return $out
}

function Parse-AppManifestAcf {
    param([string]$Text)
    $out = @{
        Found           = $false
        AppId           = 0
        BuildId         = ''
        StateFlags      = ''
        UserBetaKey     = ''
        MountedBetaKey  = ''
        HasMountedCfg   = $false
        EffectiveBranch = 'unknown'
        IsStaging5      = $false
        PendingSwitch   = $false
    }
    $root = Parse-Vdf $Text
    if ($null -eq $root) { return $out }
    $appState = Get-VdfChildCI $root 'AppState'
    if ($null -eq $appState -or -not $appState.IsSection) { return $out }
    $out.Found      = $true
    $out.AppId      = Get-VdfIntCI $appState 'appid' 0
    $out.BuildId    = Get-VdfStringCI $appState 'buildid' ''
    $out.StateFlags = Get-VdfStringCI $appState 'StateFlags' ''

    $userCfg = Get-VdfChildCI $appState 'UserConfig'
    if ($null -ne $userCfg -and $userCfg.IsSection) {
        $out.UserBetaKey = (Get-VdfStringCI $userCfg 'BetaKey' '').Trim()
    }
    $mountedCfg = Get-VdfChildCI $appState 'MountedConfig'
    if ($null -ne $mountedCfg -and $mountedCfg.IsSection) {
        $out.HasMountedCfg = $true
        $out.MountedBetaKey = (Get-VdfStringCI $mountedCfg 'BetaKey' '').Trim()
    }

    if ($out.HasMountedCfg) {
        if ($out.MountedBetaKey -ne '') {
            $out.EffectiveBranch = $out.MountedBetaKey
            if ($out.UserBetaKey -ne '' -and -not $out.UserBetaKey.Equals($out.MountedBetaKey, [System.StringComparison]::OrdinalIgnoreCase)) {
                $out.PendingSwitch = $true
            }
        } else {
            # MountedConfig exists without BetaKey -> Steam has not finished downloading/mounting the beta branch yet
            $out.EffectiveBranch = 'public'
            if ($out.UserBetaKey -ne '') {
                $out.PendingSwitch = $true
            }
        }
    } elseif ($out.UserBetaKey -ne '') {
        # Fallback only when MountedConfig section is absent
        $out.EffectiveBranch = $out.UserBetaKey
    } else {
        $out.EffectiveBranch = 'public'
    }

    $out.IsStaging5 = $out.EffectiveBranch.Equals('staging5', [System.StringComparison]::OrdinalIgnoreCase)
    return $out
}

function Parse-LoginUsersVdf {
    param([string]$Text)
    $list = New-Object System.Collections.Generic.List[object]
    $root = Parse-Vdf $Text
    if ($null -eq $root) { return @() }
    $usersNode = Get-VdfChildCI $root 'users'
    if ($null -eq $usersNode -or -not $usersNode.IsSection) { return @() }
    [uint64]$base64 = 76561197960265728
    foreach ($entry in $usersNode.Children) {
        if ($entry.Key -notmatch '^\d+$' -or -not $entry.Node.IsSection) { continue }
        [uint64]$id64 = 0
        if (-not [uint64]::TryParse($entry.Key, [ref]$id64) -or $id64 -lt $base64) { continue }
        $acc32 = [uint64]($id64 - $base64)
        $list.Add([PSCustomObject]@{
            SteamId64   = $entry.Key
            AccountId32 = [string]$acc32
            MostRecent  = ((Get-VdfIntCI $entry.Node 'MostRecent' 0) -ne 0)
            AutoLogin   = ((Get-VdfIntCI $entry.Node 'AutoLogin' 0) -ne 0)
            Timestamp   = Get-VdfIntCI $entry.Node 'timestamp' 0
        })
    }
    $sorted = @($list | Sort-Object -Property @{ Expression = 'MostRecent'; Descending = $true }, @{ Expression = 'AutoLogin'; Descending = $true }, @{ Expression = 'Timestamp'; Descending = $true })
    return [object[]]$sorted
}

# ==============================================================================
# 4. Safe ZIP Extraction (Zip-Slip Guard + Size/Entry Limits)
# ==============================================================================

function Expand-SafeZipArchive {
    param(
        [string]$ZipPath,
        [string]$ExtractDir,
        [int]$MaxEntries = 5000,
        [int64]$MaxTotalBytes = 1073741824
    )
    if (-not [System.IO.File]::Exists($ZipPath)) {
        throw "ZIP archive not found: $ZipPath"
    }
    if (-not [System.IO.Directory]::Exists($ExtractDir)) {
        [void][System.IO.Directory]::CreateDirectory($ExtractDir)
    }
    $absRoot = [System.IO.Path]::GetFullPath($ExtractDir)
    $zip = [System.IO.Compression.ZipFile]::OpenRead($ZipPath)
    $extractedCount = 0
    [int64]$totalBytes = 0
    try {
        if ($zip.Entries.Count -gt $MaxEntries) {
            throw "ZIP archive exceeds maximum allowed entries ($MaxEntries)."
        }
        $buf = New-Object byte[] (64 * 1024)
        foreach ($entry in $zip.Entries) {
            $rawName = $entry.FullName
            if ([string]::IsNullOrEmpty($rawName)) { continue }

            $isDirEntry = $rawName.EndsWith('/') -or $rawName.EndsWith('\')
            $trimmed = $rawName.TrimEnd('/', '\')
            if ($trimmed.Length -eq 0) { continue }

            $safeRel = ''
            if (-not (Test-SafeRelativePath $trimmed ([ref]$safeRel))) {
                throw "Zip-Slip / unsafe path rejected in archive: '$rawName'"
            }
            $dstPath = Join-RelPath $absRoot $safeRel
            if (-not (Test-PathStartsWithDir $dstPath $absRoot)) {
                throw "Zip-Slip path escape rejected in archive: '$rawName'"
            }

            if ($isDirEntry) {
                [void][System.IO.Directory]::CreateDirectory($dstPath)
                continue
            }

            $parentDir = [System.IO.Path]::GetDirectoryName($dstPath)
            if (-not [string]::IsNullOrEmpty($parentDir) -and -not [System.IO.Directory]::Exists($parentDir)) {
                [void][System.IO.Directory]::CreateDirectory($parentDir)
            }

            $inStream = $entry.Open()
            $outStream = [System.IO.File]::Open($dstPath, [System.IO.FileMode]::Create, [System.IO.FileAccess]::Write, [System.IO.FileShare]::None)
            try {
                while ($true) {
                    $read = $inStream.Read($buf, 0, $buf.Length)
                    if ($read -le 0) { break }
                    $totalBytes += $read
                    if ($totalBytes -gt $MaxTotalBytes) {
                        throw "ZIP archive exceeds maximum allowed uncompressed size ($MaxTotalBytes bytes)."
                    }
                    $outStream.Write($buf, 0, $read)
                }
            } finally {
                $outStream.Dispose()
                $inStream.Dispose()
            }
            $extractedCount++
        }
    } finally {
        $zip.Dispose()
    }
    return @{ ExtractedFiles = $extractedCount; TotalBytes = $totalBytes }
}

function Locate-ExtractedSourceRoot {
    param([string]$ExtractDir, $Spec)
    $hasExpected = {
        param([string]$Cand)
        if ($Spec.install_type -eq 'native_workshop_mod') {
            if ([System.IO.File]::Exists([System.IO.Path]::Combine($Cand, 'mod.toml'))) { return $true }
            if (-not [string]::IsNullOrEmpty($Spec.native_mod_folder)) {
                if ([System.IO.File]::Exists([System.IO.Path]::Combine($Cand, $Spec.native_mod_folder, 'mod.toml'))) { return $true }
            }
            return $false
        }
        foreach ($f in $Spec.files) {
            if ([System.IO.File]::Exists((Join-RelPath $Cand $f))) { return $true }
        }
        foreach ($d in $Spec.directories) {
            if ([System.IO.Directory]::Exists((Join-RelPath $Cand $d))) { return $true }
        }
        return $false
    }

    if (& $hasExpected $ExtractDir) {
        if ($Spec.install_type -eq 'native_workshop_mod' -and -not [string]::IsNullOrEmpty($Spec.native_mod_folder)) {
            $subNative = [System.IO.Path]::Combine($ExtractDir, $Spec.native_mod_folder)
            if ([System.IO.File]::Exists([System.IO.Path]::Combine($subNative, 'mod.toml'))) { return $subNative }
        }
        return $ExtractDir
    }

    foreach ($childDir in [System.IO.Directory]::GetDirectories($ExtractDir)) {
        if (& $hasExpected $childDir) {
            if ($Spec.install_type -eq 'native_workshop_mod' -and -not [string]::IsNullOrEmpty($Spec.native_mod_folder)) {
                $subNative = [System.IO.Path]::Combine($childDir, $Spec.native_mod_folder)
                if ([System.IO.File]::Exists([System.IO.Path]::Combine($subNative, 'mod.toml'))) { return $subNative }
            }
            return $childDir
        }
    }
    return $ExtractDir
}

# ==============================================================================
# 5. Network, Steam Strictly-Author-Only Filter & GitHub Releases Client
# ==============================================================================

function Invoke-HttpTextRequest {
    param(
        [string]$Method,
        [string]$Url,
        [string]$Body = '',
        [string]$ContentType = '',
        [int]$TimeoutMs = 8000
    )
    $res = @{ StatusCode = 0; Body = ''; Error = '' }
    try {
        $req = [System.Net.HttpWebRequest]::Create($Url)
        $req.Method = $Method
        $req.Timeout = $TimeoutMs
        $req.ReadWriteTimeout = $TimeoutMs
        $req.AllowAutoRedirect = $true
        $req.MaximumAutomaticRedirections = 10
        $req.UserAgent = "DirtTownModInstaller/$($script:AppVersion) ($($script:AuthorName))"
        $req.Accept = 'application/json, text/plain, text/html, */*'
        if (-not [string]::IsNullOrEmpty($ContentType)) {
            $req.ContentType = $ContentType
        }
        if ($Method -eq 'POST' -and $Body.Length -gt 0) {
            $bytes = $script:Utf8NoBom.GetBytes($Body)
            $req.ContentLength = $bytes.Length
            $rs = $req.GetRequestStream()
            try { $rs.Write($bytes, 0, $bytes.Length) } finally { $rs.Dispose() }
        }
        $resp = $req.GetResponse()
        try {
            $res.StatusCode = [int]$resp.StatusCode
            $stream = $resp.GetResponseStream()
            $ms = New-Object System.IO.MemoryStream
            $buf = New-Object byte[] (32 * 1024)
            $maxBytes = 16 * 1024 * 1024
            try {
                while ($true) {
                    $got = $stream.Read($buf, 0, $buf.Length)
                    if ($got -le 0) { break }
                    if (($ms.Length + $got) -gt $maxBytes) { throw 'HTTP response exceeded 16 MiB limit' }
                    $ms.Write($buf, 0, $got)
                }
                $res.Body = $script:Utf8NoBom.GetString($ms.ToArray())
            } finally {
                $ms.Dispose()
                $stream.Dispose()
            }
        } finally {
            $resp.Dispose()
        }
    } catch [System.Net.WebException] {
        $we = $_.Exception
        if ($null -ne $we.Response) {
            try { $res.StatusCode = [int]$we.Response.StatusCode } catch {}
            try { $we.Response.Dispose() } catch {}
        }
        $res.Error = $we.Message
    } catch {
        $res.Error = $_.Exception.Message
    }
    return $res
}

function Invoke-HttpDownloadFile {
    param([string]$Url, [string]$DestPath, [int]$TimeoutMs = 20000, [string]$DisplayName = '')
    $parent = [System.IO.Path]::GetDirectoryName($DestPath)
    if (-not [string]::IsNullOrEmpty($parent) -and -not [System.IO.Directory]::Exists($parent)) {
        [void][System.IO.Directory]::CreateDirectory($parent)
    }
    $tmpPath = "$DestPath.dtinst.dl.tmp"
    $resp = $null
    $inStream = $null
    $outStream = $null
    try {
        $req = [System.Net.HttpWebRequest]::Create($Url)
        $req.Method = 'GET'
        $req.Timeout = $TimeoutMs
        $req.ReadWriteTimeout = [Math]::Max($TimeoutMs, 60000)
        $req.AllowAutoRedirect = $true
        $req.MaximumAutomaticRedirections = 10
        $req.UserAgent = "DirtTownModInstaller/$($script:AppVersion) ($($script:AuthorName))"

        $resp = $req.GetResponse()
        $status = [int]$resp.StatusCode
        if ($status -lt 200 -or $status -ge 300) {
            throw "HTTP $status while downloading $Url"
        }
        [int64]$totalLen = $resp.ContentLength
        $inStream = $resp.GetResponseStream()
        $outStream = [System.IO.File]::Open($tmpPath, [System.IO.FileMode]::Create, [System.IO.FileAccess]::Write, [System.IO.FileShare]::None)

        [int64]$maxBytes = 512 * 1024 * 1024
        [int64]$gotTotal = 0
        $buf = New-Object byte[] (64 * 1024)
        $lastPct = -1

        while ($true) {
            $got = $inStream.Read($buf, 0, $buf.Length)
            if ($got -le 0) { break }
            $gotTotal += $got
            if ($gotTotal -gt $maxBytes) { throw 'Download exceeds 512 MiB safety limit.' }
            $outStream.Write($buf, 0, $got)
            if ($totalLen -gt 0 -and -not [string]::IsNullOrEmpty($DisplayName)) {
                $pct = [int][Math]::Floor(($gotTotal * 100.0) / $totalLen)
                if ($pct -ge ($lastPct + 10) -or $pct -eq 100) {
                    $lastPct = $pct
                    Write-Host ("`r    $DisplayName : $pct% ($(Format-ByteSize $gotTotal) / $(Format-ByteSize $totalLen))   ") -NoNewline -ForegroundColor DarkGray
                }
            }
        }
        if ($lastPct -ge 0) { Write-Host '' }
        $outStream.Flush($true)
        $outStream.Dispose(); $outStream = $null
        $inStream.Dispose(); $inStream = $null
        $resp.Dispose(); $resp = $null

        $ok = [DTInstNative]::MoveFileExW($tmpPath, $DestPath, [uint32]9)
        if (-not $ok) {
            $winErr = [System.Runtime.InteropServices.Marshal]::GetLastWin32Error()
            throw "Cannot finalize downloaded file '$DestPath' (Win32 error $winErr)."
        }
    } catch {
        if ($null -ne $outStream) { try { $outStream.Dispose() } catch {} }
        if ($null -ne $inStream)  { try { $inStream.Dispose() } catch {} }
        if ($null -ne $resp)      { try { $resp.Dispose() } catch {} }
        if ([System.IO.File]::Exists($tmpPath)) { try { [System.IO.File]::Delete($tmpPath) } catch {} }
        throw
    }
}

function Extract-WorkshopIdsFromHtml {
    param([string]$Html)
    $seen = @{}
    $out = New-Object System.Collections.Generic.List[string]
    if ([string]::IsNullOrEmpty($Html)) { return @() }
    $matchesCol = [regex]::Matches($Html, 'data-publishedfileid="(\d+)"')
    foreach ($m in $matchesCol) {
        $id = $m.Groups[1].Value
        if (-not $seen.ContainsKey($id)) {
            $seen[$id] = $true
            $out.Add($id)
        }
    }
    return [string[]]$out.ToArray()
}

function Parse-AndFilterSteamDetailsJson {
    param(
        [string]$JsonText,
        [string]$RequiredCreatorSteamId64 = $script:AuthorSteamId64,
        [int64]$RequiredAppId = $script:DirtTownAppId
    )
    $result = New-Object System.Collections.Generic.List[object]
    if ([string]::IsNullOrWhiteSpace($JsonText)) { return @() }
    $root = ConvertFrom-Json -InputObject $JsonText
    $resp = Get-Prop $root 'response' $null
    if ($null -eq $resp) { throw "Missing 'response' object in Steam API payload" }
    $details = Get-Prop $resp 'publishedfiledetails' $null
    if ($null -eq $details) { throw "Missing 'publishedfiledetails' array in Steam API payload" }

    foreach ($item in @($details)) {
        if ($null -eq $item) { continue }
        $itemRes = Get-PropInt64 $item 'result' 0
        if ($itemRes -ne 1) { continue }

        $creator = (Get-PropString $item 'creator' '').Trim()
        $appId = Get-PropInt64 $item 'consumer_app_id' 0

        # STRICT AUTHOR & APP FILTER: never list or touch foreign mods or other games!
        if ($creator -ne $RequiredCreatorSteamId64) { continue }
        if ($appId -ne $RequiredAppId) { continue }

        $pfId = (Get-PropString $item 'publishedfileid' '').Trim()
        if ($pfId -eq '') { continue }

        $result.Add(@{
            PublishedFileId = $pfId
            Creator         = $creator
            ConsumerAppId   = $appId
            Title           = Get-PropString $item 'title' ''
            TimeUpdated     = Get-PropInt64 $item 'time_updated' 0
            FileSize        = Get-PropInt64 $item 'file_size' 0
        })
    }
    return [object[]]$result.ToArray()
}

function Parse-GitHubReleasesJson {
    param([string]$JsonText, [bool]$AllowPrerelease = $false)
    $out = @{
        Found          = $false
        Prerelease     = $false
        TagName        = ''
        HtmlUrl        = ''
        ZipAssetName   = ''
        ZipDownloadUrl = ''
        BatDownloadUrl = ''
        Sha256SumsUrl  = ''
        Sha256Sums     = @{}
    }
    if ([string]::IsNullOrWhiteSpace($JsonText)) { return $out }
    $root = ConvertFrom-Json -InputObject $JsonText
    $releases = @($root)
    foreach ($rel in $releases) {
        if ($null -eq $rel) { continue }
        if (Get-PropBool $rel 'draft' $false) { continue }
        $isPre = Get-PropBool $rel 'prerelease' $false
        if ($isPre -and -not $AllowPrerelease) { continue }

        $out.Found      = $true
        $out.Prerelease = $isPre
        $out.TagName    = Get-PropString $rel 'tag_name' ''
        $out.HtmlUrl    = Get-PropString $rel 'html_url' ''

        $assets = Get-Prop $rel 'assets' $null
        $exactSums = $false
        if ($null -ne $assets) {
            foreach ($a in @($assets)) {
                if ($null -eq $a) { continue }
                $name = Get-PropString $a 'name' ''
                $dl   = Get-PropString $a 'browser_download_url' ''
                $ln   = $name.ToLowerInvariant()
                if ($ln -eq 'sha256sums.txt') {
                    $out.Sha256SumsUrl = $dl
                    $exactSums = $true
                } elseif ($ln.Contains('sha256') -and -not $exactSums -and $out.Sha256SumsUrl -eq '') {
                    $out.Sha256SumsUrl = $dl
                } elseif ($ln.EndsWith('.zip') -and $out.ZipDownloadUrl -eq '') {
                    $out.ZipAssetName   = $name
                    $out.ZipDownloadUrl = $dl
                } elseif ($ln.EndsWith('.bat') -and $out.BatDownloadUrl -eq '') {
                    $out.BatDownloadUrl = $dl
                }
            }
        }
        break
    }
    return $out
}

function Fetch-AuthorWorkshopIds {
    param([string]$AuthorSteamId64, [int64]$AppId)
    $url = "https://steamcommunity.com/profiles/$AuthorSteamId64/myworkshopfiles/?appid=$AppId&p=1&numperpage=30"
    $resp = Invoke-HttpTextRequest -Method 'GET' -Url $url -TimeoutMs 7000
    if ($resp.Error -ne '' -or $resp.StatusCode -ne 200) {
        $errMsg = if ($resp.Error -ne '') { $resp.Error } else { "HTTP $($resp.StatusCode)" }
        return @{ Ok = $false; Ids = @(); Error = $errMsg }
    }
    $ids = Extract-WorkshopIdsFromHtml $resp.Body
    return @{ Ok = $true; Ids = $ids; Error = '' }
}

function Fetch-VerifiedSteamDetails {
    param([string[]]$WorkshopIds, [string]$RequiredCreator, [int64]$RequiredAppId)
    $clean = New-Object System.Collections.Generic.List[string]
    $seen = @{}
    foreach ($rawId in @($WorkshopIds)) {
        if ([string]::IsNullOrWhiteSpace($rawId)) { continue }
        $t = $rawId.Trim()
        if ($t -eq '0' -or $t -notmatch '^\d+$') { continue }
        if (-not $seen.ContainsKey($t)) {
            $seen[$t] = $true
            $clean.Add($t)
        }
    }
    $map = @{}
    if ($clean.Count -eq 0) { return @{ Ok = $true; Map = $map; Error = '' } }

    $sb = New-Object System.Text.StringBuilder
    [void]$sb.Append("itemcount=$($clean.Count)")
    for ($i = 0; $i -lt $clean.Count; $i++) {
        [void]$sb.Append("&publishedfileids[$i]=$($clean[$i])")
    }
    $resp = Invoke-HttpTextRequest -Method 'POST' `
        -Url 'https://api.steampowered.com/ISteamRemoteStorage/GetPublishedFileDetails/v1/' `
        -Body $sb.ToString() `
        -ContentType 'application/x-www-form-urlencoded' `
        -TimeoutMs 7000
    if ($resp.Error -ne '' -or $resp.StatusCode -ne 200) {
        $errMsg = if ($resp.Error -ne '') { $resp.Error } else { "HTTP $($resp.StatusCode)" }
        return @{ Ok = $false; Map = $map; Error = $errMsg }
    }
    try {
        $verified = Parse-AndFilterSteamDetailsJson -JsonText $resp.Body -RequiredCreatorSteamId64 $RequiredCreator -RequiredAppId $RequiredAppId
        foreach ($pf in $verified) {
            $map[$pf.PublishedFileId] = $pf
        }
        return @{ Ok = $true; Map = $map; Error = '' }
    } catch {
        return @{ Ok = $false; Map = $map; Error = $_.Exception.Message }
    }
}

function Fetch-GitHubLatestRelease {
    param([string]$RepoSlug, [bool]$AllowPrerelease = $false, [bool]$FetchSums = $true)
    $empty = @{ Found = $false; Prerelease = $false; TagName = ''; HtmlUrl = ''; ZipAssetName = ''; ZipDownloadUrl = ''; BatDownloadUrl = ''; Sha256SumsUrl = ''; Sha256Sums = @{} }
    if ([string]::IsNullOrWhiteSpace($RepoSlug)) { return @{ Ok = $false; Info = $empty; Error = 'Empty repo slug' } }
    $url = "https://api.github.com/repos/$RepoSlug/releases?per_page=10"
    $resp = Invoke-HttpTextRequest -Method 'GET' -Url $url -TimeoutMs 8000
    if ($resp.StatusCode -eq 404) {
        return @{ Ok = $true; Info = $empty; Error = '' }
    }
    if ($resp.Error -ne '' -or $resp.StatusCode -ne 200) {
        $errMsg = if ($resp.Error -ne '') { $resp.Error } else { "HTTP $($resp.StatusCode)" }
        return @{ Ok = $false; Info = $empty; Error = $errMsg }
    }
    try {
        $info = Parse-GitHubReleasesJson -JsonText $resp.Body -AllowPrerelease $AllowPrerelease
        if ($FetchSums -and $info.Found -and $info.Sha256SumsUrl -ne '') {
            $sr = Invoke-HttpTextRequest -Method 'GET' -Url $info.Sha256SumsUrl -TimeoutMs 7000
            if ($sr.Error -eq '' -and $sr.StatusCode -eq 200) {
                $info.Sha256Sums = Parse-Sha256Sums $sr.Body
            } else {
                $info.Sha256Sums = @{}
            }
        }
        return @{ Ok = $true; Info = $info; Error = '' }
    } catch {
        return @{ Ok = $false; Info = $empty; Error = $_.Exception.Message }
    }
}

# ==============================================================================
# 6. Catalog Loading & Remote Merge
# ==============================================================================

function Convert-RawModSpec {
    param($Raw)
    $markers = @{}
    $rawMarkers = Get-Prop $Raw 'binary_markers' $null
    if ($null -ne $rawMarkers) {
        if ($rawMarkers -is [System.Collections.IDictionary]) {
            foreach ($k in $rawMarkers.Keys) {
                $markers[(Normalize-RelKey ([string]$k))] = @(Get-PropStringArray $rawMarkers $k)
            }
        } else {
            foreach ($p in $rawMarkers.PSObject.Properties) {
                $arr = New-Object System.Collections.Generic.List[string]
                foreach ($v in @($p.Value)) {
                    if ($null -ne $v -and ([string]$v).Length -gt 0) { $arr.Add([string]$v) }
                }
                $markers[(Normalize-RelKey $p.Name)] = [string[]]$arr.ToArray()
            }
        }
    }
    return @{
        id                    = Get-PropString $Raw 'id' ''
        name_en               = Get-PropString $Raw 'name_en' ''
        name_ru               = Get-PropString $Raw 'name_ru' ''
        description_en        = Get-PropString $Raw 'description_en' ''
        description_ru        = Get-PropString $Raw 'description_ru' ''
        workshop_id           = Get-PropString $Raw 'workshop_id' ''
        workshop_guide_only   = Get-PropBool $Raw 'workshop_guide_only' $false
        github_repo           = Get-PropString $Raw 'github_repo' ''
        install_type          = Get-PropString $Raw 'install_type' 'game_root_files'
        files                 = @(Get-PropStringArray $Raw 'files')
        directories           = @(Get-PropStringArray $Raw 'directories')
        text_config_files     = @(Get-PropStringArray $Raw 'text_config_files')
        protected_files       = @(Get-PropStringArray $Raw 'protected_files')
        requires_branch       = Get-PropString $Raw 'requires_branch' ''
        requires_pair_update  = Get-PropBool $Raw 'requires_pair_update' $false
        allow_prerelease      = Get-PropBool $Raw 'allow_prerelease' $false
        check_dotnet8_desktop = Get-PropBool $Raw 'check_dotnet8_desktop' $false
        check_webview2        = Get-PropBool $Raw 'check_webview2' $false
        native_mod_folder     = Get-PropString $Raw 'native_mod_folder' ''
        binary_markers        = $markers
        notes_en              = Get-PropString $Raw 'notes_en' ''
        notes_ru              = Get-PropString $Raw 'notes_ru' ''
    }
}

function Load-EmbeddedCatalog {
    $raw = ConvertFrom-Json -InputObject $script:EmbeddedCatalogJson
    $mods = New-Object System.Collections.Generic.List[object]
    foreach ($m in @(Get-Prop $raw 'mods' @())) {
        $mods.Add((Convert-RawModSpec $m))
    }
    return @{
        AuthorName       = Get-PropString $raw 'author_name' $script:AuthorName
        AuthorSteamId64  = Get-PropString $raw 'author_steam_id64' $script:AuthorSteamId64
        AppId            = Get-PropInt64 $raw 'app_id' $script:DirtTownAppId
        CatalogUrl       = Get-PropString $raw 'catalog_url' ''
        Mods             = $mods
    }
}

function Merge-RemoteCatalog {
    param($Catalog, [string]$RemoteJsonText)
    try {
        $raw = ConvertFrom-Json -InputObject $RemoteJsonText
        $remoteAuthor = Get-PropString $raw 'author_steam_id64' ''
        $remoteApp    = Get-PropInt64 $raw 'app_id' 0
        if ($remoteAuthor -ne $script:AuthorSteamId64 -or $remoteApp -ne $script:DirtTownAppId) {
            return $false
        }
        $remoteMods = @(Get-Prop $raw 'mods' @())
        if ($remoteMods.Count -eq 0) { return $false }
        foreach ($rm in $remoteMods) {
            $spec = Convert-RawModSpec $rm
            if ($spec.id -eq '') { continue }
            $replaced = $false
            for ($i = 0; $i -lt $Catalog.Mods.Count; $i++) {
                if ($Catalog.Mods[$i].id -eq $spec.id) {
                    # Remote descriptions may change; install targets and guards ship with the BAT.
                    foreach ($field in @('name_en','name_ru','description_en','description_ru')) {
                        if ($spec[$field] -ne '') { $Catalog.Mods[$i][$field] = $spec[$field] }
                    }
                    $replaced = $true
                    break
                }
            }
            if (-not $replaced -and $spec.id -match '^[a-z0-9_-]+$' -and $spec.workshop_id -match '^[0-9]+$') {
                $spec.install_type = 'discovered_remote'
                $spec.github_repo = ''
                $Catalog.Mods.Add($spec)
            }
        }
        return $true
    } catch {
        return $false
    }
}

function Find-CatalogModById {
    param($Catalog, [string]$ModId)
    foreach ($m in $Catalog.Mods) {
        if ($m.id.Equals($ModId, [System.StringComparison]::OrdinalIgnoreCase)) { return $m }
    }
    return $null
}

function Find-CatalogModByWorkshopId {
    param($Catalog, [string]$WorkshopId)
    if ([string]::IsNullOrEmpty($WorkshopId)) { return $null }
    foreach ($m in $Catalog.Mods) {
        if ($m.workshop_id -eq $WorkshopId) { return $m }
    }
    return $null
}

function Test-SpecHasWorkshopId {
    param($Spec)
    return (-not [string]::IsNullOrEmpty($Spec.workshop_id) -and $Spec.workshop_id -ne '0')
}

function Test-SpecIsTextConfig {
    param($Spec, [string]$RelPath)
    $key = (Normalize-RelKey $RelPath).ToLowerInvariant()
    foreach ($tc in $Spec.text_config_files) {
        if ((Normalize-RelKey $tc).ToLowerInvariant() -eq $key) { return $true }
    }
    return $false
}

function Test-SpecIsProtectedFile {
    param($Spec, [string]$RelPath)
    $key = (Normalize-RelKey $RelPath).ToLowerInvariant()
    foreach ($pf in $Spec.protected_files) {
        if ($pf.Contains('%')) { continue }
        if ((Normalize-RelKey $pf).ToLowerInvariant() -eq $key) { return $true }
    }
    return $false
}

# ==============================================================================
# 7. Auto-Detection (Steam, Dirt Town, Branch staging5, Workshop, Profile) & Config
# ==============================================================================

function Get-CandidateSteamRoots {
    $roots = New-Object System.Collections.Generic.List[string]
    $seen = @{}
    $addRoot = {
        param([string]$PathStr)
        if ([string]::IsNullOrWhiteSpace($PathStr)) { return }
        $t = $PathStr.Trim()
        if (-not [System.IO.Directory]::Exists($t)) { return }
        $norm = [System.IO.Path]::GetFullPath($t).TrimEnd('\').ToLowerInvariant()
        if (-not $seen.ContainsKey($norm)) {
            $seen[$norm] = $true
            $roots.Add([System.IO.Path]::GetFullPath($t).TrimEnd('\'))
        }
    }

    & $addRoot (Read-RegistryStringValue -Hive ([Microsoft.Win32.RegistryHive]::CurrentUser)  -View ([Microsoft.Win32.RegistryView]::Default)    -SubKey 'Software\Valve\Steam' -ValueName 'SteamPath')
    & $addRoot (Read-RegistryStringValue -Hive ([Microsoft.Win32.RegistryHive]::LocalMachine) -View ([Microsoft.Win32.RegistryView]::Registry64) -SubKey 'SOFTWARE\WOW6432Node\Valve\Steam' -ValueName 'InstallPath')
    & $addRoot (Read-RegistryStringValue -Hive ([Microsoft.Win32.RegistryHive]::LocalMachine) -View ([Microsoft.Win32.RegistryView]::Registry64) -SubKey 'SOFTWARE\Valve\Steam' -ValueName 'InstallPath')
    & $addRoot (Read-RegistryStringValue -Hive ([Microsoft.Win32.RegistryHive]::LocalMachine) -View ([Microsoft.Win32.RegistryView]::Registry32) -SubKey 'SOFTWARE\Valve\Steam' -ValueName 'InstallPath')

    foreach ($sp in @('C:\Program Files (x86)\Steam', 'C:\Steam', 'D:\Steam', 'E:\Steam', 'F:\Steam', 'G:\Steam')) {
        & $addRoot $sp
    }
    return [string[]]$roots.ToArray()
}

function Infer-SteamAppsFromScriptPath {
    param([string]$ScriptPath)
    if ([string]::IsNullOrWhiteSpace($ScriptPath)) { return '' }
    $cur = [System.IO.Path]::GetDirectoryName($ScriptPath)
    $chain = New-Object System.Collections.Generic.List[string]
    for ($i = 0; $i -lt 8 -and -not [string]::IsNullOrEmpty($cur); $i++) {
        $chain.Add($cur)
        $parent = [System.IO.Path]::GetDirectoryName($cur)
        if ([string]::IsNullOrEmpty($parent) -or $parent -eq $cur) { break }
        $cur = $parent
    }
    for ($i = 0; ($i + 3) -lt $chain.Count; $i++) {
        $p0 = [System.IO.Path]::GetFileName($chain[$i]).ToLowerInvariant()
        $p1 = [System.IO.Path]::GetFileName($chain[$i + 1]).ToLowerInvariant()
        $p2 = [System.IO.Path]::GetFileName($chain[$i + 2]).ToLowerInvariant()
        $p3 = [System.IO.Path]::GetFileName($chain[$i + 3]).ToLowerInvariant()
        if ($p0 -eq $script:DirtTownAppIdStr -and $p1 -eq 'content' -and $p2 -eq 'workshop' -and $p3 -eq 'steamapps') {
            return $chain[$i + 3]
        }
    }
    return ''
}

function Find-BestProfileDir {
    param([string]$SteamRoot)
    $roamingRoots = New-Object System.Collections.Generic.List[string]
    $seen = @{}
    $addR = {
        param([string]$p)
        if ([string]::IsNullOrWhiteSpace($p)) { return }
        $n = [System.IO.Path]::GetFullPath($p).TrimEnd('\')
        $k = $n.ToLowerInvariant()
        if (-not $seen.ContainsKey($k)) { $seen[$k] = $true; $roamingRoots.Add($n) }
    }
    if (-not [string]::IsNullOrEmpty($env:APPDATA)) { & $addR $env:APPDATA }
    try { & $addR ([Environment]::GetFolderPath([Environment+SpecialFolder]::ApplicationData)) } catch {}
    if (-not [string]::IsNullOrEmpty($env:USERPROFILE)) { & $addR ([System.IO.Path]::Combine($env:USERPROFILE, 'AppData\Roaming')) }

    $dtBase = ''
    foreach ($r in $roamingRoots) {
        $cand = [System.IO.Path]::Combine($r, 'Dirt Town')
        if ([System.IO.Directory]::Exists($cand)) { $dtBase = $cand; break }
    }
    if ($dtBase -eq '') { return '' }

    $preferredIds = New-Object System.Collections.Generic.List[string]
    if (-not [string]::IsNullOrEmpty($SteamRoot)) {
        $loginVdf = [System.IO.Path]::Combine($SteamRoot, 'config\loginusers.vdf')
        if ([System.IO.File]::Exists($loginVdf)) {
            try {
                $users = Parse-LoginUsersVdf ([System.IO.File]::ReadAllText($loginVdf, $script:Utf8NoBom))
                foreach ($u in $users) { $preferredIds.Add($u.AccountId32) }
            } catch {}
        }
    }

    $cands = New-Object System.Collections.Generic.List[object]
    foreach ($sub in [System.IO.Directory]::GetDirectories($dtBase)) {
        $fname = [System.IO.Path]::GetFileName($sub)
        if ($fname -notmatch '^\d+$') { continue }
        $score = 0
        [int64]$latestMtime = 0
        if ([System.IO.Directory]::Exists([System.IO.Path]::Combine($sub, 'saves'))) {
            $score += 40
            try {
                foreach ($sf in [System.IO.Directory]::GetFiles([System.IO.Path]::Combine($sub, 'saves'), '*', [System.IO.SearchOption]::AllDirectories)) {
                    $mt = Get-FileMtimeUnix $sf
                    if ($mt -gt $latestMtime) { $latestMtime = $mt }
                }
            } catch {}
        }
        if ([System.IO.Directory]::Exists([System.IO.Path]::Combine($sub, 'player'))) { $score += 30 }
        $sm = [System.IO.Path]::Combine($sub, 'settings.machine.toml')
        if ([System.IO.File]::Exists($sm)) {
            $score += 20
            $mt = Get-FileMtimeUnix $sm
            if ($mt -gt $latestMtime) { $latestMtime = $mt }
        }
        $logDir = [System.IO.Path]::Combine($sub, 'log')
        if ([System.IO.Directory]::Exists($logDir)) {
            try {
                foreach ($lf in [System.IO.Directory]::GetFiles($logDir)) {
                    $mt = Get-FileMtimeUnix $lf
                    if ($mt -gt $latestMtime) { $latestMtime = $mt }
                }
            } catch {}
        }
        for ($idx = 0; $idx -lt $preferredIds.Count; $idx++) {
            if ($preferredIds[$idx] -eq $fname) {
                if ($idx -eq 0) { $score += 50 } else { $score += 10 }
                break
            }
        }
        $cands.Add([PSCustomObject]@{ Dir = $sub; Score = $score; LatestMtime = $latestMtime })
    }
    if ($cands.Count -eq 0) { return '' }
    $best = @($cands | Sort-Object -Property @{ Expression = 'Score'; Descending = $true }, @{ Expression = 'LatestMtime'; Descending = $true })[0]
    return $best.Dir
}

function Detect-GameBranchInfo {
    param([string]$GameDir)
    $empty = @{
        ManifestPath    = ''
        Found           = $false
        AppId           = 0
        BuildId         = ''
        StateFlags      = ''
        UserBetaKey     = ''
        MountedBetaKey  = ''
        HasMountedCfg   = $false
        EffectiveBranch = 'unknown'
        IsStaging5      = $false
        PendingSwitch   = $false
    }
    if ([string]::IsNullOrWhiteSpace($GameDir) -or -not [System.IO.Directory]::Exists($GameDir)) { return $empty }
    $manifestName = "appmanifest_$($script:DirtTownAppIdStr).acf"
    $candidates = New-Object System.Collections.Generic.List[string]
    $parent1 = [System.IO.Path]::GetDirectoryName($GameDir.TrimEnd('\'))
    if (-not [string]::IsNullOrEmpty($parent1)) {
        $parent2 = [System.IO.Path]::GetDirectoryName($parent1.TrimEnd('\'))
        if (-not [string]::IsNullOrEmpty($parent2)) {
            $candidates.Add([System.IO.Path]::Combine($parent2, $manifestName))
        }
        $candidates.Add([System.IO.Path]::Combine($parent1, $manifestName))
    }
    $candidates.Add([System.IO.Path]::Combine($GameDir, $manifestName))

    foreach ($cand in $candidates) {
        if ([System.IO.File]::Exists($cand)) {
            try {
                $parsed = Parse-AppManifestAcf ([System.IO.File]::ReadAllText($cand, $script:Utf8NoBom))
                if ($parsed.Found) {
                    $parsed.ManifestPath = $cand
                    return $parsed
                }
            } catch {}
        }
    }
    return $empty
}

function Update-ValidatedPaths {
    param($Paths)
    $Paths.GameDirValid    = (-not [string]::IsNullOrEmpty($Paths.GameDir)) -and [System.IO.File]::Exists([System.IO.Path]::Combine($Paths.GameDir, 'dirttown.exe'))
    $Paths.HasDataPack     = (-not [string]::IsNullOrEmpty($Paths.GameDir)) -and [System.IO.File]::Exists([System.IO.Path]::Combine($Paths.GameDir, 'data.pack'))
    $Paths.BranchInfo      = Detect-GameBranchInfo $Paths.GameDir

    $Paths.WorkshopAcf = ''
    if (-not [string]::IsNullOrEmpty($Paths.WorkshopDir)) {
        $acfName = "appworkshop_$($script:DirtTownAppIdStr).acf"
        $wsContent = [System.IO.Path]::GetDirectoryName($Paths.WorkshopDir.TrimEnd('\'))
        $wsRoot = if (-not [string]::IsNullOrEmpty($wsContent)) { [System.IO.Path]::GetDirectoryName($wsContent.TrimEnd('\')) } else { '' }
        $tryAcf = @()
        if ($wsRoot -ne '')    { $tryAcf += [System.IO.Path]::Combine($wsRoot, $acfName) }
        $tryAcf += [System.IO.Path]::Combine($Paths.WorkshopDir, $acfName)
        if ($wsContent -ne '') { $tryAcf += [System.IO.Path]::Combine($wsContent, $acfName) }
        foreach ($cand in $tryAcf) {
            if ([System.IO.File]::Exists($cand)) { $Paths.WorkshopAcf = $cand; break }
        }
    }
    $Paths.WorkshopAcfFound = (-not [string]::IsNullOrEmpty($Paths.WorkshopAcf)) -and [System.IO.File]::Exists($Paths.WorkshopAcf)
    $Paths.WorkshopDirValid = ((-not [string]::IsNullOrEmpty($Paths.WorkshopDir)) -and [System.IO.Directory]::Exists($Paths.WorkshopDir)) -or $Paths.WorkshopAcfFound
    $Paths.ProfileDirValid  = (-not [string]::IsNullOrEmpty($Paths.ProfileDir)) -and [System.IO.Directory]::Exists($Paths.ProfileDir)
}

function Find-AutoDetectedPaths {
    param([string]$ScriptPath = '', [switch]$ExplicitPaths)
    $localAppData = $env:LOCALAPPDATA
    if ([string]::IsNullOrEmpty($localAppData)) {
        try { $localAppData = [Environment]::GetFolderPath([Environment+SpecialFolder]::LocalApplicationData) } catch { $localAppData = [System.IO.Path]::GetTempPath() }
    }
    $res = @{
        SteamRoot        = ''
        GameDir          = ''
        WorkshopDir      = ''
        WorkshopAcf      = ''
        ProfileDir       = ''
        StateDir         = [System.IO.Path]::Combine($localAppData, 'DirtTownModInstaller')
        GameDirValid     = $false
        HasDataPack      = $false
        WorkshopDirValid = $false
        WorkshopAcfFound = $false
        ProfileDirValid  = $false
        BranchInfo       = $null
    }

    if ($ExplicitPaths) { return $res }
    $inferredSteamApps = Infer-SteamAppsFromScriptPath $ScriptPath
    if ($inferredSteamApps -ne '') {
        $res.SteamRoot = [System.IO.Path]::GetDirectoryName($inferredSteamApps.TrimEnd('\'))
        $candGame = [System.IO.Path]::Combine($inferredSteamApps, 'common\Dirt Town')
        $candWs   = [System.IO.Path]::Combine($inferredSteamApps, "workshop\content\$($script:DirtTownAppIdStr)")
        $candAcf  = [System.IO.Path]::Combine($inferredSteamApps, "workshop\appworkshop_$($script:DirtTownAppIdStr).acf")
        if ([System.IO.File]::Exists([System.IO.Path]::Combine($candGame, 'dirttown.exe'))) { $res.GameDir = $candGame }
        if ([System.IO.Directory]::Exists($candWs) -or [System.IO.File]::Exists($candAcf)) { $res.WorkshopDir = $candWs }
    }

    $steamRoots = @(Get-CandidateSteamRoots)
    if ($res.SteamRoot -eq '' -and $steamRoots.Count -gt 0) { $res.SteamRoot = $steamRoots[0] }

    $priorityLibs = New-Object System.Collections.Generic.List[string]
    $otherLibs    = New-Object System.Collections.Generic.List[string]
    $seenLib = @{}
    $addLib = {
        param([string]$p, [bool]$IsPriority)
        if ([string]::IsNullOrWhiteSpace($p)) { return }
        if (-not [System.IO.Directory]::Exists($p)) { return }
        $full = [System.IO.Path]::GetFullPath($p).TrimEnd('\')
        $key = $full.ToLowerInvariant()
        if ($seenLib.ContainsKey($key)) { return }
        $seenLib[$key] = $true
        if ($IsPriority) { $priorityLibs.Add($full) } else { $otherLibs.Add($full) }
    }

    foreach ($sr in $steamRoots) {
        $vdfPath = [System.IO.Path]::Combine($sr, 'steamapps\libraryfolders.vdf')
        if ([System.IO.File]::Exists($vdfPath)) {
            try {
                $libs = Parse-LibraryFoldersVdf ([System.IO.File]::ReadAllText($vdfPath, $script:Utf8NoBom))
                foreach ($lib in $libs) {
                    if ($lib.Apps.ContainsKey($script:DirtTownAppIdStr)) { & $addLib $lib.Path $true }
                }
                foreach ($lib in $libs) { & $addLib $lib.Path $false }
            } catch {}
        }
        & $addLib $sr $false
    }

    $allLibs = New-Object System.Collections.Generic.List[string]
    foreach ($l in $priorityLibs) { $allLibs.Add($l) }
    foreach ($l in $otherLibs)    { $allLibs.Add($l) }

    $fallbackGameDir = ''
    foreach ($lib in $allLibs) {
        $sa = [System.IO.Path]::Combine($lib, 'steamapps')
        if ($res.GameDir -eq '') {
            $cg = [System.IO.Path]::Combine($sa, 'common\Dirt Town')
            if ([System.IO.File]::Exists([System.IO.Path]::Combine($cg, 'dirttown.exe'))) {
                if ([System.IO.File]::Exists([System.IO.Path]::Combine($cg, 'data.pack'))) {
                    $res.GameDir = $cg
                } elseif ($fallbackGameDir -eq '') {
                    $fallbackGameDir = $cg
                }
            }
        }
        if ($res.WorkshopDir -eq '') {
            $cw  = [System.IO.Path]::Combine($sa, "workshop\content\$($script:DirtTownAppIdStr)")
            $ca  = [System.IO.Path]::Combine($sa, "workshop\appworkshop_$($script:DirtTownAppIdStr).acf")
            if ([System.IO.Directory]::Exists($cw) -or [System.IO.File]::Exists($ca)) {
                $res.WorkshopDir = $cw
            }
        }
    }
    if ($res.GameDir -eq '' -and $fallbackGameDir -ne '') { $res.GameDir = $fallbackGameDir }

    if ($res.GameDir -ne '' -and $res.WorkshopDir -eq '') {
        $p1 = [System.IO.Path]::GetDirectoryName($res.GameDir.TrimEnd('\'))
        $sa = if (-not [string]::IsNullOrEmpty($p1)) { [System.IO.Path]::GetDirectoryName($p1.TrimEnd('\')) } else { '' }
        if ($sa -ne '') {
            $cw = [System.IO.Path]::Combine($sa, "workshop\content\$($script:DirtTownAppIdStr)")
            $ca = [System.IO.Path]::Combine($sa, "workshop\appworkshop_$($script:DirtTownAppIdStr).acf")
            if ([System.IO.Directory]::Exists($cw) -or [System.IO.File]::Exists($ca)) {
                $res.WorkshopDir = $cw
            }
        }
    }

    $res.ProfileDir = Find-BestProfileDir $res.SteamRoot
    Update-ValidatedPaths $res
    return $res
}

function Find-LocalBundleInfo {
    param(
        [string]$ScriptPath = '',
        [string]$BundleDirOverride = ''
    )
    $info = @{
        Found        = $false
        Valid        = $false
        BundleDir    = ''
        ManifestPath = ''
        PackVersion  = ''
        BuiltAtUtc   = ''
        Author       = ''
        AppId        = [int64]0
        HashConflict = $false
        Conflicts    = (New-Object System.Collections.Generic.List[string])
        RootSums     = @{}
        Mods         = @{}
        Error        = ''
    }

    $candDir = ''
    $explicit = (-not [string]::IsNullOrWhiteSpace($BundleDirOverride))
    if ($explicit) {
        $candDir = $BundleDirOverride.Trim().Trim('"')
    } elseif (-not [string]::IsNullOrWhiteSpace($ScriptPath)) {
        try { $candDir = Split-Path -Parent $ScriptPath } catch { $candDir = '' }
    }
    if ([string]::IsNullOrWhiteSpace($candDir)) {
        if ($explicit) { $info.Error = 'Empty bundle directory path.' }
        return $info
    }
    if (-not [System.IO.Directory]::Exists($candDir)) {
        if ($explicit) { $info.Error = "Bundle directory not found: $candDir" }
        return $info
    }

    $bundleDir = [System.IO.Path]::GetFullPath($candDir).TrimEnd('\')
    $manifestPath = [System.IO.Path]::Combine($bundleDir, 'PACK_MANIFEST.json')
    if (-not [System.IO.File]::Exists($manifestPath)) {
        if ($explicit) { $info.Error = "PACK_MANIFEST.json not found in '$bundleDir'." }
        return $info
    }

    $info.Found = $true
    $info.BundleDir = $bundleDir
    $info.ManifestPath = $manifestPath

    $hasGameFolder = [System.IO.Directory]::Exists([System.IO.Path]::Combine($bundleDir, 'GameFolder'))
    $hasUserMods   = [System.IO.Directory]::Exists([System.IO.Path]::Combine($bundleDir, 'UserModsFolder'))
    if (-not $hasGameFolder -and -not $hasUserMods) {
        $info.Error = "Bundle directory '$bundleDir' must contain GameFolder/ or UserModsFolder/."
        return $info
    }

    $raw = $null
    try {
        $txt = [System.IO.File]::ReadAllText($manifestPath, $script:Utf8NoBom)
        $raw = ConvertFrom-Json -InputObject $txt
    } catch {
        $info.Error = "Failed to parse PACK_MANIFEST.json: $($_.Exception.Message)"
        return $info
    }

    $appId = Get-PropInt64 $raw 'app_id' 0
    if ((Get-PropInt64 $raw 'schema_version' 0) -ne 1) { $info.Error = 'Unsupported PACK_MANIFEST.json schema'; return $info }
    if ($appId -ne $script:DirtTownAppId) {
        $info.Error = "PACK_MANIFEST.json app_id mismatch (expected $($script:DirtTownAppId), got $appId)."
        return $info
    }
    $author = (Get-PropString $raw 'author' '').Trim()
    if (-not $author.Equals($script:AuthorName, [System.StringComparison]::OrdinalIgnoreCase)) {
        $info.Error = "PACK_MANIFEST.json author mismatch (expected '$($script:AuthorName)', got '$author')."
        return $info
    }

    $info.PackVersion = (Get-PropString $raw 'pack_version' '').Trim()
    $info.BuiltAtUtc  = (Get-PropString $raw 'built_at_utc' '').Trim()
    $info.Author      = $author
    $info.AppId       = $appId

    try {
        $sumFile = [IO.Path]::Combine($bundleDir, 'SHA256SUMS.txt')
        $rootSums = Parse-Sha256Sums ([IO.File]::ReadAllText($sumFile, $script:Utf8NoBom))
        if ($rootSums.Count -eq 0) { throw 'Missing SHA-256 entries' }
    } catch { $info.Error = $_.Exception.Message; return $info }
    if ($rootSums.ContainsKey('PACK_MANIFEST.json') -and $rootSums['PACK_MANIFEST.json'] -ne (Get-FileSha256 $manifestPath)) {
        $info.HashConflict = $true
        $info.Conflicts.Add('PACK_MANIFEST.json')
    }
    $info.RootSums = $rootSums

    $modsObj = Get-Prop $raw 'mods' $null
    if ($null -eq $modsObj) {
        $info.Error = 'PACK_MANIFEST.json has no mods section.'
        return $info
    }

    $modEntries = New-Object System.Collections.Generic.List[object]
    if ($modsObj -is [System.Collections.IDictionary]) {
        foreach ($mk in $modsObj.Keys) {
            $modEntries.Add(@{ Key = [string]$mk; Val = $modsObj[$mk] })
        }
    } else {
        foreach ($mp in $modsObj.PSObject.Properties) {
            $modEntries.Add(@{ Key = [string]$mp.Name; Val = $mp.Value })
        }
    }

    if ($modEntries.Count -eq 0) {
        $info.Error = 'PACK_MANIFEST.json mods section is empty.'
        return $info
    }

    foreach ($me in $modEntries) {
        $modId = $me.Key.Trim()
        $mVal  = $me.Val
        if ($modId -eq '' -or $null -eq $mVal) { continue }

        $rawRoot = Get-PropString $mVal 'root' ''
        $safeRoot = ''
        if (-not (Test-SafeRelativePath $rawRoot ([ref]$safeRoot))) {
            $info.Error = "Unsafe mod root path in PACK_MANIFEST.json for '$modId': '$rawRoot'"
            return $info
        }
        try { Assert-ModPath $bundleDir $safeRoot } catch { $info.Error = $_.Exception.Message; return $info }
        $rootAbs = Join-RelPath $bundleDir $safeRoot
        if (-not (Test-PathStartsWithDir $rootAbs $bundleDir)) {
            $info.Error = "Mod root escapes bundle directory for '$modId': '$rawRoot'"
            return $info
        }

        $modSums  = @{}
        $ciLookup = @{}

        $rawSha = Get-Prop $mVal 'sha256' $null
        if ($null -ne $rawSha) {
            $shaEntries = New-Object System.Collections.Generic.List[object]
            if ($rawSha -is [System.Collections.IDictionary]) {
                foreach ($sk in $rawSha.Keys) { $shaEntries.Add(@{ Key = [string]$sk; Val = [string]$rawSha[$sk] }) }
            } else {
                foreach ($sp in $rawSha.PSObject.Properties) { $shaEntries.Add(@{ Key = [string]$sp.Name; Val = [string]$sp.Value }) }
            }
            foreach ($se in $shaEntries) {
                $safeRel = ''
                if (-not (Test-SafeRelativePath $se.Key ([ref]$safeRel))) {
                    $info.Error = "Unsafe relative file path in PACK_MANIFEST.json for '$modId': '$($se.Key)'"
                    return $info
                }
                $hex = $se.Val.Trim().ToLowerInvariant()
                if ($hex -notmatch '^[0-9a-f]{64}$') {
                    $info.HashConflict = $true
                    $info.Conflicts.Add("$modId/$safeRel (invalid manifest SHA-256)")
                    continue
                }
                $lk = $safeRel.ToLowerInvariant()
                if ($ciLookup.ContainsKey($lk) -and $ciLookup[$lk] -ne $hex) {
                    $info.HashConflict = $true
                    $info.Conflicts.Add("$modId/$safeRel (duplicate conflicting manifest entry)")
                } else {
                    $ciLookup[$lk] = $hex
                    $modSums[$safeRel] = $hex
                    if (-not $modSums.ContainsKey($lk)) { $modSums[$lk] = $hex }
                }
            }
        }

        $rootPrefix = $safeRoot + '/'
        # GameFolder is shared: only the manifest for this mod can authorize files.
        foreach ($key in $modSums.Keys) {
            if ($rootSums[$rootPrefix + $key] -ne $modSums[$key]) {
                $info.HashConflict = $true
                $info.Conflicts.Add("$modId/$key (missing or conflicting SHA256SUMS entry)")
            }
        }

        $info.Mods[$modId] = @{
            Id         = $modId
            Repo       = (Get-PropString $mVal 'repo' '').Trim()
            Tag        = (Get-PropString $mVal 'tag' '').Trim()
            Root       = $safeRoot
            RootAbs    = $rootAbs
            Sha256Sums = $modSums
        }
    }

    if ($info.Mods.Count -eq 0) {
        $info.Error = 'No valid mod entries found in PACK_MANIFEST.json.'
        return $info
    }

    $info.Valid = $true
    return $info
}

function Get-DefaultLanguage {
    try {
        $ui = [System.Globalization.CultureInfo]::CurrentUICulture.Name
        if ($ui.StartsWith('ru', [System.StringComparison]::OrdinalIgnoreCase)) { return 'ru' }
    } catch {}
    return 'en'
}

function Load-AppConfig {
    param([string]$StateDir)
    $cfg = @{
        language     = ''
        source       = 'github'
        backup_saves = $true
        game_dir     = ''
        workshop_dir = ''
        profile_dir  = ''
    }
    $path = [System.IO.Path]::Combine($StateDir, 'config.json')
    if (-not [System.IO.File]::Exists($path)) { return $cfg }
    try {
        $raw = ConvertFrom-Json -InputObject ([System.IO.File]::ReadAllText($path, $script:Utf8NoBom))
        $lang = Get-PropString $raw 'language' ''
        if ($lang -eq 'ru' -or $lang -eq 'en') { $cfg.language = $lang }
        $src = Get-PropString $raw 'source' 'github'
        if ($src -eq 'github' -or $src -eq 'workshop') { $cfg.source = $src }
        $cfg.backup_saves = Get-PropBool $raw 'backup_saves' $true
        $cfg.game_dir     = Get-PropString $raw 'game_dir' ''
        $cfg.workshop_dir = Get-PropString $raw 'workshop_dir' ''
        $cfg.profile_dir  = Get-PropString $raw 'profile_dir' ''
    } catch {}
    return $cfg
}

function Save-AppConfig {
    param([string]$StateDir, [hashtable]$Config)
    $path = [System.IO.Path]::Combine($StateDir, 'config.json')
    $toSave = @{}
    foreach ($k in $Config.Keys) { $toSave[$k] = $Config[$k] }
    if (-not $toSave.ContainsKey('source') -or ($toSave['source'] -ne 'github' -and $toSave['source'] -ne 'workshop')) {
        $toSave['source'] = 'github'
    }
    $json = ($toSave | ConvertTo-Json -Depth 6)
    Write-TextFileAtomic -DstPath $path -Text $json
}

function Load-InstalledState {
    param([string]$StateDir)
    $state = @{ mods = @{} }
    $path = [System.IO.Path]::Combine($StateDir, 'installed_state.json')
    if (-not [System.IO.File]::Exists($path)) { return $state }
    try {
        $raw = ConvertFrom-Json -InputObject ([System.IO.File]::ReadAllText($path, $script:Utf8NoBom))
        $modsObj = Get-Prop $raw 'mods' $null
        if ($null -ne $modsObj) {
            foreach ($mp in $modsObj.PSObject.Properties) {
                $mr = $mp.Value
                $filesMap = @{}
                $fObj = Get-Prop $mr 'files' $null
                if ($null -ne $fObj) {
                    foreach ($fp in $fObj.PSObject.Properties) {
                        $filesMap[(Normalize-RelKey $fp.Name)] = @{
                            sha256      = Get-PropString $fp.Value 'sha256' ''
                            norm_sha256 = Get-PropString $fp.Value 'norm_sha256' ''
                            size        = Get-PropInt64 $fp.Value 'size' 0
                        }
                    }
                }
                $state.mods[$mp.Name] = @{
                    mod_id              = Get-PropString $mr 'mod_id' $mp.Name
                    source              = Get-PropString $mr 'source' ''
                    version_tag         = Get-PropString $mr 'version_tag' ''
                    source_time_updated = Get-PropInt64 $mr 'source_time_updated' 0
                    installed_at        = Get-PropInt64 $mr 'installed_at' 0
                    files               = $filesMap
                }
            }
        }
    } catch {}
    return $state
}

function Save-InstalledState {
    param([string]$StateDir, [hashtable]$State)
    $path = [System.IO.Path]::Combine($StateDir, 'installed_state.json')
    $json = ($State | ConvertTo-Json -Depth 10)
    Write-TextFileAtomic -DstPath $path -Text $json
}

# ==============================================================================
# 8. Backup & Manifest Helpers
# ==============================================================================

function New-BackupDirectory {
    param([string]$StateDir, [string]$Action, [string]$ModId)
    $base = [System.IO.Path]::Combine($StateDir, 'backups')
    [void][System.IO.Directory]::CreateDirectory($base)
    $stamp = (Get-Date).ToString('yyyyMMdd-HHmmss')
    $stem = "${stamp}_${Action}_${ModId}"
    $dir = [System.IO.Path]::Combine($base, $stem)
    $suffix = 1
    while ([System.IO.Directory]::Exists($dir)) {
        $dir = [System.IO.Path]::Combine($base, "${stem}_${suffix}")
        $suffix++
    }
    [void][System.IO.Directory]::CreateDirectory($dir)
    return $dir
}

function Backup-SingleFile {
    param([string]$SrcFile, [string]$TargetRoot, [string]$RelPath, [string]$BackupDir, $Manifest)
    $hash = Get-FileSha256 $SrcFile
    $normRel = Normalize-RelKey $RelPath
    $backupRel = "files/$TargetRoot/$normRel"
    $dstFile = Join-RelPath $BackupDir $backupRel
    Copy-FileAtomic -SrcPath $SrcFile -DstPath $dstFile
    if ((Get-FileSha256 $dstFile) -ne $hash) { throw "Backup verification failed: $normRel" }
    $fi = New-Object System.IO.FileInfo($SrcFile)
    $Manifest.saved_files.Add(@{
        target_root     = $TargetRoot
        rel_path        = $normRel
        backup_rel_path = $backupRel
        sha256          = $hash
        size            = [int64]$fi.Length
    })
}

function Backup-ProfileSaves {
    param([string]$ProfileDir, [string]$BackupDir, $Manifest)
    if ([string]::IsNullOrEmpty($ProfileDir) -or -not [System.IO.Directory]::Exists($ProfileDir)) { return }
    $any = $false
    foreach ($subName in @('saves', 'player')) {
        $files = Collect-RelativeFilesUnderDir -RootDir $ProfileDir -RelSubDir $subName
        foreach ($rel in $files) {
            $abs = Join-RelPath $ProfileDir $rel
            Backup-SingleFile -SrcFile $abs -TargetRoot 'profile' -RelPath $rel -BackupDir $BackupDir -Manifest $Manifest
            $any = $true
        }
    }
    $Manifest.includes_saves = $any
}

function Test-IsProfileSavePath {
    param([string]$RelPath)
    $l = (Normalize-RelKey $RelPath).ToLowerInvariant()
    return ($l.StartsWith('saves/') -or $l.StartsWith('player/'))
}

function Save-BackupManifest {
    param([string]$BackupDir, $Manifest)
    $obj = @{
        id                    = $Manifest.id
        timestamp             = $Manifest.timestamp
        action                = $Manifest.action
        mod_id                = $Manifest.mod_id
        game_dir              = $Manifest.game_dir
        profile_dir           = $Manifest.profile_dir
        includes_saves        = [bool]$Manifest.includes_saves
        saved_files           = [object[]]$Manifest.saved_files.ToArray()
        created_game_files    = [string[]]$Manifest.created_game_files.ToArray()
        created_game_dirs     = [string[]]$Manifest.created_game_dirs.ToArray()
        created_profile_files = [string[]]$Manifest.created_profile_files.ToArray()
        created_profile_dirs  = [string[]]$Manifest.created_profile_dirs.ToArray()
    }
    $obj.created_utc_ticks = [DateTime]::UtcNow.Ticks
    $obj.written_hashes = Get-Prop $Manifest 'written_hashes' @{}
    $path = [System.IO.Path]::Combine($BackupDir, 'backup_manifest.json')
    Write-TextFileAtomic -DstPath $path -Text ($obj | ConvertTo-Json -Depth 10)
}

function Load-BackupManifest {
    param([string]$BackupDir)
    $path = [System.IO.Path]::Combine($BackupDir, 'backup_manifest.json')
    if (-not [System.IO.File]::Exists($path)) { return $null }
    try {
        $raw = ConvertFrom-Json -InputObject ([System.IO.File]::ReadAllText($path, $script:Utf8NoBom))
        $saved = New-Object System.Collections.Generic.List[object]
        foreach ($sf in @(Get-Prop $raw 'saved_files' @())) {
            if ($null -eq $sf) { continue }
            $saved.Add(@{
                target_root     = Get-PropString $sf 'target_root' 'game'
                rel_path        = Normalize-RelKey (Get-PropString $sf 'rel_path' '')
                backup_rel_path = Normalize-RelKey (Get-PropString $sf 'backup_rel_path' '')
                sha256          = (Get-PropString $sf 'sha256' '').ToLowerInvariant()
                size            = Get-PropInt64 $sf 'size' 0
            })
        }
        return @{
            id                    = Get-PropString $raw 'id' ([System.IO.Path]::GetFileName($BackupDir))
            timestamp             = Get-PropString $raw 'timestamp' ''
            action                = Get-PropString $raw 'action' ''
            mod_id                = Get-PropString $raw 'mod_id' ''
            game_dir              = Get-PropString $raw 'game_dir' ''
            profile_dir           = Get-PropString $raw 'profile_dir' ''
            includes_saves        = Get-PropBool $raw 'includes_saves' $false
            saved_files           = $saved
            created_game_files    = @(Get-PropStringArray $raw 'created_game_files')
            created_game_dirs     = @(Get-PropStringArray $raw 'created_game_dirs')
            created_profile_files = @(Get-PropStringArray $raw 'created_profile_files')
            created_profile_dirs  = @(Get-PropStringArray $raw 'created_profile_dirs')
            created_utc_ticks     = Get-PropInt64 $raw 'created_utc_ticks' ([IO.File]::GetLastWriteTimeUtc($path).Ticks)
            written_hashes        = Get-Prop $raw 'written_hashes' $null
            backup_dir            = $BackupDir
        }
    } catch {
        return $null
    }
}

function Get-BackupList {
    param([string]$StateDir)
    $base = [System.IO.Path]::Combine($StateDir, 'backups')
    if (-not [System.IO.Directory]::Exists($base)) { return @() }
    $list = New-Object System.Collections.Generic.List[object]
    foreach ($dir in [System.IO.Directory]::GetDirectories($base)) {
        $m = Load-BackupManifest $dir
        if ($null -ne $m) { $list.Add($m) }
    }
    $sorted = @($list | Sort-Object -Property @{ Expression = { $_.created_utc_ticks }; Descending = $true }, @{ Expression = { $_.id }; Descending = $true })
    return [object[]]$sorted
}

# ==============================================================================
# 9. Mod Evaluation Engine
# ==============================================================================

function Test-IsKnownModFile {
    param(
        $Spec,
        [string]$RelPath,
        [string]$GameFilePath,
        [string]$GameHash,
        [string]$GameNormHash,
        [string]$WsHash,
        [string]$WsNormHash,
        [string]$GhHash,
        $StateRec,
        [bool]$IsTextConfig,
        [string]$BundleHash = '',
        [string]$BundleNormHash = ''
    )
    if ($WsHash -ne '' -and $GameHash -eq $WsHash) { return $true }
    if ($IsTextConfig -and $WsNormHash -ne '' -and $GameNormHash -eq $WsNormHash) { return $true }
    if ($GhHash -ne '' -and $GameHash -eq $GhHash) { return $true }
    if ($BundleHash -ne '' -and $GameHash -eq $BundleHash) { return $true }
    if ($IsTextConfig -and $BundleNormHash -ne '' -and $GameNormHash -eq $BundleNormHash) { return $true }
    if ($IsTextConfig -and $BundleHash -ne '' -and $GameNormHash -eq $BundleHash) { return $true }

    $normRel = Normalize-RelKey $RelPath
    if ($normRel.Equals('dxgi.dll', [System.StringComparison]::OrdinalIgnoreCase) -and (Test-IsBrokenDxgiHash $GameHash)) {
        return $true
    }

    if ($null -ne $StateRec -and $StateRec.files.ContainsKey($normRel)) {
        $sf = $StateRec.files[$normRel]
        if ($sf.sha256 -ne '' -and $GameHash -eq $sf.sha256) { return $true }
        if ($IsTextConfig -and $sf.norm_sha256 -ne '' -and $GameNormHash -eq $sf.norm_sha256) { return $true }
    }

    if ($Spec.binary_markers.ContainsKey($normRel)) {
        $markers = $Spec.binary_markers[$normRel]
        if (Test-FileContainsAnyMarker -Path $GameFilePath -Markers $markers) { return $true }
    }

    if ($IsTextConfig) { return $true }

    foreach ($d in $Spec.directories) {
        $pref = (Normalize-RelKey $d) + '/'
        if ($normRel.StartsWith($pref, [System.StringComparison]::OrdinalIgnoreCase)) { return $true }
    }
    return $false
}

function Invoke-EvaluateSingleMod {
    param($Ctx, $Spec)
    $ev = @{
        Spec                     = $Spec
        Status                   = 'NotSubscribed'
        InstalledInGame          = $false
        WorkshopInAcf            = $false
        WorkshopDownloaded       = $false
        WorkshopStale            = $false
        WorkshopCacheMatchesGame = $false
        WorkshopAcfTimeUpdated   = [int64]0
        SteamApiVerified         = $false
        SteamInfo                = $null
        GitHubInfo               = $null
        HasForeignConflict       = $false
        HasBrokenDxgi            = $false
        UserConfigModified       = $false
        LocalDuplicateWarning    = $false
        InGameVersionLabel       = '-'
        AvailableVersionLabel    = '-'
        WorkshopLabel            = ''
        FileStatuses             = (New-Object System.Collections.Generic.List[object])
        Warnings                 = (New-Object System.Collections.Generic.List[string])
    }

    $stateRec = if ($Ctx.State.mods.ContainsKey($Spec.id)) { $Ctx.State.mods[$Spec.id] } else { $null }
    $isGuideOnly = [bool]($Spec.workshop_guide_only -eq $true)
    $wsModDir = ''
    if (Test-SpecHasWorkshopId $Spec) {
        $wid = $Spec.workshop_id
        if ($Ctx.Acf.Installed.ContainsKey($wid)) {
            $ev.WorkshopInAcf = $true
            $ev.WorkshopAcfTimeUpdated = $Ctx.Acf.Installed[$wid].TimeUpdated
        }
        if ($Ctx.Acf.Details.ContainsKey($wid)) {
            $ev.WorkshopInAcf = $true
            $det = $Ctx.Acf.Details[$wid]
            if ($ev.WorkshopAcfTimeUpdated -eq 0) { $ev.WorkshopAcfTimeUpdated = $det.TimeUpdated }
            if (-not $isGuideOnly -and $det.LatestTimeUpdated -gt $ev.WorkshopAcfTimeUpdated -and $ev.WorkshopAcfTimeUpdated -gt 0) {
                $ev.WorkshopStale = $true
            }
        }
        if (-not [string]::IsNullOrEmpty($Ctx.Paths.WorkshopDir)) {
            $wsModDir = [System.IO.Path]::Combine($Ctx.Paths.WorkshopDir, $wid)
            if ([System.IO.Directory]::Exists($wsModDir)) { $ev.WorkshopDownloaded = $true }
        }
        if ($Ctx.SteamDetails.ContainsKey($wid)) {
            $ev.SteamApiVerified = $true
            $ev.SteamInfo = $Ctx.SteamDetails[$wid]
            if (-not $isGuideOnly -and $ev.WorkshopAcfTimeUpdated -gt 0 -and $ev.SteamInfo.TimeUpdated -gt $ev.WorkshopAcfTimeUpdated) {
                $ev.WorkshopStale = $true
            }
        }
    }

    if ($Ctx.GitHubReleases.ContainsKey($Spec.id)) {
        $ev.GitHubInfo = $Ctx.GitHubReleases[$Spec.id]
    }

    $bInfo = Get-Prop $Ctx 'BundleInfo' $null
    $bMod = $null
    if ($null -ne $bInfo -and $bInfo.Valid -and $bInfo.Mods.ContainsKey($Spec.id)) {
        $bMod = $bInfo.Mods[$Spec.id]
    }
    $useBundle = ($Ctx.Source -eq 'bundle' -and $null -ne $bMod)
    if ($useBundle -and $bInfo.HashConflict) {
        $ev.Warnings.Add((Pick-Lang $Ctx.Lang `
            'ВНИМАНИЕ: Обнаружен конфликт хэшей между PACK_MANIFEST.json и SHA256SUMS.txt! Установка из архива заблокирована.' `
            'WARNING: Hash conflict between PACK_MANIFEST.json and SHA256SUMS.txt! Local bundle installation is blocked.'))
    }

    # Soft runtime warnings
    if ($Spec.check_dotnet8_desktop) {
        $ver = ''
        if (-not (Test-DotNet8DesktopRuntime ([ref]$ver))) {
            $ev.Warnings.Add((Pick-Lang $Ctx.Lang 'Не найден .NET 8 Desktop Runtime x64 (нужен для DirtRadio.exe).' '.NET 8 Desktop Runtime x64 not found (required for DirtRadio.exe).'))
        }
    }
    if ($Spec.check_webview2) {
        $ver = ''
        if (-not (Test-WebView2Runtime ([ref]$ver))) {
            $ev.Warnings.Add((Pick-Lang $Ctx.Lang 'Не найден Microsoft Edge WebView2 Runtime (нужен для DirtRadio.exe).' 'Microsoft Edge WebView2 Runtime not found (required for DirtRadio.exe).'))
        }
    }

    if (-not (Test-SpecHasWorkshopId $Spec)) {
        $ev.WorkshopLabel = Pick-Lang $Ctx.Lang 'Только GitHub' 'GitHub only'
    } elseif ($isGuideOnly) {
        $ev.WorkshopLabel = "WS $($Spec.workshop_id)" + (Pick-Lang $Ctx.Lang ' (гайд)' ' (guide)')
    } elseif ($ev.WorkshopDownloaded) {
        $suffix = if ($ev.WorkshopStale) { Pick-Lang $Ctx.Lang ' (кэш устарел)' ' (stale cache)' } else { Pick-Lang $Ctx.Lang ' (скачан)' ' (downloaded)' }
        $ev.WorkshopLabel = "WS $($Spec.workshop_id)$suffix"
    } elseif ($ev.WorkshopInAcf) {
        $ev.WorkshopLabel = "WS $($Spec.workshop_id)" + (Pick-Lang $Ctx.Lang ' (подписка)' ' (subscribed)')
    } else {
        $ev.WorkshopLabel = "WS $($Spec.workshop_id)" + (Pick-Lang $Ctx.Lang ' (нет)' ' (not sub)')
    }

    if ($useBundle) {
        $bTag = if ($bMod.Tag -ne '') { $bMod.Tag } elseif ($bInfo.PackVersion -ne '') { $bInfo.PackVersion } else { 'local' }
        $ev.AvailableVersionLabel = "Pack $bTag"
    } elseif ($null -ne $ev.GitHubInfo -and $ev.GitHubInfo.Found -and $ev.GitHubInfo.TagName -ne '') {
        $ev.AvailableVersionLabel = "GH $($ev.GitHubInfo.TagName)"
    } elseif ($isGuideOnly) {
        $ev.AvailableVersionLabel = '-'
    } elseif ($ev.SteamApiVerified -and $ev.SteamInfo.TimeUpdated -gt 0) {
        $ev.AvailableVersionLabel = 'WS ' + (Format-UnixTime $ev.SteamInfo.TimeUpdated)
    } elseif ($ev.WorkshopAcfTimeUpdated -gt 0) {
        $ev.AvailableVersionLabel = 'WS ' + (Format-UnixTime $ev.WorkshopAcfTimeUpdated)
    } else {
        $ev.AvailableVersionLabel = '-'
    }

    # --- SelfTool ---
    if ($Spec.install_type -eq 'self_tool') {
        $ev.InGameVersionLabel = "v$($script:AppVersion)"
        $upd = $false
        if ($null -ne $ev.GitHubInfo -and $ev.GitHubInfo.Found -and $ev.GitHubInfo.TagName -ne '') {
            if ((Compare-Semver $ev.GitHubInfo.TagName $script:AppVersion) -gt 0) { $upd = $true }
        }
        $ev.Status = if ($upd) { 'SelfUpdateAvailable' } else { 'SelfUpToDate' }
        return $ev
    }

    # --- DiscoveredRemote ---
    if ($Spec.install_type -eq 'discovered_remote') {
        $ev.Status = 'DiscoveredNewMod'
        return $ev
    }

    # --- NativeWorkshopMod (g350d_pack) ---
    if ($Spec.install_type -eq 'native_workshop_mod') {
        $localModDir = if (-not [string]::IsNullOrEmpty($Ctx.Paths.ProfileDir)) {
            [System.IO.Path]::Combine($Ctx.Paths.ProfileDir, 'mods', $Spec.native_mod_folder)
        } else { '' }
        $hasLocal = $false
        if ($localModDir -ne '' -and [System.IO.Directory]::Exists($localModDir)) {
            if ([System.IO.File]::Exists([System.IO.Path]::Combine($localModDir, 'mod.toml')) -or
                ([System.IO.Directory]::GetFileSystemEntries($localModDir).Length -gt 0)) {
                $hasLocal = $true
            }
        }
        $hasWsNative = $ev.WorkshopInAcf -or ($wsModDir -ne '' -and [System.IO.File]::Exists([System.IO.Path]::Combine($wsModDir, 'mod.toml')))

        if ($hasWsNative) {
            $ev.InstalledInGame = $true
            $ev.Status = 'ManagedBySteam'
            $ev.InGameVersionLabel = 'Steam Workshop'
            if ($hasLocal) {
                $ev.LocalDuplicateWarning = $true
                $ev.Warnings.Add((Pick-Lang $Ctx.Lang `
                    "ВНИМАНИЕ: Найдена локальная копия в mods\$($Spec.native_mod_folder)! Не включайте одновременно Workshop и локальную копию в игре. Установщик НЕ удаляет её автоматически." `
                    "WARNING: Local copy detected in mods\$($Spec.native_mod_folder)! Do not enable both Workshop and local copy in-game. The installer NEVER deletes it automatically."))
            }
        } elseif ($hasLocal) {
            $ev.InstalledInGame = $true
            $ev.InGameVersionLabel = if ($null -ne $stateRec -and $stateRec.version_tag -ne '') { "Local $($stateRec.version_tag)" } else { Pick-Lang $Ctx.Lang 'Локально (mods)' 'Local (mods)' }
            if ($useBundle) {
                $bundleMatchesLocal = $false
                if ([System.IO.Directory]::Exists($bMod.RootAbs)) {
                    $bSrcFull = [System.IO.Path]::GetFullPath($bMod.RootAbs).TrimEnd('\') + '\'
                    $bRelList = @(foreach ($bf in (Get-ModTreeFiles $bMod.RootAbs)) {
                        Normalize-RelKey ([System.IO.Path]::GetFullPath($bf).Substring($bSrcFull.Length))
                    })
                    if ($bRelList.Count -gt 0) {
                        $bundleMatchesLocal = $true
                        foreach ($br in $bRelList) {
                            $lf = Join-RelPath $localModDir $br
                            $bf = Join-RelPath $bMod.RootAbs $br
                            if (-not [System.IO.File]::Exists($lf) -or (Get-FileSha256 $lf) -ne (Get-FileSha256 $bf)) {
                                $bundleMatchesLocal = $false
                                break
                            }
                        }
                    }
                }
                if ($bundleMatchesLocal) {
                    $ev.Status = 'InstalledLocal'
                } elseif ($null -ne $stateRec -and $stateRec.version_tag -ne '' -and $bMod.Tag -ne '' -and
                          (Compare-Semver $bMod.Tag $stateRec.version_tag) -gt 0) {
                    $ev.Status = 'UpdateAvailable'
                } elseif ([System.IO.File]::Exists([System.IO.Path]::Combine($bMod.RootAbs, 'mod.toml'))) {
                    $ev.Status = 'UpdateAvailable'
                } else {
                    $ev.Status = 'InstalledLocal'
                }
            } elseif ($Ctx.Source -eq 'github' -and $null -ne $ev.GitHubInfo -and $ev.GitHubInfo.Found -and
                $null -ne $stateRec -and $stateRec.version_tag -ne '' -and
                (Compare-Semver $ev.GitHubInfo.TagName $stateRec.version_tag) -gt 0) {
                $ev.Status = 'UpdateAvailable'
            } else {
                $ev.Status = 'InstalledLocal'
            }
        } else {
            if ($useBundle -and [System.IO.File]::Exists([System.IO.Path]::Combine($bMod.RootAbs, 'mod.toml'))) {
                $ev.Status = 'ReadyToInstall'
            } elseif ($Ctx.Source -eq 'github' -and $null -ne $ev.GitHubInfo -and $ev.GitHubInfo.Found -and $ev.GitHubInfo.ZipDownloadUrl -ne '') {
                $ev.Status = 'ReadyToInstall'
            } else {
                $ev.Status = 'NotSubscribed'
            }
        }
        return $ev
    }

    # --- GameRootFiles & GameRootAndDir ---
    $useWsFiles = ($ev.WorkshopDownloaded -and -not $isGuideOnly)
    $useBundleFiles = ($null -ne $bMod -and [System.IO.Directory]::Exists($bMod.RootAbs))
    $allRelSet = New-Object System.Collections.Generic.HashSet[string]([System.StringComparer]::OrdinalIgnoreCase)
    foreach ($f in $Spec.files) { [void]$allRelSet.Add((Normalize-RelKey $f)) }
    foreach ($d in $Spec.directories) {
        if ($useWsFiles) {
            foreach ($rf in (Collect-RelativeFilesUnderDir $wsModDir $d)) { [void]$allRelSet.Add($rf) }
        }
        if ($useBundleFiles) {
            foreach ($rf in (Collect-RelativeFilesUnderDir $bMod.RootAbs $d)) { [void]$allRelSet.Add($rf) }
        }
        if ($Ctx.Paths.GameDirValid) {
            foreach ($rf in (Collect-RelativeFilesUnderDir $Ctx.Paths.GameDir $d)) { [void]$allRelSet.Add($rf) }
        }
    }
    $allRelFiles = @(@($allRelSet) | Sort-Object)

    $wsSums     = if ($useWsFiles) { Read-DirSha256Sums $wsModDir } else { @{} }
    $ghSums     = if ($null -ne $ev.GitHubInfo -and $ev.GitHubInfo.Found) { $ev.GitHubInfo.Sha256Sums } else { @{} }
    $bundleSums = if ($null -ne $bMod) { $bMod.Sha256Sums } else { @{} }

    $anyRequiredMissing = $false
    $allWsRequiredPresent = $useWsFiles
    $allMatchWorkshop = $useWsFiles
    $allBundleRequiredPresent = $useBundleFiles
    $allMatchBundleBin = $useBundleFiles
    $anyBundleBinChecked = $false
    $allMatchBundleCfg = $useBundleFiles
    $anyBundleCfgChecked = $false
    $allMatchGhBin = ($ghSums.Count -gt 0)
    $anyGhBinChecked = $false
    $allMatchGhCfg = ($ghSums.Count -gt 0)
    $anyGhCfgChecked = $false
    $allMatchState = ($null -ne $stateRec -and $stateRec.files.Count -gt 0)
    [int64]$newestGameMtime = 0

    $requiredFilesSet = New-Object System.Collections.Generic.HashSet[string]([System.StringComparer]::OrdinalIgnoreCase)
    foreach ($rfSpec in $Spec.files) { [void]$requiredFilesSet.Add((Normalize-RelKey $rfSpec)) }

    foreach ($rel in $allRelFiles) {
        $isCfg = Test-SpecIsTextConfig $Spec $rel
        $fst = @{
            RelPath      = $rel
            Kind         = 'Missing'
            IsTextConfig = $isCfg
            GameSha256   = ''
            SourceSha256 = ''
            Detail       = ''
        }

        $gameFile = if ($Ctx.Paths.GameDirValid) { Join-RelPath $Ctx.Paths.GameDir $rel } else { '' }
        $wsFile   = if ($useWsFiles) { Join-RelPath $wsModDir $rel } else { '' }
        $bFile    = if ($useBundleFiles) { Join-RelPath $bMod.RootAbs $rel } else { '' }
        $gameExists = ($gameFile -ne '' -and [System.IO.File]::Exists($gameFile))
        $wsExists   = ($wsFile -ne '' -and [System.IO.File]::Exists($wsFile))
        $bExists    = ($bFile -ne '' -and [System.IO.File]::Exists($bFile))

        if (-not $wsExists) {
            $allWsRequiredPresent = $false
            $allMatchWorkshop = $false
        }
        if ($useBundleFiles -and -not $bExists -and $requiredFilesSet.Contains($rel)) {
            $allBundleRequiredPresent = $false
        }

        $gameHash = ''; $gameNorm = ''; $wsHash = ''; $wsNorm = ''; $bDiskHash = ''; $bDiskNorm = ''
        if ($gameExists) {
            $gameHash = Get-FileSha256 $gameFile
            if ($isCfg) { $gameNorm = Get-FileSha256NormalizedLf $gameFile }
            $fst.GameSha256 = $gameHash
            $mt = Get-FileMtimeUnix $gameFile
            if ($mt -gt $newestGameMtime) { $newestGameMtime = $mt }
            if ($rel.Equals('dxgi.dll', [System.StringComparison]::OrdinalIgnoreCase) -and (Test-IsBrokenDxgiHash $gameHash)) {
                $ev.HasBrokenDxgi = $true
            }
        }
        if ($wsExists) {
            $wsHash = Get-FileSha256 $wsFile
            if ($isCfg) { $wsNorm = Get-FileSha256NormalizedLf $wsFile }
            $fst.SourceSha256 = $wsHash
        }
        if ($bExists) {
            $bDiskHash = Get-FileSha256 $bFile
            if ($isCfg) { $bDiskNorm = Get-FileSha256NormalizedLf $bFile }
        }

        $bSumHash = Get-ExpectedHash $bundleSums $rel
        $bundleHashForKnown = if ($useBundle -and -not $bInfo.HashConflict -and $bSumHash -eq $bDiskHash) { $bSumHash } else { '' }
        $bundleNormForKnown = if ($isCfg -and $bDiskNorm -ne '' -and ($bSumHash -eq '' -or $bDiskHash -eq $bSumHash -or $bDiskNorm -eq $bSumHash)) { $bDiskNorm } else { '' }

        if ($useBundleFiles -and ($bExists -or $bSumHash -ne '')) {
            $targetBHash = if ($bDiskHash -ne '') { $bDiskHash } else { $bSumHash }
            if ($isCfg) {
                $anyBundleCfgChecked = $true
                $cfgMatchB = $gameExists -and (($targetBHash -ne '' -and ($gameHash -eq $targetBHash -or $gameNorm -eq $targetBHash)) -or ($bDiskNorm -ne '' -and $gameNorm -eq $bDiskNorm))
                if (-not $cfgMatchB) { $allMatchBundleCfg = $false }
            } else {
                $anyBundleBinChecked = $true
                if (-not $gameExists -or $targetBHash -eq '' -or $gameHash -ne $targetBHash) { $allMatchBundleBin = $false }
            }
            if ($useBundle -and $targetBHash -ne '') { $fst.SourceSha256 = $targetBHash }
        }

        $ghHash = Get-ExpectedHash $ghSums $rel
        if ($ghHash -ne '') {
            if ($isCfg) {
                $anyGhCfgChecked = $true
                if (-not $gameExists -or ($gameHash -ne $ghHash -and $gameNorm -ne $ghHash)) { $allMatchGhCfg = $false }
            } else {
                $anyGhBinChecked = $true
                if (-not $gameExists -or $gameHash -ne $ghHash) { $allMatchGhBin = $false }
            }
            if ($fst.SourceSha256 -eq '') { $fst.SourceSha256 = $ghHash }
        }

        if ($null -ne $stateRec) {
            if (-not $stateRec.files.ContainsKey($rel) -or -not $gameExists) {
                $allMatchState = $false
            } else {
                $sr = $stateRec.files[$rel]
                $m = ($gameHash -eq $sr.sha256) -or ($isCfg -and $sr.norm_sha256 -ne '' -and $gameNorm -eq $sr.norm_sha256)
                if (-not $m) { $allMatchState = $false }
            }
        }

        if (-not $gameExists) {
            $fst.Kind = 'Missing'
            $anyRequiredMissing = $true
            $allMatchWorkshop = $false
        } else {
            $known = Test-IsKnownModFile -Spec $Spec -RelPath $rel -GameFilePath $gameFile `
                -GameHash $gameHash -GameNormHash $gameNorm -WsHash $wsHash -WsNormHash $wsNorm `
                -GhHash $ghHash -StateRec $stateRec -IsTextConfig $isCfg `
                -BundleHash $bundleHashForKnown -BundleNormHash $bundleNormForKnown
            if (-not $known) {
                $fst.Kind = 'ForeignConflict'
                $fst.Detail = Pick-Lang $Ctx.Lang 'Не совпадает с хэшем/сигнатурой мода (чужой файл!)' 'Does not match mod hash/signature (foreign file!)'
                $ev.HasForeignConflict = $true
                $allMatchWorkshop = $false
            } else {
                $matchesWs = $wsExists -and ($gameHash -eq $wsHash -or ($isCfg -and $wsNorm -ne '' -and $gameNorm -eq $wsNorm))
                $matchesGh = ($ghHash -ne '' -and ($gameHash -eq $ghHash -or ($isCfg -and $gameNorm -eq $ghHash)))
                $matchesBundle = $useBundleFiles -and (($bundleHashForKnown -ne '' -and ($gameHash -eq $bundleHashForKnown -or ($isCfg -and $gameNorm -eq $bundleHashForKnown))) -or ($isCfg -and $bundleNormForKnown -ne '' -and $gameNorm -eq $bundleNormForKnown))
                if ($useBundle) {
                    if ($matchesBundle) {
                        $fst.Kind = 'Ok'
                    } elseif ($bExists) {
                        if ($isCfg) {
                            $fst.Kind = 'UserModifiedConfig'
                            $ev.UserConfigModified = $true
                        } else {
                            $fst.Kind = 'Differs'
                        }
                    } else {
                        $fst.Kind = 'Ok'
                    }
                } elseif ($matchesWs) {
                    $fst.Kind = 'Ok'
                } elseif ($matchesGh) {
                    $fst.Kind = 'Ok'
                    $allMatchWorkshop = $false
                } elseif ($wsExists) {
                    $allMatchWorkshop = $false
                    if ($isCfg) {
                        $fst.Kind = 'UserModifiedConfig'
                        $ev.UserConfigModified = $true
                    } else {
                        $fst.Kind = 'Differs'
                    }
                } else {
                    $fst.Kind = 'Ok'
                }
            }
        }
        $ev.FileStatuses.Add($fst)
    }

    foreach ($d in $Spec.directories) {
        $gFiles = @(if ($Ctx.Paths.GameDirValid) { Collect-RelativeFilesUnderDir $Ctx.Paths.GameDir $d })
        $wFiles = @(if ($useWsFiles) { Collect-RelativeFilesUnderDir $wsModDir $d })
        $bFiles = @(if ($useBundleFiles) { Collect-RelativeFilesUnderDir $bMod.RootAbs $d })
        if ($gFiles.Count -eq 0) { $anyRequiredMissing = $true }
        if ($wFiles.Count -eq 0) { $allWsRequiredPresent = $false }
        if ($bFiles.Count -eq 0) { $allBundleRequiredPresent = $false }
    }

    if ($ev.HasBrokenDxgi) {
        $ev.Warnings.Add((Pick-Lang $Ctx.Lang `
            'КРИТИЧНО: Обнаружен устаревший/проблемный dxgi.dll v1.0.0! Обновите Character Skins до v1.0.1+ с GitHub или запустите [3] Починку запуска.' `
            'CRITICAL: Outdated/broken dxgi.dll v1.0.0 detected! Update Character Skins to v1.0.1+ from GitHub or run [3] Diagnose & Repair.'))
    }
    if ($ev.UserConfigModified) {
        $ev.Warnings.Add((Pick-Lang $Ctx.Lang `
            'Локальный .toml конфиг был изменён (перед обновлением сохранится в бэкап; личные правки лучше хранить в *.local.toml).' `
            'Local .toml config was edited (backed up before update; store personal overrides in *.local.toml).'))
    }

    if ($ev.HasForeignConflict) {
        $ev.Status = 'ConflictForeign'
        $ev.InGameVersionLabel = Pick-Lang $Ctx.Lang 'Конфликт' 'Conflict'
        return $ev
    }

    if ($anyRequiredMissing) {
        $ev.InstalledInGame = $false
        $ev.InGameVersionLabel = '-'
        if ($isGuideOnly -and $Ctx.Source -eq 'workshop') {
            $ev.Warnings.Add((Pick-Lang $Ctx.Lang `
                "В Steam Workshop ($($Spec.workshop_id)) размещён только текстовый гайд по правилам игры — установка идёт с GitHub Releases (--source github)." `
                "Steam Workshop ($($Spec.workshop_id)) contains a text-only guide per game rules — install from GitHub Releases (--source github)."))
        }
        $ghReady     = ($Ctx.Source -eq 'github' -and $null -ne $ev.GitHubInfo -and $ev.GitHubInfo.Found -and $ev.GitHubInfo.ZipDownloadUrl -ne '')
        $bundleReady = ($useBundle -and $allBundleRequiredPresent)
        if ($allWsRequiredPresent -or $ghReady -or $bundleReady) {
            $ev.Status = 'ReadyToInstall'
        } else {
            $ev.Status = 'NotSubscribed'
        }
        return $ev
    }

    $anyGhChecked = $anyGhBinChecked -or $anyGhCfgChecked
    $allMatchGh = if ($anyGhBinChecked) { $allMatchGhBin } else { $anyGhCfgChecked -and $allMatchGhCfg }
    $anyBundleChecked = $anyBundleBinChecked -or $anyBundleCfgChecked
    $allMatchBundle = if ($anyBundleBinChecked) { $allMatchBundleBin } else { $anyBundleCfgChecked -and $allMatchBundleCfg }

    $ev.InstalledInGame = $true
    $ev.WorkshopCacheMatchesGame = ($allWsRequiredPresent -and $allMatchWorkshop)

    if ($ev.HasBrokenDxgi) {
        $ev.InGameVersionLabel = 'v1.0.0 (BROKEN)'
    } elseif ($null -ne $stateRec -and $stateRec.version_tag -ne '') {
        $ev.InGameVersionLabel = $stateRec.version_tag
    } elseif ($useBundle -and $anyBundleChecked -and $allMatchBundle -and $bMod.Tag -ne '') {
        $ev.InGameVersionLabel = $bMod.Tag
    } elseif ($anyGhChecked -and $allMatchGh -and $null -ne $ev.GitHubInfo -and $ev.GitHubInfo.TagName -ne '') {
        $ev.InGameVersionLabel = $ev.GitHubInfo.TagName
    } elseif ($ev.WorkshopAcfTimeUpdated -gt 0 -and $allMatchWorkshop) {
        $ev.InGameVersionLabel = Format-UnixTime $ev.WorkshopAcfTimeUpdated
    } else {
        $ev.InGameVersionLabel = Pick-Lang $Ctx.Lang 'Установлен' 'Installed'
    }

    if ($ev.HasBrokenDxgi) {
        $ev.Status = 'UpdateAvailable'
        return $ev
    }

    # Stale Steam Workshop cache protection (prevent downgrading newer game files!)
    $gameNewerThanWs = $false
    if ($useWsFiles -and -not $allMatchWorkshop) {
        if ($anyGhChecked -and $allMatchGh) {
            $gameNewerThanWs = $true
        } elseif ($null -ne $stateRec -and $ev.WorkshopAcfTimeUpdated -gt 0 -and
                  $stateRec.source_time_updated -gt $ev.WorkshopAcfTimeUpdated -and $allMatchState) {
            $gameNewerThanWs = $true
        } elseif ($ev.WorkshopStale -and $ev.WorkshopAcfTimeUpdated -gt 0 -and $newestGameMtime -gt $ev.WorkshopAcfTimeUpdated) {
            $gameNewerThanWs = $true
        } elseif ($null -ne $stateRec -and $stateRec.source -eq 'github' -and $allMatchState -and $ev.WorkshopStale) {
            $gameNewerThanWs = $true
        }
    }

    if ($Ctx.Source -eq 'bundle') {
        if ($useBundle -and $allBundleRequiredPresent) {
            if ($anyBundleChecked -and $allMatchBundle) {
                $ev.Status = 'InstalledUpToDate'
            } elseif ($null -ne $stateRec -and $stateRec.version_tag -ne '' -and $bMod.Tag -ne '' -and
                      (Compare-Semver $bMod.Tag $stateRec.version_tag) -le 0 -and $allMatchState) {
                $ev.Status = 'InstalledUpToDate'
            } else {
                $ev.Status = 'UpdateAvailable'
            }
        } else {
            $ev.Status = 'InstalledUpToDate'
        }
    } elseif ($Ctx.Source -eq 'workshop') {
        if ($gameNewerThanWs) {
            $ev.Status = 'InstalledStaleWorkshopCache'
            $ev.Warnings.Add((Pick-Lang $Ctx.Lang `
                'В игре стоит более новая версия, чем локальный кэш Steam Workshop. Даунгрейд заблокирован — обновите кэш в Steam или выберите источник GitHub.' `
                'Game has a newer version than local Steam Workshop cache. Downgrade blocked — refresh Steam cache or switch source to GitHub.'))
        } elseif ($allWsRequiredPresent -and $allMatchWorkshop) {
            if ($ev.WorkshopStale) {
                $ev.Status = 'UpdateAvailable'
                $ev.Warnings.Add((Pick-Lang $Ctx.Lang `
                    'В Steam Workshop есть обновление, но локальный кэш Steam ещё не обновился. Обновите кэш в Steam или выберите GitHub.' `
                    'An update exists on Steam Workshop, but local Steam cache is outdated. Refresh Steam or switch to GitHub.'))
            } else {
                $ev.Status = 'InstalledUpToDate'
            }
        } elseif ($allWsRequiredPresent) {
            $anyNonCfgDiff = $false
            foreach ($fsItem in $ev.FileStatuses) {
                if ($fsItem.Kind -eq 'Differs') { $anyNonCfgDiff = $true; break }
            }
            $ev.Status = if ($anyNonCfgDiff) { 'UpdateAvailable' } else { 'InstalledUpToDate' }
        } else {
            $ev.Status = 'InstalledUpToDate'
        }
    } else {
        if ($null -ne $ev.GitHubInfo -and $ev.GitHubInfo.Found) {
            if ($anyGhChecked -and $allMatchGh) {
                $ev.Status = 'InstalledUpToDate'
            } elseif ($null -ne $stateRec -and $stateRec.version_tag -ne '' -and
                      (Compare-Semver $ev.GitHubInfo.TagName $stateRec.version_tag) -le 0 -and $allMatchState) {
                $ev.Status = 'InstalledUpToDate'
            } else {
                $ev.Status = 'UpdateAvailable'
            }
        } elseif ($allWsRequiredPresent -and -not $allMatchWorkshop -and -not $gameNewerThanWs) {
            $ev.Status = 'UpdateAvailable'
        } else {
            $ev.Status = 'InstalledUpToDate'
        }
    }

    return $ev
}

function Format-ModStatusText {
    param([string]$Status, [string]$Lang)
    switch ($Status) {
        'InstalledUpToDate'           { return Pick-Lang $Lang 'Установлен (актуален)'     'Installed (up to date)' }
        'InstalledStaleWorkshopCache' { return Pick-Lang $Lang 'Установлен (кэш WS стар)'  'Installed (WS cache stale)' }
        'UpdateAvailable'             { return Pick-Lang $Lang 'Доступно обновление'       'Update available' }
        'ReadyToInstall'              { return Pick-Lang $Lang 'Готов к установке'         'Ready to install' }
        'ManagedBySteam'              { return Pick-Lang $Lang 'Подключён Steam Workshop'  'Managed by Steam Workshop' }
        'InstalledLocal'              { return Pick-Lang $Lang 'Установлен локально'       'Installed locally' }
        'NotSubscribed'               { return Pick-Lang $Lang 'Не установлен'             'Not installed' }
        'ConflictForeign'             { return Pick-Lang $Lang 'КОНФЛИКТ: чужой файл!'     'CONFLICT: foreign file!' }
        'DiscoveredNewMod'            { return Pick-Lang $Lang 'Новый мод автора (WS)'     'New author mod (WS)' }
        'SelfUpToDate'                { return Pick-Lang $Lang 'Актуален'                  'Up to date' }
        'SelfUpdateAvailable'         { return Pick-Lang $Lang 'Доступна новая версия!'    'New version available!' }
        default                       { return $Status }
    }
}

function Invoke-RefreshAll {
    param($Ctx, [switch]$Quiet)
    Update-ValidatedPaths $Ctx.Paths
    $Ctx.Catalog = Load-EmbeddedCatalog
    $Ctx.State   = Load-InstalledState $Ctx.Paths.StateDir
    $Ctx.Acf     = @{ Valid = $false; AppId = 0; Installed = @{}; Details = @{} }
    $Ctx.SteamDetails   = @{}
    $Ctx.GitHubReleases = @{}
    $Ctx.BundleInfo     = Find-LocalBundleInfo -ScriptPath (Get-PropString $Ctx 'ScriptPath' '') -BundleDirOverride (Get-PropString $Ctx 'BundleDirOverride' '')

    if ($Ctx.Paths.WorkshopAcfFound) {
        try {
            $Ctx.Acf = Parse-AppWorkshopAcf ([System.IO.File]::ReadAllText($Ctx.Paths.WorkshopAcf, $script:Utf8NoBom))
        } catch {}
    }

    if (-not $Ctx.Offline -and $Ctx.Source -ne 'bundle') {
        if (-not $Quiet) {
            Write-ColorLine (Pick-Lang $Ctx.Lang '  [..] Проверка каталога, GitHub Releases и Steam Workshop (только моды druidqwerty)...' '  [..] Checking catalog, GitHub Releases, and Steam Workshop (druidqwerty mods only)...') 'DarkGray'
        }
        # 1. Optional remote catalog.json merge
        if ($Ctx.Catalog.CatalogUrl -ne '') {
            $cr = Invoke-HttpTextRequest -Method 'GET' -Url $Ctx.Catalog.CatalogUrl -TimeoutMs 5000
            if ($cr.Error -eq '' -and $cr.StatusCode -eq 200) {
                [void](Merge-RemoteCatalog $Ctx.Catalog $cr.Body)
            }
        }

        # 2. Live author Steam Workshop discovery (strictly creator == 76561198068633311 & app == 5275590)
        $candIds = New-Object System.Collections.Generic.List[string]
        foreach ($m in $Ctx.Catalog.Mods) {
            if (Test-SpecHasWorkshopId $m) { $candIds.Add($m.workshop_id) }
        }
        $scraped = Fetch-AuthorWorkshopIds -AuthorSteamId64 $script:AuthorSteamId64 -AppId $script:DirtTownAppId
        if ($scraped.Ok) {
            foreach ($sid in $scraped.Ids) { $candIds.Add($sid) }
        }
        $verified = Fetch-VerifiedSteamDetails -WorkshopIds ([string[]]$candIds.ToArray()) -RequiredCreator $script:AuthorSteamId64 -RequiredAppId $script:DirtTownAppId
        if ($verified.Ok) {
            $Ctx.SteamDetails = $verified.Map
            foreach ($wid in $Ctx.SteamDetails.Keys) {
                if ($null -eq (Find-CatalogModByWorkshopId $Ctx.Catalog $wid)) {
                    $pf = $Ctx.SteamDetails[$wid]
                    $title = if ($pf.Title -ne '') { $pf.Title } else { "Workshop Mod $wid" }
                    $Ctx.Catalog.Mods.Add(@{
                        id                    = "workshop_$wid"
                        name_en               = $title
                        name_ru               = $title
                        description_en        = 'Newly discovered Dirt Town mod by druidqwerty on Steam Workshop.'
                        description_ru        = 'Новый мод автора druidqwerty, обнаруженный в Steam Workshop для Dirt Town.'
                        workshop_id           = $wid
                        workshop_guide_only   = $false
                        github_repo           = ''
                        install_type          = 'discovered_remote'
                        files                 = @()
                        directories           = @()
                        text_config_files     = @()
                        protected_files       = @()
                        requires_branch       = ''
                        requires_pair_update  = $false
                        allow_prerelease      = $false
                        check_dotnet8_desktop = $false
                        check_webview2        = $false
                        native_mod_folder     = ''
                        binary_markers        = @{}
                        notes_en              = 'Open on Steam Workshop to inspect and subscribe.'
                        notes_ru              = 'Откройте страницу в Steam Workshop для просмотра и подписки.'
                    })
                }
            }
        }

        # 3. GitHub Releases check
        foreach ($m in $Ctx.Catalog.Mods) {
            if ([string]::IsNullOrEmpty($m.github_repo)) { continue }
            $ghRes = Fetch-GitHubLatestRelease -RepoSlug $m.github_repo -AllowPrerelease $m.allow_prerelease -FetchSums $true
            if ($ghRes.Ok -and $ghRes.Info.Found) {
                $Ctx.GitHubReleases[$m.id] = $ghRes.Info
            }
        }
    }

    $evals = New-Object System.Collections.Generic.List[object]
    foreach ($spec in $Ctx.Catalog.Mods) {
        $evals.Add((Invoke-EvaluateSingleMod $Ctx $spec))
    }
    $Ctx.Evals = [object[]]$evals.ToArray()
    return $Ctx.Evals
}

# ==============================================================================
# 10. Core Operations: Install/Update, Uninstall, Rollback, Diagnose & Repair
# ==============================================================================

# Only this known migration may retire an asset. Missing entries alone never imply deletion.
$script:G350ParkHash = 'b30aa07ff55cb44b2aaae4326dc56774d8589c04ddf306385882140e483f936b'
# SHA-256 of 53 ordinal-sorted destination paths (UTF-8, LF separators, no trailing LF).
$script:G350Inventory132 = '700394c018bedfcb2d064be79a8271819c5b8b24e2ccaa3242a38be53df95ed2'

function Get-InventoryDigest {
    param([string[]]$Names)
    [Array]::Sort($Names, [StringComparer]::Ordinal)
    $sha = [Security.Cryptography.SHA256]::Create()
    try {
        $bytes = $script:Utf8NoBom.GetBytes(($Names -join "`n"))
        return [BitConverter]::ToString($sha.ComputeHash($bytes)).Replace('-', '').ToLowerInvariant()
    } finally { $sha.Dispose() }
}

function Get-RetiredG350Asset {
    param($Ctx, $SourceHashes)
    $rel = 'mods/dq_g350d_45/g350d_park.wav'
    if (-not $Ctx.State.mods.ContainsKey('g350d_pack')) { return $null }
    $prior = $Ctx.State.mods['g350d_pack']
    if ($prior.version_tag -notmatch '^v?1\.3\.1$' -or $prior.files.Count -ne 54 -or
        -not $prior.files.ContainsKey($rel) -or $prior.files[$rel].sha256 -ne $script:G350ParkHash -or
        $SourceHashes.Count -ne 53 -or $SourceHashes.ContainsKey($rel) -or
        (Get-InventoryDigest @($SourceHashes.Keys)) -ne $script:G350Inventory132) { return $null }
    foreach ($key in $SourceHashes.Keys) { if (-not $prior.files.ContainsKey($key)) { return $null } }
    # The state directory can be shared between profiles. Confirm the last operation's root.
    $last = Get-BackupList $Ctx.Paths.StateDir | Where-Object { $_.mod_id -eq 'g350d_pack' } | Select-Object -First 1
    if ($null -eq $last -or $last.action -notin @('install','update') -or -not $last.profile_dir -or
        [IO.Path]::GetFullPath($last.profile_dir).TrimEnd('\') -ne [IO.Path]::GetFullPath($Ctx.Paths.ProfileDir).TrimEnd('\')) { return $null }
    if ($rel -notin $last.created_profile_files -and -not ($last.saved_files | Where-Object { $_.target_root -eq 'profile' -and $_.rel_path -eq $rel })) { return $null }
    Assert-ModPath $Ctx.Paths.ProfileDir $rel
    $path = Join-RelPath $Ctx.Paths.ProfileDir $rel
    if (-not [IO.File]::Exists($path) -or (Get-FileSha256 $path) -ne $script:G350ParkHash) { return $null }
    return @{ Path = $path; Rel = $rel; Hash = $script:G350ParkHash }
}

function Test-BundleBatch {
    param($Ctx, $Selection)
    if ($Ctx.Source -ne 'bundle') { return $true }
    $probe = $Ctx.Clone()
    $probe.DryRun = $true
    foreach ($ev in $Selection) {
        if ($ev.Spec.install_type -eq 'native_workshop_mod' -and $ev.Status -eq 'ManagedBySteam' -and -not $Ctx.ForceLocalNative) { continue }
        $check = Invoke-InstallOrUpdateMod -Ctx $probe -ModId $ev.Spec.id
        if (-not $check.Success) {
            Write-ColorLine ("[$($ev.Spec.id)] " + $check.Message) 'Red'
            Write-ColorLine (Pick-Lang $Ctx.Lang 'Установка набора отменена до записи. Проверьте архив или выберите моды по одному.' 'Bundle preflight failed before installation. Check the pack or install individual mods.') 'Yellow'
            return $false
        }
    }
    return $true
}

function Invoke-InstallOrUpdateMod {
    param($Ctx, [string]$ModId, [bool]$Interactive = $false)
    $res = @{ Success = $false; Skipped = $false; ForeignBlocked = $false; BranchBlocked = $false; DuplicateBlocked = $false; Message = ''; BackupDir = '' }

    $spec = Find-CatalogModById $Ctx.Catalog $ModId
    if ($null -eq $spec) {
        $res.Message = (Pick-Lang $Ctx.Lang 'Неизвестный ID мода: ' 'Unknown mod ID: ') + $ModId
        return $res
    }

    if ($spec.install_type -eq 'self_tool' -or $spec.install_type -eq 'discovered_remote') {
        $res.Success = $true; $res.Skipped = $true
        $res.Message = Pick-Lang $Ctx.Lang 'Этот элемент информационный — откройте страницу на GitHub / Steam.' 'This item is informational — open its GitHub / Steam page.'
        return $res
    }

    if (-not $Ctx.DryRun -and -not $Ctx.SkipProcessCheck) {
        $running = @(Get-RunningGameProcesses)
        if ($running.Count -gt 0) {
            $res.Message = (Pick-Lang $Ctx.Lang 'Закройте запущенные процессы перед установкой: ' 'Close running processes before installing: ') + ($running -join ', ')
            return $res
        }
    }

    Update-ValidatedPaths $Ctx.Paths
    if ($spec.install_type -eq 'native_workshop_mod') {
        if (-not $Ctx.Paths.ProfileDirValid) {
            $res.Message = Pick-Lang $Ctx.Lang 'Папка профиля Dirt Town (%APPDATA%\Dirt Town\<id>) не найдена.' 'Dirt Town profile directory (%APPDATA%\Dirt Town\<id>) not found.'
            return $res
        }
    } else {
        if (-not $Ctx.Paths.GameDirValid) {
            $res.Message = Pick-Lang $Ctx.Lang 'Папка Dirt Town (с dirttown.exe) не найдена.' 'Dirt Town folder (containing dirttown.exe) not found.'
            return $res
        }
    }

    # staging5 Branch Guard for DLL mods!
    if ($spec.requires_branch -eq 'staging5' -and -not $Ctx.Paths.BranchInfo.IsStaging5) {
        $br = $Ctx.Paths.BranchInfo
        if ($Interactive) {
            Write-ColorLine '' 'Yellow'
            if ($br.PendingSwitch -and $br.UserBetaKey.Equals('staging5', [System.StringComparison]::OrdinalIgnoreCase)) {
                Write-ColorLine (Pick-Lang $Ctx.Lang `
                    "  [!] ВНИМАНИЕ: Steam выбрал 'staging5', но загрузка ветки ещё не завершена (установлена '$($br.EffectiveBranch)') — сначала обновите/запустите Dirt Town в Steam!" `
                    "  [!] WARNING: Steam selected 'staging5', but download is not finished yet (mounted '$($br.EffectiveBranch)') — launch/update Dirt Town in Steam first!") 'Yellow'
            } else {
                Write-ColorLine (Pick-Lang $Ctx.Lang `
                    "  [!] ВНИМАНИЕ: Ветка игры сейчас '$($br.EffectiveBranch)', а для DLL-модов требуется ветка Steam 'staging5'!" `
                    "  [!] WARNING: Current game branch is '$($br.EffectiveBranch)', but DLL mods require Steam beta branch 'staging5'!") 'Yellow'
                Write-ColorLine (Pick-Lang $Ctx.Lang `
                    '      Инструкция: Steam -> ПКМ по Dirt Town -> Свойства -> Бета-версии -> выберите «staging5».' `
                    "      How to switch: Steam -> Right-click Dirt Town -> Properties -> Betas -> select 'staging5'.") 'Yellow'
            }
            if (-not (Read-MenuConfirmYes (Pick-Lang $Ctx.Lang '  Всё равно продолжить установку на текущей ветке? [y/N]' '  Continue installing on non-staging5 branch anyway? [y/N]'))) {
                $res.BranchBlocked = $true
                $res.Message = Pick-Lang $Ctx.Lang 'Отменено: переключите Dirt Town на ветку Steam «staging5» и повторите.' "Cancelled: switch Dirt Town to Steam beta branch 'staging5' and retry."
                return $res
            }
        } elseif ($br.Found -and -not $Ctx.ForceBranch) {
            $res.BranchBlocked = $true
            if ($br.PendingSwitch -and $br.UserBetaKey.Equals('staging5', [System.StringComparison]::OrdinalIgnoreCase)) {
                $res.Message = Pick-Lang $Ctx.Lang `
                    "ОСТАНОВЛЕНО: Steam выбрал 'staging5', но загрузка ветки ещё не завершена (активна '$($br.EffectiveBranch)'). Сначала обновите/запустите Dirt Town в Steam (или передайте --allow-non-staging5 / --force-branch)." `
                    "BLOCKED: Steam selected 'staging5', but download is not finished yet (mounted '$($br.EffectiveBranch)'). Launch/update Dirt Town in Steam first (or pass --allow-non-staging5 / --force-branch)."
            } else {
                $res.Message = Pick-Lang $Ctx.Lang `
                    "ОСТАНОВЛЕНО: Обнаружена ветка '$($br.EffectiveBranch)' вместо 'staging5'. Переключите в Steam (Свойства -> Бета-версии -> staging5) или передайте --allow-non-staging5 / --force-branch." `
                    "BLOCKED: Detected branch '$($br.EffectiveBranch)' instead of 'staging5'. Switch in Steam (Properties -> Betas -> staging5) or pass --allow-non-staging5 / --force-branch."
            }
            return $res
        }
    }

    $preEval = Invoke-EvaluateSingleMod $Ctx $spec

    # G 350 d duplicate protection (for BOTH workshop AND github sources!)
    if ($spec.install_type -eq 'native_workshop_mod' -and $preEval.Status -eq 'ManagedBySteam') {
        if ($Ctx.Source -eq 'workshop') {
            $res.Success = $true; $res.Skipped = $true
            $res.Message = Pick-Lang $Ctx.Lang `
                "Мод $($spec.name_ru) уже подключён автоматически через Steam Workshop — копирование не требуется." `
                "$($spec.name_en) is already managed automatically by Steam Workshop — no local copy needed."
            return $res
        }
        # GitHub source while already subscribed in Steam Workshop!
        if (-not $Ctx.ForceLocalNative) {
            if ($Interactive) {
                Write-ColorLine '' 'Yellow'
                Write-ColorLine (Pick-Lang $Ctx.Lang `
                    "  [!] ВНИМАНИЕ: $($spec.name_ru) (ID $($spec.workshop_id)) уже подключён в Steam Workshop!" `
                    "  [!] WARNING: $($spec.name_en) (ID $($spec.workshop_id)) is already subscribed in Steam Workshop!") 'Yellow'
                Write-ColorLine (Pick-Lang $Ctx.Lang `
                    "      Установка локальной копии в mods\$($spec.native_mod_folder) создаст дубликат! Рекомендуется отменить." `
                    "      Installing a local copy into mods\$($spec.native_mod_folder) will create a duplicate! Cancellation recommended.") 'Yellow'
                if (-not (Read-MenuConfirmYes (Pick-Lang $Ctx.Lang '  Всё равно установить локальную копию? [y/N]' '  Install local copy anyway? [y/N]'))) {
                    $res.DuplicateBlocked = $true
                    $res.Message = Pick-Lang $Ctx.Lang 'Отменено: защита от дубля mods\dq_g350d_45 при активной подписке Steam Workshop.' 'Cancelled: duplicate mods\dq_g350d_45 prevented while Steam Workshop subscription is active.'
                    return $res
                }
            } else {
                $res.DuplicateBlocked = $true
                $res.Message = Pick-Lang $Ctx.Lang `
                    "ОСТАНОВЛЕНО: $($spec.name_ru) (ID $($spec.workshop_id)) уже есть в Steam Workshop! Локальная установка в mods\$($spec.native_mod_folder) заблокирована (передайте --force-local-native только если уверены)." `
                    "BLOCKED: $($spec.name_en) (ID $($spec.workshop_id)) is already in Steam Workshop! Local install into mods\$($spec.native_mod_folder) blocked (pass --force-local-native only if intended)."
                return $res
            }
        }
    }

    # Guide-only Steam Workshop guard (DLL/EXE mods contain only README.txt in Workshop)
    $effectiveSource = $Ctx.Source
    if ($effectiveSource -eq 'workshop' -and $spec.workshop_guide_only) {
        $guideMsgRu = "В Steam Workshop ($($spec.workshop_id)) по правилам Dirt Town размещён только текстовый гайд (без .dll/.exe). Установите этот мод с GitHub Releases (--source github)."
        $guideMsgEn = "Steam Workshop ($($spec.workshop_id)) contains a text-only guide per Dirt Town rules (no .dll/.exe). Install this mod from GitHub Releases (--source github)."
        if (-not $Interactive) {
            $res.Message = Pick-Lang $Ctx.Lang $guideMsgRu $guideMsgEn
            return $res
        }
        Write-ColorLine '' 'Yellow'
        Write-ColorLine ("  [!] " + (Pick-Lang $Ctx.Lang $guideMsgRu $guideMsgEn)) 'Yellow'
        $ansGuide = Read-MenuLine (Pick-Lang $Ctx.Lang '  Установить этот мод сейчас напрямую с GitHub Releases? [Y/n]' '  Install this mod directly from GitHub Releases now? [Y/n]')
        $trimGuide = if ($null -eq $ansGuide) { '' } else { $ansGuide.Trim() }
        if ($null -eq $ansGuide -or ($trimGuide -ne '' -and -not ($trimGuide -match '^(y|yes|д|да)$'))) {
            $res.Success = $true
            $res.Skipped = $true
            $res.Message = Pick-Lang $Ctx.Lang 'Отменено: установка из guide-only Steam Workshop не выполнялась.' 'Cancelled: guide-only Steam Workshop install skipped.'
            return $res
        }
        $effectiveSource = 'github'
    }

    # Stale Workshop cache downgrade block
    if ($effectiveSource -eq 'workshop' -and $preEval.Status -eq 'InstalledStaleWorkshopCache') {
        $res.Success = $true; $res.Skipped = $true
        $res.Message = Pick-Lang $Ctx.Lang `
            "Пропущено: в игре уже установлена более свежая версия $($spec.name_ru), чем локальный кэш Steam Workshop. Даунгрейд заблокирован." `
            "Skipped: game already has a newer version of $($spec.name_en) than local Steam Workshop cache. Downgrade blocked."
        return $res
    }

    if ($effectiveSource -eq 'workshop' -and $preEval.Status -eq 'UpdateAvailable' -and $preEval.WorkshopStale -and $preEval.WorkshopCacheMatchesGame) {
        $res.Success = $true; $res.Skipped = $true
        $res.Message = Pick-Lang $Ctx.Lang `
            "Обновление $($spec.name_ru) ещё не скачано клиентом Steam (кэш Workshop устарел). Обновите кэш в Steam или выберите GitHub." `
            "Update for $($spec.name_en) has not been downloaded by Steam yet (stale Workshop cache). Refresh Steam or switch to GitHub."
        return $res
    }

    # Foreign DLL guard
    if ($preEval.HasForeignConflict -and -not $Ctx.AllowForeign) {
        if ($Interactive) {
            Write-ColorLine '' 'Red'
            Write-ColorLine (Pick-Lang $Ctx.Lang `
                "  [!] ВНИМАНИЕ: В папке игры обнаружен ЧУЖОЙ / НЕИЗВЕСТНЫЙ файл для $($spec.name_ru)!" `
                "  [!] WARNING: A FOREIGN / UNRECOGNIZED file was found in the game folder for $($spec.name_en)!") 'Red'
            foreach ($fsItem in $preEval.FileStatuses) {
                if ($fsItem.Kind -eq 'ForeignConflict') {
                    Write-ColorLine "      - $($fsItem.RelPath) (SHA-256: $($fsItem.GameSha256))" 'Red'
                }
            }
            $ans = Read-MenuLine (Pick-Lang $Ctx.Lang '  Перезаписать чужой файл (с созданием бэкапа)? Введите YES для подтверждения' '  Overwrite foreign file (a backup will be created)? Type YES to confirm')
            if ($null -eq $ans -or $ans.Trim() -ne 'YES') {
                $res.ForeignBlocked = $true
                $res.Message = Pick-Lang $Ctx.Lang 'ОСТАНОВЛЕНО: чужой файл не изменён.' 'BLOCKED: foreign file left untouched.'
                return $res
            }
        } else {
            $res.ForeignBlocked = $true
            $res.Message = Pick-Lang $Ctx.Lang `
                "ОСТАНОВЛЕНО: обнаружен чужой/неизвестный файл в папке игры для $($spec.name_ru). Ничего не изменено! Используйте --allow-foreign только если уверены." `
                "BLOCKED: foreign/unknown file detected in game folder for $($spec.name_en). Nothing modified! Pass --allow-foreign only if intended."
            return $res
        }
    }

    # Prepare source root
    $sourceRoot = ''
    $tempRoot   = ''
    $sourceLabel = $effectiveSource
    $versionTag  = ''
    [int64]$sourceTimeUpdated = 0
    $expectedSums = @{}

    try {
        if ($effectiveSource -eq 'bundle') {
            $bInfo = Get-Prop $Ctx 'BundleInfo' $null
            if ($null -eq $bInfo) {
                $bInfo = Find-LocalBundleInfo -ScriptPath (Get-PropString $Ctx 'ScriptPath' '') -BundleDirOverride (Get-PropString $Ctx 'BundleDirOverride' '')
                $Ctx['BundleInfo'] = $bInfo
            }
            if ($null -eq $bInfo -or -not $bInfo.Valid) {
                $bErr = if ($null -ne $bInfo -and $bInfo.Error -ne '') { " ($($bInfo.Error))" } else { '' }
                $res.Message = Pick-Lang $Ctx.Lang `
                    "ОШИБКА: Локальный архив (PACK_MANIFEST.json) не найден или повреждён$bErr. Установка прервана (fail-closed)." `
                    "ERROR: Local bundle (PACK_MANIFEST.json) is missing or invalid$bErr. Installation aborted (fail-closed)."
                return $res
            }
            if ($bInfo.HashConflict) {
                $cList = ($bInfo.Conflicts.ToArray() -join '; ')
                $res.Message = Pick-Lang $Ctx.Lang `
                    "ОШИБКА БЕЗОПАСНОСТИ: конфликт SHA-256 между PACK_MANIFEST.json и SHA256SUMS.txt ($cList). Установка прервана (fail-closed)!" `
                    "SECURITY ERROR: SHA-256 conflict between PACK_MANIFEST.json and SHA256SUMS.txt ($cList). Installation aborted (fail-closed)!"
                return $res
            }
            if (-not $bInfo.Mods.ContainsKey($spec.id)) {
                $res.Message = Pick-Lang $Ctx.Lang `
                    "Мод '$($spec.id)' отсутствует в локальном архиве (PACK_MANIFEST.json). Установка прервана (fail-closed)." `
                    "Mod '$($spec.id)' is not present in the local bundle (PACK_MANIFEST.json). Installation aborted (fail-closed)."
                return $res
            }
            $bMod = $bInfo.Mods[$spec.id]
            if (-not (Test-PathStartsWithDir $bMod.RootAbs $bInfo.BundleDir) -or -not [System.IO.Directory]::Exists($bMod.RootAbs)) {
                $res.Message = Pick-Lang $Ctx.Lang `
                    "Папка мода '$($spec.id)' в локальном архиве не найдена ($($bMod.Root)). Установка прервана (fail-closed)." `
                    "Mod directory for '$($spec.id)' not found in local bundle ($($bMod.Root)). Installation aborted (fail-closed)."
                return $res
            }
            $requiredRoot = if ($spec.install_type -eq 'native_workshop_mod') { "UserModsFolder/$($spec.native_mod_folder)" } else { 'GameFolder' }
            if ($bMod.Root -ne $requiredRoot -or $bMod.Repo -ne $spec.github_repo) {
                throw "PACK_MANIFEST.json: repo/root mismatch for $($spec.id)"
            }
            $expectedSums = $bMod.Sha256Sums
            if ($spec.install_type -eq 'game_root_files' -or $spec.install_type -eq 'game_root_and_dir') {
                foreach ($reqFile in $spec.files) {
                    $reqKey = Normalize-RelKey $reqFile
                    if ((Get-ExpectedHash $expectedSums $reqKey) -eq '') {
                        $res.Message = Pick-Lang $Ctx.Lang `
                            "ОШИБКА БЕЗОПАСНОСТИ: в PACK_MANIFEST.json / SHA256SUMS.txt отсутствует обязательный SHA-256 для '$reqKey'. Установка прервана (fail-closed)!" `
                            "SECURITY ERROR: missing required SHA-256 hash for '$reqKey' in PACK_MANIFEST.json / SHA256SUMS.txt. Installation aborted (fail-closed)!"
                        return $res
                    }
                }
            } elseif ($spec.install_type -eq 'native_workshop_mod') {
                if ((Get-ExpectedHash $expectedSums 'mod.toml') -eq '') {
                    $res.Message = Pick-Lang $Ctx.Lang `
                        "ОШИБКА БЕЗОПАСНОСТИ: в PACK_MANIFEST.json / SHA256SUMS.txt отсутствует обязательный SHA-256 для 'mod.toml'. Установка прервана (fail-closed)!" `
                        "SECURITY ERROR: missing required SHA-256 hash for 'mod.toml' in PACK_MANIFEST.json / SHA256SUMS.txt. Installation aborted (fail-closed)!"
                    return $res
                }
            }
            $sourceRoot = $bMod.RootAbs
            $versionTag = if ($bMod.Tag -ne '') { $bMod.Tag } elseif ($bInfo.PackVersion -ne '') { $bInfo.PackVersion } else { 'bundle' }
            $sourceLabel = 'bundle'
            $sourceTimeUpdated = Get-CurrentUnixTime
        } elseif ($effectiveSource -eq 'workshop') {
            if (-not (Test-SpecHasWorkshopId $spec)) {
                $res.Message = Pick-Lang $Ctx.Lang 'У мода нет Steam Workshop ID — выберите источник GitHub Releases.' 'Mod has no Steam Workshop ID — switch source to GitHub Releases.'
                return $res
            }
            $sourceRoot = [System.IO.Path]::Combine($Ctx.Paths.WorkshopDir, $spec.workshop_id)
            if (-not [System.IO.Directory]::Exists($sourceRoot)) {
                $res.Message = Pick-Lang $Ctx.Lang `
                    "Мод не скачан в Steam Workshop ($($spec.workshop_id)). Подпишитесь в Steam или выберите GitHub." `
                    "Mod is not downloaded in Steam Workshop ($($spec.workshop_id)). Subscribe on Steam or switch to GitHub."
                return $res
            }
            $expectedSums = Read-DirSha256Sums $sourceRoot
            $sourceTimeUpdated = $preEval.WorkshopAcfTimeUpdated
            $versionTag = if ($sourceTimeUpdated -gt 0) { "ws-$sourceTimeUpdated" } else { 'workshop' }
        } else {
            if ($Ctx.Offline) {
                $res.Message = Pick-Lang $Ctx.Lang 'Невозможно скачать с GitHub в режиме --offline.' 'Cannot download from GitHub in --offline mode.'
                return $res
            }
            $gh = $preEval.GitHubInfo
            if ($null -eq $gh -or -not $gh.Found) {
                $ghRes = Fetch-GitHubLatestRelease -RepoSlug $spec.github_repo -AllowPrerelease $spec.allow_prerelease -FetchSums $true
                if (-not $ghRes.Ok -or -not $ghRes.Info.Found) {
                    $res.Message = (Pick-Lang $Ctx.Lang 'Не удалось получить релиз GitHub для ' 'Failed to fetch GitHub release for ') + "$($spec.github_repo): $($ghRes.Error)"
                    return $res
                }
                $gh = $ghRes.Info
            }
            if ([string]::IsNullOrEmpty($gh.ZipDownloadUrl)) {
                $res.Message = (Pick-Lang $Ctx.Lang 'В релизе GitHub не найден .zip архив для ' 'No .zip asset found in GitHub release for ') + $spec.github_repo
                return $res
            }

            # Fail-closed SHA256SUMS.txt verification: if release advertises SHA256SUMS.txt, we MUST fetch & parse it!
            $expectedSums = @{}
            if ($null -ne $gh.Sha256Sums) {
                foreach ($k in $gh.Sha256Sums.Keys) { $expectedSums[$k] = $gh.Sha256Sums[$k] }
            }
            if (-not [string]::IsNullOrEmpty($gh.Sha256SumsUrl) -and $expectedSums.Count -eq 0) {
                $sr = Invoke-HttpTextRequest -Method 'GET' -Url $gh.Sha256SumsUrl -TimeoutMs 10000
                if ($sr.Error -ne '' -or $sr.StatusCode -ne 200) {
                    $sumErr = if ($sr.Error -ne '') { $sr.Error } else { "HTTP $($sr.StatusCode)" }
                    $res.Message = Pick-Lang $Ctx.Lang `
                        "ОШИБКА БЕЗОПАСНОСТИ: не удалось скачать SHA256SUMS.txt ($sumErr). Установка с GitHub прервана (fail-closed)!" `
                        "SECURITY ERROR: failed to download SHA256SUMS.txt ($sumErr). GitHub installation aborted (fail-closed)!"
                    return $res
                }
                $parsedSums = Parse-Sha256Sums $sr.Body
                if ($parsedSums.Count -eq 0) {
                    $res.Message = Pick-Lang $Ctx.Lang `
                        'ОШИБКА БЕЗОПАСНОСТИ: файл SHA256SUMS.txt пуст или не содержит валидных хэшей SHA-256. Установка прервана (fail-closed)!' `
                        'SECURITY ERROR: SHA256SUMS.txt is empty or contains no valid SHA-256 hashes. Installation aborted (fail-closed)!'
                    return $res
                }
                $expectedSums = $parsedSums
                $gh.Sha256Sums = $parsedSums
            }

            if (($spec.install_type -ne 'native_workshop_mod' -or $gh.Sha256SumsUrl -ne '') -and (Get-ExpectedHash $expectedSums $gh.ZipAssetName) -eq '') {
                throw "Missing required SHA-256 for $($gh.ZipAssetName) (fail-closed)"
            }
            $tempRoot = [System.IO.Path]::Combine($Ctx.Paths.StateDir, 'tmp', "$($spec.id)_$((Get-Date).ToString('yyyyMMdd-HHmmss'))_$PID")
            [void][System.IO.Directory]::CreateDirectory($tempRoot)
            $zipPath = [System.IO.Path]::Combine($tempRoot, 'release.zip')
            $extractDir = [System.IO.Path]::Combine($tempRoot, 'extracted')

            Write-ColorLine (Pick-Lang $Ctx.Lang "  [..] Загрузка $($gh.ZipAssetName) ($($gh.TagName))..." "  [..] Downloading $($gh.ZipAssetName) ($($gh.TagName))...") 'Cyan'
            Invoke-HttpDownloadFile -Url $gh.ZipDownloadUrl -DestPath $zipPath -TimeoutMs 20000 -DisplayName $gh.ZipAssetName

            if ($gh.ZipAssetName -ne '') {
                $expZipHash = Get-ExpectedHash $expectedSums $gh.ZipAssetName
                if ($expZipHash -ne '') {
                    $actZipHash = Get-FileSha256 $zipPath
                    if ($actZipHash -ne $expZipHash) {
                        $res.Message = Pick-Lang $Ctx.Lang `
                            "ОШИБКА SHA-256 архива $($gh.ZipAssetName)! Установка прервана." `
                            "SHA-256 mismatch for archive $($gh.ZipAssetName)! Installation aborted."
                        return $res
                    }
                    Write-ColorLine (Pick-Lang $Ctx.Lang "  [OK] SHA-256 архива подтверждён ($($actZipHash.Substring(0,16))...)." "  [OK] Archive SHA-256 verified ($($actZipHash.Substring(0,16))...).") 'Green'
                }
            }

            [void](Expand-SafeZipArchive -ZipPath $zipPath -ExtractDir $extractDir)
            $sourceRoot = Locate-ExtractedSourceRoot -ExtractDir $extractDir -Spec $spec

            $innerSums = Read-DirSha256Sums $sourceRoot
            foreach ($ik in $innerSums.Keys) {
                if (-not $expectedSums.ContainsKey($ik)) { $expectedSums[$ik] = $innerSums[$ik] }
            }
            $versionTag = $gh.TagName
            $sourceTimeUpdated = Get-CurrentUnixTime
        }

        # Build exact copy plan
        $plan = New-Object System.Collections.Generic.List[object]
        if ($spec.install_type -eq 'native_workshop_mod') {
            if (-not [System.IO.File]::Exists([System.IO.Path]::Combine($sourceRoot, 'mod.toml'))) {
                $res.Message = (Pick-Lang $Ctx.Lang 'В источнике не найден mod.toml для ' 'mod.toml not found in source for ') + $spec.id
                return $res
            }
            $srcFull = [System.IO.Path]::GetFullPath($sourceRoot).TrimEnd('\') + '\'
            foreach ($f in (Get-ModTreeFiles $sourceRoot)) {
                $relStr = Normalize-RelKey ([System.IO.Path]::GetFullPath($f).Substring($srcFull.Length))
                $dstRel = "mods/$($spec.native_mod_folder)/$relStr"
                $plan.Add(@{ SrcPath = $f; TargetRoot = 'profile'; DstRelPath = $dstRel; SrcRelKey = $relStr })
            }
        } else {
            foreach ($f in $spec.files) {
                $rel = Normalize-RelKey $f
                $srcFile = Join-RelPath $sourceRoot $rel
                if (-not [System.IO.File]::Exists($srcFile)) {
                    $res.Message = (Pick-Lang $Ctx.Lang 'В источнике отсутствует обязательный файл: ' 'Missing required file in source: ') + $rel
                    return $res
                }
                $plan.Add(@{ SrcPath = $srcFile; TargetRoot = 'game'; DstRelPath = $rel; SrcRelKey = $rel })
            }
            if ($spec.requires_pair_update -and $plan.Count -lt @($spec.files).Count) {
                $res.Message = Pick-Lang $Ctx.Lang 'Нарушена целостность пары файлов — установка отменена.' 'Required paired files incomplete — installation aborted.'
                return $res
            }
            foreach ($d in $spec.directories) {
                $srcSub = Join-RelPath $sourceRoot $d
                if (-not [System.IO.Directory]::Exists($srcSub)) {
                    $res.Message = (Pick-Lang $Ctx.Lang 'В источнике отсутствует обязательная папка: ' 'Missing required directory in source: ') + $d
                    return $res
                }
                $dirFiles = @(Collect-RelativeFilesUnderDir -RootDir $sourceRoot -RelSubDir $d)
                if ($dirFiles.Count -eq 0) {
                    $res.Message = (Pick-Lang $Ctx.Lang 'Папка ассетов пуста в источнике: ' 'Asset directory is empty in source: ') + $d
                    return $res
                }
                foreach ($rel in $dirFiles) {
                    if (Test-SpecIsProtectedFile $spec $rel) { continue }
                    $plan.Add(@{ SrcPath = (Join-RelPath $sourceRoot $rel); TargetRoot = 'game'; DstRelPath = $rel; SrcRelKey = $rel })
                }
            }
        }

        if ($effectiveSource -eq 'bundle') {
            foreach ($cfg in $spec.text_config_files) {
                if (-not $expectedSums.ContainsKey($cfg)) { throw "Missing required SHA-256 for $cfg (fail-closed)" }
            }
            if ($plan.Count -ne $expectedSums.Count) { throw "PACK_MANIFEST.json: missing or extra files for $ModId (fail-closed)" }
        }
        # Verify source files against SHA256SUMS.txt
        $sourceHashes = @{}
        foreach ($item in $plan) {
            $baseRoot = if ($item.TargetRoot -eq 'profile') { $Ctx.Paths.ProfileDir } else { $Ctx.Paths.GameDir }
            Assert-ModPath $baseRoot $item.DstRelPath
            Assert-ModPath $sourceRoot $item.SrcRelKey
            if ([IO.Directory]::Exists((Join-RelPath $baseRoot $item.DstRelPath))) { throw "Folder at file destination: $($item.DstRelPath)" }
            $actualHash = Get-FileSha256 $item.SrcPath
            $expHash = Get-ExpectedHash $expectedSums $item.SrcRelKey
            if ($effectiveSource -eq 'bundle' -and $expHash -eq '') { throw "Missing required SHA-256 for $($item.SrcRelKey) (fail-closed)" }
            if ($expHash -ne '' -and $actualHash -ne $expHash) {
                $okCfgNorm = $false
                if ($effectiveSource -ne 'bundle' -and (Test-SpecIsTextConfig $spec $item.DstRelPath)) {
                    $normHash = Get-FileSha256NormalizedLf $item.SrcPath
                    if ($normHash -eq $expHash) { $okCfgNorm = $true }
                }
                if (-not $okCfgNorm) {
                    $res.Message = (Pick-Lang $Ctx.Lang 'Несовпадение SHA-256 для ' 'SHA-256 mismatch for ') +
                        "$($item.SrcRelKey) (expected $($expHash.Substring(0,12)), got $($actualHash.Substring(0,12)))"
                    return $res
                }
            }
            $sourceHashes[$item.DstRelPath] = $actualHash
        }

        $retired = $null
        if ($spec.id -eq 'g350d_pack' -and $versionTag -match '^v?1\.3\.2$' -and
            (($effectiveSource -eq 'bundle' -and $bMod.Tag -eq $versionTag) -or
             ($effectiveSource -eq 'github' -and $gh.ZipAssetName -ne '' -and $expZipHash -ne ''))) {
            $retired = Get-RetiredG350Asset $Ctx $sourceHashes
        }
        if ($Ctx.DryRun) {
            $res.Success = $true
            $res.Message = Pick-Lang $Ctx.Lang `
                "[DRY-RUN] План установки $($spec.id): $($plan.Count) файл(ов) (источник: $sourceLabel)." `
                "[DRY-RUN] Install plan for $($spec.id): $($plan.Count) file(s) (source: $sourceLabel)."
            if ($retired) { $res.Message += Pick-Lang $Ctx.Lang ' Бэкап и удаление: g350d_park.wav.' ' Back up and remove: g350d_park.wav.' }
            return $res
        }

        # Step 1: Create backup BEFORE any writes
        $actionName = if ($preEval.InstalledInGame) { 'update' } else { 'install' }
        $backupDir = New-BackupDirectory -StateDir $Ctx.Paths.StateDir -Action $actionName -ModId $spec.id
        $manifest = @{
            id                    = [System.IO.Path]::GetFileName($backupDir)
            timestamp             = Format-UnixTime (Get-CurrentUnixTime)
            written_hashes        = $sourceHashes
            action                = $actionName
            mod_id                = $spec.id
            game_dir              = $Ctx.Paths.GameDir
            profile_dir           = $Ctx.Paths.ProfileDir
            includes_saves        = $false
            saved_files           = (New-Object System.Collections.Generic.List[object])
            created_game_files    = (New-Object System.Collections.Generic.List[string])
            created_game_dirs     = (New-Object System.Collections.Generic.List[string])
            created_profile_files = (New-Object System.Collections.Generic.List[string])
            created_profile_dirs  = (New-Object System.Collections.Generic.List[string])
        }

        if ($Ctx.BackupSaves -and $Ctx.Paths.ProfileDirValid) {
            Backup-ProfileSaves -ProfileDir $Ctx.Paths.ProfileDir -BackupDir $backupDir -Manifest $manifest
        }

        $createdGameDirSet    = New-Object System.Collections.Generic.HashSet[string]([System.StringComparer]::OrdinalIgnoreCase)
        $createdProfileDirSet = New-Object System.Collections.Generic.HashSet[string]([System.StringComparer]::OrdinalIgnoreCase)

        $recordNewDirs = {
            param([string]$BaseRoot, [string]$DstRel, $DirSet)
            $cur = [System.IO.Path]::GetDirectoryName(($DstRel -replace '/', '\'))
            while (-not [string]::IsNullOrEmpty($cur)) {
                $full = [System.IO.Path]::Combine($BaseRoot, $cur)
                if (-not [System.IO.Directory]::Exists($full)) {
                    [void]$DirSet.Add((Normalize-RelKey $cur))
                }
                $cur = [System.IO.Path]::GetDirectoryName($cur)
            }
        }

        foreach ($item in $plan) {
            $baseRoot = if ($item.TargetRoot -eq 'profile') { $Ctx.Paths.ProfileDir } else { $Ctx.Paths.GameDir }
            $dstAbs = Join-RelPath $baseRoot $item.DstRelPath
            if ([System.IO.File]::Exists($dstAbs)) {
                Backup-SingleFile -SrcFile $dstAbs -TargetRoot $item.TargetRoot -RelPath $item.DstRelPath -BackupDir $backupDir -Manifest $manifest
            } else {
                if ($item.TargetRoot -eq 'profile') {
                    $manifest.created_profile_files.Add($item.DstRelPath)
                    & $recordNewDirs $baseRoot $item.DstRelPath $createdProfileDirSet
                } else {
                    $manifest.created_game_files.Add($item.DstRelPath)
                    & $recordNewDirs $baseRoot $item.DstRelPath $createdGameDirSet
                }
            }
        }
        if ($retired) {
            Backup-SingleFile $retired.Path 'profile' $retired.Rel $backupDir $manifest
            if ($manifest.saved_files[$manifest.saved_files.Count - 1].sha256 -ne $retired.Hash) { throw 'g350d_park.wav changed during backup' }
        }
        foreach ($d in $createdGameDirSet)    { $manifest.created_game_dirs.Add($d) }
        foreach ($d in $createdProfileDirSet) { $manifest.created_profile_dirs.Add($d) }

        Save-BackupManifest -BackupDir $backupDir -Manifest $manifest
        $res.BackupDir = $backupDir

        # Step 2: Atomic copy + post-copy SHA-256 verification (auto-rollback on ANY error!)
        $newRec = @{
            mod_id              = $spec.id
            source              = $sourceLabel
            version_tag         = $versionTag
            source_time_updated = $sourceTimeUpdated
            installed_at        = Get-CurrentUnixTime
            files               = @{}
        }

        try {
            foreach ($item in $plan) {
                $baseRoot = if ($item.TargetRoot -eq 'profile') { $Ctx.Paths.ProfileDir } else { $Ctx.Paths.GameDir }
                $dstAbs = Join-RelPath $baseRoot $item.DstRelPath
                Copy-FileAtomic -SrcPath $item.SrcPath -DstPath $dstAbs
                $verifyHash = Get-FileSha256 $dstAbs
                if ($verifyHash -ne $sourceHashes[$item.DstRelPath]) {
                    throw "Post-copy SHA-256 verification failed for $($item.DstRelPath)"
                }
                $normH = if (Test-SpecIsTextConfig $spec $item.DstRelPath) { Get-FileSha256NormalizedLf $dstAbs } else { '' }
                $fi = New-Object System.IO.FileInfo($dstAbs)
                $newRec.files[$item.DstRelPath] = @{
                    sha256      = $verifyHash
                    norm_sha256 = $normH
                    size        = [int64]$fi.Length
                }
            }
            if ($retired) {
                Assert-ModPath $Ctx.Paths.ProfileDir $retired.Rel
                if ((Get-FileSha256 $retired.Path) -ne $retired.Hash) { throw 'g350d_park.wav changed during update' }
                [IO.File]::Delete($retired.Path)
            }
        } catch {
            $copyErr = $_.Exception.Message
            $res.Message = $copyErr + ' | ' + (Invoke-AutoRollback $Ctx $backupDir)
            return $res
        }

        # Step 3: Persist installed_state.json
        $Ctx.State.mods[$spec.id] = $newRec
        try { Save-InstalledState -StateDir $Ctx.Paths.StateDir -State $Ctx.State } catch {
            $res.Message = $_.Exception.Message + ' | ' + (Invoke-AutoRollback $Ctx $backupDir)
            $Ctx.State = Load-InstalledState $Ctx.Paths.StateDir
            return $res
        }

        $res.Success = $true
        $modTitle = Pick-Lang $Ctx.Lang $spec.name_ru $spec.name_en
        $res.Message = Pick-Lang $Ctx.Lang `
            "Успешно установлено ($modTitle): $($plan.Count) файл(ов). Бэкап: $($manifest.id)" `
            "Successfully installed ($modTitle): $($plan.Count) file(s). Backup: $($manifest.id)"
        if ($retired) { $res.Message += Pick-Lang $Ctx.Lang ' Удалён устаревший g350d_park.wav.' ' Removed obsolete g350d_park.wav.' }
        return $res
    } catch {
        $res.Message = $_.Exception.Message
        return $res
    } finally {
        if ($tempRoot -ne '' -and [System.IO.Directory]::Exists($tempRoot)) {
            try { [System.IO.Directory]::Delete($tempRoot, $true) } catch {}
        }
    }
}

function Invoke-UninstallMod {
    param($Ctx, [string]$ModId, [bool]$Interactive = $false)
    $res = @{ Success = $false; Skipped = $false; ForeignBlocked = $false; Message = ''; BackupDir = '' }

    $spec = Find-CatalogModById $Ctx.Catalog $ModId
    if ($null -eq $spec) {
        $res.Message = (Pick-Lang $Ctx.Lang 'Неизвестный ID мода: ' 'Unknown mod ID: ') + $ModId
        return $res
    }
    if ($spec.install_type -eq 'self_tool' -or $spec.install_type -eq 'discovered_remote') {
        $res.Success = $true; $res.Skipped = $true
        $res.Message = Pick-Lang $Ctx.Lang 'Удаление не применимо к этому элементу.' 'Uninstall is not applicable to this item.'
        return $res
    }

    if (-not $Ctx.DryRun -and -not $Ctx.SkipProcessCheck) {
        $running = @(Get-RunningGameProcesses)
        if ($running.Count -gt 0) {
            $res.Message = (Pick-Lang $Ctx.Lang 'Закройте запущенные процессы перед удалением: ' 'Close running processes before uninstalling: ') + ($running -join ', ')
            return $res
        }
    }

    Update-ValidatedPaths $Ctx.Paths
    $ev = Invoke-EvaluateSingleMod $Ctx $spec

    if ($ev.HasForeignConflict -and -not $Ctx.AllowForeign) {
        if ($Interactive) {
            Write-ColorLine (Pick-Lang $Ctx.Lang '  [!] ВНИМАНИЕ: Обнаружен чужой/неизвестный файл!' '  [!] WARNING: Foreign/unrecognized file detected!') 'Red'
            $ans = Read-MenuLine (Pick-Lang $Ctx.Lang '  Удалить чужой файл (с созданием бэкапа)? Введите YES' '  Delete foreign file (with backup)? Type YES')
            if ($null -eq $ans -or $ans.Trim() -ne 'YES') {
                $res.ForeignBlocked = $true
                $res.Message = Pick-Lang $Ctx.Lang 'ОСТАНОВЛЕНО: чужой файл не удалён.' 'BLOCKED: foreign file left untouched.'
                return $res
            }
        } else {
            $res.ForeignBlocked = $true
            $res.Message = Pick-Lang $Ctx.Lang 'ОСТАНОВЛЕНО: обнаружен чужой файл — удаление заблокировано для безопасности.' 'BLOCKED: foreign file detected — uninstall aborted for safety.'
            return $res
        }
    }

    $toRemove = New-Object System.Collections.Generic.List[object]
    $tracked = if ($Ctx.State.mods.ContainsKey($spec.id)) { $Ctx.State.mods[$spec.id].files } else { $null }
    $dirsToPruneSet = New-Object System.Collections.Generic.HashSet[string]([System.StringComparer]::OrdinalIgnoreCase)

    $collectPruneDirs = {
        param([string]$BaseRoot, [string]$ModRootRel, [string[]]$RemovedFiles)
        $normRoot = Normalize-RelKey $ModRootRel
        if ($normRoot -eq '') { return }
        [void]$dirsToPruneSet.Add($normRoot)
        foreach ($f in $RemovedFiles) {
            $cur = [System.IO.Path]::GetDirectoryName(((Normalize-RelKey $f) -replace '/', '\'))
            while (-not [string]::IsNullOrEmpty($cur)) {
                $curRel = Normalize-RelKey $cur
                [void]$dirsToPruneSet.Add($curRel)
                if ($curRel.Equals($normRoot, [System.StringComparison]::OrdinalIgnoreCase)) { break }
                $cur = [System.IO.Path]::GetDirectoryName($cur)
            }
        }
    }

    if ($spec.install_type -eq 'native_workshop_mod') {
        if (-not $Ctx.Paths.ProfileDirValid) {
            $res.Message = Pick-Lang $Ctx.Lang 'Папка профиля не найдена.' 'Profile folder not found.'
            return $res
        }
        $relDir = "mods/$($spec.native_mod_folder)"
        $files = @(Collect-RelativeFilesUnderDir -RootDir $Ctx.Paths.ProfileDir -RelSubDir $relDir)
        foreach ($f in $files) {
            if ($null -ne $tracked -and -not $tracked.ContainsKey($f)) { continue }
            $toRemove.Add(@{ TargetRoot = 'profile'; RelPath = $f; AbsPath = (Join-RelPath $Ctx.Paths.ProfileDir $f) })
        }
        if ($toRemove.Count -gt 0) { & $collectPruneDirs $Ctx.Paths.ProfileDir $relDir @($toRemove | ForEach-Object { $_.RelPath }) }
    } else {
        if (-not $Ctx.Paths.GameDirValid) {
            $res.Message = Pick-Lang $Ctx.Lang 'Папка Dirt Town не найдена.' 'Dirt Town folder not found.'
            return $res
        }
        foreach ($f in $spec.files) {
            $rel = Normalize-RelKey $f
            if (Test-SpecIsProtectedFile $spec $rel) { continue }
            $abs = Join-RelPath $Ctx.Paths.GameDir $rel
            if ([System.IO.File]::Exists($abs)) {
                $toRemove.Add(@{ TargetRoot = 'game'; RelPath = $rel; AbsPath = $abs })
            }
        }
        foreach ($d in $spec.directories) {
            $files = Collect-RelativeFilesUnderDir -RootDir $Ctx.Paths.GameDir -RelSubDir $d
            $remDirFiles = New-Object System.Collections.Generic.List[string]
            foreach ($f in $files) {
                if (Test-SpecIsProtectedFile $spec $f) { continue }
                if ($null -ne $tracked -and -not $tracked.ContainsKey($f)) { continue }
                $toRemove.Add(@{ TargetRoot = 'game'; RelPath = $f; AbsPath = (Join-RelPath $Ctx.Paths.GameDir $f) })
                $remDirFiles.Add($f)
            }
            & $collectPruneDirs $Ctx.Paths.GameDir $d ([string[]]$remDirFiles.ToArray())
        }
    }

    if ($toRemove.Count -eq 0) {
        $res.Success = $true; $res.Skipped = $true
        $res.Message = Pick-Lang $Ctx.Lang 'Файлы мода уже отсутствуют.' 'Mod files are already absent.'
        return $res
    }

    if ($Ctx.DryRun) {
        $res.Success = $true
        $res.Message = (Pick-Lang $Ctx.Lang '[DRY-RUN] Будет удалено файлов: ' '[DRY-RUN] Would remove files: ') + $toRemove.Count
        return $res
    }

    # Backup before removal
    $backupDir = New-BackupDirectory -StateDir $Ctx.Paths.StateDir -Action 'uninstall' -ModId $spec.id
    $manifest = @{
        id                    = [System.IO.Path]::GetFileName($backupDir)
        timestamp             = Format-UnixTime (Get-CurrentUnixTime)
        action                = 'uninstall'
        mod_id                = $spec.id
        game_dir              = $Ctx.Paths.GameDir
        profile_dir           = $Ctx.Paths.ProfileDir
        includes_saves        = $false
        saved_files           = (New-Object System.Collections.Generic.List[object])
        created_game_files    = (New-Object System.Collections.Generic.List[string])
        created_game_dirs     = (New-Object System.Collections.Generic.List[string])
        created_profile_files = (New-Object System.Collections.Generic.List[string])
        created_profile_dirs  = (New-Object System.Collections.Generic.List[string])
    }

    if ($Ctx.BackupSaves -and $Ctx.Paths.ProfileDirValid) {
        Backup-ProfileSaves -ProfileDir $Ctx.Paths.ProfileDir -BackupDir $backupDir -Manifest $manifest
    }
    foreach ($item in $toRemove) {
        Backup-SingleFile -SrcFile $item.AbsPath -TargetRoot $item.TargetRoot -RelPath $item.RelPath -BackupDir $backupDir -Manifest $manifest
    }
    Save-BackupManifest -BackupDir $backupDir -Manifest $manifest
    $res.BackupDir = $backupDir

    try {
        foreach ($item in $toRemove) {
            if ([System.IO.File]::Exists($item.AbsPath)) {
                [System.IO.File]::Delete($item.AbsPath)
            }
        }
    } catch {
        $delErr = $_.Exception.Message
        $res.Message = $delErr + ' | ' + (Invoke-AutoRollback $Ctx $backupDir)
        return $res
    }

    $pruneArr = @($dirsToPruneSet)
    if ($spec.install_type -eq 'native_workshop_mod') {
        Remove-EmptyDirsReverse -RootDir $Ctx.Paths.ProfileDir -RelDirs $pruneArr
    } else {
        Remove-EmptyDirsReverse -RootDir $Ctx.Paths.GameDir -RelDirs $pruneArr
    }

    if ($Ctx.State.mods.ContainsKey($spec.id)) {
        $Ctx.State.mods.Remove($spec.id)
        try { Save-InstalledState -StateDir $Ctx.Paths.StateDir -State $Ctx.State } catch {}
    }

    $res.Success = $true
    $modTitle = Pick-Lang $Ctx.Lang $spec.name_ru $spec.name_en
    $res.Message = Pick-Lang $Ctx.Lang `
        "Удалено ($modTitle): $($toRemove.Count) файл(ов). Личные настройки сохранены. Бэкап: $($manifest.id)" `
        "Uninstalled ($modTitle): $($toRemove.Count) file(s). Personal configs preserved. Backup: $($manifest.id)"
    return $res
}

function Invoke-AutoRollback {
    param($Ctx, $BackupDir)
    try {
        $result = Invoke-RollbackBackup -Ctx $Ctx -BackupRef $BackupDir -RestoreSaves $false
        if ($result.Success) { return $result.Message }
        $reason = $result.Message
    } catch { $reason = $_.Exception.Message }
    return (Pick-Lang $Ctx.Lang 'Откат не завершён! Бэкап: ' 'Rollback incomplete! Backup: ') + "$BackupDir ($reason)"
}

function Resolve-BackupPath {
    param([string]$StateDir, [string]$BackupRef)
    if ([string]::IsNullOrWhiteSpace($BackupRef)) { return '' }
    if ([System.IO.Directory]::Exists($BackupRef)) { return $BackupRef }
    $cand = [System.IO.Path]::Combine($StateDir, 'backups', $BackupRef)
    if ([System.IO.Directory]::Exists($cand)) { return $cand }
    return $BackupRef
}

function Assert-RollbackTarget {
    param($Ctx, $Manifest, $Spec, $Root, $Kind, $Rel, $OriginalHash = '', [switch]$Directory)
    $safe = ''
    if (-not (Test-SafeRelativePath $Rel ([ref]$safe)) -or $Kind -notin @('game','profile') -or [string]::IsNullOrWhiteSpace($Root)) {
        throw "Unsafe rollback target: $Kind/$Rel"
    }
    $priorRoot = $Manifest[$Kind + '_dir']
    if (-not $priorRoot -or [IO.Path]::GetFullPath($Root).TrimEnd('\') -ne [IO.Path]::GetFullPath($priorRoot).TrimEnd('\')) {
        throw "Backup belongs to another $Kind folder: $priorRoot"
    }
    $isSave = $Kind -eq 'profile' -and (Test-IsProfileSavePath $safe)
    $allowed = $false
    if ($isSave) {
        $allowed = $OriginalHash -ne '' -and $Manifest.includes_saves
    } elseif ($Manifest.mod_id -eq 'all_dlls') {
        $allowed = $Kind -eq 'game' -and $OriginalHash -ne '' -and $safe -in @('VERSION.dll','WINMM.dll','DirtRadio.exe','dxgi.dll','WinPixEventRuntime.dll')
    } elseif ($Spec.install_type -eq 'native_workshop_mod') {
        $prefix = "mods/$($Spec.native_mod_folder)"
        $allowed = $Kind -eq 'profile' -and ($safe.StartsWith("$prefix/", [StringComparison]::OrdinalIgnoreCase) -or ($Directory -and $safe -in @('mods',$prefix)))
    } elseif ($Kind -eq 'game' -and -not (Test-SpecIsProtectedFile $Spec $safe)) {
        $allowed = -not $Directory -and $safe -in $Spec.files
        foreach ($d in $Spec.directories) {
            if (($Directory -and $safe -eq $d) -or $safe.StartsWith("$d/", [StringComparison]::OrdinalIgnoreCase)) { $allowed = $true }
        }
    }
    if (-not $allowed) { throw "Unexpected rollback target: $Kind/$safe" }
    Assert-ModPath $Root $safe
    $dst = Join-RelPath $Root $safe
    if ($Directory -or $isSave -or -not [IO.File]::Exists($dst)) { return }
    $actual = Get-FileSha256 $dst
    if ($actual -eq $OriginalHash) { return }
    $written = Get-PropString $Manifest.written_hashes $safe ''
    if ($null -eq $Manifest.written_hashes -and $Ctx.State.mods.ContainsKey($Manifest.mod_id)) {
        $record = $Ctx.State.mods[$Manifest.mod_id].files
        if ($record.ContainsKey($safe)) { $written = $record[$safe].sha256 }
    }
    if ($actual -ne $written) { throw "Rollback blocked: file changed after backup / файл изменён после бэкапа: $safe" }
}

function Invoke-RollbackBackup {
    param($Ctx, [string]$BackupRef, [bool]$RestoreSaves = $false)
    $res = @{ Success = $false; Message = ''; BackupDir = '' }

    if (-not $Ctx.DryRun -and -not $Ctx.SkipProcessCheck) {
        $running = @(Get-RunningGameProcesses)
        if ($running.Count -gt 0) {
            $res.Message = (Pick-Lang $Ctx.Lang 'Закройте запущенные процессы перед откатом: ' 'Close running processes before rollback: ') + ($running -join ', ')
            return $res
        }
    }

    $backupDir = Resolve-BackupPath -StateDir $Ctx.Paths.StateDir -BackupRef $BackupRef
    $manifest = Load-BackupManifest $backupDir
    if ($null -eq $manifest) {
        $res.Message = (Pick-Lang $Ctx.Lang 'Не удалось прочитать бэкап (нет backup_manifest.json): ' 'Failed to read backup (missing backup_manifest.json): ') + $backupDir
        return $res
    }

    $gameRoot = $Ctx.Paths.GameDir
    $profileRoot = $Ctx.Paths.ProfileDir
    try {
        $spec = Find-CatalogModById (Load-EmbeddedCatalog) $manifest.mod_id
        if ($manifest.mod_id -ne 'all_dlls' -and ($null -eq $spec -or $spec.install_type -eq 'self_tool')) { throw 'Unknown backup mod' }
        foreach ($kind in @('game','profile')) {
            $root = if ($kind -eq 'game') { $gameRoot } else { $profileRoot }
            foreach ($rel in $manifest["created_${kind}_files"]) { Assert-RollbackTarget $Ctx $manifest $spec $root $kind $rel }
            foreach ($rel in $manifest["created_${kind}_dirs"]) { Assert-RollbackTarget $Ctx $manifest $spec $root $kind $rel -Directory }
        }
        foreach ($rec in $manifest.saved_files) {
            if ($rec.sha256 -notmatch '^[0-9a-f]{64}$' -or $rec.backup_rel_path -ne "files/$($rec.target_root)/$($rec.rel_path)") { throw 'Invalid backup path or SHA-256' }
            if ($rec.target_root -eq 'profile' -and (Test-IsProfileSavePath $rec.rel_path) -and -not $RestoreSaves) { continue }
            $root = if ($rec.target_root -eq 'profile') { $profileRoot } else { $gameRoot }
            Assert-RollbackTarget $Ctx $manifest $spec $root $rec.target_root $rec.rel_path $rec.sha256
            Assert-ModPath $backupDir $rec.backup_rel_path
        }
    } catch { $res.Message = $_.Exception.Message; return $res }

    # Phase 1: Integrity verify EVERY backup file BEFORE touching disk
    $filesToRestore = New-Object System.Collections.Generic.List[object]
    foreach ($rec in $manifest.saved_files) {
        if ($rec.target_root -eq 'profile' -and (Test-IsProfileSavePath $rec.rel_path) -and -not $RestoreSaves) {
            continue
        }
        $srcInBackup = Join-RelPath $backupDir $rec.backup_rel_path
        if (-not [System.IO.File]::Exists($srcInBackup)) {
            $res.Message = (Pick-Lang $Ctx.Lang 'Отсутствует файл в бэкапе: ' 'Missing file in backup: ') + $rec.backup_rel_path
            return $res
        }
        $actualHash = Get-FileSha256 $srcInBackup
        if ($rec.sha256 -ne '' -and $actualHash -ne $rec.sha256) {
            $res.Message = (Pick-Lang $Ctx.Lang 'Повреждён SHA-256 в бэкапе для: ' 'Corrupted backup SHA-256 for: ') + $rec.rel_path
            return $res
        }
        $filesToRestore.Add($rec)
    }

    if ($Ctx.DryRun) {
        $res.Success = $true
        $newTotal = @($manifest.created_game_files).Count + @($manifest.created_profile_files).Count
        $res.Message = Pick-Lang $Ctx.Lang `
            "[DRY-RUN] Откат ($($manifest.id)) восстановит $($filesToRestore.Count) файл(ов) и удалит $newTotal новых." `
            "[DRY-RUN] Rollback ($($manifest.id)) would restore $($filesToRestore.Count) file(s) and remove $newTotal newly created."
        return $res
    }

    # Phase 2: Byte-exact restore + post-restore SHA-256 verification
    foreach ($rec in $filesToRestore) {
        $baseRoot = if ($rec.target_root -eq 'profile') { $profileRoot } else { $gameRoot }
        if ([string]::IsNullOrEmpty($baseRoot)) { continue }
        $safeRel = ''
        if (-not (Test-SafeRelativePath $rec.rel_path ([ref]$safeRel))) {
            $res.Message = "Unsafe relative path in backup manifest: $($rec.rel_path)"
            return $res
        }
        $srcAbs = Join-RelPath $backupDir $rec.backup_rel_path
        $dstAbs = Join-RelPath $baseRoot $safeRel
        if ([IO.File]::Exists($dstAbs) -and (Get-FileSha256 $dstAbs) -eq $rec.sha256) { continue }
        Copy-FileAtomic -SrcPath $srcAbs -DstPath $dstAbs
        $restoredHash = Get-FileSha256 $dstAbs
        if ($rec.sha256 -ne '' -and $restoredHash -ne $rec.sha256) {
            $res.Message = (Pick-Lang $Ctx.Lang 'Ошибка проверки SHA-256 после восстановления: ' 'Post-restore SHA-256 verification failed: ') + $rec.rel_path
            return $res
        }
    }

    # Phase 3: Remove files and empty directories newly created by rolled-back operation
    $removedNew = 0
    foreach ($rel in $manifest.created_game_files) {
        $safeRel = ''
        if (-not (Test-SafeRelativePath $rel ([ref]$safeRel)) -or [string]::IsNullOrEmpty($gameRoot)) { continue }
        $p = Join-RelPath $gameRoot $safeRel
        if ([System.IO.File]::Exists($p)) { [System.IO.File]::Delete($p); $removedNew++ }
    }
    foreach ($rel in $manifest.created_profile_files) {
        $safeRel = ''
        if (-not (Test-SafeRelativePath $rel ([ref]$safeRel)) -or [string]::IsNullOrEmpty($profileRoot)) { continue }
        $p = Join-RelPath $profileRoot $safeRel
        if ([System.IO.File]::Exists($p)) { [System.IO.File]::Delete($p); $removedNew++ }
    }
    if (-not [string]::IsNullOrEmpty($gameRoot))    { Remove-EmptyDirsReverse -RootDir $gameRoot    -RelDirs $manifest.created_game_dirs }
    if (-not [string]::IsNullOrEmpty($profileRoot)) { Remove-EmptyDirsReverse -RootDir $profileRoot -RelDirs $manifest.created_profile_dirs }

    # Clear rolled-back state entry so Refresh re-evaluates honestly
    if ($manifest.mod_id -eq 'all_dlls') {
        foreach ($mid in @('mod_economy', 'dirt_radio', 'character_skins', 'fast_load')) {
            if ($Ctx.State.mods.ContainsKey($mid)) { $Ctx.State.mods.Remove($mid) }
        }
        try { Save-InstalledState -StateDir $Ctx.Paths.StateDir -State $Ctx.State } catch {}
    } elseif ($manifest.mod_id -ne '' -and $Ctx.State.mods.ContainsKey($manifest.mod_id)) {
        $Ctx.State.mods.Remove($manifest.mod_id)
        try { Save-InstalledState -StateDir $Ctx.Paths.StateDir -State $Ctx.State } catch {}
    }

    $res.Success = $true
    $res.BackupDir = $backupDir
    $res.Message = Pick-Lang $Ctx.Lang `
        "Откат выполнен ($($manifest.id)): восстановлено $($filesToRestore.Count) файл(ов), удалено новых: $removedNew." `
        "Rollback completed ($($manifest.id)): restored $($filesToRestore.Count) file(s), removed newly created: $removedNew."
    return $res
}

function Invoke-Diagnose {
    param($Ctx)
    Update-ValidatedPaths $Ctx.Paths
    $lang = $Ctx.Lang
    $issues = New-Object System.Collections.Generic.List[string]
    $brokenMods = New-Object System.Collections.Generic.List[string]

    Write-ColorLine '' 'Gray'
    Write-ColorLine '==============================================================================' 'Cyan'
    Write-ColorLine (Pick-Lang $lang '  ДИАГНОСТИКА ЗАПУСКА DIRT TOWN' '  DIRT TOWN LAUNCH DIAGNOSTICS') 'Cyan'
    Write-ColorLine '==============================================================================' 'Cyan'

    # 1. Game folder & data.pack
    if ($Ctx.Paths.GameDirValid) {
        $dp = if ($Ctx.Paths.HasDataPack) { 'dirttown.exe + data.pack' } else { 'dirttown.exe (data.pack MISSING!)' }
        $col = if ($Ctx.Paths.HasDataPack) { 'Green' } else { 'Yellow' }
        Write-ColorLine ("  [OK]   " + (Pick-Lang $lang 'Папка игры: ' 'Game dir:   ') + "$($Ctx.Paths.GameDir) [$dp]") $col
        if (-not $Ctx.Paths.HasDataPack) { $issues.Add('missing_datapack') }
    } else {
        Write-ColorLine ("  [ERR]  " + (Pick-Lang $lang 'Папка Dirt Town не найдена (нет dirttown.exe).' 'Dirt Town folder not found (missing dirttown.exe).')) 'Red'
        $issues.Add('missing_game_dir')
    }

    # 2. Branch staging5 check
    $br = $Ctx.Paths.BranchInfo
    if ($br.Found) {
        if ($br.IsStaging5) {
            Write-ColorLine ("  [OK]   " + (Pick-Lang $lang 'Ветка Steam: ' 'Steam branch: ') + "staging5 [OK] (build $($br.BuildId))") 'Green'
        } elseif ($br.PendingSwitch -and $br.UserBetaKey.Equals('staging5', [System.StringComparison]::OrdinalIgnoreCase)) {
            Write-ColorLine ("  [WARN] " + (Pick-Lang $lang 'Ветка Steam: ' 'Steam branch: ') + "$($br.EffectiveBranch) (build $($br.BuildId)) — " + (Pick-Lang $lang 'Steam выбрал staging5, но загрузка ещё не завершена!' 'Steam selected staging5, but download is not finished yet!')) 'Red'
            Write-ColorLine ("         " + (Pick-Lang $lang 'Сначала обновите/запустите Dirt Town в Steam, чтобы загрузка staging5 завершилась.' 'Launch/update Dirt Town in Steam first so staging5 finishes downloading.')) 'Yellow'
            $issues.Add('pending_staging5_switch')
        } else {
            Write-ColorLine ("  [WARN] " + (Pick-Lang $lang 'Ветка Steam: ' 'Steam branch: ') + "$($br.EffectiveBranch) (build $($br.BuildId)) — " + (Pick-Lang $lang 'НЕ staging5!' 'NOT staging5!')) 'Red'
            Write-ColorLine ("         " + (Pick-Lang $lang 'DLL-моды работают только на ветке staging5: Steam -> ПКМ по Dirt Town -> Свойства -> Бета-версии -> staging5.' "DLL mods require 'staging5': Steam -> Right-click Dirt Town -> Properties -> Betas -> staging5.")) 'Yellow'
            $issues.Add('non_staging5')
        }
    } else {
        Write-ColorLine ("  [WARN] " + (Pick-Lang $lang 'Ветка Steam: appmanifest_5275590.acf не найден (проверьте, что выбрана ветка staging5).' 'Steam branch: appmanifest_5275590.acf not found (verify staging5 is selected in Steam).')) 'Yellow'
    }

    # 3. Running processes
    $running = @(Get-RunningGameProcesses)
    if ($running.Count -eq 0) {
        Write-ColorLine ("  [OK]   " + (Pick-Lang $lang 'Процессы: dirttown.exe / DirtRadio.exe не запущены.' 'Processes: dirttown.exe / DirtRadio.exe not running.')) 'Green'
    } else {
        Write-ColorLine ("  [WARN] " + (Pick-Lang $lang 'Запущены процессы: ' 'Running processes: ') + ($running -join ', ')) 'Yellow'
        $issues.Add('process_running')
    }

    # 4. DLLs & Loader Checks
    Write-ColorLine '' 'Gray'
    Write-ColorLine (Pick-Lang $lang '  Проверка DLL-загрузчиков в папке игры:' '  Checking loader DLLs in game folder:') 'White'
    $dllSpecs = @(
        @{ File = 'VERSION.dll';            ModId = 'mod_economy' },
        @{ File = 'WINMM.dll';              ModId = 'dirt_radio' },
        @{ File = 'DirtRadio.exe';          ModId = 'dirt_radio' },
        @{ File = 'dxgi.dll';               ModId = 'character_skins' },
        @{ File = 'WinPixEventRuntime.dll'; ModId = 'fast_load' }
    )
    $winmmPresent = $false
    $radioExePresent = $false
    $dxgiPresent = $false

    foreach ($ds in $dllSpecs) {
        $abs = if ($Ctx.Paths.GameDirValid) { Join-RelPath $Ctx.Paths.GameDir $ds.File } else { '' }
        if ($abs -eq '' -or -not [System.IO.File]::Exists($abs)) {
            Write-ColorLine ("    - $($ds.File.PadRight(22)) : " + (Pick-Lang $lang 'отсутствует (ваниль)' 'absent (vanilla)')) 'DarkGray'
            continue
        }
        if ($ds.File -eq 'WINMM.dll')     { $winmmPresent = $true }
        if ($ds.File -eq 'DirtRadio.exe') { $radioExePresent = $true }
        if ($ds.File -eq 'dxgi.dll')      { $dxgiPresent = $true }

        $hash = Get-FileSha256 $abs
        $shortH = $hash.Substring(0, 12)
        $spec = Find-CatalogModById $Ctx.Catalog $ds.ModId
        $stateRec = if ($Ctx.State.mods.ContainsKey($ds.ModId)) { $Ctx.State.mods[$ds.ModId] } else { $null }
        $diagBInfo = Get-Prop $Ctx 'BundleInfo' $null
        $diagBHash = if ($null -ne $diagBInfo -and $diagBInfo.Valid -and -not $diagBInfo.HashConflict -and $diagBInfo.Mods.ContainsKey($ds.ModId)) { Get-ExpectedHash $diagBInfo.Mods[$ds.ModId].Sha256Sums $ds.File } else { '' }
        $isKnown = Test-IsKnownModFile -Spec $spec -RelPath $ds.File -GameFilePath $abs -GameHash $hash -GameNormHash '' -WsHash '' -WsNormHash '' -GhHash '' -StateRec $stateRec -IsTextConfig $false -BundleHash $diagBHash

        if ($ds.File -eq 'dxgi.dll' -and (Test-IsBrokenDxgiHash $hash)) {
            Write-ColorLine ("    - $($ds.File.PadRight(22)) : [ERR] " + (Pick-Lang $lang "УСТАРЕВШИЙ/ПРОБЛЕМНЫЙ v1.0.0 ($shortH...) — может ломать запуск! Обновите до v1.0.1+ с GitHub." "OUTDATED/BROKEN v1.0.0 ($shortH...) — may break launch! Update to v1.0.1+ from GitHub.")) 'Red'
            $issues.Add('broken_dxgi_v100')
            if (-not $brokenMods.Contains('character_skins')) { $brokenMods.Add('character_skins') }
        } elseif ($isKnown) {
            Write-ColorLine ("    - $($ds.File.PadRight(22)) : [OK]  " + (Pick-Lang $lang "мод druidqwerty ($($ds.ModId), SHA256 $shortH...)" "druidqwerty mod ($($ds.ModId), SHA256 $shortH...)")) 'Green'
        } else {
            Write-ColorLine ("    - $($ds.File.PadRight(22)) : [WARN] " + (Pick-Lang $lang "ЧУЖОЙ / НЕИЗВЕСТНЫЙ ФАЙЛ! (SHA256 $shortH...)" "FOREIGN / UNRECOGNIZED FILE! (SHA256 $shortH...)")) 'Red'
            $issues.Add("foreign_$($ds.File)")
        }
    }

    if ($winmmPresent -xor $radioExePresent) {
        Write-ColorLine ("  [WARN] " + (Pick-Lang $lang 'Нарушена пара Dirt Town Radio (WINMM.dll и DirtRadio.exe должны стоять вместе).' 'Broken Dirt Town Radio pair (WINMM.dll and DirtRadio.exe must be installed together).')) 'Yellow'
        $issues.Add('broken_radio_pair')
        if (-not $brokenMods.Contains('dirt_radio')) { $brokenMods.Add('dirt_radio') }
    }
    if ($dxgiPresent -and $Ctx.Paths.GameDirValid) {
        $skinFiles = @(Collect-RelativeFilesUnderDir $Ctx.Paths.GameDir 'character_skins')
        if ($skinFiles -notcontains 'character_skins/skins.toml' -or -not ($skinFiles -match '\.skin$')) {
            Write-ColorLine ("  [WARN] " + (Pick-Lang $lang 'dxgi.dll установлен, но в character_skins/ нет skins.toml или файлов .skin.' 'dxgi.dll is installed, but character_skins/ lacks skins.toml or .skin files.')) 'Yellow'
            $issues.Add('missing_skins_assets')
            if (-not $brokenMods.Contains('character_skins')) { $brokenMods.Add('character_skins') }
        }
    }

    # 5. G 350 d duplicate check
    $g350Spec = Find-CatalogModById $Ctx.Catalog 'g350d_pack'
    if ($null -ne $g350Spec) {
        $g350Eval = Invoke-EvaluateSingleMod $Ctx $g350Spec
        if ($g350Eval.LocalDuplicateWarning) {
            Write-ColorLine ("  [WARN] " + (Pick-Lang $lang 'Обнаружен дубль G 350 d: активен в Steam Workshop (3862313240) И есть локальная папка mods\dq_g350d_45.' 'Duplicate G 350 d detected: active in Steam Workshop (3862313240) AND local mods\dq_g350d_45 exists.')) 'Yellow'
            $issues.Add('duplicate_g350d')
        } else {
            Write-ColorLine ("  [OK]   " + (Pick-Lang $lang 'Дубликат mods\dq_g350d_45: не обнаружен.' 'Duplicate mods\dq_g350d_45: none detected.')) 'Green'
        }
    }

    # 6. .NET 8 & WebView2
    $dnVer = ''; $wvVer = ''
    $hasDn = Test-DotNet8DesktopRuntime ([ref]$dnVer)
    $hasWv = Test-WebView2Runtime ([ref]$wvVer)
    if ($hasDn) {
        Write-ColorLine ("  [OK]   .NET 8 Desktop Runtime x64: $dnVer") 'Green'
    } else {
        Write-ColorLine ("  [WARN] .NET 8 Desktop Runtime x64: " + (Pick-Lang $lang 'не найден (нужен для Dirt Town Radio)' 'not found (needed for Dirt Town Radio)')) 'Yellow'
    }
    if ($hasWv) {
        Write-ColorLine ("  [OK]   Microsoft Edge WebView2:    $wvVer") 'Green'
    } else {
        Write-ColorLine ("  [WARN] Microsoft Edge WebView2:    " + (Pick-Lang $lang 'не найден (нужен для Dirt Town Radio)' 'not found (needed for Dirt Town Radio)')) 'Yellow'
    }

    Write-ColorLine '' 'Gray'
    if ($issues.Count -eq 0) {
        Write-ColorLine (Pick-Lang $lang '  ИТОГ: Критических проблем запуска не обнаружено.' '  SUMMARY: No critical launch issues detected.') 'Green'
    } else {
        Write-ColorLine (Pick-Lang $lang "  ИТОГ: Обнаружено проблем: $($issues.Count). Используйте Safe Clean, обновление с GitHub или откат." "  SUMMARY: Detected $($issues.Count) issue(s). Use Safe Clean, GitHub update, or Rollback.") 'Yellow'
    }
    Write-ColorLine '==============================================================================' 'Cyan'

    return @{ Issues = [string[]]$issues.ToArray(); BrokenMods = [string[]]$brokenMods.ToArray() }
}

function Invoke-RepairClean {
    param($Ctx, [bool]$Interactive = $false)
    $res = @{ Success = $false; Skipped = $false; RemovedCount = 0; SkippedForeign = @(); Message = ''; BackupDir = '' }

    if (-not $Ctx.DryRun -and -not $Ctx.SkipProcessCheck) {
        $running = @(Get-RunningGameProcesses)
        if ($running.Count -gt 0) {
            $res.Message = (Pick-Lang $Ctx.Lang 'Закройте запущенные процессы перед очисткой: ' 'Close running processes before repair clean: ') + ($running -join ', ')
            return $res
        }
    }

    Update-ValidatedPaths $Ctx.Paths
    if (-not $Ctx.Paths.GameDirValid) {
        $res.Message = Pick-Lang $Ctx.Lang 'Папка Dirt Town (с dirttown.exe) не найдена.' 'Dirt Town folder (containing dirttown.exe) not found.'
        return $res
    }

    $targets = @(
        @{ File = 'VERSION.dll';            ModId = 'mod_economy' },
        @{ File = 'WINMM.dll';              ModId = 'dirt_radio' },
        @{ File = 'DirtRadio.exe';          ModId = 'dirt_radio' },
        @{ File = 'dxgi.dll';               ModId = 'character_skins' },
        @{ File = 'WinPixEventRuntime.dll'; ModId = 'fast_load' }
    )

    $toRemove = New-Object System.Collections.Generic.List[object]
    $skippedForeign = New-Object System.Collections.Generic.List[string]

    foreach ($t in $targets) {
        $abs = Join-RelPath $Ctx.Paths.GameDir $t.File
        if (-not [System.IO.File]::Exists($abs)) { continue }
        $hash = Get-FileSha256 $abs
        $spec = Find-CatalogModById $Ctx.Catalog $t.ModId
        $stateRec = if ($Ctx.State.mods.ContainsKey($t.ModId)) { $Ctx.State.mods[$t.ModId] } else { $null }
        $cleanBInfo = Get-Prop $Ctx 'BundleInfo' $null
        $cleanBHash = if ($null -ne $cleanBInfo -and $cleanBInfo.Valid -and -not $cleanBInfo.HashConflict -and $cleanBInfo.Mods.ContainsKey($t.ModId)) { Get-ExpectedHash $cleanBInfo.Mods[$t.ModId].Sha256Sums $t.File } else { '' }
        $isKnown = Test-IsKnownModFile -Spec $spec -RelPath $t.File -GameFilePath $abs -GameHash $hash -GameNormHash '' -WsHash '' -WsNormHash '' -GhHash '' -StateRec $stateRec -IsTextConfig $false -BundleHash $cleanBHash

        if (-not $isKnown -and -not $Ctx.AllowForeign) {
            if ($Interactive) {
                if (-not (Read-MenuConfirmYes (Pick-Lang $Ctx.Lang "  Обнаружен чужой файл $($t.File). Убрать его тоже (с бэкапом)? [y/N]" "  Foreign file $($t.File) detected. Remove it too (with backup)? [y/N]"))) {
                    $skippedForeign.Add($t.File)
                    continue
                }
            } else {
                $skippedForeign.Add($t.File)
                continue
            }
        }
        $toRemove.Add(@{ TargetRoot = 'game'; RelPath = $t.File; AbsPath = $abs })
    }

    $res.SkippedForeign = [string[]]$skippedForeign.ToArray()

    if ($toRemove.Count -eq 0) {
        $res.Success = $true; $res.Skipped = $true
        $extra = if ($skippedForeign.Count -gt 0) {
            Pick-Lang $Ctx.Lang (" (пропущены чужие файлы: " + ($skippedForeign -join ', ') + ")") (" (skipped foreign files: " + ($skippedForeign -join ', ') + ")")
        } else { '' }
        $res.Message = (Pick-Lang $Ctx.Lang 'Распознанных DLL-модов автора нет' 'No recognized author mod DLLs found') + $extra + '.'
        return $res
    }

    if ($Ctx.DryRun) {
        $res.Success = $true
        $names = ($toRemove | ForEach-Object { $_.RelPath }) -join ', '
        $res.Message = Pick-Lang $Ctx.Lang "[DRY-RUN] Safe Clean создаст бэкап и удалит: $names." "[DRY-RUN] Safe Clean would backup and remove: $names."
        return $res
    }

    # Create full backup before cleaning
    $backupDir = New-BackupDirectory -StateDir $Ctx.Paths.StateDir -Action 'repair_clean' -ModId 'all_dlls'
    $manifest = @{
        id                    = [System.IO.Path]::GetFileName($backupDir)
        timestamp             = Format-UnixTime (Get-CurrentUnixTime)
        action                = 'repair_clean'
        mod_id                = 'all_dlls'
        game_dir              = $Ctx.Paths.GameDir
        profile_dir           = $Ctx.Paths.ProfileDir
        includes_saves        = $false
        saved_files           = (New-Object System.Collections.Generic.List[object])
        created_game_files    = (New-Object System.Collections.Generic.List[string])
        created_game_dirs     = (New-Object System.Collections.Generic.List[string])
        created_profile_files = (New-Object System.Collections.Generic.List[string])
        created_profile_dirs  = (New-Object System.Collections.Generic.List[string])
    }

    if ($Ctx.BackupSaves -and $Ctx.Paths.ProfileDirValid) {
        Backup-ProfileSaves -ProfileDir $Ctx.Paths.ProfileDir -BackupDir $backupDir -Manifest $manifest
    }
    foreach ($item in $toRemove) {
        Backup-SingleFile -SrcFile $item.AbsPath -TargetRoot 'game' -RelPath $item.RelPath -BackupDir $backupDir -Manifest $manifest
    }
    Save-BackupManifest -BackupDir $backupDir -Manifest $manifest
    $res.BackupDir = $backupDir

    try {
        foreach ($item in $toRemove) {
            if ([System.IO.File]::Exists($item.AbsPath)) {
                [System.IO.File]::Delete($item.AbsPath)
            }
        }
    } catch {
        $delErr = $_.Exception.Message
        $res.Message = $delErr + ' | ' + (Invoke-AutoRollback $Ctx $backupDir)
        return $res
    }

    foreach ($mid in @('mod_economy', 'dirt_radio', 'character_skins', 'fast_load')) {
        if ($Ctx.State.mods.ContainsKey($mid)) { $Ctx.State.mods.Remove($mid) }
    }
    try { Save-InstalledState -StateDir $Ctx.Paths.StateDir -State $Ctx.State } catch {}

    $res.Success = $true
    $res.RemovedCount = $toRemove.Count
    $removedNames = ($toRemove | ForEach-Object { $_.RelPath }) -join ', '
    $res.Message = Pick-Lang $Ctx.Lang `
        "Safe Clean завершён! Удалено ($($toRemove.Count)): $removedNames. Личные конфиги и mods\dq_g350d_45 не тронуты. Бэкап: $($manifest.id)" `
        "Safe Clean completed! Removed ($($toRemove.Count)): $removedNames. Personal configs & mods\dq_g350d_45 preserved. Backup: $($manifest.id)"
    if ($skippedForeign.Count) {
        $res.Message += (Pick-Lang $Ctx.Lang ' Пропущены чужие файлы: ' ' Skipped foreign files: ') + ($skippedForeign -join ', ')
    }
    return $res
}

# ==============================================================================
# 11. Display & Interactive Menu (RU / EN)
# ==============================================================================

function Show-StatusDashboard {
    param($Ctx, [switch]$ClearScreen)
    if ($ClearScreen) { try { Clear-Host } catch {} }
    $lang = $Ctx.Lang
    $br   = $Ctx.Paths.BranchInfo

    Write-ColorLine '==============================================================================' 'Cyan'
    Write-ColorLine ("  Dirt Town Mod Installer v$($script:AppVersion) ($($script:AuthorName)) | AppID $($script:DirtTownAppIdStr)") 'Cyan'
    Write-ColorLine (Pick-Lang $lang '  Строго только моды druidqwerty | Прямой читаемый .bat без .exe' '  Strictly druidqwerty mods only | Plain-text .bat with zero .exe binaries') 'DarkCyan'
    Write-ColorLine '==============================================================================' 'Cyan'

    $gameStr = if ($Ctx.Paths.GameDirValid) { $Ctx.Paths.GameDir } else { Pick-Lang $lang '<НЕ НАЙДЕНА>' '<NOT FOUND>' }
    $wsStr   = if ($Ctx.Paths.WorkshopDirValid) { $Ctx.Paths.WorkshopDir } else { Pick-Lang $lang '<не найдена>' '<not found>' }
    $profStr = if ($Ctx.Paths.ProfileDirValid) { $Ctx.Paths.ProfileDir } else { Pick-Lang $lang '<не найдена>' '<not found>' }
    $srcStr  = if ($Ctx.Source -eq 'bundle') {
        $dashBInfo = Get-Prop $Ctx 'BundleInfo' $null
        $pv = if ($null -ne $dashBInfo -and $dashBInfo.PackVersion -ne '') { $dashBInfo.PackVersion } else { 'local' }
        Pick-Lang $lang "Локальный архив (Pack $pv, оффлайн)" "Local Bundle Archive (Pack $pv, offline)"
    } elseif ($Ctx.Source -eq 'github') {
        'GitHub Releases'
    } else {
        Pick-Lang $lang 'Локальный Steam Workshop' 'Local Steam Workshop'
    }
    $bakStr  = if ($Ctx.BackupSaves) { Pick-Lang $lang 'ВКЛ' 'ON' } else { Pick-Lang $lang 'ВЫКЛ' 'OFF' }

    $gameColor = if ($Ctx.Paths.GameDirValid) { 'Gray' } else { 'Red' }
    Write-ColorLine ("  " + (Pick-Lang $lang 'Игра:     ' 'Game:     ') + $gameStr) $gameColor
    if ($br.Found -and $br.IsStaging5) {
        Write-ColorLine ("  " + (Pick-Lang $lang 'Ветка:    ' 'Branch:   ') + "staging5 [OK] (build $($br.BuildId))") 'Green'
    } elseif ($br.Found -and $br.PendingSwitch -and $br.UserBetaKey.Equals('staging5', [System.StringComparison]::OrdinalIgnoreCase)) {
        Write-ColorLine ("  " + (Pick-Lang $lang 'Ветка:    ' 'Branch:   ') + "$($br.EffectiveBranch) [WARNING: " + (Pick-Lang $lang 'Steam выбрал staging5, но загрузка ещё не завершена!' 'Steam selected staging5, but download is not finished yet!') + "] (build $($br.BuildId))") 'Red'
        Write-ColorLine ("            " + (Pick-Lang $lang 'Сначала обновите/запустите Dirt Town в Steam!' 'Launch/update Dirt Town in Steam first!')) 'Yellow'
    } elseif ($br.Found) {
        Write-ColorLine ("  " + (Pick-Lang $lang 'Ветка:    ' 'Branch:   ') + "$($br.EffectiveBranch) [WARNING: " + (Pick-Lang $lang 'НУЖНА ВЕТКА staging5 ДЛЯ DLL-МОДОВ!' "DLL MODS REQUIRE 'staging5'!") + "] (build $($br.BuildId))") 'Red'
        Write-ColorLine ("            " + (Pick-Lang $lang 'Steam -> ПКМ по Dirt Town -> Свойства -> Бета-версии -> staging5' "Steam -> Right-click Dirt Town -> Properties -> Betas -> staging5")) 'Yellow'
    } else {
        Write-ColorLine ("  " + (Pick-Lang $lang 'Ветка:    ' 'Branch:   ') + (Pick-Lang $lang 'неизвестно (appmanifest_5275590.acf не найден; для DLL-модов нужна staging5)' 'unknown (appmanifest_5275590.acf not found; DLL mods require staging5)')) 'Yellow'
    }
    Write-ColorLine ("  " + (Pick-Lang $lang 'Workshop: ' 'Workshop: ') + $wsStr) 'DarkGray'
    Write-ColorLine ("  " + (Pick-Lang $lang 'Сейвы:    ' 'Saves:    ') + "$profStr  |  " + (Pick-Lang $lang "Бэкап сейвов: $bakStr" "Save backup: $bakStr")) 'DarkGray'
    Write-ColorLine ("  " + (Pick-Lang $lang 'Источник: ' 'Source:   ') + $srcStr + $(if ($Ctx.Offline) { '  [OFFLINE]' } else { '' })) 'White'
    if ($Ctx.Source -eq 'workshop') {
        Write-ColorLine ("            " + (Pick-Lang $lang 'DLL-моды (Mod Economy, Dirt Town Radio, Character Skins, Fast Load) в Workshop — guide-only; установка с GitHub Releases.' 'DLL mods (Mod Economy, Dirt Town Radio, Character Skins, Fast Load) on Workshop are guide-only; install from GitHub Releases.')) 'DarkYellow'
    }
    Write-ColorLine '------------------------------------------------------------------------------' 'DarkCyan'

    $idx = 0
    foreach ($ev in $Ctx.Evals) {
        $spec = $ev.Spec
        $name = Pick-Lang $lang $spec.name_ru $spec.name_en
        $stText = Format-ModStatusText $ev.Status $lang
        $color = switch ($ev.Status) {
            'InstalledUpToDate'           { 'Green' }
            'ManagedBySteam'              { 'Green' }
            'InstalledLocal'              { 'Green' }
            'SelfUpToDate'                { 'DarkGreen' }
            'UpdateAvailable'             { 'Yellow' }
            'SelfUpdateAvailable'         { 'Yellow' }
            'InstalledStaleWorkshopCache' { 'Yellow' }
            'ReadyToInstall'              { 'Cyan' }
            'ConflictForeign'             { 'Red' }
            default                       { 'Gray' }
        }
        if ($ev.HasBrokenDxgi) { $color = 'Red' }

        if ($spec.install_type -eq 'self_tool') {
            Write-ColorLine ("  [*] $name : $stText  ($($ev.InGameVersionLabel) / $($ev.AvailableVersionLabel))") $color
        } elseif ($spec.install_type -eq 'discovered_remote') {
            Write-ColorLine ("  [+] $name ($($spec.workshop_id)) : $stText") 'Magenta'
        } else {
            $idx++
            Write-ColorLine ("  [$idx] $name  [$($spec.id)]") 'White'
            Write-ColorLine ("      " + (Pick-Lang $lang 'Статус: ' 'Status: ') + $stText + "  |  " + (Pick-Lang $lang 'В игре: ' 'In game: ') + $ev.InGameVersionLabel + "  |  " + (Pick-Lang $lang 'Доступно: ' 'Available: ') + "$($ev.AvailableVersionLabel) ($($ev.WorkshopLabel))") $color
        }
        foreach ($w in $ev.Warnings) {
            Write-ColorLine "      ! $w" 'Yellow'
        }
    }
    Write-ColorLine '------------------------------------------------------------------------------' 'DarkCyan'
}

function Get-ManageableEvals {
    param($Ctx)
    $list = New-Object System.Collections.Generic.List[object]
    foreach ($ev in $Ctx.Evals) {
        if ($ev.Spec.install_type -ne 'self_tool' -and $ev.Spec.install_type -ne 'discovered_remote') {
            $list.Add($ev)
        }
    }
    return [object[]]$list.ToArray()
}

function Read-MenuLine {
    param([string]$Prompt)
    try {
        if ([Console]::IsInputRedirected) {
            Write-Host ($Prompt + ': ') -NoNewline
            return [Console]::In.ReadLine()
        }
    } catch {}
    return (Read-Host $Prompt)
}

function Read-MenuConfirmYes {
    param([string]$Prompt)
    $raw = Read-MenuLine $Prompt
    if ($null -eq $raw) { return $false }
    return ($raw.Trim() -match '^(y|yes|д|да)$')
}

function Wait-KeyContinue {
    param([string]$Lang)
    try {
        if ([Console]::IsInputRedirected) { return }
    } catch {}
    Write-Host ''
    [void](Read-MenuLine (Pick-Lang $Lang 'Нажмите Enter для продолжения...' 'Press Enter to continue...'))
}

function Start-InteractiveMenu {
    param($Ctx)
    [void](Invoke-RefreshAll $Ctx)

    while ($true) {
        Show-StatusDashboard $Ctx -ClearScreen
        $lang = $Ctx.Lang
        Write-ColorLine (Pick-Lang $lang '  [1] Установить / Обновить мод (выбрать 1..5 или A для всех)' '  [1] Install / Update mod (choose 1..5 or A for all)') 'White'
        Write-ColorLine (Pick-Lang $lang '  [2] Удалить мод'                                             '  [2] Uninstall mod') 'White'
        Write-ColorLine (Pick-Lang $lang '  [3] Диагностика и починка запуска (Safe Clean / Фикс DLL)' '  [3] Diagnose & Repair game launch (Safe Clean / DLL Fix)') 'Yellow'
        Write-ColorLine (Pick-Lang $lang '  [4] Откат из резервной копии (Rollback)'                    '  [4] Rollback from backup') 'White'
        $menuBInfo = Get-Prop $Ctx 'BundleInfo' $null
        $srcMenuLabel = if ($null -ne $menuBInfo -and $menuBInfo.Valid) {
            Pick-Lang $lang '  [5] Сменить источник (Локальный архив / GitHub Releases / Steam Workshop)' '  [5] Switch source (Local Bundle / GitHub Releases / Steam Workshop)'
        } else {
            Pick-Lang $lang '  [5] Сменить источник (GitHub Releases / Steam Workshop)' '  [5] Switch source (GitHub Releases / Steam Workshop)'
        }
        Write-ColorLine $srcMenuLabel 'White'
        Write-ColorLine (Pick-Lang $lang '  [6] Настройки путей и бэкапа сейвов'                        '  [6] Configure paths & save backup toggle') 'White'
        Write-ColorLine (Pick-Lang $lang '  [7] Открыть страницы модов автора (GitHub / Steam)'         '  [7] Open author mod pages (GitHub / Steam)') 'White'
        Write-ColorLine (Pick-Lang $lang '  [8] Обновить статус'                                        '  [8] Refresh status') 'Gray'
        Write-ColorLine (Pick-Lang $lang '  [L] Язык / Language (RU <-> EN)'                            '  [L] Language / Язык (EN <-> RU)') 'Gray'
        Write-ColorLine (Pick-Lang $lang '  [0] Выход'                                                  '  [0] Exit') 'Gray'
        Write-Host ''

        $rawChoice = Read-MenuLine (Pick-Lang $lang 'Выберите пункт' 'Select option')
        if ($null -eq $rawChoice) { return 0 }
        $choice = $rawChoice.Trim()
        switch ($choice.ToUpperInvariant()) {
            '1' {
                $mods = @(Get-ManageableEvals $Ctx)
                Write-Host ''
                for ($i = 0; $i -lt $mods.Count; $i++) {
                    $m = $mods[$i].Spec
                    Write-ColorLine ("  [$($i+1)] $(Pick-Lang $lang $m.name_ru $m.name_en) [$($m.id)] — $(Format-ModStatusText $mods[$i].Status $lang)") 'White'
                }
                Write-ColorLine (Pick-Lang $lang '  [A] Установить/обновить ВСЕ выбранные моды по очереди' '  [A] Install/update ALL mods one by one') 'Cyan'
                Write-ColorLine (Pick-Lang $lang '  [0] Назад' '  [0] Back') 'DarkGray'
                $rawPick = Read-MenuLine (Pick-Lang $lang 'Номер мода (1..5, A или 0)' 'Mod number (1..5, A, or 0)')
                if ($null -eq $rawPick) { return 0 }
                $pick = $rawPick.Trim().ToUpperInvariant()
                if ($pick -eq '0' -or $pick -eq '') { continue }
                if ($pick -eq 'A') {
                    $rawConf = Read-MenuLine (Pick-Lang $lang 'Подтвердите установку/обновление всех модов [y/N]' 'Confirm install/update of all mods [y/N]')
                    if ($null -eq $rawConf) { return 0 }
                    if ($rawConf.Trim() -match '^(y|yes|д|да)$') {
                        if (-not (Test-BundleBatch $Ctx $mods)) { Wait-KeyContinue $lang; continue }
                        foreach ($me in $mods) {
                            if ($me.Spec.install_type -eq 'native_workshop_mod' -and $me.Status -eq 'ManagedBySteam' -and -not $Ctx.ForceLocalNative) {
                                $mt = Pick-Lang $lang $me.Spec.name_ru $me.Spec.name_en
                                Write-ColorLine ("  -> [$($me.Spec.id)] " + (Pick-Lang $lang "$mt уже подключён через Steam Workshop — пропущено." "$mt is already managed by Steam Workshop — skipped.")) 'DarkCyan'
                                continue
                            }
                            $r = Invoke-InstallOrUpdateMod -Ctx $Ctx -ModId $me.Spec.id -Interactive $true
                            $rc = if ($r.Success) { 'Green' } else { 'Red' }
                            Write-ColorLine ("  -> " + $r.Message) $rc
                            if (-not $r.Success -and $Ctx.Source -eq 'bundle') { break }
                        }
                        [void](Invoke-RefreshAll $Ctx -Quiet)
                        Wait-KeyContinue $lang
                    }
                } elseif ($pick -match '^\d+$') {
                    $n = [int]$pick
                    if ($n -ge 1 -and $n -le $mods.Count) {
                        $r = Invoke-InstallOrUpdateMod -Ctx $Ctx -ModId $mods[$n - 1].Spec.id -Interactive $true
                        $rc = if ($r.Success) { 'Green' } else { 'Red' }
                        Write-ColorLine ("  -> " + $r.Message) $rc
                        [void](Invoke-RefreshAll $Ctx -Quiet)
                        Wait-KeyContinue $lang
                    }
                }
            }
            '2' {
                $mods = @(Get-ManageableEvals $Ctx)
                Write-Host ''
                for ($i = 0; $i -lt $mods.Count; $i++) {
                    $m = $mods[$i].Spec
                    Write-ColorLine ("  [$($i+1)] $(Pick-Lang $lang $m.name_ru $m.name_en) [$($m.id)]") 'White'
                }
                Write-ColorLine (Pick-Lang $lang '  [0] Назад' '  [0] Back') 'DarkGray'
                $rawPick = Read-MenuLine (Pick-Lang $lang 'Какой мод удалить (1..5 или 0)' 'Which mod to uninstall (1..5 or 0)')
                if ($null -eq $rawPick) { return 0 }
                $pick = $rawPick.Trim()
                if ($pick -match '^\d+$') {
                    $n = [int]$pick
                    if ($n -ge 1 -and $n -le $mods.Count) {
                        $r = Invoke-UninstallMod -Ctx $Ctx -ModId $mods[$n - 1].Spec.id -Interactive $true
                        $rc = if ($r.Success) { 'Green' } else { 'Red' }
                        Write-ColorLine ("  -> " + $r.Message) $rc
                        [void](Invoke-RefreshAll $Ctx -Quiet)
                        Wait-KeyContinue $lang
                    }
                }
            }
            '3' {
                $diag = Invoke-Diagnose $Ctx
                Write-Host ''
                Write-ColorLine (Pick-Lang $lang '  [A] Safe Clean — бэкап + убрать распознанные загрузчики автора' '  [A] Safe Clean — backup + remove recognized author loaders') 'Yellow'
                $repairBLabel = if ($Ctx.Source -eq 'bundle') {
                    Pick-Lang $lang '  [B] Обновить проблемные/устаревшие моды из локального архива' '  [B] Update broken/outdated mods from Local Bundle'
                } else {
                    Pick-Lang $lang '  [B] Обновить проблемные/устаревшие моды с GitHub Releases' '  [B] Update broken/outdated mods from GitHub Releases'
                }
                Write-ColorLine $repairBLabel 'Cyan'
                Write-ColorLine (Pick-Lang $lang '  [C] Откатить последний бэкап'                                             '  [C] Rollback last backup') 'White'
                Write-ColorLine (Pick-Lang $lang '  [0] Назад'                                                                '  [0] Back') 'DarkGray'
                $rawSub = Read-MenuLine (Pick-Lang $lang 'Действие [A/B/C/0]' 'Action [A/B/C/0]')
                if ($null -eq $rawSub) { return 0 }
                $sub = $rawSub.Trim().ToUpperInvariant()
                if ($sub -eq 'A') {
                    $rawConf = Read-MenuLine (Pick-Lang $lang 'Выполнить Safe Clean (бэкап создастся автоматически)? [y/N]' 'Run Safe Clean (automatic backup will be created)? [y/N]')
                    if ($null -eq $rawConf) { return 0 }
                    if ($rawConf.Trim() -match '^(y|yes|д|да)$') {
                        $r = Invoke-RepairClean -Ctx $Ctx -Interactive $true
                        $rc = if ($r.Success) { 'Green' } else { 'Red' }
                        Write-ColorLine ("  -> " + $r.Message) $rc
                        [void](Invoke-RefreshAll $Ctx -Quiet)
                        Wait-KeyContinue $lang
                    }
                } elseif ($sub -eq 'B') {
                    $prevSrc = $Ctx.Source
                    if (-not ($Ctx.Source -eq 'bundle')) {
                        $Ctx.Source = 'github'
                    }
                    $toFix = New-Object System.Collections.Generic.List[string]
                    foreach ($bm in $diag.BrokenMods) { if (-not $toFix.Contains($bm)) { $toFix.Add($bm) } }
                    foreach ($ev in (Get-ManageableEvals $Ctx)) {
                        if ($ev.InstalledInGame -and ($ev.Status -eq 'UpdateAvailable' -or $ev.HasBrokenDxgi)) {
                            if (-not $toFix.Contains($ev.Spec.id)) { $toFix.Add($ev.Spec.id) }
                        }
                    }
                    if ($toFix.Count -eq 0) {
                        Write-ColorLine (Pick-Lang $lang '  Не найдено проблемных или устаревших установленных модов.' '  No broken or outdated installed mods found.') 'Green'
                    } else {
                        $selected = @(Get-ManageableEvals $Ctx | Where-Object { $toFix.Contains($_.Spec.id) })
                        if (-not (Test-BundleBatch $Ctx $selected)) { Wait-KeyContinue $lang; continue }
                        foreach ($mid in $toFix) {
                            $r = Invoke-InstallOrUpdateMod -Ctx $Ctx -ModId $mid -Interactive $true
                            $rc = if ($r.Success) { 'Green' } else { 'Red' }
                            Write-ColorLine ("  -> " + $r.Message) $rc
                            if (-not $r.Success -and $Ctx.Source -eq 'bundle') { break }
                        }
                    }
                    $Ctx.Source = $prevSrc
                    [void](Invoke-RefreshAll $Ctx -Quiet)
                    Wait-KeyContinue $lang
                } elseif ($sub -eq 'C') {
                    $baks = @(Get-BackupList $Ctx.Paths.StateDir)
                    if ($baks.Count -eq 0) {
                        Write-ColorLine (Pick-Lang $lang '  Резервные копии не найдены.' '  No backups found.') 'Yellow'
                    } else {
                        $latest = $baks[0]
                        Write-ColorLine ("  " + (Pick-Lang $lang 'Последний бэкап: ' 'Latest backup: ') + "$($latest.id) ($($latest.action) / $($latest.mod_id))") 'Cyan'
                        $rs = $false
                        if ($latest.includes_saves) {
                            $rawSa = Read-MenuLine (Pick-Lang $lang '  Восстановить также сейвы (saves/player)? [y/N]' '  Also restore saves (saves/player)? [y/N]')
                            if ($null -eq $rawSa) { return 0 }
                            if ($rawSa.Trim() -match '^(y|yes|д|да)$') { $rs = $true }
                        }
                        $r = Invoke-RollbackBackup -Ctx $Ctx -BackupRef $latest.backup_dir -RestoreSaves $rs
                        $rc = if ($r.Success) { 'Green' } else { 'Red' }
                        Write-ColorLine ("  -> " + $r.Message) $rc
                        [void](Invoke-RefreshAll $Ctx -Quiet)
                    }
                    Wait-KeyContinue $lang
                }
            }
            '4' {
                $baks = @(Get-BackupList $Ctx.Paths.StateDir)
                Write-Host ''
                if ($baks.Count -eq 0) {
                    Write-ColorLine (Pick-Lang $lang '  Резервные копии пока отсутствуют.' '  No backups found yet.') 'Yellow'
                    Wait-KeyContinue $lang
                    continue
                }
                for ($i = 0; $i -lt $baks.Count; $i++) {
                    $b = $baks[$i]
                    $sv = if ($b.includes_saves) { Pick-Lang $lang '+сейвы' '+saves' } else { '' }
                    Write-ColorLine ("  [$($i+1)] $($b.id)  | $($b.action) ($($b.mod_id)) | files=$($b.saved_files.Count) $sv") 'White'
                }
                Write-ColorLine (Pick-Lang $lang '  [0] Назад' '  [0] Back') 'DarkGray'
                $rawPick = Read-MenuLine (Pick-Lang $lang 'Выберите бэкап для отката' 'Choose backup to roll back')
                if ($null -eq $rawPick) { return 0 }
                $pick = $rawPick.Trim()
                if ($pick -match '^\d+$') {
                    $n = [int]$pick
                    if ($n -ge 1 -and $n -le $baks.Count) {
                        $b = $baks[$n - 1]
                        $rs = $false
                        if ($b.includes_saves) {
                            $rawSa = Read-MenuLine (Pick-Lang $lang '  Восстановить также сейвы (saves/player)? [y/N]' '  Also restore saves (saves/player)? [y/N]')
                            if ($null -eq $rawSa) { return 0 }
                            if ($rawSa.Trim() -match '^(y|yes|д|да)$') { $rs = $true }
                        }
                        $r = Invoke-RollbackBackup -Ctx $Ctx -BackupRef $b.backup_dir -RestoreSaves $rs
                        $rc = if ($r.Success) { 'Green' } else { 'Red' }
                        Write-ColorLine ("  -> " + $r.Message) $rc
                        [void](Invoke-RefreshAll $Ctx -Quiet)
                        Wait-KeyContinue $lang
                    }
                }
            }
            '5' {
                $cycBInfo = Get-Prop $Ctx 'BundleInfo' $null
                if ($null -ne $cycBInfo -and $cycBInfo.Valid) {
                    $Ctx.Source = switch ($Ctx.Source) {
                        'bundle' { 'github' }
                        'github' { 'workshop' }
                        default  { 'bundle' }
                    }
                } else {
                    $Ctx.Source = if ($Ctx.Source -eq 'github') { 'workshop' } else { 'github' }
                }
                if ($Ctx.Source -eq 'github' -or $Ctx.Source -eq 'workshop') {
                    $Ctx.Config.source = $Ctx.Source
                    try { Save-AppConfig -StateDir $Ctx.Paths.StateDir -Config $Ctx.Config } catch {}
                }
                if ($Ctx.Source -eq 'workshop') {
                    Write-ColorLine (Pick-Lang $lang `
                        '  [i] Подсказка: DLL-моды (Mod Economy, Dirt Town Radio, Character Skins, Fast Load) в Steam Workshop работают как guide-only (только гайд) и устанавливаются с GitHub Releases.' `
                        '  [i] Note: DLL mods (Mod Economy, Dirt Town Radio, Character Skins, Fast Load) on Steam Workshop are guide-only and are installed from GitHub Releases.') 'Yellow'
                    Wait-KeyContinue $lang
                }
                [void](Invoke-RefreshAll $Ctx -Quiet)
            }
            '6' {
                Write-Host ''
                Write-ColorLine (Pick-Lang $lang '  [1] Указать папку Dirt Town вручную' '  [1] Set Dirt Town game folder manually') 'White'
                Write-ColorLine (Pick-Lang $lang '  [2] Указать папку Workshop (5275590) вручную' '  [2] Set Steam Workshop (5275590) folder manually') 'White'
                Write-ColorLine (Pick-Lang $lang '  [3] Указать папку профиля/сейвов вручную' '  [3] Set Profile/Saves folder manually') 'White'
                Write-ColorLine (Pick-Lang $lang "  [4] Переключить бэкап сейвов (сейчас: $(if($Ctx.BackupSaves){'ВКЛ'}else{'ВЫКЛ'}))" "  [4] Toggle save backup (currently: $(if($Ctx.BackupSaves){'ON'}else{'OFF'}))") 'White'
                Write-ColorLine (Pick-Lang $lang '  [5] Сбросить пути на автоопределение' '  [5] Reset paths to auto-detect') 'Yellow'
                Write-ColorLine (Pick-Lang $lang '  [0] Назад' '  [0] Back') 'DarkGray'
                $rawSp = Read-MenuLine (Pick-Lang $lang 'Пункт' 'Option')
                if ($null -eq $rawSp) { return 0 }
                $sp = $rawSp.Trim()
                if ($sp -eq '1') {
                    $rawP = Read-MenuLine (Pick-Lang $lang 'Путь к папке с dirttown.exe' 'Path to folder containing dirttown.exe')
                    if ($null -eq $rawP) { return 0 }
                    $p = $rawP.Trim().Trim('"')
                    if ($p -ne '') { $Ctx.Paths.GameDir = $p; $Ctx.Config.game_dir = $p }
                } elseif ($sp -eq '2') {
                    $rawP = Read-MenuLine (Pick-Lang $lang 'Путь к ...\workshop\content\5275590' 'Path to ...\workshop\content\5275590')
                    if ($null -eq $rawP) { return 0 }
                    $p = $rawP.Trim().Trim('"')
                    if ($p -ne '') { $Ctx.Paths.WorkshopDir = $p; $Ctx.Config.workshop_dir = $p }
                } elseif ($sp -eq '3') {
                    $rawP = Read-MenuLine (Pick-Lang $lang 'Путь к %APPDATA%\Dirt Town\<id>' 'Path to %APPDATA%\Dirt Town\<id>')
                    if ($null -eq $rawP) { return 0 }
                    $p = $rawP.Trim().Trim('"')
                    if ($p -ne '') { $Ctx.Paths.ProfileDir = $p; $Ctx.Config.profile_dir = $p }
                } elseif ($sp -eq '4') {
                    $Ctx.BackupSaves = -not $Ctx.BackupSaves
                    $Ctx.Config.backup_saves = $Ctx.BackupSaves
                } elseif ($sp -eq '5') {
                    $Ctx.Config.game_dir = ''; $Ctx.Config.workshop_dir = ''; $Ctx.Config.profile_dir = ''
                    $auto = Find-AutoDetectedPaths $Ctx.ScriptPath
                    $Ctx.Paths.GameDir = $auto.GameDir; $Ctx.Paths.WorkshopDir = $auto.WorkshopDir; $Ctx.Paths.ProfileDir = $auto.ProfileDir
                } else { continue }
                try { Save-AppConfig -StateDir $Ctx.Paths.StateDir -Config $Ctx.Config } catch {}
                [void](Invoke-RefreshAll $Ctx -Quiet)
            }
            '7' {
                Write-Host ''
                $urls = New-Object System.Collections.Generic.List[object]
                foreach ($m in $Ctx.Catalog.Mods) {
                    $nm = Pick-Lang $lang $m.name_ru $m.name_en
                    if ($m.github_repo -ne '') {
                        $urls.Add(@{ Label = "$nm [GitHub]"; Url = "https://github.com/$($m.github_repo)/releases" })
                    }
                    if (Test-SpecHasWorkshopId $m) {
                        $urls.Add(@{ Label = "$nm [Steam Workshop $($m.workshop_id)]"; Url = "https://steamcommunity.com/sharedfiles/filedetails/?id=$($m.workshop_id)" })
                    }
                }
                $urls.Add(@{ Label = (Pick-Lang $lang 'Все моды druidqwerty для Dirt Town [Steam Workshop]' 'All druidqwerty Dirt Town mods [Steam Workshop]'); Url = "https://steamcommunity.com/profiles/$($script:AuthorSteamId64)/myworkshopfiles/?appid=$($script:DirtTownAppIdStr)" })
                for ($i = 0; $i -lt $urls.Count; $i++) {
                    Write-ColorLine ("  [$($i+1)] $($urls[$i].Label)") 'White'
                }
                Write-ColorLine (Pick-Lang $lang '  [0] Назад' '  [0] Back') 'DarkGray'
                $rawOp = Read-MenuLine (Pick-Lang $lang 'Открыть ссылку' 'Open link')
                if ($null -eq $rawOp) { return 0 }
                $op = $rawOp.Trim()
                if ($op -match '^\d+$') {
                    $n = [int]$op
                    if ($n -ge 1 -and $n -le $urls.Count) {
                        try { Start-Process $urls[$n - 1].Url } catch {}
                    }
                }
            }
            '8' {
                [void](Invoke-RefreshAll $Ctx)
            }
            'L' {
                $Ctx.Lang = if ($Ctx.Lang -eq 'ru') { 'en' } else { 'ru' }
                $Ctx.Config.language = $Ctx.Lang
                try { Save-AppConfig -StateDir $Ctx.Paths.StateDir -Config $Ctx.Config } catch {}
                [void](Invoke-RefreshAll $Ctx -Quiet)
            }
            '0' { return 0 }
            'Q' { return 0 }
        }
    }
}

# ==============================================================================
# 12. CLI Help & Entry Point
# ==============================================================================

function Show-CliHelp {
    param([string]$Lang)
    if ($Lang -eq 'ru') {
        Write-Host @"
Dirt Town Mod Installer v$($script:AppVersion) (druidqwerty) — Установщик модов и починка запуска

Использование:
  DirtTownModInstaller.bat                        Интерактивное меню RU/EN
  DirtTownModInstaller.bat --status               Показать статус модов и ветки staging5
  DirtTownModInstaller.bat --diagnose             Диагностика запуска (DLL, staging5, дубли, .NET/WebView2)
  DirtTownModInstaller.bat --repair-clean         Safe Clean: бэкап + удалить DLL-моды для ванильного запуска
  DirtTownModInstaller.bat --install <id|all>     Установить/обновить мод (mod_economy, dirt_radio, character_skins, fast_load, g350d_pack)
  DirtTownModInstaller.bat --uninstall <id>       Удалить мод (личные конфиги сохраняются, бэкап создаётся)
  DirtTownModInstaller.bat --rollback <id|path>   Побайтовый откат с проверкой SHA-256

Флаги:
  --source github|workshop|bundle  Источник установки (по умолчанию: bundle при наличии PACK_MANIFEST.json рядом, иначе github)
  --bundle-dir <path>              Папка локального архива с PACK_MANIFEST.json
  --offline                        Не выполнять сетевые запросы
  --dry-run                  Только показать план, не менять файлы
  --allow-foreign            Разрешить замену/удаление чужой DLL (осторожно!)
  --force-local-native       Разрешить локальную установку g350d_pack даже при подписке в Workshop
  --force-branch             Разрешить установку DLL-модов на ветке, отличной от staging5
  --allow-non-staging5       Синоним --force-branch (совместимый алиас: --allow-non-staging4)
  --no-save-backup           Не копировать saves/ и player/ в бэкап
  --restore-saves            Восстановить saves/ и player/ при --rollback
  --lang ru|en               Язык вывода
  --game-dir <path>          Папка Dirt Town (с dirttown.exe)
  --workshop-dir <path>      Папка Workshop (...\workshop\content\5275590)
  --profile-dir <path>       Папка профиля (%APPDATA%\Dirt Town\<id>)
  --state-dir <path>         Папка состояния/бэкапов
  --skip-process-check       Пропустить проверку dirttown.exe / DirtRadio.exe
  --help                     Показать эту справку
"@
    } else {
        Write-Host @"
Dirt Town Mod Installer v$($script:AppVersion) (druidqwerty) — Mod Manager & Launch Rescue Tool

Usage:
  DirtTownModInstaller.bat                        Interactive RU/EN menu
  DirtTownModInstaller.bat --status               Show mod & staging5 branch status
  DirtTownModInstaller.bat --diagnose             Run launch diagnostics (DLLs, staging5, duplicates, .NET/WebView2)
  DirtTownModInstaller.bat --repair-clean         Safe Clean: backup + remove author mod DLLs for vanilla launch
  DirtTownModInstaller.bat --install <id|all>     Install/update mod (mod_economy, dirt_radio, character_skins, fast_load, g350d_pack)
  DirtTownModInstaller.bat --uninstall <id>       Uninstall mod (preserves personal configs, creates backup)
  DirtTownModInstaller.bat --rollback <id|path>   Byte-exact rollback with pre/post SHA-256 verification

Flags:
  --source github|workshop|bundle  Install source (default: bundle if sibling PACK_MANIFEST.json exists, else github)
  --bundle-dir <path>              Path to local bundle archive containing PACK_MANIFEST.json
  --offline                        Skip all network requests
  --dry-run                  Simulate only, do not modify disk
  --allow-foreign            Allow overwriting/deleting unrecognized foreign DLLs
  --force-local-native       Allow local g350d_pack install even when subscribed on Workshop
  --force-branch             Allow installing DLL mods on non-staging5 branch
  --allow-non-staging5       Alias for --force-branch (legacy alias: --allow-non-staging4)
  --no-save-backup           Skip backing up saves/ and player/
  --restore-saves            Also restore saves/ and player/ during --rollback
  --lang ru|en               Output language
  --game-dir <path>          Dirt Town game directory (with dirttown.exe)
  --workshop-dir <path>      Steam Workshop directory (...\workshop\content\5275590)
  --profile-dir <path>       Profile/saves directory (%APPDATA%\Dirt Town\<id>)
  --state-dir <path>         State/backups directory
  --skip-process-check       Skip dirttown.exe / DirtRadio.exe running check
  --help                     Show this help
"@
    }
}

function Invoke-Main {
    param([string[]]$CliArgs = @())
    if ($null -eq $CliArgs) { $CliArgs = @() }

    $opts = @{
        Action            = ''
        Target            = ''
        SourceOverride    = ''
        BundleDirOverride = ''
        LangOverride      = ''
        GameDirOverride   = ''
        WsDirOverride     = ''
        ProfDirOverride   = ''
        StateDirOverride  = ''
        Offline           = $false
        DryRun            = $false
        AllowForeign      = $false
        ForceLocalNative  = $false
        ForceBranch       = $false
        NoSaveBackup      = $false
        RestoreSaves      = $false
        SkipProcessCheck  = $false
        ShowHelp          = $false
    }

    for ($i = 0; $i -lt $CliArgs.Length; $i++) {
        $a = $CliArgs[$i]
        switch ($a.ToLowerInvariant()) {
            '--help'               { $opts.ShowHelp = $true }
            '-h'                   { $opts.ShowHelp = $true }
            '/?'                   { $opts.ShowHelp = $true }
            '--cli'                { } # Backward-compat no-op
            '--status'             { $opts.Action = 'status' }
            '--diagnose'           { $opts.Action = 'diagnose' }
            '--repair-clean'       { $opts.Action = 'repair-clean' }
            '--install' {
                if (($i + 1) -ge $CliArgs.Length) { Write-ColorLine 'Missing argument for --install' 'Red'; return 2 }
                $opts.Action = 'install'; $opts.Target = $CliArgs[++$i]
            }
            '--uninstall' {
                if (($i + 1) -ge $CliArgs.Length) { Write-ColorLine 'Missing argument for --uninstall' 'Red'; return 2 }
                $opts.Action = 'uninstall'; $opts.Target = $CliArgs[++$i]
            }
            '--rollback' {
                if (($i + 1) -ge $CliArgs.Length) { Write-ColorLine 'Missing argument for --rollback' 'Red'; return 2 }
                $opts.Action = 'rollback'; $opts.Target = $CliArgs[++$i]
            }
            '--source' {
                if (($i + 1) -ge $CliArgs.Length) { Write-ColorLine 'Missing argument for --source' 'Red'; return 2 }
                $sv = $CliArgs[++$i].ToLowerInvariant()
                if ($sv -ne 'github' -and $sv -ne 'workshop' -and $sv -ne 'bundle') { Write-ColorLine "Invalid --source '$sv' (expected github, workshop, or bundle)" 'Red'; return 2 }
                $opts.SourceOverride = $sv
            }
            '--bundle-dir' {
                if (($i + 1) -ge $CliArgs.Length) { Write-ColorLine 'Missing argument for --bundle-dir' 'Red'; return 2 }
                $opts.BundleDirOverride = $CliArgs[++$i]
            }
            '--lang' {
                if (($i + 1) -ge $CliArgs.Length) { Write-ColorLine 'Missing argument for --lang' 'Red'; return 2 }
                $lv = $CliArgs[++$i].ToLowerInvariant()
                if ($lv -ne 'ru' -and $lv -ne 'en') { Write-ColorLine "Invalid --lang '$lv' (expected ru or en)" 'Red'; return 2 }
                $opts.LangOverride = $lv
            }
            '--game-dir' {
                if (($i + 1) -ge $CliArgs.Length) { Write-ColorLine 'Missing argument for --game-dir' 'Red'; return 2 }
                $opts.GameDirOverride = $CliArgs[++$i]
            }
            '--workshop-dir' {
                if (($i + 1) -ge $CliArgs.Length) { Write-ColorLine 'Missing argument for --workshop-dir' 'Red'; return 2 }
                $opts.WsDirOverride = $CliArgs[++$i]
            }
            '--profile-dir' {
                if (($i + 1) -ge $CliArgs.Length) { Write-ColorLine 'Missing argument for --profile-dir' 'Red'; return 2 }
                $opts.ProfDirOverride = $CliArgs[++$i]
            }
            '--state-dir' {
                if (($i + 1) -ge $CliArgs.Length) { Write-ColorLine 'Missing argument for --state-dir' 'Red'; return 2 }
                $opts.StateDirOverride = $CliArgs[++$i]
            }
            '--offline'            { $opts.Offline = $true }
            '--dry-run'            { $opts.DryRun = $true }
            '--allow-foreign'      { $opts.AllowForeign = $true }
            '--force-local-native' { $opts.ForceLocalNative = $true }
            '--force-branch'       { $opts.ForceBranch = $true }
            '--allow-non-staging5' { $opts.ForceBranch = $true }
            '--allow-non-staging4' { $opts.ForceBranch = $true } # Legacy alias
            '--no-save-backup'     { $opts.NoSaveBackup = $true }
            '--restore-saves'      { $opts.RestoreSaves = $true }
            '--skip-process-check' { $opts.SkipProcessCheck = $true }
            default {
                Write-ColorLine "Unknown argument: $a (use --help)" 'Red'
                return 2
            }
        }
    }

    if ($opts.ShowHelp) {
        $helpLang = if ($opts.LangOverride -ne '') { $opts.LangOverride } else { Get-DefaultLanguage }
        Show-CliHelp -Lang $helpLang
        return 0
    }

    $scriptPath = if (-not [string]::IsNullOrEmpty($env:DTINST_SELF)) { $env:DTINST_SELF } else { '' }
    $explicitPaths = ($opts.GameDirOverride -ne '' -and $opts.WsDirOverride -ne '' -and $opts.ProfDirOverride -ne '')
    $paths = Find-AutoDetectedPaths -ScriptPath $scriptPath -ExplicitPaths:$explicitPaths
    if ($opts.StateDirOverride -ne '') { $paths.StateDir = $opts.StateDirOverride }

    $config = Load-AppConfig -StateDir $paths.StateDir
    if ($config.game_dir -ne '' -and $opts.GameDirOverride -eq '')     { $paths.GameDir = $config.game_dir }
    if ($config.workshop_dir -ne '' -and $opts.WsDirOverride -eq '')   { $paths.WorkshopDir = $config.workshop_dir }
    if ($config.profile_dir -ne '' -and $opts.ProfDirOverride -eq '')  { $paths.ProfileDir = $config.profile_dir }

    if ($opts.GameDirOverride -ne '') { $paths.GameDir = $opts.GameDirOverride }
    if ($opts.WsDirOverride -ne '')   { $paths.WorkshopDir = $opts.WsDirOverride }
    if ($opts.ProfDirOverride -ne '') { $paths.ProfileDir = $opts.ProfDirOverride }
    Update-ValidatedPaths $paths

    $lang = if ($opts.LangOverride -ne '') { $opts.LangOverride } elseif ($config.language -ne '') { $config.language } else { Get-DefaultLanguage }

    $bundleInfo = Find-LocalBundleInfo -ScriptPath $scriptPath -BundleDirOverride $opts.BundleDirOverride
    if ($opts.SourceOverride -eq 'bundle' -and -not $bundleInfo.Valid) {
        $bErr = if ($bundleInfo.Error -ne '') { " ($($bundleInfo.Error))" } else { '' }
        Write-ColorLine (Pick-Lang $lang `
            "ОШИБКА: Указан --source bundle, но валидный локальный архив с PACK_MANIFEST.json не найден$bErr. Укажите --bundle-dir <путь> или запустите скрипт из распакованного архива." `
            "ERROR: --source bundle was specified, but no valid local bundle with PACK_MANIFEST.json was found$bErr. Pass --bundle-dir <path> or run from the extracted bundle folder.") 'Red'
        return 1
    }
    if (($bundleInfo.Found -or $opts.BundleDirOverride -ne '') -and $opts.SourceOverride -eq '' -and -not $bundleInfo.Valid) {
        $bErr = if ($bundleInfo.Error -ne '') { " ($($bundleInfo.Error))" } else { '' }
        Write-ColorLine (Pick-Lang $lang `
            "ОШИБКА: Указанный --bundle-dir не содержит валидный локальный архив (PACK_MANIFEST.json)$bErr." `
            "ERROR: Specified --bundle-dir does not contain a valid local bundle (PACK_MANIFEST.json)$bErr.") 'Red'
        return 1
    }

    if ($opts.SourceOverride -ne '') {
        $source = $opts.SourceOverride
    } elseif ($bundleInfo.Valid) {
        $source = 'bundle'
    } elseif ($config.source -ne '') {
        $source = $config.source
    } else {
        $source = 'github'
    }
    $backupSaves = if ($opts.NoSaveBackup) { $false } else { [bool]$config.backup_saves }

    $ctx = @{
        ScriptPath        = $scriptPath
        Lang              = $lang
        Source            = $source
        BundleDirOverride = $opts.BundleDirOverride
        BundleInfo        = $bundleInfo
        BackupSaves       = $backupSaves
        Offline           = $opts.Offline
        DryRun            = $opts.DryRun
        AllowForeign      = $opts.AllowForeign
        ForceLocalNative  = $opts.ForceLocalNative
        ForceBranch       = $opts.ForceBranch
        SkipProcessCheck  = $opts.SkipProcessCheck
        Paths             = $paths
        Config            = $config
        Catalog           = $null
        State             = $null
        Acf               = $null
        SteamDetails      = @{}
        GitHubReleases    = @{}
        Evals             = @()
    }

    if ($opts.Action -eq '') {
        return (Start-InteractiveMenu -Ctx $ctx)
    }

    [void](Invoke-RefreshAll -Ctx $ctx -Quiet)

    switch ($opts.Action) {
        'status' {
            Show-StatusDashboard -Ctx $ctx
            return 0
        }
        'diagnose' {
            [void](Invoke-Diagnose -Ctx $ctx)
            return 0
        }
        'repair-clean' {
            $r = Invoke-RepairClean -Ctx $ctx -Interactive $false
            $rc = if ($r.Success) { 'Green' } else { 'Red' }
            Write-ColorLine $r.Message $rc
            if ($r.Success) { return 0 } else { return 1 }
        }
        'install' {
            if ($opts.Target.Equals('all', [System.StringComparison]::OrdinalIgnoreCase)) {
                $anyFail = $false
                $selected = @(Get-ManageableEvals $ctx)
                if (-not (Test-BundleBatch $ctx $selected)) { return 1 }
                foreach ($ev in $selected) {
                    if ($ev.Spec.install_type -eq 'native_workshop_mod' -and $ev.Status -eq 'ManagedBySteam' -and -not $ctx.ForceLocalNative) {
                        $mt = Pick-Lang $ctx.Lang $ev.Spec.name_ru $ev.Spec.name_en
                        Write-ColorLine ("[$($ev.Spec.id)] " + (Pick-Lang $ctx.Lang "$mt уже подключён через Steam Workshop — пропущено." "$mt is already managed by Steam Workshop — skipped.")) 'DarkCyan'
                        continue
                    }
                    $r = Invoke-InstallOrUpdateMod -Ctx $ctx -ModId $ev.Spec.id -Interactive $false
                    $rc = if ($r.Success) { 'Green' } else { 'Red' }
                    Write-ColorLine ("[$($ev.Spec.id)] " + $r.Message) $rc
                    if (-not $r.Success) { $anyFail = $true; if ($ctx.Source -eq 'bundle') { break } }
                }
                if ($anyFail) { return 1 } else { return 0 }
            }
            $r = Invoke-InstallOrUpdateMod -Ctx $ctx -ModId $opts.Target -Interactive $false
            $rc = if ($r.Success) { 'Green' } else { 'Red' }
            Write-ColorLine $r.Message $rc
            if ($r.Success) { return 0 } else { return 1 }
        }
        'uninstall' {
            $r = Invoke-UninstallMod -Ctx $ctx -ModId $opts.Target -Interactive $false
            $rc = if ($r.Success) { 'Green' } else { 'Red' }
            Write-ColorLine $r.Message $rc
            if ($r.Success) { return 0 } else { return 1 }
        }
        'rollback' {
            $r = Invoke-RollbackBackup -Ctx $ctx -BackupRef $opts.Target -RestoreSaves $opts.RestoreSaves
            $rc = if ($r.Success) { 'Green' } else { 'Red' }
            Write-ColorLine $r.Message $rc
            if ($r.Success) { return 0 } else { return 1 }
        }
    }
    return 0
}

# Unpack batch CLI args safely passed via DTINST_ARG_PACK
$script:UnpackedArgs = @()
if (-not [string]::IsNullOrEmpty($env:DTINST_ARG_PACK)) {
    $sep = '@@DTINST_ARG@@'
    $rawPack = $env:DTINST_ARG_PACK
    if ($rawPack.StartsWith($sep)) { $rawPack = $rawPack.Substring($sep.Length) }
    if ($rawPack.Length -gt 0) {
        $script:UnpackedArgs = $rawPack -split [regex]::Escape($sep)
    }
}

if ($env:DTINST_LIBRARY_ONLY -ne '1') {
    try {
        $ec = Invoke-Main -CliArgs $script:UnpackedArgs
        exit $ec
    } catch {
        Write-Host ("[FATAL] " + $_.Exception.Message) -ForegroundColor Red
        if ($script:UnpackedArgs.Count -eq 0) {
            try {
                if (-not [Console]::IsInputRedirected) { [void](Read-MenuLine 'Press Enter to exit...') }
            } catch {}
        }
        exit 1
    }
}
