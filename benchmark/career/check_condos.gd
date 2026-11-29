extends RefCounted
const House = preload("res://career/station_house.gd")
const Saves = preload("res://career/saves.gd")
const BAY := 3
var errors: Array[String] = []
var results := {}
var checks := 0

func expect(ok: bool, caption: String) -> bool:
	checks += 1
	if not ok and caption not in errors: errors.append(caption)
	return ok

func close(h: House):
	var opening := h.cash
	if h.phase<0 and not expect(h.start_day(),"The model opens for business"): return
	for step in 12000:
		if h.phase<0: break
		h.tick()
	if not expect(h.phase<0,"The operating day settles"): return
	var ledger := h.receipt
	expect(h.cash==opening+ledger.net and ledger.net==ledger.rents+ledger.sales+ledger.get("condo_sales",0)+ledger.get("condo_dues",0)-ledger.upkeep,"Closing cash reconciles one-time sales, dues and other income exactly once")
	expect(ledger.rents==ledger.office_rent+ledger.apartment_rent+ledger.hotel_income,"Office rents, apartment rents and hotel bills reconcile separately")

func listing(site := "waterfront") -> House:
	var h := House.new(site)
	var before := h.cash
	var room := Vector2i(0,1)
	var quote := h.layout.quote(h,"Condo",room,room)
	var built := h.layout.apply(h,"Condo",room,room)
	expect(quote.ok and quote.cost==4600 and built.ok and h.cash==before-4600 and h.layout.width(BAY)==4,"A four-tile grid listing charges its quoted construction price once")
	expect(h.rooms[BAY]=="Condo" and h.occupancy[BAY]==0 and not h.condos.owned(BAY),"A new listing starts vacant without a deed or sale proceeds")
	return h

func sales_and_leases():
	var h := listing()
	close(h)
	var visit: Dictionary = h.condos.viewing_by_unit.get(BAY,{})
	expect(visit.get("arrived",false) and visit.get("returned",false) and visit.get("legs",0)==2,"A real purchaser takes both public viewing journeys")
	expect(h.condos.owned(BAY) and h.occupancy[BAY]==2 and h.receipt.condo_closings==1 and h.receipt.condo_sales==7000 and h.receipt.condo_dues==0,"One household closes for the asking price with no dues charged on the closing day")
	var rows := [h.receipt.duplicate()]
	for day in 2:
		h.start_day()
		var owners: Array[int] = []
		for id in h.home.size():
			if h.person_role(id)=="Condo owner":
				owners.append(id)
				expect(h.current_unit[id]==BAY,"A homeowner starts the day at the deeded unit")
		expect(owners.size()==2 and h.condos.viewing_by_unit.is_empty(),"A sold home has two residents and takes no new viewing")
		while h.phase==0: h.tick()
		for id in owners: expect(h.current_unit[id]==0,"Each owner takes the morning trip to the street")
		close(h)
		for id in owners: expect(h.current_unit[id]==BAY,"Each owner returns to the same home")
		expect(h.receipt.condo_sales==0 and h.receipt.condo_closings==0 and h.receipt.condo_dues==78 and h.receipt.condo_upkeep==54 and h.attempted[BAY]==4,"Later days earn fixed household dues alongside four real daily commutes")
		rows.append(h.receipt.duplicate())
	for row: Dictionary in rows:
		expect(row.office_rent>0 and row.apartment_rent>0 and row.hotel_income>0,"The mixed-use site collects office, rental-apartment and hotel income on three days")
	h.toggle_stop(1)
	close(h)
	expect(h.occupancy[BAY]==2 and h.condos.owned(BAY) and h.missed[BAY]>0 and h.receipt.condo_dues==78 and h.satisfaction[BAY]<50,"Disrupting owner commutes lowers satisfaction and keeps the deed and contracted dues")
	var compact := []
	for row: Dictionary in rows:
		compact.append([row.day,row.office_rent,row.apartment_rent,row.hotel_income,row.condo_sales,row.condo_dues,row.condo_upkeep,row.net])
	results["mixed_use_days"] = compact

