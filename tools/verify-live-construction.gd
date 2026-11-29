extends "verify-tower-desk.gd"
## Exercise the shipping palette and simulation. Optional -- --live-build-capture=<absolute path>.
const ReviewDay = preload("res://career/inspection_day.gd")
var original_cash := 0
var room := -1
var inspector := -1
var review_room := -1
var paid := 0

func _initialize():
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--live-build-capture="): capture_directory = arg.trim_prefix("--live-build-capture=")
	verify.call_deferred()

func tick_once():
	station._process(1.0/(station.TICKS_PER_SECOND*station.speed))

func undo_shortcut():
	for down in [true,false]:
		var event := InputEventKey.new()
		event.keycode = KEY_Z
		event.physical_keycode = KEY_Z
		event.ctrl_pressed = true
		event.pressed = down
		root.push_input(event,true)

func open_site() -> bool:
	await scene()
	press(station.manage_button)
	await process_frame
	var new_tower := station.find_child("NewTower",true,false) as Button
	if not check(new_tower!=null,"Find New tower in management") or not await reveal(new_tower): return false
	press(new_tower)
	await process_frame
	var picker = station.site_picker
	if not await choose(picker.modes,picker.MODE_IDS.find("inspection_day")): return false
	press(picker.get_ok_button())
	for frame in 4: await process_frame
	var h = station.house
	review_room = h.layout.anchor(ReviewDay.OFFICE_FLOOR,ReviewDay.OFFICE_COLUMN)
	room = h.layout.anchor(1,0)
	original_cash = h.cash
	if not check(h.day==1 and h.rooms[review_room]=="Office" and not h.stops[2] and h.rooms[room]=="Empty",
		"The normal career opens with an occupied office behind a closed stop and a vacant second-floor bay"): return false
	if not await reveal(station.city_review.book_button): return false
	press(station.city_review.book_button)
	if not check(h.civic.status(h,review_room).state=="booked","The occupied office books a real inspection before opening"): return false
	press(station.open_button)
	key(KEY_4)
	key(KEY_HOME)
	station.board.camera_step(2.0)
	return check(h.phase>=0 and station.speed==4 and not station.paused,"Open the day at the player's selected 4× speed")

func prepare_service() -> bool:
	var h = station.house
	var b = station.construction
	key(KEY_B)
	await process_frame
	if not check(b.panel.visible and b.tool=="Floor" and b.group_buttons.Underground.disabled and b.group_buttons.Remove.disabled and
		b.buttons.Lobby.disabled and b.undo_button.disabled,"B opens the operating shelf and marks dawn-only actions"): return false
	key(KEY_ESCAPE)
	if not await palette("Transport","Shaft"): return false
	if not check(b.buttons.Express.disabled and b.buttons["Lift bank"].disabled and b.buttons.Escalators.disabled and not b.buttons.Stairs.disabled,
		"Only opening the street stop and adding stairs are offered during service"): return false
	var stop := Vector2i(0,2)
	var q := begin_stroke(stop,stop)
	if not check(q.get("ok",false) and q.get("stop_action","")=="open" and q.cost==250 and h.cash==original_cash,
		"The running street lift previews its actual $250 reopening charge"): return false
	mouse(world(stop.x,stop.y),false)
	paid += int(q.cost)
	if not check(h.stops[2] and h.cash==original_cash-paid and h.service_build_spend==paid and not station.paused and station.speed==4,
		"Releasing the pointer opens F03 without changing speed or pausing the tower"): return false
	q = begin_stroke(stop,stop)
	if not check(not q.get("ok",true) and not str(q.reason).is_empty(),"The same live stop cannot be closed under its passengers"): return false
	mouse(world(stop.x,stop.y),false)
	if not check(h.stops[2] and h.cash==original_cash-paid,"The refused close leaves cash and service intact"): return false
	key(KEY_SPACE)
	if not check(station.paused and station.speed==4,"Space explicitly pauses the operating clock at its current speed"): return false
	if not await palette("Structure","Floor"): return false
	var first := Vector2i(-2,3)
	var last := Vector2i(1,3)
	q = begin_stroke(first,last)
	if not check(q.get("ok",false) and q.deck_tiles==4 and q.storey_cost==100 and q.cost==700 and h.floors_built==3,
		"The paused deck preview prices four supported tiles and one new storey"): return false
	var time: int = h.elapsed_ticks
	tick_once()
	if not check(h.elapsed_ticks==time and b.dragging and h.cash==original_cash-paid,"A held preview respects explicit pause and does not spend"): return false
	key(KEY_ESCAPE)
	mouse(world(last.x,last.y),false)
	if not check(not b.dragging and h.floors_built==3 and h.cash==original_cash-paid,"Escape cancels the whole live deck stroke"): return false
	if not await palette("Structure","Floor"): return false
	q = begin_stroke(first,last)
	if not check(q.get("ok",false),"The canceled deck can be drawn again"): return false
	mouse(world(last.x,last.y),false)
	paid += int(q.cost)
	if not check(h.floors_built==4 and h.layout.left[3]==-2 and h.layout.right[3]==2 and h.cash==original_cash-paid and
		station.paused and h.elapsed_ticks==time and station.speed==4,"Release purchases the exact deck and retains the paused clock"): return false
	undo_shortcut()
	if not check(h.floors_built==4 and h.cash==original_cash-paid and b.undo_button.disabled,"Operating Ctrl+Z cannot roll back an active service day"): return false
	key(KEY_ESCAPE)
	key(KEY_SPACE)
	return check(not station.paused and station.speed==4,"Resume returns to the original speed after building")

