extends RefCounted
## Summoner creation (Boss 2026-12-15): appearance commands save hair, colour, eyes, skin and an owned
## outfit; a forged outfit is refused; the save round-trips; the Tailor lists only outfits the account can wear.

const F := preload("res://tests/online_fixture.gd")
const Commands := preload("res://logic/commands.gd")
const Profile := preload("res://logic/profile.gd")
const Look := preload("res://logic/summoner_look.gd")
const Gacha := preload("res://logic/gacha.gd")
const CardTokens := preload("res://client/card_tokens.gd")
const FightLoading := preload("res://client/fight_loading.gd")
const CharacterModel := preload("res://client/characters/studio05_character_model.gd")
const HOME := "res://scenes/hub_home.tscn"


func _frames(ctx, count: int) -> void:
	for i in count:
		await ctx.process_frame


func _state(profile, f: Dictionary, location: String = "camp") -> Dictionary:
	return {"profile": profile, "rules": f["rules"], "camp": f["camp"], "location": location, "cosmetics": f["cosmetics"], "now": 0}


func _apply(ctx, state: Dictionary, part: String, choice: String, ok: bool, label: String) -> void:
	var result: Dictionary = Commands.apply(state, {"type": "appearance", "part": part, "choice": choice}, F.rng())
	ctx.check(label, result.get("ok", false) == ok and (ok or str(result.get("error", "")) == "invalid_appearance" or str(result.get("error", "")) == "not_available_here"))


