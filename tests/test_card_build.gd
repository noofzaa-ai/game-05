extends RefCounted
## The saved per-card build (build system step 3, logic/build/card_build.gd): card mapping, points by level, the rules
## problems() enforces (tree connection + points, skill weapon / attribute requirement, rune fit, one per category,
## sockets and tiers by level, Ink), repair on load (unknown ids, loose / over-budget nodes), the card_build command
## (server allow-list, location, refusals leave the card alone), save/load round trip, and a missing build = empty.
## Boss 2026-12-09 (A/B/C v3): CHOSEN element nodes (spirit_t2 is one): the player picks fire / frost / storm / blight when
## allocating, the build saves it (`elements`), problems() refuses a missing / bad / stray pick, repair drops bad picks
## and refunds an unpicked element node, a refund frees the pick, and the pick reaches the compiled mods.

const CardBuild := preload("res://logic/build/card_build.gd")
const Deck := preload("res://logic/card_deck.gd")
const Profile := preload("res://logic/profile.gd")
const Commands := preload("res://logic/commands.gd")
const Cosmetics := preload("res://logic/cosmetic_options.gd")
const ItemRulesLoader := preload("res://logic/item_rules_loader.gd")
const CampDataLoader := preload("res://logic/camp_data_loader.gd")

const SPIRIT_6 := ["spirit_t1", "spirit_t2", "spirit_t3", "spirit_mending_m1", "spirit_protector_m1", "spirit_road_p1_p2_1"]
const PICK := {"spirit_t2": "frost"}  ## spirit_t2 (Threshold II) is a chosen element node


func run(ctx) -> void:
	_mapping(ctx)
	_rules(ctx)
	_repair(ctx)
	_screen_queries(ctx)
	_command(ctx)
	_elements(ctx)


func _mapping(ctx) -> void:
	ctx.check("class cards map to the build cards by default outfit", CardBuild.build_card_of("sword_shield") == "vowkeeper"
		and CardBuild.build_card_of("greatsword") == "gravestroke" and CardBuild.build_card_of("longbow") == "swiftquill" and CardBuild.build_card_of("magic") == "inkwright")
	ctx.check("each card starts on its own start node", CardBuild.start_of("sword_shield") == "start_spirit" and CardBuild.start_of("magic") == "start_arcana")
	ctx.check("points: 0 at level 1, 9 at level 10 (bonus), 57 at level 50", CardBuild.points_at(1) == 0 and CardBuild.points_at(9) == 8
		and CardBuild.points_at(10) == 10 and CardBuild.points_at(25) == 28 and CardBuild.points_at(50) == 57)
	ctx.check("level rules: 1 socket at L1, 3 at L22; tier III at L28", int(CardBuild.level_rules(1)["sockets"]) == 1 and int(CardBuild.level_rules(22)["sockets"]) == 3
		and int(CardBuild.level_rules(27)["tier_cap"]) == 2 and int(CardBuild.level_rules(28)["tier_cap"]) == 3)
	ctx.check("a deck without a build gives the empty build", CardBuild.of(Deck.initial(), "magic") == CardBuild.empty())


