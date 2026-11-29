extends SceneTree
## Exercise the settings and hotel scenario in the same scene shipped to players.

var station
var checks := 0
var failures: Array[String] = []

func _initialize():
	run.call_deferred()

func expect(ok: bool, caption: String) -> bool:
	checks += 1
	if not ok: failures.append(caption)
	return ok

func click(view: Viewport, point: Vector2):
	if view != root and view is Window and view.is_embedded():
		point = root.get_screen_transform().affine_inverse()*(view.get_screen_transform()*point)
		view = root
	var motion := InputEventMouseMotion.new()
	motion.position = point
	motion.global_position = point
	view.push_input(motion,true)
	for down in [true,false]:
		var event := InputEventMouseButton.new()
		event.position = point
		event.global_position = point
		event.button_index = MOUSE_BUTTON_LEFT
		event.pressed = down
		view.push_input(event,true)

func key(view: Viewport, code: Key):
	if view is Window and view.is_embedded(): view = root
	for down in [true,false]:
		var event := InputEventKey.new()
		event.keycode = code
		event.physical_keycode = code
		event.pressed = down
		view.push_input(event,true)

func choose(view: Viewport, button: OptionButton, index: int):
	click(view,button.get_global_rect().get_center())
	await process_frame
	var popup := button.get_popup()
	if not expect(popup.visible,"The drop-down opens in its own viewport"): return
	for step in button.item_count+2:
		if popup.get_focused_item()==index: break
		key(popup,KEY_DOWN)
	key(popup,KEY_ENTER)
	await process_frame
	expect(button.selected==index,"Keyboard input commits the selected option")

func settings_checks():
	var menu = station.settings
	click(root,station.settings_button.get_global_rect().get_center())
	await process_frame
	if not expect(menu.visible,"Settings opens from the main toolbar"): return
	var clock_before: int = station.house.clock_minute
	var time_before: float = station.motion_time
	station._process(0.75)
	expect(station.house.clock_minute==clock_before and station.motion_time==time_before,"An open settings dialog holds the operating day and animation clock")
	await choose(menu,menu.quality,2)
	expect(is_equal_approx(root.scaling_3d_scale,0.70) and root.msaa_3d==Viewport.MSAA_DISABLED,"Performance scales the 3D buffer and disables multisampling")
	await choose(menu,menu.quality,0)
	expect(is_equal_approx(root.scaling_3d_scale,1.0) and root.msaa_3d==Viewport.MSAA_2X,"Full detail restores native 3D resolution and multisampling")
	if RenderingServer.get_current_rendering_method()=="forward_plus":
		expect(station.board.lighting.environment.ssao_enabled and station.board.lighting.environment.glow_enabled,"Full detail restores ambient occlusion and glow in Forward+")
	if menu.smooth.button_pressed: click(menu,menu.smooth.get_global_rect().get_center())
	expect(not menu.smooth_camera,"A click switches to immediate camera movement")
	station.sound.set_muted(false)
	menu.sync_sound()
	click(menu,menu.mute.get_global_rect().get_center())
	expect(station.sound.muted and menu.preview.disabled,"Mute updates the audio engine and preview button")
	click(menu,menu.mute.get_global_rect().get_center())
	menu.volume.grab_focus()
	key(menu,KEY_HOME)
	key(menu,KEY_RIGHT)
	expect(is_equal_approx(station.sound.volume,.01) and menu.level.text=="1%" and not menu.preview.disabled,"Keyboard volume changes reach the mixer and its percentage label")
	click(menu,menu.preview.get_global_rect().get_center())
	await choose(menu,menu.quality,1)
	menu.restore_display()
	expect(menu.quality.selected==1 and not menu.smooth_camera and is_equal_approx(root.scaling_3d_scale,.85),"The saved display preferences restore the selected quality and motion")
	click(menu,menu.get_ok_button().get_global_rect().get_center())
	await process_frame
	expect(not menu.visible,"Done returns to the tower")
	station.focus_camera()
	station._process(0.016)
	expect(station.board.focus.distance_to(station.board.goal_focus)<.01 and absf(station.board.span-station.board.goal_span)<.01,"Immediate camera movement reaches the selected bay in one frame")

