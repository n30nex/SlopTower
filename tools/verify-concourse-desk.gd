extends "verify-tower-desk.gd"
## Native player-input checks for below-grade construction and return trips.
## Append -- --concourse-capture=<absolute directory> for real framebuffer captures.
var arrivals := {}
var entrant := -1

func _initialize():
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--concourse-capture="): capture_directory = arg.trim_prefix("--concourse-capture=")
	verify.call_deferred()

func modified_key(code: Key, ctrl := false, character := 0):
	for down in [true,false]:
		var event := InputEventKey.new()
		event.keycode = code
		event.physical_keycode = code
		event.unicode = character
		event.ctrl_pressed = ctrl
		event.pressed = down
		root.push_input(event,true)

func floor_address(address: String) -> bool:
	modified_key(KEY_G,true)
	await process_frame
	var input = root.gui_get_focus_owner() as LineEdit
	if not check(input!=null,"The floor shortcut focuses the address input before entering "+address): return false
	modified_key(KEY_A,true)
	for character in address.to_lower():
		modified_key(character.to_upper().unicode_at(0) as Key,false,character.unicode_at(0))
	key(KEY_ENTER)
	await process_frame
	station._process(1.0)
	var level := -int(address.substr(1)) if address.begins_with("B") else int(address.substr(1))-1
	if not check(absf(station.board.focus.y-(level+0.5)*station.board.H)<station.board.H,
		"The camera frames signed floor %s after keyboard entry" % address): return false
	if level<0: return check(station.selected_basement.y==level,"The inspector is on level "+address)
	return check(station.selected_basement.y==0 and Plan.floor_of(station.selected)==level,"Regular bay IDs still select floor "+address)

func fit_underground() -> bool:
	var b = station.construction
	if not check(b.group_buttons.has("Underground") and b.group_buttons.Underground.is_visible_in_tree(),"The tower tool shelf exposes underground construction"): return false
	press(b.group_buttons.Underground)
	await process_frame
	station._process(1.1)
	var at := world(-2,-1)
	if not check(root.get_visible_rect().has_point(at) and not b.over_controls(at),
		"Entering underground construction exposes the first basement beneath the actual lobby"): return false
	return true

func paid_stroke(name_: String, a: Vector2i, b: Vector2i) -> Dictionary:
	if not await palette("Underground",name_): return {}
	station._process(0.9)
	if not await expose_span(a,b): return {}
	var h = station.house
	var cash: int = h.cash
	var quote := basement_stroke(a,b)
	if not check(quote.get("ok",false) and h.cash==cash,"Preview "+name_+" on the exposed basement grid before spending"): return {}
	mouse(world(b.x,b.y),false)
	await process_frame
	if not check(h.cash==cash-(0 if h.creative else int(quote.cost)),"Pay the quoted "+name_+" cost once"): return {}
	return quote

func expose_span(a: Vector2i,b: Vector2i) -> bool:
	for attempt in 7:
		var available := root.get_visible_rect().grow(-3)
		var first := world(a.x,a.y)
		var last := world(b.x,b.y)
		if available.has_point(first) and available.has_point(last) and not station.construction.over_controls(first) and not station.construction.over_controls(last): return true
		key(KEY_MINUS)
		station._process(0.8)
	return check(false,"Camera zoom exposes both requested basement cells, %s to %s" % [a,b])

func basement_stroke(a: Vector2i, b: Vector2i) -> Dictionary:
	for cell: Vector2i in [a,b]:
		var pixel := world(cell.x,cell.y)
		if not root.get_visible_rect().has_point(pixel) or station.construction.over_controls(pixel):
			var blocking := "outside the viewport"
			for item in station.construction.get_parent().get_children():
				if item is PanelContainer and item.visible and item.get_global_rect().has_point(pixel):
					blocking=str(item.name)+" "+str(item.get_global_rect())
			check(false,"The exposed grid at %s projects to %s under %s, camera %s at span %.2f" % [cell,pixel,blocking,station.board.focus,station.board.span])
			return {}
	return begin_stroke(a,b)

