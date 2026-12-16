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
var arm := 1.0  ## share of the arm length left after the camera collision pulled it in (1 = full)
var lift := 0.0  ## radians the follow arm is swung up over a house (camera collision)
const LIFT_STEP_DEGREES := 6.0
## Camera collision never goes near top-down (Boss 2026-12-16: "I only see the head"): the arm swings up to this pitch
## at most; past that it swings round the Summoner (dodge) and only pulls in when every arm is blocked.
const LIFT_MAX_DEGREES := 55.0
const LIFT_UP_RATE := 9.0
const LIFT_DOWN_RATE := 2.5
var dodge := 0.0  ## radians the arm is swung round the Summoner, off the player's yaw, away from a wall (collision)
const DODGE_STEP_DEGREES := 20.0
const DODGE_MAX_DEGREES := 120.0
const DODGE_COST := 0.3  ## degrees of lift one degree of swing is worth (lift 6 = swing 20): swinging round keeps the face in view, lifting shows hair
const DODGE_RATE := 4.0
const DODGE_BACK_RATE := 1.2
const ARM_MIN := 1.1  ## metres: the shortest arm the collision may pull in to
const ARM_MARGIN := 0.2  ## metres kept (beyond the probe radius) between the camera and the wall that blocked it
const PROBE_RADIUS := 0.55  ## metres: the sphere swept along the arm (keeps the camera out of roof eaves / ink hulls)
const PROBE_START := 0.9  ## metres out from the Summoner's waist where the sphere starts (a ray before it)
var _probe: PhysicsShapeQueryParameters3D
## Player camera (Boss 2026-12-16): zoom (wheel / pinch) and yaw (drag) around the Summoner; pitch follows zoom, closer
## = flatter. zoom 0 = the close shot (full body about a third of the screen at 720p, face visible), 1 = about the old
## follow distance. Arm length and pitch are measured from the Summoner's waist; the aim leads them a little.
const ZOOM_NEAR := {"arm": 4.2, "pitch": 20.0, "lead": 0.3}
const ZOOM_FAR := {"arm": 10.5, "pitch": 42.0, "lead": 1.4}
const ZOOM_DEFAULT := 0.2  ## ~5.5 m at ~24 degrees: face reads (PO 2026-12-16)
const ZOOM_WHEEL_STEP := 0.08
const DRAG_THRESHOLD_PX := 10.0  ## a press that moves less than this is a tap (walks); more rotates
const YAW_PER_PX := 0.008  ## radians per pixel of horizontal drag (scaled to a 720 px tall screen)
const YAW_KEY_RATE := 2.2  ## radians per second for the arrow keys
var zoom := ZOOM_DEFAULT
var _held_yaw := 0.0
var yaw := 0.0  ## radians the arm is turned around the Summoner (0 = camera south of them, looking north)
var camera_fov := 52.0
## Called with the pixel of a tap before it walks; returns true when it handled the tap (hub_home picks buildings).
var tap_hook := Callable()
var _pointers := {}  ## index -> {"start": Vector2, "at": Vector2, "dragged": bool}
var _pinch := 0.0  ## finger distance at the last pinch step (0 = no pinch)
## Opening arm at the dock (looking south over the plaza to the far side of the town): a low 6.4 m arm, 27 degrees
## down on the aim, Summoner in the lower third at 2.2x the old size (56 -> 121 px tall at 720p) (tech-artist 2026-12-15; the two townhouses
## that walled in the old shot are out of data/maps/hub_sky.json). Blended into the player arm on the first step (or
## the first camera drag / zoom).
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


