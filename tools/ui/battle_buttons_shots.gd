extends SceneTree
## Battle-screen buttons + name tags shots (ux-ui 2026-11-30, Boss on staging 0df47c06ef45): the Lag Report button
## (client/network_status.gd), the squad room's "Next card" button + synergy line (client/online/squad_room_hud.gd), the
## hero name tags (PartyStatus Label3D / client/ink_name_tag.gd) and the fighters' floating words (client/combo_fight.gd).
##   godot --path . --script res://tools/ui/battle_buttons_shots.gd -- --style=<current|A> --size=1601x720 --shots=<dir>
## Runs the local wave fight and attaches those online-only nodes with display stubs (no network). Run windowed.
const Options := preload("res://client/graphics_options.gd")
const InkPopups := preload("res://client/ink_popups.gd")


class StubSession:
	## Just enough of an online session for the HUD pieces to draw (display only).
	var ready := true
	var connected := true
	var fighters := {}
	var journey = null
	var names := {1: "Mai", 2: "Mai", 3: "Mai", 4: "Ton", 5: "Ton"}
	var corrections := 0
	var lag_decode_us := 0
	var lag_packets := 0
	var lag_poll_us := 0
	var lag_reconcile_us := 0
	var lag_reconciles := 0
	var lag_replay_ticks := 0
	var lag_states := 0
	var lag_step_us := 0
	var metadata_apply_us := 0
	var server_state := {}
	func debug_metrics() -> Dictionary: return {"ping_ms": 48, "ping_age_ms": 200}
	func is_squad_room() -> bool: return true
	func is_lobby() -> bool: return false
	func party_view() -> Dictionary: return {"members": [{"id": 1, "name": "Mai"}, {"id": 4, "name": "Ton"}]}
	func synergy_groups() -> Array: return [{"group": "mine", "players": [1], "kind": "pair", "race": "elf", "name": "Pair"}, {"group": "b", "players": [4], "kind": "trio", "race": "viking", "name": "Trio"}]
	func player_id() -> int: return 1
	func fighters_of() -> Array: return [1, 2, 3]
	func auto_continue_left() -> float: return -1.0
	func is_leader() -> bool: return true


func _initialize() -> void:
	call_deferred("run")


func run() -> void:
	var size := Vector2i(1601, 720)
	var shots := "build/ui_popups/battle_buttons/current"
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--size="):
			var parts := a.substr(7).split("x")
			size = Vector2i(int(parts[0]), int(parts[1]))
		elif a.begins_with("--shots="): shots = a.substr(8)
		elif a.begins_with("--style="): InkPopups.override_style = a.substr(8)
	var had_config := FileAccess.file_exists(Options.PATH)
	DisplayServer.window_set_size(size)
	root.size = size
	await process_frame
	var game_state = root.get_node("GameState")
	game_state.ensure_profile()
	var deck: Dictionary = game_state.profile.card_deck
	for pair in [["sword_shield", "human"], ["greatsword", "viking"], ["longbow", "elf"]]:
		deck["cards"][pair[0]]["race"] = pair[1]
	deck["squad"] = ["sword_shield", "greatsword", "longbow"]
	seed(7)
	game_state.start_journey(game_state.DEFAULT_JOURNEY, 7)
	await _frames(360)
	var stage: Node = current_scene
	stage.set_physics_process(false)
	DirAccess.make_dir_recursive_absolute(shots)
	var tag := "%dx%d" % [size.x, size.y]
	var stub := StubSession.new()
	stub.fighters = stage.get("_session").fighters
	# the Lag Report + ping readout (online fights only)
	var net = load("res://client/network_status.gd").new()
	net.session = stub
	net.hud = stage.get("_hud")
	stage.add_child(net)
	# the squad room HUD: synergy line + Next card
	var room = load("res://client/online/squad_room_hud.gd").new()
	room.session = stub
	stage.add_child(room)
	# hero name tags as an online room shows them ("Name  hp / max"; a friend's card tinted)
	var views: Dictionary = stage.get("_views")
	var session = stage.get("_session")
	var inked := 0
	for id in views:
		if session.fighters[id].team != "player":
			continue
		var tag3d: Label3D = load("res://client/ink_battle_ui.gd").name_tag()
		if tag3d == null:
			tag3d = Label3D.new()
			tag3d.name = "PartyStatus"
			tag3d.position.y = 2.1
			tag3d.font_size = 28
			tag3d.pixel_size = .004
			tag3d.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		views[id].add_child(tag3d)
		var f = session.fighters[id]
		tag3d.text = "%s  %.0f / %.0f" % [["Mai", "Mai", "Ton"][inked % 3], f.hp, f.max_hp()]
		if inked == 2:
			if tag3d.has_method("set_friend"): tag3d.set_friend(true)
			else: tag3d.modulate = Color(0.7, 0.85, 1.0)
		inked += 1
	# floating words over fighters (the fight text lanes: DOWN / REVIVED / a status)
	var fight = stage.get("_combo_fight")
	var ids: Array = stage.get("_squad_panel").get("_order")
	for id in session.fighters:
		if session.fighters[id].team != "player" and session.fighters[id].is_alive():
			fight.say(int(id), "ultimate", "ENRAGED", Color(1.0, 0.5, 0.35))
			break
	fight.say(int(ids[0]), "squad_state", "REVIVED", Color.PALE_GREEN)
	await _wait(0.5)
	await _shot(shots, tag + "_1_battle")
	var rig = stage.get("_rig")
	if rig != null:
		for i in 10: rig._orbit(Vector2.ZERO, 0.7)
	fight.say(int(ids[1]), "squad_state", "DOWN", Color.MEDIUM_PURPLE)
	await _wait(1.0)
	await _shot(shots, tag + "_2_close")
	if not had_config: DirAccess.remove_absolute(ProjectSettings.globalize_path(Options.PATH))
	quit()


func _shot(dir: String, name: String) -> void:
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(dir.path_join(name + ".png"))
	print("shot ", name)


func _wait(seconds: float) -> void:
	var end := Time.get_ticks_msec() + int(seconds * 1000.0)
	while Time.get_ticks_msec() < end:
		await process_frame


func _frames(n: int) -> void:
	for i in n:
		await process_frame
