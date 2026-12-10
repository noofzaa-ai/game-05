extends RefCounted
## Build-system skills on the body (animator 2026-12-10; Boss: every build skill cast plays a body motion synced with
## its VFX). Pure display math over data/build/skill_anims.json: which studio05 clip segments a hero plays for a
## "build_cast" event (logic/build/live_fight.gd), picked by the skill and the weapon actually held, and the pose at a
## moment of it (the class-skill segment format and chain() of client/skills/class_skill_motion.gd). The sim resolves
## the cast in the tick it raises the event and the VFX starts there, so each motion is a short anticipation into its
## release frame (release_s after the event), then the follow-through. Nothing here changes the fight.

const ClassSkillMotion := preload("res://client/skills/class_skill_motion.gd")
const CardDeck := preload("res://logic/card_deck.gd")
const PATH := "res://data/build/skill_anims.json"

static var _data: Dictionary = {}


static func data() -> Dictionary:
	if _data.is_empty():
		var parsed = JSON.parse_string(FileAccess.get_file_as_string(PATH))
		_data = parsed if parsed is Dictionary else {}
	return _data


## The clip set a hero plays a build skill with: the set of the weapon family actually held (`weapon`: Fighter.style /
## catalog weapon_type -> logic/card_deck.gd motion_class, the set the Studio model plays its basics with), else the
## card's class `card_class`. Always one of the sets (the four classes + the weapon families' own: dual_dagger, spear).
static func set_for(weapon: String, card_class: String) -> String:
	var sets: Dictionary = data().get("sets", {})
	var held := preload("res://client/item_assets.gd").motion_for(weapon)
	if sets.has(held):
		return held
	return card_class if sets.has(card_class) else "sword_shield"


## {set, family, segs, note} for skill `skill` in clip set `set_id`. A skill with no family (a new skill not in the data
## yet) or a family the set lacks falls back to the set's "neutral" cast motion: never empty for a known set.
static func motion(skill: String, set_id: String) -> Dictionary:
	var d := data()
	var sets: Dictionary = d.get("sets", {})
	if not sets.has(set_id):
		return {}
	var spec: Dictionary = sets[set_id]
	var family := str(spec.get("skills", {}).get(skill, d.get("skills", {}).get(skill, "neutral")))
	var motions: Dictionary = spec.get("motions", {})
	if not motions.has(family):
		family = "neutral"
	var entry: Dictionary = motions.get(family, {})
	return {"set": set_id, "family": family, "segs": entry.get("segs", []), "note": str(entry.get("note", ""))}


## The seconds from the event to the release mark (the end of the segment that carries one), and the whole length.
static func release_of(segs: Array) -> float:
	var at := 0.0
	for seg in segs:
		at += (float(seg[2]) - float(seg[1])) / float(seg[3])
		if not (seg[4] as Array).is_empty():
			return at
	return 0.0


static func length_of(segs: Array) -> float:
	return ClassSkillMotion.length_of(segs)


## A triggered cast (trigger rune / Energy: no lock, the hero keeps acting) plays the motion faster and cut short:
## the anticipation and release, then a short settle (triggered_max_s of follow-through at most).
static func triggered(segs: Array) -> Array:
	var d := data()
	var speed := float(d.get("triggered_speed", 1.5))
	var out: Array = []
	var left := float(d.get("triggered_max_s", 0.5))
	var released := false
	for seg in segs:
		var s: Array = (seg as Array).duplicate(true)
		s[3] = float(s[3]) * speed
		if released:
			var span := (float(s[2]) - float(s[1])) / float(s[3])
			if span > left:
				s[2] = float(s[1]) + left * float(s[3])
			left -= minf(span, left)
		out.append(s)
		if not (seg[4] as Array).is_empty():
			released = true
		if released and left <= 0.0:
			break
	return out


## The pose `elapsed` seconds into the motion: {"clip", "time", "from"?, "from_time"?, "weight"?} ({} after its end).
static func frame(segs: Array, elapsed: float) -> Dictionary:
	if segs.is_empty() or elapsed < 0.0 or elapsed > length_of(segs):
		return {}
	return ClassSkillMotion.chain(segs, elapsed, float(data().get("blend", 0.06)))
