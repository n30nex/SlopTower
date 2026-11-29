extends Node
## The cutaway is orthographic. Place native stereo voices against its focus plane.
signal cue_played(cue: StringName, world_position: Vector2)

const MIX_BUS := &"Station House"
const CUES := {
	&"build": preload("res://career/audio/fit-out.wav"),
	&"remove": preload("res://career/audio/strip-out.wav"),
	&"reject": preload("res://career/audio/blocked.wav"),
	&"confirm": preload("res://career/audio/switch.wav"),
	&"keys": preload("res://career/audio/door-keys.wav"),
	&"repair": preload("res://career/audio/service-ratchet.wav"),
	&"restart": preload("res://career/audio/blower-restart.wav"),
	&"arrival": preload("res://career/audio/lift-arrival.wav"),
	&"doors": preload("res://career/audio/lift-doors.wav"),
	&"rail": preload("res://career/audio/platform-arrival.wav"),
	&"gate": preload("res://career/audio/parking-barrier.wav"),
}
const LEVELS := {&"build":0.84, &"remove":0.8, &"reject":0.75, &"confirm":0.77, &"keys":0.68, &"arrival":0.62, &"doors":0.39, &"repair":0.64, &"restart":0.56, &"rail":0.68, &"gate":0.52}
const GAPS := {&"build":0.14, &"remove":0.14, &"reject":0.32, &"confirm":0.16, &"keys":0.68, &"arrival":1.55, &"doors":0.56, &"repair":0.42, &"restart":0.58, &"rail":2.8, &"gate":0.9}
const MOTOR = preload("res://career/audio/lift-motor.wav")
const DAY = preload("res://career/audio/atrium-day.wav")
const NIGHT = preload("res://career/audio/atrium-night.wav")
const UI_POOL := Vector2i(0,2)
const LIFT_POOL := Vector2i(2,6)
const WORK_POOL := Vector2i(6,8)
const BELOW_STREET_POOL := Vector2i(8,10)
const HALL_SCORES := [preload("res://career/audio/switchyard-swing.wav"),
	preload("res://career/audio/glasshouse-strings.wav"),preload("res://career/audio/lantern-revue.wav")]
const HALL_CUES := [&"switchyard_swing",&"glasshouse_strings",&"lantern_revue"]
const HALL_INTERVAL := 7.0
const VOICE_POOLS := {&"arrival":LIFT_POOL,&"doors":LIFT_POOL,&"repair":WORK_POOL,&"restart":WORK_POOL,
	&"rail":BELOW_STREET_POOL,&"gate":BELOW_STREET_POOL}
const FX_VOICES := 10
const MIX_INTERVAL := 0.045

var preferences_path := "user://audio.cfg"
var volume := 0.72
var muted := false

var _writer := Timer.new()
var _dirty := false
var _bus := -1
var _voices: Array[AudioStreamPlayer2D] = []
var _playbacks: Dictionary[int, WeakRef] = {}
var _retiring := false
var _day := AudioStreamPlayer.new()
var _night := AudioStreamPlayer.new()
var _motor := AudioStreamPlayer2D.new()
var _hall_voice := AudioStreamPlayer2D.new()
var _hall_unit := -1
var _hall_heard := {}
var _hall_rest := 0.0
var _hall_house := 0
var _hall_day := -1
var _hall_site := ""
var _focus := Vector2.ZERO
var _span := 26.0
var _mix_time := 0.0
var _next_allowed := {}
var _last_sim := 0
var _last_tick := -1
var _door_times := PackedInt32Array()
var _motor_position := Vector2.ZERO
var _motor_target := 0.0
var _motor_gain := 0.0
var _day_gain := 0.0
var _night_gain := 0.0
var _repair_house := 0
var _repair_day := -1
var _repair_revision := -1
var _repair_states := {}
var _concourse_instance := 0
var _concourse_day := -1
var _concourse_events := Vector2i.ZERO

