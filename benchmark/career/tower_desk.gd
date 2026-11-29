extends RefCounted
## Screen-edge controls for the Station House cutaway.
const FloorEntry = preload("res://career/floor_entry.gd")
const Glyphs = preload("res://career/tool_glyphs.gd")
const INK := Color("#14272c")
const EDGE := Color("#456264")
const GOLD := Color("#f2be78")
var host
var ui
var root: Control
var shelf_tools: HBoxContainer
var scenario_strip: PanelContainer

func panel() -> PanelContainer:
	var box := PanelContainer.new()
	box.add_theme_stylebox_override("panel",ui.skin(INK,EDGE,4))
	root.add_child(box)
	return box

static func icon_button(ui_theme, parent: Control, title: String, glyph: String, action: Callable, hint: String) -> Button:
	var button: Button = ui_theme.button(parent,title,action)
	button.icon = Glyphs.make(glyph)
	button.add_theme_constant_override("h_separation",7)
	button.add_theme_font_size_override("font_size",18)
	button.add_theme_color_override("font_disabled_color",Color("#8da09f"))
	button.custom_minimum_size.y = 42
	button.tooltip_text = hint
	return button

func metric(parent: Control, title: String, width: int, color: Color) -> Label:
	var box := VBoxContainer.new()
	box.custom_minimum_size.x = width
	box.add_theme_constant_override("separation",0)
	parent.add_child(box)
	ui.label(box,title,15,ui.MUTED)
	return ui.label(box,"",22,color)

func setup(station, surface: Control):
	host = station
	ui = host.ui
	root = surface
	var top := panel()
	top.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	top.offset_bottom = 70
	var bar: HBoxContainer = ui.row(top,20)
	var mark := TextureRect.new()
	mark.texture = Glyphs.make("Tower")
	mark.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	mark.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	mark.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	mark.custom_minimum_size = Vector2(44,44)
	bar.add_child(mark)
	var wordmark := VBoxContainer.new()
	wordmark.add_theme_constant_override("separation",-3)
	bar.add_child(wordmark)
	ui.label(wordmark,"SLOP TOWER",27,ui.WHITE)
	host.site_label = ui.label(wordmark,"Station House",15,ui.MINT)
	ui.spacer(bar)
	host.treasury = metric(bar,"FUNDS",150,ui.MINT)
	host.population = metric(bar,"OCCUPANTS",116,ui.WHITE)
	host.calendar = metric(bar,"TOWER CLOCK",305,ui.WHITE)
	ui.spacer(bar)
	host.open_button = ui.button(bar,"Open day",host.clock_action)
	host.open_button.custom_minimum_size.x = 100
	host.open_button.tooltip_text = "Open the day, pause or resume  [Space]"
	host.speed_button = ui.button(bar,"1x",host.change_speed)
	host.speed_button.custom_minimum_size.x = 51
	host.speed_button.tooltip_text = "Set simulation speed  [1, 2, 4 or 8]"
	host.next_button = ui.button(bar,"Next period",host.next_period)
	host.next_button.tooltip_text = "Advance to the next departure period  [N]"
	host.settings_button = ui.button(bar,"Settings",host.settings.present)
	host.settings_button.tooltip_text = "Graphics, camera movement and sound"
	var tools := panel()
	tools.position = Vector2(16,82)
	shelf_tools = ui.row(tools,5)
	var camera_panel := panel()
	camera_panel.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	camera_panel.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	camera_panel.offset_right = -16
	camera_panel.offset_top = 82
	var cameras: HBoxContainer = ui.row(camera_panel,5)
	ui.button(cameras,"Fit",host.fit_camera).tooltip_text = "Frame the whole tower  [Home]"
	ui.button(cameras,"Focus",host.focus_camera).tooltip_text = "Frame the selected bay  [F]"
	ui.button(cameras,"−",host.button_zoom.bind(1.25)).tooltip_text = "Zoom out"
	ui.button(cameras,"+",host.button_zoom.bind(.8)).tooltip_text = "Zoom in"
	ui.label(cameras,"Floor",16,ui.MUTED)
	host.floor_picker = FloorEntry.new()
	host.floor_picker.custom_minimum_size.x = 76
	host.floor_picker.tooltip_text = "Enter a floor or basement such as B2  [Ctrl+G]"
	cameras.add_child(host.floor_picker)
	host.floor_picker.get_line_edit().text_submitted.connect(func(_text): host.focus_floor.call_deferred())
	ui.button(cameras,"Go",host.focus_floor)

func add_utilities():
	host.map_button = icon_button(ui,shelf_tools,"Map","Map",host.overview.toggle_map,"Tower map and tenant overlays  [M]")
	host.manage_button = icon_button(ui,shelf_tools,"Manage","Manage",host.open_management,"Tower services, accounts and new tower options")

func build_footer():
	var foot := panel()
	foot.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	foot.offset_top = -68
	var row: HBoxContainer = ui.row(foot,14)
	host.estimate = ui.label(row,"",21,ui.MINT)
	var message := VBoxContainer.new()
	message.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	message.add_theme_constant_override("separation",0)
	row.add_child(message)
	host.estimate_note = ui.label(message,"",17,ui.WHITE)
	host.estimate_note.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	host.status_line = ui.label(message,"",16,ui.MUTED)
	host.status_line.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	host.slot = OptionButton.new()
	host.slot.action_mode = BaseButton.ACTION_MODE_BUTTON_RELEASE
	host.slot.add_item("Slot A")
	host.slot.add_item("Slot B")
	row.add_child(host.slot)
	host.save_button = ui.button(row,"Save",host.save_tower)
	host.load_button = ui.button(row,"Load",host.load_tower)
	ui.button(row,"Folder",host.open_folder)
	scenario_strip = panel()
	scenario_strip.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT)
	scenario_strip.grow_vertical = Control.GROW_DIRECTION_BEGIN
	scenario_strip.offset_left = 16
	scenario_strip.offset_bottom = -82
	var careers: HBoxContainer = ui.row(scenario_strip,7)
	ui.label(careers,"PLAY A SCENARIO",14,GOLD)
	host.scenario_button = ui.button(careers,"The night shift",host.open_hotel_scenario)
	host.scenario_button.tooltip_text = "Take charge of a hotel that needs an evening lift"
	host.condo_scenario_button = ui.button(careers,"Open house",host.open_condo_scenario)
	host.condo_scenario_button.tooltip_text = "Prepare a fifth-floor home for a buyer's viewing"
	host.service_scenario_button = ui.button(careers,"Service call",host.open_service_scenario)
	host.service_scenario_button.tooltip_text = "Restore a mechanical fault in an occupied office"
	host.rush_scenario_button = ui.button(careers,"Rush hour",host.open_rush_scenario)
	host.rush_scenario_button.tooltip_text = "Give fifth-floor commuters a quicker trip to work"
	host.transit_scenario_button = ui.button(careers,"Transit exchange",host.open_exchange_scenario)
	host.transit_scenario_button.tooltip_text = "Restore the passage that links a station and garage to the tower"
	host.fourth_scenario_button = ui.button(careers,"Fourth night",host.open_fourth_scenario)
	host.fourth_scenario_button.tooltip_text = "Book the next program in a hall that has played three nights"
	for control in careers.get_children():
		if control is Button: control.focus_mode = Control.FOCUS_ALL
