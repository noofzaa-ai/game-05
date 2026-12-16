extends RefCounted
## The Sky Island hub camera (client/hub_sky/hub_sky_view.gd, Boss 2026-12-16 "the camera is locked, I only see the
## head"): player zoom (wheel / pinch) and yaw (drag), pitch tied to zoom, tap vs drag, WASD relative to the yaw, and
## the camera collision never going near top-down (it pulls in instead). Presentation + input only.

const SCENE := preload("res://client/hub_sky/hub_sky_scene.tscn")
const View := preload("res://client/hub_sky/hub_sky_view.gd")


func _press(world, at: Vector2, pressed: bool, button := MOUSE_BUTTON_LEFT) -> void:
	var e := InputEventMouseButton.new()
	e.button_index = button
	e.pressed = pressed
	e.position = at
	world._unhandled_input(e)


func _move(world, at: Vector2) -> void:
	var e := InputEventMouseMotion.new()
	e.position = at
	world._unhandled_input(e)


func _touch(world, index: int, at: Vector2, pressed: bool) -> void:
	var e := InputEventScreenTouch.new()
	e.index = index
	e.position = at
	e.pressed = pressed
	world._unhandled_input(e)


func _finger(world, index: int, at: Vector2) -> void:
	var e := InputEventScreenDrag.new()
	e.index = index
	e.position = at
	world._unhandled_input(e)


## Degrees the camera looks down at the Summoner's waist.
func _pitch_to_focus(world) -> float:
	var focus: Vector3 = world.player.position + Vector3.UP * 0.65
	var d: Vector3 = world.camera.global_position - focus
	return rad_to_deg(atan2(d.y, Vector2(d.x, d.z).length()))


