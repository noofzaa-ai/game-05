extends RefCounted
## The player's class cards (Boss 2026-11-11, auto-battler): one card per class the game has (data/classes/),
## and every card is customised on its own (hair, outfit, eyes, skin, makeup). Skills will live on the card
## too; `skills` is reserved and stays empty until that system exists. The squad is the 1..SQUAD_MAX cards
## that go into the next fight (no class twice).
## Pure rules and plain data: no nodes, no client code. The client turns `look_of()` into a model.
## Saved in Profile.card_deck. The server validates every change (logic/commands.gd: card_look, card_squad).
##
## deck = {"v": 1, "cards": {class_id: card}, "squad": [class_id, ...]}
## card = {"hair": "a", "outfit": "none"|"silver", "eye_color": id or "#rrggbb", "skin": id or "#rrggbb",
##         "makeup": "anime_soft"|"sharp_wing"|"none", "iris_style": id of data/cosmetics/iris_styles.json,
##         "hair_color": "" (the hair's Studio default) or any "#rrggbb" (Studio #hair-color free input), "skills": [],
##         "progress": {"level", "xp"} (design/gdd/skill-tree.md 3.2, logic/card_progress.gd; optional: missing = level 1,
##         changed only by the run-end XP grant),
##         "build": {"nodes", "skills"} (optional, the card's round-tree + skill + rune build, logic/build/card_build.gd;
##         missing = the empty build; changed only by the `card_build` command, cleaned by repaired() on load)}
## Races, the old per-card skill tree and ultimates were removed (Boss 2026-12-06, build system step 1): an old card's
## "race" and "skill_tree" fields are dropped by repaired() on load (its looks, level and gear stay).

const CLASS_FOLDER := "res://data/classes/"
const CLASS_ORDER: Array[String] = ["sword_shield", "greatsword", "longbow", "magic"]
const SQUAD_MAX := 2  ## director 2026-12-08: two characters on the field (was 1 since 2026-12-06, 3 before). A new player still starts with one.
const OUTFITS: Array[String] = ["none", "silver"]  ## none = the class armor (Studio "ชุดประจำคลาส"); silver = Silver Silk + class weapons
const MAKEUPS: Array[String] = ["anime_soft", "sharp_wing", "none"]  ## Studio eye-makeup.js: Anime Soft, Sharp Wing, Natural (Boss 2026-11-14)
const PARTS: Array[String] = ["hair", "outfit", "eye_color", "skin", "makeup", "iris_style", "hair_color"]
## Parts added after cards shipped: a saved card without them uses this value (the card stays valid).
const LATER_PARTS := {"iris_style": "0", "hair_color": ""}
## Old card fields that no longer exist (races, the per-card skill tree: Boss 2026-12-06). repaired() drops them.
const RETIRED_FIELDS: Array[String] = ["race", "skill_tree"]
## Starter flavour palette (Boss 2026-11-13): new cards draw distinct hair colours from it. Not an option list.
const CardProgress := preload("res://logic/card_progress.gd")
const CardBuild := preload("res://logic/build/card_build.gd")
const BUILD := "build"
const STARTER_HAIR_COLORS := "res://data/cosmetics/starter_hair_colors.json"
## The card each class starts with. Every class starts in its class armor (outfit "none", PO default 2026-11-12,
## docs/po_defaults.md); saved cards keep their own choice.
const STARTERS := {
	"sword_shield": {"hair": "a", "outfit": "none"},
	"greatsword": {"hair": "c", "outfit": "none"},
	"longbow": {"hair": "e", "outfit": "none"},
	"magic": {"hair": "f", "outfit": "none"},
}
## The starter cards in order: a new player's squad is the first NEW_PLAYER_SQUAD (Sword & Shield joins at once), a
## save with no valid squad falls back to the first SQUAD_MAX of them. Magic is locked until the unlock wave (logic/unlocks.gd).
const STARTER_SQUAD: Array[String] = ["sword_shield", "greatsword", "longbow"]

static var _class_cache := {}


