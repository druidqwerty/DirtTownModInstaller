# Creates only synthetic payloads. The destination must not already exist.
param([Parameter(Mandatory=$true)][string]$Destination)
$ErrorActionPreference='Stop'
Set-StrictMode -Version Latest
$script:SandboxRoot=$ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($Destination)
if (Test-Path -LiteralPath $script:SandboxRoot) { throw "Use an unused test path: $script:SandboxRoot" }
$script:Utf8NoBom=[Text.UTF8Encoding]::new($false)
# Use precisely the test builders from the BAT suite, never its top-level execution block.
$tokens=$null; $parseErrors=$null
$ast=[Management.Automation.Language.Parser]::ParseFile((Join-Path $PSScriptRoot '..\test_bat_installer.ps1'),[ref]$tokens,[ref]$parseErrors)
if ($parseErrors.Count) { throw $parseErrors[0] }
foreach($key in 'Write-Utf8File','Get-Sha256Hex','New-SandboxEnv','New-TestBundle') {
    $fn=$ast.Find({param($node) $node -is [Management.Automation.Language.FunctionDefinitionAst] -and $node.Name -eq $key},$false)
    if(!$fn) { throw "Missing fixture: $key" }
    . ([scriptblock]::Create($fn.Extent.Text))
}
$site=New-SandboxEnv 'site'
$bundle=New-TestBundle (Join-Path $script:SandboxRoot 'pack') 'v0.0.0-test'
Write-Utf8File (Join-Path $site.GameDir 'mod_shop_prices.local.toml') 'keep = true'
Write-Utf8File (Join-Path $site.GameDir 'character_skins_config.toml') 'keep = true'
Write-Utf8File (Join-Path $site.GameDir 'fast_load_config.toml') 'keep = true'
Write-Utf8File (Join-Path $script:SandboxRoot 'installer-test.marker') 'DTMI-WPF-TEST-1'
foreach($name in 'Roaming','Local','Temp','Screens'){ [void][IO.Directory]::CreateDirectory((Join-Path $script:SandboxRoot $name)) }
@{Root=$script:SandboxRoot;Game=$site.GameDir;Workshop=$site.WsDir;Profile=$site.ProfDir;State=$site.StateDir;Bundle=$bundle.Dir}
