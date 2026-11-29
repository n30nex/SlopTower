extends RefCounted
const House = preload("res://career/station_house.gd")
const Saves = preload("res://career/saves.gd")
const Programs = preload("res://career/show_programs.gd")
const HALL := 3
var errors: Array[String] = []
var results := {}

func expect(value: bool, label: String):
	if not value and not errors.has(label): errors.append(label)

func copy(h):
	return Saves.restore(JSON.parse_string(JSON.stringify(Saves.snapshot(h))))

func tower(site: String):
	var h := House.new(site)
	h.rating=3
	expect(h.build_unit(HALL,"Music Hall"),"An ordinary third-star tower can build its starting hall")
	return h

func finish(h):
	for interval in 2500:
		if h.phase<0: return
		h.tick()
	expect(false,"The evening and next-day statement finish")

func operate(h, checkpoint := false) -> Dictionary:
	var opening: int=h.cash
	var v=h.venues
	var forecast: Dictionary=v.program_status(h,HALL)
	var selected: int=forecast.id
	var before_run: int=forecast.prior_shows
	expect(h.start_day(),"An accepted playbill opens for its real service day")
	expect(not v.book_program(h,HALL,(selected+1)%3),"The production is locked after opening")
	var seen:=false
	var returned:=false
	var traveler:= -1
	var mirror
	for step in 2500:
		if h.phase<0: break
		h.tick()
		if h.phase<0: break
		var cue: int=v.stage_cue(h,HALL)
		var r: Dictionary=v.records[HALL]
		if r.admitted==0 or h.clock_minute<v.DOORS or h.clock_minute>=v.ENCORE_END:
			expect(cue==-1,"The stage is silent outside the show and before the first reached seat")
		if cue>=0:
			seen=true
			expect(cue==selected,"The witnessed stage belongs to the production actually booked")
			if traveler<0:
				for id: int in v.destinations:
					if v.destinations[id]==HALL and h.current_unit[id]==HALL and h.person_role(id)=="Concertgoer":
						traveler=id
						break
			if checkpoint and mirror==null and traveler>=0:
				mirror=copy(h)
				expect(mirror!=null and mirror.venues.stage_cue(mirror,HALL)==selected and
					mirror.venues.program_status(mirror,HALL)==v.program_status(h,HALL) and
					mirror.home==h.home and mirror.current_unit[traveler]==HALL,
					"An in-performance save restores the exact bill, real listener, receipts and admissions")
		if traveler>=0 and h.clock_minute>=v.ENCORE_END and h.current_unit[traveler]==0: returned=true
	expect(h.phase<0 and h.receipt.net+opening==h.cash,"A booking paid at dawn is not debited a second time in the operating balance")
	var status: Dictionary=v.program_status(h,HALL)
	var report: Dictionary=v.records[HALL]
	expect(report.demand==forecast.interested,"The sales forecast equals the interest assigned to this actual hall")
	expect(status.last_admitted==report.admitted and status.last_income==v.income(HALL) and status.last_title==Programs.TITLES[selected],
		"The final hall report names the actual bill, reached seats and collected money")
	if report.admitted>0:
		expect(seen and traveler>=0 and returned,"The paying audience physically attends and travels home after closing")
		expect(status.prior_shows==before_run+1,"An actually staged show advances its production's local run")
	else:
		expect(not seen and status.prior_shows==before_run,"An unperformed bill cannot consume repeat interest or start a stage cue")
	if checkpoint and report.admitted>0:
		expect(mirror!=null,"The match exercised an in-show resume")
		if mirror!=null:
			finish(mirror)
			expect(Saves.snapshot(mirror)==Saves.snapshot(h),"Resumed ticket income and the next playable dawn are identical")
	var restored=copy(h)
	expect(restored!=null and restored.venues.program_status(restored,HALL)==status and restored.receipt==h.receipt,
		"Loading the following dawn preserves the venue's actual result and the full statement")
	return {"admitted":report.admitted,"demand":report.demand,"receipts":v.income(HALL),"net":h.receipt.net,
		"stayed_home":h.receipt.show_stayed_home,"prepaid":h.receipt.show_booking_prepaid,"staged":h.receipt.show_programs_staged}

func compare(site: String):
	var repeat=tower(site)
	for night in 3: operate(repeat)
	var changed=copy(repeat)
	var blocked=copy(repeat)
	expect(changed!=null and blocked!=null,"The common pre-booking dawn is restorable")
	if changed==null or blocked==null: return
	var treasury: int=repeat.cash
	expect(changed.venues.book_program(changed,HALL,1) and blocked.venues.book_program(blocked,HALL,1),
		"A real planner can contract Glasshouse Strings")
	expect(changed.cash==treasury-Programs.FEES[1],"The quoted advance is debited when the new production is reserved")
	blocked.toggle_stop(1)
	var baseline:=operate(repeat)
	var fresh:=operate(changed,true)
	var isolated:=operate(blocked)
	expect(fresh.admitted>baseline.admitted and fresh.receipts>baseline.receipts and fresh.stayed_home<baseline.stayed_home,
		"A new production attracts more actual concertgoers from the same fixed district audience")
	expect(fresh.prepaid==Programs.FEES[1] and baseline.prepaid==0 and changed.cash>repeat.cash and
		changed.cash-repeat.cash==fresh.receipts-baseline.receipts-Programs.FEES[1],
		"Extra ticket receipts reconcile to the actual gain after paying the advance")
	expect(isolated.admitted==0 and isolated.receipts==0 and isolated.staged==0 and isolated.prepaid==Programs.FEES[1],
		"A booked production incurs its agreed cost even when public access fails and no show is staged")
	expect(blocked.venues.book_program(blocked,HALL,0) and blocked.venues.program_status(blocked,HALL).prior_shows==3,
		"Advertising a failed replacement never erases the last three actual performances of the former title")
	results[site]={"repeat":baseline,"change":fresh,"blocked":isolated,"cash_gain_after_advance":changed.cash-repeat.cash}

