extends RefCounted
## Build system typed damage pipeline, DAMAGE MODEL v2 (logic/build/damage.gd, Boss 2026-12-01 PEN/CRIT model,
## docs/adr/0002-build-system.md): modifiers; base, increased vs more, tag matching; element conversion (neutral ->
## fire -> frost -> storm -> blight), gain-as-extra; stat sets (attack = ATK/PEN vs DEF, spell = MATK/PEN vs MDEF,
## one set per hit: explicit part set, spell beats attack, never "the better set"); pair A (knee continuity, sheet example, floor, cap shared by PEN and crit, crit ignores DEF/MDEF);
## pair B; pair C (Boss 2026-12-09: ONE element stat, element damage vs element resist, no element pen; attunement: a
## neutral portion meets C as the attacker's strongest element); flat not x A; crit guard; stat_as hybrid shares;
## ailment chance vs status resist; min damage and the fixed RNG draw count; A x B x C rewards a spread over a pile.
const Damage := preload("res://logic/build/damage.gd")
const Mods := preload("res://logic/build/modifiers.gd")

## Crit off unless a test adds rate; constants as data/build/rules.json.
const RULES := {"types": ["neutral", "fire", "frost", "storm", "blight"], "default_set": "physical",
	"base_crit_rate": 0, "base_crit_damage": 150, "crit_rate_max": 100, "pen_knee": 1.5, "pen_slope": 2.0,
	"pen_offset": -0.5, "a_cap": 8.0, "pair_floor": 0.2, "min_damage": 1}


func run(ctx) -> void:
	_modifiers(ctx)
	_base_and_scaling(ctx)
	_conversion(ctx)
	_pair_a(ctx)
	_sets(ctx)
	_crit(ctx)
	_pairs_bc_flat(ctx)
	_misc(ctx)


func _hit(power: float, split: Dictionary = {"neutral": 1.0}, tags: Array = ["attack"], mods: Array = [], extra: Dictionary = {}) -> Dictionary:
	var h := {"power": power, "split": split, "tags": tags, "mods": mods}
	h.merge(extra)
	return h


func _resolve(hit: Dictionary, mods: Array = [], target: Dictionary = {}, rules: Dictionary = RULES, seed: int = 1, stats: Dictionary = {}) -> Dictionary:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed
	var attacker := {"atk": 100.0, "matk": 100.0, "mods": mods}
	attacker.merge(stats, true)
	return Damage.resolve(hit, attacker, target, rules, rng)


func _rules(over: Dictionary) -> Dictionary:
	var r := RULES.duplicate(true)
	r.merge(over, true)
	return r


func _near(a: float, b: float, eps: float = 0.001) -> bool:
	return absf(a - b) < eps


func _modifiers(ctx) -> void:
	var mods := [
		{"stat": "damage", "kind": "increased", "value": 0.2},
		{"stat": "damage", "kind": "increased", "value": 0.3, "tags": ["melee"]},
		{"stat": "damage", "kind": "increased", "value": 1.0, "tags": ["spell"]},
		{"stat": "damage", "kind": "more", "value": 0.5, "tags": ["melee", "heavy"]},
		{"stat": "damage", "kind": "more", "value": -0.2, "not_tags": ["spell"]},
		{"stat": "damage", "kind": "more", "value": 1.0, "against": ["boss"]},
	]
	ctx.check("mods: increased sums only matching tags (0.2 + 0.3)", _near(Mods.increased(mods, "damage", ["melee", "attack"]), 0.5))
	ctx.check("mods: more needs ALL its tags (melee+heavy)", _near(Mods.more(mods, "damage", ["melee"]), 0.8) and _near(Mods.more(mods, "damage", ["melee", "heavy"]), 1.2))
	ctx.check("mods: not_tags excludes", _near(Mods.more(mods, "damage", ["spell"]), 1.0))
	ctx.check("mods: against reads the TARGET's tags", _near(Mods.more(mods, "damage", ["spell"], ["boss"]), 2.0))
	ctx.check("mods: multiplier = (1 + increased) x product(more)", _near(Mods.multiplier(mods, "damage", ["melee", "heavy"]), 1.5 * 1.5 * 0.8))
	ctx.check("mods: increased bucket floors at -100%", _near(Mods.multiplier([{"stat": "damage", "kind": "increased", "value": -3.0}], "damage", []), 0.0))
	ctx.check("mods: apply = (base + add) x mult", _near(Mods.apply(100.0, [{"stat": "max_hp", "kind": "add", "value": 20}, {"stat": "max_hp", "kind": "increased", "value": 0.5}], "max_hp"), 180.0))


