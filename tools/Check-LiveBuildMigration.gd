extends SceneTree
## write <absolute JSON path> [--next-day] against the pinned 0.10 source.
## resume the same file with the 0.11 Windows PCK and this external script.
const House = preload("res://career/station_house.gd")
const Saves = preload("res://career/saves.gd")
const Office = preload("res://career/inspection_day.gd")
const RELEASE := "b8aab4125d6d243419ea78a12ab34cb39aa402f0"
const SOURCE_HASHES := {
	"res://career/station_house.gd":"11231edb2fe152c725110c25e33b3a3feb9d5b1fe5d5ab5646c31c420a8fc5af",
	"res://career/saves.gd":"ffe2cb0345001c287eb1264943b12403d5964e3bd377132e8c7885564153f7fb"}
const DISTRICTS := ["interchange","waterfront"]
const CASES := ["outbound","returning","show"]
const HALL := 3
const MAX_TICKS := 2500
var errors: Array[String] = []
var checks := 0
var temporary := ""
var files: Array[String] = []
var next_day := false
var observations := {}

func check(ok: bool, message: String) -> bool:
	checks += 1
	if not ok: errors.append(message)
	return ok

func digest(value) -> String:
	return JSON.stringify(JSON.parse_string(JSON.stringify(value))).sha256_text()

func slot(name_: String) -> String:
	var path := temporary.path_join(name_ + ".json")
	if path not in files: files.append(path)
	return path

func write_text(path: String, content: String) -> bool:
	var file := FileAccess.open(path,FileAccess.WRITE)
	if not check(file!=null,"Open for writing: "+path): return false
	file.store_string(content)
	file.flush()
	var result := file.get_error()
	file.close()
	return check(result==OK,"Write complete file: "+path)

func audience(h) -> Array:
	var people := []
	for person: int in h.venues.destinations:
		if h.venues.destinations[person]==HALL and h.current_unit[person]==HALL and h.venues.admission_decided.has(person):
			people.append(person)
	people.sort()
	return people

func inspector_ride(h, stage: String) -> int:
	var person: int = h.civic.person
	if person<0 or h.civic.live.get("stage","")!=stage or h.person_role(person)!="City inspector": return -1
	var trip: int = h.tenant_query.active_trip(h,person)
	if trip<0 or h.sim.state[trip]!=h.sim.RIDING or h.sim.access[trip]!=h.Transit.PUBLIC_ROUTE: return -1
	var unit: int = h.layout.anchor(Office.OFFICE_FLOOR,Office.OFFICE_COLUMN)
	var leg: Array = h.trips[trip]
	if leg[0]!=person or (stage=="outbound" and (leg[1]!=0 or leg[2]!=unit)) or (stage=="returning" and (leg[1]!=unit or leg[2]!=0)): return -1
	for car in h.sim.cars:
		if trip in car.riders: return person
	return -1

func witness(h, kind: String) -> int:
	if kind!="show": return inspector_ride(h,kind)
	if h.venues.stage_cue(h,HALL)!=1: return -1
	var people := audience(h)
	if people.size()<8 or h.venues.records[HALL].admitted<8: return -1
	return int(people[0]) if h.person_role(people[0])=="Concertgoer" else -1

func tower(h) -> Dictionary:
	var plan: Dictionary = Saves.planning_snapshot(h)
	var state := {}
	# Only features present in 0.10 belong to this comparison.
	for field in ["site_id","floors","floor_plan","extra_banks","cars","stops","stairs","express_stops","escalator_links","units",
			"creative","debt","utilities","housekeeping","condo_deeds","basement","concourse_history","maintenance","civic_review","show_programs","venues"]:
		if plan.has(field): state[field]=plan[field]
	return state

