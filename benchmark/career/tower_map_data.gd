extends RefCounted
## A frontage tile is one texel. Both the survey and the cutaway sample the
## same room states; floor setbacks stay transparent all the way to the roof.
const Plan = preload("res://career/floor_plan.gd")
const WIDTH := Plan.EAST - Plan.WEST
const STRAINED := 16
enum { STRUCTURE, CONDITION, PRICES, HOTELS, WAITS, CONCOURSE }
enum { DECK, HOME, WORK, PUBLIC_SPACE, GOOD, CAUTION, BAD, FIXED, STANDARD }
const INKS := [Color("#384c53"),Color("#afa8d5"),Color("#75b6b0"),Color("#d7bb83"),
	Color("#76dab6"),Color("#efbd72"),Color("#e88d83"),Color("#99a9b6"),Color("#8cb6dd")]
const MODES := ["Structure","Tenant condition","Prices","Hotel readiness","Lift waits","Concourse access"]
const LEGENDS := [
	[["Homes",HOME],["Work",WORK],["Public",PUBLIC_SPACE]],
	[["72–100",GOOD],["48–71",CAUTION],["0–47",BAD],["No report",FIXED]],
	[["Value",GOOD],["Standard",STANDARD],["Premium",CAUTION],["Fixed",FIXED]],
	[["Ready",GOOD],["Dirty stock",CAUTION],["No vacancy",FIXED],["Blocked",BAD]],
	[["<15s",GOOD],["15–44s",CAUTION],["45s+",BAD],["No data",FIXED]],
	[["Connected",GOOD],["Full",CAUTION],["No route",BAD],["Closed",FIXED]]]
var mode := STRUCTURE
var house
var architecture_id := 0
var floors := 1
var bottom := 0
var service_colors := {}
var west := -4
var east := 4
var sections: Array[Array] = []
var colors := PackedByteArray()
var strain := PackedByteArray()
var pixels := PackedByteArray()
var atlas: ImageTexture
var palette: ImageTexture
var banks: Array[Dictionary] = []
var waiting := {} # Vector2i(dispatch bank, floor) -> Vector2i(headcount, oldest seconds).
var queue_sim := 0
var queue_tick := -1
var queue_minute := -1
var queue_live := false

func _init():
	var swatches := Image.create_empty(INKS.size(),1,false,Image.FORMAT_RGBA8)
	for i in INKS.size(): swatches.set_pixel(i,0,INKS[i])
	palette = ImageTexture.create_from_image(swatches)

func sync_layout(station) -> bool:
	var identity: int = station.board.architecture.get_instance_id()
	if architecture_id == identity: return false
	architecture_id = identity
	house = station.house
	floors = house.floors_built
	bottom = -house.substructure.deepest()
	service_colors.clear()
	west = Plan.EAST
	east = Plan.WEST
	sections.clear()
	pixels.resize(WIDTH*(floors-bottom)*4)
	pixels.fill(0)
	colors.resize(Plan.SLOTS)
	colors.fill(255)
	strain.resize(Plan.SLOTS)
	strain.fill(0)
	for f in floors:
		var row: Array = house.layout.sections(house,f)
		sections.append(row)
		if not row.is_empty():
			west = mini(west,house.layout.left[f])
			east = maxi(east,house.layout.right[f])
		for section: Vector3i in row: paint_section(f,section,DECK)
	for d in range(1,-bottom+1):
		var left: int = house.substructure.left[d]
		var right: int = house.substructure.right[d]
		west = mini(west,left)
		east = maxi(east,right)
		paint_section(-d,Vector3i(left,right-left,-1),DECK)
	if west >= east:
		west = -4
		east = 4
	sync_banks()
	queue_sim = 0
	queue_tick = -1
	atlas = null
	return true

func sync_banks():
	banks.clear()
	var sim = house.sim
	if house.layout.lift_installed:
		banks.append({"id":0,"name":"Street lift","x":house.layout.lift_x(),"low":0,"high":house.layout.lift_top,
			"stops":house.stops,"active":true})
	if house.transport.built():
		banks.append({"id":sim.express_bank,"name":"Express lift","x":house.layout.express_x(),"low":0,
			"high":house.transport.express_stops.rfind(true),"stops":house.transport.express_stops,"active":true})
	for i in house.transport.extra_banks.size():
		var bank: Dictionary = house.transport.extra_banks[i]
		banks.append({"id":sim.first_extra_bank+i,"name":"%s %d" % ["Crew lift" if bank.access == 1 else "Lot lift",int(bank.column)-Plan.WEST+1],
			"x":Plan.world_x(bank.column),"low":bank.bottom,"high":bank.top,"stops":bank.stops,"active":house.transport.bank_active(i,house.clock_minute)})

