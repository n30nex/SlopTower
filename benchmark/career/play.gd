extends Node3D

const House = preload("res://career/station_house.gd")
const Board = preload("res://career/board.gd")
const UI = preload("res://panel.gd")
const Saves = preload("res://career/saves.gd")
const Sites = preload("res://career/sites.gd")
const SitePicker = preload("res://career/site_picker.gd")
const Journey = preload("res://career/journey_details.gd")
const Desk = preload("res://career/tower_desk.gd")
const Overview = preload("res://career/tower_overview.gd")
const TenantQueryPanel = preload("res://career/tenant_query_panel.gd")
const CityReviewPanel = preload("res://career/city_review_panel.gd")
const InspectionDay = preload("res://career/inspection_day.gd")
const HallProgramPanel = preload("res://career/hall_program_panel.gd")
const FloorEntry = preload("res://career/floor_entry.gd")
const BasementPanel = preload("res://career/basement_panel.gd")
const TransitExchange = preload("res://career/transit_exchange.gd")
const RushHour = preload("res://career/rush_hour.gd")
const Construction = preload("res://career/construction.gd")
const Plan = preload("res://career/floor_plan.gd")
const LiftDiagram = preload("res://career/lift_diagram.gd")
const TowerSound = preload("res://career/tower_sound.gd")
const PresentationSettings = preload("res://career/presentation_settings.gd")
const SPEEDS := [1, 2, 4, 8]
const TICKS_PER_SECOND := 8.0
const DRAG_DISTANCE := 5.0
const NIGHTFALL := 1200
const SKIP_TO_NIGHT := 5
const SKIP_TO_DAWN := 6
const SKIP_TO_DOORS := 7
const SKIP_TO_EXIT := 8
const GALLERY := [
	["dawn", 380, -1], ["noon", 730, 1], ["dusk", 1100, -1], ["night", 1390, 2]]
var house = House.new()
var board: Board
var ui: UI
var desk := Desk.new()
var overview: Overview
var tenant_query: TenantQueryPanel
var city_review: CityReviewPanel
var city_desk: CityReviewPanel
var hall_program: HallProgramPanel
var dock: PanelContainer
var map_button: Button
var manage_button: Button
var close_inspector_button: Button
var population: Label
var rush_scenario_button: Button
var transit_scenario_button: Button
var fourth_scenario_button: Button
var basement_panel: BasementPanel
var selected_basement := Vector2i.ZERO
var sizing_dock := false
var return_window_mode := DisplayServer.WINDOW_MODE_WINDOWED
var return_window := Rect2i()
var return_monitor := Rect2i()
var treasury: Label
var calendar: Label
var unit_name: Label
var unit_data: Label
var service: Label
var bank_picker: OptionButton
var bank_schedule: OptionButton
var bank_schedule_row: HBoxContainer
var bank_access: OptionButton
var bank_access_row: HBoxContainer
var lift_diagram: LiftDiagram
var sound: TowerSound
var settings: PresentationSettings
var settings_button: Button
var diagram_button: Button
var bank_columns := PackedInt32Array()
var selected_bank_column := Plan.DEFAULT_COLUMN
var status_line: Label
var grade: Label
var open_button: Button
var stop_button: Button
var stairs_button: Button
var escalator_button: Button
var car_button: Button
var deck_button: Button
var copy_button: Button
var clear_button: Button
var rent_caption: Label
var property_terms: Label
var property_traveler_button: Button
var work_order_panel: VBoxContainer
var work_order_label: Label
var manage_repair_button: Button
var inspect_technician_button: Button
var buyback_button: Button
var buyback_dialog: ConfirmationDialog
var buyback_unit := -1
var buyback_house
var speed_button: Button
var next_button: Button
var express_button: Button
var inspector_tabs: TabContainer
var traveler_button: Button
var track_button: Button
var followed_person := -1
var traveler_details: Label
var crew_label: Label
var crew_down: Button
var crew_up: Button
var maintenance_section: VBoxContainer
var maintenance_status: Label
var technician_up: Button
var technician_down: Button
var work_order_row: HBoxContainer
var work_order_picker: OptionButton
var work_order_button: Button
var listed_work_orders := {}
var power_label: Label
var power_button: Button
var statement_title: Label
var statement_names: Label
var statement_values: Label
var statement_note: Label
var event_label: Label
var credit_label: Label
var credit_actions: HBoxContainer
var draw_button: Button
var repay_button: Button
var slot: OptionButton
var save_button: Button
var load_button: Button
var price: OptionButton
var room_buttons := {}
var selected := 4
var speed := 1
var debt := 0.0
var paused := false
var motion_time := 0.0
var skip_phase := -1
var drag_button := MOUSE_BUTTON_NONE
var press_position := Vector2.ZERO
var dragged := false
var skip_click := false
var note := ""
var status_until := 0
var save_directory := "user://saves"
var verification := false
var photo_count := -1
var photo_path := ""
var photo_size := Vector2i.ZERO
var gallery_dir := ""
var gallery_index := -1
var gallery_frames: Array = []
var gallery_checks := {}
var gallery_start_day := 0
var site_picker
var site_label: Label
var floor_picker: FloorEntry
var construction: Construction
var start_vacant := true
var bay_actions: VBoxContainer
var estimate: Label
var estimate_note: Label
var scenario_button: Button
var condo_scenario_button: Button
var service_scenario_button: Button
var fit_out_options: VBoxContainer

func install_window_shutdown():
	var scene_tree := get_tree()
	if scene_tree.current_scene != self or scene_tree.root.has_node("StationWindowShutdown"): return
	var shutdown := preload("res://career/window_shutdown.gd").new()
	shutdown.name = "StationWindowShutdown"
	scene_tree.root.add_child(shutdown)

