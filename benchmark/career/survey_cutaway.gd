extends Control
const Surface = preload("res://career/survey_surface.gd")
const Plan = preload("res://career/floor_plan.gd")
var owner_map
var frontage := Surface.new()
var marks := Node2D.new()
var grid := Transform2D.IDENTITY

func setup(overview):
	owner_map = overview
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(frontage)
	frontage.setup(owner_map.data,true)
	add_child(marks)
	marks.draw.connect(draw_waits)
	hide()

func align():
	var b = owner_map.host.board
	var model = owner_map.data
	visible = model.mode != model.STRUCTURE
	if not visible: return
	# Board picking intersects the same z plane, including at oblique camera
	# angles. Orthographic projection makes the three sampled points affine.
	var base: Vector2 = b.camera.unproject_position(Vector3(0,0,4.06))
	var tile_x: Vector2 = b.camera.unproject_position(Vector3(Plan.TILE,0,4.06))-base
	var floor_up: Vector2 = b.camera.unproject_position(Vector3(0,b.H,4.06))-base
	grid = Transform2D(tile_x,floor_up,base)
	frontage.visible = model.mode != model.WAITS
	if frontage.visible:
		frontage.align(grid*Vector2(Plan.WEST,model.floors),tile_x,-floor_up)
	marks.visible = model.mode == model.WAITS
	if marks.visible: marks.queue_redraw()

func draw_waits():
	var board = owner_map.host.board
	Surface.draw_landings(marks,owner_map.data,grid,board.visible_low,board.visible_high,false)
