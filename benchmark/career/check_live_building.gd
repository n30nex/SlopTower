extends RefCounted
const House = preload("res://career/station_house.gd")
const Saves = preload("res://career/saves.gd")
var errors: Array[String]=[]
var results: Dictionary={}

func expect(value: bool, message: String):
	if not value and not errors.has(message): errors.append(message)

func place(h, tool: String, floor_id: int, left: int, right: int) -> Dictionary:
	return h.layout.apply(h,tool,Vector2i(left,floor_id),Vector2i(right,floor_id))

func clone(h):
	return Saves.restore(JSON.parse_string(JSON.stringify(Saves.snapshot(h))))

func finish(h):
	for step in 10000:
		if h.phase<0: return
		h.tick()
	expect(false,"The live-built tower reaches its next dawn")

func all_facilities():
	var h:=House.new()
	h.cash=180000
	h.rating=3
	for f in 3: expect(place(h,"Floor",f,-20,19).ok,"The comparison starts with a supported site")
	var control=clone(h)
	if control==null:
		expect(false,"The dawn site can be copied for a matched construction day")
		return
	var opening:=h.cash
	h.start_day()
	control.start_day()
	for step in 45:
		h.tick()
		control.tick()
	var current=h.sim
	var riders:=h.home.duplicate()
	var before_time:=h.clock_minute
	var roof:=place(h,"Floor",3,-20,19)
	expect(roof.ok and roof.cost==6100 and h.floors_built==4,"A supported forty-tile live storey costs its exact deck and shell price")
	var kinds:=["Office","Apartment","Condo","Café","Hotel","Shop","Music Hall"]
	var columns:=[-20,-16,-13,-9,-7,-5,-2]
	var spent:=int(roof.cost)
	for j in kinds.size():
		var col: int=columns[j]
		var at:=Vector2i(col,3)
		var quote:=h.layout.quote(h,kinds[j],at,at)
		var prior:=h.cash
		var built:=h.layout.apply(h,kinds[j],at,at)
		var unit:=h.layout.anchor(3,col)
		expect(quote.ok and built==quote and h.cash==prior-int(built.cost) and built.cost==h.ROOMS[kinds[j]][0],
			"Every fitted facility uses its existing construction price and charges once")
		expect(h.rooms[unit]==kinds[j] and h.opening_tomorrow.has(unit) and h.occupancy[unit]==0 and h.tenant_query.occupants(h,unit).is_empty(),
			"A fitted room is immediately present and has no invented operating occupants")
		spent+=int(built.cost)
	expect(h.sim==current and h.clock_minute==before_time and h.home==riders and h.cash==opening-spent and h.service_build_spend==spent,
		"Building multiple facilities never rewinds the running dispatch or creates mid-shift travelers")
	var committed:=h.live_build_events.size()
	var last_unit:=h.layout.anchor(3,-2)
	for blocked: String in ["Remove","Lobby","Remove link","Express","Lift bank","Escalators","Excavate","Parking garage","Clear basement"]:
		expect(not place(h,blocked,3,-2,-2).ok,"Destructive work, new shafts and basement work retain their planning requirements")
	expect(not place(h,"Music Hall",3,-2,-2).ok and not place(h,"Stairs",3,0,0).ok and not place(h,"Floor",4,-24,22).ok and
		h.cash==opening-spent and h.live_build_events.size()==committed and h.rooms[last_unit]=="Music Hall",
		"An overlap, an uncommissioned stair landing or missing support cannot charge or journal partial work")
	expect(committed==8 and h.live_build_events[0].tick==45 and h.live_build_events[-1].tool=="Music Hall",
		"Multiple accepted actions at the same service tick retain their order")
	finish(h)
	finish(control)
	var standard:=h.receipt.duplicate()
	standard.erase("service_construction")
	expect(standard==control.receipt and h.receipt.get("service_construction")==spent and h.cash==control.cash-spent,
		"Fitting out earns no advance rent, tickets or sales, and imposes no early operating wages or upkeep")
	expect(h.live_build_events.is_empty() and h.opening_tomorrow.is_empty() and h.service_build_spend==0,
		"The following dawn closes the journal and settles the initial tenants")
	var office:=h.layout.anchor(3,-20)
	var hotel:=h.layout.anchor(3,-7)
	expect(h.occupancy[office]==ceili(h.ROOMS.Office[1]*.55) and h.rooms[hotel]=="Hotel" and h.occupancy[hotel]==0,
		"Office leases and empty hotel inventory prepare normally for their first service")
	var after=clone(h)
	expect(after!=null and after.receipt==h.receipt and after.cash==h.cash,"The dawn construction memorandum survives reloading without a second charge")
	expect(h.toggle_stop(3),"The completed upper floor can receive regular public service at dawn")
	h.start_day()
	expect(not h.tenant_query.occupants(h,office).is_empty() and h.venues.records.has(last_unit) and h.day_cafes.has(h.layout.anchor(3,-9)),
		"New residents, shops, café and hall join the ordinary operating rosters on opening")
	finish(h)
	expect(h.attempted[office]>0 and h.operations.requesting[hotel]>0 and h.receipt.housekeeping>0 and h.receipt.ticket_sales>0 and
		not h.receipt.has("service_construction"),"The following open day receives real office trips, hotel bookings and paid admissions")
	results["commissioning"]={"placements":committed,"capital":spent,"construction_day_net":standard.net,
		"first_service_office_trips":h.attempted[office],"first_service_hotel_requests":h.operations.requesting[hotel],"first_service_tickets":h.receipt.ticket_sales}

