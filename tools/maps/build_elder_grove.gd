extends SceneTree
## Builds the Elder Grove boards (level-designer 2026-11-24, zone elder_tree, order 4): data/maps/elder_grove_*.json +
## art/maps/elder_grove/<id>.tscn + art/maps/elder_grove/meshes/<id>_{floor,dressing,kit}.res.
##   godot --headless --path . --script res://tools/maps/build_elder_grove.gd [-- map_id ...]
## Same contract as the orc / mummy islands (tools/maps/build_orc_camp.gd, build_mummy_pyramid.gd): the goblin courtyard
## board (16 x 9 m, same spawns, no cover: logic/auto_pilot.gd walks straight at its target) on a floating island whose
## whole top is this scene in three merged meshes, marked meta floating_island (client/arena_props.gd is_pyramid_island)
## and meta elder_grove (client/arena_props.gd is_grove_island: the warm leaf-light, the mossy underside, the motes).
##   Floor     3 surfaces: the board (goblin painted dirt tinted mossy loam), the margin + fascia (goblin painted grass
##             tinted deep moss), and the unshaded additive glow (shrine runes, lantern halos, canopy motes: on the floor
##             mesh because the floor is toon_no_outline, so the drawn style's ink hull never rings them dark). Sunlight
##             through the leaves is baked into the vertex colours (gold dapples); flat roots and the map's inlay (root
##             ring / flagstone path / stepping stones) lie on the board under 0.1 m.
##   Dressing  1 surface: the root-and-rotting-log walls north/east/west, hanging roots on the cliff, mossy stones, ferns,
##             grass and flowers (the verdant_reach painted props merged), low mushrooms on the open front.
##   Ferns     1 surface: the kit's three ferns (small / medium / large, the shared flora set), merged per map like the
##             dressing (20-odd small instances would be 20-odd draws), two-sided so the drawn style gives them no hull.
##   KitPieces the Elder Grove kit (art/props/elder_grove, tools/blender/build_elder_grove_kit.py): the elder tree (kit
##             v3, its own colour 1024 / normal 512 / MR 512 set), the Heart's root ring (flat inlay, flora set), corner
##             trees, the vine gate, the moss shrine, stone lanterns, standing stones, wall-end stumps, a fallen log,
##             glow caps.
##             Goblin Base pattern (assets_spec.md): ONE shared mesh .res per piece (art/props/elder_grove/meshes/, the
##             shared colour 1024 / normal 512 / MR 512 material), referenced by every map's .tscn, never re-embedded.
##             Placed as MeshInstance3D nodes, not MultiMesh: client/arena_props.gd hide_scene hides every
##             MultiMeshInstance3D of an arena board's art scene.
## Day light: 2-3 warm lantern lights at the shrine (light_lantern markers), no shadows; the rest is baked.
## Monster ids are a placeholder fixture (the elder family does not exist yet): the zone's journey will bring the real
## waves onto the spots in list order (melee x4, knight, melee, archer, mage), like the orc board.

const DIRT_TEX := "res://art/maps/goblin_base/painted/dirt.png"
const GRASS_TEX := "res://art/maps/goblin_base/painted/grass.png"
const PROP_DIR := "res://art/maps/verdant_reach/props/"
const KIT_DIR := "res://art/props/elder_grove/"
const KIT_PARTS := "res://art_source/props/elder_grove/kit_parts/"  ## authoring glbs (gitignored source side)
const KIT_COLOUR := KIT_DIR + "shared/elder_colour.png"
const KIT_NORMAL := KIT_DIR + "shared/elder_normal.png"
const KIT_MR := KIT_DIR + "shared/elder_mr.png"
## kit v3 texture sets (manifest row "set"): the ferns + root ring share "flora", the elder tree has "tree"
const KIT_SETS := {"": "elder", "flora": "elder_flora", "tree": "elder_tree"}
const FERNS := ["fern_small", "fern_medium", "fern_large"]
const ELDER_HEIGHT := 7.2  ## metres at layout scale 1 (the procedural elder was ~6.5 m; judged from the game captures)
const KIT_MESH_DIR := KIT_DIR + "meshes/"
const SCENE_DIR := "res://art/maps/elder_grove/"
const MESH_DIR := "res://art/maps/elder_grove/meshes/"
const MAP_DIR := "res://data/maps/"
const W := 8.0
const D := 4.5
const BOARD_Y := 0.02
const EDGE_Y := 0.14
const ISLAND_W := W + 3.6  ## = arena_props.MARGIN_X
const ISLAND_D := D + 3.4  ## = arena_props.MARGIN_Z
const WALL_N := -ISLAND_D + 0.6
const WALL_X := ISLAND_W - 0.6
const WALL_END := ISLAND_D - 1.5

## sRGB palette (written linear; stage_props turns vertex_color_is_srgb off)
const LOAM := Color(0.60, 0.74, 0.46)  ## x the painted dirt: a mossy brown-green loam
const LOAM_DARK := Color(0.48, 0.60, 0.38)
const MOSS := Color(0.60, 0.78, 0.46)  ## x the painted grass: deep cushion moss
const MOSS_DARK := Color(0.44, 0.60, 0.36)
const SUN := Color(1.0, 0.90, 0.52)  ## the light through the leaves, baked
const BARK := Color(0.46, 0.34, 0.24)
const BARK_DARK := Color(0.32, 0.23, 0.17)
const ROTWOOD := Color(0.52, 0.42, 0.30)
const ROOT := Color(0.40, 0.29, 0.20)
const LEAF := Color(0.36, 0.58, 0.26)
const LEAF_DARK := Color(0.22, 0.42, 0.20)
const LEAF_GOLD := Color(0.78, 0.80, 0.34)
const MOSS_CAP := Color(0.42, 0.64, 0.28)
const VINE := Color(0.30, 0.52, 0.22)
const STONE := Color(0.62, 0.64, 0.58)
const STONE_DARK := Color(0.46, 0.48, 0.44)
const CAP_RED := Color(0.80, 0.34, 0.24)
const CAP_CREAM := Color(0.94, 0.88, 0.72)
const RUNE := Color(0.62, 1.0, 0.70)
const FLAG := Color(0.66, 0.78, 0.92)  ## inlaid stone (x the painted dirt texture: a pale weathered stone)
const FLAG_MOSS := Color(0.50, 0.80, 0.52)

const SPOTS := [
	["melee", 2.6, -3.4], ["melee", 2.6, -1.13], ["melee", 2.6, 1.13], ["melee", 2.6, 3.4],
	["knight", 3.9, -3.4], ["melee", 3.9, 3.4], ["archer", 6.8, -3.4], ["mage", 6.8, 3.4]]
## Placeholder fixture (no elder family yet): family-neutral old monsters, never a goblin / mummy / orc.
const FIXTURE := {"melee": "dummy_grunt", "knight": "brute", "archer": "dummy_grunt", "mage": "dummy_grunt"}


