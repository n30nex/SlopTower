param(
    [Parameter(Mandatory = $true)][string] $Godot,
    [string] $OutputDirectory = (Join-Path $PSScriptRoot '..\dist')
)
$ErrorActionPreference = 'Stop'
$root = (Resolve-Path -LiteralPath (Join-Path $PSScriptRoot '..')).Path
$source = Join-Path $root 'benchmark'
$stage = Join-Path $root ('build\station-project-' + [Guid]::NewGuid().ToString('N'))
[IO.Directory]::CreateDirectory($stage) | Out-Null
foreach ($name in 'export_presets.cfg','morning_220.json','simulation.gd','bank_routes.gd','section.gd','panel.gd','traffic_plot.gd') {
    Copy-Item -LiteralPath (Join-Path $source $name) -Destination $stage
    if (Test-Path -LiteralPath (Join-Path $source "$name.uid")) {
        Copy-Item -LiteralPath (Join-Path $source "$name.uid") -Destination $stage
    }
}
Copy-Item -Recurse -LiteralPath (Join-Path $source 'career') -Destination $stage
$project = [IO.File]::ReadAllText((Join-Path $source 'project.godot'))
$project = $project.Replace('SlopTower Transit Lab','SlopTower Station House').Replace('res://main.tscn','res://career/station.tscn')
$project = $project.Replace('SlopTower/TransitLab','SlopTower/StationHouse').Replace('config/version="0.1.0"','config/version="0.11.0"')
$project = $project.Replace('renderer/rendering_method="gl_compatibility"','renderer/rendering_method="forward_plus"')
$project = $project.Replace('anti_aliasing/quality/msaa_3d=1',@'
anti_aliasing/quality/msaa_3d=1
lights_and_shadows/directional_shadow/size=4096
lights_and_shadows/directional_shadow/soft_shadow_filter_quality=2
lights_and_shadows/positional_shadow/soft_shadow_filter_quality=2
'@)
[IO.File]::WriteAllText((Join-Path $stage 'project.godot'), $project)
& (Join-Path $PSScriptRoot 'Build-TransitLab.ps1') -Godot $Godot -ProjectDirectory $stage -OutputDirectory $OutputDirectory -Preview StationHouse
