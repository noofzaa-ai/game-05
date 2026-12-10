extends SceneTree
## A weapon family's clip set in the REAL game (animator 2026-12-10, from tools/shots/dual_dagger_fight_shots.gd). Run windowed:
##   godot --path . --script res://tools/anims/weapon_set_fight_shots.gd -- <out_dir> <card> <catalog item id>
## Light / heavy clips are read from the clip set the hero model actually plays (its motion() file), so the same script
## shoots the old borrowed sets and the new ones.
## In-memory profile (never saved). Equips the Teal Twin Daggers on `card` (default sword_shield, whose starter shield is
## then pushed to the stash) through the REAL equip command with refine +7 (the aura shows on both blades), then:
##   1. the Equipment tab with the off-hand cell selected (portrait + the second-dagger ghost + the dual note),
##   2. the Equipment tab with the weapon selected,
##   3. a real one-card Goblin Base wave fight at the closest zoom on the hero: idle (before contact), then the first
##      light attack clip and the first heavy clip seen (fighter_view model current_clip()), each with a 2x crop, plus the
##      same zoom from the side facing the camera's opposite (the hero's front: both hands show).
const CameraRig := preload("res://client/camera_rig.gd")
const SIZE := Vector2i(1280, 720)
var HEAVY := []
var LIGHT := []
var out := "res://build/dual_daggers"


func _initialize() -> void:
	call_deferred("run")


func _save(name: String) -> Image:
	await RenderingServer.frame_post_draw
	var image := root.get_texture().get_image()
	var path := "%s/%s.png" % [ProjectSettings.globalize_path(out), name]
	image.save_png(path)
	print("SHOT ", path)
	return image


func run() -> void:
	var args := OS.get_cmdline_user_args()
	out = str(args[0]) if args.size() > 0 else out
	var card := str(args[1]) if args.size() > 1 else "sword_shield"
	var item_id := str(args[2]) if args.size() > 2 else "race_human_dagger_weapon"
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(out))
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	DisplayServer.window_set_size(SIZE)
	root.size = SIZE
	await process_frame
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
	gs.profile.card_deck["cards"][card]["progress"] = {"level": 30, "xp": 0}
	var shield = gs.profile.loadout_of(card).item_at("offhand", 0)
	var item = ItemSystem.create_item(gs.item_rules, "shot-weapon", "weapon", 1, rng, "", item_id)
	item.refine_level = 7
	gs.profile.stash.add_item(item)
	var res: Dictionary = Commands.apply(state, {"type": "equip", "item": item.id, "source": "stash", "card": card}, rng)
	print("EQUIP ", card, " -> ", res.get("ok", false), " ", res.get("error", ""), " shield was ", shield != null, " now offhand=", gs.profile.loadout_of(card).item_at("offhand", 0), " shield in stash=", gs.profile.stash.items.has(shield))
	var screen: Control = load("res://scenes/card_deck_screen.tscn").instantiate()
	root.add_child(screen)
	await create_timer(1.0).timeout
	screen.open_character(card)
	await create_timer(0.8).timeout
	screen._character.select_slot("offhand:0")
	await create_timer(1.2).timeout
	await _save("equipment_offhand_ghost")
	screen._character.select_slot("weapon:0")
	await create_timer(0.8).timeout
	await _save("equipment_weapon")
	screen.queue_free()
	await create_timer(0.3).timeout
	# the real fight
	Deck.set_squad(gs.profile.card_deck, [card])
	gs.squad_size = 1
	if not gs.start_journey("goblin_waves", 4242):
		print("START FAILED")
		quit()
		return
	var waited := 0
	var opened := -1
	var got := {}
	while waited < 60 * 90 and got.size() < 3:
		await process_frame
		waited += 1
		var stage := current_scene
		if opened < 0 and gs.get_session() != null and stage != null and stage.get("_rig") != null:
			opened = waited
		if opened < 0:
			continue
		var views = stage.get("_views")
		var hero: Node3D = views.get(stage.get("_local_player_id")) if views != null else null
		if hero == null or hero.get("_model") == null:
			continue
		if LIGHT.is_empty():
			var moves: Dictionary = hero.get("_model").class_data(hero.get("_model").motion()).get("moves", {})
			LIGHT = [moves.get("light_1"), moves.get("light_2"), moves.get("light_3"), moves.get("light_4")]
			HEAVY = [moves.get("heavy"), moves.get("run_heavy"), moves.get("run_light"), moves.get("ultimate")]
			print("HERO motion=", hero.get("_model").motion(), " light=", LIGHT, " heavy=", HEAVY)
		var clip := str(hero.get("_model").current_clip().get("clip", ""))
		var t := float(hero.get("_model").current_clip().get("time", 0.0))
		var kind := ""
		if not got.has("idle") and waited >= opened + 90:
			kind = "idle"
		elif not got.has("attack") and LIGHT.has(clip) and t > 0.35:
			kind = "attack"
		elif not got.has("heavy") and HEAVY.has(clip) and t > 0.45:
			kind = "heavy"
		if kind.is_empty():
			continue
		got[kind] = clip
		await _shoot(stage, hero, "fight_%s" % kind, clip)
	print("GOT ", got)
	print("WEAPON_SET_FIGHT_SHOTS DONE")
	quit()


