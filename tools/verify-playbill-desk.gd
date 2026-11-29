extends "verify-tower-desk.gd"
## Exercises the shipping room inspector, reservations, stage cues and settled receipts.
const House = preload("res://career/station_house.gd")
const HALL := 3
const OTHER := 5

func _initialize():
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--playbill-capture="):
			capture_directory = arg.trim_prefix("--playbill-capture=")
	verify.call_deferred()

func check_desk_edges() -> bool:
	var safe := root.get_visible_rect().grow(-2)
	if not check(safe.encloses(station.settings_button.get_global_rect()),"The full Settings button has inside clearance at "+str(root.size)): return false
	var previous_right := -1.0
	for item: Button in [station.scenario_button,station.condo_scenario_button,station.service_scenario_button,station.rush_scenario_button,station.transit_scenario_button,station.fourth_scenario_button]:
		var rect := item.get_global_rect()
		if not check(item.is_visible_in_tree() and safe.encloses(rect) and rect.position.x >= previous_right and item.focus_mode==Control.FOCUS_ALL,"The "+item.text+" shortcut is visible, separate and keyboard reachable at "+str(root.size)): return false
		previous_right = rect.end.x
	return true

func career_entry() -> bool:
	var original_size := root.size
	if DisplayServer.get_name()=="headless":
		for dimensions: Vector2i in [Vector2i(1028,720),Vector2i(1280,720),Vector2i(1920,1080)]:
			root.size = dimensions
			await process_frame
			await process_frame
			if not check_desk_edges(): return false
		root.size = original_size
		await process_frame
		await process_frame
	elif not check_desk_edges(): return false
	var settings_rect: Rect2 = station.settings_button.get_global_rect()
	click_at(Vector2(settings_rect.end.x-3,settings_rect.get_center().y))
	await process_frame
	if not check(station.settings.visible,"The right-hand edge of Settings opens the display and sound dialog"): return false
	press(station.settings.get_ok_button())
	await process_frame
	var before = station.house
	press(station.fourth_scenario_button)
	await process_frame
	var picker = station.site_picker
	if not check(picker.visible and picker.mode_id()=="fourth_night" and picker.detail.text.contains(House.FourthNight.DESCRIPTION),"The direct shortcut opens the advertised Fourth night career in the normal new-tower chooser"): return false
	press(picker.get_cancel_button())
	await process_frame
	if not check(not picker.visible and station.house==before and station.fourth_scenario_button.is_visible_in_tree(),"Keep playing returns to the same vacant lot"): return false
	station.fourth_scenario_button.grab_focus()
	key(KEY_ENTER)
	await process_frame
	if not check(picker.visible and picker.mode_id()=="fourth_night","The keyboard can launch the same career from the vacant lot"): return false
	press(picker.get_ok_button())
	await process_frame
	await process_frame
	station.board.camera_step(2.0)
	var h = station.house
	var unit: int = House.FourthNight.HALL
	var status: Dictionary = h.venues.program_status(h,unit)
	return check(h!=before and h.day==4 and station.selected==unit and station.hall_program.is_visible_in_tree() and status.prior_shows==3 and status.last_day==3 and absf(station.board.focus.y-(Plan.floor_of(unit)+.5)*station.board.H)<.01 and not station.desk.scenario_strip.visible,"The career starts on its fourth dawn, focuses the real second-floor hall and opens the played bill's history")

func open_hall(unit: int) -> bool:
	var map = station.overview
	if not map.visible:
		press(station.map_button)
		await process_frame
	var layout = station.house.layout
	var column: float = layout.column_of(unit)+layout.width(unit)*.5
	var floor_center: float = layout.floor_of(unit)+.5
	var point: Vector2 = map.canvas.get_global_transform()*map.canvas.map_point(column,floor_center)
	click_at(point)
	await process_frame
	if map.visible:
		press(station.map_button)
		await process_frame
	station.board.camera_step(2.0)
	if not check(station.selected==unit and station.hall_program.is_visible_in_tree(),"Click the hall's public tower-map footprint and open its program inspector"): return false
	return await reveal(station.hall_program.program_picker)

func stage_data(unit: int) -> Dictionary:
	for batch: MultiMesh in station.board.interior_art.stage_batches:
		for row: Dictionary in station.board.interior_art.stage_batches[batch]:
			if row.unit == unit: return row
	return {}

