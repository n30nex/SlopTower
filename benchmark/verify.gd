extends RefCounted
## Shared by the headless entry point in the editor and the exported executable.
const Simulation = preload("res://simulation.gd")
var errors: Array[String] = []

func check(condition: bool, message: String):
	if not condition and errors.size() < 20:
		errors.append(message)

func inspect_containers(sim):
	var seen := {}
	for f in sim.floors:
		for id: int in sim.floor_people[f]:
			check(not seen.has(id), "Duplicate floor occupant %s" % id)
			seen[id] = true
			var stage: int = sim.state[id]
			check(stage in [sim.WALK_IN, sim.QUEUED, sim.STAIRS, sim.WALK_OUT], "Unexpected floor state")
			check(f == (sim.destination[id] if stage == sim.WALK_OUT else sim.origin[id]), "Wrong floor")
	var queue_count := 0
	for bank: Dictionary in sim.open_queues:
		for key: int in bank:
			var q = sim.queues[key]
			for i in range(q.head, q.ids.size()):
				var id: int = q.ids[i]
				check(seen.get(id, false) == true and sim.state[id] == sim.QUEUED, "Duplicate or missing queue member")
				seen[id] = 2
				queue_count += 1
	check(queue_count == sim.counts[sim.QUEUED], "Queue count mismatch")
	var riders := 0
	for car in sim.cars:
		check(car.riders.size() <= sim.capacity, "Car over capacity")
		for id: int in car.riders:
			check(not seen.has(id) and sim.state[id] == sim.RIDING, "Duplicate or misplaced rider")
			seen[id] = true
			riders += 1
	check(riders == sim.counts[sim.RIDING] and seen.size() == sim.active(), "Active population mismatch")

func run_case(variant: String, seed_value: int) -> Dictionary:
	var sim := Simulation.new(variant, seed_value)
	while not sim.finished() and sim.now < 100000:
		sim.tick()
		var total := 0
		for count in sim.counts:
			total += count
			check(count >= 0, "Negative population count")
		check(total == sim.population, "Traveler accounting failed")
		if sim.now % 251 == 0 or sim.now == 12:
			inspect_containers(sim)
	inspect_containers(sim)
	check(sim.finished() and sim.events.is_empty(), "Rush failed to drain")
	check(sim.peak_active == sim.wave_size, "Incorrect peak")
	var result := sim.summary()
	check(result.states.completed + result.states.unreachable == sim.population, "Unaccounted trips")
	return result

func run() -> Dictionary:
	var results := {}
	for variant: String in Simulation.VARIANTS:
		results[variant] = run_case(variant, -1)
	var baseline: Dictionary = results.baseline
	check(baseline.digest == run_case("baseline", -1).digest, "Repeat changed traveler digest")
	check(baseline.digest != run_case("baseline", int(baseline.seed) + 1).digest, "Seed had no effect")
	check(baseline.states.completed == baseline.population, "Reachable trips failed")
	check(results.second_bank.wait_p95_s < baseline.wait_p95_s or results.second_bank.wait_p50_s < baseline.wait_p50_s, "Relief bank had no measurable wait improvement")
	check(results.stair_link.stair_trips > 0 and results.stair_link.boardings < baseline.boardings, "Stairs failed to divert traffic")
	check(results.closed_stop.states.unreachable > 0, "Closed stop lost no access")
	var expected_path := "res://expected_results.json"
	if FileAccess.file_exists(expected_path):
		var expected: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(expected_path))
		for key: String in results:
			check(expected.get(key, "") == results[key].digest, "Golden digest mismatch for " + key)
	return {"passed": errors.is_empty(), "errors": errors, "scenarios": results}
