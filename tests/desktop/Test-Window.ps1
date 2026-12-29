# Run in a fresh PowerShell process. Use the approved background launcher; never
# move focus, generate input events or send keystrokes to the user's desktop.
param(
    [Parameter(Mandatory=$true)][string]$OutDir,
    [Parameter(Mandatory=$true)][string]$Destination,
    [Parameter(Mandatory=$true)][string]$Launcher,
    [switch]$Software
)
$ErrorActionPreference='Stop'
Set-StrictMode -Version Latest
Add-Type -AssemblyName UIAutomationClient,UIAutomationTypes
$exe=(Resolve-Path -LiteralPath (Join-Path $OutDir 'DirtTownModInstaller.exe')).Path
$launcher=(Resolve-Path -LiteralPath $Launcher).Path
$site=& (Join-Path $PSScriptRoot 'New-Fixture.ps1') -Destination $Destination
$env:TEMP=$env:TMP=Join-Path $site.Root 'Temp'
$env:APPDATA=Join-Path $site.Root 'Roaming'
$env:LOCALAPPDATA=Join-Path $site.Root 'Local'
$env:PYTHONDONTWRITEBYTECODE='1'
$argList=@('--no-activate','--offline','--lang','ru','--source','bundle','--bundle-dir',$site.Bundle,'--game-dir',$site.Game,'--profile-dir',$site.Profile,'--workshop-dir',$site.Workshop,'--state-dir',$site.State)
if($Software) { $argList+='--software' }
$launchArgs=@($exe,'--direct','--mode','behind','--engine','generic','--width','1210','--height','820','--timeout','90','--guard-sec','70','--lock','--cwd',$site.Root)
foreach ($arg in $argList) { $launchArgs+="--arg=$arg" }
$response=& $launcher @launchArgs
if ($LASTEXITCODE -ne 0) { throw "Background launcher failed: $response" }
$launch=$response | ConvertFrom-Json
if (!$launch.ok -or !$launch.mute -or $launch.target -ne $exe) { throw 'Incorrect launch status' }
Write-Host "Launched PID $($launch.pid) / $($launch.mode) / $($launch.mute_strategy) / software=$Software"
$proc=[Diagnostics.Process]::GetProcessById([int]$launch.pid)
# The launcher, not this process, created the child. Hold a query handle while
# the process is alive; a PID alone may no longer be resolvable after WM_CLOSE.
[void]$proc.Handle
$script:Assertions=0
function Confirm([bool]$ok,[string]$label) {
    if (!$ok) { throw "FAILED: $label" }
    Write-Host "PASS  $label"; $script:Assertions++
}
function Until([scriptblock]$query,[string]$description,[int]$seconds=18) {
    $timer=[Diagnostics.Stopwatch]::StartNew()
    do {
        if ($proc.HasExited) { throw "Process exited (code $($proc.ExitCode)) waiting for $description" }
        try { $result=& $query; if($result) { return $result } } catch [System.Windows.Automation.ElementNotAvailableException] { }
        Start-Sleep -Milliseconds 90
    } while ($timer.Elapsed.TotalSeconds -lt $seconds)
    throw "Timeout: $description"
}
function Find-Control([string]$Id) {
    $filter=[System.Windows.Automation.PropertyCondition]::new([System.Windows.Automation.AutomationElement]::AutomationIdProperty,$Id)
    $window.FindFirst([System.Windows.Automation.TreeScope]::Descendants, $filter)
}
function Get-Control([string]$Id) {
    Until { $e=Find-Control $Id; if ($e -and $e.Current.IsEnabled) { $e } } "enabled $Id"
}
function Invoke-Control([string]$Id) {
    $item=Get-Control $Id
    $item.GetCurrentPattern([System.Windows.Automation.InvokePattern]::Pattern).Invoke()
}
function Toggle-Control([string]$Id) {
    $item=Get-Control $Id
    $item.GetCurrentPattern([System.Windows.Automation.TogglePattern]::Pattern).Toggle()
}
try {
    $window=Until {
        $proc.Refresh()
        if ($proc.MainWindowHandle -ne 0) { [System.Windows.Automation.AutomationElement]::FromHandle($proc.MainWindowHandle) }
    } 'main HWND'
    Confirm ($window.Current.ProcessId -eq $launch.pid -and $window.Current.Name -like 'Dirt Town Mod Installer*') 'Real desktop EXE opened in the background'
    $pick=Get-Control 'Pick_mod_economy'
    Confirm ($pick.Current.ControlType -eq [System.Windows.Automation.ControlType]::CheckBox) 'Accessible checkbox'
    Toggle-Control 'Pick_mod_economy'
    Toggle-Control 'Pick_fast_load'
    [void](Until { (Get-Control 'Count').Current.Name -eq '2 / 5' } 'two selected')
    Confirm $true 'Two selected in production UI'
    Invoke-Control 'About_dirt_radio'; [void](Get-Control 'ToggleDetail'); Invoke-Control 'Dismiss'
    Invoke-Control 'Settings';$gameEdit=Get-Control 'GameInput'
    Confirm ($gameEdit.GetCurrentPattern([System.Windows.Automation.ValuePattern]::Pattern).Current.Value -eq $site.Game) 'Settings display only the test game'
    Invoke-Control 'Cancel'
    Invoke-Control 'Tab1'; Invoke-Control 'Diagnose';$report=Get-Control 'ReportText'
    Confirm ($report.GetCurrentPattern([System.Windows.Automation.ValuePattern]::Pattern).Current.Value.Contains('staging5')) 'Diagnosis displays the sandbox branch'
    Invoke-Control 'Finish'; Invoke-Control 'Tab2'; [void](Get-Control 'ReloadHistory');Invoke-Control 'Tab0'
    Invoke-Control 'Primary'
    $choice=Until { (Find-Control 'ConfirmInstall') -or (Find-Control 'Understood') } 'review or process guard'
    if (Find-Control 'ConfirmInstall') {
        Confirm $true 'Review reached without a write'; Invoke-Control 'Cancel'
    } else {
        Confirm (@(Get-Process -Name dirttown,DirtRadio -ErrorAction SilentlyContinue).Count -gt 0) 'Running game prevented a write'; Invoke-Control 'Understood'
    }
    Invoke-Control 'Language'
    [void](Until { (Get-Control 'Language').Current.Name -eq 'EN' } 'English UI')
    Confirm ((Get-Control 'Count').Current.Name -eq '2 / 5') 'Selection survives language and tab switches'
    Confirm (!(Test-Path -LiteralPath (Join-Path $site.Game 'VERSION.dll')) -and !(Test-Path -LiteralPath (Join-Path $site.State 'backups'))) 'No accidental install'
    Invoke-Control 'Close'
    if (!$proc.WaitForExit(7000)) { throw 'Window failed to close within 7 seconds.' }
    Confirm ($proc.ExitCode -eq 0) ("Window exit code was {0}, expected 0" -f $proc.ExitCode)
    Write-Host "Passed $script:Assertions production-window assertions"
} finally {
    if (!$proc.HasExited -and $proc.Path -eq $exe) {
        [void]$proc.CloseMainWindow()
        if (!$proc.WaitForExit(3000)) { & $launcher --stop-pid $launch.pid | Out-Null }
    }
}