func lobby_to_hotel():
	if not expect(station.scenario_button.is_visible_in_tree(),"The vacant lot offers the furnished hotel scenario"): return
	click(root,station.scenario_button.get_global_rect().get_center())
	await process_frame
	var picker = station.site_picker
	if not expect(picker.visible and picker.mode_id()=="night_shift","The shortcut opens New tower with the night shift selected"): return
	click(picker,picker.get_ok_button().get_global_rect().get_center())
	await process_frame
	if not expect(not picker.visible and station.house.rooms[station.selected]=="Hotel" and station.inspector_tabs.current_tab==1,"The career opens on the hotel's upper bank in Transit"): return
	var h = station.house
	await choose(root,station.bank_access,1)
	expect(h.transport.extra_banks[0].get("access",0)==1,"The Riders selector reserves the upper lift for staff")
	click(root,station.diagram_button.get_global_rect().get_center())
	await process_frame
	var diagram = station.lift_diagram
	expect(diagram.size.y <= root.get_visible_rect().size.y,"Service map and its Close button fit inside the game window")
	var labels := []
	var crew_transfer := false
	for row: TreeItem in diagram.grid.get_root().get_children():
		labels.append(row.get_text(2))
		if row.get_text(0).contains("Crew transfer"): crew_transfer = true
	expect(diagram.visible and labels.has("Staff only") and crew_transfer,"The map distinguishes the crew interchange from public transfers")
	click(diagram,diagram.get_cancel_button().get_global_rect().get_center())
	await process_frame
	click(root,station.open_button.get_global_rect().get_center())
	expect(h.phase>=0 and station.bank_access.disabled,"The tower starts its day with the chosen access policy")

func active_slot():
	var h = station.house
	for n in 5000:
		if h.phase<0 or h.sim.counts[h.sim.RIDING]>0: break
		h.tick()
	if not expect(h.phase>=0 and h.sim.counts[h.sim.RIDING]>0,"An occupied lift is moving before the save"): return
	station.set_speed(4)
	station.debt = 0.375
	station.refresh()
	if not expect(not station.save_button.disabled and not station.load_button.disabled,"Both save controls are available during service"): return
	var ticks: int = h.elapsed_ticks
	var travellers = h.sim.state.duplicate()
	var focus: Vector2 = station.board.focus
	var span: float = station.board.span
	var selected: int = station.selected
	click(root,station.save_button.get_global_rect().get_center())
	if not expect(FileAccess.file_exists(station.slot_file()) and station.status_line.text.contains("Saved day"),"Save writes the occupied tower and confirms it in the operating HUD"): return
	for n in 55: h.tick()
	station.fit_camera()
	station.board.camera_step(2)
	station.set_speed(1)
	click(root,station.load_button.get_global_rect().get_center())
	await process_frame
	expect(station.house!=h and station.house.elapsed_ticks==ticks and station.house.sim.state==travellers,"Loading returns to the same in-flight passengers and simulation tick")
	expect(station.paused and station.open_button.text=="Resume" and is_equal_approx(station.debt,.375),"The saved day resumes paused between the same two ticks")
	expect(station.speed==4 and station.selected==selected and station.board.focus.is_equal_approx(focus) and is_equal_approx(station.board.span,span),"The saved speed, bay and exact camera framing return")
	click(root,station.open_button.get_global_rect().get_center())
	station._process(.125)
	expect(not station.paused and station.house.elapsed_ticks>ticks,"Resume advances the restored operating day")

func run():
	station = load("res://career/station.tscn").instantiate()
	root.add_child(station)
	await process_frame
	await process_frame
	station.set_process(false)
	var private_dir := OS.get_temp_dir().path_join("station-prefs-%d-%d" % [OS.get_process_id(),Time.get_ticks_usec()])
	DirAccess.make_dir_recursive_absolute(private_dir)
	station.settings.display_path = private_dir.path_join("display.cfg")
	station.sound.preferences_path = private_dir.path_join("audio.cfg")
	station.save_directory = private_dir.path_join("slots")
	station.settings.restore_display()
	await lobby_to_hotel()
	await settings_checks()
	expect(not FileAccess.file_exists(station.slot_file()),"Preferences are independent of tower saves")
	await active_slot()
	station.queue_free()
	await process_frame
	await create_timer(.18,true,false,true).timeout
	for name in ["audio.cfg","display.cfg"]:
		DirAccess.remove_absolute(private_dir.path_join(name))
	DirAccess.remove_absolute(private_dir.path_join("slots/tower-a.json"))
	DirAccess.remove_absolute(private_dir.path_join("slots"))
	DirAccess.remove_absolute(private_dir)
	print(JSON.stringify({"passed":failures.is_empty(),"checks":checks,"errors":failures}))
	quit(0 if failures.is_empty() else 1)
