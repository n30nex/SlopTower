extends SceneTree
## Exercises the shipping tower desk with pointer and keyboard input.
## For rendered evidence, append -- --desk-capture=<absolute directory>.
const Plan = preload("res://career/floor_plan.gd")

var station
var checks := 0
var failures: Array[String] = []
var observed := {}
var capture_directory := ""
var save_directory := ""
var previous_pointer := Vector2.ZERO
var office := -1

func _initialize():
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--desk-capture="): capture_directory = arg.trim_prefix("--desk-capture=")
	verify.call_deferred()

func check(ok: bool, description: String) -> bool:
	checks += 1
	if not ok: failures.append(description)
	return ok

func pointer(position: Vector2, held := false, view: Viewport = null):
	var motion := InputEventMouseMotion.new()
	motion.position = position
	motion.global_position = position
	motion.relative = position-previous_pointer
	motion.button_mask = MOUSE_BUTTON_MASK_LEFT if held else 0
	var target: Viewport = root if view == null else view
	target.push_input(motion,true)
	previous_pointer = position

func mouse(position: Vector2, down: bool, button := MOUSE_BUTTON_LEFT, view: Viewport = null):
	var event := InputEventMouseButton.new()
	event.position = position
	event.global_position = position
	event.button_index = button
	event.pressed = down
	event.button_mask = MOUSE_BUTTON_MASK_LEFT if down and button==MOUSE_BUTTON_LEFT else 0
	var target: Viewport = root if view == null else view
	target.push_input(event,true)

func click_at(pos: Vector2, view: Viewport = null, button := MOUSE_BUTTON_LEFT):
	var target: Viewport = root if view == null else view
	if target != root and target is Window and target.is_embedded():
		pos = root.get_screen_transform().affine_inverse() * (target.get_screen_transform()*pos)
		target = root
	pointer(pos,false,target)
	mouse(pos,true,button,target)
	mouse(pos,false,button,target)

func press(control: Control):
	click_at(control.get_global_rect().get_center(),control.get_viewport())

func key(code: Key, view: Viewport = null):
	var target: Viewport = root if view == null else view
	if target != root and target is Window and target.is_embedded(): target = root
	for down in [true,false]:
		var event := InputEventKey.new()
		event.keycode = code
		event.physical_keycode = code
		event.pressed = down
		target.push_input(event,true)

func choose(option: OptionButton, index: int) -> bool:
	if not check(option.is_visible_in_tree() and not option.disabled and index>=0 and index<option.item_count,
		"The requested option is available in "+str(option.name)): return false
	press(option)
	await process_frame
	var popup := option.get_popup()
	if not popup.visible:
		var under := root.gui_get_hovered_control()
		return check(false,"A pointer click opens %s at %s in %s (hit %s)" % [option.get_path(),option.get_global_rect(),root.get_visible_rect(),under.get_path() if under else "cutaway"])
	for step in option.item_count+2:
		if popup.get_focused_item()==index: break
		key(KEY_DOWN,popup)
	key(KEY_ENTER,popup)
	await process_frame
	return check(not popup.visible and option.selected==index,"The player chooses item %d in %s" % [index,option.name])

func reveal(control: Control) -> bool:
	if not check(control.is_visible_in_tree(),"The requested action is on the current panel: "+str(control.name)): return false
	var ancestor := control.get_parent()
	while ancestor and not ancestor is ScrollContainer: ancestor = ancestor.get_parent()
	if ancestor:
		var clip: Rect2 = ancestor.get_global_rect().grow(-3)
		for step in 30:
			var center := control.get_global_rect().get_center()
			if clip.has_point(center): break
			var wheel := MOUSE_BUTTON_WHEEL_DOWN if center.y>clip.end.y else MOUSE_BUTTON_WHEEL_UP
			click_at(clip.get_center(),control.get_viewport(),wheel)
			await process_frame
		if not check(clip.has_point(control.get_global_rect().get_center()),"A player can scroll to "+str(control.name)): return false
	return check(root.get_visible_rect().has_point(control.get_global_rect().get_center()),"On-screen control "+str(control.name))

func tab(title: String) -> bool:
	var bar: TabBar = station.inspector_tabs.get_tab_bar()
	for i in bar.tab_count:
		if bar.get_tab_title(i)==title:
			click_at(bar.get_global_transform()*bar.get_tab_rect(i).get_center())
			await process_frame
			return check(bar.current_tab==i and station.dock.is_visible_in_tree(),"Physically open the "+title+" inspector")
	return check(false,"Find the "+title+" inspector")

