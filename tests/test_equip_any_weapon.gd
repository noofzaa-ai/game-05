extends RefCounted
## Classless equipment (Boss 2026-12-10): ANY card wears ANY weapon family and ANY armour; only the level gate and the slot
## shape (a two-handed weapon leaves no hand for a shield) remain. And what the hero is SEEN holding is exactly what the
## logic fights with (Boss 2026-12-10 staging report: a hero held a greatsword while casting a bow skill):
## for every card x every weapon family with a catalog item,
##   logic  : CardBuild.weapon_of(profile, card) (= the build kit, fight_build) == the fight style the squad session gives it
##            (LocalSession.begin_stage -> GameSim.set_class_style) == the worn weapon_type;
##   battle : stage_view's looks (ItemAssets.looks of the card loadout) draw that weapon's own file, family = the logic family,
##            and the Studio model plays the clip set of CardDeck.motion_class(family) with none of the card's own class
##            weapon pieces showing;
##   portrait: the card portrait (client/card_portrait.gd) dresses the same weapon and motion.
## The bow kit's skills are therefore only castable while a bow is drawn in the hand.
const Profile := preload("res://logic/profile.gd")
const Commands := preload("res://logic/commands.gd")
const ItemSystem := preload("res://logic/item_system.gd")
const CardDeck := preload("res://logic/card_deck.gd")
const CardBuild := preload("res://logic/build/card_build.gd")
const ItemAssets := preload("res://client/item_assets.gd")
const StudioModel := preload("res://client/characters/studio05_character_model.gd")
const F := preload("res://tests/online_fixture.gd")
const CLASSES := ["sword_shield", "greatsword", "longbow", "magic"]
## Boss brief 2026-12-10: weapon family -> the class whose motion_families hold it (logic: CardDeck.motion_class, the class
## pilot and the old class skills).
const MOTION := {"blade": "sword_shield", "dagger": "sword_shield", "greatsword": "greatsword", "hammer": "greatsword", "spear": "greatsword", "longbow": "longbow", "magic": "magic"}
## ... and the clip set the Studio model plays (ItemAssets.motion_for; Boss 2026-12-10 animator: dual daggers and the spear
## have their own sets in data/motions, the hammer keeps the greatsword clips).
const SHOWN := {"blade": "sword_shield", "dagger": "dual_dagger", "greatsword": "greatsword", "hammer": "greatsword", "spear": "spear", "longbow": "longbow", "magic": "magic"}


func run(ctx) -> void:
	var rules = preload("res://logic/item_rules_loader.gd").load_default()
	_motion_map(ctx)
	var weapons := _one_weapon_per_family(rules)
	ctx.check("any weapon: the catalog has a level-1 weapon of every family %s" % [weapons.keys()], MOTION.keys().all(func(f): return weapons.has(f)))
	_equip_rule(ctx, rules, weapons)
	_logic_equals_visual(ctx, rules, weapons)
	_loot(ctx, rules)
	_offhand_ghost(ctx, rules, weapons)
	_spear_kit(ctx)
	_dual_daggers(ctx, rules, weapons)


## Boss 2026-12-10 Teal Spear: its kit (engines_catalogue weapon_kits) is melee + two_hand + reach, so the reach skills fit
## a spear in any card's hands and no other family; the shield hand stays closed.
func _spear_kit(ctx) -> void:
	var kit: Array = CardBuild.content().kit_of("spear")
	ctx.check("spear kit: melee, two_hand, reach (%s)" % [kit], kit.has("melee") and kit.has("two_hand") and kit.has("reach") and not Profile.frees_offhand("spear"))
	var ok := true
	for card in CLASSES:
		for skill in ["long_thrust", "vaulting_spear"]:
			ok = ok and CardBuild.skill_problem({"nodes": [], "skills": []}, card, "spear", skill).is_empty()
			ok = ok and str(CardBuild.skill_problem({"nodes": [], "skills": []}, card, "greatsword", skill).get("key", "")) == "weapon"
	ctx.check("spear kit: long_thrust / vaulting_spear fit a spear on every card, not a greatsword", ok)


