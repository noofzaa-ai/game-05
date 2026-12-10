extends RefCounted
## Class gear drops (was logic/race_drops.gd; races removed, Boss 2026-12-06). Pure rules.
## A piece that already dropped (per-kill item, wave chest) keeps its tier and slot and, with the share in
## data/loot/gear_drops.json for (source, wave, tier), BECOMES the class piece of one class: the class weapon
## (catalog race_<art>_<class>_weapon, art = the class's own gear art, logic/card_deck.gd gear_art), the class armour
## (armour_<class>_<slot>) or, for the offhand, the shield of a class that carries one. Gold (legendary) shares exist
## only for the boss; a tier the source has no share for, listed in `downgrade`, drops one tier lower.
## `pick.class`: "uniform" = uniform over every class (data/classes) that has a piece for the slot; "squad" = the class
## of one squad card (uniform). A run with no squad card converts nothing.
## The draw uses its own generator seeded from the item id, so the combat/loot stream is the same with or without it.

const ItemSystem := preload("res://logic/item_system.gd")
const CardDeck := preload("res://logic/card_deck.gd")
const EnemyRanks := preload("res://logic/enemy_ranks.gd")
const GearLevels := preload("res://logic/gear_levels.gd")
const UNIFORM := "uniform"
const SQUAD := "squad"
const PATH := "res://data/loot/gear_drops.json"

const WAVE := "wave"
const CHEST := "chest"
const BOSS := "boss"

static var _cached: Dictionary = {}


## The parsed data file ({} when missing or broken: then nothing converts).
static func data() -> Dictionary:
	if _cached.is_empty():
		var text := FileAccess.get_file_as_string(PATH)
		var parsed = JSON.parse_string(text) if not text.is_empty() else null
		_cached = parsed if parsed is Dictionary else {"slots": []}
	return _cached


## The share (0..1) that a piece of `tier_id` from `source` at `wave` becomes a class piece.
static func share(source: String, wave: int, tier_id: String, d: Dictionary = {}) -> float:
	if d.is_empty():
		d = data()
	if source == BOSS:
		return float(d.get("boss_shares", {}).get(tier_id, 0.0))
	for bracket in d.get(source + "_shares", []):
		if wave <= int(bracket.get("to_wave", 0)):
			return float(bracket.get("shares", {}).get(tier_id, 0.0))
	return 0.0


## True when `enemy_type` is a boss (data/combat/enemy_ranks.json boss_types).
static func is_boss_type(enemy_type: String) -> bool:
	return EnemyRanks.is_boss_type(enemy_type)


## The squad cards a piece can be made for: [{"class"}], one per squad card of `run` (a SquadMember's whole squad, else
## the run's own card). [] for a run with no card (old single-profile runs): nothing converts.
static func picks_for(run) -> Array:
	if run == null:
		return []
	var members: Array = run.squad if "squad" in run and run.squad is Array and not run.squad.is_empty() else [run]
	var out: Array = []
	for member in members:
		var card := str(member.card_id) if "card_id" in member else ""
		if card.is_empty() or member.profile == null:
			continue
		out.append({"class": card})
	return out


## `item` turned into a class piece with the share for (source, wave, its tier), else `item` unchanged.
## The new piece keeps the id, slot and tier (unless downgraded); its stats are rolled again for the catalog item.
## `cap` = the profile unlocked gear level (logic/gear_levels.gd; default 1): the result never needs more than that level.
static func convert_piece(rules, item, picks: Array, source: String, wave: int, cap: int = 1):
	return GearLevels.fit(rules, _convert(rules, item, picks, source, wave), cap)


static func _convert(rules, item, picks: Array, source: String, wave: int):
	if item == null or picks.is_empty() or not data().get("slots", []).has(item.slot):
		return item
	if is_classless_weapon(rules, item):
		return item  # Boss 2026-12-10: a weapon family no class line owns (dagger, hammer) drops as itself, for any card
	var tier := clampi(int(item.tier), 0, rules.tiers.size() - 1)
	var tier_id := str(rules.tiers[tier]["id"])
	var chance := share(source, wave, tier_id)
	var lower := str(data().get("downgrade", {}).get(tier_id, ""))
	if chance <= 0.0 and not lower.is_empty():  # e.g. a gold piece outside the boss: one tier down, then that tier's share
		for index in rules.tiers.size():
			if str(rules.tiers[index]["id"]) == lower:
				tier = index
		chance = share(source, wave, str(rules.tiers[tier]["id"]))
	if chance <= 0.0:
		return item
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(["gear_drop", item.id, source, wave])
	if rng.randf() >= chance:
		return item
	var piece_id := _piece_id(rules, rng, picks, str(item.slot))
	if piece_id.is_empty():
		return item
	var piece = ItemSystem.create_item(rules, item.id, item.slot, tier, rng, "", piece_id)
	return piece if piece != null else item


## True when `item` is a catalog weapon of no class line (catalog "class" empty and not a boss piece): the dagger and
## the war hammer. Such a drop is never converted into a class weapon, so every weapon family the loot draw allows can
## drop (Boss 2026-12-10 classless builds; the draw itself, logic/loot.gd roll_piece, is unchanged).
static func is_classless_weapon(rules, item) -> bool:
	if item == null or item.slot != "weapon" or str(item.item_id).is_empty():
		return false
	var entry: Dictionary = rules.catalog.entry(item.item_id)
	return not entry.is_empty() and str(entry.get("class", "")).is_empty() and not str(item.item_id).begins_with("boss_")


## The mode ("uniform" or "squad") of the file's `pick.class` (default uniform).
static func pick_mode(d: Dictionary = {}) -> String:
	if d.is_empty():
		d = data()
	return str(d.get("pick", {}).get("class", UNIFORM))


## The catalog piece id for a drop of `slot` ("" when the catalog has none). One draw: the class (squad card or uniform).
static func _piece_id(rules, rng: RandomNumberGenerator, picks: Array, slot: String) -> String:
	var classes: Array = []
	if pick_mode() == SQUAD:
		classes = picks.map(func(p): return str(p["class"])).filter(func(c): return not class_piece(rules, str(c), slot).is_empty())
	else:
		classes = CardDeck.classes().filter(func(c): return not class_piece(rules, str(c), slot).is_empty())
	if classes.is_empty():
		return ""
	return class_piece(rules, str(classes[rng.randi_range(0, classes.size() - 1)]), slot)


## The catalog piece a card of `class_id` has for `slot` ("" for none): its class weapon, class armour or class shield.
static func class_piece(rules, class_id: String, slot: String) -> String:
	if slot == "offhand":
		return rules.catalog.class_shield(CardDeck.gear_art(class_id)) if rules.slot_open_for("offhand", class_id) else ""
	return rules.catalog.class_piece(CardDeck.gear_art(class_id), class_id, slot)


## Every item of `items` through convert_piece() (same order, same count).
static func apply(rules, items: Array, picks: Array, source: String, wave: int, cap: int = 1) -> Array:
	return items.map(func(item): return convert_piece(rules, item, picks, source, wave, cap))
