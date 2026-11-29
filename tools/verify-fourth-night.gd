extends SceneTree
const House = preload("res://career/station_house.gd")
const Saves = preload("res://career/saves.gd")

var failures: Array[String] = []
var checks := 0

func expect(ok: bool, description: String):
	checks += 1
	if not ok: failures.append(description)

func finish(h) -> bool:
	if not h.start_day(): return false
	for tick in 2400:
		if h.phase < 0: return true
		h.tick()
	return h.phase < 0

func _initialize():
	run.call_deferred()

func run():
	var station = load("res://career/station.tscn").instantiate()
	root.add_child(station)
	await process_frame
	for site: String in House.Sites.IDS:
		station.site_picker.present_scenario(site, "fourth_night")
		expect(station.site_picker.mode_id()=="fourth_night" and station.site_picker.detail.text.contains("three nights"), "New tower describes the career at %s" % site)
		station.site_picker.confirmed.emit()
		station.site_picker.hide()
		await process_frame
		var h = station.house
		var unit: int = House.FourthNight.HALL
		var history: Dictionary = h.venues.program_status(h,unit)
		expect(h.site_id==site and h.day==4 and h.phase<0 and not h.creative, "Fourth night opens on the fourth planning day at %s" % site)
		expect(station.selected==unit and station.dock.visible and station.hall_program.is_visible_in_tree(), "The selected music hall opens directly on its working inspector")
		expect(history.get("prior_shows",0)==3 and history.get("last_day",0)==3 and history.get("last_admitted",0)>0, "Three attended shows precede the opening decision")
		expect(h.receipt.get("ticket_sales",0)==history.last_income, "The visible history agrees with the previous evening's actual ledger")
		var alternate = Saves.restore(JSON.parse_string(JSON.stringify(Saves.snapshot(h))))
		expect(alternate!=null, "The original decision survives a save and restore")
		if alternate == null: continue
		expect(alternate.venues.book_program(alternate,unit,1), "The tower can fund the new program")
		expect(finish(h) and finish(alternate), "Both bookings operate through to dawn")
		var harbour := site=="waterfront"
		expect(h.receipt.show_attendance==(9 if harbour else 8) and alternate.receipt.show_attendance==(24 if harbour else 18), "Arrivals and paid seats respond to the advertised show")
		expect(alternate.cash-h.cash==(273 if harbour else 138), "The changed booking earns the matched district gain after fees")
	station.set_process(false)
	station.sound.release_voices()
	await create_timer(0.45,true,false,true).timeout
	station.queue_free()
	await process_frame
	await process_frame
	print(JSON.stringify({"passed":failures.is_empty(),"checks":checks,"failures":failures}))
	quit(int(not failures.is_empty()))
