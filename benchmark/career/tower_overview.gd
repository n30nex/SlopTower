extends PanelContainer
const MapData = preload("res://career/tower_map_data.gd")
const FloorMap = preload("res://career/tower_floor_map.gd")
const Cutaway = preload("res://career/survey_cutaway.gd")
const Plan = preload("res://career/floor_plan.gd")
signal unit_chosen(unit: int)
signal map_toggled(open: bool)
var host
var data := MapData.new()
var canvas := FloorMap.new()
var overlay := Cutaway.new()
var selector := OptionButton.new()
var detail := Button.new()
var range_label := Label.new()
var legend := HBoxContainer.new()
var readout := Label.new()
var folded := PanelContainer.new()
var folded_mode: Button
var last_focus := Vector2(INF,INF)
var last_span := -1.0
var last_size := Vector2.ZERO
var sample_in := 0.0

func setup(station, hud_root: Control):
	host = station
	name = "TowerOverview"
	overlay.name = "CutawayDiagnostics"
	hud_root.add_child(overlay)
	hud_root.move_child(overlay,0)
	overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	overlay.setup(self)
	folded.name = "ActiveDiagnostic"
	hud_root.add_child(folded)
	folded.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT)
	folded.offset_left = 16
	folded.offset_bottom = -72
	folded.offset_top = -115
	folded.grow_vertical = Control.GROW_DIRECTION_BEGIN
	folded.add_theme_stylebox_override("panel",station.ui.skin(station.ui.PANEL,station.ui.LINE,6))
	var key := station.ui.row(folded,6) as HBoxContainer
	folded_mode = station.ui.button(key,"",toggle_map)
	folded_mode.tooltip_text = "Show the map and its color key"
	var clear := station.ui.button(key,"Clear",set_mode.bind(data.STRUCTURE)) as Button
	clear.tooltip_text = "Return the cutaway to its normal view"
	folded.hide()
	hud_root.add_child(self)
	set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT)
	grow_vertical = Control.GROW_DIRECTION_BEGIN
	offset_left = 16
	offset_right = 340
	offset_bottom = -72
	offset_top = -388
	add_theme_stylebox_override("panel",station.ui.skin(station.ui.PANEL,station.ui.LINE,7))
	mouse_filter = Control.MOUSE_FILTER_STOP
	var body := VBoxContainer.new()
	body.add_theme_constant_override("separation",6)
	add_child(body)
	var heading := station.ui.row(body,6) as HBoxContainer
	station.ui.label(heading,"Tower map",21)
	station.ui.spacer(heading)
	var close_button := station.ui.button(heading,"Close",close_map) as Button
	close_button.tooltip_text = "Fold the map. The active diagnostic stays on the cutaway."
	close_button.custom_minimum_size.y = 28
	selector.name = "SurveyMode"
	for i in data.MODES.size(): selector.add_item(data.MODES[i],i)
	selector.add_theme_font_size_override("font_size",16)
	selector.tooltip_text = "Choose what the tower and map display"
	body.add_child(selector)
	selector.item_selected.connect(set_mode)
	canvas.name = "FloorMap"
	body.add_child(canvas)
	canvas.setup(self)
	var nav := station.ui.row(body,8) as HBoxContainer
	range_label.add_theme_font_size_override("font_size",14)
	range_label.add_theme_color_override("font_color",station.ui.MUTED)
	nav.add_child(range_label)
	station.ui.spacer(nav)
	detail.text = "Floor lens"
	detail.tooltip_text = "Magnify floors around the camera, or scroll over the map. Drag the right rail to another floor."
	detail.custom_minimum_size.y = 26
	detail.add_theme_font_size_override("font_size",14)
	detail.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	nav.add_child(detail)
	detail.pressed.connect(canvas.toggle_lens)
	legend.add_theme_constant_override("separation",8)
	body.add_child(legend)
	readout.name = "SurveyReadout"
	readout.add_theme_font_size_override("font_size",14)
	readout.add_theme_color_override("font_color",station.ui.WHITE)
	readout.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	readout.custom_minimum_size = Vector2(0,36)
	body.add_child(readout)
	update_legend()
	hide()

func is_open() -> bool:
	return visible

func toggle_map():
	if visible:
		close_map()
		return
	show()
	refresh(true)
	map_toggled.emit(true)

func close_map():
	if not visible: return
	canvas.pressed = false
	canvas.hover = Vector2(-1,-1)
	hide()
	update_folded()
	map_toggled.emit(false)

func pointer_over(point: Vector2) -> bool:
	if folded.visible and folded.get_global_rect().has_point(point): return true
	return visible and (get_global_rect().has_point(point) or canvas.pressed or selector.get_popup().visible)

func update_folded():
	folded.visible = not visible and data.mode != data.STRUCTURE and data.house != null and data.house.layout.street_ready(data.house)
	if folded.visible: folded_mode.text = data.MODES[data.mode]