## The three boards. elder = [x, z, scale] of the giant tree; trees = corner/side trees [x, z, scale];
## arch = [x, z, yaw] of the vine gate (or []); shrine = [x, z, yaw, scale]; inlay = the board's flat feature.
static func layouts() -> Dictionary:
	return {
		"elder_grove_heart": {
			"name": "Elder Grove Â· Heart Tree", "seed": 11,
			"design": "The giant elder tree stands in the middle of the north wall, its roots spilling over the back margin and running flat across the board into a ring of roots round a moss heart in the middle of the fight (the memorable feature, nothing to trip on). Sunlight falls through its canopy in gold dapples. A small mossy shrine with two stone lanterns sits on the east margin, smaller trees in the back corners, ferns and glow-capped mushrooms on the open front cliff.",
			"elder": [0.0, -6.7, 1.0], "trees": [[-10.2, -6.4, 0.8], [10.2, -6.4, 0.75], [-10.6, 2.6, 0.6]],
			"arch": [], "shrine": [10.15, 1.2, -90.0, 0.8], "inlay": "root_ring",
		},
		"elder_grove_gate": {
			"name": "Elder Grove Â· Vine Gate", "seed": 23,
			"design": "A great arch of twisted vines and old wood breaks the north root wall: the way into the grove. A mossy flagstone path runs from the gate south across the board, the elder tree leans in from the north-west corner, a ring of mossy standing stones and lanterns (the shrine) guards the west margin, corner tree north-east, ferns and mushrooms on the open front.",
			"elder": [-9.6, -6.5, 0.72], "trees": [[10.2, -6.4, 0.85], [10.6, 3.0, 0.6]],
			"arch": [0.0, -7.0, 0.0], "shrine": [-10.15, 1.0, 90.0, 0.8], "inlay": "flag_path",
		},
		"elder_grove_shrine": {
			"name": "Elder Grove Â· Moss Shrine", "seed": 37,
			"design": "The old moss shrine of the Grove Warden sits on a stepped stone dais in the middle of the north wall, lit by two stone lanterns and green runes; the elder tree rises from the north-east corner and a small vine arch opens the west wall. Stepping stones circle the middle of the board, flat roots cross it, ferns and mushrooms on the open front cliff.",
			"elder": [9.6, -6.4, 0.78], "trees": [[-10.2, -6.4, 0.8], [10.6, 3.4, 0.55]],
			"arch": [-10.7, -1.4, 90.0], "shrine": [0.0, -6.4, 0.0, 1.15], "inlay": "stepping",
		},
	}


class Acc:
	var v := PackedVector3Array()
	var n := PackedVector3Array()
	var uv := PackedVector2Array()
	var c := PackedColorArray()
	var i := PackedInt32Array()

	func quad(a: Vector3, b: Vector3, cc: Vector3, d: Vector3, color: Color, uvs: Array) -> void:
		var base := v.size()
		var normal := (b - a).cross(d - a)
		if normal.length() < 0.000001:
			normal = (cc - a).cross(d - a)
		normal = normal.normalized()
		for k in 4:
			v.append([a, b, cc, d][k])
			n.append(normal)
			uv.append(uvs[k])
			c.append(color)
		i.append_array([base, base + 3, base + 2, base, base + 2, base + 1])

	func fan(centre: Vector3, radius: float, inner: Color, outer: Color, segments: int, axis: Basis = Basis.IDENTITY) -> void:
		var base := v.size()
		v.append(centre)
		n.append(axis.y)
		uv.append(Vector2.ZERO)
		c.append(inner)
		for k in segments:
			var a := TAU * float(k) / segments
			v.append(centre + axis * (Vector3(cos(a), 0.0, sin(a)) * radius))
			n.append(axis.y)
			uv.append(Vector2.ZERO)
			c.append(outer)
		for k in segments:
			i.append_array([base, base + 1 + (k + 1) % segments, base + 1 + k])

	## Appends the arrays moved by `xf`; vertex colour from `paint(world_pos, world_normal, source_colour)`.
	func add(arrays: Array, xf: Transform3D, paint: Callable) -> void:
		var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var norms: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
		var uvs = arrays[Mesh.ARRAY_TEX_UV]
		var cols = arrays[Mesh.ARRAY_COLOR]
		var indices = arrays[Mesh.ARRAY_INDEX]
		var nb := xf.basis.inverse().transposed()
		var base := v.size()
		for k in verts.size():
			var p := xf * verts[k]
			var nn := (nb * norms[k]).normalized()
			v.append(p)
			n.append(nn)
			uv.append(uvs[k] if uvs != null and (uvs as PackedVector2Array).size() > k else Vector2.ZERO)
			c.append(paint.call(p, nn, cols[k] if cols != null and (cols as PackedColorArray).size() > k else Color.WHITE))
		if indices == null or (indices as PackedInt32Array).is_empty():
			for k in verts.size():
				i.append(base + k)
		else:
			for k in indices:
				i.append(base + k)

	func tris() -> int:
		return i.size() / 3

	func arrays() -> Array:
		var a := []
		a.resize(Mesh.ARRAY_MAX)
		a[Mesh.ARRAY_VERTEX] = v
		a[Mesh.ARRAY_NORMAL] = n
		a[Mesh.ARRAY_TEX_UV] = uv
		a[Mesh.ARRAY_COLOR] = c
		a[Mesh.ARRAY_INDEX] = i
		return a


static func lin(color: Color) -> Color:
	var out := color.srgb_to_linear()
	out.a = color.a
	return out


static func _hash2(a: int, b: int, s: int = 0) -> float:
	var h := (a * 73856093) ^ (b * 19349663) ^ (s * 83492791) ^ 4271
	h = (h ^ (h >> 13)) * 1274126177
	return float(absi(h) % 1000) / 1000.0


## Sun through the leaves (0..1): soft gold dapples, strongest under the open sky over the board, broken by the canopy.
static func dapple(x: float, z: float) -> float:
	var a := sin(x * 1.3 + sin(z * 0.9) * 1.6) * sin(z * 1.55 - x * 0.35) + sin((x + z) * 0.8) * 0.45
	return clampf(smoothstep(0.15, 0.85, a), 0.0, 1.0)


static func sunlit(color: Color, x: float, z: float, amount: float = 0.35) -> Color:
	return color.lerp(SUN, dapple(x, z) * amount) * (1.0 + dapple(x, z) * amount * 0.4)


## ---- builder state -----------------------------------------------------------------------------------------------

var _dress: Acc
var _ferns: Acc
var _pieces: Dictionary = {}  ## kit piece id -> {"mesh": shared ArrayMesh (.res), "row": manifest row}
var _placed: Array = []  ## this map's kit pieces: [id, Transform3D]
var _glow: Acc
var _rng: RandomNumberGenerator
var _props: Dictionary = {}  ## verdant prop name -> surface arrays
var _lights: Array = []  ## [x, y, z] light_lantern markers


func _load_props() -> bool:
	for name in ["grass", "flower"]:  # (ferns: the kit's fern pieces since kit v3)
		var path: String = PROP_DIR + name + ".glb"
		if not ResourceLoader.exists(path):
			printerr("missing prop ", path)
			return false
		var scene := (load(path) as PackedScene).instantiate()
		var meshes := scene.find_children("*", "MeshInstance3D", true, false)
		if meshes.is_empty():
			scene.free()
			return false
		_props[name] = (meshes[0] as MeshInstance3D).mesh.surface_get_arrays(0)
		scene.free()
	return _load_kit()


## The Elder Grove kit (art/props/elder_grove/manifest.json): each authoring glb's one surface (bottom-centred, +Z front,
## game scale, UV into the shared set, COLOR_0 contact shade).
func _load_kit() -> bool:
	var manifest = JSON.parse_string(FileAccess.get_file_as_string(KIT_DIR + "manifest.json"))
	if not manifest is Dictionary:
		printerr("missing ", KIT_DIR, "manifest.json (run tools/blender/build_elder_grove_kit.py)")
		return false
	for row in manifest.parts:
		var doc := GLTFDocument.new()
		var state := GLTFState.new()
		if doc.append_from_file(ProjectSettings.globalize_path(KIT_PARTS + str(row.id) + ".glb"), state) != OK:
			printerr("missing kit part ", row.id)
			return false
		var scene := doc.generate_scene(state)
		var found := scene.find_children("*", "MeshInstance3D", true, false)
		if scene is MeshInstance3D:
			found = [scene]
		if found.is_empty():
			scene.free()
			return false
		var mesh := ArrayMesh.new()
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, (found[0] as MeshInstance3D).mesh.surface_get_arrays(0))
		mesh.surface_set_material(0, _kit_material(str(row.get("set", ""))))
		scene.free()
		var path := KIT_MESH_DIR + str(row.id) + ".res"
		var saved := _save_mesh(mesh, path)
		if saved == null:
			return false
		row["runtime_bytes"] = FileAccess.get_file_as_bytes(path).size()
		_pieces[str(row.id)] = {"mesh": saved, "row": row}
	var f := FileAccess.open(KIT_DIR + "manifest.json", FileAccess.WRITE)
	f.store_string(JSON.stringify(manifest, "  ") + "\n")
	f.close()
	return true


