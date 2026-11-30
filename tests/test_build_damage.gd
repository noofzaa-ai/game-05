extends RefCounted
## Build system typed damage pipeline (logic/build/damage.gd, docs/adr/0002-build-system.md): base, increased vs more,
## tag matching, conversion (forward, any, over-100%), gain-as-extra, crit, defense, resist/penetration caps, immunity,
## damage-taken cap, "against" mods, ailment magnitude, min damage and the fixed RNG draw count.
const Damage := preload("res://logic/build/damage.gd")
const Mods := preload("res://logic/build/modifiers.gd")

## Crit off unless a test adds chance; constants as data/build/rules.json.
const RULES := {"base_crit_chance": 0, "base_crit_damage": 150, "crit_chance_max": 100, "defense_constant": 100,
	"resist_max": 75, "resist_min": -50, "max_taken_reduction": 0.75, "min_damage": 1}


func run(ctx) -> void:
	_modifiers(ctx)
	_base_and_scaling(ctx)
	_conversion(ctx)
	_crit(ctx)
	_mitigation(ctx)
	_misc(ctx)


func _hit(power: float, split: Dictionary, tags: Array = [], mods: Array = [], extra: Dictionary = {}) -> Dictionary:
	var h := {"power": power, "split": split, "tags": tags, "mods": mods}
	h.merge(extra)
	return h


func _resolve(hit: Dictionary, mods: Array = [], target: Dictionary = {}, rules: Dictionary = RULES, seed: int = 1) -> Dictionary:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed
	return Damage.resolve(hit, {"atk": 100.0, "mods": mods}, target, rules, rng)


func _near(a: float, b: float) -> bool:
	return absf(a - b) < 0.001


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
	ctx.check("base: ATK 100 x power 2 = 200", _resolve(_hit(2.0, {"physical": 1.0}))["total"] == 200.0)
	ctx.check("defense: DEF 100 halves physical", _resolve(_hit(2.0, {"physical": 1.0}), [], {"defense": 100})["total"] == 100.0)
	var inc := [{"stat": "damage", "kind": "increased", "value": 0.2}, {"stat": "damage", "kind": "increased", "value": 0.3}]
	var more := [{"stat": "damage", "kind": "more", "value": 0.5}, {"stat": "damage", "kind": "more", "value": -0.2}]
	ctx.check("increased is additive: +20% +30% = x1.5 (300)", _resolve(_hit(2.0, {"physical": 1.0}), inc)["total"] == 300.0)
	ctx.check("more is multiplicative: x1.5 x0.8 = x1.2 (240)", _resolve(_hit(2.0, {"physical": 1.0}), more)["total"] == 240.0)
	ctx.check("increased x more: 200 x 1.5 x 1.2 = 360", _resolve(_hit(2.0, {"physical": 1.0}), inc + more)["total"] == 360.0)
	var spell_only := [{"stat": "damage", "kind": "increased", "value": 1.0, "tags": ["spell"]}]
	ctx.check("a spell mod does not scale an attack", _resolve(_hit(2.0, {"physical": 1.0}, ["attack"]), spell_only)["total"] == 200.0)
	ctx.check("a spell mod scales a spell", _resolve(_hit(2.0, {"physical": 1.0}, ["spell"]), spell_only)["total"] == 400.0)
	ctx.check("skill-local mods (hit.mods) stack with build mods", _resolve(_hit(2.0, {"physical": 1.0}, ["spell"], more), spell_only)["total"] == 480.0)
	var split := _resolve(_hit(2.0, {"physical": 0.5, "storm": 0.5}), [{"stat": "damage", "kind": "increased", "value": 1.0, "tags": ["storm"]}])
	ctx.check("split damage: a storm mod scales only the storm half (100 + 200)", split["total"] == 300.0 and _near(split["by_type"]["storm"], 200.0) and _near(split["by_type"]["physical"], 100.0))


