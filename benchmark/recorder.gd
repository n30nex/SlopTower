extends RefCounted

class Samples:
	var frames := PackedFloat32Array()
	var cpu := PackedFloat32Array()
	var gpu := PackedFloat32Array()
	var draws := PackedInt32Array()
	var active := PackedInt32Array()
	var queued := PackedInt32Array()
	var tick := PackedInt32Array()
	var selection := PackedFloat32Array()
	var attempted := 0

var views := {}
var tick_times := PackedFloat32Array()
var started_usec := 0
var speed: int
var output_dir: String

func _init(rate: int, folder: String):
	speed = rate
	output_dir = folder
	for key in ["Lobby", "Room", "Skyline"]:
		views[key] = Samples.new()
	started_usec = Time.get_ticks_usec()

func frame(view: String, ms: float, cpu: float, gpu: float, calls: int, sim):
	var v: Samples = views[view]
	v.frames.append(ms)
	v.cpu.append(cpu)
	v.gpu.append(gpu)
	v.draws.append(calls)
	v.tick.append(sim.now)
	v.active.append(sim.active())
	v.queued.append(sim.counts[sim.QUEUED])

func stats(values: PackedFloat32Array) -> Dictionary:
	if values.is_empty():
		return {"samples": 0}
	var sorted := values.duplicate()
	sorted.sort()
	return {"samples": sorted.size(), "p50": snappedf(sorted[ceili(sorted.size() * 0.50) - 1], 0.001),
		"p95": snappedf(sorted[ceili(sorted.size() * 0.95) - 1], 0.001),
		"p99": snappedf(sorted[ceili(sorted.size() * 0.99) - 1], 0.001), "max": snappedf(sorted[-1], 0.001)}

func render_stats(values: PackedFloat32Array):
	for value in values:
		if value > 0:
			return stats(values)
	return null

func finish(sim, viewport: Viewport, debt: float) -> Dictionary:
	var elapsed := (Time.get_ticks_usec() - started_usec) / 1000000.0
	var res := Vector2i(viewport.get_texture().get_size())
	var report := {"schema": 1, "run": str(speed) + "x", "wall_seconds": snappedf(elapsed, 0.001),
		"speed": speed, "sim_seconds_per_wall_second": sim.spec.simulation_seconds_per_real_second * speed,
		"remaining_tick_debt_s": snappedf(debt, 0.0001), "viewport": [res.x, res.y],
		"window": [DisplayServer.window_get_size().x, DisplayServer.window_get_size().y],
		"renderer": RenderingServer.get_current_rendering_method(),
		"gpu": RenderingServer.get_video_adapter_name(), "cpu": OS.get_processor_name().strip_edges(),
		"engine": Engine.get_version_info().string, "debug_build": OS.is_debug_build(),
		"vsync_mode": DisplayServer.window_get_vsync_mode(), "simulation_tick_ms": stats(tick_times),
		"travel": sim.summary(), "views": {}}
	var raw := FileAccess.open(output_dir.path_join("frames-%dx.csv" % speed), FileAccess.WRITE)
	if raw == null:
		return {"error": "Could not open frame trace: " + error_string(FileAccess.get_open_error())}
	raw.store_line("view,end_sim_tick,frame_ms,viewport_cpu_ms,viewport_gpu_ms,draw_calls,active,queued")
	for key: String in views:
		var v: Samples = views[key]
		var within := 0
		var max_calls := 0
		for i in v.frames.size():
			max_calls = maxi(max_calls, v.draws[i])
			if v.frames[i] <= 16.7:
				within += 1
			raw.store_line("%s,%d,%.3f,%.3f,%.3f,%d,%d,%d" % [key, v.tick[i], v.frames[i], v.cpu[i], v.gpu[i], v.draws[i], v.active[i], v.queued[i]])
		report.views[key] = {"frame_ms": stats(v.frames), "viewport_cpu_ms": render_stats(v.cpu),
			"viewport_gpu_ms": render_stats(v.gpu), "draw_calls_max": max_calls,
			"percent_at_or_below_16_7_ms": snappedf(100.0 * within / maxi(1, v.frames.size()), 0.01),
			"selection_ms": stats(v.selection), "selection_attempts": v.attempted}
	raw.close()
	var file := FileAccess.open(output_dir.path_join("report-%dx.json" % speed), FileAccess.WRITE)
	if file == null:
		return {"error": "Could not open report: " + error_string(FileAccess.get_open_error())}
	file.store_line(JSON.stringify(report, "\t"))
	file.close()
	return report
