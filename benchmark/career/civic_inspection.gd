extends RefCounted
## One voluntary public-access visit. Only the settled grant changes the treasury.
const GRANT := 1500
const VISIT_BY := 10*60
const RETURN_BY := 15*60
const MIN_SCORE := 60
const TENANTS := ["Office","Apartment"]
const OUTCOMES := ["approved","no_outbound","no_return","late_arrival","late_return","no_sample","repair","condition","unfinished"]

var pending := -1
var person := -1
var live := {}
var last := {}
var endorsed: bool:
	get: return last.get("code","")=="approved"

func eligible(h, unit: int) -> bool:
	return unit>0 and unit<h.rooms.size() and h.layout.floor_of(unit)>0 and h.layout.floor_of(unit)<h.floors_built and h.rooms[unit] in TENANTS and h.occupancy[unit]>0

func can_book(h, unit: int) -> bool:
	return h.phase<0 and not endorsed and pending!=unit and eligible(h,unit)

func book(h, unit: int) -> bool:
	if not can_book(h,unit): return false
	pending=unit
	return true

func cancel(h) -> bool:
	if h.phase>=0 or pending<0: return false
	pending=-1
	return true

func remove_room(unit: int):
	if pending==unit: pending=-1

func prepare(h):
	live.clear()
	person=-1
	if pending<0: return
	var unit:=pending
	pending=-1
	if endorsed or not eligible(h,unit): return
	person=h.home.size()
	h.home.append(unit)
	h.current_unit.append(0)
	live={"day":h.day,"unit":unit,"kind":h.rooms[unit],"stage":"booked","code":"",
		"score":-1,"evidence":"","visited_at":-1,"returned_at":-1,"wait_s":0,"grant":0}

func target(h, source: int) -> int:
	if live.is_empty(): return source
	if h.phase==0 and live.stage=="booked":
		live.stage="outbound"
		return live.unit
	if h.phase==2 and live.stage=="onsite":
		assess(h)
		live.stage="returning"
		return 0
	return source

func assess(h):
	var unit: int=live.unit
	if h.attempted[unit]<=0:
		live.evidence="No tenant journeys recorded"
		if live.code=="": live.code="no_sample"
		return
	var report: Dictionary=h.tenant_query.scorecard(h,unit)
	live.score=report.score
	live.evidence=report.reason
	if live.code!="": return
	if h.maintenance.orders.has(unit): live.code="repair"
	elif live.score<MIN_SCORE: live.code="condition"

func arrive(h, reached: bool, wait: int):
	live.wait_s+=wait
	if live.stage=="outbound":
		if not reached:
			live.code="no_outbound"
			live.stage="denied"
			return
		live.visited_at=h.clock_minute
		live.stage="onsite"
		if live.visited_at>VISIT_BY: live.code="late_arrival"
	elif live.stage=="returning":
		if not reached:
			live.code="no_return"
		else:
			live.returned_at=h.clock_minute
			if live.code=="" and live.returned_at>RETURN_BY: live.code="late_return"
			if live.code=="": live.code="approved"
		live.stage="passed" if live.code=="approved" else "denied"

func settle() -> Dictionary:
	if live.is_empty(): return {}
	if live.stage not in ["passed","denied"]:
		live.stage="denied"
		live.code="unfinished"
	var payment:=GRANT if live.code=="approved" and not endorsed else 0
	live.grant=payment
	last=live.duplicate()
	live.clear()
	person=-1
	return {"civic_grant":payment}

static func inspector_name(site: String) -> String:
	return "Ivo Bell" if site=="waterfront" else "Mara Vale"

static func explanation(record: Dictionary) -> String:
	match record.get("code",""):
		"approved": return "Public access and tenant service passed."
		"no_outbound": return "No public route from the street to the tenant."
		"no_return": return "No public route back from the tenant to the lobby."
		"late_arrival": return "The inspector reached the tenant after 10:00."
		"late_return": return "The inspector returned to the lobby after 15:00."
		"no_sample": return "The review could not confirm a completed morning service sample."
		"repair": return "The tenant still has an open equipment repair."
		"condition": return "Tenant service %d/100, below %d · %s." % [record.score,MIN_SCORE,record.evidence]
		"unfinished": return "The operating day ended before the visit could be filed."
	match record.get("stage",""):
		"booked": return "Departure at 07:00 · return by 15:00."
		"outbound": return "Taking the public route to the selected tenant."
		"onsite": return "Reviewing the tenant’s morning service."
		"returning": return "Returning to file the report at the street lobby."
	return ""

