extends RefCounted
## Tests the sound system: the data (every cue file exists, every rule plays a real cue, every
## simulation event has sounds), the buses, the rules that turn events into cues, and the Audio
## autoload playing a real fight headless (voice limits, cooldowns, UI clicks, music, ambience).

const AudioData := preload("res://client/audio/audio_data.gd")
const AudioRules := preload("res://client/audio/audio_rules.gd")
const CombatDataLoader := preload("res://logic/combat_data_loader.gd")
const GameSim := preload("res://logic/game_sim.gd")
const SimInput := preload("res://logic/sim_input.gd")
const SimWorld := preload("res://logic/sim_world.gd")

## Simulation events that are deliberately silent (something else already sounds for them).
const SILENT_EVENTS := ["effect_ended", "card_pinned", "card_unpinned", "class_skill_end", "bag_saved"]  ## pin tap sound is a UI click (client), not a sim sound; bag_saved comes with the player's death (killed plays player_down + the defeat stinger)
## The whole shipped audio folder must stay under this (web download size).
const AUDIO_BUDGET_BYTES := 10 * 1024 * 1024

var _played: Array[String] = []


func run(ctx) -> void:
	var combat = CombatDataLoader.load_default()
	var weapons: Array = combat.weapons.keys()
	var data := AudioData.load_default()
	ctx.check("audio data loads without errors %s" % [data.get("errors", [])], data.get("errors", ["?"]).is_empty())
	var weapon_errors := AudioData.validate(data, weapons)
	ctx.check("every {weapon} cue exists for every weapon in weapons.json %s" % [weapon_errors], weapon_errors.is_empty())
	_test_files(ctx, data)
	_test_event_coverage(ctx, data)
	_test_buses(ctx)
	_test_rules(ctx, data, combat)
	_test_validation(ctx)
	_test_boss_rules(ctx, data)
	_test_crit_rules(ctx, data, combat)
	var audio: Node = ctx.root.get_node_or_null("Audio")
	ctx.check("the Audio autoload exists", audio != null)
	if audio == null:
		return
	audio.cue_played.connect(_on_played)
	audio.muted_until_input = false
	await _test_fight(ctx, audio, combat)
	await _test_voices(ctx, audio)
	await _test_crit_playback(ctx, audio)
	await _test_ui(ctx, audio)
	await _test_music(ctx, audio)
	audio.cue_played.disconnect(_on_played)
	audio.stop_all()
	await ctx.create_timer(0.3).timeout  # let the audio thread let go of the stopped sounds
	ctx.check("stop_all silences every voice", audio.active_voices() == 0)


func _on_played(cue: String) -> void:
	_played.append(cue)


func _test_files(ctx, data: Dictionary) -> void:
	var bad: Array[String] = []
	for cue in data["cues"]:
		for file in data["cues"][cue]["files"]:
			var stream = load(str(file))
			if not (stream is AudioStream) or stream.get_length() <= 0.0:
				bad.append(str(file))
	ctx.check("every cue file loads as a sound with a length %s" % [bad], bad.is_empty())
	for section in ["music", "ambience"]:
		for id in data[section]:
			var stream = load(str(data[section][id]["file"]))
			ctx.check("%s '%s' loads and is a loop of at least 20 s" % [section, id], stream is AudioStream and stream.get_length() >= 20.0)
	var total := 0
	for folder in ["res://audio/sfx", "res://audio/music", "res://audio/ambience"]:
		for file in DirAccess.get_files_at(folder):
			if file.ends_with(".ogg") or file.ends_with(".wav"):
				var handle := FileAccess.open(folder + "/" + file, FileAccess.READ)
				if handle != null:
					total += handle.get_length()
	ctx.check("all audio together is under the web budget (%.2f MB of %.0f MB)" % [total / 1048576.0, AUDIO_BUDGET_BYTES / 1048576.0], total > 0 and total < AUDIO_BUDGET_BYTES)
	ctx.check("audio/CREDITS.md exists", FileAccess.file_exists("res://audio/CREDITS.md"))


