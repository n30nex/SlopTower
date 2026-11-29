extends RefCounted
## Outside visitors use the basement and the same upstairs dispatcher as tenants.
const GARAGE := "Parking garage"
const PLATFORM := "Transit platform"
const PARKING_FEE := 24
const RAIL_FEE := 12
const SPACES := 6
const LAST_TRAIN := 22*60
const UNDERGROUND := ["inbound","blocked","outbound","platform"]
const SURFACE := ["lobby","upstairs","visiting","returning","stranded"]
const LEDGER_KEYS := ["concourse_arrivals","concourse_visits","concourse_returns","concourse_missed","parking_fees","rail_receipts","concourse_upkeep"]

var by_person := {}
var by_facility := {}
var costs := 0
var train_sound_events := 0
var garage_sound_events := 0
var last_train_cell := Vector2i.ZERO
var last_garage_cell := Vector2i.ZERO
var service_day := 0
var settled_ledger := {}

static func service_minute(h) -> int:
	return h.DAWN + 2*h.elapsed_ticks

static func first_train(h) -> int:
	return 384 if h.site_id=="waterfront" else 372

static func train_interval(h) -> int:
	return 40 if h.site_id=="waterfront" else 30

static func train_minute(h, wave: int) -> int:
	var first := first_train(h)
	if wave==0: return first
	return first + floori(float(h.DEPARTURES[1]-30-first)/train_interval(h))*train_interval(h)

static func demand(h, kind: String, wave: int) -> int:
	var harbour: bool = h.site_id=="waterfront"
	var weekend: bool = h.Sites.is_weekend(h.day)
	if kind==GARAGE:
		return ([4,2][wave] if harbour else [3,2][wave]) + int(weekend)
	if harbour: return [4,9][wave]+(2 if weekend else 0)
	return [8,4][wave]-(2 if weekend else 0)

static func empty_stats(kind: String) -> Dictionary:
	return {"kind":kind,"arrivals":0,"visits":0,"returns":0,"missed":0,"fees":0,"parked":0,
		"capacity":SPACES if kind==GARAGE else 0,"connected":false}

func prepare(h):
	by_person.clear()
	by_facility.clear()
	settled_ledger.clear()
	service_day = h.day
	costs = h.substructure.daily_upkeep()
	train_sound_events = 0
	garage_sound_events = 0
	last_train_cell = Vector2i.ZERO
	last_garage_cell = Vector2i.ZERO
	if costs==0: return
	var gates := {GARAGE:[],PLATFORM:[]}
	for facility: Dictionary in h.substructure.facilities:
		if not gates.has(facility.kind) or not facility.open: continue
		gates[facility.kind].append(facility)
		var stats := empty_stats(facility.kind)
		stats.connected = h.substructure.connected(facility.depth)
		by_facility[facility.id] = stats
	if gates[GARAGE].is_empty() and gates[PLATFORM].is_empty(): return
	var offices := []
	for unit: int in h.units_in_use():
		if h.layout.floor_of(unit)>0 and h.rooms[unit]=="Office" and h.occupancy[unit]>0: offices.append(unit)
	# District demand is shared across gates, so another garage adds spaces
	# without creating an extra district's worth of visitors.
	for wave in 2:
		for kind: String in [GARAGE,PLATFORM]:
			var choices: Array = gates[kind]
			if choices.is_empty(): continue
			for index in demand(h,kind,wave):
				var f: Dictionary = choices[posmod(index+wave+h.day-1,choices.size())]
				var destination: int = offices[posmod(index+wave+h.day-1,offices.size())] if not offices.is_empty() else 0
				var arrival := train_minute(h,wave)+(4 if kind==PLATFORM else 2*(index%5)-6)
				var id: int = h.home.size()
				var path: Array = h.substructure.route(f.id)
				var origin := Vector2i(f.column+int(f.width)/2,-int(f.depth))
				by_person[id] = {"person":id,"facility":f.id,"kind":kind,"facility_floor":-int(f.depth),"facility_column":f.column,
					"destination":destination,"wave":wave,"arrival":arrival,"state":"scheduled","since":arrival,
					"path":path,"origin":origin,"walk":walk_duration(path),"reached":false,"returned":false,
					"fee":0,"parked":false,"reason":""}
				h.home.append(destination)
				h.current_unit.append(0)

