extends Control
## The round passive tree of a card (data/build/tree.json, 543 nodes, 629 edges) for the character screen's Build tab
## (client/build_tab.gd). Drawn cheaply for phones: one Node2D layer holds every edge and node in tree units and is
## moved / scaled by its transform, so a pan re-records nothing and a zoom re-records one canvas item (edges as two
## draw_multiline batches, nodes as untextured primitives that batch); a small screen-space overlay draws only the
## visible names, the selection ring and the path a tap would allocate.
## Input: drag (mouse or one finger) pans, wheel / pinch / trackpad gestures zoom about the pointer, a tap (press and
## release within BUILD_DRAG_SLOP) selects the nearest node within BUILD_TAP_RADIUS -> node_tapped(id).
## Display only: allocation state comes in through show_build(); every rule lives in logic/build/card_build.gd.

const CardTokens := preload("res://client/card_tokens.gd")
const CardBuild := preload("res://logic/build/card_build.gd")

signal node_tapped(id: String)

var s := 1.0  ## layout scale (CardTokens.scale_for)
var zoom := 0.3  ## screen px per tree unit
var pan := Vector2.ZERO  ## screen position of the tree origin (0, 0), relative to this control
var selected := ""
var path: Array = []  ## nodes a tap on the selection would allocate (preview)
var redraws := 0  ## how often the big layer was re-recorded (tests / perf shots)

var _data  ## build_data.gd (nodes, edges)
var _ids: Array = []
var _pos := {}  ## id -> Vector2 (tree units)
var _edge_pairs: Array = []  ## [[a, b]] unique
var _start := ""
var _taken := {}  ## allocated ids (+ the start)
var _elements := {}  ## allocated chosen element nodes -> picked element (Boss 2026-12-09)
var _open := {}  ## ids next to the allocation (could be taken next)
var _layer: Node2D
var _overlay: Control
var _drawn_zoom := -1.0
var _press := {}  ## touch index -> position (screen)
var _drag_from := Vector2.ZERO
var _dragging := false
var _pressed := false
var _pinch_dist := 0.0
var _extent := 900.0
var _wash := {}
var _mesh := ArrayMesh.new()
var _verts := PackedVector2Array()
var _cols := PackedColorArray()  ## axis -> [centre (tree units), radius]


func _ready() -> void:
	clip_contents = true
	mouse_filter = Control.MOUSE_FILTER_STOP
	focus_mode = Control.FOCUS_ALL
	_data = CardBuild.content().data
	_ids = _data.nodes.keys()
	_ids.sort()
	var far := 0.0
	for id in _ids:
		var p: Array = _data.nodes[id].get("pos", [0.0, 0.0])
		_pos[id] = Vector2(float(p[0]), float(p[1]))
		far = maxf(far, (_pos[id] as Vector2).length())
	_extent = far + 30.0
	var sums := {}
	for id in _ids:  # the soft axis washes sit on each axis region's nodes
		var ax := str(_data.nodes[id].get("axis", ""))
		if ax == "" or str(_data.nodes[id].get("region", "")) != ax:
			continue
		var e: Array = sums.get(ax, [Vector2.ZERO, 0])
		sums[ax] = [(e[0] as Vector2) + _pos[id], int(e[1]) + 1]
	for ax in sums:
		var centre: Vector2 = (sums[ax][0] as Vector2) / float(sums[ax][1])
		var r := 0.0
		for id in _ids:
			if str(_data.nodes[id].get("region", "")) == ax:
				r = maxf(r, ((_pos[id] as Vector2) - centre).length())
		_wash[ax] = [centre, r * 0.95]
	var seen := {}
	for a in _ids:
		for b in _data.edges[a]:
			var k: String = a + "|" + b if a < b else b + "|" + a
			if not seen.has(k):
				seen[k] = true
				_edge_pairs.append([a, b])
	_layer = Node2D.new()
	_layer.draw.connect(_draw_layer)
	add_child(_layer)
	_overlay = Control.new()
	_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_overlay.draw.connect(_draw_overlay)
	add_child(_overlay)
	resized.connect(func() -> void: _apply_view())
	gui_input.connect(_on_input)