func traffic(h) -> Dictionary:
	var sim=h.sim
	var queues := []
	for index in sim.queues.size():
		var q=sim.queues[index]
		if q!=null and (q.head<q.ids.size() or q.reserved):
			queues.append([index,q.reserved,q.ids.slice(q.head)])
	var cars := []
	for car in sim.cars:
		cars.append([car.bank,car.slot,car.fleet_id,car.capacity,car.floor_index,car.previous_floor,car.target,car.phase,
			car.direction,car.ready_at,car.assigned_queue,car.riders])
	var roles := []
	for person in h.home.size(): roles.append(h.person_role(person))
	return {"people":digest([Array(h.home),Array(h.current_unit),roles]),"trips":digest(h.trips),
		"passenger_states":digest([Array(sim.state),Array(sim.origin),Array(sim.destination),Array(sim.access),Array(sim.bank_for),
			Array(sim.started),Array(sim.state_since),Array(sim.wait_seconds),Array(sim.finished_at),Array(sim.ride_from),Array(sim.ride_to)]),
		"queues":digest(queues),"cars":digest(cars),"population":h.home.size(),"queued":sim.counts[sim.QUEUED],"riding":sim.counts[sim.RIDING]}

func operating(h) -> Dictionary:
	var view := traffic(h)
	view["clock"]=[h.day,h.phase,h.clock_minute,h.night_stage,h.cohort_started,h.elapsed_ticks,h.sim.now]
	view["balances"]=[h.cash,h.rating,h.floors_built]
	view["tower"]=digest(tower(h))
	view["civic"]=digest([h.civic.pending,h.civic.person,h.civic.live,h.civic.last])
	view["hall"]=digest([audience(h),h.venues.stage_cue(h,HALL),h.venues.snapshot(),h.venues.destinations])
	return view

func at_dawn(h) -> Dictionary:
	return {"day":h.day,"clock":h.clock_minute,"phase":h.phase,"cash":h.cash,"rating":h.rating,
		"tower":digest(tower(h)),"filing":digest(h.civic.last),"receipt":h.receipt.duplicate(true)}

func remainder(h) -> Dictionary:
	var frames := []
	var elapsed := 0
	for step in MAX_TICKS:
		if h.phase<0: break
		var previous: int = h.phase
		h.tick()
		elapsed+=1
		if h.phase>=0 and (elapsed in [1,9,40] or h.phase!=previous):
			frames.append({"after":elapsed,"state":operating(h)})
	check(h.phase<0,"A bounded operating day must reach dawn")
	check(not frames.is_empty(),"The saved journey must have subsequent operating samples")
	return {"ticks":elapsed,"frames":frames,"dawn":at_dawn(h)}

func another_day(h) -> Dictionary:
	if not check(h.phase<0 and h.start_day(),"Start another playable day from the settled tower"): return {}
	for tick in MAX_TICKS:
		if h.phase<0: return at_dawn(h)
		h.tick()
	check(false,"The optional second day did not finish")
	return {}

func compare_dawn(actual: Dictionary, reference: Dictionary, label: String):
	for field: String in reference:
		if field=="receipt":
			for item: String in reference.receipt:
				check(actual.receipt.has(item) and actual.receipt[item]==reference.receipt[item],label+" / receipt."+item)
		else:
			check(actual.get(field)==reference[field],label+" / "+field)

func compare_state(actual: Dictionary, reference: Dictionary, label: String):
	for field: String in reference:
		check(digest(actual.get(field))==digest(reference[field]),label+" / "+field)

func finish_uninterrupted(h, label: String) -> bool:
	for tick in MAX_TICKS:
		if h.phase<0: return true
		h.tick()
	return check(h.phase<0,label+" / uninterrupted historical day reaches dawn")

func results(h, person: int, initial: Dictionary, dawn: Dictionary) -> Dictionary:
	return {"minute":h.clock_minute,"person":person,"people":h.home.size(),"queued":initial.queued,"riding":initial.riding,
		"seated":audience(h).size(),"net":dawn.receipt.get("net"),"cash":dawn.cash,"grant":dawn.receipt.get("civic_grant",0),
		"tickets":dawn.receipt.get("ticket_sales",0),"attendance":dawn.receipt.get("show_attendance",0)}