func status(h, unit := -1) -> Dictionary:
	var record: Dictionary=live if not live.is_empty() else last
	if h.phase<0 and pending>=0: record={"stage":"booked","unit":pending,"kind":h.rooms[pending],"day":h.day}
	var state: String=record.get("stage","idle")
	var waited: int=record.get("wait_s",0)
	if h.phase>=0 and person>=0 and not live.is_empty():
		var shift: Dictionary=h.tenant_query.person(h,person)
		waited=shift.get("wait_s",waited)
	return {"inspector":inspector_name(h.site_id),"state":state,"target":record.get("unit",-1),"person":person,
		"target_kind":record.get("kind",""),"last_kind":last.get("kind",""),
		"reason":explanation(record),"score":record.get("score",-1),"evidence":record.get("evidence",""),
		"wait_s":waited,"visited_at":record.get("visited_at",-1),"returned_at":record.get("returned_at",-1),
		"grant":GRANT,"last_grant":last.get("grant",0),"endorsed":endorsed,"can_book":can_book(h,unit),
		"can_cancel":h.phase<0 and pending>=0,"eligible":eligible(h,unit),"visit_by":VISIT_BY,"return_by":RETURN_BY,
		"minimum_score":MIN_SCORE,"review_day":record.get("day",0),"last_target":last.get("unit",-1),
		"last_day":last.get("day",0),"last_reason":explanation(last)}

func snapshot(h) -> Dictionary:
	var result: Dictionary={}
	if pending>=0: result["appointment"]={"day":h.day,"unit":pending,"kind":h.rooms[pending]}
	if not last.is_empty(): result["report"]=last.duplicate()
	return result

func restore(h, data) -> bool:
	if not data is Dictionary: return false
	var booking:= -1
	if data.has("appointment"):
		var a=data.appointment
		if not a is Dictionary or not h.substructure.integer(a.get("day"),h.day,h.day): return false
		if not h.substructure.integer(a.get("unit"),1,h.rooms.size()-1): return false
		booking=int(a.unit)
		if not eligible(h,booking) or a.get("kind")!=h.rooms[booking]: return false
	var report: Dictionary={}
	if data.has("report"):
		var saved=data.report
		if not saved is Dictionary or not saved.get("kind") in TENANTS or not saved.get("code") in OUTCOMES: return false
		if not h.substructure.integer(saved.get("day"),1,h.day-1) or not h.substructure.integer(saved.get("unit"),1,h.rooms.size()-1): return false
		if h.layout.floor_of(int(saved.unit))<=0 or saved.get("stage") not in ["passed","denied"]: return false
		if not h.substructure.integer(saved.get("score"),-1,100) or not h.substructure.integer(saved.get("wait_s"),0,2000000000): return false
		for field: String in ["visited_at","returned_at"]:
			if not h.substructure.integer(saved.get(field),-1,h.NEXT_DAWN): return false
		if not saved.get("evidence") is String or saved.evidence.length()>200: return false
		var passed: bool=saved.code=="approved"
		if (saved.stage=="passed")!=passed or not h.substructure.integer(saved.get("grant"),GRANT if passed else 0,GRANT if passed else 0): return false
		if passed and booking>=0: return false
		for key: String in ["day","unit","score","wait_s","visited_at","returned_at","grant"]: report[key]=int(saved[key])
		for key: String in ["kind","code","stage","evidence"]: report[key]=saved[key]
		if not valid_outcome(h,report): return false
	var statement: bool=h.receipt.has("civic_grant")
	var just_filed: bool=not report.is_empty() and int(report.day)==h.day-1
	if statement!=just_filed or (statement and h.receipt.civic_grant!=report.grant): return false
	pending=booking
	last=report
	person=-1
	live.clear()
	return true

static func valid_outcome(h, r: Dictionary) -> bool:
	var visit: int=r.visited_at
	var back: int=r.returned_at
	if visit>=0 and visit<h.DEPARTURES[0]: return false
	if back>=0 and (visit<0 or back<maxi(visit,h.DEPARTURES[2])): return false
	match r.code:
		"approved": return visit>=0 and visit<=VISIT_BY and back>=0 and back<=RETURN_BY and r.score>=MIN_SCORE
		"no_outbound": return visit==-1 and back==-1 and r.score==-1
		"no_return": return visit>=0 and back==-1
		"late_arrival": return visit>VISIT_BY and back>=0
		"late_return": return visit>=0 and visit<=VISIT_BY and back>RETURN_BY
		"no_sample": return visit>=0 and back>=0 and r.score==-1
		"repair": return visit>=0 and back>=0 and r.score>=0
		"condition": return visit>=0 and back>=0 and r.score>=0 and r.score<MIN_SCORE
		"unfinished": return back==-1
	return false
