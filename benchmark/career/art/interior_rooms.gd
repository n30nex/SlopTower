extends "res://career/art/interior_mesh.gd"
## Original furnishings in room-local coordinates. +Z faces the cutaway.
## Occupied desk, dining and bed positions match the career actors' anchors.
const INK := Color("#253b42")
const PETROL := Color("#226666")
const TEAL := Color("#368e88")
const MINT := Color("#88c9ac")
const SKY := Color("#92bcc8")
const NAVY := Color("#344e69")
const LINEN := Color("#f3e5c7")
const PEARL := Color("#fff3d4")
const MAIZE := Color("#e7b95b")
const GOLD := Color("#c9954c")
const COPPER := Color("#bd7350")
const CORAL := Color("#da755d")
const CLAY := Color("#945440")
const WALNUT := Color("#654937")
const ROSE := Color("#b27581")
const IRON := Color("#405355")
const STEEL := Color("#91a3a0")
const STAGE_LAMP := 5

func bake(kind: String, accent: bool, material: Material) -> ArrayMesh:
	if accent:
		dress(kind)
	else:
		match kind:
			"Lobby": reception()
			"Hotel": hotel()
			"Apartment": apartment()
			"Office": studio()
			"Café": coffee_bar()
			"Shop": boutique()
			"Music Hall": bandstand()
			"Fit-out": fitting_out()
	return finish(material)

func fitting_out():
	# Exposed galvanized wall studs and fresh boards waiting to be fixed in place.
	for x in [-6.85,-5.60,-4.35]:
		box(x,1.47,-2.48,.11,2.55,.18,STEEL,METAL)
		box(x+.07,1.47,-2.55,.085,2.55,.32,IRON,METAL)
	for y in [.22,2.76]: box(-5.60,y,-2.48,2.68,.11,.23,STEEL,METAL)
	rail(Vector3(-6.8,.30,-2.35),Vector3(-4.36,2.69,-2.35),.041,GOLD,METAL)
	panel(PackedVector2Array([Vector2(-6.50,.15),Vector2(-4.96,.15),Vector2(-4.75,1.81),Vector2(-6.29,1.81)]),-1.36,.13,WALNUT)
	panel(PackedVector2Array([Vector2(-6.33,.15),Vector2(-5.08,.15),Vector2(-4.94,1.57),Vector2(-6.19,1.57)]),-1.22,.09,LINEN)
	# A pair of folding trestles supports the print table.
	for x in [-2.55,.38]:
		for z in [-.42,.57]:
			for side in [-1,1]:
				rail(Vector3(x+side*.50,.15,z),Vector3(x+side*.13,1.18,z),.092,GOLD)
			box(x,.67,z,.60,.09,.09,WALNUT)
		box(x,1.17,.075,.48,.15,1.30,CLAY)
	box(-1.09,1.25,.10,4.72,.13,1.49,WALNUT)
	box(-1.09,1.33,.10,4.82,.065,1.55,LINEN)
	# A drawing hangs over the front edge, with a floor outline and divider marks.
	box(-.72,1.375,.33,1.79,.024,1.03,PETROL)
	box(-.72,1.06,.874,1.79,.62,.035,PETROL)
	for x in [-1.45,-.92,.02]: box(x,1.075,.898,.025,.31,.016,LINEN)
	for y in [.92,1.23]: box(-.72,y,.899,1.49,.024,.018,LINEN)
	box(-1.19,1.09,.900,.50,.022,.018,LINEN)
	box(-.21,1.09,.900,.42,.022,.018,LINEN)
	for x in [-2.71,-2.40]:
		rail(Vector3(x,1.48,-.37),Vector3(x,1.48,.67),.114,LINEN)
		disk(x,1.48,.676,.054,.018,WALNUT)
	# A metal paint pail and the three-legged work light stand clear of the table.
	upright(2.15,.78,.14,.75,.34,.37,TEAL,GLAZE)
	upright(2.15,.78,.69,.76,.386,.386,STEEL,METAL)
	upright(2.15,.78,.759,.779,.33,.33,MAIZE)
	rail(Vector3(1.82,.68,.81),Vector3(1.94,1.01,.81),.025,STEEL,METAL)
	rail(Vector3(1.94,1.01,.81),Vector3(2.36,1.01,.81),.025,STEEL,METAL)
	rail(Vector3(2.36,1.01,.81),Vector3(2.48,.68,.81),.025,STEEL,METAL)
	for toe in [Vector3(3.72,.15,.94),Vector3(5.28,.15,.94),Vector3(4.50,.15,-.26)]:
		rail(toe,Vector3(4.50,.86,.47),.064,IRON,METAL)
	upright(4.50,.47,.43,2.28,.061,.053,STEEL,METAL)
	upright(4.50,.47,1.21,1.34,.091,.091,GOLD,METAL)
	plaque(4.50,2.26,.43,1.20,.78,.35,.095,GOLD,METAL)
	plaque(4.50,2.26,.64,1.01,.60,.080,.060,INK)
	plaque(4.50,2.26,.69,.88,.47,.055,.025,PEARL,LIT)
	for x in [4.24,4.50,4.76]: box(x,2.26,.73,.027,.48,.024,STEEL,METAL)
	for x in [4.18,4.82]: box(x,2.72,.42,.067,.26,.10,IRON,METAL)
	box(4.50,2.85,.42,.70,.060,.10,IRON,METAL)