func _base_and_scaling(ctx) -> void:
	ctx.check("base: ATK 100 x power 2 = 200 (PEN 0 vs DEF 0: A = 1)", _resolve(_hit(2.0))["total"] == 200.0)
	var inc := [{"stat": "damage", "kind": "increased", "value": 0.2}, {"stat": "damage", "kind": "increased", "value": 0.3}]
	var more := [{"stat": "damage", "kind": "more", "value": 0.5}, {"stat": "damage", "kind": "more", "value": -0.2}]
	ctx.check("increased is additive: +20% +30% = x1.5 (300)", _resolve(_hit(2.0), inc)["total"] == 300.0)
	ctx.check("more is multiplicative: x1.5 x0.8 = x1.2 (240)", _resolve(_hit(2.0), more)["total"] == 240.0)
	ctx.check("increased x more: 200 x 1.5 x 1.2 = 360", _resolve(_hit(2.0), inc + more)["total"] == 360.0)
	var spell_only := [{"stat": "damage", "kind": "increased", "value": 1.0, "tags": ["spell"]}]
	ctx.check("a spell mod does not scale an attack", _resolve(_hit(2.0, {"neutral": 1.0}, ["attack"]), spell_only)["total"] == 200.0)
	ctx.check("a spell mod scales a spell", _resolve(_hit(2.0, {"neutral": 1.0}, ["spell"]), spell_only)["total"] == 400.0)
	ctx.check("skill-local mods (hit.mods) stack with build mods", _resolve(_hit(2.0, {"neutral": 1.0}, ["spell"], more), spell_only)["total"] == 480.0)
	var split := _resolve(_hit(2.0, {"neutral": 0.5, "storm": 0.5}), [{"stat": "damage", "kind": "increased", "value": 1.0, "tags": ["storm"]}])
	ctx.check("split damage: a storm mod scales only the storm half (100 + 200)", split["total"] == 300.0 and _near(split["by_type"]["storm"], 200.0) and _near(split["by_type"]["neutral"], 100.0))
	ctx.check("atk mods: (ATK + add) x mult feeds the base", _resolve(_hit(1.0), [{"stat": "atk", "kind": "add", "value": 100}, {"stat": "atk", "kind": "increased", "value": 0.5}])["total"] == 300.0)


