extends SceneTree

func _initialize():
	var career := "--station-house" in OS.get_cmdline_user_args()
	var scene: PackedScene = load("res://career/station.tscn" if career else "res://main.tscn")
	var root_name: StringName = &"StationHouse" if career else &"TransitLab"
	var root_script = load("res://career/play.gd" if career else "res://lab.gd")
	var s := scene.get_state()
	var ok := s.get_node_count() == 1 and s.get_connection_count() == 0
	if ok:
		ok = s.get_node_type(0) == &"Node3D" and s.get_node_name(0) == root_name
		ok = ok and s.get_node_groups(0).is_empty() and s.get_node_property_count(0) == 1
	if ok:
		ok = s.get_node_property_name(0, 0) == &"script" and s.get_node_property_value(0, 0) == root_script
	print("Entry scene matches the reference node, script and connections: ", ok)
	quit(0 if ok else 1)