func get_mode() -> int:
	return data.mode

func set_mode(id: int):
	var safe := clampi(id,0,data.MODES.size()-1)
	selector.select(safe)
	data.mode = safe
	update_legend()
	refresh(true)

func update_legend():
	for child in legend.get_children():
		legend.remove_child(child)
		child.queue_free()
	for entry: Array in data.LEGENDS[data.mode]:
		var item := HBoxContainer.new()
		item.add_theme_constant_override("separation",3)
		legend.add_child(item)
		var dot := ColorRect.new()
		dot.color = data.INKS[entry[1]]
		dot.custom_minimum_size = Vector2(7,7)
		dot.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		dot.mouse_filter = Control.MOUSE_FILTER_IGNORE
		item.add_child(dot)
		var caption := Label.new()
		caption.text = entry[0]
		caption.add_theme_font_size_override("font_size",13)
		item.add_child(caption)

func update_range():
	var first := canvas.first+1
	range_label.text = "Floor %d" % first if canvas.count == 1 else "Floors %d–%d" % [first,canvas.first+canvas.count]
	if canvas.first < 0:
		var last := canvas.first+canvas.count-1
		range_label.text = "B%d – %s" % [-canvas.first,("B%d"%-last if last<0 else "F%d"%(last+1))]
	detail.disabled = data.floors-data.bottom <= canvas.LENS and canvas.window == 0
	detail.text = "Whole tower" if canvas.window != 0 else "Floor lens"

func update_readout():
	if not visible or data.house == null: return
	if not data.house.layout.street_ready(data.house):
		readout.text = "Vacant lot · build a street lobby to start the map."
		return
	if Rect2(canvas.plot.position,canvas.plot.size).has_point(canvas.hover):
		var cell := canvas.location(canvas.hover)
		var f := floori(cell.y)
		if f >= data.bottom and f < 0:
			readout.text = data.description(cell.x,f,-1)
			return
		if f >= 0 and f < data.floors:
			var unit: int = data.house.layout.select_at(data.house,f,floori(cell.x))
			readout.text = data.description(cell.x,f,unit)
			return
	readout.text = "Click a bay to inspect · drag to pan"
	if data.mode == data.CONDITION:
		readout.text = "Hatching marks bays with strained tenants."
	if data.mode == data.WAITS:
		if data.house.phase < 0:
			readout.text = "Planning · lift queues start when the tower opens."
		elif data.waiting.is_empty():
			readout.text = "No one is waiting for a lift."
		else:
			var peak := Vector2i.ZERO
			var id := Vector2i.ZERO
			for key: Vector2i in data.waiting:
				var queue: Vector2i = data.waiting[key]
				if queue.y > peak.y or (queue.y == peak.y and queue.x > peak.x):
					peak = queue
					id = key
			for bank: Dictionary in data.banks:
				if bank.id == id.x:
					readout.text = "F%d · %s" % [id.y+1,data.wait_description(bank,id.y)]
					break

func choose_location(cell: Vector2):
	var f := floori(cell.y)
	if f >= data.bottom and f < 0:
		var col := floori(cell.x)
		if data.house.substructure.covers(-f,col,col+1):
			host.construction.close_palette()
			host.inspect_basement(f,col)
			host.focus_camera()
		return
	if f < 0 or f >= data.floors: return
	var unit: int = data.house.layout.select_at(data.house,f,floori(cell.x))
	if unit < 0: return
	host.construction.close_palette()
	host.inspector_tabs.current_tab = 0
	host.pick(unit)
	host.focus_camera()
	unit_chosen.emit(unit)

func refresh(force := false):
	var layout_changed := data.sync_layout(host)
	if layout_changed:
		canvas.first = clampi(canvas.first,data.bottom,data.floors-1)
		if data.floors-data.bottom <= canvas.LENS: canvas.window = 0
	if force or layout_changed or data.mode in [data.CONDITION,data.PRICES,data.HOTELS,data.CONCOURSE]:
		data.sample_rooms()
	if data.mode == data.WAITS: data.sample_queues()
	if visible:
		if force or layout_changed: canvas.align()
		else: canvas.update_view()
		update_readout()
	update_folded()
	overlay.align()
	last_focus = host.board.focus
	last_span = host.board.span
	last_size = get_viewport_rect().size
	sample_in = 0.45

func _process(delta: float):
	if host == null or (not visible and data.mode == data.STRUCTURE): return
	sample_in -= delta
	if sample_in <= 0.0:
		refresh()
	elif host.board.focus != last_focus or host.board.span != last_span or get_viewport_rect().size != last_size:
		last_focus = host.board.focus
		last_span = host.board.span
		last_size = get_viewport_rect().size
		if visible: canvas.update_view()
		overlay.align()
