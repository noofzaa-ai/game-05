extends SceneTree
## Palette / mood audit of every Sky Island landmark albedo (tech-artist 2026-12-15, ink round 2; idea from cat-game
## tools/mood_audit.gd). Each landmark is measured on the texels its own UVs cover (the paint atlases are shared:
## Vault, Watchtower, NoticeBoard and Campfire all live on HubPaint5), each texel is put in an asset class by colour
## family, and each class's saturation / brightness must sit inside the band taken from the approved concept
## (C:\Users\wanwi\tmp\codex_hub2\hub_dir_1.png, Boss-chosen direction 1; assets_spec.md has no colour table, the brief
## BRIEF_hub_sky_map.md names the families: white plaster, dark timber, red-orange tile or blue-grey slate roofs,
## stone, iron/brass, greenery; "saturated but not neon").
## Classes (HSV, hue in degrees): V < 0.15 or (S < 0.28, V < 0.38) metal (iron, dark neutrals); S < 0.28: plaster
## (V >= 0.72) or stone; S >= 0.28: foliage (hue 55-170), slate (170-260), accent (260-330: flowers, pennants), warm
## (330-55): timber when V < 0.5, tile when hue < 28 or >= 330, else plaster (S < 0.45, cream) or timber (light wood).
## Band per class (CONCEPT below): sat_mean <= concept + SAT_UP (and >= concept - SAT_DOWN), sat_p90 <= concept p90 +
## SAT_UP, val_mean in [concept - VAL_DOWN, concept + VAL_UP]. The concept is a LIT painting (sunlit highlights baked
## in); raw albedo is lit again by the hub shader, so the brightness band reaches further down than up. Only classes
## that cover >= MIN_SHARE of a landmark are gated. Off-theme texels (accent hues plus neon S > 0.85 and V > 0.85)
## may cover at most MAX_OFF_THEME of a landmark.
## Command line (exit 1 when a landmark fails):
##   godot --headless --path . --script res://tools/maps/hub_sky/mood_audit.gd [-- --report=res://.../mood_audit.md]
##   godot --headless --path . --script res://tools/maps/hub_sky/mood_audit.gd -- --derive=C:/Users/wanwi/tmp/codex_hub2/hub_dir_1.png
const BANKS := ["res://art/maps/hub_sky/landmarks.glb", "res://art/maps/hub_sky/card_hall_body.glb"]
const CLASSES := ["plaster", "timber", "tile", "slate", "stone", "metal", "foliage", "accent"]
## Measured from hub_dir_1.png with --derive (island only: sky and cloud pixels dropped), 1/4 size.
## class: [share, sat_mean, sat_p90, val_mean, val_p90]
const CONCEPT := {
	"plaster": [0.28, 0.26, 0.40, 0.91, 0.99],
	"timber": [0.19, 0.58, 0.72, 0.65, 0.95],
	"tile": [0.32, 0.42, 0.65, 0.82, 0.97],
	"slate": [0.01, 0.38, 0.47, 0.54, 0.64],
	"stone": [0.11, 0.17, 0.26, 0.57, 0.69],
	"metal": [0.01, 0.17, 0.26, 0.32, 0.37],
	"foliage": [0.06, 0.50, 0.68, 0.54, 0.76],
}
const SAT_UP := 0.18
const SAT_DOWN := 0.25
const VAL_UP := 0.08
const VAL_DOWN := 0.30
const MIN_SHARE := 0.05
const MAX_OFF_THEME := 0.03
const SAMPLE := 256  ## atlases are measured at this size (the 1024 paint is posterised: no detail is lost)
## Landmarks whose drift is known and reported to the Boss. Ink v2 set (2026-12-15, Boss-made hand-painted Tripo
## models, baked without the paint-over; the notice board is the old model with its round-2 paint):
## art_source/hub_sky/ink_v2/mood_audit_new.md. BannerPress and Vault are now in range; the rest is mostly the
## red-orange tile still more saturated than the concept (S ~0.6-0.8 vs 0.42). The Boss accepted this look (Tripo ink-v2
## colours and roofs, 2026-12-15), so the list records it rather than asking for a retune.
## Since 2026-12-16 measured on the source atlases (see _source_image), the same on every import and machine; the
## list is exactly what that measures (Airship's metal and Campfire's tile hot spots, NoticeBoard's timber S mean
## only showed on some VRAM-compressed imports).
## tests/test_hub_sky.gd fails on any NEW reason (a landmark not listed, or a listed one drifting in another way).
const KNOWN_DRIFT := {
	"Airship": ["tile hot spots", "tile too saturated"],
	"ArmourHall": ["tile hot spots", "tile too saturated"],
	"Campfire": ["tile too saturated"],
	"Forge": ["tile hot spots", "tile too saturated"],
	"NoticeBoard": ["tile too saturated", "timber hot spots"],
	"Pier": ["tile hot spots", "tile too saturated"],
	"Tailor": ["tile too saturated"],
	"Townhouse": ["tile hot spots", "tile too saturated"],
	"Watchtower": ["timber too dark"],
	"CardHallMasonry": ["slate hot spots"],
}


