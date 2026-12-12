extends RefCounted
## The pilot streak has to sweep the way the weapon sweeps (Boss 2026-12-12). The sign comes from the posed
## blade (or the dagger/spear shaft), projected through the fight camera. It is compared with the mirror the
## presenter writes onto the gesture. A fixed mirror fails on the set whose swing goes the other way.

const InkSwing := preload("res://client/vfx/ink_swing.gd")
const InkRecipe := preload("res://client/vfx/ink_recipe.gd")
const FACINGS := [Vector2(0, 1), Vector2(1, 0), Vector2(0, -1)]


func run(ctx) -> void:
	var ink = InkRecipe.load_default()
	ctx.check("the fight presenter dresses pilot streaks from the measured swing",
		FileAccess.get_file_as_string("res://client/vfx/build_skill_vfx.gd").contains("InkSwing.dress("))
	var presenter := FileAccess.get_file_as_string("res://client/vfx/build_skill_vfx.gd")
	ctx.check("thunder's mark is played at the cast, and the telegraph is still scheduled",
		presenter.contains("_has_flip(") and presenter.contains("_later(tele"))
	ctx.check("a shot leaves the hand at release", presenter.contains("release_offset(") and presenter.contains("_launch.bind("))
	InkSwing._paths.clear()
	InkSwing._release.clear()
	for set_id in InkSwing.SETS:
		for skill in InkSwing.skill_ids():
			_one(ctx, ink, skill, set_id)


func _one(ctx, ink, skill: String, set_id: String) -> void:
	var pts: Array = InkSwing.tip_path(skill, set_id)
	var travel := InkSwing.travel_of(pts)
	var chord := InkSwing.chord_of(pts)
	var drop := InkSwing.drop_of(pts)
	var rel := InkSwing.release_time(skill, set_id)
	ctx.check("%s %s: the sampler posed a real tip path (travel %.2f, %d pts)" % [set_id, skill, travel, pts.size()],
		pts.size() >= 6 and travel > 0.35)
	var matched := 0
	var missed := ""
	for facing in FACINGS:
		var layers: Array = ink.compose(skill, _gesture_part(ink, skill), {"pilot": true})["layers"]
		InkSwing.dress(layers, skill, set_id, facing)
		var want := InkSwing.screen_sign(pts, atan2(facing.x, facing.y))
		var got := InkSwing.vfx_sign(layers, skill)
		if want == 0:
			continue
		if got == want:
			matched += 1
		else:
			missed = "facing %s screen %d vfx %d" % [facing, want, got]
		var placed := _placed_angle(layers)
		var weapon := _weapon_angle(pts, atan2(facing.x, facing.y))
		if want != 0:
			ctx.check("%s %s facing %s: the stroke starts on the weapon tip (placed %.0f weapon %.0f)" % [set_id, skill, facing, rad_to_deg(placed), rad_to_deg(weapon)],
				absf(wrapf(placed - weapon, -PI, PI)) < 0.08)
	var direction_ok := missed.is_empty() and (chord < InkSwing.CHORD_MIN or matched > 0)
	ctx.check("%s %s: VFX sweep matches the weapon (chord %.2f matched %d %s)" % [set_id, skill, chord, matched, missed], direction_ok)
	var gesture_layers: Array = ink.compose(skill, _gesture_part(ink, skill), {"pilot": true})["layers"]
	InkSwing.dress(gesture_layers, skill, set_id, Vector2(0, 1))
	var paper_layers: Array = ink.compose(skill, _paper_part(ink, skill), {"pilot": true})["layers"]
	InkSwing.dress(paper_layers, skill, set_id, Vector2(0, 1))
	var seconds := _flip_seconds(gesture_layers)
	var paper_delay := _delay_of(paper_layers, "paper")
	var stamp_delay := _delay_of(paper_layers, "stamp")
	ctx.check("%s %s: the full mark and the flash land on the release (%.3f s, gesture %.3f, flash %.3f)" % [set_id, skill, rel, seconds * 0.30, paper_delay],
		absf(seconds * 0.30 - rel) < 0.02 and absf(paper_delay - rel) < 0.02 and absf(stamp_delay - rel) < 0.02)
	if chord < InkSwing.CHORD_MIN and drop > 0.15:
		var height := InkSwing.mark_height(gesture_layers)
		ctx.check("%s %s: the plunge descends and the mark stays above the floor (drop %.2f, height %.2f)" % [set_id, skill, drop, height],
			height >= InkSwing.FLOOR_Y - 0.001)
	else:
		ctx.check("%s %s: a wide swing keeps a readable turn on the fight camera" % [set_id, skill], matched > 0)


## What ink_pilot.gdshader does with spin and mirror, measured by rendering the cell.
## +spin turns the picture counter-clockwise. An x-flip sends angle a to PI - a first.
func _placed_angle(layers: Array) -> float:
	for layer in layers:
		if str(layer.get("type")) != "flip" or not str(layer.get("book", "")).contains("gesture"):
			continue
		var art := float(InkSwing.ART_START.get(str(layer.get("book", "")), 0.0))
		var mirror := float(layer.get("mirror", 1.0))
		var spin := float(layer.get("spin", 0.0))
		var shown := art + spin if mirror >= 0.0 else PI - art - spin
		return wrapf(shown, -PI, PI)
	return 0.0


func _weapon_angle(pts: Array, yaw: float) -> float:
	var flat: Array = InkSwing._project(pts, yaw)
	if flat.is_empty():
		return 0.0
	var center := Vector2.ZERO
	for p in flat:
		center += p
	center /= float(flat.size())
	var start: Vector2 = flat[0] - center
	return atan2(start.y, start.x)


func _gesture_part(ink, skill: String) -> String:
	return str(ink.pilot.get("skills", {}).get(skill, {}).get("gesture_part", "swing"))


func _paper_part(ink, skill: String) -> String:
	return str(ink.pilot.get("skills", {}).get(skill, {}).get("stamp_part", "hit"))


func _flip_seconds(layers: Array) -> float:
	for layer in layers:
		if str(layer.get("type")) == "flip" and str(layer.get("book", "")).contains("gesture"):
			return float(layer.get("seconds", 0.0))
	return -1.0


func _delay_of(layers: Array, kind: String) -> float:
	for layer in layers:
		if kind == "paper" and str(layer.get("type")) == "paper":
			return float(layer.get("delay", -1.0))
		if kind == "stamp" and str(layer.get("type")) == "flip" and str(layer.get("book", "")).contains("stamp"):
			return float(layer.get("delay", -1.0))
	return -1.0
