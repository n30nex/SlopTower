extends SceneTree
## Run with Godot --headless --path benchmark --script ../tools/verify-tower-sound.gd.
const Sound = preload("res://career/tower_sound.gd")
const House = preload("res://career/station_house.gd")

class Cutaway:
	extends RefCounted
	const H := 3.8
	var focus := Vector2(1,10)
	var span := 22.0
	var lighting := {"night":0.0}

var failures: Array[String] = []
var checks := 0
var cues: Array = []
var metrics := {}

func _initialize():
	verify.call_deferred()

func expect(ok: bool, message: String):
	checks += 1
	if not ok: failures.append(message)

func sample_assets():
	var streams: Array = Sound.CUES.values()
	streams.append_array([Sound.DAY,Sound.NIGHT,Sound.MOTOR])
	var bytes := 0
	for stream: AudioStreamWAV in streams:
		var looped := stream in [Sound.DAY,Sound.NIGHT,Sound.MOTOR]
		var stereo := stream == Sound.DAY or stream == Sound.NIGHT
		var pcm := stream.data
		bytes += pcm.size()
		expect(stream.format == AudioStreamWAV.FORMAT_16_BITS and stream.mix_rate == 24000 and stream.stereo == stereo,
			"Imported 24 kHz PCM channels for "+stream.resource_path)
		expect((stream.loop_mode == AudioStreamWAV.LOOP_FORWARD) == looped and stream.get_length() >= 0.20,
			"Playback and loop markers for "+stream.resource_path)
		var peak := 0
		var stride := maxi(1,pcm.size()/4000)*2
		for i in range(0,pcm.size()-1,stride): peak = maxi(peak,absi(pcm.decode_s16(i)))
		expect(peak > 1500 and peak < 26000,"Signal and mix headroom for "+stream.resource_path)
		if looped:
			var channels := 2 if stereo else 1
			for channel in channels:
				var seam := absi(pcm.decode_s16(channel*2)-pcm.decode_s16(pcm.size()-channels*2+channel*2))
				expect(seam < 4500,"Continuous loop seam for "+stream.resource_path)
	metrics["bundled_pcm_bytes"] = bytes

func native_mix(sound):
	# Capture the actual Godot stereo output after panning and user gain.
	var capture := AudioEffectCapture.new()
	capture.buffer_length = 0.8
	var slot := AudioServer.get_bus_effect_count(0)
	AudioServer.add_bus_effect(0,capture)
	await create_timer(0.10,true,false,true).timeout
	capture.clear_buffer()
	expect(sound.feedback(&"build",Vector2(-11,0)),"Construction starts an audible spatial voice")
	expect(not sound.feedback(&"build",Vector2(-11,0)),"Repeated frames do not retrigger a construction stroke")
	expect(not sound.feedback(&"remove",Vector2(1000,1000)),"An offscreen worksite stays outside listening range")
	await create_timer(0.40,true,false,true).timeout
	var available := capture.get_frames_available()
	var samples := capture.get_buffer(available) if available>0 else PackedVector2Array()
	var energy := Vector2.ZERO
	var peak := 0.0
	for frame in samples:
		energy += frame*frame
		peak = maxf(peak,maxf(absf(frame.x),absf(frame.y)))
	expect(not samples.is_empty() and peak > 0.008 and peak < 0.85,"The native mixer renders the construction sound with headroom")
	expect(energy.x>energy.y*1.04,"A construction sound left of the camera is louder in the left channel")
	metrics["captured_stereo_frames"] = samples.size()
	metrics["peak_output"] = peak
	metrics["left_to_right_energy"] = energy.x/maxf(0.000001,energy.y)
	AudioServer.remove_bus_effect(0,slot)

