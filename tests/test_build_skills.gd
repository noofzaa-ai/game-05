extends RefCounted
## Build system skills + runes (logic/build/skill_build.gd, loadout.gd, tree.gd; docs/adr/0002-build-system.md):
## weapon requirements, tag resolution (conversion changes type tags), rune order Shape -> Element -> Power/Tempo ->
## Affliction -> Ward -> Trigger whatever the socket order, one rune per category, needs re-checked after earlier runes,
## hits-per-cast and projectile caps, cooldown floors, no trigger chains, tree allocation/path cost, determinism by seed.
const BuildData := preload("res://logic/build/build_data.gd")
const SkillBuild := preload("res://logic/build/skill_build.gd")
const Loadout := preload("res://logic/build/loadout.gd")
const PassiveTree := preload("res://logic/build/tree.gd")

var data


func run(ctx) -> void:
	data = BuildData.load_from("res://data/build/")
	ctx.check("build data loads without errors %s" % [data.errors], data.errors.is_empty())
	_requirements(ctx)
	_tags(ctx)
	_rune_order(ctx)
	_rune_rules(ctx)
	_caps(ctx)
	_triggers(ctx)
	_tree(ctx)
	_loadout(ctx)
	_determinism(ctx)


func _compile(id: String, runes: Array = [], kit: Array = ["melee", "two_hand"], rules: Dictionary = {}, mods: Array = []) -> Dictionary:
	var r: Dictionary = data.skill_rules().duplicate(true)
	r.merge(rules, true)
	return SkillBuild.compile(id, data.skills[id], runes, data.runes, kit, r, mods)


func _requirements(ctx) -> void:
	ctx.check("a bow skill needs a bow kit", not _compile("piercing_arrow", [], data.kit_of("greatsword"))["ok"] and _compile("piercing_arrow", [], data.kit_of("longbow"))["ok"])
	ctx.check("a melee skill works with blade and greatsword, not a focus", _compile("sweeping_cut", [], data.kit_of("blade"))["ok"] and _compile("sweeping_cut", [], data.kit_of("greatsword"))["ok"] and not _compile("sweeping_cut", [], data.kit_of("magic"))["ok"])
	ctx.check("a `none` skill works with every kit and with no weapon", ["blade", "greatsword", "longbow", "magic"].all(func(f): return _compile("ember_bolt", [], data.kit_of(f))["ok"]) and _compile("ember_bolt", [], [])["ok"])
	ctx.check("requirement words: weapon = any held weapon", SkillBuild.requirement_met("weapon", ["bow"]) and not SkillBuild.requirement_met("weapon", []))


func _tags(ctx) -> void:
	var s: Dictionary = _compile("sweeping_cut")["skill"]
	ctx.check("derived tags: damaging + neutral (no element) added from the payload", s["tags"].has("damaging") and s["tags"].has("neutral") and s["tags"].has("melee"))
	s = _compile("storm_burst")["skill"]
	ctx.check("split payload carries both element tags", s["tags"].has("neutral") and s["tags"].has("storm"))
	s = _compile("sweeping_cut", ["ember_ink"])["skill"]
	ctx.check("100% conversion: loses neutral, gains fire", s["tags"].has("fire") and not s["tags"].has("neutral"))
	s = _compile("sweeping_cut", [], ["melee"], {}, [{"stat": "convert", "from": "neutral", "to": "frost", "value": 0.5}])["skill"]
	ctx.check("build-level partial conversion: both neutral and frost tags", s["tags"].has("neutral") and s["tags"].has("frost"))
	s = _compile("war_shout")["skill"]
	ctx.check("a buff skill is not damaging", not s["tags"].has("damaging") and SkillBuild.plan_strikes(s, data.skill_rules()).is_empty())


