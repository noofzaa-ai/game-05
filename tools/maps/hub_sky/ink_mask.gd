extends RefCounted
## Ink-check key pass for the hub captures (tech-artist 2026-12-15, ink round 2). Every hub brush hull (the pens on
## ArtScene: landmark hulls, townhouse hulls, procedural-prop hulls) is drawn once more with its own shader code
## (same width, wobble, far thinning) but a key colour: R = 1, B = 1, G = camera depth / KEY_RANGE. Fog and the colour
## adjustment are off for that frame so the key survives. ink_check.gd compares the key frame with the normal frame:
## a pixel that is pure key (R, B >= 0.97) and differs from the normal frame is a fully covered hull pixel, and G gives
## its distance (near lines, the faded far lines). Works on the old shader too (before/after on the same cameras).
const BRUSH := preload("res://client/draw_style/ink_outline_brush.gdshader")
const KEY_RANGE := 100.0  ## metres at G = 1


static func key_shader(code: String) -> Shader:
	var shader := Shader.new()
	code = code.replace("varying float strength;", "varying float strength;\nvarying float key_depth;")
	code = code.replace("\tfloat pixel_size = 2.0", "\tkey_depth = depth;\n\tfloat pixel_size = 2.0")
	code = code.replace("render_mode ", "render_mode fog_disabled, ")
	var at := code.find("void fragment()")
	shader.code = code.substr(0, at) + "void fragment() {\n\tALBEDO = vec3(1.0, clamp(key_depth / %.1f, 0.0, 1.0), 1.0);\n}\n" % KEY_RANGE
	return shader


## Hub hull pens currently drawn (ShaderMaterials on the brush shader, anywhere under ArtScene).
static func pens(hub: Node) -> Array[GeometryInstance3D]:
	var out: Array[GeometryInstance3D] = []
	for node in hub.get_node("ArtScene").find_children("*", "GeometryInstance3D", true, false):
		var material := (node as GeometryInstance3D).material_override as ShaderMaterial
		if material != null and material.shader == BRUSH:
			out.append(node)
	return out


static func save(hub: Node, root: Viewport, path: String) -> void:
	var key := key_shader(BRUSH.code)
	var swapped := {}
	for node in pens(hub):
		var material := node.material_override as ShaderMaterial
		if not swapped.has(material):
			swapped[material] = true
			material.shader = key
	var env := (hub.get_node("HubEnvironment") as WorldEnvironment).environment if hub.has_node("HubEnvironment") else null
	var fog := env != null and env.fog_enabled
	var adjust := env != null and env.adjustment_enabled
	if env != null:
		env.fog_enabled = false
		env.adjustment_enabled = false
	for i in 4:
		await RenderingServer.frame_post_draw
	var err := root.get_texture().get_image().save_png(path)
	if err != OK:
		push_error("ink mask save failed " + path)
	for material in swapped:
		(material as ShaderMaterial).shader = BRUSH
	if env != null:
		env.fog_enabled = fog
		env.adjustment_enabled = adjust
	for i in 4:
		await RenderingServer.frame_post_draw
