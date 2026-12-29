#requires -Version 7.2
# Package a completed Windows x64 build. No builds, downloads or publication here.
using namespace System.IO
using namespace System.IO.Compression
using namespace System.Reflection.Metadata
using namespace System.Reflection.PortableExecutable
using namespace System.Security.Cryptography

[CmdletBinding()]
param(
    [Parameter(Mandatory)][ValidateNotNullOrEmpty()][string]$BuildDir,
    [Parameter(Mandatory)][ValidateNotNullOrEmpty()][string]$OutDir
)
Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'
$root = [DirectoryInfo]::new((Join-Path $PSScriptRoot '..'))
$build = [DirectoryInfo]::new($ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($BuildDir))
$out = [DirectoryInfo]::new($ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($OutDir))
if (!$build.Exists) { throw "Build folder not found: $build" }
if (!$out.Parent -or (Test-Path -LiteralPath $out.FullName)) { throw "Use a new output folder: $out" }
for ($dir = $out; $dir; $dir = $dir.Parent) {
    if ($dir.FullName.TrimEnd('\') -eq $root.FullName.TrimEnd('\')) { throw 'OutDir must be outside the source tree.' }
    if ($dir.Exists -and ($dir.Attributes -band [FileAttributes]::ReparsePoint)) { throw "Linked output path: $dir" }
    if ($dir.Parent -and $dir.Name -match '[. ]$|:') { throw "Invalid output path: $dir" }
}

$glass = 'DirtTownModInstaller.exe'
$console = 'DirtTownModInstaller.Console.exe'
$bat = 'DirtTownModInstaller.bat'
$utf8 = [Text.UTF8Encoding]::new($false, $true)
function Read-InputFile([string]$Path) {
    $file = [FileInfo]::new($Path)
    if (!$file.Exists -or !$file.Length -or ($file.Attributes -band [FileAttributes]::ReparsePoint)) {
        throw "Expected a nonempty regular file: $Path"
    }
    return ,([File]::ReadAllBytes($Path))
}
function Get-Digest([byte[]]$Bytes) {
    [Convert]::ToHexString([SHA256]::HashData($Bytes)).ToLowerInvariant()
}

# Read PE metadata, never execute or load either input assembly. Catch a stale
# same-version build as well as mixed architectures, swapped EXEs and wrong tags.
function Assert-Executable([string]$Name, [Subsystem]$Kind, [hashtable]$Required) {
    $path = Join-Path $build.FullName $Name
    $info = [Diagnostics.FileVersionInfo]::GetVersionInfo($path)
    $stream = [MemoryStream]::new($entries[$Name], $false)
    $pe = [PEReader]::new($stream)
    try {
        $headers = $pe.PEHeaders
        $md = [PEReaderExtensions]::GetMetadataReader($pe)
        $assembly = $md.GetAssemblyDefinition()
        if ($headers.CoffHeader.Machine -ne [Machine]::Amd64 -or $headers.PEHeader.Subsystem -ne $Kind -or
            $md.GetString($assembly.Name) -cne [Path]::GetFileNameWithoutExtension($Name) -or
            $assembly.Version.ToString() -cne "$version.0" -or $info.FileVersion -cne "$version.0" -or
            $info.ProductVersion -cne $version) { throw "Unexpected identity, platform or version: $Name (expected $version)" }
        $resources = $pe.GetSectionData($headers.CorHeader.ResourcesDirectory.RelativeVirtualAddress)
        foreach ($handle in $md.ManifestResources) {
            $resource = $md.GetManifestResource($handle)
            $key = $md.GetString($resource.Name)
            if (!$Required.ContainsKey($key)) { continue }
            if (!$resource.Implementation.IsNil) { throw "Not embedded in ${Name}: $key" }
            $offset = [int]$resource.Offset
            $length = $resources.GetReader($offset, 4).ReadInt32()
            $bytes = $resources.GetReader(($offset + 4), $length).ReadBytes($length)
            if ((Get-Digest $bytes) -cne $Required[$key]) { throw "Stale resource in ${Name}: $key" }
            $Required.Remove($key)
        }
        if ($Required.Count) { throw "Missing resource in ${Name}: $($Required.Keys -join ', ')" }
    } finally { $pe.Dispose(); $stream.Dispose() }
}

# A closed list, not a recursive copy of the compiler output or source tree.
$entries = [ordered]@{}
foreach ($name in $glass, $console) { $entries[$name] = Read-InputFile (Join-Path $build.FullName $name) }
foreach ($name in $bat, 'README.md', 'LICENSE', 'docs/GLASS.md') { $entries[$name] = Read-InputFile (Join-Path $root.FullName $name) }
$text = $utf8.GetString($entries[$bat])
if ($text[0] -eq [char]0xFEFF -or $text -match '(?<!\r)\n|\r(?!\n)') { throw 'The BAT must be UTF-8 without BOM, with CRLF line endings.' }
$versions = [regex]::Matches($text, '(?m)^\$script:AppVersion[ \t]*=[ \t]*''([0-9]+\.[0-9]+\.[0-9]+)''[ \t]*\r?$')
if ($versions.Count -ne 1) { throw 'Expected one stable AppVersion in the BAT.' }
$version = $versions[0].Groups[1].Value
$tag = "v$version"
$zipName = "DirtTownModInstaller-$tag.zip"
$engineHash = Get-Digest $entries[$bat]
$catalogHash = Get-Digest (Read-InputFile (Join-Path $root.FullName 'catalog.json'))
Assert-Executable $glass WindowsGui @{ 'Installer.bat' = $engineHash; 'Catalog.json' = $catalogHash }
Assert-Executable $console WindowsCui @{ 'Installer.bat' = $engineHash }

# Create a fresh sibling, then rename it atomically. Never merge into an
# existing destination, even if it appears while the ZIP is being written.
$parent = [Directory]::CreateDirectory($out.Parent.FullName)
$stage = New-Item -ItemType Directory -Path $parent.FullName -Name ('.dtmi-' + [guid]::NewGuid().ToString('N'))
$created = [Collections.Generic.List[string]]::new()
function New-Output([string]$Name) {
    $path = Join-Path $stage.FullName $Name
    $handle = [File]::Open($path, [FileMode]::CreateNew, [FileAccess]::Write, [FileShare]::None)
    $created.Add($path)
    return $handle
}
function Write-OutputFile([string]$Name, [byte[]]$Bytes) {
    $handle = New-Output $Name
    try { $handle.Write($Bytes, 0, $Bytes.Length) } finally { $handle.Dispose() }
}
try {
    foreach ($name in $glass, $console, $bat) { Write-OutputFile $name $entries[$name] }
    $zipStream = New-Output $zipName
    try {
        $zip = [ZipArchive]::new($zipStream, [ZipArchiveMode]::Create, $true)
        try {
            foreach ($name in $entries.Keys) {
                $item = $zip.CreateEntry($name, [CompressionLevel]::Optimal)
                $item.LastWriteTime = [DateTimeOffset]::new(2000, 1, 1, 0, 0, 0, [TimeSpan]::Zero)
                $stream = $item.Open()
                try { $stream.Write($entries[$name], 0, $entries[$name].Length) } finally { $stream.Dispose() }
            }
        } finally { $zip.Dispose() }
    } finally { $zipStream.Dispose() }
    $check = [ZipFile]::OpenRead((Join-Path $stage.FullName $zipName))
    try {
        if ($check.Entries.Count -ne $entries.Count) { throw 'Unexpected ZIP inventory.' }
        foreach ($name in $entries.Keys) {
            $stream = $check.GetEntry($name).Open()
            try { $hash = [Convert]::ToHexString([SHA256]::HashData($stream)).ToLowerInvariant() } finally { $stream.Dispose() }
            if ($hash -cne (Get-Digest $entries[$name])) { throw "ZIP verification failed: $name" }
        }
    } finally { $check.Dispose() }
    $lines = foreach ($name in $glass, $console, $bat, $zipName) {
        $hash = (Get-FileHash -Algorithm SHA256 -LiteralPath (Join-Path $stage.FullName $name)).Hash.ToLowerInvariant()
        "$hash  $name"
    }
    Write-OutputFile 'SHA256SUMS.txt' ($utf8.GetBytes(($lines -join "`n") + "`n"))
    [Directory]::Move($stage.FullName, $out.FullName)
} catch {
    # Never recursively remove a directory or delete the requested output.
    foreach ($file in $created) { [File]::Delete($file) }
    [Directory]::Delete($stage.FullName, $false)
    throw
}
[pscustomobject]@{ Tag = $tag; OutDir = $out.FullName; Zip = $zipName }
