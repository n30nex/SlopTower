extends SceneTree
## Real game input, an isolated save, and a matched service comparison.
## godot --headless --path benchmark --script ../tools/verify-bank-controls.gd
## Omit --headless and append -- --bank-capture=<absolute folder> for two rendered game views.
const Saves = preload("res://career/saves.gd")
const Plan = preload("res://career/floor_plan.gd")
const ROOF_OFFICE := 14 # Left-hand office on the eighth floor.
var station
var checks := 0
var failures: Array[String] = []
var measured := {}
var capture_dir := ""
var completed := false

func _initialize():
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--bank-capture="): capture_dir = arg.trim_prefix("--bank-capture=")
	verify.call_deferred()

func check(ok: bool, message: String) -> bool:
	checks += 1
	if not ok: failures.append(message)
	return ok

func move_pointer(pixel: Vector2):
	var motion := InputEventMouseMotion.new()
	motion.position = pixel
	motion.global_position = pixel
	root.push_input(motion,true)

func mouse(pixel: Vector2, pressed: bool):
	var event := InputEventMouseButton.new()
	event.position = pixel
	event.global_position = pixel
	event.button_index = MOUSE_BUTTON_LEFT
	event.pressed = pressed
	root.push_input(event,true)

func click(pixel: Vector2):
	move_pointer(pixel)
	mouse(pixel,true)
	mouse(pixel,false)

func key(code: Key):
	for pressed in [true,false]:
		var event := InputEventKey.new()
		event.keycode = code
		event.physical_keycode = code
		event.pressed = pressed
		root.push_input(event,true)

func grid_point(col: int, floor_index: int) -> Vector2:
	var world := Vector3(Plan.world_x(col),(floor_index+.5)*station.board.H,4.06)
	return station.board.camera.unproject_position(world)

func draw_bank(col: int, first: int, last: int) -> bool:
	var builder = station.construction
	var start := grid_point(col,first)
	var end := grid_point(col,last)
	if not check(not builder.over_controls(start) and not builder.over_controls(end),"The chosen bank stroke lies on the visible building"): return false
	var cash: int = station.house.cash
	move_pointer(start)
	mouse(start,true)
	move_pointer(end)
	var preview: Dictionary = builder.preview.duplicate()
	mouse(end,false)
	if not check(preview.get("ok",false) and preview.get("cost",0)>0,"A vertical drag quotes the entire elevated bank before release"): return false
	return check(station.house.cash==cash-int(preview.cost),"Committing the drag charges its exact quote once")

func open_tab(index: int):
	var bar: TabBar = station.inspector_tabs.get_tab_bar()
	click(bar.get_global_transform()*bar.get_tab_rect(index).get_center())
	await process_frame

func choose(option: OptionButton, index: int) -> bool:
	if not check(option.is_visible_in_tree() and not option.disabled and index>=0 and index<option.item_count,"A visible, enabled selector offers the requested choice"): return false
	click(option.get_global_rect().get_center())
	await process_frame
	var popup := option.get_popup()
	if not check(popup.visible,"The option menu opens from a real click"): return false
	for step in option.item_count+2:
		if popup.get_focused_item()==index: break
		key(KEY_DOWN)
	key(KEY_ENTER)
	await process_frame
	return check(not popup.visible and option.selected==index,"Keyboard navigation commits the chosen menu item")

func service_map() -> bool:
	click(station.diagram_button.get_global_rect().get_center())
	await process_frame
	var dialog = station.lift_diagram
	if not check(dialog.visible,"The Transit Service map opens with a pointer click"): return false
	var grid: Tree = dialog.grid
	var rows := grid.get_root().get_children()
	var lower: int = dialog.bank_keys.find(-2)+1
	var upper: int = dialog.bank_keys.find(2)+1
	if not check(rows.size()==8 and lower>0 and upper>0 and lower!=upper,"The service map includes all eight floors and both physical shafts"): return false
	for index in rows.size():
		if not check(rows[index].get_metadata(0)==7-index,"Map row %d descends from the roof toward the lobby" % (index+1)): return false
	check(rows[0].get_text(upper)=="Off shift" and rows[2].get_text(upper)=="Closed" and rows[3].get_text(lower)=="Open",
		"The map distinguishes a closed stop, an idle shaft and an open stop")
	check(rows[5].get_text(0).contains("Transfer") and not rows[3].get_text(0).contains("Transfer"),
		"Only an interchange with two running banks is marked as a transfer")
	if not check(grid.get_selected()==rows[2] and grid.get_selected_column()==upper,"The map starts on the inspected floor and lift"): return false
	key(KEY_DOWN)
	key(KEY_LEFT)
	if not check(grid.get_selected()==rows[3] and grid.get_selected_column()==lower,"The player selects the fifth-floor feeder cell in the map"): return false
	await capture("lift-service-map.png")
	key(KEY_ENTER)
	await process_frame
	station.board.camera_step(1.5)
	var landing := Vector2(Plan.world_x(-2),4.5*station.board.H)
	return check(not dialog.visible and Plan.floor_of(station.selected)==4 and station.selected_bank_column==-2
		and station.board.focus.distance_to(landing)<.1 and is_equal_approx(station.board.span,16),
		"Activating the map cell selects its bank and centers the cutaway on its fifth-floor landing")

