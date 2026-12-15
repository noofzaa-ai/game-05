extends Node3D
## Other Summoners on the Sky Island (Boss 2026-12-16).
## Shot tools compile this file before autoloads exist, so never name one (GameState, Online, Audio, …).
## The nearest FULL are the real rig: walk / run / idle, the two golden cards, a name.
## Everyone past that is the same Summoner with the skeleton stepped less often, no orbit and no shadow.
## Names are Label3D (one quad each). The cards stay on the one MultiMesh the orbit already uses.

const Avatar := preload("res://client/characters/studio05_character_model.gd")
const Orbit := preload("res://client/hub_sky/summoner_card_orbit.gd")
const Look := preload("res://logic/summoner_look.gd")
const Movement := preload("res://logic/movement.gd")
const Style := preload("res://client/draw_style/draw_style.gd")

const FULL := 8
const FAR_POSE_SEC := 0.2
const CATCH := 12.0

var _actors := {}
var _focus := Vector3.ZERO


func apply_rows(rows: Array, self_id: String) -> void:
	var seen := {}
	for row in rows:
		if not row is Dictionary:
			continue
		var id := str(row.get("id", ""))
		if id.is_empty() or id == self_id:
			continue
		seen[id] = true
		_ensure(id, row)
		var actor: Dictionary = _actors[id]
		actor.target = Vector3(float(row.get("x", 0.0)), 0.0, float(row.get("z", 0.0)))
		actor.facing = Vector2(float(row.get("fx", 0.0)), float(row.get("fz", 1.0)))
		actor.moving = bool(row.get("moving", false)) or int(row.get("moving", 0)) != 0
		actor.running = bool(row.get("running", false)) or int(row.get("running", 0)) != 0
		if row.has("hair") or row.has("outfit"):
			_dress(actor, row)
		if not bool(actor.placed):
			actor.root.position = actor.target
			actor.placed = true
	var gone: Array = []
	for id in _actors:
		if not seen.has(id):
			gone.append(id)
	for id in gone:
		var root: Node = _actors[id].root
		if is_instance_valid(root):
			root.queue_free()
		_actors.erase(id)


func clear_all() -> void:
	for id in _actors:
		var root: Node = _actors[id].root
		if is_instance_valid(root):
			root.queue_free()
	_actors.clear()


func remote_count() -> int:
	return _actors.size()


func _process(delta: float) -> void:
	var host = get_parent()
	if host != null and host.get("player") is Node3D:
		_focus = (host.player as Node3D).global_position
	var order: Array = _actors.keys()
	order.sort_custom(func(a, b):
		var da := (_actors[a].root as Node3D).global_position.distance_squared_to(_focus)
		var db := (_actors[b].root as Node3D).global_position.distance_squared_to(_focus)
		return da < db)
	var rank := 0
	for id in order:
		var actor: Dictionary = _actors[id]
		var root: Node3D = actor.root
		if not is_instance_valid(root):
			continue
		var target: Vector3 = actor.target
		if root.position.distance_to(target) > 6.0:
			root.position = target
		else:
			root.position = root.position.lerp(target, 1.0 - exp(-CATCH * delta))
		var near: bool = rank < FULL
		rank += 1
		_tier(actor, near)
		actor.pose_in = float(actor.pose_in) - delta
		if near or float(actor.pose_in) <= 0.0:
			var step := delta if near else FAR_POSE_SEC
			actor.pose_in = 0.0 if near else FAR_POSE_SEC
			_pose(actor, step)


func _ensure(id: String, row: Dictionary) -> void:
	if _actors.has(id) and is_instance_valid(_actors[id].root):
		var label: Label3D = _actors[id].label
		if label.text != str(row.get("name", "")):
			label.text = str(row.get("name", ""))
		return
	var root := Node3D.new()
	root.name = "Remote"
	add_child(root)
	var model := Avatar.new()
	model.name = "Model"
	Style.dress_hero(model)
	root.add_child(model)
	var label := Label3D.new()
	label.name = "Name"
	label.text = str(row.get("name", ""))
	label.font = ThemeDB.fallback_font
	label.font_size = 48
	label.pixel_size = 0.005
	label.position = Vector3(0.0, 1.62, 0.0)
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.outline_size = 16
	label.modulate = Color("f6edd8")
	label.outline_modulate = Color("2a1c12")
	label.no_depth_test = false
	root.add_child(label)
	_actors[id] = {
		"root": root, "model": model, "label": label, "orbit": null,
		"target": root.position, "facing": Vector2.DOWN,
		"moving": false, "running": false, "placed": false,
		"look": "", "near": false, "pose_in": 0.0,
	}


func _dress(actor: Dictionary, row: Dictionary) -> void:
	var key := "%s|%s|%s|%s|%s" % [row.get("hair", ""), row.get("hair_color", ""), row.get("iris", ""), row.get("skin", ""), row.get("outfit", "")]
	if key == str(actor.look):
		return
	var model: Node = actor.model
	var skin_id := str(row.get("skin", ""))
	var skin := Color(0, 0, 0, 0)
	if not skin_id.is_empty():
		skin = Look.skin_color(skin_id)
	if not model.has_method("load_summoner"):
		return
	if not model.load_summoner(str(row.get("hair", "")), int(row.get("iris", -1)), str(row.get("hair_color", "")), str(row.get("outfit", "")), skin):
		return
	actor.look = key
	if model.has_method("model_height") and model.model_height() > 0.01:
		model.scale = Vector3.ONE * (1.30 / model.model_height())


func _tier(actor: Dictionary, near: bool) -> void:
	if bool(actor.near) == near:
		return
	actor.near = near
	var model: Node = actor.model
	_shadows(model, not near)
	var orbit: Node = actor.orbit
	if near and not is_instance_valid(orbit):
		var cards := Orbit.new()
		cards.name = "CardOrbit"
		(actor.root as Node).add_child(cards)
		actor.orbit = cards
	elif not near and is_instance_valid(orbit):
		orbit.queue_free()
		actor.orbit = null


func _pose(actor: Dictionary, delta: float) -> void:
	var model: Node = actor.model
	if not model.has_method("set_pose"):
		return
	var running := bool(actor.running)
	var moving := bool(actor.moving)
	var speed := Movement.RUN_MULTIPLIER if running else (1.0 if moving else 0.0)
	var kind := "run" if running else ("walk" if moving else "idle")
	model.set_pose(kind, 0.0, speed, true, actor.facing, false)
	model.apply_pose(delta)


func _shadows(node: Node, off: bool) -> void:
	if node is GeometryInstance3D:
		(node as GeometryInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF if off else GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	for child in node.get_children():
		_shadows(child, off)
