extends SceneTree
## Godot --position -3000,0 --resolution 1600x900 --script res://tools/maps/hub_sky/capture_card_hall.gd
const HUB := preload("res://client/hub_sky/hub_sky_scene.tscn")
const OUTPUT := "res://art_source/hub_sky/card_hall_review/"


func _initialize() -> void:
	_capture.call_deferred()


func _capture() -> void:
	root.size = Vector2i(1600,900)
	root.content_scale_size = Vector2i(1280,720)
	var hub := HUB.instantiate()
	root.add_child(hub)
	while not hub.ready_to_walk:
		await physics_frame
	hub.set_physics_process(false)
	var hall := hub.get_node_or_null("ArtScene/CardHall") as Node3D
	if hall == null or not hall.has_node("DomeGold") or not hall.has_node("DomeSilver"):
		push_error("Card Hall derivative or roof missing")
		quit(1)
		return
	var marker: Vector3 = hub.get_node("Markers/hub_cards").position
	var nav: RID = hub.get_world_3d().navigation_map
	var path := NavigationServer3D.map_get_path(nav, hub.player.position, marker, true)
	if path.is_empty() or path[-1].distance_to(marker) > 0.1:
		push_error("Card Hall approach is blocked")
		quit(1)
		return
	print("Card Hall approach reachable: ", marker)
	hub.player.position = marker
	hub.facing = Vector2.RIGHT
	hub._pose(0.5, 0.0)
	await _shot(hub.camera,Vector3(-2.2,9.1,-2.5),hall.position+Vector3(1.1,4.15,0),43,"card_hall_plaza")
	await _shot(hub.camera,Vector3(-7.0,7.1,4.4),hall.position+Vector3(0.8,4.08,0),48,"card_hall_close")
	await _shot(hub.camera,Vector3(5,59,40),Vector3(-2,-3,0),46,"card_hall_overview")
	hub.queue_free()
	await process_frame
	quit()


func _shot(camera: Camera3D, pos: Vector3, target: Vector3, fov_degrees: float, label: String) -> void:
	camera.position = pos
	camera.look_at(target)
	camera.fov = fov_degrees
	for i in 5:
		await RenderingServer.frame_post_draw
	var image := root.get_texture().get_image()
	var result := image.save_png(OUTPUT+label+".png")
	print(label," ",image.get_size()," ",error_string(result))
