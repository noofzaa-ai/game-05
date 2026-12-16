extends RefCounted
## Everything a player owns for good: the camp stash (and the gold in it), what the character is
## wearing, the camp level and the level of each facility. What is in a run bag is NOT here until the
## player brings it back to camp (see run.gd). Pure data plus the camp-side moves of equipment.
## EXTENDING: saved player data (unlocked stages, cosmetics) are new fields here; saving and loading
## the profile is a server job (the client never talks to the database).

const CampData := preload("res://logic/camp_data.gd")
const Inventory := preload("res://logic/inventory.gd")
const Item := preload("res://logic/item.gd")
const ItemRules := preload("res://logic/item_rules.gd")
const ItemSystem := preload("res://logic/item_system.gd")
const Loadout := preload("res://logic/loadout.gd")
const CardDeck := preload("res://logic/card_deck.gd")
const CardProgress := preload("res://logic/card_progress.gd")
const CardBuild := preload("res://logic/build/card_build.gd")

## Appearance parts of the removed old-model fashion and face / hair-style lists (Boss 2026-11-13); dropped from saves on load.
const LEGACY_FASHION_PARTS: Array[String] = ["face", "hair_style", "hair_color", "fashion", "fashion_display", "fashion_hat", "fashion_back", "wear_shirt", "wear_pants", "wear_shoes", "wear_head", "wear_hair", "wear_mask"]

const NAME_MIN := 2
const NAME_MAX := 16


var vault: Inventory = Inventory.new(0)  ## Storage NPC bank; old profiles start empty
var stash: Inventory
## Per-card gear (Boss 2026-11-11, docs/tech/per_card_gear_plan.md): class id -> {"loadout": Loadout,
## }. Each class card wears its own equipment slots (an old save's per-card "skill_build" is dropped on load);
## stash, vault, gold and materials stay shared by the whole account. An item is in the stash/vault OR worn
## by exactly one card (logic/commands.gd rejects any id seen twice).
var card_gear: Dictionary = {}
## Transition stand-in (until plan step 7): the lead card's worn gear (lead_card()). The sim,
## runs and online rooms still read this; per-card code uses loadout_of(card).
var loadout: Loadout:
	get:
		var gear = card_gear.get(lead_card())
		return gear["loadout"] if gear != null else null
	set(value):
		_lead_gear()["loadout"] = value
var boss_cards: Dictionary = {}
var boss_card_collection: Dictionary = {}
var camp_level := 1
var diamonds := int(preload("res://logic/mall.gd").config().initial_diamonds)
## Mall pieces owned, one "part:id" entry per purchase (logic/mall.gd). Only parts the Mall still sells are
## kept: the old fashion copies are refunded on load (Boss 2026-11-13, Mall.refund_legacy).
var mall_owned: Array = []
var farm: Dictionary = {}
var facility_levels: Dictionary = {}  ## facility id -> built level (0 = not built)
## The character's own looks: part -> chosen id (logic/cosmetic_options.gd); a missing part = its default.
var appearance: Dictionary = {}
var armor_migration_version := 0
## 1 = the old game's items (blade_*, Ash/Obsidian/Royal armour, starter_*, round_shield) were turned into race pieces of the
## same slot and tier, once (logic/legacy_items.gd, Boss 2026-11-13).
var legacy_item_version := 0
var starter_armor_kit_version := 0
var starter_weapon_kit_version := 0
var starter_shield_kit_version := 0  ## 1 = the offhand starter shield was granted (ensure_starter_shields)
## 2 = the white class starter kit was granted into empty slots (ensure_starter_kit_v2, race-gear-sets.md 3.3).
## 3 = the white RACE starter outfit (race weapon + 4 armour of the card's race, Boss 2026-11-13) filled empty slots.
var starter_kit_version := 0
const STARTER_KIT_VERSION := 3
var beta_kit_version := 0
## 1 = the test diamonds every account started with (9999) were reset to 0, once (Boss 2026-12-14). Diamonds earned
## after the reset are never touched again. Any profile made in code starts at the current version; only a SAVE without
## the field (from_dict reads 0) is reset.
const DIAMOND_RESET_VERSION := 1
var diamond_reset_version := DIAMOND_RESET_VERSION
## Gacha (Boss 2026-12-15, logic/gacha.gd): {"coins", "owned": {box: [id]}, "pity": {box: n}, "shards": {box: n}}. Coins come
## only from boss kills on the authority (Journey.pay_card_xp); pulls only through the server's gacha_pull command.
## gacha_version 1 = the block exists (a save without it, from_dict reads 0, starts empty once). Cosmetic only, no stats.
const GACHA_VERSION := 1
var gacha_version := GACHA_VERSION
var gacha: Dictionary = preload("res://logic/gacha.gd").empty_state()
## 2 = the old per-run skill tree was turned into card levels (migrate_old_builds below, skill-tree.md 5).
var tree_migration_version := 0
## One-time migration flags {id: true} and their compact removal logs (logic/gear_purge.gd). A missing key = not run yet.
var migrations: Dictionary = {}
var migrations_log: Dictionary = {}
var gear_purge_fresh := false  ## runtime only: the purge ran during THIS load (Run.from_dict then also purges the saved run bag)
var bonus_stash_slots := 0
## One class card per class, each customised on its own, plus the squad of the next fight (logic/card_deck.gd).
var card_deck: Dictionary = preload("res://logic/card_deck.gd").initial(preload("res://logic/cosmetic_options.gd").load_default())
## New-player tutorial (design/gdd/tutorial.md 2): {"version", "step" ("" = not started, "done"), "tour_done", "unlock_seen"}.
## A save without it is an existing account (from_dict marks it done). Changed only by the tutorial_* commands.
var tutorial: Dictionary = done_tutorial()
## Content gates {flag: bool} (logic/unlocks.gd). Set only by the server's battle-result hook.
var unlocks: Dictionary = {"magic_runeborn": true}
## Daily quests of the current server day {"day", "counts", "claimed"} (logic/daily_quests.gd). Changed only at a run's end
## on the authority and by the daily_claim command; an older day reads as empty.
var daily: Dictionary = {}
var name := ""  ## the character's name, set when the player creates the character
var created := false  ## false until the player has made the character (the game opens the creator first)


