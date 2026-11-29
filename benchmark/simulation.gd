extends RefCounted
## Integer time, stable traveler IDs and deterministic FIFO dispatch. No scene dependencies.

enum { SCHEDULED, WALK_IN, QUEUED, RIDING, STAIRS, WALK_OUT, DONE, UNREACHABLE, ESCALATOR }
enum { GENERAL_ROUTE, PUBLIC_ROUTE, STEP_FREE_ROUTE }
enum { IDLE, FETCH, DELIVER }
const VARIANTS := ["baseline", "second_bank", "stair_link", "closed_stop"]
const STATE_NAMES := ["scheduled", "walking_in", "queued", "riding", "stairs", "walking_out", "completed", "unreachable", "escalator"]
const FIXTURE := preload("res://morning_220.json")
const BankRoutes = preload("res://bank_routes.gd")
const TRANSFER_WALK_SECONDS := 4
const MAX_ESCALATOR_FLOORS := 3

class Car:
	var bank := 0
	var slot := 0
	var home_floor := 0
	var top_floor := 0
	var fleet_id := ""
	var is_express := false
	var capacity := 0
	var speed := 0
	var floor_index := 0
	var previous_floor := 0
	var target := 0
	var phase := 0
	var assigned_queue := -1
	var direction := 1
	var ready_at := 0
	var riders: Array[int] = []

class FloorQueue:
	var ids: Array[int] = []
	var head := 0
	var reserved := false

class BankForecast:
	var fleet: Array[Car] = []
	var seats := 0
	var speed := 1
	var tick := -1
	var available: Array[Vector2i] = [] # Floor and seconds until existing stops finish.
	var pickup_seconds := {}

var spec: Dictionary = FIXTURE.data
var variant: String
var seed_value: int
var floors: int
var population: int
var districts: int
var wave_size: int
var capacity: int
var lift_speed: int
var door_seconds: int
var transfer_walk_seconds := TRANSFER_WALK_SECONDS
var now := 0
var admitted := 0
var wave := 0
var next_wave_at := 1
var peak_active := 0
var peak_queued := 0
var stair_trips := 0
var escalator_trips := 0
var boardings := 0
var express_bank := -1
var express_boardings := 0
var transfers := 0
var counts := PackedInt32Array()
var state := PackedInt32Array()
var origin := PackedInt32Array()
var destination := PackedInt32Array()
var access := PackedByteArray()
var arrival_mode := PackedByteArray() # State immediately before the final walk on the destination floor.
# Original endpoints stay available through an interchange.
var ride_from := PackedInt32Array()
var ride_to := PackedInt32Array()
var bank_for := PackedInt32Array()
var started := PackedInt32Array()
var state_since := PackedInt32Array()
var walk_length := PackedInt32Array()
var exit_walk_length := PackedInt32Array()
var wait_seconds := PackedInt32Array()
var finished_at := PackedInt32Array()
var settled_this_tick: Array[int] = []
var events := {}
var floor_people: Array[Dictionary] = []
var queues: Array[FloorQueue] = []
var open_queues: Array[Dictionary] = []
var bank_load := PackedInt32Array()
var boardings_by_bank := PackedInt32Array()
var cars: Array[Car] = []
var shared_stops := PackedInt32Array()
var forecasts: Array[BankForecast] = []
var first_extra_bank := 0
var extra_banks: Array = []
var routing: BankRoutes
var staff_routing: BankRoutes
var housekeeping_trip := PackedByteArray()
var planned_legs: Array[Array] = []
var leg_number := PackedInt32Array()
var transfer_from_bank := PackedInt32Array()
var planned_mode := PackedByteArray()
var approaching := PackedInt32Array()
var source_room_x := PackedFloat32Array()
var dest_room_x := PackedFloat32Array()
var base_walk_seconds := PackedInt32Array()

