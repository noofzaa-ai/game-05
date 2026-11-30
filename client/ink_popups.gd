extends RefCounted
## Fight pop-up + name-plate look options (ux-ui 2026-11-30 study, Boss: "the ultimate/combo text does not fit the game";
## "the name plates do not fit either"). data/ui/popup_style.json `style` picks the look: "current" (the shipped one:
## every caller keeps its own old code path) or an option key ("A" brush stroke, "B" seal stamp, "C" scroll strip).
## This file only draws: the ult callout, the HUD skill/wave banner, STAGE CLEAR, the combo banner and counter, and the
## ornament behind a squad card's name all go through paint(); enemy bars read bar_look(). Display only, never combat.
## Override for one run (screenshots): env ZORX_POPUP_STYLE=A or `override_style`.

const CardTokens := preload("res://client/card_tokens.gd")
const PATH := "res://data/ui/popup_style.json"
const TEX_DIR := "res://art/ui/ink_popups/"
const BRUSH_FONT_PATH := "res://art/fonts/Charm-Bold.woff2"
const RIBBON_CAP := 150.0  ## art px of the hub title ribbon's tails (client/carved_look.gd TITLE_CAP)
const HINT_CAP := 40.0

static var override_style := ""
static var _data: Dictionary = {}
static var _tex: Dictionary = {}
static var _brush: Font


static func data() -> Dictionary:
	if _data.is_empty() and FileAccess.file_exists(PATH):
		var parsed = JSON.parse_string(FileAccess.get_file_as_string(PATH))
		if parsed is Dictionary:
			_data = parsed
	return _data


## "current" or an option key that exists in the data.
static func style() -> String:
	var pick := override_style
	if pick.is_empty():
		pick = OS.get_environment("ZORX_POPUP_STYLE")
	if pick.is_empty():
		pick = str(data().get("style", "current"))
	return pick if data().get("options", {}).has(pick) else "current"


static func on() -> bool:
	return style() != "current"


static func opt() -> Dictionary:
	return data().get("options", {}).get(style(), {})


static func section(key: String) -> Dictionary:
	return opt().get(key, {})


static func hex(value, fallback: Color) -> Color:
	var s := str(value) if value != null else ""
	return Color.html(s) if Color.html_is_valid(s) else fallback


static func col(key: String, fallback: Color = CardTokens.HUB_INK) -> Color:
	return hex(opt().get(key), fallback)


## The option's face: "brush" (Charm, Thai+Latin calligraphy) or the hub display face.
static func font(kind: String = "") -> Font:
	var which := kind if not kind.is_empty() else str(opt().get("font", "display"))
	if which == "brush":
		if _brush == null and ResourceLoader.exists(BRUSH_FONT_PATH):
			_brush = load(BRUSH_FONT_PATH)
		if _brush != null:
			return _brush
	return CardTokens.display_font()


static func tex(name: String) -> Texture2D:
	if not _tex.has(name):
		var path := TEX_DIR + name + ".png"
		if not ResourceLoader.exists(path):
			path = CardTokens.CARVED_DIR + name + ".png"
		_tex[name] = load(path) if ResourceLoader.exists(path) else null
	return _tex[name]


## Accent of a section: "race" = the race colour passed in, "seal" = the option's seal red, else a hex.
static func accent(sec: Dictionary, race_color: Color) -> Color:
	var a := str(sec.get("accent", ""))
	if a == "race":
		return race_color
	if a == "seal":
		return col("seal")
	return hex(a, race_color)


# ------------------------------------------------------------------ drawing
static func _fit(f: Font, text: String, px: int, width: float) -> int:
	while px > CardTokens.FONT_MIN and f.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x > width:
		px -= 1
	return px


static func _text(ci: CanvasItem, f: Font, at_left_mid: Vector2, text: String, px: int, colour: Color, outline: Color, line: int) -> void:
	var base := at_left_mid.y + (f.get_ascent(px) - f.get_descent(px)) * 0.5
	if line > 0:
		ci.draw_string_outline(f, Vector2(at_left_mid.x, base), text, HORIZONTAL_ALIGNMENT_LEFT, -1, px, line, outline)
	ci.draw_string(f, Vector2(at_left_mid.x, base), text, HORIZONTAL_ALIGNMENT_LEFT, -1, px, colour)