func scene():
	if is_instance_valid(station):
		station.queue_free()
		await process_frame
	station = load("res://career/station.tscn").instantiate()
	root.add_child(station)
	await process_frame
	await process_frame
	station.set_process(false)
	station.save_directory = save_directory

func capture(name_: String):
	if capture_directory.is_empty(): return
	if not check(DisplayServer.get_name()!="headless" and capture_directory.is_absolute_path(),"The requested capture has a real display and an absolute destination"): return
	await RenderingServer.frame_post_draw
	var frame := root.get_texture().get_image()
	if not check(frame!=null and frame.get_size()==root.size,"Read the native "+str(root.size)+" framebuffer"): return
	check(frame.save_jpg(capture_directory.path_join(name_+".jpg"),0.94)==OK,"Write "+name_+" gameplay frame")

func world(col: int, level: int) -> Vector2:
	return station.board.camera.unproject_position(Vector3(Plan.world_x(col),(level+0.5)*station.board.H,4.06))

func begin_stroke(first: Vector2i, last: Vector2i) -> Dictionary:
	var start := world(first.x,first.y)
	var end := world(last.x,last.y)
	var builder = station.construction
	if not check(root.get_visible_rect().has_point(start) and root.get_visible_rect().has_point(end) and not builder.over_controls(start) and not builder.over_controls(end),
		"Both ends of the intended stroke are exposed on the cutaway: %s to %s" % [first,last]): return {}
	pointer(start)
	mouse(start,true)
	pointer(end,true)
	return builder.preview.duplicate()

func palette(group: String, kind: String) -> bool:
	var builder = station.construction
	if not check(builder.group_buttons[group].is_visible_in_tree(),"The "+group+" tool group is accessible"): return false
	press(builder.group_buttons[group])
	await process_frame
	if not await reveal(builder.buttons[kind]): return false
	press(builder.buttons[kind])
	await process_frame
	return check(builder.tool==kind,"A physical palette click arms "+kind)

func check_desk() -> bool:
	var b = station.construction
	var controls: Array[Control] = [b.inspect_button,b.group_buttons.Structure,b.group_buttons.Tenants,b.group_buttons.Transport,
		b.group_buttons.Remove,station.manage_button,station.map_button,station.treasury,station.calendar,station.population,station.open_button]
	var visible := root.get_visible_rect().grow(1)
	var seen: Array[Control] = []
	for control in controls:
		var area := control.get_global_rect()
		if not check(control.is_visible_in_tree() and area.has_area() and visible.encloses(area),
			"The full "+str(control.name)+" fits inside the viewport"): return false
		for earlier in seen:
			if not check(not area.intersects(earlier.get_global_rect()),"%s and %s have separate visible areas" % [control.name,earlier.name]): return false
		seen.append(control)
	return check(not station.dock.visible and not station.overview.visible and not station.treasury.text.is_empty() and not station.calendar.text.is_empty() and not station.population.text.is_empty(),
		"The vacant lot starts with the cutaway, construction, budget, population and calendar visible")

