extends SceneTree
## Run the Windows package headless with an isolated APPDATA and -- <output directory>.
## Seeds the normal Slot A and writes a portable copy and HUD coordinates for the native close probe.

const House = preload("res://career/station_house.gd")
const Saves = preload("res://career/saves.gd")
const CLIENT := Vector2i(1280, 720)

var station
var error_message := ""

func _initialize():
	run.call_deferred()

func expect(condition: bool, message: String) -> bool:
	if not condition and error_message.is_empty():
		error_message = message
	return condition

func normalized_center(control: Control) -> Array:
	var point := control.get_global_rect().get_center() / root.get_visible_rect().size
	return [point.x,point.y]

func build_exchange():
	var house := House.new("interchange")
	house.set_mode("transit_exchange")
	house.creative = true
	var work := [
		["Access passage",Vector2i(-2,-1),Vector2i(-2,-1)],
		["Excavate",Vector2i(-6,-2),Vector2i(5,-2)],
		["Access passage",Vector2i(0,-2),Vector2i(0,-2)],
		["Excavate",Vector2i(-3,-3),Vector2i(2,-3)],
		["Access passage",Vector2i(-1,-3),Vector2i(-1,-3)]]
	for piece: Array in work:
		var outcome: Dictionary = house.layout.apply(house,piece[0],piece[1],piece[2])
		if not expect(outcome.get("ok",false),"Could not place %s at %s, %s" % [piece[0],piece[1],outcome]): return null
	if not expect(house.start_day(),"The three connected underground levels must open for business"): return null
	for tick in 9:
		house.tick()
	return house

func occupied_state(house) -> Dictionary:
	if not expect(house != null and house.day==1 and house.phase==0 and house.clock_minute==378 and house.elapsed_ticks==9,
		"Expected the operating first day at 06:18, exactly nine ticks after opening"): return {}
	var basement = house.substructure
	if not expect(basement.deepest()==3 and basement.connected(1) and basement.connected(2) and basement.connected(3),
		"The tower must have three reachable basement levels"): return {}
	var decks := []
	for d in range(1,4):
		decks.append([basement.left[d],basement.right[d]])
	if not expect(decks==[[-8,8],[-6,6],[-3,3]],"The full-width B1 and narrower B2/B3 excavation must survive replay"): return {}
	var office_occupants := 0
	for floor_index in house.floors_built:
		for unit: int in house.layout.units_on(floor_index):
			if house.rooms[unit]=="Office": office_occupants+=house.occupancy[unit]
	var garage: Dictionary = basement.facility_at(1,-7)
	var platform: Dictionary = basement.facility_at(1,1)
	if not expect(garage.get("kind")=="Parking garage" and platform.get("kind")=="Transit platform" and office_occupants>0,
		"The model must contain a garage, rail platform and occupied upstairs offices"): return {}
	var garage_status: Dictionary = house.concourse.facility_status(house,garage.id)
	var train: Dictionary = house.concourse.train_state(house,platform.id)
	var walkers: Array = house.concourse.underground_people(house)
	var rail_walker := false
	var garage_walker := false
	for person: Dictionary in walkers:
		if not expect(person.person>=0 and person.person<house.home.size() and person.floor<0 and person.fee==0,
			"Every below-grade passenger must be a real, unpaid traveler"): return {}
		rail_walker = rail_walker or person.facility==platform.id
		garage_walker = garage_walker or person.facility==garage.id
	if not expect(house.home.size()==55 and garage_status.parked==3 and walkers.size()==9 and train.present and train.doors>0 and rail_walker and garage_walker,
		"Expected 55 people, three parked cars, nine underground travelers and an open train at the platform"): return {}
	return {"basement":basement.snapshot(),"walkers":walkers,"garage":garage.id,"garage_status":garage_status,
		"train":train,"office_occupants":office_occupants,"people":house.home.size(),"clock_minute":house.clock_minute,"elapsed_ticks":house.elapsed_ticks}