static func segment_minutes(a: Vector2i, b: Vector2i) -> int:
	return 2*absi(a.x-b.x)+4*absi(a.y-b.y)

static func walk_duration(path: Array) -> int:
	var duration := 0
	for i in range(1,path.size()): duration += segment_minutes(path[i-1],path[i])
	return maxi(4,duration)

func on_surface(id: int) -> bool:
	return not by_person.has(id) or by_person[id].state in SURFACE

func train_state(h, facility_id: int, subminute := 0.0) -> Dictionary:
	var f: Dictionary = h.substructure.facility(facility_id)
	var first := first_train(h)
	if f.is_empty() or f.kind!=PLATFORM or not f.open:
		return {"present":false,"doors":0.0,"progress":0.0,"next_minute":-1}
	var now: float = service_minute(h)+clampf(subminute,0.0,1.99999) if h.phase>=0 else h.DAWN
	var interval := train_interval(h)
	var previous := first+floori((now-first)/interval)*interval
	var since := now-previous
	var present: bool = previous>=first and previous<=LAST_TRAIN and since<=10 and now>=first
	var next := first if now<first else previous+interval
	var doors := clampf(minf((since-1)/2.0,(9-since)/2.0),0.0,1.0) if present else 0.0
	return {"present":present,"doors":doors,"progress":since/10.0 if present else 0.0,"next_minute":next if next<=LAST_TRAIN else -1}

func arrive(v: Dictionary, now: int):
	var stats: Dictionary = by_facility[v.facility]
	stats.arrivals += 1
	v.since = now
	if v.kind==GARAGE:
		if stats.parked>=SPACES:
			v.reason="Garage full"
			finish(v,false)
			return
		v.parked = true
		stats.parked += 1
		garage_sound_events += 1
		last_garage_cell = Vector2i(v.facility_column,v.facility_floor)
	if v.path.is_empty():
		v.state = "blocked"
		v.reason = "Street passage closed"
	else: v.state = "inbound"

func finish(v: Dictionary, success: bool):
	var stats: Dictionary = by_facility[v.facility]
	if v.parked:
		v.parked = false
		stats.parked -= 1
	if success:
		v.returned = true
		v.fee = PARKING_FEE if v.kind==GARAGE else RAIL_FEE
		v.state = "departed"
		stats.returns += 1
		stats.fees += v.fee
	else:
		v.state = "missed"
		stats.missed += 1

func advance(h):
	if by_facility.is_empty(): return
	var now := service_minute(h)
	var rail_doors := false
	for gate_id: int in by_facility:
		if by_facility[gate_id].kind!=PLATFORM: continue
		var train := train_state(h,gate_id)
		rail_doors = train.doors>0
		if train.present and is_zero_approx(train.progress):
			var gate: Dictionary = h.substructure.facility(gate_id)
			train_sound_events += 1
			last_train_cell = Vector2i(gate.column,-int(gate.depth))
	for id: int in by_person:
		var v: Dictionary = by_person[id]
		match v.state:
			"scheduled":
				if now>=v.arrival: arrive(v,now)
			"blocked":
				if now>=v.since+6: finish(v,false)
			"inbound":
				if now>=v.since+v.walk:
					v.since=now
					if v.destination==0:
						v.reason = "No occupied office upstairs"
						v.state = "outbound"
					else: v.state="lobby"
			"outbound":
				if now>=v.since+v.walk:
					if v.kind==PLATFORM:
						v.state="platform"
						v.since=now
					else: finish(v,v.reached)
			"platform":
				if rail_doors: finish(v,v.reached)
				elif now>LAST_TRAIN+10:
					v.reason="Last train departed"
					finish(v,false)

func target(h, id: int, source: int) -> int:
	var v: Dictionary = by_person[id]
	if v.state=="lobby" and h.phase>=v.wave and h.phase<=2:
		v.state = "upstairs"
		return v.destination
	if v.state=="visiting" and h.phase>=v.wave+2 and h.phase<=3:
		v.state = "returning"
		return 0
	return source