func _rune_order(ctx) -> void:
	var ids := ["spark_on_crit", "ink_leech", "kindle", "echo", "steady_hand", "ember_ink", "split_shot"]
	var ordered := SkillBuild.order_runes(ids, data.runes)
	ctx.check("rune order Shape -> Element -> Power/Tempo -> Affliction -> Ward -> Trigger %s" % [ordered],
		ordered == ["split_shot", "ember_ink", "steady_hand", "echo", "kindle", "ink_leech", "spark_on_crit"])
	var a := _compile("ember_bolt", ["kindle", "split_shot", "steady_hand"], [], {"max_runes_per_skill": 9})
	var b := _compile("ember_bolt", ["steady_hand", "kindle", "split_shot"], [], {"max_runes_per_skill": 9})
	ctx.check("socket order does not matter: same compiled skill", a["ok"] and a["skill"] == b["skill"])
	ctx.check("compiled rune list is in stage order", a["skill"]["runes"] == ["split_shot", "steady_hand", "kindle"])
	# needs re-checked after earlier runes: Element converts the arc to fire, so a rune needing fire now fits
	var needs_fire := {"name": "t", "category": "affliction", "ink": 1, "needs_all": ["fire"], "ops": [{"op": "ailment", "type": "burn", "chance": 100, "value": 0.1}]}
	var runes: Dictionary = data.runes.duplicate(true)
	runes["needs_fire"] = needs_fire
	ctx.check("a rune needing fire fails on a neutral skill", not SkillBuild.compile("sweeping_cut", data.skills["sweeping_cut"], ["needs_fire"], runes, ["melee"], data.skill_rules())["ok"])
	ctx.check("...and fits after an Element rune made it fire (later stage sees earlier result)", SkillBuild.compile("sweeping_cut", data.skills["sweeping_cut"], ["needs_fire", "ember_ink"], runes, ["melee"], data.skill_rules())["ok"])
	var c := _compile("ember_bolt", ["burst_tip"])
	ctx.check("a Shape rune can add a tag (burst_tip adds area)", c["ok"] and c["skill"]["tags"].has("area"))


func _rune_rules(ctx) -> void:
	var r := _compile("ember_bolt", ["split_shot", "burst_tip"])
	ctx.check("one rune per category (two Shape runes refused)", not r["ok"] and str(r["errors"]).contains("two shape runes"))
	ctx.check("rune count capped (max 3)", not _compile("ember_bolt", ["split_shot", "ember_ink", "steady_hand", "kindle"])["ok"])
	ctx.check("unknown rune id refused", not _compile("ember_bolt", ["nope"])["ok"])
	ctx.check("a projectile rune does not fit a melee arc", not _compile("sweeping_cut", ["split_shot"])["ok"])
	ctx.check("echo + a trigger rune fit together (`triggered` is a cast-time tag, not a compile-time one)", _compile("ember_bolt", ["echo", "spark_on_crit"])["ok"])
	var s: Dictionary = _compile("ember_bolt", ["echo"])["skill"]
	ctx.check("echo: 1 repeat at 60%%, cooldown 4 x 1.3 = 5.2 (%s)" % s["cooldown"], s["repeat"]["count"] == 1 and absf(s["cooldown"] - 5.2) < 0.0001)
	s = _compile("ember_bolt", ["steady_hand"])["skill"]
	ctx.check("steady hand: cannot crit + 30% more", s["cannot_crit"] and s["mods"].any(func(m): return m["stat"] == "damage" and m["kind"] == "more" and m["value"] == 0.3))
	s = _compile("ember_bolt", ["kindle", "ink_leech"])["skill"]
	ctx.check("affliction adds an ailment, ward adds leech", s["payload"]["ailments"].size() == 2 and s["on_hit"].get("leech", 0.0) == 0.03)
	ctx.check("runes never change the source data", data.skills["ember_bolt"]["payload"]["ailments"].size() == 1)


func _caps(ctx) -> void:
	var s: Dictionary = _compile("ember_bolt", ["split_shot", "echo"])["skill"]
	var strikes := SkillBuild.plan_strikes(s, data.skill_rules())
	ctx.check("split shot + echo: 3 projectiles x 2 casts = 6 strikes", strikes.size() == 6)
	ctx.check("echo strikes deal 60%", strikes.filter(func(x): return x["repeat"] == 1).all(func(x): return absf(x["mul"] - 0.6) < 0.0001))
	var big := {"caps": {"hits_per_cast": 4, "projectiles_per_cast": 12}}
	s = _compile("ember_bolt", ["split_shot", "echo"], [], big)["skill"]
	ctx.check("hits per cast capped (6 -> 4)", SkillBuild.plan_strikes(s, data.skill_rules()).size() == 4)
	s = _compile("ember_bolt", ["split_shot"], [], {"caps": {"hits_per_cast": 24, "projectiles_per_cast": 2}})["skill"]
	ctx.check("projectiles per cast capped (3 -> 2)", s["delivery"]["count"] == 2)
	var def: Dictionary = data.skills["ember_bolt"].duplicate(true)
	def["delivery"]["chain"] = 30
	def["delivery"]["count"] = 30
	s = SkillBuild.compile("x", def, ["echo"], data.runes, [], data.skill_rules())["skill"]
	ctx.check("hits per cast never exceed 24 with huge counts", SkillBuild.plan_strikes(s, data.skill_rules()).size() == 24)
	def = data.skills["ember_bolt"].duplicate(true)
	def["delivery"]["chain"] = 2
	s = SkillBuild.compile("x", def, [], data.runes, [], data.skill_rules())["skill"]
	var muls := SkillBuild.plan_strikes(s, data.skill_rules()).map(func(x): return snappedf(x["mul"], 0.0001))
	ctx.check("chain falloff 15%% per jump %s" % [muls], muls.size() == 3 and is_equal_approx(muls[0], 1.0) and is_equal_approx(muls[1], 0.85) and is_equal_approx(muls[2], 0.7225))
	def = data.skills["ember_bolt"].duplicate(true)
	def["cooldown"] = 0.5
	ctx.check("cooldown floor 1 s", SkillBuild.compile("x", def, [], data.runes, [], data.skill_rules())["skill"]["cooldown"] == 1.0)
	var runes: Dictionary = data.runes.duplicate(true)
	runes["fast"] = {"category": "tempo", "ink": 1, "ops": [{"op": "cooldown_mul", "value": 0.1}]}
	ctx.check("cooldown_mul floored at 0.4 (10 s x 0.1 -> 4 s)", SkillBuild.compile("x", data.skills["mending_word"], ["fast"], runes, [], data.skill_rules())["skill"]["cooldown"] == 4.0)


