param(
    [Parameter(Mandatory = $true)][string] $Godot,
    [string] $OutputDirectory = (Join-Path $PSScriptRoot '..\dist'),
    [string] $ProjectDirectory = (Join-Path $PSScriptRoot '..\benchmark'),
    [ValidateSet('TransitLab','StationHouse')][string] $Preview = 'TransitLab'
)
$ErrorActionPreference = 'Stop'
$editor = (Resolve-Path -LiteralPath $Godot).Path
$project = (Resolve-Path -LiteralPath $ProjectDirectory).Path
$outPath = [IO.Path]::GetFullPath($OutputDirectory)
$pkgName = 'SlopTower-TransitLab-0.1.0-Windows-x64'
$readme = 'Readme-Windows.txt'
$members = @('SlopTower.exe','SlopTower.pck','README.txt','Godot-Licenses.txt')
if ($Preview -eq 'StationHouse') {
    $versionLine = Select-String -LiteralPath (Join-Path $project 'project.godot') -Pattern '^config/version="([0-9.]+)"$'
    $pkgName = 'SlopTower-StationHouse-' + $versionLine.Matches[0].Groups[1].Value + '-Windows-x64'
    $readme = 'Readme-StationHouse.txt'
} else {
    $members += 'Measure-Transit.ps1'
    # The benchmark and career have separate main scenes and separate release payloads.
    $labStage = Join-Path $PSScriptRoot ('..\build\lab-project-' + [Guid]::NewGuid().ToString('N'))
    [IO.Directory]::CreateDirectory($labStage) | Out-Null
    Get-ChildItem -LiteralPath $project -File | Copy-Item -Destination $labStage
    $project = (Resolve-Path -LiteralPath $labStage).Path
}
$packageDir = Join-Path $outPath $pkgName
[IO.Directory]::CreateDirectory($packageDir) | Out-Null
$exePath = Join-Path $packageDir 'SlopTower.exe'
function Invoke-Godot([string[]] $GameArgs, [string] $ToolPath = $editor) {
    $lines = & $ToolPath @GameArgs 2>&1 | ForEach-Object { "$_" }
    $code = $LASTEXITCODE
    $lines | Out-Host
    if ($code -ne 0 -or ($lines -match 'SCRIPT ERROR|SHADER ERROR|Failed to load script|Project export .* failed')) {
        throw "Godot failed with exit code $code."
    }
    return $lines
}
$version = (& $editor --version | Out-String).Trim()
if ($version -notlike '4.7.2.stable*') { throw "Expected Godot 4.7.2 stable, found $version." }
$null = Invoke-Godot -GameArgs @('--headless','--path',$project,'--import')
$null = Invoke-Godot -GameArgs @('--headless','--path',$project,'--export-release','Windows Desktop',$exePath)
# Release templates accept game arguments after --. Exercise the packaged simulation.
$verification = Invoke-Godot -ToolPath $exePath -GameArgs @('--headless','--','--verify')
$json = $verification | Where-Object { $_.StartsWith('{"errors"') } | Select-Object -Last 1
if (-not $json -or -not ($json | ConvertFrom-Json).passed) { throw 'The packaged regression suite did not pass.' }
$notices = Join-Path $packageDir 'Godot-Licenses.txt'
$null = Invoke-Godot -GameArgs @('--headless','--path',$project,'--script',(Join-Path $PSScriptRoot 'write-licenses.gd'),'--',$notices)
Copy-Item -LiteralPath (Join-Path $PSScriptRoot $readme) -Destination (Join-Path $packageDir 'README.txt')
if ($Preview -eq 'TransitLab') {
    Copy-Item -LiteralPath (Join-Path $PSScriptRoot 'Measure-Transit.ps1') -Destination $packageDir
}
# List package members explicitly so previous local captures cannot enter the download.
Add-Type -AssemblyName System.IO.Compression
Add-Type -AssemblyName System.IO.Compression.FileSystem
$zipPath = Join-Path $outPath "$pkgName.zip"
$tempZip = "$zipPath.$([Guid]::NewGuid().ToString('N')).tmp"
$archive = [IO.Compression.ZipFile]::Open($tempZip, [IO.Compression.ZipArchiveMode]::Create)
try {
    foreach ($file in $members) {
        $entry = $archive.CreateEntry($file, [IO.Compression.CompressionLevel]::Optimal)
        $entry.LastWriteTime = [DateTimeOffset]::new(2026,11,28,0,0,0,[TimeSpan]::Zero)
        $source = [IO.File]::OpenRead((Join-Path $packageDir $file))
        try {
            $target = $entry.Open()
            try { $source.CopyTo($target) } finally { $target.Dispose() }
        } finally { $source.Dispose() }
    }
} finally {
    $archive.Dispose()
}
Move-Item -Force -LiteralPath $tempZip -Destination $zipPath
$hash = (Get-FileHash -Algorithm SHA256 -LiteralPath $zipPath).Hash.ToLowerInvariant()
[IO.File]::WriteAllText("$zipPath.sha256", "$hash  $pkgName.zip" + [Environment]::NewLine)
Write-Output "Built $zipPath"
