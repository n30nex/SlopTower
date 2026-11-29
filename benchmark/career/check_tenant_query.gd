extends RefCounted
const House = preload("res://career/station_house.gd")
const Journey = preload("res://career/journey_details.gd")
const Saves = preload("res://career/saves.gd")
const RushHour = preload("res://career/rush_hour.gd")
const QueryPanel = preload("res://career/tenant_query_panel.gd")
var errors: Array[String] = []
var results := {}

func expect(value: bool, message: String):
	if not value and not errors.has(message): errors.append(message)

func restore(h):
	return Saves.restore(JSON.parse_string(JSON.stringify(Saves.snapshot(h))))

func close_day(h):
	for tick in 2500:
		if h.phase<0: return
		h.tick()
	expect(false,"The operating day reaches settlement")

func play(h, unit: int, watch_transfer: bool) -> Dictionary:
	expect(h.start_day(),"The rush tower can open")
	var people: Array = h.tenant_query.occupants(h,unit)
	expect(people.size()==15,"The first shift contains its 15 actual attending office workers")
	if people.is_empty(): return {}
	var person_id: int = people.back()
	for other: int in people:
		expect(h.home[other]==unit and h.person_role(other)=="Office worker","Each roster ID identifies a real worker assigned to this office")
	var prior_sim
	var replay
	var seen_queue := false
	var seen_crossing := false
	var saw_second_bank := false
	var recorded_waits: Array = []
	var prior_wait := 0
	var end_report := {}
	var morning_lifts := 0
	var direct_commuters := 0
	for tick in 2500:
		if h.phase<0: break
		h.tick()
		if h.phase<0: break
		var data: Dictionary = h.tenant_query.person(h,person_id)
		expect(data.wait_s>=prior_wait,"Accumulated shift waiting never falls when boarding, changing banks or starting another trip")
		prior_wait = data.wait_s
		var id: int = data.active_trip
		var sim = h.sim
		if h.phase==0 and id>=0:
			expect(h.trips[id][0]==person_id,"Tracking stays attached to this worker's real transit ID")
			if sim.state[id]==sim.QUEUED:
				seen_queue = true
				var key: int = (sim.bank_for[id]*sim.floors+sim.ride_from[id])*2+int(sim.ride_to[id]>sim.ride_from[id])
				var queue = sim.queues[key]
				expect(data.queue_position>0 and queue.ids[queue.head+data.queue_position-1]==id and
					data.queue_size==queue.ids.size()-queue.head,"The inspector reports the real waiting position and current open queue length")
				expect(data.wait_s==sim.wait_seconds[id]+sim.now-sim.state_since[id],"A live morning queue includes boarded waits and the seconds still waiting")
			if sim.transfer_from_bank[id]>=0:
				seen_crossing = true
				expect(Journey.describe(h,person_id).contains("Changing lifts on F03"),"The traveler inspector identifies the physical F03 transfer")
				if watch_transfer and replay==null:
					replay = restore(h)
					expect(replay!=null,"The in-transit snapshot restores at the transfer")
					if replay!=null:
						expect(replay.tenant_query.person(replay,person_id)==data and
							replay.tenant_query.history==h.tenant_query.history and
							Journey.describe(replay,person_id)==Journey.describe(h,person_id),
							"Replaying from dawn reconstructs the same worker, queue seconds, route and earlier trips")
			if sim.state[id]==sim.RIDING and sim.extra_index(sim.bank_for[id])>=0: saw_second_bank = true
		if sim.population>0 and sim.finished() and sim!=prior_sim:
			# Obtain the reference samples directly from each finished dispatcher.
			prior_sim = sim
			for trip_id in h.trips.size():
				var traveler: int = h.trips[trip_id][0]
				if h.home[traveler]==unit and sim.state[trip_id]==sim.DONE: recorded_waits.append(sim.wait_seconds[trip_id])
			if h.phase==1:
				morning_lifts = data.boardings
				for other: int in people:
					if h.tenant_query.person(h,other).boardings==1: direct_commuters += 1
		if h.phase==4 and not h.cohort_started and end_report.is_empty():
			end_report = h.tenant_query.evaluation(h,unit).duplicate()
			var high := 0
			var shift_waits := 0
			for other: int in people:
				var personal: Dictionary = h.tenant_query.person(h,other)
				if personal.stress>=House.TenantQuery.HIGH_STRESS: high += 1
				shift_waits += personal.wait_s
			var ranked := recorded_waits.duplicate()
			ranked.sort()
			expect(not ranked.is_empty() and end_report.p95_s==ranked[ceili(.95*ranked.size())-1],
				"Room p95 uses the nearest-rank percentile of successful completed journeys")
			expect(shift_waits==h.wait_total[unit] and high==end_report.high and end_report.people==people.size(),
				"Office totals reconcile to the actual person's waits and stress levels")
	expect(not end_report.is_empty() and h.phase<0,"The shift and its room assessment settle")
	if end_report.is_empty(): return {}
	if watch_transfer:
		expect(seen_queue and seen_crossing and saw_second_bank and morning_lifts==2,"One chosen worker waits in line, boards both banks and reaches Office 05A")
		if replay!=null:
			close_day(replay)
			expect(Saves.snapshot(replay)==Saves.snapshot(h),"Resuming between two real lifts reproduces every next-day lease and dollar")
	expect(h.satisfaction[unit]==end_report.score,"Displayed service score settles the same facility's satisfaction")
	var saved = restore(h)
	expect(saved!=null and saved.tenant_query.evaluation(saved,unit)==h.tenant_query.evaluation(h,unit),
		"The dawn save retains the last measured evaluation and primary contributor")
	var occupancy: int = h.occupancy[unit]
	var first_rent: int = h.receipt.office_rent
	h.start_day()
	close_day(h)
	return {"p95_s":end_report.p95_s,"high":end_report.high,"score":end_report.score,"next_occupancy":occupancy,
		"first_office_rent":first_rent,"second_office_rent":h.receipt.office_rent,
		"morning_lifts":morning_lifts,"direct_commuters":direct_commuters}

