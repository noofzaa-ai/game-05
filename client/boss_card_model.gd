extends Node3D
## Adapter for the existing CardPortrait viewport. Uses each boss's actual model and battle idle clips.
const AnimationSet := preload("res://client/animation_set.gd")
var _bounds := AABB()
var _skeleton: Skeleton3D
var _animation: RefCounted
var _clock := 0.0
static var _enemies: Dictionary = {}

func load_boss(id: String) -> bool:
	var path := "res://art/monsters/%s/%s.glb" % [id, id]
	if _enemies.is_empty():
		_enemies = JSON.parse_string(FileAccess.get_file_as_string("res://data/combat/combat.json")).get("enemies", {})
	var entry: Dictionary = _enemies.get(id, {})
	# Dedicated mummy variants override the older shared-mummy combat model path.
	if not ResourceLoader.exists(path): path = str(entry.get("model", path))
	if not ResourceLoader.exists(path): return false
	var figure := (load(path) as PackedScene).instantiate() as Node3D
	add_child(figure)
	var first := true
	for mesh in figure.find_children("*", "MeshInstance3D", true, false):
		var local: Transform3D = figure.global_transform.affine_inverse() * mesh.global_transform
		var box: AABB = local * mesh.get_aabb()
		_bounds = box if first else _bounds.merge(box)
		first = false
	if first: return false
	var fit := 1.8 / maxf(_bounds.size.y, 0.01)
	figure.scale = Vector3.ONE * fit
	figure.position = Vector3(-_bounds.get_center().x, -_bounds.position.y, -_bounds.get_center().z) * fit
	_bounds = AABB(Vector3(-_bounds.size.x * fit * 0.5, 0, -_bounds.size.z * fit * 0.5), _bounds.size * fit)
	var clips := {"mummy_knight": "monster_clips_sword_shield", "mummy_mage": "monster_clips_magic", "mummy_boss": "monster_clips_greatsword"}
	var animation_path := str(entry.get("animations", ""))
	if animation_path.is_empty(): animation_path = "res://art/animations/" + str(clips.get(id, id)) + ".glb"
	_animation = AnimationSet.load_file(animation_path)
	if _animation == null or not _animation.has_clip("idle"):
		_animation = AnimationSet.load_file(path)
	var rigs := figure.find_children("*", "Skeleton3D", true, false)
	if not rigs.is_empty(): _skeleton = rigs[0]
	for player in figure.find_children("*", "AnimationPlayer", true, false): player.active = false
	apply_pose(0.0)
	return true

func preview_bounds() -> AABB:
	return _bounds

func apply_pose(delta: float) -> void:
	_clock += delta
	if _skeleton == null or _animation == null or not _animation.has_clip("idle"): return
	var sample: Dictionary = _animation.sample("idle", fposmod(_clock, maxf(_animation.length("idle"), 0.01)))
	for bone in sample:
		var index := _skeleton.find_bone(str(bone))
		if index < 0: continue
		var pose: Dictionary = sample[bone]
		if pose.has("rotation"): _skeleton.set_bone_pose_rotation(index, pose.rotation)
		if pose.has("position"): _skeleton.set_bone_pose_position(index, pose.position)