func active_site() -> bool:
	await scene()
	if not check("transit_scenario_button" in station and station.transit_scenario_button.is_visible_in_tree(),"An ordinary new tower offers Transit exchange"): return false
	press(station.transit_scenario_button)
	await process_frame
	var picker = station.site_picker
	if not check(picker.visible and picker.mode_id()=="transit_exchange","The confirmed new site opens the playable exchange career"): return false
	press(picker.get_ok_button())
	await process_frame
	station._process(0.8)
	var underground = station.house.substructure
	if not check(not picker.visible and not underground.connected(1) and underground.facility_at(1,-7).kind=="Parking garage" and
		underground.facility_at(1,1).kind=="Transit platform" and not underground.facility_at(1,-2).open,
		"The started tower has a real garage, a working platform and their closed passage beneath the lobby"): return false
	press(station.save_button)
	return check(FileAccess.file_exists(station.slot_file()),"Store the unchanged exchange dawn in Slot A")

func close_day() -> bool:
	var h = station.house
	var day: int = h.day
	for period in 20:
		if h.phase<0: break
		press(station.next_button)
		if not check(station.skip_phase>=0,"Advance through an operating period"): return false
		for frame in 255:
			if station.skip_phase<0: break
			station._process(0.016)
	return check(h.day==day+1 and h.phase<0 and h.receipt.has("net"),"Close the operating day and reconcile the ledger")

func receipt() -> Dictionary:
	var h = station.house
	var r: Dictionary = h.receipt
	var result := {}
	for key_ in ["concourse_arrivals","concourse_visits","concourse_returns","concourse_missed","parking_fees","rail_receipts","concourse_upkeep","net"]:
		if not check(r.has(key_),"The accounts contain "+key_): return {}
		result[key_] = int(r[key_])
	return result

func blocked() -> bool:
	var cash: int = station.house.cash
	press(station.open_button)
	if not check(station.house.phase==0,"Open the blocked station for service"): return false
	if not await close_day(): return false
	arrivals["blocked"] = receipt()
	if arrivals.blocked.is_empty(): return false
	var r: Dictionary = arrivals.blocked
	return check(r.concourse_returns==0 and r.parking_fees==0 and r.rail_receipts==0 and r.concourse_missed>0 and
		r.concourse_upkeep>0 and station.house.cash==cash+r.net,"An inaccessible terminal loses customers and pays upkeep without earning fares")

func open_passage() -> bool:
	press(station.load_button)
	await process_frame
	var h = station.house
	if not check(h.phase<0 and h.day==1 and not h.substructure.connected(1),"Reload the same blocked dawn"): return false
	if not await fit_underground(): return false
	var quote := await paid_stroke("Access passage",Vector2i(-2,-1),Vector2i(-2,-1))
	if not check(quote.get("cost",-1)==0 and h.substructure.connected(1) and h.substructure.facility_at(1,-2).open,
		"One cutaway click opens the physical passage connecting the street to both terminals"): return false
	press(station.construction.inspect_button)
	await process_frame
	click_at(world(-2,-1))
	await process_frame
	return check(station.selected_basement.y==-1 and station.basement_panel.is_visible_in_tree(),"Direct inspection opens the underground connection")

func upstairs_access() -> bool:
	if not await choose(station.slot,0): return false
	press(station.load_button)
	await process_frame
	var h = station.house
	if not await floor_address("B1") or not await pick_bay(-2,-1): return false
	var reopen = station.basement_panel.passage
	if not await reveal(reopen): return false
	var cash: int = h.cash
	press(reopen)
	if not check(h.substructure.connected(1) and h.cash==cash,"The selected passage inspector can directly restore access for the same dawn"): return false
	if not await floor_address("F3"): return false
	if not await tab("Transit") or not await reveal(station.stop_button): return false
	if not check(h.stops[2] and not station.stop_button.disabled,"The arriving visitors depend on the public third-floor office landing"): return false
	press(station.stop_button)
	if not check(not h.stops[2] and h.substructure.connected(1),"The underground passage remains open after closing office lift service"): return false
	press(station.open_button)
	if not await close_day(): return false
	var closed_office:=receipt()
	arrivals["closed_office_stop"] = closed_office
	return check(closed_office.concourse_arrivals==arrivals.connected.concourse_arrivals and closed_office.concourse_visits==0 and
		closed_office.concourse_returns==0 and closed_office.parking_fees==0 and closed_office.rail_receipts==0,
		"An open concourse cannot collect a fee when its visitors have no physical upstairs route")

