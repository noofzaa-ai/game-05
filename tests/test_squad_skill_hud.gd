extends RefCounted
## The per-card fight HUD (Boss 2026-12-09, client/squad_panel.gd + client/squad_skill_orbit.gd): one unit per squad
## card built around its circle, one small skill frame per equipped build skill, the cooldown fraction and seconds from
## Fighter.skill_view["build"], ready / cooling / charging / locked states, the "just used" ring when a skill fires,
## no frames without a build view (online rooms), and the units' layout at 1280x720 and the 844x390 phone. Also a real
## build fight: the frames follow the live skill_view of each card.

const Fighter := preload("res://logic/fighter.gd")
const CardTokens := preload("res://client/card_tokens.gd")
const SquadPanel := preload("res://client/squad_panel.gd")
const Orbit := preload("res://client/squad_skill_orbit.gd")


func run(ctx) -> void:
	_rules(ctx)
	_emblems(ctx)
	await _panel(ctx)
	await _layout(ctx, Vector2i(1280, 720), Vector2(1280, 720))
	await _layout(ctx, Vector2i(844, 390), Vector2(1558, 720))
	await _live(ctx)


static func _fighter(slots: Array) -> Fighter:
	var f := Fighter.new()
	f.team = "player"
	f.stats = {"HP": 100.0, "STAMINA": 100.0}
	f.hp = 100.0
	f.energy = 100.0
	if not slots.is_empty():
		f.skill_view["build"] = {"slots": slots, "res": {}}
	return f


static func _slot(skill: String, left: float, trigger: bool = false, energy: float = 0.0) -> Dictionary:
	return {"skill": skill, "left": left, "trigger": trigger, "energy": energy}


func _rules(ctx) -> void:
	ctx.check("cooldown fraction: ready is 0", Orbit.fraction(0.0, 4.0) == 0.0)
	ctx.check("cooldown fraction: 3 of 4 s left is 0.75", is_equal_approx(Orbit.fraction(3.0, 4.0), 0.75))
	ctx.check("cooldown fraction: never above 1 and safe without a total", Orbit.fraction(9.0, 4.0) == 1.0 and Orbit.fraction(2.0, 0.0) == 0.0)
	ctx.check("state: no cooldown = ready", Orbit.state_of(_slot("a", 0.0), true) == "ready")
	ctx.check("state: cooldown left = cooling", Orbit.state_of(_slot("a", 2.5), true) == "cooling")
	ctx.check("state: a trigger skill under full energy = charging, full = ready",
		Orbit.state_of(_slot("a", 0.0, true, 0.4), true) == "charging" and Orbit.state_of(_slot("a", 0.0, true, 1.0), true) == "ready")
	ctx.check("state: a fallen card's skills are locked", Orbit.state_of(_slot("a", 0.0), false) == "locked")
	ctx.check("seconds: whole seconds rounded up, none under 1 s", Orbit.seconds_text(2.3) == "3" and Orbit.seconds_text(1.0) == "1" and Orbit.seconds_text(0.6) == "")
	var c := Orbit.centers(4, Vector2(100, 100), 50.0, 37.0)
	var m := Orbit.centers(4, Vector2(100, 100), 50.0, 37.0, true)
	var steps_ok := true
	for i in 3:
		steps_ok = steps_ok and c[i + 1].distance_to(c[i]) >= 34.0 and c[i + 1].x > c[i].x
	ctx.check("4 frames run outward on a flat arc above the circle, never overlapping", c.size() == 4 and steps_ok and c.all(func(p): return p.y < 100.0 - 25.0))
	ctx.check("the mirrored arc runs the other way", m.size() == 4 and range(4).all(func(i): return is_equal_approx(m[i].x - 100.0, 100.0 - c[i].x) and is_equal_approx(m[i].y, c[i].y)))
	ctx.check("every build skill has an icon (art/ui/build_icons/skills)", ["wide_reap", "clean_stroke", "ember_bolt", "frost_lance", "tracer_shot", "scatter_fan", "rending_cut"].all(func(s): return Orbit.icon_of(s) != null))
	ctx.check("frames are >= 26 real px on the 844x390 phone", CardTokens.SQUAD_SKILL_FRAME * CardTokens.SQUAD_UNIT_K_MAX * 390.0 / 720.0 >= CardTokens.SQUAD_SKILL_MIN_PX)


