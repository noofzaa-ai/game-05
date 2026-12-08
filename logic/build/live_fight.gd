extends "res://logic/build/sim/sim_fight.gd"
## The build system in a REAL fight (build-system step 2, Boss 2026-12-08). One LiveFight per GameSim (logic/game_sim.gd
## `build`): every player card with a build (its saved build, or the data starter build) is a lab "hero" and every
## living monster a lab "enemy", so the 50 skills, the 61 runes, the 35 hooks, trigger Energy and the generic pilot all run
## through the SAME rules code as the Build Lab (logic/build/sim/sim_fight.gd), on the game's real positions, bodies,
## HP and waves. What differs from the lab, and lives here:
##   - The world is the GameSim: before each step the hero/enemy dictionaries are re-read from the real Fighter/SimBody
##     (position, HP, alive); after it, positions the rules moved (dash, leap, pull, knockback) go back to the bodies.
##   - Damage: _deal() removes HP from the real monster (shield-free), raises a "build_hit" event (damage numbers, crit,
##     skill / rune label for the client) and a "killed" event (loot, waves, corpse clearing unchanged).
##   - Monsters hit heroes through the game's own moves (logic/combat.gd): monster_hit() turns a landed monster move into
##     a damage v2 hit (monster attack set vs the hero's DEF/MDEF) and feeds the hero side of the hooks (hurt, shields,
##     block, stance counters, Last Seal ...).
##   - Basic attacks: the game's weapon moves (light/heavy, projectiles) land as usual; basic_hit() turns each landed
##     basic into a damage v2 basic strike (_strike_roll/_strike_land), so tree procs on basic hits still run.
##   - Movement and targets: the hero walks with the auto-pilot through the game's movement; skill range checks and
##     targets use the real distances (metres).
##   - Time: 60 sim ticks per second; the lab step runs every TICK_EVERY sim ticks (10 Hz, the lab's rate), so the rules
##     keep their 0.1 s timing. No wall clock; every draw comes from the GameSim RNG (the caller passes it).
##   - State: everything lives in plain dictionaries (`heroes`, `enemies`, `scheduled`, counters), so the GameSim
##     checkpoint saves it (to_state / from_state) and a restore continues exactly.
## Pure rules: no nodes, no client, no GameState.

const CardBuild := preload("res://logic/build/card_build.gd")
const Bridge := preload("res://logic/build/stat_bridge.gd")
const SimContent := preload("res://logic/build/sim/sim_content.gd")
const Fighter := preload("res://logic/fighter.gd")

const TICK_EVERY := 6  ## sim ticks per lab step (60 Hz / 6 = the lab's 10 Hz)
const SAVED_FIGHT := ["t", "tick", "wave", "wave_start_t", "wave_clear_t", "cast_seq", "scheduled", "produced", "consumed",
	"links", "triggers", "energy_gain_log", "dmg", "casts", "wave_times", "trigger_log"]
const SAVED_HERO_SKIP := ["mods", "procs", "flags", "kit", "card", "weapon", "focus", "ranged"]

var sim  ## logic/game_sim.gd (not saved: the owner)
var hero_ids: Array = []  ## hero index -> fighter id
var enemy_index: Dictionary = {}  ## fighter id -> enemy index (enemies are never removed while the fight runs)
var specs: Dictionary = {}  ## fighter id -> {class, level, weapon, build}: what compiled each hero (saved; recompiled on restore)
var out_events: Array = []  ## events of this step for the GameSim (cleared by the GameSim each tick)


static func content_default():
	return SimContent.load_default()


func _init() -> void:
	C = SimContent.load_default()
	R = C.rules
	drules = C.data.damage_rules()
	dt = float(TICK_EVERY) / 60.0
	scenario = {"density": "normal", "kind": "wave"}