func run(ctx) -> void:
	# pure rules: zoom range, pitch follows zoom, the lift cap, WASD per yaw
	var near: Dictionary = View.arm_at(0.0)
	var far: Dictionary = View.arm_at(1.0)
	var def: Dictionary = View.arm_at(View.ZOOM_DEFAULT)
	ctx.check("hub camera: closer = flatter (near %.0f deg %.1f m, far %.0f deg %.1f m)" % [near.pitch, near.arm, far.pitch, far.arm],
		near.pitch < def.pitch and def.pitch < far.pitch and near.arm < def.arm and def.arm < far.arm)
	ctx.check("hub camera: default 26-40 degrees down, closer than the old 9.8 m arm (%.1f deg, %.1f m)" % [def.pitch, def.arm],
		def.pitch >= 26.0 and def.pitch <= 40.0 and def.arm < 9.8)
	ctx.check("hub camera: the far end is about the old distance or a bit wider (%.1f m)" % far.arm, far.arm >= 9.0 and far.arm <= 12.0)
	# close shot: the 1.3 m Summoner fills about a third of a 52-degree screen
	var share: float = 1.3 / (2.0 * near.arm * tan(deg_to_rad(26.0)))
	ctx.check("hub camera: the close shot shows the Summoner at ~1/3 screen height (%.2f)" % share, share >= 0.27 and share <= 0.4)
	ctx.check("hub camera: arm_at clamps outside 0..1", View.arm_at(-3.0).arm == near.arm and View.arm_at(7.0).arm == far.arm)
	var worst := 0.0
	for z in [0.0, 0.5, 1.0]:
		for lift_deg in [0.0, 10.0, 30.0, 60.0, 120.0]:
			worst = maxf(worst, rad_to_deg(View.lifted_pitch(deg_to_rad(View.arm_at(z).pitch), deg_to_rad(lift_deg))))
	ctx.check("hub camera: the collision lift never goes past 55 degrees (worst %.1f)" % worst, worst <= View.LIFT_MAX_DEGREES + 0.01 and View.LIFT_MAX_DEGREES <= 56.0)
	var w := Vector2(0, -1)
	ctx.check("hub camera: W at yaw 0 walks north (-z)", View.heading_for(w, 0.0).is_equal_approx(Vector3.FORWARD))
	ctx.check("hub camera: W at yaw 90 degrees walks along the turned view", View.heading_for(w, PI / 2).is_equal_approx(Vector3.FORWARD.rotated(Vector3.UP, PI / 2)))
	ctx.check("hub camera: D at yaw 90 degrees is the turned right", View.heading_for(Vector2(1, 0), PI / 2).is_equal_approx(Vector3.RIGHT.rotated(Vector3.UP, PI / 2)))
	ctx.check("hub camera: diagonals stay unit length", is_equal_approx(View.heading_for(Vector2(1, 1), 0.7).length(), 1.0))

	# the island
	var viewport := SubViewport.new()
	viewport.own_world_3d = true
	viewport.size = Vector2i(1280, 720)
	ctx.root.add_child(viewport)
	var world = SCENE.instantiate()
	viewport.add_child(world)
	world.set_physics_process(false)
	for i in 3:
		await ctx.physics_frame
	world.departure = 1.0
	world._follow(0.0)
	var cam: Camera3D = world.camera
	var fwd := -cam.global_transform.basis.z
	fwd.y = 0.0
	ctx.check("hub camera: WASD matches the camera's own forward after the opening", fwd.normalized().is_equal_approx(View.heading_for(w, world.view_yaw())) or fwd.normalized().distance_to(View.heading_for(w, world.view_yaw())) < 0.01)

	# zoom: wheel and pinch, clamped
	world.zoom = View.ZOOM_DEFAULT
	for i in 40:
		_press(world, Vector2(640, 360), true, MOUSE_BUTTON_WHEEL_UP)
	ctx.check("hub camera: wheel up zooms in to the close end and stops (%.2f)" % world.zoom, world.zoom == 0.0)
	for i in 40:
		_press(world, Vector2(640, 360), true, MOUSE_BUTTON_WHEEL_DOWN)
	ctx.check("hub camera: wheel down zooms out to the far end and stops (%.2f)" % world.zoom, world.zoom == 1.0)
	var taps := []
	world.tap_hook = func(at: Vector2) -> bool:
		taps.append(at)
		return true
	world.zoom = 0.5
	_touch(world, 0, Vector2(500, 360), true)
	_touch(world, 1, Vector2(700, 360), true)
	for step in 6:
		_finger(world, 0, Vector2(500 - 30 * step, 360))
		_finger(world, 1, Vector2(700 + 30 * step, 360))
	_touch(world, 0, Vector2(350, 360), false)
	_touch(world, 1, Vector2(850, 360), false)
	ctx.check("hub camera: spreading two fingers zooms in (%.2f), and is no tap %s" % [world.zoom, taps], world.zoom < 0.5 and taps.is_empty())

	# tap vs drag (mouse and touch)
	var yaw0: float = world.yaw
	_press(world, Vector2(600, 400), true)
	_move(world, Vector2(603, 402))
	_press(world, Vector2(603, 402), false)
	ctx.check("hub camera: a short left click is a tap (walks) %s" % [taps], taps.size() == 1 and world.yaw == yaw0)
	_press(world, Vector2(600, 400), true)
	_move(world, Vector2(650, 400))
	_move(world, Vector2(720, 400))
	_press(world, Vector2(720, 400), false)
	ctx.check("hub camera: a left drag turns the camera and does not walk (yaw %.2f)" % world.yaw, taps.size() == 1 and not is_equal_approx(world.yaw, yaw0))
	var yaw1: float = world.yaw
	_press(world, Vector2(600, 400), true, MOUSE_BUTTON_RIGHT)
	_move(world, Vector2(500, 400))
	_press(world, Vector2(500, 400), false, MOUSE_BUTTON_RIGHT)
	ctx.check("hub camera: a right drag turns the other way (%.2f -> %.2f)" % [yaw1, world.yaw], world.yaw > yaw1 and taps.size() == 1)
	_press(world, Vector2(600, 400), true, MOUSE_BUTTON_RIGHT)
	_press(world, Vector2(600, 400), false, MOUSE_BUTTON_RIGHT)
	ctx.check("hub camera: a right click never walks", taps.size() == 1)
	_touch(world, 0, Vector2(300, 500), true)
	_touch(world, 0, Vector2(300, 500), false)
	ctx.check("hub camera: a one-finger tap walks", taps.size() == 2)
	var yaw2: float = world.yaw
	_touch(world, 0, Vector2(300, 500), true)
	_finger(world, 0, Vector2(380, 500))
	_touch(world, 0, Vector2(380, 500), false)
	ctx.check("hub camera: a one-finger drag turns and does not walk", taps.size() == 2 and not is_equal_approx(world.yaw, yaw2))
	# a press that landed on a button never reached the island: its release and drag do nothing
	var yaw3: float = world.yaw
	_finger(world, 3, Vector2(900, 500))
	_touch(world, 3, Vector2(900, 500), false)
	_move(world, Vector2(10, 10))
	_press(world, Vector2(10, 10), false)
	ctx.check("hub camera: a drag / release whose press went to a button neither turns nor walks", taps.size() == 2 and world.yaw == yaw3)
	var emulated := InputEventMouseButton.new()
	emulated.button_index = MOUSE_BUTTON_LEFT
	emulated.device = InputEvent.DEVICE_ID_EMULATION
	emulated.position = Vector2(300, 300)
	emulated.pressed = true
	world._unhandled_input(emulated)
	emulated = emulated.duplicate()
	emulated.pressed = false
	world._unhandled_input(emulated)
	ctx.check("hub camera: the mouse copy of a touch does not walk twice", taps.size() == 2)
	world.tap_hook = Callable()

	# camera collision beside every building, from eight yaws and both zoom ends: never steeper than the cap, and the
	# Summoner's head and feet stay on screen with nothing between the camera and the head
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/maps/hub_sky.json"))
	var space: PhysicsDirectSpaceState3D = world.get_world_3d().direct_space_state
	var steepest := 0.0
	var blocked := 0
	var bad := []
	var engaged := 0
	var shortest := INF
	for site in data.sites:
		var door := world.get_node_or_null("Markers/hub_" + str(site.id)) as Node3D
		if door == null:
			continue
		for z in [0.0, View.ZOOM_DEFAULT, 1.0]:
			for k in 8:
				world.player.position = Vector3(door.position.x, 0.0, door.position.z)
				world.zoom = z
				world.yaw = k * PI / 4.0
				world._follow(0.0)
				if world.lift > 0.001 or world.arm < 0.999 or absf(world.dodge) > 0.001:
					engaged += 1
				var p := _pitch_to_focus(world)
				shortest = minf(shortest, world.camera.global_position.distance_to(world.player.position + Vector3.UP * 0.65))
				steepest = maxf(steepest, p)
				var head: Vector3 = world.player.position + Vector3.UP * 1.25
				var feet: Vector3 = world.player.position
				var rect := Rect2(Vector2.ZERO, Vector2(1280, 720))
				var on := rect.has_point(cam.unproject_position(head)) and rect.has_point(cam.unproject_position(feet)) and not cam.is_position_behind(head)
				var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(cam.global_position, head, 2))
				if not hit.is_empty():
					blocked += 1
				if not on or p > View.LIFT_MAX_DEGREES + 0.5:
					bad.append("%s z%.1f yaw%d p%.0f" % [site.id, z, k * 45, p])
	ctx.check("hub camera: the collision engaged somewhere near the buildings (%d cases)" % engaged, engaged > 0)
	ctx.check("hub camera: beside every building the camera looks at most 55 degrees down (steepest %.1f)" % steepest, steepest <= View.LIFT_MAX_DEGREES + 0.5)
	ctx.check("hub camera: beside every building the Summoner stays on screen %s" % [bad.slice(0, 6)], bad.is_empty())
	ctx.check("hub camera: at every door the arm swings round instead of pulling in to a head shot (shortest %.1f m)" % shortest, shortest >= 3.0)
	ctx.check("hub camera: beside every building no wall hides the Summoner's head (%d blocked)" % blocked, blocked == 0)
	viewport.queue_free()
	await ctx.process_frame