func _ready():
	if "--verify" in OS.get_cmdline_user_args():
		verification = true
		var errors: Array = preload("res://career/check_day.gd").new().run()
		print(JSON.stringify({"errors": errors, "passed": errors.is_empty()}))
		get_tree().quit(0 if errors.is_empty() else 1)
		return
	if DisplayServer.get_name() == "Windows": install_window_shutdown.call_deferred()
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--photo=") or arg.begins_with("--visual-check=") or arg == "--starter-tower": start_vacant = false
	if start_vacant:
		house.set_mode("plot")
		selected = 0
	board = Board.new()
	ui = UI.new()
	price = OptionButton.new()
	add_child(board)
	board.setup(house)
	board.camera_navigated.connect(stop_following)
	sound = TowerSound.new()
	add_child(sound)
	settings = PresentationSettings.new()
	add_child(settings)
	settings.setup(board,sound)
	add_child(ui)
	var root := Control.new()
	ui.add_child(root)
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	desk.setup(self,root)
	dock = PanelContainer.new()
	root.add_child(dock)
	dock.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	dock.offset_left = -413
	dock.offset_right = -16
	dock.offset_top = 146
	dock.offset_bottom = 790
	dock.add_theme_stylebox_override("panel",ui.skin(UI.PANEL,UI.LINE,8))
	var margin := MarginContainer.new()
	for side in ["left","right","top","bottom"]:
		margin.add_theme_constant_override("margin_"+side,8)
	dock.add_child(margin)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation",8)
	margin.add_child(v)
	var title_row: HBoxContainer = ui.row(v,6)
	unit_name = ui.label(title_row,"",24)
	unit_name.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	unit_name.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	close_inspector_button = ui.button(title_row,"Close",set_inspector_visible.bind(false))
	close_inspector_button.tooltip_text = "Close inspector  [Esc]"
	unit_data = ui.label(v,"",17,UI.MUTED)
	unit_data.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	unit_data.custom_minimum_size.y = 44
	ui.rule(v)
	inspector_tabs = TabContainer.new()
	var tabs := inspector_tabs
	tabs.size_flags_vertical = Control.SIZE_EXPAND_FILL
	tabs.add_theme_stylebox_override("panel", ui.skin(UI.PANEL,UI.LINE,5))
	tabs.add_theme_stylebox_override("tab_selected", ui.skin(Color("#294841"),UI.MINT.darkened(0.25),5))
	tabs.add_theme_stylebox_override("tab_unselected", ui.skin(Color("#23363c"),UI.LINE,5))
	v.add_child(tabs)
	var bay := make_tab(tabs,"Bay")
	var transit := make_tab(tabs,"Transit")
	var tower := make_tab(tabs,"Tower")
	var accounts := make_tab(tabs,"Accounts")
	bay_actions = VBoxContainer.new()
	bay.add_child(bay_actions)
	basement_panel = BasementPanel.new()
	bay.add_child(basement_panel)
	basement_panel.setup(ui)
	basement_panel.traveler_chosen.connect(follow_traveler)
	basement_panel.passage_requested.connect(func(): construction.commit_stroke("Access passage",selected_basement,selected_basement))
	bay_actions.add_theme_constant_override("separation",10)
	bay = bay_actions
	work_order_panel = VBoxContainer.new()
	work_order_panel.add_theme_constant_override("separation",6)
	bay.add_child(work_order_panel)
	ui.label(work_order_panel,"Work order",17,UI.MINT)
	work_order_label = ui.label(work_order_panel,"",16)
	work_order_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	manage_repair_button = ui.button(work_order_panel,"Manage repair crew",manage_repair_crew)
	inspect_technician_button = ui.button(work_order_panel,"Inspect technician",inspect_technician)
	ui.rule(work_order_panel)
	fit_out_options = VBoxContainer.new()
	bay.add_child(fit_out_options)
	ui.label(fit_out_options,"Build in the selected bay",16,UI.MINT)
	var grid := GridContainer.new()
	grid.columns = 2
	fit_out_options.add_child(grid)
	for kind: String in House.ROOMS:
		var b: Button = ui.button(grid,"%s  $%s" % [kind,House.ROOMS[kind][0]],build_room.bind(kind))
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		room_buttons[kind] = b
	hall_program = HallProgramPanel.new()
	bay.add_child(hall_program)
	hall_program.setup(ui)
	hall_program.booking_requested.connect(book_hall_program)
	hall_program.minimum_size_changed.connect(request_dock_size)
	var rent_row = ui.row(bay)
	rent_caption = ui.label(rent_row,"Rent",17)
	ui.spacer(rent_row)
	for band in House.PRICES: price.add_item(band)
	price.add_theme_font_size_override("font_size",17)
	rent_row.add_child(price)
	price.item_selected.connect(change_rent)
	clear_button = ui.button(bay,"Clear selected bay  $150",clear_room)
	buyback_button = ui.button(bay,"Buy back home…",request_buyback)
	property_terms = ui.label(bay,"",16,UI.MUTED)
	property_terms.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	property_traveler_button = ui.button(bay,"Inspect homebuyer",inspect_condo_traveler)
	tenant_query = TenantQueryPanel.new()
	bay.add_child(tenant_query)
	tenant_query.traveler_chosen.connect(follow_traveler)
	city_review = CityReviewPanel.new()
	bay.add_child(city_review)
	city_review.setup(ui)
	city_review.booking_requested.connect(book_city_review)
	city_review.cancellation_requested.connect(cancel_city_review)
	city_review.traveler_requested.connect(follow_traveler)
	city_review.minimum_size_changed.connect(request_dock_size)
	buyback_dialog = ConfirmationDialog.new()
	buyback_dialog.title = "Buy back this home?"
	buyback_dialog.ok_button_text = "Buy back home"
	buyback_dialog.cancel_button_text = "Keep owner"
	buyback_dialog.exclusive = true
	add_child(buyback_dialog)
	buyback_dialog.confirmed.connect(confirm_buyback)
	buyback_dialog.canceled.connect(reset_buyback)
	bank_picker = OptionButton.new()
	bank_picker.tooltip_text = "Choose an elevator bank to manage"
	bank_picker.add_theme_font_size_override("font_size",17)
	var bank_row = ui.row(transit,6)
	bank_picker.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bank_row.add_child(bank_picker)
	bank_picker.item_selected.connect(choose_bank)
	lift_diagram = LiftDiagram.new()
	add_child(lift_diagram)
	lift_diagram.floor_chosen.connect(show_bank_floor)
	lift_diagram.connect("service_changed",func(): construction.undo_state.clear(); refresh())
	diagram_button = ui.button(bank_row,"Service map",open_lift_diagram)
	diagram_button.tooltip_text = "See every bank, transfer and open stop. Select a floor to inspect it."
	service = ui.label(transit,"",17,UI.MINT)
	service.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	bank_schedule_row = ui.row(transit,7)
	ui.label(bank_schedule_row,"Service hours",16)
	bank_schedule = OptionButton.new()
	bank_schedule.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bank_schedule.add_theme_font_size_override("font_size",16)
	for hours in ["All day","Day  06:00–17:00","Night  17:00–06:00","Custom hours"]: bank_schedule.add_item(hours)
	bank_schedule.tooltip_text = "Hours apply to new departures. Travelers already on their way finish their trips."
	bank_schedule_row.add_child(bank_schedule)
	bank_schedule.item_selected.connect(change_bank_schedule)
	bank_access_row = ui.row(transit,7)
	ui.label(bank_access_row,"Riders",16)
	bank_access = OptionButton.new()
	bank_access.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	for access: String in house.transport.BANK_ACCESS: bank_access.add_item(access)
	bank_access.tooltip_text = "Public cars take everyone. Staff-only cars carry housekeepers and repair technicians."
	bank_access_row.add_child(bank_access)
	bank_access.item_selected.connect(change_bank_access)
	stop_button = ui.button(transit,"",change_stop)
	car_button = ui.button(transit,"Add a lift car  $2,700",buy_car)
	stairs_button = ui.button(transit,"",build_stairs)
	escalator_button = ui.button(transit,"",edit_escalator)
	escalator_button.tooltip_text = "Connect the selected floor to the floor below with a pair of public escalators"
	express_button = ui.button(transit,"Express service",edit_express)
	var traveler_row: HBoxContainer = ui.row(transit,5)
	traveler_button = ui.button(traveler_row,"Inspect traveler",inspect_next_traveler)
	traveler_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	traveler_button.tooltip_text = "Cycle through travelers with I or click a person in the tower"
	track_button = ui.button(traveler_row,"Follow",toggle_tracking)
	track_button.tooltip_text = "Keep the camera on this person through the tower. Pan or zoom to release it."
	traveler_details = ui.label(transit,"",16,UI.MUTED)
	traveler_details.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	deck_button = ui.button(tower,"Build next floor  $1,300",buy_floor)
	copy_button = ui.button(tower,"Copy selected floor",copy_floor)
	copy_button.tooltip_text = "Rebuild this floor's rooms, rent settings and local lift stop on the next floor"
	crew_label = ui.label(tower,"Housekeeping",16,UI.MUTED)
	crew_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	var crew_row = ui.row(tower)
	crew_down = ui.button(crew_row,"− Crew",change_crew.bind(-1))
	crew_up = ui.button(crew_row,"+ Crew",change_crew.bind(1))
	power_label = ui.label(tower,"",16,UI.MUTED)
	power_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	power_button = ui.button(tower,"Expand electrical service  $2,400",upgrade_power)
	power_button.tooltip_text = "Add 100 kW of capacity for $85 per operating day"
	maintenance_section = VBoxContainer.new()
	maintenance_section.add_theme_constant_override("separation",6)
	tower.add_child(maintenance_section)
	maintenance_status = ui.label(maintenance_section,"",16,UI.MINT)
	maintenance_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	var technician_row := ui.row(maintenance_section,6)
	technician_down = ui.button(technician_row,"− Technician",change_technicians.bind(-1))
	technician_up = ui.button(technician_row,"+ Technician",change_technicians.bind(1))
	technician_down.tooltip_text = "Remove one technician from the daily shift"
	technician_up.tooltip_text = "Schedule one repair technician each operating day"
	work_order_row = ui.row(maintenance_section,6)
	work_order_picker = OptionButton.new()
	work_order_picker.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	work_order_picker.fit_to_longest_item = false
	work_order_picker.tooltip_text = "Open work orders, oldest first"
	work_order_row.add_child(work_order_picker)
	work_order_button = ui.button(work_order_row,"Show bay",show_work_order)
	work_order_button.tooltip_text = "Focus this work order in the tower and inspect its progress"
	ui.button(tower,"New tower…",choose_site).name = "NewTower"
	site_picker = SitePicker.new()
	add_child(site_picker)
	site_picker.chosen.connect(new_site)
	grade = ui.label(tower,"",16,UI.MUTED)
	grade.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	grade.custom_minimum_size.y = 46
	city_desk = CityReviewPanel.new()
	tower.add_child(city_desk)
	city_desk.setup(ui,true)
	city_desk.room_requested.connect(show_review_room)
	city_desk.traveler_requested.connect(follow_traveler)
	statement_title = ui.label(accounts,"",17,UI.MINT)
	var statement = ui.row(accounts)
	statement_names = ui.label(statement,"",16)
	statement_names.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	statement_values = ui.label(statement,"",16)
	statement_values.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	statement_note = ui.label(accounts,"",15,UI.MUTED)
	statement_note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	event_label = ui.label(accounts,"",15,UI.MUTED)
	event_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	credit_label = ui.label(accounts,"",16,UI.MINT)
	credit_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	credit_actions = ui.row(accounts,6)
	draw_button = ui.button(credit_actions,"Draw $10,000",draw_credit)
	repay_button = ui.button(credit_actions,"Repay $10,000",repay_credit)
	desk.build_footer()
	overview = Overview.new()
	overview.setup(self,root)
	overview.map_toggled.connect(on_map_toggled)
	construction = Construction.new()
	construction.setup(self,root,desk.shelf_tools)
	desk.add_utilities()
	tabs.tab_changed.connect(on_inspector_tab)
	set_inspector_visible(not start_vacant)
	if start_vacant: construction.choose("Lobby")
	pick(selected,false)
	get_viewport().size_changed.connect(resize_camera)
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--visual-check="):
			gallery_dir = arg.trim_prefix("--visual-check=")
			start_gallery.call_deferred()
		elif arg.begins_with("--photo="):
			photo_path = arg.trim_prefix("--photo=")
			photo_count = 0
			house.start_day()
			while house.clock_minute < 440: house.tick()
			draw_scene()
			refresh()
			RenderingServer.frame_post_draw.connect(take_photo)
	Engine.max_fps = 60

func make_tab(tabs: TabContainer, caption: String) -> VBoxContainer:
	var scroll := ScrollContainer.new()
	scroll.name = caption
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	tabs.add_child(scroll)
	var contents := VBoxContainer.new()
	contents.add_theme_constant_override("separation",7)
	contents.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(contents)
	contents.minimum_size_changed.connect(request_dock_size)
	return contents

func take_photo():
	photo_count += 1
	if photo_count == 12:
		var frame := get_viewport().get_texture().get_image()
		photo_size = frame.get_size()
		var result := frame.save_jpg(photo_path,0.92)
		if result != OK:
			printerr("Unable to save camera capture: ",error_string(result))
			get_tree().quit(1)
		elif gallery_index < 0:
			get_tree().quit()
		else:
			advance_gallery.call_deferred()

func start_gallery():
	if not gallery_dir.is_absolute_path() or DirAccess.make_dir_recursive_absolute(gallery_dir) != OK or DisplayServer.get_name() == "headless":
		printerr("Visual capture needs a writable absolute folder and a graphical display.")
		get_tree().quit(2)
		return
	gallery_start_day = house.day
	start()
	clock_action()
	var dawn: int = house.clock_minute
	var pose := motion_time
	_process(0.25)
	gallery_checks["pause_holds_clock_and_motion"] = paused and house.clock_minute == dawn and is_equal_approx(pose,motion_time)
	var point := get_viewport().get_visible_rect().size*Vector2(0.36,0.55)
	var anchor := board.plane_point(point)
	var fit := board.span
	board.zoom_at(point,0.8)
	board.camera_step(1.5)
	gallery_checks["cursor_anchored_zoom"] = board.span < fit and anchor.distance_to(board.plane_point(point)) < 0.08
	focus_camera()
	board.camera_step(1.5)
	var focused_span := board.span
	fit_camera()
	board.camera_step(1.5)
	gallery_checks["fit_and_focus"] = focused_span < fit and is_equal_approx(fit,board.span)
	for multiplier: int in SPEEDS:
		set_speed(multiplier)
		gallery_checks["speed_%dx" % multiplier] = speed == multiplier
	set_speed(1)
	gallery_index = 0
	set_gallery_view()
	RenderingServer.frame_post_draw.connect(take_photo)

