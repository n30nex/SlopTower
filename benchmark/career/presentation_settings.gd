extends AcceptDialog
## Display and sound preferences belong to this installation, across all its towers.

const DISPLAY_PREFS := "user://display.cfg"
const RENDER_SCALES := [1.0, 0.85, 0.70]

var quality := OptionButton.new()
var smooth := CheckBox.new()
var mute := CheckBox.new()
var volume := HSlider.new()
var level := Label.new()
var preview := Button.new()
var smooth_camera := true
var board
var sound
var display_path := DISPLAY_PREFS

func setup(tower_board, tower_sound):
	board = tower_board
	sound = tower_sound
	title = "Settings"
	ok_button_text = "Done"
	exclusive = true
	var content := VBoxContainer.new()
	content.add_theme_constant_override("separation",12)
	add_child(content)
	var graphics := row(content,"3D graphics")
	for preset in ["Full detail", "Balanced", "Performance"]: quality.add_item(preset)
	quality.tooltip_text = "Change the 3D resolution and effects. Menus stay at full resolution."
	graphics.add_child(quality)
	smooth.text = "Smooth camera movement"
	content.add_child(smooth)
	content.add_child(HSeparator.new())
	var sound_row := row(content,"Game volume")
	level.custom_minimum_size.x = 54
	level.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	sound_row.add_child(level)
	volume.min_value = 0
	volume.max_value = 100
	volume.step = 1
	volume.custom_minimum_size.y = 28
	volume.tooltip_text = "Volume of the tower ambience, elevators and construction tools"
	content.add_child(volume)
	var sound_actions := HBoxContainer.new()
	content.add_child(sound_actions)
	mute.text = "Mute game sound"
	mute.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sound_actions.add_child(mute)
	preview.text = "Test sound"
	sound_actions.add_child(preview)
	preview.pressed.connect(func(): sound.feedback(&"confirm"))
	mute.toggled.connect(func(value): sound.set_muted(value); sync_sound())
	volume.value_changed.connect(func(value): sound.set_volume(value/100.0); sync_sound())
	quality.item_selected.connect(func(index): apply_quality(index); save_display())
	smooth.toggled.connect(func(value): smooth_camera = value; save_display())
	restore_display()
	sync_sound()

func row(content: Control, caption: String) -> HBoxContainer:
	var line := HBoxContainer.new()
	content.add_child(line)
	var label := Label.new()
	label.text = caption
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	line.add_child(label)
	return line

func restore_display():
	var config := ConfigFile.new()
	if FileAccess.file_exists(display_path): config.load(display_path)
	var preset = config.get_value("display","quality",0)
	var stored_motion = config.get_value("display","smooth_camera",true)
	smooth_camera = stored_motion if stored_motion is bool else true
	smooth.set_pressed_no_signal(smooth_camera)
	apply_quality(clampi(preset,0,RENDER_SCALES.size()-1) if preset is int else 0)

func save_display():
	var config := ConfigFile.new()
	config.set_value("display","quality",quality.selected)
	config.set_value("display","smooth_camera",smooth_camera)
	config.save(display_path)

func apply_quality(index: int):
	if index < 0 or index >= RENDER_SCALES.size(): return
	quality.select(index)
	var viewport: Viewport = board.get_viewport()
	viewport.scaling_3d_scale = RENDER_SCALES[index]
	viewport.msaa_3d = Viewport.MSAA_DISABLED if index==2 else Viewport.MSAA_2X
	if RenderingServer.get_current_rendering_method() == "forward_plus":
		var world: Environment = board.lighting.environment
		world.ssao_enabled = index==0
		world.glow_enabled = index!=2

func sync_sound():
	var percent := roundi(sound.volume*100)
	volume.set_value_no_signal(percent)
	level.text = "%d%%" % percent
	mute.set_pressed_no_signal(sound.muted)
	preview.disabled = sound.muted or percent==0

func present():
	sync_sound()
	popup_centered(Vector2i(405,310))
	quality.grab_focus()
