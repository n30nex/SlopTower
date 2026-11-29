extends Control
## The palette, grid overlay and pointer gesture share the model's placement quote.
const Plan = preload("res://career/floor_plan.gd")
const Saves = preload("res://career/saves.gd")
const GOOD := Color("#8ff4cd")
const BAD := Color("#ff9c86")
const HINTS := {
	"Lobby":"Drag along the street to place the entrance or extend its frontage.",
	"Floor":"Drag across a storey to lay floor. Extend an edge or build on the tiles below.",
	"Shaft":"Drag vertically from the street or the existing shaft. Each new stop opens on release.",
	"Express":"Drag up from the street to open two express stops. Click an intermediate floor to add a stop.",
	"Lift bank":"Drag vertically across at least two built floors in a free column. Share a stop with another lift for transfers.",
	"Stairs":"Click the upper of two floors to connect them here.",
	"Escalators":"Click the upper floor to install a two-way escalator here.",
	"Remove":"Click a tenant to clear it, or trim one empty tile from a floor edge.",
	"Remove link":"Click a top landing to remove a flight. Click a shaft to cut it back from that floor up."
}
var host
var panel := PanelContainer.new()
var toggle: Button
var undo_button: Button
var hint: Label
var buttons := {}
var tool := ""
var dragging := false
var start := Vector2i.ZERO
var pointer := Vector2.ZERO
var preview := {}
var undo_state := {}
var after_state := {}

func setup(station, root: Control, toolbar: Control):
	host = station
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(self)
	root.move_child(self,0)
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var ui = host.ui
	toggle = ui.button(toolbar,"Build  [B]",toggle_palette)
	toggle.tooltip_text = "Open construction tools"
	root.add_child(panel)
	panel.position = Vector2(20,151)
	panel.custom_minimum_size.x = 296
	panel.add_theme_stylebox_override("panel",ui.skin(ui.PANEL,ui.LINE,6))
	var body := VBoxContainer.new()
	body.add_theme_constant_override("separation",7)
	panel.add_child(body)
	var heading = ui.row(body)
	ui.label(heading,"Construction",21)
	ui.spacer(heading)
	ui.button(heading,"Done",close_palette)
	add_group(body,"Structure",["Lobby","Floor"])
	add_group(body,"Tenants",Plan.WIDTH.keys())
	add_group(body,"Transport",["Shaft","Lift bank","Express","Stairs","Escalators"])
	buttons["Shaft"].text = "Street lift"
	add_group(body,"Demolition",["Remove","Remove link"])
	buttons["Remove"].text = "Room / floor"
	buttons["Remove link"].text = "Transport"
	undo_button = ui.button(body,"Undo last build",undo)
	undo_button.tooltip_text = "Undo the last construction stroke  ·  Ctrl+Z"
	hint = ui.label(body,"",15,ui.MUTED)
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	hint.custom_minimum_size = Vector2(265,46)
	panel.hide()

func add_group(body: Control, group_name: String, kinds: Array):
	var ui = host.ui
	ui.label(body,group_name,15,ui.MUTED)
	var grid := GridContainer.new()
	grid.columns = 2
	body.add_child(grid)
	for kind: String in kinds:
		var button: Button = ui.button(grid,kind,choose.bind(kind))
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		button.custom_minimum_size.x = 126
		buttons[kind] = button

func toggle_palette():
	if panel.visible: close_palette()
	elif host.house.phase < 0: choose("Floor" if host.house.layout.street_ready(host.house) else "Lobby")

func close_palette():
	panel.hide()
	tool = ""
	dragging = false
	preview.clear()
	if is_instance_valid(host): host.update_plan_details(false,{})
	queue_redraw()

func reset():
	close_palette()
	undo_state.clear()
	after_state.clear()

func choose(kind: String):
	if host.house.phase >= 0: return
	tool = kind
	panel.show()
	dragging = false
	refresh()
	hover(get_viewport().get_mouse_position())

