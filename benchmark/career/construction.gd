extends Control
## The palette, grid overlay and pointer gesture share the model's placement quote.
const Plan = preload("res://career/floor_plan.gd")
const Saves = preload("res://career/saves.gd")
const Desk = preload("res://career/tower_desk.gd")
const GOOD := Color("#8ff4cd")
const BAD := Color("#ff9c86")
const HINTS := {
	"Excavate":"Drag across B1 to excavate beneath street frontage. Deeper floors need excavation above.",
	"Access passage":"Connect the floor above. At B1, place the passage under the lobby. Click an existing passage to open or close it.",
	"Parking garage":"Place a four-tile garage on excavated floor. Drivers need a passage to the lobby.",
	"Transit platform":"Place a five-tile platform on excavated floor. Rail passengers need a passage to the lobby.",
	"Clear basement":"Click to remove an underground facility during planning.",
	"Lobby":"Click the street for a four-tile entrance. Drag to set a different frontage.",
	"Floor":"Drag across a storey to lay floor. Extend an edge or build on the tiles below.",
	"Shaft":"Drag vertically to build a street lift. Click an upper landing to open or close its stop.",
	"Express":"Drag up from the street to open two express stops. Click an intermediate floor to add a stop.",
	"Lift bank":"Drag vertically across at least two built floors in a free column. Share a stop with another lift for transfers.",
	"Stairs":"Click the upper of two floors to connect them here.",
	"Escalators":"Click the upper floor to install a two-way escalator here.",
	"Remove":"Click a tenant to clear it, or trim one empty tile from a floor edge.",
	"Remove link":"Click a top landing to remove a flight. Click a shaft to cut it back from that floor up."
}
const GROUPS := {
	"Structure":["Lobby","Floor"],
	"Tenants":["Office","Apartment","Condo","Café","Hotel","Shop","Music Hall"],
	"Transport":["Shaft","Lift bank","Express","Stairs","Escalators"],
	"Underground":["Excavate","Access passage","Parking garage","Transit platform","Clear basement"],
	"Remove":["Remove","Remove link"]
}
const GROUP_HINTS := {
	"Underground":"Excavate basements, connect access and install arrivals",
	"Structure":"Place an entrance or lay floor tiles  [B]",
	"Tenants":"Place homes, offices and amenities",
	"Transport":"Build lift shafts, stairs and escalators",
	"Remove":"Remove a facility, floor edge or transport link"
}
var host
var panel := PanelContainer.new()
var shelf: HBoxContainer
var group_buttons := {}
var inspect_button: Button
var toggle: Button
var undo_button: Button
var heading_label: Label
var hint: Label
var buttons := {}
var groups := {}
var last_tools := {}
var group := ""
var tool := ""
var dragging := false
var stroke_day := -1
var start := Vector2i.ZERO
var pointer := Vector2.ZERO
var preview := {}
var undo_kind := ""
var undo_state := {}
var after_state := {}

func setup(station, root: Control, toolbar: HBoxContainer):
	host = station
	shelf = toolbar
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(self)
	root.move_child(self,0)
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var ui = host.ui
	inspect_button = Desk.icon_button(ui,toolbar,"Inspect","Inspect",enter_inspect,"Query a room, traveler or lift  [Esc]")
	for group_name: String in GROUPS:
		group_buttons[group_name] = Desk.icon_button(ui,toolbar,group_name,group_name,open_group.bind(group_name),GROUP_HINTS[group_name])
	toggle = group_buttons["Structure"]
	root.add_child(panel)
	panel.position = Vector2(16,144)
	panel.add_theme_stylebox_override("panel",ui.skin(Desk.INK,Desk.EDGE,4))
	var body := VBoxContainer.new()
	body.add_theme_constant_override("separation",6)
	panel.add_child(body)
	var header: HBoxContainer = ui.row(body)
	heading_label = ui.label(header,"",18,ui.MINT)
	ui.spacer(header)
	undo_button = ui.button(header,"Undo",undo)
	undo_button.tooltip_text = "Undo the last construction stroke  [Ctrl+Z]"
	var done: Button = ui.button(header,"Done",enter_inspect)
	done.tooltip_text = "Return to inspection  [Esc]"
	for group_name: String in GROUPS:
		var grid := GridContainer.new()
		grid.columns = 2
		groups[group_name] = grid
		body.add_child(grid)
		for kind: String in GROUPS[group_name]:
			var title := kind
			if kind == "Clear basement": title = "Clear facility"
			elif kind == "Shaft": title = "Street lift"
			elif kind == "Remove": title = "Room / floor"
			elif kind == "Remove link": title = "Transport link"
			var button: Button = ui.button(grid,title,choose.bind(kind))
			button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			button.custom_minimum_size.x = 134
			buttons[kind] = button
	hint = ui.label(body,"",16,ui.MUTED)
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	hint.custom_minimum_size.x = 274
	panel.hide()

