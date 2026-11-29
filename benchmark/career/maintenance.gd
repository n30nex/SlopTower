extends RefCounted
## Each technician takes one air-handler call per shift. Dispatch and arrival
## use the tower's passenger simulation. Hours offline reduce tenant billings.
const MAX_CREW := 3
const WAGE := 120
const WORK_MINUTES := 90
const BUSINESS_START := 480
const BUSINESS_END := 1020
const SHIFT_END := 1040
const INSPECTION_INTERVAL := 7
const INCOME_LOSS := .45
const COMFORT_LOSS := 20

var crew := 0
var next_inspection := INSPECTION_INTERVAL
var orders := {} # Unit -> day reported, including jobs dispatched but not complete.
var by_person := {}
var assigned := {} # Unit -> technician's actual traveler ID.
var arrived_at := {}
var due_at := {}
var completed_at := {}
var unreachable := {}
var lost_income := 0
var misses := 0
var revision := 0

func report(h, unit: int) -> bool:
	if h.phase>=0 or unit<=0 or unit>=h.rooms.size() or not h.ROOMS.has(h.rooms[unit]) or orders.has(unit):
		return false
	remove_unit(unit)
	orders[unit] = h.day
	revision += 1
	return true

func remove_unit(unit: int):
	if not orders.has(unit) and not assigned.has(unit) and not completed_at.has(unit): return
	if assigned.has(unit): by_person.erase(assigned[unit])
	for group: Dictionary in [orders,assigned,arrived_at,due_at,completed_at,unreachable]: group.erase(unit)
	revision += 1

func set_crew(h, count: int) -> bool:
	if h.phase>=0 or count<0 or count>MAX_CREW or count==crew: return false
	crew = count
	return true

func prepare(h):
	by_person.clear()
	assigned.clear()
	arrived_at.clear()
	due_at.clear()
	completed_at.clear()
	unreachable.clear()
	lost_income = 0
	misses = 0
	revision += 1
	if crew==0 or orders.is_empty(): return
	var queue := ordered_units()
	for index in mini(crew,queue.size()):
		var unit: int = queue[index]
		var person: int = h.home.size()
		by_person[person] = unit
		assigned[unit] = person
		h.home.append(unit)
		h.current_unit.append(0)

func ordered_units() -> Array:
	var queue := orders.keys()
	queue.sort_custom(func(a,b): return orders[a]<orders[b] or (orders[a]==orders[b] and a<b))
	return queue

func technician_for(unit: int) -> int:
	return assigned.get(unit,-1)

func arrive(h, person: int, destination: int, reached: bool):
	var unit: int = by_person[person]
	if not reached:
		misses += 1
		if destination==unit: unreachable[unit] = true
	elif destination==unit:
		arrived_at[unit] = h.clock_minute
		if h.clock_minute+WORK_MINUTES<=SHIFT_END: due_at[unit] = h.clock_minute+WORK_MINUTES
	revision += 1

func work(h):
	for unit: int in due_at:
		if not orders.has(unit) or h.clock_minute<due_at[unit]: continue
		completed_at[unit] = h.clock_minute
		orders.erase(unit)
		revision += 1

func state(unit: int) -> String:
	if completed_at.has(unit): return "repaired"
	if not orders.has(unit): return ""
	if unreachable.has(unit): return "unreachable"
	if due_at.has(unit): return "working"
	if arrived_at.has(unit): return "open"
	if assigned.has(unit): return "assigned"
	return "open"

func offline_fraction(unit: int) -> float:
	if orders.has(unit): return 1.0
	if not completed_at.has(unit): return 0.0
	return clampf(float(completed_at[unit]-BUSINESS_START)/(BUSINESS_END-BUSINESS_START),0.0,1.0)

func quality_loss(unit: int) -> int:
	return roundi(COMFORT_LOSS*offline_fraction(unit))