func prepare_site() -> bool:
	# The furnished station has a street lift ending on F3. Normal credit,
	# construction and leasing operations provide a staffed eight-floor fixture.
	var h = station.house
	if not check(h.credit.draw(h) and h.credit.draw(h),"Finance the eight-floor career with its ordinary credit line"): return false
	for f in range(3,8):
		if not check(h.add_floor(),"Build the supported deck on floor %d" % (f+1)): return false
	for entry in [[7,"Café"],[8,"Apartment"],[9,"Office"],[10,"Apartment"],[13,"Café"],[ROOF_OFFICE,"Office"]]:
		if not check(h.build_unit(entry[0],entry[1]),"Open a paying unit on floor %d" % (Plan.floor_of(entry[0])+1)): return false
	station.board.rebuild()
	station.board.fit_tower(true)
	station.refresh()
	return true

func capture(file_name: String):
	if capture_dir.is_empty(): return
	if not check(DisplayServer.get_name()!="headless" and capture_dir.is_absolute_path(),"The requested screenshot has a graphical display and an absolute destination"): return
	if not check(DirAccess.make_dir_recursive_absolute(capture_dir)==OK,"The capture folder is writable"): return
	await RenderingServer.frame_post_draw
	var frame := root.get_texture().get_image()
	check(frame!=null and frame.save_png(capture_dir.path_join(file_name))==OK,"Save the rendered game view %s" % file_name)

func check_closed_morning(h):
	if not check(h.start_day(),"The evening-service comparison opens for business"): return
	for step in 2500:
		if h.phase!=0: break
		h.tick()
	if not check(h.phase==1 and h.attempted[ROOF_OFFICE]>0,"The closed-service comparison records its morning trips"): return
	measured["closed_morning_arrivals"] = h.current_unit.count(ROOF_OFFICE)
	check(measured.closed_morning_arrivals==0 and h.missed[ROOF_OFFICE]==h.attempted[ROOF_OFFICE],
		"An evening-only upper bank leaves the same morning office commuters without a route")

func operate(h):
	click(station.open_button.get_global_rect().get_center())
	if not check(h.phase==0 and station.stop_button.disabled and station.car_button.disabled,"Opening the day locks construction and starts public journeys"): return
	var person := -1
	var tracked_trip := -1
	var ridden: Array[int] = []
	var transfers: Array[int] = []
	for step in 2500:
		if h.phase!=0: break
		h.tick()
		if not h.cohort_started or h.phase!=0: continue
		if tracked_trip<0:
			for id in h.trips.size():
				var leg: Array = h.trips[id]
				if leg[2]==ROOF_OFFICE:
					tracked_trip = id
					person = leg[0]
					break
		if tracked_trip<0: continue
		var sim = h.sim
		var bank: int = sim.bank_for[tracked_trip]
		if sim.state[tracked_trip]==sim.RIDING and (ridden.is_empty() or ridden.back()!=bank):
			ridden.append(bank)
		if sim.state[tracked_trip]==sim.WALK_IN and sim.ride_from[tracked_trip]!=sim.origin[tracked_trip]:
			var floor_number: int = sim.ride_from[tracked_trip]+1
			if floor_number not in transfers:
				transfers.append(floor_number)
				if floor_number==5:
					station.pick(h.layout.select_at(h,floor_number-1,1))
					station.inspect_traveler(person)
					station.draw_scene()
					var details := str(station.traveler_details.text)
					var previous: int = sim.transfer_from_bank[tracked_trip]
					check(previous>=0 and details.contains(sim.bank_name(previous)) and details.contains(sim.bank_name(bank)),
						"The passenger inspector names both lift banks at the interchange")
					await capture("lift-bank-transfer.png")
	if not check(h.phase==1,"The morning wave drains within its tick budget"): return
	measured["open_morning_arrivals"] = h.current_unit.count(ROOF_OFFICE)
	measured["transfer_floors"] = transfers
	measured["distinct_banks_ridden"] = ridden.size()
	check(person>=0 and ridden.size()==3 and transfers==[3,5] and h.current_unit[person]==ROOF_OFFICE,
		"One commuter boards three separate banks, changes on floors 3 and 5, and reaches the eighth-floor office")
	check(measured.open_morning_arrivals==h.attempted[ROOF_OFFICE] and h.missed[ROOF_OFFICE]==0 and measured.open_morning_arrivals>0,
		"The morning office earns every scheduled arrival when daytime service runs")
	for step in 4500:
		if h.phase<0: break
		h.tick()
	check(h.phase<0 and h.day==2 and h.receipt.get("rents",0)>0,"The operating day settles tenant income after the transfers")
	completed = true