func complete(h, id: int, reached: bool):
	var v: Dictionary = by_person[id]
	v.since = service_minute(h)
	if v.state=="upstairs":
		if reached:
			v.reached = true
			v.state = "visiting"
			by_facility[v.facility].visits += 1
		else:
			v.reason="No public route upstairs"
			v.state = "outbound"
	elif v.state=="returning":
		if reached: v.state="outbound"
		else:
			v.reason="No public route back to the lobby"
			v.state="stranded"
			by_facility[v.facility].missed += 1

func close():
	for id: int in by_person:
		var v: Dictionary=by_person[id]
		if v.state=="stranded" and v.parked:
			v.parked=false
			by_facility[v.facility].parked-=1
		if v.state in ["departed","missed","stranded"]: continue
		v.reason = "Service day closed"
		finish(v,false)
	settled_ledger = ledger()

func ledger() -> Dictionary:
	if not settled_ledger.is_empty(): return settled_ledger.duplicate()
	if costs==0: return {}
	var totals := {"concourse_arrivals":0,"concourse_visits":0,"concourse_returns":0,"concourse_missed":0,
		"parking_fees":0,"rail_receipts":0,"concourse_upkeep":costs}
	for stats: Dictionary in by_facility.values():
		totals.concourse_arrivals += stats.arrivals
		totals.concourse_visits += stats.visits
		totals.concourse_returns += stats.returns
		totals.concourse_missed += stats.missed
		totals["parking_fees" if stats.kind==GARAGE else "rail_receipts"] += stats.fees
	return totals

func forget_facility(id: int):
	by_facility.erase(id)

func clear_history():
	by_facility.clear()
	by_person.clear()
	settled_ledger.clear()
	costs=0
	service_day=0

func snapshot_history(h) -> Dictionary:
	if h.phase>=0 or service_day!=h.day-1 or settled_ledger.is_empty(): return {}
	var rows := []
	for f: Dictionary in h.substructure.facilities:
		if not by_facility.has(f.id): continue
		var stats: Dictionary=by_facility[f.id]
		if stats.kind!=f.kind: continue
		rows.append([f.id,f.kind,stats.arrivals,stats.visits,stats.returns,stats.missed,stats.fees])
	return {"day":service_day,"gates":rows} if not rows.is_empty() else {}

func restore_history(h, data) -> bool:
	if not data is Dictionary: return false
	var statement := {}
	if h.receipt.has("concourse_arrivals"):
		for key: String in LEDGER_KEYS: statement[key]=h.receipt[key]
	var history_rows := {}
	if not data.is_empty():
		if statement.is_empty() or not h.substructure.integer(data.get("day"),h.day-1,h.day-1): return false
		var gates=data.get("gates")
		if not gates is Array or gates.is_empty() or gates.size()>h.substructure.facilities.size(): return false
		var sums := {"concourse_arrivals":0,"concourse_visits":0,"concourse_returns":0,"concourse_missed":0,"parking_fees":0,"rail_receipts":0}
		for row in gates:
			if not row is Array or row.size()!=7 or not row[1] in [GARAGE,PLATFORM]: return false
			if not h.substructure.integer(row[0],1,h.substructure.DEPTHS*(h.substructure.EAST-h.substructure.WEST)): return false
			var id:=int(row[0])
			var f: Dictionary=h.substructure.facility(id)
			if history_rows.has(id) or f.is_empty() or f.kind!=row[1]: return false
			for i in range(2,7):
				if not h.substructure.integer(row[i],0,2000000000): return false
			var stats:=empty_stats(f.kind)
			stats.arrivals=int(row[2])
			stats.visits=int(row[3])
			stats.returns=int(row[4])
			stats.missed=int(row[5])
			stats.fees=int(row[6])
			if stats.returns+stats.missed!=stats.arrivals or stats.visits>stats.arrivals or stats.returns>stats.visits: return false
			var fare: int = PARKING_FEE if f.kind==GARAGE else RAIL_FEE
			if stats.fees!=fare*int(stats.returns): return false
			sums.concourse_arrivals+=stats.arrivals
			sums.concourse_visits+=stats.visits
			sums.concourse_returns+=stats.returns
			sums.concourse_missed+=stats.missed
			sums["parking_fees" if f.kind==GARAGE else "rail_receipts"]+=stats.fees
			history_rows[id]=stats
		# An operator may have demolished a previous gate since the statement
		# closed. Surviving businesses must reconcile within the tower's totals.
		for key: String in sums:
			if sums[key]>statement[key]: return false
	by_facility=history_rows
	settled_ledger=statement
	service_day=h.day-1 if not statement.is_empty() else 0
	costs=statement.get("concourse_upkeep",0)
	return true