static var _shared_kit_materials: Dictionary = {}


## One material per kit texture set (KIT_SETS): a shared colour 1024 / normal 512 / MR 512 set; COLOR_0 (the contact
## shade) multiplies. The flora set (thin fern fronds, the flat root ring) is two-sided: no culled holes, no ink hull.
static func _kit_material(kit_set: String = "") -> StandardMaterial3D:
	if not _shared_kit_materials.has(kit_set):
		var base: String = KIT_DIR + "shared/" + str(KIT_SETS[kit_set])
		var tex := StandardMaterial3D.new()
		tex.resource_name = "elder_kit" if kit_set.is_empty() else str(KIT_SETS[kit_set])
		tex.albedo_texture = load(base + "_colour.png")
		tex.normal_enabled = true
		tex.normal_texture = load(base + "_normal.png")
		tex.roughness_texture = load(base + "_mr.png")
		if kit_set == "flora":
			tex.cull_mode = BaseMaterial3D.CULL_DISABLED
		tex.roughness_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_GREEN
		tex.roughness = 1.0
		tex.metallic = 0.0
		tex.metallic_specular = 0.08
		tex.vertex_color_use_as_albedo = true
		tex.vertex_color_is_srgb = false  # (glTF COLOR_0 is linear)
		_shared_kit_materials[kit_set] = tex
	return _shared_kit_materials[kit_set]


## One kit piece on this map (yaw in degrees, uniform scale): a MeshInstance3D of the shared .res mesh.
func _piece(id: String, x: float, z: float, yaw_deg: float, s: float, y: float = EDGE_Y - 0.03) -> void:
	_placed.append([id, Transform3D(Basis(Vector3.UP, deg_to_rad(yaw_deg)).scaled(Vector3.ONE * s), Vector3(x, y, z))])


## The light anchor of a kit piece (manifest "lights", piece space) placed like _piece.
func _piece_light(id: String, x: float, z: float, yaw_deg: float, s: float, lift: float = 0.35) -> Vector3:
	var lights: Array = _pieces[id]["row"].get("lights", [])
	var local := Vector3(0, 0.8, 0) if lights.is_empty() else Vector3(lights[0][0], lights[0][1], lights[0][2])
	return Vector3(x, EDGE_Y, z) + Basis(Vector3.UP, deg_to_rad(yaw_deg)) * (local * s) + Vector3(0, lift, 0)


## ---- floor -------------------------------------------------------------------------------------------------------

static func _lines(a0: float, b0: float, b1: float, a1: float) -> Array:
	var out: Array = [a0]
	for end in [b0, b1, a1]:
		var start: float = out[-1]
		var count := maxi(1, int(round((end - start) / 0.5)))
		for k in count:
			out.append(lerpf(start, end, float(k + 1) / count))
	return out


func _floor_colour(x: float, z: float, s: int) -> Color:
	var inside: bool = absf(x) < W and absf(z) < D
	var noise := sin(x * 0.7 + sin(z * 0.5) * 1.7) * 0.5 + sin(z * 1.1 - x * 0.4) * 0.5
	var speck := _hash2(int(floor(x * 2.0)), int(floor(z * 2.0)), s) - 0.5
	if inside:
		var edge: float = minf(W - absf(x), D - absf(z))
		if edge < 0.3:
			return MOSS_DARK.lerp(LOAM_DARK, 0.5)  # the mossy kerb
		var base := LOAM.lerp(LOAM_DARK, 0.4 + noise * 0.3 + speck * 0.2)
		return sunlit(base, x, z, 0.2)
	var out: float = maxf(absf(x) - W, absf(z) - D)
	var base := MOSS.lerp(MOSS_DARK, clampf(0.35 + out * 0.08 + noise * 0.25 + speck * 0.2, 0.0, 1.0))
	return sunlit(base, x, z, 0.22)


func _floor_mesh(id: String, layout: Dictionary) -> ArrayMesh:
	var board := Acc.new()
	var moss := Acc.new()
	var s: int = layout.seed
	var xs := _lines(-ISLAND_W, -W, W, ISLAND_W)
	var zs := _lines(-ISLAND_D, -D, D, ISLAND_D)
	for j in zs.size() - 1:
		for k in xs.size() - 1:
			var x0: float = xs[k]
			var z0: float = zs[j]
			var sx: float = xs[k + 1] - x0
			var sz: float = zs[j + 1] - z0
			var cx := x0 + sx * 0.5
			var cz := z0 + sz * 0.5
			var inside: bool = absf(cx) < W and absf(cz) < D
			var corners := [Vector2(x0, z0), Vector2(x0 + sx, z0), Vector2(x0 + sx, z0 + sz), Vector2(x0, z0 + sz)]
			var p := []
			var cols := []
			for q in corners:
				p.append(Vector3(q.x, BOARD_Y if inside else EDGE_Y, q.y))
				cols.append(lin(_floor_colour(q.x if not inside else clampf(q.x, -W + 0.01, W - 0.01), q.y if not inside else clampf(q.y, -D + 0.01, D - 0.01), s)))
			var uvs := corners.map(func(q): return Vector2(q.x, q.y) / 4.0)
			var acc: Acc = board if inside else moss
			var base := acc.v.size()
			acc.quad(p[0], p[3], p[2], p[1], cols[0], [uvs[0], uvs[3], uvs[2], uvs[1]])
			# per-corner colours: smooth sun dapples
			acc.c[base + 1] = cols[3]
			acc.c[base + 2] = cols[2]
			acc.c[base + 3] = cols[1]
	# The board's step up to the margin (faces into the board): a dark mossy lip.
	var trim := lin(MOSS_DARK.darkened(0.25))
	for f in [[Vector3(W, 0, -D), Vector3(-W, 0, -D)], [Vector3(-W, 0, D), Vector3(W, 0, D)], [Vector3(-W, 0, -D), Vector3(-W, 0, D)], [Vector3(W, 0, D), Vector3(W, 0, -D)]]:
		var a: Vector3 = f[0]
		var b: Vector3 = f[1]
		moss.quad(a + Vector3(0, EDGE_Y, 0), b + Vector3(0, EDGE_Y, 0), b + Vector3(0, BOARD_Y, 0), a + Vector3(0, BOARD_Y, 0), trim,
			[Vector2(0, 0), Vector2(4, 0), Vector2(4, 0.03), Vector2(0, 0.03)])
	var grid_end := board.i.size()
	_inlay(board, layout)
	_face_up(board, grid_end)
	# The island's fascia: root-laced earth bands down to the client's rock underside.
	var bands := [[EDGE_Y, -0.25, Color(0.34, 0.46, 0.24)], [-0.25, -0.45, Color(0.30, 0.22, 0.16)], [-0.45, -1.0, Color(0.38, 0.29, 0.21)]]
	for f in [[Vector3(-ISLAND_W, 0, ISLAND_D), Vector3(ISLAND_W, 0, ISLAND_D)], [Vector3(ISLAND_W, 0, ISLAND_D), Vector3(ISLAND_W, 0, -ISLAND_D)], [Vector3(ISLAND_W, 0, -ISLAND_D), Vector3(-ISLAND_W, 0, -ISLAND_D)], [Vector3(-ISLAND_W, 0, -ISLAND_D), Vector3(-ISLAND_W, 0, ISLAND_D)]]:
		var a: Vector3 = f[0]
		var b: Vector3 = f[1]
		var segments := int(ceil(a.distance_to(b) / 1.0))
		for sg in segments:
			var p0: Vector3 = a.lerp(b, float(sg) / segments)
			var p1: Vector3 = a.lerp(b, float(sg + 1) / segments)
			for band in bands:
				moss.quad(Vector3(p0.x, band[0], p0.z), Vector3(p0.x, band[1], p0.z), Vector3(p1.x, band[1], p1.z), Vector3(p1.x, band[0], p1.z), lin(band[2]),
					[Vector2(sg * 0.25, band[0] * 0.25), Vector2(sg * 0.25, band[1] * 0.25), Vector2((sg + 1) * 0.25, band[1] * 0.25), Vector2((sg + 1) * 0.25, band[0] * 0.25)])
	var mesh := ArrayMesh.new()
	for pair in [[board, DIRT_TEX, "grove_floor"], [moss, GRASS_TEX, "grove_moss"]]:
		var acc: Acc = pair[0]
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, acc.arrays())
		var material := StandardMaterial3D.new()
		material.resource_name = pair[2]
		material.albedo_texture = load(pair[1])
		material.vertex_color_use_as_albedo = true
		material.vertex_color_is_srgb = false
		material.roughness = 1.0
		material.metallic_specular = 0.05
		mesh.surface_set_material(mesh.get_surface_count() - 1, material)
	# The glow (lantern halos, shrine runes, canopy motes) rides on the floor mesh: the floor is toon_no_outline, so the
	# drawn style's ink hull (which wraps a whole mesh) never rings the additive discs dark.
	if not _glow.v.is_empty():
		for k in _glow.v.size():  # (kept inside the island footprint: the floor's bounds are the island's)
			_glow.v[k] = Vector3(clampf(_glow.v[k].x, -ISLAND_W, ISLAND_W), _glow.v[k].y, clampf(_glow.v[k].z, -ISLAND_D, ISLAND_D))
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, _glow.arrays())
		mesh.surface_set_material(mesh.get_surface_count() - 1, _glow_material())
	return mesh


