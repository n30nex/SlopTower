extends Control

var history: Array[Vector2] = []
var capacity := 3000

func sample(active: int, queued: int):
	history.append(Vector2(active, queued))
	if history.size() > 100:
		history.pop_front()
	queue_redraw()

func _draw():
	for i in 3:
		var y := (size.y - 2) * i / 2.0
		draw_line(Vector2(0, y), Vector2(size.x, y), Color("#34454a"), 1)
	if history.size() < 2:
		return
	for series in 2:
		var points := PackedVector2Array()
		for i in history.size():
			var value := history[i][series]
			points.append(Vector2(size.x * i / 99.0, size.y - 2 - (size.y - 4) * value / capacity))
		draw_polyline(points, Color("#82d9c0") if series == 0 else Color("#f3b56f"), 2.0, true)
