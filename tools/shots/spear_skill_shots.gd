extends SceneTree
## Teal Spear in a real build fight (Boss 2026-12-10). Run windowed (not headless):
##   godot --path . --script res://tools/shots/spear_skill_shots.gd -- <card> <skill> <out_dir> [frames] [every] [item_id]
## Equips the spear (catalog `item_id`, default race_human_spear_weapon) on `card` through the REAL equip command
## (in-memory profile, never saved), asks CardBuild.skill_problem whether `skill` fits (the reach kit: long_thrust /
## vaulting_spear), sets a build with only that skill, starts the Goblin Base wave journey and from the first cast of the
## skill saves `frames` 1280x720 shots every `every` frames at the game's closest-zoom pitch (5 m), plus the default camera.
const CardBuild := preload("res://logic/build/card_build.gd")


func _initialize() -> void:
	call_deferred("run")


func run() -> void:
	var args := OS.get_cmdline_user_args()
	var card := str(args[0])
	var skill := str(args[1])
	var out := str(args[2])
	var frames := int(args[3]) if args.size() > 3 else 6
	var every := int(args[4]) if args.size() > 4 else 4
	var item_id := str(args[5]) if args.size() > 5 else "race_human_spear_weapon"
	var size := Vector2i(1280, 720)
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	DisplayServer.window_set_size(size)
	root.size = size
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(out))
	Engine.time_scale = 0.25
	await process_frame
	var gs = root.get_node("GameState")
	gs.ensure_profile()
	var Deck := preload("res://logic/card_deck.gd")
	var Profile := preload("res://logic/profile.gd")
	var Commands := preload("res://logic/commands.gd")
	var ItemSystem := preload("res://logic/item_system.gd")
	gs.profile.tutorial = Profile.done_tutorial()
	gs.profile.card_deck["cards"][card]["progress"] = {"level": 30, "xp": 0}
	var rng := RandomNumberGenerator.new()
	rng.seed = 1210
	var state := {"profile": gs.profile, "rules": gs.item_rules, "camp": gs.camp_data, "location": "camp", "cosmetics": preload("res://logic/cosmetic_options.gd").load_default()}
	var item = ItemSystem.create_item(gs.item_rules, "spear-shot-%s" % card, "weapon", 1, rng, "", item_id)
	gs.profile.stash.add_item(item)
	var res: Dictionary = Commands.apply(state, {"type": "equip", "item": item.id, "source": "stash", "card": card}, rng)
	var weapon := CardBuild.weapon_of(gs.profile, card)
	print("EQUIP ", card, " ", item_id, " -> ", res.get("ok", false), " ", res.get("error", ""), " held family ", weapon)
	print("SKILL ", skill, " problem ", CardBuild.skill_problem({"nodes": [], "skills": []}, card, weapon, skill))
	Deck.set_squad(gs.profile.card_deck, [card])
	Deck.set_build(gs.profile.card_deck, card, {"nodes": [], "skills": [{"id": skill, "runes": []}]})
	gs.squad_size = 1
	if not gs.start_journey("goblin_waves", 4242):
		print("START FAILED")
		quit(1)
		return
	var seen := -1
	var shot := 0
	var waited := 0
	while shot < frames and waited < 60 * 120:
		await process_frame
		waited += 1
		var session = gs.get_session()
		if seen < 0 and session != null:
			for e in session.events:
				if str(e.get("type", "")) == "build_cast" and str(e.get("skill", "")) == skill and not bool(e.get("triggered", false)):
					seen = waited
					print("CAST ", skill, " at frame ", waited)
		if seen >= 0 and (waited - seen) % every == 0:
			var stage := current_scene
			var hero: Node3D = stage.get("_views")[stage.get("_local_player_id")]
			var rig = stage.get("_rig")
			var camera: Camera3D = rig.get("_camera")
			if shot == 0:
				await RenderingServer.frame_post_draw
				root.get_texture().get_image().save_png("%s/%s_%s_default.png" % [ProjectSettings.globalize_path(out), card, skill])
			rig.process_mode = Node.PROCESS_MODE_DISABLED
			camera.fov = 40.0
			var view: Dictionary = rig.ARENA_VIEW
			var arm: Vector3 = (view["offset"] as Vector3) - Vector3(0, float(view["look_y"]), 0)
			var flat := Vector3(arm.x, 0, arm.z).normalized().rotated(Vector3.UP, deg_to_rad(70.0))
			var pitch := deg_to_rad(24.0)
			var aim := hero.global_position + Vector3(0, 0.7, 0)
			camera.global_transform = Transform3D(Basis(), aim + (flat * cos(pitch) + Vector3.UP * sin(pitch)) * 5.0).looking_at(aim, Vector3.UP)
			await RenderingServer.frame_post_draw
			var path := "%s/%s_%s_%02d.png" % [ProjectSettings.globalize_path(out), card, skill, shot]
			root.get_texture().get_image().save_png(path)
			print("SHOT ", path)
			shot += 1
	if seen < 0:
		print("NO CAST of ", skill)
	quit()