func _init(which := "baseline", fixed_seed := -1, settings := {}, itinerary := []):
	assert(which in VARIANTS)
	if not settings.is_empty():
		spec = FIXTURE.data.duplicate()
		spec.merge(settings, true)
	variant = which
	seed_value = int(spec.seed) if fixed_seed < 0 else fixed_seed
	floors = int(spec.floors)
	population = int(spec.population)
	wave_size = int(spec.wave_size)
	districts = ceili(float(floors - 1) / int(spec.district_height))
	capacity = int(spec.car_capacity)
	lift_speed = int(spec.floors_per_second)
	door_seconds = int(spec.door_seconds)
	transfer_walk_seconds = maxi(TRANSFER_WALK_SECONDS,spec.get("transfer_walk_seconds",TRANSFER_WALK_SECONDS))
	counts.resize(STATE_NAMES.size())
	counts[SCHEDULED] = population
	state.resize(population)
	origin.resize(population)
	destination.resize(population)
	if spec.has("served_stops"):
		access.resize(population)
		arrival_mode.resize(population)
	bank_for.resize(population)
	started.resize(population)
	state_since.resize(population)
	walk_length.resize(population)
	exit_walk_length.resize(population)
	transfer_from_bank.resize(population)
	transfer_from_bank.fill(-1)
	wait_seconds.resize(population)
	finished_at.resize(population)
	for f in floors:
		floor_people.append({})
	var banks := districts + int(variant == "second_bank")
	if spec.has("express_stops"):
		express_bank = banks
		banks += 1
		for f in floors:
			if spec.served_stops[f] and spec.express_stops[f]:
				shared_stops.append(f)
	first_extra_bank = banks
	# One operating cohort keeps its timetable and platforms through its last
	# transfer. A following cohort can receive different scheduled service.
	extra_banks = settings.get("extra_banks",[]).duplicate(true)
	banks += extra_banks.size()
	bank_load.resize(banks)
	boardings_by_bank.resize(banks)
	queues.resize(banks * floors * 2)
	for b in banks:
		open_queues.append({})
		var car_count := 1 if b == express_bank else int(spec.cars_per_district)
		var home := 0
		var top := int(spec.get("local_top",floors-1))
		var fleet := "local-%d" % b
		if b == express_bank:
			fleet = "express"
			top = spec.express_stops.rfind(true)
		var index := extra_index(b)
		if index >= 0:
			var extra: Dictionary = extra_banks[index]
			home = int(extra.bottom)
			top = int(extra.top)
			fleet = "column-%d" % int(extra.column)
			car_count = int(extra.cars)
		for slot in car_count:
			var car := Car.new()
			car.bank = b
			car.slot = slot
			car.fleet_id = fleet
			car.home_floor = home
			car.top_floor = top
			car.floor_index = home
			car.previous_floor = home
			car.target = home
			car.is_express = b == express_bank
			car.capacity = int(spec.express_capacity) if car.is_express else capacity
			car.speed = int(spec.express_speed) if car.is_express else lift_speed
			cars.append(car)
	if express_bank >= 0 or not extra_banks.is_empty():
		for bank in banks:
			forecasts.append(BankForecast.new())
		for car in cars:
			var forecast := forecasts[car.bank]
			forecast.fleet.append(car)
			forecast.seats += car.capacity
			forecast.speed = car.speed
	if not extra_banks.is_empty():
		var public_stops := []
		var staff_stops := []
		var closed := PackedByteArray()
		closed.resize(floors)
		var has_service_lift := false
		var positions := PackedFloat32Array()
		var speeds := PackedInt32Array()
		for bank in banks:
			var served := PackedByteArray()
			served.resize(floors)
			if bank_active(bank):
				for f in floors: served[f] = int(bank_serves(bank,f))
			staff_stops.append(served)
			if bank_staff_only(bank) and served.has(1):
				public_stops.append(closed)
				has_service_lift = true
			else:
				public_stops.append(served)
			positions.append(bank_x(bank))
			speeds.append(forecasts[bank].speed)
		routing = BankRoutes.new(floors,public_stops,positions,speeds,door_seconds)
		if has_service_lift:
			housekeeping_trip.resize(population)
			for id in itinerary.size():
				if itinerary[id].size()>8 and itinerary[id][8]: housekeeping_trip[id] = 1
			if housekeeping_trip.has(1):
				staff_routing = BankRoutes.new(floors,staff_stops,positions,speeds,door_seconds)
		planned_legs.resize(population)
		leg_number.resize(population)
		planned_mode.resize(population)
		approaching.resize(banks)
		base_walk_seconds.resize(population)
		source_room_x.resize(population)
		dest_room_x.resize(population)
		source_room_x.fill(NAN)
		dest_room_x.fill(NAN)
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	for id in population:
		if not itinerary.is_empty():
			origin[id] = itinerary[id][0]
			destination[id] = itinerary[id][1]
			bank_for[id] = district(maxi(origin[id], destination[id]))
			walk_length[id] = 3 + int(itinerary[id][2]) % 6
			exit_walk_length[id] = walk_length[id]
			if routing != null:
				base_walk_seconds[id] = walk_length[id]
				if itinerary[id].size() >= 8:
					source_room_x[id] = float(itinerary[id][6])
					dest_room_x[id] = float(itinerary[id][7])
			if itinerary[id].size() >= 6:
				walk_length[id] += int(itinerary[id][4])
				exit_walk_length[id] += int(itinerary[id][5])
			if itinerary[id].size() > 3 and not access.is_empty():
				access[id] = int(itinerary[id][3])
			continue
		var traffic := rng.randi_range(0, 99)
		var upper := rng.randi_range(1, floors - 1)
		if traffic < 24:
			upper = rng.randi_range(1, 2)
		var from := 0
		var to := upper
		if traffic >= 72 and traffic < 90:
			from = upper
			to = 0
		elif traffic >= 90:
			from = upper
			var base := 1 + district(upper) * int(spec.district_height)
			var top := mini(floors - 1, base + int(spec.district_height) - 1)
			to = base + ((upper - base + rng.randi_range(1, top - base)) % (top - base + 1))
		origin[id] = from
		destination[id] = to
		bank_for[id] = district(maxi(from, to))
		walk_length[id] = rng.randi_range(4, 12)
		exit_walk_length[id] = walk_length[id]
		if routing != null: base_walk_seconds[id] = walk_length[id]
	ride_from = origin.duplicate() if express_bank >= 0 or routing != null else origin
	ride_to = destination.duplicate() if express_bank >= 0 or routing != null else destination

