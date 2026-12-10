extends RefCounted
## Build skills on the body (animator 2026-12-10, Boss: a hero cast Frost Lance standing still). Checks
## data/build/skill_anims.json through client/skills/build_skill_motion.gd: every one of the 50 build skills
## (data/build/skills_full.json) maps to a motion in each of the four clip sets, every segment names a real clip of that
## set's body file and stays inside it, the release lands 0.05-0.15 s after the cast event (the VFX starts at the event),
## the held weapon family picks the set (logic/card_deck.gd motion_class), an unknown skill still gets a neutral cast,
## triggered casts are short; and in a real build fight a cast event puts the Studio hero on a non-idle clip for the
## lock window (client/fighter_view.gd play_build_cast -> studio05 show_build_motion).

const Motion := preload("res://client/skills/build_skill_motion.gd")
const AnimationSet := preload("res://client/animation_set.gd")
const Studio := preload("res://client/characters/studio05_character_model.gd")
const FighterView := preload("res://client/fighter_view.gd")
const Fighter := preload("res://logic/fighter.gd")
const SimBody := preload("res://logic/sim_body.gd")
const BuildFight := preload("res://tests/test_build_fight.gd")
const SETS := ["magic", "greatsword", "longbow", "sword_shield", "dual_dagger", "spear"]
const STARTERS := {"magic": ["ember_bolt", "frost_lance"], "greatsword": ["wide_reap", "clean_stroke"],
	"longbow": ["tracer_shot", "scatter_fan"], "sword_shield": ["clean_stroke", "rending_cut"]}


func run(ctx) -> void:
	_mapping(ctx)
	_weapon_sets(ctx)
	_triggered(ctx)
	await _view_plays(ctx)
	_live_cast(ctx)


func _library(set_id: String) -> RefCounted:
	var spec := Studio.class_data(set_id)
	if not Studio.CLASS_FILES.has(set_id):  # a weapon family's own set (data/motions): its clips are in its own file
		return AnimationSet.load_file(str(spec.get("animations", "")), str(spec.get("clip_marks", "")))
	return AnimationSet.load_file(Studio.body_path(set_id), str(spec.get("clip_marks", "")))


func _mapping(ctx) -> void:
	var skills: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/build/skills_full.json"))["skills"]
	var d := Motion.data()
	ctx.check("skill_anims.json loads with the four class sets + dual_dagger + spear", (d.get("sets", {}) as Dictionary).size() == 6)
	var unmapped: Array = []
	for id in skills:
		if not (d.get("skills", {}) as Dictionary).has(id):
			unmapped.append(id)
	ctx.check("every build skill (%d) has a motion family (missing %s)" % [skills.size(), unmapped], skills.size() >= 50 and unmapped.is_empty())
	var release: Variant = d.get("release_s", {})
	for set_id in SETS:
		var lib := _library(set_id)
		ctx.check("%s clip set loads" % set_id, lib != null)
		if lib == null:
			continue
		var bad: Array = []
		var late: Array = []
		var neutral := 0
		for id in skills:
			var m := Motion.motion(str(id), set_id)
			var segs: Array = m.get("segs", [])
			if segs.is_empty():
				bad.append("%s: none" % id)
				continue
			if str(m["family"]) == "neutral":
				neutral += 1
			for seg in segs:
				var clip := str(seg[0])
				if not lib.has_clip(clip) or float(seg[1]) < -0.001 or float(seg[2]) > lib.length(clip) + 0.01 or float(seg[2]) <= float(seg[1]) or float(seg[3]) <= 0.0:
					bad.append("%s: %s" % [id, seg])
			var r := Motion.release_of(segs)
			if r < 0.05 or r > 0.15:
				late.append("%s %.3f" % [id, r])
			if Motion.length_of(segs) < 0.35:
				late.append("%s too short %.2f" % [id, Motion.length_of(segs)])
		ctx.check("%s: every skill maps to real clip segments (%s)" % [set_id, bad], bad.is_empty())
		ctx.check("%s: release 0.05-0.15 s after the cast event, whole motion >= 0.35 s (%s)" % [set_id, late], late.is_empty())
		ctx.check("%s: no skill falls back to the neutral cast (%d)" % [set_id, neutral], neutral == 0)
	ctx.check("release timing is in the data (%s)" % [release], release is Dictionary and float(release.get("melee", 0)) > 0.0)
	# starter skills of each card differ from each other (Boss: two skills of one card must not look the same)
	for set_id in STARTERS:
		var a := Motion.motion(STARTERS[set_id][0], set_id)
		var b := Motion.motion(STARTERS[set_id][1], set_id)
		ctx.check("%s starters %s / %s play different clips" % [set_id, STARTERS[set_id][0], STARTERS[set_id][1]],
			str(a["segs"][0][0]) != str(b["segs"][0][0]) or str(a["segs"][-1][0]) != str(b["segs"][-1][0]))
	ctx.check("an unknown skill still gets the set's neutral cast", Motion.motion("not_a_skill", "longbow")["family"] == "neutral"
		and not (Motion.motion("not_a_skill", "longbow")["segs"] as Array).is_empty())