## The card's start, its allocation (ids) and the element picks of its chosen element nodes; redraws the node layer.
func show_build(start: String, nodes: Array, elements: Dictionary = {}) -> void:
	_start = start
	_elements = elements.duplicate()
	_taken = {start: true}
	for n in nodes:
		_taken[str(n)] = true
	_open = {}
	for id in _taken:
		for nb in _data.edges.get(id, []):
			if not _taken.has(nb) and str(_data.nodes[nb]["kind"]) != "start":
				_open[nb] = true
	_redraw_layer()


func set_selection(id: String, preview_path: Array) -> void:
	selected = id
	path = preview_path.duplicate()
	_overlay.queue_redraw()


## Zoom that shows the whole tree in this control.
func fit_zoom() -> float:
	return maxf(minf(size.x, size.y), 1.0) / (_extent * 2.0)


func fit_all() -> void:
	zoom = fit_zoom()
	pan = size * 0.5
	_apply_view()


## Centres node `id` at `px_per_unit` zoom.
func focus_on(id: String, px_per_unit: float = 1.4) -> void:
	zoom = clampf(px_per_unit * s, fit_zoom() * CardTokens.BUILD_ZOOM_MIN, CardTokens.BUILD_ZOOM_MAX * s)
	pan = size * 0.5 - (_pos.get(id, Vector2.ZERO) as Vector2) * zoom
	_apply_view()


## Multiplies the zoom by `factor` about the screen point `at` (local).
func zoom_by(factor: float, at: Vector2) -> void:
	var before := (at - pan) / zoom
	zoom = clampf(zoom * factor, fit_zoom() * CardTokens.BUILD_ZOOM_MIN, CardTokens.BUILD_ZOOM_MAX * s)
	pan = at - before * zoom
	_apply_view()


func screen_of(id: String) -> Vector2:
	return pan + (_pos.get(id, Vector2.ZERO) as Vector2) * zoom


## The node under local point `at` (nearest within the tap radius), "" when none.
func node_at(at: Vector2) -> String:
	var best := ""
	var best_d := CardTokens.BUILD_TAP_RADIUS * maxf(s, 0.45) / 0.45 * 0.45
	best_d = maxf(best_d, 22.0)
	for id in _ids:
		var d := (screen_of(id) - at).length() - _radius_px(str(_data.nodes[id]["kind"]))
		if d < best_d:
			best_d = d
			best = id
	return best


func _apply_view() -> void:
	if _layer == null:
		return
	# keep some of the tree on screen
	var half := _extent * zoom
	for axis in 2:  # keep some of the tree on screen; a tree smaller than the view stays centred
		if half * 2.0 <= size[axis]:
			pan[axis] = size[axis] * 0.5
		else:
			pan[axis] = clampf(pan[axis], size[axis] - half, half)
	_layer.position = pan
	_layer.scale = Vector2(zoom, zoom)
	if absf(zoom - _drawn_zoom) > _drawn_zoom * 0.04:
		_redraw_layer()
	_overlay.queue_redraw()
	queue_redraw()


func _redraw_layer() -> void:
	_drawn_zoom = zoom
	_layer.queue_redraw()
	_overlay.queue_redraw()


func _radius_px(kind: String) -> float:
	return maxf(float(CardTokens.BUILD_NODE_R.get(kind, 5.0)) * zoom, float(CardTokens.BUILD_NODE_MIN_PX.get(kind, 2.0)) * s)


func _axis_color(n: Dictionary) -> Color:
	if str(n.get("kind", "")) == "keystone":
		return CardTokens.BUILD_LABEL_OUTLINE
	var axes: Array = [n["axis"]] if n.has("axis") else n.get("axes", [])
	if axes.size() == 1:
		return CardTokens.BUILD_AXIS.get(str(axes[0]), CardTokens.BUILD_NEUTRAL)
	if axes.size() == 2:
		return (CardTokens.BUILD_AXIS.get(str(axes[0]), CardTokens.BUILD_NEUTRAL) as Color).lerp(CardTokens.BUILD_AXIS.get(str(axes[1]), CardTokens.BUILD_NEUTRAL), 0.5)
	return CardTokens.BUILD_NEUTRAL


