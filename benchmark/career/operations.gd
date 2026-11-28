extends RefCounted
## Room inventory and housekeeping assignments for hotel bays.
const Sites = preload("res://career/sites.gd")
const WAGE := 120
const MAX_CREW := 4
const SHIFT_START := 540
const SHIFT_END := 960
const CLEAN_MINUTES := 56

var crew := 1
var dirty := PackedInt32Array()
var bookings := PackedInt32Array()
var arrived := PackedInt32Array()
var departed := PackedInt32Array()
var cleaned := PackedInt32Array()
var denied := PackedInt32Array()
var requesting := PackedInt32Array()
var route_losses := PackedInt32Array()
var calendar_requests := PackedInt32Array()
var assigned_unit := PackedInt32Array()
var on_site := PackedByteArray()
var job := PackedInt32Array()
var due := PackedInt32Array()

func _init(count: int):
	dirty.resize(count)
	reset_day()

func reset_day():
	var count := dirty.size()
	bookings.resize(count)
	bookings.fill(0)
	arrived.resize(count)
	arrived.fill(0)
	departed.resize(count)
	departed.fill(0)
	cleaned.resize(count)
	cleaned.fill(0)
	denied.resize(count)
	denied.fill(0)
	requesting.resize(count)
	requesting.fill(0)
	route_losses.resize(count)
	route_losses.fill(0)
	calendar_requests.resize(count)
	calendar_requests.fill(0)
	assigned_unit.resize(crew)
	assigned_unit.fill(-1)
	on_site.resize(crew)
	on_site.fill(0)
	job.resize(crew)
	job.fill(-1)
	due.resize(crew)
	due.fill(0)

func assign_workers(house):
	reset_day()
	# Assign shifts to the floor with the most expected turnover. Rotate equal
	# floors each day and spread crews according to one worker's shift capacity.
	var workloads := PackedInt32Array()
	workloads.resize(house.floors_built)
	var hotels: Array[int] = []
	for unit: int in house.units_in_use():
		if house.rooms[unit] == "Hotel":
			hotels.append(unit)
			workloads[house.Plan.floor_of(unit)] += dirty[unit] + house.occupancy[unit]
	if not hotels.is_empty():
		var change := Sites.hotel_adjustment(house.site_id,house.day)
		for i in absi(change):
			var unit: int = hotels[(house.day-1+i)%hotels.size()]
			calendar_requests[unit] += signi(change)
	for worker in crew:
		var busiest := -1
		var size := 0
		for j in workloads.size():
			var floor_id: int = (j + house.day - 1) % workloads.size()
			if workloads[floor_id] > size:
				busiest = floor_id
				size = workloads[floor_id]
		if busiest < 0:
			break
		for unit: int in house.layout.units_on(busiest):
			if house.rooms[unit] == "Hotel":
				assigned_unit[worker] = unit
				break
		workloads[busiest] -= (SHIFT_END - SHIFT_START) / CLEAN_MINUTES

func is_cleaning_staff(worker: int) -> bool:
	return worker >= 0 and worker < job.size() and job[worker] >= 0

func in_progress(unit: int) -> int:
	return job.count(unit)

func ready(house, unit: int) -> int:
	return maxi(0, int(house.ROOMS["Hotel"][1]) - house.occupancy[unit] - dirty[unit] - bookings[unit])

func checkout(house, unit: int):
	house.occupancy[unit] -= 1
	dirty[unit] += 1
	departed[unit] += 1

func clean(house):
	var time: int = house.clock_minute
	if time < SHIFT_START or time > SHIFT_END:
		return
	for worker in crew:
		if not on_site[worker]:
			continue
		var unit := job[worker]
		if unit >= 0:
			if time < due[worker]:
				continue
			dirty[unit] -= 1
			cleaned[unit] += 1
			job[worker] = -1
		if time + CLEAN_MINUTES > SHIFT_END:
			continue
		var floor_id: int = house.Plan.floor_of(assigned_unit[worker])
		var next := -1
		var largest := 0
		for bay: int in house.layout.units_on(floor_id):
			var backlog := dirty[bay] - in_progress(bay)
			if house.rooms[bay] == "Hotel" and backlog > largest:
				next = bay
				largest = backlog
		if next >= 0:
			job[worker] = next
			due[worker] = time + CLEAN_MINUTES

func reserve(house, unit: int) -> int:
	var capacity: int = house.ROOMS["Hotel"][1]
	# The nightly train brings a reproducible mix of demand. The asking rate
	# shifts demand; actual check-ins determine the room revenue.
	var requests: int = maxi(1, capacity - 1 + (house.day + unit) % 4 - (house.rent[unit] - 1) * 3 + calendar_requests[unit])
	requesting[unit] = requests
	var count := mini(requests, ready(house, unit))
	bookings[unit] = count
	denied[unit] = requests - count
	return count

func checkin(house, unit: int, reached: bool):
	bookings[unit] -= 1
	if reached:
		arrived[unit] += 1
		house.occupancy[unit] += 1
	else:
		route_losses[unit] += 1

func wages(house) -> int:
	return crew * WAGE if house.rooms.has("Hotel") else 0

func status(house, unit: int) -> String:
	var text := "%d guests · %d ready · %d dirty" % [house.occupancy[unit], ready(house, unit), dirty[unit]]
	var active := in_progress(unit)
	if active: text += " · %d cleaning" % active
	if requesting[unit]:
		text += "\n%d arrived · %d turned away" % [arrived[unit], denied[unit] + route_losses[unit]]
	return text