func visiting_and_replay():
	var h := listing()
	h.start_day()
	while h.phase>=0:
		if h.phase==1 and h.condos.viewing_by_unit[BAY].arrived: break
		# If the viewing is the last arrival, the cohort may already be between periods.
		if h.phase==2 and h.condos.viewing_by_unit[BAY].arrived: break
		h.tick()
	if not expect(h.phase>=0 and h.condos.viewing_by_unit[BAY].arrived and not h.condos.viewing_by_unit[BAY].returned,"The save checkpoint holds a buyer inside an unsold condo"): return
	var duplicate = Saves.restore(JSON.parse_string(JSON.stringify(Saves.snapshot(h))))
	if not expect(duplicate!=null,"A schema-6 snapshot can restore during an open house"): return
	expect(duplicate.condos.viewing_by_unit==h.condos.viewing_by_unit and duplicate.current_unit==h.current_unit,"The prospective household and finished leg resume exactly")
	close(h)
	close(duplicate)
	expect(duplicate.receipt==h.receipt and duplicate.cash==h.cash and duplicate.condos.deeds==h.condos.deeds,"Both tours close once at the same price after an operating resume")
	var stored := Saves.snapshot(h)
	var copy = Saves.restore(JSON.parse_string(JSON.stringify(stored)))
	if not expect(copy!=null and copy.condos.deeds==h.condos.deeds and copy.occupancy==h.occupancy,"An owner deed and its residents survive a new planning day"): return
	copy.start_day()
	while copy.phase==0: copy.tick()
	var commuting = Saves.restore(JSON.parse_string(JSON.stringify(Saves.snapshot(copy))))
	if not expect(commuting!=null and commuting.current_unit==copy.current_unit and commuting.condos.deeds==copy.condos.deeds,"The old deed survives a mid-commute operating resume"): return
	close(commuting)
	close(copy)
	expect(copy.receipt==commuting.receipt and copy.receipt.condo_dues==78 and copy.receipt.condo_sales==0,"Restored owners cannot close their existing deed a second time")
	for change in ["no title","duplicate","wrong price","future","vacant owner","bad receipts"]:
		var altered := stored.duplicate(true)
		match change:
			"no title": altered.erase("condo_deeds")
			"duplicate": altered.condo_deeds.append(altered.condo_deeds[0])
			"wrong price": altered.condo_deeds[0][1] = 1
			"future": altered.condo_deeds[0][2] = h.day
			"vacant owner": altered.units[BAY][2] = 0
			"bad receipts": altered.ledger.condo_sales += 1
		expect(Saves.restore(altered)==null,"Damaged property save rejected: "+change)
	var old := House.new()
	close(old)
	var legacy := Saves.snapshot(old)
	legacy.ledger.erase("office_rent")
	legacy.ledger.erase("apartment_rent")
	expect(Saves.restore(legacy)!=null,"Legacy planning files need neither a title registry nor lease split")
	var early := House.new()
	early.start_day()
	for tick in 55: early.tick()
	var old_running := Saves.snapshot(early)
	expect(not old_running.dawn.has("condo_deeds") and Saves.restore(old_running)!=null,"Legacy operating envelopes resume without property data")

func market_and_service():
	var blocked := listing()
	blocked.toggle_stop(1)
	close(blocked)
	expect(blocked.condos.viewing_by_unit[BAY].missed==1 and blocked.receipt.condo_sales==0 and blocked.occupancy[BAY]==0,"A broken public route prevents an otherwise qualified buyer from closing")
	blocked.toggle_stop(1)
	close(blocked)
	expect(blocked.receipt.condo_sales==7000 and blocked.condos.owned(BAY),"Restoring public access allows a later household to buy")
	var high := listing("interchange")
	high.set_rent(BAY,2)
	close(high)
	expect(high.condos.viewing_by_unit.is_empty() and high.receipt.condo_sales==0,"An unaffordable listing receives no day-one viewing")
	var row := House.new()
	row.cash = 30000
	row.layout.apply(row,"Floor",Vector2i(4,0),Vector2i(15,0))
	var multi := row.layout.apply(row,"Condo",Vector2i(4,0),Vector2i(12,0))
	expect(multi.ok and multi.count==3 and multi.cost==13800,"Dragging buys three independent four-tile listings")
	close(row)
	expect(row.condos.deeds.size()==1 and row.receipt.condo_closings==1 and row.receipt.condo_sales==7000,"Three vacant homes compete for the station's one weekday household")
	var restored = Saves.restore(JSON.parse_string(JSON.stringify(Saves.snapshot(row))))
	expect(restored!=null and restored.condos.deeds==row.condos.deeds and restored.condos.deeds.keys()[0]>=House.Plan.ORIGINAL,"A title outside the original two bays restores with its physical room")

