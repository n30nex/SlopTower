extends CanvasLayer

const Plot = preload("res://traffic_plot.gd")
const WHITE := Color("#f1f1e8")
const MINT := Color("#89dfc7")
const MUTED := Color("#a5b6b6")
const AMBER := Color("#f4b773")
const PANEL := Color("#17272df5")
const LINE := Color("#425555")
var app
var clock_label: Label
var floor_title: Label
var waiting: Label
var riding: Label
var finished: Label
var floor_detail: Label
var frame_label: Label
var state_label: Label
var plot
var presets := {}
var speed_button: Button
var capture_button: Button
var scenario: OptionButton
var folder_button: Button
var speed_controls: Array[Button] = []
var last_plot_tick := -1

func skin(bg: Color, edge: Color, radius := 5) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = bg
	s.border_color = edge
	s.set_border_width_all(1)
	s.set_corner_radius_all(radius)
	for side in [SIDE_LEFT, SIDE_RIGHT]:
		s.set_content_margin(side, 11)
	for side in [SIDE_TOP, SIDE_BOTTOM]:
		s.set_content_margin(side, 5)
	return s

func label(parent: Control, title: String, pt := 17, color := WHITE) -> Label:
	var l := Label.new()
	l.text = title
	l.add_theme_font_size_override("font_size", pt)
	l.add_theme_color_override("font_color", color)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(l)
	return l

func button(parent: Control, title: String, action: Callable) -> Button:
	var b := Button.new()
	b.text = title
	b.custom_minimum_size.y = 36
	b.focus_mode = Control.FOCUS_NONE
	b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	b.add_theme_font_size_override("font_size", 16)
	b.add_theme_color_override("font_color", WHITE)
	b.add_theme_stylebox_override("normal", skin(Color("#23363c"), LINE))
	b.add_theme_stylebox_override("hover", skin(Color("#39514f"), MINT))
	b.add_theme_stylebox_override("pressed", skin(Color("#31504b"), MINT))
	parent.add_child(b)
	b.pressed.connect(action)
	return b

func row(parent: Control, gap := 10) -> HBoxContainer:
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", gap)
	parent.add_child(h)
	return h

func spacer(parent: Control):
	var space := Control.new()
	space.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	parent.add_child(space)

func rule(parent: Control):
	var line := ColorRect.new()
	line.color = LINE
	line.custom_minimum_size.y = 1
	line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(line)