func construction() -> bool:
	await scene()
	if not check("overview" in station and "group_buttons" in station.construction,"The playable project contains the tower desk"): return false
	if not check_desk(): return false
	var b = station.construction
	var h = station.house
	var cash: int = h.cash
	if not await palette("Structure","Lobby"): return false
	var lobby := begin_stroke(Vector2i(-4,0),Vector2i(7,0))
	if not check(lobby.get("ok",false) and h.cash==cash,"Dragging the street entrance quotes actual frontage before spending"): return false
	mouse(world(7,0),false)
	if not check(h.rooms[0]=="Lobby" and h.layout.left[0]==-4 and h.layout.right[0]==8 and h.cash==cash-int(lobby.cost),"Release buys the exact twelve-tile entrance at its preview price"): return false
	key(KEY_HOME)
	station.board.camera_step(2)
	if not await palette("Tenants","Office"): return false
	cash = h.cash
	var first := begin_stroke(Vector2i(-4,1),Vector2i(-1,1))
	if not check(first.get("ok",false) and first.get("count",0)==1 and first.get("deck_tiles",0)==4 and first.get("tenant_cost",0)==3200 and
		first.get("storey_cost",0)==100 and first.get("deck_cost",0)==700 and first.cost==3900 and h.cash==cash,
		"One office quotes its exact fit-out, four supporting tiles and the new storey fee"): return false
	await capture("construction-quote")
	mouse(world(-1,1),false)
	if not check(h.floors_built==2 and h.layout.left[1]==-4 and h.layout.right[1]==0 and h.cash==cash-3900 and h.rooms[h.layout.anchor(1,-4)]=="Office",
		"The combined purchase produces a real room and its deck"): return false
	cash = h.cash
	var row := begin_stroke(Vector2i(0,1),Vector2i(4,1))
	if not check(row.get("ok",false) and row.get("count",0)==2 and row.get("deck_tiles",0)==8 and row.get("deck_cost",0)==1200 and row.cost==7600 and h.cash==cash,
		"A repeat drag quotes two offices, eight deck tiles and one combined price"): return false
	key(KEY_ESCAPE)
	mouse(world(4,1),false)
	if not check(h.cash==cash and h.layout.right[1]==0 and not b.dragging,"Escape cancels the whole in-progress purchase"): return false
	if not await palette("Tenants","Office"): return false
	row = begin_stroke(Vector2i(0,1),Vector2i(4,1))
	if not check(row.get("ok",false),"The canceled office run can be redrawn"): return false
	mouse(world(4,1),false)
	if not check(h.cash==cash-7600 and h.layout.right[1]==8 and h.layout.room_at(h,1,0)!=h.layout.room_at(h,1,4),"Dragging creates two individually selectable tenants and charges just once"): return false
	press(b.undo_button)
	await process_frame
	h = station.house
	if not check(h.cash==cash and h.layout.right[1]==0 and h.layout.room_at(h,1,0)==-1,"A physical Undo restores both the original deck and the budget"): return false
	if not await palette("Tenants","Office"): return false
	var bad := begin_stroke(Vector2i(-1,2),Vector2i(0,2))
	if not check(not bad.is_empty() and not bad.ok and not bad.reason.is_empty(),"A partially unsupported top floor explains its rejection"): return false
	mouse(world(0,2),false)
	if not check(h.cash==cash and h.floors_built==2,"The failed top-floor stroke leaves the tower intact"): return false
	press(b.inspect_button)
	await process_frame
	click_at(world(-3,1))
	await process_frame
	return check(b.tool.is_empty() and station.dock.visible and station.selected==h.layout.anchor(1,-4) and station.unit_name.text.contains("Office"),
		"The persistent inspection tool directly opens the tenant just built")

func rush_site() -> bool:
	await scene()
	if not check(station.rush_scenario_button.is_visible_in_tree(),"The vacant lot offers a Rush hour career"): return false
	press(station.rush_scenario_button)
	await process_frame
	var picker = station.site_picker
	if not check(picker.visible and picker.mode_id()=="rush_hour","The Rush hour shortcut opens the correct confirmed site"): return false
	press(picker.get_ok_button())
	await process_frame
	var h = station.house
	office = h.layout.anchor(4,-4)
	if not check(not picker.visible and h.rooms[office]=="Office" and h.layout.address(office)=="05A" and not h.stops[4],
		"The furnished career opens on the office with a transfer commute"): return false
	press(station.save_button)
	if not check(FileAccess.file_exists(station.slot_file()),"Save this morning before changing its lift service"): return false
	return true

func map_room() -> bool:
	var map = station.overview
	if not map.visible: press(station.map_button)
	await process_frame
	if not check(map.visible and map.canvas.is_visible_in_tree() and root.get_visible_rect().grow(1).encloses(map.get_global_rect()),
		"The full tower map fits on screen and receives pointer input"): return false
	if not await choose(map.selector,1): return false
	var canvas = map.canvas
	var destination: Vector2 = canvas.get_global_transform()*canvas.map_point(-2.5,4.5)
	var lower: Vector2 = canvas.get_global_transform()*canvas.map_point(-2.5,0.5)
	var before_cash: int = station.house.cash
	var before_unit: int = station.selected
	var from_focus: Vector2 = station.board.goal_focus
	pointer(destination)
	mouse(destination,true)
	pointer(lower,true)
	mouse(lower,false)
	if not check(station.selected==before_unit and station.board.goal_focus.distance_to(from_focus)>1.0 and station.house.cash==before_cash,
		"A map drag moves the camera without buying a tile or changing the selected room"): return false
	click_at(destination)
	await process_frame
	station.board.camera_step(2)
	if not check(station.selected==office and station.house.cash==before_cash and station.construction.tool.is_empty() and
		absf(station.board.focus.y-4.5*station.board.H)<station.board.H,
		"Clicking the F05 office in the map selects the real footprint and focuses its floor"): return false
	if not map.visible:
		press(station.map_button)
		await process_frame
	if not await choose(map.selector,4): return false
	return check(map.overlay.is_visible_in_tree() and map.overlay.mouse_filter==Control.MOUSE_FILTER_IGNORE,
		"The active wait overlay leaves normal cutaway hit-testing available")

