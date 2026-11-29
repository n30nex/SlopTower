extends RefCounted
const House = preload("res://career/station_house.gd")
const Saves = preload("res://career/saves.gd")
const Plan = preload("res://career/floor_plan.gd")
var errors: Array[String] = []

func expect(ok: bool, label: String):
	if not ok: errors.append(label)

func place(h, kind: String, x: int, floor_id: int, end_x: int, end_floor: int) -> Dictionary:
	return h.layout.apply(h,kind,Vector2i(x,floor_id),Vector2i(end_x,end_floor))

func run() -> Array:
	var h := House.new()
	h.set_mode("plot")
	var p := h.layout
	var wallet := h.cash
	expect(not h.start_day() and not h.add_floor(),"A vacant site needs a street entrance")
	expect(Saves.restore(JSON.parse_string(JSON.stringify(Saves.snapshot(h)))) != null,"An empty construction site can be shared")
	expect(not place(h,"Office",2,0,2,0).ok and not place(h,"Lobby",3,1,1,1).ok and h.cash == wallet,"Invalid first strokes do not charge")
	var lobby := place(h,"Lobby",6,0,3,0)
	expect(lobby.ok and h.cash==wallet-1600 and p.lobby_column==3 and p.width(0)==4,"Draw a four-tile lobby right-to-left away from the old center")
	expect(place(h,"Lobby",3,0,2,0).ok and p.lobby_column==2 and p.width(0)==5,"The original street lobby can be widened")
	expect(place(h,"Floor",2,0,-6,0).ok and place(h,"Floor",6,0,12,0).ok,"Street floor extends on both sides of the lobby")
	var second := place(h,"Floor",12,1,-6,1)
	expect(second.ok and second.cost==19*150+100 and h.floors_built==2,"A floor's length and price follow its supported drag")
	var third := place(h,"Floor",0,2,9,2)
	expect(third.ok and p.left[2]==0 and p.right[2]==10,"A narrower upper floor makes a setback")
	wallet = h.cash
	expect(not place(h,"Floor",0,3,14,3).ok and not place(h,"Floor",0,4,1,4).ok and h.cash==wallet,"Unsupported construction never buys a partial run")
	var office := place(h,"Office",7,1,7,1)
	var office_id := p.anchor(1,7)
	expect(office.ok and p.room_at(h,1,10)==office_id and h.rooms[office_id]=="Office","One new office occupies four actual tiles")
	expect(not place(h,"Floor",0,0,Plan.EAST,0).ok and not place(h,"Office",4,1,4,1).ok,"Boundaries and overlapping footprints are enforced")
	wallet = h.cash
	expect(not place(h,"Apartment",-6,1,0,1).ok and wallet==h.cash and p.room_at(h,1,-6)<0,"An unaffordable room run has no partial tenants")
	h.creative = true
	var row := place(h,"Apartment",-6,1,0,1)
	expect(row.ok and row.count==3 and p.room_at(h,1,-5)!=p.room_at(h,1,-2) and h.cash==wallet,"A single stroke stamps three separate rentable apartments")
	expect(place(h,"Café",8,0,8,0).ok and place(h,"Hotel",4,2,4,2).ok,"Narrow commercial and hospitality footprints fit on the same grid")
	expect(not place(h,"Shaft",5,1,5,2).ok and place(h,"Shaft",5,0,5,2).ok,"Build a street-to-roof lift at the chosen location")
	expect(p.lift_column==5 and h.stops[1] and h.stops[2] and not place(h,"Shaft",8,0,8,1).ok,"Shaft extensions align with the existing physical shaft")
	expect(place(h,"Stairs",-2,1,-2,1).ok and place(h,"Escalators",3,2,3,2).ok,"Place flights at independent horizontal positions")
	expect(not place(h,"Remove",2,0,2,0).ok and not place(h,"Remove",12,0,12,0).ok,"Protect the lobby and load-bearing floor below a setback")
	expect(place(h,"Remove",9,1,9,1).ok and h.rooms[office_id]=="Empty" and p.room_at(h,1,10)<0,"Demolishing any tile clears the whole tenant")
	expect(place(h,"Office",7,1,7,1).ok and place(h,"Remove",9,2,9,2).ok and p.right[2]==9,"Demolition frees the footprint and exposed deck edges can be trimmed")
	expect(place(h,"Remove link",-2,1,-2,1).ok and not h.stairs[0] and place(h,"Stairs",0,1,0,1).ok,"A stair flight can be relocated")
	expect(place(h,"Remove link",5,2,5,2).ok and not h.stops[2] and place(h,"Shaft",5,1,5,2).ok,"A shaft can be shortened and extended again")
	expect(place(h,"Express",2,0,2,2).ok and p.express_column==2 and h.transport.express_stops[2] and not h.transport.express_stops[1],"Draw a separate express bank serving just its endpoints")
	expect(place(h,"Express",2,1,2,1).ok and h.transport.express_stops[1],"A click adds an intermediate transfer stop to the express bank")
	expect(h.sim.transfer_walk_seconds>h.sim.TRANSFER_WALK_SECONDS,"Widely spaced shafts add walking time to a transfer")
	h.creative = false
	var saved := Saves.snapshot(h)
	var loaded = Saves.restore(JSON.parse_string(JSON.stringify(saved)))
	expect(loaded!=null and Saves.snapshot(loaded)==saved,"All footprints, links, rooms and inventory survive sharing")
	if loaded != null:
		expect(loaded.utilities.demand(loaded)>50 and loaded.start_day(),"Wing tenants draw power and open for the day")
		for tick in 5000:
			loaded.tick()
			if loaded.phase<0: break
		expect(loaded.phase<0 and loaded.attempted[office_id]>0 and loaded.missed[office_id]==0 and loaded.receipt.rents>0 and loaded.receipt.hotel_checkins>0,"New wing occupants travel, check in and earn a real day's income")
		expect(Saves.restore(JSON.parse_string(JSON.stringify(Saves.snapshot(loaded))))!=null,"A finished operating day in a custom tower survives JSON")
	var bad := saved.duplicate(true)
	bad.floor_plan.decks[2][0] = -20
	expect(Saves.restore(bad)==null,"Reject an unsupported saved deck")
	bad = saved.duplicate(true)
	bad.floor_plan.tenants.append(bad.floor_plan.tenants[0])
	expect(Saves.restore(bad)==null,"Reject duplicate custom units")
	var old := Saves.snapshot(House.new("waterfront"))
	old.schema = 3
	old.erase("floor_plan")
	var legacy = Saves.restore(old)
	expect(legacy!=null and legacy.rooms[6]=="Hotel" and legacy.layout.width(6)==4 and place(legacy,"Floor",-4,0,-9,0).ok,"An original two-bay save opens and can expand sideways")
	check_starter_lobby()
	check_tenant_strokes()
	check_stop_and_frontage()
	check_plot_limits()
	return errors