## A brand new player: the starter gold and materials, a small starting set of gear worn, and the
## facilities a new camp already has.
static func new_player(item_rules: ItemRules, camp: CampData, rng: RandomNumberGenerator) -> RefCounted:
	var profile = load("res://logic/profile.gd").new()
	var stacks := {}
	for id in camp.materials:
		stacks[id] = camp.materials[id]["stack"]
	profile.stash = Inventory.new(camp.stash_slots, stacks)
	profile.vault = Inventory.new(camp.bank_slots, stacks)
	profile.card_gear["sword_shield"] = {"loadout": Loadout.new(item_rules)}
	profile.facility_levels = camp.start_levels.duplicate()
	profile.stash.gold = int(camp.starter.get("gold", 0))
	for id in camp.starter.get("materials", {}):
		profile.stash.add_material(str(id), int(camp.starter["materials"][id]))
	# Every class card wears its full white class kit (design/gdd/race-gear-sets.md 3.2, Boss 2026-11-13). The old
	# stash gifts (a spare rare blade, the 15 rare armour pieces) are not given to new players (GDD 9 OQ1).
	profile.starter_weapon_kit_version = 1
	profile.starter_armor_kit_version = 1
	profile.ensure_starter_cards(item_rules)
	profile.ensure_starter_kit_v2(item_rules)
	profile.ensure_starter_shields(item_rules)
	profile.armor_migration_version = 2
	profile.legacy_item_version = preload("res://logic/legacy_items.gd").VERSION  # a new player owns no legacy item
	profile.migrations[preload("res://logic/gear_purge.gd").KEY] = true  # a new player owns no old level-15 drop: never purged later
	profile.tree_migration_version = 2  # a new player has no old tree to convert
	profile.diamond_reset_version = DIAMOND_RESET_VERSION  # a new player starts at mall.json initial_diamonds (0), never reset
	profile.tutorial = {"version": 1, "step": "", "tour_done": false, "unlock_seen": false}  # tutorial.md 2: a new account
	profile.unlocks = {preload("res://logic/unlocks.gd").flag(): false}
	# Boss 2026-11-13: each new card gets its own eyes and makeup. A child RNG seeded from the creation RNG's
	# state keeps it deterministic per seed without consuming draws the rest of the game relies on.
	var looks_rng := RandomNumberGenerator.new()
	looks_rng.seed = hash([rng.state, "starter_card_looks"])
	CardDeck.vary_starter_looks(profile.card_deck, preload("res://logic/cosmetic_options.gd").load_default(), looks_rng)
	return profile


## The card the transition stand-in (`loadout`) and card-less commands use: the Sword & Shield
## card, which holds the account's pre-card gear and build. Fixed (not squad[0]) so the online rooms and
## the sim, which still read `loadout` until plan step 4, see the same character whatever
## order the squad is in.
const LEAD_CARD := "sword_shield"


func lead_card() -> String:
	return LEAD_CARD


func _lead_gear() -> Dictionary:
	var card := lead_card()
	if not card_gear.has(card):
		card_gear[card] = {"loadout": null}
	return card_gear[card]


## True when `card` is a class card of this profile that has its own gear.
func has_card(card: String) -> bool:
	return card_gear.has(card) and card_deck.get("cards", {}).has(card)


