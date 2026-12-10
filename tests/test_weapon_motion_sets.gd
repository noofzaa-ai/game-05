extends RefCounted
## The weapon families' own clip sets (animator 2026-12-10, Boss: dual daggers and the spear get move sets of their own;
## data/motions/<set>.json, clips art/animations/player_clips_<set>.glb built by tools/anims/build_weapon_sets.gd):
##   * every move and state the game asks for maps to a clip that exists in the set's file, and every attack clip carries
##     its timing marks (begin <= windup_end < strike_end <= finish <= length);
##   * the families resolve to their set (dagger -> dual_dagger, spear -> spear, hammer still the greatsword clips);
##   * the clips are on the Studio rig (every animated bone is a joint of the original 102-joint body);
##   * dual daggers: the LEFT hand moves forward in its strike (the left blade strikes, not a shield brace) in light_2 and
##     the heavy X-cut, and the right hand in light_1;
##   * spear: the idle holds it levelled (shaft within 25 degrees of horizontal) and every thrust drives the spear tip
##     forward between wind-up and strike.

const AnimationSet := preload("res://client/animation_set.gd")
const Studio := preload("res://client/characters/studio05_character_model.gd")
const ItemAssets := preload("res://client/item_assets.gd")
const MOVES := ["light_1", "light_2", "light_3", "light_4", "heavy", "run_light", "run_heavy", "air_light", "air_heavy", "kick", "flying_kick", "ultimate", "special", "charge"]
const STATES := ["idle", "run", "guard", "slide", "hurt", "launched", "air"]
const SETS := {"dual_dagger": ["dagger"], "spear": ["spear"]}
const SPEAR_AXIS := Vector3(0.627254, -0.240914, 0.740617)  ## the spear's shaft in the RightHand frame (spear.glb)


func run(ctx) -> void:
	var rig := _studio_rig()
	for set_id in SETS:
		var spec := Studio.class_data(set_id)
		ctx.check("%s: data/motions file loads" % set_id, not spec.is_empty())
		var lib: RefCounted = AnimationSet.load_file(str(spec.get("animations", "")), str(spec.get("clip_marks", "")))
		ctx.check("%s: clip file %s loads" % [set_id, spec.get("animations", "")], lib != null)
		if lib == null:
			continue
		var bad := []
		for move in MOVES:
			var clip := str(spec.get("moves", {}).get(move, ""))
			if not lib.has_clip(clip):
				bad.append("%s->%s missing" % [move, clip])
				continue
			var m: Dictionary = lib._clips[clip]["meta"]
			var ok := m.has("windup_end") and m.has("strike_end") and m.has("begin") and m.has("finish")
			ok = ok and float(m["begin"]) <= float(m["windup_end"]) and float(m["windup_end"]) < float(m["strike_end"]) \
				and float(m["strike_end"]) <= float(m["finish"]) and float(m["finish"]) <= lib.length(clip) + 0.001
			if not ok:
				bad.append("%s->%s marks %s" % [move, clip, m])
		for state in STATES:
			var clip := str(spec.get("states", {}).get(state, ""))
			if not lib.has_clip(clip):
				bad.append("%s->%s missing" % [state, clip])
		for clip in spec.get("idle_variants", []):
			if not lib.has_clip(str(clip)):
				bad.append("idle variant %s missing" % clip)
		ctx.check("%s: every move/state maps to a clip of the set, attacks with marks %s" % [set_id, bad], bad.is_empty())
		ctx.check("%s: idle and run loop" % set_id, lib.is_looping(str(spec["states"]["idle"])) and lib.is_looping(str(spec["states"]["run"])))
		var foreign := []
		for clip in lib.clip_names():
			for bone in lib._clips[clip]["rotation"]:
				if not rig.has(str(bone)) and not foreign.has(str(bone)):
					foreign.append(str(bone))
		ctx.check("%s: clips animate only Studio rig joints (%d joints; foreign %s)" % [set_id, rig.size(), foreign], foreign.is_empty() and rig.size() == 102)
		for family in SETS[set_id]:
			ctx.check("%s holders play %s (ItemAssets.motion_for)" % [family, set_id], ItemAssets.motion_for(family) == set_id)
	ctx.check("the hammer keeps the greatsword clips", ItemAssets.motion_for("hammer") == "greatsword")
	ctx.check("the sword keeps the sword & shield clips", ItemAssets.motion_for("blade") == "sword_shield")
	_dagger_strikes(ctx)
	_spear_lines(ctx)


## Joint names of the original Studio body (the clip files must not bring their own).
static func _studio_rig() -> Dictionary:
	var root: Node = (load(Studio.body_path("sword_shield")) as PackedScene).instantiate()
	var sk: Skeleton3D = root.find_children("*", "Skeleton3D", true, false)[0]
	var out := {}
	for i in sk.get_bone_count():
		out[sk.get_bone_name(i)] = true
	root.free()
	return out