func collect(unit: int, supplied_revenue: int) -> int:
	var lost := roundi(supplied_revenue*INCOME_LOSS*offline_fraction(unit))
	lost_income += lost
	return supplied_revenue-lost

func inspect(h):
	if h.day<next_inspection: return
	next_inspection = h.day+INSPECTION_INTERVAL
	var active_units: Array[int] = []
	for unit: int in h.units_in_use():
		if orders.has(unit) or completed_at.has(unit) or not h.ROOMS.has(h.rooms[unit]): continue
		var visitors: int = h.venues.records.get(unit,{}).get("admitted",0)
		var viewing: Dictionary = h.condos.viewing_by_unit.get(unit,{})
		if h.attempted[unit]>h.missed[unit] or h.visits[unit]>0 or visitors>0 or viewing.get("arrived",false):
			active_units.append(unit)
	if active_units.is_empty(): return
	var unit: int = active_units[posmod(h.day/INSPECTION_INTERVAL-1,active_units.size())]
	orders[unit] = h.day+1
	revision += 1

func ledger() -> Dictionary:
	if crew==0 and orders.is_empty() and completed_at.is_empty(): return {}
	return {"repair_wages":crew*WAGE,"repair_lost_income":lost_income,"repairs_completed":completed_at.size(),
		"repair_misses":misses,"repair_backlog":orders.size()}

static func clock(minute: int) -> String:
	return "%02d:%02d" % [posmod(minute,1440)/60,posmod(minute,60)]

func status(_h, unit: int) -> String:
	match state(unit):
		"open":
			if arrived_at.has(unit):
				return "Air handler offline. Technician arrived at %s, too late for the %d-minute job." % [clock(arrived_at[unit]),WORK_MINUTES]
			return "Air handler offline since day %d. A technician needs %d minutes on site." % [orders[unit],WORK_MINUTES]
		"assigned": return "Air handler offline. A repair technician is assigned to this bay."
		"unreachable": return "Air handler offline. The technician could not reach this bay. Check the staff route."
		"working": return "Air handler repair underway. Arrived %s · due %s." % [clock(arrived_at[unit]),clock(due_at[unit])]
		"repaired": return "Air handler back in service. Repair completed at %s." % clock(completed_at[unit])
	return ""

func summary(h) -> String:
	var progress := "%d open" % orders.size()
	var working := due_at.size()-completed_at.size()
	if h.phase>=0 and working>0: progress += " · %d under repair" % working
	return "%s · Next inspection at the close of day %d" % [progress,maxi(h.day,next_inspection)]

func snapshot(h) -> Dictionary:
	if orders.is_empty() and crew==0 and next_inspection==INSPECTION_INTERVAL and h.day<INSPECTION_INTERVAL:
		return {}
	var rows := []
	var ids := orders.keys()
	ids.sort()
	for unit: int in ids: rows.append([unit,orders[unit]])
	return {"crew":crew,"next_inspection":maxi(h.day,next_inspection),"orders":rows}

static func integer(value, minimum: int, maximum: int) -> bool:
	return (value is int or value is float) and is_finite(float(value)) and value==floorf(value) and value>=minimum and value<=maximum

func restore(data, h) -> bool:
	if not data is Dictionary or not integer(data.get("crew"),0,MAX_CREW): return false
	if not integer(data.get("next_inspection"),h.day,h.day+INSPECTION_INTERVAL): return false
	var rows = data.get("orders")
	if not rows is Array or rows.size()>h.rooms.size(): return false
	var restored := {}
	for row in rows:
		if not row is Array or row.size()!=2 or not integer(row[0],1,h.rooms.size()-1) or not integer(row[1],1,h.day): return false
		var unit := int(row[0])
		if not h.ROOMS.has(h.rooms[unit]) or restored.has(unit): return false
		restored[unit] = int(row[1])
	crew = int(data.crew)
	next_inspection = int(data.next_inspection)
	orders = restored
	revision += 1
	return true
