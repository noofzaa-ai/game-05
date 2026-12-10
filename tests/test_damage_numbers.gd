extends RefCounted
## Damage numbers on our hits (Boss 2026-12-11 on staging e3cc09f32d3c: "when I hit, the damage NUMBERS don't show
## up now"). Root cause: the clean-fight filter (data/ui/fight_text.json numbers.big_hit_fraction, client/fight_text_rules.gd
## shows_number) hid every non-crit hit under 8% of the target's max HP; build fights (logic/build/live_fight.gd) deal
## many small hits (1-4 on a 17-22 HP mummy), so most of our hits showed nothing. Our direct blows now always show.
## Drives the real stage_view event handler (_handle_events) with real fight events: a squad room (the online path the
## web build plays) and hand-made basic / skill / crit events for the local hero and a squad mate.
const SQ := preload("res://tests/test_online_squads.gd")
const Map := preload("res://logic/map_loader.gd")
const Rules := preload("res://client/fight_text_rules.gd")


func run(ctx) -> void:
	_rules(ctx)
	await _room_fight(ctx)


func _rules(ctx) -> void:
	var r = Rules.new()
	ctx.check("damage numbers: our small blow shows (2 on a 22 HP mummy)", r.shows_number(2.0, 22.0, false, true))
	ctx.check("damage numbers: a 0-damage tick of ours shows nothing", not r.shows_number(0.0, 22.0, false, true))
	ctx.check("damage numbers: a small blow we take stays hidden (clean screen)", not r.shows_number(2.0, 291.0, false, false))
	ctx.check("damage numbers: a big blow we take still shows", r.shows_number(40.0, 291.0, false, false))
	ctx.check("damage numbers: crits always show", r.shows_number(1.0, 500.0, true, false))
	ctx.check("damage numbers: fight_text.json keeps ours_always on", bool(Rules.load_default().get("numbers", {}).get("ours_always", false)))


