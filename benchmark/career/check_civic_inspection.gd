extends RefCounted
const House = preload("res://career/station_house.gd")
const Saves = preload("res://career/saves.gd")
const Inspection = preload("res://career/civic_inspection.gd")
const Scenario = preload("res://career/inspection_day.gd")
var errors: Array[String] = []
var results := {}

func expect(condition: bool, message: String):
	if not condition and not errors.has(message): errors.append(message)

func copy(h):
	return Saves.restore(JSON.parse_string(JSON.stringify(Saves.snapshot(h))))

func site(id: String, repaired: bool) -> House:
	var h:=House.new(id)
	h.set_mode("inspection_day")
	var floor_index:=Scenario.OFFICE_FLOOR
	var unit:=h.layout.anchor(floor_index,Scenario.OFFICE_COLUMN)
	expect(h.rooms[unit]=="Office" and h.occupancy[unit]>0 and not h.stops[floor_index],"The selectable starter office needs real public access")
	if repaired:
		var original:=h.cash
		expect(h.toggle_stop(floor_index) and h.cash==original-250,"Reopening the local public landing consumes the real construction price")
	return h

func finish(h):
	for interval in 10000:
		if h.phase<0: return
		h.tick()
	expect(false,"The simulated service day and civic filing settle")

func operate(h: House, unit: int, witness := false) -> Dictionary:
	var appointment:=h.civic.status(h,unit)
	expect(appointment.state=="booked" and appointment.target==unit,"The requested address is booked before opening")
	var opening:=h.cash
	var rating:=h.rating
	h.start_day()
	var id:=h.civic.person
	expect(id>=0 and id<h.home.size() and h.home[id]==unit and h.current_unit[id]==0 and h.person_role(id)=="City inspector" and
		h.mobility_for(id)==h.Transit.PUBLIC_ROUTE,"A named inspector enters at the lobby using the regular public traveler class")
	if id<0: return {}
	expect(not h.civic.book(h,unit) and not h.civic.cancel(h),"The active appointment cannot be replaced or cancelled in transit")
	var outbound:=false
	var inbound:=false
	var onsite:=false
	var physical_return:=false
	var used_stairs:=false
	var restored_states:={}
	var mirror
	for interval in 10000:
		if h.phase<0: break
		h.tick()
		if h.phase<0: break
		var status:=h.civic.status(h,unit)
		var trip:=h.tenant_query.active_trip(h,id)
		if trip>=0 and h.sim.state[trip] in [h.sim.RIDING,h.sim.STAIRS,h.sim.ESCALATOR]:
			if h.sim.state[trip]==h.sim.STAIRS: used_stairs=true
			var itinerary: Array=h.trips[trip]
			expect(itinerary[0]==id and h.sim.access[trip]==h.Transit.PUBLIC_ROUTE,"The filed trip belongs to the public dispatcher and actual inspector")
			if itinerary[1]==0 and itinerary[2]==unit: outbound=true
			if itinerary[1]==unit and itinerary[2]==0: inbound=true
		if status.state=="onsite": onsite=h.current_unit[id]==unit and status.visited_at>=h.DEPARTURES[0]
		if status.returned_at>=0: physical_return=h.current_unit[id]==0
		if witness and status.state in ["outbound","onsite","returning","passed"] and not restored_states.has(status.state):
			if status.state in ["outbound","returning"] and (trip<0 or h.sim.state[trip]!=h.sim.RIDING): continue
			restored_states[status.state]=true
			var reload=copy(h)
			expect(reload!=null and reload.civic.person==id and reload.civic.status(reload,unit)==status and
				reload.current_unit[id]==h.current_unit[id] and reload.cash==opening,
				"Operating reload restores the actual inspector, visited address, public queue, evidence and unpaid balance")
			if reload!=null: mirror=reload
	expect(h.phase<0 and h.receipt.has("civic_grant"),"Every booked inspection files one end-of-day statement")
	var filed: Dictionary=h.civic.last
	if filed.is_empty(): return {}
	var ledger:=h.receipt
	var property: int=ledger.get("condo_sales",0)+ledger.get("condo_dues",0)
	expect(ledger.net==ledger.rents+ledger.sales+property-ledger.upkeep+ledger.civic_grant and h.cash==opening+ledger.net,
		"The grant appears once in cash and separately from operating receipts")
	expect(h.rating==h.Growth.earned(rating,ledger.population,ledger.quality,ledger.net-ledger.civic_grant-ledger.get("condo_sales",0),h.floors_built),
		"Existing star milestones continue to use operating performance without the civic grant")
	expect(filed.grant==ledger.civic_grant and h.civic.settle().is_empty(),"An already filed visit cannot post a second award")
	if witness:
		expect(outbound and onsite and inbound and physical_return and restored_states.size()==4,"The selected inspector rides both directions, inspects the real room and returns before filing")
		if mirror!=null:
			finish(mirror)
			expect(Saves.snapshot(mirror)==Saves.snapshot(h),"A previously approved but unpaid operating save closes to exactly the same next-dawn treasury and endorsement")
	var dawn=copy(h)
	expect(dawn!=null and dawn.civic.status(dawn,unit)==h.civic.status(h,unit) and dawn.receipt==ledger,"Planning reload preserves the filed appointment, reasons, actual grant and remaining eligibility")
	return {"code":filed.code,"score":filed.score,"visited_at":filed.visited_at,"returned_at":filed.returned_at,
		"wait_s":filed.wait_s,"grant":filed.grant,"net":ledger.net,"stairs_used":used_stairs,"evidence":filed.evidence}

