extends SceneTree
## The writer runs in the real Fourth night checkout. The reader runs in the civic candidate.
const House=preload("res://career/station_house.gd")
const Saves=preload("res://career/saves.gd")
const HALL:=3
var errors: Array[String]=[]

func expect(condition: bool, message: String):
	if not condition: errors.append(message)

func digest(value) -> String:
	return JSON.stringify(JSON.parse_string(JSON.stringify(value))).sha256_text()

func finish(h):
	for tick in 3000:
		if h.phase<0: return
		h.tick()
	expect(false,"The tower failed to complete its operating day")

func physical(h) -> String:
	return digest([h.clock_minute,h.phase,h.night_stage,h.cash,h.home,h.current_unit,h.trips,h.sim.state,h.sim.wait_seconds,
		h.venues.stage_cue(h,HALL),h.venues.program_status(h,HALL)])

func write_older(path: String):
	var cases: Array=[]
	for id: String in ["interchange","waterfront"]:
		var h=House.new(id)
		if h.get("civic")!=null or not h.venues.has_method("program_status"):
			expect(false,"Generate the migration fixture from the historical Fourth night implementation")
			return
		h.set_mode("fourth_night")
		expect(h.day==4 and h.venues.book_program(h,HALL,1),"The historical binary prepares its real three-performance career and priced bill")
		var dawn:=Saves.snapshot(h)
		h.start_day()
		for tick in 3000:
			if h.phase<0 or (h.venues.stage_cue(h,HALL)==1 and h.venues.records[HALL].admitted>=3): break
			h.tick()
		if h.phase<0:
			expect(false,"A real paying audience must be present in the historic save")
			return
		var active:=Saves.snapshot(h)
		var stage:=physical(h)
		finish(h)
		cases.append({"dawn":dawn,"active":active,"stage":stage,"closed":digest(Saves.snapshot(h))})
	var file:=FileAccess.open(path,FileAccess.WRITE)
	expect(file!=null,"The old engine can write its evidence")
	if file!=null:
		file.store_string(JSON.stringify(cases))
		file.close()

func read_newer(path: String):
	var cases=JSON.parse_string(FileAccess.get_file_as_string(path))
	if not cases is Array or cases.size()!=2:
		expect(false,"Two genuine historical district saves are required")
		return
	for record: Dictionary in cases:
		var dawn=Saves.restore(record.dawn)
		var h=Saves.restore(record.active)
		if dawn==null or h==null or h.get("civic")==null:
			expect(false,"The civic candidate failed to open legacy dawn and active saves")
			continue
		expect(dawn.civic.status(dawn,4).state=="idle" and dawn.civic.can_book(dawn,4) and not Saves.snapshot(dawn).has("civic_review"),
			"An old planning tower has an available voluntary inspection with no invented history")
		expect(h.civic.person==-1 and physical(h)==record.stage,"Old audience, dispatch, finances and show stay unchanged during service")
		var snap=JSON.parse_string(JSON.stringify(Saves.snapshot(h)))
		var second=Saves.restore(snap)
		expect(second!=null and physical(second)==record.stage,"The unbooked legacy show can save and load again during the performance")
		finish(h)
		expect(not h.receipt.has("civic_grant") and digest(Saves.snapshot(h))==record.closed,"The same leases, tickets, cash and complete next-dawn snapshot result")
		if second!=null:
			finish(second)
			expect(digest(Saves.snapshot(second))==record.closed,"The second resume has the same untouched career")
		expect(h.civic.book(h,4),"The old tower can choose its first city review after the historical day")

func _initialize():
	var args:=OS.get_cmdline_user_args()
	if args.size()!=2 or args[0] not in ["write","resume"]:
		expect(false,"Provide write or resume and an absolute exchange-file path")
	elif args[0]=="write": write_older(args[1])
	else: read_newer(args[1])
	print("Fourth night to city review migration ",JSON.stringify(errors))
	quit(int(not errors.is_empty()))