func set_gallery_view():
	var target: Array = GALLERY[gallery_index]
	while house.phase >= 0 and house.clock_minute < target[1]:
		house.tick()
		motion_time += 1.0/TICKS_PER_SECOND
	if house.phase < 0:
		printerr("Operating day ended before gallery checkpoint.")
		get_tree().quit(2)
		return
	if target[2] < 0:
		board.fit_tower(true)
	else:
		pick(target[2])
		board.focus_bay()
		board.camera_step(1.5)
	photo_path = gallery_dir.path_join(str(target[0])+".jpg")
	photo_count = 0
	draw_scene()
	refresh()
	gallery_frames.append({"view":target[0],"day":house.day,"clock_minute":house.clock_minute,
		"phase":house.activity(),"camera_height":board.span,"darkness":board.lighting.night,"people_drawn":board.actor_count})

func advance_gallery():
	gallery_index += 1
	if gallery_index < GALLERY.size():
		set_gallery_view()
		return
	for i in 10000:
		if house.phase < 0: break
		house.tick()
	var complete: bool = house.day == gallery_start_day+1 and house.phase < 0 and not house.receipt.is_empty()
	gallery_checks["full_operating_day"] = complete
	complete = not gallery_checks.values().has(false)
	var report := {"passed":complete, "renderer":RenderingServer.get_current_rendering_method(),
		"gpu":RenderingServer.get_video_adapter_name(),"viewport":[photo_size.x,photo_size.y],
		"controls":gallery_checks,"operating_day":house.receipt,"views":gallery_frames}
	var file := FileAccess.open(gallery_dir.path_join("visual-check.json"),FileAccess.WRITE)
	if file == null:
		get_tree().quit(2)
		return
	file.store_string(JSON.stringify(report,"\t"))
	file.close()
	print(JSON.stringify(report))
	get_tree().quit(0 if complete else 1)

func set_inspector_visible(show_panel: bool):
	if not show_panel: stop_following()
	dock.visible = show_panel
	board.view_bias = 0.105 if show_panel else 0.0
	board.apply_camera()
	if show_panel: request_dock_size()

func request_dock_size():
	if sizing_dock or not dock.visible: return
	sizing_dock = true
	get_tree().process_frame.connect(size_inspector,CONNECT_ONE_SHOT)

func on_inspector_tab(index: int):
	if index != 0 and selected_basement.y < 0:
		selected_basement = Vector2i.ZERO
		board.highlight(selected)
		sync_floor_picker()
	if index != 0: dock.offset_bottom = get_viewport().get_visible_rect().size.y-82
	refresh()

func size_inspector():
	sizing_dock = false
	if not dock.visible: return
	var view_height := get_viewport().get_visible_rect().size.y
	if inspector_tabs.current_tab != 0:
		dock.offset_bottom = view_height-82
		return
	var scroll := inspector_tabs.get_current_tab_control() as ScrollContainer
	var body := scroll.get_child(0) as VBoxContainer
	var header := scroll.get_global_rect().position.y-dock.get_global_rect().position.y
	var wanted := header+body.get_combined_minimum_size().y+30
	dock.offset_bottom = dock.offset_top+clampf(wanted,330.0,view_height-dock.offset_top-82.0)

func open_management():
	construction.close_palette()
	inspector_tabs.current_tab = 2
	set_inspector_visible(true)
	refresh()

func on_map_toggled(open: bool):
	if is_instance_valid(map_button): ui.set_selected(map_button,open)
	if is_instance_valid(desk.scenario_strip): desk.scenario_strip.visible = not open and not house.layout.street_ready(house)

func choose_site():
	if is_instance_valid(site_picker):
		construction.close_palette()
		site_picker.present(self)

func open_hotel_scenario():
	construction.close_palette()
	site_picker.present_scenario(house.site_id,"night_shift")

func open_condo_scenario():
	construction.close_palette()
	site_picker.present_scenario(house.site_id,"open_house")

func open_service_scenario():
	construction.close_palette()
	site_picker.present_scenario(house.site_id,"service_call")

func open_rush_scenario():
	construction.close_palette()
	site_picker.present_scenario(house.site_id,"rush_hour")

func open_exchange_scenario():
	construction.close_palette()
	site_picker.present_scenario(house.site_id,"transit_exchange")

func open_fourth_scenario():
	construction.close_palette()
	site_picker.present_scenario(house.site_id,"fourth_night")

func new_site(site_id: String):
	var next := House.new(site_id)
	var mode: String = site_picker.mode_id()
	next.set_mode(mode)
	construction.reset()
	selected = 4 if next.floors_built>=3 else 0
	replace_house(next,true)
	inspector_tabs.current_tab = 0
	note = ""
	if mode == "night_shift":
		selected_bank_column = House.NightShift.BANK_COLUMN
		inspector_tabs.current_tab = 1
		pick(house.layout.room_at(house,House.NightShift.HOTEL_FLOOR,House.NightShift.HOTEL_COLUMN))
	elif mode == "open_house":
		pick(house.layout.anchor(House.OpenHouse.CONDO_FLOOR,House.OpenHouse.CONDO_COLUMN))
	elif mode == "service_call":
		pick(house.layout.anchor(House.ServiceCall.OFFICE_FLOOR,House.ServiceCall.OFFICE_COLUMN))
		focus_camera()
	elif mode == "rush_hour":
		pick(house.layout.anchor(RushHour.OFFICE_FLOOR,RushHour.OFFICE_COLUMN))
	elif mode == "inspection_day":
		pick(house.layout.anchor(InspectionDay.OFFICE_FLOOR,InspectionDay.OFFICE_COLUMN))
		focus_camera()
		city_review.book_button.grab_focus.call_deferred()
		inspector_tabs.get_current_tab_control().call_deferred("ensure_control_visible",city_review.book_button)
	elif mode == "fourth_night":
		pick(House.FourthNight.HALL)
		focus_camera()
	elif mode == "transit_exchange":
		inspect_basement(TransitExchange.FOCUS_FLOOR,TransitExchange.FOCUS_COLUMN)
		# Frame the shared street connection and both arrivals on the opening view.
		var depth := -TransitExchange.FOCUS_FLOOR
		board.goal_focus = Vector2((house.substructure.left[depth]+house.substructure.right[depth])*.5*Plan.TILE,.55*board.H)
		board.goal_span = 31.0
	if not house.layout.street_ready(house): construction.choose("Lobby")
	refresh()

func replace_house(next, reframe: bool):
	stop_following()
	var previous_floor := Plan.floor_of(selected)
	var previous_col: int = house.layout.column_of(selected)
	house = next
	selected_basement = Vector2i.ZERO
	if reframe:
		overview.close_map()
		set_inspector_visible(house.layout.street_ready(house))
	listed_work_orders.clear()
	work_order_picker.clear()
	for tab in inspector_tabs.get_tab_count():
		var scroll := inspector_tabs.get_tab_control(tab) as ScrollContainer
		scroll.scroll_vertical = 0
	if reframe: selected_bank_column = Plan.DEFAULT_COLUMN
	paused = false
	skip_phase = -1
	speed = 1
	debt = 0
	motion_time = 0
	selected = 0
	if house.layout.street_ready(house):
		var f := clampi(previous_floor,0,house.floors_built-1)
		selected = house.layout.select_at(house,f,clampi(previous_col,house.layout.left[f],house.layout.right[f]-1))
	board.house = house
	board.watched_person = -1
	board.highlight(selected)
	board.rebuild()
	if reframe:
		board.fit_tower(true)
		overview.set_mode(0)
	sync_floor_picker()
	draw_scene()

func pick(unit: int, show_inspector := true):
	if unit < 0 or unit >= house.rooms.size(): return
	stop_following()
	selected_basement = Vector2i.ZERO
	if show_inspector: set_inspector_visible(true)
	selected = unit
	board.highlight(unit)
	sync_floor_picker()
	refresh()

func inspect_basement(floor_index: int, column: int):
	select_basement(floor_index,column,true)

func select_basement(floor_index: int, column: int, show_inspector: bool):
	if floor_index >= 0 or floor_index < -house.substructure.DEPTHS or column < Plan.WEST or column >= Plan.EAST: return
	if not house.layout.street_ready(house): return
	stop_following()
	board.watched_person = -1
	if show_inspector:
		construction.close_palette()
		inspector_tabs.current_tab = 0
		set_inspector_visible(true)
	selected_basement = Vector2i(column,floor_index)
	board.highlight_basement(floor_index,column)
	sync_floor_picker()
	refresh()

func frame_basement_tools():
	stop_following()
	var depth: int = -selected_basement.y if selected_basement.y < 0 else 1
	var column: int = selected_basement.x if selected_basement.y < 0 else house.layout.lobby_column + int(house.layout.width(0)/2)
	board.goal_focus = Vector2(Plan.world_x(column),(-depth-.1)*board.H)
	board.goal_span = maxf(24.0,minf(35.0,board.span))

func inspect_next_traveler():
	var person: int = Journey.next_person(house,board.watched_person)
	if person < 0 and house.phase >= 0 and not board.visible_people.is_empty():
		var present := board.visible_people.keys()
		present.sort()
		person = present[(present.find(board.watched_person)+1)%present.size()]
	if person >= 0: inspect_traveler(person)

func inspect_traveler(person: int):
	stop_following()
	set_inspector_visible(true)
	board.watched_person = person
	inspector_tabs.current_tab = 1
	refresh()
	inspector_tabs.get_tab_control(1).call_deferred("ensure_control_visible",traveler_details)

func follow_traveler(person: int):
	if house.phase < 0 or person < 0 or person >= house.current_unit.size(): return
	inspect_traveler(person)
	followed_person = person
	track_button.text = "Release camera"
	board.goal_span = 13.0
	draw_scene()
	update_follow_camera()

