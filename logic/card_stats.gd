extends RefCounted
## A card's FINAL fight stats with where each number comes from (Boss 2026-12-11: the character screen's Stats tab).
## Builds the hero exactly like a real fight does (logic/game_sim.gd _attach_build + _refresh_run_stats ->
## logic/build/live_fight.gd add_hero / refresh_gear -> logic/build/sim/sim_fight.gd _make_hero) and reads its stats
## through the same functions the hits use (logic/build/damage.gd attack_stats), so the totals ARE what the fight uses:
##   gear      logic/stats.gd stages: rule-book base, every worn piece (main incl. the jewellery beat line, substats,
##             wear), set bonuses, boss sets / relics, weapon cards (logic/boss_cards.gd), camp skills, default stats;
##   fighter   tree max_hp mods (HP), the class signature / solo stat_mods (logic/class_passives.gd);
##   v2 sheet  logic/build/stat_bridge.gd hero_sheet (PEN base, CRIRATE - 5, CRIDMG - 150, ATK x card %);
##   build     the compiled tree mods + attribute mods (sim_content compile_hero) of the build the fight uses
##             (CardBuild.fight_build: the saved build, else the starter skills).
## A mod is in the TOTAL when it applies to every hit of this hero (no tags / states / target conditions beyond the held
## weapon's kit, the way damage.gd matches it); the rest is listed as `situational` (not in the total).
## Returns {ok, error, class, level, weapon, alone, stats: {id: {total, unit: "flat"|"pct", sources: [src],
##   situational: [src]}}, crit_cap}. src = {kind, value, ...ids}; the client turns kinds and ids into words.
##   kinds: base, item {slot, item_id}, set, boss_set, card {card}, camp {skill}, class {name}, tree, node {node},
##          attr {attr, points}, share, skill {skill} (situational: tags / while / against of a node mod).
## Stat ids: header hp, atk, matk, def, mdef; A pen, crit_rate, crit_damage; B damage_bonus, flat_damage; C element_<el>.
## Pure rules: no nodes, no client, no GameState.

const CardBuild := preload("res://logic/build/card_build.gd")
const CardProgress := preload("res://logic/card_progress.gd")
const CardDeck := preload("res://logic/card_deck.gd")
const Bridge := preload("res://logic/build/stat_bridge.gd")
const Damage := preload("res://logic/build/damage.gd")
const Mods := preload("res://logic/build/modifiers.gd")
const PassiveTree := preload("res://logic/build/tree.gd")
const BossLoot := preload("res://logic/boss_loot.gd")
const BossCards := preload("res://logic/boss_cards.gd")
const ClassPassives := preload("res://logic/class_passives.gd")
const Fighter := preload("res://logic/fighter.gd")
const CombatDataLoader := preload("res://logic/combat_data_loader.gd")

const HEADER: Array[String] = ["hp", "atk", "matk", "def", "mdef"]
const GROUP_A: Array[String] = ["pen", "crit_rate", "crit_damage"]
const GROUP_B: Array[String] = ["damage_bonus", "flat_damage"]
const PCT_STATS: Array[String] = ["crit_rate", "crit_damage", "damage_bonus"]
## v2 attacker stats a tree / rune mod adds to (kind add), shown in groups A / B / C.
const ADD_STATS: Array[String] = ["pen", "crit_rate", "crit_damage", "damage_bonus", "flat_damage", "element_bonus"]

static var _combat = null


static func combat():
	if _combat == null:
		_combat = CombatDataLoader.load_default()
	return _combat


## The element ids of group C in data order (data/build/rules.json damage.types).
static func elements() -> Array:
	return Damage.types_of(CardBuild.content().data.damage_rules())


## Group C stat ids.
static func group_c() -> Array:
	return elements().map(func(el): return "element_" + str(el))


## Does class card `class_id` fight alone (a squad of one, logic/class_passives.gd fights_alone; the hub has no party)?
static func alone_in_deck(deck: Dictionary, class_id: String) -> bool:
	var squad: Array = deck.get("squad", [])
	return squad.size() == 1 and str(squad[0]) == class_id


