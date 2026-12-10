extends SceneTree
## New weapon families (tools/items/build_new_weapon_families.py) in the hand: the dagger on the Sword & Shield card (its
## sword clips), the war hammer on the Great Sword card (its clips); the class's own tier-1 weapon as the reference row.
## Close 3/4 view (idle, light attack, heavy, ultimate), the fight camera (party camera angle, offset (0, 3, 7) fov 45), the
## hero card portrait (hub framing), and 1024 transparent raw icon frames of each piece alone (the icon pass:
## python -I tools/items/build_new_weapon_families.py --icons). A missing file (the spear before it is built) is skipped.
## Run windowed: godot --path . --script res://tools/shots/new_weapon_shots.gd   Output: build/new_weapons/shots/

const Portrait := preload("res://client/card_portrait.gd")
const CharacterModel := preload("res://client/characters/studio05_character_model.gd")
const CharacterLight := preload("res://client/character_light.gd")
const CardTokens := preload("res://client/card_tokens.gd")
const OUT := "res://build/new_weapons/shots/"
const ALL_JOBS := [["sword_shield", "res://art/weapons/race_human/dagger.glb", "dagger"], ["greatsword", "res://art/weapons/race_human/hammer.glb", "hammer"],
	["greatsword", "res://art/weapons/race_human/spear.glb", "spear"], ["greatsword", "res://art/weapons/race_human/spear_lv15.glb", "spear_lv15"],
	["sword_shield", "res://art/weapons/race_human/dagger_lv15.glb", "dagger_lv15"], ["greatsword", "res://art/weapons/race_human/hammer_lv15.glb", "hammer_lv15"],
	["sword_shield", "res://art/weapons/race_human/sword_shield.glb", "ref_sword"], ["greatsword", "res://art/weapons/race_human/greatsword.glb", "ref_greatsword"]]
var JOBS: Array = ALL_JOBS.filter(func(j): return ResourceLoader.exists(j[1]))
const POSES := [["idle", "idle", "", "", 0.0], ["light", "punch_r", "light_1", "strike", 0.5], ["heavy", "heavy", "heavy", "strike", 0.5], ["ult", "punch_r", "ultimate", "strike", 0.5]]


func _initialize() -> void:
	call_deferred("run")


func _frames(n: int) -> void:
	for i in n:
		await process_frame


func _save(vp: SubViewport, name: String) -> void:
	vp.render_target_update_mode = SubViewport.UPDATE_ONCE
	await _frames(3)
	await RenderingServer.frame_post_draw
	var path := ProjectSettings.globalize_path(OUT + name)
	vp.get_texture().get_image().save_png(path)
	print("SHOT ", path)


func _stage(size: Vector2i, clear := false) -> Dictionary:
	var vp := SubViewport.new()
	vp.size = size
	vp.own_world_3d = true
	vp.transparent_bg = clear
	vp.msaa_3d = Viewport.MSAA_4X
	vp.render_target_update_mode = SubViewport.UPDATE_DISABLED
	root.add_child(vp)
	var env := Environment.new()
	env.background_mode = Environment.BG_CLEAR_COLOR if clear else Environment.BG_COLOR
	env.background_color = Color(0.62, 0.66, 0.58)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = CardTokens.PORTRAIT_AMBIENT
	env.ambient_light_energy = CardTokens.PORTRAIT_AMBIENT_ENERGY
	var world := WorldEnvironment.new()
	world.environment = env
	vp.add_child(world)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-50.0, 30.0, 0.0)
	sun.light_energy = 1.1
	sun.shadow_enabled = not clear
	vp.add_child(sun)
	CharacterLight.light_scene(vp, env, CardTokens.PORTRAIT_KEY_ENERGY, CardTokens.PORTRAIT_RIM_ENERGY)
	if not clear:
		var ground := MeshInstance3D.new()
		var plane := PlaneMesh.new()
		plane.size = Vector2(20, 20)
		ground.mesh = plane
		var m := StandardMaterial3D.new()
		m.albedo_color = Color(0.55, 0.6, 0.5)
		ground.material_override = m
		vp.add_child(ground)
	var cam := Camera3D.new()
	vp.add_child(cam)
	return {"vp": vp, "cam": cam}


func _jobs() -> Array:
	return JOBS


func _dress(model, cls: String, path: String) -> void:
	var style := str(preload("res://logic/card_deck.gd").class_data(cls).get("weapon", cls))
	model.dress({"class": cls, "weapon": {"path": path, "family": style, "style": style}})


func run() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT))
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	DisplayServer.window_set_size(Vector2i(1280, 800))
	await _hand_shots()
	await _portraits()
	await _icons()
	print("NEW_WEAPON_SHOTS DONE")
	quit()


func _hand_shots() -> void:
	var stage := _stage(Vector2i(480, 560))
	var vp: SubViewport = stage["vp"]
	var cam: Camera3D = stage["cam"]
	var model = CharacterModel.new()
	model.ink_outline = true
	vp.add_child(model)
	model.load_model()
	for job in _jobs():
		_dress(model, job[0], job[1])
		print("WEAPON ", job[2], " race meshes=", model._race_weapon_meshes.size(), " gear weapons=", model._gear_weapons.map(func(m): return str(m.name)))
		for pose in POSES:
			model.set_pose(pose[1], 0.5, 1.0, true, Vector2(0, 1), false, pose[3], pose[2], str(preload("res://logic/card_deck.gd").class_data(job[0]).get("weapon", "")))
			for k in 12:
				model.apply_pose(0.033)
			for view in ["close", "fight"]:
				if view == "close":
					cam.fov = 40.0
					model.rotation.y = deg_to_rad(35.0)
					cam.position = Vector3(0.0, 1.3, 2.9)
					cam.look_at(Vector3(0.0, 0.7, 0.0))
				else:
					cam.fov = 45.0
					model.rotation.y = 0.0
					cam.position = Vector3(0.0, 3.0, 7.0) * 0.55
					cam.look_at(Vector3(0.0, 0.5, 0.0))
				await _save(vp, "%s_%s_%s.png" % [job[2], pose[0], view])
	vp.queue_free()
	await _frames(2)


