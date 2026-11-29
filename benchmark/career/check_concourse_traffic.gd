extends RefCounted
const House = preload("res://career/station_house.gd")
const Saves = preload("res://career/saves.gd")
const Detail = preload("res://career/journey_details.gd")
const Fares = preload("res://career/concourse_traffic.gd")
const Scenario = preload("res://career/transit_exchange.gd")
var errors: Array[String] = []
var results := {}

func expect(condition: bool, message: String):
	if not condition and not errors.has(message): errors.append(message)

func fixture(site: String, opened: bool) -> House:
	var h := House.new(site)
	h.set_mode("transit_exchange")
	var door := Vector2i(Scenario.FOCUS_COLUMN,Scenario.FOCUS_FLOOR)
	var passage := h.substructure.facility_at(-door.y,door.x)
	expect(passage.get("kind")=="Access passage" and not passage.get("open",true),"The working scenario starts with an actual closed street passage")
	if opened:
		var cash := h.cash
		var result := h.layout.apply(h,"Access passage",door,door)
		expect(result.ok and result.action=="open" and h.cash==cash and h.substructure.connected(1),"Reopening the existing passage gives the excavated floor a real free street connection")
	return h

func restore(h):
	return Saves.restore(JSON.parse_string(JSON.stringify(Saves.snapshot(h))))

func finish_day(h):
	for tick in 2400:
		if h.phase<0: return
		h.tick()
	expect(false,"The concourse operating day ends")

func operate(h: House, witness := false) -> Dictionary:
	var opening := h.cash
	h.start_day()
	var c = h.concourse
	var people: Array = c.by_person.keys()
	if people.is_empty():
		expect(false,"The installed gates receive the district's travelers")
		return {}
	var rail_id := -1
	for id: int in people:
		if c.by_person[id].kind==Fares.PLATFORM:
			rail_id=id
			break
	if rail_id<0: return {}
	var platform: int = c.by_person[rail_id].facility
	var rail_role := h.person_role(rail_id)
	expect(rail_role=="Rail passenger" and h.home[rail_id]==c.by_person[rail_id].destination and h.rooms[h.home[rail_id]]=="Office",
		"A real city passenger is booked to a real occupied upper-floor office")
	var states := {}
	var first_arrival := -1
	var saved_states := {}
	var max_parked := 0
	var boarded_above := false
	var walked_below := false
	var mirror
	for tick in 2400:
		if h.phase<0: break
		h.tick()
		if h.phase<0: break
		var tally: Dictionary = c.ledger()
		var total_fees: int = tally.parking_fees+tally.rail_receipts
		expect(tally.concourse_returns+tally.concourse_missed<=tally.concourse_arrivals and tally.concourse_visits<=tally.concourse_arrivals,
			"A gate can settle only a real arrival")
		expect(tally.parking_fees/Fares.PARKING_FEE+tally.rail_receipts/Fares.RAIL_FEE==tally.concourse_returns,
			"Only people who return through their own gate generate a fee, once each")
		var v: Dictionary = c.person(h,rail_id)
		states[v.state]=true
		if v.state not in ["departed","missed","stranded"]: expect(v.fee==0,"No fee is credited while anyone is still on the way")
		if v.state=="inbound":
			if first_arrival<0:
				first_arrival=h.clock_minute
				expect(c.train_state(h,platform).doors>0,"Rail passengers actually exit an open train")
			if v.progress>0.0 and v.floor<0.0: walked_below=true
			expect(Detail.describe(h,rail_id).contains("concourse") and not c.on_surface(rail_id),"Underground inspection and display refer to the correct signed-floor walk")
			expect(c.people_at(v.facility_floor,v.facility_column).has(rail_id),"A facility can pick the same moving person as the upstairs dispatcher")
		if v.state=="visiting": expect(h.current_unit[rail_id]==v.destination and v.reached,"A completed office visit requires physical arrival at the destination")
		var trip := h.tenant_query.active_trip(h,rail_id)
		if trip>=0 and h.sim.state[trip]==h.sim.RIDING:
			boarded_above = true
			expect(c.on_surface(rail_id) and h.trips[trip][0]==rail_id,"The basement passenger boards the regular public lift under one persistent daily ID")
		var cars := 0
		for gate_id: int in c.by_facility:
			var gate: Dictionary=c.facility_status(h,gate_id)
			if gate.kind==Fares.GARAGE:
				expect(gate.parked>=0 and gate.parked<=gate.capacity,"Every car holds a real garage space until departure")
				cars+=gate.parked
		max_parked=maxi(max_parked,cars)
		if witness and v.state in ["inbound","outbound","platform"] and not saved_states.has(v.state):
			if v.state!="platform" and (v.progress<=0 or v.progress>=1): continue
			saved_states[v.state]=true
			var resumed=restore(h)
			expect(resumed!=null and resumed.concourse.by_person==c.by_person and resumed.concourse.ledger()==tally and
				resumed.concourse.person(resumed,rail_id)==v and resumed.concourse.train_sound_events==c.train_sound_events and
				resumed.concourse.garage_sound_events==c.garage_sound_events,"An active save reconstructs the person's actual basement route, train, parked cars and receipts")
			if resumed!=null: mirror=resumed
	expect(h.phase<0 and h.cash==opening+h.receipt.net and h.receipt.net==h.receipt.rents+h.receipt.sales-h.receipt.upkeep,
		"The real household, shop and basement transactions reconcile once to unrestricted cash")
	expect(h.receipt.concourse_returns+h.receipt.concourse_missed==h.receipt.concourse_arrivals,
		"Every arriving visitor has one end-of-day outcome")
	var stored=restore(h)
	expect(stored!=null and stored.receipt==h.receipt and stored.substructure.snapshot()==h.substructure.snapshot(),
		"The next dawn restores the actual gates and their balanced cash statement")
	if stored!=null:
		for gate_id: int in c.by_facility:
			expect(stored.concourse.facility_status(stored,gate_id)==c.facility_status(h,gate_id),
				"Each surviving garage and railway keeps its own actual counts and fees after a dawn reload")
	if witness:
		expect(walked_below and boarded_above and states.has("visiting") and states.has("outbound") and states.has("platform") and
			states.has("departed") and saved_states.size()==3,"A selected rail passenger walks from platform, rides upstairs, visits, returns to a real train and pays")
		expect(c.train_sound_events>0 and c.garage_sound_events>0 and c.last_train_cell.y==-1 and c.last_garage_cell.y==-1,
			"Passage animations and sounds are driven by actual trains and gate use")
		if mirror!=null:
			finish_day(mirror)
			expect(Saves.snapshot(mirror)==Saves.snapshot(h),"The resumed passenger earns the exact same next-day receipts")
	var actual: Dictionary=h.receipt
	return {"arrivals":actual.concourse_arrivals,"visits":actual.concourse_visits,"returns":actual.concourse_returns,
		"missed":actual.concourse_missed,"parking_fees":actual.parking_fees,"rail_receipts":actual.rail_receipts,
		"cost":actual.concourse_upkeep,"gross":actual.sales,"net":actual.net,"first_passenger_minute":first_arrival,
		"peak_parked":max_parked}