func below_grade() -> bool:
	var h = station.house
	if not await fit_underground(): return false
	# The exchange comes with B1 excavated; extend a new supported row below it.
	var tools = station.construction
	var starting_cash: int = h.cash
	if not await palette("Underground","Excavate"): return false
	station._process(0.8)
	if not await expose_span(Vector2i(-3,-2),Vector2i(3,-2)): return false
	var canceled := basement_stroke(Vector2i(-3,-2),Vector2i(3,-2))
	if not check(canceled.get("cost",0)==1900 and h.cash==starting_cash and h.substructure.deepest()==1,
		"The basement cost preview is available before committing any excavation"): return false
	await capture("excavation-quote")
	key(KEY_ESCAPE)
	mouse(world(3,-2),false)
	if not check(h.cash==starting_cash and h.substructure.deepest()==1 and not tools.dragging,"Canceling a below-grade stroke restores the cursor and spends nothing"): return false
	var q := await paid_stroke("Excavate",Vector2i(-3,-2),Vector2i(3,-2))
	if not check(q.get("excavation_tiles",0)==7 and q.get("opening_cost",0)==150 and q.cost==1900 and
		h.substructure.left[2]==-3 and h.substructure.right[2]==4,"Excavate B2's seven supported tiles for $1,900"): return false
	await capture("excavated-basement")
	var second := await paid_stroke("Access passage",Vector2i(-1,-2),Vector2i(-1,-2))
	if not check(second.get("cost",-1)==800 and h.substructure.connected(2),"An offset passage joins B2 to B1"): return false
	var parking := await paid_stroke("Parking garage",Vector2i(0,-2),Vector2i(0,-2))
	if not check(parking.get("cost",-1)==3200 and h.substructure.facility_at(2,2).kind=="Parking garage",
		"One four-tile parking facility produces four columns of the same pickable garage"): return false
	var cash_after: int = h.cash
	var undo = tools.undo_button
	press(undo)
	await process_frame
	h = station.house
	if not check(h.cash==cash_after+3200 and h.substructure.facility_at(2,2).is_empty() and h.substructure.connected(2),
		"Undo removes just the paid garage and preserves its floor and passage"): return false
	parking = await paid_stroke("Parking garage",Vector2i(0,-2),Vector2i(0,-2))
	if not check(parking.get("cost",-1)==3200 and h.cash==cash_after,"Replacing the undone garage spends the same price"): return false
	var lowest := await paid_stroke("Excavate",Vector2i(-2,-3),Vector2i(2,-3))
	if not check(lowest.get("cost",-1)==1650 and h.substructure.deepest()==3,"Excavate a five-tile B3 completely supported by B2"): return false
	var low_door := await paid_stroke("Access passage",Vector2i(-2,-3),Vector2i(-2,-3))
	if not check(low_door.get("cost",-1)==800 and h.substructure.connected(3),"A third physical passage reaches B3 through both upper rows"): return false
	press(station.construction.inspect_button)
	await process_frame
	if not await floor_address("B2") or not await pick_bay(2,-2): return false
	await process_frame
	if not check(station.selected_basement.y==-2 and station.basement_panel.is_visible_in_tree(),"A click inside the garage frontage inspects B2"): return false
	if not await floor_address("B1") or not await floor_address("B3"): return false
	if not await map_basement(): return false
	if not await floor_address("F3"): return false
	return check(station.house.layout.address(station.selected).begins_with("03"),"Returning upstairs preserves the original forward tower addresses")

