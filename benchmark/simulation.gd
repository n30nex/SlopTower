extends RefCounted
## Integer time, stable traveler IDs and deterministic FIFO dispatch. No scene dependencies.

enum { SCHEDULED, WALK_IN, QUEUED, RIDING, STAIRS, WALK_OUT, DONE, UNREACHABLE }
enum { IDLE, FETCH, DELIVER }
const VARIANTS := ["baseline", "second_bank", "stair_link", "closed_stop"]
const STATE_NAMES := ["scheduled", "walking_in", "queued", "riding", "stairs", "walking_out", "completed", "unreachable"]
const FIXTURE := preload("res://morning_220.json")

class Car:
	var bank := 0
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
var now := 0
var admitted := 0
var wave := 0
var next_wave_at := 1
var peak_active := 0
var peak_queued := 0
var stair_trips := 0
var boardings := 0
var counts := PackedInt32Array()
var state := PackedInt32Array()
var origin := PackedInt32Array()
var destination := PackedInt32Array()
var bank_for := PackedInt32Array()
var started := PackedInt32Array()
var state_since := PackedInt32Array()
var walk_length := PackedInt32Array()
var wait_seconds := PackedInt32Array()
var finished_at := PackedInt32Array()
var events := {}
var floor_people: Array[Dictionary] = []
var queues: Array[FloorQueue] = []
var open_queues: Array[Dictionary] = []
var bank_load := PackedInt32Array()
var cars: Array[Car] = []

func _init(which := "baseline", fixed_seed := -1):
	assert(which in VARIANTS)
	variant = which
	seed_value = int(spec.seed) if fixed_seed < 0 else fixed_seed
	floors = int(spec.floors)
	population = int(spec.population)
	wave_size = int(spec.wave_size)
	districts = ceili(float(floors - 1) / int(spec.district_height))
	capacity = int(spec.car_capacity)
	lift_speed = int(spec.floors_per_second)
	door_seconds = int(spec.door_seconds)
	counts.resize(STATE_NAMES.size())
	counts[SCHEDULED] = population
	state.resize(population)
	origin.resize(population)
	destination.resize(population)
	bank_for.resize(population)
	started.resize(population)
	state_since.resize(population)
	walk_length.resize(population)
	wait_seconds.resize(population)
	finished_at.resize(population)
	for f in floors:
		floor_people.append({})
	var banks := districts + int(variant == "second_bank")
	bank_load.resize(banks)
	queues.resize(banks * floors * 2)
	for b in banks:
		open_queues.append({})
		for slot in int(spec.cars_per_district):
			var car := Car.new()
			car.bank = b
			cars.append(car)
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	for id in population:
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
		set_state(id, WALK_IN)
		floor_people[origin[id]][id] = true
		schedule(id, now + walk_length[id])
	admitted = limit
	peak_active = maxi(peak_active, active())

func join_route(id: int):
	var from := origin[id]
	var to := destination[id]
	if variant == "closed_stop" and (from == 2 or to == 2):
		floor_people[from].erase(id)
		set_state(id, UNREACHABLE)
		finished_at[id] = now
		return
	if variant == "stair_link" and maxi(from, to) <= 2:
		set_state(id, STAIRS)
		stair_trips += 1
		schedule(id, now + 7 * absi(to - from))
		return
	var bank := bank_for[id]
	if variant == "second_bank" and bank == 0 and bank_load[districts] < bank_load[0]:
		bank = districts
		bank_for[id] = bank
	var key := (bank * floors + from) * 2 + int(to > from)
	if queues[key] == null:
		queues[key] = FloorQueue.new()
	var queue := queues[key]
	queue.ids.append(id)
	open_queues[bank][key] = true
	bank_load[bank] += 1
	set_state(id, QUEUED)

func exit_on_floor(id: int):
	set_state(id, WALK_OUT)
	floor_people[destination[id]][id] = true
	schedule(id, now + walk_length[id])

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
	car.target = destination[car.riders[0]]
	for id in car.riders:
		if (destination[id] - car.target) * car.direction < 0:
			car.target = destination[id]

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
	car.floor_index = int(move_toward(car.floor_index, car.target, lift_speed))
	if car.floor_index != car.target:
		return
	car.ready_at = now + door_seconds
	if car.phase == FETCH:
		var key := car.assigned_queue
		var queue := queues[key]
		car.direction = 1 if key % 2 else -1
		var load_count := mini(capacity, queue.ids.size() - queue.head)
		for i in load_count:
			var id := queue.ids[queue.head]
			queue.head += 1
			floor_people[origin[id]].erase(id)
			wait_seconds[id] = now - state_since[id]
			set_state(id, RIDING)
			car.riders.append(id)
		boardings += load_count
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
			if destination[id] == car.floor_index:
				car.riders.remove_at(i)
				exit_on_floor(id)
		if car.riders.is_empty():
			car.phase = IDLE
		else:
			next_drop(car)

func tick():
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
				STAIRS:
					floor_people[origin[id]].erase(id)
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
		states[STATE_NAMES[i]] = counts[i]
	return {"variant": variant, "seed": seed_value, "floors": floors, "population": population,
		"waves": wave, "ticks": now, "peak_active": peak_active, "peak_queued": peak_queued,
		"boardings": boardings, "stair_trips": stair_trips, "states": states,
		"wait_p50_s": waits[p50] if not waits.is_empty() else 0, "wait_p95_s": waits[p95] if not waits.is_empty() else 0,
		"trip_p95_s": times[p95] if not times.is_empty() else 0, "digest": checksum.finish().hex_encode()}
