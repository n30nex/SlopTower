extends RefCounted
## Day-local records keyed by the same person and trip IDs used by the dispatcher.
const EVALUATED := ["Office","Apartment","Hotel","Condo"]
const HIGH_STRESS := 60
const MISSED_STRESS := 60

var roster_by_unit := {}
var tenants_by_unit := {}
var strained_by_unit := {}
var waits_by_unit := {}
var history: Array[Array] = []
var active_trips := PackedInt32Array()
var wait_s := PackedInt32Array()
var misses := PackedInt32Array()
var regular := PackedByteArray()
var evaluation_tick := -1
var evaluations := {}

func begin_day(h):
	roster_by_unit.clear()
	tenants_by_unit.clear()
	strained_by_unit.clear()
	waits_by_unit.clear()
	history.clear()
	active_trips.clear()
	wait_s.clear()
	misses.clear()
	regular.clear()
	evaluations.clear()
	evaluation_tick = -1
	index_new_people(h)

func index_new_people(h):
	# Hotel admissions join the same roster when the evening's actual bookings open.
	for person_id in range(history.size(),h.home.size()):
		var unit: int = h.home[person_id]
		if not roster_by_unit.has(unit): roster_by_unit[unit] = []
		roster_by_unit[unit].append(person_id)
		history.append([])
		active_trips.append(-1)
		wait_s.append(0)
		misses.append(0)
		var tenant: bool = h.person_role(person_id) in ["Office worker","Resident","Hotel guest","Condo owner"]
		regular.append(int(tenant))
		if tenant: tenants_by_unit[unit] = tenants_by_unit.get(unit,0)+1

func begin_cohort(h):
	index_new_people(h)
	active_trips.fill(-1)
	for id in h.trips.size(): active_trips[h.trips[id][0]] = id

func occupants(h, unit: int) -> Array:
	if h.phase < 0: return []
	return roster_by_unit.get(unit,[])

func active_trip(h, person_id: int) -> int:
	if h.phase < 0 or not h.cohort_started or person_id < 0 or person_id >= active_trips.size(): return -1
	return active_trips[person_id]

static func stress(waited: int, missed: int) -> int:
	return mini(100,waited+missed*MISSED_STRESS)

static func stress_name(points: int) -> String:
	if points >= HIGH_STRESS: return "High"
	if points >= 25: return "Rising"
	return "Low"

static func p95(samples: Array) -> int:
	if samples.is_empty(): return 0
	var ranked := samples.duplicate()
	ranked.sort()
	return ranked[ceili(ranked.size()*.95)-1]

func settled(h, id: int, person_id: int, reached: bool):
	var sim = h.sim
	var trip: Array = h.trips[id]
	var unit: int = h.home[person_id]
	var strained := stress(wait_s[person_id],misses[person_id]) >= HIGH_STRESS
	var waited: int = sim.wait_seconds[id]
	wait_s[person_id] += waited
	var lifts := -1
	if reached:
		lifts = 0
		if sim.arrival_mode[id] == sim.RIDING:
			lifts = sim.leg_number[id]+1 if sim.routing != null else 1+int(sim.ride_from[id]!=sim.origin[id])
		if regular[person_id]:
			if not waits_by_unit.has(unit): waits_by_unit[unit] = []
			waits_by_unit[unit].append(waited)
	else:
		misses[person_id] += 1
	# Source, destination, queue seconds and physical lift rides (-1 indicates no route).
	history[person_id].append(Vector4i(trip[1],trip[2],waited,lifts))
	if regular[person_id] and not strained and stress(wait_s[person_id],misses[person_id]) >= HIGH_STRESS:
		strained_by_unit[unit] = strained_by_unit.get(unit,0)+1

func pending_wait(sim, id: int) -> int:
	if id<0 or sim.state[id] in [sim.DONE,sim.UNREACHABLE]: return 0
	var wait: int = sim.wait_seconds[id]
	if sim.state[id]==sim.QUEUED: wait += sim.now-sim.state_since[id]
	return wait

func person(h, person_id: int) -> Dictionary:
	if h.phase < 0 or person_id < 0 or person_id >= history.size(): return {}
	var id := active_trip(h,person_id)
	var sim = h.sim
	var accumulated := wait_s[person_id]+pending_wait(sim,id)
	var queued := 0
	var position := 0
	var queue_size := 0
	if id>=0 and sim.state[id]==sim.QUEUED:
		queued = sim.now-sim.state_since[id]
		var key: int = (sim.bank_for[id]*sim.floors+sim.ride_from[id])*2+int(sim.ride_to[id]>sim.ride_from[id])
		var queue = sim.queues[key]
		queue_size = queue.ids.size()-queue.head
		position = queue.ids.find(id,queue.head)-queue.head+1
	var completed_waits: Array = []
	var boardings := 0
	for journey: Vector4i in history[person_id]:
		if journey.w >= 0:
			completed_waits.append(journey.z)
			boardings += journey.w
	return {"wait_s":accumulated,"missed":misses[person_id],"stress":stress(accumulated,misses[person_id]),
		"journeys":history[person_id].size(),"p95_s":p95(completed_waits),"completed":completed_waits.size(),
		"boardings":boardings,"active_trip":id,"queue_s":queued,"queue_position":position,"queue_size":queue_size}