static func classify(c: Color) -> String:
	var hue := c.h * 360.0
	if c.v < 0.15:
		return "metal"
	if c.s < 0.28:
		return "plaster" if c.v >= 0.72 else ("stone" if c.v >= 0.38 else "metal")
	if hue >= 55.0 and hue < 170.0:
		return "foliage"
	if hue >= 170.0 and hue < 260.0:
		return "slate"
	if hue >= 260.0 and hue < 330.0:
		return "accent"
	if c.v < 0.5:
		return "timber"
	if hue < 28.0 or hue >= 330.0:
		return "tile"
	return "plaster" if c.s < 0.45 else "timber"


static func _off_theme(c: Color, cls: String) -> bool:
	return cls == "accent" or (c.s > 0.85 and c.v > 0.85)


## Per-class stats of a list of colours: {class: {share, sat_mean, sat_p90, val_mean, val_p90}, "_off": share}.
static func stats(colours: Array) -> Dictionary:
	var by := {}
	var off := 0
	var off_sum := Vector3.ZERO
	for c in colours:
		var cls := classify(c)
		if not by.has(cls):
			by[cls] = [[], []]
		by[cls][0].append(c.s)
		by[cls][1].append(c.v)
		if _off_theme(c, cls):
			off += 1
			off_sum += Vector3(c.r, c.g, c.b)
	var total := maxi(colours.size(), 1)
	var off_mean := off_sum / maxf(off, 1)
	var out := {"_off": float(off) / total, "_count": colours.size(), "_off_colour": Color(off_mean.x, off_mean.y, off_mean.z).to_html(false)}
	for cls in by:
		var s: Array = by[cls][0]
		var v: Array = by[cls][1]
		s.sort()
		v.sort()
		out[cls] = {"share": float(s.size()) / total, "sat_mean": _mean(s), "sat_p90": s[int(s.size() * 0.9)],
			"val_mean": _mean(v), "val_p90": v[int(v.size() * 0.9)]}
	return out


static func _mean(values: Array) -> float:
	var sum := 0.0
	for x in values:
		sum += x
	return sum / maxf(values.size(), 1)


## Reasons a landmark's stats fall outside the concept bands (empty = in range).
static func verdict(st: Dictionary) -> PackedStringArray:
	var reasons := PackedStringArray()
	for cls in CONCEPT:
		if not st.has(cls) or st[cls].share < MIN_SHARE:
			continue
		var c: Array = CONCEPT[cls]
		var m: Dictionary = st[cls]
		if m.sat_mean > c[1] + SAT_UP:
			reasons.append("%s too saturated (S mean %.2f > %.2f)" % [cls, m.sat_mean, c[1] + SAT_UP])
		elif m.sat_mean < c[1] - SAT_DOWN:
			reasons.append("%s too grey (S mean %.2f < %.2f)" % [cls, m.sat_mean, c[1] - SAT_DOWN])
		if m.sat_p90 > minf(c[2] + SAT_UP, 1.0):
			reasons.append("%s hot spots (S p90 %.2f > %.2f)" % [cls, m.sat_p90, minf(c[2] + SAT_UP, 1.0)])
		if m.val_mean > c[3] + VAL_UP:
			reasons.append("%s too bright (V mean %.2f > %.2f)" % [cls, m.val_mean, c[3] + VAL_UP])
		elif m.val_mean < c[3] - VAL_DOWN:
			reasons.append("%s too dark (V mean %.2f < %.2f)" % [cls, m.val_mean, c[3] - VAL_DOWN])
	if st._off > MAX_OFF_THEME:
		reasons.append("off-theme colour (%.1f%% > %.0f%%, mean #%s)" % [st._off * 100.0, MAX_OFF_THEME * 100.0, st._off_colour])
	return reasons