func compare(id: String):
	var closed:=site(id,false)
	var repaired:=site(id,true)
	var unit:=closed.layout.anchor(Scenario.OFFICE_FLOOR,Scenario.OFFICE_COLUMN)
	expect(closed.civic.book(closed,unit) and repaired.civic.book(repaired,unit),"Both districts can book a voluntary visit")
	var pending=copy(closed)
	expect(pending!=null and pending.civic.status(pending,unit)==closed.civic.status(closed,unit),"The unpaid appointment survives a planning save")
	var refusal:=operate(closed,unit)
	var paid:=operate(repaired,unit,true)
	if refusal.is_empty() or paid.is_empty(): return
	expect(refusal.code=="no_outbound" and refusal.visited_at==-1 and refusal.grant==0 and not closed.civic.endorsed,
		"A missing landing prevents the physical visit and earns no grant")
	expect(paid.code=="approved" and paid.score>=Inspection.MIN_SCORE and paid.visited_at<=Inspection.VISIT_BY and
		paid.returned_at<=Inspection.RETURN_BY and paid.grant==Inspection.GRANT and repaired.civic.endorsed,
		"Repairing this matched public route earns the one-time district access grant")
	expect(closed.toggle_stop(Scenario.OFFICE_FLOOR) and closed.civic.book(closed,unit),"A declined tower can repair the public stop and book another day")
	var retry:=operate(closed,unit)
	expect(retry.get("code")=="approved" and retry.get("grant")==Inspection.GRANT,"The site's repaired retry earns its first actual grant")
	var reloaded=copy(repaired)
	if reloaded!=null:
		expect(not reloaded.civic.book(reloaded,unit) and not reloaded.civic.book(reloaded,2),"An awarded career cannot duplicate the grant by changing the tenant")
		reloaded.start_day()
		expect(reloaded.civic.person<0,"An endorsed career has no unsolicited daily visitor")
		finish(reloaded)
		var later=copy(reloaded)
		expect(not reloaded.receipt.has("civic_grant") and later!=null and later.civic.endorsed and not later.civic.book(later,unit),
			"The endorsement survives a subsequent ordinary day and pays no recurring income")
	results[id]={"closed":refusal,"connected":paid,"retry":retry}

func limits():
	var after_hours:=site("interchange",false)
	var target:=after_hours.layout.anchor(2,-4)
	after_hours.transport.extend_bank(3,0,2)
	after_hours.transport.set_bank_hours(after_hours,0,360,750)
	after_hours.civic.book(after_hours,target)
	var stranded:=operate(after_hours,target)
	expect(stranded.get("code")=="no_return" and stranded.visited_at>=0 and stranded.returned_at==-1 and stranded.grant==0,
		"A morning-only public car may deliver the inspector but prevents the return endorsement")
	var staff:=site("interchange",false)
	staff.transport.extend_bank(3,0,2)
	staff.transport.set_bank_access(staff,0,1)
	staff.civic.book(staff,target)
	var restricted:=operate(staff,target)
	expect(restricted.get("code")=="no_outbound","A staff-only bank does not silently substitute for public transport")
	var faulty:=site("interchange",true)
	faulty.maintenance.report(faulty,target)
	faulty.civic.book(faulty,target)
	var fault:=operate(faulty,target)
	expect(fault.get("code")=="repair" and fault.returned_at>=0 and fault.grant==0,"An actual on-site equipment fault gives a specific denial despite a completed round trip")
	var quiet:=site("interchange",true)
	quiet.day=6
	quiet.occupancy[target]=1
	quiet.civic.book(quiet,target)
	var no_sample:=operate(quiet,target)
	expect(no_sample.get("code")=="no_sample" and no_sample.score==-1,"A Saturday office with no attending workers cannot earn a grant from invented service data")
	results["service"]={"morning_only":stranded,"staff_only":restricted,"fault":fault,"empty_shift":no_sample}

func public_stairs():
	var h:=site("interchange",false)
	var unit:=h.layout.anchor(2,-4)
	expect(h.add_stair(2) and h.civic.book(h,unit),"The same disconnected upper office can instead gain a paid public stair")
	var result:=operate(h,unit)
	expect(result.get("code")=="approved" and result.get("stairs_used",false) and result.grant==Inspection.GRANT,
		"The ordinary public stair carries the booked visitor to a grant-eligible inspection")
	results["public_stairs"]=result