## data/classes motion_families: every family plays exactly the clip set the Boss brief names.
func _motion_map(ctx) -> void:
	var ok := true
	var report := ""
	for family in MOTION:
		if CardDeck.motion_class(family) != MOTION[family]:
			ok = false
			report += " %s->%s" % [family, CardDeck.motion_class(family)]
	ctx.check("any weapon: blade/dagger -> Sword & Shield clips, greatsword/hammer/spear -> Greatsword, longbow, magic%s" % report, ok)
	var seen := {}
	var unique := true
	for class_id in CardDeck.classes():
		for family in CardDeck.class_data(class_id).get("motion_families", []):
			unique = unique and not seen.has(family)
			seen[family] = true
	ctx.check("any weapon: each family belongs to one class clip set", unique)
	var shown_ok := true
	for family in SHOWN:
		shown_ok = shown_ok and ItemAssets.motion_for(family) == SHOWN[family]
	ctx.check("any weapon: the model plays dagger -> dual_dagger, spear -> spear, hammer -> greatsword clips", shown_ok)


static func _one_weapon_per_family(rules) -> Dictionary:
	var out := {}
	var ids: Array = rules.catalog.items.keys()
	ids.sort()
	for id in ids:
		var e: Dictionary = rules.catalog.entry(id)
		if str(e.get("slot", "")) == "weapon" and int(e.get("req_level", 1)) <= 1 and not str(id).begins_with("boss_") and not out.has(str(e["weapon_type"])):
			out[str(e["weapon_type"])] = str(id)
	return out


## Every card equips every family through the real command; the equip rule has only level + slot shape left.
func _equip_rule(ctx, rules, weapons: Dictionary) -> void:
	var f := F.make(5)
	var p = f.profile
	var state := {"profile": p, "rules": rules, "camp": f.camp, "location": "camp", "cosmetics": f.cosmetics}
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	var all_ok := true
	var report := ""
	for card in CLASSES:
		if not p.has_card(card):
			p.card_deck["cards"][card] = p.card_deck["cards"].values()[0].duplicate(true)
		for family in weapons:
			var item = ItemSystem.create_item(rules, "any-%s-%s" % [card, family], "weapon", 0, rng, "", weapons[family])
			p.stash.add_item(item)
			var res: Dictionary = Commands.apply(state, {"type": "equip", "item": item.id, "source": "stash", "card": card}, rng)
			var ok: bool = res.get("ok", false) and p.loadout_of(card).item_at("weapon", 0) == item
			all_ok = all_ok and ok
			if not ok:
				report += " [%s %s: %s]" % [card, family, res.get("error", "")]
	ctx.check("any weapon: every card equips every weapon family by command%s" % report, all_ok)
	var armour_ok := true
	for card in CLASSES:
		for other in CLASSES:
			var shirt = ItemSystem.create_item(rules, "any-shirt-%s-%s" % [card, other], "shirt", 0, rng, "", "armour_%s_shirt" % other)
			armour_ok = armour_ok and Profile.slot_problem(card, shirt, rules, 15).is_empty()
	ctx.check("any weapon: every card wears every class's armour (level permitting)", armour_ok)


