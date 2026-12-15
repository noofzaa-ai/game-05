extends Node3D

const Layout := preload("res://client/hub_sky/hub_layout.gd")
const Avatar := preload("res://client/characters/studio05_character_model.gd")
const Style := preload("res://client/draw_style/draw_style.gd")
const Movement := preload("res://logic/movement.gd")
const Light := preload("res://client/hub_sky/hub_light.gd")
const CardOrbit := preload("res://client/hub_sky/summoner_card_orbit.gd")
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
var lift := 0.0  ## radians the follow arm is swung up over a house (camera collision)
const LIFT_STEP_DEGREES := 6.0
const LIFT_MAX_DEGREES := 78.0
const LIFT_UP_RATE := 9.0
const LIFT_DOWN_RATE := 2.5
const LIFT_SLIDE := 2.6  ## metres toward the plaza at full lift
## Follow arm (north-up, after the first step): metres back and up from the Summoner's waist, and how far the aim
## leads them (keeps them in the lower third). Vars so review tools can sweep them.
## 5.6 / 8.0 / 1.6 = 48 degrees down on the aim, a 9.8 m arm (was 6.9 / 8.6 / 2.6: 42 degrees, 11 m).
var camera_back := 5.6
var camera_up := 8.0
var camera_lead := 1.6
var camera_fov := 52.0
## Opening arm at the dock (looking south over the plaza to the far side of the town): a low 6.4 m arm, 27 degrees
## down on the aim, Summoner in the lower third at 2.2x the old size (56 -> 121 px tall at 720p) (tech-artist 2026-12-15; the two townhouses
## that walled in the old shot are out of data/maps/hub_sky.json). Blended into the follow arm on the first step.
var open_back := 4.8
var open_up := 4.2
var open_lead := 3.4
var _fall_spots: Array[Vector3] = []


func _ready() -> void:
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/maps/hub_sky.json"))
	Layout.new().build(self, data)
	_fall_spots.clear()
	var rim := float(data.get("radius", 25.0))
	for bearing in data.get("falls_degrees", []):
		_fall_spots.append(_rim_point(float(bearing), rim))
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
	var remotes := preload("res://client/hub_sky/hub_remotes.gd").new()
	remotes.name = "Remotes"
	add_child(remotes)
	if not apply_summoner_look():
		push_error("Missing Summoner resources. Import the project first.")
		return
	# Golden cards orbit the Summoner (Boss 2026-12-15): on the character root, not inside the Studio rig.
	var orbit := CardOrbit.new()
	orbit.name = "CardOrbit"
	player.add_child(orbit)
	_pose(0.1, 0.0)
	_follow(0.0)


var _look_key := ""


## Dresses the island Summoner from the saved appearance (defaults until the player confirms).
func apply_summoner_look() -> bool:
	var Look := preload("res://logic/summoner_look.gd")
	# Looked up at run time, not by the autoload identifier: a --script tool (capture, measure, shots) that preloads the
	# hub scene compiles this file before its main loop registers autoloads ("Identifier not found: GameState").
	var tree := Engine.get_main_loop() as SceneTree
	var state: Node = tree.root.get_node_or_null("GameState") if tree != null else null
	var profile = state.get("profile") if state != null else null
	var look: Dictionary = Look.look_of(profile)
	var key := "%s|%s|%s|%s|%s" % [look["hair"], look["hair_color"], look["iris"], look["skin_id"], look["outfit"]]
	if key == _look_key and model.is_summoner():
		return true
	var skin: Color = look["skin"]
	if not model.load_summoner(str(look["hair"]), int(look["iris"]), str(look["hair_color"]), str(look["outfit"]), skin):
		return false
	_look_key = key
	model.scale = Vector3.ONE * (1.30 / model.model_height())
	return true


func _daylight() -> void:
	Light.build(self)
	Light.enter()


func _exit_tree() -> void:
	Light.leave()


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
	_place_falls()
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


