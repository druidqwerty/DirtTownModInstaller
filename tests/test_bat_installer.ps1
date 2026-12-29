# ==============================================================================
# Automated Test Suite for DirtTownModInstaller.bat (v3.0.0)
# Runs on Windows PowerShell 5.1+ AND PowerShell 7+
# ==============================================================================

param([switch]$NoNetwork)
Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

Add-Type -AssemblyName System.IO.Compression
Add-Type -AssemblyName System.IO.Compression.FileSystem

$script:RepoRoot = Split-Path -Parent $PSScriptRoot
$script:BatPath  = Join-Path $script:RepoRoot 'DirtTownModInstaller.bat'
$script:Utf8NoBom = [System.Text.UTF8Encoding]::new($false)
$script:Passed = 0
$script:Failed = 0
$script:SandboxRoot = Join-Path ([System.IO.Path]::GetTempPath()) ("dtinst_test_" + [Guid]::NewGuid().ToString('N').Substring(0, 10))

[void][System.IO.Directory]::CreateDirectory($script:SandboxRoot)

function Assert-True {
    param([bool]$Condition, [string]$Message)
    if (-not $Condition) { throw "ASSERTION FAILED: $Message" }
}

function Assert-Equal {
    param($Expected, $Actual, [string]$Message)
    if ($Expected -ne $Actual) {
        throw "ASSERTION FAILED: $Message (expected='$Expected', actual='$Actual')"
    }
}

function Write-Utf8File {
    param([string]$Path, [string]$Content)
    $parent = [System.IO.Path]::GetDirectoryName($Path)
    if (-not [string]::IsNullOrEmpty($parent) -and -not [System.IO.Directory]::Exists($parent)) {
        [void][System.IO.Directory]::CreateDirectory($parent)
    }
    [System.IO.File]::WriteAllText($Path, $Content, $script:Utf8NoBom)
}

function Get-Sha256Hex {
    param([string]$Path)
    $sha = [System.Security.Cryptography.SHA256]::Create()
    $fs = [System.IO.File]::OpenRead($Path)
    try {
        return ([System.BitConverter]::ToString($sha.ComputeHash($fs)) -replace '-', '').ToLowerInvariant()
    } finally {
        $fs.Dispose()
        $sha.Dispose()
    }
}

function Invoke-BatCli {
    param([string]$BatFile, [string[]]$Arguments, [string]$StdInText = $null, [string]$HostExe = '')
    $psi = New-Object System.Diagnostics.ProcessStartInfo
    $psi.FileName = $env:ComSpec
    $quotedArgs = New-Object System.Collections.Generic.List[string]
    foreach ($a in $Arguments) {
        if ($a -match '[\s&()''%,]') {
            $quotedArgs.Add('"' + $a + '"')
        } else {
            $quotedArgs.Add($a)
        }
    }
    $inner = '""' + $BatFile + '" ' + ($quotedArgs.ToArray() -join ' ') + '"'
    $psi.Arguments = "/d /c $inner"
    $psi.CreateNoWindow = $true
    $psi.UseShellExecute = $false
    $psi.RedirectStandardOutput = $true
    $psi.RedirectStandardError = $true
    if ($null -ne $StdInText) {
        $psi.RedirectStandardInput = $true
    }
    $psi.StandardOutputEncoding = $script:Utf8NoBom
    $psi.StandardErrorEncoding = $script:Utf8NoBom
    $psi.EnvironmentVariables['DTINST_LIBRARY_ONLY'] = '0'
    if ($HostExe) {
        # Simulate the EXE's library-mode entry point, including redirected UTF-8 streams.
        $psi.FileName = 'powershell.exe'
        $psi.EnvironmentVariables['DTINST_SELF'] = $HostExe
        $psi.EnvironmentVariables['DTINST_LIBRARY_ONLY'] = '1'
        $psi.EnvironmentVariables['TEST_BAT'] = $BatFile
        $psi.EnvironmentVariables['TEST_ARGS'] = ConvertTo-Json -InputObject $Arguments -Compress
        $runner = @'
$ErrorActionPreference = 'Stop'
$bat = [IO.File]::ReadAllText($env:TEST_BAT)
. ([scriptblock]::Create($bat.Substring(1 + $bat.IndexOf([char]10 + '###DTINST_PS_BEGIN###'))))
function Invoke-HttpTextRequest { throw 'Unexpected HTTP' }
function Invoke-HttpDownloadFile { throw 'Unexpected download' }
function Get-RunningGameProcesses { return 'DirtRadio.exe' }
$code = Invoke-Main -CliArgs ([string[]](ConvertFrom-Json -InputObject $env:TEST_ARGS))
if ($code -isnot [int]) { throw 'Expected one integer exit code' }
exit $code
'@
        $psi.Arguments = '-NoProfile -NonInteractive -Command "' + $runner + '"'
        $psi.RedirectStandardInput = $true
        $StdInText = ''
    }

    $proc = [System.Diagnostics.Process]::Start($psi)
    if ($null -ne $StdInText) {
        $proc.StandardInput.Write($StdInText)
        $proc.StandardInput.Close()
    }
    $outTask = $proc.StandardOutput.ReadToEndAsync()
    $errTask = $proc.StandardError.ReadToEndAsync()
    if (-not $proc.WaitForExit(30000)) {
        try { $proc.Kill() } catch {}
        throw "TIMEOUT (>30s) executing: $BatFile $($Arguments -join ' ')"
    }
    $stdout = $outTask.GetAwaiter().GetResult()
    $stderr = $errTask.GetAwaiter().GetResult()
    return @{
        ExitCode = $proc.ExitCode
        StdOut   = $stdout
        StdErr   = $stderr
        Combined = ($stdout + "`n" + $stderr)
    }
}