func follow_inspector() -> bool:
	var h = station.house
	var trip := -1
	for step in 350:
		tick_once()
		inspector = h.civic.person
		if inspector>=0: trip = h.tenant_query.active_trip(h,inspector)
		if trip>=0 and h.sim.state[trip] in [h.sim.QUEUED,h.sim.RIDING]: break
	if not check(trip>=0 and h.sim.state[trip] in [h.sim.QUEUED,h.sim.RIDING] and h.person_role(inspector)=="City inspector",
		"The next departure uses the reopened stop and puts the real inspector in the transport simulation"): return false
	press(station.manage_button)
	await process_frame
	if not await reveal(station.city_desk.follow_button): return false
	press(station.city_desk.follow_button)
	await process_frame
	return check(station.followed_person==inspector and station.board.watched_person==inspector,"The player follows that inspector on the outbound journey")

func place_tenant() -> bool:
	var h = station.house
	var sim = h.sim
	var b = station.construction
	if not await palette("Tenants","Office"): return false
	var last_selected: int = station.selected
	var first := Vector2i(0,1)
	var q := begin_stroke(first,first)
	if not check(q.get("ok",false) and q.cost==3200 and q.tenant_cost==3200 and q.deck_tiles==0 and
		station.estimate_note.text.contains(station.money(q.cost)) and station.estimate_note.text.contains("Opens Day 2"),
		"The live frontage previews a priced office on an existing deck with its actual opening day"): return false
	var time: int = h.elapsed_ticks
	var camera_focus: Vector2 = station.board.focus
	var camera_span: float = station.board.span
	tick_once()
	if not check(h.elapsed_ticks==time+1 and not station.paused and station.speed==4 and h.cash==original_cash-paid and
		b.dragging and station.board.focus==camera_focus and station.board.span==camera_span,
		"With the mouse held the service clock advances and the camera keeps the quoted tile under the pointer"): return false
	await capture("live-build-preview")
	var states: PackedInt32Array = sim.state.duplicate()
	var positions: PackedInt32Array = h.current_unit.duplicate()
	var counts = sim.counts.duplicate()
	var trip_count: int = h.trips.size()
	var placed_at: int = h.elapsed_ticks
	mouse(world(first.x,first.y),false)
	paid += int(q.cost)
	if not check(station.house==h and h.sim==sim and h.elapsed_ticks==placed_at and sim.state==states and h.current_unit==positions and
		sim.counts==counts and h.trips.size()==trip_count,"Buying a room leaves the active dispatcher, all traveler positions and journey states intact"): return false
	if not check(h.rooms[room]=="Office" and h.opening_tomorrow.has(room) and h.occupancy[room]==0 and
		h.cash==original_cash-paid and h.service_build_spend==paid and station.treasury.text==station.money(h.cash) and
		station.selected==last_selected and station.followed_person==inspector and station.board.watched_person==inspector and station.speed==4 and not station.paused,
		"The room is fitted and paid once while the same inspection, tracked traveler and speed stay active"): return false
	observed["room"]=h.layout.address(room)
	observed["room_cost"]=q.cost
	observed["daytime_spend"]=paid
	observed["live_cash"]=h.cash
	observed["operating_clock"]=station.calendar.text
	key(KEY_ESCAPE)
	press(station.save_button)
	if not check(FileAccess.file_exists(station.slot_file()),"Save the followed journey with its daytime construction in a normal slot"): return false
	tick_once()
	press(station.load_button)
	for frame in 2: await process_frame
	h=station.house
	return check(h.elapsed_ticks==placed_at and h.civic.person==inspector and h.current_unit==positions and h.sim.state==states and
		h.rooms[room]=="Office" and h.occupancy[room]==0 and h.opening_tomorrow.has(room) and h.service_build_spend==paid and h.cash==original_cash-paid and
		station.speed==4 and station.paused and station.followed_person==inspector,"The normal Load restores the same operating fit-out, trip and camera follow at the recorded tick")