func _conversion(ctx) -> void:
	var half := [{"stat": "convert", "from": "neutral", "to": "fire", "value": 0.5}]
	var r := _resolve(_hit(1.0), half)
	ctx.check("convert 50% neutral -> fire: 50 / 50", _near(r["by_type"]["neutral"], 50.0) and _near(r["by_type"]["fire"], 50.0))
	r = _resolve(_hit(1.0), half + [{"stat": "damage", "kind": "increased", "value": 1.0, "tags": ["fire"]}])
	ctx.check("a fire mod scales the converted fire only (50 + 100)", r["total"] == 150.0)
	r = _resolve(_hit(1.0), half + [{"stat": "damage", "kind": "increased", "value": 1.0, "tags": ["neutral"]}])
	ctx.check("a neutral mod still scales converted fire (it was neutral): 100 + 100", r["total"] == 200.0)
	ctx.check("conversion never changes toughness: a fire attack still meets DEF (A applies to the whole hit)",
		_resolve(_hit(1.0), [{"stat": "convert", "from": "neutral", "to": "fire", "value": 1.0}], {"def": 50})["total"] == 50.0)
	r = _resolve(_hit(1.0), [{"stat": "convert", "from": "neutral", "to": "fire", "value": 0.8}, {"stat": "convert", "from": "neutral", "to": "frost", "value": 0.8}])
	ctx.check("conversion over 100% is scaled down: 160% -> 50 fire / 50 frost / 0 neutral", _near(r["by_type"]["fire"], 50.0) and _near(r["by_type"]["frost"], 50.0) and _near(r["by_type"]["neutral"], 0.0))
	r = _resolve(_hit(1.0), [{"stat": "convert", "from": "neutral", "to": "fire", "value": 1.0}, {"stat": "convert", "from": "fire", "to": "storm", "value": 0.5}])
	ctx.check("conversion chains forward: neutral -> fire -> storm 50 / 50", _near(r["by_type"]["fire"], 50.0) and _near(r["by_type"]["storm"], 50.0))
	r = _resolve(_hit(1.0, {"fire": 1.0}), [{"stat": "convert", "from": "fire", "to": "neutral", "value": 1.0}])
	ctx.check("backward conversion is ignored (no loops)", _near(r["by_type"]["fire"], 100.0))
	r = _resolve(_hit(1.0, {"neutral": 0.5, "storm": 0.5}), [{"stat": "convert", "to": "fire", "value": 1.0}])
	ctx.check("element rune 'convert to fire' (no from) takes every other element: 100 fire", _near(r["by_type"]["fire"], 100.0) and r["total"] == 100.0)
	r = _resolve(_hit(1.0, {"neutral": 0.5, "storm": 0.5}), [{"stat": "convert", "to": "fire", "value": 1.0}, {"stat": "damage", "kind": "increased", "value": 1.0, "tags": ["storm"]}])
	ctx.check("a storm mod still scales the storm half that became fire (50 + 100)", r["total"] == 150.0)
	r = _resolve(_hit(1.0, {"fire": 1.0}), [{"stat": "gain_as", "from": "fire", "to": "frost", "value": 0.25}])
	ctx.check("gain as extra: 100 fire + 25 frost", _near(r["by_type"]["fire"], 100.0) and _near(r["by_type"]["frost"], 25.0))
	r = _resolve(_hit(1.0, {"fire": 1.0}), [{"stat": "gain_as", "from": "fire", "to": "frost", "value": 0.25}, {"stat": "damage", "kind": "increased", "value": 1.0, "tags": ["fire"]}])
	ctx.check("the extra frost is scaled by fire mods too (it came from fire): 200 + 50", r["total"] == 250.0)
	r = _resolve(_hit(1.0, {"fire": 1.0}), [{"stat": "gain_as", "from": "fire", "to": "frost", "value": 0.25}, {"stat": "gain_as", "from": "frost", "to": "storm", "value": 1.0}])
	ctx.check("extras never feed other extras (no frost base -> no storm)", _near(r["by_type"]["storm"], 0.0))
	var six := _rules({"types": ["neutral", "fire", "frost", "storm", "blight", "ink"]})
	r = _resolve(_hit(1.0), [{"stat": "convert", "from": "neutral", "to": "ink", "value": 1.0}], {}, six)
	ctx.check("the element list is data: a 6th element from rules.types converts and is reported", _near(r["by_type"]["ink"], 100.0) and r["tags"].has("ink"))