func follow_tower(sound):
	var h := House.new("interchange")
	h.set_mode("night_shift")
	var view := Cutaway.new()
	sound.cue_played.connect(func(cue,point): cues.append([cue,point]))
	for frame in 35: sound.follow(h,view,0.125,false,false)
	expect(sound._day.playing and not sound._night.playing and not sound._motor.playing,"Planning has daylight room tone with parked lifts")
	view.lighting.night = 1.0
	for frame in 35: sound.follow(h,view,0.125,false,false)
	expect(sound._night.playing and not sound._day.playing,"Night ambience takes over after dusk")
	view.lighting.night = 0.0
	expect(h.start_day(),"A furnished tower opens for an actual operating day")
	var doors := 0
	var arrivals := 0
	var authentic := true
	var moving := false
	var held_checked := false
	for tick in 240:
		h.tick()
		var before := cues.size()
		sound.follow(h,view,0.125,false,false)
		for i in range(before,cues.size()):
			var event: Array = cues[i]
			if event[0] == &"doors": doors += 1
			if event[0] == &"arrival": arrivals += 1
			var served := false
			for car in h.sim.cars:
				var location := Vector2(h.sim.bank_x(car.bank),(car.floor_index+0.45)*view.H)
				if h.sim.bank_active(car.bank) and car.ready_at > h.sim.now and location.distance_to(event[1]) < 0.01: served = true
			authentic = authentic and served
		if sound._motor.playing and sound._motor_target>0.02: moving = true
		if before != cues.size() and not held_checked:
			held_checked = true
			var held := cues.size()
			await create_timer(1.65,true,false,true).timeout
			for frame in 3: sound.follow(h,view,0.125,false,false)
			expect(cues.size()==held,"An open door sounds once while the simulation is stationary")
		if tick%12==0: await process_frame
	expect(doors>0 and arrivals>0 and authentic and moving,"Actual visits start the bell, doors and nearest moving motor")
	var held := cues.size()
	for i in 36:
		h.tick()
		sound.follow(h,view,0.125,i<18,i>=18)
	expect(cues.size()==held and not sound._motor.playing,"Pausing and skipping suppress dispatch sounds and release the motor")
	metrics["observed_door_cues"] = doors
	metrics["observed_arrival_cues"] = arrivals

func check_release(path: String):
	var audio := Sound.new()
	audio.preferences_path = path
	root.add_child(audio)
	audio.set_muted(false)
	var view := Cutaway.new()
	view.lighting.night = 0.5
	var house := House.new()
	for frame in 15: audio.follow(house,view,0.125,false,false)
	await create_timer(0.12,true,false,true).timeout
	var day_playback: WeakRef = weakref(audio._day.get_stream_playback())
	var night_playback: WeakRef = weakref(audio._night.get_stream_playback())
	expect(day_playback.get_ref()!=null and night_playback.get_ref()!=null,"Both native ambient streams are live before leaving the scene")
	audio.free()
	# AudioServer consumes stop commands on its mix thread after the nodes leave.
	await create_timer(0.30,true,false,true).timeout
	expect(day_playback.get_ref()==null and night_playback.get_ref()==null,"The mixer releases both ambient playbacks after scene teardown")

func service_sounds(sound):
	var events := {}
	var h := House.new()
	h.set_mode("service_call")
	var bay: int = h.layout.anchor(h.ServiceCall.OFFICE_FLOOR,h.ServiceCall.OFFICE_COLUMN)
	var view := Cutaway.new()
	var location := Vector2(h.layout.center(bay),(h.ServiceCall.OFFICE_FLOOR+.5)*view.H)
	view.focus = location
	var receive := func(cue, point):
		if cue in [&"repair",&"restart"]: events.get_or_add(cue,[]).append([h.clock_minute,point])
	sound.cue_played.connect(receive)
	sound.follow(h,view,.125,false,false)
	h.set_technicians(1)
	h.start_day()
	while h.phase>=0 and not h.maintenance.completed_at.has(bay):
		h.tick()
		sound.follow(h,view,.125,false,false)
	for i in 8: sound.follow(h,view,.125,true,false)
	expect(events.get(&"repair",[])==[[h.maintenance.arrived_at.get(bay,-1),location]],
		"Tools sound once at the assigned bay when the technician reaches it")
	expect(events.get(&"restart",[])==[[h.maintenance.completed_at.get(bay,-1),location]],
		"The blower sounds once at actual completion, including while revisiting the paused frame")
	metrics["air_handler_events"] = [h.maintenance.arrived_at.get(bay,-1),h.maintenance.completed_at.get(bay,-1)]
	sound.cue_played.disconnect(receive)
	var skip_events: Array = []
	var hear_skip := func(cue,_point):
		if cue in [&"repair",&"restart"]: skip_events.append(cue)
	sound.cue_played.connect(hear_skip)
	var other := House.new()
	other.set_mode("service_call")
	other.set_technicians(1)
	other.start_day()
	# A loaded scene can first appear halfway through a real work order.
	while other.phase>=0 and other.maintenance.state(bay)!="working": other.tick()
	sound.follow(other,view,.125,true,false)
	sound.follow(other,view,.125,false,false)
	while other.phase>=0 and other.maintenance.state(bay)!="repaired":
		other.tick()
		sound.follow(other,view,.125,false,true)
	sound.follow(other,view,.125,false,false)
	expect(skip_events.is_empty(),"Resuming a saved job and skipping over its completion leave past sounds silent")
	sound.cue_played.disconnect(hear_skip)