func clock_face(x: float, y: float, z: float):
	disk(x,y,z,.55,.15,INK)
	disk(x,y,z+.08,.52,.08,GOLD,METAL)
	disk(x,y,z+.13,.455,.035,LINEN,SOFT_LIGHT)
	for i in 12:
		var direction := Vector3(sin(i*TAU/12),cos(i*TAU/12),0)
		var middle := Vector3(x,y,z+.16)
		rail(middle+direction*(.34 if i%3==0 else .37),middle+direction*.421,.018 if i%3==0 else .011,INK)
	for hand in [2,1]:
		joint(hand,Vector2(x,y))
		var front: float = z+.17+(2-hand)*.018
		rail(Vector3(x,y-.045,front),Vector3(x,y+(.26 if hand==2 else .37),front),.026 if hand==2 else .018,INK if hand==2 else CLAY)
	joint()
	disk(x,y,z+.21,.04,.025,GOLD,METAL)

func suitcase(x: float, y: float, z: float, w: float, h: float, d: float, leather: Color):
	plaque(x,y,z,w,h,d,.09,leather)
	for side in [-1,1]:
		box(x+side*w*.30,y,z+d*.5+.012,w*.062,h*.96,.022,GOLD)
		box(x+side*w*.30,y+.022,z+d*.5+.033,w*.10,h*.12,.035,LINEN,METAL)
	var top := y+h*.5
	for side in [-1,1]: box(x+side*w*.105,top+.048,z,.035,.098,.065,INK)
	box(x,top+.095,z,w*.24,.045,.065,INK)

