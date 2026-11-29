extends HBoxContainer
## A 24-hour clock field. Type a time or move by one operating interval.
const Transport = preload("res://career/transport.gd")
signal time_changed
var time := LineEdit.new()
var earlier := Button.new()
var later := Button.new()

func _init():
	add_theme_constant_override("separation",2)
	earlier.text = "−"
	later.text = "+"
	earlier.tooltip_text = "15 minutes earlier"
	later.tooltip_text = "15 minutes later"
	add_child(earlier)
	add_child(time)
	add_child(later)
	time.custom_minimum_size.x = 65
	time.max_length = 5
	time.alignment = HORIZONTAL_ALIGNMENT_CENTER
	time.tooltip_text = "Enter a 24-hour time in 15-minute intervals"
	time.select_all_on_focus = true
	time.text_changed.connect(func(_value): time_changed.emit())
	earlier.pressed.connect(step_time.bind(-Transport.CLOCK_STEP))
	later.pressed.connect(step_time.bind(Transport.CLOCK_STEP))

func minutes() -> int:
	var parts := time.text.split(":")
	if parts.size() != 2 or parts[0].length() not in [1,2] or parts[1].length() != 2: return -1
	if not parts[0].is_valid_int() or not parts[1].is_valid_int(): return -1
	var hour := int(parts[0])
	var minute := int(parts[1])
	if hour not in range(24) or minute not in [0,15,30,45]: return -1
	return hour*60+minute

func set_minutes(value: int):
	time.text = Transport.clock_label(value)

func step_time(delta: int):
	var value := minutes()
	if value < 0: return
	set_minutes(posmod(value+delta,Transport.DAY_MINUTES))
	time_changed.emit()

func set_locked(value: bool):
	time.editable = not value
	earlier.disabled = value
	later.disabled = value