## The inlays are drawn with mixed windings: turn every triangle after `from` to the winding of the floor grid's first
## triangle (which faces up and is drawn), so none is back-face culled.
static func _face_up(acc: Acc, from: int) -> void:
	var up_sign := signf(((acc.v[acc.i[1]] - acc.v[acc.i[0]]).cross(acc.v[acc.i[2]] - acc.v[acc.i[0]])).y)
	for t in range(from, acc.i.size(), 3):
		var a := acc.v[acc.i[t]]
		var y := ((acc.v[acc.i[t + 1]] - a).cross(acc.v[acc.i[t + 2]] - a)).y
		if signf(y) != up_sign and absf(y) > 0.0:
			var keep := acc.i[t + 1]
			acc.i[t + 1] = acc.i[t + 2]
			acc.i[t + 2] = keep
	for k in range(0, acc.n.size()):
		if acc.n[k].y < 0.0:
			acc.n[k] = -acc.n[k]


## A flat root ribbon on the board (y under 0.1): a polyline of points, width tapering from w0 to w1.
func _flat_root(acc: Acc, pts: Array, w0: float, w1: float, color: Color, y: float) -> void:
	for k in pts.size() - 1:
		var a: Vector2 = pts[k]
		var b: Vector2 = pts[k + 1]
		var dir := (b - a).normalized()
		var side := Vector2(-dir.y, dir.x)
		var wa := lerpf(w0, w1, float(k) / (pts.size() - 1)) * 0.5
		var wb := lerpf(w0, w1, float(k + 1) / (pts.size() - 1)) * 0.5
		var col := lin(sunlit(color, a.x, a.y, 0.2))
		var hump := y + 0.015
		acc.quad(Vector3(a.x + side.x * wa, y, a.y + side.y * wa), Vector3(a.x, hump, a.y), Vector3(b.x, hump, b.y), Vector3(b.x + side.x * wb, y, b.y + side.y * wb), col,
			[Vector2(0, 0), Vector2(0, 0), Vector2(0, 0), Vector2(0, 0)])
		acc.quad(Vector3(a.x, hump, a.y), Vector3(a.x - side.x * wa, y, a.y - side.y * wa), Vector3(b.x - side.x * wb, y, b.y - side.y * wb), Vector3(b.x, hump, b.y), col.darkened(0.12),
			[Vector2(0, 0), Vector2(0, 0), Vector2(0, 0), Vector2(0, 0)])


## A winding root path from `from` towards `to` (xz) in `steps` steps.
func _wind(from: Vector2, to: Vector2, steps: int, wiggle: float) -> Array:
	var out: Array = []
	var dir := (to - from)
	var side := Vector2(-dir.y, dir.x).normalized()
	var phase := _rng.randf() * TAU
	for k in steps + 1:
		var t := float(k) / steps
		out.append(from.lerp(to, t) + side * sin(t * 5.0 + phase) * wiggle * (1.0 - t * 0.4))
	return out


func _disc(acc: Acc, x: float, z: float, y: float, r: float, color: Color, segments: int, squash: float = 1.0) -> void:
	var col := lin(color)
	var base := acc.v.size()
	acc.fan(Vector3(x, y, z), r, col, col.darkened(0.08), segments, Basis.from_scale(Vector3(1.0, 1.0, squash)))
	for k in range(base, acc.v.size()):
		acc.uv[k] = Vector2(acc.v[k].x, acc.v[k].z) / 4.0  # (world uvs on the painted dirt, like the floor grid)


func _inlay(acc: Acc, layout: Dictionary) -> void:
	var y := BOARD_Y + 0.02
	var elder: Array = layout.elder
	match str(layout.inlay):
		"root_ring":
			# Roots from the elder tree run south over the board into a ring round a moss heart.
			# The ring itself is the kit's root_ring piece (flat inlay, _kit_and_glow); flat roots run to it from the tree.
			for k in 5:
				var x0 := -1.6 + k * 0.8
				var end := Vector2(cos(-PI * 0.5 + (k - 2) * 0.5), sin(-PI * 0.5 + (k - 2) * 0.5)) * 1.65
				_flat_root(acc, _wind(Vector2(x0, -D + 0.05), end, 8, 0.25), 0.34, 0.16, ROOT, y)
		"flag_path":
			# Mossy flagstones from the gate (north) south across the board, then splitting east and west.
			var z := -D + 0.35
			var k := 0
			while z < D - 0.3:
				var x := sin(z * 0.6) * 0.35 + (_rng.randf() - 0.5) * 0.3
				_disc(acc, x - 0.38, z, y, 0.42 + _rng.randf() * 0.1, FLAG.lerp(FLAG_MOSS, 0.15 + _rng.randf() * 0.3), 7, 0.8)
				_disc(acc, x + 0.42, z + 0.25, y, 0.38 + _rng.randf() * 0.1, FLAG.lerp(FLAG_MOSS, 0.1 + _rng.randf() * 0.3), 7, 0.85)
				z += 0.95
				k += 1
			for k2 in 2:
				var px := _wind(Vector2(-0.6, -D + 0.1), Vector2(-6.5, -1.2), 6, 0.2) if k2 == 0 else _wind(Vector2(0.6, -D + 0.1), Vector2(6.5, -1.6), 6, 0.2)
				_flat_root(acc, px, 0.3, 0.12, ROOT, y)
		"stepping":
			for k in 14:
				var a := TAU * (float(k) + 0.5) / 14.0
				var at := Vector2(cos(a) * 3.4, sin(a) * 2.9)
				_disc(acc, at.x, at.y, y, 0.36, FLAG.lerp(FLAG_MOSS, 0.25), 8)
			_disc(acc, 0.0, 0.0, y, 0.85, FLAG.lerp(FLAG_MOSS, 0.15), 16)
			_disc(acc, 0.0, 0.0, y + 0.004, 0.5, FLAG_MOSS, 14)
			for k in 4:
				var from := Vector2(-3.5 + k * 2.3, -D + 0.05)
				_flat_root(acc, _wind(from, from + Vector2(_rng.randf_range(-1.5, 1.5), 3.0 + _rng.randf() * 1.5), 7, 0.3), 0.28, 0.1, ROOT, y)


