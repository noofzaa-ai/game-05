extends RefCounted
## Off-hand slot (Boss 2026-11-11): shields go in an `offhand` slot; shields carry stats, refine and drop; every Sword &
## Shield card (new or migrated) starts with one shield. Boss 2026-12-10 classless builds: the slot is open to every card,
## and the only rule is the slot shape (a two-handed weapon leaves no hand for a shield, logic/profile.gd offhand_problem).
const Profile := preload("res://logic/profile.gd")
const Commands := preload("res://logic/commands.gd")
const ItemSystem := preload("res://logic/item_system.gd")
const Loot := preload("res://logic/loot.gd")
const Stats := preload("res://logic/stats.gd")
const Refine := preload("res://logic/refine.gd")


func run(ctx) -> void:
	var rules = preload("res://logic/item_rules_loader.gd").load_default()
	var camp = preload("res://logic/camp_data_loader.gd").load_default(rules.tiers.size())
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	ctx.check("offhand: the rules load without errors", rules.errors.is_empty() and not rules.slot("offhand").is_empty())
	ctx.check("offhand: open to every card (classless, Boss 2026-12-10)", ["sword_shield", "greatsword", "longbow", "magic"].all(func(c): return rules.slot_open_for("offhand", c)))
	ctx.check("offhand: the one-handed sword leaves a hand free; dual daggers (one in each hand), two-handed, bow and focus do not",
		Profile.frees_offhand("blade") and not Profile.frees_offhand("dagger") and not Profile.frees_offhand("greatsword") and not Profile.frees_offhand("hammer")
		and not Profile.frees_offhand("longbow") and not Profile.frees_offhand("magic"))
	ctx.check("offhand: other slots stay open to every class", rules.slot_open_for("ring", "magic") and rules.slot_open_for("weapon", "longbow"))
	ctx.check("offhand: the catalog has a shield item per gear art", ["human", "viking", "elf", "runeborn"].all(func(r): return rules.catalog.entry(rules.catalog.class_shield(r)).get("slot") == "offhand"))

	# New player: the Sword & Shield card wears a starter shield; the other cards do not.
	var p = Profile.new_player(rules, camp, rng)
	var STARTER_SHIELD := Profile.starter_shield(rules, "sword_shield")
	var shield = p.loadout_of("sword_shield").item_at("offhand", 0)
	ctx.check("offhand: a new Sword & Shield card wears the starter shield", shield != null and shield.id == "starter-offhand-v1-sword_shield" and shield.item_id == STARTER_SHIELD and STARTER_SHIELD.ends_with("_shield"))
	ctx.check("offhand: other cards get no shield", ["greatsword", "longbow", "magic"].all(func(c): return p.loadout_of(c).item_at("offhand", 0) == null))
	ctx.check("offhand: the shield adds stats", Stats.totals(rules, p.loadout_of("sword_shield").items()).get("DEF", 0.0) > Stats.totals(rules, p.loadout_of("sword_shield").items().filter(func(i): return i.slot != "offhand")).get("DEF", 0.0))

	# Old save (before the off-hand slot): migrated once, deterministically; an emptied slot stays empty.
	var old: Dictionary = JSON.parse_string(JSON.stringify(p.to_dict()))
	old.erase("starter_shield_kit_version")
	old["card_gear"]["sword_shield"]["loadout"]["equipped"].erase("offhand:0")
	var migrated = Profile.from_dict(old, rules, camp)
	ctx.check("offhand: an old save's Sword & Shield card gets the starter shield", migrated != null and migrated.loadout_of("sword_shield").item_at("offhand", 0) != null and migrated.starter_shield_kit_version == 1)
	var again = Profile.from_dict(JSON.parse_string(JSON.stringify(old)), rules, camp)
	ctx.check("offhand: the migration is deterministic", again.to_dict() == migrated.to_dict())
	var saved: Dictionary = JSON.parse_string(JSON.stringify(p.to_dict()))
	saved["card_gear"]["sword_shield"]["loadout"]["equipped"].erase("offhand:0")
	var emptied = Profile.from_dict(saved, rules, camp)
	ctx.check("offhand: a granted-then-removed shield is not granted again", emptied != null and emptied.loadout_of("sword_shield").item_at("offhand", 0) == null)

	# Commands: a shield needs a free hand (Boss 2026-12-10 slot shape): the starter greatsword / bow / staff refuse it.
	var state := {"profile": p, "rules": rules, "camp": camp, "location": "camp", "cosmetics": preload("res://logic/cosmetic_options.gd").load_default()}
	var spare = ItemSystem.create_item(rules, "test-shield", "offhand", 2, rng, "", STARTER_SHIELD)
	p.stash.add_item(spare)
	for card in ["greatsword", "longbow", "magic"]:
		var refused: Dictionary = Commands.apply(state, {"type": "equip", "item": "test-shield", "source": "stash", "card": card}, rng)
		ctx.check("offhand: %s holding its two-handed starter weapon cannot equip a shield (offhand_two_hand)" % card, refused.get("error") == "offhand_two_hand" and p.stash.items.has(spare))
	# Any card holding a one-handed weapon (a sword; daggers are a pair since Boss 2026-12-10) takes a shield; a two-handed
	# weapon then pushes it out. (`dagger` below is that one-handed sword.)
	var dagger = ItemSystem.create_item(rules, "test-dagger", "weapon", 0, rng, "", "race_human_sword_shield_weapon")
	p.stash.add_item(dagger)
	var gs_weapon = p.loadout_of("greatsword").item_at("weapon", 0)
	var dagger_on: Dictionary = Commands.apply(state, {"type": "equip", "item": "test-dagger", "source": "stash", "card": "greatsword"}, rng)
	ctx.check("offhand: the greatsword card equips a one-handed sword", dagger_on.get("ok", false) and p.loadout_of("greatsword").item_at("weapon", 0) == dagger and p.stash.items.has(gs_weapon))
	var shield_on: Dictionary = Commands.apply(state, {"type": "equip", "item": "test-shield", "source": "stash", "card": "greatsword"}, rng)
	ctx.check("offhand: ... and then a shield beside it", shield_on.get("ok", false) and p.loadout_of("greatsword").item_at("offhand", 0) == spare)
	var back_two: Dictionary = Commands.apply(state, {"type": "equip", "item": gs_weapon.id, "source": "stash", "card": "greatsword"}, rng)
	ctx.check("offhand: re-equipping the greatsword moves the shield and the sword to the stash", back_two.get("ok", false) and p.loadout_of("greatsword").item_at("weapon", 0) == gs_weapon
		and p.loadout_of("greatsword").item_at("offhand", 0) == null and p.stash.items.has(spare) and p.stash.items.has(dagger))
	# a full stash: the two-handed swap would need two free places (the old weapon takes the new one's), so it is refused
	var cap_before: int = p.stash.capacity
	p.stash.add_item(gs_weapon)
	p.stash.items.erase(dagger)
	p.stash.items.erase(spare)
	p.loadout_of("greatsword").equip(dagger)
	p.loadout_of("greatsword").equip(spare)
	p.stash.capacity = p.stash.items.size()
	var full: Dictionary = Commands.apply(state, {"type": "equip", "item": gs_weapon.id, "source": "stash", "card": "greatsword"}, rng)
	ctx.check("offhand: with no stash room for the shield the two-handed swap is refused (stash_full), nothing moves (%s)" % str(full), full.get("error") == "stash_full"
		and p.loadout_of("greatsword").item_at("offhand", 0) == spare and p.loadout_of("greatsword").item_at("weapon", 0) == dagger)
	p.stash.capacity = cap_before
	p.loadout_of("greatsword").unequip("offhand", 0)
	p.stash.add_item(spare)
	p.loadout_of("greatsword").equip(gs_weapon)
	p.stash.items.erase(gs_weapon)
	p.stash.add_item(dagger)
	var ok: Dictionary = Commands.apply(state, {"type": "equip", "item": "test-shield", "source": "stash", "card": "sword_shield"}, rng)
	ctx.check("offhand: Sword & Shield equips a shield, the old one goes to the stash", ok.get("ok", false) and p.loadout_of("sword_shield").item_at("offhand", 0) == spare and p.stash.items.has(shield))
	ctx.check("offhand: a direct stash equip is also refused beside a two-handed weapon", not p.equip_from_stash(p.stash.items.find(shield), 0, "magic"))
	var off: Dictionary = Commands.apply(state, {"type": "unequip", "slot": "offhand", "destination": "stash", "card": "sword_shield"}, rng)
	ctx.check("offhand: the shield can be taken off", off.get("ok", false) and p.loadout_of("sword_shield").item_at("offhand", 0) == null)

	# Refine and drops.
	ctx.check("offhand: shields can be refined", Refine.quote(spare, rules, camp).get("ok", false))
	# Refine failure ladder (Boss 2026-12-09): a failure drops one level, floors +4 / +7 / +10; +6 and +9 now drop.
	var expect := {3: 3, 4: 4, 5: 4, 6: 5, 7: 7, 8: 7, 9: 8, 10: 10, 11: 10}
	var saved_refine: int = spare.refine_level
	var ladder_ok := true
	for lvl in expect:
		spare.refine_level = lvl
		var q: Dictionary = Refine.quote(spare, rules, camp)
		if int(q.get("failure_level", -1)) != int(expect[lvl]):
			ladder_ok = false
			ctx.check("refine ladder: +%d fails to +%d (got %s)" % [lvl, expect[lvl], q.get("failure_level")], false)
	spare.refine_level = saved_refine
	ctx.check("refine ladder: +6 -> +5, +9 -> +8 on failure; +4 / +7 / +10 floors hold", ladder_ok)
	var dropped := false
	var drop_rng := RandomNumberGenerator.new()
	drop_rng.seed = 3
	for i in 400:
		var piece = Loot.roll_piece(rules, "drop-%d" % i, 0, 5, ["blade"], drop_rng)
		if piece != null and piece.slot == "offhand":
			dropped = piece.item_id.begins_with("race_") and piece.item_id.ends_with("_shield")
			break
	ctx.check("offhand: shields can drop", dropped)
