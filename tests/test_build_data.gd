extends RefCounted
## Build system data loader (logic/build/build_data.gd, docs/adr/0002-build-system.md): the shipped data/build/ loads
## clean, and every kind of bad data (unknown word, tag, stat, op, key, wrong type, backward conversion, card on a
## non-start, disconnected tree ...) is a load error. Also: logic/build/ obeys the layering rule (ADR 0001) and does not
## reach into the old race/class/ultimate modules it will replace.
const BuildData := preload("res://logic/build/build_data.gd")
const FOLDER := "res://data/build/"

var base: Dictionary = {}


func run(ctx) -> void:
	for name in BuildData.FILES:
		var file: String = BuildData.TEST_TREE if name == "tree" else name
		base[name] = JSON.parse_string(FileAccess.get_file_as_string(FOLDER + file + ".json"))
	var full = BuildData.load_from(FOLDER)
	ctx.check("data/build loads without errors with the full tree %s" % [full.errors.slice(0, 5)], full.errors.is_empty())
	ctx.check("full tree: 623 nodes (543 + 80 level-gate travel, Boss 2026-12-10)", full.nodes.size() == 623)
	var shipped = BuildData.load_from(FOLDER, BuildData.TEST_TREE)
	ctx.check("data/build loads without errors with the test tree %s" % [shipped.errors], shipped.errors.is_empty())
	ctx.check("v0 dataset size: 7 skills, 10 runes, 20 test nodes, 4 cards, 4 kits", shipped.skills.size() == 7 and shipped.runes.size() == 10 and shipped.nodes.size() == 20 and shipped.cards.size() == 4 and shipped.kits.size() == 4)
	ctx.check("4 cards, one per axis start", shipped.cards.keys().map(func(c): return str(shipped.nodes[shipped.cards[c]["start"]]["axis"])).size() == 4)
	ctx.check("an unchanged copy parses clean", _parse(func(_r): pass).errors.is_empty())
	ctx.check("a missing folder is a load error", not BuildData.load_from("res://data/build_nope/").errors.is_empty())
	_bad(ctx)
	_layering(ctx)


static func _socket_path(r: Dictionary) -> void:
	r["tree"]["nodes"]["sock"] = {"kind": "socket", "name": "S"}
	r["tree"]["edges"].append(["sock", "might_t1"])
	r["tree"]["edges"].append(["sock", "arcana_t1"])


func _parse(edit: Callable):
	var raw: Dictionary = base.duplicate(true)
	edit.call(raw)
	var d = BuildData.new()
	d.parse(raw)
	return d