func repair_live_route():
	var h:=House.new()
	h.set_mode("inspection_day")
	var unit:=h.layout.anchor(2,-4)
	h.transport.extend_bank(3,0,2)
	h.transport.set_bank_hours(h,0,360,750)
	h.civic.book(h,unit)
	var control=clone(h)
	if control==null:
		expect(false,"A booked visit with a morning-only link can be copied")
		return
	h.start_day()
	control.start_day()
	var rider:=h.civic.person
	var trip:=-1
	for step in 500:
		trip=h.tenant_query.active_trip(h,rider)
		if trip>=0 and h.sim.state[trip]==h.sim.RIDING: break
		h.tick()
		control.tick()
	if trip<0 or h.sim.state[trip]!=h.sim.RIDING:
		expect(false,"The inspector rides the morning-only car before the live landing work")
		return
	var current=h.sim
	var original:=h.cash
	var at:=Vector2i(0,2)
	var travel_tick: int=current.now
	var travel_wait: int=current.wait_seconds[trip]
	var fixed:=h.layout.apply(h,"Shaft",at,at)
	expect(fixed.ok and fixed.cost==250 and h.stops[2] and h.cash==original-250 and h.sim==current and h.sim.now==travel_tick and
		h.sim.state[trip]==h.sim.RIDING and h.sim.wait_seconds[trip]==travel_wait and not h.sim.spec.served_stops[2],
		"Reopening a local landing charges exactly once and preserves the actual rider, car and dispatched route")
	expect(not h.layout.apply(h,"Shaft",at,at).ok and not place(h,"Shaft",0,0,0).ok and h.live_build_events.size()==1 and
		h.cash==original-250,"An operating local landing cannot be closed again or charged twice")
	while h.phase==0:
		h.tick()
		control.tick()
	expect(h.current_unit==control.current_unit and h.tenant_query.history==control.tenant_query.history and h.clock_minute==control.clock_minute,
		"Every traveler finishes the in-flight morning dispatch identically after the new landing is installed")
	finish(h)
	finish(control)
	expect(h.civic.last.code=="approved" and h.receipt.civic_grant==1500 and h.receipt.service_construction==250 and
		control.civic.last.code=="no_return" and control.receipt.civic_grant==0,"An ordinary afternoon group uses the reopened stop and brings the inspector back for the real grant")
	results["landing"]={"cost":250,"control":control.civic.last.code,"after":h.civic.last.code,"returned_at":h.civic.last.returned_at}

func gaps_and_finance():
	var h:=House.new()
	h.set_mode("inspection_day")
	h.civic.book(h,4)
	h.start_day()
	var at:=Vector2i(-4,2)
	var stairs:=h.layout.apply(h,"Stairs",at,at)
	expect(stairs.ok and stairs.cost==450 and not h.sim.spec.stairs_above[1],"Live stair work is a paid link for subsequent groups")
	var observed:=false
	for step in 2000:
		if h.phase<0: break
		h.tick()
		var trip:=h.tenant_query.active_trip(h,h.civic.person)
		if trip>=0 and h.sim.state[trip]==h.sim.STAIRS: observed=true
	expect(observed and h.civic.last.code=="approved" and h.receipt.service_construction==450,
		"The volunteer inspector walks the genuinely opened public stair")
	var poor:=House.new()
	poor.cash=3899
	poor.start_day()
	var roof:=place(poor,"Office",3,-4,-4)
	expect(not roof.ok and roof.cost==3900 and poor.cash==3899 and poor.floors_built==3 and poor.live_build_events.is_empty(),
		"An unaffordable combined room and deck are atomic during operating hours")
	var creative:=House.new()
	creative.set_mode("creative")
	var cash:=creative.cash
	creative.start_day()
	var room:=place(creative,"Office",3,-4,-4)
	expect(room.ok and creative.cash==cash and creative.service_build_spend==0 and creative.live_build_events[0].cost==3900,
		"Creative construction preserves the quoted normal price and its free treasury")
	var quiet:=House.new()
	var tenant:=quiet.layout.anchor(1,-4)
	quiet.start_day()
	var initial:=quiet.tenant_query.scorecard(quiet,tenant)
	expect(place(quiet,"Café",1,0,0).ok and quiet.tenant_query.scorecard(quiet,tenant).cafe_noise==initial.cafe_noise,
		"A café still fitting out stays quiet for an existing neighbor's current service day")
	finish(quiet)
	quiet.start_day()
	expect(quiet.tenant_query.scorecard(quiet,tenant).cafe_noise>initial.cafe_noise,"The new café affects the next real shift's neighbor evaluation")

func run() -> Array[String]:
	all_facilities()
	repair_live_route()
	gaps_and_finance()
	return errors