# ------------------------------------------------------------------------------------------------ drawing
func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), CardTokens.BUILD_TREE_BACK)
	for axis in _wash:  # a soft wash behind each axis region (where to look first)
		var c: Color = CardTokens.BUILD_AXIS.get(axis, CardTokens.BUILD_NEUTRAL)
		draw_circle(pan + (_wash[axis][0] as Vector2) * zoom, float(_wash[axis][1]) * zoom, Color(c, CardTokens.BUILD_AXIS_WASH))


## The big layer, in tree units (re-recorded on a zoom step or an allocation change, never on a pan).
func _draw_layer() -> void:
	redraws += 1
	_build_mesh()
	_layer.draw_mesh(_mesh, null)


## Every edge (a quad) and node (a fan per shape layer) as triangles with vertex colours in ONE ArrayMesh: the whole
## tree is a single draw call. Rebuilt on a zoom step (line widths and minimum node sizes are in screen px) or an
## allocation change; a pan only moves the layer.
func _build_mesh() -> void:
	var px := 1.0 / maxf(zoom, 0.0001)  # one screen px in tree units
	_verts.clear()
	_cols.clear()
	var thin := maxf(1.5 * s, 1.0) * px
	var thick := maxf(4.0 * s, 2.0) * px
	for e in _edge_pairs:
		var a: String = e[0]
		var b: String = e[1]
		var taken := _taken.has(a) and _taken.has(b)
		_quad(_pos[a], _pos[b], thick if taken else thin, CardTokens.BUILD_EDGE_TAKEN if taken else CardTokens.BUILD_EDGE)
	for id in _ids:
		var n: Dictionary = _data.nodes[id]
		var kind := str(n["kind"])
		var r := _radius_px(kind) * px
		var at: Vector2 = _pos[id]
		var taken := _taken.has(id)
		var fill: Color = CardTokens.BUILD_NODE_TAKEN if taken else CardTokens.BUILD_NODE_FILL
		if kind == "start" and id != _start:
			fill = CardTokens.BUILD_NODE_WALL
		var ring_w := maxf(1.5 * s, 1.0) * px
		if _open.has(id):  # can be taken next: a light ring (shape cue besides colour)
			_shape(kind, at, r + ring_w * 1.6, CardTokens.BUILD_NODE_OPEN)
		_shape(kind, at, r, _axis_color(n))
		_shape(kind, at, maxf(r - ring_w * 1.4, r * 0.55), fill)
		if taken and kind != "start":  # allocated: a dark centre dot as well as the gold (not hue only)
			_shape("small", at, r * 0.28, CardTokens.BUILD_LABEL_OUTLINE)
		if CardBuild.is_element_node(id):  # element node: a small diamond, its picked element's colour (letter in the overlay)
			var el := str(_elements.get(id, ""))
			_shape("keystone", at + Vector2(r * 0.9, -r * 0.9), maxf(r * 0.55, 2.5 * px), CardTokens.BUILD_LABEL_OUTLINE)
			_shape("keystone", at + Vector2(r * 0.9, -r * 0.9), maxf(r * 0.42, 1.9 * px), CardTokens.BUILD_ELEMENT.get(el, CardTokens.BUILD_ELEMENT_UNPICKED))
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = _verts
	arrays[Mesh.ARRAY_COLOR] = _cols
	_mesh.clear_surfaces()
	if not _verts.is_empty():
		_mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)


func _quad(a: Vector2, b: Vector2, w: float, c: Color) -> void:
	var d := (b - a).normalized().orthogonal() * w * 0.5
	for v in [a + d, b + d, b - d, a + d, b - d, a - d]:
		_verts.append(v)
		_cols.append(c)


func _fan(at: Vector2, pts: PackedVector2Array, c: Color) -> void:
	for i in pts.size():
		_verts.append(at)
		_verts.append(pts[i])
		_verts.append(pts[(i + 1) % pts.size()])
		for k in 3:
			_cols.append(c)