func toggle_tracking():
	if followed_person >= 0: stop_following()
	elif board.watched_person >= 0: follow_traveler(board.watched_person)

func stop_following():
	followed_person = -1
	if is_instance_valid(track_button): track_button.text = "Follow"

func update_follow_camera():
	if followed_person < 0: return
	if house.phase < 0 or followed_person >= house.current_unit.size():
		stop_following()
		return
	board.goal_focus = board.traveler_target(followed_person,clampf(debt,0,1))

func manage_repair_crew():
	inspector_tabs.current_tab = 2
	if house.maintenance.orders.has(selected):
		var index := work_order_picker.get_item_index(selected)
		if index >= 0: work_order_picker.select(index)
	inspector_tabs.get_tab_control(2).call_deferred("ensure_control_visible",maintenance_section)

func show_work_order():
	var unit := work_order_picker.get_selected_id()
	if not house.maintenance.orders.has(unit): return
	construction.close_palette()
	inspector_tabs.current_tab = 0
	pick(unit)
	focus_camera()
	inspector_tabs.get_tab_control(0).call_deferred("ensure_control_visible",work_order_label)

func inspect_technician():
	if house.phase < 0: return
	var person: int = house.maintenance.technician_for(selected)
	if person >= 0: inspect_traveler(person)

func change_technicians(amount: int):
	if house.set_technicians(house.maintenance.crew+amount):
		note = "Repair shift updated. Daily payroll is "+money(house.maintenance.crew*house.maintenance.WAGE)+"."
		sound.feedback(&"confirm")
	refresh()

func inspect_condo_traveler():
	if house.phase<0 or house.rooms[selected]!="Condo": return
	if house.condos.owned(selected):
		var count: int = house.home.size()
		for offset in count:
			var person: int = posmod(board.watched_person+1+offset,count)
			if house.home[person]==selected and house.person_role(person)=="Condo owner":
				inspect_traveler(person)
				return
	else:
		for person: int in house.condos.viewing_by_person:
			if house.condos.viewing_by_person[person].unit==selected:
				inspect_traveler(person)
				return

func book_city_review(unit: int):
	if selected_basement.y>=0 and selected==unit and house.civic.book(house,unit):
		note = "City inspection booked for %s." % Journey.unit_name(house,unit)
		sound.feedback(&"confirm")
	refresh()

func cancel_city_review():
	if selected_basement.y>=0 and house.civic.cancel(house):
		note = "City inspection canceled."
		sound.feedback(&"confirm")
	refresh()

func show_review_room(unit: int):
	if unit<=0 or unit>=house.rooms.size() or house.rooms[unit]=="Empty": return
	inspector_tabs.current_tab = 0
	pick(unit)
	focus_camera()
	inspector_tabs.get_current_tab_control().call_deferred("ensure_control_visible",city_review.heading)

func book_hall_program(program: int):
	if selected_basement.y >= 0 and house.venues.book_program(house,selected,program):
		board.interior_art.refresh_stages(selected)
	refresh()

func refresh():
	var kind: String = house.rooms[selected]
	var level := Plan.floor_of(selected)
	var planning: bool = house.phase < 0
	var has_lobby: bool = house.layout.street_ready(house)
	treasury.text = "Unlimited" if house.creative else money(house.cash)
	var occupants := 0
	for unit: int in house.units_in_use(): occupants += house.occupancy[unit]
	population.text = str(occupants)
	var minute: int = floori(display_minute()) % 1440
	var date_number: int = house.day + int(not planning and house.clock_minute >= 1440)
	site_label.text = Sites.title(house.site_id)
	calendar.text = "%02d:%02d   %s · %s · Day %d" % [minute/60,minute%60,Sites.weekday(date_number),Sites.season(date_number),date_number]
	calendar.tooltip_text = "Day %d · %s" % [date_number,house.activity()]
	unit_name.text = "%s   ·   %s" % [kind,house.layout.address(selected)] if has_lobby else "Vacant lot"
	var info: String = house.findings[selected]
	var fitting: bool = house.opening_tomorrow.has(selected)
	var program: Dictionary = hall_program.refresh(house,selected if selected_basement.y >= 0 and not fitting else -1)
	if fitting:
		info = "Fitting out · Opens Day %d\nService starts with the next operating day." % (house.day+1)
	elif kind in ["Office","Apartment","Hotel"]:
		var daily_rate := roundi(House.ROOMS[kind][2] * House.RATE[house.rent[selected]])
		info = "%d / %d occupied   ·   %d%% satisfied\n$%d per tenant per day\n%s" % [house.occupancy[selected],House.ROOMS[kind][1],house.satisfaction[selected],daily_rate,info]
		if kind == "Hotel": info += "\n"+house.hotel_status(selected)
	elif kind == "Condo": info = house.condos.status(house,selected)
	elif not has_lobby: info = "Drag along the street grid to place your lobby. Its width and position are yours to choose."
	elif kind == "Empty": info = "Open floor. Use Tenants on the build shelf to place a room."
	elif kind == "Lobby": info = "Street entrance and transit interchange."
	elif kind == "Music Hall" and not program.is_empty():
		info = "%d seats · %s admission\nDoors %02d:%02d · closes %02d:%02d" % [program.capacity,money(program.ticket_price),House.Venues.DOORS/60,House.Venues.DOORS%60,House.Venues.ENCORE_END/60,House.Venues.ENCORE_END%60]
	elif kind == "Shop": info = house.venue_status(selected)
	var utilities = house.utilities
	var power: String = utilities.unit_status(house,selected)
	if not power.is_empty(): info += "\n"+power
	unit_data.text = info
	tenant_query.refresh(house,selected)
	city_review.refresh(house,selected if selected_basement.y>=0 else -1)
	if inspector_tabs.current_tab==2: city_desk.refresh(house,-1)
	fit_out_options.visible = planning and kind == "Empty"
	update_maintenance(planning)
	for key: String in room_buttons:
		room_buttons[key].text = key if house.creative else "%s  $%d" % [key,House.ROOMS[key][0]]
		var col: int = house.layout.column_of(selected)
		var tiles: int = 4 if selected < Plan.ORIGINAL else Plan.WIDTH[key]
		room_buttons[key].disabled = not planning or selected == 0 or kind != "Empty" or not house.layout.available(house,level,col,col+tiles) or not house.can_afford(House.ROOMS[key][0]) or not house.can_build_kind(key)
		room_buttons[key].tooltip_text = "" if house.can_build_kind(key) else "Unlocked at rating %d" % house.room_unlock_rating(key)
	var condo := kind == "Condo"
	var owned: bool = condo and house.condos.owned(selected)
	rent_caption.text = "Asking price" if condo else "Rent"
	rent_caption.get_parent().visible = kind != "Music Hall"
	for band in House.PRICES.size():
		var item: String = House.PRICES[band]
		if condo: item += "  "+money(house.condos.ASKING[band])
		if price.get_item_text(band) != item: price.set_item_text(band,item)
	price.disabled = not planning or owned or kind not in ["Office","Apartment","Hotel","Condo"]
	price.tooltip_text = "The household owns this home." if owned else ("A buyer must afford the price and complete the viewing trip." if condo else "")
	price.select(house.rent[selected])
	clear_button.text = "Clear selected bay" if house.creative else "Clear selected bay  $150"
	clear_button.disabled = not planning or owned or selected == 0 or kind == "Empty" or not house.can_afford(150)
	clear_button.tooltip_text = "Buy back the home before removing it." if owned else ""
	buyback_button.visible = owned
	property_terms.visible = condo and not fitting
	property_traveler_button.visible = condo and not fitting
	if condo:
		property_traveler_button.text = "Inspect condo owner" if owned else "Inspect homebuyer"
		property_traveler_button.disabled = planning or (not owned and not house.condos.viewing_by_unit.has(selected))
		if owned:
			property_terms.text = "%s daily dues less %s condo upkeep leaves %s per day before shared costs." % [
				money(house.condos.DUES),money(house.condos.ROOM[3]),money(house.condos.DUES-house.condos.ROOM[3])]
		else:
			property_terms.text = "This asking price needs a service score of %d/100. The buyer must tour the home and return to the lobby." % house.condos.REQUIRED_SCORE[house.rent[selected]]
			if not planning and house.condos.viewing_by_unit.has(selected):
				var visit: Dictionary = house.condos.viewing_by_unit[selected]
				property_terms.text += "\nTrip legs completed  %d / 2\nLift wait on completed legs  %d s" % [visit.legs,visit.wait]
	if owned:
		var amount: int = house.condos.buyback_cost(selected)
		buyback_button.text = "Buy back home  "+money(amount)+"…"
		buyback_button.disabled = not planning or not house.can_afford(amount)
		buyback_button.tooltip_text = "Pay the household 110% of the closing price to relist or clear this home."
	update_bank_controls(level,planning)
	stairs_button.text = "Stairs connected below" if level > 0 and house.stairs[level-1] else ("Connect stairs below" if house.creative else "Connect stairs below  $450")
	stairs_button.disabled = not planning or level == 0 or house.stairs[level-1] or not house.can_afford(450)
	deck_button.text = "Build next floor" if house.creative else "Build next floor  "+money(house.next_floor_price())
	deck_button.disabled = not planning or not has_lobby or house.floors_built >= house.floor_limit() or not house.can_afford(house.next_floor_price())
	var quote: int = house.copy_floor_price(level)
	copy_button.text = "Copy selected floor" if house.creative or quote < 0 else "Copy selected floor  $%d" % quote
	copy_button.disabled = not planning or quote < 0 or not house.can_afford(quote)
	var transport = house.transport
	escalator_button.text = transport.escalator_text(level)
	if house.creative: escalator_button.text = escalator_button.text.get_slice("  $",0)
	escalator_button.disabled = not transport.can_edit_escalator(house,level)
	express_button.text = transport.action_text(level)
	if house.creative: express_button.text = express_button.text.get_slice("  $",0)
	express_button.disabled = not planning or not transport.can_edit(house,level)
	if planning:
		board.watched_person = -1
		stop_following()
	traveler_button.disabled = planning or ((not house.cohort_started or house.trips.is_empty()) and board.visible_people.is_empty())
	track_button.disabled = planning or board.watched_person < 0
	traveler_details.text = Journey.describe(house,board.watched_person)
	var operations = house.operations
	crew_label.text = "%d housekeepers   ·   $%d each per hotel day" % [operations.crew,operations.WAGE]
	crew_down.disabled = not planning or operations.crew <= 0
	crew_up.disabled = not planning or operations.crew >= 4
	power_label.text = utilities.status(house)
	power_button.text = "Expand electrical service" if house.creative else "Expand electrical service  $2,400"
	power_button.disabled = not utilities.can_upgrade(house)
	grade.text = house.rating_text()
	if inspector_tabs.current_tab == 3: update_accounts()
	open_button.text = "Open day" if planning else ("Resume" if paused and skip_phase < 0 else "Pause")
	open_button.disabled = not has_lobby
	next_button.disabled = planning or skip_phase >= 0
	speed_button.text = "%d×" % speed
	if not planning:
		var state_text: String = "Advancing to next period" if skip_phase >= 0 else ("Paused" if paused else house.activity())
		if Time.get_ticks_msec() < status_until: state_text = note
		status_line.text = "   %s    ·    %d waiting    ·    %d riding    ·    %d trips complete" % [state_text,house.sim.counts[house.sim.QUEUED],house.sim.counts[house.sim.RIDING],house.sim.counts[house.sim.DONE]]
	else:
		status_line.text = "   "+(house.summary if note.is_empty() else note)
	var underground := selected_basement.y < 0
	bay_actions.visible = not underground
	basement_panel.visible = underground
	if underground:
		var depth := -selected_basement.y
		var column := selected_basement.x
		var facility: Dictionary = house.substructure.facility_at(depth,column)
		var title := "Excavated floor" if house.substructure.covers(depth,column,column+1) else "Unexcavated ground"
		if not facility.is_empty(): title = facility.kind
		unit_name.text = "%s · B%d" % [title,depth]
		var left: int = facility.get("column",column)
		var width: int = facility.get("width",1)
		unit_data.text = "Lot %d" % (left-Plan.WEST+1) if width == 1 else "Lots %d–%d · %d tiles" % [left-Plan.WEST+1,left-Plan.WEST+width,width]
		basement_panel.refresh(house,selected_basement)
	elif inspector_tabs.current_tab == 1 and house.concourse.by_person.has(board.watched_person):
		var trip: Dictionary = house.concourse.person(house,board.watched_person)
		unit_name.text = "%s %03d" % [house.person_role(board.watched_person),board.watched_person+1]
		unit_data.text = "B%d · %s\nDestination  %s" % [-int(trip.facility_floor),trip.kind,Journey.unit_name(house,trip.destination)]
	if is_instance_valid(construction):
		construction.refresh()
		update_plan_details(construction.panel.visible,construction.preview)
	request_dock_size()

