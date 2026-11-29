extends SceneTree
## Player input from a vacant lot through a viewing, title transfer, owner commute and resale.
const Plan = preload("res://career/floor_plan.gd")

var station
var checks := 0
var failures: Array[String] = []
var observed := {}
var capture_dir := ""
var private_dir := ""
var key_handoffs := 0

func _initialize():
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--condo-capture="): capture_dir = arg.trim_prefix("--condo-capture=")
	verify.call_deferred()

func expect(ok: bool, caption: String) -> bool:
	checks += 1
	if not ok: failures.append(caption)
	return ok

func point_at(view: Viewport, point: Vector2):
	var motion := InputEventMouseMotion.new()
	motion.position = point
	motion.global_position = point
	view.push_input(motion,true)

func click(view: Viewport, point: Vector2):
	if view != root and view is Window and view.is_embedded():
		point = root.get_screen_transform().affine_inverse() * (view.get_screen_transform() * point)
		view = root
	point_at(view,point)
	for down in [true,false]:
		var event := InputEventMouseButton.new()
		event.button_index = MOUSE_BUTTON_LEFT
		event.position = point
		event.global_position = point
		event.pressed = down
		view.push_input(event,true)

func press(button: BaseButton):
	click(button.get_viewport(),button.get_global_rect().get_center())

func key(code: Key):
	for down in [true,false]:
		var event := InputEventKey.new()
		event.keycode = code
		event.physical_keycode = code
		event.pressed = down
		root.push_input(event,true)

func tab(title: String) -> bool:
	var bar: TabBar = station.inspector_tabs.get_tab_bar()
	for index in bar.tab_count:
		if bar.get_tab_title(index) == title:
			click(root,bar.get_global_transform() * bar.get_tab_rect(index).get_center())
			await process_frame
			return expect(bar.current_tab == index,"A click opens the %s tab" % title)
	return expect(false,"The inspector includes a %s tab" % title)

func choose(option: OptionButton, index: int) -> bool:
	press(option)
	await process_frame
	var menu := option.get_popup()
	if not expect(menu.visible,"The asking price menu opens"): return false
	for step in option.item_count+2:
		if menu.get_focused_item() == index: break
		key(KEY_DOWN)
	key(KEY_ENTER)
	await process_frame
	return expect(option.selected == index and not menu.visible,"The keyboard commits the selected asking price")

func capture(name: String):
	if capture_dir.is_empty(): return
	if not expect(DisplayServer.get_name() != "headless" and capture_dir.is_absolute_path(),"A graphical viewport and absolute capture directory are available"): return
	if not expect(DirAccess.make_dir_recursive_absolute(capture_dir) == OK,"The capture directory is writable"): return
	await RenderingServer.frame_post_draw
	var frame := root.get_texture().get_image()
	expect(frame != null and not frame.is_empty() and frame.save_png(capture_dir.path_join(name)) == OK,"Save the player view of "+name)

func open_listing() -> bool:
	if not expect(station.condo_scenario_button.is_visible_in_tree(),"The vacant lot offers the Open house career"): return false
	press(station.condo_scenario_button)
	await process_frame
	var picker = station.site_picker
	if not expect(picker.visible and picker.mode_id() == "open_house" and picker.detail.text.contains("11:45"),"The shortcut opens the selected scenario with its viewing time"): return false
	press(picker.get_ok_button())
	await process_frame
	var h = station.house
	var unit: int = station.selected
	if not expect(not picker.visible and h.rooms[unit] == "Condo" and Plan.floor_of(unit) == 4 and not h.stops[4],"The scenario selects the fifth-floor listing with its street lift stop closed"): return false
	if not await tab("Bay"): return false
	if not expect(not station.price.disabled and station.rent_caption.text.to_lower().contains("ask"),"The Bay inspector exposes a sale price for the vacant condo"): return false
	for index in [2,0,1]:
		if not await choose(station.price,index): return false
		var quotation: int = h.condos.asking(h,unit)
		if not expect(h.rent[unit] == index and station.price.get_item_text(index).replace(",","").contains(str(quotation)) and station.unit_data.text.replace(",","").contains(str(quotation)),"The confirmed asking price appears in both the dropdown and the selected bay"): return false
	observed["asking_price"] = h.condos.asking(h,unit)
	if not expect(not station.buyback_button.is_visible_in_tree() and not station.clear_button.disabled,"Unowned property can be cleared or repriced"): return false
	if not expect(station.property_traveler_button.disabled,"A planning-day listing has no traveler to inspect"): return false
	await capture("open-house-listing.png")
	if not await tab("Transit"): return false
	if not expect(not station.stop_button.disabled and station.stop_button.text.to_lower().contains("open"),"The street lift offers to open the selected fifth-floor stop"): return false
	var opening: int = h.cash
	press(station.stop_button)
	observed["landing_cost"] = opening-h.cash
	if not expect(h.stops[4] and opening-h.cash == h.transport.STOP_COST,"Opening the fifth-floor landing charges the displayed transport price once"): return false
	press(station.open_button)
	return expect(h.phase == 0 and station.stop_button.disabled,"Open day starts the viewing schedule and locks lift construction")