func compare(site: String):
	var tower := House.new(site)
	tower.set_mode("rush_hour")
	var unit := tower.layout.anchor(RushHour.OFFICE_FLOOR,RushHour.OFFICE_COLUMN)
	var expanded = restore(tower)
	var value = restore(tower)
	var direct = restore(tower)
	expect(expanded!=null and value!=null and direct!=null,"The supplied tower uses standard restorable construction and contracts")
	if expanded==null or value==null or direct==null: return
	expect(tower.cars==1 and not tower.stops[RushHour.OFFICE_FLOOR] and tower.stops[RushHour.CHANGE_FLOOR],
		"The morning opens with one small local car and a real upper-floor change of lifts")
	var cash: int = tower.cash
	expect(expanded.add_car() and expanded.cash==cash-2700,"Adding a local car consumes the actual transport budget")
	expect(value.set_rent(unit,0),"A planner can offer value rent to these office workers")
	expect(direct.toggle_stop(RushHour.OFFICE_FLOOR) and direct.cash==cash-250,"The direct stop has its own lower capital price")
	var baseline := play(tower,unit,true)
	var capacity := play(expanded,unit,false)
	var discount := play(value,unit,false)
	var connection := play(direct,unit,false)
	if baseline.is_empty() or capacity.is_empty() or discount.is_empty() or connection.is_empty(): return
	expect(capacity.high<baseline.high and capacity.p95_s<baseline.p95_s and capacity.score>baseline.score,
		"The second car reduces measured stress and high-percentile waiting for the same initial tenants")
	expect(capacity.next_occupancy>baseline.next_occupancy and capacity.second_office_rent>baseline.second_office_rent,
		"Quicker service renews more leases and earns more office rent the following day")
	expect(discount.p95_s==baseline.p95_s and discount.high==baseline.high and discount.next_occupancy>baseline.next_occupancy and
		discount.first_office_rent<baseline.first_office_rent,"A rent concession helps retention at a real revenue cost without rewriting experienced waits")
	expect(connection.direct_commuters>0 and baseline.direct_commuters==0,"The direct F05 door offers an actual single-lift commute")
	results[site] = {"one_car":baseline,"two_cars":capacity,"direct_stop":connection,"value_rent":discount}

