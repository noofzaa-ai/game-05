extends RefCounted
## Live gear (old stats) -> damage v2 blocks for the build system in real fights (logic/build/live_fight.gd). Numbers:
## data/build/live_bridge.json (placeholders; replaced by the item migration of stats_items_monsters.md 3).
## Pure rules: no nodes, no client, no GameState.

const Tables := preload("res://logic/build/stat_tables.gd")
const PATH := "res://data/build/live_bridge.json"

static var _rules: Dictionary = {}


static func rules() -> Dictionary:
	if _rules.is_empty():
		var parsed = JSON.parse_string(FileAccess.get_file_as_string(PATH))
		_rules = parsed if parsed is Dictionary else {"hero": {}, "monster": {}}
	return _rules


## The hero's v2 sheet (damage.gd attacker + defender stats) from old gear totals `gear` holding `weapon`.
static func hero_sheet(gear: Dictionary, _card: Dictionary, weapon: String) -> Dictionary:
	var h: Dictionary = rules()["hero"]
	var atk := float(gear.get("ATK", 10.0)) * float(h.get("atk_per_ATK", 1.0))
	var focus := weapon == "magic" or weapon == "tome"
	var def := float(gear.get("DEF", 0.0)) * float(h.get("def_per_DEF", 0.2))
	return {"atk": atk + float(gear.get("BOSS_CARD_ATK", 0.0)), "matk": (atk if focus else 0.0) + float(gear.get("BOSS_CARD_MATK", 0.0)), "pen": 0.0 if focus else float(h.get("pen_base", 40)),
		"mpen": float(h.get("pen_base", 40)) if focus else 0.0, "crit_rate": maxf(0.0, float(gear.get("CRIRATE", 5.0)) - 5.0),
		"crit_damage": maxf(0.0, float(gear.get("CRIDMG", 150.0)) - 150.0), "status_chance": float(gear.get("EFFECT_ACC", 0.0)),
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