func _rules(ctx) -> void:
	var ok := {"nodes": SPIRIT_6.duplicate(), "elements": PICK.duplicate(), "skills": [{"id": "clean_stroke", "runes": [{"id": "deep_cut", "tier": 1}]}]}
	ctx.check("a sound build has no problems %s" % [CardBuild.problems(ok, "sword_shield", 30, "blade")], CardBuild.problems(ok, "sword_shield", 30, "blade").is_empty())
	ctx.check("the empty build is valid at level 1", CardBuild.problems(CardBuild.empty(), "sword_shield", 1, "blade").is_empty())
	ctx.check("too many nodes for the level is refused", not CardBuild.problems(ok, "sword_shield", 5, "blade").is_empty())
	var loose := {"nodes": ["spirit_t1", "spirit_t3"], "skills": []}
	ctx.check("a node not connected to the start is refused", _any(CardBuild.problems(loose, "sword_shield", 30, "blade"), "not connected"))
	var foreign := {"nodes": ["might_t1"], "skills": []}
	ctx.check("another card's area away from the start is refused", not CardBuild.problems(foreign, "sword_shield", 30, "blade").is_empty())
	ctx.check("a start node is refused", not CardBuild.problems({"nodes": ["start_might"], "skills": []}, "sword_shield", 30, "blade").is_empty())
	var bow_skill := {"nodes": [], "skills": [{"id": _skill_needing("bow"), "runes": []}]}
	ctx.check("a bow skill on a blade is refused", _any(CardBuild.problems(bow_skill, "sword_shield", 30, "blade"), "weapon"))
	var attr_skill := {"nodes": [], "skills": [{"id": "skipping_shield", "runes": []}]}
	ctx.check("a skill whose attribute need is not met is refused", _any(CardBuild.problems(attr_skill, "sword_shield", 30, "blade"), "heart"))
	var five := {"nodes": [], "skills": []}
	for id in ["clean_stroke", "stroke_flurry", "rising_stroke", "frost_lance", "cinder_field"]:
		five["skills"].append({"id": id, "runes": []})
	ctx.check("five skills are refused (shape)", CardBuild.shape_problem(five) != "")
	var twice := {"nodes": [], "skills": [{"id": "clean_stroke", "runes": []}, {"id": "clean_stroke", "runes": []}]}
	ctx.check("a skill twice is refused", _any(CardBuild.problems(twice, "sword_shield", 30, "blade"), "twice"))
	var two_cat := {"nodes": [], "skills": [{"id": "clean_stroke", "runes": [{"id": "deep_cut", "tier": 1}, {"id": "keen_eye", "tier": 1}]}]}
	ctx.check("two runes of one category are refused", _cat("deep_cut") == _cat("keen_eye") and _any(CardBuild.problems(two_cat, "sword_shield", 30, "blade"), "two"))
	var misfit := {"nodes": [], "skills": [{"id": "clean_stroke", "runes": [{"id": "fork", "tier": 1}]}]}
	ctx.check("a rune that does not fit the skill is refused", _any(CardBuild.problems(misfit, "sword_shield", 30, "blade"), "fork"))
	var sockets := {"nodes": [], "skills": [{"id": "clean_stroke", "runes": [{"id": "deep_cut", "tier": 1}, {"id": "wide_stroke", "tier": 1}]}]}
	ctx.check("two runes at level 5 (one socket) are refused", not CardBuild.problems(sockets, "sword_shield", 5, "blade").is_empty()
		and CardBuild.problems(sockets, "sword_shield", 12, "blade").is_empty())
	var tier3 := {"nodes": [], "skills": [{"id": "clean_stroke", "runes": [{"id": "deep_cut", "tier": 3}]}]}
	ctx.check("a tier the attributes do not reach is refused", not CardBuild.problems(tier3, "sword_shield", 50, "blade").is_empty())
	var bad_shape := {"nodes": [1], "skills": []}
	ctx.check("bad shapes are refused", CardBuild.shape_problem(bad_shape) != "" and CardBuild.shape_problem({"nodes": [], "skills": [], "x": 1}) != ""
		and CardBuild.shape_problem({"nodes": [], "skills": [{"id": "a", "runes": [{"id": "b", "tier": 4}]}]}) != "" and CardBuild.shape_problem("x") != "")
	var ink_heavy := {"nodes": [], "skills": []}
	for id in ["clean_stroke", "stroke_flurry", "rising_stroke"]:
		ink_heavy["skills"].append({"id": id, "runes": [{"id": "echo", "tier": 1}, {"id": "heavy_hand", "tier": 1}, {"id": "on_crit", "tier": 1}]})
	ctx.check("over the Ink cap is refused (18 ink at level 30, cap %d)" % CardBuild.ink_cap(ink_heavy, "sword_shield", 30, "blade"), _any(CardBuild.problems(ink_heavy, "sword_shield", 30, "blade"), "ink"))


