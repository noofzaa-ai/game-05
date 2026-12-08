extends RefCounted
## Live gear -> damage v2 blocks for the build system in real fights (logic/build/live_fight.gd). Numbers:
## data/build/live_bridge.json (placeholders). Item slots v2 (Boss 2026-12-08): the jewellery beat lines arrive as real
## stats (PEN, CRIRATE, CRIDMG, ELEMENT_PEN; logic/beat_lines.gd) and the weapon cards as CARD_* channels
## (logic/boss_cards.gd); PEN is ONE stat for physical and magic hits.
## Pure rules: no nodes, no client, no GameState.

const Tables := preload("res://logic/build/stat_tables.gd")
const PATH := "res://data/build/live_bridge.json"

static var _rules: Dictionary = {}


static func rules() -> Dictionary:
	if _rules.is_empty():
		var parsed = JSON.parse_string(FileAccess.get_file_as_string(PATH))
		_rules = parsed if parsed is Dictionary else {"hero": {}, "monster": {}}
	return _rules


## The hero's v2 sheet (damage.gd attacker + defender stats) from gear totals `gear` (logic/stats.gd) holding `weapon`.
## atk / matk = ATK x atk_per_ATK x (1 + CARD_ATK_PCT %) (matk only on a focus weapon); pen = pen_base (every hero) +
## the jewellery PEN lines + CARD_PEN (one pierce stat for both sets); crit_rate = CRIRATE - 5 (the base is in rules),
## crit_damage = CRIDMG - 150; element_pen = ELEMENT_PEN + CARD_ELEMENT_PEN on every element.
static func hero_sheet(gear: Dictionary, _card: Dictionary, weapon: String) -> Dictionary:
	var h: Dictionary = rules()["hero"]
	var atk := float(gear.get("ATK", 10.0)) * float(h.get("atk_per_ATK", 1.0)) * (1.0 + float(gear.get("CARD_ATK_PCT", 0.0)) / 100.0)
	var focus := weapon == "magic" or weapon == "tome"
	var def := float(gear.get("DEF", 0.0)) * float(h.get("def_per_DEF", 0.2))
	return {"atk": atk, "matk": atk if focus else 0.0,
		"pen": float(h.get("pen_base", 60)) + float(gear.get("PEN", 0.0)) + float(gear.get("CARD_PEN", 0.0)),
		"crit_rate": maxf(0.0, float(gear.get("CRIRATE", 5.0)) - 5.0),
		"crit_damage": maxf(0.0, float(gear.get("CRIDMG", 150.0)) - 150.0), "status_chance": float(gear.get("EFFECT_ACC", 0.0)),
		"element_pen": float(gear.get("ELEMENT_PEN", 0.0)) + float(gear.get("CARD_ELEMENT_PEN", 0.0)),
		"def": def, "mdef": def, "max_hp": 0.0}


## The monster_defense.json id for live enemy type `enemy_type` (itself, else its family prefix, else the fallback).
static func monster_id(table: Dictionary, enemy_type: String) -> String:
	var mons: Dictionary = table.get("monsters", {})
	if mons.has(enemy_type):
		return enemy_type
	var family := enemy_type.split("_")[0]
	if mons.has(family):
		return family
	return str(rules()["monster"].get("fallback", "goblin"))


static func monster_profile(table: Dictionary, id: String, types: Array) -> Dictionary:
	return Tables.profile(table, id, types)


## A monster's v2 base attack from its live ATK.
static func monster_atk(old_atk: float) -> float:
	return old_atk * float(rules()["monster"].get("atk_per_ATK", 0.55))


static func monster_is_magic(enemy_type: String) -> bool:
	for word in rules()["monster"].get("magic_ids", []):
		if enemy_type.contains(str(word)):
			return true
	return false