func run():
	station = load("res://career/station.tscn").instantiate()
	if not check("start_vacant" in station,"The playable Station House script initializes"):
		station.free()
		return
	station.start_vacant = false
	root.add_child(station)
	await process_frame
	await process_frame
	station.set_process(false)
	if not check(station.board!=null and station.construction!=null and "bank_picker" in station and "bank_schedule" in station,
		"The shipped station exposes controls for its independent lift banks"): return
	if not prepare_site(): return
	var h = station.house
	var builder = station.construction
	click(builder.group_buttons["Transport"].get_global_rect().get_center())
	await process_frame
	if not check(builder.panel.visible and builder.buttons.has("Lift bank"),"The construction palette offers the independent lift bank"): return
	click(builder.buttons["Lift bank"].get_global_rect().get_center())
	if not check(builder.tool=="Lift bank","A palette click arms the Lift bank tool"): return
	if not draw_bank(-2,2,4) or not draw_bank(2,7,4): return
	if not check(h.transport.extra_banks.size()==2,"Upward and downward drags build two independent elevated banks"): return
	var lower: Dictionary = h.transport.extra_banks[0]
	var upper: Dictionary = h.transport.extra_banks[1]
	check(lower.column==-2 and lower.bottom==2 and lower.top==4 and upper.column==2 and upper.bottom==4 and upper.top==7,
		"The upper local starts on F5 and overlaps its feeder on the transfer floor")
	key(KEY_ESCAPE)
	click(grid_point(2,5))
	await open_tab(1)
	if not check(station.inspector_tabs.current_tab==1 and Plan.floor_of(station.selected)==5,"Open Transit on the sixth floor with pointer input"): return
	var picker: OptionButton = station.bank_picker
	if not await choose(picker,picker.get_item_index(1)): return
	if not await choose(picker,picker.get_item_index(2)): return
	var cash: int = h.cash
	click(station.stop_button.get_global_rect().get_center())
	check(not upper.stops[5] and h.cash==cash,"Closing an intermediate stop affects the chosen bank only")
	var schedule: OptionButton = station.bank_schedule
	if not await choose(schedule,2): return
	if not check(upper.schedule==2 and lower.schedule==0,"An evening-only schedule belongs to this specific shaft"): return
	if not await service_map(): return
	station.board.fit_tower(true)
	click(grid_point(2,5))
	if not await choose(picker,picker.get_item_index(2)): return
	click(station.stop_button.get_global_rect().get_center())
	check(upper.stops[5] and h.cash==cash-h.transport.STOP_COST,"Reopening the stop charges once")
	cash = h.cash
	click(station.car_button.get_global_rect().get_center())
	check(upper.cars==2 and lower.cars==1 and h.cars==1 and h.cash==cash-h.transport.BANK_CAR_COST,"A purchased car goes to the selected bank and debits its construction cost")
	var closed = Saves.restore(JSON.parse_string(JSON.stringify(Saves.snapshot(h))))
	if not check(closed!=null,"The evening schedule can be loaded for a matched comparison"): return
	check_closed_morning(closed)
	if not await choose(schedule,1): return
	var saved: Dictionary = Saves.snapshot(h)
	var path := OS.get_temp_dir().path_join("station-banks-%d-%d.json" % [OS.get_process_id(),Time.get_ticks_usec()])
	if not check(Saves.write_slot(h,path),"Write a shareable planning save in an isolated temp file"): return
	var loaded = Saves.load_slot(path)
	DirAccess.remove_absolute(path)
	if not check(loaded!=null and Saves.snapshot(loaded)==saved and loaded.transport.extra_banks[1].schedule==1,
		"The paid cars, stop map, hours, cash and upper shaft survive a disk round trip"): return
	station.replace_house(loaded,true)
	station.refresh()
	await process_frame
	if not await choose(picker,picker.get_item_index(2)): return
	await operate(loaded)

func verify():
	await run()
	if not completed and failures.is_empty(): check(false,"The transit verification reached the operating receipt")
	print(JSON.stringify({"passed":failures.is_empty(),"checks":checks,"failures":failures,"observed":measured}))
	if is_instance_valid(station): station.queue_free()
	await process_frame
	await create_timer(.25,true,false,true).timeout
	quit(0 if failures.is_empty() else 1)