## The card's worn gear (null for an unknown card). "" = the lead card.
func loadout_of(card: String = "") -> Loadout:
	var gear = card_gear.get(lead_card() if card.is_empty() else card)
	return gear["loadout"] if gear != null else null


## Every card's worn entries, destroyed ones included (one Array per card): for id-uniqueness scans.
func worn_lists() -> Array:
	var lists: Array = []
	for card in card_gear:
		if card_gear[card]["loadout"] != null:
			lists.append(card_gear[card]["loadout"]._equipped.values())
	return lists


## Every item any card wears that still exists.
func worn_items() -> Array:
	var worn: Array = []
	for card in card_gear:
		if card_gear[card]["loadout"] != null:
			worn.append_array(card_gear[card]["loadout"].items())
	return worn


## Whether class card `card` may wear `item` (Boss 2026-12-10, classless builds: ANY card wears ANY weapon family and ANY
## armour). Only the data rules stay: a slot listing "classes" in data/items/rules.json (none does now) and, with
## `card_level`, the level gate. The slot-shape rule (a two-handed weapon leaves no hand for a shield) depends on what the
## card holds, so it lives in wear_problem / offhand_problem.
static func card_can_wear(card: String, item: Item, item_rules: ItemRules = null) -> bool:
	return slot_problem(card, item, item_rules).is_empty()


## The items of `items` that class card `card` can wear (same rule as card_can_wear). Keeps the order. Every piece since
## the classless unlock (Boss 2026-12-10); a too-low level or a shield beside a two-handed weapon stays listed (greyed Equip).
static func wearable_items(card: String, items: Array, item_rules: ItemRules = null) -> Array:
	return items.filter(func(item) -> bool: return card_can_wear(card, item, item_rules))


## Instance ids starting with this are starter pieces (starter kit, starter shield, wardrobe grant): exempt from req_level.
const STARTER_ID_PREFIX := "starter-"


## "" when `card` may wear `item`, else "slot_closed" (a rules.json slot "classes" list without the card; no slot has one
## since Boss 2026-12-10) or "level_too_low" (the catalog req_level is above `card_level`; checked only when `card_level`
## >= 0 and the rules are given, starter pieces are exempt). Weapon family and armour class no longer matter.
static func slot_problem(card: String, item: Item, item_rules: ItemRules = null, card_level: int = -1) -> String:
	if item_rules != null and not item_rules.slot_open_for(item.slot, card):
		return "slot_closed"
	if item_rules != null and card_level >= 0 and not item.id.begins_with(STARTER_ID_PREFIX) and item_rules.catalog.req_level(item.item_id) > card_level:
		return "level_too_low"
	return ""


## True when weapon family `family` leaves the off hand free for a shield: its kit (data/build/engines_catalogue.json
## weapon_kits) has the one_hand or shield tag (blade) and no dual_wield tag. Two-handed kits (greatsword, hammer, spear),
## dual daggers (one_hand + dual_wield: a dagger in EACH hand, Boss 2026-12-10), the bow and the focus weapons do not.
## An unknown family or "" (no weapon) leaves the hand free. Boss 2026-12-10 slot shape rule.
static func frees_offhand(family: String) -> bool:
	if family.is_empty():
		return true
	var kit: Array = CardBuild.content().kit_of(family)
	return kit.is_empty() or ((kit.has("one_hand") or kit.has("shield")) and not kit.has("dual_wield"))


## True when weapon family `family` is held as a pair, one in each hand (kit tag dual_wield: the daggers).
static func dual_wield(family: String) -> bool:
	return not family.is_empty() and CardBuild.content().kit_of(family).has("dual_wield")


## The slot-shape rule for `item` on loadout `worn`: "offhand_two_hand" when it is a shield and the worn weapon is
## two-handed (frees_offhand false), else "". Equipping a two-handed weapon instead moves a worn shield out (the
## equip moves: equip_from_stash, Run.equip_from_bag).
static func offhand_problem(worn: Loadout, item: Item) -> String:
	if worn == null or item == null or item.slot != "offhand":
		return ""
	var weapon := worn.item_at("weapon", 0)
	return "" if weapon == null or frees_offhand(str(weapon.weapon_type)) else "offhand_two_hand"


## The worn shield a two-handed `item` would push out of `worn`'s off hand (null when none would move).
static func shield_pushed_out(worn: Loadout, item: Item) -> Item:
	if worn == null or item == null or item.slot != "weapon" or frees_offhand(str(item.weapon_type)):
		return null
	return worn.item_at("offhand", 0)


## "weapon_required" when a piece of `slot_id` can never be taken off on its own (a card always holds a weapon: it is
## replaced by equipping another one), else "". The unequip command and the Equipment tab share this rule.
static func unequip_problem(slot_id: String) -> String:
	return "weapon_required" if slot_id == "weapon" else ""


