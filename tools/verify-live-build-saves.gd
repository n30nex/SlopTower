extends SceneTree
## Native operating-save checks. The optional write/read modes use actual older game projects.
const House = preload("res://career/station_house.gd")
const Saves = preload("res://career/saves.gd")
const Plan = preload("res://career/floor_plan.gd")

var failures: Array[String] = []
var checks := 0
var observed := {}

func expect(ok: bool, label: String) -> bool:
	checks += 1
	if not ok: failures.append(label)
	return ok

func wire(value) -> String:
	return JSON.stringify(JSON.parse_string(JSON.stringify(value)))

func travelers(h) -> String:
	var sim = h.sim
	var queues: Array = []
	for i in sim.queues.size():
		var q = sim.queues[i]
		if q==null: continue
		if not q.ids.is_empty() or q.reserved: queues.append([i,q.ids,q.head,q.reserved])
	var cars: Array = []
	for car in sim.cars:
		cars.append([car.bank,car.floor_index,car.previous_floor,car.target,car.direction,car.phase,car.ready_at,car.assigned_queue,car.riders])
	return wire([h.phase,h.clock_minute,h.elapsed_ticks,h.night_stage,h.cohort_started,h.home,h.current_unit,h.trips,
		sim.now,sim.counts,sim.state,sim.origin,sim.destination,sim.bank_for,sim.wait_seconds,sim.state_since,sim.planned_legs,queues,cars]).sha256_text()

func advance_to_queue(h) -> bool:
	for i in 1800:
		if h.phase<0: break
		if h.sim.counts[h.sim.QUEUED]>0 and h.sim.counts[h.sim.RIDING]>0: return true
		h.tick()
	return false

func finish_day(h) -> bool:
	for i in 4000:
		if h.phase<0: return true
		h.tick()
	return h.phase<0

func purchase(h, tool: String, a: Vector2i, b: Vector2i) -> bool:
	var q: Dictionary = h.layout.apply(h,tool,a,b)
	return expect(q.ok,"Legal live placement "+tool+" "+str(a)+" → "+str(b)+" · "+str(q.reason))

func same_operating_day(a,b) -> bool:
	if not expect(b!=null,"The operating save restores"): return false
	expect(a.cash==b.cash and a.service_build_spend==b.service_build_spend,"The restored cash balance and charged construction match")
	expect(wire(Saves.planning_snapshot(a))==wire(Saves.planning_snapshot(b)),"All floor outlines, tenant footprints, service links, occupancies and statements match")
	expect(wire(a.opening_tomorrow)==wire(b.opening_tomorrow) and wire(a.live_build_events)==wire(b.live_build_events),"Pending openings and the event history survive their own replay")
	expect(travelers(a)==travelers(b),"Passenger identities, trips, FIFO queues, onboard riders and cars are at the original instant")
	return expect(wire(Saves.snapshot(a))==wire(Saves.snapshot(b)),"Saving the resumed tower reproduces the original signed envelope")

func reject(data: Dictionary, message: String):
	data.checksum = Saves.replay_checksum(data)
	expect(Saves.restore(data)==null,message)

