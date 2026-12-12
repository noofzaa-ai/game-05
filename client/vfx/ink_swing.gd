extends RefCounted
## Painted ink follows the weapon (Boss 2026-12-12). Samples the hand or the blade across the cast's release
## window and turns that path into the flipbook's spin, mirror, height and timing. Display only. The rig and the
## GLBs are not modified. Dagger and spear have no class mesh once their motion set is on, so the tip is a shaft
## along the bone axis that sits farthest from the hips at rest. The same functions feed the fight and the test.

const Motion := preload("res://client/skills/build_skill_motion.gd")
const ItemAssets := preload("res://client/item_assets.gd")
const InkRecipe := preload("res://client/vfx/ink_recipe.gd")
const SETS: Array[String] = ["sword_shield", "greatsword", "longbow", "magic", "dual_dagger", "spear"]
const BODY := {"dual_dagger": "sword_shield", "spear": "greatsword"}
## Painted stroke, keyed by the gesture book (y up, 0 = screen right, CCW positive). The recipe books fill these.
static var ART_SIGN := {
	"wide_reap_gesture": -1,
	"thunder_seal_gesture": -1,
	"crater_drop_gesture": 1,
}
static var ART_START := {
	"wide_reap_gesture": -0.733,
	"thunder_seal_gesture": 0.690,
	"crater_drop_gesture": 0.0,
}
static var ORIGIN := {
	"wide_reap_gesture": "sweep",
	"thunder_seal_gesture": "tip",
	"crater_drop_gesture": "sweep",
}
const FULL_AT := 0.30  ## life at which frame 2 of an 8-frame sheet is the full mark
const FLOOR_Y := 0.18
const CHORD_MIN := 0.22
const SHAFT := 0.45
## The goblin fight camera (client/camera_rig.gd ARENA_VIEW). A closer shot along this same axis keeps the sweep.
const CAM_OFFSET := Vector3(0.0, 16.5, 14.0)
const CAM_LOOK := Vector3(0.0, -0.5, 0.0)

static var _paths: Dictionary = {}
static var _release: Dictionary = {}
static var _art_ready := false
static var _skills: Array[String] = []


static func skill_ids() -> Array[String]:
	_ensure_art()
	return _skills


static func _ensure_art() -> void:
	if _art_ready:
		return
	_art_ready = true
	var pilot: Dictionary = InkRecipe.shared().pilot
	var books = pilot.get("books", {})
	var skills = pilot.get("skills", {})
	if typeof(books) == TYPE_DICTIONARY:
		for kind in books:
			var b: Dictionary = books[kind]
			var gesture := str(b.get("gesture", ""))
			if gesture.is_empty():
				continue
			ART_SIGN[gesture] = int(b.get("sign", ART_SIGN.get(gesture, -1)))
			ART_START[gesture] = float(b.get("start", ART_START.get(gesture, 0.0)))
			ORIGIN[gesture] = str(b.get("origin", ORIGIN.get(gesture, "sweep")))
	_skills.clear()
	if typeof(skills) == TYPE_DICTIONARY:
		for name in skills:
			_skills.append(str(name))
	if _skills.is_empty():
		_skills = ["wide_reap", "thunder_seal", "crater_drop"]


static func gesture_book(skill: String) -> String:
	_ensure_art()
	var pilot: Dictionary = InkRecipe.shared().pilot
	var skills = pilot.get("skills", {})
	var books = pilot.get("books", {})
	if typeof(skills) != TYPE_DICTIONARY or not (skills as Dictionary).has(skill):
		return ""
	var kind := str((skills as Dictionary)[skill].get("book", ""))
	if typeof(books) != TYPE_DICTIONARY or not (books as Dictionary).has(kind):
		return ""
	return str((books as Dictionary)[kind].get("gesture", ""))


static func tip_path(skill: String, set_id: String) -> Array:
	var key := "%s|%s" % [set_id, skill]
	if not _paths.has(key):
		_measure_set(set_id)
	return _paths.get(key, [])


static func release_time(skill: String, set_id: String) -> float:
	var key := "%s|%s" % [set_id, skill]
	if not _release.has(key):
		_measure_set(set_id)
	return float(_release.get(key, 0.12))


## Model-space point the gesture sits on, turned into the world by the fighter's yaw. Shots leave from here.
static func release_offset(skill: String, set_id: String, facing: Vector2) -> Vector3:
	var pts := tip_path(skill, set_id)
	if pts.is_empty():
		return Vector3(0.0, 1.1, 0.0)
	var focus := _focus(pts, str(ORIGIN.get(gesture_book(skill), "sweep")))
	var aim := facing if facing.length() > 0.001 else Vector2(0.0, 1.0)
	return Basis(Vector3.UP, atan2(aim.x, aim.y)) * focus


static func travel_of(pts: Array) -> float:
	var travel := 0.0
	for i in range(1, pts.size()):
		travel += (pts[i] as Vector3).distance_to(pts[i - 1] as Vector3)
	return travel


