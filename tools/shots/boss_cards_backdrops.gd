extends SceneTree
## Render the bosses' actual home maps into the same 412x553 canvas as card_backdrop_magic.png.
## Run windowed: godot --path . --script res://tools/shots/boss_cards_backdrops.gd
## Then godot --headless --path . --import. No model, map, or existing import is changed.
const MAPS := {"goblin_chief": "goblin_base_courtyard", "mummy_boss": "mummy_pyramid_gate", "mummy_high_wizard": "mummy_pyramid_sanctum", "orc_warlock": "orc_camp_night", "grove_warden": "elder_grove_heart"}

func _initialize() -> void:
	call_deferred("run")

func run() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://art/ui/boss_cards"))
	for boss in MAPS:
		var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/maps/" + str(MAPS[boss]) + ".json"))
		var view := SubViewport.new()
		view.size = Vector2i(412, 553)
		view.own_world_3d = true
		view.msaa_3d = Viewport.MSAA_4X
		root.add_child(view)
		var world := Node3D.new()
		view.add_child(world)
		var env := WorldEnvironment.new()
		env.environment = Environment.new()
		env.environment.background_mode = Environment.BG_COLOR
		env.environment.background_color = Color("28333b") if boss == "orc_warlock" else Color("a9a48b")
		env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
		env.environment.ambient_light_color = Color("b8b1a0")
		env.environment.ambient_light_energy = 0.8
		world.add_child(env)
		var sun := DirectionalLight3D.new()
		sun.rotation_degrees = Vector3(-45, -30, 0)
		sun.light_energy = 0.6 if boss == "orc_warlock" else 1.1
		world.add_child(sun)
		preload("res://client/stage_props.gd").add_art_scene(world, str(data.art_scene), str(data.get("art_mood", "")))
		var camera := Camera3D.new()
		camera.projection = Camera3D.PROJECTION_ORTHOGONAL
		camera.size = 17
		camera.position = Vector3(2, 6, 14)
		world.add_child(camera)
		camera.look_at(Vector3(0, 1, -1))
		view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
		await create_timer(0.5).timeout
		await RenderingServer.frame_post_draw
		var path := "res://art/ui/boss_cards/card_backdrop_" + str(boss) + ".png"
		var image := view.get_texture().get_image()
		image.save_png(path)
		# Explicit lossy 2D import before the first import pass. Existing .import files are never edited.
		var cfg := ConfigFile.new()
		cfg.set_value("remap", "importer", "texture")
		cfg.set_value("remap", "type", "CompressedTexture2D")
		cfg.set_value("params", "compress/mode", 1)
		cfg.set_value("params", "compress/lossy_quality", 0.8)
		cfg.set_value("params", "mipmaps/generate", false)
		cfg.set_value("params", "process/size_limit", 553)
		cfg.save(path + ".import")
		print("BACKDROP ", path)
		view.queue_free()
		await process_frame
	quit()