func _ready() -> void:
	_bus = AudioServer.get_bus_index(MIX_BUS)
	if _bus < 0:
		_bus = AudioServer.bus_count
		AudioServer.add_bus()
		AudioServer.set_bus_name(_bus,MIX_BUS)
	_writer.one_shot = true
	_writer.wait_time = 0.35
	add_child(_writer)
	_writer.timeout.connect(_write_preferences)
	_read_preferences()
	_apply_output()
	for index in FX_VOICES:
		var voice := AudioStreamPlayer2D.new()
		_setup_spatial(voice)
		_voices.append(voice)
	_setup_spatial(_motor)
	_motor.stream = MOTOR
	_setup_spatial(_hall_voice)
	for bed: AudioStreamPlayer in [_day,_night]:
		bed.bus = MIX_BUS
		bed.volume_db = -80.0
		add_child(bed)
	_day.stream = DAY
	_night.stream = NIGHT

func _setup_spatial(player: AudioStreamPlayer2D) -> void:
	player.bus = MIX_BUS
	# Camera-relative world distance already controls level. The 2D voice adds pan.
	player.max_distance = 100000.0
	player.panning_strength = 1.0
	player.volume_db = -80.0
	add_child(player)

func _read_preferences() -> void:
	if not FileAccess.file_exists(preferences_path): return
	var prefs := ConfigFile.new()
	if prefs.load(preferences_path) != OK: return
	var saved = prefs.get_value("sound","volume",volume)
	if typeof(saved) in [TYPE_FLOAT,TYPE_INT] and is_finite(float(saved)):
		volume = clampf(float(saved),0.0,1.0)
	var quiet = prefs.get_value("sound","muted",muted)
	if typeof(quiet) == TYPE_BOOL: muted = quiet

func _apply_output() -> void:
	if _bus < 0 or _retiring: return
	AudioServer.set_bus_volume_db(_bus,linear_to_db(maxf(volume,0.0001)))
	AudioServer.set_bus_mute(_bus,muted or volume <= 0.0)
	if muted or volume <= 0.0:
		for voice in _voices: voice.stop()
		_stop_hall()
		_motor.stop()
		_day.stop()
		_night.stop()
		_last_sim = 0
		_motor_target = 0.0
		_motor_gain = 0.0
		_day_gain = 0.0
		_night_gain = 0.0

func set_volume(value: float) -> void:
	if not is_finite(value): return
	var next := clampf(value,0.0,1.0)
	if is_equal_approx(volume,next): return
	volume = next
	_apply_output()
	_dirty = true
	if _writer.is_inside_tree(): _writer.start()

func set_muted(value: bool) -> void:
	if muted == value: return
	muted = value
	_apply_output()
	_dirty = true
	_write_preferences()

func _write_preferences() -> void:
	if not _dirty: return
	var prefs := ConfigFile.new()
	prefs.set_value("sound","volume",volume)
	prefs.set_value("sound","muted",muted)
	if prefs.save(preferences_path) == OK: _dirty = false
	else: push_warning("Could not save sound settings to %s." % preferences_path)

func _exit_tree() -> void:
	_write_preferences()
	if not _retiring: release_voices()

func _forget_finished_playbacks() -> void:
	for id: int in _playbacks.keys():
		if _playbacks[id].get_ref()==null: _playbacks.erase(id)

func _remember_playback(player) -> void:
	var playback: AudioStreamPlayback = player.get_stream_playback()
	_playbacks[playback.get_instance_id()] = weakref(playback)

func _play_voice(player) -> void:
	_forget_finished_playbacks()
	player.play()
	if player.has_stream_playback(): _remember_playback(player)

func release_voices(closing := false) -> Dictionary:
	if closing: _retiring = true
	_forget_finished_playbacks()
	var attached := 0
	var players: Array = [_day,_night,_motor,_hall_voice]
	players.append_array(_voices)
	for player in players:
		if not is_instance_valid(player): continue
		if player.has_stream_playback():
			attached += 1
			_remember_playback(player)
		player.stop()
		player.stream = null
		# A spatial cue stopped before its first physics frame still belongs to its player.
		if closing and player is AudioStreamPlayer2D: player.queue_free()
	return {"playbacks":_playbacks.values(),"attached":attached}

func _proximity(point: Vector2) -> float:
	var reach := clampf(_span * 0.55,7.0,25.0)
	var relative := (point-_focus) / Vector2(reach*1.35,reach)
	var zoom := 1.0 / (1.0 + maxf(0.0,_span-17.0)*0.034)
	return (1.0 - smoothstep(0.18,2.15,relative.length())) * zoom

