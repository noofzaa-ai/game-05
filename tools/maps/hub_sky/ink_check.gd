extends SceneTree
## Rendered ink gate for the Sky Island hub (tech-artist 2026-12-15, ink round 2; idea from cat-game tools/ink_check.gd,
## rebuilt for our inverted-hull brush lines). Input per camera: the normal frame <view>.png and the key frame
## <view>_inkmask.png written by capture_lighting.gd -- --mask (tools/maps/hub_sky/ink_mask.gd: every hub hull drawn
## in pure key colour, G = camera depth). So the gate knows exactly which pixels are hub ink and how far away they are,
## instead of guessing from the darkest pixels.
##   Near lines (hull depth <= NEAR_DEPTH, the full-ink zone):
##     - mean HSV value V <= MAX_NEAR_V (the line is ink, not a grey or brown pencil);
##     - light hull pixels (V > LIGHT_V) <= MAX_LIGHT_SHARE and tan hull pixels <= MAX_TAN_SHARE;
##     - grey-blue halo: of the pixels 3..16 px around near ink, at most MAX_HALO_SHARE may be low-saturation grey-blue
##       (S < 0.2, V 0.35..0.65, B >= R + 10/255: a cool fog/AA band hugging the line).
##   Far lines (depth >= FAR_DEPTH): reported, not gated on darkness (they fade toward the haze on purpose), but they must
##     still exist and still be darker than what is just outside them (MIN_FAR_CONTRAST): a faint line, never gone.
## Command line (exit 1 when any view fails):
##   godot --headless --path . --script res://tools/maps/hub_sky/ink_check.gd -- --dir=res://art_source/hub_sky/ink2/after [--report=res://.../ink_check.md]
const NEAR_DEPTH := 18.0
const FAR_DEPTH := 45.0
const KEY_RANGE := 100.0  ## ink_mask.gd: depth at G = 1
const MAX_NEAR_V := 0.25
const LIGHT_V := 0.45
const MAX_LIGHT_SHARE := 0.01
const MAX_TAN_SHARE := 0.005
const RING_MIN := 3
const RING_MAX := 16
const MAX_HALO_SHARE := 0.12
const MIN_FAR_CONTRAST := 0.04  ## Rec.709 luminance, far line darker than the pixels 3 px outside it
const MIN_NEAR_PIXELS := 200  ## a view with fewer near ink pixels has no near verdict
const MIN_FAR_PIXELS := 150  ## likewise for the far-line contrast (a few dozen pixels is noise)


static func _hsv(r: int, g: int, b: int) -> Vector3:
	var c := Color8(r, g, b)
	return Vector3(c.h, c.s, c.v)


static func _is_tan(hsv: Vector3) -> bool:
	var hue := hsv.x * 360.0
	return hue >= 15.0 and hue <= 50.0 and hsv.y >= 0.15 and hsv.y <= 0.6 and hsv.z >= 0.35 and hsv.z <= 0.8


static func _is_grey_blue(r: int, g: int, b: int) -> bool:
	var hsv := _hsv(r, g, b)
	return hsv.y < 0.2 and hsv.z >= 0.35 and hsv.z <= 0.65 and b >= r + 10


static func _luma(r: int, g: int, b: int) -> float:
	return (0.2126 * r + 0.7152 * g + 0.0722 * b) / 255.0