## Every event type the simulation can produce (found by reading logic/) has sound rules, so a
## new event cannot be added without someone deciding what it sounds like.
func _test_event_coverage(ctx, data: Dictionary) -> void:
	var regex := RegEx.new()
	regex.compile("\"type\":\\s*\"([a-z_]+)\"")
	var types := {}
	for file in DirAccess.get_files_at("res://logic"):
		if file.ends_with(".gd"):
			for found in regex.search_all(FileAccess.get_file_as_string("res://logic/" + file)):
				types[found.get_string(1)] = true
	ctx.check("found the simulation's event types in logic/ (%d)" % types.size(), types.size() >= 15)
	for type in types:
		if type in SILENT_EVENTS:
			continue
		ctx.check("event '%s' has sound rules" % type, data["events"].has(type) and not data["events"][type].is_empty())


func _test_buses(ctx) -> void:
	for bus in AudioData.BUSES:
		var index := AudioServer.get_bus_index(bus)
		ctx.check("bus %s exists" % bus, index >= 0)
		if index > 0:
			ctx.check("bus %s sends to Master" % bus, AudioServer.get_bus_send(index) == &"Master")
	ctx.check("default_bus_layout.tres exists", ResourceLoader.exists("res://default_bus_layout.tres"))


func _test_rules(ctx, data: Dictionary, combat) -> void:
	var sim := _duel(combat, "blade")
	var events: Dictionary = data["events"]
	var hit := AudioRules.facts({"type": "hit", "attacker": 1, "target": 2, "crit": true, "power": 1.0, "launched": false,
		"armored": false, "move": "blade_light_1", "pos": Vector3.ZERO, "attacker_combo": 3}, sim, 1)
	ctx.check("hit facts: weapon, kind, local, target is a monster", hit["weapon"] == "blade" and hit["kind"] == "light_1" and hit["local"] and hit["target_enemy"] and not hit["enemy"])
	var cues := _names(AudioRules.pick(events["hit"], hit))
	ctx.check("a blade crit plays the crit sting + layered blade hit + monster hurt %s" % [cues], cues == ["crit_sting", "hit_blade_light", "enemy_hurt"])
	var pitched := AudioRules.pick(events["hit"], hit)
	ctx.check("combo hits do not step up in pitch (they sounded like notes)", pitched[1]["pitch"] == 0.0)
	var stepped := []
	for rule in events["hit"]:
		for cue in rule.get("play", []):
			if str(cue).begins_with("hit_") and rule.has("pitch_from"):
				stepped.append(cue)
	ctx.check("no hit rule raises pitch with a fact %s" % [stepped], stepped.is_empty())
	for weapon in ["blade", "greatsword", "dagger", "spear", "hammer", "fists", "longbow", "magic"]:
		for kind in ["light", "heavy"]:
			var cue_name := "swing_%s_%s" % [weapon, kind]
			var files: Array = data["cues"].get(cue_name, {}).get("files", [])
			var ok := not files.is_empty()
			for file in files:
				ok = ok and ResourceLoader.exists(str(file))
			ctx.check("%s points at existing files" % cue_name, ok)
	for weapon in ["greatsword", "longbow", "magic", "dagger", "spear", "hammer", "fists"]:
		ctx.check("swing_%s_light has its own whoosh, not the sword's" % weapon, data["cues"]["swing_%s_light" % weapon]["files"] != data["cues"]["swing_blade_light"]["files"])
	var hit_pitch: Array = data["cues"]["hit_blade_light"].get("pitch", [])
	ctx.check("blade hits keep a small random pitch jitter", hit_pitch.size() == 2 and float(hit_pitch[0]) < 1.0 and float(hit_pitch[1]) > 1.0 and float(hit_pitch[1]) - float(hit_pitch[0]) <= 0.2)
	hit["power"] = 2.4
	hit["heavy_hit"] = true
	hit["crit"] = false
	ctx.check("a strong blade hit plays the heavy blade layers", "hit_blade_heavy" in _names(AudioRules.pick(events["hit"], hit)) and not "hit_blade_light" in _names(AudioRules.pick(events["hit"], hit)))

	# Melee whooshes start with the move (attack_started) and peak at contact, so swing + hit are one motion;
	# attack_active must not play them a second time (Boss 2026-11-30 "no depth, ping/pak").
	var swing := AudioRules.facts({"type": "attack_started", "player": 1, "move": "blade_heavy"}, sim, 1)
	ctx.check("a heavy blade swing plays its heavy whoosh when the move starts", _names(AudioRules.pick(events["attack_started"], swing)) == ["swing_blade_heavy"])
	swing = AudioRules.facts({"type": "attack_started", "player": 1, "move": "blade_light_2"}, sim, 1)
	ctx.check("a light blade swing plays its light whoosh when the move starts", _names(AudioRules.pick(events["attack_started"], swing)) == ["swing_blade_light"])
	swing = AudioRules.facts({"type": "attack_active", "player": 1, "move": "blade_light_2"}, sim, 1)
	ctx.check("the blade whoosh is not played again on the active frames", _names(AudioRules.pick(events["attack_active"], swing)).is_empty())
	swing = AudioRules.facts({"type": "attack_active", "player": 1, "move": "blade_special"}, sim, 1)
	ctx.check("a blade skill still whooshes on its active frames (its start plays the cast)", _names(AudioRules.pick(events["attack_active"], swing)) == ["swing_blade_heavy"])
	swing = AudioRules.facts({"type": "attack_started", "player": 1, "move": "blade_special"}, sim, 1)
	ctx.check("a blade skill plays its cast sound", _names(AudioRules.pick(events["attack_started"], swing)) == ["skill_cast_blade"])
	var grunt := AudioRules.facts({"type": "attack_active", "player": 2, "move": "fists_light_1"}, sim, 1)
	ctx.check("a monster with fists does not use the player's whoosh", _names(AudioRules.pick(events["attack_active"], grunt)) == ["swing_grunt"])

	var brute := _duel(combat, "fists", "brute")
	var slam := AudioRules.facts({"type": "attack_started", "player": 2, "move": "brute_slam"}, brute, 1)
	ctx.check("the brute's slam wind-up plays the telegraph warning", slam["enemy"] and slam["kind"] == "slam" and _names(AudioRules.pick(events["attack_started"], slam)) == ["enemy_windup"])
	var died := AudioRules.facts({"type": "killed", "target": 1, "by": 2}, brute, 1)
	ctx.check("the local player dying plays the down sound and the defeat stinger", _names(AudioRules.pick(events["killed"], died)) == ["player_down", "stinger_defeat"])
	var monster_died := AudioRules.facts({"type": "killed", "target": 2, "by": 1}, brute, 1)
	ctx.check("a monster dying plays its death cry", _names(AudioRules.pick(events["killed"], monster_died)) == ["enemy_death"])
	var buff := AudioRules.facts({"type": "effect_applied", "target": 1, "effect": "haste", "stacks": 1, "source": 1}, brute, 1)
	ctx.check("a buff plays the buff sound", buff["effect_kind"] == "buff" and _names(AudioRules.pick(events["effect_applied"], buff)) == ["buff_up"])
	var loot := AudioRules.facts({"type": "loot", "player": 1, "enemy": 2, "gold": 12, "materials": {"ink": 2},
		"items": [{"slot": "head", "tier": 3, "weapon_type": ""}], "lost_items": 0, "lost_materials": {}}, brute, 1)
	ctx.check("loot with gold, a gold-tier item and materials plays all four %s" % [_names(AudioRules.pick(events["loot"], loot))],
		_names(AudioRules.pick(events["loot"], loot)) == ["gold", "item_drop", "rare_drop", "material_pickup"])
	var other_loot := loot.duplicate()
	other_loot["local"] = false
	ctx.check("someone else's loot is silent", AudioRules.pick(events["loot"], other_loot).is_empty())
	ctx.check("move kind of a monster move drops the style", AudioRules.move_kind("charger_rush", "charger") == "rush")
	ctx.check("conditions: value, list, range", AudioRules.matches({"a": 1, "b": ["x", "y"], "c": {"min": 2, "max": 4}}, {"a": 1.0, "b": "y", "c": 3})
		and not AudioRules.matches({"c": {"min": 5}}, {"c": 3}) and not AudioRules.matches({"z": true}, {}))