func _pair_a(ctx) -> void:
	var off := _rules({"a_cap": 0})
	ctx.check("sheet example: PEN 1000 vs DEF 371 -> A = 12.08 (cap disabled)", _near(Damage.pen_multiplier(1000, 371, off), 12.08))
	ctx.check("sheet example: crit damage 671 vs crit resist 0 -> A = 6.71", _near(Damage.crit_multiplier(671, 0, off), 6.71))
	var below := Damage.pen_multiplier(149.9999, 0, off)
	var at := Damage.pen_multiplier(150.0, 0, off)
	ctx.check("A is continuous at the knee (d = 1.5 -> 2.5 from both sides)", _near(below, 2.5) and _near(at, 2.5))
	ctx.check("A below the knee: d + 1 (PEN 100 vs DEF 0 -> 2.0)", _near(Damage.pen_multiplier(100, 0, RULES), 2.0))
	ctx.check("A above the knee: 2d - 0.5 (PEN 300 vs DEF 0 -> 5.5)", _near(Damage.pen_multiplier(300, 0, RULES), 5.5))
	ctx.check("A subtracts FIRST: PEN 300 vs DEF 300 = 1.0 (no reduction)", _near(Damage.pen_multiplier(300, 300, RULES), 1.0))
	ctx.check("A floor 0.2: DEF 500 over PEN -> x0.2, never less", _near(Damage.pen_multiplier(0, 500, RULES), 0.2) and _near(Damage.pen_multiplier(0, 79, RULES), 0.21))
	ctx.check("crit A floor 0.2: crit resist above crit damage", _near(Damage.crit_multiplier(150, 400, RULES), 0.2))
	ctx.check("A cap: the PEN path and the crit path share the same max (x8)", _near(Damage.pen_multiplier(1000, 371, RULES), 8.0) and _near(Damage.crit_multiplier(2000, 0, RULES), 8.0))
	ctx.check("pair floor is data (0.5 -> at most 50% reduction)", _near(Damage.pen_multiplier(0, 500, _rules({"pair_floor": 0.5})), 0.5))
	ctx.check("end to end: ATK 100, PEN 1000 vs DEF 371, cap off -> 1208", _resolve(_hit(1.0), [], {"def": 371}, off, 1, {"pen": 1000})["total"] == 1208.0)


func _sets(ctx) -> void:
	var t := {"def": 300, "mdef": 0}
	ctx.check("attack uses ATK/PEN vs DEF (DEF 300 -> x0.2)", _resolve(_hit(1.0, {"neutral": 1.0}, ["attack"]), [], t)["total"] == 20.0)
	var sp := _resolve(_hit(1.0, {"neutral": 1.0}, ["spell"]), [], t)
	ctx.check("spell uses MATK/PEN vs MDEF (MDEF 0 -> x1, DEF ignored)", sp["total"] == 100.0 and sp["set"] == "magic")
	ctx.check("a spell's base is MATK, not ATK", _resolve(_hit(1.0, {"neutral": 1.0}, ["spell"]), [], {}, RULES, 1, {"atk": 999, "matk": 50})["total"] == 50.0)
	# ONE pierce stat (Boss 2026-12-08): PEN pierces DEF on an attack and MDEF on a spell; there is no MPEN
	ctx.check("PEN pierces MDEF on a spell and DEF on an attack (one pierce stat; Boss 2026-12-08)",
		_resolve(_hit(1.0, {"neutral": 1.0}, ["spell"]), [], {"mdef": 100}, RULES, 1, {"pen": 100})["total"] == 100.0
		and _resolve(_hit(1.0, {"neutral": 1.0}, ["attack"]), [], {"def": 100, "mdef": 0}, RULES, 1, {"pen": 100})["total"] == 100.0
		and _resolve(_hit(1.0, {"neutral": 1.0}, ["spell"]), [], {"def": 0, "mdef": 100}, RULES, 1, {"pen": 0})["total"] == 20.0)
	ctx.check("element is orthogonal: a fire spell is magic, a fire attack is physical",
		_resolve(_hit(1.0, {"fire": 1.0}, ["spell"]), [], t)["set"] == "magic" and _resolve(_hit(1.0, {"fire": 1.0}, ["attack"]), [], t)["set"] == "physical")
	ctx.check("untagged hit -> rules.default_set", _resolve(_hit(1.0, {"neutral": 1.0}, []), [], t)["set"] == "physical"
		and _resolve(_hit(1.0, {"neutral": 1.0}, []), [], t, _rules({"default_set": "magic"}))["set"] == "magic")
	var both := _hit(1.0, {"neutral": 1.0}, ["attack", "spell"])
	ctx.check("attack+spell tags: a spell stays magic on EVERY target (no 'higher' rule; Boss 2026-12-01)",
		_resolve(both, [], t)["set"] == "magic" and _resolve(both, [], {"def": 0, "mdef": 300})["set"] == "magic")
	var forced := _hit(1.0, {"neutral": 1.0}, ["attack", "spell"], [], {"set": "physical"})
	ctx.check("an explicit part set wins over tags (weapon part = physical)", _resolve(forced, [], t)["set"] == "physical" and _resolve(forced, [], t)["total"] == 20.0)
	var hybrid := [{"stat": "stat_as", "from": "atk", "to": "matk", "value": 0.5}]
	var r := _resolve(_hit(1.0, {"neutral": 1.0}, ["spell"]), hybrid, {"mdef": 100}, RULES, 1, {"atk": 100, "matk": 0, "pen": 100})
	ctx.check("stat_as: 50% of ATK as MATK (50); the one PEN (100 vs MDEF 100 -> x1) = 50", r["total"] == 50.0)
	r = _resolve(_hit(1.0, {"neutral": 1.0}, ["spell"]), [{"stat": "stat_as", "from": "atk", "to": "matk", "value": 1.0}, {"stat": "stat_as", "from": "matk", "to": "atk", "value": 1.0}], {}, RULES, 1, {"atk": 100, "matk": 0})
	ctx.check("stat_as shares never chain (ATK->MATK + MATK->ATK: MATK = 0 + 100, not a loop)", r["total"] == 100.0)