## Adds fighter `id` as a hero with the build `b` (CardBuild shape) of class card `class_id` at card `level` holding
## weapon family `weapon`; `gear` = the fighter's current old-model stats (logic/stats.gd totals), turned into the v2
## sheet by logic/build/stat_bridge.gd. Returns "" or why it was refused (the card then fights with basics only).
func add_hero(id: int, class_id: String, level: int, weapon: String, b: Dictionary, gear: Dictionary) -> String:
	var spec := CardBuild.spec(b, class_id, level, weapon)
	var sheet: Dictionary = C.compile_hero(spec, 0)
	if not bool(sheet.get("ok", false)):
		return "build does not compile: %s" % [sheet.get("errors", [])]
	sheet["sheet"] = Bridge.hero_sheet(gear, C.data.cards.get(str(sheet["card"]), {}), weapon)
	var at := hero_ids.find(id)
	var h := _make_hero(at if at >= 0 else hero_ids.size(), sheet)
	h["fid"] = id
	if at >= 0:
		heroes[at] = h
	else:
		hero_ids.append(id)
		heroes.append(h)
	h["max_hp"] = Mods.apply(float(gear.get("HP", h["max_hp"])), h["mods"], "max_hp")
	h["hp"] = h["max_hp"]
	specs[id] = {"class": class_id, "level": level, "weapon": weapon, "build": b.duplicate(true), "gear": gear.duplicate()}
	_sync_in()
	return ""


## The fighter's gear stats changed (wear, a rest-point swap, a class passive): its v2 sheet follows (cached hit
## expectations dropped). Mods from the tree / runes stay.
func refresh_gear(id: int, gear: Dictionary) -> void:
	var h = hero_of(id)
	if h == null:
		return
	var sheet := Bridge.hero_sheet(gear, {}, str(h["weapon"]))
	if sheet == h["sheet"]:
		return
	h["sheet"] = sheet
	for stat in ["atk", "matk", "pen", "crit_rate", "crit_damage", "status_chance"]:
		h["atk"][stat] = float(sheet.get(stat, 0.0))
	var mods: Array = (h["atk"]["mods"] as Array).filter(func(m): return not bool(m.get("_gear", false)))
	if float(sheet.get("element_pen", 0.0)) > 0.0:
		for el in ["fire", "frost", "storm", "blight"]:
			mods.append({"stat": "element_pen", "kind": "add", "value": float(sheet["element_pen"]), "type": el, "_gear": true})
	h["atk"]["mods"] = mods
	cache = {}
	hero_def_cache = {}


## The real fighter's max HP with the build's max_hp mods (tree nodes, Weight) on top of the gear HP `gear_hp`.
func max_hp_of(id: int, gear_hp: float) -> float:
	var h = hero_of(id)
	return gear_hp if h == null else Mods.apply(gear_hp, h["mods"], "max_hp")


func has_hero(id: int) -> bool:
	return hero_ids.has(id)


func hero_of(id: int):
	var at := hero_ids.find(id)
	return heroes[at] if at >= 0 else null


## The hero's 4 slot skill ids (the build order; "" = empty slot).
func slot_skills(id: int) -> Array:
	var h = hero_of(id)
	var out: Array = []
	if h != null:
		for k in h["skills"]:
			out.append(str(k["id"]))
	return out


# ------------------------------------------------------------------------------------------------ world sync
## Real world -> lab dictionaries: hero/enemy positions, HP and alive flags; new monsters join, removed ones die.
func _sync_in() -> void:
	for h in heroes:
		var f = sim.fighters.get(int(h["fid"]))
		if f == null or not f.is_alive():
			h["alive"] = false
			continue
		h["alive"] = true
		h["pos"] = _flat(sim.bodies[int(h["fid"])].position)
		h["hp"] = f.hp
		h["max_hp"] = f.max_hp()
		h["shield"] = f.shield
	var ids: Array = sim.fighters.keys()
	ids.sort()
	for id in ids:
		var f = sim.fighters[id]
		if f.team != "enemy":
			continue
		if not enemy_index.has(id):
			if not f.is_alive():
				continue
			_add_enemy(id, f)
		var e: Dictionary = enemies[int(enemy_index[id])]
		e["alive"] = f.is_alive()
		e["pos"] = _flat(sim.bodies[id].position)
		e["hp"] = f.hp
		e["max_hp"] = f.max_hp()
	for id in enemy_index:
		if not sim.fighters.has(id):
			enemies[int(enemy_index[id])]["alive"] = false


