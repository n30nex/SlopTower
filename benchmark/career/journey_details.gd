extends RefCounted

static func unit_name(house, unit: int) -> String:
	if unit <= 0: return "Street lobby"
	if unit >= house.rooms.size(): return "Station"
	return "%s %02d%s" % [house.rooms[unit],unit/2+1,"A" if unit%2==0 else "B"]

static func next_person(house, after_id := -1) -> int:
	if house.phase < 0 or not house.cohort_started or house.trips.is_empty(): return -1
	var sim = house.sim
	var order: Array[int] = []
	for wanted in [sim.QUEUED,sim.RIDING,sim.ESCALATOR,sim.STAIRS,sim.WALK_IN,sim.WALK_OUT,sim.DONE,sim.UNREACHABLE]:
		for id in house.trips.size():
			if sim.state[id] == wanted: order.append(house.trips[id][0])
	if order.is_empty(): return -1
	return order[(order.find(after_id)+1)%order.size()]

static func describe(house, person_id: int) -> String:
	if person_id < 0: return "Select a traveler during the day to inspect their journey."
	if house.phase < 0 or person_id >= house.current_unit.size(): return "The operating day has ended."
	var who := "%s %03d" % [house.person_role(person_id),person_id+1]
	if house.cohort_started:
		for id in house.trips.size():
			var trip: Array = house.trips[id]
			if trip[0] != person_id: continue
			var sim = house.sim
			var state: int = sim.state[id]
			var wait: int = sim.wait_seconds[id]
			var where: String = ["Scheduled","Walking in","Waiting","In lift","On stairs","Walking out","Arrived","No route","On escalator"][state]
			if state == sim.QUEUED:
				wait += sim.now-sim.state_since[id]
				where = "Waiting on %02d" % (sim.ride_from[id]+1)
			var route := "Queue time %d s" % wait
			if sim.access[id] == sim.STEP_FREE_ROUTE: route += " · Step-free route"
			if state == sim.ESCALATOR: route += " · %d s on escalator" % (sim.now-sim.state_since[id])
			if sim.ride_to[id] != sim.destination[id]:
				route += " · change on %02d" % (sim.ride_to[id]+1)
			elif sim.ride_from[id] != sim.origin[id]:
				route += " · changed on %02d" % (sim.ride_from[id]+1)
			return "%s · %s\n%s → %s\n%s" % [who,where,unit_name(house,trip[1]),unit_name(house,trip[2]),route]
	return "%s · %s" % [who,unit_name(house,house.current_unit[person_id])]