## Every class id the game has, in card order.
static func classes() -> Array[String]:
	var found: Array[String] = []
	for file in DirAccess.get_files_at(CLASS_FOLDER):
		if file.ends_with(".json"):
			found.append(file.get_basename())
	var ordered: Array[String] = []
	for id in CLASS_ORDER:
		if found.has(id):
			ordered.append(id)
	found.sort()
	for id in found:
		if not ordered.has(id):
			ordered.append(id)
	return ordered


## The class file (data/classes/<id>.json), {} when missing or broken.
static func class_data(class_id: String) -> Dictionary:
	if not _class_cache.has(class_id):
		var path := CLASS_FOLDER + class_id + ".json"
		var parsed = JSON.parse_string(FileAccess.get_file_as_string(path)) if FileAccess.file_exists(path) else null
		_class_cache[class_id] = parsed if parsed is Dictionary else {}
	return _class_cache[class_id]


## The hairs this class can wear (from its class file).
static func hair_options(class_id: String) -> Array:
	return class_data(class_id).get("hair_options", ["a"]).duplicate()


## What a card of this class can choose for `part`: a list of ids ("custom colour" is any "#rrggbb" for the
## colour parts, flagged in `custom`). `cosmetics` is a CosmeticOptions (eye and skin lists).
static func options(class_id: String, part: String, cosmetics) -> Array:
	match part:
		"hair": return hair_options(class_id)
		"outfit": return OUTFITS.duplicate()
		"makeup": return MAKEUPS.duplicate()
		"eye_color", "skin", "iris_style":
			var ids := []
			if cosmetics != null:
				for entry in cosmetics.choices.get(part, []):
					ids.append(entry["id"])
			return ids
	return []


static func allows_custom_color(part: String, cosmetics) -> bool:
	return cosmetics != null and bool(cosmetics.custom_colors.get(part, false))


static func starter_card(class_id: String, cosmetics) -> Dictionary:
	var start: Dictionary = STARTERS.get(class_id, {})
	var hairs := hair_options(class_id)
	return {
		"hair": str(start.get("hair", hairs[0])),
		"outfit": str(start.get("outfit", "none")),
		"eye_color": str(cosmetics.defaults.get("eye_color", "")) if cosmetics != null else "",
		"skin": str(cosmetics.defaults.get("skin", "")) if cosmetics != null else "",
		"makeup": "none",
		"iris_style": str(cosmetics.defaults.get("iris_style", "0")) if cosmetics != null else "0",
		"hair_color": "",
		"skills": [],
	}


## The art folder key of a class's gear (data/classes/<id>.json "gear_art": human / viking / elf / runeborn). The gear art
## was delivered per old race (art/weapons/race_<key>/, the {race} placeholder of catalog paths); it is NOT a race.
static func gear_art(class_id: String) -> String:
	return str(class_data(class_id).get("gear_art", ""))


## The class file whose clip set (data/classes/<id>.json animations, moves, states) a card holding weapon family `family`
## plays (its "motion_families"; Boss 2026-12-10 classless builds: the held weapon decides the motion, the card keeps its
## outfit). Falls back to the class whose combat "weapon" is `family`; "" for an unknown family.
static func motion_class(family: String) -> String:
	if family.is_empty():
		return ""
	for class_id in classes():
		if (class_data(class_id).get("motion_families", []) as Array).has(family):
			return class_id
	for class_id in classes():
		if str(class_data(class_id).get("weapon", "")) == family:
			return class_id
	return ""


## A brand new player's deck: every class's starter card, and the starter squad (Boss 2026-12-06: the first card joins
## at once; there is no race pick any more).
static func initial(cosmetics = null) -> Dictionary:
	var cards := {}
	for class_id in classes():
		cards[class_id] = starter_card(class_id, cosmetics)
	var deck := {"v": 1, "cards": cards, "squad": []}
	deck["squad"] = fallback_squad(deck).slice(0, NEW_PLAYER_SQUAD)  # a new player starts with two cards (Boss 2026-12-08)
	return deck


