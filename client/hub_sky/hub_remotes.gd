extends Node3D
## Other Summoners on the Sky Island (Boss 2026-12-16).
## Shot tools compile this file before autoloads exist, so never name one (GameState, Online, Audio, …).
## The nearest FULL are the real rig: walk / run / idle, the two golden cards, a name.
## Everyone past that is one low-poly stand-in (robe, head, hair) tinted from their look.
## Those stand-ins share three MultiMeshes, so the whole far crowd is three draws.
## Names and the golden cards are hidden past SHOW_M. A far Summoner never gets cards.
## A near rig is the ordinary Summoner, ink outlines included. Outlines are never stripped.

const Avatar := preload("res://client/characters/studio05_character_model.gd")
const Orbit := preload("res://client/hub_sky/summoner_card_orbit.gd")
const Look := preload("res://logic/summoner_look.gd")
const Movement := preload("res://logic/movement.gd")
const Style := preload("res://client/draw_style/draw_style.gd")

const FULL := 8
const SHOW_M := 12.0
## Remotes are drawn this far behind the 10 Hz snapshots, so there is nearly always a next place to
## glide toward (one interval plus a little jitter) instead of arriving in 0.1 s and then waiting.
const RENDER_DELAY := 0.12
const SNAPSHOT_SEC := 0.1
## Past the newest snapshot a remote keeps its last velocity this long, then holds.
const EXTRAPOLATE_SEC := 0.1
const SNAP_M := 6.0
## Rank-8 hysteresis: a stand-in takes a full rig's place only when it is this much closer,
## and the rig has been full at least HOLD_SEC (unless the gap is past CLEAR_M, e.g. someone walked off).
const SWAP_MARGIN_M := 1.0
const HOLD_SEC := 1.5
const CLEAR_M := 3.0
## Building a full rig is the expensive part: at most this many per frame.
const BUILDS_PER_FRAME := 1
const OUTFIT_COLOR := {
	"academy": Color("314e7a"),
	"ranger": Color("5e6a38"),
	"royal": Color("8a3040"),
	"alchemist": Color("3c3560"),
}

var _actors := {}
var _clock := 0.0
var _focus := Vector3.ZERO
var _body: MultiMeshInstance3D
var _head: MultiMeshInstance3D
var _hair: MultiMeshInstance3D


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
		actor.row = row
		actor.target = Vector3(float(row.get("x", 0.0)), 0.0, float(row.get("z", 0.0)))
		_record(actor, actor.target)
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
		_drop_actor(id)


func clear_all() -> void:
	for id in _actors.keys():
		_drop_actor(id)
	_fill_crowd([])


func remote_count() -> int:
	return _actors.size()


## "full" (the real Summoner), "cheap" (the stand-in), or "" when that id is not here.
func visual_kind(id: String) -> String:
	if not _actors.has(id):
		return ""
	var model: Node = _actors[id].model
	if is_instance_valid(model) and model.visible and model.is_inside_tree():
		return "full"
	return "cheap"


func name_visible(id: String) -> bool:
	if not _actors.has(id):
		return false
	var label: Label3D = _actors[id].label
	return is_instance_valid(label) and label.visible


func orbit_visible(id: String) -> bool:
	if not _actors.has(id):
		return false
	var orbit: Node = _actors[id].orbit
	return is_instance_valid(orbit) and orbit.visible and orbit.is_inside_tree()


## How many far Summoners the shared stand-in is drawing.
func cheap_shown() -> int:
	if _body == null or _body.multimesh == null:
		return 0
	return _body.multimesh.instance_count if _body.visible else 0


func _ready() -> void:
	_crowd_nodes()


