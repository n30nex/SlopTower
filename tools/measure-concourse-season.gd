extends SceneTree

const House = preload("res://career/station_house.gd")
const Saves = preload("res://career/saves.gd")
const TOTALS := ["concourse_arrivals", "concourse_visits", "concourse_returns", "concourse_missed", "parking_fees", "rail_receipts", "concourse_upkeep"]
var errors: Array[String] = []

func place(h, tool: String, floor_number: int, left: int, right: int) -> void:
	var result: Dictionary = h.layout.apply(h, tool, Vector2i(left, floor_number), Vector2i(right, floor_number))
	if not result.ok:
		errors.append("%s %s" % [tool, str(result)])

func simulate(site: String, addition: String) -> Dictionary:
	var h := House.new(site)
	h.set_mode("example")
	place(h, "Floor", 0, -8, 7)
	for depth in range(1, 4):
		place(h, "Excavate", -depth, -8, 7)
		place(h, "Access passage", -depth, -2, -2)
	place(h, "Parking garage", -1, -7, -7)
	place(h, "Transit platform", -1, 1, 1)
	if addition == "garage":
		place(h, "Parking garage", -2, -7, -7)
	if addition == "rail":
		place(h, "Transit platform", -3, 1, 1)
	var totals := {}
	for key: String in TOTALS: totals[key] = 0
	var checkpoint_count := 0
	var peak := 0
	var days := []
	for day in range(1, h.Sites.SEASON_DAYS + 1):
		if h.day != day or not h.start_day():
			errors.append("Could not open day %d" % day)
			break
		var copy
		peak = maxi(peak, h.home.size())
		for tick in 2400:
			if h.phase < 0: break
			h.tick()
			if copy != null: copy.tick()
			elif day in [1, 14, 28] and tick > 8 and h.phase >= 0 and h.cohort_started and not h.concourse.underground_people(h).is_empty():
				copy = Saves.restore(JSON.parse_string(JSON.stringify(Saves.snapshot(h))))
				if copy == null: errors.append("Failed to reopen active checkpoint on day %d" % day)
				else: checkpoint_count += 1
		var receipt: Dictionary = h.receipt
		if h.phase >= 0 or receipt.get("concourse_returns", 0) + receipt.get("concourse_missed", 0) != receipt.get("concourse_arrivals", -1):
			errors.append("Unsettled trips on day %d" % day)
			break
		if copy != null and (h.cash != copy.cash or h.receipt != copy.receipt or Saves.snapshot(h) != Saves.snapshot(copy)):
			errors.append("Checkpoint diverged on day %d" % day)
		for key: String in TOTALS: totals[key] += int(receipt[key])
		days.append([receipt.concourse_arrivals, receipt.concourse_returns, receipt.parking_fees + receipt.rail_receipts, receipt.concourse_upkeep])
	if h.floors_built != 220 or h.substructure.deepest() != 3 or h.Sites.season(h.day) != "Summer" or days.size() != 28 or checkpoint_count != 3:
		errors.append("Season, scale or checkpoint count incomplete for %s/%s" % [site, addition])
	return {"site":site, "addition":addition, "peak_people":peak, "checkpoints":checkpoint_count, "totals":totals, "days":days}

func _initialize() -> void:
	var campaigns := []
	for site: String in House.Sites.IDS:
		for addition: String in ["existing", "garage", "rail"]:
			campaigns.append(simulate(site, addition))
	print(JSON.stringify({"passed":errors.is_empty(), "errors":errors, "campaigns":campaigns}))
	quit(int(not errors.is_empty()))