func _test_validation(ctx) -> void:
	var broken := {
		"cues": {"a": {"files": ["res://audio/sfx/nope.ogg"], "bus": "Loud"}},
		"events": {"hit": [{"play": ["b"]}]},
		"ui": {"click": "c"},
	}
	var errors := AudioData.validate(broken)
	ctx.check("validation finds a missing file, a bad bus, an unknown cue and a bad ui cue %s" % [errors], errors.size() >= 4)


## A real fight: the player hits a monster and the director plays swings and hits, with no errors.
func _test_fight(ctx, audio: Node, combat) -> void:
	var sim := _duel(combat, "blade")
	_played.clear()
	var attack := SimInput.new()
	for i in 90:
		attack.light = i % 12 == 0
		sim.set_input(1, attack)
		sim.tick()
		audio.handle_events(sim.events, sim, 1)
	ctx.check("a headless fight plays blade swings %s" % [_played.slice(0, 8)], "swing_blade_light" in _played)
	ctx.check("and the blade's layered steel + body hits", "hit_blade_light" in _played or "hit_blade_heavy" in _played)
	await ctx.process_frame


func _test_voices(ctx, audio: Node) -> void:
	var limit := int(AudioData.cue_settings(audio.data, "hit_light")["max_voices"])
	for i in 12:
		audio._last_played.erase("hit_light")  # (skip the cooldown to hammer the limit)
		audio.play("hit_light")
	var copies := 0
	for player in audio._voices:
		if player.playing and audio._voices[player]["cue"] == "hit_light":
			copies += 1
	ctx.check("one cue never plays more than its voice limit (%d of %d)" % [copies, limit], copies <= limit)
	_played.clear()
	audio.play("hit_heavy")
	audio.play("hit_heavy")
	ctx.check("a cue re-triggered inside its cooldown plays once", _played.count("hit_heavy") == 1)
	for i in 60:
		audio.play("footstep", null, 1.0, 0.0)
		audio._last_played.clear()
	ctx.check("the voice pool never grows (%d players busy)" % audio.active_voices(), audio.active_voices() <= int(audio.data["pools"]["SFX"]) + int(audio.data["pools"]["UI"]) + 2)
	ctx.check("far sounds are quieter, very near ones are not", audio.distance_db(3.0, audio.data["distance"]) == 0.0 and audio.distance_db(20.0, audio.data["distance"]) < -4.0)
	audio._listener = Vector3.ZERO
	ctx.check("sounds past the cull distance do not play", audio.play("enemy_death", Vector3(500, 0, 0)) == null)
	audio._listener = null
	await ctx.process_frame