func update_maintenance(planning: bool):
	var maintenance = house.maintenance
	var state: String = maintenance.state(selected)
	work_order_panel.visible = not state.is_empty()
	if work_order_panel.visible:
		work_order_label.text = maintenance.status(house,selected)
		inspect_technician_button.disabled = planning or maintenance.technician_for(selected)<0
		inspect_technician_button.tooltip_text = "Follow the technician assigned to this bay" if not inspect_technician_button.disabled else "A technician can be inspected once assigned during an operating day"
	if inspector_tabs.current_tab != 2: return
	var count: int = maintenance.crew
	var staff := "1 technician" if count==1 else "%d technicians" % count
	maintenance_status.text = "Repair crew   ·   %s\n%s each per day   ·   %s payroll\n%s" % [
		staff,money(maintenance.WAGE),money(count*maintenance.WAGE),maintenance.summary(house)]
	technician_down.disabled = not planning or count<=0
	technician_up.disabled = not planning or count>=maintenance.MAX_CREW
	work_order_row.visible = not maintenance.orders.is_empty()
	if listed_work_orders == maintenance.orders: return
	var previous := work_order_picker.get_selected_id()
	listed_work_orders = maintenance.orders.duplicate()
	work_order_picker.clear()
	for unit: int in maintenance.ordered_units():
		work_order_picker.add_item("%s   %s" % [house.layout.address(unit),house.rooms[unit]],unit)
	if listed_work_orders.has(previous): work_order_picker.select(work_order_picker.get_item_index(previous))

func update_bank_controls(level: int, planning: bool):
	var transport = house.transport
	var columns := PackedInt32Array([Plan.DEFAULT_COLUMN])
	for bank: Dictionary in transport.extra_banks: columns.append(bank.column)
	if transport.built(): columns.append(LiftDiagram.EXPRESS)
	if columns != bank_columns:
		bank_columns = columns
		bank_picker.clear()
		bank_picker.add_item("Street lift",0)
		for item in range(1,columns.size()):
			if columns[item] == LiftDiagram.EXPRESS: bank_picker.add_item("Express lift",LiftDiagram.EXPRESS)
			else: bank_picker.add_item("Lift bank · lot %d" % (columns[item]-Plan.WEST+1),item)
	var item := bank_columns.find(selected_bank_column)
	if item < 0:
		item = 0
		selected_bank_column = Plan.DEFAULT_COLUMN
	bank_picker.select(item)
	bank_picker.visible = columns.size()>1
	var express := selected_bank_column == LiftDiagram.EXPRESS
	bank_schedule_row.visible = item>0 and not express
	bank_access_row.visible = bank_schedule_row.visible
	car_button.visible = not express
	express_button.visible = item == 0
	diagram_button.disabled = not house.layout.lift_installed and columns.size()==1
	var stop_open: bool = house.stops[level]
	var cars: int = house.cars if house.layout.lift_installed else 0
	var extra_info := ""
	if item == 0:
		stop_button.disabled = not house.can_toggle_stop(level)
		car_button.disabled = not planning or not house.layout.lift_installed or cars >= 3 or not house.can_afford(2700)
	elif express:
		cars = 1
		stop_open = transport.express_stops[level]
		stop_button.disabled = not transport.can_edit(house,level)
		extra_info = "\nExpress service reaches F%d." % (transport.express_stops.rfind(true)+1)
	else:
		var index := item-1
		var bank: Dictionary = transport.extra_banks[index]
		cars = bank.cars
		stop_open = bank.stops[level]
		bank_schedule.select(bank.schedule)
		bank_schedule.tooltip_text = transport.hours_label(bank)
		bank_schedule.disabled = not planning
		bank_access.select(bank.get("access",0))
		bank_access.disabled = not planning
		var served := level>=int(bank.bottom) and level<=int(bank.top)
		stop_button.disabled = not planning or not served or not (stop_open or house.can_afford(transport.STOP_COST))
		car_button.disabled = not planning or cars >= transport.MAX_BANK_CARS or not house.can_afford(transport.BANK_CAR_COST)
		var shift := "On shift" if transport.bank_active(index,house.clock_minute) else "Off shift"
		extra_info = "\nF%d–F%d · %s · %s/day" % [int(bank.bottom)+1,int(bank.top)+1,shift,money(cars*transport.car_daily_cost(bank))]
	var public_stops := int(house.layout.lift_installed and house.stops[level])+int(transport.express_stops[level])
	var crew_stops := 0
	for i in transport.extra_banks.size():
		var other: Dictionary = transport.extra_banks[i]
		if other.stops[level] and transport.bank_active(i,house.clock_minute):
			if other.get("access",0)==0: public_stops += 1
			else: crew_stops += 1
	service.text = "F%02d  ·  %d %s" % [level+1,cars,"car" if cars==1 else "cars"]
	if stop_open:
		if public_stops>=2: service.text += "  ·  Transfer floor"
		elif public_stops+crew_stops>=2: service.text += "  ·  Staff transfer"
	service.text += extra_info
	stop_button.text = "Close lift stop" if stop_open else ("Open lift stop" if house.creative else "Open lift stop  $250")
	car_button.text = "Add a lift car" if house.creative else "Add a lift car  $2,700"

func open_lift_diagram():
	construction.close_palette()
	lift_diagram.present(house,Plan.floor_of(selected),selected_bank_column)

func show_bank_floor(f: int, bank_column: int):
	selected_bank_column = bank_column
	var x := Plan.world_x(bank_column)
	if bank_column == Plan.DEFAULT_COLUMN: x = house.layout.lift_x()
	elif bank_column == LiftDiagram.EXPRESS: x = house.layout.express_x()
	var col := clampi(floori(x/Plan.TILE),house.layout.left[f],house.layout.right[f]-1)
	var unit: int = house.layout.select_at(house,f,col)
	if unit>=0: pick(unit)
	inspector_tabs.current_tab = 1
	board.goal_focus = Vector2(x,(f+.5)*board.H)
	board.goal_span = 16.0

func inspect_bank_at(point: Vector2) -> bool:
	var origin := board.camera.project_ray_origin(point)
	var ray := board.camera.project_ray_normal(point)
	var face := -1.17 if board.light_detail else 3.24
	var at := origin+ray*((face-origin.z)/ray.z)
	var f := floori(at.y/board.H)
	if f < 0 or f >= house.floors_built: return false
	var col := floori(at.x/Plan.TILE)
	var index: int = house.transport.extra_at(col)
	var key: int
	if index >= 0:
		var bank: Dictionary = house.transport.extra_banks[index]
		if f < bank.bottom or f > bank.top or absf(at.x-Plan.world_x(col)) > .72+.52*(int(bank.cars)-1): return false
		key = col
	elif house.layout.lift_installed and f <= house.layout.lift_top and absf(at.x-house.layout.lift_x()) <= 1.45:
		key = Plan.DEFAULT_COLUMN
	elif f <= house.transport.express_stops.rfind(true) and absf(at.x-house.layout.express_x()) <= .75:
		key = LiftDiagram.EXPRESS
	else: return false
	var unit: int = house.layout.select_at(house,f,clampi(col,house.layout.left[f],house.layout.right[f]-1))
	if unit < 0: return false
	selected_bank_column = key
	board.watched_person = -1
	inspector_tabs.current_tab = 1
	pick(unit)
	return true

