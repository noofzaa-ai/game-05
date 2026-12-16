extends RefCounted
## The golden cards orbiting the hub Summoner (client/hub_sky/summoner_card_orbit.gd, Boss 2026-12-15: exactly 2)
## and the dock opening camera (client/hub_sky/hub_sky_view.gd). Presentation only: shape, motion, cost, ink rule.

const Orbit := preload("res://client/hub_sky/summoner_card_orbit.gd")


func run(ctx) -> void:
	var tree: SceneTree = ctx
	var body := Node3D.new()
	body.position = Vector3(2, 0, -3)
	tree.root.add_child(body)
	var orbit = Orbit.new()
	orbit.name = "CardOrbit"
	body.add_child(orbit)
	orbit.reduced_motion = false
	var cards := orbit.get_node("Cards") as MultiMeshInstance3D
	ctx.check("card orbit: exactly 2 cards (Boss correction 2026-12-15)", orbit.count == 2 and cards.multimesh.instance_count == 2)
	var mesh: Mesh = cards.multimesh.mesh
	var verts: int = mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX].size()
	ctx.check("card orbit: 12 triangles per card (%d)" % (verts / 3), verts == 36 and mesh.get_surface_count() == 1)
	var box := mesh.get_aabb()
	ctx.check("card orbit: card about 0.25 x 0.35 m, thin (%s)" % box.size,
		absf(box.size.x - 0.25) < 0.01 and absf(box.size.y - 0.35) < 0.01 and box.size.z < 0.02)
	ctx.check("card orbit: one draw, no shadow pass", cards.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF and cards.material_override is ShaderMaterial)
	var code: String = (cards.material_override as ShaderMaterial).shader.code
	ctx.check("card orbit: ink rule (unshaded, no emission, clamped to 1.0, no text texture)",
		code.contains("unshaded") and not code.contains("EMISSION") and code.contains("clamp(colour, 0.0, 1.0)") and not code.contains("sampler2D"))
	ctx.check("card orbit: rides on the character root, not inside a rig (top level, no skeleton parent)",
		orbit.top_level and orbit.get_parent() == body and orbit.find_parent("Skeleton3D") == null)
	# motion: radius, height, two distinct cards, they move and spin over time
	var ok_radius := true
	var ok_height := true
	for i in 2:
		for t in [0.0, 1.3, 4.0, 7.7]:
			var xf: Transform3D = orbit.orbit_transform(i, t)
			var r := Vector2(xf.origin.x, xf.origin.z).length()
			ok_radius = ok_radius and r > 0.65 and r < 0.95
			ok_height = ok_height and xf.origin.y > 0.6 and xf.origin.y < 1.05
	ctx.check("card orbit: radius 0.7-0.9 m", ok_radius)
	ctx.check("card orbit: waist to chest height with a small bob", ok_height)
	ctx.check("card orbit: the two cards are apart", orbit.orbit_transform(0, 2.0).origin.distance_to(orbit.orbit_transform(1, 2.0).origin) > 1.0)
	var a: Transform3D = orbit.orbit_transform(0, 0.0)
	var b: Transform3D = orbit.orbit_transform(0, 1.0)
	ctx.check("card orbit: calm (under 1 m/s along the ring) but moving", a.origin.distance_to(b.origin) > 0.2 and a.origin.distance_to(b.origin) < 1.0)
	ctx.check("card orbit: each card turns on its own axis", not a.basis.is_equal_approx(b.basis))
	# following: the ring trails the walker and catches up, never leaving the Summoner outside it
	orbit._place(0.0)
	body.position += Vector3(3, 0, 0)
	orbit._place(1.0 / 60.0)
	var lag: float = orbit.global_position.distance_to(body.global_position)
	ctx.check("card orbit: trails a little behind a moving Summoner (%.2f m)" % lag, lag > 0.05 and lag <= orbit.radius * 0.6 + 0.001)
	for i in 120:
		orbit._place(1.0 / 60.0)
	ctx.check("card orbit: catches up when the Summoner stops", orbit.global_position.distance_to(body.global_position) < 0.02)
	# reduced motion: a still fan
	orbit.reduced_motion = true
	orbit._place(0.0)
	var f0: Transform3D = cards.multimesh.get_instance_transform(0)
	orbit._place(2.5)
	var f1: Transform3D = cards.multimesh.get_instance_transform(0)
	ctx.check("card orbit: reduced motion holds a still fan", f0.is_equal_approx(f1) and is_equal_approx((cards.material_override as ShaderMaterial).get_shader_parameter("still"), 1.0))
	body.queue_free()
	await tree.process_frame
	# dock opening camera: low arm (Summoner bigger), follow 45-55 degrees down on the aim
	# (script defaults are not readable at run time outside the editor: read the declarations)
	var source := FileAccess.get_file_as_string("res://client/hub_sky/hub_sky_view.gd")
	var v := func(name: String) -> float:
		var m := RegEx.create_from_string("(?m)^var " + name + " := ([0-9.]+)").search(source)
		return float(m.get_string(1)) if m != null else 0.0
	var open_pitch := rad_to_deg(atan2(v.call("open_up"), v.call("open_back") + v.call("open_lead")))
	var open_arm := Vector2(v.call("open_back"), v.call("open_up")).length()
	# the follow arm is player-controlled now (tests/test_hub_camera.gd): default 30-40 degrees down (Boss 2026-12-16)
	var follow_pitch: float = preload("res://client/hub_sky/hub_sky_view.gd").arm_at(preload("res://client/hub_sky/hub_sky_view.gd").ZOOM_DEFAULT).pitch
	ctx.check("hub camera: default follow looks 26-40 degrees down (%.1f)" % follow_pitch, follow_pitch >= 26.0 and follow_pitch <= 40.0)
	ctx.check("hub camera: opening arm closer than the old 11 m (%.1f m, %.1f degrees)" % [open_arm, open_pitch], open_arm < 8.0 and open_pitch > 20.0 and open_pitch < 40.0)
	var map = JSON.parse_string(FileAccess.get_file_as_string("res://data/maps/hub_sky.json"))
	var walled := false
	for bearing in map.cottages:
		var off := wrapf(float(bearing), -180.0, 180.0)
		walled = walled or absf(off) < 30.0
	ctx.check("hub camera: no townhouse flanks the pier mouth (cottages %s)" % [map.cottages], not walled)
