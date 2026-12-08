extends SceneTree
## Windowed proof of item slots v2 (Boss 2026-12-08): the item details box (client/hub_item_details.gd) of a crit_rate
## necklace, a PEN ring and a weapon with 2 card sockets, plus the boss-card socket screen of that weapon.
##   godot --path . --script res://tools/shots/items_v2_shots.gd -- build/items_v2 844x390
## Tool only.
const Details := preload("res://client/hub_item_details.gd")
const ItemSystem := preload("res://logic/item_system.gd")
const Cards := preload("res://logic/boss_cards.gd")


func _initialize() -> void:
	call_deferred("run")


func run() -> void:
	var args := OS.get_cmdline_user_args()
	var out_dir := str(args[0]) if args.size() > 0 else "build/items_v2"
	var pixels := Vector2i(844, 390)
	if args.size() > 1:
		var bits := str(args[1]).split("x")
		pixels = Vector2i(int(bits[0]), int(bits[1]))
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	DisplayServer.window_set_size(pixels)
	root.size = pixels
	await process_frame
	var gs = root.get_node("GameState")
	gs.ensure_profile()
	gs.profile.tutorial = preload("res://logic/profile.gd").done_tutorial()
	var rules = preload("res://logic/item_rules_loader.gd").load_default()
	var necklace = _jewel(rules, "necklace", "boss_orc_warlock_necklace", "CRIRATE", 2)
	var ring = _jewel(rules, "ring", "boss_grove_warden_ring", "PEN", 3)
	var weapon = gs.profile.loadout_of("sword_shield").item_at("weapon", 0)
	for id in ["card_mummy_boss", "card_goblin_knight"]:
		gs.profile.boss_cards[id] = 1
		Cards.socket(gs.profile, weapon, id)
	for shot in [["necklace_crit_rate", necklace], ["ring_pen", ring], ["weapon_two_sockets", weapon]]:
		await _details(rules, shot[1], "%s/%s_%dx%d.png" % [out_dir, shot[0], pixels.x, pixels.y], pixels)
	var screen = load("res://client/boss_cards_screen.gd").new()
	gs.profile.boss_cards["card_orc_warlock"] = 1
	screen.setup(gs.profile, weapon)
	root.add_child(screen)
	screen.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	await create_timer(1.2).timeout
	await _save("%s/socket_screen_two_cards_%dx%d.png" % [out_dir, pixels.x, pixels.y])
	quit()


## A jewellery piece of catalog `item_id` whose ONE beat line is `stat` (seeds tried until the roll gives it).
func _jewel(rules, slot: String, item_id: String, stat: String, tier: int):
	for seed in 400:
		var rng := RandomNumberGenerator.new()
		rng.seed = seed
		var it = ItemSystem.create_item(rules, "shot-%s-%d" % [slot, seed], slot, tier, rng, "", item_id)
		if it != null and it.beat_stat == stat:
			return it
	return null


func _details(rules, item, path: String, pixels: Vector2i) -> void:
	var back := ColorRect.new()
	back.color = preload("res://client/card_tokens.gd").HUB_PAPER_EDGE
	root.add_child(back)
	back.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var d = Details.new()
	root.add_child(d)
	d.position = Vector2(16, 16)
	d.size = Vector2(pixels.x - 32, pixels.y - 32)
	d.layout_box(pixels.x - 32, pixels.y - 32, 44.0, 1.0, true)
	d.show_item(item, rules)
	await create_timer(0.6).timeout
	await _save(path)
	d.queue_free()
	back.queue_free()
	await process_frame


func _save(path: String) -> void:
	await RenderingServer.frame_post_draw
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://" + path.get_base_dir()))
	root.get_texture().get_image().save_png("res://" + path)
	print("SHOT ", path)