## Returns {pass, errors, near: {...}, mid: {...}, far: {...}, halo: {...}}.
static func check(normal: Image, key: Image) -> Dictionary:
	var result := {"pass": true, "errors": PackedStringArray()}
	if normal == null or key == null or normal.get_size() != key.get_size():
		result["pass"] = false
		result.errors.append("missing frame or key size mismatch")
		return result
	normal = normal.duplicate()
	key = key.duplicate()
	normal.convert(Image.FORMAT_RGB8)
	key.convert(Image.FORMAT_RGB8)
	var w := normal.get_width()
	var h := normal.get_height()
	var px := normal.get_data()
	var kx := key.get_data()
	var depth := PackedFloat32Array()
	depth.resize(w * h)
	depth.fill(-1.0)
	var bands := {"near": [], "mid": [], "far": []}
	var sums := {}
	for band in bands:
		sums[band] = {"count": 0, "v": 0.0, "light": 0, "tan": 0, "rgb": Vector3.ZERO, "vals": []}
	var seeds := PackedInt32Array()
	for i in w * h:
		var o := i * 3
		if kx[o] < 247 or kx[o + 2] < 247:
			continue
		var r := px[o]
		var g := px[o + 1]
		var b := px[o + 2]
		if maxi(absi(kx[o] - r), maxi(absi(kx[o + 1] - g), absi(kx[o + 2] - b))) < 40:
			continue  # unchanged by the key pass: a white sky/cloud pixel, not ink
		var d := kx[o + 1] / 255.0 * KEY_RANGE
		depth[i] = d
		var band := "near" if d <= NEAR_DEPTH else ("far" if d >= FAR_DEPTH else "mid")
		var hsv := _hsv(r, g, b)
		var s: Dictionary = sums[band]
		s.count += 1
		s.v += hsv.z
		s.rgb += Vector3(r, g, b)
		(s["vals"] as Array).append(hsv.z)
		if hsv.z > LIGHT_V:
			s.light += 1
		if _is_tan(hsv):
			s.tan += 1
		if band == "near":
			seeds.append(i)
	for band in sums:
		var s: Dictionary = sums[band]
		var n := maxi(int(s.count), 1)
		var values: Array = s["vals"]
		values.sort()
		var rgb: Vector3 = s.rgb / float(n)
		result[band] = {"count": s.count, "mean_v": s.v / n, "p90_v": values[int(values.size() * 0.9)] if values.size() > 0 else 0.0,
			"light_share": float(s.light) / n, "tan_share": float(s.tan) / n,
			"mean_rgb": Vector3i(roundi(rgb.x), roundi(rgb.y), roundi(rgb.z))}
	result.far["contrast"] = _far_contrast(px, depth, w, h)
	result["halo"] = _halo(px, depth, seeds, w, h)
	var near: Dictionary = result.near
	if int(near.count) >= MIN_NEAR_PIXELS:
		if near.mean_v > MAX_NEAR_V:
			result.errors.append("near ink V %.3f > %.2f" % [near.mean_v, MAX_NEAR_V])
		if near.light_share > MAX_LIGHT_SHARE:
			result.errors.append("near light hull pixels %.2f%% > %.2f%%" % [near.light_share * 100.0, MAX_LIGHT_SHARE * 100.0])
		if near.tan_share > MAX_TAN_SHARE:
			result.errors.append("near tan hull pixels %.2f%% > %.2f%%" % [near.tan_share * 100.0, MAX_TAN_SHARE * 100.0])
		if result.halo.share > MAX_HALO_SHARE:
			result.errors.append("grey-blue halo %.1f%% > %.0f%%" % [result.halo.share * 100.0, MAX_HALO_SHARE * 100.0])
	if int(result.far.count) >= MIN_FAR_PIXELS and result.far.contrast < MIN_FAR_CONTRAST:
		result.errors.append("far lines vanish: contrast %.3f < %.2f" % [result.far.contrast, MIN_FAR_CONTRAST])
	result["pass"] = result.errors.is_empty()
	return result


## Far line luminance against the non-ink pixels 3 px away in the 8 directions (how visible the faint line is).
static func _far_contrast(px: PackedByteArray, depth: PackedFloat32Array, w: int, h: int) -> float:
	var line := 0.0
	var around := 0.0
	var n := 0
	for i in w * h:
		if depth[i] < FAR_DEPTH:
			continue
		var x := i % w
		var y := i / w
		var o := i * 3
		var bg := 0.0
		var m := 0
		for dy in [-3, 0, 3]:
			for dx in [-3, 0, 3]:
				var nx: int = x + dx
				var ny: int = y + dy
				if (dx == 0 and dy == 0) or nx < 0 or ny < 0 or nx >= w or ny >= h or depth[ny * w + nx] >= 0.0:
					continue
				var q := (ny * w + nx) * 3
				bg += _luma(px[q], px[q + 1], px[q + 2])
				m += 1
		if m == 0:
			continue
		line += _luma(px[o], px[o + 1], px[o + 2])
		around += bg / m
		n += 1
	return (around - line) / maxf(n, 1)