func _add_enemy(id: int, f) -> void:
	var mid := Bridge.monster_id(C.monsters, str(f.enemy_type))
	var prof := Bridge.monster_profile(C.monsters, mid, C.data.types)
	var mon: Dictionary = C.monsters["monsters"].get(mid, {"rank": "normal"})
	var rank := str(mon.get("rank", "normal"))
	var e := {"i": enemies.size(), "fid": id, "id": mid, "rank": rank, "prof": prof, "atkb": Tables.monster_attack(C.monsters, mid) if C.monsters["monsters"].has(mid) else {},
		"role": "melee", "magic": false, "hp": f.hp, "max_hp": f.max_hp(), "alive": true, "pos": _flat(sim.bodies[id].position), "st": {},
		"taunt_by": -1, "taunt_until": -1.0, "attack_t": 0.0, "heavy_t": -1.0, "windup": {}, "chills": [], "ctrl_immune": -1.0, "stun": -1.0,
		"moving": false, "boss": rank == "boss", "elite": rank == "elite", "first_hit_by": {}, "atk": 0.0, "target": -1, "hits_by": {}}
	enemy_index[id] = enemies.size()
	enemies.append(e)


## Lab dictionaries -> real world: positions the rules moved (skill moves, pulls, knockback) and taunts.
func _sync_out(before: Dictionary) -> void:
	for h in heroes:
		var id := int(h["fid"])
		if h["alive"] and sim.bodies.has(id) and before.has("h%d" % id) and (h["pos"] as Vector2).distance_to(before["h%d" % id]) > 0.001:
			_move_body(id, h["pos"])
	for e in enemies:
		var id := int(e["fid"])
		if e["alive"] and sim.bodies.has(id) and before.has(id) and (e["pos"] as Vector2).distance_to(before[id]) > 0.001:
			_move_body(id, e["pos"])
		if e["alive"] and int(e["taunt_by"]) >= 0 and float(e["taunt_until"]) > t:
			var hero_fid := int(heroes[int(e["taunt_by"])]["fid"])
			sim.taunt_enemy(id, hero_fid, int((float(e["taunt_until"]) - t) * 60.0))


func _move_body(id: int, p: Vector2) -> void:
	var body = sim.bodies[id]
	var next := Vector3(clampf(p.x, -sim.world.half_width, sim.world.half_width), body.position.y, clampf(p.y, -sim.world.half_depth, sim.world.half_depth))
	var box := AABB(Vector3(next.x - 0.4, next.y + 0.05, next.z - 0.4), Vector3(0.8, body.height - 0.1, 0.8))
	for solid in sim.world.solids:
		if box.intersects(solid):
			return  # blocked by a wall: stays where it is (the effect still landed)
	body.position = next


static func _flat(v: Vector3) -> Vector2:
	return Vector2(v.x, v.z)


# ------------------------------------------------------------------------------------------------ the step
## One GameSim tick. Every TICK_EVERY ticks: hero upkeep (cooldowns, triggers, procs), the pilot's casts for the heroes
## whose auto-pilot pressed a slot (`pressed`: fighter id -> slot), zones, traps, scheduled hits, DoTs, waves.
## Returns the events to append to GameSim.events.
func step(pressed: Dictionary) -> Array:
	out_events = []
	if heroes.is_empty() or sim.tick_count % TICK_EVERY != 0:
		return out_events
	_sync_in()
	var before := {}
	for h in heroes:
		before["h%d" % int(h["fid"])] = h["pos"]
	for e in enemies:
		before[int(e["fid"])] = e["pos"]
	var living := enemies.filter(func(e): return e["alive"]).size()
	if wave < 0 and living > 0:
		wave = 0
		wave_start_t = t
		_heroes_wave_start()
	elif wave >= 0 and living > 0 and wave_clear_t >= 0.0:
		wave += 1
		wave_clear_t = -1.0
		wave_start_t = t
		_heroes_wave_start()
	_run_scheduled()
	for h in heroes:
		if not h["alive"]:
			continue
		var moved: float = (h["pos"] as Vector2).distance_to(h.get("last_pos", h["pos"]))
		h["last_pos"] = h["pos"]
		_hero_upkeep(h)
		_track_move(h, moved)
		if float(h["lock"]) > 0.0:
			continue
		var fid := int(h["fid"])
		var f = sim.fighters[fid]
		if pressed.has(fid) and not f.incapacitated:
			_pick_target(h)
			var slot := int(pressed[fid])
			var e = _enemy(h["target"])
			if slot >= 0 and slot < (h["skills"] as Array).size() and e != null:
				var k: Dictionary = h["skills"][slot]
				if ready(h, k):
					_cast(h, k, false, {})
	# the generic pilot's pick for the next step (sim state: its hold timers advance here once per step, never in the
	# auto-pilot, so a replay of the same inputs keeps the same state); logic/auto_pilot.gd reads it via pilot_slot()
	for h in heroes:
		h["pick"] = -1
		if h["alive"] and float(h["lock"]) <= 0.0:
			_pick_target(h)
			var pe = _enemy(h["target"])
			if pe != null:
				var pk = _pilot(h, pe)
				if pk != null:
					h["pick"] = (h["skills"] as Array).find(pk)
	_zones_tick()
	_dots_tick()
	for e in enemies:
		if e["alive"]:
			_tick_enemy_timers(e)
	if wave >= 0 and wave_clear_t < 0.0 and enemies.all(func(x): return not x["alive"]):
		wave_clear_t = t
		wave_times.append(t - wave_start_t)
		_heroes_wave_end()
	_sync_out(before)
	_publish()
	tick += 1
	t = float(tick) * dt
	return out_events


