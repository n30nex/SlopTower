extends ConfirmationDialog
## One column per physical shaft. Selecting a cell brings its floor into the cutaway.
const Plan = preload("res://career/floor_plan.gd")
const EXPRESS := Plan.EAST+1
const MINT := Color("#86e0c2")
const AMBER := Color("#edba81")
const DIM := Color("#87999d")
signal floor_chosen(floor_id: int, bank_column: int)
var grid := Tree.new()
var bank_keys := PackedInt32Array()

func _ready():
	title = "Elevator service"
	ok_button_text = "Show floor"
	cancel_button_text = "Close"
	exclusive = true
	var body := VBoxContainer.new()
	body.add_theme_constant_override("separation",10)
	add_child(body)
	var guide := Label.new()
	guide.text = "Transfer floors connect public lifts. Crew transfers include staff-only cars."
	guide.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	guide.custom_minimum_size.x = 520
	guide.add_theme_font_size_override("font_size",16)
	body.add_child(guide)
	grid.hide_root = true
	grid.column_titles_visible = true
	grid.select_mode = Tree.SELECT_SINGLE
	grid.allow_reselect = true
	grid.custom_minimum_size = Vector2(540,340)
	grid.size_flags_vertical = Control.SIZE_EXPAND_FILL
	grid.add_theme_font_size_override("font_size",18)
	body.add_child(grid)
	confirmed.connect(show_floor)
	grid.item_activated.connect(show_floor)

func present(h, floor_id: int, selected_key: int):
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
	if banks.is_empty(): return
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
	popup_centered(Vector2i(690,485))
	if selected_row != null:
		var column := bank_keys.find(selected_key)+1
		selected_row.select(column if selected_row.is_selectable(column) else 0)
		grid.scroll_to_item(selected_row,true)
	grid.grab_focus()

func show_floor():
	var row := grid.get_selected()
	if row == null: return
	var column := grid.get_selected_column()-1
	var key := bank_keys[column] if column>=0 else Plan.DEFAULT_COLUMN
	hide()
	floor_chosen.emit(int(row.get_metadata(0)),key)