## The part of each reason before its numbers ("tile too saturated"): what KNOWN_DRIFT records.
static func reason_keys(reasons: PackedStringArray) -> Array:
	var keys := []
	for r in reasons:
		keys.append(r.get_slice(" (", 0))
	keys.sort()
	return keys


static var _images := {}


## The painted atlas itself (the JPEG the GLB embeds and Godot extracts next to it), not the VRAM-compressed import:
## S3TC from a headless import (CPU compressor) and from an editor / windowed import (GPU "Betsy" compressor, project
## setting compress_with_gpu) differ, and a phone or ARM machine reads ETC2/ASTC. Measured 2026-12-16: Campfire's tile
## S p90 is 0.85 on the CPU import and below the 0.83 gate on the GPU one, so the audit flipped with whoever imported
## last. The source file gives the same numbers on every machine and import. Falls back to the import when the
## texture has no file on disk (embedded, generated).
static func _source_image(texture: Texture2D) -> Image:
	var path := texture.resource_path
	var ext := path.get_extension().to_lower()
	if ext in ["jpg", "jpeg", "png"] and FileAccess.file_exists(path):
		var image := Image.new()
		var bytes := FileAccess.get_file_as_bytes(path)
		var err := image.load_png_from_buffer(bytes) if ext == "png" else image.load_jpg_from_buffer(bytes)
		if err == OK and not image.is_empty():
			return image
	return texture.get_image()


static func _sampled(texture: Texture2D) -> Image:
	if not _images.has(texture):
		var image := _source_image(texture)
		if image.is_compressed():
			image = image.duplicate()
			image.decompress()
		image = image.duplicate()
		image.convert(Image.FORMAT_RGB8)
		image.resize(SAMPLE, SAMPLE * image.get_height() / image.get_width(), Image.INTERPOLATE_BILINEAR)
		_images[texture] = image
	return _images[texture]


## The albedo texels a mesh's UVs cover (every surface with a texture), each texel once.
static func covered_colours(mesh: Mesh) -> Array:
	var colours := []
	for surface in mesh.get_surface_count():
		var material := mesh.surface_get_material(surface) as BaseMaterial3D
		if material == null or material.albedo_texture == null:
			continue
		var image := _sampled(material.albedo_texture)
		var w := image.get_width()
		var h := image.get_height()
		var arrays := mesh.surface_get_arrays(surface)
		var uv: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV]
		var index: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
		if index.is_empty():
			index.resize(uv.size())
			for i in uv.size():
				index[i] = i
		var hit := PackedByteArray()
		hit.resize(w * h)
		for t in range(0, index.size(), 3):
			var a := uv[index[t]] * Vector2(w, h)
			var b := uv[index[t + 1]] * Vector2(w, h)
			var c := uv[index[t + 2]] * Vector2(w, h)
			var lo := a.min(b).min(c).floor()
			var hi := a.max(b).max(c).ceil()
			var area := (b - a).cross(c - a)
			if absf(area) < 1e-6:
				var p := Vector2i(clampi(int(a.x), 0, w - 1), clampi(int(a.y), 0, h - 1))
				hit[p.y * w + p.x] = 1
				continue
			for y in range(maxi(int(lo.y), 0), mini(int(hi.y), h - 1) + 1):
				for x in range(maxi(int(lo.x), 0), mini(int(hi.x), w - 1) + 1):
					var p := Vector2(x + 0.5, y + 0.5)
					var u := (c - b).cross(p - b) / area
					var v := (a - c).cross(p - c) / area
					if u >= -0.02 and v >= -0.02 and u + v <= 1.04:
						hit[y * w + x] = 1
		for i in w * h:
			if hit[i] == 1:
				colours.append(image.get_pixel(i % w, i / w))
	return colours


