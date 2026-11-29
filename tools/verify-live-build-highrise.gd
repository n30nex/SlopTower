extends SceneTree
## Add a tenant on the 220th floor while people are already queued and riding.
const House = preload("res://career/station_house.gd")
const Saves = preload("res://career/saves.gd")

var failures: Array[String] = []
var observed := {}
var checks := 0

func _initialize():
	run.call_deferred()

func check(ok: bool, detail: String) -> bool:
	checks += 1
	if not ok: failures.append(detail)
	return ok

func service_state(h) -> Array:
	return [h.day,h.clock_minute,h.phase,h.elapsed_ticks,h.cash,h.sim.now,
		h.sim.state.duplicate(),h.sim.state_since.duplicate(),h.current_unit.duplicate()]

func exercise():
	var h := House.new()
	h.set_mode("example")
	var roof := Vector2i(-4,h.LEVELS-1)
	var room: int = h.layout.anchor(roof.y,roof.x)
	if not check(h.floors_built==220 and h.rooms[room]=="Office" and h.demolish(room) and h.start_day(),"Open the real 220-floor example with a vacant roof bay"): return
	for tick in 720:
		if h.sim.state.count(h.sim.RIDING)>0 and h.sim.state.count(h.sim.QUEUED)>0: break
		if h.phase<0: break
		h.tick()
	var riding: int = h.sim.state.count(h.sim.RIDING)
	var waiting: int = h.sim.state.count(h.sim.QUEUED)
	if not check(h.phase>=0 and riding>0 and waiting>0,"Catch a real upper-tower service interval with passengers riding and waiting"): return
	var before := service_state(h)
	var money_before := h.cash
	var quote: Dictionary = h.layout.quote(h,"Office",roof,roof)
	if not check(quote.ok and quote.cost>0 and h.layout.apply(h,"Office",roof,roof).ok,"Fit an office on the highest legal floor through the ordinary placement API"): return
	check(h.floors_built==220 and h.rooms[room]=="Office" and h.opening_tomorrow.has(room) and h.occupancy[room]==0,"Floor 220 has its fitting-out office and no same-day workforce")
	check(service_state(h)==before and h.cash==money_before,"A Creative purchase preserves every active passenger state, its current vehicle tick and the treasury")
	var too_high := Vector2i(roof.x,h.LEVELS)
	check(not h.layout.apply(h,"Floor",too_high,too_high).ok and h.live_build_events.size()==1,"The out-of-permit stroke leaves the recorded purchases and skyline height intact")
	var stored := JSON.stringify(Saves.snapshot(h))
	var replay = Saves.restore(JSON.parse_string(stored))
	if not check(replay!=null and replay.opening_tomorrow.has(room),"Load the operating roof construction from an ordinary shareable save"): return
	check(service_state(replay)==service_state(h) and replay.occupancy[room]==0,"The loaded roof preserves the same money, queued travelers, seated riders and fitting-out state")
	observed={"floors":h.floors_built,"roof_floor":roof.y+1,"roster":h.home.size(),"waiting_at_placement":waiting,
		"riding_at_placement":riding,"minute":h.clock_minute,"quoted":quote.cost,"capital_charged":money_before-h.cash,"save_bytes":stored.to_utf8_buffer().size()}
	for tick in 2200:
		if h.phase<0 or replay.phase<0: break
		h.tick()
		replay.tick()
	if not check(h.phase<0 and replay.phase<0 and h.receipt==replay.receipt,"Both 220-floor runs reach dawn with the same full operating accounts"): return
	check(h.occupancy[room]>0 and replay.occupancy[room]==h.occupancy[room] and not h.opening_tomorrow.has(room),"The rooftop credits its first occupants only when it opens")
	check(JSON.stringify(Saves.snapshot(h))==JSON.stringify(Saves.snapshot(replay)),"The settled upper-floor state is identical to uninterrupted play")
	if check(h.start_day(),"Open the rooftop office's first service day"):
		var members: int = h.home.count(room)
		check(members>0,"Actual office workers join the new day with their home assignment on floor 220")
		observed["rooftop_workers"]=members

func run():
	exercise()
	print(JSON.stringify({"passed":failures.is_empty(),"checks":checks,"failures":failures,"observed":observed}))
	quit(0 if failures.is_empty() else 1)