func _bad(ctx) -> void:
	var cases := {
		"unknown top-level key in a skill": func(r): r["skills"]["skills"]["ember_bolt"]["colour"] = "red",
		"unknown requires word": func(r): r["skills"]["skills"]["ember_bolt"]["requires"] = "wand",
		"unknown skill tag": func(r): r["skills"]["skills"]["ember_bolt"]["tags"].append("sparkly"),
		"authored damage-type tag": func(r): r["skills"]["skills"]["ember_bolt"]["tags"].append("fire"),
		"authored derived tag": func(r): r["skills"]["skills"]["ember_bolt"]["tags"].append("damaging"),
		"unknown delivery": func(r): r["skills"]["skills"]["ember_bolt"]["delivery"]["type"] = "laser",
		"missing delivery param": func(r): r["skills"]["skills"]["ember_bolt"]["delivery"].erase("speed"),
		"unknown delivery param": func(r): r["skills"]["skills"]["ember_bolt"]["delivery"]["bounce"] = 2,
		"delivery param wrong type": func(r): r["skills"]["skills"]["ember_bolt"]["delivery"]["range"] = "far",
		"payload split not adding to 1": func(r): r["skills"]["skills"]["storm_burst"]["payload"]["split"]["storm"] = 0.9,
		"unknown damage type in split": func(r): r["skills"]["skills"]["storm_burst"]["payload"]["split"] = {"holy": 1.0},
		"zero power": func(r): r["skills"]["skills"]["ember_bolt"]["payload"]["power"] = 0,
		"unknown ailment": func(r): r["skills"]["skills"]["ember_bolt"]["payload"]["ailments"][0]["type"] = "itch",
		"damage skill without payload": func(r): r["skills"]["skills"]["ember_bolt"].erase("payload"),
		"buff skill with a damage payload": func(r): r["skills"]["skills"]["war_shout"]["payload"] = {"power": 1.0},
		"buff skill without a buff": func(r): r["skills"]["skills"]["war_shout"].erase("buff"),
		"negative cooldown": func(r): r["skills"]["skills"]["ember_bolt"]["cooldown"] = -1,
		"unknown rune category": func(r): r["runes"]["runes"]["echo"]["category"] = "magic",
		"rune ink out of range": func(r): r["runes"]["runes"]["echo"]["ink"] = 5,
		"unknown rune op": func(r): r["runes"]["runes"]["echo"]["ops"][0]["op"] = "explode",
		"op in a category that may not use it": func(r): r["runes"]["runes"]["kindle"]["ops"] = [{"op": "add_projectiles", "value": 2}],
		"op with an unknown field": func(r): r["runes"]["runes"]["split_shot"]["ops"][0]["angle"] = 30,
		"op int field not whole": func(r): r["runes"]["runes"]["split_shot"]["ops"][0]["value"] = 1.5,
		"unknown trigger event": func(r): r["runes"]["runes"]["spark_on_crit"]["ops"][0]["event"] = "sneeze",
		"unknown tag in rune needs": func(r): r["runes"]["runes"]["echo"]["needs_any"] = ["shiny"],
		"rune that does nothing": func(r): r["runes"]["runes"]["echo"]["ops"] = [],
		"unknown mod stat": func(r): r["tree"]["nodes"]["might_t1"]["mods"][0]["stat"] = "luck",
		"mod kind not allowed for stat": func(r): r["tree"]["nodes"]["grace_t3"]["mods"][0]["kind"] = "more",
		"mod value not a number": func(r): r["tree"]["nodes"]["might_t1"]["mods"][0]["value"] = "lots",
		"mod naming a skill id (unknown key)": func(r): r["tree"]["nodes"]["might_t1"]["mods"][0]["skill"] = "ember_bolt",
		"mod with unknown tag": func(r): r["tree"]["nodes"]["might_t3"]["mods"][0]["tags"] = ["swords"],
		"element damage mod without type": func(r): r["tree"]["nodes"]["arcana_notable"]["mods"][1].erase("type"),
		"type on an untyped stat": func(r): r["tree"]["nodes"]["might_t1"]["mods"][0]["type"] = "fire",
		"backward conversion": func(r): r["tree"]["nodes"]["might_t1"]["mods"] = [{"stat": "convert", "from": "fire", "to": "neutral", "value": 0.5}],
		"conversion over 100%": func(r): r["runes"]["runes"]["ember_ink"]["mods"][0]["value"] = 1.5,
		"conversion with a kind": func(r): r["runes"]["runes"]["ember_ink"]["mods"][0]["kind"] = "more",
		"gain_as without from": func(r): r["runes"]["runes"]["ember_ink"]["mods"] = [{"stat": "gain_as", "to": "frost", "value": 0.3}],
		"unknown node kind": func(r): r["tree"]["nodes"]["might_t1"]["kind"] = "jewel",
		"unknown axis": func(r): r["tree"]["nodes"]["might_t1"]["axis"] = "luck",
		"start with stats": func(r): r["tree"]["nodes"]["start_might"]["mods"] = [{"stat": "max_hp", "kind": "add", "value": 5}],
		"edge to an unknown node": func(r): r["tree"]["edges"].append(["might_t1", "moon"]),
		"repeated edge": func(r): r["tree"]["edges"].append(["might_t2", "might_t1"]),
		"disconnected tree": func(r): r["tree"]["nodes"]["island"] = {"kind": "small", "mods": []},
		"card on a non-start node": func(r): r["cards"]["cards"]["gravestroke"]["start"] = "might_t1",
		"two cards on one start": func(r): r["cards"]["cards"]["inkwright"]["start"] = "start_might",
		"card default weapon not a kit": func(r): r["cards"]["cards"]["gravestroke"]["default_weapon"] = "axe",
		"card with a race field": func(r): r["cards"]["cards"]["gravestroke"]["race"] = "viking",
		"card with an ultimate field": func(r): r["cards"]["cards"]["gravestroke"]["ultimate"] = "x",
		"unknown kit tag": func(r): r["kits"]["families"]["blade"].append("dual"),
		"tag list missing a built-in": func(r): r["tags"]["tags"].erase("frost"),
		"repeated tag": func(r): r["tags"]["tags"].append("melee"),
		"missing rules key": func(r): r["rules"]["damage"].erase("a_cap"),
		"old v1 rules key": func(r): r["rules"]["damage"]["defense_constant"] = 100,
		"element list not starting with neutral": func(r): r["rules"]["damage"]["types"] = ["fire", "neutral"],
		"physical as an element": func(r): r["rules"]["damage"]["types"].append("physical"),
		"repeated element": func(r): r["rules"]["damage"]["types"].append("fire"),
		"unknown default_set": func(r): r["rules"]["damage"]["default_set"] = "holy",
		"removed dual_set key (Boss: one set per hit)": func(r): r["rules"]["damage"]["dual_set"] = "higher",
		"weapon_part on a non-shape rune": func(r): r["runes"]["runes"]["kindle"]["ops"] = [{"op": "weapon_part", "power": 0.5, "kit": "melee"}],
		"weapon_part with an unknown kit": func(r): r["runes"]["runes"]["edge_cast"]["ops"][0]["kit"] = "axe",
		"weapon_part with power 0": func(r): r["runes"]["runes"]["edge_cast"]["ops"][0]["power"] = 0,
		"pair A not continuous at the knee": func(r): r["rules"]["damage"]["pen_offset"] = 0.0,
		"pair floor 0 (no floor)": func(r): r["rules"]["damage"]["pair_floor"] = 0,
		"a split naming physical (not an element)": func(r): r["skills"]["skills"]["storm_burst"]["payload"]["split"] = {"physical": 0.5, "storm": 0.5},
		"element mod typed with an unknown element": func(r): r["tree"]["nodes"]["arcana_notable"]["mods"][1]["type"] = "holy",
		"old v1 stat name": func(r): r["tree"]["nodes"]["grace_t3"]["mods"][0]["stat"] = "crit_chance",
		"stat_as to a non-share stat": func(r): r["tree"]["nodes"]["might_arcana_connector"]["mods"][0]["to"] = "crit_rate",
		"stat_as onto itself": func(r): r["tree"]["nodes"]["might_arcana_connector"]["mods"][0]["to"] = "atk",
		"stat_as over 100%": func(r): r["tree"]["nodes"]["might_arcana_connector"]["mods"][0]["value"] = 1.5,
		"stat_as with a kind": func(r): r["tree"]["nodes"]["might_arcana_connector"]["mods"][0]["kind"] = "add",
		"ailment field on a non-status_resist mod": func(r): r["tree"]["nodes"]["might_t1"]["mods"][0]["ailment"] = "burn",
		"status_resist naming an unknown ailment": func(r): r["tree"]["nodes"]["might_t1"]["mods"] = [{"stat": "status_resist", "kind": "add", "value": 5, "ailment": "itch"}],
		"unknown rules key": func(r): r["rules"]["skills"]["ultimate_gauge"] = 100,
		"cap below 1": func(r): r["rules"]["skills"]["caps"]["hits_per_cast"] = 0,
		"node with an unknown hook": func(r): r["tree"]["nodes"]["might_notable"]["consumes"] = ["sneeze"],
		"node with an unknown attribute": func(r): r["tree"]["nodes"]["might_t1"]["attributes"] = {"luck": 4},
		"mod `while` naming a non hero state": func(r): r["tree"]["nodes"]["might_t1"]["mods"][0]["while"] = ["burn"],
		"mod `kit` naming an unknown kit": func(r): r["tree"]["nodes"]["might_t1"]["mods"][0]["kit"] = ["axe"],
		"socket with two edges (an Inkstone path)": func(r): _socket_path(r),
		"confluence without requirements": func(r): r["tree"]["nodes"]["might_notable"]["kind"] = "confluence",
		"keystone with attributes": func(r): r["tree"]["nodes"]["centre_keystone"]["attributes"] = {"weight": 2},
	}
	for what in cases:
		var d = _parse(cases[what])
		ctx.check("bad data is a load error: %s" % what, not d.errors.is_empty())
	var comment = _parse(func(r): r["skills"]["skills"]["ember_bolt"]["_note"] = "keys starting with _ are comments")
	ctx.check("_comment keys are allowed", comment.errors.is_empty())