## Card emblems (Boss 2026-12-09, Set B): by card id, never a weapon; class ids map to their card.
func _emblems(ctx) -> void:
	var HubLook = preload("res://client/hub_look.gd")
	var pairs := {"greatsword": "gravestroke", "magic": "inkwright", "sword_shield": "vowkeeper", "longbow": "swiftquill"}
	for cls in pairs:
		var card: String = pairs[cls]
		ctx.check("emblem: %s -> %s" % [cls, card], HubLook.card_of(cls) == card and HubLook.card_of(card) == card)
		var t: Texture2D = HubLook.class_emblem(cls)
		var m: Texture2D = HubLook.card_mark(card)
		ctx.check("emblem: %s has its medallion and mark art" % card, t != null and m != null
			and t.resource_path == CardTokens.CARD_EMBLEM_DIR + card + ".png" and m.resource_path == CardTokens.CARD_EMBLEM_DIR + card + "_mark.png")
		ctx.check("emblem: %s art is small (<= 256 px, alpha)" % card, t != null and t.get_width() <= 256 and t.get_image().detect_alpha() != Image.ALPHA_NONE)
	ctx.check("emblem: an unknown card has none", HubLook.class_emblem("nope") == null)


func _panel(ctx) -> void:
	var panel = SquadPanel.new()
	ctx.root.add_child(panel)
	await ctx.process_frame
	panel.classes = {1: "greatsword", 2: "magic"}
	var a := _fighter([_slot("wide_reap", 0.0), _slot("clean_stroke", 4.0), _slot("crater_drop", 0.0, true, 0.3)])
	var b := _fighter([_slot("ember_bolt", 0.0), _slot("frost_lance", 0.0)])
	var fighters := {1: a, 2: b}
	panel.update_from(fighters, 1, {"rules": {}})
	var oa = panel.orbit_of(1)
	var ob = panel.orbit_of(2)
	ctx.check("one unit per card (2 cards, 2 units)", panel._cards.size() == 2 and oa != null and ob != null)
	ctx.check("slot count = equipped skills (3 and 2)", oa.slots.size() == 3 and ob.slots.size() == 2)
	ctx.check("slots keep the skill_view order", oa.slots.map(func(s): return s["skill"]) == ["wide_reap", "clean_stroke", "crater_drop"])
	ctx.check("frames carry their skill icons", oa.slots.all(func(s): return s["tex"] != null))
	ctx.check("a skill first seen mid-cooldown starts at a full wipe", is_equal_approx(Orbit.fraction(oa.slots[1]["left"], oa.slots[1]["total"]), 1.0))
	a.skill_view["build"]["slots"][1]["left"] = 1.0
	a.skill_view["build"]["slots"][2]["energy"] = 1.0  # the trigger skill is full (it fires at the next action)
	panel.update_from(fighters, 1, {"rules": {}})
	ctx.check("cooldown fraction comes from skill_view (1 of 4 s = 0.25)", is_equal_approx(Orbit.fraction(oa.slots[1]["left"], oa.slots[1]["total"]), 0.25))
	ctx.check("ready / cooling / full trigger read from the view", Orbit.state_of(oa.slots[0], true) == "ready" and Orbit.state_of(oa.slots[1], true) == "cooling" and Orbit.state_of(oa.slots[2], true) == "ready")
	ctx.check("no used ring before a cast", oa.used_left(0) == 0.0)
	a.skill_view["build"]["slots"][0]["left"] = 7.0  # wide_reap fired: its cooldown jumped up
	a.skill_view["build"]["slots"][2]["energy"] = 0.05  # the trigger skill fired: its energy dropped
	panel.update_from(fighters, 1, {"rules": {}})
	ctx.check("a cooldown that jumps up shows the used ring", oa.used_left(0) > 0.0)
	ctx.check("trigger energy that drops shows the used ring", oa.used_left(2) > 0.0)
	ctx.check("a cooling skill ticking down shows no used ring", oa.used_left(1) == 0.0)
	ctx.check("the new cast restarts the wipe at full (7 of 7 s)", is_equal_approx(Orbit.fraction(oa.slots[0]["left"], oa.slots[0]["total"]), 1.0))
	for i in 40:
		await ctx.process_frame
	ctx.check("the used ring fades out", oa.used_left(0) < CardTokens.SQUAD_SKILL_USED_S)
	b.hp = 0.0
	b.state = Fighter.State.DEAD
	panel.update_from(fighters, 1, {"rules": {}})
	ctx.check("a fallen card's frames are locked", not ob.alive and Orbit.state_of(ob.slots[0], ob.alive) == "locked")
	a.skill_view["build"]["slots"] = [_slot("wide_reap", 0.0)]
	panel.update_from(fighters, 1, {"rules": {}})
	ctx.check("a new skill list rebuilds the frames (1 skill)", oa.slots.size() == 1)
	a.skill_view.erase("build")
	panel.update_from(fighters, 1, {"rules": {}})
	ctx.check("no build view (online room / legacy fight): no frames, nothing breaks", oa.slots.is_empty())
	panel.queue_free()
	await ctx.process_frame