func renewal_loss(unit: int) -> int:
	var count: int = tenants_by_unit.get(unit,0)
	return int(count>0 and 2*int(strained_by_unit.get(unit,0))>=count)

func scorecard(h, unit: int) -> Dictionary:
	var kind: String = h.rooms[unit]
	var missed: int = h.missed[unit]
	var attempts: int = h.attempted[unit]
	var duration: int = h.wait_total[unit]/maxi(1,attempts-missed)
	var failures := float(missed)/maxi(1,attempts)
	var noise := 0
	if kind != "Office":
		var f: int = h.layout.floor_of(unit)
		var col: int = h.layout.column_of(unit)
		for adjacent: int in [h.layout.room_at(h,f,col-1),h.layout.room_at(h,f,col+h.layout.width(unit))]:
			if adjacent>=0 and h.rooms[adjacent]=="Café" and not h.opening_tomorrow.has(adjacent): noise=8
	var music: int = h.venues.noise(unit,h) if h.venues.has_show else 0
	var price: int = 0 if kind=="Condo" else (h.rent[unit]-1)*14
	var power: int = h.utilities.quality_loss(unit)
	var repair: int = h.maintenance.quality_loss(unit)
	var score := clampi(roundi(92-duration*.9-failures*85-price-noise-music-power-repair),0,100)
	var extra := 0
	if kind=="Hotel": extra = roundi(30.0*h.operations.denied[unit]/maxi(1,h.operations.requesting[unit]))
	if kind=="Condo": extra = h.condos.viewing_penalty(unit)
	score = maxi(0,score-extra)
	var losses := [duration*.9,failures*85,float(price),float(noise),float(music),float(power),float(repair),float(extra)]
	var reasons := ["%d s mean wait"%duration,"%d of %d trips missed"%[missed,attempts],"Premium rent (−14)",
		"Neighbouring café (−%d)"%noise,"Late music (−%d)"%music,"Electrical supply (−%d)"%power,"Equipment fault (−%d)"%repair,
		"Bookings turned away (−%d)"%extra if kind=="Hotel" else "Buyer’s viewing trip (−%d)"%extra]
	var largest: float = losses.max()
	var reason: String = reasons[losses.find(largest)] if largest>0 else "Reliable journeys"
	if largest<=0 and price<0: reason = "Value rent"
	return {"score":score,"band":band(score),"observed":true,"reason":reason,"current":true,
		"mean_s":duration,"p95_s":p95(waits_by_unit.get(unit,[])),"missed":missed,"attempts":attempts,
		"high":int(strained_by_unit.get(unit,0)),"people":int(tenants_by_unit.get(unit,0)),
		"failures":failures,"cafe_noise":noise,"show_noise":music}

static func band(score: int) -> String:
	if score>=72: return "good"
	if score>=48: return "fair"
	return "poor"

func evaluation(h, unit: int) -> Dictionary:
	if unit<0 or unit>=h.rooms.size() or h.rooms[unit] not in EVALUATED: return {}
	var viewing: Dictionary = h.condos.viewing_by_unit.get(unit,{})
	var buyer_observed: bool = not viewing.is_empty() and (viewing.legs>0 or viewing.missed>0)
	if h.phase>=0 and (h.attempted[unit]>0 or buyer_observed):
		if evaluation_tick!=h.elapsed_ticks:
			evaluations.clear()
			evaluation_tick = h.elapsed_ticks
		if not evaluations.has(unit):
			var card := scorecard(h,unit)
			# Only the selected room's assigned people need to be inspected. Queue
			# time starts counting before an individual boards the first or next lift.
			if h.cohort_started:
				for person_id: int in occupants(h,unit):
					if not regular[person_id]: continue
					var points := stress(wait_s[person_id],misses[person_id])
					if points<HIGH_STRESS and points+pending_wait(h.sim,active_trips[person_id])>=HIGH_STRESS: card.high += 1
			evaluations[unit] = card
		return evaluations[unit]
	var score: int = h.satisfaction[unit]
	var finding: String = h.findings[unit]
	var observed: bool = not h.receipt.is_empty() and finding not in ["Newly opened.","No journeys recorded yet."]
	return {"score":score,"band":band(score),"observed":observed,"current":false,
		"reason":finding.get_slice(" · ",0) if observed else "Awaiting first service report"}
