extends "res://career/art/interior_mesh.gd"
## An original belt-driven fan cabinet, work-order stand and technician's cart.
const ENAMEL := Color("#426b70")
const STEEL := Color("#93a7a2")
const SEAM := Color("#263e42")
const CREAM := Color("#e9e2bc")
const AMBER := Color("#e8a342")
const ORANGE := Color("#c36b3b")
const RUBBER := Color("#344043")
const BRASS := Color("#c09b66")

func cabinet(material: Material) -> ArrayMesh:
	# The plinth and return duct meet the floor and back wall.
	box(0,.24,-.10,1.76,.22,.85,SEAM)
	box(0,1.04,-.16,1.76,1.44,.69,ENAMEL,METAL)
	box(.24,1.70,-.38,.88,.26,1.02,STEEL,METAL)
	box(.24,1.83,-.52,.91,.042,.67,SEAM)
	plaque(0,1.02,.211,1.61,1.28,.09,.055,SEAM)
	# The impeller and instrument bank are visible through the service guard.
	disk(-.20,1.03,.285,.477,.11,RUBBER)
	joint(1,Vector2(-.20,1.03))
	for blade in 5:
		var points := PackedVector2Array()
		for point: Vector2 in [Vector2(.085,-.040),Vector2(.34,-.12),Vector2(.42,-.035),Vector2(.35,.075),Vector2(.12,.075)]:
			points.append(Vector2(-.20,1.03)+point.rotated(blade*TAU/5))
		panel(points,.361,.032,STEEL,METAL)
	joint()
	disk(-.20,1.03,.388,.11,.07,BRASS,METAL)
	for fin in 6:
		box(.39+fin*.055,.85,.314,.025,.42,.075,BRASS,METAL)
	disk(.52,1.26,.327,.145,.060,CREAM)
	rail(Vector3(.52,1.25,.377),Vector3(.60,1.31,.377),.015,ORANGE)
	for fastener in [-.66,.66]:
		disk(fastener,1.55,.343,.030,.024,STEEL,METAL)
	# Everything attached to the cover turns on a common vertical hinge.
	joint(2,Vector2(-.79,.43))
	for x in [-.78,.78]:
		box(x,1.04,.449,.10,1.29,.095,STEEL,METAL)
	for y in [.435,1.645]:
		box(0,y,.449,1.55,.095,.095,STEEL,METAL)
	for slot in 4:
		box(-.13,.73+.17*slot,.482,1.21,.049,.065,ENAMEL,METAL)
	box(.728,1.02,.519,.073,.24,.095,CREAM)
	joint()
	box(0,1.82,.112,1.77,.14,.32,SEAM)
	joint(3)
	plaque(.58,1.823,.29,.258,.067,.031,.018,CREAM,LIT)
	joint()
	for x in [-.62,-.51,-.40]: box(x,1.82,.278,.062,.032,.019,STEEL)
	return finish(material)

func call_stand(material: Material) -> ArrayMesh:
	# A clipped field ticket and an amber A-frame identify an open call.
	box(.59,1.52,.512,.072,.17,.075,BRASS,METAL)
	plaque(.59,1.346,.549,.253,.319,.026,.017,AMBER)
	box(.59,1.399,.571,.163,.029,.015,SEAM)
	box(.56,1.322,.571,.105,.025,.015,SEAM)
	var x := -.77
	var z := 2.28
	for side in [-1,1]:
		rail(Vector3(x+side*.31,.16,z+.27),Vector3(x+side*.22,1.06,z),.043,BRASS,METAL)
		rail(Vector3(x+side*.31,.16,z-.28),Vector3(x+side*.22,1.06,z),.037,SEAM)
	rail(Vector3(x-.25,1.04,z),Vector3(x+.25,1.04,z),.044,SEAM)
	panel(PackedVector2Array([Vector2(x-.25,.92),Vector2(x+.25,.92),Vector2(x+.30,.38),Vector2(x-.30,.38)]),z+.178,.044,AMBER)
	disk(x,.67,z+.209,.155,.022,SEAM)
	# A three-blade pictogram matches the appliance without a text label.
	for i in 3:
		var origin := Vector2(x,.67)
		var outline := PackedVector2Array()
		for corner: Vector2 in [Vector2(.013,-.025),Vector2(.085,-.060),Vector2(.109,-.002),Vector2(.069,.031),Vector2(.017,.020)]:
			outline.append(origin+corner.rotated(i*TAU/3))
		panel(outline,z+.229,.015,CREAM)
	disk(x,.67,z+.24,.027,.012,CREAM)
	return finish(material)

func tool_cart(material: Material) -> ArrayMesh:
	var x := -.73
	var z := 2.61
	# Four dark castors, a lower tray and two enamel drawers support the open tool tray.
	for side in [-1,1]:
		for caster_z in [z-.25,z+.25]:
			disk(x+side*.47,.28,caster_z,.132,.091,RUBBER)
			disk(x+side*.47,.28,caster_z+.052,.055,.025,STEEL,METAL)
			box(x+side*.47,.418,caster_z,.075,.19,.09,STEEL,METAL)
	plaque(x,.47,z,1.09,.11,.67,.045,SEAM)
	for side in [-1,1]: box(x+side*.481,.76,z-.01,.071,.63,.56,STEEL,METAL)
	for y in [.65,.83]:
		plaque(x,y,z+.01,.95,.15,.58,.033,ENAMEL,METAL)
		box(x,y+.016,z+.326,.43,.032,.047,CREAM)
	plaque(x,1.025,z,1.12,.105,.74,.045,ORANGE,METAL)
	box(x,1.087,z-.23,.97,.083,.11,SEAM)
	for side in [-1,1]:
		rail(Vector3(x+side*.49,1.03,z-.24),Vector3(x+side*.49,1.23,z-.29),.034,STEEL,METAL)
	rail(Vector3(x-.49,1.23,z-.29),Vector3(x+.49,1.23,z-.29),.034,RUBBER)
	plaque(x-.16,1.122,z+.07,.34,.091,.22,.029,AMBER)
	box(x-.17,1.177,z+.08,.20,.020,.102,SEAM)
	rail(Vector3(x+.14,1.108,z+.02),Vector3(x+.38,1.111,z+.18),.026,CREAM,METAL)
	# A kneeling mat sits against the service cover, out of the walking aisle.
	plaque(.43,.171,1.17,.90,.072,.59,.033,RUBBER)
	return finish(material)
