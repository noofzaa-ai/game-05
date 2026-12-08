extends RefCounted
## Weapon cards: pure server rules; balance and drop probabilities live in data.
## GOLD boss cards (data/items/boss_cards.json) and SILVER monster cards (data/items/monster_cards.json) share ONE set of
## rules (Boss 2026-12-08, item slots v2): a weapon has `sockets` card sockets (2, both open from the start); a card in a
## socket adds its fixed effect {stat, value} to the wearer; the same card twice in one weapon is refused unless
## allow_duplicates. Stat words: attack_pct (ATK, MATK on a staff, +value %), pen, crit_rate, crit_damage, max_hp / def
## (+value % of HP / DEF), attack_speed, move_speed, status_chance, element_pen (+value).
## Effects reach the fight through logic/stats.gd totals (CHANNEL keys) -> logic/build/stat_bridge.gd hero_sheet.
## Drops: gold = per WON boss run (grant), silver = per KILL of that monster type (grant_kill). Both x the player's loot
## factor, server RNG. A dropped card goes straight into profile.boss_cards (the owned card counts, gold and silver).
const PATH := "res://data/items/boss_cards.json"
const MONSTER_PATH := "res://data/items/monster_cards.json"
## The stat words a card effect may use.
const STATS: Array[String] = ["attack_pct", "pen", "crit_rate", "crit_damage", "max_hp", "def", "attack_speed", "move_speed",
	"status_chance", "element_pen"]
## logic/stats.gd totals key of each card stat word (read by logic/build/stat_bridge.gd; old-model stats where they exist).
const CHANNEL := {"attack_pct": "CARD_ATK_PCT", "pen": "CARD_PEN", "crit_rate": "CRIRATE", "crit_damage": "CRIDMG",
	"max_hp": "CARD_HP_PCT", "def": "CARD_DEF_PCT", "attack_speed": "ATKSPD", "move_speed": "MOVESPD", "status_chance": "EFFECT_ACC",
	"element_pen": "CARD_ELEMENT_PEN"}
const CARD_KEYS: Array[String] = ["CARD_ATK_PCT", "CARD_PEN", "CARD_HP_PCT", "CARD_DEF_PCT", "CARD_ELEMENT_PEN"]
static var _entries: Dictionary = {}
static var _all: Dictionary = {}
static var _rules: Dictionary = {}


## The GOLD boss cards {id: entry}.
static func entries() -> Dictionary:
	if _entries.is_empty():
		_load()
	return _entries


## Every weapon card, gold and silver {id: entry}; entry.tier = "gold" | "silver".
static func entries_all() -> Dictionary:
	if _all.is_empty():
		_load()
	return _all


## Socket rules: {sockets, allow_duplicates}.
static func rules() -> Dictionary:
	if _rules.is_empty():
		_load()
	return _rules


static func sockets() -> int:
	return int(rules().get("sockets", 2))


static func _load() -> void:
	var gold = JSON.parse_string(FileAccess.get_file_as_string(PATH))
	var silver = JSON.parse_string(FileAccess.get_file_as_string(MONSTER_PATH)) if FileAccess.file_exists(MONSTER_PATH) else null
	_entries = gold.get("cards", {}) if gold is Dictionary else {}
	_rules = {"sockets": int(gold.get("sockets", 2)) if gold is Dictionary else 2,
		"allow_duplicates": bool(gold.get("allow_duplicates", false)) if gold is Dictionary else false}
	_all = _entries.duplicate()
	if silver is Dictionary:
		for id in silver.get("cards", {}):
			_all[id] = silver["cards"][id]


