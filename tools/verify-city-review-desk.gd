extends "verify-tower-desk.gd"
## Native HUD regression, optionally -- --inspection-waterfront --inspection-1080 or --inspection-capture=<absolute path>.
const ReviewDay = preload("res://career/inspection_day.gd")
var district := "interchange"
var target := -1
var initial_cash := 0

func _initialize():
	for arg in OS.get_cmdline_user_args():
		if arg=="--inspection-waterfront": district="waterfront"
		if arg.begins_with("--inspection-capture="): capture_directory=arg.trim_prefix("--inspection-capture=")
	verify.call_deferred()

func pick_review_bay(unit: int) -> bool:
	var map=station.overview
	press(station.map_button)
	await process_frame
	if not check(map.is_open(),"Open the map to select another occupied room"): return false
	var layout=station.house.layout
	var center: float=layout.column_of(unit)+layout.width(unit)*.5
	var floor_center: float=layout.floor_of(unit)+.5
	var point: Vector2=map.canvas.get_global_transform()*map.canvas.map_point(center,floor_center)
	click_at(point)
	await process_frame
	if map.is_open():
		press(station.map_button)
		await process_frame
	if not check(station.selected==unit,"Select the real room by its map footprint"): return false
	return await reveal(station.city_review.book_button)

func open_career() -> bool:
	await scene()
	press(station.manage_button)
	await process_frame
	var new_tower := station.find_child("NewTower",true,false) as Button
	if not check(new_tower!=null,"Management keeps a New tower action") or not await reveal(new_tower): return false
	press(new_tower)
	await process_frame
	var picker = station.site_picker
	if not check(picker.visible,"The normal management action opens the site picker"): return false
	if not await choose(picker.options,picker.Sites.IDS.find(district)): return false
	if not await choose(picker.modes,picker.MODE_IDS.find("inspection_day")): return false
	if not check(picker.mode_id()=="inspection_day" and picker.detail.text==ReviewDay.DESCRIPTION,"The picker describes the city visit career"): return false
	press(picker.get_ok_button())
	for frame in 4: await process_frame
	var h=station.house
	target=h.layout.anchor(ReviewDay.OFFICE_FLOOR,ReviewDay.OFFICE_COLUMN)
	initial_cash=h.cash
	var panel=station.city_review
	if not check(h.site_id==district and h.rooms[target]=="Office" and h.occupancy[target]>0 and not h.stops[ReviewDay.OFFICE_FLOOR] and
		station.selected==target and panel.is_visible_in_tree() and h.civic.status(h,target).state=="idle","The career selects its occupied F03 office and its real landing starts closed"): return false
	if not await reveal(panel.book_button): return false
	if not check(root.gui_get_focus_owner()==panel.book_button and panel.details.text.contains(h.money(int(h.civic.status(h,target).grant))),
		"The scenario focuses its keyboard booking action and explains the city grant"): return false
	key(KEY_ENTER)
	await process_frame
	if not check(h.civic.status(h,target).state=="booked" and h.civic.status(h,target).target==target and panel.book_button.text=="Cancel booking",
		"Enter books the selected upstairs room without another modal"): return false
	if not await pick_review_bay(2): return false
	if not check(panel.book_button.text=="Move booking here" and panel.details.text.contains(h.layout.address(target)),
		"Selecting an eligible apartment identifies the existing office appointment before any replacement"): return false
	press(panel.book_button)
	if not check(h.civic.status(h,2).target==2 and not h.civic.status(h,2).can_book,"Moving the review schedules just the selected apartment"): return false
	if not await pick_review_bay(target): return false
	press(panel.book_button)
	if not check(h.civic.status(h,target).target==target and panel.book_button.text=="Cancel booking","Return the single appointment to Office 03A"): return false
	press(panel.book_button)
	await process_frame
	if not check(h.civic.status(h,target).state=="idle" and h.cash==initial_cash,"The same planning control cancels the optional visit without spending"): return false
	press(panel.book_button)
	await process_frame
	if not check(h.civic.status(h,target).state=="booked" and h.cash==initial_cash,"A pointer rebooks the actual room for the matched dawn"): return false
	pointer(Vector2(12,82))
	await capture("review-booked")
	press(station.save_button)
	return check(FileAccess.file_exists(station.slot_file()),"Slot A contains the booked dawn before either branch")

func finish_day() -> bool:
	var h=station.house
	var day: int=h.day
	for period in 20:
		if h.phase<0: break
		press(station.next_button)
		if not check(station.skip_phase>=0,"The real Next period control accepts the operating shift"): return false
		for frame in 300:
			if station.skip_phase<0: break
			station._process(.016)
	return check(h.day==day+1 and h.phase<0 and h.receipt.has("net"),"The tower posts the individual daily statement at dawn")

