extends RefCounted
## Small pixel signs drawn on the game's own four-pixel planning grid.
const PAPER := Color("#d1e4db")
const GLASS := Color("#81ded0")
const GOLD := Color("#f2be78")
const ROSE := Color("#f4a792")
const SHADE := Color("#476865")
const DARK := Color("#192e33")

static func line(im: Image, a: Vector2i, b: Vector2i, color: Color, width := 2):
	for p in Geometry2D.bresenham_line(a,b):
		im.fill_rect(Rect2i(p,Vector2i(width,width)),color)

static func rect(im: Image, x: int, y: int, w: int, h: int, color: Color):
	im.fill_rect(Rect2i(x,y,w,h),color)

static func make(subject: String) -> Texture2D:
	var im := Image.create_empty(28,28,false,Image.FORMAT_RGBA8)
	im.fill(Color.TRANSPARENT)
	match subject:
		"Tower":
			rect(im,3,12,6,13,SHADE)
			rect(im,10,6,9,19,GLASS)
			rect(im,20,14,5,11,PAPER)
			rect(im,13,2,3,4,GOLD)
			for y in [9,14,19]: rect(im,12,y,5,2,DARK)
			rect(im,2,25,24,2,GOLD)
		"Inspect":
			for segment in [[8,4,15,4],[16,5,19,8],[19,9,19,14],[18,15,15,18],[8,18,14,18],[4,14,7,17],[4,8,4,13],[5,7,8,4]]:
				line(im,Vector2i(segment[0],segment[1]),Vector2i(segment[2],segment[3]),GLASS)
			line(im,Vector2i(17,17),Vector2i(23,23),GOLD,3)
			rect(im,8,8,4,2,PAPER)
		"Structure":
			for y in [6,14,22]: rect(im,3,y,22,3,PAPER if y == 22 else GLASS)
			for x in [5,20]: rect(im,x,8,3,14,SHADE)
			rect(im,8,2,13,3,GOLD)
		"Tenants":
			rect(im,3,7,22,16,PAPER)
			rect(im,5,9,18,12,SHADE)
			rect(im,9,2,10,6,GOLD)
			rect(im,11,4,6,3,DARK)
			rect(im,5,12,18,3,GLASS)
			rect(im,12,12,4,5,GOLD)
		"Transport":
			for x in [4,22]: rect(im,x,2,2,24,GLASS)
			rect(im,7,6,14,14,PAPER)
			rect(im,9,8,10,10,SHADE)
			rect(im,13,8,2,10,GOLD)
			rect(im,10,22,8,2,GOLD)
		"Underground":
			rect(im,2,5,24,3,PAPER)
			rect(im,4,9,3,12,GLASS)
			rect(im,6,19,17,3,GLASS)
			rect(im,20,14,3,6,GOLD)
			for x in [11,16]: rect(im,x,12,3,2,SHADE)
		"Remove":
			line(im,Vector2i(5,19),Vector2i(16,8),PAPER,4)
			line(im,Vector2i(14,4),Vector2i(23,13),ROSE,4)
			rect(im,3,23,12,2,GOLD)
		"Map":
			for segment in [[3,6,9,3],[9,3,16,7],[16,7,23,4],[23,4,23,21],[23,21,16,24],[16,24,9,20],[9,20,3,23],[3,23,3,6]]:
				line(im,Vector2i(segment[0],segment[1]),Vector2i(segment[2],segment[3]),PAPER)
			rect(im,9,6,2,13,GLASS)
			rect(im,16,9,2,13,GLASS)
			rect(im,18,10,3,3,GOLD)
		"Manage":
			for y in [5,13,21]: rect(im,3,y,22,2,PAPER)
			for p in [Vector2i(7,3),Vector2i(18,11),Vector2i(11,19)]: rect(im,p.x,p.y,4,6,GLASS)
		"Undo":
			line(im,Vector2i(4,12),Vector2i(10,6),GOLD)
			line(im,Vector2i(4,12),Vector2i(10,18),GOLD)
			rect(im,7,12,12,2,PAPER)
			rect(im,19,14,3,7,PAPER)
			rect(im,14,20,7,2,PAPER)
	return ImageTexture.create_from_image(im)
