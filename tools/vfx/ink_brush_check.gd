extends SceneTree
## Debug grid of the ink brushes (vfx-artist 2026-12-05): every brush at a few progress values on a paper floor, seen from
## the fight's steep camera angle. godot --path . --script res://tools/vfx/ink_brush_check.gd -- --out=<png>
const InkRecipe := preload("res://client/vfx/ink_recipe.gd")
const BRUSH_SHADER := preload("res://client/vfx/ink_brush.gdshader")

var _out := "build/vfx_proto/raw/brush_check.png"


func _initialize() -> void:
	call_deferred("run")


func run() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="): _out = a.substr(6)
	root.size = Vector2i(1280, 720)
	DisplayServer.window_set_size(Vector2i(1280, 720))
	var world := Node3D.new()
	root.add_child(world)
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color(0.35, 0.45, 0.25)
	world.add_child(env)
	var cam := Camera3D.new()
	world.add_child(cam)
	cam.fov = 30.0
	cam.look_at_from_position(Vector3(6.4, 10, 12), Vector3(6.4, 0, 3.2))
	var progresses := [0.05, 0.2, 0.45, 0.7, 0.9]
	for b in 8:
		for i in progresses.size():
			var node := MeshInstance3D.new()
			node.mesh = QuadMesh.new()
			var mat := ShaderMaterial.new()
			mat.shader = BRUSH_SHADER
			mat.set_shader_parameter("ink_tex", load("res://art/vfx/ink/ink_atlas.png"))
			mat.set_shader_parameter("glyph_tex", load("res://art/vfx/ink/glyphs.png"))
			mat.set_shader_parameter("brush", b)
			var ground := b in [1, 2, 3]
			mat.set_shader_parameter("billboard", 0 if ground else (3 if b == 5 else (2 if b == 6 else 1)))
			mat.set_shader_parameter("color", Color("78bce6"))
			mat.set_shader_parameter("accent", Color("e4f1f6"))
			mat.set_shader_parameter("ink", 0.8)
			mat.set_shader_parameter("progress", progresses[i])
			mat.set_shader_parameter("seed", 1.3)
			node.material_override = mat
			node.position = Vector3(i * 3.2, 0.05 if ground else 1.0, b * 1.4 - 2.0)
			if ground: node.rotation = Vector3(-PI * 0.5, 0, 0)
			node.scale = Vector3(1.3, 1.3 if b != 5 else 2.0, 1)
			world.add_child(node)
	for i in 10: await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(_out)
	quit(0)