func record(h, kind: String, person: int) -> Dictionary:
	var label: String = h.site_id+"-"+kind
	var path := slot(label)
	var view := {"person":person,"follow":person,"tab":1,"speed":1}
	if not check(Saves.write_slot(h,path,view),label+" / write operating slot with the game's save API"): return {}
	var content := FileAccess.get_file_as_string(path)
	var decoded = JSON.parse_string(content)
	if not check(decoded is Dictionary and decoded.get("schema")==6 and decoded.get("elapsed_ticks",0)>0,label+" / real replay checkpoint"): return {}
	var restored = Saves.load_slot(path)
	if not check(restored!=null,label+" / original game accepts its own slot"): return {}
	var initial := operating(h)
	compare_state(operating(restored),initial,label+" / old replay")
	# Keep the original career running and independently obtain the historical replay's later observations.
	var history := remainder(restored)
	var dawn: Dictionary = history.dawn
	if kind=="show":
		check(dawn.receipt.get("show_attendance",0)>=8 and dawn.receipt.get("ticket_sales",0)>0,label+" / paid performance settled")
	else:
		check(dawn.receipt.get("civic_grant",0)==1500 and restored.civic.last.get("code")=="approved",label+" / inspector returned and earned the grant")
	var evidence := {"site":h.site_id,"kind":kind,"person":person,"slot":content,"sha256":content.sha256_text(),
		"initial":initial,"history":history}
	if next_day: evidence["following"]=another_day(restored)
	observations[label]=results(h,person,initial,dawn)
	return evidence

func collect_civic(site: String, cases: Array):
	var h := House.new(site)
	h.set_mode("inspection_day")
	var unit: int = h.layout.anchor(Office.OFFICE_FLOOR,Office.OFFICE_COLUMN)
	if not check(h.toggle_stop(Office.OFFICE_FLOOR) and h.civic.book(h,unit) and h.start_day(),site+" / open a booked public inspection"): return
	var wanted := 0
	for tick in MAX_TICKS:
		if h.phase<0 or wanted==2: break
		h.tick()
		if h.phase<0: break
		var kind: String = CASES[wanted]
		var person := witness(h,kind)
		if person>=0:
			var saved := record(h,kind,person)
			if saved.is_empty(): return
			cases.append(saved)
			wanted+=1
	if check(wanted==2,site+" / capture both directions while the inspector is physically riding") and finish_uninterrupted(h,site):
		for entry: Dictionary in cases:
			if entry.site==site and entry.kind!="show":
				compare_dawn(at_dawn(h),entry.history.dawn,site+" / uninterrupted "+entry.kind)

func collect_show(site: String, cases: Array):
	var h := House.new(site)
	h.set_mode("fourth_night")
	if not check(h.day==4 and h.venues.book_program(h,HALL,1) and h.start_day(),site+" / book and open the historical fourth-night show"): return
	for tick in MAX_TICKS:
		if h.phase<0: break
		h.tick()
		if h.phase<0: break
		var person := witness(h,"show")
		if person>=0:
			var saved := record(h,"show",person)
			if not saved.is_empty():
				cases.append(saved)
				if finish_uninterrupted(h,site): compare_dawn(at_dawn(h),saved.history.dawn,site+" / uninterrupted show")
			return
	check(false,site+" / eight real attendees must occupy the performing hall")

func write_bundle(path: String):
	for source: String in SOURCE_HASHES:
		var content := FileAccess.get_file_as_string(source).replace("\r\n","\n")
		if not check(content.sha256_text()==SOURCE_HASHES[source],"Run the writer in the exact frozen 0.10 checkout: "+source): return
	var cases := []
	for site: String in DISTRICTS:
		collect_civic(site,cases)
		collect_show(site,cases)
	if not check(cases.size()==6,"Six original operating saves are required") or not errors.is_empty(): return
	var staging := slot("exchange")
	if write_text(staging,JSON.stringify({"format":1,"writer":RELEASE,"next_day":next_day,"cases":cases})):
		check(DirAccess.rename_absolute(staging,path)==OK,"Publish the complete evidence file")