func _portraits() -> void:
	var holder := Control.new()
	root.add_child(holder)
	var portrait: Control = Portrait.new()
	portrait.size = Vector2(300, 450)
	holder.add_child(portrait)
	await _frames(2)
	portrait.viewport.size = Vector2i(300, 450)
	portrait.set_framing("hub")
	portrait.set_render_mode(Portrait.Mode.ONCE)
	for job in JOBS:
		portrait.set_class(job[0])
		await _frames(2)
		_dress(portrait.model, job[0], job[1])
		portrait._fit_camera()
		portrait.model.apply_pose(0.0)
		await _save(portrait.viewport, "%s_card.png" % job[2])
	holder.queue_free()
	await _frames(2)


## Each weapon alone in the bind pose, from above / square to the shaft (like tools/shots/race_outfit_shots.gd _icons).
func _icons() -> void:
	var stage := _stage(Vector2i(1024, 1024), true)
	var vp: SubViewport = stage["vp"]
	var cam: Camera3D = stage["cam"]
	cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	var model = CharacterModel.new()
	model.ink_outline = true
	vp.add_child(model)
	model.load_model()
	# the race_outfit_shots.gd ICON_VIEWS of the sword / greatsword (from above, the full length)
	var views := {"sword_shield": [Vector3(0.0, 1.0, 0.25), Vector3(0.0, 0.0, -1.0)], "greatsword": [Vector3(0.0, 1.0, 0.25), Vector3(0.0, 0.0, -1.0)]}
	for job in JOBS:
		_dress(model, job[0], job[1])
		model._skeleton.reset_bone_poses()
		for mesh in model._skeleton.find_children("*", "MeshInstance3D", true, false):
			var keep := false
			for piece in model._race_weapon_meshes:
				keep = keep or mesh == piece or piece.is_ancestor_of(mesh)
			mesh.visible = keep
		var basis: Basis = model._skeleton.global_transform.basis.orthonormalized()
		var view: Array = views[job[0]]
		var look_dir: Vector3 = basis * (view[0] as Vector3).normalized()
		var up_dir: Vector3 = basis * (view[1] as Vector3)
		if not job[2].begins_with("ref_"):
			# the new families: square to the flat of the piece (the dagger's blade face, the hammer as a T), from its own
			# vertices: the long axis is up, the camera looks along the thinnest axis (PCA in world space)
			var axes := _piece_axes(model._race_weapon_meshes[0])
			look_dir = axes[0]
			up_dir = axes[1]
		var center: Vector3 = model._skeleton.global_position + Vector3(0.0, 0.68, 0.0)
		cam.size = 2.4
		for attempt in 2:
			cam.position = center + look_dir * 6.0
			cam.look_at(center, up_dir)
			vp.render_target_update_mode = SubViewport.UPDATE_ONCE
			await _frames(3)
			await RenderingServer.frame_post_draw
			var used: Rect2i = vp.get_texture().get_image().get_used_rect()
			if used.size.x <= 0:
				break
			var px := cam.size / float(vp.size.y)
			var mid := Vector2(used.position) + Vector2(used.size) * 0.5 - Vector2(vp.size) * 0.5
			center += cam.global_basis.x * mid.x * px - cam.global_basis.y * mid.y * px
			cam.size = maxf(float(used.size.x), float(used.size.y)) * px * 1.15
		await _save(vp, "iconraw-%s.png" % job[2])
	vp.queue_free()


## [thinnest axis, longest axis] of a mesh's bind-pose vertices in world space (power iteration on the covariance).
func _piece_axes(mesh: MeshInstance3D) -> Array:
	var points: Array[Vector3] = []
	for surface in mesh.mesh.get_surface_count():
		var arrays: Array = mesh.mesh.surface_get_arrays(surface)
		var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var bones = arrays[Mesh.ARRAY_BONES]
		var per := 0 if bones == null or verts.is_empty() else (bones as PackedInt32Array).size() / verts.size()
		for i in verts.size():
			# a dual file (dagger pair: right blade + its LeftHand mirror) -> the axes of the first blade only
			if per > 0 and bones[i * per] != bones[0]:
				continue
			points.append(mesh.global_transform * verts[i])
	var mean := Vector3.ZERO
	for p in points:
		mean += p
	mean /= float(points.size())
	var c := Basis(Vector3.ZERO, Vector3.ZERO, Vector3.ZERO)
	for p in points:
		var d := p - mean
		c.x += d * d.x
		c.y += d * d.y
		c.z += d * d.z
	var major := Vector3(0.3, 0.9, 0.2).normalized()
	for i in 60:
		major = (c * major).normalized()
	var deflated := c
	var lam := major.dot(c * major)
	deflated.x -= major * major.x * lam
	deflated.y -= major * major.y * lam
	deflated.z -= major * major.z * lam
	var second := major.cross(Vector3(0.1, 0.2, 0.97)).normalized()
	for i in 60:
		second = (deflated * second).normalized()
	return [major.cross(second).normalized(), major]
