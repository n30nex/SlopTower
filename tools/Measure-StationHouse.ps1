param(
    [Parameter(Mandatory = $true)][string] $Godot,
    [Parameter(Mandatory = $true)][string] $GameExecutable,
    [Parameter(Mandatory = $true)][string] $OutputDirectory,
    [ValidateSet(3,12,220)][int[]] $Floors = @(3,12,220)
)
$ErrorActionPreference = 'Stop'
$editorPath = (Resolve-Path -LiteralPath $Godot).Path
$gamePath = (Resolve-Path -LiteralPath $GameExecutable).Path
$gamePack = [IO.Path]::ChangeExtension($gamePath, '.pck')
if (-not (Test-Path -LiteralPath $gamePack -PathType Leaf)) { throw "Missing game pack $gamePack" }
$packHash = (Get-FileHash -Algorithm SHA256 -LiteralPath $gamePack).Hash
$resultsPath = [IO.Directory]::CreateDirectory($OutputDirectory).FullName
$work = [IO.Directory]::CreateDirectory((Join-Path $resultsPath ('observer-' + [guid]::NewGuid().ToString('N')))).FullName
$project = [IO.Directory]::CreateDirectory((Join-Path $work 'project')).FullName
$runtime = Join-Path $work 'Observer.exe'
Copy-Item -LiteralPath $gamePath -Destination $runtime
Copy-Item -LiteralPath (Join-Path $PSScriptRoot 'measure-station-house.gd') -Destination (Join-Path $project 'observer.gd')
Copy-Item -LiteralPath (Join-Path $PSScriptRoot '..\benchmark\export_presets.cfg') -Destination $project