func check_starter_lobby():
	for column: int in [Plan.WEST,0,Plan.EAST-1]:
		var h := House.new()
		h.set_mode("plot")
		var before := Saves.snapshot(h)
		var cell := Vector2i(column,0)
		var west := mini(column,Plan.EAST-4)
		var q := h.layout.quote(h,"Lobby",cell,cell)
		expect(q.ok and q.left==west and q.right==west+4 and q.lobby_cost==1000 and q.deck_cost==600 and q.cost==1600 and Saves.snapshot(h)==before,
			"A new street click previews a complete four-tile lobby inside the boundary at lot %d" % column)
		expect(h.layout.apply(h,"Lobby",cell,cell)==q and h.layout.lobby_column==west and h.layout.width(0)==4,
			"The clicked lobby commits its displayed entrance and floor footprint")
		q = place(h,"Office",west,1,west,1)
		expect(q.ok and q.cost==3900 and h.cash==int(before.cash)-5500,
			"A clicked starter lobby immediately supports a four-tile office for $5,500 in total")
		var edge := west+4 if west+4 < Plan.EAST else west-1
		q = place(h,"Lobby",edge,0,edge,0)
		expect(q.ok and q.left==edge and q.right==edge+1 and q.lobby_cost==100 and q.deck_cost==150 and q.cost==250 and h.layout.width(0)==5,
			"Clicking the existing lobby edge adds exactly one tile")
	var vacant := House.new()
	vacant.set_mode("plot")
	vacant.cash = 1599
	var unpaid := Saves.snapshot(vacant)
	var outside := place(vacant,"Lobby",Plan.EAST,0,Plan.EAST,0)
	expect(not outside.ok and outside.reason.contains("boundary") and not place(vacant,"Lobby",0,0,0,0).ok and Saves.snapshot(vacant)==unpaid,
		"An unaffordable initial click and an off-site click leave a vacant site untouched")
	var narrow := place(vacant,"Lobby",Plan.EAST-1,0,Plan.EAST-2,0)
	expect(narrow.ok and narrow.right-narrow.left==2 and narrow.cost==1300,
		"A reverse two-tile entrance drag stays precisely two tiles wide")

