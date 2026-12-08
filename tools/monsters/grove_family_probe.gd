extends SceneTree
## The Elder Grove normal family against the other families' normal monsters (Boss 2026-12-04: "consistent with goblin / mummy /
## orc"): per role the model height, triangles, run rate and foot slide at the role's MOVESPD, as tools/monsters/mummy_wiring_probe.gd
## computes them for a wired monster. The grove types are not in combat.json yet, so their model / library / height come from
## their sheets and the MOVESPD is the orc counterpart's (the knight: the mummy knight's).
##   godot --headless --path . --script res://tools/monsters/grove_family_probe.gd

const Probe := preload("res://tools/monsters/mummy_wiring_probe.gd")
const ROLES := {
	"melee": ["goblin", "mummy", "orc_grunt", "sapling"],
	"knight": ["goblin_knight", "mummy_knight", "", "thorn_guard"],
	"archer": ["goblin_archer", "mummy_archer", "orc_archer", "spore_archer"],
	"mage": ["goblin_mage", "mummy_mage", "orc_mage", "moss_druid"],
}
## MOVESPD a grove type is expected to get (the closest existing counterpart of its role)
const GROVE_MOVESPD := {"sapling": -12.0, "thorn_guard": -36.0, "spore_archer": -12.0, "moss_druid": -18.0}
const WALK := 3.8


func _init() -> void:
	var data = preload("res://logic/combat_data_loader.gd").load_default()
	for role in ROLES:
		for id: String in ROLES[role]:
			if id == "":
				continue
			var model: String
			var library: String
			var height: float
			var run_speed: float
			var movespd: float
			if data.enemies.has(id):
				var e: Dictionary = data.enemies[id]
				model = e["model"]
				library = e["animations"]
				height = float(e["model_height"])
				run_speed = float(e["run_clip_speed"])
				movespd = float(e["stats"]["MOVESPD"])
			else:
				var sheet: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://art/monsters/%s/%s.json" % [id, id]))
				model = sheet["model"]
				library = sheet["animations"]
				height = float(sheet["model_height"])
				run_speed = float(sheet["run_clip_speed"])
				movespd = GROVE_MOVESPD[id]
			var fit := height / Probe._bounds_height(model)
			var walk := WALK * maxf(0.1, 1.0 + movespd / 100.0)
			var travel := 0.0
			if FileAccess.file_exists(library.get_basename() + ".json"):
				var marks = JSON.parse_string(FileAccess.get_file_as_string(library.get_basename() + ".json"))
				if typeof(marks) == TYPE_DICTIONARY:
					travel = float(marks.get("run", {}).get("travel_per_second", 0.0))
			var reference := run_speed if run_speed > 0.0 else 2.44
			var rate := walk / (reference * fit)
			var shown := clampf(rate, 0.6, 1.4)
			var slide := (walk - travel * shown * fit) / walk if travel > 0.0 else 1.0
			var tris := 0
			var scene := (load(model) as PackedScene).instantiate()
			for mesh in scene.find_children("*", "MeshInstance3D", true, false):
				for s in (mesh as MeshInstance3D).mesh.get_surface_count():
					tris += ((mesh as MeshInstance3D).mesh.surface_get_arrays(s)[Mesh.ARRAY_INDEX] as PackedInt32Array).size() / 3
			scene.free()
			print("%-7s %-14s height=%.2f tris=%d MOVESPD=%+d walk=%.2f fit=%.3f rate=%.3f shown=%.3f travel=%.3f foot_slide=%.0f%%" % [
				role, id, height, tris, int(movespd), walk, fit, rate, shown, travel, slide * 100.0])
	quit()