const ARMOUR_SLOTS: Array[String] = ["shirt", "pants", "armband", "shoes"]


## slot_problem for card `card` ("" = the lead card) with that card's level from the deck, then the slot-shape rule
## (offhand_problem: no shield beside a two-handed weapon): the one rule the equip command, equip_from_stash and the UI share.
func wear_problem(card: String, item: Item, item_rules: ItemRules) -> String:
	var id := lead_card() if card.is_empty() else card
	var problem := slot_problem(id, item, item_rules, CardProgress.level_of(card_deck, id))
	return problem if not problem.is_empty() else offhand_problem(loadout_of(id), item)


## The catalog item every class card that can use the offhand slot starts with: its class shield (Boss 2026-11-13;
## data/items/starter_kits.json "offhand", {art} = the class gear art). "" when the kit or the catalog has none.
static func starter_shield(item_rules: ItemRules, card: String) -> String:
	var id := str(starter_kits().get("offhand", "")).format({"art": CardDeck.gear_art(card)})
	return id if not id.is_empty() and not item_rules.catalog.entry(id).is_empty() else ""


## One-time starter shield (starter_shield_kit_version 1) for every class card whose offhand slot is open and
## empty and whose worn weapon leaves the off hand free (only the Sword & Shield starter blade does; new players and old
## saves alike). Id "starter-offhand-v1-<class>"; fixed seed per class, so every
## authority that migrates the same save makes the same item. Once granted, an emptied slot stays empty.
func ensure_starter_shields(item_rules: ItemRules) -> void:
	if starter_shield_kit_version >= 1 or item_rules.slot("offhand").is_empty():
		return
	for card in CardDeck.classes():
		var worn = loadout_of(card)
		if worn == null or not item_rules.slot_open_for("offhand", card) or worn.item_at("offhand", 0) != null:
			continue
		var held := worn.item_at("weapon", 0)
		if held == null or not frees_offhand(str(held.weapon_type)):
			continue  # Boss 2026-12-10: the offhand is open to every card, but a two-handed starter weapon leaves no hand for it
		var rng := RandomNumberGenerator.new()
		rng.seed = hash("starter-offhand-v1-" + card)
		var shield_id := starter_shield(item_rules, card)
		if shield_id.is_empty():
			continue
		var shield = ItemSystem.create_item(item_rules, "starter-offhand-v1-" + card, "offhand", 0, rng, "", shield_id)
		if shield != null and shield.item_id == shield_id:
			worn.equip(shield)
	starter_shield_kit_version = 1


static func item_rules_of(worn: Loadout) -> ItemRules:
	return worn.rules if worn != null else null


## Every class card that has no gear yet (new players, migrated saves, a class added later) gets its own
## loadout wearing the white class starter kit (data/items/starter_kits.json, race-gear-sets.md 3.2).
func ensure_starter_cards(item_rules: ItemRules) -> void:
	for card in CardDeck.classes():
		if card_gear.has(card):
			continue
		card_gear[card] = {"loadout": Loadout.new(item_rules)}
		_fill_starter_kit(item_rules, card)


const STARTER_KITS_PATH := "res://data/items/starter_kits.json"


## data/items/starter_kits.json: {"tier": tier id, "kits": {class: {slot: catalog item id with {art}}}, "offhand": id
## with {art}}; {} if missing ({art} = the class gear art, logic/card_deck.gd gear_art).
static func starter_kits() -> Dictionary:
	if not FileAccess.file_exists(STARTER_KITS_PATH):
		return {}
	var data = JSON.parse_string(FileAccess.get_file_as_string(STARTER_KITS_PATH))
	return data if data is Dictionary else {}


## One-time white starter outfit for old saves (starter_kit_version 3, race-gear-sets.md 3.3; Boss 2026-11-13):
## each class card gets its class starter outfit in its EMPTY slots only (worn gear is
## never replaced or downgraded; since Boss 2026-12-10 any card may hold any weapon, so a worn weapon is always kept).
## Runs once; a slot emptied later stays empty.
func ensure_starter_kit_v2(item_rules: ItemRules) -> void:
	if starter_kit_version >= STARTER_KIT_VERSION:
		return
	for card in CardDeck.classes():
		var worn := loadout_of(card)
		if worn == null:
			continue
		_fill_starter_kit(item_rules, card)
	starter_kit_version = STARTER_KIT_VERSION


## (stash_wrong_class_armour is gone: Boss 2026-12-10 classless builds, any card wears any armour. Old saves keep what
## each card wears; nothing moves to the stash on load.)