func _triggers(ctx) -> void:
	var s: Dictionary = _compile("ember_bolt", ["spark_on_crit"])["skill"]
	var rules: Dictionary = data.skill_rules()
	ctx.check("trigger rune: skill leaves the manual list", not s["manual"] and s["trigger"]["event"] == "crit")
	ctx.check("trigger fires on its event", SkillBuild.trigger_allowed(s, {"type": "crit", "tick": 100}, -1, rules))
	ctx.check("not on another event", not SkillBuild.trigger_allowed(s, {"type": "kill", "tick": 100}, -1, rules))
	ctx.check("no trigger chains: an event from a triggered cast never triggers", not SkillBuild.trigger_allowed(s, {"type": "crit", "tick": 500, "triggered": true}, -1, rules))
	ctx.check("min trigger interval 1 s (59 ticks no, 60 yes)", not SkillBuild.trigger_allowed(s, {"type": "crit", "tick": 159}, 100, rules) and SkillBuild.trigger_allowed(s, {"type": "crit", "tick": 160}, 100, rules))
	var hit := SkillBuild.strike_hit(s, {"mul": 1.0}, true, rules)
	ctx.check("triggered strike: tag `triggered` + 20% less", hit["tags"].has("triggered") and hit["mods"].any(func(m): return m["kind"] == "more" and m["value"] == -0.2))
	ctx.check("a manual skill has no trigger", not SkillBuild.trigger_allowed(_compile("ember_bolt")["skill"], {"type": "crit", "tick": 1}, -1, rules))


func _tree(ctx) -> void:
	ctx.check("tree: path to own notable = 4", PassiveTree.path_cost(data, "start_might", "might_notable") == 4)
	ctx.check("tree: Might -> Arcana notable via the connector = 6", PassiveTree.path_cost(data, "start_might", "arcana_notable") == 6)
	ctx.check("tree: Grace -> Arcana notable via the centre = 6", PassiveTree.path_cost(data, "start_grace", "arcana_notable") == 6)
	ctx.check("tree: start to start = 8 (both ends, no shortcut)", PassiveTree.path_cost(data, "start_might", "start_arcana") == 8)
	var walled = BuildData.load_from("res://data/build/")
	walled.edges["start_arcana"].append("might_t1")
	walled.edges["might_t1"].append("start_arcana")
	ctx.check("tree: another card's start is a wall (7 the long way, not 3 through it)", PassiveTree.path_cost(walled, "start_might", "arcana_t1") == 7)
	ctx.check("allocation connected: ok", PassiveTree.check_allocation(data, "start_might", ["might_t1", "might_t2", "might_t3", "might_notable"], 4) == "")
	ctx.check("allocation not connected: refused", PassiveTree.check_allocation(data, "start_might", ["might_t1", "might_notable"], 9).begins_with("not connected"))
	ctx.check("allocation over points: refused", PassiveTree.check_allocation(data, "start_might", ["might_t1", "might_t2"], 1).begins_with("needs"))
	ctx.check("allocation through another card's start: refused", PassiveTree.check_allocation(data, "start_might", ["start_arcana"], 9) != "")
	ctx.check("unknown node: refused", PassiveTree.check_allocation(data, "start_might", ["moon"], 9) != "")
	var mods := PassiveTree.mods_of(data, ["might_t2", "might_t1"])
	ctx.check("tree mods in sorted node order", mods.size() == 2 and mods[0]["stat"] == "max_hp")


