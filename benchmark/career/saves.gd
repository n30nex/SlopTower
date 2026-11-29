extends RefCounted
const House = preload("res://career/station_house.gd")
const Plan = preload("res://career/floor_plan.gd")
const MAX_REPLAY_TICKS := 1000000
# Each operating stroke adds at least a floor tile, room, stair or local stop.
const MAX_LIVE_STROKES := 2*Plan.LEVELS*(Plan.EAST-Plan.WEST+1)

static func unit_state(h, unit: int) -> Array:
	return [h.rooms[unit],h.rent[unit],h.occupancy[unit],h.satisfaction[unit],h.findings[unit]]

static func snapshot(h) -> Dictionary:
	if h.phase < 0: return planning_snapshot(h)
	var state := {"schema":6,"dawn":h.dawn_checkpoint.duplicate(true),"elapsed_ticks":h.elapsed_ticks,
		"phase":h.phase,"clock_minute":h.clock_minute,"night_stage":h.night_stage,"cohort_started":h.cohort_started,"transit_tick":h.sim.now}
	if not h.live_build_events.is_empty():
		state["live_build_events"] = h.live_build_events.duplicate(true)
	state["checksum"] = replay_checksum(state)
	return state

static func planning_snapshot(h) -> Dictionary:
	var units := []
	for i in range(h.floors_built * 2):
		units.append(unit_state(h,i))
	var p: Plan = h.layout
	var decks := []
	var frontage := []
	var tenants := []
	for f in h.floors_built:
		decks.append([p.left[f],p.right[f],p.stair_columns[f],p.escalator_columns[f]])
		for unit: int in p.units_on(f):
			if h.rooms[unit] == "Empty": continue
			if unit >= Plan.ORIGINAL: tenants.append([unit,p.width(unit),unit_state(h,unit),h.operations.dirty[unit]])
			elif p.width(unit) != 4: frontage.append([unit,p.width(unit)])
	var plan := {"decks":decks,"frontage":frontage,"tenants":tenants,"entrance":p.lobby_column,
		"lift":p.lift_installed,"shaft":p.lift_column,"express_column":p.express_column,"shaft_top":maxi(p.lift_top,h.stops.slice(0,h.floors_built).rfind(true))}
	var banks := []
	for bank: Dictionary in h.transport.extra_banks:
		var saved := bank.duplicate()
		saved.access = bank.get("access",0)
		saved.stops = bank.stops.slice(0,h.floors_built)
		banks.append(saved)
	var saved_plan := {"schema":5,"floor_plan":plan,"extra_banks":banks,"creative":h.creative,"site_id":h.site_id,"day":h.day,"floors":h.floors_built,"cash":h.cash,"rating":h.rating,"cars":h.cars,
		"stops":h.stops.slice(0,h.floors_built),"stairs":h.stairs.slice(0,h.floors_built),"units":units,"ledger":h.receipt.duplicate(),
		"express_stops":h.transport.express_stops.slice(0,h.floors_built),"venues":h.venues.snapshot(),"debt":h.credit.principal,
		"escalator_links":h.transport.escalator_links.slice(0,h.floors_built),
		"utilities":h.utilities.snapshot(),
		"housekeeping":{"crew":h.operations.crew,"dirty":Array(h.operations.dirty.slice(0,h.floors_built*2))}}
	if not h.condos.deeds.is_empty(): saved_plan["condo_deeds"] = h.condos.snapshot()
	var basement: Dictionary = h.substructure.snapshot()
	if not basement.is_empty(): saved_plan["basement"] = basement
	var gate_history: Dictionary = h.concourse.snapshot_history(h)
	if not gate_history.is_empty(): saved_plan["concourse_history"] = gate_history
	var civic: Dictionary=h.civic.snapshot(h)
	if not civic.is_empty(): saved_plan["civic_review"]=civic
	var playbills: Dictionary = h.venues.programs.snapshot(h)
	if not playbills.is_empty(): saved_plan["show_programs"] = playbills
	var maintenance: Dictionary = h.maintenance.snapshot(h)
	if not maintenance.is_empty(): saved_plan["maintenance"] = maintenance
	return saved_plan

