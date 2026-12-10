extends RefCounted
## Finds the models of items: the model team's register (art/items/item_manifest.json) maps an
## asset_id to its .glb, and the item catalog (logic/item_catalog.gd) maps an item to its asset_id.
## looks() turns what a character wears into what CharacterModel.dress() shows.
## An asset that is missing or not "ready" gives "" (the caller shows its stand-in instead).

const MANIFEST_PATH := "res://art/items/item_manifest.json"
## Shown on an empty shirt / pants slot (Boss 2026-10-06: the basic clothes are not items).
const EMPTY_LOOKS := {} # The Studio body supplies the base; old garments use an incompatible rig.
## The equipment slots that show a model on the body.
const BODY_SLOTS: Array[String] = ["shirt", "armband", "pants", "shoes"]  ## no hat slot (Boss 2026-11-13)

const CosmeticOptions := preload("res://logic/cosmetic_options.gd")
const CardDeck := preload("res://logic/card_deck.gd")
const Profile := preload("res://logic/profile.gd")
## Weapon families with a clip set of their own (animator 2026-12-10: dual daggers, spear): data/motions/<set>.json
## "families". Display only: the clips the Studio model plays. Logic (class pilot, class skills) keeps CardDeck.motion_class.
const MOTION_FOLDER := "res://data/motions/"
static var _motion_sets := {}

static var _by_id: Dictionary = {}
static var _cosmetics: RefCounted
static var _loaded := false


static func entry(asset_id: String) -> Dictionary:
	if not _loaded:
		_loaded = true
		if FileAccess.file_exists(MANIFEST_PATH):
			var data = JSON.parse_string(FileAccess.get_file_as_string(MANIFEST_PATH))
			if typeof(data) == TYPE_DICTIONARY:
				for asset in data.get("items", []):
					_by_id[str(asset.get("id", ""))] = asset
	return _by_id.get(asset_id, {})


## The resource path of a ready asset (or of an archived one too, with `archived_ok`), or "".
static func path(asset_id: String, archived_ok: bool = false) -> String:
	if asset_id.begins_with("res://art/armor/"):
		return asset_id if ResourceLoader.exists(asset_id) else ""
	var asset := entry(asset_id)
	var file := str(asset.get("asset_path", ""))
	var usable: bool = asset.get("status", "") == "ready" or (archived_ok and asset.get("status", "") == "archived")
	if not usable or file.is_empty() or not ResourceLoader.exists(file):
		return ""
	return file


## A catalog fallback field as an ordered list of paths: race gear writes "first|second|..." (tools/items/build_race_gear.py:
## the race x class file, then the race's shared interim file, then the class armour); the first file that exists wins.
static func chain(field: String) -> PackedStringArray:
	var result := PackedStringArray()
	for part in field.split("|", false):
		if not part.strip_edges().is_empty():
			result.append(part.strip_edges())
	return result


## The model file a catalog armour piece shows: its own asset_path, else the first existing fallback, else "".
## Class armour (Boss 2026-11-16) writes "{race}" in its paths: the look is the wearing card's race (`race`, "" = DEFAULT_RACE).
const DEFAULT_RACE := "human"


## The art folder key a card's gear shows (logic/card_deck.gd gear_art: the class's own "race_<key>" art, fixed per class
## since the races were removed, Boss 2026-12-06): `card` of `profile`, "" = the lead card; "" without a profile (the
## default art then applies). The name stays for the many art call sites.
static func card_race(profile, card: String = "") -> String:
	if profile == null or not "card_deck" in profile:
		return ""
	return preload("res://logic/card_deck.gd").gear_art(card if not card.is_empty() else str(profile.lead_card()))


static func with_race(text: String, race: String) -> String:
	return text.replace("{race}", race if not race.is_empty() else DEFAULT_RACE)


## The race whose outfit a piece of CLASS armour shows (Boss 2026-11-17: "the outfit follows the class; the race only changes the head").
## A Viking card on Great Sword and an Elf card on Great Sword wear the same Great Sword outfit (the delivered outfit of the class's
## own race: Great Sword = the Viking files); only the head differs. Anything that is not class armour keeps `race`.
static func outfit_race(info: Dictionary, race: String) -> String:
	var asset_id := str(info.get("asset_id", ""))
	if not asset_id.begins_with("armour_"):
		return race
	var rest := asset_id.trim_prefix("armour_")
	var cut := rest.rfind("_")
	var class_race := CardDeck.gear_art(rest.substr(0, cut)) if cut > 0 else ""
	return class_race if not class_race.is_empty() else race