func finish_day() -> bool:
	var h = station.house
	var day: int = h.day
	for wave in 18:
		if h.phase < 0: break
		press(station.next_button)
		if not expect(station.skip_phase >= 0,"Next period starts the operating clock"): return false
		for frame in 200:
			if station.skip_phase < 0 or h.phase < 0: break
			station._process(.016)
		if not expect(station.skip_phase < 0,"The next service period completes"): return false
	return expect(h.phase < 0 and h.day == day+1,"The service day closes and advances once")

func statement(sold: int, dues: int) -> bool:
	if not await tab("Accounts"): return false
	var names: PackedStringArray = station.statement_names.text.to_lower().split("\n")
	var values: PackedStringArray = station.statement_values.text.split("\n")
	if not expect(names.size() == values.size(),"Every line of the operating statement has one amount"): return false
	var sale_row := -1
	var dues_row := -1
	var upkeep_row := -1
	for i in names.size():
		if names[i].contains("condo") and (names[i].contains("clos") or names[i].contains("sale")): sale_row = i
		if names[i].contains("dues"): dues_row = i
		if names[i].contains("condo") and (names[i].contains("upkeep") or names[i].contains("cost")): upkeep_row = i
	if not expect(sale_row >= 0 and dues_row >= 0 and upkeep_row >= 0,"Accounts distinguishes condo closings, recurring dues and condo upkeep"): return false
	if not expect(values[sale_row] == station.money(sold) and values[dues_row] == station.money(dues) and values[upkeep_row] == station.money(-54),"The condo statement posts its sale, recurring dues and expenses on separate lines"): return false
	var total := 0
	for index in values.size()-1:
		total += int(values[index].replace(",","").replace("$","").replace(String.chr(0x2212),"-"))
	return expect(names[-1].contains("net") and total == station.house.receipt.net and values[-1] == station.money(total),
		"The itemized statement reconciles to net income (rows %s, total %d, ledger %d)" % [Array(values),total,station.house.receipt.net])

func inspect_traveler(role: String, unit: int) -> int:
	if not await tab("Bay"): return -1
	var button: Button = station.property_traveler_button
	if not expect(button.is_visible_in_tree() and not button.disabled and button.text.to_lower().contains(role.to_lower()),"The selected bay offers the operating %s inspector" % role): return -1
	press(button)
	await process_frame
	var person: int = station.board.watched_person
	var h = station.house
	if not expect(person >= 0 and h.home[person] == unit and h.person_role(person) == role,"The inspector selects a specific %s belonging to this condo" % role): return -1
	var detail: String = station.traveler_details.text
	var who := "%s %03d" % [role,person+1]
	if not expect(station.inspector_tabs.get_tab_title(station.inspector_tabs.current_tab) == "Transit" and detail.contains(who) and detail.contains(h.layout.address(unit)) and detail.contains("Street lobby") and detail.contains("Queue time"),"The Transit inspector displays that traveler's live journey between the condo and the street"): return -1
	return person

func inspect_buyer() -> bool:
	var h = station.house
	var unit: int = station.selected
	for n in 4000:
		if h.phase > 1 or h.phase < 0: break
		if h.phase == 1 and h.cohort_started and h.trips.any(func(trip): return h.condos.viewing_by_person.has(trip[0])): break
		h.tick()
	if not expect(h.phase == 1 and h.cohort_started,"The prospective homebuyer departs for the midday viewing"): return false
	station.draw_scene()
	station.refresh()
	var person := await inspect_traveler("Homebuyer",unit)
	if not expect(h.condos.viewing_by_person.has(person) and h.condos.viewing_by_person[person].unit == unit,"The person on screen matches the household's viewing appointment"): return false
	observed["buyer_inspected"] = person
	return await tab("Bay")