## Puts the starter pieces into the empty slots of `card`: the white class starter outfit (data/items/starter_kits.json).
## Ids "starter-kit-v3-<class>-<slot>"; each piece is rolled with a fixed seed per class and slot, so every
## authority makes the same items. A piece whose id the account already holds anywhere is skipped.
func _fill_starter_kit(item_rules: ItemRules, card: String) -> void:
	var data := starter_kits()
	var kit: Dictionary = data.get("kits", {}).get(card, {})
	var worn := loadout_of(card)
	if kit.is_empty() or worn == null:
		return
	var tier := -1
	for index in item_rules.tiers.size():
		if str(item_rules.tiers[index]["id"]) == str(data.get("tier", "normal")):
			tier = index
	if tier < 0:
		return
	var owned := {}
	for list in worn_lists():
		for item in list:
			owned[item.id] = true
	for item in stash.items + vault.items:
		owned[item.id] = true
	for slot in item_rules.slots:
		var slot_id := str(slot["id"])
		if not kit.has(slot_id) or worn.item_at(slot_id, 0) != null or not item_rules.slot_open_for(slot_id, card):
			continue
		var id := "starter-kit-v3-%s-%s" % [card, slot_id]
		if owned.has(id):
			continue
		var piece := starter_piece(item_rules, card, slot_id)
		var rng := RandomNumberGenerator.new()
		rng.seed = hash(id)
		var item = ItemSystem.create_item(item_rules, id, slot_id, tier, rng, "", piece)
		if item != null and item.item_id == piece and slot_problem(card, item, item_rules).is_empty():
			worn.equip(item)


## The catalog item a new `card` starts with in `slot_id` (starter_kits.json kits, {art} = the class gear art);
## "" for none or an id the catalog does not have.
static func starter_piece(item_rules: ItemRules, card: String, slot_id: String) -> String:
	var kit: Dictionary = starter_kits().get("kits", {}).get(card, {})
	var id := str(kit.get(slot_id, "")).format({"art": CardDeck.gear_art(card), "class": card, "slot": slot_id})
	return id if not id.is_empty() and not item_rules.catalog.entry(id).is_empty() else ""


## Boss 2026-11-13: the head armour slot (hat) is gone. Every hat item of an old save, worn by any card or in the
## stash/vault, is refunded once at its sell price (logic/shop.gd) in gold, then dropped. Returns the gold paid.
func refund_removed_slots(item_rules: ItemRules) -> int:
	var gold := 0
	for card in card_gear:
		var worn: Loadout = card_gear[card]["loadout"]
		if worn == null:
			continue
		for key in worn.to_dict()["equipped"].keys():
			var slot_id := str(key).get_slice(":", 0)
			if item_rules.slot(slot_id).is_empty():
				var gone = worn.unequip(slot_id, int(str(key).get_slice(":", 1)))
				gold += preload("res://logic/shop.gd").item_sell_price(gone, item_rules)
	for bag in [stash, vault]:
		var kept: Array[Item] = []
		for item in bag.items:
			if item_rules.slot(item.slot).is_empty():
				gold += preload("res://logic/shop.gd").item_sell_price(item, item_rules)
			else:
				kept.append(item)
		bag.items.assign(kept)
	stash.gold += gold
	return gold


## The old one-time spare blade (blade_01) is gone with the legacy items (Boss 2026-11-13): every class card gets its
## class weapon from the starter kit instead. Only the flag is set, so an old save never receives the retired grant.
func ensure_starter_weapons(_item_rules: ItemRules, _rng: RandomNumberGenerator) -> void:
	starter_weapon_kit_version = maxi(starter_weapon_kit_version, 1)


## Bounded server-owned wardrobe grant, once per account; count worn pieces too.
func ensure_starter_armor(item_rules: ItemRules, rng: RandomNumberGenerator) -> void:
	if starter_armor_kit_version >= 1:
		return
	var owned := {}
	for item in stash.items + vault.items:
		if not item.destroyed:
			owned[item.item_id] = true
	for item in worn_items():
		owned[item.item_id] = true
	var ids: Array = item_rules.catalog.items.keys()
	ids.sort()
	for id in ids:
		var entry: Dictionary = item_rules.catalog.items[id]
		if str(entry.get("set", "")) in item_rules.catalog.starter_armor_sets and not owned.has(id):
			stash.items.append(ItemSystem.create_item(item_rules, "starter-armor-v1-" + str(id), str(entry["slot"]), 1, rng, "", str(id)))
	starter_armor_kit_version = 1


## What is wrong with `text` as a character name: "" (nothing), "too_short", "too_long" or
## "bad_characters" (letters of any language, digits, spaces, _ and - are allowed; spaces at the ends
## do not count). Whether a name is already taken is the server's job.
static func name_problem(text: String) -> String:
	var trimmed := text.strip_edges()
	if trimmed.length() < NAME_MIN:
		return "too_short"
	if trimmed.length() > NAME_MAX:
		return "too_long"
	var allowed := RegEx.create_from_string("^[\\p{L}\\p{M}\\p{N}_ -]+$")
	if allowed.search(trimmed) == null or trimmed.contains("  "):
		return "bad_characters"
	return ""


