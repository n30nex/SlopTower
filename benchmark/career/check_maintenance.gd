extends RefCounted
const House = preload("res://career/station_house.gd")
const Saves = preload("res://career/saves.gd")
const UtilityCheck = preload("res://career/check_utilities.gd")
var errors: Array[String] = []
var checks := 0
var results := {}

func expect(ok: bool, message: String) -> bool:
	checks += 1
	if not ok: errors.append(message)
	return ok

func snapshot(h) -> Dictionary:
	return JSON.parse_string(JSON.stringify(Saves.snapshot(h)))

func close(h):
	var opening_cash: int = h.cash
	expect(h.start_day(),"The maintenance comparison can begin at dawn")
	for tick in 4000:
		if h.phase<0: break
		h.tick()
	expect(h.phase<0 and h.cash==opening_cash+h.receipt.net,"Actual cash tracks every daily repair comparison")
	return h.receipt

func inspection_and_queue():
	var h := House.new()
	for i in House.Maintenance.INSPECTION_INTERVAL-1:
		var r: Dictionary = close(h)
		expect(h.maintenance.orders.is_empty() and not r.has("repair_wages"),"The opening week has no premature failure or charge")
	var due = Saves.restore(snapshot(h))
	if not expect(due!=null and due.maintenance.next_inspection==h.day,"The inspection date survives a save on the morning it is due"): return
	var seventh: Dictionary = close(h)
	close(due)
	if not expect(h.day==8 and h.maintenance.orders.size()==1 and h.maintenance.orders==due.maintenance.orders and seventh.repair_backlog==1,"A used, healthy tenant reports one reproducible fault at the first weekly inspection"): return
	var first: int = h.maintenance.orders.keys()[0]
	expect(h.maintenance.orders[first]==8 and h.ROOMS.has(h.rooms[first]),"The automatically reported order has a real tenant and opening day")
	var untouched: Dictionary = close(h)
	expect(h.maintenance.orders.keys()==[first] and untouched.repair_wages==0 and untouched.repairs_completed==0 and untouched.repair_lost_income>0,"An understaffed order stays with its original tenant and reduces actual income")
	var later: int = 4 if first!=4 else 5
	expect(h.maintenance.report(h,later) and h.maintenance.ordered_units()[0]==first,"Newer requests go behind the original fault")
	expect(not h.maintenance.report(h,first) and not h.maintenance.report(h,0) and not h.maintenance.report(h,3),"Duplicate, lobby and empty-bay reports are rejected")
	expect(not h.set_technicians(-1) and not h.set_technicians(4) and h.set_technicians(1),"Staffing has a bounded planning-only budget")
	h.start_day()
	expect(not h.set_technicians(0) and not h.maintenance.report(h,5),"The active day's staffing and fault schedule are fixed")
	expect(h.maintenance.by_person.size()==1 and h.maintenance.technician_for(first)>=0 and h.maintenance.technician_for(later)==-1,"A single morning shift takes the oldest of two calls")
	for tick in 4000:
		if h.phase<0: break
		h.tick()
	expect(h.receipt.repairs_completed==1 and h.maintenance.orders.keys()==[later],"One technician clears exactly one assigned overhaul")
	var original_cash := h.cash
	expect(h.demolish(later) and not h.maintenance.orders.has(later) and h.cash==original_cash-House.Plan.CLEAR_COST,"Demolishing a bay removes its equipment and report at the ordinary cost")
	expect(h.build_unit(later,"Office") and h.maintenance.state(later).is_empty(),"A replacement tenant gets a healthy air handler")
	var idle: Dictionary = close(h)
	expect(idle.repair_wages==120 and idle.repairs_completed==0 and idle.repair_lost_income==0,"A retained technician is paid on an idle day without inventing a repair")
	results["weekly_report"] = {"unit":first,"reported_on":8,"unrepaired_loss":untouched.repair_lost_income}