func _process(delta: float) -> void:
	_clock += maxf(delta, 0.0)
	var host = get_parent()
	if host != null and host.get("player") is Node3D:
		_focus = (host.player as Node3D).global_position
	# Place first, then rank, so the rank uses where everyone is drawn this frame.
	var dist := {}
	for id in _actors:
		var actor: Dictionary = _actors[id]
		var root: Node3D = actor.root
		if not is_instance_valid(root):
			continue
		root.position = _render_place(actor)
		dist[id] = root.global_position.distance_to(_focus)
	var want := _pick_full(dist)
	var builds := 0
	var cheap: Array = []
	var order: Array = dist.keys()
	order.sort_custom(func(a, b): return float(dist[a]) < float(dist[b]))
	for id in order:
		var actor: Dictionary = _actors[id]
		var near: bool = want.has(id)
		if near and not is_instance_valid(actor.model):
			# One new rig per frame. The rest stay stand-ins and get theirs on the next frames.
			if builds >= BUILDS_PER_FRAME:
				near = false
			else:
				builds += 1
		_tier(actor, near, float(dist[id]) <= SHOW_M)
		if not near:
			cheap.append(actor)
			continue
		_pose(actor, delta)
	_fill_crowd(cheap)


## Who should be a full rig: the nearest FULL, with hysteresis at the edge. Whoever is full now keeps
## the rig unless a stand-in is SWAP_MARGIN_M closer and the rig has been held HOLD_SEC (or the gap is
## past CLEAR_M), so a remote hovering at rank 8 does not flip full / cheap every frame.
func _pick_full(dist: Dictionary) -> Dictionary:
	var order: Array = dist.keys()
	order.sort_custom(func(a, b): return float(dist[a]) < float(dist[b]))
	var keep: Array = []
	for id in order:
		if bool(_actors[id].near):
			keep.append(id)
	while keep.size() > FULL:
		keep.pop_back()
	for id in order:
		if keep.has(id):
			continue
		if keep.size() < FULL:
			keep.append(id)
			continue
		var worst := ""
		for held in keep:
			if worst.is_empty() or float(dist[held]) > float(dist[worst]):
				worst = held
		var gap := float(dist[worst]) - float(dist[id])
		var held_for := _clock - float(_actors[worst].get("tier_at", -INF))
		if gap > SWAP_MARGIN_M and (held_for >= HOLD_SEC or gap > CLEAR_M):
			keep.erase(worst)
			keep.append(id)
	var out := {}
	for id in keep:
		out[id] = true
	return out


## A snapshot arrived. Timestamps follow the server's 10 Hz beat (re-anchored when the arrival drifts),
## so two packets landing in one frame still sit one interval apart. A jump past SNAP_M restarts the track.
func _record(actor: Dictionary, place: Vector3) -> void:
	var track: Array = actor.track
	if not track.is_empty() and (track[-1][1] as Vector3).distance_to(place) > SNAP_M:
		track.clear()
	var stamp := _clock
	if not track.is_empty():
		var beat := float(track[-1][0]) + SNAPSHOT_SEC
		stamp = beat if absf(_clock - beat) < SNAPSHOT_SEC * 1.5 else maxf(_clock, float(track[-1][0]) + 0.01)
	track.append([stamp, place])
	while track.size() > 8:
		track.pop_front()


## Where a remote is drawn now: RENDER_DELAY behind, between the two snapshots around that moment.
func _render_place(actor: Dictionary) -> Vector3:
	var track: Array = actor.track
	if track.is_empty():
		return actor.target
	var at := _clock - RENDER_DELAY
	if at <= float(track[0][0]):
		return track[0][1]
	for i in range(track.size() - 1):
		var t0 := float(track[i][0])
		var t1 := float(track[i + 1][0])
		if at <= t1:
			return (track[i][1] as Vector3).lerp(track[i + 1][1], clampf((at - t0) / maxf(t1 - t0, 0.001), 0.0, 1.0))
	var last: Vector3 = track[-1][1]
	if track.size() < 2:
		return last
	var t_last := float(track[-1][0])
	var t_prev := float(track[-2][0])
	var velocity: Vector3 = (last - (track[-2][1] as Vector3)) / maxf(t_last - t_prev, 0.001)
	return last + velocity * minf(at - t_last, EXTRAPOLATE_SEC)


