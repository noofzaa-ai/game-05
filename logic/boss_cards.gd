extends RefCounted
## Collectible cards: pure server rules; balance and drop probabilities live in data.
const PATH := "res://data/items/boss_cards.json"
static var _entries: Dictionary = {}

static func entries() -> Dictionary:
	if _entries.is_empty():
		_entries = JSON.parse_string(FileAccess.get_file_as_string(PATH)).get("cards", {})
	return _entries

static func socket(profile, item, id: String) -> Dictionary:
	if not entries().has(id): return {"ok": false, "reason": "invalid_boss_card"}
	if item == null or item.destroyed or item.slot != "weapon": return {"ok": false, "reason": "weapon_only"}
	if not item.boss_card.is_empty(): return {"ok": false, "reason": "boss_card_socket_full"}
	if int(profile.boss_cards.get(id, 0)) < 1: return {"ok": false, "reason": "card_not_owned"}
	profile.boss_cards[id] = int(profile.boss_cards[id]) - 1
	if profile.boss_cards[id] == 0: profile.boss_cards.erase(id)
	profile.boss_card_collection[id] = true
	item.boss_card = id
	return {"ok": true, "item": item.id, "boss_card": id}

static func unsocket(profile, item) -> Dictionary:
	if item != null and item.slot != "weapon": return {"ok": false, "reason": "weapon_only"}
	if item == null or item.boss_card.is_empty(): return {"ok": false, "reason": "boss_card_socket_empty"}
	var id: String = item.boss_card
	release(profile, item)
	return {"ok": true, "item": item.id, "boss_card": id}

static func release(profile, item) -> void:
	if item == null or item.boss_card.is_empty(): return
	var id: String = item.boss_card
	if entries().has(id):
		profile.boss_cards[id] = int(profile.boss_cards.get(id, 0)) + 1
		profile.boss_card_collection[id] = true
	item.boss_card = ""

static func attack_bonus(item) -> Dictionary:
	if item == null or item.destroyed or item.slot != "weapon" or not entries().has(item.boss_card): return {}
	var channel := "BOSS_CARD_MATK" if item.weapon_type in ["magic", "tome"] else "BOSS_CARD_ATK"
	return {channel: float(entries()[item.boss_card]["effect"]["attack"])}

## Appended after all existing boss rolls, preserving their seed sequence. Independent 1% draws, including both Pyramid cards.
static func grant(profile, entry: Dictionary, factor: float, rng: RandomNumberGenerator, summary: Dictionary) -> void:
	summary["boss_cards"] = {}
	for id in entry.get("card_drops", []):
		var roll := rng.randf()
		if entries().has(id) and roll < clampf(float(entries()[id]["drop_chance"]) * factor, 0.0, 1.0):
			profile.boss_cards[id] = int(profile.boss_cards.get(id, 0)) + 1
			profile.boss_card_collection[id] = true
			summary["boss_cards"][id] = 1

static func restore(profile, saved: Dictionary) -> void:
	profile.boss_cards = {}
	profile.boss_card_collection = {}
	var bag = saved.get("boss_cards", {})
	var collection = saved.get("boss_card_collection", {})
	for id in entries():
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
			elif entries().has(item.boss_card): profile.boss_card_collection[item.boss_card] = true