func sample_queues():
	var sim = house.sim
	var key: int = sim.get_instance_id()
	var live: bool = house.phase >= 0 and house.cohort_started
	if key == queue_sim and queue_tick == sim.now and live == queue_live and (live or queue_minute == house.clock_minute): return
	if key != queue_sim: sync_banks()
	# The dispatcher freezes each bank's schedule for its current cohort.
	for bank: Dictionary in banks:
		if house.phase >= 0 and house.cohort_started: bank.active = sim.bank_active(bank.id)
		else:
			var extra: int = sim.extra_index(bank.id)
			bank.active = extra < 0 or house.transport.bank_active(extra,house.clock_minute)
	queue_sim = key
	queue_tick = sim.now
	queue_minute = house.clock_minute
	queue_live = live
	waiting.clear()
	if not live: return
	# FIFO heads retain the oldest live wait, including cars already dispatched
	# to a landing. Boarding consumes a head, so boarded riders disappear.
	for bank in sim.open_queues.size():
		for queue_key: int in sim.open_queues[bank]:
			var queue = sim.queues[queue_key]
			var count: int = queue.ids.size()-queue.head
			if count == 0: continue
			var id := Vector2i(bank,(queue_key/2)%sim.floors)
			var both: Vector2i = waiting.get(id,Vector2i.ZERO)
			var age: int = sim.now-sim.state_since[queue.ids[queue.head]]
			waiting[id] = Vector2i(both.x+count,maxi(both.y,age))

func classification(unit: int) -> int:
	var kind: String = house.rooms[unit]
	match mode:
		STRUCTURE:
			if kind in ["Apartment","Condo","Hotel"]: return HOME
			if kind == "Office": return WORK
			return PUBLIC_SPACE
		CONDITION:
			var report: Dictionary = house.tenant_query.evaluation(house,unit)
			if report.is_empty(): return DECK
			if not report.observed: return FIXED
			var tone := GOOD if report.score >= 72 else (CAUTION if report.score >= 48 else BAD)
			return tone | STRAINED if int(report.get("high",0))>0 else tone
		PRICES:
			if kind in ["Office","Apartment","Hotel","Condo"] and not house.condos.owned(unit):
				return [GOOD,STANDARD,CAUTION][house.rent[unit]]
			if kind != "Lobby": return FIXED
		HOTELS:
			if kind != "Hotel": return DECK
			var dirty: int = house.operations.dirty[unit]
			var ready: int = house.operations.ready(house,unit)
			if dirty > 0: return CAUTION if ready > 0 else BAD
			return GOOD if ready > 0 else FIXED
	return DECK

func paint_section(f: int, section: Vector3i, color: int, stressed := false):
	var offset := ((floors-1-f)*WIDTH + section.x-Plan.WEST)*4
	for i in section.y:
		pixels[offset] = color
		pixels[offset+1] = 255 if i == 0 else 0
		pixels[offset+2] = 255 if i == section.y-1 else 0
		pixels[offset+3] = 160 if stressed else 255
		offset += 4

func sample_rooms():
	var changed := atlas == null
	for facility: Dictionary in house.substructure.facilities:
		var tone := DECK
		if mode == STRUCTURE: tone = PUBLIC_SPACE
		elif mode == CONCOURSE:
			var stats: Dictionary = house.concourse.facility_status(house,facility.id)
			tone = GOOD
			if not facility.open: tone = FIXED
			elif not stats.connected: tone = BAD
			elif facility.kind == "Parking garage" and stats.parked >= stats.capacity: tone = CAUTION
		if service_colors.get(facility.id,-1) != tone:
			service_colors[facility.id] = tone
			paint_section(-int(facility.depth),Vector3i(facility.column,facility.width,-1),tone)
			changed = true
	for f in floors:
		for section: Vector3i in sections[f]:
			var unit := section.z
			if unit < 0: continue
			var state := classification(unit)
			var color := state & (STRAINED-1)
			var stressed := int((state & STRAINED) != 0)
			if colors[unit] == color and strain[unit] == stressed: continue
			colors[unit] = color
			strain[unit] = stressed
			paint_section(f,section,color,stressed != 0)
			changed = true
	if changed:
		var raster := Image.create_from_data(WIDTH,floors-bottom,false,Image.FORMAT_RGBA8,pixels)
		if atlas == null: atlas = ImageTexture.create_from_image(raster)
		else: atlas.update(raster)