func _repair(ctx) -> void:
	var junk := {"nodes": ["spirit_t1", "spirit_t2", "nope", "start_might", "might_t1", "spirit_mending_m1"], "elements": {"spirit_t2": "storm", "nope": "fire", "spirit_t1": "fire"}, "skills": [
		{"id": "clean_stroke", "runes": [{"id": "deep_cut", "tier": 3}, {"id": "keen_eye", "tier": 1}, {"id": "ghost", "tier": 1}]},
		{"id": "ghost_skill", "runes": []}, {"id": "clean_stroke", "runes": []}]}
	var r := CardBuild.repaired(junk, "sword_shield", 30)
	ctx.check("repair keeps only the connected known nodes %s" % [r["nodes"]], r["nodes"] == ["spirit_t1", "spirit_t2"])
	ctx.check("repair keeps the valid element pick only (stray / non-element picks dropped) %s" % [r.get("elements")], r.get("elements", {}) == {"spirit_t2": "storm"})
	ctx.check("repair drops unknown / repeated skills and runes, one per category", r["skills"].size() == 1 and r["skills"][0]["runes"].size() == 1 and r["skills"][0]["runes"][0]["id"] == "deep_cut")
	ctx.check("repair lowers a tier the build cannot have", int(r["skills"][0]["runes"][0]["tier"]) == 1)
	var over := CardBuild.repaired({"nodes": SPIRIT_6.duplicate(), "elements": PICK.duplicate(), "skills": []}, "sword_shield", 4)
	ctx.check("repair trims to the level's points, still connected", over["nodes"].size() == 3 and CardBuild.problems(over, "sword_shield", 4, "blade").is_empty())
	ctx.check("repair of garbage is the empty build", CardBuild.repaired("x", "magic", 50) == CardBuild.empty() and CardBuild.repaired({"nodes": 5}, "magic", 50) == CardBuild.empty())
	# Boss 2026-12-10 level gates: a build saved on the old tree (Bastion straight off the Threshold, 4 points) is now
	# disconnected (Bastion sits behind its Lv20 trail): load repair refunds the cut-off part, the points come back
	var old_bastion := {"nodes": ["spirit_t1", "spirit_t2", "spirit_t3", "bastion_spirit_s1", "bastion_spirit_s2", "bastion_holy_shield_m1"], "elements": PICK.duplicate(), "skills": []}
	ctx.check("an old-tree Bastion build is now refused (not connected) %s" % [CardBuild.problems(old_bastion, "sword_shield", 14, "blade")], not CardBuild.problems(old_bastion, "sword_shield", 14, "blade").is_empty())
	var regated := CardBuild.repaired(old_bastion, "sword_shield", 14)
	ctx.check("repair refunds the now-unreachable Bastion nodes (keeps the Threshold) %s" % [regated["nodes"]], regated["nodes"] == ["spirit_t1", "spirit_t2", "spirit_t3"]
		and CardBuild.problems(regated, "sword_shield", 14, "blade").is_empty() and CardBuild.points_at(14) - CardBuild.spent(regated) == 11)
	var deck := Deck.initial()
	deck["cards"]["sword_shield"]["progress"] = {"level": 30, "xp": 0}
	deck["cards"]["sword_shield"]["build"] = junk
	deck["cards"]["magic"]["build"] = {"nodes": ["nope"], "skills": []}
	var fixed := Deck.repaired(deck)
	ctx.check("the deck repair cleans a card's build", fixed["cards"]["sword_shield"]["build"]["nodes"] == ["spirit_t1", "spirit_t2"])
	ctx.check("a build that repairs to empty is dropped (= empty build)", not fixed["cards"]["magic"].has("build") and Deck.validate(fixed) == "")
	var wrong := Deck.initial()
	wrong["cards"]["longbow"]["build"] = {"nodes": "x"}
	ctx.check("a badly shaped saved build makes the card invalid (validate)", Deck.validate(wrong) == "bad_card")