func build(host):
	app = host
	scenario = OptionButton.new()
	var root := Control.new()
	add_child(root)
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var top := PanelContainer.new()
	root.add_child(top)
	top.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	top.offset_bottom = 70
	top.add_theme_stylebox_override("panel", skin(PANEL, LINE, 0))
	var bar := row(top, 20)
	label(bar, "  SLOP TOWER", 31)
	label(bar, "Transit lab", 20, MINT)
	spacer(bar)
	for name in app.section.VIEWS:
		presets[name] = button(bar, name, app.change_view.bind(name))
	spacer(bar)
	clock_label = label(bar, "", 18, WHITE)
	clock_label.custom_minimum_size.x = 140
	var dock := PanelContainer.new()
	root.add_child(dock)
	dock.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	dock.offset_left = -336
	dock.offset_right = -24
	dock.offset_top = 94
	dock.add_theme_stylebox_override("panel", skin(PANEL, LINE, 10))
	var inset := MarginContainer.new()
	for side in ["left", "right", "top", "bottom"]:
		inset.add_theme_constant_override("margin_" + side, 10)
	dock.add_child(inset)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 10)
	inset.add_child(v)
	label(v, "MORNING INTERCHANGE", 14, MINT)
	label(v, "Tower traffic", 32)
	label(v, "220 floors   /   12,000 occupants", 16, MUTED)
	rule(v)
	var queue_row := row(v)
	label(queue_row, "Waiting", 19)
	spacer(queue_row)
	waiting = label(queue_row, "0", 25, AMBER)
	var ride_row := row(v)
	label(ride_row, "In lifts", 18)
	spacer(ride_row)
	riding = label(ride_row, "0", 21)
	var finish_row := row(v)
	label(finish_row, "Completed", 18)
	spacer(finish_row)
	finished = label(finish_row, "0", 21)
	plot = Plot.new()
	plot.custom_minimum_size.y = 53
	v.add_child(plot)
	var legend := row(v, 14)
	label(legend, "●  Traveling", 14, MINT)
	label(legend, "●  Waiting", 14, AMBER)
	rule(v)
	var selected_row := row(v, 6)
	floor_title = label(selected_row, "Floor 001", 22)
	spacer(selected_row)
	button(selected_row, "−", app.step_floor.bind(-1))
	button(selected_row, "+", app.step_floor.bind(1))
	floor_detail = label(v, "", 15, MUTED)
	rule(v)
	label(v, "Service layout", 16, MUTED)
	scenario.add_theme_font_size_override("font_size", 17)
	scenario.add_theme_stylebox_override("normal", skin(Color("#23363c"), LINE))
	scenario.custom_minimum_size.y = 37
	for title in ["Baseline lifts", "Second low-rise bank", "Two-floor stair link", "Floor 003 stop closed"]:
		scenario.add_item(title)
	v.add_child(scenario)
	scenario.item_selected.connect(app.change_layout)
	var controls := row(v, 7)
	speed_button = button(controls, "Pause", app.toggle_pause)
	speed_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	for speed in [1, 4]:
		speed_controls.append(button(controls, "%d×" % speed, app.set_speed.bind(speed)))
	capture_button = button(v, "Run benchmark", app.toggle_capture)
	folder_button = button(v, "Open results folder", app.open_results)
	folder_button.visible = false
	var bottom := PanelContainer.new()
	root.add_child(bottom)
	bottom.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	bottom.offset_top = -52
	bottom.add_theme_stylebox_override("panel", skin(PANEL, LINE, 0))
	var footer := row(bottom, 14)
	state_label = label(footer, "", 17, MINT)
	spacer(footer)
	label(footer, "Click a floor   ·   Drag to pan   ·   Wheel to zoom   ·   1 / 2 / 3 views", 16, MUTED)
	spacer(footer)
	frame_label = label(footer, "", 17)

func set_selected(button_node: Button, chosen: bool):
	button_node.add_theme_color_override("font_color", MINT if chosen else WHITE)
	button_node.add_theme_stylebox_override("normal", skin(Color("#294841") if chosen else Color("#23363c"), MINT.darkened(0.26) if chosen else LINE))

func sync_controls():
	for key: String in presets:
		set_selected(presets[key], app.section.view_name == key)
	for i in speed_controls.size():
		set_selected(speed_controls[i], app.speed == [1, 4][i])
		speed_controls[i].disabled = app.measuring()
	speed_button.text = "Resume" if app.paused else "Pause"
	speed_button.disabled = app.measuring()
	scenario.disabled = app.measuring()
	scenario.select(app.Simulation.VARIANTS.find(app.sim.variant))
	capture_button.text = "Cancel benchmark" if app.measuring() else "Run benchmark"
	folder_button.visible = app.has_report

func update_floor():
	var f: int = app.section.selection
	floor_title.text = "Floor %03d" % (f + 1)
	var occupancy: int = app.sim.floor_people[f].size()
	floor_detail.text = "%s   ·   %d on floor" % ["Transit lobby" if f == 0 else "District %02d" % (app.sim.district(f) + 1), occupancy]

func refresh():
	var s = app.sim
	var minute: int = (8 * 60 + 45 + s.now / 60) % 1440
	clock_label.text = "%02d:%02d   ·   %d×" % [minute / 60, minute % 60, app.speed]
	waiting.text = str(s.counts[s.QUEUED])
	riding.text = str(s.counts[s.RIDING])
	finished.text = str(s.counts[s.DONE])
	update_floor()
	if last_plot_tick != s.now:
		plot.sample(s.active(), s.counts[s.QUEUED])
		last_plot_tick = s.now
	var status: String = app.status
	if status.is_empty():
		status = "Rush complete" if s.finished() else "Arrival wave %d / 4" % maxi(1, s.wave)
	state_label.text = "  " + status
	if app.gallery or Time.get_ticks_msec() < 1100:
		frame_label.text = "%d active  " % s.active()
	else:
		frame_label.text = "%d fps   ·   %d active  " % [roundi(Engine.get_frames_per_second()), s.active()]