static func chord_of(pts: Array) -> float:
	if pts.size() < 2:
		return 0.0
	var a: Vector3 = pts[0]
	var b: Vector3 = pts[pts.size() - 1]
	return Vector2(b.x - a.x, b.z - a.z).length()


static func drop_of(pts: Array) -> float:
	if pts.size() < 2:
		return 0.0
	return float(pts[0].y) - float(pts[pts.size() - 1].y)


## +1 = counter-clockwise on the fight camera (y up). 0 = no readable turn.
static func screen_sign(pts: Array, yaw: float) -> int:
	var flat := _project(pts, yaw)
	if flat.size() < 3:
		return 0
	var a: Vector2 = flat[0]
	var b: Vector2 = flat[flat.size() / 2]
	var c: Vector2 = flat[flat.size() - 1]
	var turn := (b - a).cross(c - b)
	if absf(turn) < 0.000001:
		return 0
	return 1 if turn > 0.0 else -1


## The sign the dressed gesture will draw: the painted direction times the mirror.
static func vfx_sign(layers: Array, skill: String) -> int:
	_ensure_art()
	var book := _gesture_in(layers)
	if book.is_empty():
		book = gesture_book(skill)
	var art := int(ART_SIGN.get(book, 0))
	for layer in layers:
		if str(layer.get("type")) != "flip":
			continue
		if not str(layer.get("book", "")).contains("gesture"):
			continue
		return int(round(float(art) * float(layer.get("mirror", 1.0))))
	return 0


## World height of the gesture quad (chest is 1.1 m, plus the facing-space offset).
static func mark_height(layers: Array) -> float:
	for layer in layers:
		if str(layer.get("type")) != "flip" or not str(layer.get("book", "")).contains("gesture"):
			continue
		var raw = layer.get("offset", [0.0, 0.0, 0.0])
		return 1.1 + float(raw[1])
	return 1.1


## Writes spin, mirror, height and release timing onto the flip layers from this set's measured swing.
static func dress(layers: Array, skill: String, set_id: String, facing: Vector2) -> void:
	_ensure_art()
	if not skill in _skills or not SETS.has(set_id):
		return
	var pts := tip_path(skill, set_id)
	if pts.size() < 3:
		return
	var aim := facing if facing.length() > 0.001 else Vector2(0.0, 1.0)
	var yaw := atan2(aim.x, aim.y)
	var shown := screen_sign(pts, yaw)
	var book := _gesture_in(layers)
	if book.is_empty():
		book = gesture_book(skill)
	var art := int(ART_SIGN.get(book, -1))
	var mirror := 1.0
	if shown != 0 and art != 0:
		mirror = float(shown * art)
	var spin := _spin(pts, yaw, mirror, book)
	var offset := _offset(pts, str(ORIGIN.get(book, "sweep")))
	var rel := release_time(skill, set_id)
	var seconds := rel / FULL_AT
	for layer in layers:
		var kind := str(layer.get("type"))
		if kind == "flip":
			var name := str(layer.get("book", ""))
			layer["spin"] = spin
			layer["mirror"] = mirror
			if name.contains("gesture"):
				layer["seconds"] = seconds
				layer["delay"] = 0.0
				layer["offset"] = offset
				layer["anchor"] = "chest"
			elif name.contains("stamp"):
				layer["delay"] = rel
		elif kind == "paper":
			layer["delay"] = rel
		elif kind == "shake" and absf(float(layer.get("strength", 0.0)) - 0.05) < 0.001:
			layer["delay"] = rel
		elif kind == "burst" and str(layer.get("style", "")) == "streak":
			layer["delay"] = rel


static func _gesture_in(layers: Array) -> String:
	for layer in layers:
		if str(layer.get("type")) == "flip" and str(layer.get("book", "")).contains("gesture"):
			return str(layer.get("book", ""))
	return ""


static func _spin(pts: Array, yaw: float, mirror: float, book: String) -> float:
	var flat := _project(pts, yaw)
	if flat.is_empty():
		return 0.0
	var center := Vector2.ZERO
	for p in flat:
		center += p
	center /= float(flat.size())
	var start: Vector2 = flat[0] - center
	if start.length() < 0.0004:
		return 0.0
	var weapon := atan2(start.y, start.x)
	# Measured on ink_pilot.gdshader: +spin turns the image counter-clockwise, and the x-flip
	# sends an angle a to PI - a before that turn. This is the inverse, so frame 0 lands on the tip.
	var art := float(ART_START.get(book, 0.0))
	if mirror < 0.0:
		return PI - art - weapon
	return weapon - art


static func _focus(pts: Array, origin: String) -> Vector3:
	var acc := Vector3.ZERO
	for p in pts:
		acc += p
	var focus: Vector3 = acc / float(pts.size())
	var end: Vector3 = pts[pts.size() - 1]
	if origin == "tip" or chord_of(pts) < CHORD_MIN:
		focus = end
	focus.y = maxf(focus.y, FLOOR_Y)
	var xz := Vector2(focus.x, focus.z)
	if xz.length() > 1.4:
		xz = xz.normalized() * 1.4
		focus.x = xz.x
		focus.z = xz.y
	return focus


