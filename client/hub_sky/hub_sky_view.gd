extends Node3D

const Layout := preload("res://client/hub_sky/hub_layout.gd")
const Avatar := preload("res://client/characters/studio05_character_model.gd")
const Style := preload("res://client/draw_style/draw_style.gd")
const Movement := preload("res://logic/movement.gd")
const SKY := preload("res://client/hub_sky/clouds.gdshader")
@onready var camera: Camera3D = $Follow
var player := CharacterBody3D.new()
var model := Avatar.new()
var facing := Vector2.DOWN
var path := PackedVector3Array()
var cursor := 0
var ready_to_walk := false
var pending_goal := Vector3.INF
var departure := 0.0
var held := Vector2.ZERO
var heading := Vector3.ZERO
var arm := 1.0


func _ready() -> void:
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/maps/hub_sky.json"))
	Layout.new().build(self, data)
	_daylight()
	player.name = "Summoner"
	player.position = $Markers/hub_spawn.position
	player.motion_mode = CharacterBody3D.MOTION_MODE_FLOATING
	player.collision_mask = 2
	add_child(player)
	var shape := CapsuleShape3D.new()
	shape.radius = 0.34
	shape.height = 1.3
	var collider := CollisionShape3D.new()
	collider.shape = shape
	collider.position.y = 0.67
	player.add_child(collider)
	Style.dress_hero(model)
	player.add_child(model)
	if not model.load_summoner():
		push_error("Missing Summoner resources. Import the project first.")
		return
	model.scale = Vector3.ONE * (1.30 / model.model_height())
	_pose(0.1, 0.0)
	_follow(0.0)


func _daylight() -> void:
	var world := WorldEnvironment.new()
	var env := Environment.new()
	var sky := ShaderMaterial.new()
	sky.shader = SKY
	env.sky = Sky.new()
	env.sky.sky_material = sky
	env.background_mode = Environment.BG_SKY
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color("cfdeff")
	env.ambient_light_energy = 0.43
	world.environment = env
	add_child(world)
	var sun := DirectionalLight3D.new()
	sun.light_color = Color("ffe9c9")
	sun.light_energy = 0.34
	sun.name = "DirectionalLight3D"
	sun.shadow_enabled = true
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
	sun.directional_shadow_max_distance = 85
	sun.shadow_blur = 1.65
	sun.shadow_normal_bias = 0.6
	sun.shadow_bias = 0.045
	add_child(sun)
	sun.look_at(-Layout.Batch.SUN)


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventScreenTouch and event.pressed:
		_tap(event.position)
	elif event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		_tap(event.position)


func _tap(pixel: Vector2) -> void:
	var origin := camera.project_ray_origin(pixel)
	var point = Plane(Vector3.UP, 0).intersects_ray(origin, camera.project_ray_normal(pixel))
	if point != null:
		walk_to(point)


func walk_to(target: Vector3) -> void:
	var map := get_world_3d().navigation_map
	if not ready_to_walk:
		pending_goal = target
		return
	var goal := NavigationServer3D.map_get_closest_point(map, target)
	if goal.distance_to(target) > 1.5:
		return
	path = NavigationServer3D.map_get_path(map, player.position, goal, true)
	cursor = 0


func _physics_process(delta: float) -> void:
	var map := get_world_3d().navigation_map
	if not ready_to_walk:
		# The map's first iteration can precede the region's registration.
		if NavigationServer3D.map_get_iteration_id(map) == 0 or not NavigationServer3D.map_get_closest_point_owner(map, player.position).is_valid():
			return
		ready_to_walk = true
		if pending_goal.is_finite():
			walk_to(pending_goal)
			pending_goal = Vector3.INF
	var axis := Vector2(int(Input.is_physical_key_pressed(KEY_D))-int(Input.is_physical_key_pressed(KEY_A)),
		int(Input.is_physical_key_pressed(KEY_S))-int(Input.is_physical_key_pressed(KEY_W)))
	# Keep the initial key's world direction until release during the opening orbit.
	if axis != held:
		held = axis
		heading = camera.basis.x * axis.x + Vector3.UP.cross(camera.basis.x) * -axis.y
		heading = heading.normalized()
	var speed := Movement.SPEED
	if axis != Vector2.ZERO:
		path.clear()
		if Input.is_key_pressed(KEY_SHIFT):
			speed *= Movement.RUN_MULTIPLIER
	else:
		while cursor < path.size() and player.position.distance_to(Vector3(path[cursor].x,0,path[cursor].z)) < 0.09:
			cursor += 1
		if cursor < path.size():
			var step := path[cursor] - player.position
			step.y = 0.0
			heading = step.normalized()
			speed = minf(speed, step.length()/delta)
		else:
			heading = Vector3.ZERO
	var before := player.position
	if heading != Vector3.ZERO:
		var next := NavigationServer3D.map_get_closest_point(map, before + heading*speed*delta)
		next.y = 0.0
		player.velocity = (next-before)/delta
		player.move_and_slide()
		player.position.y = 0.0
	var travel := player.position - before
	if travel.length() > 0.001:
		facing = Vector2(travel.x,travel.z).normalized()
		if departure == 0.0:
			departure = 0.001
	_pose(delta, travel.length()/delta)
	_follow(delta)


func _pose(delta: float, speed: float) -> void:
	var kind := "idle" if speed < 0.1 else ("run" if speed > Movement.SPEED+0.1 else "walk")
	model.set_pose(kind, 0, speed/Movement.SPEED, true, facing, false)
	model.apply_pose(delta)


func _follow(delta: float) -> void:
	# The dock establishing shot faces south; settle north-up for navigation.
	if departure > 0:
		departure = minf(1.0, departure+delta/2.6)
	var t := smoothstep(0.0,1.0,departure)
	var back := Vector3.BACK.rotated(Vector3.UP, PI*(1.0-t))
	var focus := player.position + Vector3.UP*0.65
	var offset := back * lerpf(19.5,6.6,t) + Vector3.UP * lerpf(31.0,8.1,t)
	var free := 1.0
	if delta > 0:
		var query := PhysicsRayQueryParameters3D.create(focus, focus+offset, 2)
		var hit := get_world_3d().direct_space_state.intersect_ray(query)
		if not hit.is_empty():
			free = maxf(0.015, (focus.distance_to(hit.position)-0.65)/offset.length())
	arm = minf(free,arm+delta*1.8)
	camera.position = focus + offset*arm + Vector3.UP*9.5*(1.0-arm)
	camera.fov = lerpf(49.0, 52.0, t)
	camera.look_at(focus - back*12.5*(1.0-t)*arm)
