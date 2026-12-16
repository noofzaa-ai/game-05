extends RefCounted
## Banner Press (Boss 2026-12-15): opens from the building and the dock, sends gacha_pull (never rolls locally),
## disables pulls at 0 coins, shows the empty Card box, and offers the login popup once after the tutorial.

const CardTokens := preload("res://client/card_tokens.gd")
const Profile := preload("res://logic/profile.gd")
const Gacha := preload("res://logic/gacha.gd")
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


func run(ctx) -> void:
	var tree: SceneTree = ctx
	CardTokens.language = "en"
	var account := FileAccess.get_file_as_string("res://client/session/account_session.gd")
	var netfox := FileAccess.get_file_as_string("res://client/session/netfox_session.gd")
	ctx.check("account session copies gacha", "\"gacha\"" in account and "\"gacha_version\"" in account)
	ctx.check("netfox session copies gacha", "\"gacha\"" in netfox and "\"gacha_version\"" in netfox)
	for art in ["banner_summoner", "banner_card", "portrait_academy", "portrait_ranger", "portrait_royal", "portrait_alchemist"]:
		ctx.check("banner press art %s" % art, ResourceLoader.exists("res://art/ui/gacha/%s.png" % art))
	ctx.check("banner press icon", ResourceLoader.exists("res://art/ui/hub_carved/icon_gacha.png"))
	var gs = tree.root.get_node("GameState")
	gs.ensure_profile()
	var saved_tutorial: Dictionary = gs.profile.tutorial.duplicate(true)
	var saved_appearance: Dictionary = gs.profile.appearance.duplicate(true)
	var saved_gacha: Dictionary = gs.profile.gacha.duplicate(true)
	gs.hub_spot = {}
	gs.profile.tutorial = Profile.done_tutorial()
	gs.profile.gacha["coins"] = 0
	gs.profile.gacha["owned"] = {}
	gs.profile.gacha["pity"] = {}
	gs.profile.gacha["shards"] = {}
	var home = await _ready_home(ctx, tree)
	home.cards.reduced_motion = true
	ctx.check("banner popup shows once the tutorial is done", home._banner_popup != null and home._banner_popup.visible)
	ctx.check("banner popup offers Banner Press and Close", home._banner_go.text == CardTokens.t("banner_go") and home._banner_close.text == CardTokens.t("close"))
	home._banner_go.pressed.emit()
	await _frames(ctx, 2)
	var panel = home.cards._panels.get("gacha")
	ctx.check("Go to Banner Press opens the panel", panel != null and panel.visible and not home._banner_popup.visible)
	home.cards.tutorial_close_panels()
	await _frames(ctx, 2)
	home.show_island()
	await _frames(ctx, 2)
	ctx.check("popup is not shown a second time", not home._banner_popup.visible)
	home.open_building("gacha")
	await _frames(ctx, 2)
	panel = home.cards._panels["gacha"]
	ctx.check("the gacha building opens Banner Press", panel.visible and home.view == "island")
	home.cards.tutorial_close_panels()
	await _frames(ctx, 2)
	home._dock["gacha"].pressed.emit()
	await _frames(ctx, 2)
	ctx.check("the dock Gacha button opens Banner Press", home.cards._panels["gacha"].visible)
	panel = home.cards._panels["gacha"]
	panel.reduced_motion = true
	ctx.check("diamond exchange stays hidden", not panel._exchange.visible and panel._exchange.disabled)
	panel._rates_button.pressed.emit()
	await _frames(ctx, 2)
	var paper: Control = panel._sheet.get_node("RatesPaper")
	ctx.check("the rates sheet shows the published rates", panel._sheet.visible and panel._sheet_body.text.contains("80") and panel._sheet_body.text.contains("60"))
	ctx.check("the rates sheet has a page", paper.size.x > 10.0 and paper.size.y > 10.0)
	panel._rates_button.pressed.emit()
	await _frames(ctx, 1)
	ctx.check("the rates sheet closes", not panel._sheet.visible)
	panel.select_box("card")
	await _frames(ctx, 2)
	ctx.check("the empty Card box is shown", panel._empty.visible and panel._empty.text == CardTokens.t("gacha_empty"))
	ctx.check("Card pulls are disabled", panel._pull1.disabled and panel._pull10.disabled)
	ctx.check("Card pulls say the box is empty", panel._pull1.tooltip_text == CardTokens.error_text("box_empty"))
	var coins_before := int(gs.profile.gacha["coins"])
	panel._pull1.pressed.emit()
	await _frames(ctx, 2)
	ctx.check("an empty Card pull spends nothing", int(gs.profile.gacha["coins"]) == coins_before and not panel._reveal.visible)
	panel.select_box("summoner")
	await _frames(ctx, 2)
	ctx.check("Summoner pulls are disabled at 0 coins", panel._pull1.disabled and panel._pull10.disabled)
	ctx.check("0 coins says why", panel._pull1.tooltip_text == CardTokens.error_text("not_enough_coins"))
	panel._pull1.pressed.emit()
	await _frames(ctx, 2)
	ctx.check("a disabled pull does not spend", int(gs.profile.gacha["coins"]) == 0 and not panel._reveal.visible)
	gs.profile.gacha["coins"] = 3
	panel.refresh()
	ctx.check("x1 is enabled with 3 coins", not panel._pull1.disabled)
	ctx.check("x10 stays disabled when short", panel._pull10.disabled and panel._pull10.tooltip_text == CardTokens.error_text("not_enough_coins"))
	panel._pull1.pressed.emit()
	await _frames(ctx, 3)
	ctx.check("x1 sent the pull and rendered it", panel._reveal.visible and panel._card_note.text == CardTokens.t("gacha_new") and int(gs.profile.gacha["coins"]) == 2)
	ctx.check("the result names an outfit", panel._card_name.text != "")
	panel.skip_reveal()
	gs.profile.gacha["coins"] = 10
	panel.refresh()
	panel._pull10.pressed.emit()
	await _frames(ctx, 3)
	var lines: PackedStringArray = panel._summary.text.split("\n")
	ctx.check("x10 rendered a summary of 10", panel._summary.visible and lines.size() == 11 and int(gs.profile.gacha["coins"]) == 0)
	ctx.check("the summary counts the pulls", lines[0] == CardTokens.t("gacha_summary") % 10)
	panel.skip_reveal()
	gs.profile.gacha["shards"] = {"summoner": 15}
	gs.profile.gacha["owned"] = {"summoner": ["royal"]}
	panel.refresh()
	await _frames(ctx, 1)
	var short: Dictionary = Gacha.shard_offer(gs.profile, "summoner")
	ctx.check("shard exchange replaces the closed note", panel.find_child("ShardOpen", true, false) == null and panel._shard_button.text == CardTokens.t("gacha_shard_open") % int(short.get("cost", -1)))
	panel.select_box("card")
	await _frames(ctx, 1)
	ctx.check("an empty box cannot exchange shards", panel._shard_button.disabled and not panel._picker.visible)
	panel.select_box("summoner")
	await _frames(ctx, 1)
	panel._shard_button.pressed.emit()
	await _frames(ctx, 2)
	var royal: Button = panel._picker.get_node("ShardList/Exchange_royal")
	var ranger: Button = panel._picker.get_node("ShardList/Exchange_ranger")
	var alchemist: Button = panel._picker.get_node("ShardList/Exchange_alchemist")
	var ranger_cost := Gacha.shard_cost("summoner", "ranger")
	var royal_cost := Gacha.shard_cost("summoner", "royal")
	var alchemist_cost := Gacha.shard_cost("summoner", "alchemist")
	ctx.check("each outfit shows its own shard cost", ranger.text.contains(CardTokens.t("gacha_shard_open") % ranger_cost) and royal.text.contains(CardTokens.t("gacha_shard_open") % royal_cost) and alchemist.text.contains(CardTokens.t("gacha_shard_open") % alchemist_cost) and ranger_cost != royal_cost and royal_cost != alchemist_cost)
	ctx.check("an owned outfit is greyed out", royal.disabled and royal.text.contains(CardTokens.t("gacha_owned")) and royal.get_theme_color("font_disabled_color") == CardTokens.HUB_SLOT_TEXT)
	ctx.check("an affordable outfit stays selectable", not ranger.disabled)
	ctx.check("an outfit the player cannot afford is disabled", alchemist.disabled)
	alchemist.pressed.emit()
	await _frames(ctx, 2)
	var confirm: Button = panel._picker.get_node("ShardConfirm")
	ctx.check("a disabled outfit does not ask or spend", not confirm.visible and Gacha.shards(gs.profile, "summoner") == 15 and panel._status.text == CardTokens.error_text("not_enough_shards"))
	gs.profile.gacha["shards"] = {"summoner": 40}
	panel.refresh()
	await _frames(ctx, 1)
	ctx.check("paying the price enables the outfit", not alchemist.disabled)
	alchemist.pressed.emit()
	await _frames(ctx, 1)
	var ask: Label = panel._picker.get_node("ShardAsk")
	ctx.check("the ask quotes that outfit's cost", confirm.visible and ask.text == CardTokens.t("gacha_shard_ask") % [alchemist_cost, "Night Alchemist"] and Gacha.shards(gs.profile, "summoner") == 40)
	panel._picker.get_node("ShardBack").pressed.emit()
	await _frames(ctx, 1)
	ctx.check("backing out of the exchange spends nothing", not confirm.visible and Gacha.shards(gs.profile, "summoner") == 40)
	ranger.pressed.emit()
	await _frames(ctx, 2)
	ctx.check("choosing asks before it spends", confirm.visible and confirm.text == CardTokens.t("gacha_shard_yes") and ask.text == CardTokens.t("gacha_shard_ask") % [ranger_cost, "Wandering Ranger"] and Gacha.shards(gs.profile, "summoner") == 40 and not Gacha.owns(gs.profile, "summoner", "ranger"))
	panel._picker.get_node("ShardBack").pressed.emit()
	await _frames(ctx, 1)
	ctx.check("backing out of a cheaper outfit spends nothing", not confirm.visible and Gacha.shards(gs.profile, "summoner") == 40)
	ranger.pressed.emit()
	await _frames(ctx, 1)
	confirm.pressed.emit()
	await _frames(ctx, 4)
	ctx.check("the outfit's own shard price is spent", Gacha.owns(gs.profile, "summoner", "ranger") and Gacha.shards(gs.profile, "summoner") == 40 - ranger_cost and Gacha.owns(gs.profile, "summoner", "royal"))
	ctx.check("the server result is shown", panel._status.text == CardTokens.t("gacha_exchanged") % "Wandering Ranger")
	home.queue_free()
	await _frames(ctx, 2)
	gs.profile.tutorial = {"version": 1, "step": "", "tour_done": false, "unlock_seen": false}
	gs.profile.appearance.erase("summoner_made")
	gs.hub_spot = {}
	var fresh = await _ready_home(ctx, tree)
	await _frames(ctx, 2)
	ctx.check("a new player meets the Summoner before the banner", fresh._creator != null and fresh._creator.visible)
	ctx.check("a new player does not get the banner popup", fresh._banner_popup == null or not fresh._banner_popup.visible)
	ctx.check("the tap line waits for Confirm", not fresh._cards_hint.visible)
	var made = await fresh._creator.confirm()
	await _frames(ctx, 2)
	ctx.check("Confirm finishes creation", made == true and not fresh._creator.visible)
	ctx.check("a new player does not get the banner popup after creation", fresh._banner_popup == null or not fresh._banner_popup.visible)
	ctx.check("a new player still sees the tap-to-begin line", fresh._cards_hint.visible)
	fresh.queue_free()
	await _frames(ctx, 2)
	gs.profile.tutorial = saved_tutorial
	gs.profile.appearance = saved_appearance
	gs.profile.gacha = saved_gacha