static func _strip(ci: CanvasItem, t: Texture2D, cap_px: float, r: Rect2, tint: Color) -> void:
	if t == null:
		return
	var th := float(t.get_height())
	var tw := float(t.get_width())
	var cap := minf(cap_px * r.size.y / th, r.size.x * 0.45)
	var cap_src := cap * th / r.size.y
	ci.draw_texture_rect_region(t, Rect2(r.position, Vector2(cap, r.size.y)), Rect2(0, 0, cap_src, th), tint)
	ci.draw_texture_rect_region(t, Rect2(r.position + Vector2(cap, 0), Vector2(r.size.x - cap * 2.0, r.size.y)), Rect2(cap_src, 0, tw - cap_src * 2.0, th), tint)
	ci.draw_texture_rect_region(t, Rect2(r.end.x - cap, r.position.y, cap, r.size.y), Rect2(tw - cap_src, 0, cap_src, th), tint)


static func _seal(ci: CanvasItem, centre: Vector2, edge: float, tint: Color, text: String, icon: Texture2D, ink: Color, tilt: float) -> void:
	ci.draw_set_transform(centre, tilt, Vector2.ONE)
	var t := tex("seal")
	if t != null:
		ci.draw_texture_rect(t, Rect2(-edge * 0.5, -edge * 0.5, edge, edge), false, tint)
	if icon != null:
		var e := edge * 0.56
		ci.draw_texture_rect(icon, Rect2(-e * 0.5, -e * 0.5, e, e), false, ink)
	elif not text.is_empty():
		var f := font("brush")
		var px := _fit(f, text, int(edge * (0.62 if text.length() <= 2 else 0.42)), edge * 0.6)
		var w := f.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x
		_text(ci, f, Vector2(-w * 0.5, 0.0), text, px, ink, ink, 0)
	ci.draw_set_transform(Vector2.ZERO)