func _test_ui(ctx, audio: Node) -> void:
	var button := Button.new()
	ctx.root.add_child(button)
	await ctx.process_frame
	_played.clear()
	button.pressed.emit()
	await ctx.process_frame
	await ctx.process_frame
	ctx.check("any button clicks by itself %s" % [_played], _played.count("ui_click") == 1)
	_played.clear()
	button.pressed.emit()
	audio.play_ui("equip")
	await ctx.process_frame
	await ctx.process_frame
	ctx.check("a specific UI sound in the same frame replaces the generic click %s" % [_played], _played == ["ui_equip"])
	_played.clear()
	button.set_meta("audio_ui", "")
	button.pressed.emit()
	await ctx.process_frame
	await ctx.process_frame
	ctx.check("a button can opt out of the click", _played.is_empty())
	button.queue_free()
	await ctx.process_frame


func _test_music(ctx, audio: Node) -> void:
	var data: Dictionary = audio.data
	var home: Dictionary = data["scenes"]["res://scenes/hub_home.tscn"]
	ctx.check("the sky island uses the existing hub waltz and the wind loop", home.get("music") == "hub" and home.get("ambience") == "hub_wind" and str(data["music"]["hub"]["file"]) == "res://audio/music/hub_ember_waltz.ogg")
	for action in ["gacha_stamp", "gacha_slide", "gacha_rare", "gacha_legendary"]:
		var cue := str(data["ui"][action])
		ctx.check("gacha ui %s is a real cue" % action, data["cues"].has(cue) and not data["cues"][cue]["files"].is_empty())
	var fall: Dictionary = data["cues"]["hub_waterfall"]
	ctx.check("the waterfall cue is quiet and on the Ambience bus", fall.get("bus") == "Ambience" and float(fall.get("volume_db", 0.0)) < 0.0)
	var host := Node3D.new()
	ctx.root.add_child(host)
	audio.update_points("hub_waterfall", [Vector3(0, 0, 8), Vector3(40, 0, 0), Vector3(-40, 0, 0)], Vector3.ZERO, host)
	ctx.check("two waterfall voices, not one per fall", host.get_child_count() == 2)
	var near := host.get_node("HubPoint0") as AudioStreamPlayer3D
	ctx.check("the nearer fall is the first voice", near != null and near.global_position.distance_to(Vector3(0, 0, 8)) < 0.2)
	ctx.check("a waterfall voice is on the Ambience bus and looping", near != null and near.bus == &"Ambience" and near.playing and near.stream != null and near.stream.get("loop") == true)
	audio.clear_points()
	ctx.check("clearing the falls removes the voices", host.get_child_count() == 0)
	host.queue_free()
	audio.play_music("stage", 0.05)
	ctx.check("music switches", audio.current_music() == "stage")
	var playing := 0
	for player in audio._music_players:
		if player.playing:
			playing += 1
			ctx.check("the music stream loops", player.stream.get("loop") == true)
			ctx.check("the music plays on the Music bus", player.bus == &"Music")
	ctx.check("a music player is playing", playing >= 1)
	audio.play_ambience("shrine", 0.05)
	ctx.check("ambience switches and plays on the Ambience bus", audio.current_ambience() == "shrine" and audio._ambience_players[audio._ambience_active].bus == &"Ambience")
	_played.clear()
	audio.play("stinger_stage_clear")
	ctx.check("the stage clear stinger plays", _played == ["stinger_stage_clear"])
	audio.set_bus_volume("Music", 0.5)
	ctx.check("bus volume can be set for a settings slider", absf(audio.get_bus_volume("Music") - 0.5) < 0.01)
	audio.set_bus_volume("Music", db_to_linear(-4.0))
	audio.stop_music(0.01)
	audio.play_ambience("", 0.01)
	await ctx.process_frame