func quality_changes_decision():
	var h := listing()
	h.cash = 120000
	h.rating = 3
	h.day = 3
	h.set_rent(BAY,2)
	h.add_stair(1)
	h.layout.apply(h,"Floor",Vector2i(-24,0),Vector2i(-5,0))
	h.layout.apply(h,"Floor",Vector2i(4,0),Vector2i(23,0))
	for col in [-24,-18,-12,4,10,16]:
		expect(h.layout.apply(h,"Music Hall",Vector2i(col,0),Vector2i(col,0)).ok,"Ground-floor venues enter service on the stress site")
	var improved = Saves.restore(Saves.snapshot(h))
	if not expect(improved!=null,"The underpowered listings form a valid matched comparison"): return
	while improved.utilities.demand(improved)>improved.utilities.capacity(): improved.utilities.upgrade(improved)
	close(h)
	close(improved)
	expect(h.condos.viewing_by_unit[BAY].returned and improved.condos.viewing_by_unit[BAY].returned,"Both prospective buyers complete identical public visits")
	expect(h.receipt.condo_sales==0 and h.satisfaction[BAY]<75 and improved.receipt.condo_sales==8600 and improved.satisfaction[BAY]>=75,"A premium buyer can decline a reachable underpowered home and close after electrical service improves")
	results["premium_quality"] = [h.satisfaction[BAY],improved.satisfaction[BAY],h.receipt.condo_sales,improved.receipt.condo_sales]

func title_and_clearance():
	var h := listing()
	close(h)
	var initial_cash := h.cash
	var tile := Vector2i(0,1)
	var quote := h.layout.quote(h,"Remove",tile,tile)
	expect(not quote.ok and quote.reason.contains("7700") and not h.layout.apply(h,"Remove",tile,tile).ok and not h.demolish(BAY) and not h.set_rent(BAY,2) and h.cash==initial_cash,"Both management and grid demolition protect owner property and quote the buyback")
	h.clear_unit(BAY)
	expect(h.rooms[BAY]=="Condo" and h.condos.owned(BAY),"The room remains protected when addressed directly")
	var new_floor := h.floors_built
	expect(h.copy_floor(1),"The condo's floor can be copied")
	var copy := h.layout.anchor(new_floor,0)
	expect(h.rooms[copy]=="Condo" and h.occupancy[copy]==0 and not h.condos.owned(copy),"Copying an occupied condo creates an unsold home with its own title")
	h.cash = 7699
	expect(not h.condos.buyback(h,BAY) and h.cash==7699 and h.condos.owned(BAY),"Insufficient funds retain the household and funds atomically")
	h.cash = 10000
	expect(h.condos.buyback(h,BAY) and h.cash==2300 and not h.condos.owned(BAY) and h.occupancy[BAY]==0 and not h.condos.buyback(h,BAY),"Buying back once pays the closing price plus ten percent and vacates the unit")
	var cleared := h.layout.apply(h,"Remove",tile,tile)
	expect(cleared.ok and cleared.cost==House.Plan.CLEAR_COST and h.rooms[BAY]=="Empty" and h.cash==2150,"After repurchase ordinary demolition charges only the clearing cost")

func run() -> Array[String]:
	sales_and_leases()
	visiting_and_replay()
	market_and_service()
	quality_changes_decision()
	title_and_clearance()
	results["checks"] = checks
	return errors