func reception():
	# Fluted oak concierge desk with a brass bell and a key pigeonhole behind it.
	plaque(-.93,.67,-.94,2.02,1.02,.93,.12,WALNUT)
	for i in 9: box(-1.72+i*.198,.67,-.46,.062,.83,.042,COPPER)
	plaque(-.93,1.215,-.91,2.18,.15,1.12,.065,LINEN,GLAZE)
	box(-.93,.27,-.43,1.97,.086,.045,GOLD,METAL)
	upright(-.42,-.80,1.30,1.36,.14,.14,INK)
	orb(Vector3(-.42,1.365,-.80),Vector3(.25,.15,.24),GOLD,METAL)
	upright(-.42,-.80,1.41,1.48,.035,.035,GOLD,METAL)
	plaque(-1.52,1.36,-.81,.47,.16,.12,.03,PETROL)
	clock_face(-1.33,1.98,-2.11)
	for i in 3:
		var key_x := -.61+i*.28
		box(key_x,1.74,-2.10,.23,.22,.32,INK)
		rail(Vector3(key_x,1.71,-1.93),Vector3(key_x,1.80,-1.93),.022,GOLD,METAL)
	# Bell cart: a curved brass arch, four casters, a timber deck and piled cases.
	var x := 1.12
	for side in [-1,1]:
		for z in [-1.08,-.36]:
			disk(x+side*.57,.31,z,.145,.12,INK)
			disk(x+side*.57,.31,z+.073,.062,.022,STEEL,METAL)
	plaque(x,.52,-.72,1.55,.16,1.0,.07,GOLD,METAL)
	box(x,.62,-.72,1.44,.095,.91,CLAY)
	for z: float in [-1.04,-.46]:
		var last := Vector3(x-.69,.64,z)
		for bend in 17:
			var a := PI-bend*PI/16
			var at := Vector3(x+.69*cos(a),1.72+.57*sin(a),z)
			rail(last,at,.039,GOLD,METAL)
			last = at
		rail(last,Vector3(x+.69,.64,z),.039,GOLD,METAL)
	rail(Vector3(x,2.29,-1.05),Vector3(x,2.29,-.46),.047,GOLD,METAL)
	suitcase(x,.88,-.68,1.10,.45,.60,PETROL)
	suitcase(x-.12,1.29,-.70,.77,.31,.49,CLAY)

func mattress(fabric: Color, runner: Color):
	plaque(0,.48,-.80,2.72,.61,2.89,.15,fabric)
	plaque(0,.84,-.83,2.68,.30,2.83,.10,LINEN)
	box(0,.994,-.58,2.60,.075,1.55,PEARL)
	box(0,1.041,.02,2.64,.08,.63,runner)
	for x in [-.68,.68]:
		orb(Vector3(x,1.041,-1.69),Vector3(1.06,.30,.67),LINEN)
	for z in [-.16,.21]:
		box(0,1.087,z,2.60,.015,.039,MAIZE)

func hotel():
	plaque(0,.88,-2.32,2.99,.93,.22,.29,NAVY)
	for i in 7:
		plaque(-1.18+i*.39,.91,-2.17,.37,.82,.10,.15,PETROL if i%2==0 else TEAL)
	mattress(NAVY,TEAL)
	for edge in [-1,1]: box(edge*1.16,.53,.69,.19,.35,.055,GOLD,METAL)
	# A folded luggage stand and overnight case beside the guest bed.
	for z in [-1.35,-.79]:
		rail(Vector3(1.43,.17,z),Vector3(2.01,.87,z),.034,GOLD,METAL)
		rail(Vector3(2.01,.17,z),Vector3(1.43,.87,z),.034,GOLD,METAL)
	box(1.72,.88,-1.07,.66,.085,.72,INK)
	suitcase(1.72,1.14,-1.07,.67,.43,.54,CLAY)
	reading_lamp(-1.64,-1.66)

func frame_mesh(material: Material) -> ArrayMesh:
	plaque(0,0,-.144,3.91,1.39,.14,.055,WALNUT)
	box(0,0,-.056,3.82,1.30,.042,GOLD,METAL)
	box(0,0,-.024,3.75,1.265,.018,LINEN)
	return finish(material)

func reading_lamp(x: float, z: float):
	upright(x,z,.15,.24,.21,.21,INK)
	upright(x,z,.24,1.75,.038,.031,GOLD,METAL)
	rail(Vector3(x,1.71,z),Vector3(x-.16,1.91,z+.10),.031,GOLD,METAL)
	cone(Vector3(x-.16,1.66,z+.10),Vector3(x-.16,1.93,z+.10),.23,.13,LINEN,SOFT_LIGHT)

