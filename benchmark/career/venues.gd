extends RefCounted
## Walk-in shops and evening performances share the tower's public transport.
const Sites = preload("res://career/sites.gd")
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
	for kind: String in units:
		var open: Array = units[kind]
		if open.is_empty(): continue
		if kind == "Music Hall": has_show = true
		# All shops compete for the same district's trade. An extra building
		# gives overflow somewhere to go without generating extra customers.
		for patron in demand(h.site_id,h.day,kind):
			var unit: int = open[(patron+h.day-1)%open.size()]
			var record: Dictionary = records[unit]
			record.demand += 1
			if record.demand > CAPACITY[kind]: continue
			destinations[h.home.size()] = unit
			h.home.append(unit)
			h.current_unit.append(0)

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
