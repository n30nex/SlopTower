extends "res://career/art/interior_rooms.gd"
## Three parts of one suite: a window settee, a writing alcove and a bedroom.
## All furnishings in a bay, including the movable ornament, share one surface.
const ASH := Color("#c99872")
const ECRU := Color("#ead8ae")
const REED := Color("#658764")
const FERN := Color("#346857")
const GLASS_BLUE := Color("#8fc2c7")
const WEAVE := Color("#b9573e")

func bake_home(owned: bool, room: String, night: bool, material: Material) -> ArrayMesh:
	match room:
		"Window": window_room(owned)
		"Study": sitting_room(owned,night)
		"Bedroom": bedroom(owned)
	return finish(material)

func window_room(owned: bool):
	# Stepped window head, casement bars and a deep, projecting sill.
	plaque(-.27,1.90,-2.67,2.83,1.12,.16,.20,WALNUT)
	plaque(-.27,1.90,-2.57,2.66,.96,.065,.14,GLASS_BLUE,SOFT_LIGHT)
	for across in [-.76,.28]:
		box(across,1.90,-2.51,.065,.96,.075,ASH)
	box(-.27,2.12,-2.51,2.64,.055,.075,ASH)
	box(-.27,1.38,-2.49,2.99,.13,.42,ASH)
	if owned:
		for side in [-1,1]:
			for fold in 3:
				var x: float = -.27+side*(1.10+fold*.10)
				plaque(x,1.92+fold*.022,-2.37+fold*.036,.16,1.10+fold*.055,.075,.038,[FERN,REED,FERN][fold])
		window_chime(.83,2.56,-1.84)
		window_herbs(-1.39,1.45,-2.42)

	# The cushion is centred under the career residents' sleeping anchor.
	sleeping_berth(0,-.82,2.75,owned,true)
	plaque(0,1.22,-1.90,2.74,.76,.25,.16,PETROL if owned else REED)
	for side in [-1,1]:
		plaque(side*1.33,1.025,-1.00,.19,.55,1.82,.085,ASH)
	if owned:
		plaque(-.60,1.14,-1.53,.85,.35,.47,.13,PETROL)
		plaque(.30,1.13,-1.59,.77,.34,.44,.13,MAIZE)
		box(.30,1.13,-1.36,.13,.20,.025,LINEN)
		# House slippers left beside the bed.
		for side in [-1,1]:
			plaque(1.53+side*.12,.205,-.06,.19,.10,.40,.045,TEAL)
			box(1.53+side*.12,.267,-.07,.17,.035,.13,MINT)
		side_table(1.64,-1.31)
		cup(1.62,.85,-1.31,TEAL)
	else:
		for x in [-.58,.50]:
			plaque(x,1.13,-1.56,.93,.29,.48,.10,ECRU)
		listing_easel(1.62,-.79)

func sleeping_berth(x: float, z: float, width: float, owned: bool, settee := false):
	box(x,.29,z,width-.34,.25,1.97,WALNUT)
	plaque(x,.49,z,width+.09,.22,2.44,.075,ASH)
	plaque(x,.73,z,width,.32,2.38,.09,PETROL if owned else REED)
	plaque(x,.937,z,width-.04,.19,2.33,.085,ECRU)
	# The deep front turn-down reads from street scale, with a woven stripe on the face.
	var blanket := (WEAVE if settee else NAVY) if owned else LINEN
	var cover_width := width*(.56 if settee else .94)
	var throw_x := x-width*.14 if settee else x
	box(throw_x,1.047,z+.63,cover_width,.065,.95,blanket)
	plaque(throw_x,.86,z+1.160,cover_width,.42,.085,.034,blanket)
	box(throw_x,.735,z+1.210,cover_width-.06,.037,.016,MAIZE if owned else REED)
	if owned:
		var weave := ECRU if settee else MINT
		for i in 5:
			var cx := throw_x+(i-2)*cover_width*.16
			panel(PackedVector2Array([Vector2(cx-.079,.90),Vector2(cx,.99),Vector2(cx+.079,.90),Vector2(cx,.81)]),z+1.213,.013,weave)
		for at_z in [.73,.91]:
			box(throw_x,1.085,z+at_z,cover_width-.05,.013,.036,weave)

