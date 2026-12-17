extends RefCounted
## Web sound path through the Sky Island hub (Boss 2026-12-17 "sound seems to have disappeared" on staging).
## On the web the Audio autoload stays locked until the first click / touch / key; the hub must then start
## its waltz, its wind and the waterfall points, a fight must switch to the stage music, and coming home
## must bring the hub sound back, with every bus left at its layout level (nothing muted or ducked to -80).
## The real input path is used: a pressed InputEventScreenTouch / InputEventMouseButton through Input.

const AudioOptions := preload("res://client/audio_options.gd")
const HOME := "res://scenes/hub_home.tscn"
const STAGE := "res://scenes/stage.tscn"
const BUSES := ["Master", "Music", "SFX", "UI", "Ambience"]


func _frames(ctx, count: int) -> void:
	for i in count:
		await ctx.process_frame


func _music_playing(audio: Node) -> bool:
	for player in audio._music_players:
		if player.playing:
			return true
	return false


func _ambience_playing(audio: Node) -> bool:
	for player in audio._ambience_players:
		if player.playing:
			return true
	return false


## Every bus exists and sits exactly where the bus layout + the saved Master / Music / Effects sliders put
## it (client/audio_options.gd): nothing in the hub, the summon intro or the fight may mute or duck a bus.
func _buses_ok(audio: Node) -> bool:
	var status: Dictionary = audio.status()
	for channel in AudioOptions.CHANNELS:
		var v := AudioOptions.value(channel)
		for bus in AudioOptions.BUSES[channel]:
			if not status.buses.has(bus):
				return false
			var want := AudioOptions.bus_db(float(AudioOptions._layout_db.get(bus, 0.0)), v)
			if bool(status.buses[bus].mute) != (v <= 0.0) or absf(float(status.buses[bus].db) - want) > 0.2:
				return false
	return status.buses.size() >= BUSES.size()


func _tap(ctx, touch: bool) -> void:
	var ev: InputEvent
	if touch:
		var t := InputEventScreenTouch.new()
		t.index = 0
		t.position = Vector2(40, 40)
		t.pressed = true
		ev = t
	else:
		var m := InputEventMouseButton.new()
		m.button_index = MOUSE_BUTTON_LEFT
		m.position = Vector2(40, 40)
		m.pressed = true
		ev = m
	Input.parse_input_event(ev)
	Input.flush_buffered_events()
	await _frames(ctx, 2)
	# (and its release, so nothing is left held for the next test)
	if touch:
		var up := InputEventScreenTouch.new()
		up.index = 0
		up.position = Vector2(40, 40)
		Input.parse_input_event(up)
	else:
		var mu := InputEventMouseButton.new()
		mu.button_index = MOUSE_BUTTON_LEFT
		mu.position = Vector2(40, 40)
		Input.parse_input_event(mu)
	Input.flush_buffered_events()
	await _frames(ctx, 2)


func run(ctx) -> void:
	var tree: SceneTree = ctx
	var audio: Node = tree.root.get_node_or_null("Audio")
	ctx.check("web unlock: the Audio autoload exists", audio != null)
	if audio == null:
		return
	var gs = tree.root.get_node("GameState")
	gs.ensure_profile()
	var saved_scene: Node = tree.current_scene
	ctx.check("web unlock: buses at their layout level at boot", _buses_ok(audio))
	for touch in [true, false]:
		var how := "touch" if touch else "click"
		audio.stop_all()
		audio.muted_until_input = true  # what _ready sets on the web
		var home: Node = load(HOME).instantiate()
		tree.root.add_child(home)
		tree.current_scene = home
		for i in 400:
			if home.world.ready_to_walk:
				break
			await ctx.physics_frame
		await _frames(ctx, 4)
		ctx.check("web unlock (%s): while locked the hub asks for its waltz + wind but nothing sounds" % how,
			audio.current_music() == "hub" and audio.current_ambience() == "hub_wind" and not _music_playing(audio) and not _ambience_playing(audio))
		await _tap(ctx, touch)
		ctx.check("web unlock (%s): the first %s unlocks sound" % [how, how], not audio.muted_until_input and not str(audio.unlocked_by).is_empty())
		ctx.check("web unlock (%s): the hub waltz plays on the Music bus" % how, audio.current_music() == "hub" and _music_playing(audio))
		ctx.check("web unlock (%s): the wind loop plays on the Ambience bus" % how, audio.current_ambience() == "hub_wind" and _ambience_playing(audio))
		await _frames(ctx, 4)
		ctx.check("web unlock (%s): waterfall points sound after the unlock" % how, int(audio.status().points) >= 1)
		ctx.check("web unlock (%s): buses untouched on the hub" % how, _buses_ok(audio))
		var clicks := [0]
		var on_cue := func(_cue: String) -> void: clicks[0] += 1
		audio.cue_played.connect(on_cue)
		audio.play_ui("click")
		audio.cue_played.disconnect(on_cue)
		ctx.check("web unlock (%s): UI clicks play after the unlock" % how, clicks[0] == 1)
		# A fight: the stage scene takes over (its music + ambience), then home again.
		tree.current_scene = null
		tree.root.remove_child(home)
		home.free()
		var stage := Node.new()
		stage.scene_file_path = STAGE
		tree.root.add_child(stage)
		tree.current_scene = stage
		await _frames(ctx, 3)
		ctx.check("web unlock (%s): a fight switches to the stage music and it plays" % how, audio.current_music() == "stage" and _music_playing(audio))
		ctx.check("web unlock (%s): no waterfall voice is left behind in the fight" % how, int(audio.status().points) == 0)
		ctx.check("web unlock (%s): buses untouched in the fight" % how, _buses_ok(audio))
		tree.current_scene = null
		tree.root.remove_child(stage)
		stage.free()
		home = load(HOME).instantiate()
		tree.root.add_child(home)
		tree.current_scene = home
		for i in 400:
			if home.world.ready_to_walk:
				break
			await ctx.physics_frame
		await _frames(ctx, 4)
		ctx.check("web unlock (%s): home again brings the waltz and the wind back without a new tap" % how,
			audio.current_music() == "hub" and _music_playing(audio) and audio.current_ambience() == "hub_wind" and _ambience_playing(audio))
		ctx.check("web unlock (%s): home again, the waterfall points sound" % how, int(audio.status().points) >= 1)
		ctx.check("web unlock (%s): buses untouched after the fight" % how, _buses_ok(audio))
		tree.current_scene = saved_scene
		tree.root.remove_child(home)
		home.free()
		await _frames(ctx, 2)
	audio.stop_all()
	audio.muted_until_input = false
	await ctx.create_timer(0.3).timeout  # let the audio thread let go of the stopped sounds