func _duel(combat, style: String, enemy_type: String = "dummy_grunt") -> GameSim:
	var world := SimWorld.new()
	world.half_width = 30.0
	world.half_depth = 3.0
	world.add_solid(AABB(Vector3(-40, -0.4, -5), Vector3(80, 0.4, 10)))
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	var sim := GameSim.new(world, combat, rng)
	sim.add_player(1, Vector3(0, 0.05, 0), {"CRIRATE": 0, "STAMINA": 1000}, style)
	sim.add_enemy(2, Vector3(1.0, 0.05, 0), enemy_type)
	sim._ai.erase(2)
	sim.fighters[2].stats["HP"] = 100000.0
	sim.fighters[2].hp = 100000.0
	for i in 12:
		sim.tick()
	var face := SimInput.new()
	face.move = Vector2(0.01, 0)
	sim.set_input(1, face)
	sim.tick()
	sim.set_input(1, SimInput.new())
	return sim


static func _names(picked: Array) -> Array:
	var out := []
	for entry in picked:
		out.append(entry["cue"])
	return out


## Orc zone boss: boss moves get their own layered sounds, a boss switches the music to the boss
## layer and its death brings the stage music back; the combo sting ducks the music.
func _test_boss_rules(ctx, data: Dictionary) -> void:
	var events: Dictionary = data["events"]
	var base := {"enemy": true, "local": false, "to_local": false, "enemy_type": "orc_warlock", "target_type": "", "weapon": "orc_warlock"}
	var slam := base.duplicate()
	slam.merge({"type": "attack_active", "kind": "skyfall", "vfx_key": "monster/orc_warlock_skyfall", "vfx_preset": "boss", "vfx_on": "active"})
	var cues := AudioRules.pick(events["attack_active"], slam).map(func(e): return e["cue"])
	ctx.check("the warlock's skyfall lands with the meteor impact even when it hits no one %s" % [cues], cues.has("boss_skyfall"))
	slam["kind"] = "cataclysm"
	cues = AudioRules.pick(events["attack_active"], slam).map(func(e): return e["cue"])
	ctx.check("the warlock's cataclysm lands with the big earth boom %s" % [cues], cues.has("boss_slam"))
	var struck := base.duplicate()
	struck.merge({"type": "hit", "kind": "skyfall", "heavy_hit": true, "crit": false, "killed": false})
	cues = AudioRules.pick(events["hit"], struck).map(func(e): return e["cue"])
	ctx.check("each victim of the skyfall gets a body hit, not another boom %s" % [cues], not cues.has("boss_slam") and not cues.has("boss_skyfall") and cues.has("boss_heavy_hit"))
	var started := base.duplicate()
	started.merge({"type": "attack_started", "kind": "skyfall"})
	cues = AudioRules.pick(events["attack_started"], started).map(func(e): return e["cue"])
	ctx.check("the skyfall wind-up plays the falling rush %s" % [cues], cues.has("boss_windup") and cues.has("boss_skyfall_fall"))
	var start := base.duplicate()
	start.merge({"type": "attack_started", "kind": "bulwark"})
	cues = AudioRules.pick(events["attack_started"], start).map(func(e): return e["cue"])
	ctx.check("the bulwark plays the shield bash %s" % [cues], cues.has("boss_shield"))
	var music := ""
	for rule in events["attack_started"]:
		if rule.has("music") and AudioRules.matches(rule.get("when", {}), start):
			music = str(rule["music"])
			break
	ctx.check("a boss attacking switches to the boss music layer", music == "boss" and data["music"].has("boss"))
	var died := {"type": "killed", "target_type": "orc_warlock", "to_local": false}
	music = ""
	for rule in events["killed"]:
		if rule.has("music") and AudioRules.matches(rule.get("when", {}), died):
			music = str(rule["music"])
			break
	ctx.check("the boss dying brings the stage music back", music == "stage")
	ctx.check("the combo sting ducks the music", float(data["cues"]["combo_sting"].get("duck_music_db", 0.0)) < 0.0)
	_test_earth_rules(ctx, data)


