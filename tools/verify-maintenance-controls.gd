extends SceneTree
## Run against Station House with --headless --main-pack SlopTower.pck --script <this file>.
const Plan = preload("res://career/floor_plan.gd")
const Saves = preload("res://career/saves.gd")
const OperatingState = preload("res://career/check_midday.gd")

var station
var unit := -1
var original_cash := 0
var staffing_baseline := {}
var checks := 0
var failures: Array[String] = []
var observed := {}
var save_dir := ""

func _initialize():
	verify.call_deferred()

func expect(ok: bool, description: String) -> bool:
	checks += 1
	if not ok: failures.append(description)
	return ok

func click_at(view: Viewport, point: Vector2, button: MouseButton = MOUSE_BUTTON_LEFT):
	if view != root and view is Window and view.is_embedded():
		point = root.get_screen_transform().affine_inverse() * (view.get_screen_transform() * point)
		view = root
	var motion := InputEventMouseMotion.new()
	motion.position = point
	motion.global_position = point
	view.push_input(motion,true)
	for down in [true,false]:
		var event := InputEventMouseButton.new()
		event.button_index = button
		event.position = point
		event.global_position = point
		event.pressed = down
		view.push_input(event,true)

func press(button: BaseButton):
	click_at(button.get_viewport(),button.get_global_rect().get_center())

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
			click_at(root,bar.get_global_transform()*bar.get_tab_rect(index).get_center())
			await process_frame
			return expect(bar.current_tab==index,"Click the "+title+" inspector tab")
	return expect(false,"Find the "+title+" inspector tab")

func current_tab() -> String:
	return station.inspector_tabs.get_tab_title(station.inspector_tabs.current_tab)

func reveal(control: Control) -> bool:
	var ancestor := control.get_parent()
	while ancestor and not ancestor is ScrollContainer: ancestor = ancestor.get_parent()
	if ancestor:
		var clip: Rect2 = ancestor.get_global_rect().grow(-2)
		for step in 20:
			var center := control.get_global_rect().get_center()
			if clip.has_point(center): break
			var wheel := MOUSE_BUTTON_WHEEL_DOWN if center.y>clip.end.y else MOUSE_BUTTON_WHEEL_UP
			click_at(control.get_viewport(),clip.get_center(),wheel)
			await process_frame
		if not expect(clip.has_point(control.get_global_rect().get_center()),"Scrolling reveals "+control.text): return false
	return expect(control.is_visible_in_tree() and root.get_visible_rect().has_point(control.get_global_rect().get_center()),"The player can reach "+control.text)

func start_scenario() -> bool:
	if not expect(station.service_scenario_button.is_visible_in_tree(),"The vacant lot offers the Service call career"): return false
	press(station.service_scenario_button)
	await process_frame
	var picker = station.site_picker
	if not expect(picker.visible and picker.mode_id()=="service_call" and picker.detail.text.to_lower().contains("office"),"The shortcut selects Service call and explains the fault"): return false
	press(picker.get_ok_button())
	await process_frame
	var h = station.house
	unit = station.selected
	original_cash = h.cash
	if not expect(not picker.visible and current_tab()=="Bay" and h.rooms[unit]=="Office" and h.layout.address(unit)=="03A","Start at the office that raised the work order"): return false
	if not expect(h.maintenance.orders.has(unit) and h.maintenance.crew==0 and not station.work_order_label.text.is_empty(),"The office reports a real unstaffed work order"): return false
	key(KEY_F)
	station.board.camera_step(2)
	if not expect(absf(station.board.span-13.0)<.1 and absf(station.board.focus.y-(Plan.floor_of(unit)+.5)*station.board.H)<.2,"Focus frames the selected maintenance floor"): return false
	press(station.save_button)
	return expect(FileAccess.file_exists(station.slot_file()),"Save the untouched career for a matched comparison")

func reopen_dawn() -> bool:
	press(station.load_button)
	await process_frame
	var h = station.house
	return expect(h.phase<0 and h.day==1 and h.cash==original_cash and h.maintenance.crew==0 and
		h.maintenance.orders.has(unit) and station.selected==unit and current_tab()=="Bay","Load the same dawn, money, staffing choice and work order")

func finish_day() -> bool:
	var h = station.house
	var day: int = h.day
	for period in 18:
		if h.phase < 0: break
		press(station.next_button)
		if not expect(station.skip_phase>=0,"Next period advances the active service day"): return false
		for frame in 250:
			if station.skip_phase<0: break
			station._process(.016)
		if not expect(station.skip_phase<0,"The next scheduled period is reachable"): return false
	return expect(h.phase<0 and h.day==day+1,"Close the operating day exactly once")

