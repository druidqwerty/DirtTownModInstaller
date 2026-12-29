# Local, deterministic x64 build. No package restore, network or publish step.
[CmdletBinding()]
param(
    [Parameter(Mandatory=$true)][string]$OutDir,
    [switch]$Tests,
    [switch]$ConsoleOnly
)
$ErrorActionPreference = 'Stop'
Set-StrictMode -Version Latest
$root = [IO.Path]::GetFullPath((Join-Path $PSScriptRoot '..'))
$out = $ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($OutDir)
if (($out.TrimEnd('\')+'\').StartsWith($root.TrimEnd('\')+'\',[StringComparison]::OrdinalIgnoreCase)) {
    throw 'Use an output folder outside the source tree, e.g. -OutDir ..\local.'
}
[void][IO.Directory]::CreateDirectory($out)
$env:DOTNET_CLI_TELEMETRY_OPTOUT = '1'
$env:DOTNET_NOLOGO = '1'
$fx = Join-Path $env:SystemRoot 'Microsoft.NET\Framework64\v4.0.30319'
$dotnet = (Get-Command dotnet.exe -CommandType Application -ErrorAction Stop | Select-Object -First 1).Source
$sdks = @(& $dotnet --list-sdks)
if ($LASTEXITCODE -ne 0) { throw 'Cannot enumerate .NET SDKs.' }
$sdk = @($sdks | Where-Object { $_ -match '^8\.0\.\d+ \[.+\]$' } | Select-Object -Last 1)
if (!$sdk.Count -or $sdk[0] -notmatch '^(\S+) \[(.+)\]$') { throw 'The .NET 8 SDK is required for the build only.' }
$csc = Join-Path $Matches[2] ($Matches[1] + '\Roslyn\bincore\csc.dll')
if (!(Test-Path -LiteralPath $csc -PathType Leaf)) { throw "Missing compiler: $csc" }
$bat = Join-Path $root 'DirtTownModInstaller.bat'
$text = [IO.File]::ReadAllText($bat, [Text.UTF8Encoding]::new($false, $true))
if ($text -match '(?<!\r)\n' -or $text -notmatch '(?m)^\$script:AppVersion\s*=\s*''(\d+\.\d+\.\d+)([-.a-z0-9]*)''') { throw 'Check BAT version or CRLF.' }
$number = $Matches[1]; $label = $Matches[1]+$Matches[2]
$generated = Join-Path $out 'BuildInfo.cs'
[IO.File]::WriteAllText($generated,(@"
using System.Reflection;
[assembly: AssemblyVersion("$number.0")]
[assembly: AssemblyFileVersion("$number.0")]
[assembly: AssemblyInformationalVersion("$label")]
namespace DirtTown.Installer { internal static class BuildInfo { public const string Version = "$label"; } }
"@), [Text.UTF8Encoding]::new($false))
$flags = @('/noconfig','/nostdlib+','/nologo','/utf8output','/codepage:65001','/langversion:12','/platform:x64','/optimize+','/deterministic+','/warnaserror+',
    "/win32manifest:$root\desktop\app.manifest", "/win32icon:$root\desktop\art\garage.ico", "/resource:$bat,Installer.bat", "/pathmap:$root=/_/,$out=/build/")
$baseRefs = @('mscorlib','System','System.Core')
$baseSources = @('desktop\Program.cs','desktop\Engine.cs')
$guiRefs = @('System.Runtime.Serialization','System.Xml','System.Xaml','System.Drawing','System.Windows.Forms','WPF\PresentationCore','WPF\PresentationFramework','WPF\WindowsBase','WPF\UIAutomationTypes','WPF\UIAutomationProvider')
function Compile-Desktop([string]$Name, [string]$Kind, [string[]]$References, [string[]]$Sources, [string[]]$Extra) {
    $target = Join-Path $out $Name
    $compilerArgs = @($flags) + @("/target:$Kind", "/out:$target") + $Extra
    foreach ($r in $References) { $compilerArgs += "/reference:$fx\$r.dll" }
    foreach ($s in $Sources) { $compilerArgs += Join-Path $root $s }
    & $dotnet $csc @compilerArgs $generated
    if ($LASTEXITCODE -ne 0) { throw "Failed to compile $Name." }
    Write-Host ("{0}   {1}   {2:N0} bytes   SHA256 {3}" -f $Name,$label,(Get-Item -LiteralPath $target).Length,(Get-FileHash -LiteralPath $target -Algorithm SHA256).Hash)
}
Compile-Desktop 'DirtTownModInstaller.Console.exe' 'exe' $baseRefs $baseSources @('/define:CONSOLE')
if ($ConsoleOnly) { return }
$desktopSources = $baseSources + @('desktop\Model.cs','desktop\Glass.cs','desktop\Controls.cs','desktop\Catalog.cs','desktop\Operations.cs','desktop\Settings.cs')
$res = @("/resource:$root\desktop\Theme.xaml,Theme.xaml", "/resource:$root\catalog.json,Catalog.json")
foreach ($asset in 'quarry.jpg','frost.jpg','mod_economy.jpg','character_skins.jpg','dirt_radio.jpg','fast_load.jpg','g350d_pack.jpg','garage.ico') {
    $res += "/resource:$root\desktop\art\$asset,Art.$asset"
}
Compile-Desktop 'DirtTownModInstaller.exe' 'winexe' ($baseRefs+$guiRefs) $desktopSources $res
if ($Tests) {
    Compile-Desktop 'GlassChecks.exe' 'exe' ($baseRefs+$guiRefs) ($desktopSources+@('tests\desktop\GlassChecks.cs')) ($res+@('/main:DirtTown.Installer.GlassChecks'))
}