func _crit(ctx) -> void:
	var always := {"crit_rate": 100}
	var r := _resolve(_hit(1.0), [], {}, RULES, 1, always)
	ctx.check("crit: x1.5 by default (base crit damage 150%)", r["crit"] and r["total"] == 150.0)
	r = _resolve(_hit(1.0), [{"stat": "crit_damage", "kind": "add", "value": 50}], {}, RULES, 1, always)
	ctx.check("crit damage +50 -> x2.0", r["total"] == 200.0)
	ctx.check("crit IGNORES DEF: DEF 1000 normal hit x0.2, crit x1.5", _resolve(_hit(1.0), [], {"def": 1000})["total"] == 20.0 and _resolve(_hit(1.0), [], {"def": 1000}, RULES, 1, always)["total"] == 150.0)
	ctx.check("crit IGNORES MDEF for spells too", _resolve(_hit(1.0, {"neutral": 1.0}, ["spell"]), [], {"mdef": 1000}, RULES, 1, always)["total"] == 150.0)
	ctx.check("crit resist: 150 - 100 -> x0.5", _resolve(_hit(1.0), [], {"crit_resist": 100}, RULES, 1, always)["total"] == 50.0)
	ctx.check("crit guard lowers the chance: 100 - 30 = 70", _near(_resolve(_hit(1.0), [], {"crit_guard": 30}, RULES, 1, always)["crit_chance"], 70.0))
	ctx.check("crit_rate itself is uncapped: rate 160 beats guard 50 -> still 100%%", _near(_resolve(_hit(1.0), [], {"crit_guard": 50}, RULES, 1, {"crit_rate": 160})["crit_chance"], 100.0)
		and _near(_resolve(_hit(1.0), [], {"crit_guard": 50}, RULES, 1, {"crit_rate": 140})["crit_chance"], 90.0))
	ctx.check("crit chance clamps at 0 and at crit_rate_max", _resolve(_hit(1.0), [], {"crit_guard": 500}, RULES, 1, always)["crit_chance"] == 0.0 and _resolve(_hit(1.0), [], {}, RULES, 1, {"crit_rate": 500})["crit_chance"] == 100.0)
	r = _resolve(_hit(1.0, {"neutral": 1.0}, ["attack"], [], {"cannot_crit": true}), [], {}, RULES, 1, always)
	ctx.check("cannot_crit: chance 0, no crit", not r["crit"] and r["crit_chance"] == 0.0)
	ctx.check("crit rate from tagged mods: only for matching hits", _resolve(_hit(1.0, {"neutral": 1.0}, ["attack"]), [{"stat": "crit_rate", "kind": "add", "value": 50, "tags": ["spell"]}])["crit_chance"] == 0.0)
	var a := RandomNumberGenerator.new()
	var b := RandomNumberGenerator.new()
	a.seed = 77
	b.seed = 77
	Damage.resolve(_hit(1.0, {"neutral": 1.0}, ["attack"], [], {"cannot_crit": true}), {"atk": 100.0}, {}, RULES, a)
	Damage.resolve(_hit(1.0), {"atk": 100.0, "crit_rate": 100}, {}, RULES, b)
	ctx.check("crit roll always drawn (cannot_crit and always-crit leave the same RNG state)", a.randf() == b.randf())
	var rng := RandomNumberGenerator.new()
	rng.seed = 2026
	var crits := 0
	for i in 1000:
		if Damage.resolve(_hit(1.0), {"atk": 100.0, "crit_rate": 50}, {}, RULES, rng)["crit"]:
			crits += 1
	ctx.check("50%% crit rate gives ~50%% crits over 1000 hits (%d)" % crits, crits > 440 and crits < 560)
	var e := Damage.expected(_hit(1.0), {"atk": 100.0, "crit_rate": 40, "pen": 100}, {"def": 100}, RULES)
	ctx.check("expected(): 0.4 x 150 + 0.6 x 100 = 120, no RNG", _near(float(e["expected"]), 120.0))