## logic/build/ obeys ADR 0001 (no nodes/client/GameState; the top-level checker does not walk sub-folders) and does
## not use the modules it replaces (race_*, class_skills, skill_tree*, ultimates), so they can be deleted later.
func _layering(ctx) -> void:
	var forbidden := RegEx.new()
	forbidden.compile("\\b(Node|Node2D|Node3D|Control|Camera3D|CanvasLayer|MeshInstance3D|WebSocketPeer|MultiplayerPeer|Nakama|Input|InputMap|InputEvent|DisplayServer|SceneTree|get_tree|GameState)\\b")
	var old := RegEx.new()
	old.compile("res://logic/(race_|class_skills|skill_tree|card_deck|auto_pilot)|res://data/(races|class_skills|skill_tree|classes)|ultimate")
	var files := DirAccess.get_files_at("res://logic/build")
	ctx.check("logic/build has scripts", files.size() >= 5)
	for f in files:
		if not f.ends_with(".gd"):
			continue
		var bad: Array = []
		for raw_line in FileAccess.get_file_as_string("res://logic/build/" + f).split("\n"):
			var line: String = raw_line.split("#")[0]
			if "res://client" in line:
				bad.append("res://client")
			var m := forbidden.search(line)
			if m != null:
				bad.append(m.get_string())
			var o := old.search(line)
			if o != null:
				bad.append(o.get_string())
		ctx.check("logic/build/%s: pure rules, no old-module references %s" % [f, bad], bad.is_empty())
