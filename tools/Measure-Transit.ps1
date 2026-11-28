param(
    [string] $Executable = (Join-Path $PSScriptRoot 'SlopTower.exe'),
    [string] $OutputDirectory
)
$ErrorActionPreference = 'Stop'
$exePath = (Resolve-Path -LiteralPath $Executable).Path
if (-not $OutputDirectory) {
    $stamp = Get-Date -Format 'yyyy-MM-dd_HH-mm-ss-fff'
    $OutputDirectory = Join-Path $env:APPDATA "SlopTower\TransitLab\captures\$stamp"
}
$outPath = [IO.Path]::GetFullPath($OutputDirectory)
[IO.Directory]::CreateDirectory($outPath) | Out-Null
foreach ($name in 'report-1x.json','report-4x.json','host.json','host-samples.csv','gpu-samples.csv','engine.log') {
    if (Test-Path -LiteralPath (Join-Path $outPath $name)) {
        throw "Choose a fresh capture folder. $name already exists."
    }
}
$logPath = Join-Path $outPath 'engine.log'
$arguments = @('--fullscreen', '--resolution', '1920x1080', '--audio-driver', 'Dummy',
    '--log-file', ('"' + $logPath + '"'), '--', '--capture', ('"--out=' + $outPath + '"'))
$samples = [Collections.Generic.List[object]]::new()
$gpuTool = Get-Command -Name nvidia-smi.exe -ErrorAction SilentlyContinue
$gpuSampler = $null
$game = $null
try {
    if ($gpuTool) {
        $gpuPath = Join-Path $outPath 'gpu-samples.csv'
        $gpuSampler = Start-Process -FilePath $gpuTool.Source -WindowStyle Hidden -PassThru -ArgumentList @(
            '--query-gpu=timestamp,name,driver_version,utilization.gpu,memory.used,clocks.current.graphics',
            '--format=csv', '-l', '1', '-f', ('"' + $gpuPath + '"'))
    }
    $game = Start-Process -FilePath $exePath -WorkingDirectory (Split-Path $exePath) -ArgumentList $arguments -WindowStyle Normal -PassThru
    $clock = [Diagnostics.Stopwatch]::StartNew()
    while (-not $game.HasExited) {
        $game.Refresh()
        if ($game.HasExited) { break }
        $samples.Add([pscustomobject]@{
            wall_seconds = [Math]::Round($clock.Elapsed.TotalSeconds, 3)
            working_set_mib = [Math]::Round($game.WorkingSet64 / 1MB, 2)
            private_mib = [Math]::Round($game.PrivateMemorySize64 / 1MB, 2)
            process_cpu_seconds = [Math]::Round($game.TotalProcessorTime.TotalSeconds, 3)
        })
        [void] $game.WaitForExit(750)
    }
    $game.WaitForExit()
    if ($game.ExitCode -ne 0) { throw "SlopTower exited with code $($game.ExitCode). See $logPath" }
} finally {
    if ($gpuSampler -and -not $gpuSampler.HasExited) {
        $gpuSampler.Kill()
        $gpuSampler.WaitForExit()
    }
    if ($game -and -not $game.HasExited) {
        $game.Kill()
        $game.WaitForExit()
    }
    $samples | Export-Csv -NoTypeInformation -LiteralPath (Join-Path $outPath 'host-samples.csv')
}
$normal = Get-Content -Raw -LiteralPath (Join-Path $outPath 'report-1x.json') | ConvertFrom-Json
$fast = Get-Content -Raw -LiteralPath (Join-Path $outPath 'report-4x.json') | ConvertFrom-Json
if ($normal.travel.digest -ne $fast.travel.digest -or $normal.debug_build -or $fast.debug_build) {
    throw 'Capture requires matching travel digests from both release passes.'
}
$hostReport = [ordered]@{
    cpu = (Get-ItemProperty 'HKLM:\HARDWARE\DESCRIPTION\System\CentralProcessor\0').ProcessorNameString.Trim()
    logical_processors = [Environment]::ProcessorCount
    gpu = $normal.gpu
    working_set_peak_mib = ($samples | Measure-Object working_set_mib -Maximum).Maximum
    private_peak_mib = ($samples | Measure-Object private_mib -Maximum).Maximum
    samples = $samples.Count
    sample_interval_ms = 750
    viewport = $normal.viewport
}
$hostReport | ConvertTo-Json | Set-Content -Encoding utf8 -LiteralPath (Join-Path $outPath 'host.json')
Write-Output "Two full rushes recorded in $outPath"