func _conversion(ctx) -> void:
	var half := [{"stat": "convert", "from": "physical", "to": "fire", "value": 0.5}]
	var r := _resolve(_hit(1.0, {"physical": 1.0}), half)
	ctx.check("convert 50% physical -> fire: 50 / 50", _near(r["by_type"]["physical"], 50.0) and _near(r["by_type"]["fire"], 50.0))
	r = _resolve(_hit(1.0, {"physical": 1.0}), half + [{"stat": "damage", "kind": "increased", "value": 1.0, "tags": ["fire"]}])
	ctx.check("a fire mod scales the converted fire only (50 + 100)", r["total"] == 150.0)
	r = _resolve(_hit(1.0, {"physical": 1.0}), half + [{"stat": "damage", "kind": "increased", "value": 1.0, "tags": ["physical"]}])
	ctx.check("a physical mod still scales converted fire (it was physical): 100 + 100", r["total"] == 200.0)
	ctx.check("converted damage is mitigated by its NEW type (fire ignores DEF)", _resolve(_hit(1.0, {"physical": 1.0}), [{"stat": "convert", "from": "physical", "to": "fire", "value": 1.0}], {"defense": 900})["total"] == 100.0)
	r = _resolve(_hit(1.0, {"physical": 1.0}), [{"stat": "convert", "from": "physical", "to": "fire", "value": 0.8}, {"stat": "convert", "from": "physical", "to": "frost", "value": 0.8}])
	ctx.check("conversion over 100% is scaled down: 160% -> 50 fire / 50 frost / 0 physical", _near(r["by_type"]["fire"], 50.0) and _near(r["by_type"]["frost"], 50.0) and _near(r["by_type"]["physical"], 0.0))
	r = _resolve(_hit(1.0, {"physical": 1.0}), [{"stat": "convert", "from": "physical", "to": "fire", "value": 1.0}, {"stat": "convert", "from": "fire", "to": "storm", "value": 0.5}])
	ctx.check("conversion chains forward: physical -> fire -> storm 50 / 50", _near(r["by_type"]["fire"], 50.0) and _near(r["by_type"]["storm"], 50.0))
	r = _resolve(_hit(1.0, {"fire": 1.0}), [{"stat": "convert", "from": "fire", "to": "physical", "value": 1.0}])
	ctx.check("backward conversion is ignored (no loops)", _near(r["by_type"]["fire"], 100.0))
	r = _resolve(_hit(1.0, {"physical": 0.5, "storm": 0.5}), [{"stat": "convert", "to": "fire", "value": 1.0}])
	ctx.check("element rune 'convert to fire' (no from) takes every other type: 100 fire", _near(r["by_type"]["fire"], 100.0) and r["total"] == 100.0)
	r = _resolve(_hit(1.0, {"physical": 0.5, "storm": 0.5}), [{"stat": "convert", "to": "fire", "value": 1.0}, {"stat": "damage", "kind": "increased", "value": 1.0, "tags": ["storm"]}])
	ctx.check("a storm mod still scales the storm half that became fire (50 + 100)", r["total"] == 150.0)
	r = _resolve(_hit(1.0, {"fire": 1.0}), [{"stat": "gain_as", "from": "fire", "to": "frost", "value": 0.25}])
	ctx.check("gain as extra: 100 fire + 25 frost", _near(r["by_type"]["fire"], 100.0) and _near(r["by_type"]["frost"], 25.0))
	r = _resolve(_hit(1.0, {"fire": 1.0}), [{"stat": "gain_as", "from": "fire", "to": "frost", "value": 0.25}, {"stat": "damage", "kind": "increased", "value": 1.0, "tags": ["fire"]}])
	ctx.check("the extra frost is scaled by fire mods too (it came from fire): 200 + 50", r["total"] == 250.0)
	r = _resolve(_hit(1.0, {"fire": 1.0}), [{"stat": "gain_as", "from": "fire", "to": "frost", "value": 0.25}, {"stat": "gain_as", "from": "frost", "to": "storm", "value": 1.0}])
	ctx.check("extras never feed other extras (no frost base -> no storm)", _near(r["by_type"]["storm"], 0.0))


