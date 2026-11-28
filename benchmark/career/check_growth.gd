extends RefCounted
const House = preload("res://career/station_house.gd")
const Saves = preload("res://career/saves.gd")
var errors: Array[String] = []

func expect(value: bool, label: String):
	if not value: errors.append(label)

func operate(h):
	h.start_day()
	for tick in 4000:
		h.tick()
		if h.phase < 0: return
	errors.append("Operating a growing tower must reach the next dawn")

func reinvest(h):
	while h.cars < 3 and h.can_afford(2700): h.add_car()
	if not h.transport.built() and h.can_afford(3800): h.transport.edit(h,2)
	while h.utilities.demand(h) > h.utilities.capacity() and h.utilities.can_upgrade(h):
		h.utilities.upgrade(h)
	for floor_id in range(1,h.floors_built):
		for side in 2:
			var unit: int = floor_id*2+side
			if h.rooms[unit] == "Empty":
				h.build_unit(unit,"Office" if side == 0 or floor_id%3 != 0 else "Café")
			if h.rooms[unit] in ["Apartment","Office"]: h.set_rent(unit,0)
	if h.floors_built >= 18 or h.cash < 8500: return
	if not h.add_floor(): return
	var top: int = h.floors_built-1
	h.add_stair(top)
	h.toggle_stop(top)
	if top%3 == 0: h.transport.edit(h,top)
	h.build_unit(2*top,"Office")
	h.build_unit(2*top+1,"Office" if top%3 != 0 else "Café")

func run() -> Array:
	var starter := House.new()
	for i in 9: expect(starter.add_floor(),"First permit allows twelve floors")
	var before: int = starter.cash
	expect(not starter.add_floor() and starter.cash == before,"Permit rejects the thirteenth floor without charging")
	var clone := House.new()
	clone.set_rent(4,2)
	var quote := clone.copy_floor_price(2)
	before = clone.cash
	expect(quote == 7950 and clone.copy_floor(2) and clone.cash == before-quote and clone.floors_built == 4,
		"Floor copying buys the deck, stop and both rooms at the quoted price")
	expect(clone.rooms[6] == "Office" and clone.rent[6] == 2 and clone.stops[3] and clone.occupancy[6] < clone.occupancy[4],
		"Copies retain rent and connectivity but start with new leases")
	clone.cash = 0
	expect(not clone.copy_floor(2) and clone.floors_built == 4 and clone.cash == 0,"Unaffordable floor copies change nothing")
	var h := House.new()
	h.add_stair(1)
	h.add_stair(2)
	var reached: Array[int] = [1]
	for day_index in 60:
		if day_index > 0: reinvest(h)
		operate(h)
		if h.rating != reached.back(): reached.append(h.rating)
		if h.rating == 5: break
	expect(reached == [1,2,3,4,5] and not h.creative and h.floor_limit() == 220,
		"Player construction and operating income can earn all five permits from the starting budget")
	if h.rating == 5:
		for day_index in 70:
			if h.cash >= 330000: break
			operate(h)
		while h.floors_built < 220 and h.add_floor(): pass
		expect(h.floors_built == 220 and h.build_unit(438,"Office") and h.toggle_stop(219) and h.transport.edit(h,219),
			"A self-financed career can open a connected new office on floor 220")
		var restored = Saves.restore(JSON.parse_string(JSON.stringify(Saves.snapshot(h))))
		expect(restored != null and not restored.creative and restored.rooms[438] == "Office" and restored.transport.express_stops[219],
			"A shared career retains the uppermost floor and its interchange")
		if restored != null:
			operate(restored)
			expect(restored.attempted[438] > 0 and restored.missed[438] == 0,"Workers reach the 220th-floor office after loading")
	var example := House.new("waterfront")
	example.set_mode("example")
	expect(example.creative and example.floors_built == 220 and example.rooms[438] == "Office","Populated example opens at the height limit")
	var creative := House.new()
	creative.set_mode("creative")
	before = creative.cash
	expect(creative.build_unit(3,"Hotel") and creative.copy_floor(1) and creative.cash == before,
		"Creative building and rated rooms work without capital charges")
	var loaded = Saves.restore(JSON.parse_string(JSON.stringify(Saves.snapshot(creative))))
	expect(loaded != null and loaded.creative and loaded.rooms[7] == "Hotel","Creative construction survives JSON sharing")
	return errors