func _screen_point(point: Vector2) -> Vector2:
	var middle := get_viewport().get_visible_rect().size * 0.5
	if not point.is_finite(): return middle
	var offset := clampf((point.x-_focus.x)/maxf(5.0,_span*0.65),-0.92,0.92)
	return middle + Vector2(middle.x*offset,0.0)

func feedback(cue: StringName, point := Vector2.INF) -> bool:
	if _retiring or _voices.size() != FX_VOICES: return false
	var now := Time.get_ticks_msec()*0.001
	if muted or volume <= 0.0 or not CUES.has(cue) or now < float(_next_allowed.get(cue,0.0)): return false
	var gain: float = LEVELS[cue]
	if point.is_finite(): gain *= _proximity(point)
	if gain < 0.025: return false
	var pool: Vector2i = VOICE_POOLS.get(cue,UI_POOL)
	for index in range(pool.x,pool.y):
		var voice := _voices[index]
		if voice.playing: continue
		voice.stream = CUES[cue]
		voice.position = _screen_point(point)
		voice.volume_db = linear_to_db(gain)
		_play_voice(voice)
		_next_allowed[cue] = now + float(GAPS[cue])
		cue_played.emit(cue,point)
		return true
	return false

func follow(house, board, delta: float, paused: bool, skipping: bool) -> void:
	if _retiring: return
	_focus = board.focus
	_span = board.span
	var audible: bool = house.phase>=0 and not paused and not skipping and not muted and volume>0.0
	_listen_for_repairs(house,board.H,audible)
	_listen_for_concourse(house,board.H,audible)
	if muted or volume <= 0.0: return
	if house.phase >= 0 and house.cohort_started and not paused and not skipping:
		_sample_cars(house.sim,board.H)
	else:
		_last_sim = 0
		_motor_target = 0.0
	_mix_time += delta
	if _mix_time < MIX_INTERVAL: return
	var dt := minf(_mix_time,0.25)
	_listen_for_hall(house,board.H,_mix_time,paused,skipping)
	_mix_time = 0.0
	var darkness := clampf(float(board.lighting.night),0.0,1.0)
	var room_level := 0.26 if house.floors_built > 0 else 0.14
	if paused: room_level *= 0.6
	room_level /= 1.0 + maxf(0.0,_span-36.0)*0.004
	var blend := 1.0 - exp(-dt*2.4)
	_day_gain = lerpf(_day_gain,room_level*sqrt(1.0-darkness),blend)
	_night_gain = lerpf(_night_gain,room_level*0.82*sqrt(darkness),blend)
	_motor_gain = lerpf(_motor_gain,_motor_target,1.0-exp(-dt*9.0))
	if _motor_gain >= 0.002: _motor.position = _screen_point(_motor_position)
	_mix_loop(_day,_day_gain)
	_mix_loop(_night,_night_gain)
	_mix_loop(_motor,_motor_gain)

func _stop_hall():
	if _hall_unit<0: return
	_hall_voice.stop()
	_hall_voice.stream_paused = false
	_hall_voice.stream = null
	_hall_unit = -1

func _listen_for_hall(house, floor_height: float, elapsed: float, paused: bool, skipping: bool):
	var instance: int = house.get_instance_id()
	if _hall_house!=instance or _hall_day!=house.day:
		_stop_hall()
		# Reloading the same operating evening must not retrigger a phrase already heard.
		if house.phase<0 or _hall_day!=house.day or _hall_site!=house.site_id:
			_hall_heard.clear()
			_hall_rest = 0.0
		_hall_house = instance
		_hall_day = house.day
		_hall_site = house.site_id
	if skipping or house.phase!=4 or not house.venues.has_show:
		_stop_hall()
		return
	if paused:
		if _hall_unit>=0: _hall_voice.stream_paused = true
		return
	_hall_rest = maxf(0.0,_hall_rest-elapsed)
	var hall := -1
	var program := -1
	var nearest := INF
	var source := Vector2.ZERO
	for unit: int in house.venues.show_halls:
		var point := Vector2(house.layout.center(unit),(house.layout.floor_of(unit)+0.5)*floor_height)
		var distance := _focus.distance_squared_to(point)
		if distance>=nearest or _proximity(point)<0.08: continue
		var cue: int = house.venues.stage_cue(house,unit)
		if cue<0 or cue>=HALL_SCORES.size(): continue
		nearest = distance
		hall = unit
		program = cue
		source = point
	if hall!=_hall_unit: _stop_hall()
	if hall<0: return
	_hall_voice.position = _screen_point(source)
	_hall_voice.volume_db = linear_to_db(0.64*_proximity(source))
	if _hall_unit==hall:
		if _hall_voice.stream_paused: _hall_voice.stream_paused = false
		if not _hall_voice.playing: _stop_hall()
		return
	var performance := Vector2i(hall,program)
	if _hall_heard.has(performance) or _hall_rest>0.0: return
	_hall_unit = hall
	_hall_heard[performance] = true
	_hall_rest = HALL_INTERVAL
	_hall_voice.stream = HALL_SCORES[program]
	_play_voice(_hall_voice)
	cue_played.emit(HALL_CUES[program],source)