func apartment():
	plaque(0,.85,-2.28,2.91,1.20,.20,.16,WALNUT)
	for i in 9: box(-1.24+i*.31,.98,-2.148,.18,.64,.053,COPPER)
	mattress(CLAY,ROSE)
	for i in 7: box(-1.08+i*.36,1.089,.01,.085,.016,.53,LINEN)
	# A household's open book ledge and geometric wall textile.
	for row in 2:
		var height := 1.81+.49*row
		box(-.84,height,-2.59,1.85,.087,.42,WALNUT)
		for i in 5:
			var h := .21+.043*posmod(i*3+row,4)
			var colors := [CLAY,TEAL,LINEN,NAVY,MAIZE]
			box(-1.54+i*.20,height+.05+h*.5,-2.56,.15,h,.23,colors[(i+row)%5])
			box(-1.54+i*.20,height+.12,-2.435,.095,.026,.02,LINEN)
	box(.86,2.19,-2.61,1.64,1.27,.11,WALNUT)
	box(.86,2.19,-2.54,1.51,1.13,.055,LINEN)
	disk(1.10,2.36,-2.496,.30,.025,CORAL)
	panel(PackedVector2Array([Vector2(.13,1.73),Vector2(.64,2.23),Vector2(1.02,1.83),Vector2(1.37,2.08),Vector2(1.56,1.70)]),-2.46,.024,PETROL)
	upright(1.70,-.99,.15,.70,.24,.22,TEAL,GLAZE)
	upright(1.70,-.99,.70,.77,.37,.37,WALNUT)
	orb(Vector3(1.70,1.00,-1.02),Vector3(.27,.40,.27),PETROL,GLAZE)
	upright(1.70,-1.02,1.13,1.26,.088,.080,PETROL,GLAZE)
	mobile(-1.61,3.22,-.76)

func mobile(x: float, y: float, z: float):
	upright(x,z,y,y+.22,.022,.022,GOLD,METAL)
	joint(5,Vector2(x,y))
	rail(Vector3(x,y,z),Vector3(x,y-.21,z),.015,GOLD,METAL)
	rail(Vector3(x-.32,y-.26,z),Vector3(x+.42,y-.16,z),.018,GOLD,METAL)
	for i in 3:
		var sx := x-.30+i*.33
		var low := y-.51-(i%2)*.17
		rail(Vector3(sx,y-.23,z),Vector3(sx,low,z),.013,GOLD,METAL)
		disk(sx,low-.085,z,.10 if i != 1 else .14,.035,[CORAL,MAIZE,TEAL][i])
	joint()

func chair(x: float, z: float, seat: Color, side := 0):
	plaque(x,.56,z,.69,.18,.68,.075,seat)
	if side == 0:
		plaque(x,.93,z+.27,.71,.52,.14,.12,seat)
	else:
		box(x+side*.29,.91,z,.105,.48,.62,seat)
	for dx in [-.24,.24]:
		for dz in [-.20,.20]:
			rail(Vector3(x+dx*1.14,.16,z+dz*1.14),Vector3(x+dx,.51,z+dz),.034,WALNUT)