## The game's own monster brain moves and attacks; the lab only keeps the state timers (stun ends, freeze).
func _tick_enemy_timers(e: Dictionary) -> void:
	var f = sim.fighters.get(int(e["fid"]))
	if f == null:
		return
	var frozen := _has_state(e, "freeze", false) or float(e["stun"]) > t
	if frozen and not f.incapacitated:
		f.hitstop = maxi(f.hitstop, TICK_EVERY)  # held in place for this lab step (the game shows no extra effect)


func ready(h: Dictionary, k: Dictionary) -> bool:
	if not k["manual"]:
		return false
	if int(k["charges_max"]) > 1:
		return int(k["charges"]) > 0
	return float(k["cd_left"]) <= 0.0


## The generic pilot's pick for fighter `id` (a slot, -1 = none), chosen at the last build step on the real positions;
## logic/auto_pilot.gd presses it and step() casts it when still ready (the authority re-checks).
func pilot_slot(id: int) -> int:
	var h = hero_of(id)
	if h == null or not h["alive"] or float(h["lock"]) > 0.0:
		return -1
	return int(h.get("pick", -1))


## The current target of hero `id` (a fighter id, -1 = none).
func target_of(id: int) -> int:
	var h = hero_of(id)
	if h == null:
		return -1
	var e = _enemy(h["target"])
	return -1 if e == null else int(e["fid"])


## Seconds the hero is locked in a cast (the auto-pilot stands still meanwhile).
func locked(id: int) -> bool:
	var h = hero_of(id)
	return h != null and float(h["lock"]) > 0.0


# ------------------------------------------------------------------------------------------------ overrides
func _deal(h: Dictionary, en: Dictionary, amount: float, label: String, crit: bool = false) -> void:
	var id := int(en["fid"])
	var f = sim.fighters.get(id)
	if f == null or not f.is_alive():
		en["alive"] = false
		return
	var dealt := roundf(amount)
	f.hp = maxf(0.0, f.hp - dealt)
	en["hp"] = f.hp
	var hero_fid := int(h["fid"])
	var parts: PackedStringArray = label.split(":", true, 1)
	var kind := parts[0] if parts.size() > 1 else "skill"
	var source := parts[1] if parts.size() > 1 else label
	if label == "basic":
		kind = "basic"
	out_events.append({"type": "build_hit", "attacker": hero_fid, "target": id, "damage": dealt, "crit": crit, "source": source, "kind": kind,
		"pos": sim.bodies[id].position})
	if f.hp <= 0.0:
		en["alive"] = false
		f.state = Fighter.State.DEAD
		f.state_ticks = 0
		f.move_id = ""
		f.launched = false
		out_events.append({"type": "killed", "target": id, "by": hero_fid})


