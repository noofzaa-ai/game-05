extends SceneTree
## The new weapon families (Teal Dagger, Teal War Hammer) on the character screen: the item is put straight into the card's
## weapon slot IN MEMORY (never saved; since Boss 2026-12-10 the equip command accepts any family on any card, see
## tools/shots/equip_unlock_shots.gd), the item selected so the info pane and its icon show. Two frames per item:
##   screen_<name>_as_is.png   what the screen draws today (the portrait passes the class style, so ItemAssets.looks()
##                             shows only a weapon whose weapon_type is that style)
##   screen_<name>_worn.png    the portrait dressed with the item's own style (what it looks like once the client shows any
##                             family the card holds)
## Run windowed: godot --path . --script res://tools/shots/new_weapon_screen_shots.gd   Output: build/new_weapons/
const OUT := "res://build/new_weapons/"
const JOBS := [["sword_shield", "race_human_dagger_weapon", "dagger"], ["greatsword", "race_human_hammer_weapon", "hammer"]]


func _initialize() -> void:
	call_deferred("run")


func run() -> void:
	var size := Vector2i(1280, 720)
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	DisplayServer.window_set_size(size)
	root.size = size
	await process_frame
	var gs = root.get_node("GameState")
	gs.ensure_profile()
	gs.profile.tutorial = preload("res://logic/profile.gd").done_tutorial()
	var ItemSystem := preload("res://logic/item_system.gd")
	var ItemAssets := preload("res://client/item_assets.gd")
	var screen: Control = load("res://scenes/card_deck_screen.tscn").instantiate()
	root.add_child(screen)
	await create_timer(1.0).timeout
	for job in JOBS:
		var item = ItemSystem.create_item(gs.item_rules, "shot-" + job[2], "weapon", 0, RandomNumberGenerator.new(), job[2], job[1])
		var loadout = gs.profile.loadout_of(job[0])
		loadout.equip(item)  # in memory only (Loadout.equip has no family rule; the equip command does)
		print("ITEM ", job[1], " type=", item.weapon_type, " icon=", ItemAssets.icon_for_id(job[1], gs.item_rules.catalog) != null)
		var ch = screen._character
		if ch.visible:
			ch._show_card(job[0])  # the screen is already open: switch card like Q / E
		else:
			screen.open_character(job[0])
		await create_timer(0.8).timeout
		ch.select_slot("weapon:0")
		await create_timer(0.6).timeout
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png(ProjectSettings.globalize_path(OUT + "screen_%s_as_is.png" % job[2]))
		var portrait = ch._portrait
		var looks: Dictionary = ItemAssets.looks(loadout, gs.item_rules.catalog, job[2], preload("res://logic/card_deck.gd").gear_art(job[0]))
		print("  looks weapon path=", looks["weapon"]["path"])
		portrait.model.dress({"weapon": looks["weapon"]})
		portrait.model.apply_pose(0.0)
		portrait._redraw_once = true
		await create_timer(0.6).timeout
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png(ProjectSettings.globalize_path(OUT + "screen_%s_worn.png" % job[2]))
		print("SHOT ", job[2])
	quit()