func compare(site: String):
	var blocked:=fixture(site,false)
	var open:=fixture(site,true)
	var upstairs:=fixture(site,true)
	upstairs.toggle_stop(2)
	var failed:=operate(blocked)
	var connected:=operate(open,true)
	var isolated:=operate(upstairs)
	if failed.is_empty() or connected.is_empty() or isolated.is_empty(): return
	expect(failed.returns==0 and failed.arrivals==failed.missed and failed.parking_fees+failed.rail_receipts==0,
		"An open platform with its street passage closed attracts trips but earns no completed returns")
	expect(connected.arrivals==failed.arrivals and connected.returns==connected.visits and connected.returns==connected.arrivals and
		connected.cost==202 and connected.cost==failed.cost,"The same installed gates and equal demand work differently after the street passage is reopened")
	expect(connected.net-failed.net==connected.parking_fees+connected.rail_receipts and connected.gross-failed.gross==connected.net-failed.net,
		"Restored service adds exactly the parking and rail receipts to this matched day's net and sales")
	expect(isolated.returns==0 and isolated.visits==0 and isolated.missed==isolated.arrivals and isolated.parking_fees+isolated.rail_receipts==0,
		"An open basement cannot produce fees without a reachable upstairs appointment")
	results[site]={"closed":failed,"open":connected,"upper_stop_closed":isolated}

func capacity():
	var scarce:=fixture("waterfront",true)
	var extended:=fixture("waterfront",true)
	scarce.day=6
	extended.day=6
	var surface:=extended.layout.apply(extended,"Floor",Vector2i(8,0),Vector2i(11,0))
	var more:=extended.layout.apply(extended,"Parking garage",Vector2i(8,-1),Vector2i(8,-1))
	expect(surface.ok and more.ok,"An owner can add a supported second four-bay garage")
	var one:=operate(scarce)
	var two:=operate(extended)
	if one.is_empty() or two.is_empty():return
	expect(one.arrivals==two.arrivals and one.peak_parked==Fares.SPACES and two.peak_parked>one.peak_parked and
		two.returns>one.returns and two.missed<one.missed and two.parking_fees>one.parking_fees,
		"A second garage adds spaces for an existing weekend demand spike while preserving the district visitor count")
	results["weekend_garage"]={"one":one,"two":two}

