param(
    [Parameter(Mandatory = $true)][string] $GameExecutable,
    [Parameter(Mandatory = $true)][string] $OutputDirectory
)
$ErrorActionPreference = 'Stop'
$gamePath = (Resolve-Path -LiteralPath $GameExecutable).Path
$outputPath = [IO.Directory]::CreateDirectory($OutputDirectory).FullName
$capturePath = [IO.Directory]::CreateDirectory((Join-Path $outputPath ('gallery-' + [Guid]::NewGuid().ToString('N')))).FullName
$reportPath = Join-Path $capturePath 'visual-check.json'
$options = @('--fullscreen','--resolution','1920x1080','--audio-driver','Dummy',
    '--log-file',('"' + (Join-Path $capturePath 'engine.log') + '"'),'--',
    ('"--visual-check=' + $capturePath.Replace('\','/') + '"'))
$capture = Start-Process -FilePath $gamePath -ArgumentList $options -PassThru -WindowStyle Hidden
try {
    $timeout = [Diagnostics.Stopwatch]::StartNew()
    $report = $null
    while ($timeout.Elapsed.TotalSeconds -lt 90) {
        if (Test-Path -LiteralPath $reportPath) {
            try {
                $report = Get-Content -Raw -LiteralPath $reportPath | ConvertFrom-Json
            } catch {
                $report = $null
            }
            if ($report) { break }
        }
        if ($capture.HasExited) { break }
        Start-Sleep -Milliseconds 200
    }
    if (-not $report.passed -or ($report.viewport -join 'x') -ne '1920x1080' -or $report.views.Count -ne 4) {
        throw "Incomplete full-HD gallery. See $capturePath."
    }
    foreach ($view in 'dawn','noon','dusk','night') {
        if ((Get-Item -LiteralPath (Join-Path $capturePath "$view.jpg")).Length -lt 1024) {
            throw "Missing rendered image for $view."
        }
    }
    "Saved four full-HD views and the completed day report to $capturePath"
} finally {
    # Some Windows Vulkan drivers linger during GPU teardown after readback.
    # Wait for normal exit, then reclaim only the process spawned by this run.
    if (-not $capture.WaitForExit(5000)) {
        $null = $capture.CloseMainWindow()
        if (-not $capture.WaitForExit(2000)) {
            $capture.Kill()
            $capture.WaitForExit()
        }
    }
    $capture.Dispose()
}