## The card's stats (see the header). `alone`: -1 = from the deck's squad, 0 / 1 = force.
static func of(profile, rules, camp, class_id: String, alone: int = -1) -> Dictionary:
	var out := {"ok": false, "error": "", "class": class_id, "stats": {}}
	if profile == null or rules == null or not profile.card_deck.get("cards", {}).has(class_id):
		out["error"] = "no_card"
		return out
	var worn_set = profile.loadout_of(class_id)
	if worn_set == null:
		out["error"] = "no_card"
		return out
	var deck: Dictionary = profile.card_deck
	var level := CardProgress.level_of(deck, class_id)
	var weapon := CardBuild.weapon_of(profile, class_id)
	var is_alone := alone_in_deck(deck, class_id) if alone < 0 else alone == 1
	out["level"] = level
	out["weapon"] = weapon
	out["alone"] = is_alone
	# ---- gear (old-model stats, logic/stats.gd + run.gd camp skills + combat default stats), with sources
	var g := gear_stages(rules, camp, profile, worn_set.items())
	var gear: Dictionary = g["totals"]
	var src: Dictionary = g["src"]
	# ---- the build the fight compiles
	var b := CardBuild.fight_build(deck, class_id, level, weapon)
	var lf = load("res://logic/build/live_fight.gd").new()
	var comp: Dictionary = lf.C.compile_hero(CardBuild.spec(b, class_id, level, weapon), 0)
	if not bool(comp.get("ok", false)):
		out["error"] = "build_does_not_compile"
		out["errors"] = comp.get("errors", [])
		return out
	comp["sheet"] = Bridge.hero_sheet(gear, lf.C.data.cards.get(str(comp["card"]), {}), weapon)
	var h: Dictionary = lf._make_hero(0, comp)
	h["fid"] = 1
	lf.hero_ids.append(1)
	lf.heroes.append(h)
	# ---- the fighter's stats after the build and the class passives (GameSim._refresh_run_stats), then the sheet follows
	var fs: Dictionary = gear.duplicate()
	var hp_gear := float(fs.get("HP", 0.0))
	fs["HP"] = Mods.apply(hp_gear, h["mods"], "max_hp")
	var tree_hp := float(fs["HP"]) - hp_gear
	var fighter := Fighter.new()
	fighter.stats = fs
	var effects: Array = []
	for effect in CardDeck.class_data(class_id).get("signature", []):
		effects.append({"src": "signature", "effect": effect})
	if is_alone:
		for effect in CardDeck.class_data(class_id).get("solo", []):
			effects.append({"src": "solo", "effect": effect})
	fighter.class_state = {"class": class_id, "effects": effects}
	var before_class: Dictionary = fs.duplicate()
	ClassPassives.apply_stats(fighter)
	var class_src := {}  ## old stat -> [src]
	for stat in fighter.stats:
		var d := float(fighter.stats[stat]) - float(before_class.get(stat, 0.0))
		if absf(d) > 0.000001:
			var names: Array = []
			for e in effects:
				if str(e["effect"].get("type", "")) == "stat_mod" and str(e["effect"].get("stat", "")) == str(stat):
					names.append(str(e["effect"].get("name", "")))
			class_src[stat] = [{"kind": "class", "name": ", ".join(names), "solo": is_alone, "value": d}]
	lf.refresh_gear(1, fighter.stats)
	var sheet: Dictionary = h["sheet"]
	var drules: Dictionary = lf.drules
	var kit: Array = h["kit"]
	var st: Dictionary = Damage.attack_stats(h["atk"], h["atk"]["mods"], kit, [], drules, Damage.types_of(drules))
	var tree := tree_sources(lf.C, b, comp, kit)
	var stats := {}
	var bridge: Dictionary = Bridge.rules()["hero"]
	var per_atk := float(bridge.get("atk_per_ATK", 1.0))
	var per_def := float(bridge.get("def_per_DEF", 0.2))
	# header
	var hp_src: Array = _list(src, "HP")
	if absf(tree_hp) > 0.000001:
		hp_src.append({"kind": "tree", "value": tree_hp})
	hp_src.append_array(class_src.get("HP", []))
	stats["hp"] = _entry(float(fighter.stats["HP"]), "flat", hp_src, [])
	var focus: bool = h["focus"]
	for which in ["atk", "matk"]:
		var s_list: Array = []
		if which == "atk" or focus:
			s_list = _scaled(_list(src, "ATK"), per_atk)
			for c in class_src.get("ATK", []):
				s_list.append(_with_value(c, float(c["value"]) * per_atk))
			var card_pct := float(sheet[which]) - float(fighter.stats.get("ATK", 0.0)) * per_atk
			if absf(card_pct) > 0.000001:
				s_list.append({"kind": "card_pct", "value": card_pct, "cards": _cards_of(worn_set.items(), "attack_pct")})
		var applied := Mods.apply(float(sheet[which]), h["atk"]["mods"], which, kit)
		if absf(applied - float(sheet[which])) > 0.000001:
			s_list.append({"kind": "tree", "value": applied - float(sheet[which])})
		if absf(float(st[which]) - applied) > 0.000001:
			s_list.append({"kind": "share", "value": float(st[which]) - applied})
		stats[which] = _entry(float(st[which]), "flat", s_list, [])
	for which in ["def", "mdef"]:
		var d_list := _scaled(_list(src, "DEF"), per_def)
		for c in class_src.get("DEF", []):
			d_list.append(_with_value(c, float(c["value"]) * per_def))
		var total := Mods.apply(float(sheet[which]), h["mods"], which, [])
		if absf(total - float(sheet[which])) > 0.000001:
			d_list.append({"kind": "tree", "value": total - float(sheet[which])})
		stats[which] = _entry(total, "flat", d_list, [])
	# A: PEN = pen_base + jewellery PEN + card PEN (+ Unwavering Brush crit -> PEN) + tree
	var pen_src: Array = [{"kind": "base", "value": float(bridge.get("pen_base", 60))}]
	pen_src.append_array(_list(src, "PEN"))
	pen_src.append_array(_list(src, "CARD_PEN"))
	var pen_extra := float(h["atk"]["pen"]) - float(sheet["pen"])
	if absf(pen_extra) > 0.000001:
		pen_src.append({"kind": "node", "node": str(h["flags"].get("_node_crit_to_pen", "")), "value": pen_extra})
	pen_src.append_array(tree["add"].get("pen", []))
	stats["pen"] = _entry(float(st["pen"]), "flat", pen_src, tree["situational"].get("pen", []))
	# crit rate shown = rules base + sheet crit_rate (CRIRATE - 5) + tree; crit damage = 150 + (CRIDMG - 150) + tree
	for pair in [["crit_rate", "CRIRATE", float(drules.get("base_crit_rate", 5.0))], ["crit_damage", "CRIDMG", 0.0]]:
		var id: String = pair[0]
		var total := float(st[id]) + float(pair[2])
		var gear_src: Array = _list(src, pair[1]).filter(func(x): return str(x["kind"]) != "base")
		var listed := 0.0
		for x in gear_src:
			listed += float(x["value"])
		for x in class_src.get(pair[1], []):
			gear_src.append(x)
			listed += float(x["value"])
		var adds: Array = tree["add"].get(id, [])
		for x in adds:
			listed += float(x["value"])
		var list: Array = [{"kind": "base", "value": total - listed}]  # = rules base (5 % / 150 %) while the gear stat is not under its base
		list.append_array(gear_src)
		list.append_array(adds)
		var sit: Array = (tree["situational"].get(id, []) as Array).duplicate()
		sit.append_array(skill_sources(h, id))
		stats[id] = _entry(total, "pct", list, sit)
	# B
	for id in GROUP_B:
		var list: Array = []
		if absf(float(sheet.get(id, 0.0))) > 0.000001:
			list.append({"kind": "base", "value": float(sheet.get(id, 0.0))})
		list.append_array(tree["add"].get(id, []))
		stats[id] = _entry(float(st[id]), "pct" if id == "damage_bonus" else "flat", list, tree["situational"].get(id, []))
	# C: element damage per element (tree element nodes with the player's pick)
	for el in elements():
		var list: Array = (tree["add"].get("element_bonus", []) as Array).filter(func(x): return str(x.get("type", "")) == str(el))
		var sit: Array = (tree["situational"].get("element_bonus", []) as Array).filter(func(x): return str(x.get("type", "")) == str(el))
		sit.append_array(skill_sources(h, "element_bonus").filter(func(x): return str(x.get("type", "")) == str(el)))
		stats["element_" + str(el)] = _entry(float(st["element_bonus"].get(el, 0.0)), "pct", list, sit)
	out["stats"] = stats
	out["crit_cap"] = float(drules.get("crit_rate_max", 100.0))
	out["ok"] = true
	return out


