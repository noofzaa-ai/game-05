extends RefCounted
## The Summoner's saved look (Boss 2026-12-15). Stored in Profile.appearance under summoner_* keys and
## changed only by the appearance command. An outfit is wearable only when Gacha.summoner_outfits says so
## (the default outfit, plus anything the account owns). Hair, eyes and skin are free.

const SUMMONER_PATH := "res://data/cosmetics/summoner.json"
const SKIN_PATH := "res://data/cosmetics/skin_tones.json"
const IRIS_PATH := "res://data/cosmetics/iris_styles.json"
const HAIR_COLORS_PATH := "res://data/cosmetics/starter_hair_colors.json"
const Gacha := preload("res://logic/gacha.gd")

static var _summoner: Dictionary = {}
static var _skins: Array = []
static var _skin_default := "natural"
static var _irises: Array = []
static var _hair_colors: Array = []


static func summoner() -> Dictionary:
	if _summoner.is_empty():
		_summoner = _read(SUMMONER_PATH)
	return _summoner


static func hairs() -> Array:
	var out: Array = []
	for row in summoner().get("hairs", []):
		var letter := str(row.get("letter", ""))
		if not letter.is_empty():
			out.append({"id": letter, "name": str(row.get("name", letter))})
	return out


static func hair_colors() -> Array:
	if _hair_colors.is_empty():
		for row in _read(HAIR_COLORS_PATH).get("colors", []):
			var hex := str(row.get("color", "")).to_lower()
			if _hex(hex):
				_hair_colors.append({"id": hex, "name": str(row.get("id", hex)), "color": hex})
		var fallback := str(summoner().get("default_hair_color", "")).to_lower()
		if _hex(fallback):
			var have := false
			for row in _hair_colors:
				if str(row["id"]) == fallback:
					have = true
			if not have:
				_hair_colors.append({"id": fallback, "name": "default", "color": fallback})
	return _hair_colors


## Studio iris styles (iris_styles.json) plus the summoner's own eyes. Ids stay strings ("11").
static func eyes() -> Array:
	if _irises.is_empty():
		for row in _read(IRIS_PATH).get("styles", []):
			var id := str(row.get("id", ""))
			if id.is_valid_int():
				_irises.append({"id": id, "name": str(row.get("name", id)), "color": str(row.get("color", ""))})
		for row in summoner().get("eyes", []):
			var id := str(int(row.get("style", -1)))
			if id == "-1" or _has_id(_irises, id):
				continue
			_irises.append({"id": id, "name": str(row.get("name", id)), "color": str(row.get("color", ""))})
	return _irises


static func skins() -> Array:
	if _skins.is_empty():
		var root := _read(SKIN_PATH)
		_skin_default = str(root.get("default", "natural"))
		for row in root.get("colors", []):
			var id := str(row.get("id", ""))
			if not id.is_empty():
				_skins.append({"id": id, "name": str(row.get("name", id)), "color": str(row.get("color", ""))})
	return _skins


## Writes one summoner_* part. False (and no change) for an unknown choice or an outfit the account cannot wear.
static func choose(profile, part: String, choice: String) -> bool:
	if profile == null:
		return false
	var id := choice.strip_edges()
	match part:
		"summoner_hair":
			if not _has_id(hairs(), id):
				return false
		"summoner_hair_color":
			id = id.to_lower()
			if not _hex(id):
				return false
		"summoner_iris":
			if not _has_id(eyes(), id):
				return false
		"summoner_skin":
			id = id.to_lower() if _hex(id.to_lower()) else id
			if not _hex(id) and not _has_id(skins(), id):
				return false
		"summoner_outfit":
			if not Gacha.summoner_outfits(profile).has(id):
				return false
		"summoner_made":
			if id != "1":
				return false
		_:
			return false
	profile.appearance[part] = id
	return true


## A new player who has not confirmed a Summoner yet. A finished tutorial (or a save with no tutorial block) skips it.
static func needs_creation(profile) -> bool:
	if profile == null or str(profile.appearance.get("summoner_made", "")) == "1":
		return false
	if not ("tutorial" in profile) or not profile.tutorial is Dictionary:
		return false
	var Tutorial := preload("res://logic/tutorial.gd")
	return Tutorial.current(profile) != Tutorial.DONE


## The look to show: saved parts, else the summoner.json defaults. Outfit falls back when it is not wearable.
static func look_of(profile) -> Dictionary:
	skins()
	var data := summoner()
	var hair := str(data.get("default_hair", "e"))
	var tint := str(data.get("default_hair_color", "#6b4226")).to_lower()
	var iris := int(data.get("default_iris", 11))
	var outfit := str(data.get("default_outfit", "academy"))
	var skin_id := _skin_default
	if profile != null:
		var saved: Dictionary = profile.appearance
		var picked_hair := str(saved.get("summoner_hair", ""))
		if _has_id(hairs(), picked_hair):
			hair = picked_hair
		var picked_tint := str(saved.get("summoner_hair_color", "")).to_lower()
		if _hex(picked_tint):
			tint = picked_tint
		var picked_iris := str(saved.get("summoner_iris", ""))
		if _has_id(eyes(), picked_iris):
			iris = int(picked_iris)
		var picked_skin := str(saved.get("summoner_skin", ""))
		if _hex(picked_skin.to_lower()) or _has_id(skins(), picked_skin):
			skin_id = picked_skin.to_lower() if _hex(picked_skin.to_lower()) else picked_skin
		var picked_outfit := str(saved.get("summoner_outfit", ""))
		if Gacha.summoner_outfits(profile).has(picked_outfit):
			outfit = picked_outfit
	return {
		"hair": hair,
		"hair_color": tint,
		"iris": iris,
		"skin_id": skin_id,
		"skin": _skin_color(skin_id),
		"outfit": outfit,
		"made": profile != null and str(profile.appearance.get("summoner_made", "")) == "1",
	}


static func skin_color(id: String) -> Color:
	return _skin_color(id)


static func _skin_color(id: String) -> Color:
	if _hex(id.to_lower()):
		return Color(id)
	for row in skins():
		if str(row["id"]) == id and Color.html_is_valid(str(row.get("color", ""))):
			return Color(str(row["color"]))
	return Color("ddbfae")


static func _has_id(rows: Array, id: String) -> bool:
	for row in rows:
		if str(row.get("id", "")) == id:
			return true
	return false


static func _hex(value: String) -> bool:
	return value.length() == 7 and value.begins_with("#") and Color.html_is_valid(value)


static func _read(path: String) -> Dictionary:
	var text := FileAccess.get_file_as_string(path) if FileAccess.file_exists(path) else ""
	var parsed = JSON.parse_string(text) if not text.is_empty() else null
	return parsed if parsed is Dictionary else {}
