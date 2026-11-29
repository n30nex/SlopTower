extends RefCounted
const House = preload("res://career/station_house.gd")
const Saves = preload("res://career/saves.gd")
var errors: Array[String] = []
var results := {}

func expect(ok: bool, label: String):
	if not ok: errors.append(label)

func operate(h) -> Dictionary:
	if not h.start_day(): return {}
	for step in 4000:
		h.tick()
		if h.phase < 0: return h.receipt
	return {}

func run() -> Array[String]:
	var h := House.new()
	h.set_mode("night_shift")
	var t = h.transport
	var index: int = t.extra_at(House.NightShift.BANK_COLUMN)
	var original_cost: int = t.upkeep()
	var original_cash := h.cash
	expect(not t.set_bank_hours(h,index,-15,1200) and not t.set_bank_hours(h,index,1440,0)
		and not t.set_bank_hours(h,index,360,360) and not t.set_bank_hours(h,index,361,720),
		"Invalid or ambiguous operating windows leave the current shift intact")
	expect(h.cash == original_cash and t.upkeep() == original_cost and t.extra_banks[index].schedule == 1,
		"The original service and budget survive rejected timetable edits")
	expect(t.set_bank_hours(h,index,21*60,6*60) and t.hours_label(t.extra_banks[index]) == "21:00–06:00",
		"A bank can work a timed shift across midnight")
	expect(t.bank_active(index,21*60) and t.bank_active(index,0) and t.bank_active(index,24*60+345)
		and not t.bank_active(index,6*60) and not t.bank_active(index,21*60-1),
		"The dispatcher's clock includes opening and excludes closing on both sides of midnight")
	var plan: Dictionary = JSON.parse_string(JSON.stringify(Saves.snapshot(h)))
	var saved = Saves.restore(plan)
	expect(saved != null and saved.transport.bank_active(index,1) and not saved.transport.bank_active(index,360)
		and saved.transport.upkeep() == t.upkeep(),"The actual shift and operating tariff survive an exchange of save files")
	for change in [{"opens":-15},{"closes":1440},{"opens":331},{"closes":1260},{"opens":"21:00"}]:
		var bad: Dictionary = plan.duplicate(true)
		bad.extra_banks[index].merge(change,true)
		expect(Saves.restore(bad) == null,"Reject invalid saved shift %s" % JSON.stringify(change))
	var missing: Dictionary = plan.duplicate(true)
	missing.extra_banks[index].erase("opens")
	expect(Saves.restore(missing) == null,"A custom shift needs both boundaries")
	expect(t.set_bank_schedule(h,index,0) and not t.extra_banks[index].has("opens")
		and t.bank_active(index,23*60),"Restoring the all-day preset restores its original hours and serialization")
	for site: String in House.Sites.IDS:
		var early := House.new(site)
		early.set_mode("night_shift")
		var late := House.new(site)
		late.set_mode("night_shift")
		var bank: int = late.transport.extra_at(House.NightShift.BANK_COLUMN)
		expect(early.transport.set_bank_hours(early,bank,360,17*60+15)
			and late.transport.set_bank_hours(late,bank,360,17*60+30),"Two valid closing times can bracket the evening train")
		var day_a := operate(early)
		var day_b := operate(late)
		if day_a.is_empty() or day_b.is_empty():
			errors.append("Both evening shifts must settle through dawn")
			continue
		expect(day_a.hotel_checkins == 0 and day_b.hotel_checkins == 14 and day_b.hotel_income == 1330,
			"The extra quarter-hour admits the actual hotel group through the transfer floor")
		expect(day_b.net-day_a.net == day_b.hotel_income - (day_b.upkeep-day_a.upkeep),
			"The hotel's extra receipts and lift operating expense reconcile in Accounts")
		results[site] = {"early_checkins":day_a.hotel_checkins,"extended_checkins":day_b.hotel_checkins,
			"hotel_income":day_b.hotel_income,"extra_upkeep":day_b.upkeep-day_a.upkeep,"net_gain":day_b.net-day_a.net}
	var running := House.new()
	running.set_mode("night_shift")
	running.transport.set_bank_hours(running,index,360,1050)
	running.start_day()
	expect(not running.transport.set_bank_hours(running,index,720,1080),"An operating departure schedule is locked until planning")
	for tick in 270: running.tick()
	var reloaded = Saves.restore(JSON.parse_string(JSON.stringify(Saves.snapshot(running))))
	expect(reloaded != null and reloaded.phase == running.phase and reloaded.transport.hours_label(reloaded.transport.extra_banks[index]) == "06:00–17:30",
		"A running tower replays its actual bank timetable")
	return errors