func studio():
	# Cantilevered drafting desk, active monitor, off-axis task lamp and swivel chair.
	plaque(0,1.00,-.71,2.74,.17,1.42,.08,LINEN)
	for x in [-1.06,1.06]:
		box(x,.60,-1.04,.14,.80,.50,IRON,METAL)
		box(x,.20,-.73,.24,.085,1.02,IRON,METAL)
	chair(0,.51,PETROL)
	box(.06,1.13,-1.10,.63,.072,.38,IRON,METAL)
	box(.06,1.35,-1.19,.12,.41,.10,IRON,METAL)
	plaque(.06,1.63,-1.17,1.34,.86,.15,.08,INK)
	plaque(.06,1.63,-1.084,1.18,.66,.025,.034,TEAL,SOFT_LIGHT)
	box(-.365,1.64,-1.062,.17,.56,.015,NAVY)
	for i in 3: box(-.365,1.79-i*.113,-1.047,.127,.029,.010,LINEN)
	var pts := [Vector3(-.18,1.43,-1.047),Vector3(.04,1.58,-1.047),Vector3(.20,1.52,-1.047),Vector3(.47,1.81,-1.047)]
	for i in 3: rail(pts[i],pts[i+1],.018,MINT,SOFT_LIGHT)
	box(.02,1.108,-.37,.78,.038,.28,INK)
	for i in 3: box(.02,1.13,-.44+i*.077,.67,.009,.02,STEEL)
	upright(.99,-.89,1.09,1.14,.16,.16,IRON,METAL)
	rail(Vector3(.99,1.14,-.89),Vector3(1.16,1.67,-.9),.030,GOLD,METAL)
	rail(Vector3(1.16,1.67,-.90),Vector3(.83,1.90,-.80),.027,GOLD,METAL)
	cone(Vector3(.78,1.74,-.72),Vector3(.85,1.91,-.82),.14,.073,MAIZE)
	# Filing pedestal with an oscillating-blade desk fan.
	plaque(-1.70,.72,-1.16,.69,1.03,.71,.06,PETROL)
	for y in [.48,.79,1.055]:
		box(-1.70,y,-.79,.57,.20,.055,TEAL)
		box(-1.70,y+.02,-.752,.19,.04,.026,GOLD,METAL)
	var fx := -1.64
	var fy := 1.83
	upright(fx,-1.02,1.24,1.59,.078,.047,IRON,METAL)
	disk(fx,fy,-1.05,.387,.105,NAVY)
	disk(fx,fy,-.984,.347,.038,STEEL,METAL)
	disk(fx,fy,-.952,.307,.029,INK)
	joint(3,Vector2(fx,fy))
	for i in 3:
		var blade := PackedVector2Array()
		for p: Vector2 in [Vector2(-.024,.037),Vector2(-.052,.20),Vector2(.043,.294),Vector2(.176,.235),Vector2(.139,.150),Vector2(.044,.036)]:
			blade.append(Vector2(fx,fy)+p.rotated(TAU*i/3.0))
		panel(blade,-.918,.026,MINT)
	joint()
	disk(fx,fy,-.884,.061,.046,GOLD,METAL)

func cup(x: float, y: float, z: float, ink: Color):
	upright(x,z,y,y+.025,.14,.14,LINEN,GLAZE)
	upright(x,z,y+.03,y+.18,.078,.10,ink,GLAZE)
	upright(x,z,y+.179,y+.19,.077,.077,WALNUT)
	var center := Vector3(x+.096,y+.108,z)
	var previous := center+Vector3(0,.049,0)
	for step in range(1,7):
		var angle := step*PI/6
		var at := center+Vector3(sin(angle)*.068,cos(angle)*.049,0)
		rail(previous,at,.014,ink,GLAZE)
		previous = at

func vapor(x: float, y: float, z: float):
	joint(4,Vector2(x,y))
	for strand in 2:
		var previous := Vector3(x-.037+strand*.091,y,z)
		for segment in range(1,8):
			var t := segment/7.0
			var at := Vector3(x-.037+strand*.091+sin(t*5.7+strand)*.063,y+t*(.40+strand*.10),z+t*.031)
			cone(previous,at,.014*(1.08-.36*t),.014*(1.08-.53*t),LINEN,SOFT_LIGHT,6)
			previous = at
	joint()

func pendant(x: float, z: float, bottom: float, color: Color):
	upright(x,z,bottom+.29,3.48,.019,.019,INK)
	upright(x,z,bottom+.26,bottom+.38,.070,.058,GOLD,METAL)
	upright(x,z,bottom+.032,bottom+.28,.32,.099,color)
	upright(x,z,bottom,bottom+.031,.305,.31,PEARL,LIT)