## Cards in a brand new player's squad (director 2026-12-08: the start puts ONE card in; the player adds a second).
const NEW_PLAYER_SQUAD := 2  ## Boss 2026-12-08: a new player starts with two cards in the squad (Vowkeeper + Gravestroke)


## The fallback squad (a save whose squad is missing or invalid): STARTER_SQUAD cards the deck has, cut to SQUAD_MAX.
static func fallback_squad(deck: Dictionary) -> Array:
	return STARTER_SQUAD.filter(func(class_id): return deck.get("cards", {}).has(class_id)).slice(0, SQUAD_MAX)


## Boss 2026-11-13: a NEW player's cards do not all look alike. Each card gets its own iris style (no two
## cards share one), the eye colour that style brings (Studio irisSelect; the Classic style takes a colour of
## data/cosmetics/eye_colors.json instead, so no two cards share an eye colour either) and a makeup set, all
## from the existing Studio-sourced option lists, plus a hair colour (the Studio's free #hair-color input) drawn
## from the curated starter palette (data/cosmetics/starter_hair_colors.json): no two cards share one and at
## most one is near-white. Hair style and class armor stay the class starter's.
## `rng` is a profile-creation RNG (deterministic per seed). Saved decks never pass through here.
static func vary_starter_looks(deck: Dictionary, cosmetics, rng: RandomNumberGenerator) -> void:
	if cosmetics == null:
		return
	var styles: Array = options("", "iris_style", cosmetics)
	var colors: Array = options("", "eye_color", cosmetics)
	_shuffle(styles, rng)
	_shuffle(colors, rng)
	var used_colors := {}
	var index := 0
	for class_id in classes():
		if not deck.get("cards", {}).has(class_id):
			continue
		if not styles.is_empty():
			set_look(deck, class_id, "iris_style", str(styles[index % styles.size()]), cosmetics)
		var card: Dictionary = deck["cards"][class_id]
		if str(card.get("iris_style", "0")) == "0" or used_colors.has(str(card["eye_color"])):
			for id in colors:  # the Classic iris (or a repeat) takes the first unused eye colour of the list
				var tint := str(cosmetics.entry("eye_color", str(id)).get("color", "")).to_lower()
				if not used_colors.has(str(id)) and not used_colors.has(tint):
					card["eye_color"] = str(id)
					break
		used_colors[str(card["eye_color"])] = true
		used_colors[str(cosmetics.entry("eye_color", str(card["eye_color"])).get("color", card["eye_color"])).to_lower()] = true
		card["makeup"] = MAKEUPS[rng.randi_range(0, MAKEUPS.size() - 1)]
		index += 1
	_vary_hair_colors(deck, rng)


## The starter hair palette: [{"id", "color": "#rrggbb", "near_white"?: bool}], only valid colours.
static func starter_hair_palette() -> Array:
	var parsed = JSON.parse_string(FileAccess.get_file_as_string(STARTER_HAIR_COLORS)) if FileAccess.file_exists(STARTER_HAIR_COLORS) else null
	var out := []
	if parsed is Dictionary and parsed.get("colors") is Array:
		for entry in parsed["colors"]:
			if entry is Dictionary and is_hex_color(str(entry.get("color", ""))):
				out.append(entry)
	return out


## Each card (class order) takes the next colour of the shuffled palette, skipping repeats and a second
## near-white. A palette too small to go round leaves the remaining cards on the Studio default ("").
static func _vary_hair_colors(deck: Dictionary, rng: RandomNumberGenerator) -> void:
	var palette := starter_hair_palette()
	_shuffle(palette, rng)
	var used := {}
	var white_used := false
	for class_id in classes():
		if not deck.get("cards", {}).has(class_id):
			continue
		for entry in palette:
			var hex := str(entry["color"]).to_lower()
			var white := bool(entry.get("near_white", false))
			if used.has(hex) or (white and white_used):
				continue
			deck["cards"][class_id]["hair_color"] = hex
			used[hex] = true
			white_used = white_used or white
			break


## True for "#rrggbb" (exactly 7 characters, hex digits).
static func is_hex_color(text: String) -> bool:
	return text.length() == 7 and text.begins_with("#") and Color.html_is_valid(text)