func reservations():
	var h=tower("interchange")
	var v=h.venues
	var cash: int=h.cash
	expect(v.book_program(h,HALL,2) and h.cash==cash-78 and not v.book_program(h,HALL,2) and h.cash==cash-78,
		"Re-selecting a reserved bill cannot duplicate its advance")
	expect(v.program_options(h,HALL)[1].cost==54 and v.book_program(h,HALL,1) and h.cash==cash-132,
		"Switching pending reservations charges only the difference")
	var reserved=copy(h)
	expect(reserved!=null and reserved.cash==h.cash and reserved.venues.program_status(reserved,HALL).prepaid==132,
		"The unsettled advance and its price survive a planning save")
	if reserved==null: return
	expect(reserved.venues.book_program(reserved,HALL,0) and reserved.cash==cash and reserved.venues.program_status(reserved,HALL).prepaid==0,
		"Returning to the incumbent bill before opening refunds the full held deposit")
	h.cash=0
	expect(not h.venues.book_program(h,4,1) and not h.venues.book_program(h,HALL,3),"Only installed halls and valid productions can be booked")
	reserved.cash=0
	expect(not reserved.venues.book_program(reserved,HALL,1) and reserved.venues.selected_program(HALL)==0,
		"An unaffordable contract leaves the previous program intact")
	h.cash=50000
	operate(h)
	var before: int=h.cash
	v.book_program(h,HALL,2)
	h.demolish(HALL)
	expect(h.cash==before-h.Plan.CLEAR_COST and h.build_unit(HALL,"Music Hall") and v.program_status(h,HALL).last_day==0 and
		v.selected_program(HALL)==0,"Replacing a hall at the same address refunds its pending advance and starts a fresh local history")
	var creative=tower("interchange")
	creative.creative=true
	var reserve: int=creative.cash
	expect(creative.venues.book_program(creative,HALL,1) and creative.cash==reserve and creative.venues.program_status(creative,HALL).prepaid==0,
		"Creative contracting reports a zero paid advance")

func shared_audience():
	var h=tower("interchange")
	h.cash=50000
	h.demolish(5)
	expect(h.build_unit(5,"Music Hall"),"A second real hall fits on an accessible upper floor")
	for night in 2: operate(h)
	expect(h.venues.book_program(h,5,2),"Programming a second hall does not rebook the first")
	var first: Dictionary=h.venues.program_status(h,HALL)
	var second: Dictionary=h.venues.program_status(h,5)
	var district: int=h.venues.demand(h.site_id,h.day,"Music Hall")
	expect(first.prior_shows==2 and second.prior_shows==0 and first.id!=second.id and first.interested+second.interested<=district,
		"Each hall has an independent series, and alternative productions compete for a single finite district")
	h.start_day()
	var assigned:=0
	for id: int in h.venues.destinations:
		if h.person_role(id)=="Concertgoer":
			assigned+=1
			expect(h.home[id]==h.venues.destinations[id],"Every allocated concertgoer has exactly one actual hall")
	finish(h)
	expect(h.venues.records[HALL].demand+h.venues.records[5].demand+h.receipt.show_stayed_home==district and assigned<=district and
		h.receipt.show_attendance<=assigned and h.receipt.show_programs_staged==2,"Two halls can perform while preserving district demand, seats and actual admissions")

func corruption():
	var h=tower("waterfront")
	operate(h)
	h.venues.book_program(h,HALL,1)
	var good:=Saves.snapshot(h)
	for bad_field in ["funds","identity","run","future","audience","duplicate","cash","ledger"]:
		var bad:=good.duplicate(true)
		var a: Array=bad.show_programs.halls[0]
		match bad_field:
			"funds": a[3]+=1
			"identity": a[0]=0
			"run": a[5]=300
			"future": a[7]=h.day
			"audience": a[9]=50
			"duplicate": bad.show_programs.halls.append(a.duplicate())
			"cash": a[10]=99999
			"ledger": bad.ledger.show_stayed_home=99999
		expect(Saves.restore(bad)==null,"Invalid hall identity, financials, attendance, run length and statement combinations are rejected")
	var old:=good.duplicate(true)
	old.erase("show_programs")
	var from_old=Saves.restore(old)
	expect(from_old!=null and from_old.venues.program_status(from_old,HALL).prior_shows==0,
		"A planning save with no historic program data does not invent an earlier production")

func run() -> Array[String]:
	compare("interchange")
	compare("waterfront")
	reservations()
	shared_audience()
	corruption()
	return errors