func _pairs_bc_flat(ctx) -> void:
	ctx.check("B: damage bonus 30 vs reduction 10 -> x1.2", _resolve(_hit(1.0), [{"stat": "damage_bonus", "kind": "add", "value": 30}], {"damage_reduction": 10})["total"] == 120.0)
	ctx.check("B floor 0.2: reduction 200 -> x0.2", _resolve(_hit(1.0), [], {"damage_reduction": 200})["total"] == 20.0)
	var fire := _hit(1.0, {"fire": 1.0})
	ctx.check("C: fire bonus 50 vs resist 20 -> x1.3", _resolve(fire, [{"stat": "element_bonus", "kind": "add", "value": 50, "type": "fire"}], {"element_resist": {"fire": 20}})["total"] == 130.0)
	ctx.check("C: resist of another element does nothing", _resolve(fire, [], {"element_resist": {"frost": 75}})["total"] == 100.0)
	ctx.check("C: neutral has no element, ignores every ELEMENT's resist", _resolve(_hit(1.0), [], {"element_resist": {"fire": 90, "frost": 90}})["total"] == 100.0)
	ctx.check("C: a target's neutral resist (the boss curve, v3) meets a plain neutral hit (resist 20 -> x0.8)", _resolve(_hit(1.0), [], {"element_resist": {"neutral": 20}})["total"] == 80.0)
	ctx.check("C: no element pen stat any more (Boss 2026-12-09): the vocabulary refuses it", not preload("res://logic/build/vocab.gd").STATS.has("element_pen") and not preload("res://logic/build/vocab.gd").TYPED_STATS.has("element_pen"))
	ctx.check("C: the same element damage works on crits and non-crits (fire 30 vs resist 10 -> x1.2 both)", _resolve(fire, [{"stat": "element_bonus", "kind": "add", "value": 30, "type": "fire"}], {"element_resist": {"fire": 10}})["total"] == 120.0
		and _resolve(fire, [{"stat": "element_bonus", "kind": "add", "value": 30, "type": "fire"}], {"element_resist": {"fire": 10}}, RULES, 1, {"crit_rate": 100})["total"] == 180.0)
	# attunement (PO default 2026-12-09): a neutral portion counts as the attacker's strongest element for C only
	var att := _resolve(_hit(1.0), [{"stat": "element_bonus", "kind": "add", "value": 30, "type": "frost"}, {"stat": "element_bonus", "kind": "add", "value": 10, "type": "fire"}], {"element_resist": {"neutral": 20, "frost": 20, "fire": 0}})
	ctx.check("C attunement: a neutral hit uses its strongest element (frost 30 vs frost resist 20 -> x1.1) and stays neutral", att["total"] == 110.0 and att["tags"].has("neutral") and _near(att["by_type"]["neutral"], 110.0))
	ctx.check("C attunement: a family weakness counts too (frost 30 vs frost -25 -> x1.55)", _resolve(_hit(1.0), [{"stat": "element_bonus", "kind": "add", "value": 30, "type": "frost"}], {"element_resist": {"neutral": 20, "frost": -25}})["total"] == 155.0)
	ctx.check("C attunement: no element damage at all -> the neutral resist", _resolve(_hit(1.0), [], {"element_resist": {"neutral": 20, "frost": -25}})["total"] == 80.0)
	ctx.check("C attunement: a neutral-immune target stays immune", _resolve(_hit(1.0), [{"stat": "element_bonus", "kind": "add", "value": 30, "type": "frost"}], {"immune": ["neutral"]})["total"] == 0.0)
	ctx.check("C: an authored weakness stays (resist -30 -> x1.3)", _resolve(fire, [], {"element_resist": {"fire": -30}})["total"] == 130.0)
	ctx.check("C floor 0.2: resist 150 -> x0.2", _resolve(fire, [], {"element_resist": {"fire": 150}})["total"] == 20.0)
	ctx.check("C: target element_resist mods add", _resolve(fire, [], {"element_resist": {"fire": 10}, "mods": [{"stat": "element_resist", "kind": "add", "value": 40, "type": "fire"}]})["total"] == 50.0)
	ctx.check("C: per portion (50 neutral + 50 fire vs fire resist 100 -> 50 + 10)", _resolve(_hit(1.0, {"neutral": 0.5, "fire": 0.5}), [], {"element_resist": {"fire": 100}})["total"] == 60.0)
	ctx.check("immune element: 0 damage, no flat, no min-damage floor", _resolve(fire, [{"stat": "flat_damage", "kind": "add", "value": 50}], {"immune": ["fire"]})["total"] == 0.0)
	ctx.check("immune to one element leaves the other half", _resolve(_hit(1.0, {"neutral": 0.5, "fire": 0.5}), [], {"immune": ["fire"]})["total"] == 50.0)
	ctx.check("pairs multiply: A 2 x B 1.5 x C 1.2 = 360", _resolve(fire, [{"stat": "damage_bonus", "kind": "add", "value": 50}, {"stat": "element_bonus", "kind": "add", "value": 20, "type": "fire"}], {}, RULES, 1, {"pen": 100})["total"] == 360.0)
	var flat := [{"stat": "flat_damage", "kind": "add", "value": 40}]
	ctx.check("flat: + (flat - flat_reduction) at the end (100 + 30)", _resolve(_hit(1.0), flat, {"flat_reduction": 10})["total"] == 130.0)
	ctx.check("flat is NOT x A: PEN 100 doubles the hit, not the flat (200 + 40)", _resolve(_hit(1.0), flat, {}, RULES, 1, {"pen": 100})["total"] == 240.0)
	ctx.check("flat is NOT x A on a crit either (150 + 40)", _resolve(_hit(1.0), flat, {}, RULES, 1, {"crit_rate": 100})["total"] == 190.0)
	ctx.check("flat IS x B and x C ((100 + 40) x 1.5 x 1.2 = 252)", _resolve(fire, flat + [{"stat": "damage_bonus", "kind": "add", "value": 50}, {"stat": "element_bonus", "kind": "add", "value": 20, "type": "fire"}])["total"] == 252.0)
	# THE PRODUCT (Boss 2026-12-09): with the same 6 "points" of +10 each, 2 / 2 / 2 beats piling into one pair
	var t := {"def": 100, "damage_reduction": 20, "element_resist": {"fire": 20}}
	var spread := float(_resolve(fire, [{"stat": "damage_bonus", "kind": "add", "value": 20}, {"stat": "element_bonus", "kind": "add", "value": 20, "type": "fire"}], t, RULES, 1, {"pen": 120})["total"])
	var pile_a := float(_resolve(fire, [], t, RULES, 1, {"pen": 160})["total"])
	var pile_b := float(_resolve(fire, [{"stat": "damage_bonus", "kind": "add", "value": 60}], t, RULES, 1, {"pen": 100})["total"])
	var pile_c := float(_resolve(fire, [{"stat": "element_bonus", "kind": "add", "value": 60, "type": "fire"}], t, RULES, 1, {"pen": 100})["total"])
	ctx.check("A x B x C: a balanced spread (%.0f) beats every pile (A %.0f, B %.0f, C %.0f)" % [spread, pile_a, pile_b, pile_c], spread > pile_a and spread > pile_b and spread > pile_c)
	ctx.check("flat reduction above flat -> no negative flat", _resolve(_hit(1.0), flat, {"flat_reduction": 100})["total"] == 100.0)
	ctx.check("target def mods: (DEF + add) x mult", _resolve(_hit(1.0), [], {"def": 50, "mods": [{"stat": "def", "kind": "increased", "value": 1.0}]})["total"] == 20.0)