func tenant_supply():
	var unpowered:=House.new()
	unpowered.cash=85000
	unpowered.rating=3
	expect(unpowered.add_floor() and unpowered.toggle_stop(3) and unpowered.add_car(),"The service comparison builds an accessible fourth floor with public capacity")
	for unit: int in [2,3,4,5]:
		if unpowered.rooms[unit]!="Empty": unpowered.demolish(unit)
		expect(unpowered.build_unit(unit,"Music Hall"),"The real lower floors draw their installed performance loads")
	var tenant:=unpowered.layout.anchor(3,-4)
	expect(unpowered.build_unit(tenant,"Office") and unpowered.set_rent(tenant,2),"A paying upper office requests premium service")
	var upgraded=copy(unpowered)
	if upgraded==null:
		expect(false,"The physical comparison layout must survive a planning save")
		return
	expect(upgraded.utilities.upgrade(upgraded),"The matched office can receive a real metered electrical upgrade")
	unpowered.civic.book(unpowered,tenant)
	upgraded.civic.book(upgraded,tenant)
	var short:=operate(unpowered,tenant)
	var supplied:=operate(upgraded,tenant)
	expect(short.get("code")=="condition" and short.score<Inspection.MIN_SCORE and short.returned_at>=0 and
		short.evidence.begins_with("Electrical supply") and short.grant==0,
		"A completed physical visit can be denied for the recorded electrical condition of a premium tenant")
	expect(supplied.get("code")=="approved" and supplied.score>short.score and supplied.grant==Inspection.GRANT,
		"Keeping the route, bill, lease and workforce identical while funding power resolves the condition review")
	results["supply"]={"short":short,"upgraded":supplied}

func heavy_traffic():
	var h:=House.new()
	h.cash=900000
	while h.floors_built<12:
		if not h.add_floor(): break
	for f in range(1,h.floors_built):
		if not h.stops[f]: h.toggle_stop(f)
		for unit: int in h.layout.units_on(f):
			if h.rooms[unit]=="Empty": h.build_unit(unit,"Office")
			if h.rooms[unit]=="Office": h.occupancy[unit]=h.ROOMS.Office[1]
	var target:=h.layout.anchor(h.floors_built-1,-4)
	h.civic.book(h,target)
	var result:=operate(h,target)
	expect(result.get("code") in ["late_arrival","late_return"] and result.grant==0 and result.wait_s>0,
		"A physically reachable tower can miss the city's real travel deadline in a congested lift")
	results["rush"]=result

func booking_and_validation():
	var h:=site("interchange",true)
	var unit:=h.layout.anchor(2,-4)
	expect(not h.civic.book(h,0) and not h.civic.book(h,1) and not h.civic.book(h,-2),"Only occupied upper-floor residential or office tenants can be booked")
	expect(h.civic.book(h,2) and h.civic.book(h,unit) and not h.civic.book(h,unit) and h.civic.cancel(h),
		"The planner can move or cancel an appointment before opening")
	h.civic.book(h,unit)
	h.demolish(unit)
	h.build_unit(unit,"Office")
	expect(h.civic.pending<0,"A new tenant at the same address does not inherit the demolished tenant's invitation")
	var ordinary:=House.new()
	var plan:=Saves.snapshot(ordinary)
	expect(not plan.has("civic_review") and Saves.restore(plan)!=null,"Older planning snapshots need no civic fields or invented endorsement")
	ordinary.start_day()
	for step in 70: ordinary.tick()
	var legacy=copy(ordinary)
	expect(legacy!=null and legacy.civic.person==-1 and legacy.phase==ordinary.phase and legacy.home==ordinary.home,
		"An older operating tower replays without introducing new passengers")
	if legacy!=null:
		finish(ordinary)
		finish(legacy)
		expect(Saves.snapshot(legacy)==Saves.snapshot(ordinary) and not ordinary.receipt.has("civic_grant"),"An unbooked historical career preserves its original day outcomes and ledger layout")
	h=site("interchange",true)
	h.civic.book(h,unit)
	var active:=Saves.snapshot(h)
	var bad_booking:=active.duplicate(true)
	bad_booking.civic_review.appointment.unit=0
	expect(Saves.restore(bad_booking)==null,"Damaged appointments cannot substitute an ineligible address")
	operate(h,unit)
	var good:=Saves.snapshot(h)
	for fault in ["missing","cash","times","tenant","rebook","outcome","future"]:
		var bad:=good.duplicate(true)
		var report: Dictionary=bad.civic_review.report
		match fault:
			"missing": bad.erase("civic_review")
			"cash": bad.ledger.civic_grant+=1
			"times": report.returned_at=400
			"tenant": report.kind="Lobby"
			"rebook": bad.civic_review.appointment={"unit":unit,"day":h.day,"kind":"Office"}
			"outcome": report.grant=0
			"future": report.day=h.day
		expect(Saves.restore(bad)==null,"A forged civic report, duplicate award or inconsistent treasury cannot be loaded")

func run() -> Array[String]:
	compare("interchange")
	compare("waterfront")
	limits()
	public_stairs()
	tenant_supply()
	heavy_traffic()
	booking_and_validation()
	return errors
