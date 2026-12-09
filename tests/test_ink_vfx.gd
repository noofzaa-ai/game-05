extends RefCounted
## Ink VFX language (vfx-artist 2026-12-05, docs/design/vfx/style_bible.md): the recipe file is valid, composition is data
## (shape x element x runes x markers x weight, nothing baked per skill x rune), the phone layer caps hold, the prototype
## plays replace their old keys inside the budget, every brush compiles in the prewarm, and the brush shader stays NaN-safe.

const InkRecipe := preload("res://client/vfx/ink_recipe.gd")
const BuildVfx := preload("res://client/vfx/build_skill_vfx.gd")
const Effects := preload("res://client/effects.gd")
const VfxLibrary := preload("res://client/vfx/vfx_library.gd")
const StatusVfx := preload("res://client/status_vfx.gd")


func run(ctx) -> void:
	var ink = InkRecipe.load_default()
	ctx.check("the ink recipe file is valid %s" % [ink.errors], ink.is_valid() and ink.enabled)
	ctx.check("six element palettes, the Boss-approved main colours", ink.elements.size() == 6
		and ink.elements["neutral"]["main"].to_html(false) == "6e665c" and ink.elements["fire"]["main"].to_html(false) == "de5626"
		and ink.elements["frost"]["main"].to_html(false) == "78bce6" and ink.elements["storm"]["main"].to_html(false) == "e6be2a"
		and ink.elements["blight"]["main"].to_html(false) == "a4c230" and ink.elements["heal"]["main"].to_html(false) == "e07a9e")
	ctx.check("16 glyphs in the 4 x 4 atlas, every marker has one", ink.glyphs.size() == 16 and ink.markers.size() >= 12)
	for state in ["burn", "chill", "freeze", "shock", "poison", "bleed", "mark", "broken", "stagger", "hexed", "taunted"]:
		ctx.check("enemy state '%s' has an ink marker" % state, ink.marker_of(state) == state)
	ctx.check("old effect ids map onto markers (slow -> chill, sunder -> broken)", ink.marker_of("slow") == "chill" and ink.marker_of("sunder") == "broken")
	var picked: Dictionary = ink.pick_markers(["slow", "burn", "stun", "sunder"])
	ctx.check("markers: control on the head, the best other one at the chest %s" % [picked], picked["head"] == "stun" and picked["chest"] == "burn")
	# composition
	var plain: Dictionary = ink.compose("frost_lance", "all")
	var forked: Dictionary = ink.compose("frost_lance", "all", {"runes": ["fork"]})
	var two: Dictionary = ink.compose("frost_lance", "all", {"runes": ["kindle", "ember_ink"]})
	ctx.check("a projectile recipe composes brush layers (%d)" % plain["layers"].size(), plain["layers"].any(func(l): return str(l.get("type")) == "brush"))
	ctx.check("Fork makes 3 copies in a fan without new art", int(forked["count"]) == 3 and float(forked["fan"]) > 0.0)
	ctx.check("Ember Ink names the hit fire and Kindle marks burn (%s, %s)" % [two["element"], two["markers"]], two["element"] == "fire" and "burn" in two["markers"])
	ctx.check("an element rune edges the stroke: frost lance stays indigo with a vermilion edge",
		(two["body"] as Color).is_equal_approx(ink.elements["frost"]["main"]) and (two["edge"] as Color).is_equal_approx(ink.elements["fire"]["main"]))
	var reap: Dictionary = ink.compose("wide_reap", "swing")
	var rad := 0.0
	for l in reap["layers"]:
		if str(l.get("type")) == "trail":
			rad = maxf(rad, float(l.get("radius", 0.0)))
	ctx.check("wide_reap is one crescent several bodies across (radius %.2f m)" % rad, rad >= 3.2 and rad <= 5.0)
	var reap_w := 0.0
	var reap_brushy := false
	for l in reap["layers"]:
		if str(l.get("type")) == "trail":
			reap_w = float(l.get("width", 0.0))
			reap_brushy = float(l.get("brushy", 0.0)) > 0.5
	ctx.check("wide_reap's head is a brush width, not a hairline (%.2f m)" % reap_w, reap_brushy and reap_w >= 0.45 and reap_w <= 0.95)
	var reap_fire: Dictionary = ink.compose("wide_reap", "swing", {"runes": ["ember_ink"]})
	var trail_tinted := false
	for l in reap_fire["layers"]:
		if str(l.get("type")) == "trail" and float(l.get("edge_amount", 0.0)) > 0.5 and l.get("accent") is Color:
			trail_tinted = (l["accent"] as Color).is_equal_approx(ink.elements["fire"]["main"])
	ctx.check("an ember rune tints the wide_reap trail wash", trail_tinted)
	var fan: Dictionary = ink.compose("scatter_fan", "hit")
	var spread := float(fan["fan"]) * float(maxi(int(fan["count"]) - 1, 1))
	ctx.check("scatter_fan is five shafts across about 50 deg (%d, %.1f)" % [int(fan["count"]), spread], int(fan["count"]) == 5 and spread >= 45.0 and spread <= 60.0)
	var lance: Dictionary = ink.flight_of("frost_lance", plain)
	ctx.check("frost_lance is a long brush needle (%.1f x %.2f m)" % [float(lance["length"]), float(lance["width"])], float(lance["length"]) >= 8.0 and float(lance["length"]) <= 12.0 and float(lance["width"]) <= 0.95)
	var fall: Dictionary = ink.compose("mountain_fall", "hit")
	var tall := false
	var stain := false
	for l in fall["layers"]:
		if str(l.get("brush", "")) == "pillar" and float(l.get("height", 0.0)) >= 7.0:
			tall = true
		if str(l.get("brush", "")) == "splash" and str(l.get("billboard", "")) == "ground" and float(l["size"][1]) >= 1.6 and float(l["size"][1]) <= 4.0:
			stain = true
	ctx.check("mountain_fall is a tall ink column plus a body-scale floor stain", tall and stain)
	ctx.check("the composed summary names the runes: %s" % two["summary"], "ember_ink" in two["summary"] and "kindle" in two["summary"])
	ctx.check("runes compose in the fixed order (Shape first)", ink.order_runes(["kindle", "fork", "echo"]) == ["fork", "echo", "kindle"])
	ctx.check("at most 3 runes compose", ink.order_runes(["fork", "kindle", "echo", "pierce"]).size() == 3)
	var echo: Dictionary = ink.compose("crater_drop", "hit", {"runes": ["echo"]})
	ctx.check("Echo replays the impact later at lower opacity", echo["layers"].any(func(l): return str(l.get("type")) == "brush" and float(l.get("opacity", 1.0)) < 0.7 and float(l["delay"]) >= 0.39))
	var after: Dictionary = ink.compose("hail_well", "hit", {"runes": ["aftershock"]})
	var ensos: Array = after["layers"].filter(func(l): return str(l.get("brush", "")) == "enso")
	ctx.check("Aftershock adds a bigger second ring", ensos.size() == 2 and float(ensos[1]["size"][1]) > float(ensos[0]["size"][1]))
	var trig: Dictionary = ink.compose("ember_bolt", "hit", {"runes": ["on_crit"]})
	ctx.check("a Trigger rune stamps the indigo seal on the caster", trig["layers"].any(func(l): return str(l.get("anchor")) == "chest" and l.get("color") is Color and (l["color"] as Color).to_html(false) == "5050b4"))
	# hierarchy and phone caps
	for name in ink.recipes:
		var w: Dictionary = ink.weights[str(ink.recipes[name]["weight"])]
		var phone: Dictionary = ink.compose(str(name), "all", {"phone": true, "runes": ["fork", "lingering_ink", "echo"]})
		var drawn: int = phone["layers"].filter(func(l): return str(l.get("type")) in InkRecipe.DRAWN_TYPES and not bool(l.get("telegraph", false))).size()
		ctx.check("%s on a phone draws <= %d layers with 3 runes (%d)" % [name, int(w["phone_max_layers"]), drawn], drawn <= int(w["phone_max_layers"]))
	var basic: Dictionary = ink.compose("basic_melee", "hit")
	var boss: Dictionary = ink.compose("warden_stomp", "hit")
	ctx.check("hierarchy: a boss blow is drawn bigger than a basic hit", _biggest(boss) > _biggest(basic) * 2.0)
	ctx.check("hierarchy: a boss blow shakes the camera harder", _shake(boss) > _shake(basic) * 5.0)
	var wind: Dictionary = ink.compose("warden_stomp", "windup", {"telegraph_seconds": 0.9, "telegraph_size": 6.5})
	ctx.check("a boss wind-up draws its sigil over the real startup and reach", wind["layers"].any(func(l): return str(l.get("brush", "")) == "sigil" and float(l["seconds"]) >= 0.9 and float(l["seconds"]) < 1.2 and absf(float(l["size"][0]) - 6.5) < 0.001))
	ctx.check("the warden stomp hides the red wind-up box (its sigil is the warning)", ink.hides_warning("grove_warden_stomp") and not ink.hides_warning("grove_warden_sweep"))
	ctx.check("star stays brush index 8, after cut", InkRecipe.BRUSHES.find("star") == 8 and InkRecipe.BRUSHES[7] == "cut")
	var crit_hit: Dictionary = ink.compose("player_crit", "hit")
	var crit_drawn: Array = crit_hit["layers"].filter(func(l): return str(l.get("type")) in InkRecipe.DRAWN_TYPES)
	var crit_names: Array = []
	var crit_sec := 0.0
	var vermilion := false
	for l in crit_drawn:
		crit_names.append(str(l.get("brush", l.get("type", ""))))
		crit_sec = maxf(crit_sec, float(l.get("seconds", 0.0)))
		if l.get("color") is Color and (l["color"] as Color).to_html(false) == "d93832":
			vermilion = true
	ctx.check("a player crit draws one dark cut, no red star (Boss 2026-12-09) (%s)" % [crit_names], crit_drawn.size() == 1 and "cut" in crit_names and not "star" in crit_names)
	ctx.check("the crit mark lasts 0.3-0.5 s (%.2f)" % crit_sec, crit_sec >= 0.3 and crit_sec <= 0.5)
	ctx.check("no vermilion crit wash", not vermilion)
	# plays replace real keys
	var lib = VfxLibrary.load_default()
	for key in ink.plays:
		ctx.check("ink play '%s' replaces a real vfx key" % key, lib.has(str(key)))
	ctx.check("the tinted projectiles: grove bolts are blight, the rest keep a hue", ink.tint_of(ink.projectiles, "bolt", "grove_moss_bolt") == ink.element_color("blight") and ink.tint_of(ink.projectiles, "bolt", "goblin_x") != null and ink.tint_of(ink.projectiles, "arrow", "x") == null)
	# shader safety: guarded math only
	var shader := FileAccess.get_file_as_string("res://client/vfx/ink_brush.gdshader")
	ctx.check("the brush shader is mix-blended (no additive overdraw)", "blend_mix" in shader and not "blend_add" in shader)
	var raw_pow := RegEx.create_from_string("pow\\(").search_all(shader).size()
	ctx.check("the brush shader has no unguarded pow() (%d)" % raw_pow, raw_pow == 0)
	_effects_checks(ctx, ink, lib)