## Data problems (tests): unknown stat words, a silver card not weaker than the gold card of the same stat, bad chances.
static func problems() -> Array:
	var out: Array = []
	var gold_best := {}
	for id in entries():
		var e: Dictionary = entries()[id]
		var st := str(e.get("effect", {}).get("stat", ""))
		gold_best[st] = maxf(float(gold_best.get(st, 0.0)), float(e.get("effect", {}).get("value", 0.0)))
	for id in entries_all():
		var e: Dictionary = entries_all()[id]
		var st := str(e.get("effect", {}).get("stat", ""))
		var v := float(e.get("effect", {}).get("value", 0.0))
		if not STATS.has(st) or v <= 0.0:
			out.append("%s: effect must be a known stat with a value > 0 (%s)" % [id, e.get("effect")])
		var p := float(e.get("drop_chance", -1.0))
		if p <= 0.0 or p > 1.0:
			out.append("%s: drop_chance must be in (0, 1]" % id)
		if not ["gold", "silver"].has(str(e.get("tier", ""))):
			out.append("%s: tier must be gold or silver" % id)
		if str(e.get("tier", "")) == "silver":
			if gold_best.has(st) and v >= float(gold_best[st]):
				out.append("%s: a silver card must be weaker than the gold card of the same stat (%s %s >= %s)" % [id, st, v, gold_best[st]])
			if not ["normal", "miniboss"].has(str(e.get("rank", ""))):
				out.append("%s: silver rank must be normal or miniboss" % id)
	return out


## The cards socketed in `item` (in socket order, known ids only).
static func cards_of(item) -> Array:
	if item == null:
		return []
	return (item.cards as Array).filter(func(id): return entries_all().has(str(id)))


static func socket(profile, item, id: String) -> Dictionary:
	if not entries_all().has(id): return {"ok": false, "reason": "invalid_boss_card"}
	if item == null or item.destroyed or item.slot != "weapon": return {"ok": false, "reason": "weapon_only"}
	if item.cards.size() >= sockets(): return {"ok": false, "reason": "boss_card_socket_full"}
	if not bool(rules().get("allow_duplicates", false)) and item.cards.has(id): return {"ok": false, "reason": "boss_card_duplicate"}
	if int(profile.boss_cards.get(id, 0)) < 1: return {"ok": false, "reason": "card_not_owned"}
	profile.boss_cards[id] = int(profile.boss_cards[id]) - 1
	if profile.boss_cards[id] == 0: profile.boss_cards.erase(id)
	profile.boss_card_collection[id] = true
	item.cards.append(id)
	return {"ok": true, "item": item.id, "boss_card": id, "cards": item.cards.duplicate()}


## Takes card `id` out of `item` (the last socketed card when `id` is ""). The copy returns to the profile.
static func unsocket(profile, item, id: String = "") -> Dictionary:
	if item != null and item.slot != "weapon": return {"ok": false, "reason": "weapon_only"}
	if item == null or item.cards.is_empty(): return {"ok": false, "reason": "boss_card_socket_empty"}
	var pick := id if not id.is_empty() else str(item.cards[item.cards.size() - 1])
	if not item.cards.has(pick): return {"ok": false, "reason": "boss_card_not_socketed"}
	item.cards.erase(pick)
	if entries_all().has(pick):
		profile.boss_cards[pick] = int(profile.boss_cards.get(pick, 0)) + 1
		profile.boss_card_collection[pick] = true
	return {"ok": true, "item": item.id, "boss_card": pick, "cards": item.cards.duplicate()}


## Every card of `item` goes back to the profile (sold, discarded, destroyed).
static func release(profile, item) -> void:
	if item == null or item.cards.is_empty(): return
	for id in item.cards:
		if entries_all().has(str(id)):
			profile.boss_cards[str(id)] = int(profile.boss_cards.get(str(id), 0)) + 1
			profile.boss_card_collection[str(id)] = true
	item.cards.clear()


## The card effects of a worn weapon {stat word: summed value} ({} for anything else / destroyed).
static func card_stats(item) -> Dictionary:
	var out := {}
	if item == null or item.destroyed or item.slot != "weapon":
		return out
	for id in cards_of(item):
		var e: Dictionary = entries_all()[id]["effect"]
		out[str(e["stat"])] = float(out.get(str(e["stat"]), 0.0)) + float(e["value"])
	return out