## Camera + walk input on the island. Only presses that reach here start a gesture, so a press on a button (the GUI
## takes it first) never rotates or walks, and while a panel is open the island is disabled (hub_home) and gets none.
func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		if event.device == InputEvent.DEVICE_ID_EMULATION:
			return  # a touch, already handled as InputEventScreenTouch
		match event.button_index:
			MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN:
				if event.pressed:
					var f: float = event.factor if event.factor > 0.0 else 1.0
					zoom_by((-1.0 if event.button_index == MOUSE_BUTTON_WHEEL_UP else 1.0) * ZOOM_WHEEL_STEP * f)
					get_viewport().set_input_as_handled()
			MOUSE_BUTTON_LEFT, MOUSE_BUTTON_RIGHT, MOUSE_BUTTON_MIDDLE:
				# mouse buttons are pointers 100+ (touch fingers keep their own indexes)
				if _pointer(100 + event.button_index, event.position, event.pressed, event.button_index == MOUSE_BUTTON_LEFT):
					get_viewport().set_input_as_handled()
	elif event is InputEventMouseMotion:
		for id in [101, 102, 103]:
			if _pointers.has(id):
				_drag(id, event.position)
	elif event is InputEventScreenTouch:
		if _pointer(event.index, event.position, event.pressed, true):
			get_viewport().set_input_as_handled()
	elif event is InputEventScreenDrag:
		if _pointers.has(event.index):
			_drag(event.index, event.position)
	elif event is InputEventMagnifyGesture:
		zoom_by((1.0 - event.factor) * 1.5)
	elif event is InputEventPanGesture:
		zoom_by(event.delta.y * 0.05)


func zoom_by(amount: float) -> void:
	zoom = clampf(zoom + amount, 0.0, 1.0)
	_hand_over()


func rotate_by(radians: float) -> void:
	yaw = wrapf(yaw + radians, -PI, PI)
	_hand_over()


## The first camera input during the opening dock shot starts the swing into the player arm.
func _hand_over() -> void:
	if departure == 0.0:
		departure = 0.001


## A press / release of one pointer. Returns true when a release was a tap that walked or picked something.
func _pointer(id: int, at: Vector2, pressed: bool, walks: bool) -> bool:
	if pressed:
		_pointers[id] = {"start": at, "at": at, "dragged": false, "walks": walks}
		_pinch = 0.0
		return false
	if not _pointers.has(id):
		return false  # its press landed on a button (or before a panel closed)
	var p: Dictionary = _pointers[id]
	_pointers.erase(id)
	_pinch = 0.0
	if p.dragged or not p.walks or not _pointers.is_empty():
		return false
	# a lone finger of a two-finger pinch that lifts last is not a tap either
	if p.get("pinched", false):
		return false
	_tap(at)
	return true


func _drag(id: int, at: Vector2) -> void:
	var p: Dictionary = _pointers[id]
	var touches := []
	for k in _pointers:
		if k < 100:
			touches.append(k)
	if touches.size() >= 2 and id < 100:
		# pinch: the change of distance between the first two fingers zooms
		p.at = at
		for k in touches:
			_pointers[k].pinched = true
			_pointers[k].dragged = true
		var d: float = (_pointers[touches[0]].at as Vector2).distance_to(_pointers[touches[1]].at)
		if _pinch > 0.0 and d > 0.0:
			zoom_by((_pinch / d - 1.0) * 1.0)
		_pinch = d
		return
	if not p.dragged and at.distance_to(p.start) < DRAG_THRESHOLD_PX * _ui_scale():
		p.at = at
		return
	p.dragged = true
	var dx: float = at.x - (p.at as Vector2).x
	p.at = at
	rotate_by(-dx * YAW_PER_PX / _ui_scale())


func _ui_scale() -> float:
	var vp := get_viewport()
	return maxf(0.5, vp.get_visible_rect().size.y / 720.0) if vp != null else 1.0


func _notification(what: int) -> void:
	if what == NOTIFICATION_DISABLED:
		_pointers.clear()  # a panel opened mid-gesture: its release never comes here
		_pinch = 0.0


