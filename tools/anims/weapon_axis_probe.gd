extends SceneTree
## Prints each race weapon's long axis in its hand bone's frame (skeleton units): butt/tip points, the grip centre line.
##   godot --headless --path . --script res://tools/anims/weapon_axis_probe.gd -- res://art/weapons/race_human/spear.glb ...
func _init() -> void:
	for path in OS.get_cmdline_user_args():
		var root := (load(path) as PackedScene).instantiate()
		for m in root.find_children("*", "MeshInstance3D", true, false):
			var mi := m as MeshInstance3D
			if mi.skin == null:
				continue
			var sk := mi.get_node_or_null(mi.skeleton) as Skeleton3D
			var groups := {}
			for s in mi.mesh.get_surface_count():
				var arr := mi.mesh.surface_get_arrays(s)
				var v: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
				var bones: PackedInt32Array = arr[Mesh.ARRAY_BONES]
				var per := bones.size() / v.size()
				for i in v.size():
					var b := bones[i * per]
					if not groups.has(b):
						groups[b] = []
					groups[b].append(v[i])
			for b in groups:
				var bind := mi.skin.get_bind_pose(b)
				var name := str(mi.skin.get_bind_name(b))
				if name == "" and sk != null:
					name = sk.get_bone_name(mi.skin.get_bind_bone(b))
				var pts: Array = groups[b].map(func(p): return bind * p)
				var c := Vector3.ZERO
				for p in pts: c += p
				c /= pts.size()
				# principal axis by power iteration
				var axis := Vector3(0.3, 1, 0.2).normalized()
				for it in 30:
					var acc := Vector3.ZERO
					for p in pts:
						var d: Vector3 = p - c
						acc += d * d.dot(axis)
					axis = acc.normalized()
				var lo := INF
				var hi := -INF
				for p in pts:
					var t: float = (p - c).dot(axis)
					lo = minf(lo, t); hi = maxf(hi, t)
				# closest point of the axis line to the bone origin
				var foot := c - axis * c.dot(axis)
				print(path.get_file(), " ", mi.name, " bone=", name, " n=", pts.size(), " centre=", c, " axis=", axis, " span=", lo, "..", hi, " len=", hi - lo, " foot=", foot, " end_lo=", c + axis * lo, " end_hi=", c + axis * hi)
		root.free()
	quit()