func listing_easel(x: float, z: float):
	for side in [-1,1]:
		rail(Vector3(x+side*.35,.15,z+.15),Vector3(x+side*.20,1.54,z),.047,WALNUT)
	rail(Vector3(x,.15,z-.40),Vector3(x,1.52,z),.043,WALNUT)
	plaque(x,1.33,z,.89,.82,.12,.055,ASH)
	box(x,1.33,z+.071,.76,.67,.035,PETROL)
	# An original miniature floor plan with an open door in the lower partition.
	for mark_x in [-.28,.28]: box(x+mark_x,1.35,z+.095,.033,.42,.012,ECRU)
	for mark_y in [1.14,1.56]: box(x,mark_y,z+.095,.56,.035,.012,ECRU)
	box(x-.03,1.45,z+.095,.032,.22,.012,ECRU)
	box(x+.115,1.34,z+.095,.31,.032,.012,ECRU)
	box(x-.19,1.06,z+.095,.18,.036,.012,MAIZE)

func side_table(x: float, z: float):
	upright(x,z,.15,.21,.27,.27,WALNUT)
	upright(x,z,.21,.76,.077,.056,ASH)
	upright(x,z,.76,.85,.34,.34,ASH)

func window_chime(x: float, y: float, z: float):
	# The bracket stays still. Joint 5 swings the strings and reed tubes as a unit.
	rail(Vector3(x,y,-2.54),Vector3(x,y,z),.026,WALNUT)
	joint(5,Vector2(x,y))
	rail(Vector3(x,y,z),Vector3(x,y-.20,z),.018,GOLD,METAL)
	rail(Vector3(x-.30,y-.20,z),Vector3(x+.30,y-.20,z),.032,WALNUT)
	for reed in 3:
		var rx := x+(reed-1)*.22
		var bottom := y-.66-reed*.115
		rail(Vector3(rx,y-.20,z),Vector3(rx,y-.40,z),.012,LINEN)
		upright(rx,z,bottom,y-.40,.043,.043,GOLD if reed!=1 else COPPER,METAL)
	rail(Vector3(x+.07,y-.20,z+.07),Vector3(x+.07,y-1.01,z+.07),.012,ECRU)
	panel(PackedVector2Array([Vector2(x-.03,y-.99),Vector2(x+.16,y-.93),Vector2(x+.16,y-1.10),Vector2(x+.04,y-1.23)]),z+.08,.030,CORAL)
	joint()

func bedroom(owned: bool):
	sleeping_berth(-.13,-.82,2.02,owned)
	plaque(-.13,.99,-2.12,2.03,.75,.16,.12,WALNUT)
	plaque(-.13,1.15,-1.60,1.12,.30,.49,.10,MINT if owned else LINEN)
	# A solid desk cheek, tapered trestle and a round stool leave the front aisle open.
	box(1.32,.88,-1.15,1.00,.13,1.12,ASH)
	box(1.70,.53,-1.15,.13,.64,.99,WALNUT)
	rail(Vector3(.94,.15,-.73),Vector3(1.04,.83,-.89),.061,WALNUT)
	rail(Vector3(.94,.15,-1.58),Vector3(1.04,.83,-1.47),.061,WALNUT)
	upright(1.37,-.19,.61,.70,.30,.30,TEAL)
	for leg in [-1,1]:
		rail(Vector3(1.37+leg*.20,.15,-.16),Vector3(1.37+leg*.13,.61,-.16),.039,WALNUT)
	if owned:
		garden_print(-.17,1.95,-2.39)
		window_herbs(1.35,.95,-1.40)
		box(1.20,.979,-.83,.51,.059,.32,NAVY)
		box(1.20,1.026,-.86,.45,.035,.25,MAIZE)
	else:
		# Three upholstery swatches on clean unpainted display boards.
		for swatch in 3:
			var x := -.70+swatch*.55
			box(x,1.82,-2.44,.48,.70,.10,ASH)
			box(x,1.85,-2.377,.38,.49,.035,[REED,LINEN,MAIZE][swatch])
		box(1.26,.97,-1.09,.49,.045,.37,ECRU)