func room_and_traveler() -> int:
	if not await tab("Bay"): return -1
	var occupants = station.find_child("Occupants",true,false) as OptionButton
	var follow = station.find_child("FollowOccupant",true,false) as Button
	if not check(occupants!=null and follow!=null and occupants.item_count>0,"The inspected office exposes its real occupant roster"): return -1
	if not await reveal(occupants): return -1
	var h = station.house
	var roster = h.tenant_query.occupants(h,office)
	if not check(roster.size()>0,"The selected office has an active employed traveler"): return -1
	var index := mini(1,occupants.item_count-1)
	if not await choose(occupants,index): return -1
	var traveler: int = occupants.get_selected_id()
	if not check(roster.has(traveler),"The selected roster entry is a person assigned to this room"): return -1
	if not await reveal(follow): return -1
	press(follow)
	await process_frame
	if not check(station.board.watched_person==traveler and station.traveler_details.text.contains("%03d" % [traveler+1]),
		"Follow opens the actual selected person's journey and retains their identity"): return -1
	for frame in 28: station._process(1.0/30.0)
	var board = station.board
	if not check(station.followed_person==traveler and board.visible_people.has(traveler) and board.goal_focus.y<board.H,
		"Follow leaves the fifth-floor office and frames its actual commuter in the street-level queue"): return -1
	var pixel: Vector2 = board.camera.unproject_position(board.visible_people[traveler])
	if not check(root.get_visible_rect().has_point(pixel) and not station.construction.over_controls(pixel),
		"The followed person's rendered figure is inside the exposed cutaway"): return -1
	return traveler

func resume_commuter(person_id: int) -> bool:
	var h = station.house
	var tick: int = h.elapsed_ticks
	var record: Dictionary = h.tenant_query.person(h,person_id)
	var saved: Dictionary = station.saved_view()
	if not await choose(station.slot,1): return false
	press(station.save_button)
	if not check(FileAccess.file_exists(station.slot_file()),"Save a second slot during the live, paused commuter queue"): return false
	press(station.map_button)
	press(station.open_button)
	station._process(.25)
	if not check(h.elapsed_ticks>tick and not station.overview.visible,"Clock time and the tower map have changed since the saved inspection"): return false
	press(station.load_button)
	await process_frame
	var restored = station.house
	if not check(restored!=h and station.paused and restored.elapsed_ticks==tick and restored.tenant_query.person(restored,person_id)==record,
		"Loading restores the selected worker's exact tick, queue position, age, trip and stress"): return false
	if not check(station.board.watched_person==person_id and station.followed_person==person_id and station.dock.visible and station.overview.visible and station.overview.get_mode()==4 and
		station.inspector_tabs.current_tab==saved.tab and station.speed==8 and station.board.focus.distance_to(Vector2(saved.x,saved.y))<0.01,
		"The saved viewport, open wait map, drawer, speed and followed person return together"): return false
	key(KEY_HOME)
	station._process(0.4)
	if not check(station.followed_person==-1 and station.board.watched_person==person_id and station.traveler_details.text.contains("%03d" % [person_id+1]),
		"Manual camera framing releases tracking while keeping the person's journey open"): return false
	return await choose(station.slot,0)