func _shape(kind: String, at: Vector2, r: float, color: Color) -> void:
	var pts := PackedVector2Array()
	match kind:
		"keystone":
			pts = PackedVector2Array([at + Vector2(0, -r), at + Vector2(r, 0), at + Vector2(0, r), at + Vector2(-r, 0)])
		"confluence":
			for i in 6:
				var a := PI / 3.0 * i + PI / 6.0
				pts.append(at + Vector2(cos(a), sin(a)) * r)
		"socket":
			var q := r * 0.8
			pts = PackedVector2Array([at + Vector2(-q, -q), at + Vector2(q, -q), at + Vector2(q, q), at + Vector2(-q, q)])
		_:
			var n := 12 if r * zoom > 6.0 else 8
			for i in n:
				var a := TAU * float(i) / float(n)
				pts.append(at + Vector2(cos(a), sin(a)) * r)
	_fan(at, pts, color)


## Names (screen space, only what is on screen and does not overlap), the selection and the preview path.
func _draw_overlay() -> void:
	var font := CardTokens.medium_font()
	var view := Rect2(Vector2.ZERO, size)
	if path.size() > 0:
		var prev := ""
		var line := PackedVector2Array()
		for id in path:
			if prev == "":
				for nb in _data.edges[id]:
					if _taken.has(nb):
						prev = nb
						break
			if prev != "":
				line.append(screen_of(prev))
				line.append(screen_of(id))
			prev = id
		if not line.is_empty():
			_overlay.draw_multiline(line, CardTokens.BUILD_EDGE_PATH, maxf(3.0 * s, 2.0))
		for id in path:
			_overlay.draw_arc(screen_of(id), _radius_px(str(_data.nodes[id]["kind"])) + 2.0, 0.0, TAU, 20, CardTokens.BUILD_EDGE_PATH, maxf(2.0 * s, 1.5))
	var px := maxi(int(round(CardTokens.FONT_BUILD_LABEL * s)), CardTokens.FONT_MIN)
	var used: Array[Rect2] = []
	var unit := zoom / maxf(s, 0.01)  # zoom in reference px per tree unit
	for pass_kind in [["start", "keystone", "confluence"], ["notable"]]:
		var need: float = CardTokens.BUILD_LABEL_KEYSTONE_ZOOM if pass_kind[0] == "start" else CardTokens.BUILD_LABEL_NOTABLE_ZOOM
		if unit < need:
			continue
		for id in _ids:
			var n: Dictionary = _data.nodes[id]
			if not pass_kind.has(str(n["kind"])) or (str(n["kind"]) == "start" and id != _start and unit < CardTokens.BUILD_LABEL_NOTABLE_ZOOM):
				continue
			var at := screen_of(id)
			if not view.grow(40.0).has_point(at):
				continue
			var text := str(n.get("name", id))
			var w := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x
			var box := Rect2(at + Vector2(-w * 0.5, _radius_px(str(n["kind"])) + 2.0), Vector2(w, px * 1.2))
			if not view.encloses(box) or used.any(func(u: Rect2) -> bool: return u.intersects(box)):
				continue
			used.append(box)
			var base := box.position + Vector2(0.0, px)
			_overlay.draw_string_outline(font, base, text, HORIZONTAL_ALIGNMENT_LEFT, -1, px, maxi(3, int(px * 0.22)), CardTokens.BUILD_LABEL_OUTLINE)
			_overlay.draw_string(font, base, text, HORIZONTAL_ALIGNMENT_LEFT, -1, px, CardTokens.BUILD_LABEL)
	# the picked element's letter next to each allocated element node (shape + letter, not colour only)
	if unit >= CardTokens.BUILD_LABEL_NOTABLE_ZOOM:
		var lpx := maxi(int(round(CardTokens.FONT_BUILD_SMALL * s)), CardTokens.FONT_MIN)
		for id in _elements:
			if not _pos.has(id) or not _taken.has(id):
				continue
			var at := screen_of(id) + Vector2(_radius_px(str(_data.nodes[id]["kind"])) * 1.6, -_radius_px(str(_data.nodes[id]["kind"])) * 1.1)
			if not view.has_point(at):
				continue
			var letter := str(CardTokens.BUILD_ELEMENT_LETTER.get(str(_elements[id]), "?"))
			_overlay.draw_string_outline(font, at, letter, HORIZONTAL_ALIGNMENT_LEFT, -1, lpx, maxi(3, int(lpx * 0.25)), CardTokens.BUILD_LABEL_OUTLINE)
			_overlay.draw_string(font, at, letter, HORIZONTAL_ALIGNMENT_LEFT, -1, lpx, CardTokens.BUILD_ELEMENT.get(str(_elements[id]), CardTokens.BUILD_LABEL))
	if selected != "" and _pos.has(selected):
		var r := _radius_px(str(_data.nodes[selected]["kind"])) + 5.0 * maxf(s, 0.6)
		_overlay.draw_arc(screen_of(selected), r + 2.0, 0.0, TAU, 32, CardTokens.BUILD_LABEL_OUTLINE, maxf(5.0 * s, 3.0))
		_overlay.draw_arc(screen_of(selected), r, 0.0, TAU, 32, CardTokens.BUILD_SELECT, maxf(3.0 * s, 2.0))


