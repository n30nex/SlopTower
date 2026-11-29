extends SceneTree
## Exercise the actual stop map, its shift controls and the operating-day edit lock.
const House = preload("res://career/station_house.gd")
const Diagram = preload("res://career/lift_diagram.gd")
var errors: Array[String] = []
var checks := 0

func _initialize():
	verify.call_deferred()

func check(ok: bool, message: String):
	checks += 1
	if not ok: errors.append(message)

func click(button: Button):
	var point := Vector2(button.get_window().position) + button.get_global_rect().get_center()
	var window := root
	var motion := InputEventMouseMotion.new()
	motion.position = point
	motion.global_position = point
	window.push_input(motion,true)
	for down in [true,false]:
		var event := InputEventMouseButton.new()
		event.position = point
		event.global_position = point
		event.pressed = down
		event.button_index = MOUSE_BUTTON_LEFT
		window.push_input(event,true)

func verify():
	root.size = Vector2i(1280,720)
	root.gui_embed_subwindows = true
	var h := House.new()
	h.set_mode("night_shift")
	var diagram := Diagram.new()
	root.add_child(diagram)
	await process_frame
	var floor_id := House.NightShift.HOTEL_FLOOR
	var column := House.NightShift.BANK_COLUMN
	var bank := h.transport.extra_at(column)
	diagram.present(h,floor_id,column)
	await process_frame
	check(diagram.visible and diagram.selected_stop() == Vector2i(floor_id,column),
		"The map opens on the hotel landing in the selected bank")
	check(diagram.stop_button.is_visible_in_tree() and diagram.stop_button.text.contains("Close stop")
		and not diagram.stop_button.disabled,"The inspector offers to close an open landing")
	var before := h.cash
	click(diagram.stop_button)
	await process_frame
	check(not h.transport.extra_banks[bank].stops[floor_id] and h.cash == before and diagram.stop_button.text.contains("$250"),
		"Closing the selected map cell is free and immediately quotes the reopening price")
	click(diagram.stop_button)
	await process_frame
	check(h.transport.extra_banks[bank].stops[floor_id] and h.cash == before-250,
		"Reopening the same cell charges exactly once and retains selection")
	check(diagram.opening.minutes() == 360 and diagram.closing.minutes() == 1020,
		"The map displays the bank’s existing daytime shift")
	click(diagram.closing.later)
	await process_frame
	check(diagram.closing.minutes() == 1035,"The increment control advances by one quarter-hour")
	click(diagram.closing.later)
	await process_frame
	check(diagram.closing.minutes() == 1050 and not diagram.apply_hours.disabled
		and diagram.shift_status.text.contains("$76/day"),"The edited shift quotes its cost before purchase")
	click(diagram.apply_hours)
	await process_frame
	check(h.transport.extra_banks[bank].schedule == House.Transport.CUSTOM_HOURS and h.transport.hours_label(h.transport.extra_banks[bank]) == "06:00–17:30"
		and diagram.apply_hours.disabled and h.cash == before-250,"Applying the timetable charges only the daily running expense")
	check(Rect2(Vector2.ZERO,Vector2(diagram.size)).encloses(diagram.apply_hours.get_global_rect())
		and root.get_visible_rect().encloses(Rect2(Vector2(diagram.position),Vector2(diagram.size))),
		"The stop map and Apply shift button fit a 720p window")
	diagram.hide()
	h.start_day()
	diagram.present(h,floor_id,column)
	await process_frame
	check(diagram.stop_button.disabled and not diagram.opening.time.editable and diagram.closing.later.disabled and diagram.apply_hours.disabled,
		"The timetable and door controls are read-only while dispatch is running")
	diagram.hide()
	diagram.queue_free()
	await process_frame
	print(JSON.stringify({"passed":errors.is_empty(),"checks":checks,"errors":errors}))
	quit(int(not errors.is_empty()))