func choose_bank(item: int):
	if item >= 0 and item < bank_columns.size():
		selected_bank_column = bank_columns[item]
		refresh()

func change_bank_schedule(period: int):
	var index: int = house.transport.extra_at(selected_bank_column)
	if index >= 0 and house.transport.set_bank_schedule(house,index,period):
		note = "Lift bank at lot %d now runs %s." % [selected_bank_column-Plan.WEST+1,house.transport.hours_label(house.transport.extra_banks[index])]
		sound.feedback(&"confirm")
		board.rebuild()
		if period == 3: open_lift_diagram()
	refresh()

func change_bank_access(access: int):
	var index: int = house.transport.extra_at(selected_bank_column)
	if index >= 0 and house.transport.set_bank_access(house,index,access):
		note = "Lift bank at lot %d now carries %s." % [selected_bank_column-Plan.WEST+1,"all riders" if access==0 else "housekeepers and repair technicians"]
		sound.feedback(&"confirm")
		board.rebuild()
	refresh()

func update_plan_details(active: bool, q: Dictionary):
	if not is_instance_valid(estimate): return
	var has_lobby: bool = house.layout.street_ready(house)
	desk.scenario_strip.visible = not has_lobby and (not is_instance_valid(overview) or not overview.is_open())
	estimate.add_theme_color_override("font_color",ui.MINT)
	if not active:
		estimate.text = "Inspect" if house.phase < 0 else "Operations"
		estimate_note.text = "Click a room, lift or traveler to inspect."
		return
	if q.is_empty():
		estimate.text = construction.tool
		if construction.tool.is_empty():
			estimate.text = construction.group
			estimate_note.text = construction.hint.text
		elif Plan.WIDTH.has(construction.tool):
			estimate_note.text = "%d tiles  ·  %s per unit  ·  Supported floor is included in the placement quote." % [Plan.WIDTH[construction.tool],money(house.ROOMS[construction.tool][0])]
		else:
			estimate_note.text = construction.tool_hint(construction.tool)
		return
	estimate.text = construction.caption(q)
	var pieces := PackedStringArray()
	if not q.ok:
		estimate.add_theme_color_override("font_color",construction.BAD)
		pieces.append(q.reason)
	if q.tool in construction.GROUPS["Underground"]:
		if q.get("excavation_tiles",0) > 0:
			pieces.append("Dig %d × %s" % [q.excavation_tiles,money(house.substructure.excavation_price(-q.floor))])
		if q.get("opening_cost",0) > 0: pieces.append("Open level "+money(q.opening_cost))
		if q.get("facility_cost",0) > 0: pieces.append("Facilities "+money(q.facility_cost))
		if q.get("action","") in ["open","close"]: pieces.append("Reopen passage" if q.action == "open" else "Close passage")
		var daily: int = q.get("daily_change",0)
		if daily != 0: pieces.append("Upkeep %s%s/day" % ["+" if daily>0 else "",money(daily)])
	if q.tool == "Lobby" and q.get("lobby_cost",0) > 0:
		pieces.append("Entrance "+money(q.lobby_cost))
		pieces.append("Floor %d × %s" % [q.get("deck_tiles",0),money(Plan.FLOOR_COST)])
	if Plan.WIDTH.has(q.tool):
		pieces.append("%d tiles" % (q.right-q.left))
		if q.get("tenant_cost",0) > 0: pieces.append("Rooms "+money(q.tenant_cost))
		if q.get("deck_tiles",0) > 0:
			pieces.append("Floor %d × %s" % [q.deck_tiles,money(Plan.FLOOR_COST)])
		if q.get("storey_cost",0) > 0: pieces.append("New storey "+money(q.storey_cost))
		if q.ok and house.phase >= 0: pieces.append("Opens Day %d" % (house.day+1))
	if q.ok or q.cost > 0:
		pieces.append("Creative budget" if house.creative else "Total "+money(q.cost))
		if q.ok and q.cost > 0 and not house.creative: pieces.append("After "+money(house.cash-q.cost))
	estimate_note.text = "  ·  ".join(pieces)

func money(value: int) -> String:
	return House.money(value)

func update_accounts():
	var receipt: Dictionary = house.receipt
	event_label.text = Sites.calendar_note(house.site_id,house.day)
	statement_title.text = "Operating statement" if receipt.is_empty() else "Operating statement   ·   Day %d" % receipt.day
	statement_names.text = ""
	statement_values.text = ""
	statement_note.text = "The first statement posts when the operating day closes."
	if not receipt.is_empty():
		var hotel: int = receipt.get("hotel_income",0)
		var shops: int = receipt.get("retail_sales",0)
		var halls: int = receipt.get("ticket_sales",0)
		var parking: int = receipt.get("parking_fees",0)
		var rail: int = receipt.get("rail_receipts",0)
		var concourse_upkeep: int = receipt.get("concourse_upkeep",0)
		var wages: int = receipt.get("housekeeping",0)
		var repair_wages: int = receipt.get("repair_wages",0)
		var power: int = receipt.get("utility_upkeep",0)
		var interest: int = receipt.get("interest",0)
		var names := PackedStringArray()
		var amounts := PackedStringArray()
		if receipt.has("office_rent") and receipt.has("apartment_rent"):
			names.append_array(["Office rent","Apartment rent"])
			amounts.append_array([money(receipt.office_rent),money(receipt.apartment_rent)])
		else:
			names.append("Tenant rents")
			amounts.append(money(receipt.rents-hotel))
		names.append_array(["Hotel stays","Café sales","Shop sales","Concert tickets"])
		amounts.append_array([money(hotel),money(receipt.sales-shops-halls-parking-rail),money(shops),money(halls)])
		if concourse_upkeep > 0 or parking > 0 or rail > 0:
			names.append_array(["Parking fees","Rail receipts","Underground upkeep"])
			amounts.append_array([money(parking),money(rail),money(-concourse_upkeep)])
		if receipt.has("civic_grant"):
			names.append("City inspection grant")
			amounts.append(money(int(receipt.civic_grant)))
		var condo_upkeep: int = receipt.get("condo_upkeep",0)
		if receipt.has("condo_closings"):
			names.append_array(["Condo closings","Owner dues","Condo upkeep"])
			amounts.append_array([money(receipt.condo_sales),money(receipt.condo_dues),money(-condo_upkeep)])
		if receipt.has("repair_wages"):
			names.append("Repair crew wages")
			amounts.append(money(-repair_wages))
		names.append_array(["Building & transport","Housekeeping","Electrical service","Interest","Net income"])
		for amount: int in [-(receipt.upkeep-wages-power-interest-condo_upkeep-repair_wages-concourse_upkeep),-wages,-power,-interest,receipt.net]:
			amounts.append(money(amount))
		statement_names.text = "\n".join(names)
		statement_values.text = "\n".join(amounts)
		var lost: int = receipt.get("utility_lost_sales",0)
		var notes := PackedStringArray()
		if receipt.get("service_construction",0) > 0:
			notes.append("Construction paid during service  %s." % money(receipt.service_construction))
		if receipt.has("civic_grant"):
			var visit: Dictionary = house.civic.status(house)
			if visit.last_day==receipt.day and not str(visit.last_reason).is_empty():
				notes.append("City inspection · "+str(visit.last_reason))
		if receipt.get("concourse_arrivals",0) > 0 or concourse_upkeep > 0:
			notes.append("Underground entries %d · upstairs visits %d · round trips %d · missed %d." % [receipt.get("concourse_arrivals",0),receipt.get("concourse_visits",0),receipt.get("concourse_returns",0),receipt.get("concourse_missed",0)])
		if lost: notes.append("Peak power cuts reduced income by %s." % money(lost))
		if receipt.has("repair_lost_income"):
			notes.append("Mechanical faults reduced tenant income by %s. Work orders closed  %d   ·   Open at dawn  %d." % [
				money(receipt.repair_lost_income),receipt.repairs_completed,receipt.repair_backlog])
			if receipt.repair_misses>0: notes.append("Unreachable repair visits  %d" % receipt.repair_misses)
		statement_note.text = "\n".join(notes)
	if house.phase >= 0 and house.service_build_spend > 0:
		var paid := "Construction paid today  %s." % money(house.service_build_spend)
		statement_note.text = paid if statement_note.text.is_empty() else statement_note.text+"\n"+paid
	statement_note.visible = not statement_note.text.is_empty()
	credit_label.visible = not house.creative
	credit_actions.visible = not house.creative
	if not house.creative:
		var credit = house.credit
		credit_label.text = "Credit   %s / %s drawn\n%s interest per day" % [money(credit.principal),money(house.rating*credit.LIMIT_PER_STAR),money(credit.interest())]
		draw_button.disabled = not credit.can_draw(house)
		repay_button.disabled = not credit.can_repay(house)

func changed(ok: bool, message: String, cue: StringName = &"confirm"):
	note = message if ok else "This change is unavailable for the selected bay."
	sound.feedback(cue if ok else &"reject",Vector2(board.cursor.position.x,(Plan.floor_of(selected)+0.5)*board.H))
	if ok: board.rebuild()
	refresh()

func build_room(kind: String):
	changed(house.build_unit(selected,kind),kind+" opened.",&"build")

func clear_room():
	changed(house.demolish(selected),"Bay cleared.",&"remove")

func change_rent(index: int):
	if house.set_rent(selected,index):
		if house.rooms[selected] == "Condo":
			note = "Asking price set to "+money(house.condos.asking(house,selected))+"."
		else: note = "Rate set to "+House.PRICES[index].to_lower()+"."
	refresh()

func reset_buyback():
	buyback_unit = -1
	buyback_house = null

func request_buyback():
	if house.phase >= 0 or not house.condos.owned(selected): return
	var amount: int = house.condos.buyback_cost(selected)
	if not house.can_afford(amount): return
	buyback_unit = selected
	buyback_house = house
	var cost_text := "The buyback costs "+money(amount)+"." if not house.creative else "The creative budget covers "+money(amount)+"."
	buyback_dialog.dialog_text = "%s\n%s\nThe household moves out and the condo goes back on sale." % [house.layout.address(selected),cost_text]
	buyback_dialog.popup_centered(Vector2i(470,185))

