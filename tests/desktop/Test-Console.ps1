#requires -Version 7.0
# Test the shipped console binary, not a PowerShell function mock. No network.
param([Parameter(Mandatory=$true)][string]$OutDir,[Parameter(Mandatory=$true)][string]$Destination)
$ErrorActionPreference='Stop'
Set-StrictMode -Version Latest
$site=& (Join-Path $PSScriptRoot 'New-Fixture.ps1') -Destination $Destination
$utf8=[Text.UTF8Encoding]::new($false,$true)
$baseExe=(Resolve-Path -LiteralPath (Join-Path $OutDir 'DirtTownModInstaller.Console.exe')).Path
$portable=Join-Path $site.Root "Проверка & (Console) 'A' %40%"
[void][IO.Directory]::CreateDirectory($portable)
$bin=Join-Path $portable 'DirtTownModInstaller.Console.exe'
Copy-Item -LiteralPath $baseExe -Destination $bin
$script:checks=0
function Confirm([bool]$Condition,[string]$Name) {
    if (!$Condition) { throw "FAILED: $Name" }
    $script:checks++; Write-Host "PASS  $Name"
}
function Run-Cli([string[]]$Options, [int]$Expected=0, [string]$InputText='') {
    $psi=[Diagnostics.ProcessStartInfo]::new($bin)
    $psi.UseShellExecute=$false; $psi.CreateNoWindow=$true
    $psi.WorkingDirectory=$portable
    $psi.StandardOutputEncoding=$psi.StandardErrorEncoding=$utf8
    $psi.RedirectStandardError=$psi.RedirectStandardOutput=$psi.RedirectStandardInput=$true
    $psi.Environment['APPDATA']=Join-Path $site.Root 'Roaming'
    $psi.Environment['LOCALAPPDATA']=Join-Path $site.Root 'Local'
    $psi.Environment['TEMP']=$psi.Environment['TMP']=Join-Path $site.Root 'Temp'
    $psi.Environment['DTINST_LIBRARY_ONLY']='1';$psi.Environment['DTINST_ARG_PACK']='--repair-clean'
    foreach ($arg in $Options) { $psi.ArgumentList.Add($arg) }
    $proc=[Diagnostics.Process]::Start($psi)
    try {
        $stdout=$proc.StandardOutput.ReadToEndAsync(); $stderr=$proc.StandardError.ReadToEndAsync()
        if($InputText.Length) { $proc.StandardInput.Write($InputText) }
        $proc.StandardInput.Close()
        if(!$proc.WaitForExit(40000)) { $proc.Kill($true); throw 'Console timeout in isolated fixture' }
        $output=($stdout.GetAwaiter().GetResult()+$stderr.GetAwaiter().GetResult()).Trim()
        if($proc.ExitCode -ne $Expected) {throw "Unexpected code $($proc.ExitCode), expected $Expected [$($Options -join ' ')]: $output"}
        return $output
    } finally { $proc.Dispose() }
}
$exeFile=Join-Path $site.Game 'dirttown.exe'
if([IO.File]::ReadAllText($exeFile) -cne 'FAKE_DIRTTOWN_EXE_BINARY') {throw 'Synthetic game missing'}
# Only for this fresh synthetic root. Production UI and UIA tests keep the process guard enabled.
$paths=@('--game-dir',$site.Game,'--workshop-dir',$site.Workshop,'--profile-dir',$site.Profile,'--state-dir',$site.State)
$base=$paths+@('--lang','en','--source','bundle','--bundle-dir',$site.Bundle,'--offline','--strict-target','--skip-process-check')
$before=(Get-FileHash -LiteralPath (Join-Path $site.Profile 'saves\slot1.sav')).Hash
$help=Run-Cli @('--help','--lang','en')
Confirm ($help.Contains('DirtTownModInstaller.Console.exe --verify-files')) 'Independent console help, no adjacent BAT or WPF'
# Text beside the executable must never replace the embedded engine.
[IO.File]::WriteAllText((Join-Path $portable 'DirtTownModInstaller.bat'),'@exit /b 99',$utf8)
$result=Run-Cli ($base+'--snapshot') | ConvertFrom-Json
Confirm ($result.schema -eq 1 -and $result.mods.Count -eq 5 -and $result.branchOk -and $result.source -eq 'bundle') 'Embedded snapshot ignores unrelated files and inherited options'
$special=$site.Root+'\тест 100% & (1) @@DTINST_ARG@@ $x # --help'
$r=Run-Cli ($paths[0..5]+@('--state-dir',$special,'--offline','--snapshot','--lang','ru')) | ConvertFrom-Json
Confirm ($r.stateDir -ceq $special -and $r.language -eq 'ru' -and !(Test-Path -LiteralPath $special)) 'Unicode and delimiter characters passed literally'
$none=Run-Cli ($base+'--verify-files') 3
Confirm ($none.Contains('No installation records')) 'Empty state is not a false verification pass'
$menu=Run-Cli $base 0 "9`n`n0`n"
Confirm ($menu.Contains('No installation records') -and $menu.Contains('CONSOLE')) 'Interactive console verifies and exits via stdin'
$cancelled=Run-Cli $base 0 "1`n1,4`nn`n1`n1`nn`n0`n"
Confirm ($cancelled.Contains('mod_economy, fast_load') -and !(Test-Path (Join-Path $site.State 'backups'))) 'Single and multiple interactive installs can be cancelled'
$bad=Run-Cli ($base+@('--install-set','fast_load,unknown_mod')) 2
Confirm ($bad.Contains('Invalid') -and !(Test-Path (Join-Path $site.State 'backups'))) 'Invalid second ID fails before writing'
[void](Run-Cli ($base+@('--install-set','mod_economy,fast_load','--dry-run')))
Confirm (!(Test-Path (Join-Path $site.Game 'VERSION.dll')) -and !(Test-Path (Join-Path $site.State 'backups'))) 'Dry-run remains write-free'
$mutex=[Threading.Mutex]::new($false,'Local\DirtTownModInstaller.5275590.Writer');$owned=$false
try {
    $owned=$mutex.WaitOne(0); if(!$owned){throw 'Another writer already running'}
    $locked=Run-Cli ($base+@('--install-set','fast_load')) 1
    Confirm ($locked.Contains('busy')) 'Second writer blocked'
    Confirm ((Run-Cli ($base+'--snapshot')|ConvertFrom-Json).mods.Count -eq 5) 'Inspection available during lock'
} finally { if($owned){$mutex.ReleaseMutex()};$mutex.Dispose() }
[void](Run-Cli ($base+@('--install-set','mod_economy,fast_load,character_skins,dirt_radio,g350d_pack','--backup-saves')))
$after=Run-Cli ($base+'--snapshot')|ConvertFrom-Json
Confirm (@($after.mods|Where-Object installed).Count -eq 5 -and $after.backups.Count -eq 5) 'All five synthetic payloads and backups recognized'
$cancelRemove=Run-Cli $base 0 "2`n1`nn`n4`n1`nn`nn`n0`n"
Confirm ($cancelRemove.Contains('Back up and uninstall mod_economy') -and $cancelRemove.Contains('Roll back without replacing saves') -and (Test-Path (Join-Path $site.Game 'VERSION.dll'))) 'Uninstall and recovery require a separate confirmation'
$sums=Run-Cli ($base+'--verify-files')
Confirm ($sums.Contains('Matched: 10 / 10. Issues: 0.')) 'Exact installed file integrity including profile assets'
$settingsFile=Join-Path $site.Game 'mod_shop_prices.local.toml'
[IO.File]::WriteAllText($settingsFile,'custom user choice',$utf8)
Confirm ((Run-Cli ($base+'--verify-files')).Contains('10 / 10')) 'Personal files not included in inventory'
$tracked=Join-Path $site.Game 'mod_shop_prices.toml'
[IO.File]::WriteAllText($tracked,'edited',$utf8)
$modified=Run-Cli ($base+'--verify-files') 1
Confirm ($modified.Contains('Changed: mod_shop_prices.toml') -and [IO.File]::ReadAllText($tracked) -ceq 'edited') 'Edited defaults reported but never changed'
$record=Join-Path $site.State 'installed_state.json'
$raw=[IO.File]::ReadAllBytes($record)
try {
    $s=$utf8.GetString($raw)|ConvertFrom-Json -AsHashtable
    $s.mods['mod_economy'].files['../outside.txt']=@{sha256='0'*64;size=0}
    [IO.File]::WriteAllText($record,($s|ConvertTo-Json -Depth 12),$utf8)
    Confirm ((Run-Cli ($base+'--verify-files') 1).Contains('Could not verify')) 'Out-of-scope record rejected'
    [IO.File]::WriteAllText($record,'{',$utf8)
    Confirm ((Run-Cli ($base+'--verify-files') 1).Contains('Cannot read')) 'Malformed record never reported as a pass'
} finally { [IO.File]::WriteAllBytes($record,$raw) }
$altRoot=Join-Path $site.Root 'other';[void][IO.Directory]::CreateDirectory($altRoot)
$changedRoot=$base.Clone();$changedRoot[1]=$altRoot
Confirm ((Run-Cli ($changedRoot+'--verify-files') 1).Contains('Original installation folder required')) 'Wrong installation root marked explicitly'
$backup=$after.backups | Where-Object modId -eq 'dirt_radio' | Select-Object -First 1
[void](Run-Cli ($base+@('--rollback',$backup.id)))
Confirm (!(Test-Path (Join-Path $site.Game 'WINMM.dll')) -and !(Test-Path (Join-Path $site.Game 'DirtRadio.exe'))) 'Radio rolled back as a pair'
$save=(Get-FileHash -LiteralPath (Join-Path $site.Profile 'saves\slot1.sav')).Hash
Confirm ($before -ceq $save -and [IO.File]::ReadAllText($settingsFile) -ceq 'custom user choice') 'User settings and saves intact'
Write-Host "Passed $script:checks console checks"
