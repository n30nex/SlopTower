extends RefCounted
const House = preload("res://career/station_house.gd")
const Sub = preload("res://career/substructure.gd")
const Saves = preload("res://career/saves.gd")
var errors: Array[String] = []
var checks := 0

func expect(ok: bool, message: String):
	checks += 1
	if not ok: errors.append(message)

func place(h, tool: String, col: int, row: int, last: int) -> Dictionary:
	return h.layout.apply(h,tool,Vector2i(col,row),Vector2i(last,row))

func plot():
	var h := House.new()
	h.set_mode("plot")
	h.cash = 120000
	place(h,"Lobby",-3,0,-3)
	place(h,"Floor",-8,0,-3)
	place(h,"Floor",0,0,7)
	return h

func check_purchases() -> bool:
	var h = plot()
	var sub: Sub = h.substructure
	var cell := Vector2i(-4,-1)
	var q: Dictionary = h.layout.quote(h,Sub.GARAGE,cell,cell)
	expect(q.ok and q.cost==4150 and q.facility_cost==3200 and q.excavation_cost==950 and q.excavation_tiles==4 and q.opening_cost==150 and q.daily_change==68,
		"A first garage quotes its four excavated B1 tiles, opening charge, facility and running cost")
	expect(sub.deepest()==0 and not Saves.snapshot(h).has("basement"),"An uncommitted underground preview leaves the legacy save untouched")
	h.cash = q.cost-1
	var before := Saves.snapshot(h)
	expect(not h.layout.apply(h,Sub.GARAGE,cell,cell).ok and Saves.snapshot(h)==before,
		"A budget short by one dollar builds neither garage nor excavation")
	h.cash = 40000
	before = Saves.snapshot(h)
	expect(h.layout.apply(h,Sub.GARAGE,cell,cell)==q and h.cash==int(before.cash)-4150 and sub.left[1]==-4 and sub.right[1]==0,
		"The exact quote buys a four-tile underground unit and its bay in one transaction")
	var original: Dictionary = sub.facility_at(1,-1)
	expect(original.kind==Sub.GARAGE and sub.facility(original.id)==original and sub.daily_upkeep()==68 and sub.serving(Sub.GARAGE).is_empty(),
		"A disconnected garage has a physical address and upkeep before it can take paying traffic")
	q = place(h,"Excavate",0,-1,0)
	expect(q.ok and q.excavation_tiles==1 and q.opening_cost==0 and q.cost==200,"Manual excavation adds only the new supported B1 tile")
	q = place(h,Sub.GARAGE,4,-1,0)
	expect(q.ok and q.count==2 and q.left==0 and q.right==8 and q.excavation_tiles==7 and q.facility_cost==6400 and q.cost==7800,
		"A reverse drag buys two garages and only seven new tiles across an existing deck edge")
	expect(sub.facilities.size()==3 and sub.facility_at(1,0).id!=sub.facility_at(1,4).id and sub.facility(original.id).column==-4,
		"Three garages keep distinct footprint addresses independent of purchase order")
	before = Saves.snapshot(h)
	expect(not place(h,Sub.PLATFORM,-8,-1,-8).ok and not place(h,"Excavate",7,-2,8).ok and not place(h,"Excavate",1,-3,2).ok and Saves.snapshot(h)==before,
		"An occupied cell, partial upper support or skipped depth rejects an entire underground purchase")
	var restored = Saves.restore(before)
	expect(restored!=null and restored.substructure.snapshot()==sub.snapshot() and restored.cash==h.cash,
		"The construction snapshot used by Undo restores the paid lots and balance together")
	var blank = Saves.restore(Saves.snapshot(House.new()))
	expect(blank!=null and blank.substructure.deepest()==0 and not Saves.snapshot(blank).has("basement"),
		"A legacy tower needs no underground save key")
	h.creative = true
	h.cash = 0
	q = place(h,"Excavate",-4,-2,-1)
	expect(q.ok and q.cost==1150 and h.cash==0,"Creative excavation retains its posted price and spends no cash")
	return true

