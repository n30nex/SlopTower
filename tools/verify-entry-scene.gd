extends SceneTree

func _initialize():
	var scene: PackedScene = load("res://main.tscn")
	var s := scene.get_state()
	var ok := s.get_node_count() == 1 and s.get_connection_count() == 0
	if ok:
		ok = s.get_node_type(0) == &"Node3D" and s.get_node_name(0) == &"TransitLab"
		ok = ok and s.get_node_groups(0).is_empty() and s.get_node_property_count(0) == 1
	if ok:
		ok = s.get_node_property_name(0, 0) == &"script" and s.get_node_property_value(0, 0) == load("res://lab.gd")
	print("Entry scene matches the reference node, script and connections: ", ok)
	quit(0 if ok else 1)
