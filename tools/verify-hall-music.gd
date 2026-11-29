extends SceneTree
## Run with Godot --headless --path benchmark --script ../tools/verify-hall-music.gd.
const Sound = preload("res://career/tower_sound.gd")
const House = preload("res://career/station_house.gd")
const Saves = preload("res://career/saves.gd")

class Cutaway:
	extends RefCounted
	const H := 3.8
	var focus := Vector2.ZERO
	var span := 15.0
	var lighting := {"night":0.0}

var failures: Array[String] = []
var checks := 0
var metrics := {}

func _initialize():
	verify.call_deferred()

func expect(ok: bool, detail: String):
	checks += 1
	if not ok: failures.append(detail)

func score_assets():
	var size_bytes := 0
	for score: AudioStreamWAV in Sound.HALL_SCORES:
		var data := score.data
		size_bytes += data.size()
		var sum := 0.0
		var peak := 0
		var count := data.size()/2
		for sample in count:
			var value := data.decode_s16(sample*2)
			sum += float(value)*value
			peak = maxi(peak,absi(value))
		var rms := sqrt(sum/maxi(1,count))/32768
		expect(score.mix_rate==24000 and not score.stereo and score.format==AudioStreamWAV.FORMAT_16_BITS and
			score.loop_mode==AudioStreamWAV.LOOP_DISABLED and score.get_length()>3 and score.get_length()<5,
			"Each programme supplies a short 24 kHz mono phrase for stereo positioning")
		expect(peak==15300 and rms>.06 and rms<.33,"The composed phrase has audible level and clean mix headroom")
	expect(size_bytes<650000,"All three original performance phrases fit in 650 kB of raw PCM")
	metrics["music_pcm_bytes"] = size_bytes

func hall_location(h, unit: int, view) -> Vector2:
	return Vector2(h.layout.center(unit),(h.layout.floor_of(unit)+.5)*view.H)

func actual_listener(h, unit: int) -> bool:
	for person: int in h.venues.destinations:
		if h.venues.destinations[person]==unit and h.current_unit[person]==unit: return true
	return false

