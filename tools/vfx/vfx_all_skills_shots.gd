extends SceneTree
## Every build-system skill in the Godot skill preview (client/vfx/vfx_preview.gd), bare and with one rune set, as a
## contact sheet: one frame at the impact and one in the payload per case.
##   godot --path . --script res://tools/vfx/vfx_all_skills_shots.gd -- --shots=build/vfx_proto/all
## Run windowed. Writes <shots>/<skill>_<case>_<k>.png; tools/vfx/contact_sheet.py lays them out.
const VfxPreview := preload("res://client/vfx/vfx_preview.gd")
const SKILLS_PATH := "res://data/build/skills_full.json"

var _shots := "build/vfx_proto/all"
var _only := ""


func _initialize() -> void:
	call_deferred("run")


## One rune set per skill that shows a visible change: shape rune by delivery, plus an element rune off its own element.
func _runes_for(skill: Dictionary, ink) -> Array:
	var rec: Dictionary = ink.recipes.get(skill["id"], {})
	var place := str(ink.shapes[str(rec["shape"])].get("place", "zone"))
	var el := str(rec.get("element", "neutral"))
	var shape_rune: String = {"shot": "fork", "melee": "wide_stroke", "caster": "aftershock", "zone": "aftershock", "leap": "aftershock", "dash": "echo", "ally": "shared_ink"}[place]
	var el_rune := "storm_ink" if el == "fire" else "ember_ink"
	if place == "ally":
		return [shape_rune, "brush_shield"]
	return [shape_rune, el_rune]


func run() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--shots="): _shots = a.substr(8)
		if a.begins_with("--only="): _only = a.substr(7)
	DirAccess.make_dir_recursive_absolute(_shots)
	root.size = Vector2i(640, 360)
	DisplayServer.window_set_size(Vector2i(640, 360))
	var skills: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(SKILLS_PATH))["skills"]
	var p := VfxPreview.new()
	p.size_px = Vector2i(640, 360)
	root.add_child(p)
	await process_frame
	# Let the window finish opening before the first skill's clock starts, or its impact frame is empty.
	var warm := Time.get_ticks_msec()
	while (Time.get_ticks_msec() - warm) / 1000.0 < 0.5:
		await process_frame
	for id in skills:
		if not _only.is_empty() and not id in _only.split(","):
			continue
		var sk: Dictionary = skills[id]
		sk["id"] = id
		for case in [[], _runes_for(sk, p._ink)]:
			p.show_skill(id, case)
			var rec: Dictionary = p._ink.recipes[id]
			var beats: Dictionary = p._ink.shapes[str(rec["shape"])].get("beats", {})
			var wait := 0.8 + float(beats.get("telegraph", 0.0)) + (0.45 if str(p._composed_hit["place"]) == "shot" else 0.0)
			print("SKILL %s %s -> %s" % [id, case, p.summary])
			var start := Time.get_ticks_msec()
			for k in 2:
				var at := wait + (0.12 if k == 0 else 0.42)
				while (Time.get_ticks_msec() - start) / 1000.0 < at:
					await process_frame
				await RenderingServer.frame_post_draw
				var img := p.get_child(0).get_texture().get_image() as Image
				img.save_png(_shots.path_join("%s_%d_%d.png" % [id, (case as Array).size(), k]))
	print("SKILLS done")
	quit(0)
