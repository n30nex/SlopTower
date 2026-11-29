extends RefCounted
## A hall's advertised bill, refundable planning advance and actual performance history.
const TITLES := ["Switchyard Swing","Glasshouse Strings","Lantern Revue"]
const FEES := [96,132,78]
const CITY_FADE := [18,15,27]
const HARBOUR_FADE := [23,13,20]
const MIN_INTEREST := 36

var halls := {}
var legacy_day := false
var active := false
var stayed_home := 0
var booking_prepaid := 0
var staged := 0

static func initial() -> Dictionary:
	return {"booked":0,"pending":-1,"held":0,"last_staged":-1,"runs":0,"last_offered":-1,"last_day":0,
		"last_demand":0,"last_admitted":0,"last_income":0,"last_fee":0}

func selected(unit: int) -> int:
	if not halls.has(unit): return 0
	var row: Dictionary=halls[unit]
	return row.pending if row.pending>=0 else row.booked

func previous_runs(unit: int, program: int) -> int:
	if not halls.has(unit) or halls[unit].last_staged!=program: return 0
	return halls[unit].runs

func interest(site: String, unit: int, program: int) -> int:
	var fade: int=HARBOUR_FADE[program] if site=="waterfront" else CITY_FADE[program]
	return maxi(MIN_INTEREST,100-previous_runs(unit,program)*fade)

func price_change(h, unit: int, program: int) -> int:
	if h.creative: return 0
	var contract: Dictionary=halls.get(unit,{})
	var new_advance: int = 0 if program==contract.get("booked",0) else FEES[program]
	return new_advance-int(contract.get("held",0))

func book(h, unit: int, program: int) -> bool:
	if h.phase>=0 or unit<0 or unit>=h.rooms.size() or h.rooms[unit]!="Music Hall": return false
	if program<0 or program>=TITLES.size() or selected(unit)==program: return false
	var change:=price_change(h,unit,program)
	if change>0 and not h.purchase(change): return false
	if change<0: h.cash-=change
	if not halls.has(unit): halls[unit]=initial()
	var contract: Dictionary=halls[unit]
	contract.pending=-1 if program==contract.booked else program
	contract.held+=change
	return true

func forget(h, unit: int):
	if halls.has(unit):
		h.cash+=int(halls[unit].held)
		halls.erase(unit)

func begin(units: Array, records: Dictionary, site: String):
	active=not legacy_day and not units.is_empty()
	stayed_home=0
	booking_prepaid=0
	staged=0
	if not active: return
	for unit: int in units:
		if not halls.has(unit): halls[unit]=initial()
		var contract: Dictionary=halls[unit]
		var program:=selected(unit)
		var r: Dictionary=records[unit]
		r.show_id=program
		r.show_interest=interest(site,unit,program)
		r.prior_shows=previous_runs(unit,program)
		r.booking=contract.held
		booking_prepaid+=contract.held
		contract.booked=program
		contract.pending=-1
		contract.held=0

func finish(h, unit: int, r: Dictionary):
	if not active or not r.has("show_id"): return
	var contract: Dictionary=halls[unit]
	contract.last_day=h.day
	contract.last_offered=r.show_id
	contract.last_demand=r.demand
	contract.last_admitted=r.admitted
	contract.last_income=r.proceeds
	contract.last_fee=r.booking
	if r.admitted<=0: return
	staged+=1
	contract.runs=contract.runs+1 if contract.last_staged==r.show_id else 1
	contract.last_staged=r.show_id

func totals() -> Dictionary:
	if not active: return {}
	return {"show_programs_staged":staged,"show_stayed_home":stayed_home,"show_booking_prepaid":booking_prepaid}

func snapshot(h) -> Dictionary:
	if legacy_day: return {}
	var rows: Array = []
	for unit: int in h.units_in_use():
		if h.rooms[unit]!="Music Hall": continue
		var b: Dictionary=halls.get(unit,initial())
		rows.append([unit,b.booked,b.pending,b.held,b.last_staged,b.runs,b.last_offered,b.last_day,
			b.last_demand,b.last_admitted,b.last_income,b.last_fee])
	return {"version":1,"halls":rows} if not rows.is_empty() else {}

func restore(h, data) -> bool:
	if not data is Dictionary: return false
	if data.is_empty():
		halls.clear()
		return true
	if not h.substructure.integer(data.get("version"),1,1) or not data.get("halls") is Array: return false
	var expected := 0
	for unit: int in h.units_in_use():
		if h.rooms[unit]=="Music Hall": expected+=1
	if expected==0 or data.halls.size()!=expected: return false
	var decoded := {}
	for a in data.halls:
		if not a is Array or a.size()!=12: return false
		for i in a.size():
			if not h.substructure.integer(a[i],-1,2000000000): return false
		var unit:=int(a[0])
		if unit<0 or unit>=h.rooms.size() or h.rooms[unit]!="Music Hall" or decoded.has(unit): return false
		var b := {"booked":int(a[1]),"pending":int(a[2]),"held":int(a[3]),"last_staged":int(a[4]),"runs":int(a[5]),
			"last_offered":int(a[6]),"last_day":int(a[7]),"last_demand":int(a[8]),"last_admitted":int(a[9]),
			"last_income":int(a[10]),"last_fee":int(a[11])}
		for field: String in ["booked","pending","last_staged","last_offered"]:
			if b[field]>=TITLES.size(): return false
		if b.booked<0 or b.pending==b.booked: return false
		var advance: int=FEES[b.pending] if b.pending>=0 and not h.creative else 0
		if b.held!=advance: return false
		if b.last_day<0 or b.last_day>=h.day or b.runs<0 or b.runs>b.last_day: return false
		if (b.last_offered==-1)!=(b.last_day==0) or (b.last_staged==-1)!=(b.runs==0): return false
		if b.last_demand<0 or b.last_demand>100000 or b.last_admitted<0 or b.last_admitted>mini(b.last_demand,30): return false
		if b.last_income<0 or b.last_income>b.last_admitted*27 or b.last_fee<0: return false
		if b.last_fee>0 and (h.creative or b.last_offered<0 or b.last_fee!=FEES[b.last_offered]): return false
		if b.last_day==0 and b.last_demand+b.last_admitted+b.last_income+b.last_fee>0: return false
		if b.last_admitted>0 and b.last_offered!=b.last_staged: return false
		if b.last_day>0 and h.venues.records.has(unit):
			var r: Dictionary=h.venues.records[unit]
			if r.demand!=b.last_demand or r.admitted!=b.last_admitted or r.proceeds!=b.last_income: return false
		decoded[unit]=b
	halls=decoded
	return true