func grant_line(amount: int) -> bool:
	if not await tab("Accounts"): return false
	var names: PackedStringArray=station.statement_names.text.split("\n")
	var amounts: PackedStringArray=station.statement_values.text.split("\n")
	var line:=names.find("City inspection grant")
	return check(line>=0 and line<amounts.size() and names.count("City inspection grant")==1 and amounts[line]==station.money(amount),
		"The statement has one city grant line for the independently settled amount")

func denied() -> bool:
	var h=station.house
	press(station.open_button)
	if not check(h.phase>=0 and not station.city_review.book_button.visible,"Opening the operating day locks planning changes"): return false
	if not await finish_day(): return false
	var report: Dictionary=h.civic.status(h,target)
	if not check(report.state=="denied" and report.last_day==1 and report.last_target==target and not str(report.last_reason).is_empty() and
		report.can_book and h.receipt.has("civic_grant") and h.receipt.civic_grant==0 and h.cash==initial_cash+h.receipt.net,
		"The closed landing produces a filed denial, a reason, no cash grant and a new-day retry"): return false
	if not await grant_line(0) or not await tab("Bay"): return false
	if not check(station.city_review.heading.text.contains("denied") and station.city_review.details.text.contains(str(report.last_reason)),
		"The denied room reports the real reason beside its retry option"): return false
	observed["denial"]=report.last_reason
	pointer(Vector2(12,82))
	await capture("review-denied")
	return true

func fix_service() -> bool:
	press(station.load_button)
	for frame in 2: await process_frame
	var h=station.house
	if not check(h.day==1 and h.cash==initial_cash and h.civic.status(h,target).state=="booked","Reload the identical filed dawn from Slot A"): return false
	if not await tab("Transit") or not await reveal(station.stop_button): return false
	press(station.stop_button)
	if not check(h.stops[ReviewDay.OFFICE_FLOOR] and h.cash==initial_cash-250,"The normal transit control restores the upper public stop for $250"): return false
	if not await tab("Bay"): return false
	press(station.open_button)
	key(KEY_8)
	return check(h.phase>=0 and station.speed==8,"Open the repaired tower with the original booking")

func ride_and_restore() -> bool:
	var h=station.house
	var id: int=h.civic.person
	var transit_id: int=-1
	for step in 350:
		if h.phase<0: break
		station._process(1.0/(station.TICKS_PER_SECOND*station.speed))
		id=h.civic.person
		if id<0: continue
		transit_id=h.tenant_query.active_trip(h,id)
		if transit_id>=0 and h.sim.state[transit_id] in [h.sim.QUEUED,h.sim.RIDING]: break
	if not check(id>=0 and transit_id>=0 and h.sim.state[transit_id] in [h.sim.QUEUED,h.sim.RIDING] and h.person_role(id)=="City inspector",
		"The inspector is a real person waiting for or riding the public car to the booked office"): return false
	press(station.open_button)
	if not check(station.paused,"Pause the live visitor on the outbound journey"): return false
	press(station.manage_button)
	await process_frame
	var desk=station.city_desk
	if not await reveal(desk.room_button): return false
	press(desk.room_button)
	await process_frame
	if not check(station.selected==target and station.inspector_tabs.current_tab==0,"Management can reopen the actual booked office"): return false
	press(station.manage_button)
	await process_frame
	if not await reveal(desk.follow_button): return false
	press(desk.follow_button)
	await process_frame
	var report: Dictionary=h.civic.status(h,target)
	if not check(station.followed_person==id and station.board.watched_person==id and station.inspector_tabs.current_tab==1 and
		station.traveler_details.text.contains(str(report.inspector)) and station.traveler_details.text.contains(h.layout.address(target)),
		"Follow switches the inspector to the ordinary real-time traveler view with the official's name and destination"): return false
	if not await choose(station.slot,1): return false
	press(station.save_button)
	var saved_tick: int=h.elapsed_ticks
	var saved_state: String=report.state
	press(station.open_button)
	station._process(.25)
	if not check(h.elapsed_ticks>saved_tick,"Move ahead of the saved elevator journey"): return false
	press(station.load_button)
	for frame in 2: await process_frame
	h=station.house
	report=h.civic.status(h,target)
	if not check(h.elapsed_ticks==saved_tick and h.civic.person==id and report.state==saved_state and station.paused and
		station.followed_person==id and station.board.watched_person==id and h.stops[ReviewDay.OFFICE_FLOOR],
		"Slot B restores the same inspector, elevator leg, camera follow, booking and repaired stop"): return false
	pointer(Vector2(12,82))
	await capture("review-follow")
	observed["inspector"]=report.inspector
	observed["saved_tick"]=saved_tick
	press(station.open_button)
	return true