func _effects_checks(ctx, ink, lib) -> void:
	var tree := Engine.get_main_loop() as SceneTree
	var effects := Effects.new()
	effects.library = lib
	effects.recipes = ink
	tree.root.add_child(effects)
	effects.prewarm(Vector3(0.0, -4.0, 0.0))
	var brushes := {}
	for node in effects.get_children():
		if node is MeshInstance3D and str(node.get_meta("vfx_type", "")) == "brush" and node.visible:
			brushes[int((node.material_override as ShaderMaterial).get_shader_parameter("brush"))] = true
	ctx.check("prewarm compiles the brush shader with every brush shape (%s)" % [brushes.keys()], brushes.size() >= 7)
	for i in 3:
		effects._process(1.0)
	var before := effects.live_count()
	var c := Effects.context(Vector3(0, 1, 0), Vector3.ZERO, Vector2.RIGHT, Color(0.8, 0.6, 0.2))
	effects.play("hit", c)
	var brush_live := 0
	for node in effects.get_children():
		if node is MeshInstance3D and node.visible and str(node.get_meta("vfx_type", "")) == "brush":
			brush_live += 1
	ctx.check("'hit' now plays the ink recipe (brush layers %d, from %d live)" % [brush_live, before], brush_live >= 1)
	var nodes_before := effects.get_child_count()
	for i in 20:
		effects._process(0.1)
	effects.play("hit", c)
	ctx.check("a second hit reuses pooled brush nodes (no new nodes: %d -> %d)" % [nodes_before, effects.get_child_count()], effects.get_child_count() <= nodes_before)
	for i in 30:
		effects._process(0.1)
	ctx.check("ink effects end and go back to the pool", effects.live_count() == 0)
	effects.free()
	var shots := BuildVfx.new()
	tree.root.add_child(shots)
	var comet := shots._shot()
	var mat := comet.material_override as ShaderMaterial
	ctx.check("a live comet binds ink_tex (the brush shader does not read 'atlas')", mat.get_shader_parameter("ink_tex") == BuildVfx.INK_ATLAS)
	shots.free()


static func _biggest(composed: Dictionary) -> float:
	var best := 0.0
	for l in composed["layers"]:
		if str(l.get("type")) == "brush":
			best = maxf(best, float(l["size"][1]))
	return best


static func _shake(composed: Dictionary) -> float:
	var s := 0.0
	for l in composed["layers"]:
		if str(l.get("type")) == "shake":
			s = maxf(s, float(l.get("strength", 0.0)))
	return s