function New-SandboxEnv {
    param([string]$Name, [string]$BetaKey = 'staging5')
    $root = Join-Path $script:SandboxRoot $Name
    $steamApps = Join-Path $root 'Steam\steamapps'
    $gameDir   = Join-Path $steamApps 'common\Dirt Town'
    $wsDir     = Join-Path $steamApps 'workshop\content\5275590'
    $profDir   = Join-Path $root 'AppData\Dirt Town\900000001'
    $stateDir  = Join-Path $root 'State'

    foreach ($d in @($gameDir, $wsDir, (Join-Path $profDir 'saves'), (Join-Path $profDir 'player'), $stateDir)) {
        [void][System.IO.Directory]::CreateDirectory($d)
    }

    Write-Utf8File (Join-Path $gameDir 'dirttown.exe') 'FAKE_DIRTTOWN_EXE_BINARY'
    Write-Utf8File (Join-Path $gameDir 'data.pack')    'FAKE_DATA_PACK'
    Write-Utf8File (Join-Path $profDir 'saves\slot1.sav') 'SAVE_SLOT_1_ORIGINAL_DATA_BYTES'
    Write-Utf8File (Join-Path $profDir 'player\profile.toml') "money = 50000`n"

    $betaEntry = if ($BetaKey -ne '') { "`t`t`"BetaKey`"`t`t`"$BetaKey`"`r`n" } else { '' }
    $manifest = @"
"AppState"
{
	"appid"		"5275590"
	"name"		"Dirt Town"
	"installdir"		"Dirt Town"
	"StateFlags"		"4"
	"buildid"		"27700264"
	"UserConfig"
	{
		"language"		"russian"
$betaEntry	}
	"MountedConfig"
	{
		"language"		"russian"
$betaEntry	}
}
"@
    Write-Utf8File (Join-Path $steamApps 'appmanifest_5275590.acf') $manifest

    return @{
        Root      = $root
        SteamApps = $steamApps
        GameDir   = $gameDir
        WsDir     = $wsDir
        WsAcf     = (Join-Path $steamApps 'workshop\appworkshop_5275590.acf')
        ProfDir   = $profDir
        StateDir  = $stateDir
    }
}

function New-ZipFromMap {
    param([string]$ZipPath, [hashtable]$Entries, [string]$Prefix = '')
    $fs = [System.IO.File]::Open($ZipPath, [System.IO.FileMode]::Create)
    $za = New-Object System.IO.Compression.ZipArchive($fs, [System.IO.Compression.ZipArchiveMode]::Create)
    try {
        foreach ($rel in $Entries.Keys) {
            $entryName = if ($Prefix -ne '') { "$Prefix/$rel" } else { $rel }
            $e = $za.CreateEntry($entryName, [System.IO.Compression.CompressionLevel]::Optimal)
            $es = $e.Open()
            $val = $Entries[$rel]
            $bytes = if ($val -is [byte[]]) { $val } else { $script:Utf8NoBom.GetBytes([string]$val) }
            $es.Write($bytes, 0, $bytes.Length)
            $es.Dispose()
        }
    } finally {
        $za.Dispose()
        $fs.Dispose()
    }
}

function Start-MockHttpServer {
    param([hashtable]$Routes)
    if ($NoNetwork) { $script:Routes = $Routes; return @{ Port = 2 } }
    $listener = New-Object System.Net.Sockets.TcpListener([System.Net.IPAddress]::Loopback, 0)
    $listener.Start()
    $port = ([System.Net.IPEndPoint]$listener.LocalEndpoint).Port
    $rs = [PowerShell]::Create()
    [void]$rs.AddScript({
        param($Listener, $RouteMap)
        while ($true) {
            $client = $null
            try {
                $client = $Listener.AcceptTcpClient()
            } catch {
                break
            }
            try {
                $ns = $client.GetStream()
                $ns.ReadTimeout = 5000
                $ms = New-Object System.IO.MemoryStream
                $buf = New-Object byte[] 1024
                $headerText = ''
                while ($true) {
                    $n = $ns.Read($buf, 0, $buf.Length)
                    if ($n -le 0) { break }
                    $ms.Write($buf, 0, $n)
                    $headerText = [System.Text.Encoding]::ASCII.GetString($ms.ToArray())
                    if ($headerText.Contains("`r`n`r`n")) { break }
                }
                $firstLine = ($headerText -split "`r`n")[0]
                $parts = $firstLine -split ' '
                $reqPath = if ($parts.Length -ge 2) { $parts[1] } else { '/' }
                if ($RouteMap.ContainsKey($reqPath)) {
                    $body = [byte[]]$RouteMap[$reqPath]
                    $hdr = "HTTP/1.1 200 OK`r`nContent-Type: application/octet-stream`r`nContent-Length: $($body.Length)`r`nConnection: close`r`n`r`n"
                    $hb = [System.Text.Encoding]::ASCII.GetBytes($hdr)
                    $ns.Write($hb, 0, $hb.Length)
                    if ($body.Length -gt 0) { $ns.Write($body, 0, $body.Length) }
                } else {
                    $hdr = "HTTP/1.1 404 Not Found`r`nContent-Length: 0`r`nConnection: close`r`n`r`n"
                    $hb = [System.Text.Encoding]::ASCII.GetBytes($hdr)
                    $ns.Write($hb, 0, $hb.Length)
                }
                $ns.Flush()
            } catch {
            } finally {
                if ($null -ne $client) { try { $client.Close() } catch {} }
            }
        }
    }).AddArgument($listener).AddArgument($Routes)
    $ah = $rs.BeginInvoke()
    return @{ Port = $port; Listener = $listener; Runspace = $rs; AsyncHandle = $ah }
}

function Stop-MockHttpServer {
    param($Server)
    if ($NoNetwork) { $script:Routes = @{}; return }
    if ($null -eq $Server) { return }
    try { $Server.Listener.Stop() } catch {}
    try { [void]$Server.Runspace.EndInvoke($Server.AsyncHandle) } catch {}
    try { $Server.Runspace.Dispose() } catch {}
}

function New-UnitCtx {
    param($Sandbox, [string]$Source = 'github', [string]$Lang = 'en', [bool]$Offline = $false, [bool]$AllowForeign = $false, [bool]$BackupSaves = $true)
    $paths = @{
        SteamRoot = ''; GameDir = $Sandbox.GameDir; WorkshopDir = $Sandbox.WsDir; WorkshopAcf = $Sandbox.WsAcf
        ProfileDir = $Sandbox.ProfDir; StateDir = $Sandbox.StateDir
        GameDirValid = $false; HasDataPack = $false; WorkshopDirValid = $false
        WorkshopAcfFound = $false; ProfileDirValid = $false; BranchInfo = $null
    }
    Update-ValidatedPaths $paths
    $acf = @{ Valid = $false; AppId = 0; Installed = @{}; Details = @{} }
    if ($paths.WorkshopAcfFound) {
        try { $acf = Parse-AppWorkshopAcf ([System.IO.File]::ReadAllText($paths.WorkshopAcf, $script:Utf8NoBom)) } catch {}
    }
    return @{
        ScriptPath = $script:BatPath; Lang = $Lang; Source = $Source; BundleDirOverride = ''; BundleInfo = $null
        BackupSaves = $BackupSaves
        Offline = $Offline; DryRun = $false; AllowForeign = $AllowForeign; ForceLocalNative = $false
        ForceBranch = $false; SkipProcessCheck = $true; Paths = $paths; Config = @{}
        Catalog = (Load-EmbeddedCatalog); State = (Load-InstalledState $Sandbox.StateDir)
        Acf = $acf; SteamDetails = @{}; GitHubReleases = @{}; Evals = @()
    }
}

function New-TestBundle {
    param([string]$BundleDir, [string]$PackVersion = 'v1.0.0')
    [void][System.IO.Directory]::CreateDirectory($BundleDir)
    $files = @{
        'GameFolder/VERSION.dll'                         = 'BUNDLE_ECO_V1_dirttown_mod_economy.log_PAYLOAD'
        'GameFolder/mod_shop_prices.toml'                = "price_scale = 1.0`r`n"
        'GameFolder/WINMM.dll'                           = 'BUNDLE_RADIO_WINMM_radio_native.log_PAYLOAD'
        'GameFolder/DirtRadio.exe'                       = 'BUNDLE_RADIO_EXE_DirtTownRadio_PAYLOAD'
        'GameFolder/dxgi.dll'                            = 'BUNDLE_SKINS_DXGI_character_skins_config.toml_avatar/dtskins/'
        'GameFolder/character_skins/skins.toml'          = "count = 40`n"
        'GameFolder/character_skins/meshes/crew_01.skin' = 'MESH_DATA_CREW_01'
        'GameFolder/WinPixEventRuntime.dll'              = 'BUNDLE_FASTLOAD_dirttown_fast_load.log_fast_load_config.toml_PAYLOAD'
        'UserModsFolder/dq_g350d_45/mod.toml'            = "id = 'dq_g350d_45'`nunits = 8`n"
        'UserModsFolder/dq_g350d_45/assets/g350d.mesh'   = 'G350D_MESH_BYTES'
    }
    $hashes = @{}
    $sumLines = New-Object System.Collections.Generic.List[string]
    foreach ($rel in ($files.Keys | Sort-Object)) {
        $abs = Join-Path $BundleDir ($rel -replace '/', '\')
        Write-Utf8File $abs $files[$rel]
        $h = Get-Sha256Hex $abs
        $hashes[$rel] = $h
        $sumLines.Add("$h  $rel")
    }
    Write-Utf8File (Join-Path $BundleDir 'SHA256SUMS.txt') (($sumLines.ToArray() -join "`n") + "`n")
    $manifestObj = @{
        schema_version = 1
        pack_version   = $PackVersion
        game           = 'Dirt Town'
        app_id         = 5275590
        author         = 'druidqwerty'
        built_at_utc   = '2026-12-26T20:00:00Z'
        mods           = @{
            mod_economy = @{
                repo   = 'druidqwerty/DirtTownModEconomy'
                tag    = 'v1.3.0'
                root   = 'GameFolder'
                sha256 = @{
                    'VERSION.dll'          = $hashes['GameFolder/VERSION.dll']
                    'mod_shop_prices.toml' = $hashes['GameFolder/mod_shop_prices.toml']
                }
            }
            dirt_radio = @{
                repo   = 'druidqwerty/DirtTownRadio'
                tag    = 'v1.1.0'
                root   = 'GameFolder'
                sha256 = @{
                    'WINMM.dll'     = $hashes['GameFolder/WINMM.dll']
                    'DirtRadio.exe' = $hashes['GameFolder/DirtRadio.exe']
                }
            }
            character_skins = @{
                repo   = 'druidqwerty/DirtTownCharacterSkins'
                tag    = 'v1.2.0'
                root   = 'GameFolder'
                sha256 = @{
                    'dxgi.dll'                           = $hashes['GameFolder/dxgi.dll']
                    'character_skins/skins.toml'         = $hashes['GameFolder/character_skins/skins.toml']
                    'character_skins/meshes/crew_01.skin'= $hashes['GameFolder/character_skins/meshes/crew_01.skin']
                }
            }
            fast_load = @{
                repo   = 'druidqwerty/DirtTownFastLoad'
                tag    = 'v1.0.0'
                root   = 'GameFolder'
                sha256 = @{
                    'WinPixEventRuntime.dll' = $hashes['GameFolder/WinPixEventRuntime.dll']
                }
            }
            g350d_pack = @{
                repo   = 'druidqwerty/DirtTownG350d'
                tag    = 'v2.0.0'
                root   = 'UserModsFolder/dq_g350d_45'
                sha256 = @{
                    'mod.toml'          = $hashes['UserModsFolder/dq_g350d_45/mod.toml']
                    'assets/g350d.mesh' = $hashes['UserModsFolder/dq_g350d_45/assets/g350d.mesh']
                }
            }
        }
    }
    Write-Utf8File (Join-Path $BundleDir 'PACK_MANIFEST.json') ($manifestObj | ConvertTo-Json -Depth 8)
    return @{ Dir = $BundleDir; Hashes = $hashes; Manifest = $manifestObj }
}

function Run-TestCase {
    param([string]$Title, [scriptblock]$Body)
    try {
        & $Body
        $script:Passed++
        Write-Host "[PASS] $Title" -ForegroundColor Green
    } catch {
        $script:Failed++
        Write-Host "[FAIL] $Title : $($_.Exception.Message)" -ForegroundColor Red
    }
}

# Load functions from DirtTownModInstaller.bat into current scope for direct unit tests
$env:DTINST_LIBRARY_ONLY = '1'
$rawBat = [System.IO.File]::ReadAllText($script:BatPath, $script:Utf8NoBom)
$markerIdx = $rawBat.IndexOf([char]10 + '###DTINST_PS_BEGIN###')
Assert-True ($markerIdx -gt 0) 'Payload marker ###DTINST_PS_BEGIN### must exist in DirtTownModInstaller.bat'
$psPayload = $rawBat.Substring($markerIdx + 1)
. ([ScriptBlock]::Create($psPayload))
$env:DTINST_LIBRARY_ONLY = '0'
if ($NoNetwork) {
    # Keep archive handling real; replace the transport only. No listener or sockets.
    $script:Routes = @{}
    function Invoke-HttpTextRequest {
        param($Method, [uri]$Url, $TimeoutMs)
        if (-not $script:Routes.ContainsKey($Url.AbsolutePath)) { return @{ Error = 'offline fixture'; StatusCode = 0; Body = '' } }
        return @{ Error = ''; StatusCode = 200; Body = $script:Utf8NoBom.GetString($script:Routes[$Url.AbsolutePath]) }
    }
    function Invoke-HttpDownloadFile {
        param([uri]$Url, $DestPath, $TimeoutMs, $DisplayName)
        if (-not $script:Routes.ContainsKey($Url.AbsolutePath)) { throw 'No download fixture' }
        [IO.File]::WriteAllBytes($DestPath, $script:Routes[$Url.AbsolutePath])
    }
}

try {
    # --------------------------------------------------------------------------
    # Test 0: Encoding, CRLF, PS 5.1 AST & Zero-.exe Repo Hygiene
    # --------------------------------------------------------------------------
    Run-TestCase '0. Encoding (UTF-8 no-BOM + CRLF), PS5.1 AST & Zero .exe/.dll in repo' {
        $batBytes = [System.IO.File]::ReadAllBytes($script:BatPath)
        Assert-True ($batBytes.Length -gt 10000) 'DirtTownModInstaller.bat must be non-trivial'
        $hasBom = ($batBytes.Length -ge 3 -and $batBytes[0] -eq 0xEF -and $batBytes[1] -eq 0xBB -and $batBytes[2] -eq 0xBF)
        Assert-True (-not $hasBom) 'DirtTownModInstaller.bat must NOT have UTF-8 BOM'
        Assert-True ($rawBat.Contains("`r`n")) 'DirtTownModInstaller.bat must use CRLF line endings'
        $bareLf = [regex]::Matches($rawBat, '(?<!\r)\n').Count
        Assert-Equal 0 $bareLf 'DirtTownModInstaller.bat must have zero bare LF lines'

        $tokens = $null; $errs = $null
        [void][System.Management.Automation.Language.Parser]::ParseInput($psPayload, [ref]$tokens, [ref]$errs)
        Assert-Equal 0 $errs.Count 'PowerShell payload must have 0 parse errors'

        $badBins = @(Get-ChildItem -LiteralPath $script:RepoRoot -Recurse -File | Where-Object {
            $_.FullName -notlike '*\.git\*' -and ($_.Extension -ieq '.exe' -or $_.Extension -ieq '.dll')
        })
        Assert-Equal 0 $badBins.Count 'Repository must contain ZERO .exe or .dll binaries'
    }

    # --------------------------------------------------------------------------
    # Test 1: Launch from extreme path (spaces, Cyrillic, &, ', (), %)
    # --------------------------------------------------------------------------
    Run-TestCase "1. Launch .bat from path with spaces, Cyrillic, &, ', (), %" {
        $trickyDir = Join-Path $script:SandboxRoot "Тест & Проверка (1) 'O'Brien' %100%"
        [void][System.IO.Directory]::CreateDirectory($trickyDir)
        $trickyBat = Join-Path $trickyDir 'DirtTownModInstaller.bat'
        [System.IO.File]::Copy($script:BatPath, $trickyBat, $true)

        $trickyState = Join-Path $trickyDir "Состояние & (2) 'dir'"
        $sb = New-SandboxEnv 't1_special' 'staging5'

        $rHelp = Invoke-BatCli $trickyBat @('--help', '--lang', 'en')
        Assert-Equal 0 $rHelp.ExitCode ("--help failed from tricky path: " + $rHelp.Combined)
        Assert-True ($rHelp.StdOut -match 'mod_economy, dirt_radio, character_skins, fast_load, g350d_pack') 'Missing mod in help'
        Assert-True ($rHelp.StdOut -match 'Dirt Town Mod Installer v3\.0\.0 ') 'Help must print v3.0.0 header'

        $rStat = Invoke-BatCli $trickyBat @('--status', '--offline', '--lang', 'ru', '--game-dir', $sb.GameDir, '--workshop-dir', $sb.WsDir, '--profile-dir', $sb.ProfDir, '--state-dir', $trickyState)
        Assert-Equal 0 $rStat.ExitCode ("--status failed from tricky path: " + $rStat.Combined)
        Assert-True ($rStat.StdOut -match 'staging5 \[OK\]') 'Status must detect staging5 [OK]'
        Assert-True ($rStat.StdOut -match 'mod_economy') 'Status must list author mods'
    }

    # --------------------------------------------------------------------------
    # Test 2: --status --offline & --diagnose (staging5 vs staging4 vs public + broken dxgi)
    # --------------------------------------------------------------------------
    Run-TestCase '2. --status & --diagnose in sandbox (staging5 vs staging4/public branch + broken dxgi detector)' {
        $sbOk = New-SandboxEnv 't2_staging5' 'staging5'
        $r1 = Invoke-BatCli $script:BatPath @('--diagnose', '--offline', '--lang', 'en', '--game-dir', $sbOk.GameDir, '--workshop-dir', $sbOk.WsDir, '--profile-dir', $sbOk.ProfDir, '--state-dir', $sbOk.StateDir)
        Assert-Equal 0 $r1.ExitCode ("--diagnose failed: " + $r1.Combined)
        Assert-True ($r1.StdOut -match 'staging5 \[OK\]') 'Diagnose must show staging5 [OK]'
        Assert-True ($r1.StdOut -match 'build 27700264') 'Diagnose must show staging5 buildid 27700264'

        $sbPub = New-SandboxEnv 't2_public' ''
        $r2 = Invoke-BatCli $script:BatPath @('--status', '--offline', '--lang', 'en', '--game-dir', $sbPub.GameDir, '--workshop-dir', $sbPub.WsDir, '--profile-dir', $sbPub.ProfDir, '--state-dir', $sbPub.StateDir)
        Assert-Equal 0 $r2.ExitCode '--status on public branch should succeed'
        Assert-True ($r2.StdOut -match "DLL MODS REQUIRE 'staging5'") 'Status must show prominent staging5 warning on public branch'

        $r3 = Invoke-BatCli $script:BatPath @('--diagnose', '--offline', '--lang', 'en', '--game-dir', $sbPub.GameDir, '--workshop-dir', $sbPub.WsDir, '--profile-dir', $sbPub.ProfDir, '--state-dir', $sbPub.StateDir)
        Assert-Equal 0 $r3.ExitCode '--diagnose on public branch should succeed'
        Assert-True ($r3.StdOut -match 'NOT staging5!') 'Diagnose must flag NOT staging5'

        # Verify DLL mod install is blocked on public branch without --allow-non-staging5 / --force-branch
        $wsEco = Join-Path $sbPub.WsDir '3862247526'
        Write-Utf8File (Join-Path $wsEco 'README.txt') 'guide-only'
        $rBlk = Invoke-BatCli $script:BatPath @('--install', 'mod_economy', '--source', 'github', '--offline', '--lang', 'en', '--skip-process-check', '--game-dir', $sbPub.GameDir, '--workshop-dir', $sbPub.WsDir, '--profile-dir', $sbPub.ProfDir, '--state-dir', $sbPub.StateDir)
        Assert-True ($rBlk.ExitCode -ne 0) 'Install of DLL mod on public branch must be blocked without --allow-non-staging5'
        Assert-True ($rBlk.StdOut -match 'staging5') 'Block message must reference staging5'
        Assert-True (-not [System.IO.File]::Exists((Join-Path $sbPub.GameDir 'VERSION.dll'))) 'Blocked install must not write VERSION.dll'

        # Verify legacy staging4 branch is NOW blocked by branch guard unless --allow-non-staging5 (or --allow-non-staging4 alias) is passed
        $sbOld = New-SandboxEnv 't2_staging4_blocked' 'staging4'
        $oldPack = New-TestBundle (Join-Path $sbOld.Root 'Pack') 'v1.2.0'
        $rOldStat = Invoke-BatCli $script:BatPath @('--status', '--offline', '--lang', 'en', '--game-dir', $sbOld.GameDir, '--workshop-dir', $sbOld.WsDir, '--profile-dir', $sbOld.ProfDir, '--state-dir', $sbOld.StateDir)
        Assert-Equal 0 $rOldStat.ExitCode '--status on staging4 should succeed'
        Assert-True ($rOldStat.StdOut -match "DLL MODS REQUIRE 'staging5'") 'Status must warn that staging4 is not staging5'
        Assert-True (-not ($rOldStat.StdOut -match 'staging5 \[OK\]')) 'Status must NOT show staging5 [OK] on staging4'

        $rOldDiag = Invoke-BatCli $script:BatPath @('--diagnose', '--offline', '--lang', 'en', '--game-dir', $sbOld.GameDir, '--workshop-dir', $sbOld.WsDir, '--profile-dir', $sbOld.ProfDir, '--state-dir', $sbOld.StateDir)
        Assert-Equal 0 $rOldDiag.ExitCode '--diagnose on staging4 should succeed'
        Assert-True ($rOldDiag.StdOut -match 'NOT staging5!') 'Diagnose must flag staging4 as NOT staging5!'

        $rOldBlk = Invoke-BatCli $script:BatPath @('--install', 'mod_economy', '--source', 'bundle', '--bundle-dir', $oldPack.Dir, '--offline', '--lang', 'en', '--skip-process-check', '--game-dir', $sbOld.GameDir, '--workshop-dir', $sbOld.WsDir, '--profile-dir', $sbOld.ProfDir, '--state-dir', $sbOld.StateDir)
        Assert-True ($rOldBlk.ExitCode -ne 0) 'Install of DLL mod on staging4 MUST be blocked without --allow-non-staging5'
        Assert-True ($rOldBlk.StdOut -match "Detected branch 'staging4' instead of 'staging5'") 'Block message must name staging4 vs staging5'
        Assert-True (-not [System.IO.File]::Exists((Join-Path $sbOld.GameDir 'VERSION.dll'))) 'Blocked staging4 install must not write VERSION.dll'

        $rAllow5 = Invoke-BatCli $script:BatPath @('--install', 'mod_economy', '--source', 'bundle', '--bundle-dir', $oldPack.Dir, '--offline', '--dry-run', '--allow-non-staging5', '--lang', 'en', '--skip-process-check', '--game-dir', $sbOld.GameDir, '--workshop-dir', $sbOld.WsDir, '--profile-dir', $sbOld.ProfDir, '--state-dir', $sbOld.StateDir)
        Assert-Equal 0 $rAllow5.ExitCode ("--allow-non-staging5 must bypass staging4 block: " + $rAllow5.Combined)

        $rAllow4 = Invoke-BatCli $script:BatPath @('--install', 'mod_economy', '--source', 'bundle', '--bundle-dir', $oldPack.Dir, '--offline', '--dry-run', '--allow-non-staging4', '--lang', 'en', '--skip-process-check', '--game-dir', $sbOld.GameDir, '--workshop-dir', $sbOld.WsDir, '--profile-dir', $sbOld.ProfDir, '--state-dir', $sbOld.StateDir)
        Assert-Equal 0 $rAllow4.ExitCode ("Legacy alias --allow-non-staging4 must bypass staging4 block: " + $rAllow4.Combined)

        # Verify broken dxgi v1.0.0 hash detector
        Assert-True (Test-IsBrokenDxgiHash '07D34CF72FA5A52AD5E8C12BB3A50BA9367DB1F1A883E0D106EA6DD53FC4226D') 'Exact CI v1.0.0 dxgi hash must match'
        Assert-True (Test-IsBrokenDxgiHash '9AD32635112233445566778899AABBCCDDEEFF00112233445566778899AABBCC') 'Prefix 9AD32635 v1.0.0 dxgi hash must match'
        Assert-True (-not (Test-IsBrokenDxgiHash 'aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa')) 'Normal hash must not match broken dxgi'
    }

    # --------------------------------------------------------------------------
    # Test 3: Foreign DLL protection
    # --------------------------------------------------------------------------
    Run-TestCase '3. Foreign DLL protection (blocked by default, allowed with --allow-foreign)' {
        $sb = New-SandboxEnv 't3_foreign' 'staging5'
        $foreignPath = Join-Path $sb.GameDir 'VERSION.dll'
        Write-Utf8File $foreignPath 'FOREIGN_UNKNOWN_PROXY_DLL_BYTES_DO_NOT_TOUCH'
        $origHash = Get-Sha256Hex $foreignPath

        $srcDll = 'AUTHOR_MOD_ECONOMY_dirttown_mod_economy.log_PAYLOAD'
        $srcToml = "version = 1`n"
        $zipPath = Join-Path $sb.Root 'eco.zip'
        New-ZipFromMap -ZipPath $zipPath -Entries @{ 'VERSION.dll' = $srcDll; 'mod_shop_prices.toml' = $srcToml } -Prefix 'DirtTownModEconomy-v1.0.0'
        $zipBytes = [System.IO.File]::ReadAllBytes($zipPath)
        $hDll = ([System.BitConverter]::ToString([System.Security.Cryptography.SHA256]::Create().ComputeHash($script:Utf8NoBom.GetBytes($srcDll))) -replace '-', '').ToLowerInvariant()
        $hZip = Get-Sha256Hex $zipPath
        $sumBytes = $script:Utf8NoBom.GetBytes("$hZip  eco.zip`n$hDll  VERSION.dll`n")

        $srv = Start-MockHttpServer -Routes @{ '/eco.zip' = $zipBytes; '/SHA256SUMS.txt' = $sumBytes }
        try {
            $ghInfo = @{
                Found = $true; Prerelease = $false; TagName = 'v1.0.0'; HtmlUrl = "http://127.0.0.1:$($srv.Port)/rel"
                ZipAssetName = 'eco.zip'; ZipDownloadUrl = "http://127.0.0.1:$($srv.Port)/eco.zip"; BatDownloadUrl = ''
                Sha256SumsUrl = "http://127.0.0.1:$($srv.Port)/SHA256SUMS.txt"; Sha256Sums = @{}
            }

            # Blocked install
            $ctx1 = New-UnitCtx -Sandbox $sb -Source 'github' -AllowForeign $false
            $ctx1.GitHubReleases['mod_economy'] = $ghInfo
            $r1 = Invoke-InstallOrUpdateMod -Ctx $ctx1 -ModId 'mod_economy' -Interactive $false
            Assert-True (-not $r1.Success -and $r1.ForeignBlocked) 'Foreign DLL install must fail without --allow-foreign'
            Assert-Equal $origHash (Get-Sha256Hex $foreignPath) 'Foreign DLL must remain byte-identical after blocked install'

            # Blocked uninstall
            $rU = Invoke-BatCli $script:BatPath @('--uninstall', 'mod_economy', '--offline', '--lang', 'en', '--skip-process-check', '--game-dir', $sb.GameDir, '--workshop-dir', $sb.WsDir, '--profile-dir', $sb.ProfDir, '--state-dir', $sb.StateDir)
            Assert-True ($rU.ExitCode -ne 0) 'Foreign DLL uninstall must fail without --allow-foreign'
            Assert-Equal $origHash (Get-Sha256Hex $foreignPath) 'Foreign DLL must remain untouched after blocked uninstall'

            # Allowed with --allow-foreign (and backed up!)
            $ctx2 = New-UnitCtx -Sandbox $sb -Source 'github' -AllowForeign $true
            $ctx2.GitHubReleases['mod_economy'] = @{
                Found = $true; Prerelease = $false; TagName = 'v1.0.0'; HtmlUrl = "http://127.0.0.1:$($srv.Port)/rel"
                ZipAssetName = 'eco.zip'; ZipDownloadUrl = "http://127.0.0.1:$($srv.Port)/eco.zip"; BatDownloadUrl = ''
                Sha256SumsUrl = "http://127.0.0.1:$($srv.Port)/SHA256SUMS.txt"; Sha256Sums = @{}
            }
            $r2 = Invoke-InstallOrUpdateMod -Ctx $ctx2 -ModId 'mod_economy' -Interactive $false
            Assert-True $r2.Success ("Install with --allow-foreign failed: " + $r2.Message)
            Assert-Equal $hDll (Get-Sha256Hex $foreignPath) 'Mod DLL must be installed after --allow-foreign'
            $baks = @(Get-BackupList $sb.StateDir)
            Assert-True ($baks.Count -ge 1) 'Backup must be created before replacing foreign DLL'
        } finally {
            Stop-MockHttpServer $srv
        }
    }

    # --------------------------------------------------------------------------
    # Retired Workshop installations must not be used as an update source.
    Run-TestCase '4. Legacy source fails closed; an old configuration migrates to GitHub without installing' {
        $sb = New-SandboxEnv 'oldCfg'
        $cfg = Join-Path $sb.StateDir 'config.json'
        Write-Utf8File $cfg '{"source":"workshop","backup_saves":false,"language":"ru"}'
        $old = Get-Sha256Hex $cfg
        Write-Utf8File (Join-Path $sb.WsDir '3862247526\VERSION.dll') 'do not install'
        Write-Utf8File (Join-Path $sb.WsDir '3862247526\mod_shop_prices.toml') 'do not install'
        $cli = @('--game-dir',$sb.GameDir,'--workshop-dir',$sb.WsDir,'--profile-dir',$sb.ProfDir,'--state-dir',$sb.StateDir,'--offline')
        $r = Invoke-BatCli $script:BatPath ($cli+'--snapshot')
        Assert-Equal 0 $r.ExitCode $r.Combined
        $snapshot = ConvertFrom-Json $r.StdOut
        Assert-True ($snapshot.source -eq 'github' -and !$snapshot.backupSaves -and $snapshot.language -eq 'ru') 'Saved Workshop setting must not override GitHub'
        Assert-Equal $old (Get-Sha256Hex $cfg) 'Inspection changed user config'
        $r = Invoke-BatCli $script:BatPath ($cli+@('--source','workshop','--install','mod_economy'))
        Assert-True ($r.ExitCode -eq 2 -and $r.StdOut.Contains('--source github') -and !(Test-Path (Join-Path $sb.GameDir 'VERSION.dll'))) 'No silent source switch or local install'
        Assert-True ($psPayload -notmatch 'steamcommunity\.com|api\.steampowered\.com|DirtTownModPack/releases') 'Retired online route still referenced'
    }

    # --------------------------------------------------------------------------
    # Test 5: Zip-Slip attack rejection + real compressed ZIP + SHA256SUMS
    # --------------------------------------------------------------------------
    Run-TestCase '5. Zip-Slip attack rejection + real compressed ZIP extraction + SHA256SUMS verification' {
        $zRoot = Join-Path $script:SandboxRoot 't5_zip'
        [void][System.IO.Directory]::CreateDirectory($zRoot)

        # 5a. Malicious Zip-Slip archives
        $badPaths = @('../zipslip_evil.txt', 'sub/../../evil2.txt', 'C:\evil_drive.txt', '/abs_evil.txt', 'dir/CON.txt')
        for ($i = 0; $i -lt $badPaths.Count; $i++) {
            $badZip = Join-Path $zRoot "evil_$i.zip"
            $outDir = Join-Path $zRoot "out_evil_$i"
            $fs = [System.IO.File]::Open($badZip, [System.IO.FileMode]::Create)
            $za = New-Object System.IO.Compression.ZipArchive($fs, [System.IO.Compression.ZipArchiveMode]::Create)
            try {
                $e = $za.CreateEntry($badPaths[$i])
                $sw = New-Object System.IO.StreamWriter($e.Open())
                $sw.Write('MALICIOUS')
                $sw.Dispose()
            } finally {
                $za.Dispose()
                $fs.Dispose()
            }
            $threw = $false
            try {
                [void](Expand-SafeZipArchive -ZipPath $badZip -ExtractDir $outDir)
            } catch {
                $threw = $true
            }
            Assert-True $threw "Zip-Slip entry '$($badPaths[$i])' MUST be rejected!"
            Assert-True (-not [System.IO.File]::Exists((Join-Path $zRoot 'zipslip_evil.txt'))) 'No escaped file may be created'
        }

        # 5b. Real compressed ZIP with top-level wrapper folder + SHA256SUMS.txt
        $goodZip = Join-Path $zRoot 'good_release.zip'
        $goodOut = Join-Path $zRoot 'good_extracted'
        $dllContent = 'COMPRESSED_RELEASE_dirttown_mod_economy.log_PAYLOAD_1234567890' * 10
        $tomlContentLf = "multiplier = 1.0`nfeature = true`n"
        $tomlContentCrlf = "multiplier = 1.0`r`nfeature = true`r`n"

        $tmpSrc = Join-Path $zRoot 'pack_src'
        Write-Utf8File (Join-Path $tmpSrc 'VERSION.dll') $dllContent
        Write-Utf8File (Join-Path $tmpSrc 'mod_shop_prices.toml') $tomlContentCrlf
        $hDll = Get-Sha256Hex (Join-Path $tmpSrc 'VERSION.dll')
        $hTomlLf = Get-FileSha256NormalizedLf (Join-Path $tmpSrc 'mod_shop_prices.toml')
        Write-Utf8File (Join-Path $tmpSrc 'SHA256SUMS.txt') "$hDll  VERSION.dll`n$hTomlLf  mod_shop_prices.toml`n"

        $fs = [System.IO.File]::Open($goodZip, [System.IO.FileMode]::Create)
        $za = New-Object System.IO.Compression.ZipArchive($fs, [System.IO.Compression.ZipArchiveMode]::Create)
        try {
            foreach ($fname in @('VERSION.dll', 'mod_shop_prices.toml', 'SHA256SUMS.txt')) {
                $entry = $za.CreateEntry("DirtTownModEconomy-v1.2.0/$fname", [System.IO.Compression.CompressionLevel]::Optimal)
                $es = $entry.Open()
                $b = [System.IO.File]::ReadAllBytes((Join-Path $tmpSrc $fname))
                $es.Write($b, 0, $b.Length)
                $es.Dispose()
            }
        } finally {
            $za.Dispose()
            $fs.Dispose()
        }

        $zRes = Expand-SafeZipArchive -ZipPath $goodZip -ExtractDir $goodOut
        Assert-Equal 3 $zRes.ExtractedFiles 'All 3 files must extract cleanly'
        $cat = Load-EmbeddedCatalog
        $ecoSpec = Find-CatalogModById $cat 'mod_economy'
        $srcRoot = Locate-ExtractedSourceRoot -ExtractDir $goodOut -Spec $ecoSpec
        Assert-True ([System.IO.File]::Exists((Join-Path $srcRoot 'VERSION.dll'))) 'Wrapper folder must be resolved'
        $sums = Read-DirSha256Sums $srcRoot
        Assert-Equal $hDll (Get-ExpectedHash $sums 'VERSION.dll') 'Parsed SHA256SUMS for VERSION.dll must match'
        Assert-Equal $hDll (Get-FileSha256 (Join-Path $srcRoot 'VERSION.dll')) 'Extracted VERSION.dll hash must match'
        Assert-Equal (Get-ExpectedHash $sums 'mod_shop_prices.toml') (Get-FileSha256NormalizedLf (Join-Path $srcRoot 'mod_shop_prices.toml')) 'Extracted text config LF hash must match'
    }

    # --------------------------------------------------------------------------
    # Test 6: g350d_pack duplicate protection when subscribed in Steam Workshop
    # --------------------------------------------------------------------------
    Run-TestCase '6. g350d_pack duplicate protection (blocks GitHub local copy + preserves existing local copy)' {
        $sb = New-SandboxEnv 't6_g350d' 'staging5'
        Write-Utf8File (Join-Path $sb.WsDir '3862313240\mod.toml') "id = 'dq_g350d_45'`n"
        $acfText = @"
"AppWorkshop"
{
	"appid"		"5275590"
	"WorkshopItemsInstalled"
	{
		"3862313240"
		{
			"size"		"50000"
			"timeupdated"		"1798000000"
			"manifest"		"999"
		}
	}
}
"@
        Write-Utf8File $sb.WsAcf $acfText

        # An explicit request for the retired source is rejected before any file or network operation.
        $rWs = Invoke-BatCli $script:BatPath @('--install', 'g350d_pack', '--source', 'workshop', '--offline', '--lang', 'en', '--skip-process-check', '--game-dir', $sb.GameDir, '--workshop-dir', $sb.WsDir, '--profile-dir', $sb.ProfDir, '--state-dir', $sb.StateDir)
        Assert-Equal 2 $rWs.ExitCode 'Workshop no longer supplies updates'
        Assert-True (-not [System.IO.Directory]::Exists((Join-Path $sb.ProfDir 'mods\dq_g350d_45'))) 'Must NOT create local mods\dq_g350d_45'

        # GitHub source MUST BLOCK without --force-local-native!
        $rGh = Invoke-BatCli $script:BatPath @('--install', 'g350d_pack', '--source', 'github', '--offline', '--lang', 'en', '--skip-process-check', '--game-dir', $sb.GameDir, '--workshop-dir', $sb.WsDir, '--profile-dir', $sb.ProfDir, '--state-dir', $sb.StateDir)
        Assert-True ($rGh.ExitCode -ne 0) 'g350d_pack GitHub install MUST be blocked when Workshop 3862313240 is subscribed'
        Assert-True ($rGh.StdOut -match 'BLOCKED') 'Output must explicitly report duplicate block'
        Assert-True (-not [System.IO.Directory]::Exists((Join-Path $sb.ProfDir 'mods\dq_g350d_45'))) 'Must still NOT create local mods\dq_g350d_45'

        # Place an existing local WIP copy -> warn in status/diagnose, NEVER auto-delete even on repair-clean!
        $localModToml = Join-Path $sb.ProfDir 'mods\dq_g350d_45\mod.toml'
        Write-Utf8File $localModToml 'wip_local_copy = true'
        $rDiag = Invoke-BatCli $script:BatPath @('--diagnose', '--offline', '--lang', 'en', '--game-dir', $sb.GameDir, '--workshop-dir', $sb.WsDir, '--profile-dir', $sb.ProfDir, '--state-dir', $sb.StateDir)
        Assert-True ($rDiag.StdOut -match 'Duplicate G 350 d detected') 'Diagnose must warn about duplicate mods\dq_g350d_45'
        $rClean = Invoke-BatCli $script:BatPath @('--repair-clean', '--offline', '--lang', 'en', '--skip-process-check', '--game-dir', $sb.GameDir, '--workshop-dir', $sb.WsDir, '--profile-dir', $sb.ProfDir, '--state-dir', $sb.StateDir)
        Assert-Equal 0 $rClean.ExitCode 'repair-clean should succeed'
        Assert-True ([System.IO.File]::Exists($localModToml)) 'Existing local mods\dq_g350d_45 MUST NEVER be deleted automatically'
    }

    # --------------------------------------------------------------------------
    # Test 7: Uninstall with nested directory pruning + protected config preservation
    # --------------------------------------------------------------------------
    Run-TestCase '7. Uninstall with nested directory pruning + protected config preservation' {
        $sb = New-SandboxEnv 't7_uninstall' 'staging5'
        $zipPath = Join-Path $sb.Root 'skins.zip'
        New-ZipFromMap -ZipPath $zipPath -Entries @{
            'dxgi.dll' = 'AUTHOR_SKINS_character_skins_config.toml_avatar/dtskins/'
            'character_skins/skins.toml' = "version = '1.0.1'`n"
            'character_skins/meshes/sub/deep/head_01.skin' = 'DIGS_SKIN_DATA'
        } -Prefix 'DirtTownCharacterSkins-v1.0.1'
        $zipBytes = [System.IO.File]::ReadAllBytes($zipPath)
        $hZip = Get-Sha256Hex $zipPath
        $sumBytes = $script:Utf8NoBom.GetBytes("$hZip  skins.zip`n")
        $srv = Start-MockHttpServer -Routes @{ '/skins.zip' = $zipBytes; '/SHA256SUMS.txt' = $sumBytes }
        try {
            $ctx = New-UnitCtx -Sandbox $sb -Source 'github'
            $ctx.GitHubReleases['character_skins'] = @{
                Found = $true; Prerelease = $false; TagName = 'v1.0.1'; HtmlUrl = "http://127.0.0.1:$($srv.Port)/rel"
                ZipAssetName = 'skins.zip'; ZipDownloadUrl = "http://127.0.0.1:$($srv.Port)/skins.zip"; BatDownloadUrl = ''
                Sha256SumsUrl = "http://127.0.0.1:$($srv.Port)/SHA256SUMS.txt"; Sha256Sums = @{}
            }
            $rIn = Invoke-InstallOrUpdateMod -Ctx $ctx -ModId 'character_skins' -Interactive $false
            Assert-True $rIn.Success ("Install character_skins failed: " + $rIn.Message)
        } finally {
            Stop-MockHttpServer $srv
        }

        # User personal config & log
        $userCfg = Join-Path $sb.GameDir 'character_skins_config.toml'
        $userLog = Join-Path $sb.GameDir 'dirttown_character_skins.log'
        Write-Utf8File $userCfg "selected_outfit = 7`n"
        Write-Utf8File $userLog "loaded 23 outfits`n"

        $rUn = Invoke-BatCli $script:BatPath @('--uninstall', 'character_skins', '--offline', '--lang', 'en', '--skip-process-check', '--game-dir', $sb.GameDir, '--workshop-dir', $sb.WsDir, '--profile-dir', $sb.ProfDir, '--state-dir', $sb.StateDir)
        Assert-Equal 0 $rUn.ExitCode ("Uninstall character_skins failed: " + $rUn.Combined)
        Assert-True (-not [System.IO.File]::Exists((Join-Path $sb.GameDir 'dxgi.dll'))) 'dxgi.dll must be removed'
        Assert-True (-not [System.IO.Directory]::Exists((Join-Path $sb.GameDir 'character_skins'))) 'Nested character_skins dir tree must be pruned completely'
        Assert-True ([System.IO.File]::Exists($userCfg)) 'character_skins_config.toml must be preserved'
        Assert-True ([System.IO.File]::Exists($userLog)) 'dirttown_character_skins.log must be preserved'
    }

    # --------------------------------------------------------------------------
    # Test 8: Backup & byte-exact Rollback (game files, newly created dirs, saves, tamper check)
    # --------------------------------------------------------------------------
    Run-TestCase '8. Backup & byte-exact Rollback (game files, created dirs, saves, and tamper protection)' {
        $sb = New-SandboxEnv 't8_rollback' 'staging5'
        $dllPath = Join-Path $sb.GameDir 'VERSION.dll'
        $savPath = Join-Path $sb.ProfDir 'saves\slot1.sav'
        Write-Utf8File $dllPath 'AUTHOR_V1_OLD_dirttown_mod_economy.log_CONTENT'
        $v1Hash = Get-Sha256Hex $dllPath
        $origSaveHash = Get-Sha256Hex $savPath

        $zipPath = Join-Path $sb.Root 'eco_v2.zip'
        New-ZipFromMap -ZipPath $zipPath -Entries @{
            'VERSION.dll' = 'AUTHOR_V2_NEW_dirttown_mod_economy.log_CONTENT'
            'mod_shop_prices.toml' = "v = 2`n"
        } -Prefix 'DirtTownModEconomy-v2.0.0'
        $zipBytes = [System.IO.File]::ReadAllBytes($zipPath)
        $hZip = Get-Sha256Hex $zipPath
        $sumBytes = $script:Utf8NoBom.GetBytes("$hZip  eco_v2.zip`n")
        $srv = Start-MockHttpServer -Routes @{ '/eco_v2.zip' = $zipBytes; '/SHA256SUMS.txt' = $sumBytes }
        try {
            $ctx = New-UnitCtx -Sandbox $sb -Source 'github' -BackupSaves $true
            $ctx.GitHubReleases['mod_economy'] = @{
                Found = $true; Prerelease = $false; TagName = 'v2.0.0'; HtmlUrl = "http://127.0.0.1:$($srv.Port)/rel"
                ZipAssetName = 'eco_v2.zip'; ZipDownloadUrl = "http://127.0.0.1:$($srv.Port)/eco_v2.zip"; BatDownloadUrl = ''
                Sha256SumsUrl = "http://127.0.0.1:$($srv.Port)/SHA256SUMS.txt"; Sha256Sums = @{}
            }
            $rUp = Invoke-InstallOrUpdateMod -Ctx $ctx -ModId 'mod_economy' -Interactive $false
            Assert-True $rUp.Success ("Update mod_economy failed: " + $rUp.Message)
        } finally {
            Stop-MockHttpServer $srv
        }
        $baks = @(Get-BackupList $sb.StateDir)
        Assert-True ($baks.Count -ge 1) 'Backup manifest must exist'
        $bakId = $baks[0].id
        Assert-True ([System.IO.File]::Exists((Join-Path $sb.GameDir 'mod_shop_prices.toml'))) 'Newly created toml must exist after update'

        # Modify save file after install
        Write-Utf8File $savPath 'MODIFIED_SAVE_AFTER_MOD_INSTALL'
        $modSaveHash = Get-Sha256Hex $savPath

        # Rollback WITHOUT --restore-saves -> game restored, newly created toml removed, save stays modified
        $rRb1 = Invoke-BatCli $script:BatPath @('--rollback', $bakId, '--offline', '--lang', 'en', '--skip-process-check', '--game-dir', $sb.GameDir, '--workshop-dir', $sb.WsDir, '--profile-dir', $sb.ProfDir, '--state-dir', $sb.StateDir)
        Assert-Equal 0 $rRb1.ExitCode ("Rollback without saves failed: " + $rRb1.Combined)
        Assert-Equal $v1Hash (Get-Sha256Hex $dllPath) 'VERSION.dll must be byte-exact v1 after rollback'
        Assert-True (-not [System.IO.File]::Exists((Join-Path $sb.GameDir 'mod_shop_prices.toml'))) 'Newly created mod_shop_prices.toml must be removed by rollback'
        Assert-Equal $modSaveHash (Get-Sha256Hex $savPath) 'Saves must NOT be overwritten without --restore-saves'

        # Rollback WITH --restore-saves -> saves byte-exact restored!
        $rRb2 = Invoke-BatCli $script:BatPath @('--rollback', $bakId, '--restore-saves', '--offline', '--lang', 'en', '--skip-process-check', '--game-dir', $sb.GameDir, '--workshop-dir', $sb.WsDir, '--profile-dir', $sb.ProfDir, '--state-dir', $sb.StateDir)
        Assert-Equal 0 $rRb2.ExitCode ("Rollback with saves failed: " + $rRb2.Combined)
        Assert-Equal $origSaveHash (Get-Sha256Hex $savPath) 'slot1.sav must be byte-exact original after --restore-saves'

        # Tamper backup file -> rollback MUST abort BEFORE modifying game!
        $bakDll = Join-Path $baks[0].backup_dir 'files\game\VERSION.dll'
        Write-Utf8File $bakDll 'CORRUPTED_BACKUP_BYTES'
        $rRbBad = Invoke-BatCli $script:BatPath @('--rollback', $bakId, '--offline', '--lang', 'en', '--skip-process-check', '--game-dir', $sb.GameDir, '--workshop-dir', $sb.WsDir, '--profile-dir', $sb.ProfDir, '--state-dir', $sb.StateDir)
        Assert-True ($rRbBad.ExitCode -ne 0) 'Corrupted backup must fail pre-restore SHA-256 verification'
        Assert-Equal $v1Hash (Get-Sha256Hex $dllPath) 'Game file must NOT be touched when backup SHA-256 fails'
    }

    # --------------------------------------------------------------------------
    # Test 9: --repair-clean safe vanilla launch recovery + backup & rollback
    # --------------------------------------------------------------------------
    Run-TestCase '9. --repair-clean removes all author DLLs with backup, preserves configs & foreign DLLs, supports rollback' {
        $sb = New-SandboxEnv 't9_repair' 'staging5'
        $fEco   = Join-Path $sb.GameDir 'VERSION.dll'
        $fWinmm = Join-Path $sb.GameDir 'WINMM.dll'
        $fRadio = Join-Path $sb.GameDir 'DirtRadio.exe'
        $fDxgi  = Join-Path $sb.GameDir 'dxgi.dll'
        $fFast  = Join-Path $sb.GameDir 'WinPixEventRuntime.dll'
        $fCfg   = Join-Path $sb.GameDir 'mod_shop_prices.local.toml'
        $fSkinC = Join-Path $sb.GameDir 'character_skins_config.toml'
        $fFastC = Join-Path $sb.GameDir 'fast_load_config.toml'

        Write-Utf8File $fEco   'ECO_dirttown_mod_economy.log_DATA'
        Write-Utf8File $fWinmm 'RADIO_radio_native.log_DATA'
        Write-Utf8File $fRadio 'RADIO_DirtTownRadio_EXE_DATA'
        Write-Utf8File $fDxgi  'SKINS_character_skins_config.toml_DATA'
        Write-Utf8File $fFast  'FASTLOAD_dirttown_fast_load.log_Dirt Town: Fast Load_DATA'
        Write-Utf8File $fCfg   'my_prices = true'
        Write-Utf8File $fSkinC 'my_outfit = 5'
        Write-Utf8File $fFastC 'picture_settle_ticks = 25'
        $hEco = Get-Sha256Hex $fEco
        $hDxgi = Get-Sha256Hex $fDxgi
        $hFast = Get-Sha256Hex $fFast

        $rClean = Invoke-BatCli $script:BatPath @('--repair-clean', '--offline', '--lang', 'en', '--skip-process-check', '--game-dir', $sb.GameDir, '--workshop-dir', $sb.WsDir, '--profile-dir', $sb.ProfDir, '--state-dir', $sb.StateDir)
        Assert-Equal 0 $rClean.ExitCode ("--repair-clean failed: " + $rClean.Combined)
        Assert-True (-not [System.IO.File]::Exists($fEco))   'VERSION.dll must be removed by repair-clean'
        Assert-True (-not [System.IO.File]::Exists($fWinmm)) 'WINMM.dll must be removed by repair-clean'
        Assert-True (-not [System.IO.File]::Exists($fRadio)) 'DirtRadio.exe must be removed by repair-clean'
        Assert-True (-not [System.IO.File]::Exists($fDxgi))  'dxgi.dll must be removed by repair-clean'
        Assert-True (-not [System.IO.File]::Exists($fFast))  'WinPixEventRuntime.dll must be removed by repair-clean'
        Assert-True ([System.IO.File]::Exists($fCfg))        'mod_shop_prices.local.toml must survive repair-clean'
        Assert-True ([System.IO.File]::Exists($fSkinC))      'character_skins_config.toml must survive repair-clean'
        Assert-True ([System.IO.File]::Exists($fFastC))      'fast_load_config.toml must survive repair-clean'

        $baks = @(Get-BackupList $sb.StateDir)
        Assert-True ($baks.Count -ge 1 -and $baks[0].action -eq 'repair_clean') 'repair_clean backup manifest must be created'

        # Rollback restores all 5 loader files byte-identically!
        $rBack = Invoke-BatCli $script:BatPath @('--rollback', $baks[0].id, '--offline', '--lang', 'en', '--skip-process-check', '--game-dir', $sb.GameDir, '--workshop-dir', $sb.WsDir, '--profile-dir', $sb.ProfDir, '--state-dir', $sb.StateDir)
        Assert-Equal 0 $rBack.ExitCode ("Rollback of repair-clean failed: " + $rBack.Combined)
        Assert-Equal $hEco  (Get-Sha256Hex $fEco)  'VERSION.dll restored byte-exact'
        Assert-Equal $hDxgi (Get-Sha256Hex $fDxgi) 'dxgi.dll restored byte-exact'
        Assert-Equal $hFast (Get-Sha256Hex $fFast) 'WinPixEventRuntime.dll restored byte-exact'

        # Foreign DLL must NOT be touched by repair-clean without --allow-foreign
        Write-Utf8File $fEco 'FOREIGN_RESHADE_PROXY_UNKNOWN'
        $hForeign = Get-Sha256Hex $fEco
        $rClean2 = Invoke-BatCli $script:BatPath @('--repair-clean', '--offline', '--lang', 'en', '--skip-process-check', '--game-dir', $sb.GameDir, '--workshop-dir', $sb.WsDir, '--profile-dir', $sb.ProfDir, '--state-dir', $sb.StateDir)
        Assert-Equal 0 $rClean2.ExitCode 'repair-clean with foreign DLL must skip foreign file safely'
        Assert-Equal $hForeign (Get-Sha256Hex $fEco) 'Foreign VERSION.dll must NOT be deleted without --allow-foreign'
    }

    # --------------------------------------------------------------------------
    # Installed metadata comes from the embedded catalog only.
    Run-TestCase '10. Project IDs, catalog parity and independent GitHub release channels' {
        $cat = Load-EmbeddedCatalog
        $tags = @{mod_economy='v1.3.0';character_skins='v1.3.0';fast_load='v1.1.0';dirt_radio='v0.5.0-preview.1';g350d_pack='v1.4.0'}
        Assert-Equal '76561198068633311' $cat.AuthorSteamId64 'Author changed'
        Assert-Equal 5275590 $cat.AppId 'AppID changed'
        foreach ($key in $tags.Keys) {
            $spec=Find-CatalogModById $cat $key
            Assert-Equal $tags[$key] $spec.verified_tag $key
            Assert-True ($spec.github_repo -match '^druidqwerty/DirtTown[A-Za-z0-9]+$') $spec.github_repo
            Assert-Equal ($key -eq 'dirt_radio') $spec.allow_prerelease $key
            $api='[{"tag_name":"draft","draft":true},{"tag_name":"preview","prerelease":true},{"tag_name":"stable"}]'
            $want=if($key -eq 'dirt_radio'){'preview'}else{'stable'}
            Assert-Equal $want (Parse-GitHubReleasesJson $api $spec.allow_prerelease).TagName 'Release selection'
        }
        Assert-Equal 11 (Find-CatalogModById $cat 'g350d_pack').verified_revision 'Vehicle revision'
        Assert-Equal 'DirtRadio.exe,WINMM.dll' ((Find-CatalogModById $cat 'dirt_radio').files -join ',') 'Companion must precede loader'
        Assert-True ((Find-CatalogModById $cat 'character_skins').name_ru.Contains('48')) 'Wrong wardrobe count'
        # Verify catalog.json parity with embedded catalog
        $diskCatalogText = [System.IO.File]::ReadAllText((Join-Path $script:RepoRoot 'catalog.json'), $script:Utf8NoBom)
        Assert-Equal ($diskCatalogText.Trim() -replace "`r",'') ($script:EmbeddedCatalogJson.Trim() -replace "`r",'') 'Embedded and external catalogs must match in full'
        $diskCat = ConvertFrom-Json -InputObject $diskCatalogText
        $embCat  = Load-EmbeddedCatalog
        Assert-Equal $diskCat.mods.Count $embCat.Mods.Count 'Disk catalog.json and embedded catalog must have equal mod count'
        $instSpec = Find-CatalogModById $embCat 'mod_installer'
        Assert-Equal '' $instSpec.workshop_id 'Deleted workshop_id 3862873015 must be removed from mod_installer'
        Assert-Equal 'DirtTownModInstaller.bat' $instSpec.files[0] 'mod_installer file must be DirtTownModInstaller.bat'
        foreach ($expectedWid in @('3862247526', '3862616563', '3862873969', '3864281015', '3862313240')) {
            Assert-True ($null -ne (Find-CatalogModByWorkshopId $embCat $expectedWid)) "Expected author Workshop ID $expectedWid missing"
        }
    }

    # --------------------------------------------------------------------------
    # Test 11: Fail-closed SHA256SUMS.txt on GitHub install (fetch error & empty file)
    # --------------------------------------------------------------------------
    Run-TestCase '11. Fail-closed GitHub SHA256SUMS.txt check (aborts on fetch error or empty sums)' {
        $sb = New-SandboxEnv 't11_failclosed' 'staging5'
        $paths = @{
            SteamRoot = ''; GameDir = $sb.GameDir; WorkshopDir = $sb.WsDir; WorkshopAcf = ''
            ProfileDir = $sb.ProfDir; StateDir = $sb.StateDir
            GameDirValid = $false; HasDataPack = $false; WorkshopDirValid = $false
            WorkshopAcfFound = $false; ProfileDirValid = $false; BranchInfo = $null
        }
        Update-ValidatedPaths $paths
        $ctx = @{
            ScriptPath = $script:BatPath; Lang = 'en'; Source = 'github'; BackupSaves = $false
            Offline = $false; DryRun = $false; AllowForeign = $false; ForceLocalNative = $false
            ForceBranch = $false; SkipProcessCheck = $true; Paths = $paths; Config = @{}
            Catalog = (Load-EmbeddedCatalog); State = @{ mods = @{} }
            Acf = @{ Valid = $false; AppId = 0; Installed = @{}; Details = @{} }
            SteamDetails = @{}; GitHubReleases = @{}; Evals = @()
        }

        # 11a. Unreachable SHA256SUMS.txt URL -> MUST abort fail-closed!
        $ctx.GitHubReleases['mod_economy'] = @{
            Found = $true; Prerelease = $false; TagName = 'v1.2.0'; HtmlUrl = 'http://127.0.0.1:1/rel'
            ZipAssetName = 'eco.zip'; ZipDownloadUrl = 'http://127.0.0.1:1/eco.zip'; BatDownloadUrl = ''
            Sha256SumsUrl = 'http://127.0.0.1:1/SHA256SUMS.txt'; Sha256Sums = @{}
        }
        $rFail1 = Invoke-InstallOrUpdateMod -Ctx $ctx -ModId 'mod_economy' -Interactive $false
        Assert-True (-not $rFail1.Success) 'Unreachable SHA256SUMS.txt must fail-closed'
        Assert-True ($rFail1.Message -match 'fail-closed') ("Expected fail-closed message, got: " + $rFail1.Message)
        Assert-True (-not [System.IO.File]::Exists((Join-Path $sb.GameDir 'VERSION.dll'))) 'No game files may be written on fail-closed abort'

        if ($NoNetwork) {
            $script:Routes = @{ '/SHA256SUMS.txt' = $script:Utf8NoBom.GetBytes("# empty checksums`n") }
            try {
                $rFail2 = Invoke-InstallOrUpdateMod -Ctx $ctx -ModId 'mod_economy'
                Assert-True (-not $rFail2.Success -and $rFail2.Message -match 'empty|no valid SHA-256') $rFail2.Message
                Assert-True (-not [IO.File]::Exists((Join-Path $sb.GameDir 'VERSION.dll'))) 'Empty sums must block install'
            } finally { $script:Routes = @{} }
            return
        }
        # 11b. Local loopback HTTP server returning 200 OK with empty/comment-only SHA256SUMS.txt -> MUST abort fail-closed!
        $listener = New-Object System.Net.Sockets.TcpListener([System.Net.IPAddress]::Loopback, 0)
        $listener.Start()
        try {
            $port = ([System.Net.IPEndPoint]$listener.LocalEndpoint).Port
            $acceptTask = $listener.AcceptTcpClientAsync()
            $ctx.GitHubReleases['mod_economy'] = @{
                Found = $true; Prerelease = $false; TagName = 'v1.2.0'; HtmlUrl = "http://127.0.0.1:$port/rel"
                ZipAssetName = 'eco.zip'; ZipDownloadUrl = "http://127.0.0.1:$port/eco.zip"; BatDownloadUrl = ''
                Sha256SumsUrl = "http://127.0.0.1:$port/SHA256SUMS.txt"; Sha256Sums = @{}
            }
            $rs = [PowerShell]::Create()
            [void]$rs.AddScript({
                param($t)
                $client = $t.GetAwaiter().GetResult()
                try {
                    $ns = $client.GetStream()
                    $buf = New-Object byte[] 2048
                    [void]$ns.Read($buf, 0, $buf.Length)
                    $body = "# empty checksums`n"
                    $hdr = "HTTP/1.1 200 OK`r`nContent-Type: text/plain`r`nContent-Length: $($body.Length)`r`nConnection: close`r`n`r`n$body"
                    $bytes = [System.Text.Encoding]::ASCII.GetBytes($hdr)
                    $ns.Write($bytes, 0, $bytes.Length)
                    $ns.Flush()
                } finally {
                    $client.Close()
                }
            }).AddArgument($acceptTask)
            $asyncHandle = $rs.BeginInvoke()
            try {
                $rFail2 = Invoke-InstallOrUpdateMod -Ctx $ctx -ModId 'mod_economy' -Interactive $false
                Assert-True (-not $rFail2.Success) 'Empty SHA256SUMS.txt must fail-closed'
                Assert-True ($rFail2.Message -match 'empty|no valid SHA-256|fail-closed') ("Expected empty sums fail-closed message, got: " + $rFail2.Message)
                Assert-True (-not [System.IO.File]::Exists((Join-Path $sb.GameDir 'VERSION.dll'))) 'No game files may be written when SHA256SUMS.txt is empty'
            } finally {
                try { $rs.EndInvoke($asyncHandle) } catch {}
                $rs.Dispose()
            }
        } finally {
            $listener.Stop()
        }
    }

    # --------------------------------------------------------------------------
    # Test 12: Pending Steam staging5 switch (UserConfig=staging5, MountedConfig empty)
    # --------------------------------------------------------------------------
    Run-TestCase '12. Pending Steam branch switch (UserConfig=staging5, MountedConfig empty) warns & blocks DLL install' {
        $sb = New-SandboxEnv 't12_pending_branch' ''
        $pendingAcf = @"
"AppState"
{
	"appid"		"5275590"
	"name"		"Dirt Town"
	"StateFlags"		"4"
	"buildid"		"27634278"
	"UserConfig"
	{
		"language"		"russian"
		"BetaKey"		"staging5"
	}
	"MountedConfig"
	{
		"language"		"russian"
	}
}
"@
        Write-Utf8File (Join-Path $sb.SteamApps 'appmanifest_5275590.acf') $pendingAcf

        $parsed = Parse-AppManifestAcf $pendingAcf
        Assert-Equal 'public' $parsed.EffectiveBranch 'MountedConfig with empty BetaKey must report public branch'
        Assert-True (-not $parsed.IsStaging5) 'Pending switch must NOT set IsStaging5 = $true'
        Assert-True $parsed.PendingSwitch 'PendingSwitch must be $true when UserConfig=staging5 and MountedConfig has no BetaKey'

        # Fallback check: when MountedConfig is completely absent, UserConfig=staging5 still works
        $noMountedAcf = @"
"AppState"
{
	"appid"		"5275590"
	"UserConfig"
	{
		"BetaKey"		"staging5"
	}
}
"@
        $parsedFallback = Parse-AppManifestAcf $noMountedAcf
        Assert-True $parsedFallback.IsStaging5 'Missing MountedConfig should fall back to UserConfig.BetaKey'

        $rStat = Invoke-BatCli $script:BatPath @('--status', '--offline', '--lang', 'en', '--game-dir', $sb.GameDir, '--workshop-dir', $sb.WsDir, '--profile-dir', $sb.ProfDir, '--state-dir', $sb.StateDir)
        Assert-Equal 0 $rStat.ExitCode 'Status on pending branch should exit 0'
        Assert-True ($rStat.StdOut -match 'download is not finished yet') 'Dashboard must warn about unfinished staging5 download'
        Assert-True (-not ($rStat.StdOut -match 'staging5 \[OK\]')) 'Dashboard must NOT show staging5 [OK] while pending'

        $rDiag = Invoke-BatCli $script:BatPath @('--diagnose', '--offline', '--lang', 'en', '--game-dir', $sb.GameDir, '--workshop-dir', $sb.WsDir, '--profile-dir', $sb.ProfDir, '--state-dir', $sb.StateDir)
        Assert-Equal 0 $rDiag.ExitCode 'Diagnose on pending branch should exit 0'
        Assert-True ($rDiag.StdOut -match 'download is not finished yet') 'Diagnose must warn about unfinished staging5 download'

        # Verify DLL mod install is blocked when staging5 switch is still pending
        $wsEco = Join-Path $sb.WsDir '3862247526'
        Write-Utf8File (Join-Path $wsEco 'README.txt') 'guide-only'
        $rBlk = Invoke-BatCli $script:BatPath @('--install', 'mod_economy', '--source', 'github', '--offline', '--lang', 'en', '--skip-process-check', '--game-dir', $sb.GameDir, '--workshop-dir', $sb.WsDir, '--profile-dir', $sb.ProfDir, '--state-dir', $sb.StateDir)
        Assert-True ($rBlk.ExitCode -ne 0) 'DLL install MUST be blocked when staging5 switch is still pending'
        Assert-True ($rBlk.StdOut -match 'download is not finished yet') 'Block message must explain pending staging5 switch'
    }

    # --------------------------------------------------------------------------
    # Test 13: Batch --install all & interactive [1]->[A] cleanly skip ManagedBySteam g350d_pack
    # --------------------------------------------------------------------------
    Run-TestCase '13. Batch --install all & interactive [1]->[A] cleanly skip Steam-subscribed g350d_pack' {
        $sb = New-SandboxEnv 't13_batch_all' 'staging5'
        Write-Utf8File (Join-Path $sb.WsDir '3862247526\README.txt') 'guide-only'
        Write-Utf8File (Join-Path $sb.WsDir '3862616563\README.txt') 'guide-only'
        Write-Utf8File (Join-Path $sb.WsDir '3862873969\README.txt') 'guide-only'
        Write-Utf8File (Join-Path $sb.WsDir '3864281015\README.txt') 'guide-only'
        Write-Utf8File (Join-Path $sb.WsDir '3862313240\mod.toml') "id = 'dq_g350d_45'`n"
        $acfText = @"
"AppWorkshop"
{
	"appid"		"5275590"
	"WorkshopItemsInstalled"
	{
		"3862313240"
		{
			"size"		"50000"
			"timeupdated"		"1798000000"
			"manifest"		"999"
		}
	}
}
"@
        Write-Utf8File $sb.WsAcf $acfText

        $rAllWs = Invoke-BatCli $script:BatPath @('--install','all','--source','workshop','--offline','--lang','en','--skip-process-check','--game-dir',$sb.GameDir,'--workshop-dir',$sb.WsDir,'--profile-dir',$sb.ProfDir,'--state-dir',$sb.StateDir)
        Assert-True ($rAllWs.ExitCode -eq 2 -and $rAllWs.StdOut.Contains('--source github')) 'Explicit legacy source must fail clearly'
        Assert-True (!(Test-Path (Join-Path $sb.StateDir 'backups'))) 'No legacy write'

        # 13b. CLI --install all --source github -> g350d_pack is skipped (NOT DuplicateBlocked!), while explicit single --install g350d_pack still blocks
        $rAllGh = Invoke-BatCli $script:BatPath @('--install', 'all', '--source', 'github', '--offline', '--lang', 'en', '--skip-process-check', '--game-dir', $sb.GameDir, '--workshop-dir', $sb.WsDir, '--profile-dir', $sb.ProfDir, '--state-dir', $sb.StateDir)
        Assert-True ($rAllGh.StdOut -match '\[g350d_pack\].*skipped: legacy Workshop copy') '--install all under github source must skip g350d_pack cleanly'
        Assert-True (-not ($rAllGh.StdOut -match '\[g350d_pack\].*BLOCKED')) '--install all must NOT emit DuplicateBlocked for g350d_pack'

        $rSingleGh = Invoke-BatCli $script:BatPath @('--install', 'g350d_pack', '--source', 'github', '--offline', '--lang', 'en', '--skip-process-check', '--game-dir', $sb.GameDir, '--workshop-dir', $sb.WsDir, '--profile-dir', $sb.ProfDir, '--state-dir', $sb.StateDir)
        Assert-True ($rSingleGh.ExitCode -ne 0) 'Explicit single --install g350d_pack --source github must still block'

        # 13c. Interactive [1] -> [A] -> y under github source skips g350d_pack cleanly without prompting/erroring on it
        $rMenuAll = Invoke-BatCli $script:BatPath @('--source', 'github', '--offline', '--lang', 'en', '--skip-process-check', '--game-dir', $sb.GameDir, '--workshop-dir', $sb.WsDir, '--profile-dir', $sb.ProfDir, '--state-dir', $sb.StateDir) -StdInText "1`nA`ny`n0`n"
        Assert-Equal 0 $rMenuAll.ExitCode ("Interactive [1]->[A] must exit 0: " + $rMenuAll.Combined)
        Assert-True ($rMenuAll.StdOut -match '\[g350d_pack\].*skipped: legacy Workshop copy') 'Interactive [1]->[A] must skip Steam-subscribed g350d_pack cleanly'
        Assert-True (-not ($rMenuAll.Combined -match '\[FATAL\]')) 'Interactive [1]->[A] must never crash with [FATAL]'
    }

    # --------------------------------------------------------------------------
    # Test 14: EOF in interactive submenus exits cleanly with code 0 (zero [FATAL])
    # --------------------------------------------------------------------------
    Run-TestCase '14. Redirected stdin EOF in submenus (1, 2, 3, 4, 6, 7) exits 0 with zero [FATAL]' {
        $sb = New-SandboxEnv 't14_eof' 'staging5'
        foreach ($inputSeq in @("1`n", "2`n", "3`n", "3`nA`n", "4`n", "6`n", "6`n1`n", "7`n")) {
            $r = Invoke-BatCli $script:BatPath @('--offline', '--lang', 'en', '--game-dir', $sb.GameDir, '--workshop-dir', $sb.WsDir, '--profile-dir', $sb.ProfDir, '--state-dir', $sb.StateDir) -StdInText $inputSeq
            Assert-Equal 0 $r.ExitCode ("EOF after input '$($inputSeq.Trim())' must exit 0, got: " + $r.Combined)
            Assert-True (-not ($r.Combined -match '\[FATAL\]')) ("EOF after '$($inputSeq.Trim())' must NOT print [FATAL]: " + $r.Combined)
            Assert-True (-not ($r.Combined -match 'null-valued expression')) ("EOF after '$($inputSeq.Trim())' must NOT hit null-ref crash: " + $r.Combined)
        }
    }

    # --------------------------------------------------------------------------
    # Test 16: local legacy metadata compatibility
    # --------------------------------------------------------------------------
    Run-TestCase '16. Legacy Workshop entries, on-disk copies, catalog parity and migration hints' {
        # 16a. Catalog flags parity between catalog.json and embedded catalog
        $diskCatalogText = [System.IO.File]::ReadAllText((Join-Path $script:RepoRoot 'catalog.json'), $script:Utf8NoBom)
        Assert-Equal ($diskCatalogText.Trim() -replace "`r",'') ($script:EmbeddedCatalogJson.Trim() -replace "`r",'') 'Embedded and external catalogs must match in full'
        $diskCat = ConvertFrom-Json -InputObject $diskCatalogText
        $embCat  = Load-EmbeddedCatalog
        $expectedGuide = @{
            'mod_economy'     = $true
            'dirt_radio'      = $true
            'character_skins' = $true
            'fast_load'       = $true
            'g350d_pack'      = $false
            'mod_installer'   = $false
        }
        foreach ($mid in $expectedGuide.Keys) {
            $want = $expectedGuide[$mid]
            $dm = $diskCat.mods | Where-Object { $_.id -eq $mid } | Select-Object -First 1
            Assert-True ($null -ne $dm) "catalog.json missing $mid"
            Assert-Equal $want ([bool]$dm.workshop_guide_only) "catalog.json workshop_guide_only mismatch for $mid"
            $em = Find-CatalogModById $embCat $mid
            Assert-True ($null -ne $em) "Embedded catalog missing $mid"
            Assert-Equal $want ([bool]$em.workshop_guide_only) "Embedded catalog workshop_guide_only mismatch for $mid"
        }

        # 16b. Legacy remote catalog JSON without workshop_guide_only safely defaults to $false for new mods,
        # preserves embedded $true for existing guide-only mods when omitted, and respects explicit values
        $mergeCat = Load-EmbeddedCatalog
        $legacyJson = '{"author_steam_id64":"76561198068633311","app_id":5275590,"mods":[{"id":"mod_economy","workshop_id":"3862247526","github_repo":"druidqwerty/DirtTownModEconomy","files":["VERSION.dll","mod_shop_prices.toml"]},{"id":"legacy_mod","workshop_id":"111"},{"id":"explicit_guide","workshop_id":"222","workshop_guide_only":true}]}'
        Assert-True (Merge-RemoteCatalog $mergeCat $legacyJson) 'Merge-RemoteCatalog should accept valid author JSON'
        Assert-Equal $true  ([bool](Find-CatalogModById $mergeCat 'mod_economy').workshop_guide_only) 'Existing embedded workshop_guide_only=true must survive legacy remote JSON without that field'
        Assert-Equal $false ([bool](Find-CatalogModById $mergeCat 'legacy_mod').workshop_guide_only) 'Missing workshop_guide_only on new mod must default to $false'
        Assert-Equal $true  ([bool](Find-CatalogModById $mergeCat 'explicit_guide').workshop_guide_only) 'Explicit workshop_guide_only=true must be preserved'

        # A stale subscription record without files must not block the native release.
        $sb=New-SandboxEnv 'oldWorkshop'
        Write-Utf8File $sb.WsAcf '"AppWorkshop" { "appid" "5275590" "WorkshopItemDetails" { "3862313240" { "manifest" "99" } } }'
        $ctx=New-UnitCtx $sb 'github' -Offline $true
        $spec=Find-CatalogModById $ctx.Catalog 'g350d_pack'
        $record=Invoke-EvaluateSingleMod $ctx $spec
        Assert-True ($record.WorkshopInAcf -and !$record.InstalledInGame -and $record.Warnings.Count -eq 1) 'Stale ACF is informative, not a subscription'
        Write-Utf8File (Join-Path $sb.ProfDir 'workshop-mods\3862313240\mod.toml') 'legacy'
        $cache=Invoke-EvaluateSingleMod $ctx $spec
        Assert-True ($cache.Status -eq 'ManagedBySteam' -and !$cache.LocalDuplicateWarning) 'Detect an actual profile Workshop copy'
        Write-Utf8File (Join-Path $sb.ProfDir 'mods\dq_g350d_45\mod.toml') 'hand edited'
        $two=Invoke-EvaluateSingleMod $ctx $spec
        Assert-True ($two.LocalDuplicateWarning -and $two.Status -eq 'ManagedBySteam') 'Duplicate ignored'
        Write-Utf8File (Join-Path $sb.WsDir '3862313240\mod.toml') 'workshop'
        $both = Invoke-EvaluateSingleMod $ctx $spec
        Assert-True ($both.LegacyPaths.Count -eq 2 -and $both.LocalDuplicateWarning) 'Do not ignore the profile cache or Steam content copy'
        $deny = Invoke-UninstallMod $ctx $spec.id
        Assert-True (!$deny.Success -and $deny.ForeignBlocked) 'Uninstall would delete an ambiguous local copy'
        Assert-Equal 'hand edited' ([IO.File]::ReadAllText((Join-Path $sb.ProfDir 'mods\dq_g350d_45\mod.toml'))) 'Uninstall changed local files'
        $cli=@('--game-dir',$sb.GameDir,'--workshop-dir',$sb.WsDir,'--profile-dir',$sb.ProfDir,'--state-dir',$sb.StateDir,'--offline')
        foreach($language in 'ru','en') {
            $r=Invoke-BatCli $script:BatPath ($cli+@('--lang',$language,'--source','workshop','--install','character_skins'))
            Assert-True ($r.ExitCode -eq 2 -and $r.StdOut.Contains('--source github') -and !$r.StdOut.Contains('Missing required file')) $r.Combined
        }
    }

    Run-TestCase '15. A new DLL alone cannot mark old prices, skins or radio as current' {
        $sb = New-SandboxEnv 'mixed'
        $ctx = New-UnitCtx $sb 'github' -Offline $true
        foreach ($mid in 'mod_economy','character_skins','dirt_radio') {
            $spec = Find-CatalogModById $ctx.Catalog $mid
            $dll = @($spec.files | Where-Object { $_ -like '*.dll' })[0]
            $side = if ($mid -eq 'dirt_radio') { 'DirtRadio.exe' } else { $spec.text_config_files[0] }
            $dest = Join-RelPath $sb.GameDir $dll
            Write-Utf8File $dest ('new loader ' + $spec.binary_markers[$dll][0])
            Write-Utf8File (Join-RelPath $sb.GameDir $side) 'old DirtTownRadio'
            $expected = @{}; $expected[$dll]=Get-Sha256Hex $dest; $expected[$side]='b'*64
            $spec.verified_files=$expected
            $ctx.GitHubReleases[$mid]=@{Found=$true;TagName=$spec.verified_tag;ZipDownloadUrl='fake';Sha256Sums=$expected}
            $m=Invoke-EvaluateSingleMod $ctx $spec
            Assert-True ($m.Status -eq 'UpdateAvailable' -and $m.IncompleteSet -and $m.Warnings.Count) "Unchecked partial install: $mid"
            Assert-True ($m.InGameVersionLabel -ne $spec.verified_tag) 'False current version'
            if ($mid -eq 'character_skins') {
                $expected[$side]=Get-Sha256Hex (Join-RelPath $sb.GameDir $side)
                Write-Utf8File (Join-Path $sb.GameDir 'character_skins\gear_01.skin') 'single mesh'
                Assert-True (Invoke-EvaluateSingleMod $ctx $spec).IncompleteSet 'Missing 48-outfit resources'
            }
        }
    }

    # --------------------------------------------------------------------------
    # Test 17: Sibling local bundle auto-detection, offline install all, protected configs & rollback
    # --------------------------------------------------------------------------
    Run-TestCase '17. Local bundle auto-detection, --status, --install all --offline, protected configs & rollback' {
        $sb = New-SandboxEnv 't17_bundle_all' 'staging5'
        $bDir = Join-Path $sb.Root 'DirtTownModPack_v1.0.0'
        $bundle = New-TestBundle -BundleDir $bDir -PackVersion 'v1.0.0'
        $sibBat = Join-Path $bDir 'DirtTownModInstaller.bat'
        [System.IO.File]::Copy($script:BatPath, $sibBat, $true)

        # Protected user configs must survive bundle install and rollback
        $localEcoCfg = Join-Path $sb.GameDir 'mod_shop_prices.local.toml'
        $userSkinCfg = Join-Path $sb.GameDir 'character_skins_config.toml'
        $userFastCfg = Join-Path $sb.GameDir 'fast_load_config.toml'
        Write-Utf8File $localEcoCfg "my_custom_price = 12345`n"
        Write-Utf8File $userSkinCfg "selected_outfit = 19`n"
        Write-Utf8File $userFastCfg "picture_settle_ticks = 25`n"
        $hLocalEcoCfg = Get-Sha256Hex $localEcoCfg
        $hUserSkinCfg = Get-Sha256Hex $userSkinCfg
        $hUserFastCfg = Get-Sha256Hex $userFastCfg

        # Auto-detect sibling bundle WITHOUT --source and WITHOUT --offline (must skip network & default to bundle)
        $rStatEn = Invoke-BatCli $sibBat @('--status', '--lang', 'en', '--game-dir', $sb.GameDir, '--workshop-dir', $sb.WsDir, '--profile-dir', $sb.ProfDir, '--state-dir', $sb.StateDir)
        Assert-Equal 0 $rStatEn.ExitCode ("Sibling bundle --status (en) failed: " + $rStatEn.Combined)
        Assert-True ($rStatEn.StdOut -match 'Local Bundle Archive \(Pack v1\.0\.0, offline\)') ("Expected EN bundle source label: " + $rStatEn.StdOut)
        Assert-True ($rStatEn.StdOut -match 'Pack v1\.3\.0' -and $rStatEn.StdOut -match 'Pack v2\.0\.0') 'Status must show Pack <tag> versions'
        Assert-True ($rStatEn.StdOut -match '\[g350d_pack\][\s\S]{0,160}Ready to install') 'Unsubscribed g350d_pack in bundle must show Ready to install'

        $rStatRu = Invoke-BatCli $sibBat @('--status', '--lang', 'ru', '--game-dir', $sb.GameDir, '--workshop-dir', $sb.WsDir, '--profile-dir', $sb.ProfDir, '--state-dir', $sb.StateDir)
        Assert-Equal 0 $rStatRu.ExitCode 'Sibling bundle --status (ru) failed'
        Assert-True ($rStatRu.StdOut -match 'Локальный архив \(Pack v1\.0\.0, оффлайн\)') ("Expected RU bundle source label: " + $rStatRu.StdOut)

        # Install all 5 mods from sibling bundle offline
        $rAll = Invoke-BatCli $sibBat @('--install', 'all', '--offline', '--lang', 'en', '--skip-process-check', '--game-dir', $sb.GameDir, '--workshop-dir', $sb.WsDir, '--profile-dir', $sb.ProfDir, '--state-dir', $sb.StateDir)
        Assert-Equal 0 $rAll.ExitCode ("Bundle --install all failed: " + $rAll.Combined)

        Assert-Equal $bundle.Hashes['GameFolder/VERSION.dll'] (Get-Sha256Hex (Join-Path $sb.GameDir 'VERSION.dll')) 'VERSION.dll SHA-256 mismatch'
        Assert-Equal $bundle.Hashes['GameFolder/mod_shop_prices.toml'] (Get-Sha256Hex (Join-Path $sb.GameDir 'mod_shop_prices.toml')) 'mod_shop_prices.toml SHA-256 mismatch'
        Assert-Equal $bundle.Hashes['GameFolder/WINMM.dll'] (Get-Sha256Hex (Join-Path $sb.GameDir 'WINMM.dll')) 'WINMM.dll SHA-256 mismatch'
        Assert-Equal $bundle.Hashes['GameFolder/DirtRadio.exe'] (Get-Sha256Hex (Join-Path $sb.GameDir 'DirtRadio.exe')) 'DirtRadio.exe SHA-256 mismatch'
        Assert-Equal $bundle.Hashes['GameFolder/dxgi.dll'] (Get-Sha256Hex (Join-Path $sb.GameDir 'dxgi.dll')) 'dxgi.dll SHA-256 mismatch'
        Assert-Equal $bundle.Hashes['GameFolder/character_skins/skins.toml'] (Get-Sha256Hex (Join-Path $sb.GameDir 'character_skins\skins.toml')) 'skins.toml SHA-256 mismatch'
        Assert-Equal $bundle.Hashes['GameFolder/character_skins/meshes/crew_01.skin'] (Get-Sha256Hex (Join-Path $sb.GameDir 'character_skins\meshes\crew_01.skin')) 'crew_01.skin SHA-256 mismatch'
        Assert-Equal $bundle.Hashes['GameFolder/WinPixEventRuntime.dll'] (Get-Sha256Hex (Join-Path $sb.GameDir 'WinPixEventRuntime.dll')) 'WinPixEventRuntime.dll SHA-256 mismatch'
        Assert-Equal $bundle.Hashes['UserModsFolder/dq_g350d_45/mod.toml'] (Get-Sha256Hex (Join-Path $sb.ProfDir 'mods\dq_g350d_45\mod.toml')) 'g350d mod.toml SHA-256 mismatch'
        Assert-Equal $bundle.Hashes['UserModsFolder/dq_g350d_45/assets/g350d.mesh'] (Get-Sha256Hex (Join-Path $sb.ProfDir 'mods\dq_g350d_45\assets\g350d.mesh')) 'g350d.mesh SHA-256 mismatch'

        # Protected configs preserved
        Assert-Equal $hLocalEcoCfg (Get-Sha256Hex $localEcoCfg) 'mod_shop_prices.local.toml must be preserved'
        Assert-Equal $hUserSkinCfg (Get-Sha256Hex $userSkinCfg) 'character_skins_config.toml must be preserved'
        Assert-Equal $hUserFastCfg (Get-Sha256Hex $userFastCfg) 'fast_load_config.toml must be preserved'

        # State recorded with source = 'bundle'
        $st = Load-InstalledState $sb.StateDir
        foreach ($mid in @('mod_economy', 'dirt_radio', 'character_skins', 'fast_load', 'g350d_pack')) {
            Assert-True ($st.mods.ContainsKey($mid)) "installed_state.json missing $mid"
            Assert-Equal 'bundle' $st.mods[$mid].source "$mid source must be 'bundle'"
        }

        # Post-install --status shows Installed (up to date) and Installed locally
        $rPost = Invoke-BatCli $sibBat @('--status', '--offline', '--lang', 'en', '--game-dir', $sb.GameDir, '--workshop-dir', $sb.WsDir, '--profile-dir', $sb.ProfDir, '--state-dir', $sb.StateDir)
        Assert-Equal 0 $rPost.ExitCode 'Post-install bundle --status failed'
        Assert-True ($rPost.StdOut -match '\[mod_economy\][\s\S]{0,160}Installed \(up to date\)') 'mod_economy must be Installed (up to date)'
        Assert-True ($rPost.StdOut -match '\[character_skins\][\s\S]{0,160}Installed \(up to date\)') 'character_skins must be Installed (up to date)'
        Assert-True ($rPost.StdOut -match '\[fast_load\][\s\S]{0,160}Installed \(up to date\)') 'fast_load must be Installed (up to date)'
        Assert-True ($rPost.StdOut -match '\[g350d_pack\][\s\S]{0,160}Installed locally') 'g350d_pack must be Installed locally'

        # Cycle [5] in interactive menu: bundle -> github -> bundle -> github; config.json must NEVER save 'bundle'
        $rCyc = Invoke-BatCli $sibBat @('--offline', '--lang', 'en', '--game-dir', $sb.GameDir, '--workshop-dir', $sb.WsDir, '--profile-dir', $sb.ProfDir, '--state-dir', $sb.StateDir) -StdInText "5`n5`n5`n0`n"
        Assert-Equal 0 $rCyc.ExitCode ("Interactive [5] bundle cycle failed: " + $rCyc.Combined)
        Assert-True (-not ($rCyc.Combined -match '\[FATAL\]')) 'Interactive [5] cycle must not crash'
        $cfgPath = Join-Path $sb.StateDir 'config.json'
        if ([System.IO.File]::Exists($cfgPath)) {
            $cfgText = [System.IO.File]::ReadAllText($cfgPath, $script:Utf8NoBom)
            Assert-True (-not ($cfgText -match '"bundle"')) 'config.json MUST NEVER persist source = "bundle"'
        }

        # Rollback character_skins backup -> removes dxgi.dll & character_skins/ while preserving user config
        $baks = @(Get-BackupList $sb.StateDir)
        $skinBak = $baks | Where-Object { $_.mod_id -eq 'character_skins' } | Select-Object -First 1
        Assert-True ($null -ne $skinBak) 'character_skins backup must exist'
        $rRb = Invoke-BatCli $sibBat @('--rollback', $skinBak.id, '--offline', '--lang', 'en', '--skip-process-check', '--game-dir', $sb.GameDir, '--workshop-dir', $sb.WsDir, '--profile-dir', $sb.ProfDir, '--state-dir', $sb.StateDir)
        Assert-Equal 0 $rRb.ExitCode ("Bundle rollback failed: " + $rRb.Combined)
        Assert-True (-not [System.IO.File]::Exists((Join-Path $sb.GameDir 'dxgi.dll'))) 'dxgi.dll must be removed after rollback'
        Assert-True (-not [System.IO.Directory]::Exists((Join-Path $sb.GameDir 'character_skins'))) 'character_skins/ must be removed after rollback'
        Assert-Equal $hUserSkinCfg (Get-Sha256Hex $userSkinCfg) 'character_skins_config.toml must survive rollback'

        # Explicit --source bundle without any bundle present fails cleanly (RU & EN)
        $rNoBundleEn = Invoke-BatCli $script:BatPath @('--status', '--source', 'bundle', '--offline', '--lang', 'en', '--game-dir', $sb.GameDir, '--workshop-dir', $sb.WsDir, '--profile-dir', $sb.ProfDir, '--state-dir', $sb.StateDir)
        Assert-True ($rNoBundleEn.ExitCode -ne 0) '--source bundle without bundle must fail (en)'
        Assert-True ($rNoBundleEn.StdOut -match 'PACK_MANIFEST\.json') 'Missing bundle error must mention PACK_MANIFEST.json (en)'
        $rNoBundleRu = Invoke-BatCli $script:BatPath @('--status', '--source', 'bundle', '--offline', '--lang', 'ru', '--game-dir', $sb.GameDir, '--workshop-dir', $sb.WsDir, '--profile-dir', $sb.ProfDir, '--state-dir', $sb.StateDir)
        Assert-True ($rNoBundleRu.ExitCode -ne 0) '--source bundle without bundle must fail (ru)'
        Assert-True ($rNoBundleRu.StdOut -match 'PACK_MANIFEST\.json') 'Missing bundle error must mention PACK_MANIFEST.json (ru)'
    }

    # --------------------------------------------------------------------------
    # Test 18: Bundle mode Workshop duplicate protection for g350d_pack
    # --------------------------------------------------------------------------
    Run-TestCase '18. Bundle mode Workshop duplicate protection for g350d_pack (skip on all, block single, allow --force-local-native)' {
        $sb = New-SandboxEnv 't18_bundle_g350d' 'staging5'
        $bDir = Join-Path $sb.Root 'PackDir'
        $bundle = New-TestBundle -BundleDir $bDir -PackVersion 'v1.0.0'

        # Subscribe g350d_pack (3862313240) in Steam Workshop
        Write-Utf8File (Join-Path $sb.WsDir '3862313240\mod.toml') "id = 'dq_g350d_45'`n"
        $acfText = @"
"AppWorkshop"
{
	"appid"		"5275590"
	"WorkshopItemsInstalled"
	{
		"3862313240"
		{
			"size"		"50000"
			"timeupdated"		"1798000000"
			"manifest"		"999"
		}
	}
}
"@
        Write-Utf8File $sb.WsAcf $acfText

        # 18a. --install all --bundle-dir <dir> installs 4 DLL mods and cleanly skips g350d_pack
        $rAll = Invoke-BatCli $script:BatPath @('--install', 'all', '--bundle-dir', $bDir, '--offline', '--lang', 'en', '--skip-process-check', '--game-dir', $sb.GameDir, '--workshop-dir', $sb.WsDir, '--profile-dir', $sb.ProfDir, '--state-dir', $sb.StateDir)
        Assert-Equal 0 $rAll.ExitCode ("Bundle --install all with subscribed g350d_pack failed: " + $rAll.Combined)
        Assert-True ($rAll.StdOut -match '\[g350d_pack\].*skipped: legacy Workshop copy') 'g350d_pack must be skipped cleanly in batch bundle install'
        Assert-True ([System.IO.File]::Exists((Join-Path $sb.GameDir 'VERSION.dll'))) 'VERSION.dll must be installed'
        Assert-True ([System.IO.File]::Exists((Join-Path $sb.GameDir 'WINMM.dll'))) 'WINMM.dll must be installed'
        Assert-True ([System.IO.File]::Exists((Join-Path $sb.GameDir 'dxgi.dll'))) 'dxgi.dll must be installed'
        Assert-True ([System.IO.File]::Exists((Join-Path $sb.GameDir 'WinPixEventRuntime.dll'))) 'WinPixEventRuntime.dll must be installed'
        Assert-True (-not [System.IO.Directory]::Exists((Join-Path $sb.ProfDir 'mods\dq_g350d_45'))) 'Batch bundle install must NOT create duplicate mods\dq_g350d_45'

        # 18b. Single --install g350d_pack --source bundle blocks without --force-local-native
        $rBlk = Invoke-BatCli $script:BatPath @('--install', 'g350d_pack', '--source', 'bundle', '--bundle-dir', $bDir, '--offline', '--lang', 'en', '--skip-process-check', '--game-dir', $sb.GameDir, '--workshop-dir', $sb.WsDir, '--profile-dir', $sb.ProfDir, '--state-dir', $sb.StateDir)
        Assert-True ($rBlk.ExitCode -ne 0) 'Single bundle install of subscribed g350d_pack MUST block without --force-local-native'
        Assert-True ($rBlk.StdOut -match 'BLOCKED') 'Output must explicitly report duplicate block'
        Assert-True (-not [System.IO.Directory]::Exists((Join-Path $sb.ProfDir 'mods\dq_g350d_45'))) 'Blocked single install must NOT create mods\dq_g350d_45'

        # 18c. Single --install g350d_pack --source bundle --force-local-native succeeds
        $rForce = Invoke-BatCli $script:BatPath @('--install', 'g350d_pack', '--source', 'bundle', '--bundle-dir', $bDir, '--force-local-native', '--offline', '--lang', 'en', '--skip-process-check', '--game-dir', $sb.GameDir, '--workshop-dir', $sb.WsDir, '--profile-dir', $sb.ProfDir, '--state-dir', $sb.StateDir)
        Assert-Equal 0 $rForce.ExitCode ("Forced local g350d_pack bundle install failed: " + $rForce.Combined)
        Assert-Equal $bundle.Hashes['UserModsFolder/dq_g350d_45/mod.toml'] (Get-Sha256Hex (Join-Path $sb.ProfDir 'mods\dq_g350d_45\mod.toml')) 'Forced g350d_pack mod.toml must match bundle hash'
    }

    # --------------------------------------------------------------------------
    # Test 19: Fail-closed tamper detection in bundle mode
    # --------------------------------------------------------------------------
    Run-TestCase '19. Fail-closed tamper detection in bundle mode (mutated file, manifest vs SHA256SUMS conflict, missing binary hash, unsafe root)' {
        # 19a. Mutated file on disk vs manifest/SHA256SUMS -> abort without writing game files
        $sbA = New-SandboxEnv 't19a_mutated' 'staging5'
        $bDirA = Join-Path $sbA.Root 'PackA'
        [void](New-TestBundle -BundleDir $bDirA -PackVersion 'v1.0.0')
        Write-Utf8File (Join-Path $bDirA 'GameFolder\VERSION.dll') 'TAMPERED_EVIL_DLL_BYTES'

        $rA = Invoke-BatCli $script:BatPath @('--install', 'mod_economy', '--source', 'bundle', '--bundle-dir', $bDirA, '--offline', '--lang', 'en', '--skip-process-check', '--game-dir', $sbA.GameDir, '--workshop-dir', $sbA.WsDir, '--profile-dir', $sbA.ProfDir, '--state-dir', $sbA.StateDir)
        Assert-True ($rA.ExitCode -ne 0) 'Mutated bundle file must abort install'
        Assert-True ($rA.StdOut -match 'SHA-256 mismatch') ("Expected SHA-256 mismatch message, got: " + $rA.StdOut)
        Assert-True (-not [System.IO.File]::Exists((Join-Path $sbA.GameDir 'VERSION.dll'))) 'Mutated bundle file must NOT be copied to game dir'

        # 19b. Conflicting SHA256SUMS.txt vs PACK_MANIFEST.json -> HashConflict = $true, fail-closed abort
        $sbB = New-SandboxEnv 't19b_conflict' 'staging5'
        $bDirB = Join-Path $sbB.Root 'PackB'
        $bB = New-TestBundle -BundleDir $bDirB -PackVersion 'v1.0.0'
        $badHex = 'f' * 64
        $sumsPathB = Join-Path $bDirB 'SHA256SUMS.txt'
        $sumsTextB = [System.IO.File]::ReadAllText($sumsPathB, $script:Utf8NoBom)
        $sumsTextB = $sumsTextB.Replace($bB.Hashes['GameFolder/VERSION.dll'], $badHex)
        Write-Utf8File $sumsPathB $sumsTextB

        $bInfoB = Find-LocalBundleInfo -ScriptPath '' -BundleDirOverride $bDirB
        Assert-True $bInfoB.Valid 'Bundle with hash conflict must still parse so conflict guard triggers explicitly'
        Assert-True $bInfoB.HashConflict 'Find-LocalBundleInfo must flag HashConflict = $true on manifest vs SHA256SUMS disagreement'

        $rB = Invoke-BatCli $script:BatPath @('--install', 'mod_economy', '--source', 'bundle', '--bundle-dir', $bDirB, '--offline', '--lang', 'en', '--skip-process-check', '--game-dir', $sbB.GameDir, '--workshop-dir', $sbB.WsDir, '--profile-dir', $sbB.ProfDir, '--state-dir', $sbB.StateDir)
        Assert-True ($rB.ExitCode -ne 0) 'Conflicting SHA256SUMS.txt vs PACK_MANIFEST.json must abort fail-closed'
        Assert-True ($rB.StdOut -match 'conflict' -and $rB.StdOut -match 'fail-closed') ("Expected conflict fail-closed message, got: " + $rB.StdOut)
        Assert-True (-not [System.IO.File]::Exists((Join-Path $sbB.GameDir 'VERSION.dll'))) 'Conflicting bundle must NOT modify game files'

        # 19c. Missing required binary hash (removed from both PACK_MANIFEST.json and SHA256SUMS.txt) -> fail-closed abort
        $sbC = New-SandboxEnv 't19c_missing_hash' 'staging5'
        $bDirC = Join-Path $sbC.Root 'PackC'
        $bC = New-TestBundle -BundleDir $bDirC -PackVersion 'v1.0.0'
        $bC.Manifest.mods.mod_economy.sha256.Remove('VERSION.dll')
        Write-Utf8File (Join-Path $bDirC 'PACK_MANIFEST.json') ($bC.Manifest | ConvertTo-Json -Depth 8)
        $sumsPathC = Join-Path $bDirC 'SHA256SUMS.txt'
        $filteredLines = @([System.IO.File]::ReadAllLines($sumsPathC, $script:Utf8NoBom) | Where-Object { $_ -notmatch 'GameFolder/VERSION\.dll$' })
        Write-Utf8File $sumsPathC (($filteredLines -join "`n") + "`n")

        $rC = Invoke-BatCli $script:BatPath @('--install', 'mod_economy', '--source', 'bundle', '--bundle-dir', $bDirC, '--offline', '--lang', 'en', '--skip-process-check', '--game-dir', $sbC.GameDir, '--workshop-dir', $sbC.WsDir, '--profile-dir', $sbC.ProfDir, '--state-dir', $sbC.StateDir)
        Assert-True ($rC.ExitCode -ne 0) 'Missing required binary hash in bundle must abort fail-closed'
        Assert-True ($rC.StdOut -match 'missing required SHA-256' -and $rC.StdOut -match 'fail-closed') ("Expected missing required SHA-256 message, got: " + $rC.StdOut)
        Assert-True (-not [System.IO.File]::Exists((Join-Path $sbC.GameDir 'VERSION.dll'))) 'Bundle missing binary hash must NOT write VERSION.dll'

        # 19d. Unsafe root traversal in PACK_MANIFEST.json -> rejected by Find-LocalBundleInfo
        $sbD = New-SandboxEnv 't19d_unsafe_root' 'staging5'
        $bDirD = Join-Path $sbD.Root 'PackD'
        $bD = New-TestBundle -BundleDir $bDirD -PackVersion 'v1.0.0'
        $bD.Manifest.mods.mod_economy.root = '../escape'
        Write-Utf8File (Join-Path $bDirD 'PACK_MANIFEST.json') ($bD.Manifest | ConvertTo-Json -Depth 8)
        $bInfoD = Find-LocalBundleInfo -ScriptPath '' -BundleDirOverride $bDirD
        Assert-True (-not $bInfoD.Valid) 'Unsafe root path ../escape must be rejected by Find-LocalBundleInfo'
    }

    # --------------------------------------------------------------------------
    # Test 20: Dirt Town: Fast Load (WinPixEventRuntime.dll) full lifecycle
    # --------------------------------------------------------------------------
    Run-TestCase '20. Dirt Town: Fast Load (WinPixEventRuntime.dll) GitHub install, diagnose, foreign DLL guard & protected-file uninstall' {
        $sb = New-SandboxEnv 't20_fast_load' 'staging5'
        $dllPayload = 'AUTHOR_FAST_LOAD_dirttown_fast_load.log_fast_load_config.toml_Dirt Town: Fast Load_V1'
        $zipPath = Join-Path $sb.Root 'fast_load.zip'
        New-ZipFromMap -ZipPath $zipPath -Entries @{
            'WinPixEventRuntime.dll' = $dllPayload
        } -Prefix 'DirtTownFastLoad-v1.0.0'
        $zipBytes = [System.IO.File]::ReadAllBytes($zipPath)
        $hDll = ([System.BitConverter]::ToString([System.Security.Cryptography.SHA256]::Create().ComputeHash($script:Utf8NoBom.GetBytes($dllPayload))) -replace '-', '').ToLowerInvariant()
        $hZip = Get-Sha256Hex $zipPath
        $sumBytes = $script:Utf8NoBom.GetBytes("$hZip  fast_load.zip`n$hDll  WinPixEventRuntime.dll`n")

        $srv = Start-MockHttpServer -Routes @{ '/fast_load.zip' = $zipBytes; '/SHA256SUMS.txt' = $sumBytes }
        try {
            $ghInfo = @{
                Found = $true; Prerelease = $false; TagName = 'v1.0.0'; HtmlUrl = "http://127.0.0.1:$($srv.Port)/rel"
                ZipAssetName = 'fast_load.zip'; ZipDownloadUrl = "http://127.0.0.1:$($srv.Port)/fast_load.zip"; BatDownloadUrl = ''
                Sha256SumsUrl = "http://127.0.0.1:$($srv.Port)/SHA256SUMS.txt"; Sha256Sums = @{}
            }

            # 20a. Foreign WinPixEventRuntime.dll (e.g. Microsoft PIX) MUST block overwrite without --allow-foreign
            $dstDll = Join-Path $sb.GameDir 'WinPixEventRuntime.dll'
            Write-Utf8File $dstDll 'MICROSOFT_OFFICIAL_PIX_RUNTIME_FOREIGN_DLL'
            $hForeign = Get-Sha256Hex $dstDll

            $rDiagFor = Invoke-BatCli $script:BatPath @('--diagnose', '--offline', '--lang', 'en', '--game-dir', $sb.GameDir, '--workshop-dir', $sb.WsDir, '--profile-dir', $sb.ProfDir, '--state-dir', $sb.StateDir)
            Assert-Equal 0 $rDiagFor.ExitCode 'Diagnose with foreign WinPixEventRuntime.dll should exit 0'
            Assert-True ($rDiagFor.StdOut -match 'WinPixEventRuntime\.dll\s*:\s*\[WARN\]\s*FOREIGN') ("Expected FOREIGN warning for WinPixEventRuntime.dll: " + $rDiagFor.StdOut)

            $ctxFor = New-UnitCtx -Sandbox $sb -Source 'github' -AllowForeign $false
            $ctxFor.GitHubReleases['fast_load'] = $ghInfo
            $rBlk = Invoke-InstallOrUpdateMod -Ctx $ctxFor -ModId 'fast_load' -Interactive $false
            Assert-True (-not $rBlk.Success) 'Foreign WinPixEventRuntime.dll overwrite must be blocked by default'
            Assert-Equal $hForeign (Get-Sha256Hex $dstDll) 'Foreign WinPixEventRuntime.dll must remain untouched'

            # 20b. Clean install from GitHub ZIP
            [System.IO.File]::Delete($dstDll)
            $ctxOk = New-UnitCtx -Sandbox $sb -Source 'github'
            $ctxOk.GitHubReleases['fast_load'] = $ghInfo
            $rInst = Invoke-InstallOrUpdateMod -Ctx $ctxOk -ModId 'fast_load' -Interactive $false
            Assert-True $rInst.Success ("Install fast_load failed: " + $rInst.Message)
            Assert-Equal $hDll (Get-Sha256Hex $dstDll) 'Installed WinPixEventRuntime.dll SHA-256 must match'

            # 20c. Diagnose recognizes installed WinPixEventRuntime.dll via binary_markers
            $rDiagOk = Invoke-BatCli $script:BatPath @('--diagnose', '--offline', '--lang', 'en', '--game-dir', $sb.GameDir, '--workshop-dir', $sb.WsDir, '--profile-dir', $sb.ProfDir, '--state-dir', $sb.StateDir)
            Assert-Equal 0 $rDiagOk.ExitCode 'Diagnose with author WinPixEventRuntime.dll should exit 0'
            Assert-True ($rDiagOk.StdOut -match 'WinPixEventRuntime\.dll\s*:\s*\[OK\]\s*druidqwerty mod \(fast_load') ("Expected OK fast_load line in diagnose: " + $rDiagOk.StdOut)

            # 20d. Uninstall removes WinPixEventRuntime.dll while preserving protected config, stamp cache & log
            $cfgFile = Join-Path $sb.GameDir 'fast_load_config.toml'
            $cacheFile = Join-Path $sb.GameDir 'fast_load_data_stamp.cache'
            $logFile = Join-Path $sb.GameDir 'dirttown_fast_load.log'
            Write-Utf8File $cfgFile "picture_settle_ticks = 20`n"
            Write-Utf8File $cacheFile "STAMP_CACHE_BYTES"
            Write-Utf8File $logFile "[INFO] fast load ok`n"

            $rUn = Invoke-BatCli $script:BatPath @('--uninstall', 'fast_load', '--offline', '--lang', 'en', '--skip-process-check', '--game-dir', $sb.GameDir, '--workshop-dir', $sb.WsDir, '--profile-dir', $sb.ProfDir, '--state-dir', $sb.StateDir)
            Assert-Equal 0 $rUn.ExitCode ("Uninstall fast_load failed: " + $rUn.Combined)
            Assert-True (-not [System.IO.File]::Exists($dstDll)) 'WinPixEventRuntime.dll must be removed by uninstall'
            Assert-True ([System.IO.File]::Exists($cfgFile)) 'fast_load_config.toml must be preserved'
            Assert-True ([System.IO.File]::Exists($cacheFile)) 'fast_load_data_stamp.cache must be preserved'
            Assert-True ([System.IO.File]::Exists($logFile)) 'dirttown_fast_load.log must be preserved'
        } finally {
            Stop-MockHttpServer $srv
        }
    }

    Run-TestCase '21. Incomplete old pack: all and interactive preflight fail without partial writes, single remains available' {
        $sb = New-SandboxEnv 't21_old'
        $pack = New-TestBundle (Join-Path $sb.Root 'Pack') 'v1.0.1'
        $pack.Manifest.mods.Remove('fast_load')
        Write-Utf8File (Join-Path $pack.Dir 'PACK_MANIFEST.json') ($pack.Manifest | ConvertTo-Json -Depth 8)
        $cli = @('--offline','--lang','en','--skip-process-check','--bundle-dir',$pack.Dir,'--game-dir',$sb.GameDir,'--workshop-dir',$sb.WsDir,'--profile-dir',$sb.ProfDir,'--state-dir',$sb.StateDir)
        $batch = Invoke-BatCli $script:BatPath ($cli + @('--install','all'))
        Assert-True ($batch.ExitCode -ne 0 -and $batch.StdOut -match 'fast_load' -and $batch.StdOut -match 'preflight') $batch.Combined
        $menu = Invoke-BatCli $script:BatPath $cli -StdInText "1`nA`ny`n`n0`n"
        Assert-True ($menu.ExitCode -eq 0 -and $menu.StdOut -match 'preflight') $menu.Combined
        $missing = Invoke-BatCli $script:BatPath ($cli + @('--install','fast_load'))
        Assert-True ($missing.ExitCode -ne 0) 'Absent mod must stay blocked'
        Assert-True (-not (Test-Path -LiteralPath (Join-Path $sb.StateDir 'backups'))) 'No backup or install before full preflight'
        Assert-Equal 2 ([IO.Directory]::GetFiles($sb.GameDir).Length) 'No partial DLLs'
        Assert-True (-not (Test-Path -LiteralPath (Join-Path $sb.ProfDir 'mods'))) 'No native files'
        $one = Invoke-BatCli $script:BatPath ($cli + @('--install','mod_economy'))
        Assert-Equal 0 $one.ExitCode $one.Combined
    }

    Run-TestCase '22. Missing, extra and corrupted nested payloads fail before first batch write' {
        $sb = New-SandboxEnv 't22_assets'
        $pack = New-TestBundle (Join-Path $sb.Root 'Pack')
        $ctx = New-UnitCtx $sb 'bundle' -Offline $true
        $ctx.BundleDirOverride = $pack.Dir
        $ctx.BundleInfo = Find-LocalBundleInfo '' $pack.Dir
        $asset = Join-Path $pack.Dir 'GameFolder\character_skins\meshes\crew_01.skin'
        $ctx.BundleInfo.Mods.character_skins.Sha256Sums.Remove('character_skins/meshes/crew_01.skin')
        Assert-True (-not (Invoke-InstallOrUpdateMod $ctx 'character_skins').Success) 'Extra unlisted mesh'
        $ctx.BundleInfo = Find-LocalBundleInfo '' $pack.Dir
        $ctx.BundleInfo.Mods.character_skins.Sha256Sums['character_skins/missing.png'] = 'a'*64
        Assert-True (-not (Invoke-InstallOrUpdateMod $ctx 'character_skins').Success) 'Missing declared asset'
        Write-Utf8File (Join-Path $pack.Dir 'UserModsFolder\dq_g350d_45\assets\g350d.mesh') 'damaged'
        [void](Invoke-RefreshAll $ctx -Quiet)
        Assert-True (-not (Test-BundleBatch $ctx @(Get-ManageableEvals $ctx))) 'Corrupt final mod must stop batch'
        Assert-True (-not (Test-Path -LiteralPath (Join-Path $sb.StateDir 'backups'))) 'Unexpected backup'
    }

    Run-TestCase '23. Rollback preflights changed loaders, backup scope, SHA and profile, never deletes a save' {
        $sb = New-SandboxEnv 't23_scope'
        $pack = New-TestBundle (Join-Path $sb.Root 'Pack')
        $ctx = New-UnitCtx $sb 'bundle' -Offline $true
        $ctx.BundleDirOverride = $pack.Dir
        $dll = Join-Path $sb.GameDir 'VERSION.dll'
        $cfg = Join-Path $sb.GameDir 'mod_shop_prices.toml'
        $save = Join-Path $sb.ProfDir 'saves\slot1.sav'
        $saveHash = Get-Sha256Hex $save
        Write-Utf8File $cfg 'original'
        $install = Invoke-InstallOrUpdateMod $ctx 'mod_economy'
        Assert-True $install.Success $install.Message
        $bak = $install.BackupDir
        $json = Join-Path $bak 'backup_manifest.json'
        $original = [IO.File]::ReadAllText($json)
        Write-Utf8File $dll 'foreign'
        Assert-True (-not (Invoke-RollbackBackup $ctx $bak).Success) 'Rollback must refuse foreign replacement'
        Assert-Equal 'foreign' ([IO.File]::ReadAllText($dll)) 'Foreign DLL was deleted'
        Assert-Equal $pack.Hashes['GameFolder/mod_shop_prices.toml'] (Get-Sha256Hex $cfg) 'No partial restore'
        [IO.File]::Copy((Join-Path $pack.Dir 'GameFolder\VERSION.dll'),$dll,$true)
        foreach ($bad in @('sha','path','save','root')) {
            $m = ConvertFrom-Json $original
            switch ($bad) {
                'sha' { $m.saved_files[-1].sha256 = '' }
                'path' { $m.saved_files[-1].backup_rel_path = '../missing' }
                'save' { $m.created_profile_files = @('saves/slot1.sav') }
                'root' { $m.game_dir = $sb.Root }
            }
            Write-Utf8File $json ($m | ConvertTo-Json -Depth 10)
            Assert-True (-not (Invoke-RollbackBackup $ctx $bak).Success) "Must block $bad"
            Assert-Equal $saveHash (Get-Sha256Hex $save) 'Save changed'
            Assert-Equal $pack.Hashes['GameFolder/VERSION.dll'] (Get-Sha256Hex $dll) 'Premature DLL removal'
        }
        Write-Utf8File $json $original
        $undo = Invoke-RollbackBackup $ctx $bak
        Assert-True $undo.Success $undo.Message
        Assert-Equal 'original' ([IO.File]::ReadAllText($cfg)) 'Restore original bytes'
    }

    Run-TestCase '24. Radio: locked second file rolls first back; explicit source paths skip Steam discovery' {
        $sb = New-SandboxEnv 't24_radio'
        $pack = New-TestBundle (Join-Path $sb.Root 'Pack')
        $ctx = New-UnitCtx $sb 'bundle' -Offline $true
        $ctx.BundleDirOverride = $pack.Dir
        $dll = Join-Path $sb.GameDir 'WINMM.dll'
        $exe = Join-Path $sb.GameDir 'DirtRadio.exe'
        Write-Utf8File $dll 'old radio_native.log'
        $lock = [IO.File]::Open($dll,'Open','Read','Read')
        try { $r = Invoke-InstallOrUpdateMod $ctx 'dirt_radio' } finally { $lock.Dispose() }
        Assert-True (-not $r.Success -and $r.Message -match 'Rollback completed') $r.Message
        Assert-True (-not [IO.File]::Exists($exe)) 'Partial DirtRadio.exe remained'
        Assert-Equal 'old radio_native.log' ([IO.File]::ReadAllText($dll)) 'Changed locked loader'
        Assert-Equal '' (Find-AutoDetectedPaths -ExplicitPaths).GameDir 'Must not access real Steam'
    }

    Run-TestCase '25. Remote description updates cannot redirect file operations or disable local safeguards' {
        $cat = Load-EmbeddedCatalog
        $json = '{"author_steam_id64":"76561198068633311","app_id":5275590,"mods":[{"id":"dirt_radio","name_en":"Radio","files":["replacement.dll"],"workshop_guide_only":false},{"id":"new_mod","workshop_id":"123456","files":["other.dll"]}]}'
        Assert-True (Merge-RemoteCatalog $cat $json) 'Merge failed'
        $spec = Find-CatalogModById $cat 'dirt_radio'
        Assert-Equal 'Radio' $spec.name_en 'Display update lost'
        Assert-True ($spec.workshop_guide_only -and $spec.requires_pair_update -and $spec.files.Count -eq 2 -and $spec.files -contains 'WINMM.dll') 'Embedded controls changed'
        Assert-Equal 'discovered_remote' (Find-CatalogModById $cat 'new_mod').install_type 'Unreviewed mod must be informational'
    }

    Run-TestCase '26. Reinstall, diagnose missing skin metadata, keep untracked files on uninstall' {
        $sb = New-SandboxEnv 't26_preserve'
        $pack = New-TestBundle (Join-Path $sb.Root 'Pack')
        $ctx = New-UnitCtx $sb 'bundle' -Offline $true
        $ctx.BundleDirOverride = $pack.Dir
        foreach ($id in @('character_skins','g350d_pack')) {
            $installed = Invoke-InstallOrUpdateMod $ctx $id
            Assert-True $installed.Success $installed.Message
            if ($id -eq 'character_skins') {
                $extra = Join-Path $sb.GameDir 'character_skins\extra.txt'
                $meta = Join-Path $sb.GameDir 'character_skins\skins.toml'
                Assert-True (Test-PathStartsWithDir $meta $script:SandboxRoot) 'Outside sandbox'
                [IO.File]::Delete($meta)
                $diag = Invoke-Diagnose $ctx
                Assert-True ($diag.Issues -contains 'missing_skins_assets') 'Missing skins.toml was not detected'
            } else { $extra = Join-Path $sb.ProfDir 'mods\dq_g350d_45\extra.txt' }
            Write-Utf8File $extra 'user data'
            $update = Invoke-InstallOrUpdateMod $ctx $id
            Assert-True $update.Success $update.Message
            $removed = Invoke-UninstallMod $ctx $id
            Assert-True $removed.Success $removed.Message
            Assert-Equal 'user data' ([IO.File]::ReadAllText($extra)) 'Untracked file was removed'
            $undo = Invoke-RollbackBackup $ctx $removed.BackupDir
            Assert-True $undo.Success $undo.Message
        }
    }

    Run-TestCase '27. Block release hashes for wrong ZIP, duplicate sums and missing bundle checksum list' {
        $sb = New-SandboxEnv 't27_sums'
        $ctx = New-UnitCtx $sb
        $ctx.GitHubReleases['fast_load'] = @{
            Found = $true; Prerelease = $false; TagName = 'v1.0.0'; HtmlUrl = ''
            ZipAssetName = 'fast.zip'; ZipDownloadUrl = 'offline://fixture/fast.zip'; BatDownloadUrl = ''
            Sha256SumsUrl = 'offline://fixture/sums'; Sha256Sums = @{ 'other.zip' = 'a'*64 }
        }
        $bad = Invoke-InstallOrUpdateMod $ctx 'fast_load'
        Assert-True (-not $bad.Success -and $bad.Message -match 'Missing required SHA-256 for fast.zip') $bad.Message
        $pack = New-TestBundle (Join-Path $sb.Root 'Pack')
        $sumFile = Join-Path $pack.Dir 'SHA256SUMS.txt'
        [IO.File]::AppendAllText($sumFile, ('a'*64) + "  GameFolder/VERSION.dll`n")
        Assert-True (-not (Find-LocalBundleInfo '' $pack.Dir).Valid) 'Conflicting duplicate accepted'
        Write-Utf8File $sumFile ''
        Assert-True (-not (Find-LocalBundleInfo '' $pack.Dir).Valid) 'Empty checksum list accepted'
    }

    Run-TestCase '28. Last backup is chronological even within one second; legacy manifest uses installed hashes' {
        $sb = New-SandboxEnv 't28_order'
        $pack = New-TestBundle (Join-Path $sb.Root 'Pack')
        $ctx = New-UnitCtx $sb 'bundle' -Offline $true
        $ctx.BundleDirOverride = $pack.Dir
        $ticks = 1000
        foreach ($id in @('mod_economy','fast_load')) {
            $r = Invoke-InstallOrUpdateMod $ctx $id
            Assert-True $r.Success $r.Message
            $path = Join-Path $r.BackupDir 'backup_manifest.json'
            $obj = ConvertFrom-Json ([IO.File]::ReadAllText($path))
            $obj.id = "20261227-121212_install_$id"
            $obj.created_utc_ticks = $ticks++
            $obj.PSObject.Properties.Remove('written_hashes')
            Write-Utf8File $path ($obj | ConvertTo-Json -Depth 10)
        }
        $last = @(Get-BackupList $sb.StateDir)[0]
        Assert-Equal 'fast_load' $last.mod_id 'Last backup must not use alphabetical mod id'
        $undo = Invoke-RollbackBackup $ctx $last.backup_dir
        Assert-True $undo.Success $undo.Message
        Assert-True (-not [IO.File]::Exists((Join-Path $sb.GameDir 'WinPixEventRuntime.dll'))) 'Legacy restore failed'
    }

    foreach ($targetTag in 'v1.3.2','v1.4.0') {
    Run-TestCase "29. G 350 d v1.3.1 -> ${targetTag}: retire only the owned original WAV and restore it on rollback" {
        $sb = New-SandboxEnv ('t29_g350_'+$targetTag)
        $prefix = 'mods/dq_g350d_45/'
        $wav = 'g350d_park.wav'
        $names = @(
            'cab.luau', 'carriers.toml', 'crane.coarse', 'crane.mesh', 'crane.toml', 'crane.walk.toml'
            'crane_rig.toml', 'crane_step.luau', 'doors_step.luau', 'engine_load.luau', 'g350d.coarse', 'g350d.mesh'
            'g350d.toml', 'g350d.walk.toml', 'g350d_horn.wav', 'g350d_hyd_lower.wav', 'g350d_hyd_raise.wav', 'g350d_hyd_relief.wav'
            'g350d_jolt_1.wav', 'g350d_jolt_2.wav', 'lift.coarse', 'lift.mesh', 'lift.toml', 'lift.walk.toml'
            'mod.toml', 'plow.coarse', 'plow.mesh', 'plow.toml', 'plow.walk.toml', 'plow_rig.toml'
            'plow_step.luau', 'road.toml', 'six.coarse', 'six.mesh', 'six.toml', 'six.walk.toml'
            'snowcat.luau', 'tandem.toml', 'tipper.coarse', 'tipper.mesh', 'tipper.toml', 'tipper.walk.toml'
            'tipper_rig.toml', 'tracks.coarse', 'tracks.mesh', 'tracks.toml', 'tracks.walk.toml', 'trailer.coarse'
            'trailer.mesh', 'trailer.toml', 'trailer.walk.toml', 'trailer_rig.toml', 'trailer_step.luau'
        )
        $ctx = New-UnitCtx $sb 'bundle' -Offline $true
        $prevHash = $script:G350ParkHash
        try {
            # Real inventories, synthetic bytes: only the test sound hash differs from the release.
            foreach ($tag in @('v1.3.1',$targetTag)) {
                $bundle = New-TestBundle (Join-Path $sb.Root $tag)
                $root = Join-Path $bundle.Dir 'UserModsFolder\dq_g350d_45'
                $mod = $bundle.Manifest.mods.g350d_pack
                $mod.tag = $tag
                $mod.sha256 = @{}
                $fixtureMesh = Join-Path $root 'assets\g350d.mesh'
                Assert-True (Test-PathStartsWithDir $fixtureMesh $script:SandboxRoot) 'Unsafe fixture path'
                [IO.File]::Delete($fixtureMesh)
                $files = @($names)
                if ($tag -eq 'v1.3.1') { $files += $wav }
                $lines = foreach ($name in $files) {
                    $path = Join-Path $root $name
                    Write-Utf8File $path "$tag/$name"
                    $mod.sha256[$name] = Get-Sha256Hex $path
                    "$($mod.sha256[$name])  $($mod.root)/$name"
                }
                $bundle.Manifest.mods = @{ g350d_pack = $mod }
                Write-Utf8File (Join-Path $bundle.Dir 'PACK_MANIFEST.json') ($bundle.Manifest | ConvertTo-Json -Depth 10)
                Write-Utf8File (Join-Path $bundle.Dir 'SHA256SUMS.txt') ($lines -join "`n")
                $ctx.BundleDirOverride = $bundle.Dir
                $ctx.BundleInfo = $null
                if ($tag -eq 'v1.3.1') {
                    $old = Invoke-InstallOrUpdateMod $ctx 'g350d_pack'
                    Assert-True $old.Success $old.Message
                    $script:G350ParkHash = $mod.sha256[$wav]
                }
            }
            $target = Join-RelPath $sb.ProfDir ($prefix + $wav)
            $extra = Join-RelPath $sb.ProfDir ($prefix + 'private.txt')
            Write-Utf8File $extra 'leave this alone'
            $output = @{}
            foreach ($name in $names) { $output[$prefix + $name] = $mod.sha256[$name] }
            $incomplete = $output.Clone()
            $incomplete.Remove($prefix + 'road.toml')
            Assert-True ($null -eq (Get-RetiredG350Asset $ctx $incomplete)) 'Incomplete source authorized deletion'
            $incomplete[$prefix + 'unknown.toml'] = 'a'*64
            Assert-True ($null -eq (Get-RetiredG350Asset $ctx $incomplete)) 'Equal count but wrong inventory authorized deletion'
            $saved = $ctx.State.mods.g350d_pack.files[$prefix + $wav]
            $ctx.State.mods.g350d_pack.files.Remove($prefix + $wav)
            Assert-True ($null -eq (Get-RetiredG350Asset $ctx $output)) 'Untracked file selected'
            $ctx.State.mods.g350d_pack.files[$prefix + $wav] = $saved
            Write-Utf8File $target 'custom sound'
            Assert-True ($null -eq (Get-RetiredG350Asset $ctx $output)) 'Changed sound selected'
            Write-Utf8File $target "v1.3.1/$wav"
            $ctx.DryRun = $true
            $dry = Invoke-InstallOrUpdateMod $ctx 'g350d_pack'
            Assert-True ($dry.Success -and $dry.Message -match 'g350d_park.wav' -and [IO.File]::Exists($target)) $dry.Message
            $ctx.DryRun = $false
            $update = Invoke-InstallOrUpdateMod $ctx 'g350d_pack'
            Assert-True ($update.Success -and -not [IO.File]::Exists($target)) $update.Message
            Assert-Equal 53 $ctx.State.mods.g350d_pack.files.Count 'Wrong new inventory'
            $undo = Invoke-RollbackBackup $ctx $update.BackupDir
            Assert-True $undo.Success $undo.Message
            Assert-Equal $script:G350ParkHash (Get-Sha256Hex $target) 'Old sound not restored'
            Assert-Equal 'leave this alone' ([IO.File]::ReadAllText($extra)) 'Foreign file changed'
        } finally { $script:G350ParkHash = $prevHash }
    }
    }

    Run-TestCase 'Glass: redirected Windows PowerShell snapshot, UTF-8, arrays, offline precedence and RU/EN help' {
        $sb = New-SandboxEnv 'Снимок & проверка'
        $cli = @('--game-dir',$sb.GameDir,'--workshop-dir',$sb.WsDir,'--profile-dir',$sb.ProfDir,'--state-dir',$sb.StateDir)
        $exe = Join-Path $sb.Root 'Glass.exe'
        foreach ($lang in 'ru','en') {
            $help = Invoke-BatCli $script:BatPath @('--help','--lang',$lang)
            foreach ($flag in '--snapshot','--online','--install-set','--strict-target','--backup-saves') { Assert-True ($help.StdOut.Contains($flag)) $flag }
        }
        foreach ($mode in 'default','offline','bundle') {
            $cmd = $cli + @('--snapshot','--lang','ru')
            if ($mode -eq 'offline') { $cmd += @('--offline','--online') }
            if ($mode -eq 'bundle') { $null = New-TestBundle $sb.Root; $cmd += '--online' }
            $r = Invoke-BatCli $script:BatPath $cmd -HostExe $exe
            Assert-Equal 0 $r.ExitCode $r.Combined
            Assert-True ($r.StdOut -cmatch '\A\{[^\r\n]*\}\r?\n?\z') 'Expected one compact JSON line'
            $s = ConvertFrom-Json -InputObject $r.StdOut
            Assert-Equal 1 $s.schema 'schema'; Assert-Equal '3.0.0' $s.version 'version'
            Assert-Equal $sb.GameDir $s.gameDir 'UTF-8 path'; Assert-Equal 'ru' $s.language 'language'
            Assert-True ($s.gameValid -and $s.hasDataPack -and $s.profileValid -and $s.workshopValid -and $s.branchOk -and -not $s.pendingSwitch) 'target'
            Assert-True ($s.buildId -is [string] -and $s.buildId -eq '27700264') 'buildId'
            Assert-True ($s.running -is [array] -and $s.running.Count -eq 1 -and $s.running[0] -eq 'DirtRadio.exe') 'running array'
            Assert-True ($s.backups -is [array] -and $s.backups.Count -eq 0) 'empty backups array'
            Assert-Equal 'mod_economy,dirt_radio,character_skins,fast_load,g350d_pack' ($s.mods.id -join ',') 'manageable only'
            foreach ($m in $s.mods) { Assert-True ($m.warnings -is [array] -and $m.installed -is [bool] -and $m.status -is [string]) $m.id }
            if ($mode -eq 'bundle') {
                Assert-True ($s.source -eq 'bundle' -and $s.mods[0].inBundle -and $s.mods[0].available -eq 'Pack v1.3.0') 'sibling bundle'
            } else {
                Assert-True ($s.source -eq 'github' -and $s.mods[0].available -eq '-') 'No fictitious remote version'
            }
        }
    }

    Run-TestCase 'Glass: explicit online snapshot with mocked release transport; no sockets' {
        $sb = New-SandboxEnv 'glass_online_stub'
        $tag = 'v9.3.1-' + ('long' * 40)
        function Invoke-HttpTextRequest {
            param([uri]$Url)
            if ($Url.Host -notin @('api.github.com','raw.githubusercontent.com','github.com')) {throw "Unexpected network route $Url"}
            if ($Url.Host -eq 'api.github.com') {
                return @{StatusCode=200; Error=''; Body=('[{"tag_name":"' + $tag + '"}]')}
            }
            return @{StatusCode=404; Error='fixture'; Body=''}
        }
        function Invoke-HttpDownloadFile { throw 'Unexpected download' }
        $cli = @('--online','--snapshot','--source','github','--game-dir',$sb.GameDir,'--workshop-dir',$sb.WsDir,'--profile-dir',$sb.ProfDir,'--state-dir',$sb.StateDir)
        $result = @(Invoke-Main -CliArgs $cli 6>&1)
        Assert-Equal 2 $result.Count 'JSON and exit code only'
        Assert-Equal 0 $result[1] 'exit code'
        $s = ConvertFrom-Json -InputObject ([string]$result[0])
        Assert-Equal "GH $tag" $s.mods[0].available 'Release label must not be truncated'
    }

    Run-TestCase 'Glass: ordered install-set validates every ID, dry-run, bundle preflight, backups and stop on error' {
        $sb = New-SandboxEnv 'glass_set'
        $pack = New-TestBundle (Join-Path $sb.Root 'bundle')
        Write-Utf8File (Join-Path $sb.StateDir 'config.json') '{"backup_saves":false}'
        $cli = @('--offline','--strict-target','--backup-saves','--skip-process-check','--game-dir',$sb.GameDir,'--workshop-dir',$sb.WsDir,'--profile-dir',$sb.ProfDir,'--state-dir',$sb.StateDir)
        $batch = $cli + @('--bundle-dir',$pack.Dir,'--install-set')
        $eco = Join-Path $sb.GameDir 'VERSION.dll'
        foreach ($ids in 'all','mod_economy,all','mod_economy,','mod_economy,,fast_load','mod_economy,unknown','mod_economy,MOD_ECONOMY','mod_installer') {
            $r = Invoke-BatCli $script:BatPath ($batch + $ids)
            Assert-True ($r.ExitCode -eq 2 -and -not [IO.File]::Exists($eco)) $r.Combined
        }
        $r = Invoke-BatCli $script:BatPath ($cli + @('--source','github','--install-set','mod_economy,fast_load'))
        Assert-True ($r.ExitCode -ne 0 -and $r.StdOut.Contains('[mod_economy]') -and -not $r.StdOut.Contains('[fast_load]')) $r.Combined
        $r = Invoke-BatCli $script:BatPath ($batch + @('g350d_pack,mod_economy','--dry-run'))
        Assert-True ($r.ExitCode -eq 0 -and -not [IO.File]::Exists($eco) -and -not [IO.Directory]::Exists((Join-Path $sb.ProfDir 'mods'))) $r.Combined
        Write-Utf8File (Join-Path $pack.Dir 'GameFolder/WinPixEventRuntime.dll') 'tampered'
        $r = Invoke-BatCli $script:BatPath ($batch + 'mod_economy,fast_load')
        Assert-True ($r.ExitCode -ne 0 -and $r.StdOut.Contains('[fast_load]') -and -not [IO.File]::Exists($eco)) $r.Combined
        Assert-Equal 0 @(Get-BackupList $sb.StateDir).Count 'No writes before successful preflight'
        $r = Invoke-BatCli $script:BatPath ($batch + 'mod_economy')
        Assert-True ($r.ExitCode -eq 0 -and [IO.File]::Exists($eco)) $r.Combined
        $r = Invoke-BatCli $script:BatPath ($cli + @('--bundle-dir',$pack.Dir,'--snapshot'))
        Assert-Equal 0 $r.ExitCode $r.Combined
        $s = ConvertFrom-Json -InputObject $r.StdOut
        Assert-True ($s.backups -is [array] -and $s.backups.Count -eq 1 -and $s.backups[0].includesSaves -and $s.backups[0].files -eq 2 -and $s.backupSaves) 'backup override'
        Assert-True ($s.mods[0].installed -and $s.mods[0].status -eq 'InstalledUpToDate' -and $s.mods[0].current -eq 'v1.3.0') 'installed evaluation'
        $r = Invoke-BatCli $script:BatPath ($batch + 'character_skins,dirt_radio') -HostExe (Join-Path $sb.Root 'Console.exe')
        Assert-True ($r.ExitCode -eq 0 -and $r.StdOut -match '(?s)\[character_skins\].*\[dirt_radio\]' -and -not $r.StdOut.Contains('[mod_economy]')) $r.Combined
        Assert-Equal 3 @(Get-BackupList $sb.StateDir).Count 'Exactly the selected mods'
    }

    Run-TestCase 'Glass: strict target blocks unknown, unmounted, wrong AppID, pending switch and missing data.pack even with force' {
        $sb = New-SandboxEnv 'glass_strict'
        $pack = New-TestBundle (Join-Path $sb.Root 'bundle')
        $acf = Join-Path $sb.SteamApps 'appmanifest_5275590.acf'
        $cli = @('--bundle-dir',$pack.Dir,'--offline','--strict-target','--force-branch','--skip-process-check','--game-dir',$sb.GameDir,'--workshop-dir',$sb.WsDir,'--profile-dir',$sb.ProfDir,'--state-dir',$sb.StateDir)
        $valid = [IO.File]::ReadAllText($acf)
        foreach ($mode in 'unknown','unmounted','wrongApp','pending','otherFolder','noData') {
            $manifest = switch ($mode) {
                'unknown'   { '' }
                'unmounted' { $valid.Replace('MountedConfig','NotMounted') }
                'wrongApp'  { $valid.Replace('5275590','1234') }
                'otherFolder' { $valid.Replace('Dirt Town','Old copy') }
                'pending'   { ([regex]'staging5').Replace($valid,'staging4',1) }
                'noData'    { [IO.File]::Delete((Join-Path $sb.GameDir 'data.pack')); $valid }
            }
            Write-Utf8File $acf $manifest
            $r = Invoke-BatCli $script:BatPath ($cli + '--snapshot')
            Assert-Equal 0 $r.ExitCode $r.Combined
            $s = ConvertFrom-Json -InputObject $r.StdOut
            Assert-Equal ($mode -eq 'noData') $s.branchOk $mode
            Assert-Equal ($mode -eq 'pending') $s.pendingSwitch $mode
            $cmd = if ($mode -eq 'noData') { @('--install-set','g350d_pack,mod_economy') } else { @('--install','mod_economy') }
            $r = Invoke-BatCli $script:BatPath ($cli + $cmd)
            Assert-True ($r.ExitCode -eq 1 -and $r.StdOut.Contains('--strict-target')) $r.Combined
            Assert-Equal 0 @(Get-BackupList $sb.StateDir).Count $mode
        }
    }

    Run-TestCase 'Glass: stale cleanup approval cannot cover a newly installed loader' {
        $sb = New-SandboxEnv 'guard_changes'
        $pack = New-TestBundle (Join-Path $sb.Root 'pack')
        $base = @('--game-dir',$sb.GameDir,'--workshop-dir',$sb.WsDir,'--profile-dir',$sb.ProfDir,'--state-dir',$sb.StateDir,'--offline','--skip-process-check','--lang','en','--bundle-dir',$pack.Dir)
        $r = Invoke-BatCli $script:BatPath ($base+@('--install-set','mod_economy'))
        Assert-Equal 0 $r.ExitCode $r.Combined
        $s = ConvertFrom-Json -InputObject (Invoke-BatCli $script:BatPath ($base+'--snapshot')).StdOut
        Assert-True ($s.stateToken -match '^[a-f0-9]{64}$' -and $s.saveFiles -eq 2) 'Snapshot token and save inventory'
        $clean = $base + @('--repair-clean','--expect-state',$s.stateToken)
        $dry = Invoke-BatCli $script:BatPath ($clean+'--dry-run')
        Assert-True ($dry.ExitCode -eq 0 -and $dry.StdOut.Contains('VERSION.dll')) 'Initial preview'
        Write-Utf8File (Join-Path $sb.GameDir 'WinPixEventRuntime.dll') 'other session dirttown_fast_load.log'
        $r = Invoke-BatCli $script:BatPath $clean
        Assert-True ($r.ExitCode -eq 1 -and $r.StdOut.Contains('Stale plan')) $r.Combined
        Assert-True ([IO.File]::Exists((Join-Path $sb.GameDir 'VERSION.dll')) -and [IO.File]::Exists((Join-Path $sb.GameDir 'WinPixEventRuntime.dll'))) 'No unapproved change'
        Assert-Equal 1 @(Get-BackupList $sb.StateDir).Count 'No new backup from rejected operation'
    }
    Run-TestCase 'Glass: native target requires a player account, not its parent; adjacent Steam copies are not mounted' {
        $sb = New-SandboxEnv 'guard_paths'
        $pack = New-TestBundle (Join-Path $sb.Root 'pack')
        $badProfile = Split-Path -Parent $sb.ProfDir
        $otherGame = Join-Path (Split-Path -Parent $sb.GameDir) 'Dirt Town (previous)'
        Write-Utf8File (Join-Path $otherGame 'dirttown.exe') 'OLD_COPY'
        Write-Utf8File (Join-Path $otherGame 'data.pack') 'OLD_DATA'
        $base = @('--game-dir',$otherGame,'--workshop-dir',$sb.WsDir,'--profile-dir',$badProfile,'--state-dir',$sb.StateDir,'--offline','--skip-process-check','--lang','en','--bundle-dir',$pack.Dir)
        $s = ConvertFrom-Json -InputObject (Invoke-BatCli $script:BatPath ($base+'--snapshot')).StdOut
        Assert-True (!$s.branchOk -and !$s.gameMatchesManifest -and !$s.profileValid -and $s.saveFiles -eq 0) 'Sibling directory and wrong profile rejected'
        foreach ($id in 'mod_economy','g350d_pack') {
            $r = Invoke-BatCli $script:BatPath ($base+@('--strict-target','--no-save-backup','--install-set',$id))
            Assert-True ($r.ExitCode -eq 1 -and $r.StdOut.Contains('--strict-target')) $r.Combined
        }
        Assert-True (!(Test-Path (Join-Path $badProfile 'mods')) -and !(Test-Path (Join-Path $otherGame 'VERSION.dll'))) 'Nothing installed'
    }

    Run-TestCase 'Glass: concurrent writer fails closed, snapshot still runs' {
        $sb = New-SandboxEnv 'glass_mutex'
        $cli = @('--offline','--lang','en','--game-dir',$sb.GameDir,'--workshop-dir',$sb.WsDir,'--profile-dir',$sb.ProfDir,'--state-dir',$sb.StateDir)
        $mutex = [Threading.Mutex]::new($false, 'Local\DirtTownModInstaller.5275590.Writer')
        $held = $false
        try {
            $held = $mutex.WaitOne(0)
            Assert-True $held 'Another writer is active'
            $r = Invoke-BatCli $script:BatPath ($cli + @('--install','mod_economy'))
            Assert-True ($r.ExitCode -eq 1 -and $r.StdOut.Contains('busy')) $r.Combined
            $r = Invoke-BatCli $script:BatPath ($cli + '--snapshot')
            Assert-Equal 0 $r.ExitCode $r.Combined
        } finally {
            if ($held) { $mutex.ReleaseMutex() }
            $mutex.Dispose()
        }
    }
} finally {
    $safeRoot = [IO.Path]::GetFullPath($script:SandboxRoot)
    if ([IO.Path]::GetDirectoryName($safeRoot) -ne [IO.Path]::GetTempPath().TrimEnd('\') -or [IO.Path]::GetFileName($safeRoot) -notmatch '^dtinst_test_[a-f0-9]{10}$') { throw 'Unexpected test root' }
    if ([System.IO.Directory]::Exists($script:SandboxRoot)) {
        try { [System.IO.Directory]::Delete($script:SandboxRoot, $true) } catch {}
    }
}

Write-Host ''
Write-Host ("TOTAL: $($script:Passed) passed, $($script:Failed) failed (PS $($PSVersionTable.PSVersion))") -ForegroundColor $(if ($script:Failed -eq 0) { 'Green' } else { 'Red' })
if ($script:Failed -gt 0) { exit 1 }
exit 0
