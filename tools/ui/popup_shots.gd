extends SceneTree
## Fight pop-up + name-plate shots for the popup restyle study (ux-ui 2026-11-30, data/ui/popup_style.json).
##   godot --path . --script res://tools/ui/popup_shots.gd -- --style=<current|A|B|C> --size=1601x720 --shots=<dir>
## Starts the real wave fight, freezes the sim, then fires each pop-up through the stage's own nodes and saves
## <dir>/<WxH>_<shot>.png. Run windowed (not --headless). Display only.
const Options := preload("res://client/graphics_options.gd")
const InkPopups := preload("res://client/ink_popups.gd")
const CardTokens := preload("res://client/card_tokens.gd")


func _initialize() -> void:
	call_deferred("run")


func run() -> void:
	var size := Vector2i(1601, 720)
	var shots := "build/ui_popups/current"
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
	deck["squad"] = ["sword_shield"]
	seed(7)
	game_state.start_journey(game_state.DEFAULT_JOURNEY, 7)
	await _frames(420)
	var stage: Node = current_scene
	stage.set_physics_process(false)
	stage_node = stage
	DirAccess.make_dir_recursive_absolute(shots)
	var tag := "%dx%d" % [size.x, size.y]
	var hud = stage.get("_hud")
	var panel = stage.get("_squad_panel")
	var numbers = stage.get("_combat_numbers")
	var session = stage.get("_session")
	var enemy := -1
	for id in session.fighters:
		if session.fighters[id].team != "player" and session.fighters[id].is_alive():
			enemy = int(id)
			break
	# 2 a skill name banner on the HUD
	hud.show_skill_banner("Breaker Slam")
	await _wait(0.3)
	await _shot(shots, tag + "_2_banner")
	await _wait(1.4)
	# 3 damage numbers over an enemy (normal and crit)
	if enemy >= 0:
		var at: Vector3 = session.bodies[enemy].position
		numbers.show_amount(at, 486, 1)
		numbers.show_amount(at + Vector3(-0.8, 0, 0.3), 57, 0)
	await _wait(0.35)
	await _shot(shots, tag + "_3_numbers")
	await _wait(1.6)
	# 4 wave banners
	hud.show_skill_banner("Wave 3")
	await _wait(0.3)
	await _shot(shots, tag + "_4_wave")
	await _wait(1.4)
	hud.show_skill_banner("BOSS WAVE")
	await _wait(0.3)
	await _shot(shots, tag + "_5_boss_wave")
	await _wait(1.4)
	# 6 STAGE CLEAR
	hud.set_banner("STAGE CLEAR")
	await _wait(0.2)
	await _shot(shots, tag + "_6_stage_clear")
	hud.set_banner("")
	# 8 Thai: a Thai loot line + a Thai skill banner (CardTokens.language = th)
	CardTokens.language = "th"
	hud.add_loot("+1 ดาบใหญ่บุปผาทองคำแห่งรุ่งอรุณ Lv 15", Color(1, 0.77, 0.3))
	await _wait(0.3)
	await _shot(shots, tag + "_8_thai")
	await _wait(1.6)
	hud.show_skill_banner("ศรเมล็ดพิทักษ์แห่งป่าลึก")
	await _wait(0.08)
	await _shot(shots, tag + "_9_wipe_mid")
	await _wait(0.4)
	await _shot(shots, tag + "_9_thai_banner")
	CardTokens.language = "en"
	await _wait(1.4)
	# 7 name plates up close: enemy bars, squad card names, the boss name line
	hud.set_boss("Goblin Chief", 0.62)
	var rig = stage.get("_rig")
	if rig != null:
		for i in 10: rig._orbit(Vector2.ZERO, 0.7)
	await _wait(1.2)
	await _shot(shots, tag + "_7_names")
	if not had_config: DirAccess.remove_absolute(ProjectSettings.globalize_path(Options.PATH))
	quit()


func _shot(dir: String, name: String) -> void:
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(dir.path_join(name + ".png"))
	print("shot ", name)


var stage_node: Node


func _wait(seconds: float) -> void:
	var end := Time.get_ticks_msec() + int(seconds * 1000.0)
	while Time.get_ticks_msec() < end:
		await process_frame
		if stage_node != null: stage_node._update_popup_keep_out()  # (the sim is frozen: refresh what physics would)


func _frames(n: int) -> void:
	for i in n:
		await process_frame
