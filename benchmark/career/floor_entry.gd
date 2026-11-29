extends HBoxContainer
## Human floor names skip zero between B1 and the street floor.
var max_value := 1
var min_value := -3
var remembered := 1
var editor := LineEdit.new()
var value: int:
	get: return parse_floor(editor.text)
	set(next): set_value_no_signal(next)

func _init():
	add_theme_constant_override("separation",2)
	editor.name = "FloorAddress"
	editor.alignment = HORIZONTAL_ALIGNMENT_CENTER
	editor.custom_minimum_size.x = 55
	editor.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	editor.tooltip_text = "Enter a floor such as 5 or B2  [Ctrl+G]"
	add_child(editor)
	var stepper := VBoxContainer.new()
	stepper.add_theme_constant_override("separation",0)
	add_child(stepper)
	for direction: int in [1,-1]:
		var button := Button.new()
		button.text = "▴" if direction > 0 else "▾"
		button.flat = true
		button.focus_mode = Control.FOCUS_NONE
		button.tooltip_text = "One floor up" if direction > 0 else "One floor down"
		button.add_theme_font_size_override("font_size",12)
		button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		stepper.add_child(button)
		button.pressed.connect(step_floor.bind(direction))
	set_value_no_signal(1)

func get_line_edit() -> LineEdit:
	return editor

func parse_floor(input: String) -> int:
	var address := input.strip_edges().to_upper()
	if address.begins_with("B"):
		address = address.substr(1)
		if address.is_valid_int() and address.to_int() > 0: return -address.to_int()
		return 0
	if address.begins_with("F"): address = address.substr(1)
	return address.to_int() if address.is_valid_int() else 0

func set_value_no_signal(next: int):
	remembered = clampi(next,min_value,max_value)
	if remembered == 0: remembered = 1
	editor.text = "B%d" % -remembered if remembered < 0 else str(remembered)

func step_floor(direction: int):
	var current := parse_floor(editor.text)
	if current == 0: current = remembered
	var next := current+direction
	if next == 0: next += direction
	set_value_no_signal(next)
	editor.text_submitted.emit(editor.text)