func sitting_room(owned: bool, night: bool):
	# A compact pullout and a long, low record cabinet leave the central room sign visible.
	var upholstery := Color("#4b8883") if owned else Color("#9aa888")
	plaque(.95,.48,-1.95,1.91,.56,.70,.064,ASH)
	for x in [.17,1.72]: box(x,.22,-1.89,.12,.15,.48,WALNUT)
	box(.95,.48,-1.578,1.67,.40,.035,WALNUT)
	for doors in [-1,1]:
		box(.95+doors*.42,.48,-1.55,.78,.34,.042,ASH)
		box(.95+doors*.12,.55,-1.516,.12,.038,.025,GOLD,METAL)
	var seat_x := -.22
	box(seat_x,.37,-1.10,1.52,.41,1.10,WALNUT)
	plaque(seat_x,.64,-1.11,1.54,.25,1.12,.095,upholstery)
	plaque(seat_x,1.00,-1.61,1.52,.70,.22,.14,upholstery)
	for side in [-1,1]:
		plaque(seat_x+side*.76,.84,-1.06,.17,.46,.96,.070,ASH)
	if owned and night:
		# The extension slides into the seat by day. Three residents can sleep in three separate bays.
		box(seat_x,.38,-.15,1.42,.32,1.22,WALNUT)
		plaque(seat_x,.76,-.76,1.53,.28,2.32,.09,ECRU)
		plaque(seat_x,.96,-1.62,1.05,.25,.48,.09,LINEN)
		box(seat_x,.922,-.10,1.48,.055,.87,NAVY)
		for at_z in [.13,.23]: box(seat_x,.956,at_z,1.44,.013,.034,MINT)
	elif owned:
		plaque(seat_x-.19,.94,-1.43,.60,.32,.16,.07,MAIZE)
		box(seat_x-.19,.94,-1.34,.16,.14,.02,ECRU)
	# The showroom has sample binders, the family has a turntable and an LP leaning beside it.
	if owned:
		box(1.03,.81,-1.82,.83,.105,.56,NAVY)
		upright(1.02,-1.82,.866,.887,.21,.21,INK,GLAZE)
		upright(1.02,-1.82,.888,.896,.067,.067,MAIZE)
		rail(Vector3(1.34,.93,-1.92),Vector3(1.23,.90,-1.74),.021,STEEL,METAL)
		box(1.60,1.02,-2.13,.42,.49,.058,ECRU)
		disk(1.59,1.03,-2.087,.14,.023,CORAL)
	else:
		for i in 3:
			box(.74+i*.14,.91,-1.90,.12,.27+i*.035,.26,[LINEN,REED,GOLD][i])
			box(.74+i*.14,.89,-1.758,.068,.032,.012,ECRU)
	# A low paper globe lamp is legible against the background below the wayfinding sign.
	upright(-1.38,-1.75,.15,.22,.23,.23,WALNUT)
	upright(-1.38,-1.75,.22,1.05,.045,.033,GOLD,METAL)
	orb(Vector3(-1.38,1.20,-1.75),Vector3(.45,.38,.45),ECRU,SOFT_LIGHT)
	upright(-1.38,-1.75,1.38,1.405,.067,.067,GOLD,METAL)

func window_herbs(x: float, base: float, z: float):
	upright(x,z,base,base+.27,.125,.18,CLAY)
	upright(x,z,base+.23,base+.30,.19,.19,COPPER)
	for i in 5:
		var dx := (i-2)*.105
		var tip := Vector3(x+dx*1.55,base+.54+.08*(2-absi(i-2)),z+dx*.29)
		var stem := Vector3(x,base+.26,z)
		rail(stem,tip,.019,FERN)
		var leaf := Vector2(tip.x,tip.y)
		panel(PackedVector2Array([leaf,leaf+Vector2(dx*.43-.065,.08),leaf+Vector2(dx*.95,.21),leaf+Vector2(dx*.48+.068,.12)]),tip.z,.042,REED if i%2==0 else FERN)

func garden_print(x: float, y: float, z: float):
	# Original still life in three painted shapes, raised only enough to avoid z-fighting.
	box(x,y,z,1.51,.98,.14,WALNUT)
	box(x,y,z+.083,1.38,.86,.054,ECRU)
	disk(x+.33,y+.15,z+.126,.189,.025,MAIZE)
	panel(PackedVector2Array([Vector2(x-.60,y-.31),Vector2(x-.53,y+.27),Vector2(x-.30,y+.13),Vector2(x-.12,y-.29)]),z+.149,.025,FERN)
	panel(PackedVector2Array([Vector2(x-.28,y-.31),Vector2(x-.10,y+.19),Vector2(x+.11,y+.17),Vector2(x+.27,y-.31)]),z+.170,.025,WEAVE)
	box(x+.35,y-.22,z+.152,.42,.082,.026,PETROL)