## {landmark: {stats, reasons}} for every visible landmark in the hub banks.
static func audit() -> Dictionary:
	var out := {}
	for bank in BANKS:
		var packed := load(bank) as PackedScene
		if packed == null:
			out[bank] = {"stats": {}, "reasons": PackedStringArray(["bank missing"])}
			continue
		var scene := packed.instantiate()
		for node in scene.find_children("*", "MeshInstance3D", true, false):
			var name := String(node.name)
			if name.ends_with("Shadow") or name.ends_with("Ink"):
				continue
			var st := stats(covered_colours((node as MeshInstance3D).mesh))
			out[name] = {"stats": st, "reasons": verdict(st)}
		scene.free()
	return out


static func _concept(path: String) -> Dictionary:
	var image := Image.load_from_file(path)
	image.resize(image.get_width() / 4, image.get_height() / 4, Image.INTERPOLATE_BILINEAR)
	var colours := []
	for y in image.get_height():
		for x in image.get_width():
			var c := image.get_pixel(x, y)
			var hue := c.h * 360.0
			if (hue >= 185.0 and hue <= 235.0 and c.s >= 0.08 and c.s <= 0.6 and c.v > 0.7) or (c.s < 0.1 and c.v > 0.9):
				continue  # sky, cloud and waterfall
			colours.append(c)
	return stats(colours)


static func table(result: Dictionary) -> String:
	var lines := PackedStringArray(["| Landmark | Texels | " + " | ".join(CONCEPT.keys().map(func(k): return k + " share / S / V")) + " | Off-theme | Result |",
		"|---|---:|" + "---|".repeat(CONCEPT.size()) + "---:|---|"])
	for name in result:
		var st: Dictionary = result[name].stats
		var cells := PackedStringArray()
		for cls in CONCEPT:
			cells.append("%.0f%% / %.2f / %.2f" % [st[cls].share * 100.0, st[cls].sat_mean, st[cls].val_mean] if st.has(cls) else "-")
		var reasons: PackedStringArray = result[name].reasons
		lines.append("| %s | %d | %s | %.1f%% | %s |" % [name, st.get("_count", 0), " | ".join(cells), st.get("_off", 0.0) * 100.0,
			"PASS" if reasons.is_empty() else "FAIL: " + "; ".join(reasons)])
	return "\n".join(lines)


func _initialize() -> void:
	var report := ""
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--derive="):
			var st := _concept(arg.substr(9))
			for cls in CLASSES:
				if st.has(cls):
					print('\t"%s": [%.2f, %.2f, %.2f, %.2f, %.2f],' % [cls, st[cls].share, st[cls].sat_mean, st[cls].sat_p90, st[cls].val_mean, st[cls].val_p90])
			print("off-theme %.3f" % st._off)
			quit()
			return
		if arg.begins_with("--report="):
			report = arg.substr(9)
	var start := Time.get_ticks_msec()
	var result := audit()
	var failed := 0
	for name in result:
		if not result[name].reasons.is_empty():
			failed += 1
	var text := table(result)
	var known := PackedStringArray()
	for name in result:
		if not result[name].reasons.is_empty():
			known.append('	"%s": %s,' % [name, JSON.stringify(reason_keys(result[name].reasons))])
	print("KNOWN_DRIFT as measured:
{
%s
}" % "
".join(known))
	var bands := PackedStringArray(["| Class | Concept share | S mean band | S p90 max | V mean band |", "|---|---:|---|---:|---|"])
	for cls in CONCEPT:
		var c: Array = CONCEPT[cls]
		bands.append("| %s | %.0f%% | %.2f - %.2f | %.2f | %.2f - %.2f |" % [cls, c[0] * 100.0, maxf(c[1] - SAT_DOWN, 0.0), c[1] + SAT_UP, minf(c[2] + SAT_UP, 1.0), c[3] - VAL_DOWN, minf(c[3] + VAL_UP, 1.0)])
	print("MOOD AUDIT %d landmarks, %d out of range (%d ms)\n%s\n\n%s" % [result.size(), failed, Time.get_ticks_msec() - start, "\n".join(bands), text])
	if report != "":
		var f := FileAccess.open(report, FileAccess.WRITE)
		f.store_string("Hub landmark albedo mood audit (tools/maps/hub_sky/mood_audit.gd): %d landmarks, %d out of range.\n\nBands from the concept hub_dir_1.png:\n\n%s\n\nPer landmark (class share / S mean / V mean of the texels its UVs cover):\n\n%s\n" % [result.size(), failed, "\n".join(bands), text])
	quit(1 if failed > 0 else 0)