## The level-15 look of a class armour piece (Boss 2026-11-16, art/armor/race_shared/<race>_<slot>_lv15.glb, split by
## tools/items/split_race_outfits_lv15.py): the file for the wearing card's race, "" for anything that is not class armour.
static func lv15_path(info: Dictionary, race: String, icon: bool = false) -> String:
	if not str(info.get("asset_id", "")).begins_with("armour_") or str(info.get("slot", "")).is_empty():
		return ""
	var look := with_race("{race}", outfit_race(info, race))
	var folder := "res://art/armor/race_shared/"
	return folder + ("icon-%s_%s_lv15.png" % [look, info["slot"]] if icon else "%s_%s_lv15.glb" % [look, info["slot"]])


## `starter`: the starter white kit (instance ids "starter-...") keeps the old starter look.
## The level-15 look of a race weapon or race shield file (Boss delivery 2026-11-17, tools/items/split_race_weapons_lv15.py):
## res://art/weapons/race_<race>/<name>.glb -> <name>_lv15.glb (icon-<name>.png -> icon-<name>_lv15.png), "" if it is no race
## weapon path or the file does not exist (the caller keeps the interim MID file).
static func lv15_weapon(path_text: String) -> String:
	if not path_text.begins_with("res://art/weapons/race_") or path_text.contains("_lv15"):
		return ""
	var dot := path_text.rfind(".")
	if dot < 0:
		return ""
	var candidate := path_text.substr(0, dot) + "_lv15" + path_text.substr(dot)
	return candidate if ResourceLoader.exists(candidate) else ""


static func armor_file(info: Dictionary, race: String = "", starter: bool = false) -> String:
	race = outfit_race(info, race)  # class armour: the class's outfit, whatever the card's race
	if not starter:
		var lv15 := lv15_path(info, race)
		if not lv15.is_empty() and ResourceLoader.exists(lv15):
			return lv15
	var file := with_race(str(info.get("asset_path", "")), race)
	if not file.is_empty() and ResourceLoader.exists(file):
		return file
	for fallback in chain(with_race(str(info.get("fallback_asset_path", "")), race)):
		if ResourceLoader.exists(fallback):
			return fallback
	return path(str(info.get("asset_id", "")))


## The inventory icon of a catalog item (`catalog`: ItemCatalog), or null (draw the slot's shape).
static func icon(item, catalog, race: String = "") -> Texture2D:
	return null if item == null else icon_for_id(item.item_id, catalog, race, str(item.id).begins_with("starter-"))


## The same for a catalog item id ("" or unknown: null).
static func icon_for_id(item_id: String, catalog, race: String = "", starter: bool = false) -> Texture2D:
	if catalog == null or item_id.is_empty():
		return null
	var info: Dictionary = catalog.entry(item_id)
	race = outfit_race(info, race)
	if not starter:
		var lv15_icon := lv15_path(info, race, true)
		if not lv15_icon.is_empty() and ResourceLoader.exists(lv15_icon): return load(lv15_icon) as Texture2D
	var native_icon := with_race(str(info.get("icon_path","")), race)
	if not starter:
		# Boss 2026-12-08: weapons and shields have two catalog tiers (race_<art>_<x> level 1, + _lv15 level 15) that name
		# their own file; only a legacy level-15 entry without its own _lv15 path still swaps to the level-15 icon
		var lv15_weapon_icon := lv15_weapon(native_icon) if int(info.get("req_level", 1)) >= 15 else ""
		if not lv15_weapon_icon.is_empty(): return load(lv15_weapon_icon) as Texture2D
	if not native_icon.is_empty() and ResourceLoader.exists(native_icon): return load(native_icon) as Texture2D
	for fallback_icon in chain(with_race(str(info.get("fallback_icon_path", "")), race)):  # race gear before the Studio icon lands (docs/art/race_gear_handoff.md)
		if ResourceLoader.exists(fallback_icon): return load(fallback_icon) as Texture2D
	return null  # the old art/items/icons folder is gone with the legacy items (Boss 2026-11-13)