func refresh():
	if not is_instance_valid(toggle): return
	var h = host.house
	toggle.disabled = h.phase >= 0
	if h.phase >= 0 and panel.visible: close_palette()
	if not panel.visible: return
	var ready: bool = h.layout.street_ready(h)
	for kind: String in buttons:
		var button: Button = buttons[kind]
		var active := kind == tool
		button.add_theme_stylebox_override("normal",host.ui.skin(Color("#315449") if active else Color("#23363c"),GOOD if active else host.ui.LINE))
		button.add_theme_color_override("font_color",GOOD if active else host.ui.WHITE)
		button.disabled = (not ready and kind != "Lobby") or (Plan.WIDTH.has(kind) and not h.can_build_kind(kind))
		if Plan.WIDTH.has(kind):
			button.tooltip_text = ("%d tiles · %s" % [Plan.WIDTH[kind],host.money(h.ROOMS[kind][0])]) if h.can_build_kind(kind) else "Unlocks at rating %d" % h.room_unlock_rating(kind)
		else: button.tooltip_text = HINTS[kind]
	hint.text = HINTS.get(tool,"")
	if Plan.WIDTH.has(tool):
		hint.text = "%d tiles per %s. Click to place one or drag to repeat." % [Plan.WIDTH[tool],tool.to_lower()]
		if tool == "Condo":
			hint.text = "Four tiles per home. Buyers tour by public transport. A sale pays once, then owners pay daily dues."
	undo_button.disabled = undo_state.is_empty()

func over_controls(point: Vector2) -> bool:
	for child in get_parent().get_children():
		if child is PanelContainer and child.visible and child.get_global_rect().has_point(point): return true
	return false

func hover(point: Vector2):
	pointer = point
	preview = {}
	if not tool.is_empty() and not over_controls(point):
		var cell: Vector2i = host.board.grid_cell(point)
		preview = host.house.layout.quote(host.house,tool,start if dragging else cell,cell)
	host.update_plan_details(panel.visible,preview)
	queue_redraw()

func begin(point: Vector2):
	start = host.board.grid_cell(point)
	dragging = true
	hover(point)

func finish(point: Vector2):
	dragging = false
	if over_controls(point):
		hover(point)
		return
	var h = host.house
	var cell: Vector2i = host.board.grid_cell(point)
	var result: Dictionary = h.layout.quote(h,tool,start,cell)
	if not result.ok:
		host.note = result.reason
		host.sound.feedback(&"reject")
		host.refresh()
		hover(point)
		return
	var before := Saves.snapshot(h)
	result = h.layout.apply(h,tool,start,cell)
	if result.ok:
		undo_state = before
		after_state = Saves.snapshot(h)
		var placed := tool
		var cue := &"remove" if placed in ["Remove","Remove link"] else &"build"
		host.sound.feedback(cue,Vector2(Plan.world_x(start.x),(result.floor+0.5)*host.board.H))
		if placed == "Lift bank": host.selected_bank_column = start.x
		host.board.rebuild()
		var f := clampi(result.floor,0,h.floors_built-1)
		var col := clampi(start.x,h.layout.left[f],h.layout.right[f]-1)
		var selected: int = h.layout.select_at(h,f,col)
		host.note = "%s %s" % [caption(result),("cleared." if placed in ["Remove","Remove link"] else "built.")]
		if not h.creative: host.note += "  "+host.money(result.cost)
		if placed == "Lobby": choose("Floor")
		if selected >= 0: host.pick(selected)
		else: host.refresh()
	hover(point)

func undo():
	if undo_state.is_empty() or host.house.phase >= 0: return
	if Saves.snapshot(host.house) != after_state:
		host.note = "Another tower change followed that construction stroke."
		host.sound.feedback(&"reject")
	else:
		var previous = Saves.restore(undo_state)
		if previous == null: return
		host.replace_house(previous,false)
		host.note = "Construction undone."
		host.sound.feedback(&"confirm")
		choose("Floor" if previous.layout.street_ready(previous) else "Lobby")
	undo_state.clear()
	after_state.clear()
	host.refresh()
	hover(pointer)