func confirm_buyback():
	var unit := buyback_unit
	var same_house: bool = house == buyback_house
	reset_buyback()
	if not same_house or house.phase >= 0 or unit != selected or not house.condos.owned(unit): return
	var amount: int = house.condos.buyback_cost(unit)
	changed(house.condos.buyback(house,unit),"Home bought back for "+money(amount)+". Ready to relist or clear.")

func change_stop():
	if selected_bank_column == LiftDiagram.EXPRESS:
		edit_express()
		return
	var level := Plan.floor_of(selected)
	var bank: int = house.transport.extra_at(selected_bank_column)
	var ok: bool = house.transport.toggle_bank_stop(house,bank,level) if bank>=0 else house.toggle_stop(level)
	changed(ok,"Lift service updated on floor %d." % (level+1))

func build_stairs():
	changed(house.add_stair(Plan.floor_of(selected)),"Stairs connected to the floor below.",&"build")

func edit_escalator():
	changed(house.transport.edit_escalator(house,Plan.floor_of(selected)),"Escalator connection updated.")

func buy_car():
	var bank: int = house.transport.extra_at(selected_bank_column)
	var ok: bool = house.transport.add_bank_car(house,bank) if bank>=0 else house.add_car()
	changed(ok,"Lift car ready for the next rush.",&"build")

func edit_express():
	changed(house.transport.edit(house,Plan.floor_of(selected)),"Express service updated.")

func change_crew(change: int):
	changed(house.set_housekeeping(house.operations.crew+change),"Housekeeping crew updated.")

func upgrade_power():
	if house.utilities.upgrade(house):
		note = "Electrical capacity increased by 100 kW."
		refresh()

func draw_credit():
	if house.credit.draw(house):
		note = "Drew $10,000 from the credit line."
		refresh()

func repay_credit():
	if house.credit.repay(house):
		note = "Repaid $10,000 of loan principal."
		refresh()

func buy_floor():
	if house.add_floor():
		var f: int = house.floors_built-1
		selected = house.layout.select_at(house,f,house.layout.left[f])
		board.highlight(selected)
		changed(true,"Floor added. Choose a room and connect its transport.",&"build")
		sync_floor_picker()
		focus_camera()

func copy_floor():
	if house.copy_floor(Plan.floor_of(selected)):
		selected = house.layout.select_at(house,house.floors_built-1,house.layout.column_of(selected))
		board.highlight(selected)
		changed(true,"Floor copied with its rooms, rent settings and lift stop.",&"build")
		sync_floor_picker()
		focus_camera()

func start():
	if house.start_day():
		construction.reset()
		board.watched_person = -1
		note = ""
		debt = 0
		paused = false
		skip_phase = -1
		draw_scene()
		refresh()

func clock_action():
	if house.phase < 0:
		start()
	elif skip_phase >= 0:
		skip_phase = -1
		paused = true
		refresh()
	else:
		paused = not paused
		if not paused: status_until = 0
		refresh()

func set_speed(multiplier: int):
	if multiplier in SPEEDS:
		speed = multiplier
		refresh()

func change_speed():
	set_speed(SPEEDS[(SPEEDS.find(speed)+1)%SPEEDS.size()])

func next_period():
	if house.phase < 0 or skip_phase >= 0: return
	if house.phase == 4:
		skip_phase = SKIP_TO_NIGHT if house.clock_minute < NIGHTFALL else SKIP_TO_DAWN
		if house.venues.has_show:
			if house.night_stage == 0 and not house.cohort_started:
				skip_phase = SKIP_TO_DOORS
			elif house.night_stage == 0 or (house.night_stage == 1 and not house.cohort_started):
				skip_phase = SKIP_TO_EXIT
	else:
		skip_phase = house.phase+int(house.cohort_started)
	debt = 0
	refresh()

func advance_to_period():
	var started_at := Time.get_ticks_usec()
	while house.phase >= 0 and Time.get_ticks_usec()-started_at < 6000:
		house.tick()
		motion_time += 1.0/TICKS_PER_SECOND
		var reached: bool = house.phase == skip_phase and (house.cohort_started or house.phase == 4)
		if skip_phase == SKIP_TO_DOORS: reached = house.night_stage > 0 or house.cohort_started
		if skip_phase == SKIP_TO_EXIT: reached = house.night_stage == 2 or (house.night_stage == 1 and house.cohort_started)
		if reached or house.phase > skip_phase or (skip_phase == SKIP_TO_NIGHT and house.clock_minute >= NIGHTFALL):
			skip_phase = -1
			break
	if house.phase < 0:
		skip_phase = -1
		paused = false
	refresh()

func display_minute() -> float:
	if house.phase < 0: return float(house.clock_minute)
	return minf(House.NEXT_DAWN,house.clock_minute+clampf(debt,0,1)*2)

func draw_scene():
	board.lighting.update_time(display_minute())
	board.redraw_traffic(clampf(debt,0,1),motion_time)

func fit_camera():
	board.fit_tower()

func focus_camera():
	if selected_basement.y < 0:
		stop_following()
		board.goal_span = 13.0
		board.goal_focus = Vector2(Plan.world_x(selected_basement.x),(selected_basement.y+.5)*board.H)
	else: board.focus_bay()

func current_level() -> int:
	return selected_basement.y if selected_basement.y < 0 else Plan.floor_of(selected)

func sync_floor_picker():
	floor_picker.max_value = house.floors_built
	var level := current_level()
	floor_picker.set_value_no_signal(level if level < 0 else level+1)

func focus_floor():
	var address := floor_picker.value
	if address == 0:
		note = "Enter a floor from B%d to F%d." % [house.substructure.DEPTHS,house.floors_built]
		status_until = Time.get_ticks_msec()+3000
		sync_floor_picker()
		refresh()
	else: select_floor(address if address < 0 else address-1)
	floor_picker.get_line_edit().release_focus()

func select_floor(floor_index: int):
	if not house.layout.street_ready(house): return
	var f := clampi(floor_index,-house.substructure.DEPTHS,house.floors_built-1)
	if f < 0:
		var col: int = selected_basement.x if selected_basement.y < 0 else house.layout.column_of(selected)
		if house.substructure.left[-f] < house.substructure.right[-f]:
			col = clampi(col,house.substructure.left[-f],house.substructure.right[-f]-1)
		inspect_basement(f,col)
	else:
		var from: int = selected_basement.x if selected_basement.y < 0 else house.layout.column_of(selected)
		var col := clampi(from,house.layout.left[f],house.layout.right[f]-1)
		pick(house.layout.select_at(house,f,col))
	focus_camera()

func button_zoom(factor: float):
	var canvas := get_viewport().get_visible_rect().size
	board.zoom_at(canvas*Vector2(0.5-board.view_bias,0.5),factor)

func resize_camera():
	if is_instance_valid(board): board.apply_camera()
	if is_instance_valid(dock): request_dock_size()

func slot_file() -> String:
	return save_directory.path_join("tower-%s.json" % ("a" if slot.selected == 0 else "b"))

func saved_view() -> Dictionary:
	return {"unit":selected,"basement_floor":selected_basement.y,"basement_column":selected_basement.x,"bank":selected_bank_column,"person":board.watched_person,"tab":inspector_tabs.current_tab,
		"inspector":dock.visible,"map_mode":overview.get_mode(),"map_open":overview.is_open(),"follow":followed_person,
		"x":board.focus.x,"y":board.focus.y,"span":board.span,"speed":speed,"motion":motion_time,"subtick":debt}

func view_number(view: Dictionary, key: String, fallback: float) -> float:
	var value = view.get(key,fallback)
	return float(value) if (value is int or value is float) and is_finite(value) else fallback

func resume_view(view: Dictionary):
	var unit := int(view_number(view,"unit",selected))
	if unit>=0 and unit<house.rooms.size() and Plan.floor_of(unit)<house.floors_built:
		var f := Plan.floor_of(unit)
		var col: int = house.layout.column_of(unit)
		if house.layout.covers(f,col,col+1): pick(house.layout.select_at(house,f,col))
	var b := int(view_number(view,"basement_floor",0))
	var c := int(view_number(view,"basement_column",0))
	if b < 0 and b >= -house.substructure.DEPTHS and c >= Plan.WEST and c < Plan.EAST:
		select_basement(b,c,false)
	var bank := int(view_number(view,"bank",Plan.DEFAULT_COLUMN))
	if house.transport.extra_at(bank)>=0 or (bank==LiftDiagram.EXPRESS and house.transport.built()): selected_bank_column = bank
	var person := int(view_number(view,"person",-1))
	board.watched_person = person if house.phase>=0 and person>=0 and person<house.home.size() else -1
	var choice := int(view_number(view,"speed",1))
	speed = choice if choice in SPEEDS else 1
	inspector_tabs.current_tab = clampi(int(view_number(view,"tab",0)),0,inspector_tabs.get_tab_count()-1)
	if inspector_tabs.current_tab == 1 and board.watched_person >= 0:
		inspector_tabs.get_tab_control(1).call_deferred("ensure_control_visible",traveler_details)
	var lowest: float = -(house.substructure.DEPTHS+0.25)*board.H if view.has("basement_floor") or house.substructure.deepest() > 0 else -2.0
	board.focus = Vector2(clampf(view_number(view,"x",board.focus.x),Plan.WEST*Plan.TILE,Plan.EAST*Plan.TILE),
		clampf(view_number(view,"y",board.focus.y),lowest,house.floors_built*board.H+6))
	board.span = clampf(view_number(view,"span",board.span),7.5,maxf((Plan.EAST-Plan.WEST)*Plan.TILE,house.floors_built*board.H*1.42+12))
	board.goal_focus = board.focus
	board.goal_span = board.span
	set_inspector_visible(view.get("inspector",house.layout.street_ready(house)) == true)
	var tracked := int(view_number(view,"follow",-1))
	if dock.visible and tracked >= 0 and tracked == board.watched_person:
		followed_person = tracked
		track_button.text = "Release camera"
	overview.set_mode(int(view_number(view,"map_mode",0)))
	if view.get("map_open",false) == true: overview.toggle_map()
	if house.phase>=0:
		debt = clampf(view_number(view,"subtick",0),0,.999999)
		motion_time = clampf(view_number(view,"motion",float(house.elapsed_ticks)/TICKS_PER_SECOND),0,100000)
	draw_scene()