# ------------------------------------------------------------------------------------------------ input
func _on_input(event: InputEvent) -> void:
	if event is InputEventScreenTouch:
		var t := event as InputEventScreenTouch
		if t.pressed:
			_press[t.index] = t.position
		else:
			_press.erase(t.index)
		_pinch_dist = _pinch_distance()
		if _press.size() >= 2:
			_dragging = true  # a pinch never ends in a tap
		accept_event()
		return
	if event is InputEventScreenDrag:
		var d := event as InputEventScreenDrag
		_press[d.index] = d.position
		if _press.size() >= 2:
			var now := _pinch_distance()
			if _pinch_dist > 0.0 and now > 0.0:
				zoom_by(now / _pinch_dist, _pinch_centre())
			_pinch_dist = now
			accept_event()
		return
	if event is InputEventMagnifyGesture:
		var m := event as InputEventMagnifyGesture
		zoom_by(m.factor, m.position)
		accept_event()
		return
	if event is InputEventPanGesture:
		var g := event as InputEventPanGesture
		pan -= g.delta * 8.0 * maxf(s, 0.5)
		_apply_view()
		accept_event()
		return
	if event is InputEventMouseButton:
		var b := event as InputEventMouseButton
		if b.button_index == MOUSE_BUTTON_WHEEL_UP and b.pressed:
			zoom_by(1.15, b.position)
		elif b.button_index == MOUSE_BUTTON_WHEEL_DOWN and b.pressed:
			zoom_by(1.0 / 1.15, b.position)
		elif b.button_index == MOUSE_BUTTON_LEFT:
			if b.pressed:
				_pressed = true
				_dragging = _press.size() >= 2
				_drag_from = b.position
				grab_focus()
			else:
				if _pressed and not _dragging and _press.size() < 2:
					var id := node_at(b.position)
					if id != "":
						node_tapped.emit(id)
				_pressed = false
				_dragging = false
		accept_event()
		return
	if event is InputEventMouseMotion and _pressed:
		var mm := event as InputEventMouseMotion
		if _press.size() >= 2:
			return  # the pinch moves the view
		if not _dragging and (mm.position - _drag_from).length() > CardTokens.BUILD_DRAG_SLOP * maxf(s, 0.5):
			_dragging = true
		if _dragging:
			pan += mm.relative
			_apply_view()
		accept_event()


func _pinch_distance() -> float:
	if _press.size() < 2:
		return 0.0
	var pts: Array = _press.values()
	return ((pts[0] as Vector2) - (pts[1] as Vector2)).length()


func _pinch_centre() -> Vector2:
	var pts: Array = _press.values()
	return ((pts[0] as Vector2) + (pts[1] as Vector2)) * 0.5
