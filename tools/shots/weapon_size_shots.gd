extends SceneTree
## Held weapon size evidence (Boss 2026-12-10: the war hammer looked far too big; dagger vs sword check). Run windowed:
##   godot --path . --script res://tools/shots/weapon_size_shots.gd -- <out_dir> <tag> <job> [wait_frames]   (tag: before / after;
##   job: greatsword / hammer / sword / dagger / spear / spear_on_magic / spear_lv15 / dagger_lv15 / hammer_lv15, one process per job: a fight is left running)
## For each job (card, catalog weapon): equips the weapon through the REAL equip command (in-memory profile, never saved),
## shoots the hub (+ the card enlarged), the Equipment tab (portrait), then a real one-card wave fight paused `wait_frames` after the stage opens: the default auto
## framing and the closest zoom (camera_rig ARENA_CLOSEST on the hero), each with a 3x crop around the hero.
const CameraRig := preload("res://client/camera_rig.gd")
const JOBS := [["greatsword", "race_human_greatsword_weapon", "greatsword"], ["greatsword", "race_human_hammer_weapon", "hammer"],
	["sword_shield", "race_human_sword_shield_weapon", "sword"], ["sword_shield", "race_human_dagger_weapon", "dagger"],
	["greatsword", "race_human_spear_weapon", "spear"], ["magic", "race_human_spear_weapon", "spear_on_magic"], ["greatsword", "race_human_spear_weapon_lv15", "spear_lv15"],
	["sword_shield", "race_human_dagger_weapon_lv15", "dagger_lv15"], ["greatsword", "race_human_hammer_weapon_lv15", "hammer_lv15"]]
const SIZE := Vector2i(1280, 720)
var wait := 260  ## frames after the stage opens (small = the heroes still walking in, no skill effects over them)


func _initialize() -> void:
	call_deferred("run")


func _save(out: String, name: String) -> Image:
	await RenderingServer.frame_post_draw
	var image := root.get_texture().get_image()
	var path := "%s/%s.png" % [ProjectSettings.globalize_path(out), name]
	image.save_png(path)
	print("SHOT ", path)
	return image


func run() -> void:
	var args := OS.get_cmdline_user_args()
	var out := str(args[0]) if args.size() > 0 else "res://build/weapon_size"
	var tag := str(args[1]) if args.size() > 1 else "after"
	var only := str(args[2]) if args.size() > 2 else ""
	wait = int(args[3]) if args.size() > 3 else 260
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(out))
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	DisplayServer.window_set_size(SIZE)
	root.size = SIZE
	await process_frame
	for job in JOBS:
		if only == job[2]:
			await _job(out, tag, job)
	print("WEAPON_SIZE_SHOTS DONE")
	quit()


func _job(out: String, tag: String, job: Array) -> void:
	var gs = root.get_node("GameState")
	gs.ensure_profile()
	var Profile := preload("res://logic/profile.gd")
	var Deck := preload("res://logic/card_deck.gd")
	var Commands := preload("res://logic/commands.gd")
	var ItemSystem := preload("res://logic/item_system.gd")
	gs.profile.tutorial = Profile.done_tutorial()
	var rng := RandomNumberGenerator.new()
	rng.seed = 1210
	var state := {"profile": gs.profile, "rules": gs.item_rules, "camp": gs.camp_data, "location": "camp", "cosmetics": preload("res://logic/cosmetic_options.gd").load_default()}
	gs.profile.card_deck["cards"][job[0]]["progress"] = {"level": 30, "xp": 0}  # before the equip: a level-15 piece needs the level
	var item = ItemSystem.create_item(gs.item_rules, "size-%s-%s" % [tag, job[2]], "weapon", 1, rng, "", job[1])
	gs.profile.stash.add_item(item)
	var res: Dictionary = Commands.apply(state, {"type": "equip", "item": item.id, "source": "stash", "card": job[0]}, rng)
	print("EQUIP ", job[0], " ", job[1], " -> ", res.get("ok", false), " ", res.get("error", ""))
	# Equipment tab portrait
	var screen: Control = load("res://scenes/card_deck_screen.tscn").instantiate()
	root.add_child(screen)
	await create_timer(1.0).timeout
	# the hub: the card itself (its portrait), cropped and enlarged
	var hub := await _save(out, "%s_hub_%s" % [tag, job[2]])
	var cards: Dictionary = screen.get("_cards") if screen.get("_cards") is Dictionary else {}
	if cards.has(job[0]):
		var rect := Rect2i((cards[job[0]] as Control).get_global_rect()).intersection(Rect2i(Vector2i.ZERO, SIZE))
		if rect.size.x > 8:
			var card_img := hub.get_region(rect)
			card_img.resize(rect.size.x * 2, rect.size.y * 2, Image.INTERPOLATE_LANCZOS)
			card_img.save_png("%s/%s_hubcard_%s.png" % [ProjectSettings.globalize_path(out), tag, job[2]])
	screen.open_character(job[0])
	await create_timer(0.8).timeout
	screen._character.select_slot("weapon:0")
	await create_timer(1.2).timeout
	await _save(out, "%s_equipment_%s" % [tag, job[2]])
	screen.queue_free()
	await create_timer(0.3).timeout
	# Fight
	Deck.set_squad(gs.profile.card_deck, [job[0]])
	gs.profile.card_deck["cards"][job[0]]["progress"] = {"level": 30, "xp": 0}
	gs.squad_size = 1
	if not gs.start_journey("goblin_waves", 4242):
		print("START FAILED")
		return
	var waited := 0
	var opened := -1
	while waited < 60 * 60:
		await process_frame
		waited += 1
		if opened < 0 and gs.get_session() != null and current_scene != null and current_scene.get("_rig") != null:
			opened = waited
		if opened >= 0 and waited >= opened + wait:
			break
	var stage := current_scene
	var rig = stage.get("_rig")
	var camera: Camera3D = rig.get("_camera")
	paused = true
	await process_frame
	var hero: Node3D = stage.get("_views")[stage.get("_local_player_id")]
	var views := {"default": camera.global_transform}
	var arm: Vector3 = CameraRig.ARENA_VIEW["offset"] - Vector3(0, CameraRig.ARENA_VIEW["look_y"], 0)
	var flat := Vector3(arm.x, 0, arm.z).normalized()
	var pitch := deg_to_rad(24.0)
	var face := hero.global_position + Vector3(0, CameraRig.ARENA_FACE_Y, 0)
	views["closest"] = Transform3D(Basis(), face + (flat * cos(pitch) + Vector3.UP * sin(pitch)) * CameraRig.ARENA_CLOSEST).looking_at(face, Vector3.UP)
	for name in ["default", "closest"]:
		camera.global_transform = views[name]
		for i in 4:
			await process_frame
		var image := await _save(out, "%s_fight_%s_%s" % [tag, name, job[2]])
		var at := camera.unproject_position(hero.global_position + Vector3(0, 0.7, 0))
		var crop_size := Vector2i(SIZE.x / 4, SIZE.y / 4) if name == "default" else Vector2i(SIZE.x / 2, SIZE.y / 2) * 3 / 2
		var r := Rect2i(Vector2i(at) - crop_size / 2, crop_size)
		r.position = r.position.clamp(Vector2i.ZERO, SIZE - crop_size)
		var crop := image.get_region(r)
		crop.resize(960, 540, Image.INTERPOLATE_LANCZOS)
		crop.save_png("%s/%s_crop_%s_%s.png" % [ProjectSettings.globalize_path(out), tag, name, job[2]])
	paused = false