func bank_at(col: float, f: int) -> Dictionary:
	var best := {}
	var distance := 0.68
	for bank: Dictionary in banks:
		if f < bank.low or f > bank.high: continue
		var gap := absf(col-float(bank.x)/Plan.TILE)
		if gap < distance:
			best = bank
			distance = gap
	return best

func bank_ink(bank: Dictionary, f: int) -> int:
	if not bank.active or not bank.stops[f] or house.phase < 0: return FIXED
	var queue: Vector2i = waiting.get(Vector2i(bank.id,f),Vector2i.ZERO)
	return GOOD if queue.y < 15 else (CAUTION if queue.y < 45 else BAD)

func wait_description(bank: Dictionary, f: int) -> String:
	if not bank.stops[f]: return "%s · closed stop" % bank.name
	if not bank.active: return "%s · off shift" % bank.name
	if house.phase < 0: return "%s · open stop · planning" % bank.name
	var queue: Vector2i = waiting.get(Vector2i(bank.id,f),Vector2i.ZERO)
	if queue.x == 0: return "%s · nobody waiting" % bank.name
	return "%s · %d waiting · oldest %ds" % [bank.name,queue.x,queue.y]

func price_description(unit: int) -> String:
	var kind: String = house.rooms[unit]
	if kind == "Condo":
		if house.condos.owned(unit): return "%s/day owner dues" % house.money(house.condos.DUES)
		var band: int = house.rent[unit]
		var listing := "%s asking · needs %d/100 service" % [house.money(house.condos.asking(house,unit)),house.condos.REQUIRED_SCORE[band]]
		if house.phase >= 0: listing += " · viewing booked" if house.condos.viewing_by_unit.has(unit) else " · no viewing"
		return listing
	if kind in ["Office","Apartment","Hotel"]:
		var band: int = house.rent[unit]
		var price := roundi(float(house.ROOMS[kind][2])*house.RATE[band])
		var basis := "guest night" if kind == "Hotel" else "occupant per day"
		return "%s · %s/%s" % [house.PRICES[band],house.money(price),basis]
	if house.venues.PRICE.has(kind):
		return "%s/%s · fixed" % [house.money(house.venues.PRICE[kind]),"ticket" if kind == "Music Hall" else "purchase"]
	if kind == "Café": return "$14/paying visit · fixed"
	return "Public access"

func description(col: float, f: int, unit: int) -> String:
	if f < 0:
		var column := floori(col)
		if not house.substructure.covers(-f,column,column+1): return "B%d · unexcavated earth" % -f
		var room: Dictionary = house.substructure.facility_at(-f,column)
		if room.is_empty(): return "B%d · excavated deck" % -f
		var stats: Dictionary = house.concourse.facility_status(house,room.id)
		var service := "Connected" if stats.connected else "No street route"
		if not room.open: service = "Closed"
		if room.kind == "Parking garage": service += " · %d/%d parked" % [stats.parked,stats.capacity]
		if room.kind == "Transit platform":
			var train: Dictionary = house.concourse.train_state(house,room.id)
			if train.present: service += " · train at platform"
			elif train.next_minute >= 0: service += " · next %02d:%02d" % [(int(train.next_minute)/60)%24,int(train.next_minute)%60]
		return "B%d  %s\n%s" % [-f,room.kind,service]
	if f < 0 or f >= floors: return ""
	if mode == WAITS:
		var bank := bank_at(col,f)
		if not bank.is_empty(): return "F%d · %s" % [f+1,wait_description(bank,f)]
	if unit < 0: return "F%d · outside the deck" % (f+1)
	var kind: String = house.rooms[unit]
	var name := "%s  %s" % [house.layout.address(unit), "Open deck" if kind == "Empty" else kind]
	if kind == "Empty": return name
	var info := ""
	match mode:
		CONDITION:
			var report: Dictionary = house.tenant_query.evaluation(house,unit)
			if not report.is_empty():
				info = "%d/100 · %s" % [report.score,report.reason] if report.observed else "Awaiting first evaluation"
				if int(report.get("high",0)) > 0: info += " · %d strained" % report.high
		PRICES: info = price_description(unit)
		HOTELS:
			if kind == "Hotel":
				info = "%d ready · %d dirty · %d booked · %d guests" % [house.operations.ready(house,unit),
					house.operations.dirty[unit],house.operations.bookings[unit],house.occupancy[unit]]
		WAITS: info = "Point at a lift to inspect this landing"
		STRUCTURE: info = "%d frontage tiles" % house.layout.width(unit)
	return name + ("\n"+info if not info.is_empty() else "")