## ---- dressing ----------------------------------------------------------------------------------------------------

func _shade(color: Color) -> Callable:
	return func(p: Vector3, nn: Vector3, _c: Color) -> Color:
		var top := clampf(nn.y, 0.0, 1.0)
		return lin(sunlit(color, p.x, p.z, 0.18 + top * 0.2) * (0.88 + top * 0.14))


func _prim(acc: Acc, m: PrimitiveMesh, at: Vector3, color: Color, basis: Basis = Basis.IDENTITY) -> void:
	acc.add(m.surface_get_arrays(0), Transform3D(basis, at), _shade(color))


func _cyl(acc: Acc, at: Vector3, r_bottom: float, r_top: float, h: float, segments: int, color: Color, basis: Basis = Basis.IDENTITY, caps: bool = false) -> void:
	var m := CylinderMesh.new()
	m.bottom_radius = r_bottom
	m.top_radius = r_top
	m.height = h
	m.radial_segments = segments
	m.rings = 1
	m.cap_top = caps
	m.cap_bottom = false
	_prim(acc, m, at, color, basis)


func _blob(acc: Acc, at: Vector3, r: float, scale: Vector3, color: Color, segments: int = 8, rings: int = 4) -> void:
	var m := SphereMesh.new()
	m.radius = r
	m.height = r * 2.0
	m.radial_segments = segments
	m.rings = rings
	_prim(acc, m, at, color, Basis.from_scale(scale))


func _box(acc: Acc, x: float, y0: float, z: float, sx: float, sy: float, sz: float, color: Color, yaw_deg: float = 0.0) -> void:
	var m := BoxMesh.new()
	m.size = Vector3(sx, sy, sz)
	_prim(acc, m, Vector3(x, y0 + sy * 0.5, z), color, Basis(Vector3.UP, deg_to_rad(yaw_deg)))


## A cylinder from a to b (a log, a branch, a root).
func _limb(acc: Acc, a: Vector3, b: Vector3, r0: float, r1: float, segments: int, color: Color) -> void:
	var dir := b - a
	var up := dir.normalized()
	var side := up.cross(Vector3.FORWARD if absf(up.z) < 0.9 else Vector3.RIGHT).normalized()
	var basis := Basis(side, up, side.cross(up).normalized())  # right-handed: keeps the cylinder's winding
	_cyl(acc, (a + b) * 0.5, r0, r1, dir.length(), segments, color, basis)


func _verdant(name: String, x: float, z: float, yaw: float, scale: float, tint: Color) -> void:
	var xf := Transform3D(Basis(Vector3.UP, yaw).scaled(Vector3.ONE * scale), Vector3(x, EDGE_Y - 0.02, z))
	_dress.add(_props[name], xf, func(p: Vector3, _nn: Vector3, c: Color) -> Color: return lin(sunlit(c.linear_to_srgb() * tint, p.x, p.z, 0.2)))


## One kit fern merged into this map's Ferns surface (the shared flora set; COLOR_0 kept: the contact shade).
func _fern(id: String, x: float, z: float, yaw_deg: float, s: float) -> void:
	var xf := Transform3D(Basis(Vector3.UP, deg_to_rad(yaw_deg)).scaled(Vector3.ONE * s), Vector3(x, EDGE_Y - 0.02, z))
	_ferns.add(_pieces[id]["mesh"].surface_get_arrays(0), xf, func(_p: Vector3, _nn: Vector3, c: Color) -> Color: return c)


## One rotting-wood stump of the wall, moss on its jagged top.
func _stump(x: float, z: float, h: float, r: float) -> void:
	var tone := ROTWOOD.lerp(BARK_DARK, _rng.randf() * 0.7)
	_cyl(_dress, Vector3(x, EDGE_Y - 0.3 + (h + 0.3) * 0.5, z), r * 1.15, r, h + 0.3, 6, tone)
	_cyl(_dress, Vector3(x, EDGE_Y + h + 0.12, z), r, r * 0.35, 0.24, 6, tone.darkened(0.15))
	if _rng.randf() < 0.6:
		_blob(_dress, Vector3(x, EDGE_Y + h + 0.06, z), r * 1.2, Vector3(1.0, 0.5, 1.0), MOSS_CAP.lerp(LEAF, _rng.randf() * 0.5), 6, 2)


## A root wall run from a to b (xz): stumps, two gnarled lying roots on the inner face, hanging vines, moss clumps.
var _gap := Vector2(INF, INF)  ## the vine arch's foot centre: the root wall leaves a gap there


func _in_gap(p: Vector2, pad: float = 0.0) -> bool:
	return p.distance_to(_gap) < 2.3 + pad  # (the kit's vine gate is 4.4 m wide)


func _root_wall(a: Vector2, b: Vector2, h: float, inner: Vector2) -> void:
	var length := a.distance_to(b)
	var count := int(round(length / 0.66))
	for k in count + 1:
		var p := a.lerp(b, float(k) / count)
		if _in_gap(p):
			continue
		var hk := h * (0.6 + _rng.randf() * 0.55)
		_stump(p.x, p.y, hk, 0.3 + _rng.randf() * 0.1)
	var along := (b - a).normalized()
	for row in [[0.45, 0.3, 0.32], [1.15, 0.42, 0.24]]:
		var pieces := int(ceil(length / 3.2))
		for k in pieces:
			var p0 := a.lerp(b, float(k) / pieces) + inner * float(row[1])
			var p1 := a.lerp(b, float(k + 1) / pieces) + inner * float(row[1]) + along * 0.3
			if _in_gap(p0, 0.6) or _in_gap(p1, 0.6) or _in_gap((p0 + p1) * 0.5, 0.6):
				continue
			var y0: float = EDGE_Y + float(row[0]) + _rng.randf() * 0.2
			var mid := (p0 + p1) * 0.5 + inner * 0.12
			_limb(_dress, Vector3(p0.x, y0, p0.y), Vector3(mid.x, y0 + 0.15, mid.y), float(row[2]), float(row[2]) * 0.85, 6, ROOT.lerp(BARK, _rng.randf()))
			_limb(_dress, Vector3(mid.x, y0 + 0.15, mid.y), Vector3(p1.x, y0 - 0.05, p1.y), float(row[2]) * 0.85, float(row[2]) * 0.75, 6, ROOT.lerp(BARK, _rng.randf()))
	# vines hanging off the top, on the inner face
	var vines := int(length / 1.1)
	for k in vines:
		var p := a.lerp(b, (float(k) + 0.5) / vines) + inner * 0.38
		if _in_gap(p - inner * 0.38):
			continue
		var top := EDGE_Y + h * (0.8 + _rng.randf() * 0.3)
		var hang := 0.6 + _rng.randf() * 1.0
		_box(_dress, p.x, top - hang, p.y, 0.06 if absf(along.x) < 0.5 else 0.09, hang, 0.09 if absf(along.x) < 0.5 else 0.06, VINE.lerp(LEAF_DARK, _rng.randf()))
		_blob(_dress, Vector3(p.x, top - hang, p.y), 0.13, Vector3.ONE, LEAF, 5, 2)