func _ensure(id: String, row: Dictionary) -> void:
	if _actors.has(id) and is_instance_valid(_actors[id].root):
		var label: Label3D = _actors[id].label
		if label.text != str(row.get("name", "")):
			label.text = str(row.get("name", ""))
		return
	var root := Node3D.new()
	root.name = "Remote_" + id
	add_child(root)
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
	label.visible = false
	root.add_child(label)
	_actors[id] = {
		"root": root, "model": null, "label": label, "orbit": null,
		"target": root.position, "facing": Vector2.DOWN,
		"moving": false, "running": false, "placed": false,
		"look": "", "loaded": "", "near": false, "row": row, "track": [], "tier_at": -INF,
		"hair_color": Color("2a1c12"), "skin_color": Color("ddbfae"),
		"cloth_color": OUTFIT_COLOR["academy"],
	}


func _dress(actor: Dictionary, row: Dictionary) -> void:
	var key := "%s|%s|%s|%s|%s" % [row.get("hair", ""), row.get("hair_color", ""), row.get("iris", ""), row.get("skin", ""), row.get("outfit", "")]
	_paint(actor, row)
	if key == str(actor.look):
		return
	actor.look = key
	if bool(actor.near) and is_instance_valid(actor.model):
		_load(actor)


func _paint(actor: Dictionary, row: Dictionary) -> void:
	var hair := str(row.get("hair_color", ""))
	actor.hair_color = Color(hair) if hair.begins_with("#") and Color.html_is_valid(hair) else Color("2a1c12")
	var skin_id := str(row.get("skin", ""))
	actor.skin_color = Look.skin_color(skin_id) if not skin_id.is_empty() else Color("ddbfae")
	actor.cloth_color = OUTFIT_COLOR.get(str(row.get("outfit", "")), Color("4a5568"))


func _tier(actor: Dictionary, near: bool, close: bool) -> void:
	if bool(actor.near) != near or (near and not is_instance_valid(actor.model)):
		if bool(actor.near) != near:
			actor.tier_at = _clock
		actor.near = near
		if near:
			_ensure_full(actor)
		else:
			_drop_model(actor)
	var label: Label3D = actor.label
	if is_instance_valid(label):
		label.visible = close
	var orbit: Node = actor.orbit
	var want_orbit := near and close
	if want_orbit and not is_instance_valid(orbit):
		var cards := Orbit.new()
		cards.name = "CardOrbit"
		(actor.root as Node).add_child(cards)
		actor.orbit = cards
	elif not want_orbit and is_instance_valid(orbit):
		_detach(orbit)
		actor.orbit = null


func _ensure_full(actor: Dictionary) -> void:
	if not is_instance_valid(actor.model):
		var model := Avatar.new()
		model.name = "Model"
		Style.dress_hero(model)
		(actor.root as Node).add_child(model)
		actor.model = model
		actor.loaded = ""
	(actor.model as Node).visible = true
	_load(actor)


func _load(actor: Dictionary) -> void:
	var model: Node = actor.model
	if not is_instance_valid(model) or not model.has_method("load_summoner"):
		return
	var key := str(actor.look)
	if key == str(actor.loaded) and model.has_method("is_summoner") and model.is_summoner():
		return
	var row: Dictionary = actor.row
	var skin := Color(0, 0, 0, 0)
	var skin_id := str(row.get("skin", ""))
	if not skin_id.is_empty():
		skin = Look.skin_color(skin_id)
	if not model.load_summoner(str(row.get("hair", "")), int(row.get("iris", -1)), str(row.get("hair_color", "")), str(row.get("outfit", "")), skin):
		return
	actor.loaded = key
	if model.has_method("model_height") and model.model_height() > 0.01:
		model.scale = Vector3.ONE * (1.30 / model.model_height())


func _drop_model(actor: Dictionary) -> void:
	var model: Node = actor.model
	actor.model = null
	actor.loaded = ""
	if is_instance_valid(model):
		_detach(model)


func _drop_actor(id: String) -> void:
	if not _actors.has(id):
		return
	var actor: Dictionary = _actors[id]
	_drop_model(actor)
	var orbit: Node = actor.orbit
	if is_instance_valid(orbit):
		_detach(orbit)
	var root: Node = actor.root
	if is_instance_valid(root):
		_detach(root)
	_actors.erase(id)