func check_statement() -> bool:
	if not await tab("Accounts"): return false
	var r: Dictionary = station.house.receipt
	var rows: PackedStringArray = station.statement_names.text.split("\n")
	var values: PackedStringArray = station.statement_values.text.split("\n")
	var wage_row := rows.find("Repair crew wages")
	if not expect(wage_row>=0 and rows.size()==values.size() and values[wage_row]==station.money(-r.repair_wages),"Accounts itemizes the exact repair payroll"): return false
	var sum := 0
	for i in values.size()-1:
		sum += int(values[i].replace("$","").replace(",","").replace(String.chr(0x2212),"-"))
	if not expect(rows[-1]=="Net income" and values[-1]==station.money(r.net) and sum==r.net,"The operating accounts reconcile without charging lost revenue a second time"): return false
	if r.repair_lost_income>0:
		if not expect(station.statement_note.text.contains(station.money(r.repair_lost_income)) and station.statement_note.text.to_lower().contains("fault"),"Accounts quantifies the income lost to the outstanding fault"): return false
	return true

func unstaffed() -> bool:
	press(station.open_button)
	if not expect(station.house.phase==0,"Open the unstaffed office for a full operating day"): return false
	if not await finish_day(): return false
	var h = station.house
	staffing_baseline = h.receipt.duplicate(true)
	if not expect(h.maintenance.orders.has(unit) and h.receipt.repair_backlog>=1 and h.receipt.repair_wages==0 and h.receipt.repairs_completed==0,"An unstaffed office carries the order and incurs no wages"): return false
	if not expect(h.receipt.repair_lost_income>0 and h.cash==original_cash+h.receipt.net,"The unsolved fault reduces actual income and the ledger balances"): return false
	observed["unrepaired_loss"] = h.receipt.repair_lost_income
	observed["unstaffed_net"] = h.receipt.net
	return await check_statement()

func employ() -> bool:
	if not expect(current_tab()=="Bay" and station.manage_repair_button.is_visible_in_tree(),"The affected bay offers its crew controls"): return false
	press(station.manage_repair_button)
	await process_frame
	if not expect(current_tab()=="Tower","Manage repair crew opens Tower"): return false
	if not await reveal(station.technician_up): return false
	var h = station.house
	press(station.technician_up)
	if not expect(h.maintenance.crew==1 and h.cash==original_cash,"One technician is budgeted for the operating day"): return false
	press(station.technician_down)
	if not expect(h.maintenance.crew==0,"The player can reverse a dawn staffing decision"): return false
	press(station.technician_up)
	if not expect(h.maintenance.crew==1 and station.maintenance_status.text.contains(station.money(h.maintenance.WAGE)),"The crew roster includes the new wage commitment"): return false
	press(station.technician_up)
	press(station.technician_up)
	press(station.technician_up)
	if not expect(h.maintenance.crew==h.maintenance.MAX_CREW and station.technician_up.disabled and
		station.maintenance_status.text.contains(station.money(h.maintenance.WAGE*h.maintenance.MAX_CREW)),"At capacity the control displays the full payroll and rejects a fourth technician"): return false
	press(station.technician_down)
	press(station.technician_down)
	if not expect(h.maintenance.crew==1 and not station.technician_up.disabled,"Return to the funded one-technician shift"): return false
	if not await reveal(station.work_order_button): return false
	press(station.work_order_button)
	await process_frame
	return expect(current_tab()=="Bay" and station.selected==unit,"The Tower work order opens its affected office")

func blocked() -> bool:
	if not await reopen_dawn(): return false
	if not await employ(): return false
	if not await tab("Transit"): return false
	var h = station.house
	var floor_id := Plan.floor_of(unit)
	if not await reveal(station.stop_button): return false
	if not expect(h.stops[floor_id] and not station.stop_button.disabled,"The street lift stop can be changed in planning"): return false
	press(station.stop_button)
	if not expect(not h.stops[floor_id],"A real Transit click closes the office landing"): return false
	press(station.open_button)
	if not await finish_day(): return false
	var r: Dictionary = h.receipt
	if not expect(h.maintenance.orders.has(unit) and r.repairs_completed==0 and r.repair_misses>0 and r.repair_wages==h.maintenance.WAGE,"A paid technician with no route cannot finish the repair"): return false
	observed["blocked_misses"] = r.repair_misses
	return await check_statement()

func riding(h,person: int) -> bool:
	if not h.cohort_started: return false
	for trip in h.trips.size():
		if h.trips[trip][0]==person and h.sim.state[trip]==h.sim.RIDING: return true
	return false

func inspect_assigned(h,person: int) -> bool:
	station.draw_scene()
	station.refresh()
	if not await tab("Bay"): return false
	if not expect(not station.inspect_technician_button.disabled and station.inspect_technician_button.is_visible_in_tree(),"A dispatched work order exposes its specific technician"): return false
	press(station.inspect_technician_button)
	await process_frame
	var name_tag := "Repair technician %03d" % (person+1)
	var text: String = station.traveler_details.text
	return expect(current_tab()=="Transit" and station.board.watched_person==person and h.person_role(person)=="Repair technician" and
		text.contains(name_tag) and text.contains(h.layout.address(unit)),"Inspect the actual repair traveler and their destination in Transit")

