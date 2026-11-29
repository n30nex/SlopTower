extends Control
const Surface = preload("res://career/survey_surface.gd")
const Plan = preload("res://career/floor_plan.gd")
const PAPER := Color("#101e25")
const RULER := Color("#9caeb1")
const VIEW := Color("#f4ebd1")
const LENS := 12
var owner_map
var plot := Control.new()
var frontage := Surface.new()
var marks := Node2D.new()
var first := 0
var count := 1
var window := 0 # Zero follows the whole tower.
var grid := Transform2D.IDENTITY
var outline := PackedVector2Array()
var pressed := false
var moved := false
var rail_drag := false
var inside_view := false
var start := Vector2.ZERO
var start_focus := Vector2.ZERO
var hover := Vector2(-1,-1)

func setup(overview):
	owner_map = overview
	custom_minimum_size = Vector2(270,158)
	mouse_filter = Control.MOUSE_FILTER_STOP
	mouse_default_cursor_shape = Control.CURSOR_CROSS
	plot.name = "MapArea"
	plot.clip_contents = true
	plot.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(plot)
	plot.add_child(frontage)
	frontage.setup(owner_map.data,false)
	plot.add_child(marks)
	marks.draw.connect(draw_marks)
	mouse_exited.connect(func(): hover=Vector2(-1,-1); owner_map.update_readout())
	resized.connect(align)

func map_point(column: float, floor_height: float) -> Vector2:
	return plot.position + grid * Vector2(column,floor_height)

func location(pixel: Vector2) -> Vector2:
	return grid.affine_inverse() * (pixel-plot.position)

func rail_rect() -> Rect2:
	return Rect2(Vector2(size.x-17,plot.position.y),Vector2(13,plot.size.y))

func align():
	var data = owner_map.data
	if data.atlas == null or size.x < 60 or size.y < 20: return
	plot.position = Vector2(35,9)
	plot.size = Vector2(size.x-58,size.y-18)
	var levels: int = data.floors-data.bottom
	count = levels if window == 0 else mini(window,levels)
	first = data.bottom if window == 0 else clampi(first,data.bottom,data.floors-count)
	var min_col: int = data.west-1
	var frontage_width: int = data.east-data.west+2
	var dx := plot.size.x/frontage_width
	# A young tower's storeys keep a readable physical aspect; a tall one
	# fills the field and exposes the detail lens for subpixel floors.
	var dy := minf(plot.size.y/count,dx*owner_map.host.board.H/Plan.TILE)
	var bottom := plot.size.y-(plot.size.y-count*dy)*0.5
	grid = Transform2D(Vector2(dx,0),Vector2(0,-dy),Vector2(-min_col*dx,bottom+first*dy))
	frontage.align(grid*Vector2(Plan.WEST,data.floors),grid.x,-grid.y)
	update_view()
	owner_map.update_range()
	queue_redraw()

func update_view():
	var board = owner_map.host.board
	var view: Rect2 = board.get_viewport().get_visible_rect()
	outline.clear()
	for pos: Vector2 in [view.position,Vector2(view.end.x,view.position.y),view.end,Vector2(view.position.x,view.end.y)]:
		var hit: Vector3 = board.plane_point(pos)
		outline.append(grid*Vector2(hit.x/Plan.TILE,hit.y/board.H))
	marks.queue_redraw()

func toggle_lens():
	var model = owner_map.data
	if window == 0 and model.floors-model.bottom > LENS:
		window = LENS
		var floor_id := floori(owner_map.host.board.focus.y/owner_map.host.board.H)
		first = clampi(floor_id-window/2,model.bottom,model.floors-window)
	else:
		window = 0
	align()

func zoom_floors(pixel: Vector2, closer: bool):
	var model = owner_map.data
	var total: int = model.floors-model.bottom
	var at := location(pixel).y
	var fraction := clampf((at-first)/count,0.0,1.0)
	var next := maxi(mini(total,4),ceili(count*.5)) if closer else mini(total,count*2)
	window = next if next < total else 0
	first = clampi(roundi(at-fraction*next),model.bottom,model.floors-next)
	align()

func pan_rail(pixel: Vector2):
	var model = owner_map.data
	var t := clampf(1.0-(pixel.y-plot.position.y)/plot.size.y,0.0,1.0)
	var board = owner_map.host.board
	var f := clampi(model.bottom+floori(t*(model.floors-model.bottom)),model.bottom,model.floors-1)
	if window > 0: first = clampi(f-window/2,model.bottom,model.floors-count)
	board.goal_focus.y = (f+0.5)*board.H
	align()