func facility_status(h, facility_id: int) -> Dictionary:
	var f: Dictionary = h.substructure.facility(facility_id)
	if f.is_empty(): return {}
	var result := empty_stats(f.kind)
	if by_facility.has(facility_id) and by_facility[facility_id].kind==f.kind: result=by_facility[facility_id].duplicate()
	result.connected = f.open and h.substructure.connected(f.depth)
	return result

func people_at(floor_index: int, column: int) -> Array[int]:
	var people: Array[int] = []
	for id: int in by_person:
		var v: Dictionary=by_person[id]
		if v.facility_floor==floor_index and v.facility_column==column and v.state in UNDERGROUND:
			people.append(id)
	return people

func person(h, id: int) -> Dictionary:
	if not by_person.has(id): return {}
	var v: Dictionary = by_person[id]
	var elapsed := maxi(0,service_minute(h)-int(v.since))
	var progress := clampf(float(elapsed)/int(v.walk),0,1) if v.state in ["inbound","outbound"] else 0.0
	var place := Vector2(v.origin)
	if v.state in ["inbound","outbound"] and v.path.size()>1:
		var step: float = (1.0-progress if v.state=="outbound" else progress)*int(v.walk)
		for i in range(1,v.path.size()):
			var duration := segment_minutes(v.path[i-1],v.path[i])
			place = Vector2(v.path[i])
			if step<=duration and duration>0:
				place = Vector2(v.path[i-1]).lerp(place,step/duration)
				break
			step -= duration
	elif on_surface(id):
		var unit: int = h.current_unit[id]
		place = Vector2(h.layout.center(unit)/h.Plan.TILE-.5,h.layout.floor_of(unit))
		var trip_id: int = h.tenant_query.active_trip(h,id)
		var sim = h.sim
		if trip_id>=0 and sim.state[trip_id] in [sim.QUEUED,sim.RIDING]:
			place = Vector2(sim.bank_x(sim.bank_for[trip_id])/h.Plan.TILE-.5,sim.ride_from[trip_id])
			if sim.state[trip_id]==sim.RIDING:
				for car in sim.cars:
					if car.riders.has(trip_id):
						place.y=car.floor_index
						break
		elif trip_id>=0 and sim.state[trip_id]==sim.WALK_OUT: place.y=sim.destination[trip_id]
	return {"person":id,"floor":place.y,"column":place.x,"facility":v.facility,"facility_floor":v.facility_floor,
		"facility_column":v.facility_column,"kind":v.kind,"state":v.state,"progress":progress,
		"destination":v.destination,"reached":v.reached,"returned":v.returned,"fee":v.fee,"reason":v.reason}

func underground_people(h) -> Array[Dictionary]:
	var list: Array[Dictionary] = []
	if h.phase<0: return list
	for id: int in by_person:
		if by_person[id].state in UNDERGROUND: list.append(person(h,id))
	return list

func journey_note(h, id: int) -> String:
	var v: Dictionary=by_person[id]
	var place := "B%d · %s" % [-int(v.facility_floor),v.kind]
	var stage := ""
	match v.state:
		"scheduled": stage="Due at %02d:%02d" % [int(v.arrival)/60,int(v.arrival)%60]
		"inbound": stage="Walking from the concourse to the street lobby"
		"blocked": stage="Street access closed at the arriving gate"
		"lobby": stage="At the lobby for the upstairs transfer"
		"upstairs": stage="Traveling upstairs"
		"visiting": stage="At the office appointment"
		"returning": stage="Returning to the street lobby"
		"outbound": stage="Walking from the lobby to the concourse"
		"platform": stage="Waiting for a return train"
		"departed": stage="Returned · $%d collected"%v.fee
		"missed","stranded": stage=v.reason
	var destination: String = h.layout.address(v.destination) if v.destination!=0 else "No appointment"
	return "%s · %s\n%s" % [place,destination,stage]