func active_repair() -> bool:
	if not await reopen_dawn(): return false
	if not await employ(): return false
	var h = station.house
	press(station.open_button)
	if not await tab("Tower"): return false
	if not expect(h.phase==0 and station.technician_down.disabled and station.technician_up.disabled,"Staffing is locked once the service day opens"): return false
	var person: int = h.maintenance.technician_for(unit)
	if not expect(person>=0,"The office order is assigned to a real traveler"): return false
	for tick in 350:
		if h.phase<0 or riding(h,person): break
		h.tick()
	if not expect(riding(h,person),"The technician boards a physical lift to reach the office"): return false
	if not await inspect_assigned(h,person): return false
	for tick in 450:
		if h.phase<0: break
		if h.maintenance.state(unit)=="working" and h.clock_minute>=int(h.maintenance.arrived_at[unit])+20: break
		h.tick()
	if not expect(h.maintenance.state(unit)=="working" and h.current_unit[person]==unit,"On-site work starts only after arriving at the office"): return false
	var arrived: int = h.maintenance.arrived_at[unit]
	var due: int = h.maintenance.due_at[unit]
	if not expect(due-arrived==h.maintenance.WORK_MINUTES and arrived<h.clock_minute and h.clock_minute<due,"Save partway through the timed work order"): return false
	station.draw_scene()
	station.refresh()
	key(KEY_4)
	key(KEY_F)
	station.board.camera_step(2)
	var view: Dictionary = station.saved_view()
	var operating: Array = OperatingState.new().state(h).duplicate(true)
	var ticks: int = h.elapsed_ticks
	press(station.save_button)
	if not expect(station.note.contains("Saved day") and FileAccess.file_exists(station.slot_file()),"Save the working technician through the slot controls"): return false
	for step in 8: h.tick()
	press(station.load_button)
	await process_frame
	var restored = station.house
	if not expect(restored!=h and restored.elapsed_ticks==ticks and OperatingState.new().state(restored)==operating,"Reload every car, queue and person at the same repair tick"): return false
	if not expect(restored.maintenance.state(unit)=="working" and restored.maintenance.technician_for(unit)==person and restored.current_unit[person]==unit and
		restored.maintenance.arrived_at[unit]==arrived and restored.maintenance.due_at[unit]==due,"The assigned technician resumes the same job with the original deadline"): return false
	if not expect(station.paused and station.open_button.text=="Resume" and station.board.watched_person==person and station.speed==4 and
		station.inspector_tabs.current_tab==view.tab and station.board.focus.distance_to(Vector2(view.x,view.y))<.01,"Restore the paused clock, inspected person, focused camera, tab and speed"): return false
	press(station.open_button)
	if not await finish_day(): return false
	for tick in 1200:
		if h.phase<0: break
		h.tick()
	if not expect(h.phase<0 and Saves.planning_snapshot(restored)==Saves.planning_snapshot(h),"The saved and uninterrupted repair finish with the same tower and complete accounts"): return false
	var r: Dictionary = restored.receipt
	if not expect(not restored.maintenance.orders.has(unit) and r.repairs_completed==1 and r.repair_backlog==0 and r.repair_misses==0 and
		r.repair_wages==restored.maintenance.WAGE and r.repair_lost_income<staffing_baseline.repair_lost_income,"Pay the single crew shift and repair the serviced office once"): return false
	if not expect(r.office_rent>staffing_baseline.office_rent and r.net>staffing_baseline.net and restored.cash==original_cash+r.net,"Recovered office earnings cover the wage and improve the tower's cash"): return false
	observed["technician"] = person
	observed["arrival_minute"] = arrived
	observed["completion_minute"] = restored.maintenance.completed_at.get(unit,-1)
	observed["saved_tick"] = ticks
	observed["wages"] = r.repair_wages
	observed["remaining_loss"] = r.repair_lost_income
	observed["staffed_net"] = r.net
	if not await check_statement(): return false
	return true

func exercise():
	station = load("res://career/station.tscn").instantiate()
	root.add_child(station)
	await process_frame
	await process_frame
	station.set_process(false)
	save_dir = OS.get_temp_dir().path_join("sloptower-service-%d-%d" % [OS.get_process_id(),Time.get_ticks_usec()])
	if not expect(DirAccess.make_dir_recursive_absolute(save_dir)==OK,"Create an isolated player save slot"): return
	station.save_directory = save_dir
	if not expect("service_scenario_button" in station and "maintenance" in station.house,"The playable scene includes maintenance"): return
	if not await start_scenario(): return
	if not await unstaffed(): return
	if not await blocked(): return
	if await active_repair(): observed["complete"] = true

func verify():
	await exercise()
	expect(observed.get("complete",false),"The player can diagnose, fund, route, inspect, save and complete the service call")
	await create_timer(.15,true,false,true).timeout
	if is_instance_valid(station): station.queue_free()
	await process_frame
	await create_timer(.4,true,false,true).timeout
	if not save_dir.is_empty():
		for name in DirAccess.get_files_at(save_dir): DirAccess.remove_absolute(save_dir.path_join(name))
		DirAccess.remove_absolute(save_dir)
	print(JSON.stringify({"passed":failures.is_empty(),"checks":checks,"errors":failures,"observed":observed}))
	quit(0 if failures.is_empty() else 1)
