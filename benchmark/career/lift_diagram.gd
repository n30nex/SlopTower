extends ConfirmationDialog
## Plan the stops and shift of a physical shaft on the same floor map.
const Plan = preload("res://career/floor_plan.gd")
const Transport = preload("res://career/transport.gd")
const TimeEdit = preload("res://career/lift_time_edit.gd")
const EXPRESS := Plan.EAST+1
const MINT := Color("#86e0c2")
const AMBER := Color("#edba81")
const DIM := Color("#87999d")
signal floor_chosen(floor_id: int, bank_column: int)
signal service_changed
var grid := Tree.new()
var bank_keys := PackedInt32Array()
var stop_button := Button.new()
var shift_row := HBoxContainer.new()
var opening := TimeEdit.new()
var closing := TimeEdit.new()
var apply_hours := Button.new()
var shift_status := Label.new()
var house
var filling := false

func _ready():
	title = "Elevator service"
	ok_button_text = "Show floor"
	cancel_button_text = "Close"
	exclusive = true
	var body := VBoxContainer.new()
	body.add_theme_constant_override("separation",10)
	add_child(body)
	var guide := Label.new()
	guide.text = "Select a stop to edit its doors or the bank’s operating hours."
	guide.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	guide.custom_minimum_size.x = 520
	guide.add_theme_font_size_override("font_size",16)
	body.add_child(guide)
	grid.hide_root = true
	grid.column_titles_visible = true
	grid.select_mode = Tree.SELECT_SINGLE
	grid.allow_reselect = true
	grid.custom_minimum_size = Vector2(540,238)
	grid.size_flags_vertical = Control.SIZE_EXPAND_FILL
	grid.add_theme_font_size_override("font_size",18)
	body.add_child(grid)
	stop_button.alignment = HORIZONTAL_ALIGNMENT_LEFT
	stop_button.pressed.connect(edit_selected_stop)
	body.add_child(stop_button)
	shift_row.add_theme_constant_override("separation",8)
	body.add_child(shift_row)
	for item in [["Opens",opening],["Closes",closing]]:
		var label := Label.new()
		label.text = item[0]
		shift_row.add_child(label)
		var field: TimeEdit = item[1]
		field.time_changed.connect(update_shift_quote)
		shift_row.add_child(field)
	apply_hours.text = "Apply shift"
	apply_hours.pressed.connect(apply_selected_hours)
	shift_row.add_child(apply_hours)
	shift_status.custom_minimum_size.x = 520
	shift_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	body.add_child(shift_status)
	grid.cell_selected.connect(update_selection)
	confirmed.connect(show_floor)
	grid.item_activated.connect(show_floor)

func present(h, floor_id: int, selected_key: int):
	house = h
	populate(floor_id,selected_key)
	if bank_keys.is_empty(): return
	popup_centered(Vector2i(675,520))
	grid.grab_focus()

func populate(floor_id: int, selected_key: int):
	var h = house
	filling = true
	bank_keys.clear()
	var banks := []
	if h.layout.lift_installed:
		banks.append({"name":"Street","bottom":0,"top":h.layout.lift_top,"stops":h.stops,"active":true})
		bank_keys.append(Plan.DEFAULT_COLUMN)
	if h.transport.built():
		banks.append({"name":"Express","bottom":0,"top":h.transport.express_stops.rfind(true),"stops":h.transport.express_stops,"active":true})
		bank_keys.append(EXPRESS)
	for i in h.transport.extra_banks.size():
		var bank: Dictionary = h.transport.extra_banks[i]
		banks.append({"name":"Lot %d" % (int(bank.column)-Plan.WEST+1),"bottom":bank.bottom,"top":bank.top,
			"stops":bank.stops,"active":h.transport.bank_active(i,h.clock_minute),"crew":bank.get("access",0)==1})
		bank_keys.append(bank.column)
	if banks.is_empty():
		filling = false
		return
	grid.clear()
	grid.columns = banks.size()+1
	grid.set_column_title(0,"Floor")
	grid.set_column_custom_minimum_width(0,130)
	for i in banks.size():
		grid.set_column_title(i+1,banks[i].name)
		grid.set_column_custom_minimum_width(i+1,86)
	var root := grid.create_item()
	var selected_row: TreeItem
	for f in range(h.floors_built-1,-1,-1):
		var row := grid.create_item(root)
		row.set_metadata(0,f)
		var open := 0
		var crew := 0
		for i in banks.size():
			var bank: Dictionary = banks[i]
			var column := i+1
			row.set_text_alignment(column,HORIZONTAL_ALIGNMENT_CENTER)
			if f < bank.bottom or f > bank.top:
				row.set_selectable(column,false)
				row.set_text(column,"—")
				row.set_custom_color(column,DIM)
			elif not bank.stops[f]:
				row.set_text(column,"Closed")
				row.set_custom_color(column,DIM)
			elif not bank.active:
				row.set_text(column,"Off shift")
				row.set_custom_color(column,AMBER)
			elif bank.get("crew",false):
				row.set_text(column,"Staff only")
				row.set_custom_color(column,AMBER)
				crew += 1
			else:
				row.set_text(column,"Open")
				row.set_custom_color(column,MINT)
				open += 1
		var caption := "Street" if f==0 else ""
		if open>=2: caption = "Transfer"
		elif open+crew>=2: caption = "Crew transfer"
		row.set_text(0,("F%d  %s" % [f+1,caption]).strip_edges())
		if f == floor_id: selected_row = row
	if selected_row != null:
		var column := bank_keys.find(selected_key)+1
		selected_row.select(column if selected_row.is_selectable(column) else 0)
		grid.scroll_to_item(selected_row,true)
	filling = false
	update_selection()

