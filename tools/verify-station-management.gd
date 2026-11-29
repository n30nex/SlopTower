extends SceneTree
## Run from the repository root with Godot --headless --path benchmark --script ../tools/verify-station-management.gd.
## Exercises the real scene. The save round trip stays in memory and never replaces a player's slot.

const Saves = preload("res://career/saves.gd")
const Sites = preload("res://career/sites.gd")
var station
var failures: Array[String] = []
var checks := 0
var measured := {}

func _initialize():
	verify.call_deferred()

func expect(ok: bool, claim: String):
	checks += 1
	if not ok: failures.append(claim)

func choose_site(site: String, mode: int):
	station.site_picker.options.select(Sites.IDS.find(site))
	station.site_picker.modes.select(mode)
	station.site_picker.confirmed.emit()

func next_period():
	station.next_button.pressed.emit()
	for i in 250:
		if station.skip_phase < 0: return
		station._process(1.0/60)
	expect(false,"Time navigation reaches a period boundary")

func verify_accounts():
	var house = station.house
	station.inspector_tabs.current_tab = 3
	var opening_cash: int = house.cash
	expect(station.calendar.text.contains(Sites.season(house.day)) and station.event_label.text == Sites.calendar_note(house.site_id,house.day),"The header shows the current season and Accounts lists the site event")
	expect(not station.draw_button.disabled and station.repay_button.disabled and station.credit_label.text.contains("$20,000"),"Career opens with the rating-one credit limit")
	station.draw_button.pressed.emit()
	expect(house.cash == opening_cash+10000 and house.credit.principal == 10000 and station.credit_label.text.contains("$100 interest"),"Drawing a tranche updates principal, available cash and daily interest")
	station.repay_button.pressed.emit()
	expect(house.cash == opening_cash and house.credit.principal == 0,"Repaying a tranche returns the original balance")
	station.draw_button.pressed.emit()
	station.inspector_tabs.current_tab = 2
	expect(station.power_label.text.contains("160 kW"),"Tower displays its initial power supply")
	station.power_button.pressed.emit()
	expect(house.cash == opening_cash+10000-2400 and station.power_label.text.contains("260 kW"),"A planned electrical expansion charges once and publishes its new capacity")
	station.select_floor(1)
	station.inspector_tabs.current_tab = 1
	station.escalator_button.pressed.emit()
	expect(house.transport.escalator_links[0] and house.cash == opening_cash+10000-2400-1100,"The selected upper floor connects to the floor below with escalators")
	station.escalator_button.pressed.emit()
	expect(not house.transport.escalator_links[0],"The same planning action removes the escalator link")
	var restored = Saves.restore(Saves.snapshot(house))
	expect(restored != null and restored.credit.principal == 10000 and restored.utilities.upgrades == 1,"A shareable save retains principal and electrical capacity")
	station.open_button.pressed.emit()
	station.open_button.pressed.emit()
	station.inspector_tabs.current_tab = 3
	expect(station.draw_button.disabled and station.repay_button.disabled and station.power_button.disabled,"An open operating day locks planning actions")
	for i in 14:
		if house.phase < 0: break
		next_period()
	expect(house.day == 2 and house.clock_minute == house.DAWN and station.calendar.text.contains("06:00"),"Time navigation settles the day and opens planning at the next dawn")
	if house.receipt.is_empty(): return
	expect(house.receipt.interest == 100 and house.receipt.utility_upkeep == 85,"Daily upkeep includes each management decision exactly once")
	expect(station.statement_names.text.contains("Net income") and station.statement_values.text.contains(station.money(-100)),"Accounts show operating results and the interest charge")
	var lines := String(station.statement_values.text).split("\n")
	var total := 0
	for i in lines.size()-1:
		total += int(lines[i].replace(",","").replace("$","").replace("−","-"))
	expect(total == house.receipt.net and lines[-1] == station.money(total),"Displayed statement lines reconcile to the displayed and recorded net")
	measured["career_net"] = total

func verify_venues():
	choose_site("waterfront",1)
	var house = station.house
	station.inspector_tabs.current_tab = 3
	expect(house.site_id == "waterfront" and house.creative and not station.credit_actions.visible,"A confirmed site choice enters a fresh waterfront creative game")
	station.pick(3)
	station.room_buttons["Shop"].pressed.emit()
	expect(house.rooms[3] == "Shop" and station.unit_data.text.contains("customers"),"Building a shop displays its customer capacity")
	station.pick(5)
	station.room_buttons["Music Hall"].pressed.emit()
	expect(house.rooms[5] == "Music Hall" and station.unit_data.text.contains("19:00"),"Building a music hall exposes its opening hours")
	station.open_button.pressed.emit()
	station.open_button.pressed.emit()
	var doors := false
	var exit := false
	for i in 16:
		if house.phase < 0: break
		next_period()
		if house.activity() == "Concert arrivals" and house.clock_minute >= house.venues.DOORS: doors = true
		if house.activity() == "Audience departures" and house.clock_minute >= house.venues.ENCORE_END: exit = true
	expect(doors and exit,"Next period stops for the performance's actual arrivals and separate evening departures")
	expect(house.phase < 0 and not house.receipt.is_empty(),"The performance and return journeys settle before the next day")
	if house.receipt.is_empty(): return
	expect(house.receipt.shop_visits > 0 and house.receipt.show_attendance > 0 and house.receipt.retail_sales > 0 and house.receipt.ticket_sales > 0,"Paying shoppers and concertgoers appear in the daily accounts")
	measured["shop_visits"] = house.receipt.shop_visits
	measured["concert_attendance"] = house.receipt.show_attendance

