extends RefCounted
## Races, ultimates, cross-class combos and the per-card skill tree were removed (Boss 2026-12-06, build system step 1;
## ADR 0002 section 6, pulled forward). This proves the files are gone and nothing in logic/, server/ or client/ loads
## them again.
const GONE_FILES := [
	"res://logic/race_data.gd", "res://logic/race_passives.gd", "res://logic/race_sets.gd", "res://logic/race_drops.gd",
	"res://logic/race_ultimates.gd", "res://logic/skill_tree.gd", "res://logic/skill_tree_data.gd",
	"res://logic/skill_tree_effects.gd", "res://logic/skill_tree_mechanics.gd", "res://logic/class_skills/combos.gd",
	"res://data/combat/combos.json", "res://data/combat/ultimates.json", "res://data/loot/race_drops.json",
	"res://client/race_picker.gd", "res://client/race_badge.gd", "res://client/race_ground_ring.gd",
	"res://client/combo_fight.gd", "res://client/combo_moment.gd", "res://client/combo_ui.gd", "res://client/combo_badges.gd",
	"res://client/squad_combos.gd", "res://client/skill_tree_node.gd", "res://client/skill_tree_tab.gd",
]
const GONE_DIRS := ["res://data/races", "res://data/skill_tree"]
const REFERENCE := "res://logic/(race_(data|passives|sets|drops|ultimates)|skill_tree|class_skills/combos)|res://data/(races|skill_tree)/|res://client/(race_(picker|badge|ground_ring)|combo_|squad_combos|skill_tree_)|combos\\.json|ultimates\\.json|race_drops\\.json"


func run(ctx) -> void:
	ctx.check("the removed files are gone", GONE_FILES.all(func(p): return not FileAccess.file_exists(p)))
	ctx.check("the removed data folders are gone", GONE_DIRS.all(func(d): return DirAccess.open(d) == null or DirAccess.get_files_at(d).is_empty()))
	var regex := RegEx.new()
	regex.compile(REFERENCE)
	var bad: Array = []
	for root in ["res://logic", "res://server", "res://client"]:
		_scan(root, regex, bad)
	ctx.check("no logic/server/client script references a removed module %s" % [bad], bad.is_empty())
	var commands := preload("res://logic/commands.gd")
	var runner := preload("res://server/profile/runner.gd")
	ctx.check("card_race / tree_* are not profile-runner commands", not runner.ALLOWED.has("card_race") and not runner.ALLOWED.any(func(c): return str(c).begins_with("tree_")))
	ctx.check("commands.gd has no card_race / tree_* handling", not FileAccess.get_file_as_string(commands.resource_path).contains('"card_race":'))


func _scan(path: String, regex: RegEx, bad: Array) -> void:
	for f in DirAccess.get_files_at(path):
		if not (f.ends_with(".gd") or f.ends_with(".ts")):
			continue
		var at := 0
		for raw_line in FileAccess.get_file_as_string(path.path_join(f)).split("\n"):
			at += 1
			var line: String = raw_line.split("#")[0].split("//")[0]
			if regex.search(line) != null:
				bad.append("%s:%d" % [path.path_join(f), at])
	for d in DirAccess.get_directories_at(path):
		if not d.begins_with(".") and d != "node_modules":
			_scan(path.path_join(d), regex, bad)