## Old-model stat totals of `worn` (logic/stats.gd totals + run.gd camp skills + combat default stats) and, per stat,
## the sources: base, item, set, boss_set, card, camp.
static func gear_stages(rules, camp, profile, worn: Array) -> Dictionary:
	var totals := {}
	var src := {}
	for stat in rules.stat_ids:
		totals[stat] = float(rules.stat_base[stat])
		_add(src, stat, {"kind": "base", "value": float(rules.stat_base[stat])})
	for stat in rules.beat_stats:
		if not totals.has(stat):
			totals[stat] = 0.0
	var worn_ids: Array = []
	for item in worn:
		if item.destroyed:
			continue
		worn_ids.append(item.item_id)
		var from_item: Dictionary = item.stat_totals(rules)
		for stat in from_item:
			totals[stat] = float(totals.get(stat, 0.0)) + float(from_item[stat])
			_add(src, stat, {"kind": "item", "slot": str(item.slot), "item_id": str(item.item_id), "id": str(item.id), "value": float(from_item[stat])})
	var from_sets: Dictionary = rules.catalog.set_bonus(worn_ids)
	for stat in from_sets:
		if totals.has(stat):
			totals[stat] = float(totals[stat]) + float(from_sets[stat])
			_add(src, stat, {"kind": "set", "value": float(from_sets[stat])})
	var before: Dictionary = totals.duplicate()
	BossLoot.apply_stats(rules, worn, totals)
	_diff(src, before, totals, {"kind": "boss_set"})
	before = totals.duplicate()
	BossCards.apply_stats(worn, totals)
	# weapon cards: an additive channel gets one line per card; HP / DEF % are split over the cards by their share
	var pct_total := {}
	for item in worn:
		var cards: Array = BossCards.cards_of(item) if not item.destroyed and item.slot == "weapon" else []
		for id in cards:
			var e: Dictionary = BossCards.entries_all()[id]["effect"]
			var key: String = BossCards.CHANNEL[str(e["stat"])]
			if key == "CARD_HP_PCT" or key == "CARD_DEF_PCT":
				pct_total[key] = float(pct_total.get(key, 0.0)) + float(e["value"])
			else:
				_add(src, key, {"kind": "card", "card": str(id), "value": float(e["value"])})
	for item in worn:
		var cards: Array = BossCards.cards_of(item) if not item.destroyed and item.slot == "weapon" else []
		for id in cards:
			var e: Dictionary = BossCards.entries_all()[id]["effect"]
			var key: String = BossCards.CHANNEL[str(e["stat"])]
			var stat := "HP" if key == "CARD_HP_PCT" else ("DEF" if key == "CARD_DEF_PCT" else "")
			if stat != "" and float(pct_total[key]) != 0.0:
				var d := float(totals[stat]) - float(before[stat])
				_add(src, stat, {"kind": "card", "card": str(id), "value": d * float(e["value"]) / float(pct_total[key])})
	for skill in camp.skills if camp != null else []:
		if profile.camp_level >= int(skill["camp_level"]):
			for stat in skill["stats"]:
				totals[stat] = float(totals.get(stat, 0.0)) + float(skill["stats"][stat])
				_add(src, stat, {"kind": "camp", "skill": str(skill.get("id", "")), "value": float(skill["stats"][stat])})
	var full: Dictionary = combat().full_stats(totals)
	return {"totals": full, "src": src}


