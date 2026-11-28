extends RefCounted
const House = preload("res://career/station_house.gd")

static func snapshot(h) -> Dictionary:
	var units := []
	for i in range(h.floors_built * 2):
		units.append([h.rooms[i], h.rent[i], h.occupancy[i], h.satisfaction[i], h.findings[i]])
	return {"schema":3,"creative":h.creative,"site_id":h.site_id,"day":h.day,"floors":h.floors_built,"cash":h.cash,"rating":h.rating,"cars":h.cars,
		"stops":h.stops.slice(0,h.floors_built),"stairs":h.stairs.slice(0,h.floors_built),"units":units,"ledger":h.receipt.duplicate(),
		"express_stops":h.transport.express_stops.slice(0,h.floors_built),"venues":h.venues.snapshot(),"debt":h.credit.principal,
		"escalator_links":h.transport.escalator_links.slice(0,h.floors_built),
		"utilities":h.utilities.snapshot(),
		"housekeeping":{"crew":h.operations.crew,"dirty":Array(h.operations.dirty.slice(0,h.floors_built*2))}}

static func integer(v, low: int, high: int) -> bool:
	return (v is int or v is float) and is_finite(float(v)) and float(v) == floorf(float(v)) and v >= low and v <= high

static func restore(data):
	if not data is Dictionary or not integer(data.get("schema"),1,3): return null
	var site = data.get("site_id","interchange")
	if not site is String or site not in House.Sites.IDS: return null
	for rule in [["day",1,10000000],["floors",1,House.LEVELS],["cash",-2000000000,2000000000],["cars",1,3],["rating",1,5 if data.schema >= 3 else 2]]:
		if not integer(data.get(rule[0]),rule[1],rule[2]): return null
	if not data.get("creative",false) is bool: return null
	if not data.get("stops") is Array: return null
	var stored: int = data.stops.size()
	if stored < data.floors or stored > House.LEVELS: return null
	for name in ["stops","stairs"]:
		if not data.get(name) is Array or data[name].size() != stored: return null
		for value in data[name]:
			if not value is bool: return null
	if not data.stops[0] or not data.get("units") is Array or data.units.size() != stored*2: return null
	var h := House.new(site)
	h.rooms.fill("Empty")
	h.occupancy.fill(0)
	h.stops.fill(false)
	h.stairs.fill(false)
	for i in data.units.size():
		var u = data.units[i]
		if not u is Array or u.size() != 5 or not u[0] is String: return null
		var kind: String = u[0]
		if kind != "Empty" and kind != "Lobby" and not House.ROOMS.has(kind): return null
		if (kind == "Lobby") != (i == 0) or (i >= int(data.floors)*2 and kind != "Empty"): return null
		var cap: int = House.ROOMS[kind][1] if House.ROOMS.has(kind) else 0
		if not integer(u[1],0,2) or not integer(u[2],0,cap) or not integer(u[3],0,100): return null
		if not u[4] is String or u[4].length() > 320: return null
		h.rooms[i] = kind
		h.rent[i] = int(u[1])
		h.occupancy[i] = int(u[2])
		h.satisfaction[i] = int(u[3])
		h.findings[i] = u[4]
	if not data.get("ledger") is Dictionary: return null
	if not data.ledger.is_empty():
		for key in ["day","rents","sales","upkeep","net","quality","unreachable","population"]:
			if not integer(data.ledger.get(key),-2000000000,2000000000): return null
			h.receipt[key] = int(data.ledger[key])
		if h.receipt.day+1 != data.day or h.receipt.net != h.receipt.rents+h.receipt.sales-h.receipt.upkeep: return null
		for key in ["hotel_income","housekeeping","hotel_checkins","hotel_checkouts","hotel_cleaned","hotel_denied","hotel_unreachable","visitor_sales",
			"retail_sales","ticket_sales","shop_visits","show_attendance","venue_full","venue_unreachable","venue_late","interest","utility_upkeep","utility_lost_sales"]:
			if not integer(data.ledger.get(key,0),0,2000000000): return null
			h.receipt[key] = int(data.ledger.get(key,0))
		if h.receipt.hotel_income > h.receipt.rents or h.receipt.housekeeping+h.receipt.interest+h.receipt.utility_upkeep > h.receipt.upkeep: return null
		if h.receipt.visitor_sales + h.receipt.retail_sales + h.receipt.ticket_sales > h.receipt.sales: return null
		if h.receipt.retail_sales > h.receipt.shop_visits*House.Venues.PRICE.Shop or h.receipt.ticket_sales > h.receipt.show_attendance*House.Venues.PRICE["Music Hall"]: return null
	h.floors_built = int(data.floors)
	if not h.venues.restore(data.get("venues",[]),h): return null
	if not h.credit.restore(data.get("debt",0)): return null
	if not h.utilities.restore(data.get("utilities",{})): return null
	h.cash = int(data.cash)
	h.day = int(data.day)
	h.cars = int(data.cars)
	h.rating = int(data.rating)
	h.creative = data.get("creative",false) if data.schema >= 3 else false
	for i in stored:
		h.stops[i] = data.stops[i]
		h.stairs[i] = data.stairs[i]
	var express = data.get("express_stops",[])
	if not express is Array or (not express.is_empty() and express.size() != stored): return null
	if not express.is_empty():
		express = express.duplicate()
		while express.size() < House.LEVELS: express.append(false)
	if not h.transport.restore_stops(express, h.floors_built): return null
	var escalators = data.get("escalator_links",[])
	if not escalators is Array or (not escalators.is_empty() and escalators.size() != stored): return null
	if not h.transport.restore_escalators(escalators,h.floors_built): return null
	if int(data.schema) >= 2:
		var service = data.get("housekeeping")
		if not service is Dictionary or not integer(service.get("crew"),0,House.HotelService.MAX_CREW): return null
		if not service.get("dirty") is Array or service.dirty.size() != stored*2: return null
		h.operations.crew = int(service.crew)
		for unit in service.dirty.size():
			var remaining: int = House.ROOMS["Hotel"][1] - h.occupancy[unit] if h.rooms[unit] == "Hotel" else 0
			if not integer(service.dirty[unit],0,remaining): return null
			h.operations.dirty[unit] = int(service.dirty[unit])
	h.sim = h.make_transit([])
	h.summary = "Ready to plan day %d." % h.day
	return h

static func read_one(path: String):
	if not FileAccess.file_exists(path): return null
	var file := FileAccess.open(path,FileAccess.READ)
	if file == null or file.get_length() > 1048576: return null
	var parser := JSON.new()
	if parser.parse(file.get_as_text()) != OK: return null
	return restore(parser.data)

static func write_slot(h, path: String) -> bool:
	if h.phase != -1: return false
	var absolute := ProjectSettings.globalize_path(path)
	if DirAccess.make_dir_recursive_absolute(absolute.get_base_dir()) != OK: return false
	var temp := absolute + ".%d-%d.tmp" % [OS.get_process_id(),Time.get_ticks_usec()]
	var file := FileAccess.open(temp,FileAccess.WRITE)
	if file == null: return false
	file.store_string(JSON.stringify(snapshot(h),"\t"))
	file.close()
	var success := read_one(temp) != null
	if success and read_one(absolute) != null:
		success = DirAccess.copy_absolute(absolute,absolute+".bak") == OK
	if success: success = DirAccess.rename_absolute(temp,absolute) == OK
	if not success: DirAccess.remove_absolute(temp)
	return success

static func load_slot(path: String):
	var current = read_one(path)
	return current if current != null else read_one(path+".bak")