## The choices of looks the game offers (data/cosmetics), read once.
static func cosmetics() -> RefCounted:
	if _cosmetics == null:
		_cosmetics = CosmeticOptions.load_default()
		if not _cosmetics.is_valid():
			push_warning("cosmetics data: %s" % [_cosmetics.errors])
	return _cosmetics


## What the player's chosen looks (Profile.appearance: part -> id) mean for CharacterModel.set_appearance():
## {"skin": Color, "hair": Color, "hair_natural": bool (styles keep their own colors), "face" and
## "hair_style": path ("" = the body's own), "face_replaces_head" / "face_hides_hair": bool (whole
## replacement heads, from the model team's register)}.
## The model's appearance for one class card's look (card_deck.look_of): the card's own hair, hair colour, outfit,
## eyes, skin, makeup and iris style on top of `base` (the account's appearance).
static func card_appearance(look: Dictionary, base: Dictionary) -> Dictionary:
	var result := base.duplicate(true)
	var picks: Dictionary = result.get("choices", {}).duplicate()
	result["studio_hair"] = str(look.get("hair", "a"))
	result["studio_silver"] = bool(look.get("silver", false))
	var parts: Dictionary = cosmetics().resolve({"eye_color": look.get("eye_color", ""), "skin": look.get("skin", "")})
	if parts.has("eye_color"):
		result["eye_color"] = Color(parts["eye_color"]["color"])
		result["eye_color_id"] = str(parts["eye_color"]["id"])
	if parts.has("skin"):
		result["skin"] = Color(parts["skin"]["color"])
		picks["skin"] = str(parts["skin"]["id"])
	picks["makeup"] = str(look.get("makeup", "none"))
	result["iris_style"] = int(str(look.get("iris_style", "0")))
	# Studio #hair-color: a card colour replaces the hair material colour (index.html updateColors); "" keeps
	# the hair's Studio default (#6f657f for A/B, white for C-G whose colour is in the file).
	var hair_hex := str(look.get("hair_color", ""))
	if hair_hex.length() == 7 and hair_hex.begins_with("#") and Color.html_is_valid(hair_hex):
		result["hair"] = Color(hair_hex)
		result["hair_natural"] = false
	else:
		result.erase("hair")
		result["hair_natural"] = true
	result["choices"] = picks
	return result


static func appearance(chosen: Dictionary) -> Dictionary:
	var parts: Dictionary = cosmetics().resolve(chosen)
	var resolved_choices := chosen.duplicate(true)
	for part in parts:
		if parts[part] is Dictionary and parts[part].has("id"):
			resolved_choices[part] = parts[part]["id"]
	var result := {"choices": resolved_choices}
	if parts.has("skin"):
		result["skin"] = Color(parts["skin"]["color"])
	if parts.has("hair_color"):
		result["hair"] = Color(parts["hair_color"]["color"])
		result["hair_natural"] = parts["hair_color"].get("natural", false)
	if parts.has("eye_color"):
		result["eye_color"] = Color(parts["eye_color"]["color"])
		result["eye_color_id"] = str(parts["eye_color"]["id"])
	result["blink_mode"] = "auto"
	return result


## The clip set the Studio model plays for weapon family `family`: its own set (data/motions "families": dagger ->
## dual_dagger, spear -> spear) else the class whose motion_families hold it (CardDeck.motion_class), "" if none.
static func motion_for(family: String) -> String:
	if _motion_sets.is_empty():
		_motion_sets["_"] = true
		for file in DirAccess.get_files_at(MOTION_FOLDER):
			if file.ends_with(".json"):
				var parsed = JSON.parse_string(FileAccess.get_file_as_string(MOTION_FOLDER + file))
				if parsed is Dictionary:
					for f in parsed.get("families", []):
						_motion_sets[str(f)] = file.get_basename()
	if _motion_sets.has(family) and family != "_":
		return str(_motion_sets[family])
	return CardDeck.motion_class(family)


## The weapon families' own clip sets (data/motions ids).
static func motion_sets() -> Array:
	var out := []
	for file in DirAccess.get_files_at(MOTION_FOLDER):
		if file.ends_with(".json"):
			out.append(file.get_basename())
	return out


