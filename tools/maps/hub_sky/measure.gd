extends SceneTree
## Off-screen native GL. Subtract the same view with ArtScene hidden, hero still visible.
const SCENE := preload("res://client/hub_sky/hub_sky_scene.tscn")


func _initialize() -> void:
	_measure.call_deferred()


func _sample() -> Vector2i:
	for i in 5:
		await RenderingServer.frame_post_draw
	return Vector2i(int(Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME)),
		int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)))


func _measure() -> void:
	var hub := SCENE.instantiate()
	root.add_child(hub)
	while not hub.ready_to_walk:
		await physics_frame
	hub.set_physics_process(false)
	var art := hub.get_node("ArtScene")
	var sun := hub.get_node("DirectionalLight3D") as DirectionalLight3D
	print("Default sun shadows: ",sun.shadow_enabled,"  viewport: ",root.size)
	if OS.get_cmdline_user_args().has("--shadow-on"):
		sun.shadow_enabled = true
	if OS.get_cmdline_user_args().has("--shadow-off"):
		sun.shadow_enabled = false
	print("Measured sun shadows: ",sun.shadow_enabled)
	var spots := {"spawn":hub.player.position,"centre":Vector3.ZERO,"press":hub.get_node("Markers/hub_gacha").position}
	for i in 16:
		spots["rim_%02d"%i] = Vector3.FORWARD.rotated(Vector3.UP,TAU*i/16)*13.75
	for spot in spots:
		hub.player.position = spots[spot]
		hub.departure = 0.0 if spot=="spawn" else 1.0
		hub.arm = 1.0
		await physics_frame
		hub._follow(0.016)
		var total: Vector2i = await _sample()
		art.visible = false
		var bare: Vector2i = await _sample()
		art.visible = true
		print(spot, " map=",total-bare," total=",total)
		if spot=="spawn":
			for node in art.get_children():
				node.visible = false
				var without: Vector2i = await _sample()
				print(node.name," ",total-without)
				node.visible = true
	hub.queue_free()
	await process_frame
	quit()
