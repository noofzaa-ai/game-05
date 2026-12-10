extends "res://tools/shots/new_weapon_shots.gd"
## Frame strips of the dual dagger and spear clip sets (animator 2026-12-10) on the real Studio model, dressed through
## ItemAssets.looks-shaped looks (the held family picks its set: ItemAssets.motion_for). Per move a strip of 6 frames over
## the clip's begin..finish (the strike window frames marked by a red bar), from a close high 3/4 view and from the front.
## `--before` dresses the old borrowed sets (sword_shield / greatsword) instead, for the before/after comparison.
## Run windowed: godot --path . --script res://tools/anims/weapon_set_shots.gd -- [--before] [dagger|spear]
## Output: build/anims_dual_spear/<after|before>/<family>_<move>_<view>.png

const ItemAssets := preload("res://client/item_assets.gd")
const STRIP := "res://build/anims_dual_spear/"
const MOVES := ["idle", "run", "light_1", "light_2", "light_3", "light_4", "heavy", "run_light", "run_heavy", "air_light", "air_heavy", "special", "ultimate"]
const CELL := Vector2i(320, 360)
const FRAMES := 6
const WEAPONS := {"dagger": ["sword_shield", "res://art/weapons/race_human/dagger.glb"], "spear": ["greatsword", "res://art/weapons/race_human/spear.glb"]}
var before := false


func _dress_family(model, family: String) -> void:
	var job: Array = WEAPONS[family]
	var motion := preload("res://logic/card_deck.gd").motion_class(family) if before else ItemAssets.motion_for(family)
	model.dress({"class": job[0], "weapon": {"path": job[1], "family": family, "style": family, "motion": motion,
		"dual": preload("res://logic/profile.gd").dual_wield(family)}})
	model.dress({"offhand": {}})


func run() -> void:
	var families := []
	for arg in OS.get_cmdline_user_args():
		if arg == "--before":
			before = true
		else:
			families.append(arg)
	if families.is_empty():
		families = WEAPONS.keys()
	var out := STRIP + ("before/" if before else "after/")
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(out))
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	DisplayServer.window_set_size(Vector2i(1280, 720))
	var stage := _stage(CELL)
	var vp: SubViewport = stage["vp"]
	var cam: Camera3D = stage["cam"]
	var model = CharacterModel.new()
	model.ink_outline = true
	vp.add_child(model)
	model.load_model()
	for family in families:
		_dress_family(model, family)
		var spec: Dictionary = model.class_data(model.motion())
		print("FAMILY ", family, " motion=", model.motion(), " clips=", model._library.clip_names().size() if model._library != null else -1)
		for move in MOVES:
			for view in ["high", "side"]:
				var sheet := Image.create(CELL.x * FRAMES, CELL.y, false, Image.FORMAT_RGBA8)
				for f in FRAMES:
					var amount := float(f) / float(FRAMES - 1)
					var strike := false
					if move == "idle":
						model.set_pose("idle", 0.0, 0.0, true, Vector2(0, 1), false)
						model._clock = amount * 2.0
					elif move == "run":
						model.set_pose("run", 0.0, 1.0, true, Vector2(0, 1), false)
						model._clock = amount * 0.7
					else:
						# windup 0..0.33, strike 0.33..0.5, recover 0.5..1
						var phase := "windup" if amount < 0.34 else ("strike" if amount < 0.55 else "recover")
						var a := amount / 0.34 if phase == "windup" else ((amount - 0.34) / 0.21 if phase == "strike" else (amount - 0.55) / 0.45)
						strike = phase == "strike"
						model.set_pose("heavy", 0.0, 1.0, true, Vector2(0, 1), false, phase, move, family)
						model._pose["amount"] = clampf(a, 0.0, 1.0)
					# a long delta: the joints go straight to the sampled pose (the clock is set back so idle/run sample `clock`)
					var clock: float = model._clock
					model._clock = clock - 10.0
					model.apply_pose(10.0)
					if view == "high":  # close and steep like the fight camera, the hero turned 3/4 toward screen right
						cam.fov = 34.0
						model.rotation.y = deg_to_rad(60.0)
						cam.position = Vector3(0.0, 2.2, 1.9)
						cam.look_at(Vector3(0.25, 0.45, 0.0))
					else:  # side: the hero faces screen right, so thrusts and both blades read in profile
						cam.fov = 34.0
						model.rotation.y = deg_to_rad(90.0)
						cam.position = Vector3(0.35, 0.75, 2.7)
						cam.look_at(Vector3(0.35, 0.6, 0.0))
					vp.render_target_update_mode = SubViewport.UPDATE_ONCE
					await _frames(2)
					await RenderingServer.frame_post_draw
					var img := vp.get_texture().get_image()
					img.convert(Image.FORMAT_RGBA8)
					if strike:
						img.fill_rect(Rect2i(0, 0, CELL.x, 6), Color(0.85, 0.1, 0.1))
					sheet.blit_rect(img, Rect2i(Vector2i.ZERO, CELL), Vector2i(CELL.x * f, 0))
				var path := ProjectSettings.globalize_path(out + "%s_%s_%s.png" % [family, move, view])
				sheet.save_png(path)
		print("clip of light_1: ", spec.get("moves", {}).get("light_1"))
	print("WEAPON_SET_SHOTS DONE")
	quit()