func verify_copy():
	choose_site("interchange",0)
	var house = station.house
	var opening: int = house.cash
	var quote: int = house.copy_floor_price(2)
	expect(quote > 0 and station.copy_button.text.contains(str(quote)),"Career displays the exact copy quote")
	station.copy_button.pressed.emit()
	expect(house.floors_built == 4 and house.cash == opening-quote and house.rooms[6] == house.rooms[4] and house.rooms[7] == house.rooms[5],"Copying appends both rooms and debits the quoted cost")
	choose_site("waterfront",1)
	house = station.house
	house.cash = 0
	station.pick(3)
	expect(station.treasury.text.contains("Unlimited") and not station.room_buttons["Hotel"].disabled,"Creative permits an unlocked facility at zero cash")
	station.room_buttons["Hotel"].pressed.emit()
	station.price.item_selected.emit(2)
	station.copy_button.pressed.emit()
	var top: int = (house.floors_built-1)*2
	expect(house.cash == 0 and house.floors_built == 5 and house.rooms[top+1] == "Hotel" and house.rent[top+1] == 2 and house.stops[4],"Creative copies the rooms, rate and local stop without charging")

func verify_skyline():
	choose_site("interchange",2)
	var board = station.board
	var fitted: float = board.span
	measured["skyline_span"] = fitted
	expect(station.house.floors_built == 220 and fitted > 800 and station.floor_picker.max_value == 220,"The populated example opens fitted to all 220 floors")
	expect(station.deck_button.disabled and station.copy_button.disabled,"Construction controls respect the rooftop limit")
	board.zoom_at(root.get_visible_rect().size*Vector2(0.39,0.5),1.25)
	expect(board.goal_span >= fitted,"Zooming out from the skyline preserves a tower-scale view")
	board.fit_tower(true)
	var roof: Vector2 = board.camera.unproject_position(Vector3(2,219.5*board.H,4.06))
	for down in [true,false]:
		var button := InputEventMouseButton.new()
		button.position = roof
		button.global_position = roof
		button.button_index = MOUSE_BUTTON_LEFT
		button.pressed = down
		root.push_input(button,true)
	expect(root.get_visible_rect().has_point(roof) and station.selected == 439,"The fitted rooftop is visible and selectable through real pointer input")
	station.pick(1)
	station.floor_picker.value = 220
	station.floor_picker.get_line_edit().text_submitted.emit("220")
	await process_frame
	board.camera_step(1.5)
	expect(station.selected/2 == 219 and absf(board.focus.y-219.5*board.H) < .2 and is_equal_approx(board.span,13),"Entering floor 220 centers an inspectable rooftop")
	for code: Key in [KEY_PAGEDOWN,KEY_PAGEUP]:
		for down in [true,false]:
			var key := InputEventKey.new()
			key.keycode = code
			key.physical_keycode = code
			key.ctrl_pressed = code == KEY_PAGEUP
			key.pressed = down
			root.push_input(key,true)
		expect(station.selected/2 == (218 if code == KEY_PAGEDOWN else 219),"Page navigation moves between floors and clamps at the roof")

func verify():
	station = load("res://career/station.tscn").instantiate()
	station.start_vacant = false
	root.add_child(station)
	await process_frame
	if station.board == null or station.inspector_tabs == null:
		printerr("Station House did not initialize its playable scene.")
		quit(2)
		return
	station.set_process(false)
	verify_accounts()
	verify_venues()
	for tab in station.inspector_tabs.get_tab_count():
		station.inspector_tabs.current_tab = tab
		await process_frame
		expect(root.get_visible_rect().encloses(station.open_button.get_global_rect()) and root.get_visible_rect().encloses(station.slot.get_global_rect()),"Time and save controls fit inspector tab %d" % tab)
	verify_copy()
	await verify_skyline()
	print(JSON.stringify({"passed":failures.is_empty(),"checks":checks,"errors":failures,"observed":measured}))
	await create_timer(.15,true,false,true).timeout
	station.queue_free()
	await process_frame
	await create_timer(.40,true,false,true).timeout
	quit(0 if failures.is_empty() else 1)
