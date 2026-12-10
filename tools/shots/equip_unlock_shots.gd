extends SceneTree
## Classless equipment evidence (Boss 2026-12-10): the Equipment tab with Gravestroke (greatsword card) holding a longbow
## and Inkwright (magic card) holding a war hammer, both equipped through the REAL equip command; then a fight with
## Gravestroke holding the longbow and casting a bow skill (Tracer Shot), the bow in hand.
## In-memory profile only (never saved). Run windowed (not headless):
##   godot --path . --script res://tools/shots/equip_unlock_shots.gd -- [out_dir] [width height]   default res://build/equip_unlock 1280 720
## Any other size (844 390) takes only the Equipment tab frames (suffix _<w>x<h>). The off-hand frames select the off-hand
## cell: a two-handed weapon shows there as a faint mirror (Boss 2026-12-10) with its read-only details.
const JOBS := [["greatsword", "race_elf_longbow_weapon", "gravestroke_longbow"], ["magic", "race_human_hammer_weapon", "inkwright_hammer"]]


func _initialize() -> void:
	call_deferred("run")


func _save(out: String, name: String) -> void:
	await RenderingServer.frame_post_draw
	var path := "%s/%s.png" % [ProjectSettings.globalize_path(out), name]
	root.get_texture().get_image().save_png(path)
	print("SHOT ", path)


## A 4x enlarged 240x180 crop around fighter 1 (the hero) of the frame just drawn, so the weapon in hand is readable.
func _save_close(out: String, name: String) -> void:
	var stage = null
	for node in root.find_children("*", "Node3D", true, false):
		if node.get("_views") is Dictionary and node.get("_rig") != null:
			stage = node
			break
	if stage == null or not stage._views.has(1):
		return
	var cam: Camera3D = root.get_viewport().get_camera_3d()
	if cam == null:
		return
	var at: Vector2 = cam.unproject_position((stage._views[1] as Node3D).global_position + Vector3(0, 0.6, 0))
	var image := root.get_texture().get_image()
	var rect := Rect2i(Vector2i(at) - Vector2i(120, 90), Vector2i(240, 180))
	rect.position = rect.position.clamp(Vector2i.ZERO, image.get_size() - rect.size)
	var crop := image.get_region(rect)
	crop.resize(960, 720, Image.INTERPOLATE_LANCZOS)
	var path := "%s/%s.png" % [ProjectSettings.globalize_path(out), name]
	crop.save_png(path)
	print("SHOT ", path)


func run() -> void:
	var args := OS.get_cmdline_user_args()
	var out := str(args[0]) if args.size() > 0 else "res://build/equip_unlock"
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(out))
	var size := Vector2i(1280, 720) if args.size() < 2 else Vector2i(int(args[1]), int(args[2]))
	var tag := "" if size == Vector2i(1280, 720) else "_%dx%d" % [size.x, size.y]
	var fight := size == Vector2i(1280, 720)
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	DisplayServer.window_set_size(size)
	root.size = size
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
	for job in JOBS:
		var item = ItemSystem.create_item(gs.item_rules, "shot-" + job[2], "weapon", 1, rng, "", job[1])
		gs.profile.stash.add_item(item)
		var res: Dictionary = Commands.apply(state, {"type": "equip", "item": item.id, "source": "stash", "card": job[0]}, rng)
		print("EQUIP ", job[0], " ", job[1], " -> ", res.get("ok", false), " ", res.get("error", ""), " weapon_of=", preload("res://logic/build/card_build.gd").weapon_of(gs.profile, job[0]))
	var screen: Control = load("res://scenes/card_deck_screen.tscn").instantiate()
	root.add_child(screen)
	await create_timer(1.0).timeout
	for job in JOBS:
		var ch = screen._character
		if ch.visible:
			ch._show_card(job[0])
		else:
			screen.open_character(job[0])
		await create_timer(0.8).timeout
		ch.select_slot("weapon:0")
		await create_timer(1.2).timeout
		print("PORTRAIT ", job[0], " motion=", ch._portrait.model.motion(), " class=", ch._portrait.model.class_id)
		await _save(out, "equipment_" + job[2] + tag)
		ch.select_slot("offhand:0")  # the two-handed weapon's faint mirror in the off hand (Boss 2026-12-10), read-only details
		await create_timer(0.6).timeout
		print("GHOST ", job[0], " ghost=", ch._slots["offhand:0"].ghost != null, " item=", ch._slots["offhand:0"].item)
		await _save(out, "equipment_" + job[2] + "_offhand_ghost" + tag)
	screen.queue_free()
	await create_timer(0.3).timeout
	if not fight:
		print("EQUIP_UNLOCK_SHOTS DONE")
		quit()
		return
	# The fight: Gravestroke alone, holding the longbow, with a bow build (Tracer Shot).
	Deck.set_squad(gs.profile.card_deck, ["greatsword"])
	gs.profile.card_deck["cards"]["greatsword"]["progress"] = {"level": 30, "xp": 0}
	Deck.set_build(gs.profile.card_deck, "greatsword", {"nodes": [], "skills": [{"id": "tracer_shot", "runes": []}]})
	gs.squad_size = 1
	if not gs.start_journey("goblin_waves", 4242):
		print("START FAILED")
		quit(1)
		return
	var seen := -1
	var shot := 0
	for waited in 60 * 90:
		await process_frame
		var session = gs.get_session()
		if seen < 0 and session != null:
			for e in session.events:
				if str(e.get("type", "")) == "build_cast" and str(e.get("skill", "")) == "tracer_shot":
					seen = waited
					print("CAST tracer_shot at frame ", waited, " style=", session.fighters[1].style if session.fighters.has(1) else "?")
		if seen >= 0 and (waited - seen) % 8 == 2:
			await _save(out, "fight_gravestroke_longbow_%02d" % shot)
			_save_close(out, "fight_gravestroke_longbow_close_%02d" % shot)
			shot += 1
			if shot >= 4:
				break
	print("EQUIP_UNLOCK_SHOTS DONE")
	quit()
