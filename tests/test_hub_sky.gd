extends RefCounted

const SCENE := preload("res://client/hub_sky/hub_sky_scene.tscn")
const Layout := preload("res://client/hub_sky/hub_layout.gd")
const Light := preload("res://client/hub_sky/hub_light.gd")
const Mood := preload("res://tools/maps/hub_sky/mood_audit.gd")
const InkCheck := preload("res://tools/maps/hub_sky/ink_check.gd")
const IDS := ["spawn","gate","smith","tailor","shop","vault","gacha","quests","campfire","cards","monument"]


## Share of edges used by one triangle only, after welding positions (UV seams split vertices, not the surface).
## Every surface counts (2026-12-16): a bake that spreads one building over two atlases has two surfaces, and their
## shared border is not an opening.
static func _open_edge_share(mesh: Mesh) -> float:
	var weld := {}
	var edges := {}
	for surface in mesh.get_surface_count():
		var arrays := mesh.surface_get_arrays(surface)
		var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var index: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
		var ids := PackedInt32Array()
		for v in verts:
			var key := Vector3i((v * 500.0).round())
			if not weld.has(key):
				weld[key] = weld.size()
			ids.append(weld[key])
		for t in range(0, index.size(), 3):
			for k in 3:
				var a := ids[index[t+k]]
				var b := ids[index[t+(k+1)%3]]
				var key := Vector2i(mini(a,b), maxi(a,b))
				edges[key] = int(edges.get(key, 0)) + 1
	var open := 0
	for key in edges:
		if edges[key] == 1:
			open += 1
	return float(open) / maxf(1.0, edges.size())


## The capture / measure / shot tools (tools/maps/hub_sky, tools/shots) preload the hub scene from a --script main loop,
## which compiles client/hub_sky/*.gd before autoloads are registered: an autoload used by its global name there
## ("GameState.profile") breaks every tool with "Identifier not found". Look autoloads up at run time instead
## (get_tree().root.get_node_or_null("GameState")). Tech-artist 2026-12-16, after d171f8fb broke the tools.
func _tool_safe(ctx) -> void:
	var names := []
	for line in FileAccess.get_file_as_string("res://project.godot").split("\n"):
		if line.contains("=\"*res://"):
			names.append(line.get_slice("=", 0).strip_edges())
	var found := []
	var word := RegEx.create_from_string("(?<![\\w.\"/])(%s)\\s*[.(]" % "|".join(names))
	for file in DirAccess.get_files_at("res://client/hub_sky"):
		if not file.ends_with(".gd"):
			continue
		var n := 0
		for line in FileAccess.get_file_as_string("res://client/hub_sky/" + file).split("\n"):
			n += 1
			var code := line.get_slice("#", 0)
			var hit := word.search(code)
			if hit != null:
				found.append("%s:%d %s" % [file, n, hit.get_string(1)])
	ctx.check("Hub view scripts use no autoload by its global name, so --script tools can preload the hub %s" % [found], names.size() >= 5 and found.is_empty())


## Ink round 2 (2026-12-15): fade defaults, the albedo mood audit and the ink-check gate logic (headless, no GPU).
func _ink_round2(ctx) -> void:
	var code: String = preload("res://client/draw_style/ink_outline_brush.gdshader").code
	ctx.check("Brush shader: far fade is off by default (stages draw as before)", code.contains("uniform float far_fade = 0.0;"))
	ctx.check("Hub ink lands near #2a1c16 and fades 18-50 m toward the haze", Light.INK_FADE_RANGE == Vector2(18.0, 50.0) and Light.INK_FADE_BLEND < 1.0 and Light.INK_FADE_MIN_PX >= 1.0)
	var result: Dictionary = Mood.audit()
	ctx.check("Mood audit measured every hub landmark (%d)" % result.size(), result.size() >= 12)
	for name in result:
		var st: Dictionary = result[name].stats
		ctx.check("Mood audit %s: albedo texels found (%d)" % [name, st.get("_count", 0)], int(st.get("_count", 0)) >= 1000)
		var known: Array = Mood.KNOWN_DRIFT.get(name, [])
		var fresh := []
		for key in Mood.reason_keys(result[name].reasons):
			if not key in known:
				fresh.append(key)
		ctx.check("Mood audit %s: no new palette drift %s" % [name, fresh], fresh.is_empty())
	# Gate logic on a synthetic frame pair: a dark near line passes, a light/tan one and a grey-blue halo fail.
	var key := Image.create(64, 64, false, Image.FORMAT_RGB8)
	key.fill(Color(0.5, 0.6, 0.7))
	var frame := Image.create(64, 64, false, Image.FORMAT_RGB8)
	frame.fill(Color(0.9, 0.85, 0.75))
	for y in 64:
		for x in range(20, 44):
			key.set_pixel(x, y, Color(1.0, 10.0 / 100.0, 1.0))  # hull at 10 m
			frame.set_pixel(x, y, Color8(42, 28, 22))
	ctx.check("Ink check passes a near #2a1c16 line", InkCheck.check(frame, key)["pass"])
	var light := frame.duplicate()
	light.fill_rect(Rect2i(20, 0, 24, 64), Color8(150, 120, 90))
	ctx.check("Ink check fails a tan/light near line", not InkCheck.check(light, key)["pass"])
	var halo := frame.duplicate()
	halo.fill_rect(Rect2i(0, 0, 20, 64), Color8(120, 125, 140))
	halo.fill_rect(Rect2i(44, 0, 20, 64), Color8(120, 125, 140))
	ctx.check("Ink check fails a grey-blue halo", not InkCheck.check(halo, key)["pass"])