func _detach(node: Node) -> void:
	node.visible = false
	var parent := node.get_parent()
	if parent != null:
		parent.remove_child(node)
	node.queue_free()


func _pose(actor: Dictionary, delta: float) -> void:
	var model: Node = actor.model
	if not is_instance_valid(model) or not model.has_method("set_pose"):
		return
	var running := bool(actor.running)
	var moving := bool(actor.moving)
	var speed := Movement.RUN_MULTIPLIER if running else (1.0 if moving else 0.0)
	var kind := "run" if running else ("walk" if moving else "idle")
	model.set_pose(kind, 0.0, speed, true, actor.facing, false)
	model.apply_pose(delta)


func _crowd_nodes() -> void:
	if _body != null:
		return
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = Color.WHITE
	mat.vertex_color_use_as_albedo = true
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	_body = _crowd_part("CrowdBody", _prism(0.26, 0.16, 0.0, 0.94, 6), mat)
	_head = _crowd_part("CrowdHead", _prism(0.13, 0.12, 0.96, 1.24, 6), mat)
	_hair = _crowd_part("CrowdHair", _prism(0.15, 0.04, 1.14, 1.36, 6), mat)


func _crowd_part(part_name: String, mesh: ArrayMesh, mat: Material) -> MultiMeshInstance3D:
	var many := MultiMeshInstance3D.new()
	many.name = part_name
	many.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	many.visible = false
	many.material_override = mat
	many.custom_aabb = AABB(Vector3(-40, -2, -40), Vector3(80, 8, 80))
	var multi := MultiMesh.new()
	multi.transform_format = MultiMesh.TRANSFORM_3D
	multi.use_colors = true
	multi.mesh = mesh
	multi.instance_count = 0
	many.multimesh = multi
	add_child(many)
	return many


func _fill_crowd(cheap: Array) -> void:
	_crowd_nodes()
	_paint_crowd(_body, cheap, "cloth")
	_paint_crowd(_head, cheap, "head")
	_paint_crowd(_hair, cheap, "hair")


func _paint_crowd(many: MultiMeshInstance3D, cheap: Array, slot: String) -> void:
	var multi := many.multimesh
	if multi.instance_count != cheap.size():
		multi.instance_count = cheap.size()
	many.visible = not cheap.is_empty()
	for i in cheap.size():
		var actor: Dictionary = cheap[i]
		var facing: Vector2 = actor.facing
		var root: Node3D = actor.root
		multi.set_instance_transform(i, Transform3D(Basis(Vector3.UP, atan2(facing.x, facing.y)), root.position))
		var color: Color = actor.cloth_color
		if slot == "head":
			color = actor.skin_color
		elif slot == "hair":
			color = actor.hair_color
		multi.set_instance_color(i, color)


static func _prism(radius_bottom: float, radius_top: float, y0: float, y1: float, sides: int) -> ArrayMesh:
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	var bottom: PackedVector3Array = PackedVector3Array()
	var top: PackedVector3Array = PackedVector3Array()
	for i in sides:
		var angle := TAU * float(i) / float(sides)
		bottom.append(Vector3(sin(angle) * radius_bottom, y0, cos(angle) * radius_bottom))
		top.append(Vector3(sin(angle) * radius_top, y1, cos(angle) * radius_top))
	for i in sides:
		var j := (i + 1) % sides
		_tri(tool, bottom[i], bottom[j], top[j])
		_tri(tool, bottom[i], top[j], top[i])
	for i in range(1, sides - 1):
		_tri(tool, top[0], top[i], top[i + 1])
		_tri(tool, bottom[0], bottom[i + 1], bottom[i])
	tool.generate_normals()
	return tool.commit()


static func _tri(tool: SurfaceTool, a: Vector3, b: Vector3, c: Vector3) -> void:
	tool.set_color(Color.WHITE)
	tool.add_vertex(a)
	tool.set_color(Color.WHITE)
	tool.add_vertex(b)
	tool.set_color(Color.WHITE)
	tool.add_vertex(c)