static func integer(v, low: int, high: int) -> bool:
	return (v is int or v is float) and is_finite(float(v)) and float(v) == floorf(float(v)) and v >= low and v <= high

static func read_unit(h, i: int, u) -> bool:
	if not u is Array or u.size() != 5 or not u[0] is String: return false
	var kind: String = u[0]
	if kind != "Empty" and kind != "Lobby" and not House.ROOMS.has(kind): return false
	var cap: int = House.ROOMS[kind][1] if House.ROOMS.has(kind) else 0
	if not integer(u[1],0,2) or not integer(u[2],0,cap) or not integer(u[3],0,100): return false
	if not u[4] is String or u[4].length() > 320: return false
	h.rooms[i] = kind
	h.rent[i] = int(u[1])
	h.occupancy[i] = int(u[2])
	h.satisfaction[i] = int(u[3])
	h.findings[i] = u[4]
	return true

static func valid_column(col) -> bool:
	return integer(col,Plan.WEST,Plan.EAST-1) or integer(col,Plan.DEFAULT_COLUMN,Plan.DEFAULT_COLUMN)

static func read_plan(h, data) -> bool:
	if not data is Dictionary: return false
	var p: Plan = h.layout
	var floors: int = h.floors_built
	if not integer(data.get("entrance"),Plan.WEST,Plan.EAST-1) or not data.get("lift") is bool: return false
	if not valid_column(data.get("shaft")) or not integer(data.get("shaft_top"),0,floors-1): return false
	p.lobby_column = int(data.entrance)
	p.lift_installed = data.lift
	p.lift_column = int(data.shaft)
	if not valid_column(data.get("express_column",Plan.DEFAULT_COLUMN)): return false
	p.express_column = int(data.get("express_column",Plan.DEFAULT_COLUMN))
	p.lift_top = int(data.shaft_top)
	if not data.get("decks") is Array or data.decks.size() != floors: return false
	for f in floors:
		var d = data.decks[f]
		if not d is Array or d.size() != 4: return false
		if not integer(d[0],Plan.WEST,Plan.EAST-1) or not integer(d[1],int(d[0]),Plan.EAST): return false
		if not valid_column(d[2]) or not valid_column(d[3]): return false
		p.left[f] = int(d[0])
		p.right[f] = int(d[1])
		p.stair_columns[f] = int(d[2])
		p.escalator_columns[f] = int(d[3])
		if f > 0 and not p.covers(f-1,p.left[f],p.right[f]): return false
	if not data.get("frontage") is Array or data.frontage.size() > floors*2: return false
	for row in data.frontage:
		if not row is Array or row.size()!=2 or not integer(row[0],0,floors*2-1) or not integer(row[1],1,Plan.EAST-Plan.WEST): return false
		var unit := int(row[0])
		if int(row[1])==4 or h.rooms[unit]=="Empty" or p.widths.has(unit): return false
		p.remember(unit,int(row[1]))
	if not data.get("tenants") is Array or data.tenants.size() > floors*(Plan.EAST-Plan.WEST): return false
	for row in data.tenants:
		if not row is Array or row.size()!=4 or not integer(row[0],Plan.ORIGINAL,Plan.SLOTS-1) or not integer(row[1],1,Plan.EAST-Plan.WEST): return false
		var unit := int(row[0])
		if Plan.floor_of(unit)>=floors or h.rooms[unit]!="Empty" or not read_unit(h,unit,row[2]) or not House.ROOMS.has(h.rooms[unit]): return false
		var vacancies: int = House.ROOMS.Hotel[1]-h.occupancy[unit] if h.rooms[unit]=="Hotel" else 0
		if not integer(row[3],0,vacancies): return false
		p.remember(unit,int(row[1]))
		h.operations.dirty[unit] = int(row[3])
	for f in floors:
		var filled := {}
		for unit: int in p.units_on(f):
			if h.rooms[unit]=="Empty": continue
			var col := p.column_of(unit)
			if p.anchor(f,col)!=unit or not p.covers(f,col,col+p.width(unit)): return false
			for tile in range(col,col+p.width(unit)):
				if filled.has(tile): return false
				filled[tile] = true
	if h.rooms[0] == "Empty":
		return floors == 1 and p.left[0] == p.right[0] and not p.lift_installed
	return true