func _cast(h: Dictionary, k: Dictionary, triggered: bool, opts: Dictionary) -> void:
	var e = _enemy(h["target"])
	if e == null:
		e = _nearest_enemy(h["pos"])
	var shape: Dictionary = k["shape"]
	var aim: Vector2 = (e["pos"] as Vector2) if e != null else (h["pos"] as Vector2) + Vector2.RIGHT
	var from: Vector2 = h["pos"]
	var runes: Array = []
	for r in k["runes"]:
		runes.append(str(r["id"]))
	super._cast(h, k, triggered, opts)
	var lock_ticks := int(round(float(h["lock"]) * 60.0)) if not triggered else 0
	var fid := int(h["fid"])
	var fighter = sim.fighters.get(fid)
	if fighter != null and aim.distance_to(from) > 0.01:
		var d := aim - from
		fighter.direction = Vector2i(signi(roundi(d.x / d.length() * 1.4)), signi(roundi(d.y / d.length() * 1.4)))
		if fighter.direction == Vector2i.ZERO:
			fighter.direction = Vector2i(1, 0)
	out_events.append({"type": "build_cast", "player": fid, "skill": str(k["id"]), "runes": runes, "triggered": triggered,
		"shape": str(shape.get("kind", "single")), "from": Vector3(from.x, 0.0, from.y), "to": Vector3(h["pos"].x, 0.0, h["pos"].y),
		"aim": Vector3(aim.x, 0.0, aim.y), "target": int(e["fid"]) if e != null else -1, "radius": _radius(h, k), "lock": lock_ticks,
		"count": int(shape.get("count", 1)), "pierce": int(shape.get("pierce", 0)), "chain": int(shape.get("chain", 0))})


func _apply_state(h: Dictionary, e: Dictionary, s: String, opts: Dictionary) -> bool:
	var had: bool = e["st"].has(s)
	var ok := super._apply_state(h, e, s, opts)
	if ok and not had and e["alive"]:
		out_events.append({"type": "build_state", "target": int(e["fid"]), "state": s, "by": int(h["fid"])})
	return ok


func _hero_damage(h: Dictionary, amount: float, attacker, self_paid: bool) -> void:
	var before_hp := float(h["hp"])
	super._hero_damage(h, amount, attacker, self_paid)
	var f = sim.fighters.get(int(h["fid"]))
	if f == null:
		return
	f.shield = maxf(0.0, float(h["shield"]))
	if f.shield <= 0.0:
		f.shield_until = -1
	if self_paid:
		# self-paid (a node's self damage, a Martyr's share): taken here at once, never lethal on its own
		f.hp = maxf(1.0, f.hp - (before_hp - float(h["hp"])))
		h["hp"] = f.hp
		h["alive"] = true


## Heals and shields the rules give go to the real fighter.
func _heal_flat(h: Dictionary, target: Dictionary, amount: float, src: String, own_cast: bool = false) -> void:
	super._heal_flat(h, target, amount, src, own_cast)
	var f = sim.fighters.get(int(target["fid"]))
	if f != null and f.is_alive():
		f.hp = minf(f.max_hp(), float(target["hp"]))


func _gain_shield(h: Dictionary, target: Dictionary, pct: float, src: String) -> void:
	super._gain_shield(h, target, pct, src)
	var f = sim.fighters.get(int(target["fid"]))
	if f != null and f.is_alive():
		f.shield = float(target["shield"])
		f.shield_until = sim.tick_count + 600


# ------------------------------------------------------------------------------------------------ hits from the game
## A monster's move landed on hero fighter `hero_fid` (logic/combat.gd apply_hit, before HP changes). Returns the damage
## the hero takes through damage v2 (monster attack set vs the hero's DEF/MDEF, one crit draw from the sim RNG) after
## the hero-side hooks (block chance, stance counter, iframes, shields, redirect, Last Seal). The caller applies it.
## -1 = not a build hero (the caller keeps its old damage).
func monster_hit(hero_fid: int, enemy_fid: int, power: float, heavy: bool, magic: bool) -> float:
	var h = hero_of(hero_fid)
	if h == null or not h["alive"]:
		return -1.0
	_sync_in()
	if not enemy_index.has(enemy_fid):
		var ef = sim.fighters.get(enemy_fid)
		if ef == null:
			return -1.0
		_add_enemy(enemy_fid, ef)
	var e: Dictionary = enemies[int(enemy_index[enemy_fid])]
	var ef2 = sim.fighters[enemy_fid]
	e["atk"] = Bridge.monster_atk(ef2.stat("ATK"))
	e["magic"] = magic
	hero_def_cache = {}  # (keyed without the monster's live ATK: levels and wave scales differ per monster)
	out_events = []
	var hp_before := float(h["hp"])
	var shield_before := float(h["shield"])
	_monster_hit(e, h, power, heavy)
	var taken := hp_before - float(h["hp"])
	var f = sim.fighters[hero_fid]
	f.shield = maxf(0.0, float(h["shield"]))
	if f.shield <= 0.0:
		f.shield_until = -1
	h["hp"] = hp_before  # the caller removes `taken` from the real fighter (one place changes HP)
	h["alive"] = true
	if taken <= 0.0 and shield_before > float(h["shield"]):
		return 0.0
	return maxf(0.0, taken)


