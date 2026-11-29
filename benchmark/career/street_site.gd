extends RefCounted
## The empty parcel has a site crane and survey stakes behind its playable frontage.
const PAINT := Color("#d9a45d")
const BRACE := Color("#a4835b")
const STEEL := Color("#45616b")
const LAMP := Color("#f5c98a")

static func install(board, parent: Node3D):
	var parts: Array = []
	var x := -25.0
	var z := -6.6
	board.box(parts,x,.1,z,3.8,1.0,3.8,STEEL)
	for side in [-.74,.74]:
		for depth in [-.6,.6]: board.box(parts,x+side,7,z+depth,.2,14,.2,PAINT)
	for tier in 6:
		var y := 1.0+tier*2.15
		board.rod(parts,Vector3(x-.74,y,z+.6),Vector3(x+.74,y+2.15,z+.6),.14,BRACE)
		board.rod(parts,Vector3(x+.74,y,z+.6),Vector3(x-.74,y+2.15,z+.6),.14,BRACE)
	board.box(parts,x,13.9,z,2.3,.49,2.15,STEEL)
	board.box(parts,x-1.17,14.75,z,1.26,1.56,1.47,PAINT)
	board.box(parts,x-1.17,14.92,z+.75,1.1,.77,.09,Color("#739294"))
	board.box(parts,x-3.9,14.45,z,2.48,1.05,1.42,STEEL)
	for level in [14.3,15.15]: board.box(parts,x+2.3,level,z,16,.17,.59,PAINT)
	for span_index in 9:
		var left := x - 5.55 + span_index*1.73
		var rise := span_index%2 == 0
		board.rod(parts,Vector3(left,14.3 if rise else 15.15,z+.3),Vector3(left+1.73,15.15 if rise else 14.3,z+.3),.16,BRACE)
	board.rod(parts,Vector3(x,17.3,z),Vector3(x-4.5,15.14,z),.10,STEEL)
	board.rod(parts,Vector3(x,17.3,z),Vector3(x+8.7,15.14,z),.10,STEEL)
	board.box(parts,x,16.05,z,.33,2.48,.44,PAINT)
	board.box(parts,x,17.36,z,.35,.22,.32,LAMP)
	board.box(parts,x+6.65,14.03,z,.84,.36,.78,STEEL)
	board.box(parts,x+6.65,11.35,z,.08,5.4,.09,STEEL)
	board.box(parts,x+6.65,8.56,z,.43,.37,.35,PAINT)
	board.rod(parts,Vector3(x+6.65,8.46,z),Vector3(x+6.89,8.13,z),.13,STEEL)
	for sign_x in [-19.1,19.1]:
		board.box(parts,sign_x,.38,3.5,.17,1.14,.17,PAINT)
		board.box(parts,sign_x,.71,3.5,.33,.26,.28,LAMP)
	board.batch(parts,parent)