static func read_banks(h, values) -> bool:
	if not values is Array or values.size() > h.transport.MAX_BANKS: return false
	var floors: int = h.floors_built
	var restored: Array[Dictionary] = []
	var columns := {}
	for row in values:
		if not row is Dictionary or not integer(row.get("column"),Plan.WEST,Plan.EAST-1): return false
		if not integer(row.get("bottom"),0,floors-2) or not integer(row.get("top"),int(row.bottom)+1,floors-1): return false
		if not integer(row.get("cars"),1,h.transport.MAX_BANK_CARS) or not integer(row.get("schedule"),0,h.transport.BANK_SCHEDULES.size()-1): return false
		if not integer(row.get("access",0),0,h.transport.BANK_ACCESS.size()-1): return false
		if not row.get("stops") is Array or row.stops.size()!=floors: return false
		var col := int(row.column)
		var bottom := int(row.bottom)
		var top := int(row.top)
		if columns.has(col) or h.layout.main_shaft_in(h,col,bottom): return false
		var stops: Array[bool] = []
		stops.resize(House.LEVELS)
		for f in floors:
			if not row.stops[f] is bool: return false
			if f >= bottom and f <= top:
				if not h.layout.covers(f,col,col+1): return false
			elif row.stops[f]: return false
			stops[f] = row.stops[f]
		columns[col] = true
		var bank := {"column":col,"bottom":bottom,"top":top,"stops":stops,"cars":int(row.cars),
			"schedule":int(row.schedule),"access":int(row.get("access",0))}
		if bank.schedule == House.Transport.CUSTOM_HOURS:
			for key in ["opens","closes"]:
				if not integer(row.get(key),0,House.Transport.DAY_MINUTES-1): return false
				bank[key] = int(row[key])
				if bank[key] % House.Transport.CLOCK_STEP != 0: return false
			if bank.opens == bank.closes: return false
		restored.append(bank)
	h.transport.extra_banks = restored
	return true

static func restore(data):
	if not data is Dictionary or not integer(data.get("schema"),1,6): return null
	if int(data.schema)==6: return restore_operating(data)
	return restore_plan(data)

static func replay_checksum(data: Dictionary) -> String:
	# JSON parsing normalizes numbers in both in-memory and disk snapshots.
	var plan_text := JSON.stringify(JSON.parse_string(JSON.stringify(data.dawn)))
	var position := "%d/%d/%d/%d/%d/%d" % [int(data.elapsed_ticks),int(data.phase),int(data.clock_minute),
		int(data.night_stage),int(data.cohort_started),int(data.transit_tick)]
	var payload := plan_text+"\n"+position
	if data.has("live_build_events"):
		var stable_events := JSON.stringify(JSON.parse_string(JSON.stringify(data.live_build_events)))
		payload += "\nlive-build-v1\n"+stable_events
	return payload.sha256_text()

static func valid_live_cell(cell) -> bool:
	return cell is Array and cell.size()==2 and integer(cell[0],Plan.WEST,Plan.EAST-1) and integer(cell[1],0,Plan.LEVELS-1)