func selected_stop() -> Vector2i:
	var row := grid.get_selected()
	var index := grid.get_selected_column()-1
	if row == null or index < 0 or index >= bank_keys.size(): return Vector2i(-1,0)
	return Vector2i(int(row.get_metadata(0)),bank_keys[index])

func update_selection():
	if filling: return
	var cell := selected_stop()
	stop_button.disabled = true
	shift_row.hide()
	shift_status.hide()
	if cell.x < 0 or house == null:
		stop_button.text = "Select a bank column"
		return
	var planning: bool = house.phase < 0
	var active: bool
	var bank_index: int = house.transport.extra_at(cell.y)
	if bank_index >= 0:
		var bank: Dictionary = house.transport.extra_banks[bank_index]
		active = bank.stops[cell.x]
		stop_button.disabled = not planning or not (active or house.can_afford(Transport.STOP_COST))
		var overnight: bool = bank.schedule == 2
		opening.set_minutes(bank.get("opens",Transport.EVENING_START if overnight else Transport.DAY_START))
		closing.set_minutes(bank.get("closes",Transport.DAY_START if overnight else Transport.EVENING_START))
		opening.set_locked(not planning)
		closing.set_locked(not planning)
		shift_row.show()
		shift_status.show()
		update_shift_quote()
	elif cell.y == Plan.DEFAULT_COLUMN:
		active = house.stops[cell.x]
		stop_button.disabled = not house.can_toggle_stop(cell.x)
	else:
		active = house.transport.express_stops[cell.x]
		stop_button.disabled = not house.transport.can_edit(house,cell.x)
	var action := "Close stop" if active else "Open stop"
	if not active and not house.creative: action += "  $250"
	stop_button.text = "F%02d   %s" % [cell.x+1,action]
	if cell.x == 0 and bank_index < 0: stop_button.text = "F01   Street entrance"
	if not planning: stop_button.text = "F%02d   %s during planning" % [cell.x+1,action]

func update_shift_quote():
	var cell := selected_stop()
	if cell.x < 0 or house == null: return
	var index: int = house.transport.extra_at(cell.y)
	if index < 0: return
	var bank: Dictionary = house.transport.extra_banks[index]
	var from_minute := opening.minutes()
	var until := closing.minutes()
	var invalid := from_minute < 0 or until < 0
	apply_hours.disabled = invalid or house.phase >= 0 or from_minute == until or (bank.schedule == Transport.CUSTOM_HOURS and bank.opens == from_minute and bank.closes == until)
	var current := "%s  ·  $%d/day" % [Transport.hours_label(bank),Transport.car_daily_cost(bank)*int(bank.cars)]
	if invalid:
		shift_status.text = "Use a 24-hour time ending in 00, 15, 30 or 45."
		return
	if from_minute == until:
		shift_status.text = "%s. Choose different opening and closing times." % current
		return
	var quote := Transport.car_daily_cost({"schedule":Transport.CUSTOM_HOURS,"opens":from_minute,"closes":until})*int(bank.cars)
	shift_status.text = "Current shift  %s" % current
	if not apply_hours.disabled: shift_status.text += "     Edited shift  $%d/day" % quote

func edit_selected_stop():
	var cell := selected_stop()
	if cell.x < 0 or stop_button.disabled: return
	var changed: bool
	if cell.y == Plan.DEFAULT_COLUMN: changed = house.toggle_stop(cell.x)
	elif cell.y == EXPRESS: changed = house.transport.edit(house,cell.x)
	else: changed = house.transport.toggle_bank_stop(house,house.transport.extra_at(cell.y),cell.x)
	if changed:
		populate(cell.x,cell.y)
		service_changed.emit()

func apply_selected_hours():
	if apply_hours.disabled: return
	var cell := selected_stop()
	var index: int = house.transport.extra_at(cell.y)
	if house.transport.set_bank_hours(house,index,opening.minutes(),closing.minutes()):
		populate(cell.x,cell.y)
		service_changed.emit()

func show_floor():
	var row := grid.get_selected()
	if row == null: return
	var column := grid.get_selected_column()-1
	var key := bank_keys[column] if column>=0 else Plan.DEFAULT_COLUMN
	hide()
	floor_chosen.emit(int(row.get_metadata(0)),key)
