extends Node
## Keep the render and worker queues alive while the active tower releases its resources.
const AUDIO_DRAIN_LIMIT_MSEC := 2000
var closing := false

func _ready():
	get_tree().auto_accept_quit = false
	get_window().close_requested.connect(request_close)

func request_close():
	if closing: return
	closing = true
	retire_tower.call_deferred()

func retire_tower():
	var scene_tree := get_tree()
	print_verbose("Station House: retiring the current tower.")
	var tower = scene_tree.current_scene
	if is_instance_valid(tower):
		tower.set_process(false)
		tower.set_process_input(false)
		tower.set_process_unhandled_input(false)
		await drain_audio(scene_tree,tower.sound.release_voices(true))
	scene_tree.unload_current_scene()
	await scene_tree.process_frame
	RenderingServer.force_sync()
	print_verbose("Station House: the tower and render commands have been released.")
	# This marker follows previously queued low-priority work. Poll it from the normal loop.
	var marker := WorkerThreadPool.add_task(Time.get_ticks_msec, false, "Finish tower rendering")
	var deadline := Time.get_ticks_msec() + 4000
	while Time.get_ticks_msec() < deadline and not WorkerThreadPool.is_task_completed(marker):
		await scene_tree.process_frame
	if WorkerThreadPool.is_task_completed(marker):
		WorkerThreadPool.wait_for_task_completion(marker)
		print_verbose("Station House: the worker marker completed.")
	else:
		print_verbose("Station House: the worker marker was still pending at the close deadline.")
	scene_tree.quit()

func drain_audio(scene_tree: SceneTree, retired: Dictionary) -> void:
	var voices: Array = retired.playbacks
	var start := Time.get_ticks_usec()
	var frames := 0
	var clear_frames := 0
	var remaining := voices.size()
	var mixed := false
	while true:
		await scene_tree.process_frame
		frames += 1
		remaining = 0
		for voice: WeakRef in voices:
			if voice.get_ref()!=null: remaining += 1
		var elapsed_us := Time.get_ticks_usec()-start
		if not mixed: mixed = elapsed_us>roundi(AudioServer.get_time_since_last_mix()*1000000.0)+1000
		clear_frames = clear_frames+1 if remaining==0 else 0
		# Leave two full AudioServer updates after observing the last release.
		if clear_frames>=3 or elapsed_us>=AUDIO_DRAIN_LIMIT_MSEC*1000: break
	print_verbose("STATION_AUDIO_RETIRED "+JSON.stringify({"tracked":voices.size(),"attached":retired.attached,
		"remaining":remaining,"frames":frames,"elapsed_ms":(Time.get_ticks_usec()-start)/1000,
		"mixed_after_stop":mixed,"driver":AudioServer.get_driver_name()}))
