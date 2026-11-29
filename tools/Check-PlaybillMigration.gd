extends SceneTree
## Runs against two different Godot projects. Write with a historical checkout,
## then resume with the candidate. The exchange file contains actual engine saves.
const House = preload("res://career/station_house.gd")
const Saves = preload("res://career/saves.gd")
const UNIT := 3
var errors: Array[String] = []

func expect(ok: bool, message: String):
	if not ok: errors.append(message)

func normalized(value):
	return JSON.parse_string(JSON.stringify(value))

func digest(value) -> String:
	return JSON.stringify(normalized(value)).sha256_text()

func finish(h):
	for tick in 2500:
		if h.phase<0: return
		h.tick()
	expect(false,"A show did not reach the next dawn")

func transport(h) -> String:
	return digest([h.clock_minute,h.phase,h.night_stage,h.cohort_started,h.elapsed_ticks,h.cash,h.sim.now,
		Array(h.home),Array(h.current_unit),h.trips,Array(h.sim.state),Array(h.sim.wait_seconds),h.venues.snapshot()])

func write_legacy(path: String):
	var fixtures: Array=[]
	for site: String in ["interchange","waterfront"]:
		var h:=House.new(site)
		if h.venues.has_method("program_status"):
			expect(false,"The writing project must be an actual release from before programmable halls")
			return
		h.rating=3
		expect(h.build_unit(UNIT,"Music Hall"),"The old release built a real venue")
		for performance in 2:
			h.start_day()
			finish(h)
		var dawn:=Saves.snapshot(h)
		h.start_day()
		var found:=false
		for tick in 2500:
			if h.phase<0: break
			h.tick()
			if h.phase==4 and h.clock_minute<h.venues.ENCORE_END and h.venues.records[UNIT].admitted>=3:
				found=true
				break
		expect(found,"The historical checkpoint contains real, physically admitted listeners")
		if not found: return
		var active:=Saves.snapshot(h)
		var live:=transport(h)
		finish(h)
		fixtures.append({"site":site,"dawn":dawn,"active":active,"live":live,"next_dawn":digest(Saves.snapshot(h)),
			"tickets":h.receipt.show_attendance,"sales":h.receipt.ticket_sales,"cash":h.cash})
	var output:=FileAccess.open(path,FileAccess.WRITE)
	expect(output!=null,"The legacy save fixture is writable")
	if output!=null:
		output.store_string(JSON.stringify(fixtures))
		output.close()

func read_candidate(path: String):
	var rows=JSON.parse_string(FileAccess.get_file_as_string(path))
	if not rows is Array or rows.size()!=2:
		expect(false,"The migration needs both authentic old district saves")
		return
	for row: Dictionary in rows:
		var dawn=Saves.restore(row.dawn)
		var h=Saves.restore(row.active)
		if dawn==null or h==null or not h.venues.has_method("program_status"):
			expect(false,"Candidate failed to open the old planning and in-service save")
			continue
		expect(dawn.day==3 and dawn.venues.program_status(dawn,UNIT).prior_shows==0,"An old dawn opens without inventing a named past bill")
		expect(transport(h)==row.live,"The actual legacy listeners, cash, queues and ticket counters resume at the same moment")
		var another=Saves.restore(normalized(Saves.snapshot(h)))
		expect(another!=null and transport(another)==row.live,"An old show can be saved again and resumed while it is underway")
		if another!=null:
			finish(another)
			finish(h)
			for end in [h,another]:
				var plan:=Saves.snapshot(end)
				plan.erase("show_programs")
				expect(digest(plan)==row.next_dawn and end.receipt.show_attendance==int(row.tickets) and
					end.receipt.ticket_sales==int(row.sales) and end.cash==int(row.cash),
					"The historical day closes to the earlier binary's exact leases, findings, ticket sales and cash")
			expect(h.venues.book_program(h,UNIT,1),"The migrated tower can book a new production at its following dawn")

func _initialize():
	var args:=OS.get_cmdline_user_args()
	if args.size()!=2 or args[0] not in ["write","resume"]:
		expect(false,"Usage requires write or resume and the exchange file path")
	elif args[0]=="write": write_legacy(args[1])
	else: read_candidate(args[1])
	print("Historical show migration ",JSON.stringify(errors))
	quit(int(not errors.is_empty()))
