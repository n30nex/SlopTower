extends RefCounted
## Deeds survive across days. A prospective household is represented by one
## adult who travels from the street to a viewing and then back to the street.
const Sites = preload("res://career/sites.gd")
const ROOM := [4600,3,0,54]
const ASKING := [5700,7000,8600]
const REQUIRED_SCORE := [46,59,75]
const DUES := 78
const BUDGETS := [7600,6300,9300,7400,8600,6900,9100]
const PARTY_SIZES := [2,3,1,2,2,1,3]

var deeds := {}
var ownership_revision := 0
var viewing_by_person := {}
var viewing_by_unit := {}
var proceeds := 0
var dues := 0
var closings := 0
var missed_trips := 0

static func demand(site: String, day: int) -> int:
	var count := 2 if site=="waterfront" else 1
	if Sites.is_weekend(day): count += 2
	if site=="waterfront" and Sites.season_index(day)==1: count += 1
	return count

static func asking(h, unit: int) -> int:
	return ASKING[h.rent[unit]]

func owned(unit: int) -> bool:
	return deeds.has(unit)

func buyback_cost(unit: int) -> int:
	if not owned(unit): return 0
	return int(deeds[unit].price)*110/100

func buyback(h, unit: int) -> bool:
	if not owned(unit) or not h.purchase(buyback_cost(unit)): return false
	deeds.erase(unit)
	ownership_revision += 1
	h.occupancy[unit] = 0
	h.findings[unit] = "Title bought back. Ready to relist or clear."
	return true

func prepare(h):
	viewing_by_person.clear()
	viewing_by_unit.clear()
	proceeds = 0
	dues = 0
	closings = 0
	missed_trips = 0
	var available: Array[int] = []
	for unit: int in h.units_in_use():
		if h.rooms[unit]=="Condo" and not owned(unit): available.append(unit)
	if available.is_empty(): return
	# Rotate the first listing each day. Multiple listings share the same
	# outside demand and a household can take only one viewing appointment.
	var cursor := posmod(h.day-1,available.size())
	for buyer in demand(h.site_id,h.day):
		if available.is_empty(): break
		var profile := posmod(h.day-1+buyer*3,BUDGETS.size())
		var budget: int = BUDGETS[profile]+(450 if h.site_id=="waterfront" else 0)
		for offset in available.size():
			var index := posmod(cursor+offset,available.size())
			var unit := available[index]
			if asking(h,unit)>budget: continue
			var person: int = h.home.size()
			var visit := {"unit":unit,"people":PARTY_SIZES[profile],"arrived":false,
				"returned":false,"wait":0,"legs":0,"missed":0}
			viewing_by_person[person] = visit
			viewing_by_unit[unit] = visit
			h.home.append(unit)
			h.current_unit.append(0)
			available.remove_at(index)
			cursor = index
			break

func target(person: int, source: int, phase: int) -> int:
	if phase==1: return viewing_by_person[person].unit
	if phase==2: return 0
	return source

func arrive(person: int, destination: int, reached: bool, wait: int):
	var visit: Dictionary = viewing_by_person[person]
	if reached:
		visit.legs += 1
		visit.wait += wait
		if destination==visit.unit: visit.arrived = true
		else: visit.returned = true
	else:
		visit.missed += 1
		missed_trips += 1

func viewing_penalty(unit: int) -> int:
	if not viewing_by_unit.has(unit): return 0
	var visit: Dictionary = viewing_by_unit[unit]
	if visit.missed>0: return 85
	return roundi(.9*float(visit.wait)/maxi(1,visit.legs))

func settle(h, unit: int, score: int):
	if owned(unit):
		dues += DUES
		h.findings[unit] = "%d owner trips · %d missed · $%d dues" % [h.attempted[unit],h.missed[unit],DUES]
		return
	if not viewing_by_unit.has(unit):
		h.findings[unit] = "No viewing booked at this asking price."
		return
	var visit: Dictionary = viewing_by_unit[unit]
	if not visit.arrived or not visit.returned:
		h.findings[unit] = "The buyer could not complete the round trip. Check public access."
		return
	var required: int = REQUIRED_SCORE[h.rent[unit]]
	if score<required:
		h.findings[unit] = "Buyer declined. Service %d/100, asking band needs %d." % [score,required]
		return
	var price := asking(h,unit)
	deeds[unit] = {"price":price,"day":h.day}
	ownership_revision += 1
	h.occupancy[unit] = visit.people
	h.findings[unit] = "The household took possession at dawn."
	proceeds += price
	closings += 1

func status(h, unit: int) -> String:
	if owned(unit):
		var deed: Dictionary = deeds[unit]
		var people := "1 resident" if h.occupancy[unit]==1 else "%d residents" % h.occupancy[unit]
		return "Owner-occupied · %s\nSold day %d for %s · $%d/day dues\n%s" % [
			people,deed.day,h.money(deed.price),DUES,h.findings[unit]]
	var booking: String = h.findings[unit]
	if h.phase>=0:
		if not viewing_by_unit.has(unit): booking = "No viewing booked today."
		else:
			var visit: Dictionary = viewing_by_unit[unit]
			if visit.missed>0: booking = "Buyer could not complete the round trip."
			elif visit.returned: booking = "Viewing finished. Decision due at day-end."
			elif visit.arrived: booking = "Buyer is viewing the home."
			else: booking = "Midday viewing booked."
	return "For sale %s · $%d/day upkeep\nProspective households today  %d\n%s" % [
		h.money(asking(h,unit)),ROOM[3],demand(h.site_id,h.day),booking]

func snapshot() -> Array:
	var rows := []
	for unit: int in deeds:
		var deed: Dictionary = deeds[unit]
		rows.append([unit,deed.price,deed.day])
	return rows

static func integer(value, low: int, high: int) -> bool:
	return (value is int or value is float) and is_finite(float(value)) and float(value)==floorf(value) and value>=low and value<=high

func restore(rows, h) -> bool:
	if not rows is Array or rows.size()>h.rooms.size(): return false
	deeds.clear()
	for row in rows:
		if not row is Array or row.size()!=3 or not integer(row[0],1,h.rooms.size()-1): return false
		var unit := int(row[0])
		if h.rooms[unit]!="Condo" or owned(unit) or h.occupancy[unit]<=0: return false
		var price := asking(h,unit)
		if not integer(row[1],price,price) or not integer(row[2],1,h.day-1): return false
		deeds[unit] = {"price":price,"day":int(row[2])}
	for unit: int in h.units_in_use():
		if h.rooms[unit]=="Condo" and h.occupancy[unit]>0 and not owned(unit): return false
	if not deeds.is_empty(): ownership_revision += 1
	return true