## Low clutter on a margin spot (ferns, grass, flowers, rocks): stays under 1.3 m.
func _clutter(x: float, z: float, kind: String) -> void:
	match kind:
		"fern":  # the kit's ferns; the open front (camera side) gets the small / medium ones only
			var pick: int = _rng.randi() % (2 if z > D else 3)
			_fern(FERNS[pick], x, z, _rng.randf() * 360.0, 0.85 + _rng.randf() * 0.3)
		"grass":
			_verdant("grass", x, z, _rng.randf() * TAU, 0.8 + _rng.randf() * 0.5, Color(0.9, 1.0, 0.85))
		"flower":
			_verdant("flower", x, z, _rng.randf() * TAU, 0.8 + _rng.randf() * 0.4, Color.WHITE)
		"rock":
			var rr := 0.16 + _rng.randf() * 0.14
			_blob(_dress, Vector3(x, EDGE_Y + rr * 0.3, z), rr, Vector3(1.3, 0.7, 1.0), STONE.lerp(STONE_DARK, _rng.randf()), 6, 3)
			_blob(_dress, Vector3(x, EDGE_Y + rr * 0.65, z), rr * 0.85, Vector3(1.3, 0.3, 1.0), MOSS_CAP, 6, 2)
		"mushroom":
			var h := 0.18 + _rng.randf() * 0.22
			_cyl(_dress, Vector3(x, EDGE_Y + h * 0.5, z), 0.05, 0.04, h, 5, CAP_CREAM)
			_blob(_dress, Vector3(x, EDGE_Y + h, z), 0.14 + h * 0.3, Vector3(1.0, 0.55, 1.0), CAP_RED if _rng.randf() < 0.6 else Color(0.86, 0.62, 0.30), 6, 2)


func _dressing(id: String, layout: Dictionary) -> void:
	var arch: Array = layout.arch
	_gap = Vector2(INF, INF) if arch.is_empty() else Vector2(float(arch[0]), float(arch[1]))
	_root_wall(Vector2(-WALL_X - 0.3, WALL_N), Vector2(WALL_X + 0.3, WALL_N), 2.6, Vector2(0, 1))
	for side in [-1.0, 1.0]:
		_root_wall(Vector2(side * WALL_X, WALL_N + 0.6), Vector2(side * WALL_X, WALL_END), 2.2, Vector2(-side, 0))
		# The wall's end at the open front: the kit's rotting stump (x beyond the board: allowed tall).
		_piece("stump", side * WALL_X, WALL_END + 0.6, -side * 35.0, 1.2)
	# Hanging roots under the island's front and side lips (below the floor: never block the view).
	for k in 30:
		var t := float(k) / 29.0
		var x := lerpf(-ISLAND_W + 0.3, ISLAND_W - 0.3, t)
		var hang := 0.6 + _rng.randf() * 1.4
		_limb(_dress, Vector3(x, -0.3, ISLAND_D + 0.02), Vector3(x + _rng.randf_range(-0.3, 0.3), -0.3 - hang, ISLAND_D + 0.12), 0.06, 0.015, 4, ROOT)
	# Front margin: only low things (the camera side): ferns, mushrooms, grass, rocks, flowers.
	var front_kinds := ["fern", "fern", "grass", "grass", "mushroom", "flower", "rock", "grass"]
	for k in 34:
		var x := _rng.randf_range(-ISLAND_W + 0.4, ISLAND_W - 0.4)
		var z := _rng.randf_range(D + 0.85, ISLAND_D - 0.3)
		_clutter(x, z, front_kinds[k % front_kinds.size()])
	# Side and back margins: denser ferns and grass between the wall and the board.
	for k in 40:
		var side := -1.0 if k % 2 == 0 else 1.0
		var x: float
		var z: float
		if k % 3 == 0:
			x = _rng.randf_range(-ISLAND_W + 1.0, ISLAND_W - 1.0)
			z = _rng.randf_range(WALL_N + 0.8, -D - 0.85)
		else:
			x = side * _rng.randf_range(W + 0.8, WALL_X - 0.7)
			z = _rng.randf_range(-D, D + 1.5)
		_clutter(x, z, ["fern", "grass", "fern", "flower", "mushroom", "grass", "rock"][k % 7])
	# Mossy boulders on the side margins.
	for k in 6:
		var side := -1.0 if k % 2 == 0 else 1.0
		var at := Vector3(side * _rng.randf_range(W + 0.8, W + 2.2), EDGE_Y + 0.05, _rng.randf_range(-3.5, 4.5))
		var r := 0.35 + _rng.randf() * 0.25
		_blob(_dress, at, r, Vector3(1.2, 0.8, 1.0), STONE.lerp(STONE_DARK, _rng.randf()), 8, 4)
		_blob(_dress, at + Vector3(0, r * 0.55, 0), r * 0.9, Vector3(1.2, 0.35, 1.0), MOSS_CAP, 8, 3)


## ---- kit: trees, arch, shrine ------------------------------------------------------------------------------------

## The giant elder tree: the kit's elder_tree (kit v3), turned towards the board's middle, its depth squashed to
## ELDER_DEPTH (the generated roots reach ~3.4 m forward at 6.3 m tall; the game camera sees the tree from the front, so
## a shallower tree keeps its front silhouette and lets the trunk stand on the back margin like the procedural one),
## then pushed back (away from the board) until nothing of it stands on or hangs over the board. Its painted glowing
## hollow gets a soft additive glow and light motes hang under its canopy.
const ELDER_DEPTH := 0.55


func _elder(x: float, z: float, s: float) -> void:
	var yaw := 0.0 if absf(x) < 2.0 else rad_to_deg(atan2(-x, -z)) * 0.7  # (corner trees turn in towards the board)
	var scale := ELDER_HEIGHT * s / float(_pieces["elder_tree"]["row"]["size_godot_whd"][1])
	var at := Vector2(x, z)
	var away := at.normalized()
	var verts: PackedVector3Array = _pieces["elder_tree"]["mesh"].surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	var face := Basis(Vector3.UP, deg_to_rad(yaw))
	var basis := face * Basis.from_scale(Vector3(scale, scale, scale * ELDER_DEPTH))
	for step in 60:
		var hit := false
		for v in verts:
			var w := basis * v + Vector3(at.x, EDGE_Y - 0.03, at.y)
			if w.y > 0.1 and absf(w.x) < W + 0.1 and absf(w.z) < D + 0.1:
				hit = true
				break
		if not hit:
			break
		at += away * 0.1
	_placed.append(["elder_tree", Transform3D(basis, Vector3(at.x, EDGE_Y - 0.03, at.y))])
	_elder_at = Vector3(at.x, EDGE_Y, at.y)
	var anchor: Array = _pieces["elder_tree"]["row"]["lights"][0]
	var hollow := Vector3(at.x, EDGE_Y, at.y) + basis * Vector3(anchor[0], anchor[1], anchor[2])
	_glow.fan(hollow + face * Vector3(0, 0, 0.3 * scale), 0.45 * scale, lin(Color(0.80, 1.0, 0.55, 0.5)), lin(Color(0.6, 1.0, 0.4, 0.0)), 12, face * Basis(Vector3.RIGHT, PI * 0.5))
	for k in 8:  # glowing motes hanging under the canopy (fake light: unshaded discs), off the board
		var p := _elder_at + face * Vector3(_rng.randf_range(-2.6, 2.6), _rng.randf_range(2.4, 3.6), _rng.randf_range(-1.5, 0.6)) * s
		p.z = minf(p.z, -D - 0.6)
		_glow.fan(p, 0.18, lin(Color(1.0, 0.92, 0.55, 0.85)), lin(Color(1.0, 0.85, 0.4, 0.0)), 8, Basis(Vector3.RIGHT, PI * 0.5))