## Tree node + attribute mods of the build, split per v2 stat into `add` (in the total: applies to every hit of a hero
## holding `kit`) and `situational` (needs hit tags, a hero state or a target state). Each src names its node.
static func tree_sources(content, b: Dictionary, comp: Dictionary, kit: Array) -> Dictionary:
	var add := {}
	var sit := {}
	var ids: Array = (b.get("nodes", []) as Array).map(func(i): return str(i))
	ids.sort()
	var picks := CardBuild.elements_of(b)
	for id in ids:
		for m in PassiveTree.mods_of(content.data, [id], picks):
			_sort_mod(add, sit, m, {"kind": "node", "node": id}, kit)
	var attrs: Dictionary = comp.get("attrs", {})
	for a in ["weight", "wit", "flick", "heart"]:
		if int(attrs.get(a, 0)) <= 0:
			continue
		for m in content.attribute_mods({a: attrs[a]}):
			_sort_mod(add, sit, m, {"kind": "attr", "attr": a, "points": int(attrs[a])}, kit)
	return {"add": add, "situational": sit}


## Skill-local crit / element lines of the compiled skills (runes: crit_rate, crit_damage, Bleach element damage): they
## count only on that skill's hits (situational).
static func skill_sources(h: Dictionary, stat: String) -> Array:
	var out: Array = []
	for k in h["skills"]:
		for m in k["static_mods"]:
			if str(m.get("stat", "")) == stat and str(m.get("kind", "")) == "add":
				var x := {"kind": "skill", "skill": str(k["id"]), "value": float(m["value"])}
				if m.has("type"):
					x["type"] = str(m["type"])
				if m.has("against"):
					x["against"] = m["against"]
				out.append(x)
	return out