func extra_index(bank: int) -> int:
	return bank-first_extra_bank if bank>=first_extra_bank and bank<first_extra_bank+extra_banks.size() else -1

func bank_x(bank: int) -> float:
	var index := extra_index(bank)
	if index >= 0: return float(extra_banks[index].x)
	if bank >= 0 and bank == express_bank: return float(spec.get("express_x",2.48))
	return float(spec.get("local_x",0.0))

func bank_name(bank: int) -> String:
	var index := extra_index(bank)
	if index >= 0:
		var title := "Service lift" if bank_staff_only(bank) else "Lift bank"
		return "%s · lot %d" % [title,int(extra_banks[index].column)+25]
	return "Express lift" if bank >= 0 and bank == express_bank else "Local lift"

func bank_staff_only(bank: int) -> bool:
	var index := extra_index(bank)
	return index >= 0 and extra_banks[index].get("access",BankRoutes.PUBLIC) == BankRoutes.STAFF_ONLY

func bank_active(bank: int) -> bool:
	if bank < 0 or bank >= bank_load.size(): return false
	var index := extra_index(bank)
	if index >= 0: return extra_banks[index].get("active",true)
	return bank == express_bank or bool(spec.get("local_installed",true))

func bank_serves(bank: int, f: int) -> bool:
	if f < 0 or f >= floors or bank < 0 or bank >= bank_load.size(): return false
	var index := extra_index(bank)
	if index >= 0:
		var extra: Dictionary = extra_banks[index]
		return f >= int(extra.bottom) and f <= int(extra.top) and extra.stops[f]
	if bank == express_bank: return spec.express_stops[f]
	if spec.has("served_stops"):
		return bool(spec.get("local_installed",true)) and spec.served_stops[f]
	return f == 0 or district(f)==bank