func _layout(ctx, window: Vector2i, logical: Vector2) -> void:
	var holder := SubViewport.new()
	holder.size = window
	holder.size_2d_override = Vector2i(logical)
	holder.size_2d_override_stretch = true
	holder.disable_3d = true
	ctx.root.add_child(holder)
	var panel = SquadPanel.new()
	holder.add_child(panel)
	await ctx.process_frame
	panel.classes = {1: "greatsword", 2: "magic"}
	var four := [_slot("wide_reap", 0.0), _slot("clean_stroke", 2.0), _slot("crater_drop", 0.0, true, 0.5), _slot("rising_stroke", 5.0)]
	panel.update_from({1: _fighter(four), 2: _fighter(four.duplicate(true))}, 1, {"rules": {}})
	panel._place()
	await ctx.process_frame
	var tag := "%dx%d" % [window.x, window.y]
	var screen := Rect2(Vector2.ZERO, logical)
	var u1: Rect2 = panel.unit_rect(1)
	var u2: Rect2 = panel.unit_rect(2)
	ctx.check("%s: both units on screen" % tag, screen.encloses(u1) and screen.encloses(u2))
	ctx.check("%s: the units do not overlap" % tag, not u1.intersects(u2))
	# Boss 2026-12-09 v2: centred mirrored pair [ plate (emblem) ][ (emblem) plate ], the emblems side by side.
	var e1: Rect2 = (panel._cards[1]["emblem"] as Control).get_global_rect()
	var e2: Rect2 = (panel._cards[2]["emblem"] as Control).get_global_rect()
	var p1: Rect2 = panel.card_rect(1)
	var p2: Rect2 = panel.card_rect(2)
	ctx.check("%s: the two emblems sit side by side at the centre" % tag, e1.end.x <= logical.x * 0.5 + 0.5 and e2.position.x >= logical.x * 0.5 - 0.5
		and e2.position.x - e1.end.x <= CardTokens.SQUAD_UNIT_GAP + 1.0 and absf(e1.get_center().y - e2.get_center().y) < 0.5)
	ctx.check("%s: left bars extend left, right bars extend right" % tag, p1.end.x <= e1.position.x and p2.position.x >= e2.end.x)
	var labels: Array = panel.find_children("*", "Label", true, false).filter(func(l): return (l as Label).is_visible_in_tree() and not (l as Label).text.is_empty())
	ctx.check("%s: no card names in the fight HUD (only the HP numbers)" % tag, labels.all(func(l): return (l as Label).text.contains("/")))
	var sta_fill = panel._cards[1]["sta_fill"]
	ctx.check("%s: the stamina bar is a thin ink-brush stroke" % tag, sta_fill is TextureRect and (sta_fill as TextureRect).texture == preload("res://client/ink_popups.gd").tex(CardTokens.SQUAD_HP_BRUSH)
		and (panel._cards[1]["sta_back"] as Control).size.y < (panel._cards[1]["hp_back"] as Control).size.y)
	var sta_px: float = (panel._cards[1]["sta_back"] as Control).size.y * float(window.y) / logical.y
	ctx.check("%s: the stamina stroke is >= 3.5 real px (%.1f)" % [tag, sta_px], sta_px >= 3.5)
	ctx.check("%s: the pair is centred" % tag, absf((u1.position.x + u2.end.x) * 0.5 - logical.x * 0.5) < 1.0)
	var o2 = panel.orbit_of(2)
	var f1: Array = Orbit.centers(4, panel.orbit_of(1).center, panel.orbit_of(1).orbit, panel.orbit_of(1).frame + CardTokens.SQUAD_SKILL_SPACING * panel.orbit_of(1).k, true)
	var f2: Array = Orbit.centers(4, o2.center, o2.orbit, o2.frame + CardTokens.SQUAD_SKILL_SPACING * o2.k, false)
	var gap_ok: bool = (u1.position.x + f1[0].x + panel.orbit_of(1).frame * 0.5) < (u2.position.x + f2[0].x - o2.frame * 0.5)
	ctx.check("%s: the two units' skill frames do not collide between the emblems" % tag, gap_ok)
	# Phone units are scaled up (frames >= 26 real px), so they reach a little higher.
	var band := 0.8 if window.y >= CardTokens.SQUAD_UNIT_COMPACT_H else 0.74
	ctx.check("%s: units stay in the bottom %d%% (tops %.0f / %.0f)" % [tag, roundi((1.0 - band) * 100.0), u1.position.y, u2.position.y], u1.position.y >= logical.y * band and u2.position.y >= logical.y * band)
	var real := float(window.y) / logical.y
	var frame: float = panel.orbit_of(1).frame * real
	ctx.check("%s: a skill frame is >= %d real px (%.1f)" % [tag, int(CardTokens.SQUAD_SKILL_MIN_PX), frame], frame >= CardTokens.SQUAD_SKILL_MIN_PX - 0.5)
	var o = panel.orbit_of(1)
	var pts: Array = Orbit.centers(4, o.center, o.orbit, o.frame + CardTokens.SQUAD_SKILL_SPACING * o.k, o.flip)
	var plate: Rect2 = panel.card_rect(1)
	var clear := true
	for p in pts:
		var r := Rect2(u1.position + p - Vector2(o.frame, o.frame) * 0.5, Vector2(o.frame, o.frame))
		clear = clear and u1.grow(1.0).encloses(r) and not r.intersects(plate.grow(-2.0))
	ctx.check("%s: the 4 frames stay inside the unit and off the bars" % tag, clear)
	var emblem_ok := true
	for i in 2:
		var tex = (panel._cards[i + 1]["emblem"] as TextureRect).texture
		emblem_ok = emblem_ok and tex != null and tex.resource_path.begins_with(CardTokens.CARD_EMBLEM_DIR)
	ctx.check("%s: the circles show the card emblems (no weapon)" % tag, emblem_ok)
	ctx.check("%s: the HP bar is the monsters' ink brush (body + brush fill)" % tag, panel._cards[1].has("hp_body") and (panel._cards[1]["hp_fill"] is TextureRect)
		and (panel._cards[1]["hp_fill"] as TextureRect).texture == preload("res://client/ink_popups.gd").tex(CardTokens.SQUAD_HP_BRUSH))
	panel.queue_free()
	holder.queue_free()
	await ctx.process_frame