func morning(branch: String) -> Dictionary:
	var h = station.house
	press(station.open_button)
	if not check(h.phase==0,"The desk opens the next operating day"): return {}
	key(KEY_8)
	if not check(station.speed==8,"The speed shortcut advances the live clock eight times faster"): return {}
	var peak := 0
	var followed := -1
	var observed_queue := false
	var rides: Array[int] = []
	var street_peak := 0
	var street_person_seconds := 0
	var initial_roster: Array = h.tenant_query.occupants(h,office)
	if not check(initial_roster.size()>1,"The scenario schedules multiple real office workers"): return {}
	var target: int = initial_roster[1]
	for step in 730:
		if h.phase!=0: break
		station._process(1.0/(station.TICKS_PER_SECOND*station.speed))
		if not h.cohort_started: continue
		var waiting: int = h.sim.counts[h.sim.QUEUED]
		peak = maxi(peak,waiting)
		var street_count := 0
		for queue_key: int in h.sim.open_queues[0]:
			var queue = h.sim.queues[queue_key]
			street_count += queue.ids.size()-queue.head
		street_peak = maxi(street_peak,street_count)
		street_person_seconds += street_count
		var person_now: Dictionary = h.tenant_query.person(h,target)
		if followed<0 and person_now.queue_position>0 and person_now.queue_s>0:
			press(station.open_button)
			if not check(station.paused,"Pause suspends the clock during a live queue"): return {}
			var tick: int = h.elapsed_ticks
			station._process(0.5)
			if not check(h.elapsed_ticks==tick,"A held clock preserves the precise queue tick"): return {}
			var map = station.overview
			await create_timer(0.55,true,false,true).timeout
			for entry: Vector2i in map.data.waiting:
				if map.data.waiting[entry].x>0: observed_queue=true
			if not check(observed_queue,"The wait map identifies an actual active elevator queue"): return {}
			followed = await room_and_traveler()
			if not check(followed==target and station.traveler_details.text.contains("Waiting"),"The selected commuter is genuinely waiting for the street car"): return {}
			await capture(branch+"-commute")
			if branch=="transfer":
				if not await resume_commuter(followed): return {}
				h = station.house
			press(station.open_button)
			if not check(not station.paused,"Resume continues the same traveler and journey"): return {}
		if followed>=0:
			for id in h.trips.size():
				if h.trips[id][0]==followed and h.sim.state[id]==h.sim.RIDING and not rides.has(h.sim.bank_for[id]):
					rides.append(h.sim.bank_for[id])
	if not check(h.phase==1 and observed_queue and followed>=0 and h.current_unit[followed]==office,
		"The inspected traveler finishes their commute in Office 05A"): return {}
	var roster = h.tenant_query.occupants(h,office)
	var total_wait := 0
	var arrived := 0
	var waits := {}
	for person: int in roster:
		var details: Dictionary = h.tenant_query.person(h,person)
		total_wait += int(details.wait_s)
		waits[str(person)] = details.wait_s
		if h.current_unit[person]==office: arrived+=1
	if not check(total_wait>0 and arrived==roster.size() and not rides.is_empty(),"Real arrivals and per-person waiting times are recorded for the room"): return {}
	return {"office_wait_s":total_wait,"arrivals":arrived,"peak_queue":peak,"street_peak":street_peak,"street_person_s":street_person_seconds,
		"followed":followed,"person_wait_s":waits[str(followed)],"distinct_banks":rides.size(),"worker_waits":waits}

func accounts() -> bool:
	var h = station.house
	var cash: int = h.cash
	for period in 18:
		if h.phase<0: break
		press(station.next_button)
		if not check(station.skip_phase>=0,"Advance to the next operating period"): return false
		for frame in 240:
			if station.skip_phase<0: break
			station._process(0.016)
	if not check(h.phase<0 and h.day==2 and h.receipt.has("net") and h.cash==cash+h.receipt.net,"The entire rush-hour day closes once with an operating statement that reconciles to the treasury"): return false
	if not await tab("Accounts"): return false
	var values: PackedStringArray = station.statement_values.text.split("\n")
	var names: PackedStringArray = station.statement_names.text.split("\n")
	if not check(names.size()==values.size() and names[-1]=="Net income" and values[-1]==station.money(h.receipt.net),
		"The published operating result appears in the actual Accounts drawer"): return false
	var evaluation: Dictionary = h.tenant_query.evaluation(h,office)
	if not check(evaluation.has("score") and not str(evaluation.get("reason","")).is_empty(),"The room retains an explained post-day evaluation"): return false
	observed.capacity["quality"] = evaluation.score
	observed.capacity["operating_net"] = h.receipt.net
	key(KEY_HOME)
	station._process(0.8)
	await capture("rush-hour-accounts")
	var map = station.overview
	if not map.visible:
		press(station.map_button)
		await process_frame
	if not await choose(map.selector,1): return false
	var at: Vector2 = map.canvas.get_global_transform()*map.canvas.map_point(-2.5,4.5)
	click_at(at)
	await process_frame
	station._process(0.8)
	var assessment = station.find_child("RoomEvaluation",true,false) as Label
	if not check(station.selected==office and absf(station.board.focus.y-4.5*station.board.H)<0.1 and assessment.is_visible_in_tree() and assessment.text.contains("%d/100" % evaluation.score) and
		map.readout.text.contains("%d/100" % evaluation.score),"The room inspector and map display the same service evaluation for the completed day"): return false
	await capture("office-evaluation")
	if not await reveal(station.price) or not await choose(station.price,2): return false
	if not await choose(map.selector,2): return false
	pointer(at)
	await process_frame
	var rate := roundi(float(h.ROOMS.Office[2])*h.RATE[2])
	return check(h.rent[office]==2 and map.readout.text.contains(station.money(rate)) and map.readout.text.contains(h.PRICES[2]),
		"The player changes a single office's planned rent and reads its new per-person price directly on the tower map")