func check_connections() -> bool:
	var h = plot()
	var sub: Sub = h.substructure
	for d in range(1,4):
		var q := place(h,"Excavate",-8,-d,7)
		expect(q.ok and q.cost==150+16*Sub.excavation_price(d),"Excavating B%d buys exactly one supported row at its depth price" % d)
	expect(sub.deepest()==3 and not place(h,"Excavate",-1,-4,0).ok,"The third basement is buildable and the fourth is beyond the permit")
	expect(not place(h,"Remove",-8,0,-8).ok and not place(h,"Clear basement",-8,-1,-8).ok,
		"Occupied lower levels retain both their street support and their upper underground deck")
	expect(not place(h,Sub.PASSAGE,6,-1,6).ok and place(h,Sub.PASSAGE,-2,-1,-2).ok,
		"The first access passage must meet the actual street entrance")
	expect(place(h,Sub.PASSAGE,-1,-2,-1).ok and place(h,Sub.PASSAGE,0,-3,0).ok,
		"Offset passages connect excavated levels through independent upper landings")
	var blocked := place(h,Sub.GARAGE,-1,-1,-1)
	expect(not blocked.ok and blocked.reason.contains("passage landing"),"A basement tenant cannot cover the landing of the floor below")
	expect(place(h,Sub.GARAGE,-7,-1,-7).ok and place(h,Sub.PLATFORM,1,-1,1).ok and not place(h,Sub.PASSAGE,-6,-2,-6).ok,
		"Parking and public transit coexist on B1 and a passage cannot rise inside either")
	expect(place(h,Sub.GARAGE,1,-3,1).ok and place(h,Sub.PLATFORM,-5,-3,-5).ok,"Independent B3 facilities can occupy opposite sides of their passage")
	var garage: Dictionary = sub.facility_at(3,4)
	var route: Array[Vector2i] = [Vector2i(3,-3),Vector2i(0,-3),Vector2i(0,-2),Vector2i(-1,-2),Vector2i(-1,-1),Vector2i(-2,-1),Vector2i(-2,0)]
	expect(sub.connected(3) and sub.route(garage.id)==route and sub.serving(Sub.GARAGE).size()==2 and sub.serving(Sub.PLATFORM).size()==2,
		"The B3 customer route crosses each built passage and reaches the lobby at its real lot")
	var upkeep := sub.daily_upkeep()
	var cash: int = h.cash
	var q := place(h,Sub.PASSAGE,-2,-1,-2)
	expect(q.ok and q.action=="close" and q.cost==0 and h.cash==cash and not sub.connected(1) and sub.route(garage.id).is_empty() and sub.serving(Sub.GARAGE).is_empty() and sub.daily_upkeep()==upkeep,
		"Closing the street passage removes dependent routes while the installed facilities still draw upkeep")
	expect(place(h,Sub.PASSAGE,0,-1,0).ok and sub.connected(3) and sub.route(garage.id).back()==Vector2i(0,0),
		"A second lobby passage restores a real alternate access path")
	cash = h.cash
	h.cash = -100
	q = place(h,Sub.PASSAGE,-2,-1,-2)
	expect(q.ok and q.action=="open" and h.cash==-100 and sub.route(garage.id)==route,
		"Reopening the original landing costs nothing even in debt and restores the original route")
	h.cash = cash
	var before := Saves.snapshot(h)
	var restored = Saves.restore(JSON.parse_string(JSON.stringify(before)))
	expect(restored!=null and Saves.snapshot(restored)==before and restored.substructure.route(garage.id)==route,
		"All three rows, facilities, charges and access choices survive JSON")
	q = place(h,"Clear basement",3,-3,3)
	expect(q.ok and q.unit==garage.id and q.left==1 and q.right==5 and q.cost==150 and q.daily_change==-60 and sub.facility(garage.id).is_empty() and sub.covers(3,1,5),
		"Clearing the middle of a garage removes just that facility and preserves its paid deck")
	expect(place(h,"Clear basement",-8,-3,-8).ok and sub.left[3]==-7 and not place(h,"Clear basement",-3,-2,-3).ok,
		"Exposed basement edges can be backfilled and interior structural tiles stay in place")
	if not check_corrupt(h): return false
	if h.start_day():
		var running := Saves.snapshot(h)
		expect(not place(h,Sub.PASSAGE,-2,-1,-2).ok and not place(h,"Excavate",1,-2,3).ok and Saves.snapshot(h)==running,
			"An operating tower rejects free passage switches and construction without changing its active checkpoint")
	else: errors.append("The working underground fixture opens for its first operating day")
	return true

