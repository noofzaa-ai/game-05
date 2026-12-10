extends SceneTree
## Card portrait weapon size (Boss 2026-12-11: the war hammer looked huge on the card): one strip per weapon file on the
## real card portrait (client/card_portrait.gd, hub framing, the Gravestroke greatsword card), resting idle (portrait_idle,
## gs_card_idle for greatsword/hammer) sampled over its length, then each idle variant once. Each row passes the weapon's
## own file (a row without a file shows no weapon: the old build/portrait_idle strip "greatsword" row had none).
## Prints the weapon's world length on the card and on a fight model (same class, same file) for each row.
## Run windowed: godot --path . --script res://tools/shots/portrait_weapon_shots.gd -- <out_dir> <tag>
const CardPortrait := preload("res://client/card_portrait.gd")
const StudioModel := preload("res://client/characters/studio05_character_model.gd")
const ItemAssets := preload("res://client/item_assets.gd")
const ROWS := [["greatsword", "greatsword", "res://art/weapons/race_human/greatsword.glb"], ["hammer", "hammer", "res://art/weapons/race_human/hammer.glb"],
	["hammer_lv15", "hammer", "res://art/weapons/race_human/hammer_lv15.glb"], ["spear", "spear", "res://art/weapons/race_human/spear.glb"]]
const FRAMES := 8
const CELL := Vector2i(200, 300)


func _initialize() -> void:
	call_deferred("run")


static func weapon_length(model) -> float:
	var best := 0.0
	for mesh in model._race_weapon_meshes:
		if not mesh.visible:
			continue
		var skin: Skin = mesh.skin
		var arrays: Array = mesh.mesh.surface_get_arrays(0)
		var bones: PackedInt32Array = arrays[Mesh.ARRAY_BONES]
		var bind := int(bones[0])
		var name := str(skin.get_bind_name(bind))
		var bone: int = model._skeleton.find_bone(name) if not name.is_empty() else skin.get_bind_bone(bind)
		var xf: Transform3D = model._skeleton.global_transform * model._skeleton.get_bone_global_pose(bone) * skin.get_bind_pose(bind)
		var points: Array[Vector3] = []
		for v in (arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array):
			points.append(xf * v)
		for i in range(0, points.size(), 5):
			for j in range(i + 1, points.size(), 11):
				best = maxf(best, points[i].distance_to(points[j]))
	return best


func run() -> void:
	var args := OS.get_cmdline_user_args()
	var out := ProjectSettings.globalize_path(str(args[0]) if args.size() > 0 else "res://build/weapon_size/portrait")
	var tag := str(args[1]) if args.size() > 1 else "after"
	DirAccess.make_dir_recursive_absolute(out)
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	DisplayServer.window_set_size(Vector2i(1400, 400))
	var sheet := Image.create(CELL.x * FRAMES, CELL.y * ROWS.size(), false, Image.FORMAT_RGBA8)
	sheet.fill(Color(0.85, 0.8, 0.7))
	for r in ROWS.size():
		var row: Array = ROWS[r]
		var look := {"path": row[2], "family": row[1], "style": row[1], "motion": ItemAssets.motion_for(row[1])}
		var fight = StudioModel.new()
		root.add_child(fight)
		fight.load_model()
		fight.dress({"class": "greatsword", "weapon": look})
		fight.apply_pose(0.0)
		var fight_len := weapon_length(fight)
		fight.queue_free()
		var p := CardPortrait.new()
		p.size = Vector2(CELL)
		root.add_child(p)
		p.set_class("greatsword")
		for f in 3:
			await process_frame
		p.model.dress({"weapon": look})
		p.set_framing("hub")
		p.set_render_mode(CardPortrait.Mode.LIVE)
		var m = p.model
		var rest: String = m.portrait_idle()
		m.play_idle_clip(rest, 0.0)
		var length: float = m.clip_length(rest)
		var card_len := 0.0
		for f in FRAMES:
			if f > 0:
				m.apply_pose(length / FRAMES)
			for k in 2:
				await process_frame
			m.apply_pose(0.0)
			card_len = maxf(card_len, weapon_length(m))
			await RenderingServer.frame_post_draw
			var img: Image = p.viewport.get_texture().get_image()
			img.convert(Image.FORMAT_RGBA8)
			img.resize(CELL.x, CELL.y)
			sheet.blend_rect(img, Rect2i(Vector2i.ZERO, CELL), Vector2i(CELL.x * f, CELL.y * r))
		print("ROW %s motion=%s rest=%s card_len=%.3f fight_len=%.3f" % [row[0], m.motion(), rest, card_len, fight_len])
		p.queue_free()
		await process_frame
	sheet.save_png("%s/%s_card_strips.png" % [out, tag])
	print("PORTRAIT_WEAPON_SHOTS DONE")
	quit()
