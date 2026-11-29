extends RefCounted
## Walk-in shops and evening performances share the tower's public transport.
const Sites = preload("res://career/sites.gd")
const ShowPrograms = preload("res://career/show_programs.gd")
const SHOP_ROOM := [2800, 0, 0, 76]
const HALL_ROOM := [6800, 0, 0, 165]
const CAPACITY := {"Shop":18, "Music Hall":30}
const PRICE := {"Shop":19, "Music Hall":27}
const DOORS := 19*60
const ENCORE_END := 22*60

var records := {}
var destinations := {}
var admission_decided := {}
var has_show := false
var return_misses := 0
var programs := ShowPrograms.new()
var forecast_day := -1
var forecasts := {}
var show_halls: Array[int] = []

static func demand(site: String, day: int, kind: String) -> int:
	var waterfront := site == "waterfront"
	var weekend := Sites.is_weekend(day)
	var calendar := Sites.venue_adjustment(site,day,kind)
	match kind:
		"Shop": return (15 if waterfront else 11) + (13 if weekend else 0) + posmod(day-1,3) + calendar
		"Music Hall": return (21 if waterfront else 15) + (17 if weekend else 0) + posmod(day-1,4) + calendar
	return 0

func prepare(h):
	records.clear()
	destinations.clear()
	admission_decided.clear()
	has_show = false
	return_misses = 0
	var units := {"Shop":[], "Music Hall":[]}
	for unit: int in h.units_in_use():
		var kind: String = h.rooms[unit]
		if not CAPACITY.has(kind): continue
		units[kind].append(unit)
		records[unit] = {"kind":kind, "demand":0, "admitted":0, "missed":0, "late":0, "proceeds":-1}
	forecasts.clear()
	show_halls.assign(units["Music Hall"])
	programs.begin(show_halls,records,h.site_id)
	for kind: String in units:
		var open: Array = units[kind]
		if open.is_empty(): continue
		if kind == "Music Hall": has_show = true
		# All shops compete for the same district's trade. An extra building
		# gives overflow somewhere to go without generating extra customers.
		var district:=demand(h.site_id,h.day,kind)
		var seats: Array[int] = []
		if kind=="Music Hall" and programs.active: seats=choices(h,open,-1,-1)
		for patron in district:
			var unit: int = seats[patron] if not seats.is_empty() else open[(patron+h.day-1)%open.size()]
			if unit<0:
				programs.stayed_home+=1
				continue
			var record: Dictionary = records[unit]
			record.demand += 1
			if record.demand > CAPACITY[kind]: continue
			destinations[h.home.size()] = unit
			h.home.append(unit)
			h.current_unit.append(0)

func choices(h, halls: Array, override_unit: int, alternative: int) -> Array[int]:
	var count:=demand(h.site_id,h.day,"Music Hall")
	var interest:=PackedInt32Array()
	for unit: int in halls:
		var program:=alternative if unit==override_unit else programs.selected(unit)
		interest.append(programs.interest(h.site_id,unit,program))
	var result: Array[int]=[]
	for patron in count:
		var candidate:= -1
		# Deterministic audience interest spans the district evenly. A patron
		# uninterested in their first hall may choose a different bill, once.
		var rank:=floori(100.0*(patron+.5)/count)
		for offset in halls.size():
			var index:=posmod(patron+h.day-1+offset,halls.size())
			if rank<interest[index]:
				candidate=halls[index]
				break
		result.append(candidate)
	return result

func hall_forecast(h, unit: int, program: int) -> int:
	if forecast_day!=h.day:
		forecasts.clear()
		forecast_day=h.day
	var key:=Vector2i(unit,program)
	if not forecasts.has(key):
		var halls: Array = []
		for room: int in h.units_in_use():
			if h.rooms[room]=="Music Hall": halls.append(room)
		forecasts[key]=choices(h,halls,unit,program).count(unit)
	return forecasts[key]

func selected_program(unit: int) -> int:
	return programs.selected(unit)

func book_program(h, unit: int, program: int) -> bool:
	if not programs.book(h,unit,program): return false
	forecasts.clear()
	return true