func _misc(ctx) -> void:
	ctx.check("'against boss' more applies only vs a boss", _resolve(_hit(2.0), [{"stat": "damage", "kind": "more", "value": 0.5, "against": ["boss"]}], {"tags": ["boss"]})["total"] == 300.0 and _resolve(_hit(2.0), [{"stat": "damage", "kind": "more", "value": 0.5, "against": ["boss"]}], {})["total"] == 200.0)
	ctx.check("min damage 1 when anything gets through", _resolve(_hit(0.001))["total"] == 1.0)
	var burn := {"ailments": [{"type": "burn", "chance": 100, "value": 0.4}]}
	var r := _resolve(_hit(2.0, {"neutral": 1.0}, ["attack"], [], burn))
	ctx.check("ailment magnitude = value x final hit (0.4 x 200 = 80)", r["ailments"].size() == 1 and r["ailments"][0]["type"] == "burn" and _near(r["ailments"][0]["magnitude"], 80.0))
	var zero := {"ailments": [{"type": "burn", "chance": 0, "value": 0.4}]}
	ctx.check("ailment chance 0 never applies", _resolve(_hit(2.0, {"neutral": 1.0}, ["attack"], [], zero))["ailments"].is_empty())
	ctx.check("status_chance adds (0 + 100)", _resolve(_hit(2.0, {"neutral": 1.0}, ["attack"], [], zero), [{"stat": "status_chance", "kind": "add", "value": 100}])["ailments"].size() == 1)
	ctx.check("status_resist (all) subtracts: 100 - 100 = never", _resolve(_hit(2.0, {"neutral": 1.0}, ["attack"], [], burn), [], {"status_resist": {"all": 100}})["ailments"].is_empty())
	ctx.check("status_resist per ailment: burn 100 blocks burn only", _resolve(_hit(2.0, {"neutral": 1.0}, ["attack"], [], burn), [], {"status_resist": {"burn": 100}})["ailments"].is_empty()
		and _resolve(_hit(2.0, {"neutral": 1.0}, ["attack"], [], {"ailments": [{"type": "chill", "chance": 100, "value": 0.1}]}), [], {"status_resist": {"burn": 100}})["ailments"].size() == 1)
	ctx.check("status_resist target mods (one ailment)", _near(Damage.ailment_chance({"type": "burn", "chance": 60}, {"status_chance": 10}, {"mods": [{"stat": "status_resist", "kind": "add", "value": 30, "ailment": "burn"}]}), 40.0))
	ctx.check("ailment immunity = 0 whatever the chance", _resolve(_hit(2.0, {"neutral": 1.0}, ["attack"], [], burn), [{"stat": "status_chance", "kind": "add", "value": 500}], {"immune": ["burn"]})["ailments"].is_empty())
	ctx.check("no ailment on an immune (0 damage) hit", _resolve(_hit(2.0, {"fire": 1.0}, ["attack"], [], burn), [], {"immune": ["fire"]})["ailments"].is_empty())
	r = _resolve(_hit(1.0, {"neutral": 1.0}, ["attack", "fire"]), [{"stat": "convert", "to": "frost", "value": 1.0}])
	ctx.check("authored element tags on a hit are ignored; result tags follow conversion", r["tags"].has("frost") and r["tags"].has("attack") and not r["tags"].has("fire"))
	r = _resolve(_hit(1.0), [], {"def": 50, "mdef": 999})
	ctx.check("result reports the set and the pairs", r["set"] == "physical" and _near(r["pairs"]["a"], 0.5) and _near(r["pairs"]["b"], 1.0))