func _listen_for_concourse(house, floor_height: float, audible: bool):
	var traffic = house.concourse
	var which: int = house.get_instance_id()
	var events := Vector2i(traffic.train_sound_events,traffic.garage_sound_events)
	if _concourse_instance == which and _concourse_day == house.day and audible:
		if events.x > _concourse_events.x:
			var platform: Vector2i = traffic.last_train_cell
			feedback(&"rail",Vector2(house.Plan.world_x(platform.x),(platform.y+0.5)*floor_height))
		if events.y > _concourse_events.y:
			var barrier: Vector2i = traffic.last_garage_cell
			feedback(&"gate",Vector2(house.Plan.world_x(barrier.x),(barrier.y+0.5)*floor_height))
	_concourse_events = events
	_concourse_day = house.day
	_concourse_instance = which

func _listen_for_repairs(house, floor_height: float, audible: bool):
	var maintenance = house.maintenance
	var same_shift: bool = house.get_instance_id()==_repair_house and house.day==_repair_day
	if same_shift and maintenance.revision==_repair_revision: return
	var next := {}
	var nearest := {}
	for unit: int in maintenance.by_person.values():
		var state: String = maintenance.state(unit)
		next[unit] = state
		if not audible or not same_shift or _repair_states.get(unit,"")==state: continue
		var cue: StringName
		match state:
			"working": cue = &"repair"
			"repaired": cue = &"restart"
			_: continue
		var point := Vector2(house.layout.center(unit),(house.layout.floor_of(unit)+.5)*floor_height)
		if not nearest.has(cue) or _proximity(point)>_proximity(nearest[cue]): nearest[cue] = point
	for cue: StringName in nearest: feedback(cue,nearest[cue])
	_repair_house = house.get_instance_id()
	_repair_day = house.day
	_repair_revision = maintenance.revision
	_repair_states = next

func _sample_cars(sim, floor_height: float) -> void:
	var instance: int = sim.get_instance_id()
	if _last_sim != instance or _door_times.size() != sim.cars.size():
		_last_sim = instance
		_last_tick = sim.now
		_motor_target = 0.0
		_door_times.resize(sim.cars.size())
		for index in sim.cars.size(): _door_times[index] = sim.cars[index].ready_at
		return
	if _last_tick == sim.now: return
	_last_tick = sim.now
	_motor_target = 0.0
	var closest_door := Vector2.INF
	var closest_level := 0.0
	for index in sim.cars.size():
		var car = sim.cars[index]
		# An arrival changes the service deadline. A parked open door emits once.
		var arrived: bool = car.ready_at > _door_times[index] and car.ready_at > sim.now
		_door_times[index] = car.ready_at
		var moving: bool = car.floor_index != car.previous_floor
		if not (arrived or moving) or not sim.bank_active(car.bank): continue
		var point := Vector2(sim.bank_x(car.bank),(float(car.floor_index)+0.45)*floor_height)
		var level := _proximity(point)
		if arrived and level > closest_level:
			closest_door = point
			closest_level = level
		if moving and level*0.34 > _motor_target:
			_motor_position = point
			_motor_target = level*0.34
	if closest_level > 0.06:
		feedback(&"arrival",closest_door)
		feedback(&"doors",closest_door)

func _mix_loop(player, gain: float) -> void:
	if gain < 0.002:
		if player.playing: player.stop()
		return
	var db := linear_to_db(gain)
	if absf(float(player.volume_db)-db)>0.12: player.volume_db = db
	if not player.playing: _play_voice(player)
