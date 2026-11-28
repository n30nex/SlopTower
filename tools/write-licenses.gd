extends SceneTree

func _initialize():
	var args := OS.get_cmdline_user_args()
	if args.size() != 1:
		quit(2)
		return
	var file := FileAccess.open(args[0], FileAccess.WRITE)
	if file == null:
		quit(2)
		return
	file.store_line("Godot Engine and third-party software in the Windows runtime\n")
	file.store_line(Engine.get_license_text())
	for component: Dictionary in Engine.get_copyright_info():
		file.store_line("\n" + str(component.name))
		for part: Dictionary in component.parts:
			for attribution: String in part.copyright:
				file.store_line(attribution)
			file.store_line("License: " + str(part.license))
	var licenses := Engine.get_license_info()
	for name: String in licenses:
		file.store_line("\n" + name + "\n" + str(licenses[name]))
	file.close()
	quit()