func forget(h, unit: int):
	records.erase(unit)
	programs.forget(h,unit)
	forecasts.clear()

func stage_cue(h, unit: int) -> int:
	if h.phase!=4 or h.clock_minute<DOORS or h.clock_minute>=ENCORE_END: return -1
	if not records.has(unit) or records[unit].kind!="Music Hall" or records[unit].admitted<=0: return -1
	return records[unit].get("show_id",0)

func program_options(h, unit: int) -> Array[Dictionary]:
	var options: Array[Dictionary]=[]
	if unit<0 or unit>=h.rooms.size() or h.rooms[unit]!="Music Hall": return options
	var selected:=selected_program(unit)
	for id in ShowPrograms.TITLES.size():
		var cost:=programs.price_change(h,unit,id)
		var interested:=hall_forecast(h,unit,id)
		if h.phase>=0 and id==selected and records.has(unit): interested=records[unit].demand
		options.append({"id":id,"title":ShowPrograms.TITLES[id],"fee":ShowPrograms.FEES[id],"cost":cost,
			"interest_percent":programs.interest(h.site_id,unit,id),"prior_shows":programs.previous_runs(unit,id),"interested":interested,
			"selected":id==selected,"can_book":h.phase<0 and id!=selected and (cost<=0 or h.can_afford(cost))})
	return options

func program_status(h, unit: int) -> Dictionary:
	if unit<0 or unit>=h.rooms.size() or h.rooms[unit]!="Music Hall": return {}
	var id:=selected_program(unit)
	var b: Dictionary=programs.halls.get(unit,{})
	var r: Dictionary=records.get(unit,{})
	var open_day: bool=h.phase>=0 and not r.is_empty()
	var last_id:=int(b.get("last_offered",-1))
	var cue:=stage_cue(h,unit)
	return {"id":id,"title":ShowPrograms.TITLES[id],"prior_shows":r.get("prior_shows",0) if open_day else programs.previous_runs(unit,id),
		"interest_percent":r.get("show_interest",100) if open_day else programs.interest(h.site_id,unit,id),
		"interested":r.demand if open_day else hall_forecast(h,unit,id),"capacity":CAPACITY["Music Hall"],"ticket_price":PRICE["Music Hall"],
		"admitted":r.admitted if open_day else 0,"income":income(unit) if open_day else 0,"prepaid":r.get("booking",0) if open_day else b.get("held",0),
		"last_title":ShowPrograms.TITLES[last_id] if last_id>=0 else "","last_admitted":b.get("last_admitted",0),
		"last_income":b.get("last_income",0),"last_day":b.get("last_day",0),"last_fee":b.get("last_fee",0),
		"on_stage":cue>=0,"cue":cue}

func kind_for_person(person: int) -> String:
	if not destinations.has(person): return ""
	return records[destinations[person]].kind

func target(person: int, source: int, phase: int, night_stage: int) -> int:
	var unit: int = destinations[person]
	if records[unit].kind == "Shop":
		if phase == 1: return unit
		if phase == 2: return 0
	elif phase == 4:
		if night_stage == 0: return unit
		if night_stage == 1: return 0
	return source

func complete(person: int, destination: int, reached: bool, minute := 0):
	var unit: int = destinations[person]
	if destination != unit:
		if not reached: return_misses += 1
		return
	if admission_decided.has(person): return
	admission_decided[person] = true
	var record: Dictionary = records[unit]
	if not reached: record.missed += 1
	elif record.kind == "Music Hall" and minute >= ENCORE_END: record.late += 1
	else: record.admitted += 1

func gross(unit: int) -> int:
	var record: Dictionary = records[unit]
	return record.admitted*PRICE[record.kind]

func income(unit: int) -> int:
	var proceeds: int = records[unit].proceeds
	return gross(unit) if proceeds < 0 else proceeds

func full_away(unit: int) -> int:
	var record: Dictionary = records[unit]
	return maxi(0,record.demand-CAPACITY[record.kind])