func crossing_seconds(id: int) -> int:
	if routing != null and transfer_from_bank[id] >= 0:
		return BankRoutes.crossing(bank_x(transfer_from_bank[id]),bank_x(bank_for[id]))
	return transfer_walk_seconds

func approach_mode(id: int) -> int:
	if routing == null: return -1
	return RIDING if transfer_from_bank[id]>=0 else planned_mode[id]

func inherit_car_positions(previous):
	if previous == null: return
	var positions := {}
	for car in previous.cars:
		var slots: Dictionary = positions.get_or_add(car.fleet_id,{})
		slots[car.slot] = car.floor_index
	for car in cars:
		if positions.has(car.fleet_id) and positions[car.fleet_id].has(car.slot):
			var parked := clampi(positions[car.fleet_id][car.slot],car.home_floor,car.top_floor)
			car.floor_index = parked
			car.previous_floor = parked
			car.target = parked

func district(f: int) -> int:
	return maxi(0, f - 1) / int(spec.district_height)

func active() -> int:
	return admitted - counts[DONE] - counts[UNREACHABLE]

func finished() -> bool:
	return admitted == population and active() == 0

func set_state(id: int, next: int):
	counts[state[id]] -= 1
	state[id] = next
	counts[next] += 1
	state_since[id] = now
	if next == DONE or next == UNREACHABLE:
		settled_this_tick.append(id)

func schedule(id: int, tick: int):
	if not events.has(tick):
		events[tick] = []
	events[tick].append(id)

func start_wave():
	wave += 1
	next_wave_at = -1
	var limit := mini(population, admitted + wave_size)
	for id in range(admitted, limit):
		started[id] = now
		if routing != null: plan_approach(id)
		set_state(id, WALK_IN)
		floor_people[origin[id]][id] = true
		schedule(id, now + walk_length[id])
	admitted = limit
	peak_active = maxi(peak_active, active())

func plan_approach(id: int):
	var from := origin[id]
	var to := destination[id]
	planned_mode[id] = RIDING
	if from == to: return
	var distance := absi(to-from)
	if access[id] == PUBLIC_ROUTE and distance <= MAX_ESCALATOR_FLOORS and spec.has("escalator_links") and connected_links(spec.escalator_links,from,to):
		planned_mode[id] = ESCALATOR
		return
	var can_walk := access[id] != STEP_FREE_ROUTE and distance <= 4 and connected_links(spec.stairs_above,from,to)
	if can_walk and distance <= 2:
		planned_mode[id] = STAIRS
		return
	var network := staff_routing if staff_routing != null and housekeeping_trip[id] else routing
	var legs := network.find(from,to,source_room_x[id],dest_room_x[id],base_walk_seconds[id],first_board_delay)
	if legs.is_empty():
		planned_mode[id] = STAIRS if can_walk else UNREACHABLE
		return
	planned_legs[id] = legs
	var first := legs[0]
	var last := legs[legs.size()-1]
	bank_for[id] = first.x
	ride_to[id] = first.y
	approaching[first.x] += 1
	if not is_nan(source_room_x[id]):
		walk_length[id] = BankRoutes.approach_seconds(source_room_x[id],bank_x(first.x),base_walk_seconds[id])
	if not is_nan(dest_room_x[id]):
		exit_walk_length[id] = BankRoutes.approach_seconds(dest_room_x[id],bank_x(last.x),base_walk_seconds[id])

