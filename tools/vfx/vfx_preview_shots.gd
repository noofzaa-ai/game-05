extends SceneTree
## Preview-viewport prototype captures (vfx-artist 2026-12-05): client/vfx/vfx_preview.gd with one skill and 0 / 1 / 2
## runes, frames of each loop saved side by side with the composed summary.
##   godot --path . --script res://tools/vfx/vfx_preview_shots.gd -- --shots=build/vfx_proto/raw
## Run windowed. Writes <shots>/preview_<skill>_<n>runes_<k>.png and prints the summaries (PREVIEW lines).
const VfxPreview := preload("res://client/vfx/vfx_preview.gd")

const CASES := [
	["frost_lance", []], ["frost_lance", ["fork"]], ["frost_lance", ["fork", "ember_ink"]],
	["hail_well", []], ["hail_well", ["aftershock"]], ["hail_well", ["aftershock", "blight_ink"]],
	["wide_reap", []], ["wide_reap", ["wide_stroke"]], ["wide_reap", ["wide_stroke", "frost_ink"]],
]
const FRAMES := [0.95, 1.12, 1.3, 1.6]
const ZONE_FRAMES := [1.4, 2.0, 2.25, 2.6]  ## (a zone: sigil, then the landing after the 1.1 s telegraph)  ## seconds after a fresh loop starts
const SLASH_FRAMES := [0.86, 0.95, 1.05, 1.25]  ## (a slash lands at once: frames closer to the cast)

var _shots := "build/vfx_proto/raw"


func _initialize() -> void:
	call_deferred("run")


func run() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--shots="): _shots = a.substr(8)
	DirAccess.make_dir_recursive_absolute(_shots)
	root.size = Vector2i(640, 360)
	DisplayServer.window_set_size(Vector2i(640, 360))
	var p := VfxPreview.new()
	p.size_px = Vector2i(640, 360)
	root.add_child(p)
	await process_frame
	for c in CASES:
		p.show_skill(str(c[0]), c[1])
		print("PREVIEW %s %s -> %s" % [c[0], c[1], p.summary])
		var start := Time.get_ticks_msec()
		var frames: Array = SLASH_FRAMES if str(c[0]) == "wide_reap" else (ZONE_FRAMES if str(c[0]) == "hail_well" else FRAMES)
		for k in frames.size():
			while (Time.get_ticks_msec() - start) / 1000.0 < float(frames[k]):
				await process_frame
			await RenderingServer.frame_post_draw
			var img := p.get_child(0).get_texture().get_image() as Image
			img.save_png(_shots.path_join("preview_%s_%drunes_%d.png" % [c[0], (c[1] as Array).size(), k]))
		var file := FileAccess.open(_shots.path_join("preview_%s_%drunes.txt" % [c[0], (c[1] as Array).size()]), FileAccess.WRITE)
		file.store_string(p.summary)
		file.close()
	print("PREVIEW done")
	quit(0)
