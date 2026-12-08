extends Node3D
## Adapter for the existing CardPortrait viewport. Uses each boss's actual model and battle idle clips.
const AnimationSet := preload("res://client/animation_set.gd")
var _bounds := AABB()
var _skeleton: Skeleton3D
var _animation: RefCounted
var _clock := 0.0

func load_boss(id: String) -> bool:
	var path := "res://art/monsters/%s/%s.glb" % [id, id]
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
	var clips := {"goblin_chief": "goblin_chief", "mummy_boss": "monster_clips_greatsword", "mummy_high_wizard": "monster_clips_wizard_boss", "orc_warlock": "monster_clips_orc_warlock", "grove_warden": "monster_clips_grove_warden"}
	_animation = AnimationSet.load_file("res://art/animations/" + str(clips.get(id, id)) + ".glb")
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
