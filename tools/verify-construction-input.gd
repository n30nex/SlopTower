extends SceneTree
## Exercises the shipping scene through its viewport and real palette buttons.
const Plan = preload("res://career/floor_plan.gd")
const Saves = preload("res://career/saves.gd")
var station
var failures: Array[String] = []
var checked := 0
var capture_dir := ""

func _initialize():
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--construction-capture="): capture_dir = arg.trim_prefix("--construction-capture=")
	verify.call_deferred()

func expect(ok: bool, message: String):
	checked += 1
	if not ok: failures.append(message)

func move_pointer(point: Vector2):
	var motion := InputEventMouseMotion.new()
	motion.position = point
	motion.global_position = point
	root.push_input(motion,true)

func mouse(point: Vector2, down: bool, button := MOUSE_BUTTON_LEFT):
	var event := InputEventMouseButton.new()
	event.position = point
	event.global_position = point
	event.button_index = button
	event.pressed = down
	root.push_input(event,true)

func key(code: Key, ctrl := false):
	for pushed in [true,false]:
		var event := InputEventKey.new()
		event.keycode = code
		event.ctrl_pressed = ctrl
		event.pressed = pushed
		root.push_input(event,true)

func click(control: Control):
	var at := control.get_global_rect().get_center()
	move_pointer(at)
	mouse(at,true)
	mouse(at,false)

func select_tool(group: String, kind: String):
	var builder = station.construction
	if builder.group != group:
		click(builder.group_buttons[group])
		await process_frame
	click(builder.buttons[kind])

func point(col: int, f: int) -> Vector2:
	return station.board.camera.unproject_position(Vector3(Plan.world_x(col),(f+.5)*station.board.H,4.06))

func stroke(a: Vector2i, b: Vector2i):
	var first := point(a.x,a.y)
	var last := point(b.x,b.y)
	move_pointer(first)
	mouse(first,true)
	move_pointer(last)
	mouse(last,false)

func capture(filename: String):
	if capture_dir.is_empty() or DisplayServer.get_name()=="headless": return
	DirAccess.make_dir_recursive_absolute(capture_dir)
	await RenderingServer.frame_post_draw
	var shot := root.get_texture().get_image()
	expect(shot.save_png(capture_dir.path_join(filename))==OK,"Saved construction view")