## The lip of a fall, matching hub_layout._radial so the loop sits on the sheet of water.
func _rim_point(degrees: float, distance: float) -> Vector3:
	var basis := Basis(Vector3.UP, -deg_to_rad(degrees))
	return -basis.z * distance


## Two quiet waterfall voices, on the nearest falls. The Ambience bus follows the Music slider.
func _place_falls() -> void:
	if _fall_spots.is_empty():
		return
	var audio := get_node_or_null("/root/Audio")
	if audio != null and audio.has_method("update_points"):
		audio.update_points("hub_waterfall", _fall_spots, player.global_position, self)


func _pose(delta: float, speed: float) -> void:
	var kind := "idle" if speed < 0.1 else ("run" if speed > Movement.SPEED+0.1 else "walk")
	model.set_pose(kind, 0, speed/Movement.SPEED, true, facing, false)
	model.apply_pose(delta)


func _follow(delta: float) -> void:
	# The dock establishing shot faces south; settle north-up for navigation.
	if departure > 0:
		departure = minf(1.0, departure+delta/2.6)
	# The opening arm (low, looking south from the pier mouth over the plaza) swings round and blends into the
	# follow arm; the aim leads the Summoner so they sit in the lower third. (Codex's opening arm was 31 m up, with
	# the airship across the frame.)
	# Camera collision (anywhere on the island, not only the dock): when a house is between the Summoner and the camera
	# the arm swings UP over the roof at the same length (top-down stays readable) instead of pulling in close; it
	# eases back down once clear. Only if even the steepest arm is blocked does it shorten (the old behaviour).
	var t := smoothstep(0.0,1.0,departure)
	var back := Vector3.BACK.rotated(Vector3.UP, PI*(1.0-t))
	var focus := player.position + Vector3.UP*0.65
	var flat := lerpf(open_back, camera_back, t)
	var rise := lerpf(open_up, camera_up, t)
	var length := Vector2(flat, rise).length()
	var pitch := atan2(rise, flat)
	var lead := lerpf(open_lead, camera_lead, t)
	var want := 0.0
	var free := 1.0
	if is_inside_tree():
		var space := get_world_3d().direct_space_state
		var steps := 0
		while true:
			var q := minf(pitch + deg_to_rad(LIFT_STEP_DEGREES)*steps, deg_to_rad(LIFT_MAX_DEGREES))
			var arm_at := (back*cos(q) + Vector3.UP*sin(q))*length
			var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(focus, focus+arm_at, 2))
			if hit.is_empty():
				want = q - pitch
				break
			if q >= deg_to_rad(LIFT_MAX_DEGREES):
				want = q - pitch
				free = maxf(0.015, (focus.distance_to(hit.position)-0.65)/length)
				break
			steps += 1
	# up fast (never stay blocked), down slowly (no bobbing at the edge of a roof)
	lift = want if delta <= 0.0 else lerpf(lift, want, 1.0 - exp(-(LIFT_UP_RATE if want > lift else LIFT_DOWN_RATE)*delta))
	arm = free if delta <= 0.0 else minf(free,arm+delta*1.8)
	var p := pitch + lift
	var offset := (back*cos(p) + Vector3.UP*sin(p))*length
	# While lifted, the frame also slides toward the plaza (away from the house that blocked it), so the roof leaves
	# the frame instead of filling half of it. The Summoner stays in view (at most LIFT_SLIDE m off the aim).
	var inward := Vector3(-player.position.x, 0, -player.position.z)
	var slide := Vector3.ZERO
	if inward.length() > 0.5:
		slide = inward.normalized()*LIFT_SLIDE*clampf(lift/deg_to_rad(24.0), 0.0, 1.0)
	camera.position = focus + slide + offset*arm + Vector3.UP*offset.y*0.9*(1.0-arm)
	camera.fov = camera_fov
	camera.look_at(focus + slide*0.45 - back*lead*cos(p)/cos(pitch))