func return_service():
	var h:=fixture("interchange",true)
	h.toggle_stop(2)
	h.transport.extend_bank(3,0,2)
	expect(h.transport.set_bank_hours(h,0,360,750),"A scheduled secondary lift can serve the morning appointments")
	var report:=operate(h)
	if report.is_empty(): return
	expect(report.visits==report.arrivals and report.returns==0 and report.missed==report.arrivals and
		report.parking_fees+report.rail_receipts==0,"Visiting the office earns no parking or rail fee if the only return lift has clocked off")
	results["missing_return_lift"]=report

func deep_walk():
	var h:=fixture("interchange",true)
	var lower_passage:=Vector2i(-2,-2)
	var lower_station:=Vector2i(1,-2)
	h.layout.apply(h,"Clear basement",Vector2i(1,-1),Vector2i(1,-1))
	h.layout.apply(h,"Excavate",Vector2i(-8,-2),Vector2i(7,-2))
	h.layout.apply(h,"Access passage",lower_passage,lower_passage)
	var built:=h.layout.apply(h,"Transit platform",lower_station,lower_station)
	expect(built.ok and h.substructure.connected(2),"A lower railway can connect through two real basement levels")
	if not built.ok: return
	h.start_day()
	var crossed_b1:=false
	var crossed_b2:=false
	for tick in 35:
		h.tick()
		for v: Dictionary in h.concourse.underground_people(h):
			if v.kind!=Fares.PLATFORM or v.state!="inbound": continue
			expect(v.facility_floor==-2 and h.home[v.person]==v.destination,"A deep visitor remains attached to the B2 gate and upstairs office")
			if v.floor < -1 and v.floor > -2: crossed_b2=true
			if v.floor < 0 and v.floor > -1: crossed_b1=true
	expect(crossed_b2 and crossed_b1,"A B2 passenger is seen traversing both passage segments before joining the street")

func compatibility():
	for site: String in House.Sites.IDS:
		var h:=House.new(site)
		h.start_day()
		expect(h.concourse.by_person.is_empty() and h.concourse.ledger().is_empty(),"A previous-style tower with no basement generates no extra people, cost or fees")
		finish_day(h)
		expect(not h.receipt.has("concourse_arrivals"),"Legacy towers keep their original ledger shape")
	var h:=fixture("interchange",true)
	h.start_day()
	finish_day(h)
	for key: String in ["parking_fees","rail_receipts","concourse_returns","concourse_upkeep"]:
		var bad:=Saves.snapshot(h)
		bad.ledger[key]+=1 if key!="concourse_upkeep" else h.receipt.upkeep
		expect(Saves.restore(bad)==null,"Malformed concourse subtotals are rejected at dawn")
	var original:=Saves.snapshot(h)
	expect(original.has("concourse_history") and original.concourse_history.gates.size()==2,"Both installed businesses have a compact previous-day result")
	if not original.has("concourse_history"): return
	for altered in ["fee","misses","kind","duplicate","address","day","overstatement"]:
		var bad:=original.duplicate(true)
		var saved: Dictionary=bad.concourse_history
		var row: Array=saved.gates[0]
		match altered:
			"fee": row[6]+=1
			"misses": row[5]+=1
			"kind": row[1]=Fares.PLATFORM if row[1]==Fares.GARAGE else Fares.GARAGE
			"duplicate": saved.gates.append(row.duplicate())
			"address": row[0]=-4
			"day": saved.day-=1
			"overstatement":
				row[2]+=400
				row[3]+=400
				row[4]+=400
				row[6]+=400*(Fares.PARKING_FEE if row[1]==Fares.GARAGE else Fares.RAIL_FEE)
		expect(Saves.restore(bad)==null,"Corrupt per-gate operating history is rejected")
	var old:=original.duplicate(true)
	old.erase("concourse_history")
	var restored_old=Saves.restore(old)
	expect(restored_old!=null and restored_old.concourse.ledger()==h.concourse.ledger(),"A save without a gate history can still show the genuine tower-wide accounts")
	var station:=Vector2i(Scenario.PLATFORM_COLUMN,-1)
	var former: Dictionary = h.substructure.facility_at(1,station.x)
	var old_fee: int = h.concourse.facility_status(h,former.id).fees
	var cleared:=h.layout.apply(h,"Clear basement",station,station)
	var rebuilt:=h.layout.apply(h,Fares.PLATFORM,station,station)
	var fresh=restore(h)
	expect(cleared.ok and rebuilt.ok and old_fee>0 and fresh!=null and fresh.concourse.facility_status(fresh,former.id).fees==0 and
		h.concourse.facility_status(h,former.id).arrivals==0 and fresh.concourse.ledger().rail_receipts==old_fee,
		"Replacing a station at the very same address starts a new gate history and preserves the old tower cash statement")

func run() -> Array[String]:
	compare("interchange")
	compare("waterfront")
	capacity()
	return_service()
	deep_walk()
	compatibility()
	return errors