static func valid_live_strokes(events, ticks: int) -> bool:
	if not events is Array or events.is_empty() or events.size()>MAX_LIVE_STROKES: return false
	var previous_tick := 0
	for event in events:
		if not event is Dictionary or event.size()!=5: return false
		if not integer(event.get("tick"),previous_tick,ticks) or not integer(event.get("cost"),1,2000000000): return false
		if not event.get("tool") is String or not Plan.live_tool(event.tool): return false
		if not valid_live_cell(event.get("from")) or not valid_live_cell(event.get("to")): return false
		if event.from[1]!=event.to[1] or (event.tool in ["Shaft","Stairs"] and event.from!=event.to): return false
		previous_tick = int(event.tick)
	return true

static func advance_replay(h, target: int, latest_phase: int) -> bool:
	while h.elapsed_ticks<target:
		if h.phase<0 or h.phase>latest_phase: return false
		h.tick()
	return h.phase>=0 and h.phase<=latest_phase

static func restore_operating(data: Dictionary):
	if not data.get("dawn") is Dictionary or not integer(data.dawn.get("schema"),5,5): return null
	if not integer(data.get("elapsed_ticks"),0,MAX_REPLAY_TICKS) or not integer(data.get("phase"),0,4): return null
	var ticks := int(data.elapsed_ticks)
	var minute := mini(House.NEXT_DAWN,House.DAWN+2*ticks)
	if not integer(data.get("clock_minute"),minute,minute) or not integer(data.get("night_stage"),0,2): return null
	var maximum_substeps := ceili(House.LEVELS/12.0)*ticks
	if not data.get("cohort_started") is bool or not integer(data.get("transit_tick"),0,maximum_substeps): return null
	if data.has("live_build_events") and not valid_live_strokes(data.live_build_events,ticks): return null
	if not data.get("checksum") is String or data.checksum.length()!=64 or replay_checksum(data)!=data.checksum: return null
	var h = restore_plan(data.dawn)
	if h==null: return null
	# An in-progress show written by an earlier release keeps its original
	# audience, public journey IDs and evening accounting through that dawn.
	h.venues.programs.legacy_day = not data.dawn.has("show_programs")
	if not h.start_day(): return null
	h.dawn_checkpoint=data.dawn.duplicate(true)
	# Apply each stroke after its elapsed tick, before the next one. Multiple
	# purchases at the same instant retain their geometric and financial order.
	var phase := int(data.phase)
	for event: Dictionary in data.get("live_build_events",[]):
		if not advance_replay(h,int(event.tick),phase): return null
		var origin := Vector2i(int(event.from[0]),int(event.from[1]))
		var destination := Vector2i(int(event.to[0]),int(event.to[1]))
		var purchase: Dictionary = h.layout.apply(h,event.tool,origin,destination)
		if not purchase.ok or purchase.cost!=event.cost: return null
	if not advance_replay(h,ticks,phase): return null
	if h.phase!=int(data.phase) or h.clock_minute!=minute or h.night_stage!=int(data.night_stage): return null
	if h.cohort_started!=data.cohort_started or h.sim.now!=int(data.transit_tick): return null
	return h