func run(ctx) -> void:
	var f := F.make()
	var done = f["profile"]
	ctx.check("a finished tutorial skips Summoner creation", not Look.needs_creation(done))
	var raw = Profile.new_player(f["rules"], f["camp"], F.rng())
	ctx.check("a new player creates a Summoner first", Look.needs_creation(raw))
	var state := _state(raw, f)
	_apply(ctx, state, "summoner_hair", "z", false, "an unknown hair is refused")
	_apply(ctx, state, "summoner_hair", "a", true, "a Studio hair is saved")
	_apply(ctx, state, "summoner_hair_color", "brown", false, "a hair colour must be #rrggbb")
	_apply(ctx, state, "summoner_hair_color", "#112233", true, "a hair colour is saved")
	_apply(ctx, state, "summoner_iris", "99", false, "an unknown iris is refused")
	_apply(ctx, state, "summoner_iris", "13", true, "a summoner eye is saved")
	_apply(ctx, state, "summoner_iris", "0", true, "a Studio iris is saved")
	_apply(ctx, state, "summoner_skin", "glow", false, "an unknown skin is refused")
	_apply(ctx, state, "summoner_skin", "natural", true, "a Studio skin is saved")
	_apply(ctx, state, "summoner_skin", "#aabbcc", true, "a custom skin hex is saved")
	_apply(ctx, state, "summoner_outfit", "royal", false, "an unowned outfit is refused")
	_apply(ctx, state, "summoner_outfit", "forged", false, "a forged outfit is refused")
	_apply(ctx, state, "summoner_outfit", "academy", true, "Arcane Academy stays wearable")
	_apply(ctx, state, "summoner_made", "0", false, "summoner_made only accepts 1")
	_apply(ctx, state, "summoner_wings", "1", false, "an unknown summoner part is refused")
	ctx.check("the refused parts were not written", str(raw.appearance.get("summoner_hair", "")) == "a" and str(raw.appearance.get("summoner_outfit", "")) == "academy" and not raw.appearance.has("summoner_made") and not raw.appearance.has("summoner_wings"))
	_apply(ctx, state, "summoner_made", "1", true, "confirming the Summoner is saved")
	ctx.check("creation is finished once confirmed", not Look.needs_creation(raw) and str(raw.appearance["summoner_hair_color"]) == "#112233" and str(raw.appearance["summoner_iris"]) == "0" and str(raw.appearance["summoner_skin"]) == "#aabbcc")
	raw.gacha["owned"]["summoner"] = ["royal"]
	_apply(ctx, state, "summoner_outfit", "royal", true, "an owned outfit becomes wearable")
	_apply(ctx, state, "summoner_outfit", "alchemist", false, "an outfit still unowned stays refused")
	var snap: Dictionary = done.appearance.duplicate()
	f["location"] = "stage"
	var off: Dictionary = Commands.apply(f, {"type": "appearance", "part": "summoner_hair", "choice": "b"}, F.rng())
	f["location"] = "camp"
	ctx.check("summoner appearance is camp only", not off.get("ok", false) and str(off.get("error", "")) == "not_available_here" and done.appearance == snap)
	var back = Profile.from_dict(raw.to_dict(), f["rules"], f["camp"])
	ctx.check("the Summoner look round-trips", back != null and str(back.appearance.get("summoner_hair", "")) == "a" and str(back.appearance.get("summoner_hair_color", "")) == "#112233" and str(back.appearance.get("summoner_iris", "")) == "0" and str(back.appearance.get("summoner_skin", "")) == "#aabbcc" and str(back.appearance.get("summoner_outfit", "")) == "royal" and str(back.appearance.get("summoner_made", "")) == "1" and str(back.appearance.get("blink_mode", "")) == "auto")
	ctx.check("owned outfits round-trip", back.gacha.get("owned", {}).get("summoner", []).has("royal"))
	ctx.check("a finished tutorial still skips creation with no summoner_made", not Look.needs_creation(done))
	done.appearance.erase("summoner_made")
	ctx.check("clearing summoner_made does not reopen creation after the tutorial", not Look.needs_creation(done))
	CardTokens.language = "th"
	ctx.check("the creation title has Thai", CardTokens.t("summoner_create_title") != "" and CardTokens.t("summoner_create_title") != "Create your Summoner")
	CardTokens.language = "en"
	var gs = ctx.root.get_node("GameState")
	gs.ensure_profile()
	var saved_tutorial: Dictionary = gs.profile.tutorial.duplicate(true)
	var saved_appearance: Dictionary = gs.profile.appearance.duplicate(true)
	var saved_gacha: Dictionary = gs.profile.gacha.duplicate(true)
	var saved_spot: Dictionary = gs.hub_spot
	gs.hub_spot = {}
	gs.profile.tutorial = Profile.done_tutorial()
	gs.profile.appearance = {}
	gs.profile.gacha["owned"] = {}
	var home = load(HOME).instantiate()
	ctx.root.add_child(home)
	for i in 400:
		if home.world.ready_to_walk:
			break
		await ctx.physics_frame
	await _frames(ctx, 3)
	ctx.check("the Tailor is not a creation step", home._creator == null)
	home.open_building("tailor")
	await _frames(ctx, 3)
	var panel = home.cards._panels.get("tailor")
	ctx.check("the Tailor opens", panel != null and panel.visible)
	if panel != null:
		panel.select_category("summoner")
		await _frames(ctx, 2)
		ctx.check("the wardrobe shows the default outfit", panel.find_child("Outfit_academy", true, false) != null)
		ctx.check("the wardrobe hides an unowned outfit", panel.find_child("Outfit_royal", true, false) == null and panel.find_child("Outfit_alchemist", true, false) == null)
		gs.profile.gacha["owned"]["summoner"] = ["royal"]
		panel.refresh()
		ctx.check("the wardrobe lists an outfit once it is owned", panel.find_child("Outfit_royal", true, false) != null and panel.find_child("Outfit_alchemist", true, false) == null)
		await panel._set_summoner("summoner_outfit", "royal")
		ctx.check("the wardrobe wears the owned outfit", str(gs.profile.appearance.get("summoner_outfit", "")) == "royal")
		await panel._set_summoner("summoner_outfit", "forged")
		ctx.check("the wardrobe refuses a forged outfit", str(gs.profile.appearance.get("summoner_outfit", "")) == "royal")
		var files: Array = CharacterModel.summoner_outfit_files("royal")
		var paths := FightLoading.battle_paths()
		ctx.check("the fight load includes the worn summoner outfit", not files.is_empty() and paths.has(str(files[0])))
	home.queue_free()
	await _frames(ctx, 2)
	gs.profile.tutorial = saved_tutorial
	gs.profile.appearance = saved_appearance
	gs.profile.gacha = saved_gacha
	gs.hub_spot = saved_spot
	ctx.check("Gacha still counts the default outfit as wearable", Gacha.summoner_outfits(raw).has("academy"))
