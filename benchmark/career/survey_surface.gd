extends Node2D
## One batched RGBA tile atlas per view, independent of tenant and floor counts.
const SurveyShader = preload("res://career/survey_frontage.gdshader")
var data
var finish := ShaderMaterial.new()
var bound: ImageTexture

func setup(model, cutaway: bool):
	data = model
	finish.shader = SurveyShader
	finish.set_shader_parameter("cutaway",cutaway)
	finish.set_shader_parameter("swatches",data.palette)
	material = finish
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST

func align(origin: Vector2, tile_x: Vector2, floor_down: Vector2):
	transform = Transform2D(tile_x,floor_down,origin)
	if bound != data.atlas:
		bound = data.atlas
		finish.set_shader_parameter("room_states",bound)
		queue_redraw()

func _draw():
	if bound != null: draw_texture_rect(bound,Rect2(Vector2.ZERO,bound.get_size()),false)

static func draw_landings(canvas: CanvasItem, model, grid: Transform2D, low: int, high: int, survey: bool):
	var spacing := grid.y.length()
	var waits: bool = model.mode == model.WAITS
	var ladders := Color("#718c90") if waits else Color("#b3c7c5")
	for bank: Dictionary in model.banks:
		var bottom := maxi(low,bank.low)
		var top := mini(high,bank.high)
		if top < bottom: continue
		var column: float = float(bank.x)/model.Plan.TILE
		var shaft := grid * Vector2(column,bottom+0.24)
		var head := grid * Vector2(column,top+0.82)
		canvas.draw_line(shaft,head,Color(ladders,0.85),1.5 if survey else 2.0,true)
		for f in range(bottom,top+1):
			var at := grid * Vector2(column,f+0.48)
			var queued: Vector2i = model.waiting.get(Vector2i(bank.id,f),Vector2i.ZERO)
			if waits and queued.x > 0:
				var ink: Color = model.INKS[model.bank_ink(bank,f)]
				var radius := clampf(spacing*0.25,2.2,5.5)
				canvas.draw_circle(at,radius+1.0,Color("#192c31"),true,-1.0,true)
				canvas.draw_circle(at,radius,ink,true,-1.0,true)
				if not survey and spacing >= 24.0:
					var caption := "%d · %ds" % [queued.x,queued.y]
					var font := ThemeDB.fallback_font
					var extent := font.get_string_size(caption,HORIZONTAL_ALIGNMENT_LEFT,-1,15)
					var edge := at+Vector2(radius+4,-extent.y*0.5)
					canvas.draw_rect(Rect2(edge-Vector2(2,0),extent+Vector2(5,0)),Color("#192c31"))
					canvas.draw_string(font,edge+Vector2(1,font.get_ascent(15)),caption,HORIZONTAL_ALIGNMENT_LEFT,-1,15,ink)
			elif spacing >= 3.2:
				var open: bool = bank.active and bank.stops[f]
				var ink: Color = model.INKS[model.bank_ink(bank,f)] if waits else ladders
				var half_width := clampf(grid.x.length() * 0.22,1.5,4.5)
				if open:
					canvas.draw_line(at-Vector2(half_width,0),at+Vector2(half_width,0),ink,1.6)
				elif waits and spacing >= 8.0:
					canvas.draw_line(at-Vector2(2,2),at+Vector2(2,2),ink,1.4,true)