func close_sale() -> bool:
	var h = station.house
	var unit: int = station.selected
	var balance: int = h.cash
	if not await finish_day(): return false
	var viewing: Dictionary = h.condos.viewing_by_unit.get(unit,{})
	if not expect(viewing.get("arrived",false) and viewing.get("returned",false) and viewing.legs == 2,"The buyer reaches the listing and returns to the street"): return false
	if not expect(h.condos.owned(unit) and h.occupancy[unit] == 2 and h.receipt.condo_closings == 1 and h.cash == balance+h.receipt.net,"Two owners take title once and the day closes to cash"): return false
	if not expect(key_handoffs == 1,"A completed sale plays the key handoff sound once"): return false
	observed["closing"] = h.receipt.condo_sales
	observed["residents"] = h.occupancy[unit]
	if not await statement(7000,0): return false
	if not await tab("Bay"): return false
	if not expect(station.price.disabled and station.clear_button.disabled and station.buyback_button.is_visible_in_tree(),"A sold condo locks repricing and demolition and offers a buyback"): return false
	press(station.clear_button)
	return expect(h.rooms[unit] == "Condo" and h.condos.owned(unit),"A click on the locked demolition control preserves the deed")

func onboard_owner(h) -> int:
	if not h.cohort_started: return -1
	for trip in h.trips.size():
		var person: int = h.trips[trip][0]
		if h.sim.state[trip] == h.sim.RIDING and h.person_role(person) == "Condo owner": return person
	return -1

func resume_owner() -> bool:
	press(station.open_button)
	var h = station.house
	var unit: int = station.selected
	var owner := -1
	for tick in 1600:
		if h.phase != 0: break
		owner = onboard_owner(h)
		if owner >= 0: break
		h.tick()
	if not expect(owner >= 0,"A resident boards a real lift for the morning commute"): return false
	station.draw_scene()
	station.refresh()
	var first := await inspect_traveler("Condo owner",unit)
	var second := await inspect_traveler("Condo owner",unit)
	if not expect(first >= 0 and second >= 0 and first != second and owner in [first,second],"Successive inspections cycle through both deeded residents, including the rider in the car"): return false
	observed["owners_inspected"] = [first,second]
	if not await tab("Bay"): return false
	var ticks: int = h.elapsed_ticks
	var rider_states = h.sim.state.duplicate()
	var balance: int = h.cash
	press(station.save_button)
	if not expect(FileAccess.file_exists(station.slot_file()) and station.note.contains("Saved day"),"Save writes the operating tower while an owner rides"): return false
	for tick in 12: h.tick()
	press(station.load_button)
	await process_frame
	var restored = station.house
	if not expect(restored != h and restored.elapsed_ticks == ticks and restored.sim.state == rider_states and onboard_owner(restored) == owner,"Load restores the exact owner in the same moving car and tick"): return false
	if not expect(station.paused and station.open_button.text == "Resume" and restored.condos.owned(unit) and restored.cash == balance,"The resumed commute retains the deed and cash and waits for player input"): return false
	press(station.open_button)
	if not await finish_day(): return false
	if not expect(restored.receipt.condo_closings == 0 and restored.attempted[unit] == 4 and restored.missed[unit] == 0 and restored.current_unit[owner] == unit,"Both owners return from work to their original condo without a second sale"): return false
	if not expect(key_handoffs == 1,"The later owner-dues day plays no extra closing sound"): return false
	observed["key_handoffs"] = key_handoffs
	observed["owner_legs"] = restored.attempted[unit]
	observed["daily_dues"] = restored.receipt.condo_dues
	if not await statement(0,78): return false
	await capture("open-house-accounts.png")
	return true