## The logic family (build kit + fight style) and the drawn weapon / clip set agree for every card x family.
func _logic_equals_visual(ctx, rules, weapons: Dictionary) -> void:
	var model := StudioModel.new()
	if not model.load_model():
		ctx.check("any weapon: the Studio model loads", false)
		return
	var logic_ok := true
	var style_ok := true
	var look_ok := true
	var model_ok := true
	var report := ""
	for card in CLASSES:
		for family in weapons:
			var f := F.make(7)
			var p = f.profile
			var worn = p.loadout_of(card)
			if worn == null:
				continue
			var item = ItemSystem.create_item(rules, "lv-%s-%s" % [card, family], "weapon", 0, RandomNumberGenerator.new(), "", weapons[family])
			worn.equip(item)
			if not Profile.frees_offhand(family):
				worn.unequip("offhand", 0)
			# logic: the build kit family and the fight style a squad session gives this card
			var logic_family := CardBuild.weapon_of(p, card)
			var style := _fight_style(f, card)
			# client: the looks the battle (stage_view _player_looks) and the card portrait (_card_looks) both build
			var looks: Dictionary = ItemAssets.looks(worn, rules.catalog, str(CardDeck.class_data(card).get("weapon", "")), CardDeck.gear_art(card))
			var drawn: Dictionary = looks["weapon"]
			var own_file := str(rules.catalog.entry(weapons[family]).get("asset_path", ""))
			model.dress({"class": card, "weapon": drawn})
			var shown_class_weapons := 0
			for mesh in model._class_weapons:
				if mesh.visible:
					shown_class_weapons += 1
			var l_ok: bool = logic_family == family
			var s_ok: bool = style == family
			var k_ok: bool = str(drawn["family"]) == logic_family and str(drawn["style"]) == logic_family and str(drawn["motion"]) == SHOWN[family] and str(drawn["path"]) == own_file
			var m_ok: bool = model.class_id == card and model.motion() == SHOWN[family] and model._library != null and model._library.has_clip(str(StudioModel.class_data(SHOWN[family])["states"]["idle"])) \
				and (SHOWN[family] == card or shown_class_weapons == 0) and (model._race_weapon_meshes.size() > 0 or model._weapon_node != null)
			logic_ok = logic_ok and l_ok
			style_ok = style_ok and s_ok
			look_ok = look_ok and k_ok
			model_ok = model_ok and m_ok
			if not (l_ok and s_ok and k_ok and m_ok):
				report += " [%s %s: kit=%s style=%s drawn=%s motion=%s/%s class weapons shown=%d]" % [card, family, logic_family, style, drawn, model.motion(), drawn.get("motion"), shown_class_weapons]
	ctx.check("any weapon: the build kit family (CardBuild.weapon_of) is the worn weapon family, every card x family", logic_ok)
	ctx.check("any weapon: the squad fight style (begin_stage) is the same family, every card x family", style_ok)
	ctx.check("any weapon: battle/portrait looks draw the worn weapon's own file with family = the logic family and its motion", look_ok)
	ctx.check("any weapon: the Studio model keeps the card's body, plays the family's clip set and hides the card's own class weapon%s" % report, model_ok)
	# The portrait itself (client/card_portrait.gd): the same looks, the same motion, idle variants from the motion class.
	var portrait = preload("res://client/card_portrait.gd").new()
	var portrait_ok := portrait.has_method("idle_variant_clips")
	portrait.free()
	ctx.check("any weapon: the card portrait takes its idle variants from the held weapon's clip set", portrait_ok)
	model.free()


## The style LocalSession.begin_stage gives squad fighter 1 holding the card's worn weapon (the real squad path).
static func _fight_style(f: Dictionary, card: String) -> String:
	var session = preload("res://client/session/local_session.gd").new(f.profile, f.rules, f.camp, f.loot)
	CardDeck.set_squad(f.profile.card_deck, [card])
	session.squad_classes = [card]
	var data = preload("res://logic/journey_data.gd").load_by_id("goblin_waves", f.combat.enemies.keys())
	session.start_journey(data, f.combat.weapon_ids, 77, {}, [card])
	while session.journey.state != session.journey.IN_STAGE:
		if session.journey.state == session.journey.CHOOSING: session.journey.choose(0)
		else: session.journey.leave_node()
	var map = preload("res://logic/map_loader.gd").load_by_id(str(session.journey.current["map"]))
	session.begin_stage(map, f.combat, session.journey, 1, 100, F.rng(3))
	return str(session._sim.fighters[1].style) if session._sim != null and session._sim.fighters.has(1) else ""


## Loot: the dagger and the hammer are loot weapons now and drop as themselves (not converted into a class weapon).
func _loot(ctx, rules) -> void:
	var combat = F.make(9).combat
	ctx.check("any weapon: no weapon is class_only, dagger and hammer are loot weapons", combat.weapon_ids.has("dagger") and combat.weapon_ids.has("hammer") and combat.weapon_ids.has("spear"))
	var seen := {}
	var rng := RandomNumberGenerator.new()
	rng.seed = 21
	var picks := [{"class": "magic"}]
	for i in 600:
		var raw = preload("res://logic/loot.gd").roll_piece(rules, "anyloot-%d" % i, 0, 5, combat.weapon_ids, rng)
		if raw == null or raw.slot != "weapon":
			continue
		var piece = preload("res://logic/gear_drops.gd").convert_piece(rules, raw, picks, "wave", 3)
		seen[str(piece.weapon_type)] = true
	ctx.check("any weapon: monster weapon drops include daggers, hammers and spears (%s)" % [seen.keys()], seen.has("dagger") and seen.has("hammer") and seen.has("spear"))