func check_tenant_strokes():
	var h := House.new()
	h.set_mode("plot")
	h.cash = 80000
	var p := h.layout
	place(h,"Lobby",-12,0,11,0)
	var before := Saves.snapshot(h)
	var cell := Vector2i(-4,1)
	var q := p.quote(h,"Office",cell,cell)
	expect(q.ok and q.count==1 and q.tenant_cost==3200 and q.deck_tiles==4 and q.deck_cost==700 and q.storey_cost==100 and q.cost==3900,
		"The first office above a lobby quotes its room, four tiles and one storey before building")
	expect(Saves.snapshot(h)==before,"Hovering a room on the next storey leaves the tower untouched")
	expect(p.apply(h,"Office",cell,cell)==q and h.cash==int(before.cash)-3900 and h.floors_built==2 and p.left[1]==-4 and p.right[1]==0 and p.room_at(h,1,-1)==p.anchor(1,-4),
		"One paid click builds only the quoted upper floor and moves its tenant in")
	expect(place(h,"Floor",0,1,1,1).ok,"An empty manual extension can meet a direct-build tenant")
	var wallet := h.cash
	q = place(h,"Apartment",0,1,3,1)
	expect(q.ok and q.count==2 and q.tenant_cost==5200 and q.deck_tiles==4 and q.deck_cost==600 and q.storey_cost==0 and q.cost==5800 and h.cash==wallet-q.cost and p.right[1]==6,
		"Two apartments spanning existing and new floor pay for only four newly laid tiles")
	q = place(h,"Café",-6,1,-8,1)
	expect(q.ok and q.count==2 and q.left==-8 and q.right==-4 and q.deck_tiles==4 and p.room_at(h,1,-7)!=p.room_at(h,1,-5),
		"A reverse stroke builds two separate narrow cafés left of the first office")
	expect(place(h,"Floor",-2,2,-1,2).ok,"A narrow empty deck can start the next floor")
	q = place(h,"Office",0,2,-4,2)
	expect(q.ok and q.deck_tiles==6 and q.tenant_cost==6400 and q.deck_cost==900 and q.storey_cost==0 and q.cost==7300 and p.left[2]==-4 and p.right[2]==4,
		"A tenant stroke can extend both sides of an existing two-tile deck at its exact marginal price")
	before = Saves.snapshot(h)
	expect(not place(h,"Apartment",-8,2,-2,2).ok and not place(h,"Office",2,3,2,3).ok and not place(h,"Office",0,4,0,4).ok,
		"An occupied tile, partial support or skipped storey each rejects the entire room run")
	expect(not place(h,"Apartment",8,1,8,1).ok and not place(h,"Office",Plan.EAST-1,0,Plan.EAST-1,0).ok and not place(h,"Shop",-8,2,-8,2).ok and not place(h,"Office",8,h.floor_limit(),8,h.floor_limit()).ok,
		"An isolated wing, lot boundary, tenant rating and height permit each constrain automatic decking")
	expect(Saves.snapshot(h)==before,"Rejected room strokes preserve the complete tower and balance")
	h.cash = 3899
	before = Saves.snapshot(h)
	q = place(h,"Office",-4,3,-4,3)
	expect(not q.ok and q.cost==3900 and q.deck_tiles==4 and q.tenant_cost==3200 and Saves.snapshot(h)==before,
		"Affording the tenant alone cannot buy part of its supporting floor")
	h.rating = 3
	h.cash = 11700
	q = place(h,"Music Hall",-4,3,-4,3)
	expect(q.ok and q.tenant_cost==6800 and q.deck_tiles==6 and q.deck_cost==1000 and q.cost==7800 and h.cash==3900,
		"A six-tile venue opens a storey with one room and one structural charge")
	before = Saves.snapshot(h)
	q = place(h,"Office",-1,3,-1,3)
	expect(not q.ok and q.reason.contains("music hall") and Saves.snapshot(h)==before,
		"A partially overlapping office preserves both the hall and its unbuilt neighboring tile")
	var dawn = Saves.restore(JSON.parse_string(JSON.stringify(Saves.snapshot(h))))
	expect(dawn!=null and Saves.snapshot(dawn)==Saves.snapshot(h),"Direct-build frontage and tenant widths round-trip in a planning save")
	expect(h.start_day(),"A directly built tower opens for work")
	if h.phase >= 0:
		var fitted:=p.anchor(4,-4)
		expect(place(h,"Office",-4,4,-4,4).ok and h.cash==0 and h.opening_tomorrow.has(fitted) and h.occupancy[fitted]==0,
			"An affordable supported roof office can be fitted out during service for the following day")