func damaged_cases(original: Dictionary):
	var bad: Dictionary = original.duplicate(true)
	bad.live_build_events[0].cost+=1
	expect(Saves.restore(bad)==null,"Editing the event stream breaks the original seal")
	reject(bad,"Re-signing a false construction price still fails against the real quote")
	for item in [["tool","Remove"],["tick",-.5],["tick",int(original.elapsed_ticks)+1],["cost",0],
			["from",[Plan.WEST-1,0]],["to",[0,Plan.LEVELS]],["to",[6,1]],["to",[2]],["tick","0"]]:
		bad=original.duplicate(true)
		bad.live_build_events[0][item[0]]=item[1]
		reject(bad,"Reject invalid operating stroke "+str(item))
	bad=original.duplicate(true)
	bad.live_build_events.reverse()
	reject(bad,"A valid seal cannot put mid-service work before dawn")
	bad=original.duplicate(true)
	var ground = bad.live_build_events[0]
	bad.live_build_events[0]=bad.live_build_events[1]
	bad.live_build_events[1]=ground
	reject(bad,"Same-tick upper floor work still needs its recorded support")
	bad=original.duplicate(true)
	bad.live_build_events.append(bad.live_build_events[-1].duplicate(true))
	reject(bad,"A duplicate successful stroke cannot be charged again")
	bad=original.duplicate(true)
	bad.live_build_events[0]["unknown"]=true
	reject(bad,"An unrecognized event record is rejected")
	bad=original.duplicate(true)
	bad.live_build_events=[]
	reject(bad,"An empty explicit event envelope is not a historical no-build save")
	bad=original.duplicate(true)
	bad.dawn.cash=1
	reject(bad,"The restored morning must actually have enough cash to do the recorded work")

func live_day():
	var h = House.new()
	h.rating=3
	h.cash=90000
	if not expect(h.toggle_stop(1) and h.start_day(),"Open the original commuter tower with a closed local landing"): return
	if not purchase(h,"Floor",Vector2i(4,0),Vector2i(7,-4)): return
	if not purchase(h,"Floor",Vector2i(4,1),Vector2i(7,1)): return
	if not purchase(h,"Office",Vector2i(4,1),Vector2i(4,1)): return
	var office: int = h.layout.anchor(1,4)
	expect(h.elapsed_ticks==0 and h.occupancy[office]==0 and h.opening_tomorrow[office]>0 and h.live_build_events[0].to==[7,0],"A drag released below grade records its real horizontal floor and an empty office awaits dawn")
	var zero: Dictionary = Saves.snapshot(h)
	if not same_operating_day(h,Saves.restore(JSON.parse_string(JSON.stringify(zero)))): return
	if not expect(advance_to_queue(h),"Find real travelers waiting and riding in the original morning commute"): return
	var before := travelers(h)
	if not purchase(h,"Stairs",Vector2i(2,1),Vector2i(2,1)): return
	if not purchase(h,"Shaft",Vector2i(0,1),Vector2i(0,1)): return
	if not purchase(h,"Floor",Vector2i(0,3),Vector2i(3,3)): return
	if not purchase(h,"Hotel",Vector2i(2,3),Vector2i(2,3)): return
	var mid: Dictionary = Saves.snapshot(h)
	expect(mid.live_build_events.size()==7 and int(mid.live_build_events.back().tick)==h.elapsed_ticks and travelers(h)==before,"The save includes final-tick purchases without shifting active journeys")
	var old_cash: int=h.cash
	var refused: Dictionary=h.layout.apply(h,"Remove",Vector2i(4,1),Vector2i(4,1))
	expect(not refused.ok and h.cash==old_cash and wire(Saves.snapshot(h))==wire(mid),"An unsuccessful operating stroke has no recorded or financial effect")
	damaged_cases(mid)
	var other = Saves.restore(JSON.parse_string(JSON.stringify(mid)))
	if not same_operating_day(h,other): return
	for tower in [h,other]:
		if not purchase(tower,"Café",Vector2i(0,3),Vector2i(0,3)): return
	if not same_operating_day(h,other): return
	var filename:=OS.get_temp_dir().path_join("sloptower-live-save-%d-%d.json" % [OS.get_process_id(),Time.get_ticks_usec()])
	if not expect(Saves.write_slot(other,filename,{"unit":office}),"Write and validate a real player slot containing continued live work"): return
	other=Saves.load_slot(filename)
	DirAccess.remove_absolute(filename)
	if not same_operating_day(h,other): return
	expect(other.get_meta(&"saved_view",{}).get("unit")==office,"The normal save slot retains the selected constructed bay")
	var spent: int=h.service_build_spend
	var charged: int=h.cash
	observed["strokes"]=h.live_build_events.size()
	observed["loaded_at_tick"]=h.elapsed_ticks
	observed["paid_construction"]=spent
	for tower in [h,other]:
		if not expect(finish_day(tower),"The original and the restored day both settle"): return
	expect(wire(Saves.snapshot(h))==wire(Saves.snapshot(other)) and wire(h.receipt)==wire(other.receipt),"The next morning's complete planning state and operating statements agree")
	expect(h.receipt.get("service_construction",0)==spent and h.cash==charged+h.receipt.net and h.occupancy[office]>0,"The prepaid building memo agrees with cash, and tomorrow's office actually opens")
	var at_dawn: Dictionary=Saves.snapshot(h)
	var dawn=Saves.restore(JSON.parse_string(JSON.stringify(at_dawn)))
	expect(not at_dawn.has("live_build_events") and dawn!=null and dawn.receipt==h.receipt,"An ordinary planning save retains the separate building memo and consumes yesterday's strokes")
	var invalid:=at_dawn.duplicate(true)
	invalid.ledger.service_construction=-1
	expect(Saves.restore(invalid)==null,"A negative dawn building memo is rejected")
	observed["next_cash"]=h.cash