func map_basement() -> bool:
	var survey = station.overview
	var cash: int = station.house.cash
	press(station.map_button)
	await process_frame
	if not check(survey.is_open() and root.get_visible_rect().grow(1).encloses(survey.get_global_rect()),"The signed floor map fits inside the game window"): return false
	if not await choose(survey.selector,survey.data.CONCOURSE): return false
	var canvas = survey.canvas
	var garage: Vector2 = canvas.get_global_transform()*canvas.map_point(1.5,-1.5)
	click_at(garage)
	await process_frame
	station._process(1.0)
	if not check(station.selected_basement==Vector2i(1,-2) and station.unit_name.text.contains("Parking garage") and
		survey.overlay.mouse_filter==Control.MOUSE_FILTER_IGNORE and station.house.cash==cash,
		"The concourse overlay selects the paid B2 bay without spending or blocking normal inspection"): return false
	if not survey.is_open():
		press(station.map_button)
		await process_frame
	pointer(root.get_visible_rect().size*Vector2(.6,.2))
	await capture("basement-map")
	key(KEY_ESCAPE)
	return check(not survey.is_open(),"Escape dismisses the map and returns to the cutaway")

func pick_bay(col: int, floor_index: int) -> bool:
	var expected := Vector2i(col,floor_index)
	if not await expose_span(expected,expected): return false
	var pixel := world(col,floor_index)
	if not check(root.get_visible_rect().has_point(pixel) and station.board.grid_cell(pixel)==expected and not station.construction.over_controls(pixel),
		"The intended signed floor and lot are exposed on the game surface "+str(expected)): return false
	click_at(pixel)
	await process_frame
	return true

func large_tower() -> bool:
	await scene()
	press(station.transit_scenario_button)
	await process_frame
	var picker = station.site_picker
	var example: int = picker.MODE_IDS.find("example")
	if not await choose(picker.modes,example): return false
	press(picker.get_ok_button())
	await process_frame
	var h = station.house
	if not check(h.floors_built==220 and h.substructure.snapshot().is_empty(),"The example tower starts with 220 surface floors and room for a basement"): return false
	var top: Array = h.layout.sections(h,219)
	if not await fit_underground(): return false
	var q := await paid_stroke("Excavate",Vector2i(-3,-1),Vector2i(2,-1))
	if not check(q.get("ok",false) and h.substructure.right[1]-h.substructure.left[1]==6 and h.floors_built==220 and h.layout.sections(h,219)==top,
		"New excavation and the existing 220th-floor frontages coexist without aliasing"): return false
	var link := await paid_stroke("Access passage",Vector2i(-2,-1),Vector2i(-2,-1))
	if not check(link.get("ok",false) and h.substructure.connected(1),"The 220-floor tower has a connected B1"): return false
	press(station.construction.inspect_button)
	if not await floor_address("F220") or not await floor_address("B1"): return false
	var facility := await paid_stroke("Parking garage",Vector2i(0,-1),Vector2i(0,-1))
	if not check(facility.get("ok",false),"The tall tower has a four-tile garage beside the street connection"): return false
	press(station.construction.inspect_button)
	press(station.open_button)
	key(KEY_8)
	var visitor := -1
	for step in 35:
		station._process(1.0/(station.TICKS_PER_SECOND*station.speed))
		var visitors: Array = h.concourse.underground_people(h)
		if not visitors.is_empty():
			visitor=visitors[0].person
			break
	if not check(h.phase>=0 and h.floors_built==220 and visitor>=0 and h.person_role(visitor)=="Garage visitor" and h.home.size()>200,
		"The 220-floor simulation runs its original population and adds real underground garage arrivals"): return false
	observed["mixed_tower_people"] = h.home.size()
	return true

func play() -> bool:
	if not await active_site() or not await blocked() or not await open_passage(): return false
	if not await connected_service(): return false
	if not await upstairs_access(): return false
	if not await below_grade(): return false
	return await large_tower()

