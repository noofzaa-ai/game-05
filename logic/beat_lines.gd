extends RefCounted
## Jewellery beat lines in the LIVE game (Boss 2026-12-08, item slots v2; docs/design/skill_system/item_slots_v1.md v2).
## Every jewellery piece (necklace, earring x2, bracelet x2, ring x2, back; data/items/rules.json beat_slots) carries
## EXACTLY ONE beat line: PEN, CRIRATE or CRIDMG (a ring may roll ELEMENT_PEN instead of PEN). Its value is FIXED by
## the piece's item level (catalog req_level, 1 for a starter piece) from the boss curve: no random range, no rarity,
## no enhancement or refine (logic/build/stat_tables.gd value_at with data/build/item_stats.json +
## data/build/monster_defense.json). Rarity still adds substats only. The line rides as the item's main stat (Item.main_stat
## = the beat stat, Item.beat_stat = the same id), so Stats.totals and every screen read it like any main.
## ELEMENT_PEN = data/build/item_stats.json element_pen main (+per_level), all elements.
## Pure rules: no nodes, no client, no GameState.

const Tables := preload("res://logic/build/stat_tables.gd")

## Live stat id -> item_stats.json stat id.
const BUILD_STAT := {"PEN": "pen", "CRIRATE": "crit_rate", "CRIDMG": "crit_damage", "ELEMENT_PEN": "element_pen"}

static var _items: Dictionary = {}


static func items() -> Dictionary:
	if _items.is_empty():
		var li := Tables.load_items()
		_items = li["items"] if (li["errors"] as Array).is_empty() else {}
	return _items


## The beat stats `slot` may roll (rules.beat_slots[slot]; [] = not a jewellery slot).
static func choices(rules, slot: String) -> Array:
	return (rules.beat_slots.get(slot, []) as Array).duplicate()


static func is_jewellery(rules, slot: String) -> bool:
	return rules.beat_slots.has(slot)


## The item level of `item` for its beat line: a boss piece (catalog "boss" = its zone) = that zone's gear level in
## data/build/item_stats.json bands (the level of the boss curve it is made for: Goblin 1, Pyramid 15, Orc 20, Grove 30);
## any other piece = its catalog req_level; a starter / level-1 drop instance is level 1.
static func item_level(rules, item) -> int:
	if item == null or str(item.id).begins_with("starter-"):
		return 1
	var entry: Dictionary = rules.catalog.entry(item.item_id)
	var zone := str(entry.get("boss", ""))
	if not zone.is_empty() and not items().is_empty():
		for b in items()["bands"]:
			if str(b.get("zone", "")) == zone:
				return int(b["gear_level"])
	return maxi(1, int(rules.catalog.req_level(item.item_id))) if not entry.is_empty() else 1


## The FIXED value of beat stat `stat` (live id) at item level `level`.
static func value(stat: String, level: float) -> float:
	var st := str(BUILD_STAT.get(stat, ""))
	if st.is_empty() or items().is_empty():
		return 0.0
	return Tables.value_at(items(), st, "main", level)


## Rolls the ONE beat line of a fresh jewellery `item` (one rng draw, uniform over the slot's choices).
static func roll(rules, item, rng: RandomNumberGenerator) -> void:
	var pick := choices(rules, item.slot)
	if pick.is_empty():
		return
	item.beat_stat = str(pick[rng.randi_range(0, pick.size() - 1)])
	item.main_stat = item.beat_stat


## Load repair (staging saves were wiped; Boss: dropping unknown / old lines is enough): a jewellery piece whose beat
## line is missing or not allowed gets one picked deterministically from its id (old STAMINA / EFFECT_ACC / ... mains go),
## and every substat the rule book no longer knows is dropped. A non-jewellery piece loses any beat_stat.
static func repair(rules, item) -> bool:
	var changed := false
	var pick := choices(rules, item.slot)
	if pick.is_empty():
		if not item.beat_stat.is_empty():
			item.beat_stat = ""
			changed = true
	elif not pick.has(item.beat_stat) or item.main_stat != item.beat_stat:
		item.beat_stat = str(pick[absi(hash(str(item.id))) % pick.size()]) if not pick.has(item.beat_stat) else item.beat_stat
		item.main_stat = item.beat_stat
		changed = true
	var kept: Array[Dictionary] = []
	for sub in item.substats:
		if rules.stat_ids.has(str(sub["stat"])) and not BUILD_STAT.has(str(sub["stat"])) and str(sub["stat"]) != item.main_stat and not rules.NOT_ON_GEAR.has(str(sub["stat"])):
			kept.append(sub)
	if kept.size() != item.substats.size():
		item.substats = kept
		changed = true
	return changed