func _screen_queries(ctx) -> void:
	var b := CardBuild.empty()
	ctx.check("allocate: level 1 has no points", CardBuild.allocate_problem(b, "sword_shield", 1, "spirit_t1").get("key", "") == "points")
	ctx.check("allocate: a far node needs its path's points", CardBuild.path_to(b, "sword_shield", "spirit_t3") == ["spirit_t1", "spirit_t2", "spirit_t3"])
	ctx.check("allocate: another start is a wall", CardBuild.allocate_problem(b, "sword_shield", 50, "start_might").get("key", "") == "other_start")
	ctx.check("allocate: the path to spirit_t3 crosses one element node (the screen asks its element)", CardBuild.element_nodes_on_path(b, "sword_shield", "spirit_t3") == ["spirit_t2"])
	var b2 := CardBuild.with_node(b, "sword_shield", 30, "spirit_t3", "fire")
	ctx.check("with_node allocates the path with the element pick", b2["nodes"] == ["spirit_t1", "spirit_t2", "spirit_t3"] and b2.get("elements", {}) == {"spirit_t2": "fire"})
	ctx.check("refunding the middle node is refused (disconnects 1)", CardBuild.refund_problem(b2, "sword_shield", 30, "spirit_t2") == {"key": "disconnects", "args": [1]})
	ctx.check("refunding the tip is allowed", CardBuild.refund_problem(b2, "sword_shield", 30, "spirit_t3").is_empty()
		and CardBuild.without_node(b2, 30, "spirit_t3")["nodes"] == ["spirit_t1", "spirit_t2"])
	ctx.check("skill: a bow skill says weapon", CardBuild.skill_problem(b, "sword_shield", "blade", _skill_needing("bow")).get("key", "") == "weapon")
	ctx.check("skill: clean stroke is free", CardBuild.skill_problem(b, "sword_shield", "blade", "clean_stroke").is_empty())
	var b3 := {"nodes": [], "skills": [{"id": "clean_stroke", "runes": []}]}
	ctx.check("skill: a chosen skill says chosen", CardBuild.skill_problem(b3, "sword_shield", "blade", "clean_stroke").get("key", "") == "chosen")
	ctx.check("rune: fork on a melee single says tags", CardBuild.rune_problem(b3, "sword_shield", 30, "blade", 0, "fork").get("key", "") == "tags")
	ctx.check("rune: deep cut fits", CardBuild.rune_problem(b3, "sword_shield", 30, "blade", 0, "deep_cut").is_empty())
	var b4 := {"nodes": [], "skills": [{"id": "clean_stroke", "runes": [{"id": "deep_cut", "tier": 1}]}]}
	ctx.check("rune: a second of one category says category", CardBuild.rune_problem(b4, "sword_shield", 30, "blade", 0, "keen_eye").get("key", "") == "category")
	ctx.check("rune: level 5 has one socket", CardBuild.rune_problem(b4, "sword_shield", 5, "blade", 0, "wide_stroke").get("key", "") == "sockets")
	ctx.check("rune: replacing the only socket is allowed", CardBuild.rune_problem(b4, "sword_shield", 5, "blade", 0, "keen_eye", 0).is_empty())
	ctx.check("rune: a Legend without its attributes says legend", CardBuild.rune_problem(b3, "sword_shield", 50, "blade", 0, "thousand_strokes").get("key", "") in ["legend", "tags", "kit"])
	ctx.check("ink: used and cap", CardBuild.ink_used(b4) == 1 and CardBuild.ink_cap(b4, "sword_shield", 30, "blade") == 16)