func capture_exchange() -> bool:
	if capture_directory.is_empty(): return true
	key(KEY_HOME)
	station._process(1.0)
	key(KEY_1)
	for name_ in ["transit-exchange-wide","transit-exchange"]:
		if name_=="transit-exchange":
			key(KEY_PLUS)
			station._process(1.0)
		for column in [-7,4]:
			var frontage := world(column,-1)
			if not check(root.get_visible_rect().has_point(frontage) and not station.construction.over_controls(frontage),
				"Both terminals remain visible around the active traveler inspector in "+name_): return false
		press(station.open_button)
		pointer(root.get_visible_rect().size*Vector2(.6,.2))
		await capture(name_)
		press(station.open_button)
	key(KEY_8)
	return true

func connected_service() -> bool:
	var h = station.house
	var cash: int = h.cash
	var rail: Dictionary = h.substructure.facility_at(1,1)
	press(station.open_button)
	key(KEY_8)
	if not check(h.phase==0 and station.speed==8,"Open the connected terminal for business"): return false
	for frame in 320:
		if h.phase<0: break
		station._process(1.0/(station.TICKS_PER_SECOND*station.speed))
		for record: Dictionary in h.concourse.underground_people(h):
			if record.facility==rail.id and record.state=="inbound" and record.progress>0 and record.progress<1:
				entrant=record.person
				break
		if entrant>=0: break
	if not check(entrant>=0,"A real rail passenger is walking or waiting beneath street level"): return false
	press(station.open_button)
	if not check(station.paused,"Pause while the rail passenger is still underground"): return false
	var before_tick: int = h.elapsed_ticks
	var before: Dictionary = h.concourse.person(h,entrant).duplicate(true)
	if not check(before.floor<0 and before.progress>0 and before.progress<1 and before.fee==0 and h.concourse.train_state(h,rail.id).doors>0,
		"An incoming passenger is partway through their real walk while the train doors are open and the fare is unearned"): return false
	if not await pick_bay(rail.column,-1): return false
	var panel = station.basement_panel
	if not check(panel.is_visible_in_tree() and panel.occupants.get_item_index(entrant)>=0,"The platform itself lists the arriving person"): return false
	if not await capture_exchange(): return false
	await process_frame
	await process_frame
	if not await reveal(panel.occupants) or not await choose(panel.occupants,panel.occupants.get_item_index(entrant)): return false
	if not await reveal(panel.follow): return false
	press(panel.follow)
	for frame in 8: station._process(0.1)
	if not check(station.followed_person==entrant and station.board.goal_focus.y<0 and station.board.visible_people.has(entrant),
		"Follow frames a rendered individual below the street"): return false
	await capture("rail-passenger")
	if not await choose(station.slot,1): return false
	press(station.save_button)
	if not check(FileAccess.file_exists(station.slot_file()),"Save a separate slot as the entrant traverses the concourse"): return false
	press(station.open_button)
	station._process(.5)
	if not check(h.elapsed_ticks>before_tick,"Advance beyond the saved travel position"): return false
	press(station.load_button)
	await process_frame
	h=station.house
	if not check(h.elapsed_ticks==before_tick and h.concourse.person(h,entrant)==before and station.paused and station.followed_person==entrant,
		"Loading reconstructs the same traveling person, clock tick, terminal stage, camera selection and trip"): return false
	press(station.open_button)
	var tower_stage_seen := false
	var returned_below := false
	for interval in 750:
		if h.phase<0: break
		station._process(1.0/(station.TICKS_PER_SECOND*station.speed))
		var person: Dictionary = h.concourse.person(h,entrant)
		if person.state=="visiting" and h.current_unit[entrant]==int(person.destination) and person.fee==0:
			if not tower_stage_seen and not capture_directory.is_empty():
				press(station.open_button)
				station._process(1.0)
				await capture("visitor-upstairs")
				press(station.open_button)
			tower_stage_seen=true
		if tower_stage_seen and (person.state=="outbound" or person.state=="platform") and person.floor<0:
			returned_below=true
			break
	if not check(tower_stage_seen and returned_below,"The same rail visitor reaches an upstairs venue and comes back through the basement"): return false
	if not capture_directory.is_empty():
		press(station.open_button)
		station._process(1.0)
		await capture("return-passage")
		press(station.open_button)
	for interval in 200:
		if h.concourse.person(h,entrant).state=="departed": break
		station._process(1.0/(station.TICKS_PER_SECOND*station.speed))
	var finished: Dictionary = h.concourse.person(h,entrant)
	if not check(finished.state=="departed" and finished.returned and finished.fee==h.concourse.RAIL_FEE,
		"The individual fare is earned once when the visitor finishes the return trip"): return false
	if not await close_day(): return false
	var r:=receipt()
	if r.is_empty(): return false
	if not check(r.concourse_arrivals>0 and r.concourse_returns>0 and r.concourse_visits>=r.concourse_returns and r.parking_fees>0 and r.rail_receipts>0 and
		r.concourse_upkeep==arrivals.blocked.concourse_upkeep and r.net>arrivals.blocked.net and h.cash==cash+r.net,
		"Paid complete trips bring real garage and rail revenue and improve the matched tower's net income"): return false
	press(station.manage_button)
	await process_frame
	if not await tab("Accounts"): return false
	if not check(station.statement_values.text.contains(station.money(r.net)) and station.statement_names.text.to_lower().contains("parking"),
		"The income statement exposes the paid underground journeys"): return false
	arrivals["connected"] = r
	observed["visitor_id"] = entrant
	observed["saved_tick"] = before_tick
	key(KEY_HOME)
	station._process(1.0)
	await capture("concourse-accounts")
	return await inspect_garage()