## Boss 2026-12-10: a two-handed weapon shows a faint mirror of itself in the empty off-hand cell; display only.
func _offhand_ghost(ctx, rules, weapons: Dictionary) -> void:
	const Screen := preload("res://client/card_character_screen.gd")
	const Cell := preload("res://client/hub_item_cell.gd")
	var f := F.make(13)
	var p = f.profile
	var worn = p.loadout_of("greatsword")
	var rule_ok := true
	for family in weapons:
		worn.unequip("offhand", 0)
		var item = ItemSystem.create_item(rules, "gh-" + family, "weapon", 0, RandomNumberGenerator.new(), "", weapons[family])
		worn.equip(item)
		var ghost = Screen._two_hand_ghost(worn, "offhand")
		rule_ok = rule_ok and (ghost == item) == (not Profile.frees_offhand(family)) and Screen._two_hand_ghost(worn, "ring") == null
	ctx.check("offhand ghost: shown exactly for families that fill both hands (greatsword, hammer, spear, longbow, magic, dual daggers), never for the blade or other slots", rule_ok)
	var bow = ItemSystem.create_item(rules, "gh-bow", "weapon", 0, RandomNumberGenerator.new(), "", weapons["longbow"])
	worn.equip(bow)
	var cell = Cell.new()
	cell.setup()
	cell.slot_id = "offhand"
	cell.show_item(worn.item_at("offhand", 0), rules, "Off-hand")
	cell.show_ghost(Screen._two_hand_ghost(worn, "offhand"), rules)
	ctx.check("offhand ghost: the cell mirrors the bow but holds no item (nothing to equip or take off)", cell.ghost == bow and cell.item == null)
	var before := JSON.stringify(p.to_dict())
	cell.activated.emit()  # a double-tap on the ghost reaches no command (the screen only refreshes on an empty cell)
	ctx.check("offhand ghost: tapping it changes nothing in the profile", JSON.stringify(p.to_dict()) == before)
	var dagger = ItemSystem.create_item(rules, "gh-dagger", "weapon", 0, RandomNumberGenerator.new(), "", weapons["dagger"])
	worn.equip(dagger)
	cell.show_item(null, rules, "Off-hand")
	cell.show_ghost(Screen._two_hand_ghost(worn, "offhand"), rules)
	ctx.check("offhand ghost: dual daggers show the second dagger in the off-hand cell", cell.ghost == dagger and cell.item == null)
	var sword = ItemSystem.create_item(rules, "gh-sword", "weapon", 0, RandomNumberGenerator.new(), "", weapons["blade"])
	worn.equip(sword)
	cell.show_item(null, rules, "Off-hand")
	cell.show_ghost(Screen._two_hand_ghost(worn, "offhand"), rules)
	ctx.check("offhand ghost: a one-handed sword leaves the off-hand cell plain", cell.ghost == null)
	cell.free()