func _gui_input(event: InputEvent):
	if event is InputEventMouseButton:
		if event.button_index in [MOUSE_BUTTON_WHEEL_UP,MOUSE_BUTTON_WHEEL_DOWN]:
			if event.pressed: zoom_floors(event.position,event.button_index == MOUSE_BUTTON_WHEEL_UP)
			accept_event()
		elif event.button_index == MOUSE_BUTTON_LEFT:
			if event.pressed:
				start = event.position
				start_focus = owner_map.host.board.goal_focus
				pressed = true
				moved = false
				rail_drag = rail_rect().has_point(start)
				inside_view = outline.size() == 4 and Geometry2D.is_point_in_polygon(start-plot.position,outline)
				if rail_drag:
					owner_map.host.board.camera_navigated.emit()
					pan_rail(start)
			else:
				if pressed and not moved and not rail_drag and Rect2(plot.position,plot.size).has_point(event.position):
					owner_map.choose_location(location(event.position))
				pressed = false
				rail_drag = false
				mouse_default_cursor_shape = Control.CURSOR_CROSS
			accept_event()
	elif event is InputEventMouseMotion:
		hover = event.position
		if pressed and rail_drag:
			pan_rail(event.position)
		elif pressed:
			if not moved and start.distance_to(event.position) >= 4.0:
				moved = true
				owner_map.host.board.camera_navigated.emit()
			if moved:
				mouse_default_cursor_shape = Control.CURSOR_DRAG
				var pos := location(event.position)
				var board = owner_map.host.board
				if inside_view:
					var offset := pos-location(start)
					board.goal_focus = start_focus+Vector2(offset.x*Plan.TILE,offset.y*board.H)
				else: board.goal_focus = Vector2(pos.x*Plan.TILE,pos.y*board.H)
				board.goal_focus = board.goal_focus.clamp(Vector2(Plan.WEST*Plan.TILE,owner_map.data.bottom*board.H-2),Vector2(Plan.EAST*Plan.TILE,owner_map.data.floors*board.H+6))
		owner_map.update_readout()
		marks.queue_redraw()
		accept_event()

func _draw():
	draw_rect(Rect2(Vector2.ZERO,size),PAPER)
	if owner_map == null or owner_map.data.atlas == null: return
	var rail := rail_rect()
	draw_rect(rail,Color("#25383e"))
	var model = owner_map.data
	var handle_top: float = rail.end.y-rail.size.y*(first-model.bottom+count)/(model.floors-model.bottom)
	var handle_height: float = rail.size.y*count/(model.floors-model.bottom)
	draw_rect(Rect2(rail.position.x+3,handle_top,rail.size.x-6,maxf(3.0,handle_height)),Color("#889f9f"))
	var font := ThemeDB.fallback_font
	var labels := [first] if count == 1 else [first,first+count-1]
	for f: int in labels:
		var y := clampf(map_point(0,f+0.5).y+4,13,size.y-4)
		draw_string(font,Vector2(0,y),"B%d"%-f if f<0 else str(f+1),HORIZONTAL_ALIGNMENT_RIGHT,30,13,RULER)

func draw_marks():
	var model = owner_map.data
	if model.mode in [model.STRUCTURE,model.WAITS]:
		Surface.draw_landings(marks,model,grid,first,first+count-1,true)
	if outline.size() == 4:
		var bounds := PackedVector2Array([Vector2(1,1),Vector2(plot.size.x-1,1),plot.size-Vector2.ONE,Vector2(1,plot.size.y-1)])
		for polygon: PackedVector2Array in Geometry2D.intersect_polygons(outline,bounds):
			if polygon.size() < 3: continue
			marks.draw_colored_polygon(polygon,Color(VIEW,0.07))
			polygon.append(polygon[0])
			marks.draw_polyline(polygon,Color(VIEW,0.92),1.5,true)
	if Rect2(plot.position,plot.size).has_point(hover):
		var cell := location(hover)
		var f := floori(cell.y)
		if f >= first and f < first+count:
			if f < 0:
				var room: Dictionary = model.house.substructure.facility_at(-f,floori(cell.x))
				if not room.is_empty(): marks.draw_rect(Rect2(grid*Vector2(room.column,f+1),Vector2(grid.x.x*room.width,-grid.y.y)),VIEW,false,1.5)
				return
			var unit: int = model.house.layout.room_at(model.house,f,floori(cell.x))
			if unit >= 0:
				var col: int = model.house.layout.column_of(unit)
				var rect := Rect2(grid*Vector2(col,f+1),Vector2(grid.x.x*model.house.layout.width(unit),-grid.y.y))
				marks.draw_rect(rect,VIEW,false,1.5)