func _tap(pixel: Vector2) -> void:
	if tap_hook.is_valid() and tap_hook.call(pixel):
		return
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
	var turn := int(Input.is_physical_key_pressed(KEY_RIGHT)) - int(Input.is_physical_key_pressed(KEY_LEFT))
	if turn != 0:
		rotate_by(-turn * YAW_KEY_RATE * delta)
	# WASD follows the camera's yaw; during the opening orbit the first key keeps its world direction until release.
	# (a collision dodge alone does not turn held keys, so walking along a wall does not curve)
	if axis != held or (departure >= 1.0 and yaw != _held_yaw):
		held = axis
		_held_yaw = yaw
		heading = heading_for(axis, view_yaw() + dodge)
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


## The camera's yaw as the player sees it: the player yaw, plus the half turn of the opening dock shot (it faces south).
func view_yaw() -> float:
	return yaw + PI * (1.0 - smoothstep(0.0, 1.0, departure))


## The world direction of a WASD axis (x right, y down = S) for a camera turned `view` radians.
static func heading_for(axis: Vector2, view: float) -> Vector3:
	if axis == Vector2.ZERO:
		return Vector3.ZERO
	var right := Vector3.RIGHT.rotated(Vector3.UP, view)
	var forward := Vector3.FORWARD.rotated(Vector3.UP, view)
	return (right * axis.x - forward * axis.y).normalized()


## Arm length (m), pitch (degrees down) and aim lead (m) of the player arm at a zoom (0 close .. 1 far).
static func arm_at(z: float) -> Dictionary:
	var t := clampf(z, 0.0, 1.0)
	return {"arm": lerpf(ZOOM_NEAR.arm, ZOOM_FAR.arm, t), "pitch": lerpf(ZOOM_NEAR.pitch, ZOOM_FAR.pitch, t),
		"lead": lerpf(ZOOM_NEAR.lead, ZOOM_FAR.lead, t)}


## Pitch (radians) after the collision lift: never steeper than LIFT_MAX_DEGREES (or the arm's own pitch, if steeper).
static func lifted_pitch(pitch: float, lift_rad: float) -> float:
	return minf(pitch + maxf(0.0, lift_rad), maxf(pitch, deg_to_rad(LIFT_MAX_DEGREES)))


func _follow(delta: float) -> void:
	# The dock establishing shot faces south; it swings into the player arm on the first step (or camera input).
	if departure > 0:
		departure = minf(1.0, departure+delta/2.6)
	# Camera collision (anywhere on the island): when a house is between the Summoner and the camera the arm first
	# swings up over the roof (never past LIFT_MAX_DEGREES, so the Summoner's face and body stay in view); if it is
	# still blocked there (a wall right behind the Summoner, e.g. at a door) it swings round the Summoner (dodge, up to
	# DODGE_MAX_DEGREES either way, the player's own yaw is untouched); only if every arm is blocked does it pull in,
	# on the flattest arm that reaches nearly as far as the best one. All of it eases back once clear.
	var t := smoothstep(0.0,1.0,departure)
	var focus := player.position + Vector3.UP*0.65
	var want_arm := arm_at(zoom)
	var open_length := Vector2(open_back, open_up).length()
	var length := lerpf(open_length, want_arm.arm, t)
	var pitch := lerpf(atan2(open_up, open_back), deg_to_rad(want_arm.pitch), t)
	var lead := lerpf(open_lead, want_arm.lead, t)
	var want := 0.0
	var want_dodge := 0.0
	var free := 1.0
	if is_inside_tree():
		var pick := _clear_arm(focus, view_yaw(), pitch, length)
		want = pick[1] - pitch
		want_dodge = pick[0]
		free = clampf(pick[2]/length, minf(1.0, ARM_MIN/length), 1.0)
	# up fast (never stay blocked), down slowly (no bobbing at the edge of a roof); in fast, out slowly
	lift = want if delta <= 0.0 else lerpf(lift, want, 1.0 - exp(-(LIFT_UP_RATE if want > lift else LIFT_DOWN_RATE)*delta))
	var away := absf(want_dodge) > absf(dodge)
	dodge = want_dodge if delta <= 0.0 else lerpf(dodge, want_dodge, 1.0 - exp(-(DODGE_RATE if away else DODGE_BACK_RATE)*delta))
	arm = free if delta <= 0.0 else minf(free,arm+delta*1.8)
	var back := Vector3.BACK.rotated(Vector3.UP, view_yaw() + dodge)
	var p := lifted_pitch(pitch, lift)
	var offset := (back*cos(p) + Vector3.UP*sin(p))*length*arm
	camera.position = focus + offset
	camera.fov = camera_fov
	# the aim leads the Summoner (they sit a little below the middle); a pulled-in arm leads less
	camera.look_at(focus - back*lead*arm)