## Adds the worn weapons' card effects to logic/stats.gd `totals` in place (CHANNEL keys). max_hp / def are % of the
## gear total (HP / DEF multiply here); attack_pct stays a % in CARD_ATK_PCT (stat_bridge multiplies ATK / MATK); the
## rest add to their stat.
static func apply_stats(worn: Array, totals: Dictionary) -> void:
	for key in CARD_KEYS:
		totals[key] = 0.0
	for item in worn:
		var s := card_stats(item)
		for st in s:
			var key: String = CHANNEL[st]
			totals[key] = float(totals.get(key, 0.0)) + float(s[st])
	if float(totals["CARD_HP_PCT"]) != 0.0 and totals.has("HP"):
		totals["HP"] = float(totals["HP"]) * (1.0 + float(totals["CARD_HP_PCT"]) / 100.0)
	if float(totals["CARD_DEF_PCT"]) != 0.0 and totals.has("DEF"):
		totals["DEF"] = float(totals["DEF"]) * (1.0 + float(totals["CARD_DEF_PCT"]) / 100.0)


## The damage-relevant cards {id: {stat, value}} for the balance check (logic/build/balance_check.gd card_gaps).
## filter: {"tier": "gold"} keeps one tier.
static func damage_cards(filter: Dictionary = {}) -> Dictionary:
	var out := {}
	for id in entries_all():
		var e: Dictionary = entries_all()[id]
		if filter.has("tier") and str(e.get("tier", "gold")) != str(filter["tier"]):
			continue
		out[id] = {"stat": str(e["effect"]["stat"]), "value": float(e["effect"]["value"])}
	return out


## Appended after all existing boss rolls, preserving their seed sequence. Independent draws, including both Pyramid cards.
static func grant(profile, entry: Dictionary, factor: float, rng: RandomNumberGenerator, summary: Dictionary) -> void:
	summary["boss_cards"] = {}
	for id in entry.get("card_drops", []):
		var roll := rng.randf()
		if entries().has(id) and roll < clampf(float(entries()[id]["drop_chance"]) * factor, 0.0, 1.0):
			profile.boss_cards[id] = int(profile.boss_cards.get(id, 0)) + 1
			profile.boss_card_collection[id] = true
			summary["boss_cards"][id] = 1


## The silver card of monster type `enemy_type` ("" when it has none).
static func monster_card(enemy_type: String) -> String:
	for id in entries_all():
		var e: Dictionary = entries_all()[id]
		if str(e.get("tier", "")) == "silver" and str(e.get("monster", "")) == enemy_type:
			return str(id)
	return ""


## A KILL of `enemy_type` (server; logic/game_sim.gd _give_drop): one draw from `rng` (its own per-kill stream) against
## the silver card's drop_chance x factor. Returns the card id that dropped, "" otherwise. Draws once when the monster
## has a card, never otherwise.
static func grant_kill(profile, enemy_type: String, factor: float, rng: RandomNumberGenerator) -> String:
	var id := monster_card(enemy_type)
	if id.is_empty() or profile == null:
		return ""
	if rng.randf() >= clampf(float(entries_all()[id]["drop_chance"]) * factor, 0.0, 1.0):
		return ""
	profile.boss_cards[id] = int(profile.boss_cards.get(id, 0)) + 1
	profile.boss_card_collection[id] = true
	return id


static func restore(profile, saved: Dictionary) -> void:
	profile.boss_cards = {}
	profile.boss_card_collection = {}
	var bag = saved.get("boss_cards", {})
	var collection = saved.get("boss_card_collection", {})
	for id in entries_all():
		var count = bag.get(id, 0) if bag is Dictionary else 0
		if (count is int or count is float) and is_finite(float(count)) and count > 0:
			profile.boss_cards[id] = int(clampf(float(count), 0.0, 1000000.0))
			profile.boss_card_collection[id] = true
		if collection is Dictionary and collection.get(id, false) == true:
			profile.boss_card_collection[id] = true
	var lists: Array = [profile.stash.items, profile.vault.items]
	lists.append_array(profile.worn_lists())
	for list in lists:
		for item in list:
			if item.destroyed: release(profile, item)
			else:
				for id in item.cards:
					profile.boss_card_collection[str(id)] = true