func coffee_bar():
	# Espresso machine and cup warmers are behind the dining table and both diners.
	plaque(0,.82,-2.09,3.72,1.29,.77,.11,TEAL)
	for i in 11: box(-1.66+i*.334,.82,-1.68,.135,1.04,.031,PETROL)
	plaque(0,1.50,-2.04,3.89,.14,.92,.061,LINEN,GLAZE)
	plaque(-.26,1.976,-2.13,1.88,.80,.56,.18,CORAL,GLAZE)
	plaque(-.26,1.93,-1.826,1.61,.44,.067,.07,INK)
	box(-.26,1.625,-1.68,1.69,.07,.49,STEEL,METAL)
	for i in 2:
		var x := -.63+i*.75
		upright(x,-1.76,1.94,2.04,.11,.12,GOLD,METAL)
		rail(Vector3(x,1.96,-1.75),Vector3(x+.19,1.94,-1.63),.029,INK)
		cup(x,1.66,-1.58,PEARL)
		disk(x,2.19,-1.817,.084,.05,LINEN,GLAZE)
		rail(Vector3(x,2.19,-1.78),Vector3(x+.035,2.225,-1.78),.009,INK)
	rail(Vector3(.60,2.07,-1.87),Vector3(.78,1.80,-1.54),.026,STEEL,METAL)
	upright(.80,-1.55,1.58,1.81,.11,.10,STEEL,METAL)
	vapor(.80,1.82,-1.55)
	for i in 2:
		var x := 1.15+i*.35
		upright(x,-2.03,1.565,1.97+i*.09,.13,.13,MAIZE if i==0 else CLAY,GLAZE)
		upright(x,-2.03,1.97+i*.09,2.015+i*.09,.14,.14,INK)
	# Round pedestal table and side-facing bistro seats keep the actual dining poses.
	upright(0,-.51,.16,.25,.35,.32,INK,METAL)
	upright(0,-.51,.24,.95,.089,.087,GOLD,METAL)
	cone(Vector3(0,.94,-.51),Vector3(0,1.055,-.51),.70,.75,WALNUT)
	upright(0,-.51,1.055,1.085,.74,.74,LINEN,GLAZE)
	for side in [-1,1]: chair(side*1.36,-.53,CLAY,side)
	cup(-.28,1.09,-.48,PETROL)
	cup(.31,1.09,-.51,CORAL)
	vapor(-.28,1.29,-.48)
	pendant(-1.48,-1.91,2.24,MAIZE)
	pendant(1.39,-1.95,2.37,CORAL)

func garment(x: float, y: float, z: float, scale: float, ink: Color):
	var outline := PackedVector2Array()
	for p: Vector2 in [Vector2(-.20,.42),Vector2(-.09,.49),Vector2(.09,.49),Vector2(.20,.42),
			Vector2(.34,.18),Vector2(.21,.10),Vector2(.16,.18),Vector2(.21,-.45),
			Vector2(-.21,-.45),Vector2(-.16,.18),Vector2(-.21,.10),Vector2(-.34,.18)]:
		outline.append(Vector2(x,y)+p*scale)
	panel(outline,z,.095,ink)
	var collar := PackedVector2Array([Vector2(x-.10*scale,y+.46*scale),Vector2(x+.10*scale,y+.46*scale),Vector2(x,y+.31*scale)])
	panel(collar,z+.062,.018,LINEN)
	for i in 3: disk(x,y+(.22-i*.17)*scale,z+.071,.017*scale,.021,GOLD)

