extends RefCounted
## Boss 2026-12-11: the war hammer looked huge on the card portrait. The card portrait (client/card_portrait.gd) and the
## fight model must draw a held weapon at the same world size: for each weapon family (tier 1 and level 15) dressed from a
## real card loadout (ItemAssets.looks), the weapon's world length per unit of the hero's world scale on the card portrait over its rest idle equals the length
## on a fight Studio model (same card, same looks) within 3%, the weapon is shown, and the hammer stays shorter than the
## greatsword (art: tools/items/build_new_weapon_families.py).
const CardPortrait := preload("res://client/card_portrait.gd")
const StudioModel := preload("res://client/characters/studio05_character_model.gd")
const ItemAssets := preload("res://client/item_assets.gd")
const ItemSystem := preload("res://logic/item_system.gd")
const Shots := preload("res://tools/shots/portrait_weapon_shots.gd")
const F := preload("res://tests/online_fixture.gd")
const FAMILIES := ["blade", "greatsword", "dagger", "spear", "hammer"]


func run(ctx) -> void:
	var rules = preload("res://logic/item_rules_loader.gd").load_default()
	var picks := {}
	var ids: Array = rules.catalog.items.keys()
	ids.sort()
	for id in ids:
		var e: Dictionary = rules.catalog.entry(id)
		if str(e.get("slot", "")) != "weapon" or str(id).begins_with("boss_") or not str(e.get("art", "")) in ["human", ""]:
			continue
		var tier := "lv15" if int(e.get("req_level", 1)) >= 15 else "lv1"
		if not picks.has(str(e["weapon_type"]) + ":" + tier):
			picks[str(e["weapon_type"]) + ":" + tier] = str(id)
	var tree := Engine.get_main_loop() as SceneTree
	var lengths := {}
	for family in FAMILIES:
		for tier in ["lv1", "lv15"]:
			var key: String = family + ":" + tier
			if not picks.has(key):
				continue
			var f := F.make(41)
			var card := "greatsword"
			var worn = f.profile.loadout_of(card)
			worn.unequip("offhand", 0)
			worn.equip(ItemSystem.create_item(rules, "pw-" + key, "weapon", 0, RandomNumberGenerator.new(), "", picks[key]))
			var looks: Dictionary = ItemAssets.looks(worn, rules.catalog, "greatsword", "")
			var fight = StudioModel.new()
			tree.root.add_child(fight)
			fight.load_model()
			fight.dress({"class": card, "weapon": looks["weapon"]})
			fight.apply_pose(0.0)
			var fight_len: float = Shots.weapon_length(fight) / _height(fight)
			fight.free()
			var portrait = CardPortrait.new()
			tree.root.add_child(portrait)
			portrait.set_class(card)
			portrait.model.dress({"weapon": looks["weapon"]})
			portrait.model.play_idle_clip(portrait.model.portrait_idle(), 0.0)
			var card_len := 0.0
			var shown := false
			for i in 6:
				portrait.model.apply_pose(0.25)
				card_len = maxf(card_len, Shots.weapon_length(portrait.model) / _height(portrait.model))
				shown = shown or portrait.model._race_weapon_meshes.any(func(m): return m.visible and m.is_visible_in_tree())
			portrait.free()
			lengths[key] = card_len
			print("  portrait weapon %s (%s): card %.3f, fight %.3f (per hero scale)" % [key, picks[key], card_len, fight_len])
			ctx.check("portrait weapon size: %s is drawn on the card" % key, shown and card_len > 0.1)
			ctx.check("portrait weapon size: %s card length %.3f = fight length %.3f (3%%)" % [key, card_len, fight_len], fight_len > 0.1 and absf(card_len - fight_len) <= fight_len * 0.03)
	if lengths.has("hammer:lv1") and lengths.has("greatsword:lv1"):
		ctx.check("portrait weapon size: the war hammer (%.2f) is not longer than the greatsword (%.2f)" % [lengths["hammer:lv1"], lengths["greatsword:lv1"]], lengths["hammer:lv1"] <= lengths["greatsword:lv1"])
	if lengths.has("hammer:lv15") and lengths.has("greatsword:lv1"):
		ctx.check("portrait weapon size: the level-15 hammer is not longer than the greatsword", lengths["hammer:lv15"] <= lengths["greatsword:lv1"])


## The hero's world scale (the skeleton's global basis): the yardstick, so a portrait that scales the whole hero for its
## framing still compares weapon-to-body like the fight. (A posed bone height is not used: the idles differ.)
static func _height(model) -> float:
	return maxf((model._skeleton as Skeleton3D).global_transform.basis.get_scale().y, 0.0001)
