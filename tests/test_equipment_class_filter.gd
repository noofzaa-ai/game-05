extends RefCounted
## Equipment tab filter (Boss 2026-11-16): the storage list uses the same rule as the equip command
## (Profile.card_can_wear / wearable_items). Since Boss 2026-12-10 (classless builds) that rule lets every card see every piece.
const Profile := preload("res://logic/profile.gd")
const ItemSystem := preload("res://logic/item_system.gd")
const CLASSES := ["sword_shield", "greatsword", "longbow", "magic"]


func run(ctx) -> void:
	var rules = preload("res://logic/item_rules_loader.gd").load_default()
	var rng := RandomNumberGenerator.new()
	rng.seed = 11
	var items: Array = []
	for id in rules.catalog.items:
		var e: Dictionary = rules.catalog.entry(id)
		var slot := str(e.get("slot", ""))
		if slot.is_empty():
			continue
		var item = ItemSystem.create_item(rules, "t-" + str(id), slot, 0, rng, "", str(id))
		if item != null:
			items.append(item)
	ctx.check("class filter: catalog yields items", items.size() > 20)
	var weapons: Array = items.filter(func(i): return i.slot == "weapon")
	var shields: Array = items.filter(func(i): return i.slot == "offhand")
	ctx.check("class filter: catalog has weapons and shields", weapons.size() > 3 and not shields.is_empty())
	# Boss 2026-12-10 classless builds: every card sees (and may wear) every piece; only the level gate and the slot shape remain.
	for card in CLASSES:
		var shown: Array = Profile.wearable_items(card, items, rules)
		var agree := true
		for item in items:
			if shown.has(item) != Profile.slot_problem(card, item, rules).is_empty():
				agree = false
		ctx.check("class filter: %s list agrees with the equip rule" % card, agree)
		ctx.check("class filter: %s sees every piece, weapons of every family, shields and armour of every class" % card, shown.size() == items.size())
	var families := {}
	for item in weapons:
		families[item.weapon_type] = true
	ctx.check("class filter: the catalog weapons cover blade, greatsword, longbow, magic, dagger and hammer (%s)" % [families.keys()],
		["blade", "greatsword", "longbow", "magic", "dagger", "hammer"].all(func(f): return families.has(f)))