var _elder_at := Vector3.ZERO


## A smaller grove tree (corner / side): the kit's corner tree, turned so its long canopy runs along the wall.
func _tree(x: float, z: float, s: float) -> void:
	var yaw := 90.0 if absf(x) > W + 1.5 and absf(z) < D else _rng.randf_range(-20.0, 20.0)
	_piece("corner_tree", x, z, yaw, s * 1.05)


## The vine gate: the kit's arch of twisted vines and mossy stone posts (4.4 m wide, 3 m opening), a soft glow under
## its keystone.
func _arch(x: float, z: float, yaw_deg: float) -> void:
	var b := Basis(Vector3.UP, deg_to_rad(yaw_deg))
	_piece("vine_gate", x, z, yaw_deg, 1.0)
	var p := Vector3(x, EDGE_Y, z) + b * Vector3(0, 2.75, 0.35)
	_glow.fan(p, 0.35, lin(Color(0.75, 1.0, 0.6, 0.6)), lin(Color(0.6, 1.0, 0.5, 0.0)), 10, b * Basis(Vector3.RIGHT, PI * 0.5))


## The moss shrine: the kit's stepped dais and rune stone (its painted rune gets a soft green glow), the kit's standing
## stones round the back, two kit stone lanterns in front (real warm lights at their painted windows).
func _shrine(x: float, z: float, yaw_deg: float, s: float) -> void:
	var b := Basis(Vector3.UP, deg_to_rad(yaw_deg))
	var o := Vector3(x, EDGE_Y, z)
	var at := func(lx: float, lz: float) -> Vector3: return o + b * (Vector3(lx, 0, lz) * s)
	_piece("moss_shrine", x, z, yaw_deg, s * 0.85)
	# the rune is painted on the stone's front face (the kit piece faces +Z): a faint glow over it
	var face := o + b * Vector3(0, 1.05 * s, 1.03 * s * 0.85)
	_glow.fan(face, 0.22 * s, lin(Color(0.7, 1.0, 0.75, 0.75)), lin(Color(0.5, 1.0, 0.6, 0.0)), 10, b * Basis(Vector3.RIGHT, PI * 0.5))
	for k in 3:
		var a := PI * (0.2 + 0.6 * float(k) / 2.0)
		var sp: Vector3 = at.call(cos(a) * 1.7, -sin(a) * 1.15 - 0.3)
		_piece("standing_stone", sp.x, sp.z, yaw_deg + _rng.randf_range(-25, 25), s * (0.55 + _rng.randf() * 0.2))
	for side in [-1.0, 1.0]:
		var lp: Vector3 = at.call(side * 1.45, 1.05)
		var ls := 0.72
		_piece("stone_lantern", lp.x, lp.z, yaw_deg, ls)
		var window := _piece_light("stone_lantern", lp.x, lp.z, yaw_deg, ls, 0.0)
		_glow.fan(window + Vector3(0, 0.02, 0), 0.45, lin(Color(1.0, 0.85, 0.45, 0.55)), lin(Color(1.0, 0.75, 0.3, 0.0)), 12)
		_lights.append(window + Vector3(0, 0.4, 0))


## Glow caps on the side margins: the kit's two clusters, small (they stay under the wall line, never on the board).
func _glow_caps() -> void:
	for k in 6:
		var side := -1.0 if k % 2 == 0 else 1.0
		var at := Vector3(side * _rng.randf_range(W + 0.9, W + 2.2), EDGE_Y, _rng.randf_range(-D + 0.5, D))
		_piece("glowcap_a" if k % 3 != 2 else "glowcap_b", at.x, at.z, _rng.randf() * 360.0, 0.32 + _rng.randf() * 0.12)


func _kit_and_glow(layout: Dictionary) -> void:
	var e: Array = layout.elder
	_elder(float(e[0]), float(e[1]), float(e[2]))
	if str(layout.inlay) == "root_ring":  # the Heart's centrepiece: the kit's flat root ring round the moss heart
		_piece("root_ring", 0.0, 0.0, 8.0, 1.0, BOARD_Y + 0.004)
		_glow.fan(Vector3(0.0, BOARD_Y + 0.066, 0.0), 1.1, lin(Color(0.85, 1.0, 0.5, 0.3)), lin(Color(0.7, 1.0, 0.4, 0.0)), 18)
	for t in layout.trees:
		_tree(float(t[0]), float(t[1]), float(t[2]))
	if not (layout.arch as Array).is_empty():
		_arch(float(layout.arch[0]), float(layout.arch[1]), float(layout.arch[2]))
	var sh: Array = layout.shrine
	_shrine(float(sh[0]), float(sh[1]), float(sh[2]), float(sh[3]))
	_glow_caps()
	# a hollow fallen log on the back margin, away from the elder tree, the gate gap and the shrine
	var lx: float = -6.0 if float(e[0]) >= 0.0 else 6.0
	if absf(lx - float(sh[0])) < 3.0 and float(sh[1]) < -5.0:
		lx = -lx
	_piece("fallen_log", lx, -D - 1.35, 8.0 if lx < 0.0 else 172.0, 0.85)


func _ferns_mesh() -> ArrayMesh:
	var out := ArrayMesh.new()
	out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, _ferns.arrays())
	out.surface_set_material(0, _kit_material("flora"))
	return out


static func _glow_material() -> StandardMaterial3D:
	var glow_material := StandardMaterial3D.new()
	glow_material.resource_name = "grove_glow"  # *_glow: unshaded, additive, never inked
	glow_material.vertex_color_use_as_albedo = true
	glow_material.vertex_color_is_srgb = false
	glow_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	glow_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	glow_material.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	glow_material.cull_mode = BaseMaterial3D.CULL_DISABLED
	return glow_material


## ---- scene + map -------------------------------------------------------------------------------------------------

func _save_mesh(mesh: Mesh, path: String) -> Mesh:
	if ResourceSaver.save(mesh, path, ResourceSaver.FLAG_COMPRESS) != OK:
		printerr("cannot save ", path)
		return null
	return load(path)


func _instance(root: Node3D, node_name: String, mesh: Mesh) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	node.name = node_name
	node.mesh = mesh
	root.add_child(node)
	node.owner = root
	return node


func _marker(root: Node3D, node_name: String, at: Vector3) -> void:
	var marker := Node3D.new()
	marker.name = node_name
	marker.position = at
	root.add_child(marker)
	marker.owner = root


## Mote emitters (client/arena_props.gd add_grove_island): over the margins and under the canopies, never in front.
func _motes(layout: Dictionary) -> PackedVector3Array:
	var out := PackedVector3Array()
	out.append(Vector3(_elder_at.x, 3.8, minf(_elder_at.z + 1.2, -D - 0.6)))
	for t in layout.trees:
		out.append(Vector3(float(t[0]), 2.2, float(t[1]) + 0.8))
	out.append(Vector3(-W - 1.5, 1.0, 0.0))
	out.append(Vector3(W + 1.5, 1.0, 0.0))
	return out