func creative():
	var h=House.new()
	h.creative=true
	h.cash=1
	h.start_day()
	if not purchase(h,"Floor",Vector2i(4,0),Vector2i(4,0)): return
	var again=Saves.restore(JSON.parse_string(JSON.stringify(Saves.snapshot(h))))
	if not same_operating_day(h,again): return
	expect(again.cash==1 and again.service_build_spend==0 and again.live_build_events[0].cost>0,"A creative save retains the structural price while spending zero cash")

func historical_example() -> Dictionary:
	var h=House.new()
	if not expect(h.start_day() and advance_to_queue(h),"The unmodified day's actual commuter queue is operating"): return {}
	var save: Dictionary=Saves.snapshot(h)
	var journeys:=travelers(h)
	if not expect(finish_day(h),"The historical control settles"): return {}
	return {"active":save,"wire":JSON.stringify(save),"people":journeys,"next":wire(Saves.snapshot(h)).sha256_text(),"cash":h.cash}

func check_historical(row: Dictionary):
	var active: Dictionary=row.active
	var old_position:="%d/%d/%d/%d/%d/%d" % [int(active.elapsed_ticks),int(active.phase),int(active.clock_minute),int(active.night_stage),int(active.cohort_started),int(active.transit_tick)]
	expect(not active.has("live_build_events") and active.checksum==(wire(active.dawn)+"\n"+old_position).sha256_text(),"A no-build save keeps the exact historical envelope and checksum formula")
	var fresh:=historical_example()
	expect(fresh.wire==row.wire,"The unaltered operating tower has the same serialized bytes as the historical writer")
	var h=Saves.restore(JSON.parse_string(JSON.stringify(active)))
	if not expect(h!=null and travelers(h)==row.people and wire(Saves.snapshot(h))==wire(active),"The original seal, active commuters and unmodified resave match"): return
	expect(finish_day(h) and wire(Saves.snapshot(h)).sha256_text()==row.next and h.cash==int(row.cash),"An untouched historical commuter day settles exactly as its writer did")

func run():
	var args:=OS.get_cmdline_user_args()
	if args.size()==2 and args[0]=="write-legacy":
		var file:=FileAccess.open(args[1],FileAccess.WRITE)
		if expect(file!=null,"Create an actual prior-release fixture"):
			file.store_string(JSON.stringify(historical_example()))
			file.close()
	elif args.size()==2 and args[0]=="read-legacy":
		var data=JSON.parse_string(FileAccess.get_file_as_string(args[1]))
		if expect(data is Dictionary and data.has("active"),"Read the earlier game's authentic operating save"): check_historical(data)
	else:
		live_day()
		creative()
		check_historical(historical_example())
	print(JSON.stringify({"passed":failures.is_empty(),"checks":checks,"failures":failures,"observed":observed}))
	quit(int(not failures.is_empty()))

func _initialize():
	run.call_deferred()