func crew_routes():
	var h := House.new()
	h.set_mode("night_shift")
	var floor_id := House.NightShift.HOTEL_FLOOR
	var hotel := h.layout.anchor(floor_id,House.NightShift.HOTEL_COLUMN)
	var bank := h.transport.extra_at(House.NightShift.BANK_COLUMN)
	h.transport.set_bank_access(h,bank,1)
	h.transport.set_bank_schedule(h,bank,0)
	h.maintenance.report(h,hotel)
	h.set_technicians(1)
	var isolated = Saves.restore(snapshot(h))
	if not expect(isolated!=null,"The hotel and its reserved upper bank survive before dispatch"): return
	isolated.transport.toggle_bank_stop(isolated,bank,floor_id)
	var blocked: Dictionary = close(isolated)
	expect(blocked.repairs_completed==0 and blocked.repair_misses==1 and blocked.repair_wages==120 and isolated.maintenance.orders.has(hotel),"A paid technician on an unreachable floor records a missed trip and leaves the work open")
	expect(isolated.maintenance.state(hotel)=="unreachable" and not isolated.maintenance.arrived_at.has(hotel),"There is no remote repair or fictitious arrival")
	h.start_day()
	var person := h.maintenance.technician_for(hotel)
	var boarded := false
	var transferred := false
	var working := false
	for tick in 4000:
		if h.phase<0: break
		h.tick()
		if h.phase>=0 and h.maintenance.state(hotel)=="working":
			working = h.current_unit[person]==hotel
		if h.phase!=0 or not h.cohort_started: continue
		for id in h.trips.size():
			if h.trips[id][0]!=person: continue
			var upper: int = h.sim.first_extra_bank+bank
			if h.sim.bank_for[id]==upper and h.sim.ride_from[id]==House.NightShift.TRANSFER_FLOOR and h.sim.transfer_from_bank[id]>=0:
				transferred = true
			if h.sim.state[id]==h.sim.RIDING and h.sim.bank_for[id]==upper:
				boarded = h.sim.bank_staff_only(upper)
	var arrived: int = h.maintenance.arrived_at.get(hotel,-1)
	var done: int = h.maintenance.completed_at.get(hotel,-1)
	expect(boarded and transferred and working and arrived>=420 and done-arrived==House.Maintenance.WORK_MINUTES,"The assigned technician transfers to an actual staff-only upper car and repairs in the hotel for the full work period")
	expect(h.receipt.repairs_completed==1 and h.receipt.repair_backlog==0 and h.current_unit[person]==0,"The working technician removes the fault and returns to the street by ordinary transport")
	results["service_bank"] = {"reserved_car":boarded,"transfer":transferred,"arrival":arrived,"completion":done,"on_site":working}

func power_and_tenants():
	var healthy = UtilityCheck.new().expanded_station()
	var broken = Saves.restore(snapshot(healthy))
	if not expect(broken!=null,"The underpowered shop is a valid ordinary career"): return
	var shop := 11
	broken.maintenance.report(broken,shop)
	var normal: Dictionary = close(healthy)
	var failed: Dictionary = close(broken)
	var due: int = roundi(normal.retail_sales*House.Maintenance.INCOME_LOSS)
	expect(normal.utility_lost_sales>0 and normal.utility_lost_sales==failed.utility_lost_sales,"Power cuts are billed once and preserved in both comparisons")
	expect(due>0 and failed.repair_lost_income==due and failed.retail_sales+due==normal.retail_sales and failed.net+due==normal.net,"The shop's repair credit is computed only on actual after-power receipts")
	var h := House.new("waterfront")
	h.maintenance.report(h,2)
	h.maintenance.report(h,4)
	h.maintenance.report(h,6)
	h.set_technicians(3)
	var result: Dictionary = close(h)
	expect(result.repairs_completed==3 and result.repair_wages==360 and h.maintenance.by_person.size()==3,"Three workers can make independent visits to apartment, office and hotel tenants")
	results["after_power"] = {"original_shop_income":normal.retail_sales,"repair_credit":due,"power_loss":failed.utility_lost_sales}

func validation():
	var h := House.new()
	h.set_technicians(2)
	h.maintenance.report(h,4)
	h.maintenance.report(h,5)
	var good := snapshot(h)
	for value in [null,{},{"crew":4,"next_inspection":7,"orders":[]},{"crew":1,"next_inspection":999,"orders":[]}]:
		var invalid := good.duplicate(true)
		invalid.maintenance = value
		expect(Saves.restore(invalid)==null,"Malformed repair schedules are rejected")
	for rows in [[[0,1]],[[3,1]],[[4,1],[4,1]],[[4,2]],[[4.5,1]],[[99999,1]]]:
		var invalid := good.duplicate(true)
		invalid.maintenance.orders = rows
		expect(Saves.restore(invalid)==null,"Only unique, built tenant units can have dated orders")
	var mature := good.duplicate(true)
	mature.erase("maintenance")
	mature.day = 21
	var older = Saves.restore(mature)
	if expect(older!=null,"A mature pre-maintenance tower imports"):
		var r: Dictionary = close(older)
		expect(not r.has("repair_wages") and older.maintenance.orders.is_empty() and older.maintenance.next_inspection==28,"A previous-version tower gets a full inspection interval after migration")
		var continued = Saves.restore(snapshot(older))
		expect(continued!=null and continued.maintenance.next_inspection==28,"Saving again preserves the grandfathered inspection date")
	close(h)
	var statement := snapshot(h)
	for field in ["repair_wages","repairs_completed","repair_misses","repair_backlog","repair_lost_income"]:
		var invalid := statement.duplicate(true)
		invalid.ledger.erase(field)
		expect(Saves.restore(invalid)==null,"The saved maintenance account must be complete")
	var invalid := statement.duplicate(true)
	invalid.ledger.repair_wages = 121
	expect(Saves.restore(invalid)==null,"A wage unrelated to an actual shift is rejected")

func run() -> Array[String]:
	inspection_and_queue()
	crew_routes()
	power_and_tenants()
	validation()
	return errors