static func _shuffle(list: Array, rng: RandomNumberGenerator) -> void:
	for i in range(list.size() - 1, 0, -1):  # Fisher-Yates with the given RNG (Array.shuffle uses the global one)
		var j := rng.randi_range(0, i)
		var swap = list[i]
		list[i] = list[j]
		list[j] = swap


## "" when the deck is sound, else what is wrong. Unknown classes, hairs the class cannot wear, a
## repeated or oversized squad, or skills before the skill system exists are all rejected.
static func validate(deck: Variant, cosmetics = null) -> String:
	if not deck is Dictionary or int(deck.get("v", 0)) != 1:
		return "bad_deck"
	if not deck.get("cards") is Dictionary or not deck.get("squad") is Array:
		return "bad_deck"
	var known := classes()
	for class_id in deck["cards"]:
		if not known.has(str(class_id)):
			return "unknown_class"
		var problem := validate_card(str(class_id), deck["cards"][class_id], cosmetics)
		if not problem.is_empty():
			return problem
	for class_id in known:
		if not deck["cards"].has(class_id):
			return "missing_card"
	var squad: Array = deck["squad"]
	if squad.size() > SQUAD_MAX:
		return "bad_squad"  # (a saved 3-card squad is cut to its first card by repaired() on load)
	var seen := {}
	for class_id in squad:
		if not class_id is String or not deck["cards"].has(class_id) or seen.has(class_id):
			return "bad_squad"
		seen[class_id] = true
	return ""


static func validate_card(class_id: String, card: Variant, cosmetics = null) -> String:
	if not card is Dictionary:
		return "bad_card"
	for part in PARTS:
		if LATER_PARTS.has(part) and not card.has(part):
			continue  # an older card: the default applies
		if not card.get(part) is String:
			return "bad_card"
		if not _part_allowed(class_id, part, card[part], cosmetics):
			return "bad_card"
	if not card.get("skills") is Array or not (card["skills"] as Array).is_empty():
		return "bad_card"  # skills are not part of cards yet
	if card.has(CardProgress.PROGRESS) and not CardProgress.problem(card[CardProgress.PROGRESS]).is_empty():
		return "bad_card"
	if card.has(BUILD) and not CardBuild.shape_problem(card[BUILD]).is_empty():
		return "bad_card"  # (the build's game rules are checked by the card_build command and repaired() on load)
	return ""  # (an old card's retired "race" / "skill_tree" fields are ignored here and dropped by repaired())


static func _part_allowed(class_id: String, part: String, choice: String, cosmetics) -> bool:
	if part == "hair_color":  # Studio #hair-color is a free colour input: any #rrggbb, or "" for the default
		return choice.is_empty() or is_hex_color(choice)
	if part in ["eye_color", "skin", "iris_style"] and cosmetics == null:
		return true  # without the cosmetic lists a colour cannot be checked here (the server always has them)
	if options(class_id, part, cosmetics).has(choice):
		return true
	return part in ["eye_color", "skin"] and allows_custom_color(part, cosmetics) and choice.length() == 7 and choice.begins_with("#") and Color.html_is_valid(choice)


## Changes one thing on one card. Returns false (nothing changed) for an unknown class, part or choice.
static func set_look(deck: Dictionary, class_id: String, part: String, choice: String, cosmetics) -> bool:
	if not deck.get("cards", {}).has(class_id) or not part in PARTS:
		return false
	if not _part_allowed(class_id, part, choice, cosmetics):
		return false
	deck["cards"][class_id][part] = choice.to_lower() if choice.begins_with("#") else choice
	if part == "iris_style" and cosmetics != null:
		# index.html irisSelect: a style brings its own colour (data-color) into the eye colour.
		var tint := str(cosmetics.entry("iris_style", choice).get("color", ""))
		if not tint.is_empty():
			deck["cards"][class_id]["eye_color"] = tint.to_lower()
	return true


