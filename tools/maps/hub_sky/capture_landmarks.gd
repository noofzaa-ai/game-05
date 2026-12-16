extends SceneTree
## Godot --position -3000,0 --resolution 1728x1080 --script res://tools/maps/hub_sky/capture_landmarks.gd
const HUB := preload("res://client/hub_sky/hub_sky_scene.tscn")
const DIR := "res://art_source/hub_sky/landmark_review/"


func _initialize() -> void:
	_capture.call_deferred()


func _capture() -> void:
	root.size = Vector2i(1728, 1080)
	root.content_scale_size = Vector2i(1280, 800)
	var hub := HUB.instantiate()
	root.add_child(hub)
	while not hub.ready_to_walk:
		await physics_frame
	hub.set_physics_process(false)
	var art := hub.get_node("ArtScene") as Node3D
	for label in ["Landmarks", "CardHall"]:  # (client/hub_sky/hub_landmarks.gd, card_hall.gd since the re-baked bank)
		if not art.has_node(label):
			push_error("Missing rendered landmark group: " + label)
			quit(1)
			return
	await _shot("city_spawn")
	hub.get_node("DirectionalLight3D").directional_shadow_max_distance = 145
	hub.camera.position = Vector3(8, 59, 50)
	hub.camera.look_at(Vector3(0, -5.5, -1.5))
	hub.camera.fov = 40
	await _shot("city_overview")
	hub.camera.position = Vector3(12, 18, 1.5)
	hub.camera.look_at(Vector3(-9, 3, 8))
	hub.camera.fov = 53
	await _shot("city_plaza")
	hub.queue_free()
	await process_frame
	quit()


func _shot(name: String) -> void:
	for i in 5:
		await RenderingServer.frame_post_draw
	var img := root.get_texture().get_image()
	var result := img.save_png(DIR + name + ".png")
	if result != OK:
		push_error(error_string(result))
	print(name, ": ", img.get_size(), " / ", error_string(result))