## Finishes making the character with this name. Returns the name's problem ("" = done).
func create_character(new_name: String) -> String:
	var problem := name_problem(new_name)
	if problem.is_empty():
		name = new_name.strip_edges()
		created = true
	return problem


## Card `card` ("" = the lead card) wears the stash item at `stash_index` in its slot (position
## `slot_index` for paired slots). The piece that was there goes back to the stash. Returns false if it
## cannot be done (unknown card, bad slot, or a weapon family the card's class cannot hold).
func equip_from_stash(stash_index: int, slot_index: int = 0, card: String = "") -> bool:
	if stash_index < 0 or stash_index >= stash.items.size():
		return false
	var worn := loadout_of(card)
	var item: Item = stash.items[stash_index]
	if worn == null or not wear_problem(card, item, item_rules_of(worn)).is_empty():
		return false
	var pushed := shield_pushed_out(worn, item)  # a two-handed weapon empties the off hand (Boss 2026-12-10)
	if pushed != null and stash.free_slots() < 1:
		return false
	var old := worn.item_at(item.slot, slot_index)
	if not worn.equip(item, slot_index):
		return false
	stash.items.remove_at(stash_index)
	if old != null:
		stash.items.append(old)  # takes the slot the new item just left, so it always fits
	if pushed != null:
		stash.items.append(worn.unequip("offhand", 0))
	return true


## Takes a worn piece off into the stash. Returns false if the stash is full or nothing is worn there.
func unequip_to_stash(slot_id: String, slot_index: int = 0, card: String = "") -> bool:
	var worn := loadout_of(card)
	if worn == null or worn.item_at(slot_id, slot_index) == null or stash.free_slots() < 1:
		return false
	stash.items.append(worn.unequip(slot_id, slot_index))
	return true


func to_dict() -> Dictionary:
	# blink_mode is not a real persisted choice (from_dict always normalizes it back to "auto";
	# logic/commands.gd rejects any other value) - match that here so to_dict()/from_dict() round-trip
	# exactly even for a profile whose appearance was never set up through the character creator.
	var saved_appearance := appearance.duplicate()
	saved_appearance["blink_mode"] = "auto"
	var saved_gear := {}
	for card in card_gear:
		saved_gear[card] = {"loadout": card_gear[card]["loadout"].to_dict()}
	# "loadout" below is the lead card's copy, kept for readers that still need it
	# (server runner/rooms, plaza, admin); plan step 7 removes them. from_dict reads only "card_gear".
	var out := {"boss_cards": boss_cards.duplicate(), "boss_card_collection": boss_card_collection.duplicate(), "card_gear": saved_gear,
		"v": 1, "stash": stash.to_dict(), "vault": vault.to_dict(), "loadout": loadout.to_dict(),
		"diamonds": diamonds, "mall_owned": mall_owned.duplicate(), "farm": farm.duplicate(true), "camp_level": camp_level, "facility_levels": facility_levels.duplicate(),
		"appearance": saved_appearance, "name": name, "created": created,
		"armor_migration_version": armor_migration_version, "legacy_item_version": legacy_item_version, "starter_armor_kit_version": starter_armor_kit_version, "starter_weapon_kit_version": starter_weapon_kit_version, "starter_shield_kit_version": starter_shield_kit_version, "starter_kit_version": starter_kit_version, "beta_kit_version": beta_kit_version, "diamond_reset_version": diamond_reset_version, "gacha_version": gacha_version, "gacha": gacha.duplicate(true), "tree_migration_version": tree_migration_version, "bonus_stash_slots": bonus_stash_slots, "migrations": migrations.duplicate(true), "migrations_log": migrations_log.duplicate(true),
		"card_deck": card_deck.duplicate(true), "tutorial": tutorial.duplicate(true), "unlocks": unlocks.duplicate(true)}
	if not daily.is_empty():  # (daily quests: only once a run or claim wrote it, so older saves round-trip unchanged)
		out["daily"] = daily.duplicate(true)
	return out


## The old per-run skill build (v1 skill_build {v, start, allocated, skills}) becomes card levels, once
## (design/gdd/skill-tree.md 5): n = old allocated nodes not counting the free start node (0..OLD_MAX_POINTS), card level =
## max(level, 1 + n) with xp 0. (It also used to give the card an empty per-card skill tree; that tree was removed,
## Boss 2026-12-06.) Returns {card: {"old_nodes", "level"}} for the cards that had an old build.
const OLD_MAX_POINTS := 12  ## the deleted skill-build system's max_points


