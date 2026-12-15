extends RefCounted
## Sky Island hub home (Boss 2026-12-15, client/hub_home.gd, scenes/hub_home.tscn): boot and every way home land on the
## island; the Summoner spawns at the airship dock; each building marker opens the screen it stands for (the card
## hub's own panels); My Cards, Island back, FIGHT, Settings and the dock work without walking; a tapped building
## walks there and opens on arrival; standing at a door shows the Enter plate; locked / no-squad states refuse with
## a toast; an unfinished tutorial opens on My Cards with no Island button.

const CardTokens := preload("res://client/card_tokens.gd")
const PackLoader := preload("res://client/pack_loader.gd")
const Profile := preload("res://logic/profile.gd")
const HOME := "res://scenes/hub_home.tscn"


func _frames(ctx, count: int) -> void:
	for i in count:
		await ctx.process_frame


func _ready_home(ctx, tree: SceneTree):
	var home = load(HOME).instantiate()
	tree.root.add_child(home)
	for i in 400:
		if home.world.ready_to_walk:
			break
		await ctx.physics_frame
	await _frames(ctx, 3)
	return home


## Closes whatever the home opened (panels, My Cards).
func _back(ctx, home) -> void:
	home.cards.tutorial_close_panels()
	if home.view == "cards":
		home.show_island()
	await _frames(ctx, 3)