## logic/combat.gd hook: monster `enemy_fid`'s move (power) landed on hero `hero_fid`. {damage, crit, events} or {}.
## Heavy = power >= 1.5 (a slam / lunge: the reactive window for evade/block). Magic by monster id (stat_bridge).
func hurt(hero_fid: int, enemy_fid: int, power: float, _magic_hint: bool) -> Dictionary:
	var ef = sim.fighters.get(enemy_fid)
	if ef == null:
		return {}
	var taken := monster_hit(hero_fid, enemy_fid, power, power >= 1.5, Bridge.monster_is_magic(str(ef.enemy_type)))
	if taken < 0.0:
		return {}
	return {"damage": roundf(taken), "crit": bool(_last_monster_crit), "events": out_events.duplicate()}


## A basic attack of hero `hero_fid` landed on monster `enemy_fid` (the game's weapon move): the damage v2 basic strike.
## Returns the damage to deal (the caller removes it) and runs the hit's hooks (procs on hit / crit / basic). -1 = not a
## build hero. `power`: the move's power (light 1.0, heavy ~1.6).
func basic_hit(hero_fid: int, enemy_fid: int, power: float) -> Dictionary:
	var h = hero_of(hero_fid)
	if h == null or not h["alive"]:
		return {}
	_sync_in()
	if not enemy_index.has(enemy_fid):
		var ef = sim.fighters.get(enemy_fid)
		if ef == null:
			return {}
		_add_enemy(enemy_fid, ef)
	var en: Dictionary = enemies[int(enemy_index[enemy_fid])]
	if not en["alive"]:
		return {}
	var ranged: bool = h["ranged"]
	var tags: Array
	var set := "phys"
	if h["focus"]:
		tags = ["spell", "projectile", "single"]
		set = "mag"
	elif ranged:
		tags = ["attack", "projectile", "single"]
	else:
		tags = ["attack", "melee", "single"]
	var base := float(R["hero"]["basic_power"]["ranged" if ranged else "melee"])
	var p := {"set": set, "power": base * power, "split": {"neutral": 1.0}}
	var o := {"tags": tags, "label": "basic", "mul": 1.0, "dealt": true}
	out_events = []
	var r := _strike_roll(h, null, p, en, o)
	var amount := roundf(float(r["amount"]))
	en["hp"] = maxf(0.0, float(en["hp"]) - amount)
	if float(en["hp"]) <= 0.0:
		en["alive"] = false
	_strike_land(h, null, p, en, o, r)
	return {"damage": amount, "crit": bool(r["crit"]), "events": out_events.duplicate()}


# ------------------------------------------------------------------------------------------------ client view
## skill_view "build": per hero {slots: [{skill, left, ready}], res, lock}; client HUD and VFX read it (display only).
func _publish() -> void:
	for h in heroes:
		var f = sim.fighters.get(int(h["fid"]))
		if f == null:
			continue
		var slots: Array = []
		for k in h["skills"]:
			slots.append({"skill": str(k["id"]), "left": snappedf(float(k["cd_left"]), 0.1), "trigger": not k["trigger"].is_empty(),
				"energy": snappedf(float(k["energy"]) / maxf(1.0, float(k["trigger"].get("need", 1.0))), 0.05) if not k["trigger"].is_empty() else 0.0})
		f.skill_view["build"] = {"slots": slots, "res": (h["res"] as Dictionary).duplicate()}
	for e in enemies:
		var f = sim.fighters.get(int(e["fid"]))
		if f == null:
			continue
		var states: Array = []
		for s in EXPLOIT_ORDER:
			if e["st"].has(s):
				states.append(s)
		if states.is_empty():
			f.skill_view.erase("build_states")
		else:
			f.skill_view["build_states"] = states


