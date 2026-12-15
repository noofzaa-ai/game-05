extends RefCounted

const SCENE := preload("res://client/hub_sky/hub_sky_scene.tscn")
const Layout := preload("res://client/hub_sky/hub_layout.gd")
const IDS := ["spawn","gate","smith","tailor","shop","vault","gacha","quests","campfire","cards","monument"]


func run(ctx) -> void:
	var config: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/maps/hub_sky.json"))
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
			var tris := 0
			for piece in hub.get_node("ArtScene").find_children("*","MeshInstance3D",true,false):
				tris += int(piece.mesh.surface_get_array_index_len(0)/3)
			ctx.check("Sky island source geometry including ink hulls: %d triangles"%tris,tris>0 and tris<=60000)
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