func noise(unit: int, h) -> int:
	if h.rooms[unit] not in ["Hotel","Apartment","Condo"]: return 0
	var f: int = h.layout.floor_of(unit)
	var left: int = h.layout.column_of(unit)
	var right: int = left+h.layout.width(unit)
	var penalty := 0
	for neighbour: int in records:
		var record: Dictionary = records[neighbour]
		if record.kind != "Music Hall" or record.admitted == 0: continue
		var storeys := absi(h.layout.floor_of(neighbour)-f)
		var a: int = h.layout.column_of(neighbour)
		var b: int = a+h.layout.width(neighbour)
		var through_wall := 6 + mini(12,record.admitted/2)
		if storeys == 0 and (a == right or b == left): penalty += through_wall
		elif storeys == 1 and a < right and left < b: penalty += ceili(through_wall*0.5)
	return mini(penalty,28)

func totals() -> Dictionary:
	var counted := {"retail_sales":0,"ticket_sales":0,"shop_visits":0,"show_attendance":0,
		"venue_full":0,"venue_unreachable":return_misses,"venue_late":0}
	for unit: int in records:
		var record: Dictionary = records[unit]
		counted.venue_full += full_away(unit)
		counted.venue_unreachable += record.missed
		counted.venue_late += record.late
		if record.kind == "Shop":
			counted.shop_visits += record.admitted
			counted.retail_sales += income(unit)
		else:
			counted.show_attendance += record.admitted
			counted.ticket_sales += income(unit)
	return counted

func result(unit: int) -> String:
	var r: Dictionary = records[unit]
	var visit_label := "purchases" if r.kind == "Shop" else "tickets sold"
	var activity := "%d %s · $%d" % [r.admitted,visit_label,income(unit)]
	if r.kind=="Music Hall" and not programs.legacy_day:
		var id:=int(r.get("show_id",programs.halls.get(unit,{}).get("last_offered",-1)))
		if id>=0: activity=ShowPrograms.TITLES[id]+" · "+activity
	if full_away(unit): activity += " · %d over capacity" % full_away(unit)
	if r.missed: activity += " · %d unreachable" % r.missed
	if r.late: activity += " · %d arrived after closing" % r.late
	return activity

func status(h, unit: int) -> String:
	if unit < 0 or unit >= h.rooms.size(): return ""
	var kind: String = h.rooms[unit]
	if not CAPACITY.has(kind): return ""
	var terms := "%d customers · $%d per purchase · midday" % [CAPACITY[kind],PRICE[kind]] if kind == "Shop" else "%d seats · $%d per ticket · 19:00–22:00" % [CAPACITY[kind],PRICE[kind]]
	if h.phase < 0:
		terms += "\nDistrict demand today %d" % demand(h.site_id,h.day,kind)
		if records.has(unit): terms += "\nLast day %s" % result(unit)
	elif records.has(unit):
		terms += "\n%d interested · %s" % [records[unit].demand,result(unit)]
	return terms

func snapshot() -> Array:
	var rows := []
	for unit: int in records:
		var record: Dictionary = records[unit]
		rows.append([unit,record.demand,record.admitted,record.missed,record.late,income(unit)])
	return rows

func restore(rows, h) -> bool:
	if not rows is Array or rows.size() > h.rooms.size(): return false
	records.clear()
	for row in rows:
		if not row is Array or row.size() != 6: return false
		for value in row:
			if not (value is int or value is float) or not is_finite(value) or value != floor(value) or value < 0 or value > 100000: return false
		var unit := int(row[0])
		if unit >= h.rooms.size() or h.layout.floor_of(unit) >= h.floors_built or records.has(unit): return false
		var kind: String = h.rooms[unit]
		if not CAPACITY.has(kind): return false
		if row[2]+row[3]+row[4] > mini(int(row[1]),CAPACITY[kind]): return false
		if row[5] > row[2]*PRICE[kind]: return false
		records[unit] = {"kind":kind,"demand":int(row[1]),"admitted":int(row[2]),"missed":int(row[3]),"late":int(row[4]),"proceeds":int(row[5])}
	return true