## Ground cracks / eruptions / meteors / novas (Boss 2026-11-30): each family has its own cue, the ground sound
## plays once per blow (not per victim), and the debris under the violent VFX chunks is rate-limited.
func _test_earth_rules(ctx, data: Dictionary) -> void:
	var events: Dictionary = data["events"]
	var cues_of := func(type: String, event: Dictionary) -> Array:
		event["type"] = type
		var f := AudioRules.facts(event, null, 1)
		return AudioRules.pick(events.get(type, []), f).map(func(e): return e["cue"])
	var got: Array = cues_of.call("class_skill_release", {"player": 1, "skill": "breaker_slam", "index": 0})
	ctx.check("Breaker Slam lands with an earth slam + ground crack %s" % [got], got == ["earth_slam", "ground_crack_layer"])
	got = cues_of.call("class_skill_release", {"player": 1, "skill": "crater_leap", "index": 0})
	ctx.check("Crater Leap lands with the big earth slam %s" % [got], got.has("earth_slam_big"))
	got = cues_of.call("class_skill_release", {"player": 1, "skill": "repulse_nova", "index": 0})
	ctx.check("Repulse Nova is a force wave, not rock %s" % [got], got == ["magic_nova"])
	got = cues_of.call("class_skill_release", {"player": 1, "skill": "reaping_arc", "index": 0})
	ctx.check("a violent class skill without its own ground sound gets debris %s" % [got], got == ["debris"])
	got = cues_of.call("class_skill_release", {"player": 1, "skill": "reaping_arc", "index": 1})
	ctx.check("only the first release of a skill plays its ground sound", got.is_empty())
	got = cues_of.call("class_skill_telegraph", {"player": 1, "skill": "starfall"})
	ctx.check("Starfall's telegraph plays the meteor falling %s" % [got], got == ["meteor_fall"])
	got = cues_of.call("class_skill_impact", {"player": 1, "skill": "starfall"})
	ctx.check("Starfall's impact is a meteor impact %s" % [got], got == ["meteor_impact"])
	got = cues_of.call("area_detonated", {"player": 2, "kind": "hw_star"})
	ctx.check("the High Wizard's star marks land as meteors %s" % [got], got == ["meteor_impact"])
	got = cues_of.call("area_detonated", {"player": 2, "kind": "goblin_hex"})
	ctx.check("a hex circle is a small magic burst, not the hammer smash %s" % [got], got == ["hex_burst"])
	got = cues_of.call("attack_active", {"player": 2, "move": "mummy_boss_nova"})
	ctx.check("the Pharaoh's nova is a boss force wave with debris %s" % [got], got.has("boss_nova") and got.has("debris"))
	got = cues_of.call("projectile_ended", {"player": 2, "projectile": "pharaoh_sand_crescent", "reason": "hit"})
	ctx.check("a violent shot's end scatters debris %s" % [got], got == ["debris"])
	got = cues_of.call("projectile_ended", {"player": 2, "projectile": "pharaoh_sand_crescent", "reason": "gone"})
	ctx.check("a shot that just vanished is silent", got.is_empty())
	ctx.check("vfx facts follow data/combat/vfx.json", AudioRules.facts({"type": "class_skill_release", "skill": "breaker_slam"}, null, 1)["vfx_preset"] == "skill")
	var debris: Dictionary = data["cues"]["debris"]
	ctx.check("debris never stacks into noise (<= 2 voices, >= 150 ms cooldown, low priority)",
		int(debris.get("max_voices", 9)) <= 2 and int(debris.get("cooldown_ms", 0)) >= 150 and int(debris.get("priority", 9)) <= 4)
	for name in ["boss_slam", "ultimate_boom", "earth_slam", "meteor_impact"]:
		var stream = load(str(data["cues"][name]["files"][0]))
		ctx.check("%s is a full ground impact with a tail (%.2f s)" % [name, stream.get_length() if stream else 0.0], stream is AudioStream and stream.get_length() >= 1.2 and stream.get_length() <= 2.2)