func _map_json(id: String, layout: Dictionary) -> Dictionary:
	var spawns: Array = []
	for s in SPOTS:
		spawns.append({"type": FIXTURE[s[0]], "level": 1, "position": [s[1], 0.05, s[2]]})
	return {
		"version": 1, "id": id, "name": layout.name,
		"_design": "Elder Grove zone (level-designer 2026-11-24; zone elder_tree, order 4). Generated by tools/maps/build_elder_grove.gd (edit the script, not this file): the goblin courtyard board (same bounds, spawns, no cover) on a floating island deep in an ancient giant-tree forest: mossy loam board, cushion-moss margins, walls of rotting stumps and gnarled roots north/east/west, an open cliff in front with ferns and mushrooms only, soft green-gold sunlight baked as dapples through the leaves. " + str(layout.design) + " Monster ids here are a PLACEHOLDER fixture (family-neutral old monsters: the elder family does not exist yet); the zone's journey will bring the real waves onto the spots in list order.",
		"modes": ["pve"], "kind": "fight", "camera_style": "arena", "atmosphere": "ink",
		"art_scene": SCENE_DIR + id + ".tscn", "art_mood": "",
		"bounds": {"half_width": W, "half_depth": D},
		"spawn": [-5.6, 0.05, 0.0],
		"solids": [{"center": [0, -0.2, 0], "size": [16.0, 0.4, 9.0], "material": "ink"}],
		"enemy_spawns": spawns,
		"rest_points": [],
		"player_spawns": [[-5.6, 0.05, 0.0], [-4.6, 0.05, -2.2], [-4.6, 0.05, 2.2]],
		"_arena": "Board 16 x 9 m, the goblin courtyard's (same spawns, no cover: logic/auto_pilot.gd walks straight at its target). Nothing stands on the board (roots and stones on it are flat inlays under 0.1 m); trees, walls and the shrine are on the island margins, the front (camera side) is an open cliff.",
		"_spots": "Spot roles in order: " + ", ".join(SPOTS.map(func(s): return str(s[0]))),
		"world_region": "elder_tree",
	}


func _build(id: String, layout: Dictionary) -> Dictionary:
	_rng = RandomNumberGenerator.new()
	_rng.seed = int(layout.seed)
	_dress = Acc.new()
	_ferns = Acc.new()
	_placed = []
	_glow = Acc.new()
	_lights = []
	_dressing(id, layout)
	_kit_and_glow(layout)
	var floor_mesh := _save_mesh(_floor_mesh(id, layout), MESH_DIR + id + "_floor.res")
	var dress_mesh := ArrayMesh.new()
	dress_mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, _dress.arrays())
	var dress_material := StandardMaterial3D.new()
	dress_material.resource_name = "grove_dressing"
	dress_material.vertex_color_use_as_albedo = true
	dress_material.vertex_color_is_srgb = false
	dress_material.roughness = 1.0
	dress_material.metallic_specular = 0.08
	dress_mesh.surface_set_material(0, dress_material)
	dress_mesh = _save_mesh(dress_mesh, MESH_DIR + id + "_dressing.res")
	var ferns_mesh := _save_mesh(_ferns_mesh(), MESH_DIR + id + "_ferns.res")
	if floor_mesh == null or dress_mesh == null or ferns_mesh == null:
		return {}
	var map := _map_json(id, layout)
	var root_node := Node3D.new()
	root_node.name = id
	root_node.set_meta("floating_island", true)  # client/arena_props.gd is_pyramid_island: the scene is the island top
	root_node.set_meta("elder_grove", true)  # client/arena_props.gd is_grove_island: leaf light, mossy underside, motes
	root_node.set_meta("motes", _motes(layout))
	var ground := _instance(root_node, "PyramidFloor", floor_mesh)  # (the island-floor node name the client and tests share)
	ground.set_meta("toon_no_outline", true)
	ground.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_instance(root_node, "Dressing", dress_mesh)
	_instance(root_node, "Ferns", ferns_mesh)
	var pieces_node := Node3D.new()
	pieces_node.name = "KitPieces"
	root_node.add_child(pieces_node)
	pieces_node.owner = root_node
	var piece_tris := 0
	var counts := {}
	for entry in _placed:
		var piece_id: String = entry[0]
		counts[piece_id] = int(counts.get(piece_id, 0)) + 1
		var node := MeshInstance3D.new()
		node.name = "%s_%d" % [piece_id, counts[piece_id]]
		node.mesh = _pieces[piece_id]["mesh"]
		node.transform = entry[1]
		pieces_node.add_child(node)
		node.owner = root_node
		piece_tris += int(_pieces[piece_id]["row"]["triangles"])
	for k in _lights.size():
		_marker(root_node, "light_lantern%d" % k, _lights[k])
	_marker(root_node, "spawn", Vector3(-5.6, 0.05, 0.0))
	for k in map.enemy_spawns.size():
		var p: Array = map.enemy_spawns[k].position
		_marker(root_node, "enemy_%d" % k, Vector3(p[0], p[1], p[2]))
	var packed := PackedScene.new()
	packed.pack(root_node)
	var scene_path: String = SCENE_DIR + id + ".tscn"
	if ResourceSaver.save(packed, scene_path) != OK:
		printerr("cannot save ", scene_path)
		return {}
	root_node.free()
	if not OS.get_cmdline_user_args().has("--keep-json"):  # (--keep-json: art only; the map data has another owner)
		var f := FileAccess.open(MAP_DIR + id + ".json", FileAccess.WRITE)
		f.store_string(JSON.stringify(map, "\t", false))
		f.close()
	var per_mesh := {}
	var tris := 0
	var surfaces := 0
	for pair in [["floor", floor_mesh], ["dressing", dress_mesh], ["ferns", ferns_mesh]]:
		var t := 0
		for s in pair[1].get_surface_count():
			t += pair[1].surface_get_arrays(s)[Mesh.ARRAY_INDEX].size() / 3
			surfaces += 1
		per_mesh[pair[0]] = t
		tris += t
	var bytes := 0
	for suffix in ["_floor.res", "_dressing.res", "_ferns.res"]:
		bytes += FileAccess.get_file_as_bytes(MESH_DIR + id + suffix).size()
	per_mesh["kit_pieces"] = piece_tris
	return {"triangles": tris + piece_tris, "triangles_by_mesh": per_mesh, "draw_surfaces": surfaces,
		"kit_piece_draws": _placed.size(), "kit_pieces": counts, "mesh_bytes": bytes,
		"shared_kit": "art/props/elder_grove/meshes/*.res + shared sets kit / flora / tree, each colour1024/normal512/MR512 (not per map)",
		"scene_bytes": FileAccess.get_file_as_bytes(scene_path).size(), "lights": _lights.size(), "cover": 0}


func _initialize() -> void:
	call_deferred("run")


func run() -> void:
	if not _load_props():
		quit(1)
		return
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(MESH_DIR))
	var only := Array(OS.get_cmdline_user_args()).filter(func(a): return not str(a).begins_with("--"))
	var all := layouts()
	var manifest_path := SCENE_DIR + "manifest.json"
	var manifest: Dictionary = {}
	if FileAccess.file_exists(manifest_path):
		var old = JSON.parse_string(FileAccess.get_file_as_string(manifest_path))
		if old is Dictionary:
			manifest = old
	for id in all:
		if not only.is_empty() and not only.has(id):
			continue
		var row := _build(id, all[id])
		if row.is_empty():
			quit(1)
			return
		manifest[id] = row
		print("built ", id, " ", row)
	for old_id in manifest.keys():
		if not all.has(old_id):
			manifest.erase(old_id)
	var m := FileAccess.open(manifest_path, FileAccess.WRITE)
	m.store_string(JSON.stringify(manifest, "  "))
	m.close()
	print("ELDER GROVE BUILT")
	quit()
