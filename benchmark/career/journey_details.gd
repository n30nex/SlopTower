extends RefCounted

static func unit_name(house, unit: int) -> String:
	if unit <= 0: return "Street lobby"
	if unit >= house.rooms.size(): return "Station"
	return "%s %s" % [house.rooms[unit],house.layout.address(unit)]

static func time_of_day(minute: int) -> String:
	return "%02d:%02d" % [minute/60,posmod(minute,60)]

static func city_review(house, visit: Dictionary) -> String:
	var lines := PackedStringArray()
	var room := "%s %s" % [visit.target_kind,house.layout.address(int(visit.target))]
	lines.append("%s · %s" % [visit.inspector,room])
	if not str(visit.reason).is_empty(): lines.append(str(visit.reason))
	var measures := PackedStringArray()
	if int(visit.visited_at)>=0:
		measures.append("Room "+time_of_day(int(visit.visited_at)))
	if int(visit.returned_at)>=0:
		measures.append("Lobby "+time_of_day(int(visit.returned_at)))
	if int(visit.score)>=0: measures.append("Service %d/100" % int(visit.score))
	if int(visit.person)>=0 or str(visit.state) in ["passed","denied"]:
		measures.append("%d s lift wait" % int(visit.wait_s))
	if not measures.is_empty(): lines.append(" · ".join(measures))
	return "\n".join(lines)

static func next_person(house, after_id := -1) -> int:
	if house.phase < 0 or not house.cohort_started or house.trips.is_empty(): return -1
	var sim = house.sim
	var order: Array[int] = []
	for wanted in [sim.QUEUED,sim.RIDING,sim.ESCALATOR,sim.STAIRS,sim.WALK_IN,sim.WALK_OUT,sim.DONE,sim.UNREACHABLE]:
		for id in house.trips.size():
			if sim.state[id] == wanted: order.append(house.trips[id][0])
	if order.is_empty(): return -1
	return order[(order.find(after_id)+1)%order.size()]

static func named_bank(sim, bank: int) -> String:
	return sim.bank_name(bank)+" (staff only)" if sim.bank_staff_only(bank) else sim.bank_name(bank)

static func lift_leg(sim, id: int) -> String:
	var bank: int = sim.bank_for[id]
	if bank < 0: return ""
	var state: int = sim.state[id]
	var previous: int = sim.transfer_from_bank[id]
	if state == sim.WALK_IN and previous >= 0:
		return "%s → %s · %d s crossing" % [named_bank(sim,previous),named_bank(sim,bank),sim.crossing_seconds(id)]
	if state == sim.WALK_OUT and sim.arrival_mode[id] == sim.RIDING:
		return "%s · exited on F%02d" % [named_bank(sim,bank),sim.destination[id]+1]
	var approaching: bool = state==sim.WALK_IN and sim.approach_mode(id)==sim.RIDING and sim.origin[id]!=sim.destination[id]
	if not approaching and state not in [sim.QUEUED,sim.RIDING]: return ""
	var floor_number: int = sim.ride_to[id]+1
	var stop := "transfer on F%02d" % floor_number if sim.ride_to[id]!=sim.destination[id] else "to F%02d" % floor_number
	return "%s · %s" % [named_bank(sim,bank),stop]

static func describe(house, person_id: int) -> String:
	if person_id < 0: return "Select a traveler during the day to inspect their journey."
	if house.phase < 0 or person_id >= house.current_unit.size(): return "The operating day has ended."
	var who := "%s %03d" % [house.person_role(person_id),person_id+1]
	var assignment := ""
	if house.civic.person==person_id:
		assignment = "\n"+city_review(house,house.civic.status(house))
	if house.concourse.by_person.has(person_id):
		assignment = "\n"+house.concourse.journey_note(house,person_id)
		if not house.concourse.on_surface(person_id): return who+assignment
	if house.maintenance.by_person.has(person_id):
		var unit: int = house.maintenance.by_person[person_id]
		assignment = "\nWork order %s   ·   %s" % [house.layout.address(unit),house.maintenance.status(house,unit)]
	var record: Dictionary = house.tenant_query.person(house,person_id)
	if record.is_empty(): return who+assignment
	var shift := "\nShift · %d s queued · %d missed · %s stress %d/100" % [
		record.wait_s,record.missed,house.tenant_query.stress_name(record.stress),record.stress]
	var id: int = record.active_trip
	if id<0:
		var previous: Array = house.tenant_query.history[person_id]
		var last_trip := ""
		if not previous.is_empty():
			var last: Vector4i = previous.back()
			var outcome := "no route" if last.w<0 else "%d s queued" % last.z
			if last.w>1: outcome += " · %d lifts" % last.w
			last_trip = "\nLast trip · %s → %s · %s" % [unit_name(house,last.x),unit_name(house,last.y),outcome]
		return "%s · %s%s%s%s" % [who,unit_name(house,house.current_unit[person_id]),last_trip,assignment,shift]
	var trip: Array = house.trips[id]
	var sim = house.sim
	var state: int = sim.state[id]
	var wait: int = sim.wait_seconds[id]+record.queue_s
	var where: String = ["Scheduled","Walking in","Waiting","In lift","On stairs","Walking out","Arrived","No route","On escalator"][state]
	if state == sim.QUEUED:
		where = "Waiting on F%02d · %d of %d in queue" % [sim.ride_from[id]+1,record.queue_position,record.queue_size]
	elif state == sim.WALK_IN and sim.transfer_from_bank[id]>=0:
		where = "Changing lifts on F%02d" % (sim.ride_from[id]+1)
	var route := "Queue time %d s" % wait
	if sim.access[id] == sim.STEP_FREE_ROUTE: route += " · Step-free route"
	if state == sim.ESCALATOR: route += " · %d s on escalator" % (sim.now-sim.state_since[id])
	var lift := lift_leg(sim,id)
	if not lift.is_empty(): route = lift+"\n"+route
	return "%s · %s\n%s → %s\n%s%s%s" % [who,where,unit_name(house,trip[1]),unit_name(house,trip[2]),route,assignment,shift]
