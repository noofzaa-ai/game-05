extends SceneTree
## Run with --position -3000,0 --resolution 1600x900 --script res://tools/maps/hub_sky/capture.gd
const SCENE := preload("res://client/hub_sky/hub_sky_scene.tscn")
const OUTPUT := "res://art_source/hub_sky/sky50/"


func _initialize() -> void:
	_capture.call_deferred()


func _capture() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUTPUT))
	root.content_scale_size = Vector2i(1280,720)
	var movie := OS.get_cmdline_user_args().has("--walk")
	root.size = Vector2i(1280,720) if movie else Vector2i(1600,900)
	var hub := SCENE.instantiate()
	root.add_child(hub)
	while not hub.ready_to_walk:
		await physics_frame
	for i in 12:
		await physics_frame
	var map: RID = hub.get_world_3d().navigation_map
	print("Avatar metres: ", hub.model.model_height()*hub.model.scale.y)
	print("Nav polygons: ", hub.get_node("Walkable").navigation_mesh.get_polygon_count())
	for marker in hub.get_node("Markers").get_children():
		var goal: Vector3 = marker.position
		var route := NavigationServer3D.map_get_path(map, hub.player.position, goal, true)
		if route.is_empty() or route[-1].distance_to(goal) > 0.1:
			push_error("Unreachable: " + marker.name)
			quit(1)
			return
		print(marker.name, " ", goal, " path points: ", route.size())
	print("Projected feet / booth: ",hub.camera.unproject_position(hub.player.position)," ",hub.camera.unproject_position(Vector3(0,3,17.0)))
	if movie:
		await _walk(hub)
	elif DisplayServer.get_name() != "headless":
		await _save("spawn_view")
		hub.set_physics_process(false)
		hub.camera.position = Vector3(0,73,67)
		hub.camera.look_at(Vector3(0,-5,-1))
		hub.camera.fov = 43
		hub.get_node("DirectionalLight3D").directional_shadow_max_distance = 145
		await _save("overview")
		hub.player.position = Vector3(0,0,14.85)
		hub.facing = Vector2(0.55,-0.83)
		hub._pose(0.5,0.0)
		hub.camera.position = Vector3(2.8,4.6,7.2)
		hub.camera.look_at(Vector3(0,2.35,17.0))
		hub.camera.fov = 39
		await _save("gacha_view")
		hub.player.position = Vector3(2.32,0,14.46)
		hub.camera.position = Vector3(-0.42,3.08,7.94)
		hub.camera.look_at(Vector3(1.6,2.16,16.9))
		hub.camera.fov = 41
		await physics_frame
		print("Scale nav distance: ", NavigationServer3D.map_get_closest_point(map, hub.player.position).distance_to(hub.player.position))
		var space: PhysicsDirectSpaceState3D = hub.get_world_3d().direct_space_state
		for h in [0.1,0.7,1.26]:
			var ray := PhysicsRayQueryParameters3D.create(hub.camera.position,hub.player.position+Vector3.UP*h,2)
			var hit := space.intersect_ray(ray)
			if not hit.is_empty():
				print(hit.position, hit.collider.name, hit.collider.get_child(hit.shape).position)
				push_error("Blocked scale view")
		await _save("scale_check")
		hub.player.position = Vector3(0,0,-31)
		hub.camera.position = Vector3(-9,5,-46)
		hub.camera.look_at(Vector3(-18,-4,-22))
		hub.camera.fov = 62
		await _save("rim_view")
		hub.camera.position = Vector3(1.5,3.1,-32.3)
		hub.camera.look_at(Vector3(-42,-3,-23))
		hub.camera.fov = 54
		await _save("cloud_sea")
	hub.queue_free()
	await process_frame
	quit()


func _save(label: String) -> void:
	for i in 4:
		await RenderingServer.frame_post_draw
	var image := root.get_texture().get_image()
	var err := image.save_png(OUTPUT+label+".png")
	print(label, " ", image.get_size(), " ", error_string(err))



# Use --fixed-fps 30 -- --walk. The controller still steers and animates the player.
func _walk(hub: Node3D) -> void:
	var dir := OUTPUT + "frames/"
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(dir))
	var waypoints := [Vector3(0,0,15.3),Vector3(7.1,0,12.0),Vector3(11.6,0,7.25),
		Vector3(13.2,0,0.5),Vector3(11.6,0,-6.9),Vector3(9.5,0,-9.7),
		Vector3(4.5,0,-13.0),Vector3(0,0,-17.5),Vector3(0,0,-31.6)]
	var index := -1
	var wait_until := 44
	var cam: Camera3D = hub.camera
	var initial := cam.position
	var heading := 0.0
	var start := Time.get_ticks_usec()
	for frame in 990:
		await process_frame
		var p: Vector3 = hub.player.position
		if index >= 0 and p.distance_to(waypoints[index])<0.13 and wait_until<0:
			print("arrived ",index," ",frame," ",p)
			wait_until = frame + (46 if index==0 else (16 if index in [2,3,5] else 1))
		if frame == wait_until and index<waypoints.size()-1:
			index += 1
			hub.walk_to(waypoints[index])
			wait_until = -1
		var zoom := smoothstep(40.0,131.0,frame)
		var close := smoothstep(195.0,308.0,frame)
		var angle := atan2(maxf(p.x,0.0),p.z) if index>=1 else 0.0
		heading = lerpf(heading,angle,0.085)
		var forward := Vector3(sin(heading),0,cos(heading))
		var follow := p-forward*lerpf(7.5,6.8,close)+Vector3.UP*lerpf(7.4,4.65,close)
		var aim := p+Vector3.UP*lerpf(0.8,1.55,close)+forward*lerpf(4.8,1.8,close)
		cam.position = initial.lerp(follow,zoom)
		cam.look_at(Vector3(0,0.65,-6.5).lerp(aim,zoom))
		cam.fov = lerpf(49,52,zoom)
		var pan := smoothstep(831.0,984.0,frame)
		if pan>0.0:
			cam.position = cam.position.lerp(Vector3(1.5,3.1,-32.3),pan)
			cam.look_at(aim.lerp(Vector3(-42,-3,-23),pan))
		await RenderingServer.frame_post_draw
		var image := root.get_texture().get_image()
		if image.save_jpg(dir+"%04d.jpg"%frame,0.965) != OK:
			push_error("Frame write failed")
			return
		if frame%150 == 0:
			print("frame ",frame," ",p," ", (Time.get_ticks_usec()-start)/1000000.0)