static func restore_plan(data):
	if not data is Dictionary or not integer(data.get("schema"),1,5): return null
	var site = data.get("site_id","interchange")
	if not site is String or site not in House.Sites.IDS: return null
	for rule in [["day",1,10000000],["floors",1,House.LEVELS],["cash",-2000000000,2000000000],["cars",1,3],["rating",1,5 if data.schema >= 3 else 2]]:
		if not integer(data.get(rule[0]),rule[1],rule[2]): return null
	if not data.get("creative",false) is bool: return null
	if not data.get("stops") is Array: return null
	var stored: int = data.stops.size()
	if stored < data.floors or stored > House.LEVELS: return null
	for name in ["stops","stairs"]:
		if not data.get(name) is Array or data[name].size() != stored: return null
		for value in data[name]:
			if not value is bool: return null
	if not data.stops[0] or not data.get("units") is Array or data.units.size() != stored*2: return null
	var h := House.new(site)
	h.rooms.fill("Empty")
	h.occupancy.fill(0)
	h.stops.fill(false)
	h.stairs.fill(false)
	for i in data.units.size():
		if not read_unit(h,i,data.units[i]): return null
		var kind: String = h.rooms[i]
		if i == 0 and kind != "Lobby" and not (data.schema >= 4 and kind == "Empty"): return null
		if i > 0 and kind == "Lobby" or i >= int(data.floors)*2 and kind != "Empty": return null
	if not data.get("ledger") is Dictionary: return null
	if not data.ledger.is_empty():
		for key in ["day","rents","sales","upkeep","net","quality","unreachable","population"]:
			if not integer(data.ledger.get(key),-2000000000,2000000000): return null
			h.receipt[key] = int(data.ledger[key])
		if data.ledger.has("service_construction"):
			if not integer(data.ledger.service_construction,1,2000000000): return null
			h.receipt["service_construction"] = int(data.ledger.service_construction)
		var condo_keys := ["condo_sales","condo_dues","condo_closings","condo_upkeep"]
		if condo_keys.any(func(key): return data.ledger.has(key)):
			for key in condo_keys:
				if not integer(data.ledger.get(key),0,2000000000): return null
				h.receipt[key] = int(data.ledger[key])
			var count: int = h.receipt.condo_closings
			if h.receipt.condo_sales < count*House.CondoMarket.ASKING.front() or h.receipt.condo_sales > count*House.CondoMarket.ASKING.back(): return null
			if h.receipt.condo_dues%House.CondoMarket.DUES!=0 or h.receipt.condo_upkeep>h.receipt.upkeep: return null
		var property_income: int = h.receipt.get("condo_sales",0)+h.receipt.get("condo_dues",0)
		var grant:=0
		if data.ledger.has("civic_grant"):
			if not integer(data.ledger.civic_grant,0,House.CivicInspection.GRANT): return null
			grant=int(data.ledger.civic_grant)
			if grant not in [0,House.CivicInspection.GRANT]: return null
			h.receipt["civic_grant"]=grant
		if h.receipt.day+1 != data.day or h.receipt.net != h.receipt.rents+h.receipt.sales+property_income+grant-h.receipt.upkeep: return null
		for key in ["hotel_income","housekeeping","hotel_checkins","hotel_checkouts","hotel_cleaned","hotel_denied","hotel_unreachable","visitor_sales",
			"retail_sales","ticket_sales","shop_visits","show_attendance","venue_full","venue_unreachable","venue_late","interest","utility_upkeep","utility_lost_sales"]:
			if not integer(data.ledger.get(key,0),0,2000000000): return null
			h.receipt[key] = int(data.ledger.get(key,0))
		if h.receipt.hotel_income > h.receipt.rents or h.receipt.housekeeping+h.receipt.interest+h.receipt.utility_upkeep > h.receipt.upkeep: return null
		var repair_keys := ["repair_wages","repair_lost_income","repairs_completed","repair_misses","repair_backlog"]
		if repair_keys.any(func(key): return data.ledger.has(key)):
			for key: String in repair_keys:
				if not integer(data.ledger.get(key),0,2000000000): return null
				h.receipt[key] = int(data.ledger[key])
			var wages: int = h.receipt.repair_wages
			var techs: int = wages/House.Maintenance.WAGE
			if wages%House.Maintenance.WAGE!=0 or techs>House.Maintenance.MAX_CREW: return null
			if h.receipt.repairs_completed>techs or h.receipt.repair_misses>techs*2 or h.receipt.repair_backlog>Plan.SLOTS: return null
			if wages+h.receipt.housekeeping+h.receipt.interest+h.receipt.utility_upkeep>h.receipt.upkeep: return null
			if h.receipt.repair_lost_income>h.receipt.rents+h.receipt.sales: return null
		if data.ledger.has("office_rent") or data.ledger.has("apartment_rent"):
			for key in ["office_rent","apartment_rent"]:
				if not integer(data.ledger.get(key),0,2000000000): return null
				h.receipt[key] = int(data.ledger[key])
			if h.receipt.office_rent+h.receipt.apartment_rent+h.receipt.hotel_income!=h.receipt.rents: return null
		if h.receipt.visitor_sales + h.receipt.retail_sales + h.receipt.ticket_sales > h.receipt.sales: return null
		if h.receipt.retail_sales > h.receipt.shop_visits*House.Venues.PRICE.Shop or h.receipt.ticket_sales > h.receipt.show_attendance*House.Venues.PRICE["Music Hall"]: return null
		if not read_concourse_receipt(h.receipt,data.ledger): return null
		var show_keys:=["show_programs_staged","show_stayed_home","show_booking_prepaid"]
		if show_keys.any(func(key): return data.ledger.has(key)):
			for key: String in show_keys:
				if not integer(data.ledger.get(key),0,2000000000): return null
				h.receipt[key]=int(data.ledger[key])
			var district:=House.Venues.demand(h.site_id,int(h.receipt.day),"Music Hall")
			if h.receipt.show_programs_staged>h.receipt.show_attendance or h.receipt.show_stayed_home+h.receipt.show_attendance>district: return null
	h.floors_built = int(data.floors)
	if data.schema >= 4:
		if not read_plan(h,data.get("floor_plan")): return null
	else: h.layout.lift_top = h.floors_built-1
	if not h.substructure.restore(h,data.get("basement",{})): return null
	if not h.venues.restore(data.get("venues",[]),h): return null
	if not h.credit.restore(data.get("debt",0)): return null
	if not h.utilities.restore(data.get("utilities",{})): return null
	h.cash = int(data.cash)
	h.day = int(data.day)
	if not h.condos.restore(data.get("condo_deeds",[]),h): return null
	if data.has("maintenance"):
		if not h.maintenance.restore(data.maintenance,h): return null
	elif h.day>=House.Maintenance.INSPECTION_INTERVAL:
		# A mature tower from an earlier release receives a full inspection interval.
		h.maintenance.next_inspection = h.day+House.Maintenance.INSPECTION_INTERVAL
	h.cars = int(data.cars)
	h.rating = int(data.rating)
	h.creative = data.get("creative",false) if data.schema >= 3 else false
	for i in stored:
		h.stops[i] = data.stops[i]
		h.stairs[i] = data.stairs[i]
	var express = data.get("express_stops",[])
	if not express is Array or (not express.is_empty() and express.size() != stored): return null
	if not express.is_empty():
		express = express.duplicate()
		while express.size() < House.LEVELS: express.append(false)
	if not h.transport.restore_stops(express, h.floors_built): return null
	var escalators = data.get("escalator_links",[])
	if not escalators is Array or (not escalators.is_empty() and escalators.size() != stored): return null
	if not h.transport.restore_escalators(escalators,h.floors_built): return null
	if data.schema >= 4:
		for f in h.floors_built:
			var p: Plan = h.layout
			if f > 0 and h.stops[f] and (not p.lift_installed or f > p.lift_top): return null
			if p.lift_installed and f <= p.lift_top:
				var col := floori(p.lift_x()/Plan.TILE)
				if not p.covers(f,col,col+1): return null
			if h.transport.built() and f <= h.transport.express_stops.rfind(true):
				var col := floori(p.express_x()/Plan.TILE)
				if not p.covers(f,col,col+1): return null
			if h.stairs[f] or h.transport.escalator_links[f]:
				if f+1 >= h.floors_built: return null
				for x in [p.stair_x(f) if h.stairs[f] else NAN,p.escalator_x(f) if h.transport.escalator_links[f] else NAN]:
					if is_nan(x): continue
					var col := floori(x/Plan.TILE)
					if not p.covers(f+1,col,col+1): return null
	if data.schema >= 5:
		if not read_banks(h,data.get("extra_banks")): return null
	elif data.has("extra_banks") and data.extra_banks != []: return null
	if int(data.schema) >= 2:
		var service = data.get("housekeeping")
		if not service is Dictionary or not integer(service.get("crew"),0,House.HotelService.MAX_CREW): return null
		if not service.get("dirty") is Array or service.dirty.size() != stored*2: return null
		h.operations.crew = int(service.crew)
		for unit in service.dirty.size():
			var remaining: int = House.ROOMS["Hotel"][1] - h.occupancy[unit] if h.rooms[unit] == "Hotel" else 0
			if not integer(service.dirty[unit],0,remaining): return null
			h.operations.dirty[unit] = int(service.dirty[unit])
	if not h.concourse.restore_history(h,data.get("concourse_history",{})): return null
	if not h.venues.programs.restore(h,data.get("show_programs",{})): return null
	if not h.civic.restore(h,data.get("civic_review",{})): return null
	h.sim = h.make_transit([])
	h.summary = "Ready to plan day %d." % h.day
	return h

