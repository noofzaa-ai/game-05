extends SceneTree
## Spear direction / hand positions in a built clip: godot --headless --path . --script res://tools/anims/clip_check.gd -- <glb> clip t...
const AXIS := Vector3(0.627254, -0.240914, 0.740617)
func _init() -> void:
	var args := OS.get_cmdline_user_args()
	var root := (load(args[0]) as PackedScene).instantiate()
	var sk: Skeleton3D = root.find_children("*", "Skeleton3D", true, false)[0]
	var p: AnimationPlayer = root.find_children("*", "AnimationPlayer", true, false)[0]
	var a: Animation = p.get_animation(args[1])
	for ts in args.slice(2):
		var t := float(ts)
		sk.reset_bone_poses()
		for i in a.get_track_count():
			var b := sk.find_bone(String(a.track_get_path(i).get_concatenated_subnames()))
			if a.track_get_type(i) == Animation.TYPE_ROTATION_3D:
				sk.set_bone_pose_rotation(b, a.rotation_track_interpolate(i, t))
			elif a.track_get_type(i) == Animation.TYPE_POSITION_3D:
				sk.set_bone_pose_position(b, a.position_track_interpolate(i, t))
		var r := sk.get_bone_global_pose(sk.find_bone("mixamorig_RightHand"))
		var l := sk.get_bone_global_pose(sk.find_bone("mixamorig_LeftHand"))
		var d: Vector3 = r.basis.orthonormalized() * AXIS
		print("t=", t, " R=", (r.origin*1000).round()/1000, " L=", (l.origin*1000).round()/1000, " dir=", (d*100).round()/100, " yaw=", snappedf(rad_to_deg(atan2(d.x, d.z)),1), " pitch=", snappedf(rad_to_deg(asin(d.y)),1))
	root.free()
	quit()