func _loadout(ctx) -> void:
	var spec := {"card": "gravestroke", "weapon": "greatsword", "points": 6,
		"tree": ["might_t1", "might_t2", "might_t3", "might_notable"],
		"skills": [{"id": "sweeping_cut", "runes": ["ember_ink"]}, {"id": "ember_bolt", "runes": ["split_shot"]}]}
	var l := Loadout.assemble(data, spec)
	ctx.check("spell-sword loadout from Gravestroke assembles %s" % [l["errors"]], l["ok"] and l["skills"].size() == 2)
	var bad := spec.duplicate(true)
	bad["weapon"] = "magic"
	ctx.check("same loadout with a focus: the melee skill is refused", not Loadout.assemble(data, bad)["ok"])
	bad = spec.duplicate(true)
	bad["skills"] = [{"id": "ember_bolt"}, {"id": "ember_bolt"}]
	ctx.check("a skill twice is refused", not Loadout.assemble(data, bad)["ok"])
	bad = spec.duplicate(true)
	bad["skills"] = [{"id": "ember_bolt"}, {"id": "storm_burst"}, {"id": "hail_field"}, {"id": "war_shout"}, {"id": "mending_word"}]
	ctx.check("more than 4 skills refused", not Loadout.assemble(data, bad)["ok"])
	ctx.check("every card can use any weapon (Swiftquill with a greatsword)", Loadout.assemble(data, {"card": "swiftquill", "weapon": "greatsword", "skills": [{"id": "sweeping_cut"}]})["ok"])
	# damage end to end: tree melee mods scale the converted arc (Crushing Weight more needs melee+heavy)
	var rng := RandomNumberGenerator.new()
	rng.seed = 1
	var arc: Dictionary = l["skills"][0]
	var no_crit: Array = l["mods"] + [{"stat": "crit_rate", "kind": "add", "value": -100}]
	var r := Loadout.cast(data, arc, {"atk": 100.0}, no_crit, [{}], rng)
	# 220 x (1 + 0.05 + 0.08) x 1.15 = 285.89 -> 286, all fire
	ctx.check("end to end: arc 220 x 1.13 x 1.15 = 286 fire (%s)" % r["total"], r["total"] == 286.0 and r["hits"][0]["by_type"]["fire"] > 0.0 and r["hits"][0]["by_type"]["neutral"] == 0.0 and r["hits"][0]["set"] == "physical")
	r = Loadout.cast(data, l["skills"][1], {"atk": 5.0, "matk": 100.0}, no_crit, [{}, {}, {}], rng)
	# ember bolt 180 x 0.75 (split shot) x 1.05 (t2) = 141.75 -> 142 each, 3 projectiles
	ctx.check("end to end: 3 split bolts x 142 = 426 (%s)" % r["total"], r["total"] == 426.0 and r["hits"].size() == 3)


func _determinism(ctx) -> void:
	var spec := {"card": "inkwright", "weapon": "magic", "points": 4, "tree": ["arcana_t1", "arcana_t2", "arcana_t3", "arcana_notable"],
		"skills": [{"id": "storm_burst", "runes": ["ember_ink", "echo", "kindle"]}]}
	var l := Loadout.assemble(data, spec)
	var mods: Array = l["mods"] + [{"stat": "crit_rate", "kind": "add", "value": 40}]
	var targets := [{"def": 50, "mdef": 80, "element_resist": {"fire": 30}}, {"def": 0, "mdef": 20, "element_resist": {"fire": -10}, "tags": ["boss"]}]
	var run := func(seed: int) -> Array:
		var rng := RandomNumberGenerator.new()
		rng.seed = seed
		var out: Array = []
		for i in 50:
			out.append(Loadout.cast(data, l["skills"][0], {"matk": 100.0, "mpen": 60.0}, mods, targets, rng))
		return out
	var a: Array = run.call(42)
	var b: Array = run.call(42)
	var c: Array = run.call(43)
	ctx.check("determinism: same seed -> identical 50-cast results", a == b)
	ctx.check("determinism: another seed -> different crits", a != c)
	var crit_count := 0
	for cast in a:
		for h in cast["hits"]:
			crit_count += 1 if h["crit"] else 0
	ctx.check("determinism: crits happen at 45%% chance (%d of 100)" % crit_count, crit_count > 25 and crit_count < 65)
	var again = BuildData.load_from("res://data/build/")
	var l2 := Loadout.assemble(again, spec)
	ctx.check("determinism: reloading data gives the same compiled skill", l2["skills"] == l["skills"])