func refresh_forecast(forecast: BankForecast):
	forecast.tick = now
	forecast.pickup_seconds.clear()
	forecast.available.clear()
	for car in forecast.fleet:
		var free_floor := car.floor_index
		var busy := maxi(0, car.ready_at - now)
		if car.phase == FETCH:
			busy += ceili(float(absi(car.target - free_floor)) / car.speed) + door_seconds
			free_floor = car.target
		elif car.phase == DELIVER:
			var last := car.target
			for passenger in car.riders:
				if (ride_to[passenger] - last) * car.direction > 0:
					last = ride_to[passenger]
			busy += ceili(float(absi(last - free_floor)) / car.speed) + door_seconds
			free_floor = last
		forecast.available.append(Vector2i(free_floor,busy))

func pickup_delay(bank: int, from: int) -> float:
	var forecast := forecasts[bank]
	if forecast.tick != now:
		refresh_forecast(forecast)
	var pickup: float = forecast.pickup_seconds.get(from,-1.0)
	if pickup < 0:
		pickup = INF
		for car in forecast.available:
			pickup = minf(pickup, car.y + ceilf(float(absi(from - car.x)) / forecast.speed))
		forecast.pickup_seconds[from] = pickup
	return pickup

func first_board_delay(bank: int, from: int, to: int) -> float:
	var forecast := forecasts[bank]
	var ride := ceilf(float(absi(to-from))/forecast.speed)
	# Reserve space in the forecast as soon as a traveler walks toward a bank.
	# A wave of passengers can then split between two accessible shafts.
	var ahead := bank_load[bank]+approaching[bank]
	return pickup_delay(bank,from)+door_seconds+float(ahead)/maxi(1,forecast.seats)*(2.0*ride+2*door_seconds)

func estimated_ride(bank: int, from: int, to: int) -> float:
	var forecast := forecasts[bank]
	var ride := ceilf(float(absi(to-from))/forecast.speed)
	var queue_delay := float(bank_load[bank])/maxi(1,forecast.seats)*(2.0*ride+2*door_seconds)
	return pickup_delay(bank,from)+door_seconds+ride+queue_delay

func route_express(id: int, from: int, to: int, local_bank: int, local_direct: bool) -> bool:
	var express_direct: bool = spec.express_stops[from] and spec.express_stops[to]
	if express_direct:
		bank_for[id] = local_bank
		if not local_direct or estimated_ride(express_bank,from,to) < estimated_ride(local_bank,from,to):
			bank_for[id] = express_bank
		return true
	var local_first: bool = spec.served_stops[from] and spec.express_stops[to]
	var express_first: bool = spec.express_stops[from] and spec.served_stops[to]
	if not local_first and not express_first:
		return local_direct
	# With direct service, only compare intermediate stops along the trip.
	# A disconnected pair can also require a return through the lobby.
	var start := shared_stops.bsearch(mini(from,to),false) if local_direct else 0
	var end := shared_stops.bsearch(maxi(from,to)) if local_direct else shared_stops.size()
	if start >= end:
		return local_direct
	var first := local_bank if local_first else express_bank
	var second := express_bank if local_first else local_bank
	var best := estimated_ride(local_bank,from,to) if local_direct else INF
	var interchange := -1
	for i in range(start,end):
		var hub := shared_stops[i]
		var cost := estimated_ride(first,from,hub) + transfer_walk_seconds + estimated_ride(second,hub,to)
		if cost < best:
			best = cost
			interchange = hub
	if interchange < 0:
		return local_direct
	bank_for[id] = first
	ride_to[id] = interchange
	return true

func escalator_seconds(from: int, to: int) -> int:
	return 2 + 4 * absi(to-from)

func connected_links(links: Array, from: int, to: int) -> bool:
	for level in range(mini(from,to),maxi(from,to)):
		if not links[level]:
			return false
	return true

