extends SceneTree
## Runs only the test files given after `--` (a quick subset of tests/run_all.gd):
##   godot --headless --path . --script res://tests/run_some.gd -- test_card_build test_card_deck
var passed := 0
var failed := 0


func check(name: String, condition: bool) -> void:
	if condition:
		passed += 1
	else:
		failed += 1
		print("  FAIL  " + name)


func _initialize() -> void:
	await process_frame
	for name in OS.get_cmdline_user_args():
		var path := "res://tests/%s.gd" % str(name).trim_suffix(".gd")
		print("--- ", path.get_file())
		var script = load(path)
		if script == null or not script.can_instantiate():
			check("%s loads" % path.get_file(), false)
			continue
		await script.new().run(self)
	print("passed=%d failed=%d" % [passed, failed])
	quit(1 if failed > 0 else 0)