## The arm the collision settles on: [dodge radians, pitch radians, free length m]. The full arm at the wanted pitch
## when clear; else the cheapest clear mix of lift (to the cap) and swing round (dodge; DODGE_COST degrees of lift per
## degree of swing, the current side first); if all are blocked, the longest reach (cheapest among the near-best).
func _clear_arm(focus: Vector3, view: float, pitch: float, length: float) -> Array:
	var space := get_world_3d().direct_space_state
	var side := -1.0 if dodge < 0.0 else 1.0
	var cap := lifted_pitch(pitch, PI)
	var candidates := []  ## [cost, dodge, pitch]
	var o := 0.0
	while o <= DODGE_MAX_DEGREES + 0.01:
		var steps := 0
		while true:
			var q := lifted_pitch(pitch, deg_to_rad(LIFT_STEP_DEGREES)*steps)
			for sign in ([1.0] if o == 0.0 else [side, -side]):
				# the far side costs a little more, so the swing does not flip between sides
				candidates.append([steps*LIFT_STEP_DEGREES + o*DODGE_COST + (0.5 if sign != side else 0.0), deg_to_rad(o)*sign, q])
			if q >= cap - 0.0001:
				break
			steps += 1
		o += DODGE_STEP_DEGREES
	candidates.sort_custom(func(a, b) -> bool: return a[0] < b[0])
	var reach := []  ## [dodge, pitch, free length] of every blocked arm, cheapest first
	var best := 0.0
	# a sphere swept along the arm (not a thin ray), so the camera and its near view keep off walls, eaves and posts.
	# It starts PROBE_START m out (a thin ray covers that first stretch), so a wall the Summoner touches is not "inside" it.
	if _probe == null:
		_probe = PhysicsShapeQueryParameters3D.new()
		var ball := SphereShape3D.new()
		ball.radius = PROBE_RADIUS
		_probe.shape = ball
		_probe.collision_mask = 2
	for c in candidates:
		var back := Vector3.BACK.rotated(Vector3.UP, view + c[1])
		var dir: Vector3 = back*cos(c[2]) + Vector3.UP*sin(c[2])
		var f := _reach(space, focus, dir, length + ARM_MARGIN) - ARM_MARGIN
		if f >= length:
			return [c[1], c[2], length]
		reach.append([c[1], c[2], f])
		best = maxf(best, f)
	for c in reach:
		if c[2] >= best*0.85:
			return c
	return [0.0, pitch, ARM_MIN]


## How far (m) the camera can go from `focus` along `dir`, up to `most`.
func _reach(space: PhysicsDirectSpaceState3D, focus: Vector3, dir: Vector3, most: float) -> float:
	var start := minf(PROBE_START, most)
	var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(focus, focus + dir*start, 2))
	if not hit.is_empty():
		return focus.distance_to(hit.position)
	_probe.transform = Transform3D(Basis.IDENTITY, focus + dir*start)
	_probe.motion = dir*(most - start)
	var safe := space.cast_motion(_probe)
	if safe.is_empty():
		return most
	return start + safe[0]*(most - start)
