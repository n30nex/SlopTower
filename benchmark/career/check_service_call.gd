extends RefCounted
const House = preload("res://career/station_house.gd")
const ServiceCall = preload("res://career/service_call.gd")
const Saves = preload("res://career/saves.gd")

var errors: Array[String] = []
var results := {}
var district := ""

func expect(condition: bool, message: String):
	if not condition: errors.append("%s - %s" % [district,message])

func round_trip(h):
	return Saves.restore(JSON.parse_string(JSON.stringify(Saves.snapshot(h))))

func finish_started_day(h):
	for tick in 1500:
		if h.phase < 0: return
		h.tick()

func operate(h, unit: int, check_active_save := false) -> Dictionary:
	var opening: int = h.cash
	if not h.start_day():
		expect(false,"The scenario can open its operating day")
		return {}
	var maintenance = h.maintenance
	var person: int = maintenance.technician_for(unit)
	var outbound := false
	var inbound := false
	var at_work := false
	var mirror = null
	var saved_minute := -1
	for tick in 1500:
		if h.phase < 0: break
		h.tick()
		if h.phase < 0 or person < 0: continue
		if h.cohort_started and h.phase in [0,3] and not (outbound and inbound):
			for trip_id in h.trips.size():
				var trip: Array = h.trips[trip_id]
				if trip[0]!=person or h.sim.state[trip_id]!=h.sim.RIDING: continue
				if trip[1]==0 and trip[2]==unit: outbound = true
				if trip[1]==unit and trip[2]==0: inbound = true
				break
		if maintenance.state(unit)!="working": continue
		at_work = h.current_unit[person]==unit and h.person_role(person)=="Repair technician"
		if not check_active_save or saved_minute>=0: continue
		if h.clock_minute < maintenance.arrived_at[unit]+20: continue
		saved_minute = h.clock_minute
		mirror = round_trip(h)
		expect(mirror!=null,"A mid-job save reloads while the technician is repairing the equipment")
		if mirror!=null:
			expect(mirror.maintenance.state(unit)=="working" and mirror.current_unit[person]==unit and
				mirror.maintenance.technician_for(unit)==person and mirror.maintenance.due_at[unit]==maintenance.due_at[unit] and
				mirror.maintenance.arrived_at[unit]==maintenance.arrived_at[unit] and mirror.clock_minute==saved_minute,
				"The restored technician resumes in the same office with the same arrival and completion time")
	expect(h.phase<0,"The simulated visit reaches the next dawn")
	if h.phase>=0: return {}
	var r: Dictionary = h.receipt
	expect(h.cash==opening+r.net and r.net==r.rents+r.sales-r.upkeep,"The day's rents, sales and operating costs reconcile to actual cash")
	if check_active_save:
		expect(mirror!=null and saved_minute>=0,"The matched playthrough includes a save made partway through the repair")
		if mirror!=null:
			finish_started_day(mirror)
			expect(Saves.snapshot(mirror)==Saves.snapshot(h),"Finishing the repair after reload gives the identical next-day plan and ledger")
	return {"outbound":outbound,"inbound":inbound,"worked":at_work,"assigned":person>=0,
		"arrived":maintenance.arrived_at.get(unit,-1),"completed":maintenance.completed_at.get(unit,-1),
		"saved_minute":saved_minute,"statement":r}

func run() -> Array[String]:
	for site: String in House.Sites.IDS:
		district = House.Sites.title(site)
		var deferred := House.new(site)
		deferred.set_mode("service_call")
		check_comparison(deferred)
	return errors