func boutique():
	# Cut-and-sewn silhouettes, cloth-wrapped dress form and a weighted brass rack.
	for x in [-1.89,.38]:
		box(x,.205,-1.36,.43,.10,.61,IRON)
		upright(x,-1.37,.24,2.05,.041,.041,GOLD,METAL)
	rail(Vector3(-1.95,2.05,-1.37),Vector3(.44,2.05,-1.37),.049,GOLD,METAL)
	for i in 4:
		var x := -1.63+i*.54
		rail(Vector3(x,2.05,-1.37),Vector3(x,1.86,-1.37),.016,GOLD,METAL)
		rail(Vector3(x-.18,1.76,-1.35),Vector3(x,1.87,-1.35),.019,WALNUT)
		rail(Vector3(x,1.87,-1.35),Vector3(x+.18,1.76,-1.35),.019,WALNUT)
		garment(x,1.36,-1.33+.037*i,1.0,[TEAL,CORAL,MAIZE,NAVY][i])
	plaque(1.31,.37,-1.11,1.31,.42,1.20,.08,LINEN)
	upright(1.30,-1.10,.57,1.06,.047,.036,GOLD,METAL)
	cone(Vector3(1.30,1.01,-1.10),Vector3(1.30,1.48,-1.10),.34,.20,PETROL)
	orb(Vector3(1.30,1.66,-1.11),Vector3(.66,.73,.36),TEAL)
	upright(1.30,-1.10,1.93,2.14,.12,.13,LINEN)
	orb(Vector3(1.30,2.18,-1.10),Vector3(.24,.25,.22),LINEN)
	panel(PackedVector2Array([Vector2(1.05,1.88),Vector2(1.21,1.98),Vector2(1.58,1.48),Vector2(1.46,1.48)]),-.90,.040,MAIZE)
	# Swing tag and a pair of paper bags on the lower plinth.
	joint(5,Vector2(.35,2.04))
	rail(Vector3(.35,2.03,-1.21),Vector3(.49,1.79,-1.20),.012,INK)
	plaque(.51,1.70,-1.195,.22,.23,.04,.026,LINEN)
	box(.51,1.71,-1.165,.134,.033,.01,CLAY)
	joint()
	for i in 2:
		var x := -.84+i*.50
		plaque(x,.42,-.72,.38,.48,.28,.026,CLAY if i==0 else MAIZE)
		for side in [-1,1]: rail(Vector3(x+side*.10,.64,-.70),Vector3(x+side*.08,.76,-.70),.017,INK)
		box(x,.76,-.70,.17,.028,.029,INK)

func bandstand():
	box(0,.29,-1.50,4.78,.40,2.72,WALNUT)
	box(0,.495,-1.48,4.67,.026,2.64,CLAY)
	# A front-facing kick with an original sunrise badge, two rack toms and cymbals.
	disk(-.10,1.02,-1.20,.53,.63,CLAY,GLAZE)
	disk(-.10,1.02,-.86,.54,.075,GOLD,METAL)
	disk(-.10,1.02,-.813,.474,.035,LINEN)
	disk(-.10,1.045,-.781,.16,.026,CORAL)
	for i in 3: box(-.10,.985-i*.055,-.754,.49-i*.075,.029,.018,PETROL)
	for i in 8:
		var angle := i*TAU/8
		disk(-.10+.50*cos(angle),1.02+.50*sin(angle),-.80,.026,.055,STEEL,METAL)
	for i in 2:
		var x := -.45+i*.66
		upright(x,-1.40,1.47,1.72,.25,.27,TEAL,GLAZE)
		upright(x,-1.40,1.72,1.754,.283,.28,LINEN)
		upright(x,-1.40,1.49,1.53,.27,.27,GOLD,METAL)
	for i in 2:
		var x := -.99+i*2.03
		var cy := 1.89+i*.17
		for leg in [-1,1]:
			rail(Vector3(x+leg*.26,.52,-1.09),Vector3(x,.88,-1.28),.026,STEEL,METAL)
		upright(x,-1.28,.66,cy+.07,.024,.021,STEEL,METAL)
		joint(6,Vector2(x,cy))
		upright(x,-1.28,cy,cy+.077,.39,.080,MAIZE,METAL)
		joint()
	box(-1.79,1.02,-2.00,.51,1.03,.41,INK)
	for height in [.83,1.21]: disk(-1.79,height,-1.78,.18,.065,IRON)
	for i in 3: box(1.57+i*.15,1.75,-2.27,.095,2.41,.24,CLAY if i%2==0 else ROSE)
	# The proscenium and apron share the booking's lamps in this hall's batch.
	box(0,2.76,-2.49,4.68,.30,.20,INK)
	box(0,2.60,-2.45,4.69,.035,.24,GOLD,METAL)
	for i in 7:
		var x := (i-3)*.66
		disk(x,2.77,-2.34,.108,.105,PEARL,STAGE_LAMP)
		box(x,.30,-.12,.32,.066,.085,PEARL,STAGE_LAMP)