## Model-space hand positions / right hand turn of a clip at time t on a bare rig skeleton.
static func _pose(sk: Skeleton3D, anim: Animation, t: float) -> Dictionary:
	sk.reset_bone_poses()
	for i in anim.get_track_count():
		var b := sk.find_bone(String(anim.track_get_path(i).get_concatenated_subnames()))
		if b < 0:
			continue
		match anim.track_get_type(i):
			Animation.TYPE_ROTATION_3D:
				sk.set_bone_pose_rotation(b, anim.rotation_track_interpolate(i, t))
			Animation.TYPE_POSITION_3D:
				sk.set_bone_pose_position(b, anim.position_track_interpolate(i, t))
	# forward kinematics by hand (a skeleton outside the tree keeps a stale global pose cache)
	var r := _global(sk, sk.find_bone("mixamorig_RightHand"))
	var l := _global(sk, sk.find_bone("mixamorig_LeftHand"))
	var h := _global(sk, sk.find_bone("mixamorig_Hips"))
	return {"R": r.origin - Vector3(h.origin.x, 0, h.origin.z), "L": l.origin - Vector3(h.origin.x, 0, h.origin.z), "Rb": r.basis.orthonormalized()}


static func _global(sk: Skeleton3D, bone: int) -> Transform3D:
	var t := Transform3D.IDENTITY
	while bone >= 0:
		t = Transform3D(Basis(sk.get_bone_pose_rotation(bone)), sk.get_bone_pose_position(bone)) * t
		bone = sk.get_bone_parent(bone)
	return t


static func _set_file(set_id: String) -> Array:
	var spec := Studio.class_data(set_id)
	var root: Node = (load(str(spec["animations"])) as PackedScene).instantiate()
	var sk: Skeleton3D = root.find_children("*", "Skeleton3D", true, false)[0]
	var player: AnimationPlayer = root.find_children("*", "AnimationPlayer", true, false)[0]
	var marks = JSON.parse_string(FileAccess.get_file_as_string(str(spec["clip_marks"])))
	return [root, sk, player, spec, marks]


func _dagger_strikes(ctx) -> void:
	var f := _set_file("dual_dagger")
	var sk: Skeleton3D = f[1]
	var player: AnimationPlayer = f[2]
	var spec: Dictionary = f[3]
	for check in [["light_1", "R"], ["light_2", "L"], ["heavy", "L"], ["heavy", "R"], ["special", "L"]]:
		var clip := str(spec["moves"][check[0]])
		var anim := player.get_animation(clip)
		var m: Dictionary = f[4][clip]
		var a: Dictionary = _pose(sk, anim, float(m["begin"]))
		var b: Dictionary = _pose(sk, anim, float(m["strike_end"]))
		var reach := (b[check[1]] as Vector3).z
		var moved := (b[check[1]] as Vector3).distance_to(a[check[1]])
		ctx.check("dual daggers %s (%s): the %s hand strikes out in front (z %.3f, moved %.3f rig units)" % [check[0], clip, "left" if check[1] == "L" else "right", reach, moved],
			reach > 0.08 and moved > 0.05)
	f[0].free()


func _spear_lines(ctx) -> void:
	var f := _set_file("spear")
	var sk: Skeleton3D = f[1]
	var player: AnimationPlayer = f[2]
	var spec: Dictionary = f[3]
	var idle := player.get_animation(str(spec["states"]["idle"]))
	var level := true
	for t in [0.0, 0.5, 1.0, 1.5]:
		var d: Vector3 = (_pose(sk, idle, t)["Rb"] as Basis) * SPEAR_AXIS
		level = level and absf(rad_to_deg(asin(clampf(d.y, -1.0, 1.0)))) < 25.0 and d.z > 0.7
	ctx.check("spear idle: levelled forward, never upright", level)
	for move in ["light_1", "light_2", "light_3", "heavy", "run_light", "run_heavy"]:
		var clip := str(spec["moves"][move])
		var anim := player.get_animation(clip)
		var m: Dictionary = f[4][clip]
		var tip := func(t: float) -> Vector3:
			var p: Dictionary = _pose(sk, anim, t)
			return (p["R"] as Vector3) + (p["Rb"] as Basis) * SPEAR_AXIS * 0.36
		var drive: float = (tip.call(float(m["strike_end"])) as Vector3).z - (tip.call(float(m["windup_end"]) - 0.12) as Vector3).z
		ctx.check("spear %s (%s): the tip drives forward into the strike (%.3f rig units)" % [move, clip, drive], drive > 0.05)
	f[0].free()