func _crit(ctx) -> void:
	var always := [{"stat": "crit_chance", "kind": "add", "value": 100}]
	var r := _resolve(_hit(1.0, {"physical": 1.0}), always)
	ctx.check("crit: x1.5 by default", r["crit"] and r["total"] == 150.0)
	r = _resolve(_hit(1.0, {"physical": 1.0}), always + [{"stat": "crit_damage", "kind": "add", "value": 50}])
	ctx.check("crit damage +50 -> x2.0", r["total"] == 200.0)
	r = _resolve(_hit(1.0, {"physical": 1.0}), always + [{"stat": "crit_damage", "kind": "add", "value": -200}])
	ctx.check("crit multiplier never below x1", r["total"] == 100.0)
	r = _resolve(_hit(1.0, {"physical": 1.0}, [], [], {"cannot_crit": true}), always)
	ctx.check("cannot_crit: chance 0, no crit", not r["crit"] and r["crit_chance"] == 0.0)
	ctx.check("crit chance capped at crit_chance_max", _resolve(_hit(1.0, {"physical": 1.0}), [{"stat": "crit_chance", "kind": "add", "value": 500}])["crit_chance"] == 100.0)
	ctx.check("crit chance from tagged mods: only for matching hits", _resolve(_hit(1.0, {"physical": 1.0}, ["attack"]), [{"stat": "crit_chance", "kind": "add", "value": 50, "tags": ["spell"]}])["crit_chance"] == 0.0)
	# the RNG stream does not depend on the build: one draw for the crit even when it cannot crit
	var a := RandomNumberGenerator.new()
	var b := RandomNumberGenerator.new()
	a.seed = 77
	b.seed = 77
	Damage.resolve(_hit(1.0, {"physical": 1.0}, [], [], {"cannot_crit": true}), {"atk": 100.0, "mods": []}, {}, RULES, a)
	Damage.resolve(_hit(1.0, {"physical": 1.0}), {"atk": 100.0, "mods": always}, {}, RULES, b)
	ctx.check("crit roll always drawn (cannot_crit and always-crit leave the same RNG state)", a.randf() == b.randf())
	# 50% chance over 1000 seeded hits lands near half
	var rng := RandomNumberGenerator.new()
	rng.seed = 2026
	var crits := 0
	for i in 1000:
		if Damage.resolve(_hit(1.0, {"physical": 1.0}), {"atk": 100.0, "mods": [{"stat": "crit_chance", "kind": "add", "value": 50}]}, {}, RULES, rng)["crit"]:
			crits += 1
	ctx.check("50%% crit chance gives ~50%% crits over 1000 hits (%d)" % crits, crits > 440 and crits < 560)


