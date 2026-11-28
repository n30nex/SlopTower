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
	check_plot_limits()
	return errors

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