static func _offset(pts: Array, origin: String) -> Array:
	var focus := _focus(pts, origin)
	# Facing (0, 1) is model +Z. Side is the facing's right, which is model -X.
	return [focus.z, focus.y - 1.1, -focus.x]


static func _project(pts: Array, yaw: float) -> Array:
	var turned := Basis(Vector3.UP, yaw)
	var forward := CAM_LOOK - CAM_OFFSET
	var cam := Basis.looking_at(forward, Vector3.UP)
	var out: Array = []
	for p in pts:
		var world: Vector3 = turned * (p as Vector3)
		var view: Vector3 = cam.inverse() * (world - CAM_OFFSET)
		var depth := maxf(0.05, -view.z)
		out.append(Vector2(view.x / depth, view.y / depth))
	return out


static func _measure_set(set_id: String) -> void:
	var names := skill_ids()
	for skill in names:
		var key := "%s|%s" % [set_id, skill]
		if not _paths.has(key):
			_paths[key] = []
			_release[key] = 0.12
	var tree := Engine.get_main_loop() as SceneTree
	if tree == null:
		return
	var cls := str(BODY.get(set_id, set_id))
	var model = load("res://client/characters/studio05_character_model.gd").new()
	model.visible = false
	model.position = Vector3.ZERO
	tree.root.add_child(model)
	model.load_model()
	model.dress({
		"class": cls,
		"appearance": ItemAssets.card_appearance({"class": cls}, ItemAssets.appearance({})),
		"weapon": {"path": "", "family": cls, "style": cls},
	})
	var blade := _blade_mesh(model)
	if set_id != cls:
		model.set_motion_class(set_id)
		var wide: Array = Motion.motion("wide_reap", set_id).get("segs", [])
		blade = _shaft_for(model, wide, Motion.release_of(wide))
	model.set_process(false)
	model.set_physics_process(false)
	for skill in names:
		var segs: Array = Motion.motion(skill, set_id).get("segs", [])
		var rel := Motion.release_of(segs) if not segs.is_empty() else 0.12
		_release["%s|%s" % [set_id, skill]] = rel
		_paths["%s|%s" % [set_id, skill]] = _sample(model, segs, rel, blade)
	model.clear_build_motion()
	tree.root.remove_child(model)
	model.free()


static func _sample(model, segs: Array, rel: float, blade: Vector3) -> Array:
	var out: Array = []
	if segs.is_empty() or rel <= 0.0:
		return out
	for i in 6:
		var elapsed := rel * float(i) / 5.0
		model.show_build_motion(Motion.frame(segs, elapsed), 1.0, false)
		model.set_pose("idle", 0.0, 0.0, true, Vector2(0, 1), false)
		model._turn.rotation.y = 0.0
		model.apply_pose(10.0)
		model.apply_pose(10.0)
		out.append(_tip(model, blade))
	return out


static func _tip(model, blade: Vector3) -> Vector3:
	var sk: Skeleton3D = model._skeleton
	var hand := sk.find_bone("mixamorig_RightHand")
	if hand < 0:
		return Vector3.ZERO
	return sk.global_transform * (sk.get_bone_global_pose(hand) * blade)


static func _blade_mesh(model) -> Vector3:
	var sk: Skeleton3D = model._skeleton
	var hand := sk.find_bone("mixamorig_RightHand")
	if hand < 0:
		return Vector3(0.0, SHAFT, 0.0)
	var rest: Transform3D = sk.get_bone_global_rest(hand)
	var best := Vector3.ZERO
	var best_d := 0.05
	for mesh in model._gear_weapons:
		var name := str(mesh.name)
		if not (name.contains("Sword") or name.contains("Staff") or name.contains("Bow")):
			continue
		if name.contains("String") or name.contains("Quiver") or name.contains("Shield"):
			continue
		if mesh.mesh == null or mesh.mesh.get_surface_count() < 1:
			continue
		var verts: PackedVector3Array = mesh.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
		var step := maxi(1, int(verts.size() / 400))
		for i in range(0, verts.size(), step):
			var d := verts[i].distance_to(rest.origin)
			if d > best_d and d < 1.2:
				best_d = d
				best = rest.affine_inverse() * verts[i]
	if best_d <= 0.05:
		return Vector3(0.0, SHAFT, 0.0)
	return best


## Dagger and spear keep no weapon mesh on this rig. The shaft is the bone axis whose tip travels
## furthest through Wide Reap, so the streak follows the blade rather than the fist.
static func _shaft_for(model, segs: Array, rel: float) -> Vector3:
	var best := Vector3(0.0, SHAFT, 0.0)
	var best_travel := -1.0
	for axis in [Vector3(1, 0, 0), Vector3(-1, 0, 0), Vector3(0, 1, 0), Vector3(0, -1, 0), Vector3(0, 0, 1), Vector3(0, 0, -1)]:
		var pts := _sample(model, segs, rel, axis * SHAFT)
		var travel := travel_of(pts)
		if travel > best_travel:
			best_travel = travel
			best = axis * SHAFT
	return best