func dress(kind: String):
	# Smaller repeats sit beside existing furnishings in the other free bays.
	match kind:
		"Lobby":
			plaque(.04,.61,-1.49,1.72,.20,.68,.085,PETROL)
			plaque(.04,.98,-1.77,1.72,.51,.15,.095,TEAL)
			for x in [-.62,.69]:
				box(x,.39,-1.48,.13,.44,.5,GOLD,METAL)
				rail(Vector3(x,.73,-1.18),Vector3(x,.88,-1.18),.033,GOLD,METAL)
				rail(Vector3(x,.88,-1.18),Vector3(x,.88,-1.63),.033,GOLD,METAL)
		"Hotel":
			plaque(0,1.11,-2.365,2.66,.93,.14,.23,NAVY)
			for i in 5: plaque(-.98+i*.49,1.13,-2.254,.46,.72,.078,.15,TEAL)
			box(0,.995,-.09,2.5,.066,.59,TEAL)
			for z in [-.30,.10]: box(0,1.037,z,2.43,.014,.036,MAIZE)
			upright(1.58,-1.43,1.23,1.43,.05,.05,GOLD,METAL)
			upright(1.58,-1.43,1.41,1.69,.22,.13,LINEN,SOFT_LIGHT)
		"Apartment":
			plaque(0,1.05,-2.355,2.70,.99,.15,.13,WALNUT)
			for i in 7: box(-1.05+i*.35,1.12,-2.248,.12,.68,.06,COPPER)
			box(0,.997,-.10,2.51,.067,.64,ROSE)
			for i in 7: box(-1.08+i*.36,1.037,-.10,.075,.015,.61,LINEN)
			orb(Vector3(1.58,1.44,-1.43),Vector3(.32,.34,.32),MAIZE,SOFT_LIGHT)
		"Office":
			box(.76,1.10,-.67,.42,.039,.33,LINEN)
			box(.79,1.139,-.67,.41,.032,.32,TEAL)
			upright(-.79,-.64,1.093,1.30,.074,.085,MAIZE)
			for i in 3: rail(Vector3(-.81+i*.025,1.26,-.64),Vector3(-.84+i*.06,1.43+(i%2)*.04,-.66),.012,[CORAL,NAVY,LINEN][i])
		"Café":
			pendant(.01,-1.59,2.31,CLAY)
			cup(.12,1.09,-.78,PETROL)
		"Shop":
			for i in 3:
				box(-1.01+i*.99,1.52,-.474,.31,.124,.033,LINEN)
				box(-1.01+i*.99,1.52,-.451,.15,.030,.013,CLAY)
			pendant(.68,-1.70,2.36,TEAL)
		"Music Hall":
			for i in 2:
				var x := .98+i*.49
				rail(Vector3(x,3.22,-1.87),Vector3(x-.11,2.97,-1.68),.044,IRON,METAL)
				cone(Vector3(x-.21,2.86,-1.55),Vector3(x-.05,3.05,-1.81),.16,.108,INK)
				cone(Vector3(x-.22,2.85,-1.54),Vector3(x-.203,2.87,-1.56),.132,.14,MAIZE if i==0 else ROSE,LIT)