static func read_concourse_receipt(receipt: Dictionary, ledger: Dictionary) -> bool:
	var keys := ["concourse_arrivals","concourse_visits","concourse_returns","concourse_missed",
		"parking_fees","rail_receipts","concourse_upkeep"]
	if not keys.any(func(key): return ledger.has(key)): return true
	for key: String in keys:
		if not integer(ledger.get(key),0,2000000000): return false
		receipt[key] = int(ledger[key])
	if receipt.concourse_returns > receipt.concourse_visits or receipt.concourse_visits > receipt.concourse_arrivals: return false
	if receipt.concourse_missed + receipt.concourse_returns != receipt.concourse_arrivals: return false
	if receipt.concourse_missed > receipt.unreachable: return false
	if receipt.parking_fees % House.ConcourseTraffic.PARKING_FEE != 0 or receipt.rail_receipts % House.ConcourseTraffic.RAIL_FEE != 0: return false
	if receipt.parking_fees/House.ConcourseTraffic.PARKING_FEE + receipt.rail_receipts/House.ConcourseTraffic.RAIL_FEE != receipt.concourse_returns: return false
	var other_sales: int = receipt.visitor_sales + receipt.retail_sales + receipt.ticket_sales
	var accounted_costs: int = receipt.housekeeping + receipt.interest + receipt.utility_upkeep + receipt.get("repair_wages",0) + receipt.get("condo_upkeep",0)
	return receipt.parking_fees + receipt.rail_receipts + other_sales <= receipt.sales and receipt.concourse_upkeep + accounted_costs <= receipt.upkeep