## What a character wearing `loadout` looks like:
## {"weapon": {"path", "family", "style", "motion"}, "hat"/"shirt"/...: path or "", "hide_hair": bool}.
## `catalog` is the ItemCatalog; `style` the combat style used when no weapon is worn (its stand-in model's name).
## Boss 2026-12-10 classless builds: the WORN weapon is drawn whatever the card, and its family (= the build kit's,
## CardBuild.weapon_of) is weapon.family/style; weapon.motion is the class file whose clips that family plays
## (motion_for: blade -> sword_shield, greatsword/hammer -> greatsword, longbow, magic; dagger -> dual_dagger, spear -> spear).
static func looks(loadout, catalog, style: String, race: String = "") -> Dictionary:
	var result := {"weapon": {"path": "", "family": style, "style": style, "motion": motion_for(style)}, "hide_hair": false, "refine": {}, "armor_styles": {}}
	for slot_id in BODY_SLOTS:
		result[slot_id] = path(EMPTY_LOOKS.get(slot_id, ""))
	if loadout == null:
		return result
	var weapon = loadout.item_at("weapon", 0)
	if weapon != null and not weapon.destroyed and not str(weapon.weapon_type).is_empty():
		var family := str(weapon.weapon_type)
		result["weapon"] = {"path": "", "family": family, "style": family, "motion": motion_for(family)}
		if Profile.dual_wield(family):
			result["weapon"]["dual"] = true  # a pair, one in each hand (the dagger file holds both): no shield is drawn
		var asset_id: String = catalog.entry(weapon.item_id).get("asset_id", "")
		var own := str(catalog.entry(weapon.item_id).get("asset_path", ""))  # a race weapon's Studio file, when it exists
		var own_lv15 := lv15_weapon(own) if not str(weapon.id).begins_with("starter-") and catalog.req_level(weapon.item_id) >= 15 else ""  # tier 1 keeps its look (Boss 2026-12-08)
		result["weapon"]["path"] = own_lv15 if not own_lv15.is_empty() else (own if own.begins_with("res://art/weapons/") and ResourceLoader.exists(own) else path(asset_id))
		result["refine"]["weapon"] = weapon.refine_level
	for slot_id in BODY_SLOTS:
		var item = loadout.item_at(slot_id, 0)
		if item == null or item.destroyed:
			continue
		var asset_id: String = catalog.entry(item.item_id).get("asset_id", "")
		result["refine"][slot_id] = item.refine_level
		var file := armor_file(catalog.entry(item.item_id), race, str(item.id).begins_with("starter-"))  # race gear: race x class file, else the race's shared file, else the class look
		if file.is_empty():
			continue  # a plain piece (no catalog look) keeps the empty-slot look
		result["armor_styles"][slot_id] = str(catalog.entry(item.item_id).get("source_style",""))
		result[slot_id] = file
		result["refine"][slot_id] = item.refine_level
		if slot_id == "hat" and entry(asset_id).get("hide_hair", false):
			result["hide_hair"] = true
	# The off-hand shield (Sword & Shield only, Boss 2026-11-11): {} = empty slot (the model shows the class's own).
	var shield = loadout.item_at("offhand", 0) if loadout.has_method("item_at") else null
	if shield != null and not shield.destroyed:
		var info: Dictionary = catalog.entry(shield.item_id)
		var shield_file := str(info.get("asset_path", ""))
		if shield_file.is_empty():
			shield_file = path(str(info.get("asset_id", "")))
		if not shield_file.is_empty() and not ResourceLoader.exists(shield_file):
			shield_file = ""
		var shield_lv15 := lv15_weapon(shield_file) if not str(shield.id).begins_with("starter-") and catalog.req_level(shield.item_id) >= 15 else ""
		if not shield_lv15.is_empty():
			shield_file = shield_lv15
		result["offhand"] = {"item_id": shield.item_id, "asset_id": str(info.get("asset_id", "")), "procedural": bool(info.get("procedural", false)), "path": shield_file, "refine_level": shield.refine_level}
		result["refine"]["offhand"] = shield.refine_level
	else:
		result["offhand"] = {}
	return result