func _command(ctx) -> void:
	var rules = ItemRulesLoader.load_default()
	var camp = CampDataLoader.load_default(rules.tiers.size())
	var cosmetics = Cosmetics.load_default()
	var rng := RandomNumberGenerator.new()
	rng.seed = 11
	var profile = Profile.new_player(rules, camp, rng)
	profile.card_deck["cards"]["sword_shield"]["progress"] = {"level": 30, "xp": 0}
	var state := {"profile": profile, "rules": rules, "camp": camp, "location": "camp", "cosmetics": cosmetics}
	var good := {"nodes": SPIRIT_6.duplicate(), "elements": PICK.duplicate(), "skills": [{"id": "clean_stroke", "runes": [{"id": "deep_cut", "tier": 1}]}]}
	ctx.check("the held weapon of the starter Sword & Shield is a blade", CardBuild.weapon_of(profile, "sword_shield") == "blade")
	var ok: Dictionary = Commands.apply(state, {"type": "card_build", "class": "sword_shield", "build": good}, rng)
	ctx.check("card_build saves a valid build %s" % [ok], ok.get("ok", false) and (CardBuild.of(profile.card_deck, "sword_shield")["nodes"] as Array).size() == 6)
	ctx.check("the change is in the result's profile changes", ok.get("changes", {}).has("card_deck"))
	var stored := CardBuild.of(profile.card_deck, "sword_shield")
	var sorted_nodes: Array = SPIRIT_6.duplicate()
	sorted_nodes.sort()
	ctx.check("the stored build is canonical (sorted nodes) and keeps the element pick", stored["nodes"] == sorted_nodes and stored.get("elements", {}) == PICK)
	var bad: Dictionary = Commands.apply(state, {"type": "card_build", "class": "sword_shield", "build": {"nodes": ["spirit_t3"], "skills": []}}, rng)
	ctx.check("an invalid build is refused with its problems and nothing changes", not bad.get("ok", true) and bad.get("error") == "invalid_build" and not (bad.get("problems", []) as Array).is_empty() and CardBuild.of(profile.card_deck, "sword_shield") == stored)
	var low: Dictionary = Commands.apply(state, {"type": "card_build", "class": "greatsword", "build": {"nodes": ["might_t1"], "skills": []}}, rng)
	ctx.check("a level-1 card has no points to spend", not low.get("ok", true))
	ctx.check("an unknown class is refused", not Commands.apply(state, {"type": "card_build", "class": "ghost", "build": CardBuild.empty()}, rng).get("ok", true))
	ctx.check("a wrong field type is refused", Commands.apply(state, {"type": "card_build", "class": "sword_shield", "build": []}, rng).get("error", "") == "invalid_command")
	var reset: Dictionary = Commands.apply(state, {"type": "card_build", "class": "longbow", "build": CardBuild.empty()}, rng)
	ctx.check("an empty build is accepted and stored as no build", reset.get("ok", false) and not profile.card_deck["cards"]["longbow"].has("build"))
	state["location"] = "stage"
	ctx.check("builds cannot change during a fight", Commands.apply(state, {"type": "card_build", "class": "sword_shield", "build": CardBuild.empty()}, rng).get("ok", true) == false)
	state["location"] = "camp"
	var copy = Profile.from_dict(JSON.parse_string(JSON.stringify(profile.to_dict())), rules, camp)
	ctx.check("the build survives save and load (JSON floats)", copy != null and CardBuild.of(copy.card_deck, "sword_shield") == stored)
	ctx.check("the profile server accepts card_build", preload("res://server/profile/runner.gd").ALLOWED.has("card_build"))
	var runner = preload("res://server/profile/runner.gd").new()
	var out: Dictionary = runner.execute({"v": 1, "state": {"profile": JSON.parse_string(JSON.stringify(profile.to_dict())), "rng_state": "123"}, "seed": "abcdef012345678", "name": "Builder",
		"command": {"type": "card_build", "class": "sword_shield", "build": JSON.parse_string(JSON.stringify(CardBuild.without_node(stored, 30, "spirit_road_p1_p2_1")))}})
	ctx.check("the profile runner runs card_build end to end %s" % [out.get("error", "")], out.get("ok", false) and (out["profile"]["card_deck"]["cards"]["sword_shield"]["build"]["nodes"] as Array).size() == 5)


func _any(list: Array, word: String) -> bool:
	return list.any(func(t): return str(t).to_lower().contains(word.to_lower()))