func check_stop_and_frontage():
	var h := House.new()
	h.set_mode("plot")
	h.cash = 80000
	var p := h.layout
	place(h,"Lobby",-12,0,11,0)
	place(h,"Floor",-12,1,11,1)
	place(h,"Floor",-12,2,11,2)
	place(h,"Shaft",2,0,2,2)
	var wallet := h.cash
	var q := place(h,"Shaft",2,1,2,1)
	expect(q.ok and q.stop_action=="close" and q.cost==0 and h.cash==wallet and not h.stops[1] and h.stops[2] and p.lift_top==2,
		"A single click closes just that upper street lift stop without truncating its shaft")
	var before := Saves.snapshot(h)
	expect(not place(h,"Office",-1,1,-1,1).ok and not h.build_unit(p.anchor(1,0),"Office") and Saves.snapshot(h)==before,
		"A closed lift still reserves its column for brush and inspector construction")
	h.cash = Plan.STOP_COST-1
	q = place(h,"Shaft",2,1,2,1)
	expect(not q.ok and q.stop_action=="open" and q.cost==Plan.STOP_COST and not h.stops[1],"Reopening an unpaid upper stop leaves it closed")
	h.cash = wallet
	q = place(h,"Shaft",2,1,2,1)
	expect(q.ok and q.stop_action=="open" and q.cost==Plan.STOP_COST and h.stops[1] and h.cash==wallet-Plan.STOP_COST and not place(h,"Shaft",2,0,2,0).ok,
		"Reopening charges once and the street landing remains permanent")
	place(h,"Express",8,0,8,2)
	place(h,"Lift bank",-6,0,-6,2)
	place(h,"Stairs",-10,1,-10,1)
	place(h,"Escalators",5,2,5,2)
	before = Saves.snapshot(h)
	expect(not place(h,"Apartment",7,1,7,1).ok and not place(h,"Café",-7,2,-7,2).ok,
		"A skipped express stop and a bank passing through the floor still reserve their shafts")
	expect(not place(h,"Office",-12,1,-12,1).ok and not place(h,"Café",4,1,4,1).ok and not place(h,"Café",4,2,4,2).ok,
		"Tenant footprints respect each end of placed flights")
	expect(not place(h,"Office",9,0,9,0).ok and Saves.snapshot(h)==before,"A stroke into the street lobby cannot add floor beyond it")
	expect(place(h,"Condo",-4,1,-4,1).ok and not place(h,"Office",3,1,3,1).ok,
		"Rooms can touch an unoccupied edge and cannot straddle a nearby landing")
	var condo := p.anchor(1,-4)
	h.start_day()
	for step in 6000:
		if h.phase < 0: break
		h.tick()
	expect(h.phase<0 and h.condos.owned(condo),"A buyer takes ownership of the connected condo")
	before = Saves.snapshot(h)
	q = place(h,"Office",-4,1,-4,1)
	expect(not q.ok and q.reason.contains("condo") and Saves.snapshot(h)==before,"A paid stroke leaves an owner's deed, frontage and cash intact")

func check_plot_limits():
	var h := House.new()
	h.set_mode("creative_plot")
	place(h,"Lobby",Plan.WEST,0,Plan.WEST+3,0)
	place(h,"Floor",Plan.WEST+3,0,Plan.EAST-1,0)
	for f in range(1,House.LEVELS):
		if not place(h,"Floor",Plan.WEST,f,Plan.EAST-1,f).ok:
			errors.append("A complete supported row can be built up to floor 220")
			return
	var roof := House.LEVELS-1
	expect(place(h,"Shop",Plan.EAST-3,roof,Plan.EAST-3,roof).ok and place(h,"Express",Plan.EAST-1,0,Plan.EAST-1,roof).ok,
		"Full-width construction reaches the far side of floor 220 and connects it to express service")
	expect(not place(h,"Floor",Plan.WEST,House.LEVELS,Plan.EAST-1,House.LEVELS).ok,"The next drag beyond the 220-floor permit is rejected")
	var saved = Saves.restore(JSON.parse_string(JSON.stringify(Saves.snapshot(h))))
	var top_shop := h.layout.anchor(roof,Plan.EAST-3)
	expect(saved!=null and saved.rooms[top_shop]=="Shop" and saved.layout.room_at(saved,roof,Plan.EAST-1)==top_shop,"The outermost upper room survives saving at full site width")