func resume_case(entry: Dictionary):
	var label: String = entry.site+"-"+entry.kind
	var path := slot(label)
	if not check(entry.slot.sha256_text()==entry.sha256,label+" / original slot bytes"): return
	if not write_text(path,entry.slot): return
	var h = Saves.load_slot(path)
	if not check(h!=null,label+" / candidate opens the genuine operating slot"): return
	if not check(h.site_id==entry.site and h.phase>=0 and witness(h,entry.kind)==int(entry.person),label+" / recover the original traveler or seated listener"): return
	check(int(h.get_meta(&"saved_view",{}).get("person",-1))==int(entry.person),label+" / saved inspector target")
	compare_state(operating(h),entry.initial,label+" / restored")
	var modern := slot(label+"-resaved")
	if not check(Saves.write_slot(h,modern,h.get_meta(&"saved_view",{})),label+" / save again from 0.11"): return
	var second = Saves.load_slot(modern)
	if not check(second!=null,label+" / reopen the 0.11 operating slot"): return
	compare_state(operating(second),entry.initial,label+" / candidate resave")
	var actual := remainder(second)
	check(actual.ticks==entry.history.ticks,label+" / operating ticks to dawn")
	if check(actual.frames.size()==entry.history.frames.size(),label+" / later service sample count"):
		for index in actual.frames.size():
			var frame: Dictionary=actual.frames[index]
			var expected: Dictionary=entry.history.frames[index]
			check(frame.after==expected.after,label+" / sample time")
			compare_state(frame.state,expected.state,label+" / tick "+str(frame.after))
	compare_dawn(actual.dawn,entry.history.dawn,label+" / settled dawn")
	if next_day:
		var planning := slot(label+"-dawn")
		if not check(Saves.write_slot(second,planning),label+" / persist the settled tower"): return
		var tomorrow = Saves.load_slot(planning)
		if not check(tomorrow!=null,label+" / reopen the settled planning save"): return
		compare_dawn(another_day(tomorrow),entry.following,label+" / following day")
	observations[label]=results(h,int(entry.person),entry.initial,actual.dawn)

func read_bundle(path: String):
	var version := str(ProjectSettings.get_setting("application/config/version",""))
	if not check(version.begins_with("0.11."),"Run the reader against the exported 0.11 game; loaded "+version): return
	var bundle=JSON.parse_string(FileAccess.get_file_as_string(path))
	if not check(bundle is Dictionary and bundle.get("format")==1 and bundle.get("writer")==RELEASE and bundle.get("cases") is Array,
			"Read the pinned historical migration bundle"): return
	if not check(bundle.cases.size()==6 and (not next_day or bundle.get("next_day")==true),"Six cases and the requested historical follow-up are present"): return
	var seen := {}
	for entry in bundle.cases:
		if not check(entry is Dictionary and entry.get("site") in DISTRICTS and entry.get("kind") in CASES and entry.get("slot") is String
				and entry.get("initial") is Dictionary and entry.get("history") is Dictionary and (not next_day or entry.get("following") is Dictionary),"A recognized operating case is required"): return
		var key: String=entry.site+"-"+entry.kind
		if not check(not seen.has(key),"Each district and scenario occurs exactly once: "+key): return
		seen[key]=true
		resume_case(entry)

func _initialize():
	var args := OS.get_cmdline_user_args()
	var okay := args.size() in [2,3] and args[0] in ["write","resume"]
	if okay and args.size()==3:
		okay=args[2]=="--next-day"
		next_day=okay
	if check(okay,"Use write or resume, an absolute exchange-file path, and optionally --next-day"):
		var path := String(args[1]).replace("\\","/")
		if check(path.is_absolute_path(),"The exchange-file path must be absolute"):
			temporary=path.get_base_dir().path_join(".live-build-migration-%d-%d" % [OS.get_process_id(),Time.get_ticks_usec()])
			if check(not DirAccess.dir_exists_absolute(temporary) and DirAccess.make_dir_recursive_absolute(temporary)==OK,"Create a fresh isolated fixture directory"):
				if args[0]=="write": write_bundle(path)
				else: read_bundle(path)
				for file in files:
					if FileAccess.file_exists(file): DirAccess.remove_absolute(file)
				check(DirAccess.remove_absolute(temporary)==OK,"The isolated game slots were cleaned up")
	print(JSON.stringify({"passed":errors.is_empty(),"checks":checks,"errors":errors,"observed":observations,"next_day":next_day}))
	quit(0 if errors.is_empty() else 1)