func prepare_slot(directory: String) -> bool:
	root.size = CLIENT
	station = load("res://career/station.tscn").instantiate()
	root.add_child(station)
	station.set_process(false)
	for frame in 3: await process_frame
	if not expect(station.slot.selected==0 and station.slot_file()=="user://saves/tower-a.json","The start screen must select normal Slot A"): return false
	if not expect(root.size==CLIENT and is_equal_approx(root.get_visible_rect().size.aspect(),16.0/9.0),
		"Expected a 16:9, 1280x720 client when measuring the release HUD"): return false
	var buttons := {"load":normalized_center(station.load_button),"save":normalized_center(station.save_button)}
	var house = build_exchange()
	var expected := occupied_state(house)
	if expected.is_empty(): return false
	station.replace_house(house,true)
	station.paused = true
	station.inspect_basement(-1,-7)
	station.focus_camera()
	station.board.camera_step(2.0)
	if not station.overview.is_open(): station.overview.toggle_map()
	station.overview.set_mode(station.overview.data.CONCOURSE)
	station.refresh()
	for frame in 2: await process_frame
	var view: Dictionary = station.saved_view()
	var portable := directory.path_join("mixed-occupied.json")
	var slot := ProjectSettings.globalize_path(station.slot_file())
	if not expect(Saves.write_slot(house,portable,view),"Could not create the portable checkpoint"): return false
	var digest := FileAccess.get_sha256(portable)
	if FileAccess.file_exists(slot) and FileAccess.get_sha256(slot)!=digest:
		return expect(false,"Slot A already contains a different save; run this fixture with fresh isolated APPDATA")
	if not FileAccess.file_exists(slot):
		if not expect(DirAccess.make_dir_recursive_absolute(slot.get_base_dir())==OK and DirAccess.copy_absolute(portable,slot)==OK,
			"Could not seed the packaged game's default Slot A"): return false
	if not expect(not digest.is_empty() and FileAccess.get_sha256(slot)==digest,"The startup slot and portable checkpoint must be byte-identical"): return false
	var raw = JSON.parse_string(FileAccess.get_file_as_string(slot))
	if not expect(raw is Dictionary and raw.get("schema")==6 and raw.get("elapsed_ticks")==9 and raw.get("dawn") is Dictionary and
		raw.dawn.get("basement") is Dictionary and raw.dawn.basement.get("decks",[]).size()==3 and raw.get("checksum")==Saves.replay_checksum(raw),
		"The primary slot must contain the schema-six dawn, three physical decks and valid replay checksum"): return false
	var replay = Saves.read_one(slot)
	if not expect(occupied_state(replay)==expected,"An independent replay changed a traveler, car, office, train or basement"): return false
	station.load_tower()
	if not expect(station.house!=house and station.paused and occupied_state(station.house)==expected and station.selected_basement==Vector2i(-7,-1) and
		station.dock.visible and station.overview.is_open() and station.overview.get_mode()==station.overview.data.CONCOURSE,
		"The shipping Load action must restore the occupied garage, paused time and open concourse map"): return false
	var report := {"depth":3,"people":expected.people,"parked":expected.garage_status.parked,"underground_people":expected.walkers.size(),
		"garage":expected.garage,"day":house.day,"clock_minute":expected.clock_minute,"elapsed_ticks":expected.elapsed_ticks,"map_mode":view.map_mode,
		"map_open":view.map_open,"office_occupants":expected.office_occupants,"train_doors":expected.train.doors,
		"buttons":buttons,"logical_size":str(root.get_visible_rect().size),"client_size":str(root.size),"checksum":raw.checksum,
		"slot":"user://saves/tower-a.json","sha256":digest}
	var output := FileAccess.open(directory.path_join("mixed-inputs.json"),FileAccess.WRITE)
	if not expect(output!=null,"Could not write the native input report"): return false
	output.store_line(JSON.stringify(report,"\t"))
	output.close()
	print(JSON.stringify(report))
	return true

func run():
	var args := OS.get_cmdline_user_args()
	var ok := false
	if expect(args.size()==1 and args[0].is_absolute_path(),"Pass one absolute output directory after --"):
		if expect(DirAccess.make_dir_recursive_absolute(args[0])==OK,"Could not open the fixture output directory"):
			ok = await prepare_slot(args[0])
	if is_instance_valid(station): station.queue_free()
	for frame in 3: await process_frame
	if not ok: printerr(error_message)
	quit(0 if ok else 1)