## Draws one pop-up of section `key` ("ult", "banner", "combo", "counter", "name") centred on `centre`, at most `max_w`
## wide, `h` tall (logical px). parts: name, tag (small word above), seal (a letter / number for the seal), race_color,
## icons (Array of Texture2D), alpha, s (size scale). Returns the rect it covers (keep-out for damage numbers).
static func paint(ci: CanvasItem, key: String, centre: Vector2, max_w: float, h: float, parts: Dictionary) -> Rect2:
	var sec := section(key)
	var plate := str(sec.get("plate", "stroke"))
	var wipe := clampf(float(parts.get("wipe", 1.0)), 0.0, 1.0)  # brush wipe-in progress (1 = done / reduced motion)
	var a := float(parts.get("alpha", 1.0))
	var a_plate := a
	a *= clampf((wipe - 0.35) / 0.65, 0.0, 1.0) if wipe < 1.0 else 1.0
	var s := float(parts.get("s", 1.0))
	var f := font()
	var ink := col("ink")
	var text_col := col("text", CardTokens.HUB_CREAM)
	var outline := col("outline", CardTokens.HUB_OUTLINE)
	var race: Color = parts.get("race_color", CardTokens.HUB_GOLD_EDGE)
	var acc := accent(sec, race)
	var name := str(parts.get("name", ""))
	var tag := str(parts.get("tag", ""))
	var icons: Array = parts.get("icons", [])
	var px := int(float(sec.get("name_px", 32)) * s)
	var ip := h * 0.78  # icon edge
	var seal_e := h * 1.1
	var lead := 0.0  # room left of the name (icons or the seal)
	if plate == "seal":
		lead = seal_e * (1.0 + 0.55 * maxf(0, icons.size() - 1)) + h * 0.15
	elif not icons.is_empty():
		lead = icons.size() * ip + (icons.size() - 1) * ip * 0.2 + h * 0.25
	elif plate == "ribbon" and str(parts.get("seal", "")) != "":
		lead = h * 0.62
	var pad := h * (0.8 if plate == "ribbon" else (0.7 if plate == "stroke" else 0.45))
	px = _fit(f, name, px, maxf(max_w - lead - pad * 2.0, 40.0))
	var nw := f.get_string_size(name, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x
	var total := lead + nw
	var x0 := centre.x - total * 0.5
	var cover := Rect2(centre - Vector2(total * 0.5 + pad, h * 0.5), Vector2(total + pad * 2.0, h))
	var line := maxi(2, px / 8)
	match plate:
		"stroke":
			var r := Rect2(cover.position - Vector2(h * 0.15, h * 0.12), cover.size + Vector2(h * 0.3, h * 0.24))
			_wiped(ci, tex("brush_stroke"), r, wipe, Color(ink, float(sec.get("ink_alpha", 0.88)) * a_plate))
			if sec.has("accent"):
				var under := Rect2(x0 + lead - h * 0.05, centre.y + px * 0.42, nw + h * 0.25, maxf(4.0, h * 0.13))
				ci.draw_texture_rect(tex("bar_brush"), under, false, Color(acc, float(sec.get("accent_alpha", 0.9)) * a))
			cover = r
		"splash":
			var r := Rect2(cover.get_center() - Vector2(cover.size.x * 0.68, h * 1.05), Vector2(cover.size.x * 1.36, h * 2.1))
			var grow := lerpf(0.55, 1.0, ease(wipe, 0.4))  # the splash lands: grows out from its centre
			ci.draw_texture_rect(tex("ink_splash"), Rect2(r.get_center() - r.size * grow * 0.5, r.size * grow), false, Color(ink, float(sec.get("ink_alpha", 0.9)) * a_plate))
			cover = r.grow_individual(-r.size.x * 0.08, -r.size.y * 0.2, -r.size.x * 0.08, -r.size.y * 0.2)
		"seal":
			var strip := Rect2(x0 + lead - h * 0.45, centre.y - h * 0.42, nw + h * 1.05, h * 0.84)
			ci.draw_texture_rect(tex("bar_brush"), strip, false, Color(col("wash"), float(sec.get("wash_alpha", 0.9)) * a))
			cover = Rect2(Vector2(x0 - h * 0.1, centre.y - seal_e * 0.6), Vector2(strip.end.x - x0 + h * 0.1, seal_e * 1.2))
		"ribbon":
			var r := Rect2(cover.position - Vector2(0, h * 0.2), cover.size + Vector2(0, h * 0.4))
			_strip(ci, tex("title_ribbon"), RIBBON_CAP, r, Color(1, 1, 1, a))
			cover = r
		"hint":
			var r := Rect2(cover.position + Vector2(h * 0.2, h * 0.08), cover.size - Vector2(h * 0.4, h * 0.16))
			_strip(ci, tex("hint_ribbon"), HINT_CAP, r, Color(1, 1, 1, a))
		"wash":
			ci.draw_texture_rect(tex("bar_brush"), cover.grow(h * 0.1), false, Color(col("wash"), float(sec.get("wash_alpha", 0.85)) * a))
	# lead: seals / icons / race disc
	if plate == "seal":
		var seal_col := Color(col("seal"), a)
		var wash := Color(col("wash"), a)
		if icons.is_empty():
			_seal(ci, Vector2(x0 + seal_e * 0.5, centre.y), seal_e, seal_col, str(parts.get("seal", "")), null, wash, -0.12)
		else:
			for i in icons.size():
				_seal(ci, Vector2(x0 + seal_e * 0.5 + i * seal_e * 0.55, centre.y + (i % 2) * h * 0.08), seal_e, seal_col, "", icons[i], wash, -0.12 + i * 0.2)
	elif not icons.is_empty():
		var x := x0
		for i in icons.size():
			var r := Rect2(Vector2(x, centre.y - ip * 0.5), Vector2(ip, ip))
			var disc := str(sec.get("icon_disc", "ink"))
			ci.draw_circle(r.get_center(), ip * 0.56, Color(ink if disc == "ink" else col("seal"), 0.92 * a))
			ci.draw_arc(r.get_center(), ip * 0.56, 0, TAU, 32, Color(acc, 0.9 * a), maxf(2.0, ip * 0.06))
			if icons[i] != null:
				ci.draw_texture_rect(icons[i], r.grow(-ip * 0.08), false, Color(1, 1, 1, a))
			x += ip * 1.2
	elif plate == "ribbon" and str(parts.get("seal", "")) != "":
		var c := Vector2(x0 + h * 0.26, centre.y - h * 0.04)
		ci.draw_circle(c, h * 0.27, Color(acc, a))
		ci.draw_arc(c, h * 0.27, 0, TAU, 32, Color(ink, a), maxf(1.5, h * 0.04))
		var lf := font("display")
		var lp := int(h * 0.32)
		var lw := lf.get_string_size(str(parts["seal"]), HORIZONTAL_ALIGNMENT_LEFT, -1, lp).x
		_text(ci, lf, c - Vector2(lw * 0.5, 0), str(parts["seal"]), lp, Color(_ink_on(acc), a), ink, 0)
	# the name
	var name_y := centre.y - (h * 0.06 if plate == "ribbon" else 0.0)
	var name_col := text_col
	if plate == "seal" or plate == "ribbon" or plate == "hint" or plate == "wash":
		_text(ci, f, Vector2(x0 + lead, name_y), name, px, Color(name_col, a), Color(outline, a), 0)
	else:
		_text(ci, f, Vector2(x0 + lead, name_y), name, px, Color(name_col, a), Color(outline, a), line)
	# the tag above
	if not tag.is_empty():
		var tf := font("display")  # the small tag stays in the plain display face (brush script is unreadable that small)
		var tp := maxi(int(float(sec.get("tag_px", 15)) * s), 12)
		var tc_key := str(sec.get("tag_color", "race"))
		var tc := acc.lerp(CardTokens.HUB_CREAM, 0.35)
		if tc_key == "seal":
			tc = col("seal")
		elif tc_key == "race_dark":
			tc = acc.darkened(0.45)
		var tw := tf.get_string_size(tag, HORIZONTAL_ALIGNMENT_LEFT, -1, tp).x
		var ty := cover.position.y + tp * (0.55 if plate == "ribbon" else 0.2)
		var tx := x0 + lead if plate != "ribbon" else centre.x - tw * 0.5
		if plate == "ribbon":
			var tab := Rect2(tx - tp * 0.5, ty - tp * 0.62, tw + tp, tp * 1.24)
			ci.draw_rect(tab, Color(acc, a))
			ci.draw_rect(tab, Color(ink, a), false, maxf(1.5, tp * 0.1))
			_text(ci, tf, Vector2(tx, ty), tag, tp, Color(_ink_on(acc), a), ink, 0)
		else:
			_text(ci, tf, Vector2(tx, ty), tag, tp, Color(tc, a), Color(outline, a), maxi(3, tp / 4))
	return cover


## Styles a squad-card / boss name label in the option's name face (size scaled by names.scale). No-op for "current".
static func style_name(label: Label, width: float, base_px: int, colour: Color) -> void:
	if not on() or section("names").is_empty():  # no names block = the normal readable face stays (option A)
		return
	var n := section("names")
	var f := font(str(n.get("font", "display")))
	var px := _fit(f, label.text, int(base_px * float(n.get("scale", 1.0))), width)
	label.add_theme_font_override("font", f)
	label.add_theme_font_size_override("font_size", px)
	label.add_theme_color_override("font_color", colour)


## The floating enemy bar look for this option: "" (current, data/ui/enemy_bars.json frames) or brush | seal | scroll.
static func bar_look() -> String:
	return str(section("enemy_bar").get("look", "")) if on() else ""


static func _ink_on(c: Color) -> Color:
	return CardTokens.HUB_OUTLINE if c.get_luminance() > 0.5 else CardTokens.HUB_CREAM


static func str_key(key: String) -> String:
	return str(opt().get(key, ""))


## Draws `t` into `r` cut at `wipe` (0..1) of its width, left to right: the brush paints in.
static func _wiped(ci: CanvasItem, t: Texture2D, r: Rect2, wipe: float, tint: Color) -> void:
	if t == null or wipe <= 0.0:
		return
	var w := ease(wipe, 0.5)
	ci.draw_texture_rect_region(t, Rect2(r.position, Vector2(r.size.x * w, r.size.y)), Rect2(0, 0, t.get_width() * w, t.get_height()), tint)


## Seconds of the brush wipe-in for this option (0 = none).
static func wipe_seconds() -> float:
	return float(opt().get("wipe_seconds", 0.0)) if on() else 0.0