func buyback() -> bool:
	if not await tab("Bay"): return false
	var h = station.house
	var unit: int = station.selected
	var balance: int = h.cash
	var quote: int = h.condos.buyback_cost(unit)
	observed["buyback"] = quote
	var dialog: ConfirmationDialog = station.buyback_dialog
	press(station.buyback_button)
	await process_frame
	if not expect(quote == 7700 and dialog.visible and dialog.dialog_text.replace(",","").contains(str(quote)),"The buyback dialog quotes 110 percent of the actual closing price"): return false
	press(dialog.get_cancel_button())
	await process_frame
	if not expect(not dialog.visible and h.cash == balance and h.condos.owned(unit) and h.occupancy[unit] == 2,"Cancel preserves both the household and the cash balance"): return false
	# A shortfall at confirmation exercises the same affordability check as a changed balance.
	press(station.buyback_button)
	await process_frame
	h.cash = quote-1
	press(dialog.get_ok_button())
	await process_frame
	if not expect(h.cash == quote-1 and h.condos.owned(unit) and h.occupancy[unit] == 2,"A stale quote cannot overdraw cash or clear the title"): return false
	station.refresh()
	if not expect(station.buyback_button.disabled and station.clear_button.disabled,"Insufficient funds disable buyback while the owners retain demolition protection"): return false
	h.cash = balance
	station.refresh()
	press(station.buyback_button)
	await process_frame
	if not expect(dialog.visible,"The affordable buyback can be requested again"): return false
	press(dialog.get_ok_button())
	await process_frame
	if not expect(not h.condos.owned(unit) and h.cash == balance-quote and h.occupancy[unit] == 0 and h.rooms[unit] == "Condo","Confirm pays the quote once, moves the household out and leaves a vacant condo"): return false
	if not expect(not station.clear_button.disabled and not station.price.disabled and not station.buyback_button.is_visible_in_tree(),"The acquired unit can be repriced or demolished"): return false
	press(station.clear_button)
	return expect(h.rooms[unit] == "Empty" and h.cash == balance-quote-150,"The ordinary demolition action clears the purchased property for its normal fee")

func rebuild_listing() -> bool:
	var h = station.house
	var unit: int = station.selected
	var builder = station.construction
	key(KEY_F)
	station.board.camera_step(2)
	press(builder.group_buttons["Tenants"])
	await process_frame
	if not expect(builder.panel.visible and builder.buttons.has("Condo"),"Construction offers condos from the ordinary tenant palette"): return false
	press(builder.buttons["Condo"])
	var point: Vector2 = station.board.camera.unproject_position(Vector3(Plan.world_x(h.layout.column_of(unit)),(Plan.floor_of(unit)+.5)*station.board.H,4.06))
	point_at(root,point)
	if not expect(not builder.over_controls(point) and builder.tool == "Condo" and builder.preview.get("ok",false) and builder.preview.get("cost",0) == 4600,
		"The cursor quotes a new four-tile condo at $4,600 (tool %s, cell %s, pixel %s, panel %s, covered %s, quote %s)" % [builder.tool,station.board.grid_cell(point),point,builder.panel.get_global_rect(),builder.over_controls(point),builder.preview]): return false
	var balance: int = h.cash
	click(root,point)
	return expect(h.rooms[unit] == "Condo" and not h.condos.owned(unit) and h.cash == balance-4600,"Placing a new condo charges its on-screen quote and opens an unsold listing")

func exercise():
	station = load("res://career/station.tscn").instantiate()
	root.add_child(station)
	await process_frame
	await process_frame
	station.set_process(false)
	private_dir = OS.get_temp_dir().path_join("station-condo-%d-%d" % [OS.get_process_id(),Time.get_ticks_usec()])
	DirAccess.make_dir_recursive_absolute(private_dir)
	station.save_directory = private_dir
	station.sound.preferences_path = private_dir.path_join("audio.cfg")
	station.sound.set_muted(false)
	station.sound.set_volume(.8)
	station.sound.cue_played.connect(func(cue,_position):
		if cue == &"keys": key_handoffs += 1)
	if not expect("condo_scenario_button" in station and "buyback_button" in station,"The shipping scene includes condo purchase controls"): return
	if not await open_listing(): return
	if not await inspect_buyer(): return
	if not await close_sale(): return
	if not await resume_owner(): return
	if not await buyback(): return
	if not await rebuild_listing(): return
	observed["rebuilt"] = true

func verify():
	await exercise()
	expect(observed.get("rebuilt",false),"The complete player workflow reaches a newly constructed listing")
	if is_instance_valid(station): station.queue_free()
	await process_frame
	await create_timer(.18,true,false,true).timeout
	if not private_dir.is_empty():
		for name in DirAccess.get_files_at(private_dir): DirAccess.remove_absolute(private_dir.path_join(name))
		DirAccess.remove_absolute(private_dir)
	print(JSON.stringify({"passed":failures.is_empty(),"checks":checks,"errors":failures,"observed":observed}))
	quit(0 if failures.is_empty() else 1)