func check_missed():
	var h := House.new()
	h.set_mode("rush_hour")
	var unit := h.layout.anchor(RushHour.OFFICE_FLOOR,RushHour.OFFICE_COLUMN)
	h.transport.toggle_bank_stop(h,0,RushHour.OFFICE_FLOOR)
	h.start_day()
	var person_id: int = h.tenant_query.occupants(h,unit).front()
	while h.phase==0: h.tick()
	var data := h.tenant_query.person(h,person_id)
	var card := h.tenant_query.evaluation(h,unit)
	expect(data.missed==1 and data.journeys==1 and data.completed==0 and data.p95_s==0 and data.stress>=60,
		"An unreachable commuter records one missed trip and high stress with no successful wait sample")
	expect(card.high==card.people and card.p95_s==0 and card.missed==card.attempts and card.reason.contains("missed"),
		"Room feedback names the missing route and includes every affected commuter")

func check_top_floor():
	var h := House.new()
	h.set_mode("example")
	h.start_day()
	var room := h.layout.anchor(House.LEVELS-1,-4)
	var top: Array = h.tenant_query.occupants(h,room)
	expect(h.floors_built==220 and top.size()==h.occupancy[room] and not top.is_empty(),
		"A top-storey query resolves only the actual assigned workers in a full-height tower")
	while not h.cohort_started: h.tick()
	for person_id: int in top:
		var trip_id := h.tenant_query.active_trip(h,person_id)
		expect(trip_id>=0 and h.trips[trip_id][2]==room,"A high-floor query uses the working itinerary's indexed trip")

func check_inspector():
	var h := House.new("waterfront")
	var panel := QueryPanel.new()
	panel.refresh(h,4)
	var standard := panel.assessment.text
	h.set_rent(4,0)
	panel.refresh(h,4)
	expect(not panel.roster_row.visible and panel.assessment.text!=standard and panel.assessment.text.contains("$452/day"),
		"Planning shows the selected rent and the real potential receipts on ten occupied office leases")
	h.start_day()
	panel.refresh(h,4)
	var actual: Array = h.tenant_query.occupants(h,4)
	var chosen := [-1]
	panel.traveler_chosen.connect(func(id: int): chosen[0]=id)
	panel.roster.select(2)
	panel.roster.item_selected.emit(2)
	panel.follow.pressed.emit()
	expect(chosen[0]==actual[2] and panel.personal.text.contains("0 s queued"),"The inspector follows the specific chosen worker")
	h.tick()
	panel.refresh(h,4)
	expect(panel.roster.get_selected_id()==chosen[0],"Live updates preserve the chosen roster member")
	panel.refresh(h,6)
	var initial_count := panel.roster.item_count
	while h.phase>=0 and (h.phase<3 or h.home.size()==h.evening_guest_start): h.tick()
	panel.refresh(h,6)
	var late_guests := 0
	for id: int in h.tenant_query.occupants(h,6):
		if id>=h.evening_guest_start and h.person_role(id)=="Hotel guest": late_guests += 1
	expect(late_guests>0 and panel.roster.item_count==initial_count+late_guests,
		"A hotel's open inspector gains each evening arrival exactly once")
	panel.free()

func run() -> Array[String]:
	for site: String in House.Sites.IDS: compare(site)
	check_missed()
	check_top_floor()
	check_inspector()
	return errors