func join_route(id: int):
	var from := ride_from[id]
	var to := destination[id]
	if from == to:
		floor_people[from].erase(id)
		exit_on_floor(id)
		return
	if routing != null:
		var mode := approach_mode(id)
		match mode:
			ESCALATOR:
				set_state(id,ESCALATOR)
				escalator_trips += 1
				schedule(id,now+escalator_seconds(from,to))
			STAIRS:
				set_state(id,STAIRS)
				stair_trips += 1
				schedule(id,now+7*absi(to-from))
			UNREACHABLE:
				floor_people[from].erase(id)
				set_state(id,UNREACHABLE)
				finished_at[id] = now
			RIDING:
				approaching[bank_for[id]] -= 1
				queue_for_lift(id)
		return
	var stair_route := variant == "stair_link" and maxi(from, to) <= 2
	var inaccessible := variant == "closed_stop" and (from == 2 or to == 2)
	if express_bank >= 0 and from != origin[id]:
		# At an interchange, finish the itinerary on the selected second bank.
		stair_route = false
		inaccessible = false
	elif spec.has("served_stops"):
		var distance := absi(to-from)
		if access[id] == PUBLIC_ROUTE and distance <= MAX_ESCALATOR_FLOORS and spec.has("escalator_links") and connected_links(spec.escalator_links,from,to):
			set_state(id,ESCALATOR)
			escalator_trips += 1
			schedule(id,now + escalator_seconds(from,to))
			return
		var lift_reaches: bool = spec.served_stops[from] and spec.served_stops[to]
		if express_bank >= 0:
			lift_reaches = route_express(id, from, to, district(maxi(from,to)), lift_reaches)
		stair_route = access[id] != STEP_FREE_ROUTE and distance <= (2 if lift_reaches else 4) and connected_links(spec.stairs_above,from,to)
		inaccessible = not stair_route and not lift_reaches
	if inaccessible:
		floor_people[from].erase(id)
		set_state(id, UNREACHABLE)
		finished_at[id] = now
		return
	if stair_route:
		if express_bank >= 0:
			ride_to[id] = to
		set_state(id, STAIRS)
		stair_trips += 1
		schedule(id, now + 7 * absi(to - from))
		return
	queue_for_lift(id)

func queue_for_lift(id: int):
	transfer_from_bank[id] = -1
	var from := ride_from[id]
	var bank := bank_for[id]
	if variant == "second_bank" and bank == 0 and bank_load[districts] < bank_load[0]:
		bank = districts
		bank_for[id] = bank
	var key := (bank * floors + from) * 2 + int(ride_to[id] > from)
	if queues[key] == null:
		queues[key] = FloorQueue.new()
	var queue := queues[key]
	queue.ids.append(id)
	open_queues[bank][key] = true
	bank_load[bank] += 1
	set_state(id, QUEUED)

func exit_on_floor(id: int):
	if not arrival_mode.is_empty():
		arrival_mode[id] = state[id]
	set_state(id, WALK_OUT)
	floor_people[destination[id]][id] = true
	schedule(id, now + exit_walk_length[id])

func oldest_queue(bank: int) -> int:
	var best := -1
	var oldest := 2147483647
	for k: int in open_queues[bank]:
		var queue := queues[k]
		if queue.reserved:
			continue
		var since := state_since[queue.ids[queue.head]]
		if since < oldest or (since == oldest and k < best):
			oldest = since
			best = k
	return best

func next_drop(car: Car):
	car.target = ride_to[car.riders[0]]
	for id in car.riders:
		if (ride_to[id] - car.target) * car.direction < 0:
			car.target = ride_to[id]