func inspect_garage() -> bool:
	var h = station.house
	if not await floor_address("B1"): return false
	var garage: Dictionary = h.substructure.facility_at(1,-7)
	if not await pick_bay(-7,-1): return false
	var panel = station.basement_panel
	var title: String = station.unit_name.text
	if not check(title.contains("Parking garage") and panel.is_visible_in_tree() and panel.finances.text.contains(station.money(arrivals.connected.parking_fees)),
		"The garage inspector shows its own paid daily fees after closing"): return false
	press(station.open_button)
	var driver := -1
	for interval in 25:
		station._process(1.0/(station.TICKS_PER_SECOND*station.speed))
		for record: Dictionary in h.concourse.underground_people(h):
			if record.facility==garage.id and record.progress>0:
				driver=record.person
				break
		if driver>=0: break
	if not check(driver>=0,"The next morning a real driver parks and walks from this garage"): return false
	press(station.open_button)
	var stats: Dictionary = h.concourse.facility_status(h,garage.id)
	if not check(stats.parked>0 and stats.fees==0 and panel.occupants.get_item_index(driver)>=0 and
		panel.activity.text.contains("%d / %d" % [stats.parked,stats.capacity]),"The parked car consumes a displayed space and earns its fee only upon return"): return false
	await capture("occupied-garage")
	observed["parked_spaces"] = stats.parked
	return true

func verify():
	if DisplayServer.get_name()=="headless": root.size=Vector2i(1280,720)
	observed["window"]=[root.size.x,root.size.y]
	save_directory = OS.get_temp_dir().path_join("sloptower-concourse-%d-%d" % [OS.get_process_id(),Time.get_ticks_usec()])
	if check(DirAccess.make_dir_recursive_absolute(save_directory)==OK,"Create an isolated pair of player save slots"):
		if capture_directory.is_empty() or check(DirAccess.make_dir_recursive_absolute(capture_directory)==OK,"Create the native screenshot directory"):
			check(await play(),"Complete the underground construction, transport comparison, save round-trip and tall-tower visit")
	if is_instance_valid(station): station.queue_free()
	await process_frame
	await create_timer(0.4,true,false,true).timeout
	for filename in DirAccess.get_files_at(save_directory): DirAccess.remove_absolute(save_directory.path_join(filename))
	DirAccess.remove_absolute(save_directory)
	observed["service"]=arrivals
	print(JSON.stringify({"passed":failures.is_empty(),"checks":checks,"failures":failures,"observed":observed}))
	quit(0 if failures.is_empty() else 1)