## Crit sting (Boss 2026-12-09, "crit gets VFX + sound like Ragnarok"; 2026-12-10 deep punchy "puk"): a player or ally
## crit layers the sting over the normal hit (without the old hit_crit body), a normal hit never plays it, monster
## crits on players keep hit_crit only, build skill/rune crits play the sting.
func _test_crit_rules(ctx, data: Dictionary, combat) -> void:
	var sim := _duel(combat, "blade")
	var events: Dictionary = data["events"]
	var base := {"type": "hit", "attacker": 1, "target": 2, "power": 1.0, "launched": false, "armored": false,
		"move": "blade_light_1", "pos": Vector3.ZERO}
	var crit := base.duplicate()
	crit["crit"] = true
	var normal := base.duplicate()
	normal["crit"] = false
	var crit_cues := _names(AudioRules.pick(events["hit"], AudioRules.facts(crit, sim, 1)))
	var normal_cues := _names(AudioRules.pick(events["hit"], AudioRules.facts(normal, sim, 1)))
	ctx.check("a player crit plays the crit sting %s" % [crit_cues], "crit_sting" in crit_cues)
	ctx.check("the sting is layered on the normal hit, not instead of it %s" % [crit_cues], "hit_blade_light" in crit_cues)
	ctx.check("a normal hit does not play the crit sting %s" % [normal_cues], not "crit_sting" in normal_cues and not "hit_crit" in normal_cues)
	var heavy := crit.duplicate()
	heavy["power"] = 2.4
	ctx.check("a heavy crit also stings", "crit_sting" in _names(AudioRules.pick(events["hit"], AudioRules.facts(heavy, sim, 1))))
	var monster := {"type": "hit", "attacker": 2, "target": 1, "crit": true, "power": 1.0, "launched": false, "armored": false,
		"move": "fists_light_1", "pos": Vector3.ZERO}
	var monster_cues := _names(AudioRules.pick(events["hit"], AudioRules.facts(monster, sim, 1)))
	ctx.check("a monster crit on a player keeps its crit body, not the player's sting %s" % [monster_cues], not "crit_sting" in monster_cues and "hit_crit" in monster_cues)
	ctx.check("a player crit does not layer the old 1 s hit_crit body under the punch (A/B 2026-12-10)", not "hit_crit" in crit_cues)
	ctx.check("build_hit (build skills / runes) has sound rules", events.has("build_hit"))
	var build := {"type": "build_hit", "attacker": 1, "target": 2, "damage": 120.0, "crit": true, "source": "fireball", "kind": "skill", "pos": Vector3.ZERO}
	var build_cues := _names(AudioRules.pick(events.get("build_hit", []), AudioRules.facts(build, sim, 1)))
	ctx.check("a build skill crit plays the crit sting %s" % [build_cues], build_cues == ["crit_sting"])
	build["crit"] = false
	ctx.check("a build skill normal hit does not", not "crit_sting" in _names(AudioRules.pick(events.get("build_hit", []), AudioRules.facts(build, sim, 1))))
	var sting: Dictionary = data["cues"].get("crit_sting", {})
	ctx.check("crit_sting has 2-3 variants", sting.get("files", []).size() >= 2 and sting.get("files", []).size() <= 3)
	ctx.check("crit_sting is rate-limited (one voice, cooldown 80-100 ms)", int(sting.get("max_voices", 9)) == 1 and int(sting.get("cooldown_ms", 0)) >= 80 and int(sting.get("cooldown_ms", 0)) <= 100)
	var bytes := 0
	for file in sting.get("files", []):
		var handle := FileAccess.open(str(file), FileAccess.READ)
		if handle != null:
			bytes += handle.get_length()
		var stream = load(str(file))
		ctx.check("%s is a short sting (0.2-0.45 s)" % str(file).get_file(), stream is AudioStream and stream.get_length() >= 0.2 and stream.get_length() <= 0.45)
	ctx.check("crit stings stay small for the web (%d bytes)" % bytes, bytes > 0 and bytes < 40 * 1024)


func _test_crit_playback(ctx, audio: Node) -> void:
	audio._last_played.erase("crit_sting")
	_played.clear()
	var first: AudioStreamPlayer = audio.play("crit_sting")
	var first_db: float = first.volume_db if first != null else 0.0
	audio.play("crit_sting")
	audio.play("crit_sting")
	ctx.check("crits landing together play one sting (cooldown) %s" % [_played], _played.count("crit_sting") == 1)
	# Past the cooldown but inside the repeat window: plays, but ducked.
	audio._last_played["crit_sting"] = Time.get_ticks_msec() - 120
	var second: AudioStreamPlayer = audio.play("crit_sting")
	var duck := float(audio.data["cues"]["crit_sting"]["repeat_duck_db"])
	ctx.check("a quick repeat crit sting is ducked (%.1f -> %.1f dB)" % [first_db, second.volume_db if second != null else 0.0],
		first != null and second != null and second.volume_db <= first_db + duck + 1.1)
	audio._last_played.erase("crit_sting")
	var fresh: AudioStreamPlayer = audio.play("crit_sting")
	ctx.check("a crit after a pause is full volume again", fresh != null and fresh.volume_db > first_db + duck + 1.1)
	audio.stop_all()
	await ctx.process_frame