# Match the 0.2.0 release display and rendering settings at engine initialization, before mounting its pack.
[IO.File]::WriteAllText((Join-Path $project 'project.godot'), @'
config_version=5
[application]
config/name="Station House measurement"
run/main_scene="res://observer.tscn"
config/use_custom_user_dir=true
config/custom_user_dir_name="SlopTower/StationHouse-Measurement"
[display]
window/size/viewport_width=1920
window/size/viewport_height=1080
window/size/window_width_override=1440
window/size/window_height_override=810
window/stretch/mode="canvas_items"
window/stretch/aspect="expand"
window/vsync/vsync_mode=0
[rendering]
renderer/rendering_method="forward_plus"
renderer/rendering_method.mobile="gl_compatibility"
anti_aliasing/quality/msaa_3d=1
lights_and_shadows/directional_shadow/size=4096
lights_and_shadows/directional_shadow/soft_shadow_filter_quality=2
lights_and_shadows/positional_shadow/soft_shadow_filter_quality=2
environment/defaults/default_clear_color=Color(0.073,0.12,0.17,1)
[physics]
common/physics_ticks_per_second=30
'@)
[IO.File]::WriteAllText((Join-Path $project 'observer.tscn'), @'
[gd_scene load_steps=2 format=3]
[ext_resource type="Script" path="res://observer.gd" id="1"]
[node name="Observer" type="Node"]
script = ExtResource("1")
'@)

& $editorPath --headless --path $project --log-file (Join-Path $work 'import.log') --import | Out-Host
if ($LASTEXITCODE -ne 0) { throw 'Godot could not import the observer project.' }
& $editorPath --headless --path $project --log-file (Join-Path $work 'export.log') --export-pack 'Windows Desktop' (Join-Path $work 'Observer.pck') | Out-Host
if ($LASTEXITCODE -ne 0) { throw 'Godot could not export the observer pack.' }
$rates = @{3 = 1; 12 = 4; 220 = 8}

function Get-NearestRanks($Values, $Probabilities) {
    $sorted = @($Values | Sort-Object)
    foreach ($probability in $Probabilities) {
        $position = [int][math]::Ceiling($probability * $sorted.Count) - 1
        [math]::Round($sorted[$position], 3)
    }
}

function Get-FrameSummary($Rows) {
    if (-not $Rows) { return @{} }
    $milliseconds = @($Rows | ForEach-Object { [double]$_.frame_us / 1000 })
    $gpu = @($Rows | ForEach-Object { if ([double]$_.viewport_gpu_ms -gt 0) { [double]$_.viewport_gpu_ms } })
    $cpu = @($Rows | ForEach-Object { if ([double]$_.viewport_cpu_ms -gt 0) { [double]$_.viewport_cpu_ms } })
    $draws = @($Rows | ForEach-Object { [int]$_.draws })
    $seconds = ($milliseconds | Measure-Object -Sum).Sum / 1000
    return [ordered]@{
        n = $milliseconds.Count
        seconds = [math]::Round($seconds, 3)
        mean_fps = [math]::Round($milliseconds.Count / $seconds, 2)
        frame_ms_p50_p95_p99_max = @(Get-NearestRanks $milliseconds @(0.50, 0.95, 0.99, 1))
        gpu_samples = $gpu.Count
        gpu_ms_p50_p95 = @(if ($gpu.Count) { Get-NearestRanks $gpu @(0.50, 0.95) })
        cpu_samples = $cpu.Count
        render_cpu_ms_p50_p95 = @(if ($cpu.Count) { Get-NearestRanks $cpu @(0.50, 0.95) })
        draw_calls_p50_peak = @(Get-NearestRanks $draws @(0.50, 1))
        above_33ms_frames = @($milliseconds | Where-Object { $_ -gt (1000/30) }).Count
    }
}

foreach ($floorCount in $Floors) {
    $dest = [IO.Directory]::CreateDirectory((Join-Path $resultsPath "$floorCount-floors")).FullName
    $speed = $rates[$floorCount]
    & $runtime --fullscreen --resolution 1920x1080 --audio-driver Dummy --log-file (Join-Path $dest 'engine.log') -- "--pack=$gamePack" "--results=$dest" "--floors=$floorCount" "--speed=$speed" | Out-Host
    if ($LASTEXITCODE -ne 0) { throw "The $floorCount-floor run failed. See $dest\engine.log" }
    $report = Get-Content -Raw -LiteralPath (Join-Path $dest 'run.json') | ConvertFrom-Json
    if ($report.pck_sha256 -ine $packHash -or -not $report.complete_day -or $report.initial.floors -ne $floorCount) { throw "The run did not complete the requested tower on the supplied pack." }
    if ($report.surface[0] -ne 1920 -or $report.surface[1] -ne 1080) { throw "The $floorCount-floor test did not render at 1920x1080. Change the fullscreen monitor resolution and retry." }
    $trace = Import-Csv -LiteralPath (Join-Path $dest 'frames.csv')
    $summary = [ordered]@{
        entire_day = Get-FrameSummary $trace
        daylight_0700_through_1759 = Get-FrameSummary @($trace | Where-Object { [int]$_.clock_minute -ge 420 -and [int]$_.clock_minute -lt 1080 })
        night_2100_through_0459 = Get-FrameSummary @($trace | Where-Object { [int]$_.clock_minute -ge 1260 -and [int]$_.clock_minute -lt 1740 })
        fit_morning = Get-FrameSummary @($trace | Where-Object { $_.camera_phase -eq '0' })
        focused_midday = Get-FrameSummary @($trace | Where-Object { $_.camera_phase -eq '1' })
        fit_overnight = Get-FrameSummary @($trace | Where-Object { $_.camera_phase -eq '2' })
    }
    [IO.File]::WriteAllText((Join-Path $dest 'statistics.json'), ($summary | ConvertTo-Json -Depth 4))
    $full = $summary.entire_day
    '{0} floors, {1} frames, {2:N2} FPS, p95 {3:N2} ms' -f $floorCount,$full.n,$full.mean_fps,$full.frame_ms_p50_p95_p99_max[1]
}