func change_service(extra_car: bool) -> bool:
	press(station.load_button)
	await process_frame
	var h = station.house
	if not check(h.phase<0 and h.day==1 and not h.stops[4],"Load the same dawn and the same closed office stop for the comparison"): return false
	if not await map_room(): return false
	if not await tab("Transit"): return false
	if not await reveal(station.stop_button): return false
	var cash: int = h.cash
	press(station.stop_button)
	if not check(h.stops[4] and h.cash==cash-h.transport.STOP_COST,
		"A real management click buys direct street-lift service for the office"): return false
	if extra_car:
		if not await reveal(station.car_button): return false
		press(station.car_button)
		if not check(h.cars==2 and h.cash==cash-h.transport.STOP_COST-2700,"The extra $2,700 street car appears in the correct lift fleet and debits the construction budget"): return false
	return true

func play() -> bool:
	if not await construction(): return false
	if not await rush_site() or not await map_room(): return false
	for branch in ["transfer","direct","capacity"]:
		if branch!="transfer" and not await change_service(branch=="capacity"): return false
		observed[branch] = await morning(branch)
		if observed[branch].is_empty(): return false
	var baseline: Dictionary = observed.transfer
	var direct: Dictionary = observed.direct
	var capacity: Dictionary = observed.capacity
	if not check(baseline.followed==direct.followed and direct.followed==capacity.followed and baseline.arrivals==direct.arrivals and direct.arrivals==capacity.arrivals and
		baseline.distinct_banks==2 and direct.distinct_banks==1 and capacity.distinct_banks==1,
		"The same commuters reach the office. The direct stop removes a physical transfer in both fleet sizes."): return false
	if not check(direct.office_wait_s>baseline.office_wait_s and capacity.office_wait_s<baseline.office_wait_s and capacity.street_peak<baseline.street_peak and capacity.street_person_s<direct.street_person_s,
		"The direct stop alone attracts more queue time to the busy local service, while capacity reduces real waiting"): return false
	var benefit := 0
	for person_id: String in baseline.worker_waits:
		if capacity.worker_waits[person_id]<baseline.worker_waits[person_id]: benefit += 1
	observed["workers_with_shorter_wait"] = benefit
	if not check(benefit>baseline.arrivals/2,"Most Office 05A commuters spend less time in the queue after increasing service"): return false
	return await accounts()

func verify():
	if DisplayServer.get_name()=="headless":
		# The dummy display starts with a 64-pixel square. Give popup menus
		# the same usable desktop rectangle that a windowed player receives.
		root.size = Vector2i(1280,720)
	observed["window"] = [root.size.x,root.size.y]
	save_directory = OS.get_temp_dir().path_join("sloptower-desk-%d-%d" % [OS.get_process_id(),Time.get_ticks_usec()])
	if check(DirAccess.make_dir_recursive_absolute(save_directory)==OK,"Create an isolated tower save directory"):
		if capture_directory.is_empty() or check(DirAccess.make_dir_recursive_absolute(capture_directory)==OK,"Create the gameplay screenshot directory"):
			check(await play(),"Finish construction, map diagnosis, matched commutes and accounts")
	if is_instance_valid(station): station.queue_free()
	await process_frame
	await create_timer(0.4,true,false,true).timeout
	for filename in DirAccess.get_files_at(save_directory): DirAccess.remove_absolute(save_directory.path_join(filename))
	DirAccess.remove_absolute(save_directory)
	print(JSON.stringify({"passed":failures.is_empty(),"checks":checks,"failures":failures,"observed":observed}))
	quit(0 if failures.is_empty() else 1)