## Boss 2026-12-09: choosable element nodes: save / validate / repair / refund / command / compiled mods.
func _elements(ctx) -> void:
	var base := {"nodes": ["spirit_t1", "spirit_t2"], "skills": []}
	ctx.check("elements: spirit_t2 is a chosen element node, spirit_t1 is not", CardBuild.is_element_node("spirit_t2") and not CardBuild.is_element_node("spirit_t1"))
	ctx.check("elements: an element node without a pick is refused", _any(CardBuild.problems(base, "sword_shield", 30, "blade"), "needs an element"))
	for el in ["fire", "frost", "storm", "blight", "neutral"]:
		var b := base.duplicate(true)
		b["elements"] = {"spirit_t2": el}
		ctx.check("elements: %s is a valid pick" % el, CardBuild.problems(b, "sword_shield", 30, "blade").is_empty())
	var cases := {
		"an unknown element": {"spirit_t2": "holy"},
		"a pick for a node not allocated": {"spirit_t2": "fire", "spirit_t3": "fire"},
		"a pick on a node without an element": {"spirit_t2": "fire", "spirit_t1": "fire"},
	}
	for what in cases:
		var b := base.duplicate(true)
		b["elements"] = cases[what]
		ctx.check("elements: refused: %s" % what, not CardBuild.problems(b, "sword_shield", 30, "blade").is_empty())
	ctx.check("elements: a badly shaped elements field is a shape error", CardBuild.shape_problem({"nodes": [], "skills": [], "elements": ["fire"]}) != ""
		and CardBuild.shape_problem({"nodes": [], "skills": [], "elements": {"spirit_t2": 3}}) != "")
	var picked := base.duplicate(true)
	picked["elements"] = {"spirit_t2": "storm"}
	var freed := CardBuild.without_node(picked, 30, "spirit_t2")
	ctx.check("elements: a refund frees the pick", not freed.has("elements") and freed["nodes"] == ["spirit_t1"])
	var bad_load := CardBuild.repaired({"nodes": ["spirit_t1", "spirit_t2", "spirit_t3"], "elements": {"spirit_t2": "holy"}, "skills": []}, "sword_shield", 30)
	ctx.check("elements: repair refunds an element node with a bad pick (and what hangs off it) %s" % [bad_load["nodes"]], bad_load["nodes"] == ["spirit_t1"] and not bad_load.has("elements"))
	# the pick reaches the compiled hero (element damage on the picked element only)
	var sheet := CardBuild.compile(picked, "sword_shield", 30, "blade")
	var storm := 0.0
	var other := 0.0
	for m in sheet["mods"]:
		if str(m.get("stat", "")) == "element_bonus":
			if str(m.get("type", "")) == "storm":
				storm += float(m["value"])
			else:
				other += float(m["value"])
	ctx.check("elements: the compiled hero gets the node's element damage on the picked element only (storm %.0f, others %.0f)" % [storm, other], storm > 0.0 and other == 0.0)
	var none := CardBuild.compile(base, "sword_shield", 30, "blade")
	ctx.check("elements: an unpicked element node gives nothing (never a default element)", none["mods"].all(func(m): return str(m.get("stat", "")) != "element_bonus"))
	# the command (server): saves, refuses, round trip
	var rules = ItemRulesLoader.load_default()
	var camp = CampDataLoader.load_default(rules.tiers.size())
	var rng := RandomNumberGenerator.new()
	rng.seed = 12
	var profile = Profile.new_player(rules, camp, rng)
	profile.card_deck["cards"]["sword_shield"]["progress"] = {"level": 30, "xp": 0}
	var state := {"profile": profile, "rules": rules, "camp": camp, "location": "camp", "cosmetics": Cosmetics.load_default()}
	var res: Dictionary = Commands.apply(state, {"type": "card_build", "class": "sword_shield", "build": picked}, rng)
	ctx.check("elements: card_build saves the pick %s" % [res.get("problems", "")], res.get("ok", false) and CardBuild.of(profile.card_deck, "sword_shield").get("elements", {}) == {"spirit_t2": "storm"})
	var forged: Dictionary = Commands.apply(state, {"type": "card_build", "class": "sword_shield", "build": {"nodes": ["spirit_t1", "spirit_t2"], "elements": {"spirit_t2": "chaos"}, "skills": []}}, rng)
	ctx.check("elements: card_build refuses a forged pick and keeps the saved one", not forged.get("ok", true) and CardBuild.of(profile.card_deck, "sword_shield").get("elements", {}) == {"spirit_t2": "storm"})
	var unpicked: Dictionary = Commands.apply(state, {"type": "card_build", "class": "sword_shield", "build": base}, rng)
	ctx.check("elements: card_build refuses an element node without a pick", not unpicked.get("ok", true))
	var copy = Profile.from_dict(JSON.parse_string(JSON.stringify(profile.to_dict())), rules, camp)
	ctx.check("elements: the pick survives save and load", copy != null and CardBuild.of(copy.card_deck, "sword_shield").get("elements", {}) == {"spirit_t2": "storm"})


func _cat(rune: String) -> String:
	return str(CardBuild.content().runes[rune]["category"])


func _skill_needing(tag: String) -> String:
	var ids: Array = CardBuild.content().skills.keys()
	ids.sort()
	for id in ids:
		if str(CardBuild.content().skills[id]["requires"]) == tag:
			return str(id)
	return ""