func save_reload() -> bool:
	var previous = station.house
	var unit: int = station.selected
	var cash: int = previous.cash
	press(station.save_button)
	await process_frame
	if not check(FileAccess.file_exists(station.slot_file()),"Save the selected hall through the real slot button"): return false
	press(station.load_button)
	await process_frame
	await process_frame
	return check(station.house != previous and station.house.cash == cash and station.selected == unit and station.hall_program.visible,"Reload the hall and treasury through the real slot button")

func planning() -> bool:
	var h = station.house
	var panel = station.hall_program
	if not await open_hall(HALL): return false
	if not check(panel.program_picker.item_count==3 and panel.program_picker.get_item_text(0)=="Switchyard Swing" and panel.program_picker.get_item_text(1)=="Glasshouse Strings" and panel.program_picker.get_item_text(2)=="Lantern Revue","The inspector names all three original productions"): return false
	if not check(station.unit_data.text.contains("30 seats") and station.unit_data.text.contains("$27") and station.unit_data.text.contains("19:00") and station.unit_data.text.contains("22:00"),"The room displays capacity, fixed admission and door times"): return false
	if not check(panel.book_button.disabled and not panel.last_result.visible,"The standing bill starts free and there is no invented previous audience"): return false
	if not await choose(panel.program_picker,1): return false
	station.refresh()
	if not check(panel.program_picker.get_selected_id()==1 and h.venues.selected_program(HALL)==0 and h.cash==160 and panel.book_button.text.contains("$132"),"Previewing survives a HUD refresh without charging money or changing the booking"): return false
	if not check(panel.demand_label.text.contains(str(h.venues.program_options(h,HALL)[1].interested)+" people") and panel.booking_terms.text.contains("Switchyard Swing"),"The preview identifies the standing production and its real replacement forecast"): return false
	if not await reveal(panel.book_button): return false
	panel.program_picker.grab_focus()
	key(KEY_TAB)
	if not check(root.gui_get_focus_owner()==panel.book_button,"Tab moves from the program choices to the booking action"): return false
	key(KEY_ENTER)
	await process_frame
	if not check(h.venues.selected_program(HALL)==1 and h.cash==28 and panel.book_button.disabled and panel.booking_terms.text.contains("$132 prepaid"),"Keyboard confirmation charges the exact advance once"): return false
	press(panel.book_button)
	if not check(h.cash==28 and stage_data(HALL).get("program",-1)==1 and not stage_data(HALL).get("active",true),"The booked stage changes its lamp program and stays idle until an audience arrives"): return false
	if not await open_hall(OTHER): return false
	if not await choose(panel.program_picker,1): return false
	if not check(panel.book_button.disabled and panel.book_button.text.contains("$104 more") and h.venues.selected_program(OTHER)==0,"The other hall has a separate bill and states the exact shortfall"): return false
	if not await open_hall(HALL): return false
	if not await choose(panel.program_picker,2): return false
	if not check(panel.booking_terms.text.contains("$78 program fee") and panel.booking_terms.text.contains("$132 held") and panel.book_button.text.contains("refund $54"),"Replacing the advance shows the real fee, held funds and $54 credit before confirmation"): return false
	pointer(Vector2(12,82))
	await capture("program-preview")
	press(panel.book_button)
	await process_frame
	if not check(h.cash==82 and h.venues.selected_program(HALL)==2 and h.venues.selected_program(OTHER)==0,"The ordinary mouse book button credits the first hall and leaves its neighbour alone"): return false
	if not await save_reload(): return false
	h = station.house
	return check(h.venues.selected_program(HALL)==2 and panel.program_picker.get_selected_id()==2 and h.venues.program_status(h,HALL).prepaid==78 and h.cash==82,"The reservation and paid advance survive reopening the tower")