func passed() -> bool:
	var h=station.house
	var visited := false
	for step in 700:
		if h.phase<0: break
		var during: Dictionary=h.civic.status(h,target)
		if during.visited_at>=0 and h.civic.person>=0 and h.current_unit[h.civic.person]==target: visited=true
		if during.returned_at>=0: break
		station._process(1.0/(station.TICKS_PER_SECOND*station.speed))
	if not check(visited,"The followed visitor physically occupies the upstairs room before returning"): return false
	if not await finish_day(): return false
	var report: Dictionary=h.civic.status(h,target)
	var grant:=int(report.grant)
	if not check(report.state=="passed" and report.endorsed and report.score>=60 and report.visited_at>=0 and report.visited_at<=600 and
		report.returned_at>=report.visited_at and report.returned_at<=900 and report.last_grant==grant and grant==1500 and
		h.receipt.get("civic_grant",0)==grant and h.cash==initial_cash-250+h.receipt.net,
		"The office round trip reaches both deadlines, passes the service threshold and posts one $1,500 grant"): return false
	if not await grant_line(grant): return false
	if not check(station.statement_note.text.contains(str(report.last_reason)),"Accounts preserves the last filed reason beside the actual grant"): return false
	if not await tab("Bay"): return false
	if not check(station.city_review.heading.text.contains("passed") and station.city_review.details.text.contains("Service %d/100" % int(report.score)) and
		station.city_review.details.text.contains(h.money(grant)),"The room shows the measured result, actual travel times and posted grant"): return false
	observed["passed"]={"grant":grant,"visited_at":report.visited_at,"returned_at":report.returned_at,"wait_s":report.wait_s,"score":report.score}
	pointer(Vector2(12,82))
	await capture("review-passed")
	var cash: int=h.cash
	press(station.save_button)
	press(station.load_button)
	await process_frame
	h=station.house
	if not check(h.civic.status(h,target).endorsed and h.cash==cash,"Reloading the signed inspection never posts the grant a second time"): return false
	press(station.open_button)
	if not await finish_day(): return false
	if not check(not h.receipt.has("civic_grant") and h.cash==cash+h.receipt.net,"An ordinary later day closes without an extra inspection or grant"): return false
	if not await tab("Bay") or not await reveal(station.clear_button): return false
	press(station.clear_button)
	await process_frame
	if not check(h.rooms[target]=="Empty" and not station.city_review.visible,"Clearing the old office removes its room-level inspection actions"): return false
	press(station.manage_button)
	await process_frame
	return check(station.city_desk.details.text.contains("Office "+h.layout.address(target)) and not station.city_desk.room_button.visible,
		"The filed city record retains the original office and does not redirect to a vacant bay")

func play() -> bool:
	if not await open_career() or not await denied() or not await fix_service(): return false
	if not await ride_and_restore(): return false
	return await passed()

func verify():
	if DisplayServer.get_name()=="headless":
		root.size=Vector2i(1920,1080) if "--inspection-1080" in OS.get_cmdline_user_args() else Vector2i(1280,720)
	observed["district"]=district
	observed["window"]=[root.size.x,root.size.y]
	save_directory=OS.get_temp_dir().path_join("sloptower-city-review-%d-%d" % [OS.get_process_id(),Time.get_ticks_usec()])
	if check(DirAccess.make_dir_recursive_absolute(save_directory)==OK,"Create isolated city inspection save slots"):
		if capture_directory.is_empty() or check(DirAccess.make_dir_recursive_absolute(capture_directory)==OK,"Create the native gallery directory"):
			check(await play(),"Run the optional city inspection from the picker through booked, denied, repaired, followed and settled")
	if is_instance_valid(station):
		station.set_process(false)
		station.sound.release_voices()
		await create_timer(0.45,true,false,true).timeout
		station.queue_free()
	await process_frame
	await create_timer(.4,true,false,true).timeout
	for filename in DirAccess.get_files_at(save_directory): DirAccess.remove_absolute(save_directory.path_join(filename))
	DirAccess.remove_absolute(save_directory)
	print(JSON.stringify({"passed":failures.is_empty(),"checks":checks,"failures":failures,"observed":observed}))
	quit(0 if failures.is_empty() else 1)
