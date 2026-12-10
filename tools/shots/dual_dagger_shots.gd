extends "res://tools/shots/new_weapon_shots.gd"
## Dual daggers (Boss 2026-12-10: one in each hand): the pair on the Sword & Shield card's clips, close 3/4 + fight views
## (idle, light, heavy, ultimate), the hub card portrait and a front view of both hands. Dressed with the looks
## ItemAssets.looks() gives a dagger (weapon.dual: no class shield). The icon is composed from the single-blade raw frame
## (build_new_weapon_families.py --icons, crossed pair).
## Run windowed: godot --path . --script res://tools/shots/dual_dagger_shots.gd   Output: build/dual_daggers/

const DUAL_OUT := "res://build/dual_daggers/"


func _jobs() -> Array:
	return [["sword_shield", "res://art/weapons/race_human/dagger.glb", "dagger"]]


func _dress(model, cls: String, path: String) -> void:
	var looks := {"class": cls, "weapon": {"path": path, "family": "dagger", "style": "dagger",
		"motion": preload("res://logic/card_deck.gd").motion_class("dagger"), "dual": preload("res://logic/profile.gd").dual_wield("dagger")}}
	model.dress(looks)
	model.dress({"offhand": {}})


func _save(vp: SubViewport, name: String) -> void:
	vp.render_target_update_mode = SubViewport.UPDATE_ONCE
	await _frames(3)
	await RenderingServer.frame_post_draw
	var path := ProjectSettings.globalize_path(DUAL_OUT + name)
	vp.get_texture().get_image().save_png(path)
	print("SHOT ", path)


func run() -> void:
	JOBS = _jobs()
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(DUAL_OUT))
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	DisplayServer.window_set_size(Vector2i(1280, 800))
	await _hand_shots()
	await _front()
	await _portraits()
	print("DUAL_DAGGER_SHOTS DONE")
	quit()


## Straight-on front view, idle and heavy, so both hands read.
func _front() -> void:
	var stage := _stage(Vector2i(480, 560))
	var vp: SubViewport = stage["vp"]
	var cam: Camera3D = stage["cam"]
	var model = CharacterModel.new()
	model.ink_outline = true
	vp.add_child(model)
	model.load_model()
	_dress(model, "sword_shield", "res://art/weapons/race_human/dagger.glb")
	print("DUAL race meshes=", model._race_weapon_meshes.size(), " shield_kind='", model.shield_kind(), "' shield meshes=", model.shield_meshes().size())
	for pose in [["idle", "idle", "", "", 0.0], ["heavy", "heavy", "heavy", "strike", 0.5]]:
		model.set_pose(pose[1], 0.5, 1.0, true, Vector2(0, 1), false, pose[3], pose[2], "blade")
		for k in 12:
			model.apply_pose(0.033)
		cam.fov = 40.0
		model.rotation.y = 0.0
		cam.position = Vector3(0.0, 0.9, 2.6)
		cam.look_at(Vector3(0.0, 0.6, 0.0))
		await _save(vp, "dagger_%s_front.png" % pose[0])
	vp.queue_free()
	await _frames(2)