# ------------------------------------------------------------------------------------------------ checkpoint
## Plain data of the whole fight (hero sheets are recompiled from `specs` on restore; skill entries keep their state).
func to_state() -> Dictionary:
	var out := {}
	for key in SAVED_FIGHT:
		out[key] = _plain(get(key))
	out["hero_ids"] = hero_ids.duplicate()
	out["specs"] = specs.duplicate(true)
	out["enemy_index"] = enemy_index.duplicate()
	var hs: Array = []
	for h in heroes:
		hs.append(_plain_hero(h))
	out["heroes"] = hs
	var es: Array = []
	for e in enemies:
		var row := {}
		for k in e:
			row[k] = _plain(e[k])
		es.append(row)
	out["enemies"] = es
	return out


## Skill dictionaries are shared by reference inside the lab (zones, scheduled hits, ctx point at them): saved as
## {"@skill": [hero index, slot]} and rebuilt on restore.
func _plain(v):
	if v is Dictionary:
		if v.has("def") and v.has("fx") and v.has("parts") and v.has("cd_eff"):
			for hi in heroes.size():
				var at: int = (heroes[hi]["skills"] as Array).find(v)
				if at >= 0:
					return {"@skill": [hi, at]}
		if v.has("i") and v.has("fid") and v.has("st") and v.has("prof"):
			return {"@enemy": int(v["i"])}
		if v.has("fid") and v.has("skills") and v.has("res"):
			return {"@hero": int(v["i"])}
		var out := {}
		for k in v:
			out[k] = _plain(v[k])
		return out
	if v is Array:
		return v.map(func(x): return _plain(x))
	return v


func _plain_hero(h: Dictionary) -> Dictionary:
	var out := {}
	for k in h:
		if SAVED_HERO_SKIP.has(k):
			continue
		if k == "skills":
			var ks: Array = []
			for sk in h["skills"]:
				var row := {}
				for key in ["cd_left", "energy", "last_fire", "held", "charges", "opened_wave", "stance_until"]:
					if sk.has(key):
						row[key] = sk[key]
				ks.append(row)
			out["skills"] = ks
			continue
		out[k] = _plain(h[k])
	return out


func from_state(d: Dictionary) -> bool:
	heroes.clear()
	hero_ids.clear()
	specs.clear()
	for id in d.get("hero_ids", []):
		var sp: Dictionary = d["specs"][id]
		if add_hero(int(id), str(sp["class"]), int(sp["level"]), str(sp["weapon"]), sp["build"], sp["gear"]) != "":
			return false
	var saved_heroes: Array = d.get("heroes", [])
	enemies.clear()
	enemy_index = {}
	for k in d.get("enemy_index", {}):
		enemy_index[int(k)] = int(d["enemy_index"][k])
	for e in d.get("enemies", []):
		enemies.append(e)
	for i in mini(heroes.size(), saved_heroes.size()):
		var saved: Dictionary = saved_heroes[i]
		var h: Dictionary = heroes[i]
		for k in saved:
			if k == "skills":
				for si in mini((h["skills"] as Array).size(), (saved["skills"] as Array).size()):
					for key in saved["skills"][si]:
						h["skills"][si][key] = saved["skills"][si][key]
				continue
			h[k] = saved[k]
	for key in SAVED_FIGHT:
		set(key, d.get(key, get(key)))
	_relink_all()
	return true


func _relink_all() -> void:
	for h in heroes:
		for k in h.keys():
			if k != "skills":
				h[k] = _relink(h[k])
	for i in enemies.size():
		enemies[i] = _relink_enemy_fields(enemies[i])
	scheduled = _relink(scheduled)


func _relink_enemy_fields(e: Dictionary) -> Dictionary:
	for k in e.keys():
		e[k] = _relink(e[k])
	return e


func _relink(v):
	if v is Dictionary:
		if v.size() == 1 and v.has("@skill"):
			return heroes[int(v["@skill"][0])]["skills"][int(v["@skill"][1])]
		if v.size() == 1 and v.has("@enemy"):
			return enemies[int(v["@enemy"])]
		if v.size() == 1 and v.has("@hero"):
			return heroes[int(v["@hero"])]
		for k in v.keys():
			v[k] = _relink(v[k])
		return v
	if v is Array:
		for i in v.size():
			v[i] = _relink(v[i])
		return v
	return v