func run(ctx) -> void:
	var tree: SceneTree = ctx
	var gs = tree.root.get_node("GameState")
	ctx.check("hub home: boot opens the Sky Island hub", PackLoader.NEXT_SCENE == HOME and gs.HOME_SCENE == HOME and ResourceLoader.exists(HOME))
	var routes := FileAccess.get_file_as_string("res://client/game_state.gd")
	ctx.check("hub home: back from a fight / room goes to the island (no scene change to the card deck left)", not routes.contains("change_scene_to_file(CARD_DECK_SCENE)") and not routes.contains("\"change_scene_to_file\", CARD_DECK_SCENE"))
	gs.ensure_profile()
	var saved_tutorial: Dictionary = gs.profile.tutorial.duplicate(true)
	gs.profile.tutorial = Profile.done_tutorial()
	var home = await _ready_home(ctx, tree)
	ctx.check("hub home: the island is the first screen", home.view == "island" and home._ui.visible and not home.cards.visible)
	ctx.check("hub home: the island walks (navmesh ready)", home.world.ready_to_walk)
	var spawn: Vector3 = home.world.get_node("Markers/hub_spawn").position
	ctx.check("hub home: the Summoner spawns at the airship dock", home.world.player.position.distance_to(spawn) < 0.2 and home.world.model != null)
	for id in CardTokens.HUB_HOME_BUILDINGS:
		ctx.check("hub home: building %s has a door and a footprint" % id, home.sites.has(id) and home.sites[id].radius > 0.0)
	# on-screen buttons: currencies, settings, the dock, My Cards, FIGHT (tap targets at least the phone minimum on phones)
	for entry in CardTokens.HUB_HOME_DOCK:
		var b = home._dock.get(str(entry["id"]))
		ctx.check("hub home: dock button %s" % entry["id"], b != null and b.visible and b.size.y >= CardTokens.HUB_HOME_DOCK_MEDAL * home._s * 0.99)
	ctx.check("hub home: top bar gold reads the profile", home._gold_label.text == str(gs.profile.stash.gold))
	ctx.check("hub home: gacha coins placeholder until the profile has them", home._gacha_label.text != "" and home._gacha_pill.tooltip_text != "")
	ctx.check("hub home: My Cards, FIGHT and Settings on screen", home._cards_button.visible and home._fight.visible and home._settings.visible)
	# each building opens the right screen (the card hub's own panels)
	var expect := {"smith": "blacksmith", "shop": "shop", "vault": "storage", "quests": "quests", "tailor": "tailor"}
	for id in expect:
		home.open_building(id)
		await _frames(ctx, 2)
		var panel = home.cards._panels.get(expect[id])
		ctx.check("hub home: %s opens the %s panel over the island" % [id, expect[id]], panel != null and panel.visible and home.cards.visible and home.cards.panel_mode() and home.view == "island")
		await _back(ctx, home)
		ctx.check("hub home: closing %s returns to the bare island" % expect[id], not home.cards.visible and home.world.process_mode != Node.PROCESS_MODE_DISABLED)
	home.open_building("gacha")
	await _frames(ctx, 2)
	ctx.check("hub home: the gacha building opens the coming-soon stub", home.cards._service_layer.visible and home.cards._service_open == "gacha")
	await _back(ctx, home)
	home.open_building("gate")
	await _frames(ctx, 2)
	ctx.check("hub home: the airship dock opens FIGHT's world map", home.cards._panels.has("map") and home.cards._panels["map"].visible)
	await _back(ctx, home)
	home.open_building("cards")
	await _frames(ctx, 2)
	ctx.check("hub home: the card hall opens My Cards (full screen, island hidden)", home.view == "cards" and home.cards.visible and not home.cards.panel_mode() and not home._ui.visible)
	ctx.check("hub home: My Cards has the Island button", home.cards._home_button.visible)
	home.cards.home_pressed.emit()
	await _frames(ctx, 2)
	ctx.check("hub home: Island goes back to the island", home.view == "island" and not home.cards.visible and home._ui.visible)
	# the on-screen buttons, no walking
	home._cards_button.pressed.emit()
	await _frames(ctx, 2)
	ctx.check("hub home: the floating Cards button opens My Cards", home.view == "cards" and home.cards.visible)
	await _back(ctx, home)
	home._fight.pressed.emit()
	await _frames(ctx, 2)
	ctx.check("hub home: FIGHT opens the world map", home.cards._panels["map"].visible)
	await _back(ctx, home)
	home._dock["shop"].pressed.emit()
	await _frames(ctx, 2)
	ctx.check("hub home: the dock Shop button opens the shop", home.cards._panels["shop"].visible)
	await _back(ctx, home)
	home._settings.pressed.emit()
	await _frames(ctx, 2)
	ctx.check("hub home: Settings opens the settings panel", home.cards.overlay_open() and home.cards.visible)
	await _back(ctx, home)
	ctx.check("hub home: settings closed, island bare again", not home.cards.visible)
	# refusals: a locked service and a squad that cannot fight say why
	home.cards.locked_services = ["shop"]
	home.open_target("shop")
	await _frames(ctx, 2)
	ctx.check("hub home: a locked building refuses with a toast", not home.cards._panels["shop"].visible and home._toast.visible and home._toast_label.text == CardTokens.t("svc_locked_line"))
	home.cards.locked_services = []
	home.cards._fight.disabled = true
	home.open_target("fight")
	await _frames(ctx, 2)
	ctx.check("hub home: FIGHT with no squad refuses with a toast", not home.cards._panels["map"].visible and home._toast_label.text == CardTokens.t("fight_need"))
	home.cards._fight.disabled = false
	# tapping a building: the ray picks it; the Summoner walks to its door and it opens on arrival
	var camera: Camera3D = home.world.camera
	var smith: Dictionary = home.sites["smith"]
	var pixel := camera.unproject_position(smith.centre + Vector3.UP * smith.height * 0.5)
	ctx.check("hub home: a tap on the blacksmith picks it (%s)" % home.building_at(pixel), home.building_at(pixel) == "smith")
	var feet := camera.unproject_position(home.world.player.position)
	ctx.check("hub home: a tap on the ground at the Summoner's feet picks no building", home.building_at(feet) == "")
	var opened: Array = []
	home.opened.connect(func(what: String) -> void: opened.append(what))
	home.select_building("smith")
	ctx.check("hub home: tapping a building selects it as the walk target", home.target == "smith")
	home.world.player.position = smith.door
	await _frames(ctx, 4)
	ctx.check("hub home: arriving at the door opens the blacksmith %s" % [opened], opened.has("blacksmith") and home.cards._panels["blacksmith"].visible and home.target == "")
	await _back(ctx, home)
	# standing at a door (no target): the Enter plate shows; it (or E / Enter) opens the building
	home.world.player.position = home.sites["shop"].door + Vector3(0.5, 0, 0.5)
	await _frames(ctx, 4)
	ctx.check("hub home: near the shop door the Enter plate shows (%s)" % home._prompt.text, home.near == "shop" and home._prompt.visible and home._prompt.text == CardTokens.t("hub_enter") % CardTokens.t("svc_shop"))
	ctx.check("hub home: the Enter plate opens the shop", home.press_prompt() and home.cards._panels["shop"].visible)
	await _back(ctx, home)
	home.world.player.position = spawn
	await _frames(ctx, 4)
	ctx.check("hub home: no plate away from the doors", not home._prompt.visible)
	home.queue_free()
	await _frames(ctx, 2)
	# a player still in the tutorial: My Cards first (the tour is built on it), no Island button until it is done
	gs.profile.tutorial = {"version": 1, "step": "", "tour_done": false, "unlock_seen": false}
	var fresh = await _ready_home(ctx, tree)
	ctx.check("hub home: during the tutorial the home opens on My Cards", fresh.view == "cards" and fresh.cards.visible and not fresh.cards.panel_mode())
	ctx.check("hub home: during the tutorial there is no Island button", not fresh.cards._home_button.visible)
	fresh.queue_free()
	await _frames(ctx, 2)
	gs.profile.tutorial = saved_tutorial
