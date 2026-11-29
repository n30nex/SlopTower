param(
    [Parameter(Mandatory)][string] $Godot,
    [Parameter(Mandatory)][string] $GameDirectory,
    [Parameter(Mandatory)][string] $Reference
)
$ErrorActionPreference = 'Stop'
$editor = (Resolve-Path -LiteralPath $Godot).Path
$folder = (Resolve-Path -LiteralPath $GameDirectory).Path
$manifest = (Resolve-Path -LiteralPath $Reference).Path
$pack = Join-Path $folder 'SlopTower.pck'
$files = (Get-Content -LiteralPath $manifest -Raw | ConvertFrom-Json).files
$required = @($files.PSObject.Properties.Name)
$actual = @(Get-ChildItem -LiteralPath $folder -Force | ForEach-Object Name)
if (@(Compare-Object $required $actual).Count) { throw 'Unexpected Windows package contents.' }
foreach ($item in $files.PSObject.Properties) {
    if ($item.Name -ne 'SlopTower.pck' -and (Get-FileHash -LiteralPath (Join-Path $folder $item.Name)).Hash -ne $item.Value) {
        throw "Package member differs from the verified build: $($item.Name)"
    }
}
python (Join-Path $PSScriptRoot 'pack_contents.py') $pack --expected $manifest
if ($LASTEXITCODE -ne 0) { throw 'Game resources differ from the verified build.' }

function Invoke-Check([string] $Binary, [string[]] $Arguments, [string] $Label, [switch] $Entry) {
    $output = & $Binary --headless --audio-driver Dummy @Arguments 2>&1 | Out-String
    $exit = $LASTEXITCODE
    Write-Host $output
    if ($exit -ne 0 -or $output -match 'SCRIPT ERROR|SHADER ERROR|Failed to load script') { throw "Failed $Label" }
    if ($Entry) {
        if ($output -notmatch 'connections: true') { throw 'Unexpected career entry scene.' }
        return
    }
    $report = $output -split "`n" | Where-Object { $_ -match '^\{.*"passed"' } | Select-Object -Last 1
    if (-not $report -or -not ($report | ConvertFrom-Json).passed) { throw "Failed $Label" }
}

$previousProfile = $env:APPDATA
$temporaryRoot = [IO.DirectoryInfo]::new([IO.Path]::GetTempPath())
$testProfile = $temporaryRoot.CreateSubdirectory('SlopTower-test-' + [guid]::NewGuid().ToString('N'))
$env:APPDATA = $testProfile.FullName
try {
    $entry = Join-Path $PSScriptRoot 'verify-entry-scene.gd'
    Invoke-Check $editor @('--main-pack',$pack,'--script',$entry,'--','--station-house') 'entry scene' -Entry
    Invoke-Check (Join-Path $folder 'SlopTower.exe') @('--','--verify') 'career simulation'
    $fixtures = @(
        'verify-station-controls.gd','verify-station-management.gd','verify-construction-input.gd',
        'verify-bank-controls.gd','verify-presentation-controls.gd','verify-tower-sound.gd',
        'verify-sky-art.gd','verify-interior-art.gd','verify-condo-controls.gd','verify-condo-interiors.gd',
        'verify-maintenance-controls.gd','verify-maintenance-art.gd','verify-lift-timetable.gd',
        'verify-tower-overview.gd','verify-tower-desk.gd','verify-concourse-desk.gd','verify-subgrade-art.gd',
        'verify-playbill-desk.gd','verify-fourth-night.gd','verify-hall-music.gd','verify-city-review-desk.gd','verify-hall-audience.gd',
        'verify-inspector-art.gd','verify-live-construction.gd','verify-live-build-saves.gd','verify-live-build-highrise.gd','verify-live-worksite.gd'
    )
    foreach ($fixture in $fixtures) {
        Invoke-Check $editor @('--main-pack',$pack,'--script',(Join-Path $PSScriptRoot $fixture)) $fixture
    }
} finally {
    $env:APPDATA = $previousProfile
    if ($testProfile.Parent.FullName.TrimEnd('\') -eq $temporaryRoot.FullName.TrimEnd('\')) {
        Remove-Item -LiteralPath $testProfile.FullName -Recurse -Force
    }
}