func verify():
	station = load("res://career/station.tscn").instantiate()
	root.add_child(station)
	await process_frame
	await process_frame
	var builder = station.construction
	var h = station.house
	expect(builder.tool=="Lobby" and h.rooms[0]=="Empty" and station.open_button.disabled,"The regular game opens on buildable vacant land")
	var vacant: Dictionary = Saves.snapshot(h)
	move_pointer(point(-3,0))
	await capture("street.png")
	var cash: int = h.cash
	stroke(Vector2i(-3,0),Vector2i(-1,0))
	expect(h.rooms[0]=="Lobby" and h.layout.width(0)==3 and h.cash==cash-1450 and builder.tool=="Floor",
		"Dragging the street lobby buys exactly its explicit three-tile width and arms the floor tool")
	key(KEY_Z,true)
	h = station.house
	expect(Saves.snapshot(h)==vacant and builder.tool=="Lobby","Ctrl+Z restores the vacant street and its original budget")
	move_pointer(point(-3,0))
	expect(builder.preview.get("left")==-3 and builder.preview.get("right")==1 and builder.preview.get("cost")==1600,
		"Hovering the vacant street previews the four tiles that a single click buys")
	stroke(Vector2i(-3,0),Vector2i(-3,0))
	expect(h.layout.lobby_column==-3 and h.layout.width(0)==4 and h.cash==cash-1600 and builder.tool=="Floor",
		"One click places a four-tile starter entrance for $1,600")
	var lobby_only: Dictionary = Saves.snapshot(h)
	await select_tool("Tenants","Office")
	move_pointer(point(-3,1))
	var quote: Dictionary = builder.preview
	expect(quote.get("ok",false) and quote.get("cost")==3900 and quote.get("tenant_cost")==3200 and quote.get("deck_tiles")==4 and quote.get("storey_cost")==100,
		"The tenant palette quotes a complete first office and its supporting storey directly above the lobby")
	expect(station.estimate_note.text.contains("$3,200") and station.estimate_note.text.contains("$150") and station.estimate_note.text.contains("$100") and station.estimate_note.text.contains("$3,900"),
		"The construction footer itemizes the room, flooring, storey and total before purchase")
	stroke(Vector2i(-3,1),Vector2i(-3,1))
	expect(h.cash==int(lobby_only.cash)-3900 and h.floors_built==2 and h.layout.left[1]==-3 and h.layout.right[1]==1 and h.rooms[h.layout.anchor(1,-3)]=="Office",
		"The paid room and only its four deck tiles appear from one click")
	click(builder.undo_button)
	h = station.house
	expect(Saves.snapshot(h)==lobby_only,"Undo restores the full room and new-storey price, footprint and floor count together")
	click(builder.undo_button)
	expect(builder.undo_button.disabled and Saves.snapshot(h)==lobby_only,"Repeating Undo cannot refund a completed transaction twice")
	stroke(Vector2i(0,0),Vector2i(4,0))
	stroke(Vector2i(4,1),Vector2i(-3,1))
	expect(h.floors_built==2 and h.layout.left[1]==-3 and h.layout.right[1]==5,"Reverse-dragging a supported row creates exactly its selected floor")
	await select_tool("Tenants","Office")
	move_pointer(point(1,1))
	expect(builder.preview.get("ok",false) and builder.preview.get("cost",0)==3200 and builder.preview.right-builder.preview.left==4,"Hover quotes the footprint and price before charging")
	stroke(Vector2i(1,1),Vector2i(1,1))
	var office: int = h.layout.anchor(1,1)
	expect(h.rooms[office]=="Office" and station.board.pick_unit(point(4,1))==office,"Click stamps a tenant and every tile picks that tenant")
	cash = h.cash
	stroke(Vector2i(2,1),Vector2i(2,1))
	expect(not builder.preview.ok and h.cash==cash,"An invalid preview cannot double-charge")
	await select_tool("Tenants","Apartment")
	stroke(Vector2i(-3,1),Vector2i(-3,1))
	await select_tool("Transport","Shaft")
	stroke(Vector2i(0,0),Vector2i(0,1))
	expect(h.layout.lift_installed and h.stops[1],"A vertical mouse drag constructs a working shaft")
	cash = h.cash
	stroke(Vector2i(0,1),Vector2i(0,1))
	expect(not h.stops[1] and h.layout.lift_top==1 and h.cash==cash,"Clicking the built shaft closes just the upper stop for free")
	stroke(Vector2i(0,1),Vector2i(0,1))
	expect(h.stops[1] and h.cash==cash-Plan.STOP_COST,"A second shaft click reopens that stop at its posted price")
	await select_tool("Tenants","Café")
	stroke(Vector2i(2,0),Vector2i(2,0))
	expect(h.set_rent(office,0),"An ordinary rent adjustment changes the tower after construction")
	var changed_tower: Dictionary = Saves.snapshot(h)
	click(builder.undo_button)
	expect(Saves.snapshot(station.house)==changed_tower and builder.undo_button.disabled,
		"Undo after a separate management action preserves the newer rent, the paid café and its construction charge")
	await select_tool("Structure","Floor")
	move_pointer(point(-3,2))
	mouse(point(-3,2),true)
	move_pointer(point(0,2))
	await capture("construction.png")
	key(KEY_ESCAPE)
	mouse(point(0,2),false)
	expect(not builder.panel.visible and h.floors_built==2,"Escape cancels a pending stroke without buying it")
	key(KEY_B)
	await select_tool("Remove","Remove")
	stroke(Vector2i(3,1),Vector2i(3,1))
	expect(h.rooms[office]=="Empty","The bulldozer clears the selected whole room")
	click(builder.undo_button)
	h = station.house
	expect(h.rooms[office]=="Office" and h.layout.lift_column==0,"Undo restores the last paid stroke and its footprint")
	await select_tool("Structure","Floor")
	mouse(point(0,2),true)
	var dock_point: Vector2 = builder.inspect_button.get_global_rect().get_center()
	move_pointer(dock_point)
	mouse(dock_point,false)
	expect(h.floors_built==2,"Releasing over the permanent tool shelf cancels the gesture")
	key(KEY_ESCAPE)
	stroke(Vector2i(3,1),Vector2i(3,1))
	expect(station.selected==office and station.unit_name.text.contains("Office"),"Inspect mode selects the new room by clicking its frontage")
	click(station.open_button)
	expect(h.phase==0 and not builder.panel.visible and not builder.toggle.disabled,"Opening the day starts the player-built tower and keeps construction available")
	while h.phase>=0: h.tick()
	expect(h.attempted[office]>0 and h.missed[office]==0 and h.receipt.rents>0,"Real tenants use the drawn shaft and pay rent")
	print(JSON.stringify({"checks":checked,"failures":failures,"passed":failures.is_empty()}))
	station.queue_free()
	await process_frame
	await create_timer(.25,true,false,true).timeout
	quit(0 if failures.is_empty() else 1)
