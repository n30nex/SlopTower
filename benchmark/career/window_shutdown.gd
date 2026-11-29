extends Node
## Keep the render and worker queues alive while the active tower releases its resources.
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
		tower.sound.release_voices()
		# AudioServer fades stopped playback on its mix thread while the players are still attached.
		var drain_seconds := clampf(0.1 + 2.0 * AudioServer.get_output_latency(), 0.25, 1.0)
		await scene_tree.create_timer(drain_seconds, true, false, true).timeout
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