func inspect_fit_out() -> bool:
	var h = station.house
	press(station.map_button)
	await process_frame
	var map=station.overview
	if not check(map.is_open(),"Open the floor map to select the fitted office"): return false
	var point: Vector2 = map.canvas.get_global_transform()*map.canvas.map_point(2.0,1.5)
	click_at(point)
	await process_frame
	if map.is_open():
		press(station.map_button)
		await process_frame
	if not check(station.selected==room and station.followed_person<0,"Deliberately selecting the fitted bay returns camera control to the player"): return false
	if not await tab("Bay"): return false
	if not check(station.unit_name.text.contains("Office") and station.unit_data.text.contains("Opens Day 2") and
		station.treasury.text==station.money(h.cash) and station.calendar.is_visible_in_tree(),"The normal bay inspector reports fitting out, remaining money and current time"): return false
	press(station.open_button)
	key(KEY_HOME)
	station.board.camera_step(2.0)
	pointer(Vector2(12,82))
	await capture("live-build-room")
	if not check(not station.paused and station.speed==4 and not station.status_line.text.contains("Press Resume") and station.open_button.text=="Pause",
		"The restored tower resumes at its remembered speed and clears the old paused instruction"): return false
	if not await tab("Accounts"): return false
	return check(station.statement_note.text.contains("Construction paid today") and station.statement_note.text.contains(station.money(paid)),
		"Accounts records the exact paid capital before the operating statement posts")

func settle() -> bool:
	var h = station.house
	for period in 20:
		if h.phase<0: break
		press(station.next_button)
		if not check(station.skip_phase>=0,"Next period advances the actual operating tower"): return false
		for frame in 300:
			if station.skip_phase<0: break
			station._process(.016)
	var review: Dictionary = h.civic.status(h,review_room)
	if not check(h.day==2 and h.phase<0 and h.receipt.get("service_construction",-1)==paid and h.cash==original_cash-paid+h.receipt.net and
		h.service_build_spend==0 and not h.opening_tomorrow.has(room) and h.rooms[room]=="Office" and h.occupancy[room]>0,
		"Next dawn commissions the office, reconciles all cash and keeps the capital purchase separate from the daily net"): return false
	if not check(review.state=="passed" and review.visited_at>=0 and review.returned_at>review.visited_at and review.last_grant==1500,
		"The inspector actually visits the repaired floor and returns, and the city pays its grant"): return false
	if not check(station.statement_note.text.contains("Construction paid during service") and station.statement_note.text.contains(station.money(paid)),
		"The settled statement identifies the exact amount already paid"): return false
	observed["next_dawn"]={"new_occupants":h.occupancy[room],"daily_net":h.receipt.net,"net_before_grant":h.receipt.net-review.last_grant,"cash":h.cash,
		"inspector_arrived":review.visited_at,"inspector_returned":review.returned_at,"city_grant":review.last_grant}
	key(KEY_B)
	await process_frame
	if not check(not station.construction.group_buttons.Remove.disabled and not station.construction.buttons.Lobby.disabled,
		"Returning to dawn restores the full planning tool set"): return false
	var edge := Vector2i(2,3)
	var q := begin_stroke(edge,edge)
	if not check(q.get("ok",false) and q.cost==150,"A new dawn offers an ordinary one-tile deck extension"): return false
	var cash: int = h.cash
	mouse(world(edge.x,edge.y),false)
	if not check(h.cash==cash-150 and not station.construction.undo_button.disabled,"Planning construction still offers its single Undo"): return false
	undo_shortcut()
	return check(station.house.cash==cash and station.house.layout.right[3]==2 and station.house.occupancy[room]>0,
		"Planning Ctrl+Z removes only its own new stroke and retains yesterday's finished room")

func play() -> bool:
	if not await open_site() or not await prepare_service() or not await follow_inspector(): return false
	if not await place_tenant() or not await inspect_fit_out(): return false
	return await settle()

func verify():
	if DisplayServer.get_name()=="headless":
		root.size = Vector2i(1920,1080) if "--live-build-1080" in OS.get_cmdline_user_args() else Vector2i(1280,720)
	observed["viewport"]=[root.size.x,root.size.y]
	save_directory=OS.get_temp_dir().path_join("sloptower-live-construction-%d-%d" % [OS.get_process_id(),Time.get_ticks_usec()])
	if check(DirAccess.make_dir_recursive_absolute(save_directory)==OK,"Create isolated live-build save slots"):
		if capture_directory.is_empty() or check(DirAccess.make_dir_recursive_absolute(capture_directory)==OK,"Create the native capture directory"):
			check(await play(),"Complete an operating build, an in-flight save and a day of public service")
	if is_instance_valid(station):
		station.set_process(false)
		station.sound.release_voices()
		await create_timer(.45,true,false,true).timeout
		station.queue_free()
	await process_frame
	await create_timer(.4,true,false,true).timeout
	for filename in DirAccess.get_files_at(save_directory): DirAccess.remove_absolute(save_directory.path_join(filename))
	DirAccess.remove_absolute(save_directory)
	print(JSON.stringify({"passed":failures.is_empty(),"checks":checks,"observed":observed,"failures":failures}))
	quit(0 if failures.is_empty() else 1)