func toggle_palette():
	if panel.visible: close_palette()
	else: open_group("Structure")

func enter_inspect():
	close_palette()
	host.refresh()

func close_palette():
	panel.hide()
	tool = ""
	group = ""
	dragging = false
	preview.clear()
	if is_instance_valid(host):
		host.update_plan_details(false,{})
		mark_group()
	queue_redraw()

func reset():
	close_palette()
	undo_state.clear()
	after_state.clear()
	last_tools.clear()

func group_available(group_name: String) -> bool:
	if host.house.phase < 0: return true
	for kind: String in GROUPS[group_name]:
		if Plan.live_tool(kind): return true
	return false

func tool_hint(kind: String) -> String:
	if host.house.phase >= 0:
		if not Plan.live_tool(kind): return "Available at dawn."
		if kind == "Shaft": return "Click a closed upper street lift stop to open it for the next departures."
		if kind == "Stairs": return "Click the upper of two existing storeys. The next departures can use the new stairs."
	if Plan.WIDTH.has(kind):
		var detail := "%d tiles per %s. Click to place one or drag to repeat." % [Plan.WIDTH[kind],kind.to_lower()]
		if host.house.phase >= 0: detail += " Opens next day."
		return detail
	return HINTS.get(kind,"")

func open_group(group_name: String):
	if not group_available(group_name): return
	if host.house.phase < 0: host.set_inspector_visible(false)
	if group_name == "Underground" and group != group_name and host.house.layout.street_ready(host.house): host.frame_basement_tools()
	var ready: bool = host.house.layout.street_ready(host.house)
	if not ready and group_name != "Structure":
		group = group_name
		tool = ""
		dragging = false
		preview.clear()
		panel.show()
		refresh()
		host.update_plan_details(true,{})
		queue_redraw()
		return
	var fallback: String = GROUPS[group_name][0]
	if group_name == "Structure": fallback = "Floor" if ready else "Lobby"
	var kind: String = last_tools.get(group_name,fallback)
	if group_name == "Structure" and not ready: kind = "Lobby"
	if host.house.phase >= 0 and not Plan.live_tool(kind): kind = fallback
	choose(kind)

func choose(kind: String):
	if host.house.phase >= 0 and not Plan.live_tool(kind): return
	for group_name: String in GROUPS:
		if kind in GROUPS[group_name]:
			group = group_name
			break
	tool = kind
	last_tools[group] = kind
	panel.show()
	dragging = false
	refresh()
	hover(get_viewport().get_mouse_position())

func mark_group():
	for group_name: String in group_buttons:
		mark_button(group_buttons[group_name],group == group_name)
	if is_instance_valid(inspect_button): mark_button(inspect_button,group.is_empty())

func mark_button(button: Button, is_active: bool):
	if button.has_meta(&"active") and button.get_meta(&"active") == is_active: return
	button.set_meta(&"active",is_active)
	host.ui.set_selected(button,is_active)

func refresh():
	if not is_instance_valid(toggle): return
	var h = host.house
	var ready: bool = h.layout.street_ready(h)
	for group_name: String in group_buttons:
		var button: Button = group_buttons[group_name]
		button.disabled = not group_available(group_name)
		if button.disabled: button.tooltip_text = "Available at dawn."
		elif h.phase >= 0 and group_name == "Transport": button.tooltip_text = "Add stairs or open a street lift stop."
		elif h.phase >= 0 and group_name == "Structure": button.tooltip_text = "Lay supported floor tiles  [B]"
		else: button.tooltip_text = GROUP_HINTS[group_name]
	if dragging and stroke_day != h.day:
		dragging = false
		preview.clear()
	mark_group()
	if not panel.visible: return
	heading_label.text = group
	for group_name: String in groups: groups[group_name].visible = group_name == group
	for kind: String in buttons:
		var button: Button = buttons[kind]
		mark_button(button,kind == tool)
		var dawn_only: bool = h.phase >= 0 and not Plan.live_tool(kind)
		button.disabled = dawn_only or (not ready and kind != "Lobby") or (Plan.WIDTH.has(kind) and not h.can_build_kind(kind))
		if dawn_only: button.tooltip_text = "Available at dawn."
		elif Plan.WIDTH.has(kind):
			button.tooltip_text = ("%d tiles · %s" % [Plan.WIDTH[kind],host.money(h.ROOMS[kind][0])]) if h.can_build_kind(kind) else "Unlocks at rating %d" % h.room_unlock_rating(kind)
		else: button.tooltip_text = tool_hint(kind)
	hint.text = tool_hint(tool) if not tool.is_empty() else ""
	if not ready and group != "Structure": hint.text = "Build a street lobby with the Structure tool to unlock this equipment."
	undo_button.disabled = h.phase >= 0 or undo_state.is_empty()
	undo_button.tooltip_text = "Operating construction is paid on placement." if h.phase >= 0 else "Undo the last construction stroke  [Ctrl+Z]"