## A real build fight (two cards, logic/build/live_fight.gd): the frames match each card's live skill_view.
func _live(ctx) -> void:
	var T = preload("res://tests/test_build_fight.gd")
	var f: Dictionary = T.fight("greatsword", {"nodes": [], "skills": [{"id": "wide_reap", "runes": []}, {"id": "clean_stroke", "runes": []}]}, 10)
	if f.is_empty():
		ctx.check("live fight starts", false)
		return
	var sim = f.sim
	var panel = SquadPanel.new()
	ctx.root.add_child(panel)
	await ctx.process_frame
	panel.classes = {1: "greatsword"}
	var mem = preload("res://logic/auto_pilot.gd").new_memory(1)
	var saw_cooling := false
	var saw_used := false
	var matched := true
	for tick in 60 * 12:
		sim.set_input(1, preload("res://logic/sim_input.gd").decode(preload("res://logic/auto_pilot.gd").decide(sim, sim.combat, 1, mem, sim.tick_count).encode()))
		sim.tick()
		panel.update_from(sim.fighters, 1, {"rules": {}})
		var o = panel.orbit_of(1)
		var view: Array = SquadPanel.skill_slots(sim.fighters[1])
		matched = matched and o.slots.size() == view.size()
		for i in mini(o.slots.size(), view.size()):
			matched = matched and is_equal_approx(float(o.slots[i]["left"]), float(view[i]["left"]))
			if Orbit.state_of(o.slots[i], true) == "cooling":
				saw_cooling = true
			if o.used_left(i) > 0.0:
				saw_used = true
	var o = panel.orbit_of(1)
	ctx.check("live fight: the card shows its 2 equipped skills", o.slots.size() == 2 and o.slots.map(func(s): return s["skill"]) == ["wide_reap", "clean_stroke"])
	ctx.check("live fight: every tick the frames follow skill_view", matched)
	ctx.check("live fight: a skill was seen cooling down", saw_cooling)
	ctx.check("live fight: a cast showed the used ring", saw_used)
	panel.queue_free()
	await ctx.process_frame