## Saves `build` on card `class_id` (already checked by the card_build command: CardBuild.problems). An empty build is
## stored as no build. False for an unknown card.
static func set_build(deck: Dictionary, class_id: String, build: Dictionary) -> bool:
	if not deck.get("cards", {}).has(class_id):
		return false
	var clean := CardBuild.canonical(build)
	if (clean["nodes"] as Array).is_empty() and (clean["skills"] as Array).is_empty():
		deck["cards"][class_id].erase(BUILD)
	else:
		deck["cards"][class_id][BUILD] = clean
	return true


## Sets the squad (class ids, 1..SQUAD_MAX, no repeats, every one a card the deck has).
static func set_squad(deck: Dictionary, squad: Array) -> bool:
	if squad.is_empty() or squad.size() > SQUAD_MAX:
		return false
	var seen := {}
	var clean: Array = []
	for class_id in squad:
		if not class_id is String or not deck.get("cards", {}).has(class_id) or seen.has(class_id):
			return false
		seen[class_id] = true
		clean.append(class_id)
	deck["squad"] = clean
	return true


## What the card looks like, as plain data the client dresses a model with:
## {"class", "hair", "silver", "eye_color", "skin", "makeup", "iris_style", "hair_color"}.
static func look_of(deck: Dictionary, class_id: String) -> Dictionary:
	var card: Dictionary = deck.get("cards", {}).get(class_id, {})
	return {
		"class": class_id,
		"hair": str(card.get("hair", hair_options(class_id)[0])),
		"silver": str(card.get("outfit", "none")) == "silver",
		"eye_color": str(card.get("eye_color", "")),
		"skin": str(card.get("skin", "")),
		"makeup": str(card.get("makeup", "none")),
		"iris_style": str(card.get("iris_style", LATER_PARTS["iris_style"])),
		"hair_color": str(card.get("hair_color", LATER_PARTS["hair_color"])),
	}


## The looks of the squad in order (the fighters of the next fight: player 1, then the guests).
static func squad_looks(deck: Dictionary) -> Array:
	var looks := []
	for class_id in deck.get("squad", []):
		looks.append(look_of(deck, str(class_id)))
	return looks


## Cleans a deck loaded from storage: anything missing or no longer valid falls back to the starter card. Old saves
## (Boss 2026-12-06): a card's "race" and "skill_tree" are dropped (tree points are simply gone, the level stays: the new
## build tree replaces it); looks, level and progress are kept; an empty or invalid squad gets the starter squad.
static func repaired(deck: Variant, cosmetics = null) -> Dictionary:
	var fresh := initial(cosmetics)
	if not deck is Dictionary:
		return fresh
	var saved_cards = deck.get("cards", {})
	if saved_cards is Dictionary:
		for class_id in fresh["cards"]:
			if not saved_cards.has(class_id) or not saved_cards[class_id] is Dictionary:
				continue
			var saved_card: Dictionary = (saved_cards[class_id] as Dictionary).duplicate(true)
			for field in RETIRED_FIELDS:
				saved_card.erase(field)
			if saved_card.has(CardProgress.PROGRESS):  # JSON floats or an out-of-range block: keep the card, clean its level
				saved_card[CardProgress.PROGRESS] = CardProgress.clean(saved_card[CardProgress.PROGRESS])
			if saved_card.has(BUILD):  # bad data: unknown ids dropped, the tree trimmed to a connected allocation within the level's points
				var level := CardProgress.level_of({"cards": {class_id: saved_card}}, class_id)
				var clean := CardBuild.repaired(saved_card[BUILD], class_id, level)
				if (clean["nodes"] as Array).is_empty() and (clean["skills"] as Array).is_empty():
					saved_card.erase(BUILD)
				else:
					saved_card[BUILD] = clean
			if validate_card(class_id, saved_card, cosmetics).is_empty():
				fresh["cards"][class_id] = saved_card
	if deck.get("squad") is Array and set_squad(fresh, (deck["squad"] as Array).slice(0, SQUAD_MAX)):
		return fresh  # (a bigger saved squad keeps its first SQUAD_MAX cards, director 2026-12-08: two on the field)
	fresh["squad"] = fallback_squad(fresh)
	return fresh