func show() -> bool:
	var h = station.house
	var panel = station.hall_program
	press(station.open_button)
	await process_frame
	if not check(h.phase>=0 and panel.program_picker.disabled and not panel.book_button.visible and h.venues.stage_cue(h,HALL)==-1,"Opening the day locks the bill and keeps the stage idle before doors"): return false
	for step in 4000:
		if h.phase<0 or (h.venues.stage_cue(h,HALL)==2 and h.venues.program_status(h,HALL).admitted>=3): break
		h.tick()
	station.refresh()
	station.draw_scene()
	var status: Dictionary = h.venues.program_status(h,HALL)
	if not check(status.on_stage and status.cue==2 and status.admitted>=3 and status.income==status.admitted*27,"Real arriving patrons start the reserved program and pay the shown ticket price"): return false
	if not check(panel.live_result.text.contains("On stage") and panel.live_result.text.contains("%d admitted" % status.admitted) and panel.live_result.text.contains(h.money(status.income)),"The open inspector agrees with actual admissions and ticket revenue"): return false
	if not check(stage_data(HALL).get("active",false) and stage_data(HALL).get("program",-1)==2,"The selected live stage uses the reserved production's cue"): return false
	press(station.open_button)
	await process_frame
	var motion: float = station.motion_time
	var tick: int = h.elapsed_ticks
	for frame in 5: station._process(1.0/30.0)
	if not check(station.paused and station.motion_time==motion and h.elapsed_ticks==tick and station.board.interior_art.finish.get_shader_parameter("motion_seconds")==motion,"Pausing holds the audience, clock and performance lighting"): return false
	pointer(Vector2(12,82))
	await capture("show-on-stage")
	if not await save_reload(): return false
	h = station.house
	if not check(h.venues.stage_cue(h,HALL)==2 and h.venues.program_status(h,HALL).admitted==status.admitted and panel.live_result.text.contains("On stage"),"Reopening the active show retains its real attendance and stage cue"): return false
	press(station.open_button)
	await process_frame
	if not check(not station.paused,"Resume the reopened performance from the speed deck"): return false
	for step in 4000:
		if h.phase<0 or h.clock_minute>=h.Venues.ENCORE_END: break
		h.tick()
	station.refresh()
	station.draw_scene()
	if not check(h.clock_minute>=h.Venues.ENCORE_END and h.venues.stage_cue(h,HALL)<0 and not stage_data(HALL).get("active",true),"The posted closing time turns off the stage even though tickets were sold"): return false
	for frame in 600:
		if h.phase<0: break
		station._process(.5)
	if not check(h.phase<0 and station.status_line.text.strip_edges()==h.summary and not station.status_line.text.contains("Press Resume"),"Finishing the reopened day clears yesterday's resume notice and redraws the settled tower"): return false
	var settled: Dictionary = h.venues.program_status(h,HALL)
	if not check(h.phase<0 and settled.last_title=="Lantern Revue" and settled.last_admitted>=3 and settled.last_income==settled.last_admitted*27 and panel.last_result.visible,"Dawn moves last night's settled result into this hall's history"): return false
	if not check(panel.last_result.text.contains(settled.last_title) and panel.last_result.text.contains("%d admitted" % settled.last_admitted) and panel.last_result.text.contains(h.money(settled.last_income)),"Previous audience and income are separate from the next forecast"): return false
	if not check(panel.demand_label.text.contains("Returning after 1 performance"),"Tomorrow's forecast explains repeat interest"): return false
	pointer(Vector2(12,82))
	await capture("program-result")
	observed["hall"]={"attendance":settled.last_admitted,"tickets":settled.last_income,"program":settled.last_title,"previous_day":settled.last_day}
	return true

func play() -> bool:
	await scene()
	if not await career_entry(): return false
	var h := House.new("waterfront")
	h.rating=3
	h.day=6
	h.cash=24000
	if not check(h.build_unit(HALL,"Music Hall") and h.build_unit(OTHER,"Music Hall"),"Set up two legal waterfront music halls beside a working passenger lift"): return false
	h.cash=160
	station.construction.reset()
	station.replace_house(h,true)
	station.refresh()
	await process_frame
	await process_frame
	if not await planning(): return false
	return await show()

func verify():
	if DisplayServer.get_name()=="headless":
		root.size=Vector2i(1280,720)
		for arg in OS.get_cmdline_user_args():
			if arg=="--playbill-1080": root.size=Vector2i(1920,1080)
	observed["window"]=[root.size.x,root.size.y]
	save_directory=OS.get_temp_dir().path_join("sloptower-playbill-%d-%d" % [OS.get_process_id(),Time.get_ticks_usec()])
	if check(DirAccess.make_dir_recursive_absolute(save_directory)==OK,"Create isolated player save slots"):
		if capture_directory.is_empty() or check(DirAccess.make_dir_recursive_absolute(capture_directory)==OK,"Create the native screenshot directory"):
			check(await play(),"Run the complete program selection, admission and receipt path")
	if is_instance_valid(station):
		station.set_process(false)
		station.sound.release_voices()
		await create_timer(0.45,true,false,true).timeout
		station.queue_free()
	await process_frame
	await create_timer(.4,true,false,true).timeout
	for entry in DirAccess.get_files_at(save_directory): DirAccess.remove_absolute(save_directory.path_join(entry))
	DirAccess.remove_absolute(save_directory)
	print(JSON.stringify({"passed":failures.is_empty(),"checks":checks,"failures":failures,"observed":observed}))
	quit(0 if failures.is_empty() else 1)