func _mitigation(ctx) -> void:
	var fire := _hit(1.0, {"fire": 1.0})
	ctx.check("resist 50 halves fire", _resolve(fire, [], {"resist": {"fire": 50}})["total"] == 50.0)
	ctx.check("resist capped at 75", _resolve(fire, [], {"resist": {"fire": 90}})["total"] == 25.0)
	ctx.check("resist mods on the target add to resist", _resolve(fire, [], {"resist": {"fire": 30}, "mods": [{"stat": "resist", "kind": "add", "value": 20, "type": "fire"}]})["total"] == 50.0)
	ctx.check("resist of another type does nothing", _resolve(fire, [], {"resist": {"frost": 75}})["total"] == 100.0)
	ctx.check("penetration 10 vs resist 50 -> 40", _resolve(fire, [{"stat": "penetration", "kind": "add", "value": 10, "type": "fire"}], {"resist": {"fire": 50}})["total"] == 60.0)
	ctx.check("penetration applies after the cap (90 -> 75 - 25 = 50)", _resolve(fire, [{"stat": "penetration", "kind": "add", "value": 25, "type": "fire"}], {"resist": {"fire": 90}})["total"] == 50.0)
	ctx.check("negative resist floors at -50 (x1.5)", _resolve(fire, [], {"resist": {"fire": -80}})["total"] == 150.0)
	ctx.check("penetration cannot push below -50", _resolve(fire, [{"stat": "penetration", "kind": "add", "value": 300, "type": "fire"}], {})["total"] == 150.0)
	var immune := _resolve(fire, [{"stat": "penetration", "kind": "add", "value": 300, "type": "fire"}], {"immune": ["fire"]})
	ctx.check("immunity: 0 damage, never pierced, no min-damage floor", immune["total"] == 0.0)
	ctx.check("immunity to one type leaves the other half", _resolve(_hit(1.0, {"physical": 0.5, "fire": 0.5}), [], {"immune": ["fire"]})["total"] == 50.0)
	ctx.check("physical ignores resist, elements ignore DEF", _resolve(_hit(1.0, {"physical": 0.5, "fire": 0.5}), [], {"defense": 100, "resist": {"physical": 75}})["total"] == 75.0)
	var big_dr := {"mods": [{"stat": "damage_taken", "kind": "increased", "value": -0.5}, {"stat": "damage_taken", "kind": "more", "value": -0.6}]}
	ctx.check("damage-taken reduction capped at 75% (x0.2 -> x0.25)", _resolve(_hit(2.0, {"physical": 1.0}), [], big_dr)["total"] == 50.0)
	ctx.check("damage taken +15% (shock-like)", _resolve(_hit(2.0, {"physical": 1.0}), [], {"mods": [{"stat": "damage_taken", "kind": "increased", "value": 0.15}]})["total"] == 230.0)
	ctx.check("tagged damage-taken: fire-only shield ignores physical", _resolve(_hit(2.0, {"physical": 1.0}), [], {"mods": [{"stat": "damage_taken", "kind": "more", "value": -0.5, "tags": ["fire"]}]})["total"] == 200.0)


func _misc(ctx) -> void:
	ctx.check("'against boss' more applies only vs a boss", _resolve(_hit(2.0, {"physical": 1.0}), [{"stat": "damage", "kind": "more", "value": 0.5, "against": ["boss"]}], {"tags": ["boss"]})["total"] == 300.0 and _resolve(_hit(2.0, {"physical": 1.0}), [{"stat": "damage", "kind": "more", "value": 0.5, "against": ["boss"]}], {})["total"] == 200.0)
	ctx.check("min damage 1 when anything gets through", _resolve(_hit(0.001, {"physical": 1.0}))["total"] == 1.0)
	var r := _resolve(_hit(2.0, {"physical": 1.0}, [], [], {"ailments": [{"type": "burn", "chance": 100, "value": 0.4}]}))
	ctx.check("ailment magnitude = value x final hit (0.4 x 200 = 80)", r["ailments"].size() == 1 and r["ailments"][0]["type"] == "burn" and _near(r["ailments"][0]["magnitude"], 80.0))
	ctx.check("ailment chance 0 never applies", _resolve(_hit(2.0, {"physical": 1.0}, [], [], {"ailments": [{"type": "burn", "chance": 0, "value": 0.4}]}))["ailments"].is_empty())
	ctx.check("ailment chance mods add (0 + 100)", _resolve(_hit(2.0, {"physical": 1.0}, [], [], {"ailments": [{"type": "burn", "chance": 0, "value": 0.4}]}), [{"stat": "ailment_chance", "kind": "add", "value": 100}])["ailments"].size() == 1)
	ctx.check("no ailment on an immune (0 damage) hit", _resolve(_hit(2.0, {"fire": 1.0}, [], [], {"ailments": [{"type": "burn", "chance": 100, "value": 0.4}]}), [], {"immune": ["fire"]})["ailments"].is_empty())
	r = _resolve(_hit(1.0, {"physical": 1.0}, ["attack", "fire"]), [{"stat": "convert", "to": "frost", "value": 1.0}])
	ctx.check("authored type tags on a hit are ignored; result tags follow conversion", r["tags"].has("frost") and r["tags"].has("attack") and not r["tags"].has("fire"))