func run(ctx) -> void:
	var config: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/maps/hub_sky.json"))
	var hub_code := preload("res://client/hub_sky/block_mesh.gd").hub_world_code()
	ctx.check("Hub ink shader wraps the sun and narrows hatching (both edits applied)", hub_code.contains("/ 1.45") and hub_code.contains("smoothstep(-0.45, -0.15"))
	_ink_round2(ctx)
	_tool_safe(ctx)
	ctx.check("50 m sky island, open square and centre reserve",config.radius == 25 and config.plaza_radius == 13 and config.monument_clear_radius >= 8)
	for radius in [0.0,3.0]:
		var viewport := SubViewport.new()
		viewport.own_world_3d = true
		ctx.root.add_child(viewport)
		var hub := SCENE.instantiate() as Node3D if radius == 0 else Node3D.new()
		if radius > 0:
			for label in ["ArtScene", "Markers", "Walkable"]:
				var node := NavigationRegion3D.new() if label == "Walkable" else Node3D.new()
				node.name = label
				hub.add_child(node)
		viewport.add_child(hub)
		if radius > 0:
			config.monument_obstacle_radius = radius
			Layout.new().build(hub,config)
		else:
			hub.set_physics_process(false)
			ctx.check("Summoner loaded at chibi scale",is_equal_approx(hub.model.model_height()*hub.model.scale.y,1.3))
			# Whole-island drawn triangles (every placed instance, ink hulls included; shadow-only casters apart).
			# Per-view budget (docs/tech/performance_budget.md, hub): ~100k map primitives incl. the shadow pass.
			var tris := 0
			var shadow_tris := 0
			for piece in hub.get_node("ArtScene").find_children("*","MeshInstance3D",true,false):
				var n := int(piece.mesh.surface_get_array_index_len(0)/3)
				if piece.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY:
					shadow_tris += n
				else:
					tris += n
			ctx.check("Sky island drawn geometry including ink hulls: %d triangles"%tris,tris>0 and tris<=120000)
			ctx.check("Coarse shadow casters: %d triangles"%shadow_tris,shadow_tris>0 and shadow_tris<=18000)
			var landmarks := hub.get_node_or_null("ArtScene/Landmarks")
			ctx.check("Landmarks placed one instance per building",landmarks!=null and landmarks.get_child_count()>=16)
			if landmarks != null:
				for building in landmarks.get_children():
					if building.name == "LandmarkShadows":
						continue
					# Re-baked bank (tools/maps/hub_sky/bake_hub_landmarks.py): welded, closed surfaces.
					ctx.check("%s draws without shadow (the coarse copy casts)"%building.name,building.cast_shadow==GeometryInstance3D.SHADOW_CASTING_SETTING_OFF)
				# Brush-ink hulls (the stages' pen) on every Tripo landmark, townhouses instanced.
				var inked: Array = landmarks.get_meta("inked", [])
				for model in ["Townhouse","BannerPress","Forge","Tailor","ArmourHall","Vault","Watchtower","CardHallMasonry","Airship","Pier","NoticeBoard","Campfire"]:
					ctx.check("%s has an ink hull"%model, model in inked)
				# Three since 2026-12-15: the two that walled in the dock opening shot left hub_sky.json (tech-artist).
				var houses: int = (JSON.parse_string(FileAccess.get_file_as_string("res://data/maps/hub_sky.json")).cottages as Array).size()
				ctx.check("%d townhouses share one instanced hull"%houses, houses>=1 and inked.count("Townhouse")==houses and landmarks.get_node_or_null("TownhouseInk") is MultiMeshInstance3D and (landmarks.get_node("TownhouseInk") as MultiMeshInstance3D).multimesh.instance_count==houses)
				# Ink round 2: the stage pen's size in a hub-only instance (warm ink, far fade); the stage pen stays as it was.
				var pen := landmarks.get_node_or_null("LandmarkInk") as MeshInstance3D
				var stage_pen := preload("res://client/draw_style/draw_style.gd")._stage_brush()
				var hub_pen := pen.material_override as ShaderMaterial if pen != null else null
				ctx.check("Landmark hulls use a hub pen, not the shared stage brush", hub_pen != null and hub_pen != stage_pen and hub_pen.shader == stage_pen.shader)
				if hub_pen != null:
					ctx.check("Hub pen: stage width and pixel limits", is_equal_approx(hub_pen.get_shader_parameter("width"), 0.03) and is_equal_approx(hub_pen.get_shader_parameter("min_pixels"), 1.5) and is_equal_approx(hub_pen.get_shader_parameter("max_pixels"), 4.5))
					ctx.check("Hub pen: warm brown-black ink and far fade toward the haze", hub_pen.get_shader_parameter("ink_color") == Light.INK_COLOR and is_equal_approx(hub_pen.get_shader_parameter("far_fade"), 1.0) and hub_pen.get_shader_parameter("far_fade_color") == Light.HAZE_COLOR)
					ctx.check("Townhouse hulls share the hub pen", landmarks.get_node("TownhouseInk").material_override == hub_pen)
				ctx.check("Stage pen keeps the fade off (fights unchanged)", stage_pen.get_shader_parameter("far_fade") == null and stage_pen.get_shader_parameter("ink_color") == null)
				var props := 0
				for hull in hub.get_node("ArtScene").find_children("InkBrush", "MeshInstance3D", true, false):
					var m := (hull as MeshInstance3D).material_override as ShaderMaterial
					if m != null and is_equal_approx(m.get_shader_parameter("far_fade"), 1.0) and m.get_shader_parameter("ink_color") == Light.INK_COLOR:
						props += 1
				ctx.check("Procedural prop hulls use hub pens (%d)" % props, props >= 1)
				var house := landmarks.get_node_or_null("Townhouse") as MeshInstance3D
				if house != null:
					var open := _open_edge_share(house.mesh)
					# The first bank was ~700 loose UV-chart pieces (3112 open edges of 1700 triangles): torn roofs.
					ctx.check("Townhouse is one closed surface (open edges %.1f%%)"%(open*100.0),open<0.05)
		var map := hub.get_world_3d().navigation_map
		var spawn: Vector3 = hub.get_node("Markers/hub_spawn").position
		for frame in 300:
			await ctx.physics_frame
			if NavigationServer3D.map_get_iteration_id(map)>0 and NavigationServer3D.map_get_closest_point_owner(map,spawn).is_valid():
				break
		ctx.check("Dock spawn on navmesh",NavigationServer3D.map_get_closest_point(map,spawn).distance_to(spawn)<0.04)
		ctx.check("Ground-level monument anchor",hub.get_node("Markers/hub_monument").position==Vector3.ZERO)
		for id in IDS:
			var point := hub.get_node_or_null("Markers/hub_"+id) as Marker3D
			ctx.check("Marker: "+id,point!=null)
			if point==null or (radius>0 and id=="monument"):
				continue
			var path := NavigationServer3D.map_get_path(map,spawn,point.position,true)
			ctx.check("Path to %s with centre radius %s"%[id,radius],not path.is_empty() and path[-1].distance_to(point.position)<0.1)
		if radius>0:
			ctx.check("Future 6 m cutout excludes centre",NavigationServer3D.map_get_closest_point(map,Vector3.ZERO).length()>=3.0)
		viewport.queue_free()
		await ctx.process_frame