static func read_one(path: String):
	if not FileAccess.file_exists(path): return null
	var file := FileAccess.open(path,FileAccess.READ)
	if file == null or file.get_length() > 8388608: return null
	var parser := JSON.new()
	if parser.parse(file.get_as_text()) != OK: return null
	var h = restore(parser.data)
	if h!=null and parser.data.get("view") is Dictionary: h.set_meta(&"saved_view",parser.data.view)
	return h

static func write_slot(h, path: String, view: Dictionary = {}) -> bool:
	var absolute := ProjectSettings.globalize_path(path)
	if DirAccess.make_dir_recursive_absolute(absolute.get_base_dir()) != OK: return false
	var temp := absolute + ".%d-%d.tmp" % [OS.get_process_id(),Time.get_ticks_usec()]
	var file := FileAccess.open(temp,FileAccess.WRITE)
	if file == null: return false
	var data := snapshot(h)
	if not view.is_empty(): data["view"] = view.duplicate()
	file.store_string(JSON.stringify(data,"\t"))
	file.close()
	var success := read_one(temp) != null
	if success and read_one(absolute) != null:
		success = DirAccess.copy_absolute(absolute,absolute+".bak") == OK
	if success: success = DirAccess.rename_absolute(temp,absolute) == OK
	if not success: DirAccess.remove_absolute(temp)
	return success

static func load_slot(path: String):
	var current = read_one(path)
	return current if current != null else read_one(path+".bak")