func over_controls(point: Vector2) -> bool:
	if is_instance_valid(host.overview) and host.overview.pointer_over(point): return true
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
	stroke_day = host.house.day
	start = host.board.grid_cell(point)
	dragging = true
	hover(point)

func finish(point: Vector2):
	dragging = false
	if not over_controls(point): commit_stroke(tool,start,host.board.grid_cell(point))
	hover(point)

func commit_stroke(kind: String, origin: Vector2i, destination: Vector2i):
	var h = host.house
	var operating: bool = h.phase >= 0
	if operating: host.status_until = Time.get_ticks_msec()+4200
	var result: Dictionary = h.layout.quote(h,kind,origin,destination)
	if not result.ok:
		host.note = result.reason
		host.sound.feedback(&"reject")
		host.refresh()
		return
	var before := {} if operating else Saves.snapshot(h)
	result = h.layout.apply(h,kind,origin,destination)
	if result.ok:
		if not operating:
			undo_state = before
			after_state = Saves.snapshot(h)
			undo_kind = kind
		var placed := kind
		var cue := &"remove" if placed in ["Remove","Remove link","Clear basement"] else &"build"
		host.sound.feedback(cue,Vector2(Plan.world_x(origin.x),(result.floor+0.5)*host.board.H))
		if placed == "Lift bank": host.selected_bank_column = origin.x
		host.board.rebuild()
		if result.floor < 0:
			var verb: String = {"excavate":"Excavated","open":"Opened","close":"Closed","remove":"Removed","build":"Built"}.get(result.get("action","build"),"Built")
			host.note = "%s · %s" % [verb,caption(result)]
			if not h.creative and result.cost > 0: host.note += "  "+host.money(result.cost)
			host.select_basement(result.floor,origin.x,false)
			return
		var f := clampi(result.floor,0,h.floors_built-1)
		var col := clampi(origin.x,h.layout.left[f],h.layout.right[f]-1)
		var selected: int = h.layout.select_at(h,f,col)
		if result.has("stop_action"):
			host.note = "Street lift stop %s on F%d." % ["opened" if result.stop_action == "open" else "closed",result.floor+1]
		else:
			host.note = "%s %s" % [caption(result),("cleared." if placed in ["Remove","Remove link"] else "built.")]
		if not h.creative: host.note += "  "+host.money(result.cost)
		if operating and Plan.WIDTH.has(placed): host.note += "  Opens Day %d." % (h.day+1)
		if placed == "Lobby": choose("Floor")
		if selected >= 0 and not operating: host.pick(selected,false)
		else: host.refresh()

func undo():
	if undo_state.is_empty() or host.house.phase >= 0: return
	if Saves.snapshot(host.house) != after_state:
		host.note = "Another tower change followed that construction stroke."
		host.sound.feedback(&"reject")
	else:
		var underground := undo_kind in GROUPS["Underground"]
		var previous = Saves.restore(undo_state)
		if previous == null: return
		host.replace_house(previous,false)
		host.note = "Construction undone."
		host.sound.feedback(&"confirm")
		choose("Excavate" if underground else ("Floor" if previous.layout.street_ready(previous) else "Lobby"))
	undo_state.clear()
	after_state.clear()
	host.refresh()
	hover(pointer)

func caption(q: Dictionary) -> String:
	if q.tool in GROUPS["Underground"]:
		var width: int = q.right-q.left
		return "%s · B%d · %d %s" % [q.tool,absi(q.floor),width,"tile" if width == 1 else "tiles"] if q.floor < 0 else str(q.tool)
	if q.tool in ["Lobby","Floor"]:
		var tiles: int = q.right-q.left
		return "%s · %d %s" % [q.tool,tiles,"tile" if tiles==1 else "tiles"]
	if q.tool == "Shaft" and q.has("stop_action"):
		return "%s street lift stop · F%d" % [str(q.stop_action).capitalize(),q.floor+1]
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
	var low := -int(host.house.substructure.DEPTHS) if group == "Underground" else maxi(0,board.visible_low-1)
	var top := 1 if group == "Underground" else mini(host.house.floor_limit(),mini(host.house.floors_built+1,board.visible_high+4))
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
			var label := "STREET" if f==0 else ("B%d" % -f if f<0 else "F%d" % (f+1))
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