func service_car(car: Car):
	car.previous_floor = car.floor_index
	if now < car.ready_at:
		return
	if car.phase == IDLE:
		var key := oldest_queue(car.bank)
		if key < 0:
			return
		queues[key].reserved = true
		car.assigned_queue = key
		car.target = (key / 2) % floors
		car.phase = FETCH
	car.floor_index = int(move_toward(car.floor_index, car.target, car.speed))
	if car.floor_index != car.target:
		return
	car.ready_at = now + door_seconds
	if car.phase == FETCH:
		var key := car.assigned_queue
		var queue := queues[key]
		car.direction = 1 if key % 2 else -1
		var load_count := mini(car.capacity, queue.ids.size() - queue.head)
		for i in load_count:
			var id := queue.ids[queue.head]
			queue.head += 1
			floor_people[ride_from[id]].erase(id)
			wait_seconds[id] += now - state_since[id]
			set_state(id, RIDING)
			car.riders.append(id)
		boardings += load_count
		boardings_by_bank[car.bank] += load_count
		if car.is_express:
			express_boardings += load_count
		bank_load[car.bank] -= load_count
		queue.reserved = false
		if queue.head == queue.ids.size():
			queue.ids.clear()
			queue.head = 0
			open_queues[car.bank].erase(key)
		car.assigned_queue = -1
		car.phase = DELIVER
		next_drop(car)
	else:
		for i in range(car.riders.size() - 1, -1, -1):
			var id := car.riders[i]
			if ride_to[id] == car.floor_index:
				car.riders.remove_at(i)
				if car.floor_index == destination[id]:
					exit_on_floor(id)
				else:
					transfers += 1
					ride_from[id] = car.floor_index
					transfer_from_bank[id] = car.bank
					if routing != null:
						leg_number[id] += 1
						var next: Vector2i = planned_legs[id][leg_number[id]]
						bank_for[id] = next.x
						ride_to[id] = next.y
						approaching[next.x] += 1
					else:
						ride_to[id] = destination[id]
						bank_for[id] = district(maxi(car.floor_index,destination[id])) if car.is_express else express_bank
					floor_people[car.floor_index][id] = true
					set_state(id, WALK_IN)
					schedule(id, now + crossing_seconds(id))
		if car.riders.is_empty():
			car.phase = IDLE
		else:
			next_drop(car)

func tick():
	settled_this_tick.clear()
	if finished():
		return
	now += 1
	if now == next_wave_at:
		start_wave()
	if events.has(now):
		var due: Array = events[now]
		events.erase(now)
		for id: int in due:
			match state[id]:
				WALK_IN:
					join_route(id)
				STAIRS, ESCALATOR:
					floor_people[ride_from[id]].erase(id)
					exit_on_floor(id)
				WALK_OUT:
					floor_people[destination[id]].erase(id)
					set_state(id, DONE)
					finished_at[id] = now
	for car in cars:
		service_car(car)
	peak_queued = maxi(peak_queued, counts[QUEUED])
	if active() == 0 and admitted < population and next_wave_at < 0:
		next_wave_at = now + int(spec.wave_gap_seconds)

func summary() -> Dictionary:
	var waits := PackedInt32Array()
	var times := PackedInt32Array()
	var checksum := HashingContext.new()
	checksum.start(HashingContext.HASH_SHA256)
	for array: PackedInt32Array in [origin, destination, state, started, finished_at, wait_seconds, bank_for]:
		checksum.update(array.to_byte_array())
	for id in population:
		if state[id] == DONE:
			waits.append(wait_seconds[id])
			times.append(finished_at[id] - started[id])
	waits.sort()
	times.sort()
	var p95 := maxi(0, ceili(waits.size() * 0.95) - 1)
	var p50 := maxi(0, ceili(waits.size() * 0.5) - 1)
	var states := {}
	for i in counts.size():
		if i == ESCALATOR and not spec.has("escalator_links"):
			continue
		states[STATE_NAMES[i]] = counts[i]
	var result := {"variant": variant, "seed": seed_value, "floors": floors, "population": population,
		"waves": wave, "ticks": now, "peak_active": peak_active, "peak_queued": peak_queued,
		"boardings": boardings, "stair_trips": stair_trips, "states": states,
		"wait_p50_s": waits[p50] if not waits.is_empty() else 0, "wait_p95_s": waits[p95] if not waits.is_empty() else 0,
		"trip_p95_s": times[p95] if not times.is_empty() else 0, "digest": checksum.finish().hex_encode()}
	if express_bank >= 0:
		result["express_boardings"] = express_boardings
	if express_bank >= 0 or routing != null:
		result["transfers"] = transfers
	if routing != null: result["bank_boardings"] = Array(boardings_by_bank)
	if spec.has("escalator_links"):
		result["escalator_trips"] = escalator_trips
	return result