static func _sort_mod(add: Dictionary, sit: Dictionary, m: Dictionary, base: Dictionary, kit: Array) -> void:
	var stat := str(m.get("stat", ""))
	if not ADD_STATS.has(stat) or str(m.get("kind", "")) != "add":
		return
	var x: Dictionary = base.duplicate()
	x["value"] = float(m.get("value", 0.0))
	if m.has("type"):
		x["type"] = str(m["type"])
	if Mods.matches(m, kit, []):
		_add(add, stat, x)
	else:
		for key in ["tags", "while", "against", "kit"]:
			if m.has(key):
				x[key] = (m[key] as Array).duplicate()
		_add(sit, stat, x)


static func _entry(total: float, unit: String, sources: Array, situational: Array) -> Dictionary:
	return {"total": total, "unit": unit, "sources": sources.filter(func(x): return absf(float(x["value"])) > 0.000001),
		"situational": situational}


static func _add(src: Dictionary, stat: String, x: Dictionary) -> void:
	if not src.has(stat):
		src[stat] = []
	src[stat].append(x)


static func _diff(src: Dictionary, before: Dictionary, after: Dictionary, x: Dictionary) -> void:
	for stat in after:
		var d := float(after[stat]) - float(before.get(stat, 0.0))
		if absf(d) > 0.000001:
			_add(src, stat, _with_value(x, d))


static func _list(src: Dictionary, stat: String) -> Array:
	return (src.get(stat, []) as Array).duplicate(true)


static func _scaled(list: Array, k: float) -> Array:
	return list.map(func(x): return _with_value(x, float(x["value"]) * k))


static func _with_value(x: Dictionary, v: float) -> Dictionary:
	var y := x.duplicate()
	y["value"] = v
	return y


static func _cards_of(worn: Array, stat: String) -> Array:
	var out: Array = []
	for item in worn:
		if item.destroyed or item.slot != "weapon":
			continue
		for id in BossCards.cards_of(item):
			if str(BossCards.entries_all()[id]["effect"]["stat"]) == stat:
				out.append(str(id))
	return out
