extends RefCounted
## Original career thresholds: height follows paying population, service and operating profit.
const MAX_LEVELS := 220
const LIMITS := [12, 32, 72, 130, MAX_LEVELS]
const LOCAL_SEATS := [6, 10, 16, 24, 32]
const EXPRESS_SEATS := [8, 14, 22, 32, 44]
const GATES := [
	[40, 85, 1, 3],
	[80, 72, 1500, 5],
	[160, 70, 4000, 9],
	[300, 70, 8000, 15]]

static func earned(rating: int, people: int, quality: int, net: int, floors: int) -> int:
	if rating >= LIMITS.size(): return rating
	var gate: Array = GATES[rating-1]
	return rating+1 if people >= gate[0] and quality >= gate[1] and net >= gate[2] and floors >= gate[3] else rating

static func next_goal(h) -> String:
	if h.creative: return "Creative · Unlimited construction · 220 floors"
	if h.rating == 5: return "5 ★ · City landmark · 220-floor permit"
	var gate: Array = GATES[h.rating-1]
	return "%d ★ · %d-floor permit\nNext: %d tenants, %d%% satisfaction, $%d net and %d floors." % [h.rating,LIMITS[h.rating-1],gate[0],gate[1],gate[2],gate[3]]

static func example(h):
	h.floors_built = MAX_LEVELS
	h.rating = 5
	h.cars = 3
	h.cash = 250000
	h.stops.fill(true)
	h.transport.express_stops[0] = true
	for floor_id in range(3, MAX_LEVELS):
		if floor_id%5 == 0 or floor_id == MAX_LEVELS-1:
			h.rooms[floor_id*2] = "Office"
			h.occupancy[floor_id*2] = 3
		if floor_id%7 == 0:
			h.rooms[floor_id*2+1] = "Apartment"
			h.occupancy[floor_id*2+1] = 2
		if floor_id%11 == 0 or floor_id == MAX_LEVELS-1:
			h.transport.express_stops[floor_id] = true
			if h.rooms[floor_id*2+1] == "Empty": h.rooms[floor_id*2+1] = "Café"
		if floor_id%29 == 0:
			h.rooms[floor_id*2] = "Hotel"
			h.occupancy[floor_id*2] = 2
		if floor_id%5 != 3: h.stairs[floor_id-1] = true
	h.rooms[3] = "Shop"
	h.rooms[2*10+1] = "Music Hall"
	h.rooms[2*21] = "Shop"
	h.transport.escalator_links[0] = true
	h.transport.escalator_links[1] = true
	h.transport.escalator_links[2] = true
	h.operations.crew = 3
	while h.utilities.demand(h) > h.utilities.capacity() and h.utilities.can_upgrade(h):
		h.utilities.upgrade(h)
	h.sim = h.make_transit([])
	h.summary = "A 220-floor creative tower. Inspect an upper floor, then open for the day."