static func migrate_old_builds(old_builds: Dictionary, deck: Dictionary) -> Dictionary:
	var report := {}
	for card in old_builds:
		var build = old_builds[card]
		var entry = deck.get("cards", {}).get(card)
		if not build is Dictionary or not entry is Dictionary:
			continue
		var start := "start_" + str(build.get("start", ""))
		var allocated: Array = build.get("allocated", []) if build.get("allocated") is Array else []
		var n := clampi(allocated.filter(func(id): return str(id) != start).size(), 0, OLD_MAX_POINTS)
		var level := maxi(CardProgress.level_of(deck, str(card)), mini(1 + n, CardProgress.max_level()))
		if level > CardProgress.level_of(deck, str(card)):
			entry[CardProgress.PROGRESS] = {"level": level, "xp": 0}
		report[str(card)] = {"old_nodes": n, "level": level}
	return report


## The tutorial block of an account that finished (or predates) the tutorial.
static func done_tutorial() -> Dictionary:
	return {"version": 1, "step": "done", "tour_done": true, "unlock_seen": true}


static func from_dict(d: Dictionary, item_rules: ItemRules, camp: CampData):
	if int(d.get("v", 0)) != 1:
		return null
	var p = load("res://logic/profile.gd").new()
	var stacks := {}
	for key in camp.materials:
		stacks[key] = int(camp.materials[key]["stack"])
	p.stash = Inventory.from_dict(d["stash"], stacks)
	p.vault = Inventory.from_dict(d["vault"], stacks) if d.has("vault") else Inventory.new(camp.bank_slots, stacks)
	if p.vault == null: return null
	p.vault.capacity = camp.bank_slots
	if p.stash == null:
		return null
	p.camp_level = int(d["camp_level"])
	p.farm = d.get("farm",{}).duplicate(true)
	for key in d["facility_levels"]:
		p.facility_levels[str(key)] = int(d["facility_levels"][key])
	# Adopt the new baseline only for missing/unbuilt core facilities. Preserve earned levels.
	for id in camp.progression_facilities:
		p.facility_levels[id] = maxi(1, int(p.facility_levels.get(id, 0)))
	if not d["appearance"] is Dictionary: return null
	p.appearance = d["appearance"].duplicate()
	p.appearance["blink_mode"] = "auto"
	p.diamonds = int(d.get("diamonds",p.diamonds))
	if p.diamonds < 0: return null
	if not d.get("mall_owned",[]) is Array: return null
	# Old fashion removed (Boss 2026-11-13). Refund rule (logic/mall.gd refund_legacy): every saved copy of a
	# removed part pays back its old Mall price in diamonds, once (the save then holds no such entry). A save
	# from before mall_owned existed (its worn fashion was granted, not bought) gets nothing back.
	var refund: Dictionary = preload("res://logic/mall.gd").refund_legacy(d.get("mall_owned",[]))
	p.mall_owned.assign(refund["kept"])
	p.diamonds += int(refund["diamonds"])
	# Boss 2026-12-14: the test diamonds are deleted once. AFTER the legacy refund, so an old save keeps neither its
	# 9999 nor a refund of fashion bought with them; a save already at the version keeps what it earned since.
	p.diamond_reset_version = maxi(0, int(d.get("diamond_reset_version", 0)))
	if p.diamond_reset_version < DIAMOND_RESET_VERSION:
		p.diamonds = 0
		p.diamond_reset_version = DIAMOND_RESET_VERSION
	# Boss 2026-12-15 gacha: a save before the block starts empty (no coins for past kills); a later save is sanitized.
	p.gacha_version = maxi(0, int(d.get("gacha_version", 0)))
	p.gacha = preload("res://logic/gacha.gd").sanitized(d.get("gacha"))
	if p.gacha_version < GACHA_VERSION:
		p.gacha_version = GACHA_VERSION
	for part in LEGACY_FASHION_PARTS:
		p.appearance.erase(part)
	# Relics were removed (Boss 2026-11-14): an older save may still hold a "relics" field; it is ignored (and dropped on the next save).
	p.name = str(d["name"])
	p.created = bool(d["created"])
	p.armor_migration_version = maxi(0,int(d.get("armor_migration_version",0)))
	p.starter_armor_kit_version = maxi(0, int(d.get("starter_armor_kit_version", 0)))
	p.starter_weapon_kit_version = maxi(0, int(d.get("starter_weapon_kit_version", 0)))
	p.beta_kit_version = maxi(0, int(d.get("beta_kit_version", 0)))
	p.bonus_stash_slots = clampi(int(d.get("bonus_stash_slots", 0)), 0, 1000)
	# tutorial.md 2 migration: no tutorial block = an existing account -> done, everything unlocked (idempotent).
	if d.get("tutorial") is Dictionary:
		var t: Dictionary = d["tutorial"]
		p.tutorial = {"version": maxi(0, int(t.get("version", 1))), "step": str(t.get("step", "done")), "tour_done": bool(t.get("tour_done", true)), "unlock_seen": bool(t.get("unlock_seen", true))}
		p.unlocks = {}
		if d.get("unlocks") is Dictionary:
			for key in d["unlocks"]:
				p.unlocks[str(key)] = bool(d["unlocks"][key])
	else:
		p.tutorial = done_tutorial()
		p.unlocks = {preload("res://logic/unlocks.gd").flag(): true}
	p.daily = preload("res://logic/daily_quests.gd").sanitized(d.get("daily"))
	p.card_deck = preload("res://logic/card_deck.gd").repaired(d.get("card_deck"), preload("res://logic/cosmetic_options.gd").load_default())  # old saves get the starter cards
	var old_builds := {}  ## card -> the save's old skill_build (dropped after the level migration below)
	if d.has("card_gear"):
		if not d.card_gear is Dictionary: return null
		for card in d.card_gear:
			var entry = d.card_gear[card]
			if not entry is Dictionary or not entry.get("loadout") is Dictionary: return null
			var worn = Loadout.from_dict(entry["loadout"], item_rules)
			if worn == null: return null
			if entry.has("skill_build") and not entry["skill_build"] is Dictionary and entry["skill_build"] != null: return null
			p.card_gear[str(card)] = {"loadout": worn}  # a class no longer in data keeps its gear
			old_builds[str(card)] = entry.get("skill_build")  # the deleted per-card build: only the one-time level migration reads it
	else:
		# Migration (Boss 2026-11-11): the account's old worn gear and skill build go to the Sword & Shield card.
		if not d.get("loadout") is Dictionary: return null
		var worn = Loadout.from_dict(d["loadout"], item_rules)
		if worn == null: return null
		if d.has("skill_build") and not d["skill_build"] is Dictionary and d["skill_build"] != null: return null
		p.card_gear["sword_shield"] = {"loadout": worn}
		old_builds["sword_shield"] = d.get("skill_build")
	preload("res://logic/boss_cards.gd").restore(p, d)
	p.refund_removed_slots(item_rules)  # Boss 2026-11-13: hat items (slot removed) -> gold at sell price, once
	# Boss 2026-11-13: legacy items -> class pieces of the same slot and tier, upgrades and substats kept (once; idempotent).
	# Before the starter kit below, so a converted worn piece still counts as worn and the kit fills only empty slots.
	p.legacy_item_version = maxi(0, int(d.get("legacy_item_version", 0)))
	preload("res://logic/legacy_items.gd").convert_profile(p, item_rules)
	p.ensure_starter_cards(item_rules)  # a card with no gear yet (or a class added later) gets the class kit
	p.starter_kit_version = maxi(0, int(d.get("starter_kit_version", 0)))
	p.ensure_starter_kit_v2(item_rules)  # old saves: the white class kit fills empty slots once (race-gear-sets.md 3.3)
	p.starter_shield_kit_version = maxi(0, int(d.get("starter_shield_kit_version", 0)))
	p.ensure_starter_shields(item_rules)  # old saves: the Sword & Shield card gets its starter shield once
	p.tree_migration_version = maxi(0, int(d.get("tree_migration_version", 0)))
	if p.tree_migration_version < 2:  # once: old per-run tree points become card levels (skill-tree.md 5)
		migrate_old_builds(old_builds, p.card_deck)
		p.tree_migration_version = 2
	# Boss 2026-11-17: level-15 gear already dropped is purged once (logic/gear_purge.gd). Last, so refilled starters are sound.
	if d.get("migrations") is Dictionary:
		p.migrations = d["migrations"].duplicate(true)
	if d.get("migrations_log") is Dictionary:
		p.migrations_log = preload("res://logic/gear_purge.gd").clean_log(d["migrations_log"])
	preload("res://logic/gear_levels.gd").repair_forged(p, item_rules)  # Boss 2026-11-17: a crafted starter-drop- id on a never-droppable piece loses its level exemption
	preload("res://logic/gear_purge.gd").purge(p, item_rules)
	repair_beat_lines(p, item_rules)
	return p


## Item slots v2 load repair (Boss 2026-12-08; staging saves were wiped, dropping old lines is enough): every jewellery
## piece gets its ONE beat line (old main stats go), unknown substats are dropped, weapon / armour lose any beat line.
## Deterministic and idempotent (logic/beat_lines.gd repair). Returns the number of pieces changed.
static func repair_beat_lines(p, item_rules) -> int:
	var BeatLines := preload("res://logic/beat_lines.gd")
	var lists: Array = [p.stash.items, p.vault.items] + p.worn_lists()
	var fixed := 0
	for list in lists:
		for item in list:
			if item != null and BeatLines.repair(item_rules, item):
				fixed += 1
	return fixed