func _weapon_sets(ctx) -> void:
	# the clip set follows the HELD weapon family (Boss 2026-12-10: a greatsword-look hero cast a bow skill standing still)
	ctx.check("a bow held on the greatsword card -> bow clips", Motion.set_for("longbow", "greatsword") == "longbow")
	ctx.check("a staff on the bow card -> magic clips", Motion.set_for("magic", "longbow") == "magic")
	ctx.check("blade -> sword & shield clips, dagger -> dual dagger clips", Motion.set_for("blade", "magic") == "sword_shield" and Motion.set_for("dagger", "magic") == "dual_dagger")
	ctx.check("spear -> spear clips", Motion.set_for("spear", "magic") == "spear")
	for pair in [["twin_flick", "thrust"], ["feint_step", "back"], ["venom_nick", "back"], ["long_thrust", "lance"], ["vaulting_spear", "back"]]:
		var set_id := "spear" if pair[0] in ["long_thrust", "vaulting_spear"] else "dual_dagger"
		ctx.check("%s plays the %s motion of %s" % [pair[0], pair[1], set_id], str(Motion.motion(pair[0], set_id)["family"]) == pair[1])
	ctx.check("hammer -> greatsword clips", Motion.set_for("hammer", "longbow") == "greatsword")
	ctx.check("no weapon (fists) -> the card's own set", Motion.set_for("fists", "magic") == "magic")
	ctx.check("a bow skill on a magic set (requires none / edge case) is still a motion",
		not (Motion.motion("scatter_fan", "magic")["segs"] as Array).is_empty())


func _triggered(ctx) -> void:
	var full: Array = Motion.motion("ember_bolt", "magic")["segs"]
	var quick := Motion.triggered(full)
	ctx.check("a triggered cast is shorter than the full one (%.2f < %.2f)" % [Motion.length_of(quick), Motion.length_of(full)],
		Motion.length_of(quick) < Motion.length_of(full) and Motion.length_of(quick) > 0.1)
	ctx.check("a triggered cast still releases", Motion.release_of(quick) > 0.0 and Motion.release_of(quick) < Motion.release_of(full))


## A Studio hero view: a build_cast event puts the model on the skill's clip (not the class idle) through the lock.
func _view_plays(ctx) -> void:
	for set_id in ["magic", "longbow"]:
		var view: Node3D = FighterView.new()
		view.model_path = "res://art/characters/studio05/split/body_%s.glb" % set_id
		view.looks = {"class": set_id}
		ctx.root.add_child(view)
		await ctx.process_frame
		if view._model == null:
			ctx.check("%s hero model loads" % set_id, false)
			view.queue_free()
			continue
		var fighter := Fighter.new()
		fighter.team = "player"
		fighter.stats = {"HP": 100.0}
		fighter.hp = 100.0
		fighter.style = "magic" if set_id == "magic" else "longbow"
		var body := SimBody.new()
		var skill := "frost_lance" if set_id == "magic" else "scatter_fan"
		var ok: bool = view.play_build_cast({"type": "build_cast", "player": 1, "skill": skill, "lock": 27, "triggered": false}, fighter.style)
		ctx.check("%s: play_build_cast accepts %s" % [set_id, skill], ok)
		var idle := str(Studio.class_data(set_id).get("states", {}).get("idle", ""))
		var on_clip := 0
		for i in 27:  # the lock window (27 ticks), one view frame per tick
			view._process(1.0 / 60.0)
			view.show_state(body, fighter, null)
			var over: Dictionary = view._model.build_motion()
			if not over.is_empty() and str(over["pose"]["clip"]) != idle and float(over["weight"]) > 0.0:
				on_clip += 1
		ctx.check("%s: the hero plays %s's clip through the lock (%d/27 frames)" % [set_id, skill, on_clip], on_clip >= 26)
		for i in 120:
			view._process(1.0 / 60.0)
			view.show_state(body, fighter, null)
		ctx.check("%s: the motion ends and hands back to the pose" % set_id, view._model.build_motion().is_empty() and view.build_cast().is_empty())
		# a triggered cast is upper body only
		view.play_build_cast({"type": "build_cast", "skill": skill, "lock": 0, "triggered": true}, fighter.style)
		view._process(1.0 / 60.0)
		view._process(1.0 / 60.0)
		view.show_state(body, fighter, null)
		var t: Dictionary = view._model.build_motion()
		ctx.check("%s: a triggered cast plays on the upper body (%s)" % [set_id, t.get("upper")], not t.is_empty() and bool(t["upper"]))
		ctx.check("legs are not upper-body bones", not Studio.is_upper_bone("mixamorig_LeftUpLeg") and Studio.is_upper_bone("mixamorig_RightForeArm"))
		view.queue_free()
	await ctx.process_frame


## A real build fight: every starter skill's build_cast carries what the client needs to play its motion, and its lock
## window is long enough for the release (the hero is still while the clip plays to the release frame).
func _live_cast(ctx) -> void:
	for cls in STARTERS:
		for skill in STARTERS[cls]:
			var r := BuildFight.skill_fight(cls, skill, [], 60 * 25)
			var casts: Array = r.get("casts", [])
			var manual := casts.filter(func(e): return not bool(e.get("triggered", false)))
			ctx.check("%s %s: cast in a real fight (%d)" % [cls, skill, manual.size()], not manual.is_empty())
			if manual.is_empty():
				continue
			var e: Dictionary = manual[0]
			var weapon := str(r["f"].sim.fighters[int(e["player"])].style)
			var set_id := Motion.set_for(weapon, cls)
			var segs: Array = Motion.motion(skill, set_id)["segs"]
			ctx.check("%s %s: held %s -> %s clips, released inside the lock (%.2f s < %.2f s)" % [cls, skill, weapon, set_id, Motion.release_of(segs), float(e["lock"]) / 60.0],
				set_id == cls and not segs.is_empty() and Motion.release_of(segs) < float(e["lock"]) / 60.0)