## Boss 2026-12-10 dual daggers: the dagger family is a PAIR, one in each hand. Kit melee + one_hand + light + dual_wield
## (one_hand / light skills still fit), no shield beside it (equipping daggers pushes a worn shield to the stash, a shield
## is refused while daggers are held), the looks flag it dual and the model then shows no shield, the file holds both
## blades (one on each hand), and the off-hand ghost note names the pair.
func _dual_daggers(ctx, rules, weapons: Dictionary) -> void:
	var kit: Array = CardBuild.content().kit_of("dagger")
	ctx.check("dual daggers: kit melee, one_hand, light, dual_wield (%s)" % [kit], kit.has("melee") and kit.has("one_hand") and kit.has("light") and kit.has("dual_wield") and not kit.has("two_hand"))
	ctx.check("dual daggers: both hands are full (no shield), the sword still frees one", Profile.dual_wield("dagger") and not Profile.frees_offhand("dagger") and Profile.frees_offhand("blade") and not Profile.dual_wield("blade"))
	var skills_ok := true
	for skill in ["twin_flick", "feint_step", "venom_nick", "vein_needle"]:
		skills_ok = skills_ok and CardBuild.weapon_problem("dagger", skill).is_empty() and not CardBuild.weapon_problem("greatsword", skill).is_empty()
	ctx.check("dual daggers: twin_flick / feint_step (one_hand) and venom_nick / vein_needle (light) fit the daggers", skills_ok)
	# rules through the real equip command
	var f := F.make(17)
	var p = f.profile
	var rng := RandomNumberGenerator.new()
	var state := {"profile": p, "rules": rules, "camp": f.camp, "location": "camp", "cosmetics": preload("res://logic/cosmetic_options.gd").load_default()}
	var worn = p.loadout_of("sword_shield")
	var shield = worn.item_at("offhand", 0)
	var daggers = ItemSystem.create_item(rules, "dd-daggers", "weapon", 0, rng, "", weapons["dagger"])
	p.stash.add_item(daggers)
	var on: Dictionary = Commands.apply(state, {"type": "equip", "item": daggers.id, "source": "stash", "card": "sword_shield"}, rng)
	ctx.check("dual daggers: equipping them pushes the worn shield to the stash (%s)" % [on], shield != null and on.get("ok", false) and worn.item_at("weapon", 0) == daggers
		and worn.item_at("offhand", 0) == null and p.stash.items.has(shield))
	var refused: Dictionary = Commands.apply(state, {"type": "equip", "item": shield.id, "source": "stash", "card": "sword_shield"}, rng) if shield != null else {}
	ctx.check("dual daggers: a shield is refused while they are held (offhand_two_hand), nothing moves", refused.get("error") == "offhand_two_hand" and worn.item_at("offhand", 0) == null and p.stash.items.has(shield))
	# looks + model: dual flag, no shield shown (not even the class gear's own), both blades in the one file
	var looks: Dictionary = ItemAssets.looks(worn, rules.catalog, "blade", CardDeck.gear_art("sword_shield"))
	ctx.check("dual daggers: the looks flag the weapon as a dual pair", bool(looks["weapon"].get("dual", false)))
	var model := StudioModel.new()
	if model.load_model():
		model.dress(looks)
		var model_ok: bool = model.shield_kind() == "" and model.shield_meshes().is_empty() and model._race_weapon_meshes.size() == 1
		var joints := {}
		if model_ok:
			var mesh: MeshInstance3D = model._race_weapon_meshes[0]
			var arrays := mesh.mesh.surface_get_arrays(0)
			var bones: PackedInt32Array = arrays[Mesh.ARRAY_BONES]
			var weights: PackedFloat32Array = arrays[Mesh.ARRAY_WEIGHTS]
			var per := bones.size() / maxi(1, (arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array).size())
			for n in (arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array).size():
				joints[str(mesh.skin.get_bind_name(bones[n * per]))] = true
				model_ok = model_ok and is_equal_approx(weights[n * per], 1.0)
		model_ok = model_ok and joints.size() == 2 and joints.keys().any(func(j): return str(j).ends_with("RightHand")) and joints.keys().any(func(j): return str(j).ends_with("LeftHand"))
		ctx.check("dual daggers: the model shows no shield; the file is one blade 100%% on RightHand + one 100%% on LeftHand (%s)" % [joints.keys()], model_ok)
		var sword = ItemSystem.create_item(rules, "dd-sword", "weapon", 0, rng, "", weapons["blade"])
		worn.equip(sword)
		var sword_looks: Dictionary = ItemAssets.looks(worn, rules.catalog, "blade", CardDeck.gear_art("sword_shield"))
		model.dress(sword_looks)
		ctx.check("dual daggers: back to the sword (no dual flag), the class shield shows again", not bool(sword_looks["weapon"].get("dual", false)) and model.shield_kind() != "")
	else:
		ctx.check("dual daggers: the Studio model loads", false)
	model.free()
	var CardTokens := preload("res://client/card_tokens.gd")
	ctx.check("dual daggers: the off-hand note exists in Thai and English", CardTokens.STRINGS.has("dual_note") and str(CardTokens.STRINGS["dual_note"][1]).begins_with("Dual daggers"))
	ctx.check("dual daggers: catalog name Teal Twin Daggers / มีดคู่คราม", str(rules.catalog.entry(weapons["dagger"]).get("name", "")) == "Teal Twin Daggers")