func check_comparison(deferred):
	var floor := ServiceCall.OFFICE_FLOOR
	var unit: int = deferred.layout.anchor(floor,ServiceCall.OFFICE_COLUMN)
	var reported: bool = deferred.maintenance.orders.has(unit)
	expect(deferred.phase<0 and deferred.day==1 and not deferred.creative and deferred.rooms[unit]=="Office" and
		deferred.occupancy[unit]>0 and deferred.stops[floor] and reported,"The furnished career opens with a paying office, a public lift and a real reported fault")
	if not reported: return
	expect(deferred.maintenance.orders[unit]==deferred.day,"The original work order retains its reporting day")
	var opening_cash: int = deferred.cash
	var repaired = round_trip(deferred)
	expect(repaired!=null,"The ready-to-open work order survives a planning save")
	if repaired==null: return
	expect(repaired.set_technicians(1),"One technician can be scheduled during planning")
	var waiting := operate(deferred,unit)
	var fixed := operate(repaired,unit,true)
	var healthy := operate(House.new(deferred.site_id),unit)
	if waiting.is_empty() or fixed.is_empty() or healthy.is_empty(): return
	var before: Dictionary = waiting.statement
	var after: Dictionary = fixed.statement
	var normal: Dictionary = healthy.statement
	expect(not waiting.assigned and deferred.maintenance.orders.has(unit) and before.repair_backlog==1 and
		before.repairs_completed==0 and before.repair_wages==0 and before.repair_lost_income>0,
		"An unstaffed office loses real billings and carries its open order into the next day")
	expect(fixed.outbound and fixed.worked and fixed.inbound and fixed.completed-fixed.arrived==repaired.maintenance.WORK_MINUTES,
		"The scheduled technician rides to 03A, spends the full repair time with the tenant and rides back to the lobby")
	expect(after.repair_backlog==0 and after.repairs_completed==1 and after.repair_misses==0 and
		not repaired.maintenance.orders.has(unit) and after.repair_wages==repaired.maintenance.WAGE,
		"One completed work order removes the fault and posts one technician shift")
	var reduction: int = before.repair_lost_income-after.repair_lost_income
	var delta: int = after.net-before.net
	expect(normal.office_rent-before.office_rent==before.repair_lost_income and
		normal.office_rent-after.office_rent==after.repair_lost_income and after.repair_lost_income>0,
		"The office receives full rent without a fault and a credit only for lost service with a technician")
	expect(reduction>after.repair_wages and after.office_rent-before.office_rent==reduction,
		"Timely repair restores the affected office's rent by more than the technician's wage")
	expect(after.upkeep-before.upkeep==after.repair_wages and after.sales==before.sales and
		delta==reduction-after.repair_wages and repaired.cash-deferred.cash==delta,
		"The day-one cash advantage is recovered billings less the single additional wage")
	var open_again = round_trip(deferred)
	var fixed_again = round_trip(repaired)
	expect(open_again!=null and fixed_again!=null,"Both day-two alternatives reload their actual planning state")
	if open_again==null or fixed_again==null: return
	expect(open_again.maintenance.orders.has(unit) and open_again.maintenance.orders[unit]==1 and
		not fixed_again.maintenance.orders.has(unit),"Saving preserves the age of the outstanding order and the completed repair")
	expect(fixed_again.set_technicians(0) and open_again.set_technicians(1),"Day-two staffing can end a finished shift or start a delayed one")
	var quiet := operate(fixed_again,unit)
	var recovery := operate(open_again,unit)
	if quiet.is_empty() or recovery.is_empty(): return
	expect(quiet.statement.get("repairs_completed",0)==0 and quiet.statement.get("repair_wages",0)==0 and
		quiet.statement.get("repair_lost_income",0)==0 and not fixed_again.maintenance.orders.has(unit),
		"The repaired office earns its next day's rent without repeating the charge, wage or repair")
	expect(recovery.outbound and recovery.worked and recovery.inbound and recovery.statement.repairs_completed==1 and
		recovery.statement.repair_backlog==0 and not open_again.maintenance.orders.has(unit),
		"The player can recover a missed first morning by sending the next day's technician to the original request")
	results[deferred.site_id] = {"opening_cash":opening_cash,"healthy_office_rent":normal.office_rent,"unrepaired_loss":before.repair_lost_income,
		"repaired_loss":after.repair_lost_income,"recovered_rent":reduction,"wage":after.repair_wages,
		"net_before":before.net,"net_after":after.net,"cash_advantage":delta,"arrival_minute":fixed.arrived,
		"completion_minute":fixed.completed,"saved_minute":fixed.saved_minute,"delayed_completion":recovery.completed,
		"next_day_full_service_rent":quiet.statement.office_rent}
