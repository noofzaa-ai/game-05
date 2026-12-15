extends RefCounted

const SCENE := preload("res://client/hub_sky/hub_sky_scene.tscn")
const Layout := preload("res://client/hub_sky/hub_layout.gd")
const IDS := ["spawn","gate","smith","tailor","shop","vault","gacha","quests","campfire","cards","monument"]


## Share of edges used by one triangle only, after welding positions (UV seams split vertices, not the surface).
static func _open_edge_share(mesh: Mesh) -> float:
	var arrays := mesh.surface_get_arrays(0)
	var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var index: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	var weld := {}
	var ids := PackedInt32Array()
	for v in verts:
		var key := Vector3i((v * 500.0).round())
		if not weld.has(key):
			weld[key] = weld.size()
		ids.append(weld[key])
	var edges := {}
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


func run(ctx) -> void:
	var config: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/maps/hub_sky.json"))
	var hub_code := preload("res://client/hub_sky/block_mesh.gd").hub_world_code()
	ctx.check("Hub ink shader wraps the sun and narrows hatching (both edits applied)", hub_code.contains("/ 1.45") and hub_code.contains("smoothstep(-0.45, -0.15"))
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
				ctx.check("Five townhouses share one instanced hull", inked.count("Townhouse")==5 and landmarks.get_node_or_null("TownhouseInk") is MultiMeshInstance3D and (landmarks.get_node("TownhouseInk") as MultiMeshInstance3D).multimesh.instance_count==5)
				var pen := landmarks.get_node_or_null("LandmarkInk") as MeshInstance3D
				ctx.check("Landmark hulls use the stage brush", pen!=null and pen.material_override==preload("res://client/draw_style/draw_style.gd")._stage_brush())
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