func save_tower():
	var label := slot.get_item_text(slot.selected)
	var minute: int = posmod(house.clock_minute,1440)
	note = "Saved day %d at %02d:%02d in %s." % [house.day,minute/60,minute%60,label] if Saves.write_slot(house,slot_file(),saved_view()) else "Could not save this tower."
	status_until = Time.get_ticks_msec()+4500
	refresh()

func load_tower():
	var saved = Saves.load_slot(slot_file())
	if saved == null:
		note = "This slot has no readable Station House save."
	else:
		construction.reset()
		replace_house(saved,true)
		paused = house.phase>=0
		resume_view(saved.get_meta(&"saved_view",{}))
		if not house.layout.street_ready(house): construction.choose("Lobby")
		note = "Loaded day %d from %s." % [house.day,slot.get_item_text(slot.selected)]
		if paused: note += " Press Resume to continue."
	status_until = Time.get_ticks_msec()+4500
	refresh()

func open_folder():
	var path := ProjectSettings.globalize_path(save_directory)
	if DirAccess.make_dir_recursive_absolute(path) == OK: OS.shell_open(path)

func _process(delta: float):
	if verification or not is_instance_valid(board) or photo_count >= 0: return
	if status_until>0 and Time.get_ticks_msec()>=status_until:
		status_until = 0
		refresh()
	var modal_open: bool = site_picker.visible or lift_diagram.visible or settings.visible or buyback_dialog.visible
	if not modal_open and not get_viewport().gui_get_focus_owner() is LineEdit:
		var direction := Vector2(
			int(Input.is_physical_key_pressed(KEY_D) or Input.is_key_pressed(KEY_RIGHT)) - int(Input.is_physical_key_pressed(KEY_A) or Input.is_key_pressed(KEY_LEFT)),
			int(Input.is_physical_key_pressed(KEY_W) or Input.is_key_pressed(KEY_UP)) - int(Input.is_physical_key_pressed(KEY_S) or Input.is_key_pressed(KEY_DOWN)))
		if direction != Vector2.ZERO:
			stop_following()
			board.goal_focus += direction.normalized()*board.goal_span*minf(delta,0.1)*0.75
	var was_moving: bool = board.focus.distance_squared_to(board.goal_focus)>.000001 or absf(board.span-board.goal_span)>.0001
	if not construction.dragging: board.camera_step(delta if settings.smooth_camera else 2.0)
	if was_moving and not construction.tool.is_empty(): construction.hover(construction.pointer)
	if modal_open:
		sound.follow(house,board,delta,true,false)
		return
	var operating_day: int = house.day
	var skipping := skip_phase >= 0
	if skip_phase >= 0:
		advance_to_period()
	elif house.phase >= 0 and not paused:
		debt += delta*speed*TICKS_PER_SECOND
		motion_time += delta*speed
		var advanced := false
		while debt >= 1 and house.phase >= 0:
			house.tick()
			debt -= 1
			advanced = true
		if house.phase < 0: debt = 0
		if advanced: refresh()
	if house.day != operating_day:
		# Dawn's receipt replaces messages about saving or resuming yesterday.
		note = ""
		status_until = 0
		status_line.text = "   "+house.summary
		if house.receipt.get("condo_closings",0)>0: sound.feedback(&"keys")
	draw_scene()
	if not construction.dragging: update_follow_camera()
	sound.follow(house,board,delta,paused,skipping)

func _input(event: InputEvent):
	if verification or not is_instance_valid(construction) or site_picker.visible or lift_diagram.visible or settings.visible or buyback_dialog.visible: return
	if construction.panel.visible and event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_ESCAPE:
		construction.close_palette()
		get_viewport().set_input_as_handled()
		return
	if construction.dragging:
		if event is InputEventMouseMotion: construction.hover(event.position)
		elif event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and not event.pressed: construction.finish(event.position)
		elif event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_RIGHT and event.pressed:
			construction.dragging = false
			construction.hover(event.position)
		else: return
		get_viewport().set_input_as_handled()
		return
	if event is InputEventMouseMotion and not construction.tool.is_empty(): construction.hover(event.position)
	if drag_button == MOUSE_BUTTON_NONE: return
	if event is InputEventMouseMotion:
		if not dragged and event.position.distance_to(press_position) >= DRAG_DISTANCE:
			dragged = true
			board.pan_pixels(press_position,event.position)
		elif dragged:
			board.pan_pixels(event.position-event.relative,event.position)
		get_viewport().set_input_as_handled()
	elif event is InputEventMouseButton and event.button_index == drag_button and not event.pressed:
		if drag_button == MOUSE_BUTTON_RIGHT and not dragged and construction.panel.visible: construction.close_palette()
		if drag_button == MOUSE_BUTTON_LEFT and not dragged and not skip_click:
			var person: int = board.person_at(event.position)
			var cell: Vector2i = board.grid_cell(event.position)
			if person >= 0:
				inspect_traveler(person)
			elif cell.y < 0:
				inspect_basement(cell.y,cell.x)
			elif not inspect_bank_at(event.position):
				var unit: int = board.pick_unit(event.position)
				if unit >= 0:
					board.watched_person = -1
					inspector_tabs.current_tab = 0
					pick(unit)
		drag_button = MOUSE_BUTTON_NONE
		dragged = false
		skip_click = false
		get_viewport().set_input_as_handled()

func _notification(what: int):
	if what == NOTIFICATION_WM_WINDOW_FOCUS_OUT:
		if is_instance_valid(construction): construction.dragging = false
		drag_button = MOUSE_BUTTON_NONE
		dragged = false
		skip_click = false

func toggle_fullscreen():
	var mode := DisplayServer.window_get_mode()
	var screen := DisplayServer.window_get_current_screen()
	var monitor := Rect2i(DisplayServer.screen_get_position(screen),DisplayServer.screen_get_size(screen))
	if mode not in [DisplayServer.WINDOW_MODE_FULLSCREEN,DisplayServer.WINDOW_MODE_EXCLUSIVE_FULLSCREEN]:
		return_window_mode = mode
		return_monitor = monitor
		return_window = Rect2i(DisplayServer.window_get_position(),DisplayServer.window_get_size())
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN)
		return

	if return_window_mode == DisplayServer.WINDOW_MODE_MAXIMIZED:
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_MAXIMIZED)
		return
	DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
	if return_window.has_area() and monitor == return_monitor:
		DisplayServer.window_set_size(return_window.size)
		DisplayServer.window_set_position(return_window.position)

func _unhandled_input(event: InputEvent):
	if verification or not is_instance_valid(board) or photo_count >= 0 or site_picker.visible or lift_diagram.visible or settings.visible or buyback_dialog.visible: return
	if event is InputEventMouseButton and event.pressed:
		if construction.over_controls(event.position): return
		match event.button_index:
			MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN:
				var steps: float = event.factor if event.factor > 0 else 1.0
				board.zoom_at(event.position,pow(0.80,steps if event.button_index == MOUSE_BUTTON_WHEEL_UP else -steps))
			MOUSE_BUTTON_LEFT, MOUSE_BUTTON_MIDDLE, MOUSE_BUTTON_RIGHT:
				if event.button_index == MOUSE_BUTTON_LEFT and not construction.tool.is_empty():
					construction.begin(event.position)
					get_viewport().set_input_as_handled()
					return
				press_position = event.position
				drag_button = event.button_index
				dragged = false
				skip_click = false
				if event.double_click and event.button_index == MOUSE_BUTTON_LEFT:
					var cell: Vector2i = board.grid_cell(event.position)
					if cell.y < 0 and cell.y >= -house.substructure.DEPTHS and cell.x >= Plan.WEST and cell.x < Plan.EAST and house.layout.street_ready(house):
						inspect_basement(cell.y,cell.x)
						focus_camera()
						skip_click = true
						get_viewport().set_input_as_handled()
						return
					var unit: int = board.pick_unit(event.position)
					if unit >= 0:
						inspector_tabs.current_tab = 0
						board.watched_person = -1
						pick(unit)
						focus_camera()
						skip_click = true
			_: return
	elif event is InputEventMagnifyGesture:
		board.zoom_at(event.position,1.0/maxf(0.05,event.factor))
	elif event is InputEventPanGesture:
		board.pan_pixels(event.position,event.position-event.delta*18)
	elif event is InputEventKey and event.pressed and not event.echo:
		match event.keycode:
			KEY_ESCAPE:
				if overview.is_open(): overview.close_map()
				elif dock.visible: set_inspector_visible(false)
				else: return
			KEY_M: overview.toggle_map()
			KEY_B: construction.toggle_palette()
			KEY_Z:
				if not event.ctrl_pressed: return
				construction.undo()
			KEY_SPACE: clock_action()
			KEY_N: next_period()
			KEY_HOME: fit_camera()
			KEY_F: focus_camera()
			KEY_I: inspect_next_traveler()
			KEY_PAGEUP: select_floor(current_level()+(10 if event.ctrl_pressed else 1))
			KEY_PAGEDOWN: select_floor(current_level()-(10 if event.ctrl_pressed else 1))
			KEY_G:
				if not event.ctrl_pressed: return
				floor_picker.get_line_edit().grab_focus()
				floor_picker.get_line_edit().select_all()
			KEY_EQUAL, KEY_PLUS, KEY_KP_ADD: button_zoom(0.8)
			KEY_MINUS, KEY_KP_SUBTRACT: button_zoom(1.25)
			KEY_1, KEY_KP_1: set_speed(1)
			KEY_2, KEY_KP_2: set_speed(2)
			KEY_4, KEY_KP_4: set_speed(4)
			KEY_8, KEY_KP_8: set_speed(8)
			KEY_F11: toggle_fullscreen()
			_: return
	else: return
	get_viewport().set_input_as_handled()