func listen_to_halls(sound):
	var h := House.new("waterfront")
	h.rating = 3
	h.day = 6
	h.cash = 50000
	var view := Cutaway.new()
	view.focus = hall_location(h,3,view)
	view.span = 15
	var heard := []
	var receive := func(cue,point):
		if cue in Sound.HALL_CUES: heard.append([cue,point])
	sound.cue_played.connect(receive)
	expect(h.build_unit(3,"Music Hall") and h.build_unit(5,"Music Hall"),"Build two served concert venues on separate real floors")
	expect(h.venues.book_program(h,5,1),"Book Glasshouse Strings over the first floor's Switchyard Swing")
	expect(h.start_day(),"Open both booked halls for business")
	var empty_at_doors := false
	for tick in 1500:
		if h.phase<0: break
		if h.venues.stage_cue(h,3)==0 and h.venues.stage_cue(h,5)==1: break
		h.tick()
		if h.venues.stage_cue(h,3)>=0 or h.venues.stage_cue(h,5)>=0: view.focus = Vector2(1000,1000)
		elif h.clock_minute>=House.Venues.DOORS: empty_at_doors = true
		sound.follow(h,view,.06,false,false)
	expect(empty_at_doors and heard.is_empty(),"A nearby booked hall stays silent before an audience physically reaches it")
	expect(actual_listener(h,3) and actual_listener(h,5) and heard.is_empty(),
		"Two halls receive actual spectators while a distant camera hears neither performance")
	var first := hall_location(h,3,view)
	var second := hall_location(h,5,view)
	var tap := AudioEffectCapture.new()
	tap.buffer_length = .6
	var bus := AudioServer.bus_count
	AudioServer.add_bus()
	AudioServer.set_bus_name(bus,&"Hall test")
	AudioServer.set_bus_send(bus,Sound.MIX_BUS)
	AudioServer.add_bus_effect(bus,tap)
	sound._hall_voice.bus = &"Hall test"
	view.focus = first+Vector2(4,0)
	sound.follow(h,view,.08,false,false)
	expect(heard==[[Sound.HALL_CUES[0],first]] and sound._hall_voice.stream==Sound.HALL_SCORES[0],
		"The closest real concert plays its own score from the center of the occupied hall")
	await create_timer(.08,true,false,true).timeout
	tap.clear_buffer()
	await create_timer(.28,true,false,true).timeout
	var frames := tap.get_frames_available()
	var samples := tap.get_buffer(frames) if frames>0 else PackedVector2Array()
	var energy := Vector2.ZERO
	for sample in samples: energy+=sample*sample
	expect(frames>0 and energy.x>energy.y*1.05 and energy.y>0,"The real orchestra left of camera produces native left-weighted stereo")
	metrics["music_left_to_right_energy"] = energy.x/maxf(energy.y,.000001)
	var nearby: float = sound._hall_voice.volume_db
	view.focus += Vector2(6,0)
	sound.follow(h,view,.1,false,false)
	expect(sound._hall_voice.volume_db<nearby and sound._hall_unit==3,"Moving away reduces room level without restarting the piece")
	var held = sound._hall_voice.get_stream_playback()
	sound.follow(h,view,.1,true,false)
	expect(sound._hall_voice.stream_paused,"Pause holds the active phrase")
	var position: float = sound._hall_voice.get_playback_position()
	await create_timer(.20,true,false,true).timeout
	expect(absf(sound._hall_voice.get_playback_position()-position)<.08,"Paused concert playback retains musical position")
	sound.follow(h,view,.1,false,false)
	expect(not sound._hall_voice.stream_paused and held==sound._hall_voice.get_stream_playback() and heard.size()==1,
		"Resume uses the existing native playback instead of a second opening phrase")
	held = null
	view.focus = second
	sound.follow(h,view,.1,false,false)
	expect(sound._hall_unit==-1 and heard.size()==1,"Crossing into the second attended hall releases the former source and observes a quiet gap")
	for frame in 36: sound.follow(h,view,.2,false,false)
	expect(heard==[[Sound.HALL_CUES[0],first],[Sound.HALL_CUES[1],second]] and sound._hall_voice.stream==Sound.HALL_SCORES[1],
		"The second nearby audience plays only Glasshouse Strings after the real-time gap")
	for frame in 8:
		h.tick()
		sound.follow(h,view,.015,false,false)
	expect(sound._hall_voice.pitch_scale==1.0 and heard.size()==2,"Advancing the tower clock eight ticks keeps the score at its written pitch")
	sound.set_muted(true)
	expect(not sound._hall_voice.playing and sound._hall_unit<0,"Mute immediately stops the concert voice")
	sound.set_muted(false)
	var loaded = Saves.restore(JSON.parse_string(JSON.stringify(Saves.snapshot(h))))
	expect(loaded!=null and loaded.venues.stage_cue(loaded,5)==1,"The saved operating tower reloads the second live performance")
	if loaded!=null:
		sound.follow(loaded,view,.1,true,false)
		for frame in 42: sound.follow(loaded,view,.2,false,false)
		expect(heard.size()==2 and not sound._hall_voice.playing,"An in-place reload restores the scene without replaying previously heard music")
	sound._hall_voice.bus=Sound.MIX_BUS
	AudioServer.remove_bus(bus)
	var lantern := House.new("interchange")
	lantern.rating=3
	lantern.cash=50000
	expect(lantern.build_unit(3,"Music Hall") and lantern.venues.book_program(lantern,3,2) and lantern.start_day(),
		"Book the Lantern Revue at a separate real venue")
	view.focus=hall_location(lantern,3,view)
	for tick in 1500:
		if lantern.phase<0 or lantern.venues.stage_cue(lantern,3)==2: break
		lantern.tick()
		sound.follow(lantern,view,.075,false,true)
	expect(heard.size()==2,"Skipping through the night generates no backlog of opening music")
	sound.follow(lantern,view,.1,false,false)
	expect(heard.size()==3 and heard.back()==[Sound.HALL_CUES[2],view.focus] and sound._hall_voice.stream==Sound.HALL_SCORES[2] and
		actual_listener(lantern,3),"Resuming inside the live Lantern Revue plays its distinct score for a real audience")
	while lantern.phase>=0 and lantern.clock_minute<lantern.Venues.ENCORE_END: lantern.tick()
	sound.follow(lantern,view,.1,false,false)
	expect(not sound._hall_voice.playing and heard.size()==3,"The music cuts off at the actual 22:00 curtain")
	var stranded := House.new("interchange")
	stranded.rating = 3
	stranded.cash = 50000
	expect(stranded.build_unit(3,"Music Hall") and stranded.toggle_stop(1) and stranded.toggle_stop(2) and stranded.start_day(),
		"Open a booked hall with its public elevator service disconnected")
	view.focus = hall_location(stranded,3,view)
	for tick in 1800:
		if stranded.phase<0 or stranded.clock_minute>=House.Venues.ENCORE_END: break
		stranded.tick()
		sound.follow(stranded,view,.12,false,false)
	expect(stranded.venues.records[3].demand>0 and stranded.venues.records[3].admitted==0 and heard.size()==3,
		"Interest in an inaccessible show produces neither spectators nor a phantom concert")
	sound.cue_played.disconnect(receive)
	metrics["distinct_hall_scores"] = 3

func verify():
	score_assets()
	var path := "user://verify-hall-music-%d-%d.cfg" % [OS.get_process_id(),Time.get_ticks_usec()]
	var sound := Sound.new()
	sound.preferences_path = path
	root.add_child(sound)
	await listen_to_halls(sound)
	sound.free()
	await create_timer(.3,true,false,true).timeout
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	print(JSON.stringify({"passed":failures.is_empty(),"checks":checks,"metrics":metrics,"errors":failures}))
	quit(0 if failures.is_empty() else 1)