func caption(q: Dictionary) -> String:
	if q.tool in ["Lobby","Floor"]:
		var tiles: int = q.right-q.left
		return "%s · %d %s" % [q.tool,tiles,"tile" if tiles==1 else "tiles"]
	if q.tool == "Shaft": return "Local lift · F%d–F%d" % [q.floor+1,q.top+1]
	if q.tool == "Express": return "Express lift · F%d–F%d" % [q.floor+1,q.top+1]
	if q.tool == "Lift bank": return "Bank at lot %d · F%d–F%d" % [q.left-Plan.WEST+1,q.floor+1,q.top+1]
	if q.tool == "Remove": return "Demolition"
	if q.tool == "Remove link":
		if q.get("link")=="Shaft": return "Remove lift · F%d–F%d" % [q.floor+1,q.top+1]
		if q.get("link")=="Express": return "Remove express · F%d–F%d" % [q.floor+1,q.top+1]
		if q.get("link")=="Lift bank": return "Trim bank at lot %d · F%d–F%d" % [q.left-Plan.WEST+1,q.floor+1,q.top+1]
		return str(q.get("link","Transport"))
	return "%s × %d" % [q.tool,q.count] if q.count>1 else str(q.tool)

func projected(col: int, f: int) -> Vector2:
	return host.board.camera.unproject_position(Vector3(col*Plan.TILE,f*host.board.H,4.06))

func _draw():
	if tool.is_empty() or not is_instance_valid(host.board): return
	var board = host.board
	var low := maxi(0,board.visible_low-1)
	var top := mini(host.house.floor_limit(),mini(host.house.floors_built+1,board.visible_high+4))
	var west := Plan.WEST
	var east := Plan.EAST
	var fine: bool = board.span < 115
	var line_color := Color(.65,.89,.86,.21 if fine else .13)
	var font := ThemeDB.fallback_font
	for f in range(low,top+1):
		if not fine and f%5 != 0 and f != top: continue
		var first := projected(west,f)
		var last := projected(east,f)
		draw_line(first,last,GOOD if f==0 else line_color,2 if f==0 else 1,true)
		if f < top and (fine or f%20==0):
			var x := clampf(panel.get_global_rect().end.x+12,first.x,last.x)
			var y := lerpf(first.y,last.y,inverse_lerp(first.x,last.x,x))
			var label := "STREET" if f==0 else "F%d" % (f+1)
			var label_size := font.get_string_size(label,HORIZONTAL_ALIGNMENT_LEFT,-1,14)
			draw_rect(Rect2(Vector2(x,y-label_size.y-3),label_size+Vector2(10,3)),Color("#192c32db"))
			draw_string(font,Vector2(x+5,y-4),label,HORIZONTAL_ALIGNMENT_LEFT,-1,14,GOOD if f==0 else Color("#c2d7d2"))
	for c in range(west,east+1,1 if fine else 4):
		draw_line(projected(c,low),projected(c,top),Color(.63,.86,.84,.19 if c%4==0 else .10),1,true)
	if preview.is_empty(): return
	var q := preview
	var points := PackedVector2Array([projected(q.left,q.floor),projected(q.right,q.floor),projected(q.right,q.top+1),projected(q.left,q.top+1)])
	var tint := GOOD if q.ok else BAD
	draw_colored_polygon(points,Color(tint,.24))
	points.append(points[0])
	draw_polyline(points,tint,2.5,true)
	if q.ok and q.count>1 and Plan.WIDTH.has(q.tool):
		for col in range(q.left+Plan.WIDTH[q.tool],q.right,Plan.WIDTH[q.tool]):
			draw_line(projected(col,q.floor),projected(col,q.top+1),tint,1.5,true)
	var label := caption(q) if q.ok else str(q.reason)
	if q.ok and not host.house.creative: label += "  ·  "+host.money(q.cost)
	var box_size := font.get_string_size(label,HORIZONTAL_ALIGNMENT_LEFT,-1,17)+Vector2(22,12)
	var origin := (pointer+Vector2(18,20)).clamp(Vector2(4,4),size-box_size-Vector2(4,4))
	draw_rect(Rect2(origin,box_size),Color("#15272df3"))
	draw_rect(Rect2(origin,box_size),tint,false,1)
	draw_string(font,origin+Vector2(11,6+font.get_ascent(17)),label,HORIZONTAL_ALIGNMENT_LEFT,-1,17,tint)