func _shoot(stage, hero: Node3D, name: String, clip: String) -> void:
	var rig = stage.get("_rig")
	var camera: Camera3D = rig.get("_camera")
	paused = true
	var keep := camera.global_transform
	var arm: Vector3 = CameraRig.ARENA_VIEW["offset"] - Vector3(0, CameraRig.ARENA_VIEW["look_y"], 0)
	var flat := Vector3(arm.x, 0, arm.z).normalized()
	var pitch := deg_to_rad(24.0)
	var face := hero.global_position + Vector3(0, CameraRig.ARENA_FACE_Y, 0)
	camera.global_transform = Transform3D(Basis(), face + (flat * cos(pitch) + Vector3.UP * sin(pitch)) * CameraRig.ARENA_CLOSEST).looking_at(face, Vector3.UP)
	for i in 3:
		await process_frame
	var image := await _save("%s_%s" % [name, clip])
	var at := camera.unproject_position(hero.global_position + Vector3(0, 0.6, 0))
	var crop_size := Vector2i(SIZE.x / 2, SIZE.y / 2)
	var r := Rect2i(Vector2i(at) - crop_size / 2, crop_size)
	r.position = r.position.clamp(Vector2i.ZERO, SIZE - crop_size)
	var crop := image.get_region(r)
	crop.resize(960, 540, Image.INTERPOLATE_LANCZOS)
	crop.save_png("%s/%s_crop.png" % [ProjectSettings.globalize_path(out), name])
	# the same closest zoom from the hero's front (the fight camera sits behind the hero, whose body hides the left hand)
	var front := -hero.global_basis.z.normalized() if hero.global_basis.z.length() > 0.0 else flat
	front.y = 0.0
	for side in [["front", front.normalized()]]:
		var dir: Vector3 = side[1]
		if dir.dot(flat) > 0.0:
			dir = -dir
		camera.global_transform = Transform3D(Basis(), face + (-dir * cos(pitch) + Vector3.UP * sin(pitch)) * CameraRig.ARENA_CLOSEST).looking_at(face, Vector3.UP)
		for i in 3:
			await process_frame
		var img := await _save("%s_%s_%s" % [name, side[0], clip])
		var at2 := camera.unproject_position(hero.global_position + Vector3(0, 0.6, 0))
		var r2 := Rect2i(Vector2i(at2) - crop_size / 2, crop_size)
		r2.position = r2.position.clamp(Vector2i.ZERO, SIZE - crop_size)
		var crop2 := img.get_region(r2)
		crop2.resize(960, 540, Image.INTERPOLATE_LANCZOS)
		crop2.save_png("%s/%s_%s_crop.png" % [ProjectSettings.globalize_path(out), name, side[0]])
	camera.global_transform = keep
	paused = false