## 8-neighbour distance ring 3..16 px around the near ink; share of grey-blue pixels in it (cat-game's halo gate).
static func _halo(px: PackedByteArray, depth: PackedFloat32Array, seeds: PackedInt32Array, w: int, h: int) -> Dictionary:
	var dist := PackedByteArray()
	dist.resize(w * h)
	dist.fill(255)
	var queue := PackedInt32Array()
	for i in seeds:
		dist[i] = 0
		queue.append(i)
	var head := 0
	var ring := 0
	var blue := 0
	while head < queue.size():
		var i := queue[head]
		head += 1
		var d := int(dist[i])
		if d >= RING_MIN and depth[i] < 0.0:
			ring += 1
			var o := i * 3
			if _is_grey_blue(px[o], px[o + 1], px[o + 2]):
				blue += 1
		if d >= RING_MAX:
			continue
		var x := i % w
		var y := i / w
		for dy in [-1, 0, 1]:
			for dx in [-1, 0, 1]:
				var nx: int = x + dx
				var ny: int = y + dy
				if nx < 0 or ny < 0 or nx >= w or ny >= h:
					continue
				var j := ny * w + nx
				if dist[j] == 255:
					dist[j] = d + 1
					queue.append(j)
	return {"ring": ring, "grey_blue": blue, "share": float(blue) / maxf(ring, 1)}


static func line(view: String, r: Dictionary) -> String:
	if r.has("near"):
		return "| %s | %d | %.3f | %.3f | %.2f%% | %.2f%% | %.1f%% | %d | %.3f | %d | %.3f | %s | %s |" % [view,
			r.near.count, r.near.mean_v, r.near.p90_v, r.near.light_share * 100.0, r.near.tan_share * 100.0,
			r.halo.share * 100.0, r.mid.count, r.mid.mean_v, r.far.count, r.far.contrast,
			"rgb(%d,%d,%d)" % [r.near.mean_rgb.x, r.near.mean_rgb.y, r.near.mean_rgb.z], "PASS" if r["pass"] else "FAIL: " + "; ".join(r.errors)]
	return "| %s | FAIL: %s |" % [view, "; ".join(r.errors)]


const HEADER := "| View | Near px | Near V mean | Near V p90 | Light | Tan | Grey-blue halo | Mid px | Mid V | Far px | Far contrast | Near ink sRGB | Result |\n|---|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|---|---|"


func _initialize() -> void:
	var dir := "res://art_source/hub_sky/ink2/after"
	var report := ""
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--dir="):
			dir = arg.substr(6)
		if arg.begins_with("--report="):
			report = arg.substr(9)
	var lines := PackedStringArray([HEADER])
	var failed := 0
	var files := DirAccess.get_files_at(dir)
	for file in files:
		if not file.ends_with("_inkmask.png"):
			continue
		var view := file.trim_suffix("_inkmask.png")
		var normal := Image.load_from_file(ProjectSettings.globalize_path(dir.path_join(view + ".png")))
		var key := Image.load_from_file(ProjectSettings.globalize_path(dir.path_join(file)))
		var r := check(normal, key)
		lines.append(line(view, r))
		if not r["pass"]:
			failed += 1
	var text := "\n".join(lines)
	print("INK CHECK ", dir, "\n", text, "\nINK CHECK ", "PASS" if failed == 0 else "FAIL (%d views)" % failed)
	if report != "":
		var f := FileAccess.open(report, FileAccess.WRITE)
		f.store_string("Hub ink check, %s\nNear <= %.0f m, far >= %.0f m (hull depth from the key pass).\n\n%s\n" % [dir, NEAR_DEPTH, FAR_DEPTH, text])
	quit(1 if failed > 0 else 0)