## A stage_view over a squad-room client (as test_online_squads _ghost_enemies), the session's events fed one tick at a time.
func _room_fight(ctx) -> void:
	var mgr = SQ.squad_manager()
	mgr.create("numbers-room", 77, SQ.players(1))
	var room = mgr.rooms["numbers-room"].room
	var c = SQ.client_for(mgr, room, 1)
	c.connected = true
	c.profile = preload("res://logic/profile.gd").from_dict(c.server_state.meta.profiles[1], mgr.rules, mgr.camp)
	var game_state: Node = ctx.root.get_node("GameState")
	game_state.ensure_profile()
	c._sim = c.make_sim(c.server_state, Map.load_by_id(str(room._map_id)))
	var stage := Node3D.new()
	ctx.root.add_child(stage)
	stage.set_script(preload("res://client/stage_view.gd"))  # (in the tree first: _ready, the full stage build, does not run)
	stage.set("_session", c); stage.set("_journey", c.journey); stage.set("_local_player_id", 1)
	stage.set("_combat_data", c._snapshot_combat); stage.set("_vfx", preload("res://client/vfx/vfx_library.gd").load_default())
	stage.set("_enemy_bars", preload("res://client/enemy_bars.gd").new().load_default()); stage.set("_map_id", str(room._map_id))
	var hud := CanvasLayer.new(); hud.set_script(preload("res://client/hud.gd")); stage.add_child(hud); stage.set("_hud", hud)
	var numbers = preload("res://client/combat_numbers.gd").new(); stage.add_child(numbers); stage.set("_combat_numbers", numbers)
	var fx = preload("res://client/effects.gd").new(); fx.library = stage.get("_vfx"); stage.add_child(fx); stage.set("_effects", fx)
	var build_vfx = preload("res://client/vfx/build_skill_vfx.gd").new(); build_vfx.effects = fx; build_vfx.bodies_of = func(): return c.bodies
	stage.add_child(build_vfx); stage.set("_build_vfx", build_vfx)
	var loot = preload("res://client/loot_popups.gd").new(); stage.add_child(loot); stage.set("_loot_popups", loot)
	stage.set("_fight_rules", Rules.new())  # the real rules (data/ui/fight_text.json), as _fight_overlay.rules
	var Wire := preload("res://logic/net_wire.gd")
	var seen := 0
	var ours := {"hit": 0, "build_hit": 0}
	var shown := {"hit": 0, "build_hit": 0}
	var wrong_values: Array = []
	for tick in 1500:
		room.tick(); SQ.view_into(c, room); c.apply_entities(c._sim, c.server_state)
		var fresh: Array = []
		for record in room.events:
			if int(record.sequence) > seen:
				seen = int(record.sequence)
				fresh.append(Wire.decode(Wire.encode(record.event)).get("value", record.event))  # through the wire codec
		stage.call("_update_remote_views")
		for e in fresh:  # one event at a time: which event made which number
			c._sim.events.clear(); c._sim.events.append(e)
			numbers._process(0.001)  # (older numbers age a little: the newest slot is the one with age 0)
			var before: int = numbers.sequence
			stage.call("_handle_events")
			var t := str(e.get("type", ""))
			if not t in ours or str(e.get("kind", "")) == "dot" or not c._sim.fighters.has(int(e.get("attacker", -1))):
				continue
			if c._sim.fighters[int(e.attacker)].team != "player" or float(e.damage) < 1.0 or not c._sim.bodies.has(int(e.target)):
				continue
			ours[t] += 1
			if numbers.sequence > before:
				shown[t] += 1
				var slot: Dictionary = _newest(numbers)
				var expected := str(int(e.damage))
				if str(slot.text) != expected or int(slot.kind) != (1 if bool(e.get("crit", false)) else 0):
					wrong_values.append([t, e.damage, slot.text, slot.kind])
	print("  damage numbers room fight: our blows %s, numbers shown %s" % [ours, shown])
	ctx.check("damage numbers: the room fight had our basic hits and build skill hits (%s)" % [ours], ours.hit >= 5 and ours.build_hit >= 5)
	ctx.check("damage numbers: every basic hit of ours shows its number online (%d / %d)" % [shown.hit, ours.hit], shown.hit == ours.hit)
	ctx.check("damage numbers: every build skill hit of ours shows its number online (%d / %d)" % [shown.build_hit, ours.build_hit], shown.build_hit == ours.build_hit)
	ctx.check("damage numbers: each number shows the event's damage and kind %s" % [wrong_values.slice(0, 4)], wrong_values.is_empty())
	# Hand-made events on a fresh 200 HP enemy: small basic / skill / crit by the local hero and by a squad mate.
	var enemy := -1
	for id in c._sim.fighters:
		if c._sim.fighters[id].team == "enemy" and c._sim.bodies.has(id):
			enemy = id; break
	if enemy < 0:
		ctx.check("damage numbers: an enemy to hit", false)
	else:
		c._sim.fighters[enemy].stats["HP"] = 200.0
		var mate := 2  # a squad mate (same team, not the local player)
		c._sim.add_player(mate, Vector3.ZERO); c._sim.fighters[mate].team = "player"
		var cases := [
			["local basic", {"type": "hit", "attacker": 1, "target": enemy, "damage": 3, "crit": false, "move": "greatsword_light_1", "power": 1.0, "pos": Vector3.ZERO, "dir": Vector2.RIGHT, "launched": false, "armored": false}, "3", 0],
			["local skill", {"type": "build_hit", "attacker": 1, "target": enemy, "damage": 4.0, "crit": false, "source": "wide_reap", "kind": "skill", "pos": Vector3.ZERO}, "4", 0],
			["local crit", {"type": "build_hit", "attacker": 1, "target": enemy, "damage": 7.0, "crit": true, "source": "wide_reap", "kind": "skill", "pos": Vector3.ZERO}, "7", 1],
			["mate basic", {"type": "hit", "attacker": mate, "target": enemy, "damage": 2, "crit": false, "move": "greatsword_light_1", "power": 1.0, "pos": Vector3.ZERO, "dir": Vector2.RIGHT, "launched": false, "armored": false}, "2", 0],
			["mate skill", {"type": "build_hit", "attacker": mate, "target": enemy, "damage": 1.0, "crit": false, "source": "stroke_flurry", "kind": "skill", "pos": Vector3.ZERO}, "1", 0],
			["mate crit", {"type": "hit", "attacker": mate, "target": enemy, "damage": 5, "crit": true, "move": "greatsword_light_1", "power": 1.0, "pos": Vector3.ZERO, "dir": Vector2.RIGHT, "launched": false, "armored": false}, "5", 1],
		]
		for case in cases:
			c._sim.events.clear(); c._sim.events.append(case[1])
			numbers._process(0.001)  # (older numbers age a little: the newest slot is the one with age 0)
			var before: int = numbers.sequence
			stage.call("_handle_events")
			var slot: Dictionary = _newest(numbers) if numbers.sequence > before else {}
			ctx.check("damage numbers: %s (%s on a 200 HP enemy) shows \"%s\" (got %s)" % [case[0], case[2], case[2], slot.get("text", "nothing")],
				numbers.sequence == before + 1 and str(slot.get("text", "")) == case[2] and int(slot.get("kind", -1)) == case[3])
		# kept clean: a small blow on us and a DoT tick still stay quiet
		var quiet := [
			{"type": "hit", "attacker": enemy, "target": 1, "damage": 2, "crit": false, "move": "goblin_jab", "power": 0.75, "pos": Vector3.ZERO, "dir": Vector2.LEFT, "launched": false, "armored": false},
			{"type": "build_hit", "attacker": 1, "target": enemy, "damage": 1.0, "crit": false, "source": "rune:open_wound", "kind": "dot", "pos": Vector3.ZERO},
		]
		for e in quiet:
			c._sim.events.clear(); c._sim.events.append(e)
			numbers._process(0.001)  # (older numbers age a little: the newest slot is the one with age 0)
			var before: int = numbers.sequence
			stage.call("_handle_events")
			ctx.check("damage numbers: %s stays quiet (clean fight screen)" % ("a small blow on us" if e.type == "hit" else "a DoT tick"), numbers.sequence == before)
	stage.queue_free()
	await ctx.process_frame


## The slot the last show_amount filled (the youngest).
static func _newest(numbers) -> Dictionary:
	var best: Dictionary = {}
	for slot in numbers.slots:
		if float(slot.age) < float(numbers.LIFE) and (best.is_empty() or float(slot.age) < float(best.age)):
			best = slot
	return best
