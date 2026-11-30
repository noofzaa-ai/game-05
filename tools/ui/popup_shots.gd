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
	for pair in [["sword_shield", "human"], ["greatsword", "viking"], ["longbow", "elf"]]:
		deck["cards"][pair[0]]["race"] = pair[1]
	deck["squad"] = ["sword_shield", "greatsword", "longbow"]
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
	var moment = stage.get("_combo_moment")
	var fight = stage.get("_combo_fight")
	var numbers = stage.get("_combat_numbers")
	var session = stage.get("_session")
	var ids: Array = panel.get("_order")
	var enemy := -1
	for id in session.fighters:
		if session.fighters[id].team != "player" and session.fighters[id].is_alive():
			enemy = int(id)
			break
	# 1 race ultimates on the squad cards (all three at once: the worst case)
	var ults := [["Commander's Call", "human"], ["Ragnarok Whirl", "viking"], ["Guardian Seedshot", "elf"]]
	for i in mini(ids.size(), 3):
		panel.ultimate_callout(int(ids[i]), ults[i][0], ults[i][1])
	await _wait(0.3)
	await _shot(shots, tag + "_1_ult_cards")
	await _wait(1.3)
	# 2 a lone fighter's ultimate (the HUD banner)
	hud.show_skill_banner("Ragnarok Whirl")
	await _wait(0.3)
	await _shot(shots, tag + "_2_lone_ult")
	await _wait(1.4)
	# 3 a combo: partner cast, the payoff twice (x2), the counter and combo damage numbers over the target
	moment.on_event({"type": "skill_cast", "class_skill": true, "skill": "shield_rush", "player": int(ids[0])})
	var ev := {"type": "combo", "attacker": int(ids[1]), "target": enemy, "skill": "reaping_arc", "states": ["stagger", "sunder"]}
	for k in 3:
		fight.on_combo(ev)
	moment.on_event(ev)
	moment.on_event(ev)
	if enemy >= 0:
		var at: Vector3 = session.bodies[enemy].position
		numbers.show_amount(at, 486, numbers.COMBO)
		numbers.show_amount(at + Vector3(0.6, 0, 0), 312, numbers.COMBO)
		numbers.show_amount(at + Vector3(-0.8, 0, 0.3), 57, 0)
	await _wait(0.35)
	await _shot(shots, tag + "_3_combo")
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
	# 8 Thai: the longest ultimate names on the cards + a Thai skill banner + a Thai combo (CardTokens.language = th)
	CardTokens.language = "th"
	hud.add_loot("+1 ดาบใหญ่บุปผาทองคำแห่งรุ่งอรุณ Lv 15", Color(1, 0.77, 0.3))
	var thai := [["วังวนแร็กนาร็อก", "viking"], ["ห่าศรเพชฌฆาต", "viking"], ["เอกภาวะอาคม", "runeborn"]]
	for i in mini(ids.size(), 3):
		panel.ultimate_callout(int(ids[i]), thai[i][0], thai[i][1])
	moment.on_event({"type": "combo", "attacker": int(ids[1]), "target": enemy, "skill": "starfall", "states": ["cluster"]})
	if enemy >= 0:
		numbers.show_amount(session.bodies[enemy].position, 742, numbers.COMBO)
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