func check_corrupt(h) -> bool:
	var sub: Sub = h.substructure
	var pristine := sub.snapshot()
	for damage in ["support","overlap","fraction","landing","state","duplicate"]:
		var bad := pristine.duplicate(true)
		match damage:
			"support": bad.decks[1][0] = -9
			"overlap": bad.facilities.append([1,-6,Sub.GARAGE,true])
			"fraction": bad.decks[0][1] = 7.5
			"landing": bad.facilities.append([2,-5,Sub.PASSAGE,true])
			"state": bad.facilities.append([2,2,Sub.GARAGE,false])
			"duplicate": bad.facilities.append(bad.facilities[0])
		expect(not sub.restore(h,bad) and sub.snapshot()==pristine,"Reject a damaged underground map atomically: "+damage)
	var saved := Saves.snapshot(h)
	saved.basement.facilities[0][1] = 95
	expect(Saves.restore(saved)==null,"The full save loader also rejects a facility outside the site")
	return true

func check_full_site() -> bool:
	var h := House.new()
	h.set_mode("creative_plot")
	var budget: int = h.cash
	place(h,"Lobby",-3,0,-3)
	place(h,"Floor",Sub.WEST,0,-3)
	place(h,"Floor",0,0,Sub.EAST-1)
	for level in range(1,House.LEVELS):
		if not h.add_floor(): return false
	var roof := House.LEVELS-1
	var roof_office := h.layout.anchor(roof,20)
	if not place(h,"Office",20,roof,20).ok: return false
	var sub: Sub = h.substructure
	for d in range(1,Sub.DEPTHS+1):
		if not place(h,"Excavate",Sub.WEST,-d,Sub.EAST-1).ok: return false
		if not place(h,Sub.PASSAGE,-2,-d,-2).ok: return false
		if not place(h,Sub.GARAGE,-24,-d,-8).ok: return false
		if not place(h,Sub.PLATFORM,0,-d,15).ok: return false
	expect(h.floors_built==220 and h.cash==budget and h.rooms[roof_office]=="Office" and sub.facilities.size()==30,
		"Thirty underground facilities fit beneath a 220-floor tower without changing its top tenant ID or creative funds")
	expect(sub.serving(Sub.GARAGE).size()==15 and sub.serving(Sub.PLATFORM).size()==12 and sub.daily_upkeep()==2328,
		"Three complete basement rows reconcile 144 tiles, three passages, fifteen garages and twelve platforms")
	var saved := Saves.snapshot(h)
	var loaded = Saves.restore(JSON.parse_string(JSON.stringify(saved)))
	expect(loaded!=null and loaded.layout.room_at(loaded,roof,Sub.EAST-1)==roof_office and loaded.substructure.snapshot()==sub.snapshot(),
		"A full-width B3 and the far end of floor 220 retain their independent addresses after reload")
	return true

func run() -> Array[String]:
	expect(check_purchases(),"The underground purchase fixture reaches the creative budget check")
	expect(check_connections(),"The underground connection fixture reaches the operating checkpoint")
	expect(check_full_site(),"The full-height tower with three full-width basements reaches its shared-save check")
	return errors