func player_settings_fingerprint() -> String:
	return FileAccess.get_sha256("user://audio.cfg") if FileAccess.file_exists("user://audio.cfg") else "absent"

func concourse_sounds(sound):
	var h := House.new()
	h.set_mode("transit_exchange")
	var view := Cutaway.new()
	view.focus = Vector2(0,-7)
	view.span = 38
	var heard := {}
	var capture := func(cue,point):
		if cue not in [&"rail",&"gate"]: return
		var cell: Vector2i = h.concourse.last_train_cell if cue == &"rail" else h.concourse.last_garage_cell
		var expected := Vector2(House.Plan.world_x(cell.x),(cell.y+0.5)*view.H)
		expect(cell.y < 0 and point.distance_to(expected) < .01,"The concourse sound originates at the actual vehicle")
		heard[cue] = 1 + int(heard.get(cue,0))
	sound.cue_played.connect(capture)
	sound.follow(h,view,.12,false,false)
	h.start_day()
	for tick in 1800:
		h.tick()
		sound.follow(h,view,.12,false,false)
		if heard.size() == 2 or h.phase < 0: break
	expect(heard.has(&"rail") and heard.has(&"gate"),"An arriving train and a garage vehicle each play their original cue")
	var sounds_at_pause := heard.duplicate()
	for step in 8: sound.follow(h,view,.12,true,false)
	expect(heard == sounds_at_pause,"A paused train and gate cannot retrigger their arrival sounds")
	sound.cue_played.disconnect(capture)

func verify():
	sample_assets()
	var fingerprint := player_settings_fingerprint()
	var path := "user://verify-tower-sound-%d-%d.cfg" % [OS.get_process_id(),Time.get_ticks_usec()]
	var sound := Sound.new()
	sound.preferences_path = path
	root.add_child(sound)
	await native_mix(sound)
	await follow_tower(sound)
	service_sounds(sound)
	concourse_sounds(sound)
	sound.set_volume(0.24)
	sound.set_volume(0.61)
	var prefs := ConfigFile.new()
	await create_timer(0.50,true,false,true).timeout
	expect(prefs.load(path)==OK and is_equal_approx(float(prefs.get_value("sound","volume",0)),0.61),"Slider edits persist the final level")
	sound.set_muted(true)
	expect(AudioServer.is_bus_mute(AudioServer.get_bus_index(Sound.MIX_BUS)) and not sound.feedback(&"confirm"),"Mute silences the native bus and suppresses new cues")
	sound.set_volume(0.38)
	sound.free()
	var resumed := Sound.new()
	resumed.preferences_path = path
	root.add_child(resumed)
	expect(resumed.muted and is_equal_approx(resumed.volume,0.38),"Restart restores mute and an exit-flushed slider independently of the tower")
	resumed.free()
	await check_release(path)
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	expect(fingerprint==player_settings_fingerprint(),"The isolated regression leaves the player's audio preferences untouched")
	print(JSON.stringify({"passed":failures.is_empty(),"checks":checks,"metrics":metrics,"errors":failures}))
	quit(0 if failures.is_empty() else 1)
