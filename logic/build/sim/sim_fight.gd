extends RefCounted
## BUILD LAB: a headless, tick-based abstract fight (docs/design/skill_system/phase1_connection_grammar.md) for testing
## builds by simulation before any real-fight / UI wiring (Boss 2026-12-02: "sim first").
## Model:
##   - 3 hero sheets (sim_content.gd compile_hero) vs the waves of one scenario (sim_scenarios.json); 10 Hz ticks.
##   - Space: 2D points. Heroes start at x 0, packs spawn at x 15 with pack spacing by density; enemies walk to their
##     target hero (nearest, or the taunter) and keep their spacing (tighter while `gathered`). Melee heroes walk to
##     engage range, ranged heroes keep a standoff. Shapes (single, arc, nova, area, line, projectile + pierce / chain /
##     fork / count, zone, trap, channel) pick targets from these points, so pack density decides AoE hit counts.
##   - Every hit goes through logic/build/damage.gd (damage model v2) via Damage.expected() cached per
##     (hero, part, monster, target states, hero states) + one crit draw per hit; runtime payoffs (mark, shock, skill
##     payoffs, Exploit, Finisher ...) multiply the result. Monsters hit heroes through the same pipeline.
##   - Hooks: the 35 hooks of the grammar are produced and consumed here: enemy states with durations, hero states,
##     resources (grit / flow / ward cap 5, energy per triggered skill), events dispatched to tree-node procs
##     (sim_procs.json), trigger runes (Energy; events raised by a triggered cast never give trigger Energy: no
##     chains; min interval 1 s; triggered casts 20% less) and the generic pilot. Every produce / consume / trigger /
##     piece link is counted (the report and the engine-loop check read them).
##   - Determinism: one RandomNumberGenerator seeded by the caller; fixed iteration orders; no wall clock.
## Pure rules: no nodes, no client, no GameState.

const Damage := preload("res://logic/build/damage.gd")
const Mods := preload("res://logic/build/modifiers.gd")
const Vocab := preload("res://logic/build/vocab.gd")
const Tables := preload("res://logic/build/stat_tables.gd")

const DMG_STATS: Array[String] = ["damage", "atk", "matk", "pen", "crit_rate", "crit_damage", "damage_bonus",
	"flat_damage", "element_bonus", "element_pen", "status_chance", "convert", "gain_as", "stat_as"]
const ELEMENT_AILMENT := {"fire": "burn", "frost": "chill", "storm": "shock", "blight": "poison", "neutral": "chill"}
const HERO_STATES: Array[String] = ["still", "low_hp", "shielded", "guarding", "hasted", "near_ally"]
const COUNTS_AS_ELEMENT: Array[String] = ["burn", "chill", "shock"]
const MAX_DEPTH := 4
## Exploit eats "the highest-value state" (phase1_runes.md): the order is a lab assumption = control and defence
## breaks first (freeze, broken, hexed), then damage-taken and setup states, DoTs last.
const EXPLOIT_ORDER: Array[String] = ["freeze", "broken", "hexed", "shock", "stagger", "mark", "chill", "burn", "poison", "bleed", "gathered", "taunted"]

var C  ## sim_content.gd
var R: Dictionary  ## sim_rules.json
var drules: Dictionary  ## rules.json damage block
var rng := RandomNumberGenerator.new()
var dt := 0.1
var t := 0.0
var tick := 0
var heroes: Array = []
var enemies: Array = []
var scenario: Dictionary = {}
var band := 0
var wave := -1
var wave_start_t := 0.0
var wave_clear_t := -1.0
var done := false
var won := false
var cache := {}
var hero_def_cache := {}
var scheduled: Array = []
var cast_seq := 0
var depth := 0
var log_events := false
var trace: Array = []  ## optional event log lines (log_events)
var trigger_log: Array = []
# counters
var produced := {}
var consumed := {}
var links := {}  ## "h|layer:id:in>out" -> n
var triggers := {}  ## "h|skill" -> n
var energy_gain_log := {"from_triggered_rejected": 0, "accepted": 0}
var dmg := {}  ## "h|source" -> damage
var casts := {}  ## "h|skill" -> n
var wave_times: Array = []
var _last_monster_crit := false  ## the crit of the last monster hit (the real fight shows it)


## builds: [hero sheet x3] (sim_content compile_hero); returns the fight result.
static func run(content, sheets: Array, scenario_id: String, seed_value: int, opts: Dictionary = {}) -> Dictionary:
	var f = new()
	f.C = content
	f.R = content.rules
	f.drules = content.data.damage_rules()
	f.rng.seed = seed_value
	f.dt = 1.0 / float(f.R.get("tick_hz", 10))
	f.log_events = bool(opts.get("log", false))
	f.scenario = content.scenarios[scenario_id]
	f.band = int(f.scenario.get("band", 0))
	for i in sheets.size():
		f.heroes.append(f._make_hero(i, sheets[i]))
	f._loop(float(opts.get("max_s", f.R.get("max_fight_s", 150))))
	return f._result(scenario_id, seed_value)


# ================================================================================================ setup
func _make_hero(i: int, sh: Dictionary) -> Dictionary:
	var mods: Array = sh["mods"]
	var sheet: Dictionary = (sh["sheet"] as Dictionary).duplicate()
	var flags: Dictionary = sh["flags"]
	var base_hp := float(R["hero"]["base_hp"][band])
	var max_hp := Mods.apply(base_hp + float(sheet.get("max_hp", 0.0)), mods, "max_hp")
	if flags.has("lone_lantern"):
		max_hp *= 1.0  # +30% only while alone (rarely true in a squad of 3): not applied
	var dmods: Array = []
	for m in mods:
		if DMG_STATS.has(str(m.get("stat", ""))):
			dmods.append(m)
	if flags.has("one_hue"):
		var el := _dominant_element(sh["skills"], "fire")
		dmods.append({"stat": "convert", "to": el, "value": 0.5})
		for other in ["fire", "frost", "storm", "blight"]:
			if other != el:
				dmods.append({"stat": "damage", "kind": "more", "value": -0.5, "tags": [other]})
	if float(sheet.get("element_pen", 0.0)) > 0.0:  # gear element pen (ring beat line / Mummy Mage card): every element
		for el in ["fire", "frost", "storm", "blight"]:
			dmods.append({"stat": "element_pen", "kind": "add", "value": float(sheet["element_pen"]), "type": el})
	if flags.has("painted_arrow"):
		var pel := _dominant_element(sh["skills"], "frost")
		dmods.append({"stat": "gain_as", "from": "neutral", "to": pel, "value": float(flags["painted_arrow"]), "tags": ["projectile", "attack"]})
	var atk := {"atk": float(sheet.get("atk", 0.0)), "matk": float(sheet.get("matk", 0.0)), "pen": float(sheet.get("pen", 0.0)),
		"crit_rate": float(sheet.get("crit_rate", 0.0)),
		"crit_damage": float(sheet.get("crit_damage", 0.0)), "damage_bonus": float(sheet.get("damage_bonus", 0.0)),
		"flat_damage": float(sheet.get("flat_damage", 0.0)), "status_chance": float(sheet.get("status_chance", 0.0)), "mods": dmods}
	var static_crit := float(atk["crit_rate"]) + Mods.added(mods, "crit_rate", [])
	if flags.has("crit_to_pen"):
		atk["pen"] = float(atk["pen"]) + static_crit * float(flags["crit_to_pen"])
	var skills: Array = []
	for s in sh["skills"]:
		var k: Dictionary = (s as Dictionary).duplicate(true)
		var cdm := Mods.multiplier(mods, "cooldown", k["tags"])
		k["cd_eff"] = maxf(float(C.data.skill_rules().get("cooldown_floor_s", 1.0)), float(k["cd"]) * cdm)
		k["cd_left"] = 0.0
		k["energy"] = 0.0
		k["last_fire"] = -99.0
		k["held"] = 0.0
		k["charges"] = int(k["fx"].get("charges", 1))
		k["charges_max"] = k["charges"]
		k["static_mods"] = _skill_static_mods(k, static_crit, float(sheet.get("crit_damage", 0.0)))
		k["area_mul"] = sqrt(maxf(0.1, Mods.multiplier(mods, "area", k["tags"]))) * float(k["shape"].get("radius_mul", 1.0))
		k["dur_mul"] = Mods.multiplier(mods, "duration", k["tags"])
		skills.append(k)
	var h := {"i": i, "card": sh["card"], "weapon": sh["weapon"], "kit": sh["kit"], "ranged": sh["ranged"], "focus": sh["focus"],
		"flags": flags, "procs": sh["procs"], "mods": mods, "sheet": sheet, "atk": atk, "skills": skills,
		"pos": Vector2(0.0, (float(i) - 1.0) * 1.6), "hp": max_hp, "max_hp": max_hp, "shield": 0.0, "alive": true,
		"res": {"grit": 0, "flow": 0, "ward": 0}, "flow_t": -99.0, "lock": 0.0, "basic_t": 0.0, "dodge_t": 0.0,
		"still_s": 0.0, "moves": [], "st": {}, "hurt_t": -99.0, "block_t": -99.0, "evade_t": -99.0, "dash_t": -99.0,
		"kill_t": -99.0, "target": -1, "next_hits": [], "counters": {}, "icd": {}, "seen": {}, "per_target": {},
		"zones": [], "traps": [], "last_element": "neutral", "relay_until": -99.0, "relay_more": 0.0, "dmg_taken": 0.0,
		"healed": 0.0, "shielded_amt": 0.0, "deaths": 0, "moving": false, "static_crit": static_crit,
		"heal_power": Mods.multiplier(mods, "heal_power", []), "shield_power": Mods.multiplier(mods, "shield_power", []),
		"speed": 1.0 + Mods.increased(mods, "attack_speed", []) , "cspeed": 1.0 + Mods.increased(mods, "cast_speed", []),
		"move": float(R["hero"]["move"]) * Mods.multiplier(mods, "move_speed", []), "energy_mul": 1.0 + Mods.increased(mods, "energy_gain", []),
		"last_seal": true, "cast_flags": {}, "link_owner": i}
	if flags.has("iron_vigil"):
		h["heal_power"] = float(h["heal_power"]) * (1.0 + float(flags["iron_vigil"]) * max_hp / 100.0)
		h["shield_power"] = float(h["shield_power"]) * (1.0 + float(flags["iron_vigil"]) * max_hp / 100.0)
	return h


func _dominant_element(skills: Array, fallback: String) -> String:
	var count := {}
	for s in skills:
		for p in s.get("parts", []):
			for el in p["split"]:
				if el != "neutral":
					count[el] = int(count.get(el, 0)) + 1
		for el in s.get("convert", {}):
			count[el] = int(count.get(el, 0)) + 2
	var best := fallback
	var bn := 0
	for el in ["fire", "frost", "storm", "blight"]:
		if int(count.get(el, 0)) > bn:
			bn = int(count[el])
			best = el
	return best


## Per-skill rune mods for damage.gd (static part of a hit's mods).
func _skill_static_mods(k: Dictionary, crit_rate: float, crit_dmg: float) -> Array:
	var out: Array = []
	for m in k["mores"]:
		out.append({"stat": "damage", "kind": "more", "value": float(m["value"])})
	var fx: Dictionary = k["fx"]
	if fx.has("crit_rate"):
		out.append({"stat": "crit_rate", "kind": "add", "value": float(fx["crit_rate"])})
	if fx.has("crit_damage_mul"):
		out.append({"stat": "crit_damage", "kind": "add", "value": -(1.0 - float(fx["crit_damage_mul"])) * (150.0 + crit_dmg)})
	if fx.has("crit_damage"):
		out.append({"stat": "crit_damage", "kind": "add", "value": float(fx["crit_damage"])})
	if fx.has("crit_rate_mul"):
		out.append({"stat": "crit_rate", "kind": "add", "value": -(1.0 - float(fx["crit_rate_mul"])) * (5.0 + crit_rate)})
	for to in k["convert"]:
		out.append({"stat": "convert", "to": to, "value": minf(1.0, float(k["convert"][to]))})
	if fx.has("element_pen"):
		for el in ["fire", "frost", "storm", "blight"]:
			out.append({"stat": "element_pen", "kind": "add", "value": float(fx["element_pen"]), "type": el})
			if int(fx.get("bleach_hexed", 0)) > 0:
				out.append({"stat": "element_pen", "kind": "add", "value": 100.0, "type": el, "against": ["hexed"]})
	if fx.has("twin_hue"):
		var main := "fire"
		for el in ["fire", "frost", "storm", "blight"]:
			if (k["tags"] as Array).has(el):
				main = el
				break
		var order := ["fire", "frost", "storm", "blight"]
		out.append({"stat": "gain_as", "from": main, "to": order[(order.find(main) + 1) % 4], "value": float(fx["twin_hue"])})
		out.append({"stat": "gain_as", "from": "neutral", "to": order[(order.find(main) + 1) % 4], "value": float(fx["twin_hue"]) * 0.5})
	return out


# ================================================================================================ main loop
func _loop(max_s: float) -> void:
	_next_wave()
	var max_ticks := int(max_s / dt)
	while not done and tick < max_ticks:
		_step()
		tick += 1
		t = float(tick) * dt
	if not done:
		done = true
		won = false


func _step() -> void:
	# waves
	if wave_clear_t >= 0.0 and t - wave_clear_t >= float(R["geometry"]["wave_gap_s"]):
		_next_wave()
		if done:
			return
	_run_scheduled()
	for h in heroes:
		if h["alive"]:
			_hero_tick(h)
	for e in enemies:
		if e["alive"]:
			_enemy_tick(e)
	_separate()
	_zones_tick()
	_dots_tick()
	_check_wave()
	if heroes.all(func(h): return not h["alive"]):
		done = true
		won = false


func _next_wave() -> void:
	wave += 1
	var waves: Array = scenario["waves"]
	if wave >= waves.size():
		done = true
		won = true
		return
	wave_clear_t = -1.0
	wave_start_t = t
	enemies.clear()
	var ids: Array = waves[wave]
	var spacing := float(R["density"][str(scenario.get("density", "normal"))])
	var cols := int(ceil(sqrt(float(ids.size()))))
	for j in ids.size():
		var id := str(ids[j])
		var mon: Dictionary = C.monsters["monsters"][id]
		var rank := str(mon["rank"])
		var prof := Tables.profile(C.monsters, id, C.data.types)
		var atkb := Tables.monster_attack(C.monsters, id)
		var role := "ranged" if (id.ends_with("archer") or id.ends_with("mage") or id == "mummy_high_wizard") else "melee"
		var magic := id.ends_with("mage") or id == "mummy_high_wizard" or id == "orc_warlock"
		var hp := float(R["monsters"]["hp"][band]) * float(R["monsters"]["rank"][rank]["hp"]) * float(scenario.get("hp_mul", 1.0))
		var a := float(R["monsters"]["atk"][band]) * float(R["monsters"]["rank"][rank]["atk"])
		var r := j / cols
		var c := j % cols
		var pos := Vector2(float(R["geometry"]["spawn_distance"]) + float(r) * spacing, (float(c) - float(cols - 1) * 0.5) * spacing)
		enemies.append({"i": j, "id": id, "rank": rank, "prof": prof, "atkb": atkb, "role": role, "magic": magic,
			"hp": hp, "max_hp": hp, "alive": true, "pos": pos, "st": {}, "taunt_by": -1, "taunt_until": -1.0,
			"attack_t": 0.5 + 0.1 * float(j % 5), "heavy_t": float(R["monsters"]["heavy_every"]) if rank == "boss" else -1.0,
			"windup": {}, "chills": [], "ctrl_immune": -1.0, "stun": -1.0, "moving": false, "boss": rank == "boss",
			"elite": rank == "elite", "first_hit_by": {}, "atk": a, "target": -1, "hits_by": {}})
	_heroes_wave_start()


## A wave starts: grit kept only up to grit_keep, trigger Energy reset, zones gone, wave_start raised, Snare Seal
## pre-placed. Shared with the real fight.
func _heroes_wave_start() -> void:
	for h in heroes:
		if not h["alive"]:
			continue
		h["res"]["grit"] = mini(int(h["res"]["grit"]), int(h["flags"].get("grit_keep", 0)))
		for k in h["skills"]:
			k["energy"] = 0.0
		h["zones"] = []
		_event(h, "wave_start", {})
		# Snare Seal pre-placement (consumes wave_start)
		for k in h["skills"]:
			if k["def"].get("if", {}).get("wave_start", {}).get("preplace", false) and float(k["cd_left"]) <= 0.0:
				_cast(h, k, false, {"preplace": true})


func _check_wave() -> void:
	if wave_clear_t >= 0.0 or done:
		return
	if enemies.all(func(e): return not e["alive"]):
		wave_clear_t = t
		wave_times.append(t - wave_start_t)
		_heroes_wave_end()
		if wave + 1 >= (scenario["waves"] as Array).size():
			done = true
			won = true


## Grit is lost at wave end (Iron Reserve keeps some: flag grit_keep). Shared with the real fight.
func _heroes_wave_end() -> void:
	for h in heroes:
		if h["alive"]:
			h["res"]["grit"] = mini(int(h["res"]["grit"]), int(h["flags"].get("grit_keep", 0)))


func _run_scheduled() -> void:
	if scheduled.is_empty():
		return
	var keep: Array = []
	var due: Array = []
	for s in scheduled:
		if float(s["t"]) <= t + 0.0001:
			due.append(s)
		else:
			keep.append(s)
	scheduled = keep
	for s in due:
		_do_scheduled(s)


# ================================================================================================ hero
func _hero_tick(h: Dictionary) -> void:
	_hero_upkeep(h)
	if float(h["lock"]) > 0.0:
		_track_move(h, 0.0)
		return
	_hero_act(h)


## Per tick, before any action: cooldowns / charges, lock and timers, flow decay, low_hp, full trigger meters fire, tick
## procs. Shared with the real fight (logic/build/live_fight.gd).
func _hero_upkeep(h: Dictionary) -> void:
	var rate := _cd_rate(h)
	for k in h["skills"]:
		if float(k["cd_left"]) > 0.0:
			k["cd_left"] = maxf(0.0, float(k["cd_left"]) - dt * rate)
			if float(k["cd_left"]) <= 0.0 and int(k["charges"]) < int(k["charges_max"]):
				k["charges"] = int(k["charges"]) + 1
				if int(k["charges"]) < int(k["charges_max"]):
					k["cd_left"] = float(k["cd_eff"])
	h["lock"] = maxf(0.0, float(h["lock"]) - dt)
	h["basic_t"] = maxf(0.0, float(h["basic_t"]) - dt * rate)
	h["dodge_t"] = maxf(0.0, float(h["dodge_t"]) - dt)
	# flow decay
	if int(h["res"]["flow"]) > 0 and t - float(h["flow_t"]) >= float(R["resources"]["flow_decay_s"]):
		h["res"]["flow"] = 0
	# low_hp state transitions (produced by the fight)
	var low := float(h["hp"]) < float(h["max_hp"]) * float(R["hero"]["low_hp_frac"])
	if low and not h["st"].has("low_hp"):
		h["st"]["low_hp"] = true
		_count_p("low_hp")
	elif not low:
		h["st"].erase("low_hp")
	# triggered skills that are full fire at the next action boundary (here: this tick)
	for k in h["skills"]:
		if not k["trigger"].is_empty() and float(k["energy"]) >= float(k["trigger"]["need"]):
			if t - float(k["last_fire"]) >= float(C.data.skill_rules().get("min_trigger_interval_s", 1.0)) - 0.0001:
				_fire_trigger(h, k)
	_procs(h, "tick", {})


## The lab hero's action of this tick: target, pilot skill, else move + basic attack (the real fight moves and swings
## through the game's own movement and moves instead).
func _hero_act(h: Dictionary) -> void:
	_pick_target(h)
	var e = _enemy(h["target"])
	if e == null:
		_track_move(h, 0.0)
		return
	# pilot: choose a manual skill
	var choice = _pilot(h, e)
	if choice != null:
		_cast(h, choice, false, {})
		_track_move(h, 0.0)
		return
	# movement + basic attack
	var d: float = (e["pos"] as Vector2).distance_to(h["pos"])
	var reach := float(R["hero"]["ranged_range"]) if h["ranged"] else float(R["hero"]["engage"])
	var moved := 0.0
	var wants_still := _wants_still(h)
	if h["ranged"]:
		var near = _nearest_enemy(h["pos"])
		var nd: float = (near["pos"] as Vector2).distance_to(h["pos"]) if near != null else 99.0
		if nd < float(R["hero"]["standoff"]) * 0.55 and not wants_still:
			moved = _move_away(h, near["pos"])
		elif d > reach:
			moved = _move_to(h, e["pos"], reach)
	else:
		if d > reach:
			moved = _move_to(h, e["pos"], reach)
	_track_move(h, moved)
	d = (e["pos"] as Vector2).distance_to(h["pos"])
	if d <= reach + 0.05 and float(h["basic_t"]) <= 0.0:
		_basic(h, e)


func _cd_rate(h: Dictionary) -> float:
	var r := 1.0
	if _hero_has(h, "hasted"):
		r += float(R["hero_states"]["hasted"]["speed"])
	return r * maxf(float(h["speed"]), float(h["cspeed"]))


func _wants_still(h: Dictionary) -> bool:
	for k in h["skills"]:
		if (k["def"].get("consumes", []) as Array).has("still") or k["fx"].has("windup") and k["fx"].has("rune_gathered_breath"):
			return true
	for p in h["procs"]:
		if (p.get("if", {}).get("hero", []) as Array).has("still") or p.get("if", {}).has("still_s"):
			return true
	return false


func _track_move(h: Dictionary, moved: float) -> void:
	h["moves"].append(moved)
	if (h["moves"] as Array).size() > int(round(2.0 / dt)):
		h["moves"].pop_front()
	h["moving"] = moved > 0.01
	if moved > 0.01:
		h["still_s"] = 0.0
	else:
		h["still_s"] = float(h["still_s"]) + dt


func _move_to(h: Dictionary, p: Vector2, stop: float) -> float:
	var v: Vector2 = p - h["pos"]
	var d := v.length()
	if d <= stop:
		return 0.0
	var step := minf(d - stop, _hero_move(h) * dt)
	h["pos"] = (h["pos"] as Vector2) + v.normalized() * step
	return step


func _move_away(h: Dictionary, p: Vector2) -> float:
	var v: Vector2 = h["pos"] - p
	if v.length() < 0.01:
		v = Vector2(-1, 0)
	var step := _hero_move(h) * dt
	h["pos"] = (h["pos"] as Vector2) + v.normalized() * step
	return step


func _hero_move(h: Dictionary) -> float:
	var m := float(h["move"])
	if _hero_has(h, "hasted"):
		m *= 1.0 + float(R["hero_states"]["hasted"]["move"])
	return m


func _pick_target(h: Dictionary) -> void:
	var best := -1
	var bs := -1e9
	var wanted := _squad_wants()
	for e in enemies:
		if not e["alive"]:
			continue
		var d: float = (e["pos"] as Vector2).distance_to(h["pos"])
		var s := -d * 0.3
		for st in e["st"]:
			if wanted.has(st):
				s += 1.5
		if e["st"].has("mark"):
			s += 1.0
		if int(e["taunt_by"]) == int(h["i"]) and float(e["taunt_until"]) > t:
			s += 0.5
		if int(h["target"]) == int(e["i"]):
			s += 1.0  # stickiness
		if e["boss"] and scenario.get("kind", "") == "boss":
			s += 0.5
		if s > bs:
			bs = s
			best = int(e["i"])
	h["target"] = best


func _squad_wants() -> Dictionary:
	var out := {}
	for h in heroes:
		if not h["alive"]:
			continue
		for k in h["skills"]:
			if float(k["cd_left"]) <= 1.0:
				for c in k["def"].get("consumes", []):
					out[c] = true
	return out


func _hero_has(h: Dictionary, s: String) -> bool:
	match s:
		"still":
			if float(h["still_s"]) >= float(R["hero"]["still_after_s"]):
				return true
			var cs = h["flags"].get("counts_still", "")
			if cs != "" and _hero_has(h, str(cs)):
				return true
			if h["flags"].has("zone_still") and not (h["zones"] as Array).is_empty():
				return true
			for z in h["zones"]:
				if z.get("pool", false):
					return true
			return false
		"low_hp":
			return float(h["hp"]) < float(h["max_hp"]) * float(R["hero"]["low_hp_frac"])
		"shielded":
			return float(h["shield"]) > 0.0
		"hasted":
			if float(h["st"].get("hasted", -1.0)) > t:
				return true
			if str(h["flags"].get("counts_hasted", "")) == "low_hp" and _hero_has(h, "low_hp"):
				return true
			return false
		"guarding":
			return float(h["st"].get("guarding", -1.0)) > t
		"near_ally":
			if float(h["st"].get("near_ally", -1.0)) > t:
				return true
			for o in heroes:
				if o != h and o["alive"] and (o["pos"] as Vector2).distance_to(h["pos"]) <= float(R["hero"]["near_ally_m"]):
					return true
			return false
	return false


## A reader used hero state `s`: when a counts-as rule holds, log that rule's link (Steady Hearth, Anchor Stance,
## Patient Brush: -> still; Last Light: low_hp -> hasted, only when not naturally hasted).
func _note_state(h: Dictionary, s: String) -> void:
	var fl: Dictionary = h["flags"]
	if s == "still":
		# the counts-as rule holds -> it feeds the reader (also when the hero happens to stand still anyway)
		var cs := str(fl.get("counts_still", ""))
		if cs != "" and _hero_has(h, cs):
			_count_c(cs)
			_count_p("still")
			_link(h, "tree", str(fl.get("_node_counts_still", "")), cs, "still")
		elif fl.has("zone_still") and not (h["zones"] as Array).is_empty():
			_count_c("mend")
			_count_p("still")
			_link(h, "tree", str(fl.get("_node_zone_still", "")), "mend", "still")
	if s == "hasted" and float(h["st"].get("hasted", -1.0)) <= t and str(fl.get("counts_hasted", "")) == "low_hp" and _hero_has(h, "low_hp"):
		_count_c("low_hp")
		_count_p("hasted")
		_link(h, "tree", str(fl.get("_node_counts_hasted", "")), "low_hp", "hasted")


## A reader used enemy state `s` on `e`: when only One Hue's counts-as made it true, log burn/chill/shock -> s.
func _note_enemy_state(h: Dictionary, e: Dictionary, s: String) -> void:
	if e["st"].has(s) or not COUNTS_AS_ELEMENT.has(s):
		return
	for x in COUNTS_AS_ELEMENT:
		if e["st"].has(x) and e["st"][x].get("one_hue", false):
			_link(h, "tree", "one_hue", x, s)
			_count_p(s)
			return


func _hero_state_tags(h: Dictionary) -> Array:
	var out: Array = []
	for s in HERO_STATES:
		if _hero_has(h, s):
			out.append(s)
	return out


# ================================================================================================ pilot
func _pilot(h: Dictionary, e: Dictionary) -> Variant:
	var P: Dictionary = R["pilot"]
	var best = null
	var bs := 0.0
	var held_one := false
	var windup_on_me := _windup_on(h)
	for k in h["skills"]:
		if not k["manual"] or float(k["cd_left"]) > 0.0 and int(k["charges"]) <= 0:
			continue
		if float(k["cd_left"]) > 0.0 and int(k["charges_max"]) <= 1:
			continue
		var d: Dictionary = k["def"]
		var kind := str(k["shape"].get("kind", "single"))
		var power := 0.0
		for p in k["parts"]:
			power += float(p["power"]) * float(p.get("hits", 1))
		var n := _estimate_targets(h, k, e)
		var base := 0.0
		if power > 0.0:
			if n <= 0:
				continue
			base = power * (1.0 + float(P["area_per_target"]) * float(n - 1))
		else:
			base = _support_value(h, k, e)
			if base <= 0.0:
				continue
		var bonus := 0.0
		var hold := false
		for c in d.get("consumes", []):
			var have := _consume_ready(h, k, c, e)
			if have:
				bonus += float(P["consume_bonus"])
			elif Vocab.HOOK_ENEMY_STATES.has(c) and not held_one and float(k["held"]) < float(d.get("hold_s", P["hold_s"])) and _applier_soon(h, c, k):
				hold = true
			elif Vocab.HOOK_RESOURCES.has(c) and c != "energy":
				# spenders wait for >= spend_min (or cap) when the squad makes that resource; a boss under 20% gets it all
				var have_n := _res_avail(h, c)
				var finishing: bool = e["boss"] and float(e["hp"]) < float(e["max_hp"]) * 0.2
				if have_n < int(P["spend_min"]) and have_n < _res_cap(h, c) and not finishing:
					if _makes_res(h, c) and float(k["held"]) < 6.0:
						k["held"] = float(k["held"]) + dt
						hold = true
					else:
						base *= 0.6
		if hold:
			k["held"] = float(k["held"]) + dt
			if not Vocab.HOOK_RESOURCES.has(str(d.get("consumes", [""])[0])):
				held_one = true
			continue
		for pr in d.get("produces", []):
			if Vocab.HOOK_ENEMY_STATES.has(pr):
				if e["st"].has(pr):
					if not _squad_consumes(pr):
						bonus -= float(P["waste_penalty"])
				elif _squad_consumes(pr):
					bonus += float(P["setup_bonus"])
		if bool(k["reactive"]):
			if windup_on_me:
				bonus += 3.0
			else:
				base *= 0.5
		if k["fx"].has("windup") and not _hero_has(h, "still"):
			base *= 0.8
		var score := base * (1.0 + bonus)
		if score > bs:
			bs = score
			best = k
	if best != null:
		best["held"] = 0.0
	return best


## Does this hero (or, for ward with Open Gate, the squad) have a producer of resource r?
func _makes_res(h: Dictionary, r: String) -> bool:
	for k in h["skills"]:
		if (k["def"].get("produces", []) as Array).has(r):
			return true
		if r == "ward" and k["fx"].has("ward_on_cast") and int(k["fx"]["ward_on_cast"]) > 0:
			return true
	for p in h["procs"]:
		for d in p.get("do", []):
			if str(d.get("gain", "")) == r:
				return true
	return false


func _windup_on(h: Dictionary) -> bool:
	for e in enemies:
		if e["alive"] and not (e["windup"] as Dictionary).is_empty() and int(e["windup"]["hero"]) == int(h["i"]):
			return true
	return false


func _support_value(h: Dictionary, k: Dictionary, e: Dictionary) -> float:
	var buff: Dictionary = k["def"].get("buff", {})
	var id := str(k["id"])
	if buff.has("heal"):
		var w = _most_hurt(h, 9.0)
		if w == null:
			return 0.0
		var frac := float(w["hp"]) / float(w["max_hp"])
		return 3.0 if frac < float(R["pilot"]["heal_below"]) else 0.0
	if buff.has("shield"):
		for o in heroes:
			if o["alive"] and t - float(o["hurt_t"]) <= 2.0:
				return 2.0
		return 0.0
	if buff.has("haste"):
		return 2.0 if _allies_within(h, 8.0) >= 1 else 0.5
	if buff.has("taunt"):
		return 2.0 if _enemies_within(h["pos"], 6.0) >= 1 else 0.0
	if buff.has("link"):
		return 1.5
	if buff.has("heal_ps"):
		return 2.0 if _enemies_with("chill") > 0 or _squad_hurt() else 0.6
	if id == "ink_step":
		return 1.0
	if id == "brushwind_leap":
		for o in heroes:
			if o != h and o["alive"] and _hero_has(o, "low_hp"):
				return 2.0
		return 0.3
	return 0.5


func _squad_hurt() -> bool:
	for o in heroes:
		if o["alive"] and float(o["hp"]) < float(o["max_hp"]) * 0.85:
			return true
	return false


func _consume_ready(h: Dictionary, k: Dictionary, c: String, e: Dictionary) -> bool:
	if Vocab.HOOK_ENEMY_STATES.has(c):
		if c == "poison":
			return int(e["st"].get("poison", {}).get("stacks", 0)) >= int(k["def"].get("if", {}).get("poison", {}).get("hold_stacks", 1))
		return _has_state(e, c)
	if Vocab.HOOK_HERO_STATES.has(c):
		if c == "low_hp":
			for o in heroes:
				if o["alive"] and _hero_has(o, "low_hp"):
					return true
			return false
		return _hero_has(h, c)
	if Vocab.HOOK_RESOURCES.has(c):
		return _res_avail(h, c) >= int(R["pilot"]["spend_min"])
	match c:
		"hurt":
			return t - float(h["hurt_t"]) <= 2.0
		"block":
			return t - float(h["block_t"]) <= 1.5
		"evade":
			return t - float(h["evade_t"]) <= 1.5
		"dash_end":
			return t - float(h["dash_t"]) <= 1.5
		"kill":
			return true
		"wave_start":
			return t - wave_start_t <= 3.0
	return false


## Is an applier of enemy state `s` (an own/ally ready skill, a trigger close to full, or a tree proc) about to act?
func _applier_soon(h: Dictionary, s: String, except: Dictionary) -> bool:
	var look := float(R["pilot"]["hold_lookahead_s"])
	for o in heroes:
		if not o["alive"]:
			continue
		for k in o["skills"]:
			if k == except:
				continue
			var gives := (k["def"].get("produces", []) as Array).has(s)
			for ap in k["applies"]:
				gives = gives or str(ap["state"]) == s
			for ai in k["ailments"]:
				gives = gives or str(ai["type"]) == s or (s == "freeze" and str(ai["type"]) == "chill")
			if not gives:
				continue
			if k["manual"] and float(k["cd_left"]) <= look:
				return true
			if not k["trigger"].is_empty() and float(k["energy"]) >= float(k["trigger"]["need"]) * 0.7:
				return true
		for p in o["procs"]:
			for dd in p.get("do", []):
				if str(dd.get("apply", "")) == s and str(p.get("on", "")) in ["hit", "crit", "tick", "consume", "spend", "cast"]:
					return true
	return false


func _squad_consumes(s: String) -> bool:
	for o in heroes:
		if not o["alive"]:
			continue
		for k in o["skills"]:
			if (k["def"].get("consumes", []) as Array).has(s):
				return true
			if k["fx"].has("exploit"):
				return true
		for p in o["procs"]:
			if (p.get("if", {}).get("target", []) as Array).has(s):
				return true
	return false


func _estimate_targets(h: Dictionary, k: Dictionary, e: Dictionary) -> int:
	var kind := str(k["shape"].get("kind", "single"))
	var rng_m := _skill_range(h, k)
	var d: float = (e["pos"] as Vector2).distance_to(h["pos"])
	match kind:
		"nova", "arc", "channel":
			return _enemies_within(h["pos"], _radius(h, k)) if d <= _radius(h, k) + 0.5 else 0
		"area", "zone", "trap":
			if d > rng_m + 1.0:
				return 0
			return _enemies_within(e["pos"], _radius(h, k))
		"self", "ally", "warcry":
			return 1
		"line":
			if d > float(k["shape"].get("length", 6.0)) + 1.0:
				return 0
			return maxi(1, _line_targets(h["pos"], e["pos"], float(k["shape"].get("length", 6.0)), 99).size())
		_:
			if d > rng_m + 0.5:
				return 0
			var n := 1 + mini(int(k["shape"].get("chain", 0)), _enemies_within(e["pos"], 5.0) - 1)
			n = maxi(n, mini(int(k["shape"].get("count", 1)), _enemies_within(e["pos"], 3.0)))
			return maxi(1, n)


func _skill_range(h: Dictionary, k: Dictionary) -> float:
	var s: Dictionary = k["shape"]
	if s.has("range"):
		return float(s["range"])
	match str(s.get("kind", "single")):
		"single":
			return float(R["hero"]["ranged_range"]) if (h["ranged"] and not (k["tags"] as Array).has("melee")) else float(R["hero"]["engage"]) + 0.3
		"projectile", "hitscan":
			return 11.0
		"line":
			return float(s.get("length", 6.0))
	return float(R["hero"]["engage"]) + 0.3


func _radius(h: Dictionary, k: Dictionary) -> float:
	return float(k["shape"].get("radius", 2.0)) * float(k["area_mul"])


# ================================================================================================ geometry helpers
func _enemy(i) -> Variant:
	if int(i) < 0 or int(i) >= enemies.size():
		return null
	var e = enemies[int(i)]
	return e if e["alive"] else null


func _nearest_enemy(p: Vector2, exclude: Array = []) -> Variant:
	var best = null
	var bd := 1e9
	for e in enemies:
		if e["alive"] and not exclude.has(e["i"]):
			var d := (e["pos"] as Vector2).distance_to(p)
			if d < bd:
				bd = d
				best = e
	return best


func _enemies_within(p: Vector2, r: float) -> int:
	var n := 0
	for e in enemies:
		if e["alive"] and (e["pos"] as Vector2).distance_to(p) <= r:
			n += 1
	return n


func _enemies_in(p: Vector2, r: float) -> Array:
	var out: Array = []
	for e in enemies:
		if e["alive"] and (e["pos"] as Vector2).distance_to(p) <= r:
			out.append(e)
	return out


func _enemies_with(s: String) -> int:
	var n := 0
	for e in enemies:
		if e["alive"] and _has_state(e, s):
			n += 1
	return n


func _allies_within(h: Dictionary, r: float) -> int:
	var n := 0
	for o in heroes:
		if o != h and o["alive"] and (o["pos"] as Vector2).distance_to(h["pos"]) <= r:
			n += 1
	return n


func _line_targets(from: Vector2, to: Vector2, length: float, max_n: int) -> Array:
	var dir := (to - from)
	if dir.length() < 0.01:
		dir = Vector2(1, 0)
	dir = dir.normalized()
	var w := float(R["geometry"]["line_width"])
	var list: Array = []
	for e in enemies:
		if not e["alive"]:
			continue
		var v: Vector2 = (e["pos"] as Vector2) - from
		var along := v.dot(dir)
		if along < -0.5 or along > length:
			continue
		var side := absf(v.cross(dir))
		if side <= w:
			list.append([along, e])
	list.sort_custom(func(a, b): return a[0] < b[0] if a[0] != b[0] else int(a[1]["i"]) < int(b[1]["i"]))
	var out: Array = []
	for x in list:
		if out.size() >= max_n:
			break
		out.append(x[1])
	return out


func _most_hurt(h: Dictionary, r: float) -> Variant:
	var best = null
	var bf := 2.0
	for o in heroes:
		if not o["alive"]:
			continue
		if o != h and h["flags"].has("lone_lantern"):
			continue
		if (o["pos"] as Vector2).distance_to(h["pos"]) > r and o != h:
			continue
		var f := float(o["hp"]) / float(o["max_hp"])
		if f < bf:
			bf = f
			best = o
	return best


# ================================================================================================ enemy
func _enemy_tick(e: Dictionary) -> void:
	# taunt / target
	var tgt = null
	if int(e["taunt_by"]) >= 0 and float(e["taunt_until"]) > t and heroes[int(e["taunt_by"])]["alive"]:
		tgt = heroes[int(e["taunt_by"])]
	else:
		var bd := 1e9
		for h in heroes:
			if h["alive"]:
				var d := (h["pos"] as Vector2).distance_to(e["pos"])
				if d < bd:
					bd = d
					tgt = h
	if tgt == null:
		return
	e["target"] = int(tgt["i"])
	if _has_state(e, "freeze", false) or float(e["stun"]) > t:
		e["moving"] = false
		return
	var role: Dictionary = R["monsters"][str(e["role"])]
	var slow := 1.0 - (float(R["states"]["chill"]["slow"]) if e["st"].has("chill") else 0.0)
	var d: float = (tgt["pos"] as Vector2).distance_to(e["pos"])
	var rr := float(role["range"])
	e["moving"] = false
	if d > rr:
		var step := minf(d - rr, float(role["move"]) * slow * dt)
		e["pos"] = (e["pos"] as Vector2) + ((tgt["pos"] as Vector2) - (e["pos"] as Vector2)).normalized() * step
		e["moving"] = step > 0.01
	# boss heavy blow with a telegraph (reactive window for evade/block skills)
	if e["boss"]:
		if not (e["windup"] as Dictionary).is_empty():
			if t >= float(e["windup"]["at"]):
				var wh = heroes[int(e["windup"]["hero"])]
				e["windup"] = {}
				if wh["alive"]:
					_monster_hit(e, wh, float(R["monsters"]["heavy_power"]), true)
			return
		e["heavy_t"] = float(e["heavy_t"]) - dt
		if float(e["heavy_t"]) <= 0.0 and d <= maxf(rr, 2.5):
			e["heavy_t"] = float(R["monsters"]["heavy_every"])
			e["windup"] = {"hero": int(tgt["i"]), "at": t + float(R["monsters"]["heavy_windup"])}
			# basic dodge (not a skill): the hero evades the telegraphed blow when the dodge is ready
			if not tgt["flags"].has("no_evade") and float(tgt["dodge_t"]) <= 0.0:
				tgt["dodge_t"] = float(R["hero"]["dodge_cd"])
				tgt["st"]["iframes"] = t + float(R["monsters"]["heavy_windup"]) + 0.2
			return
	e["attack_t"] = float(e["attack_t"]) - dt * slow
	if float(e["attack_t"]) <= 0.0 and d <= rr + 0.1:
		e["attack_t"] = float(role["interval"])
		_monster_hit(e, tgt, float(role["power"]), false)


func _separate() -> void:
	var spacing := float(R["density"][str(scenario.get("density", "normal"))])
	var gat := float(R["states"]["gathered"]["slot_radius"])
	var alive: Array = enemies.filter(func(e): return e["alive"])
	for a in alive.size():
		for b in range(a + 1, alive.size()):
			var ea = alive[a]
			var eb = alive[b]
			var want := spacing * 0.6
			if ea["st"].has("gathered") or eb["st"].has("gathered"):
				want = gat
			var v: Vector2 = (eb["pos"] as Vector2) - (ea["pos"] as Vector2)
			var d := v.length()
			if d < want:
				if d < 0.001:
					v = Vector2(0, 1)
					d = 0.001
				var push := (want - d) * 0.5
				ea["pos"] = (ea["pos"] as Vector2) - v / d * push
				eb["pos"] = (eb["pos"] as Vector2) + v / d * push


func _monster_hit(e: Dictionary, h: Dictionary, power: float, heavy: bool) -> void:
	if float(h["st"].get("iframes", -1.0)) > t:
		if heavy:
			_hero_evade(h, null)
		return
	# block: guarding stance / guarding / shield kit
	var block := 0.0
	if not h["flags"].has("no_block"):
		if float(h["st"].get("stance", -1.0)) > t:
			block = float(R["hero_states"]["guarding_block"])
		elif _hero_has(h, "guarding"):
			block = float(R["hero_states"].get("guarding_block_other", 30))
		elif (h["kit"] as Array).has("shield"):
			block = float(R["hero"]["shield_block_chance"])
	var roll := rng.randf() * 100.0
	if roll < block:
		h["block_t"] = t
		_event(h, "block", {"attacker": e})
		if float(h["st"].get("stance", -1.0)) > t:
			_stance_counter(h, e)
		return
	var key := "%d|%s|%s|%s" % [int(h["i"]), e["id"], "1" if heavy else "0", ",".join(_hero_state_tags(h))]
	var ex = hero_def_cache.get(key)
	if ex == null:
		var tags: Array = ["spell"] if e["magic"] else ["attack"]
		var atk := {"atk": float(e["atk"]), "matk": float(e["atk"]), "pen": float(e["atkb"]["pen"]),
			"crit_rate": float(e["atkb"]["crit_rate"]), "crit_damage": float(e["atkb"]["crit_damage"])}
		ex = Damage.expected({"power": 1.0, "tags": tags}, atk, _hero_defence(h), drules)
		hero_def_cache[key] = ex
	var crit := rng.randf() * 100.0 < float(ex["crit_chance"])
	_last_monster_crit = crit
	var amount := float(ex["crit_total"] if crit else ex["normal_total"]) * power
	if e["st"].has("hexed"):
		amount *= 1.0 - float(R["states"]["hexed"]["enemy_damage_less"])
	if h["flags"].has("lone_lantern"):
		pass
	_hero_damage(h, amount, e, false)


func _hero_defence(h: Dictionary) -> Dictionary:
	var tags := _hero_state_tags(h)
	var mods: Array = h["mods"]
	var s: Dictionary = h["sheet"]
	return {"def": Mods.apply(float(s.get("def", 0.0)), mods, "def", tags), "mdef": Mods.apply(float(s.get("mdef", 0.0)), mods, "mdef", tags),
		"crit_resist": float(s.get("crit_resist", 0.0)) + Mods.added(mods, "crit_resist", tags),
		"crit_guard": float(s.get("crit_guard", 0.0)) + Mods.added(mods, "crit_guard", tags),
		"damage_reduction": float(s.get("damage_reduction", 0.0)) + Mods.added(mods, "damage_reduction", tags),
		"flat_reduction": float(s.get("flat_reduction", 0.0))}


## Damage to a hero (shield first). attacker: the enemy (or null for self-damage). redirected: Martyr's Thread share.
func _hero_damage(h: Dictionary, amount: float, attacker, self_paid: bool) -> void:
	if not h["alive"] or amount <= 0.0:
		return
	# Martyr's Thread: 25% of damage to allies within 6 m comes to the martyr and counts as a block
	if attacker != null and not self_paid:
		for m in heroes:
			if m != h and m["alive"] and m["flags"].has("redirect") and (m["pos"] as Vector2).distance_to(h["pos"]) <= 6.0:
				var share := amount * float(m["flags"]["redirect"])
				amount -= share
				m["block_t"] = t
				_procs(m, "redirect", {"attacker": attacker})
				_hero_damage(m, share, attacker, true)
				break
	var had_shield := float(h["shield"]) > 0.0
	var absorbed := minf(float(h["shield"]), amount)
	h["shield"] = float(h["shield"]) - absorbed
	var rest := amount - absorbed
	if had_shield and float(h["shield"]) <= 0.0:
		# a shield given by an ally broke
		for o in heroes:
			if o["alive"]:
				_procs(o, "shield_break", {"attacker": attacker, "hero": h})
	h["dmg_taken"] = float(h["dmg_taken"]) + amount
	if rest <= 0.0:
		return
	h["hp"] = float(h["hp"]) - rest
	h["hurt_t"] = t
	_event(h, "hurt", {"attacker": attacker, "amount": rest, "frac": rest / float(h["max_hp"])})
	for o in heroes:
		if o != h and o["alive"]:
			_procs(o, "ally_hurt", {"attacker": attacker, "hero": h})
	if float(h["hp"]) <= 0.0:
		# Last Seal: once per wave saves an ally at 1 HP
		for o in heroes:
			if o["alive"] and float(o.get("last_seal_wave", -1)) != float(wave):
				for k in o["skills"]:
					if k["fx"].has("last_seal"):
						o["last_seal_wave"] = wave
						h["hp"] = 1.0
						_gain_shield(o, h, 0.15, "rune:last_seal")
						_heal(o, h, 0.1, "rune:last_seal", false)
						_link(o, "rune", "last_seal", "low_hp", "mend")
						_link(o, "rune", "last_seal", "low_hp", "shielded")
						_count_c("low_hp")
						return
		h["hp"] = 0.0
		h["alive"] = false
		h["deaths"] = int(h["deaths"]) + 1


func _stance_counter(h: Dictionary, e: Dictionary) -> void:
	for k in h["skills"]:
		if k["def"].has("stance") and float(k.get("stance_until", -1.0)) > t:
			var mul := 1.0
			if _hero_has(h, "shielded"):
				mul *= 1.5
				_count_c("shielded")
				_link(h, "skill", k["id"], "shielded", "block")
			_link(h, "skill", k["id"], "cast", "block")
			var cctx := {"cast_id": cast_seq, "skill": k, "triggered": false, "ins": {}, "outs": {}, "label": str(k["id"]), "targets": {},
				"mul": mul, "tags": (k["tags"] as Array).duplicate(), "remove": []}
			_strike(h, k, k["parts"][0], e, {"mul": mul, "ctx": cctx, "label": str(k["id"]), "part_index": 0})
			return


func _hero_evade(h: Dictionary, k) -> void:
	h["evade_t"] = t
	_event(h, "evade", {"skill": k})


# ================================================================================================ casting
func _cast(h: Dictionary, k: Dictionary, triggered: bool, opts: Dictionary) -> void:
	cast_seq += 1
	var cid := cast_seq
	var d: Dictionary = k["def"]
	var kind := str(k["shape"].get("kind", "single"))
	var e = _enemy(h["target"])
	if e == null:
		e = _nearest_enemy(h["pos"])
	if not triggered or not k["manual"]:
		pass
	if triggered:
		k["last_fire"] = t
	else:
		if int(k["charges_max"]) > 1:
			k["charges"] = int(k["charges"]) - 1
			if float(k["cd_left"]) <= 0.0:
				k["cd_left"] = float(k["cd_eff"])
		else:
			k["cd_left"] = float(k["cd_eff"])
	var lock := float(R["hero"]["cast_time"]) / maxf(0.5, float(h["cspeed"]))
	if k["fx"].has("windup") and not _hero_has(h, "still"):
		lock += float(k["fx"]["windup"])
	if d.has("windup") and not _hero_has(h, "still"):
		lock += float(d["windup"])
	if not triggered:
		h["lock"] = lock
	casts["%d|%s" % [int(h["i"]), k["id"]]] = int(casts.get("%d|%s" % [int(h["i"]), k["id"]], 0)) + 1
	if log_events and trace.size() < 4000:
		trace.append("%.1f h%d CAST %s%s grit=%d flow=%d ward=%d enemies=%d" % [t, int(h["i"]), k["id"], " (triggered)" if triggered else "",
			int(h["res"]["grit"]), int(h["res"]["flow"]), int(h["res"]["ward"]), enemies.filter(func(x): return x["alive"]).size()])
	var ctx := {"cast_id": cid, "skill": k, "triggered": triggered, "ins": {"cast": true}, "outs": {"cast": true},
		"label": str(k["id"]), "targets": {}, "mul": 1.0, "crit_add": 0.0, "pen_add": 0.0, "forced_crit": false,
		"extra_hits": 0, "radius_add": 0.0, "chain_add": 0, "pierce_add": 0, "stun": 0.0, "dur_add": 0.0,
		"stagger_all": false, "remove": [], "near_cast": false, "tags": (k["tags"] as Array).duplicate()}
	if triggered:
		ctx["tags"].append("triggered")
	# edge conduit: spells cast within 3 m count as melee + attack; farther 30% less
	if h["flags"].has("edge_conduit") and (k["tags"] as Array).has("spell") and e != null:
		if (e["pos"] as Vector2).distance_to(h["pos"]) <= 3.0:
			for tg in ["melee", "attack"]:
				if not ctx["tags"].has(tg):
					ctx["tags"].append(tg)
			ctx["near_cast"] = true
		else:
			ctx["mul"] = float(ctx["mul"]) * 0.7
	_event(h, "cast", {"cast_id": cid, "skill": k, "triggered": triggered, "runes_n": (k["runes"] as Array).size(), "basic": false})
	for o in heroes:
		if o != h and o["alive"] and (o["pos"] as Vector2).distance_to(h["pos"]) <= float(R["hero"]["ally_cast_m"]):
			_event(o, "ally_cast", {"from": h, "triggered": triggered})
	# Relay (rune): the next ally skill within 2 s deals more
	if k["fx"].has("relay"):
		for o in heroes:
			if o != h and o["alive"]:
				o["relay_until"] = t + float(k["fx"].get("relay_window", 2.0))
				o["relay_more"] = float(k["fx"]["relay"])
		_link(h, "rune", "relay", "cast", "ally_cast")
		_count_c("cast")
		_count_p("ally_cast")
		_procs(h, "cast", {"cast_id": cid, "skill": k, "rune": "relay", "triggered": triggered})
	if t <= float(h["relay_until"]):
		ctx["mul"] = float(ctx["mul"]) * (1.0 + float(h["relay_more"]))
		h["relay_until"] = -99.0
	# shield on cast (Brush Shield)
	if k["fx"].has("shield_on_cast"):
		_gain_shield(h, h, float(k["fx"]["shield_on_cast"]), "rune:brush_shield")
		_link(h, "rune", "brush_shield", "hit", "shielded")
		if int(k["fx"].get("ward_on_cast", 0)) > 0:
			_gain(h, "ward", int(k["fx"]["ward_on_cast"]), "rune:brush_shield")
	# Opening Stroke
	if k["fx"].has("opening") and not k.get("opened_wave", -1) == wave:
		k["opened_wave"] = wave
		ctx["mul"] = float(ctx["mul"]) * (1.0 + float(k["fx"]["opening"]))
		_count_c("wave_start")
		_link(h, "rune", "opening_stroke", "wave_start", "hit")
	# Gathered Breath (still): its more is a static rune mod; reading still removes the wind-up
	if k["fx"].has("rune_gathered_breath"):
		if _hero_has(h, "still"):
			_note_state(h, "still")
			_count_c("still")
			_link(h, "rune", "gathered_breath", "still", "hit")
	# Twin Charge reads flow: spending 2 flow refills a charge
	if k["fx"].has("flow_refill") and int(k["charges"]) < int(k["charges_max"]) and _res_avail(h, "flow") >= 2:
		_spend(h, "flow", 2, "rune:twin_charge")
		k["charges"] = int(k["charges"]) + 1
		_link(h, "rune", "twin_charge", "flow", "cast")
	# --- consumes / payoffs of the skill
	_payoffs(h, k, e, ctx)
	# --- delivery
	if str(k["shape"].get("move", "")) != "":
		_skill_move(h, k, e, ctx)
	var dmg_before := _hero_damage_total(h)
	match kind:
		"self":
			_self_skill(h, k, ctx)
		"ally":
			_ally_skill(h, k, ctx)
		"warcry":
			_warcry(h, k, ctx)
		"zone":
			_place_zone(h, k, e, ctx, opts)
		"trap":
			_place_trap(h, k, e, ctx, opts)
		"channel":
			_channel(h, k, ctx)
		_:
			if e != null:
				_deliver(h, k, e, ctx)
	# gives that are per cast (resources, guarding, dash events)
	_gives_per_cast(h, k, ctx)
	if _hero_damage_total(h) > dmg_before + 0.001:
		ctx["outs"]["hit"] = true
	_procs(h, "cast_end", {"cast_id": cid, "skill": k, "targets_n": (ctx["targets"] as Dictionary).size(), "tags": ctx["tags"], "triggered": triggered})
	# echo / endless echo repeats
	if k["fx"].has("repeat") and not triggered:
		var count := int(k["fx"].get("repeat_count", 1))
		for r in count:
			scheduled.append({"t": t + float(k["fx"].get("repeat_delay", 0.4)) * float(r + 1), "kind": "repeat", "hero": h["i"],
				"skill": k, "mul": float(k["fx"]["repeat"]), "rune": "endless_echo" if k["fx"].has("rune_endless_echo") else "echo"})
	# skill piece links: every consumed in x every produced out
	for i in ctx["ins"]:
		for o in ctx["outs"]:
			_link(h, "skill", k["id"], i, o)
	# chorus: the next slot also fires
	if triggered and k["trigger"].get("chorus", false):
		var idx := (h["skills"] as Array).find(k)
		var nxt = h["skills"][(idx + 1) % (h["skills"] as Array).size()]
		if nxt != k:
			_link(h, "rune", "chorus", "energy", "cast")
			_cast(h, nxt, true, {})


func _hero_damage_total(h: Dictionary) -> float:
	return float(h.get("dmg_done", 0.0))


func _payoffs(h: Dictionary, k: Dictionary, e, ctx: Dictionary) -> void:
	var d: Dictionary = k["def"]
	var ifs: Dictionary = d.get("if", {})
	for c in d.get("consumes", []):
		var pay: Dictionary = ifs.get(c, {})
		var active := false
		if Vocab.HOOK_ENEMY_STATES.has(c):
			if e != null and _has_state(e, c):
				active = true
				if c == "poison" and pay.has("per_stack"):
					var stacks := int(e["st"].get("poison", {}).get("stacks", 0))
					ctx["crit_add"] = float(ctx["crit_add"]) + float(pay["per_stack"].get("crit_rate", 0)) * stacks
					ctx["mul"] = float(ctx["mul"]) * (1.0 + float(pay["per_stack"].get("more", 0)) * stacks)
				if bool(pay.get("remove", false)):
					ctx["remove"].append(c)
		elif Vocab.HOOK_HERO_STATES.has(c):
			if c == "low_hp":
				for o in heroes:
					if o["alive"] and _hero_has(o, "low_hp"):
						active = true
			else:
				active = _hero_has(h, c)
		elif Vocab.HOOK_RESOURCES.has(c):
			var sp: Dictionary = d.get("spend", {})
			if not sp.is_empty() and str(sp["res"]) == c:
				var n := mini(_res_avail(h, c), int(sp["max"]))
				if n > 0:
					_spend(h, c, n, "skill:" + str(k["id"]))
					active = true
					var per: Dictionary = sp["per"]
					ctx["crit_add"] = float(ctx["crit_add"]) + float(per.get("crit_rate", 0)) * n
					ctx["radius_add"] = float(ctx["radius_add"]) + float(per.get("radius", 0)) * n
					ctx["mul"] = float(ctx["mul"]) * (1.0 + float(per.get("more", 0)) * n)
					ctx["dur_add"] = float(ctx["dur_add"]) + float(per.get("dur", 0)) * n
					ctx["spent_shield"] = float(per.get("shield", 0)) * n
					ctx["spent"] = n
		else:
			active = _consume_ready(h, k, c, e if e != null else {"st": {}})
			if c == "wave_start" and not ctx.get("preplace", false):
				active = active and false
			if c == "kill":
				active = false  # Rot Bloom: re-bloom handled on its own kills
		if not active:
			continue
		if Vocab.HOOK_HERO_STATES.has(c):
			_note_state(h, c)
		elif e != null and Vocab.HOOK_ENEMY_STATES.has(c):
			_note_enemy_state(h, e, c)
		if c != "kill":
			ctx["ins"][c] = true
			_count_c(c)
		ctx["mul"] = float(ctx["mul"]) * (1.0 + float(pay.get("more", 0)))
		ctx["crit_add"] = float(ctx["crit_add"]) + float(pay.get("crit_rate", 0))
		ctx["pen_add"] = float(ctx["pen_add"]) + float(pay.get("pen", 0))
		ctx["extra_hits"] = int(ctx["extra_hits"]) + int(pay.get("extra_hits", 0))
		ctx["radius_add"] = float(ctx["radius_add"]) + float(pay.get("radius", 0))
		ctx["chain_add"] = int(ctx["chain_add"]) + int(pay.get("chain", 0))
		ctx["pierce_add"] = int(ctx["pierce_add"]) + int(pay.get("pierce", 0))
		ctx["stun"] = maxf(float(ctx["stun"]), float(pay.get("stun", 0)))
		ctx["dur_add"] = float(ctx["dur_add"]) + float(pay.get("dur", 0))
		if bool(pay.get("forced_crit", false)):
			ctx["forced_crit"] = true
		if pay.has("cd_refund"):
			k["cd_left"] = float(k["cd_left"]) * (1.0 - float(pay["cd_refund"]))
			ctx["outs"]["cast"] = true
		if pay.has("max_hp_pct"):
			ctx["max_hp_pct"] = float(pay["boss_max_hp_pct"]) if e != null and e["boss"] else float(pay["max_hp_pct"])
		if pay.has("part"):
			ctx["part_only_more"] = int(pay["part"])
			ctx["mul"] = float(ctx["mul"]) / (1.0 + float(pay.get("more", 0)))
			ctx["part_more"] = float(pay.get("more", 0))
		if c in ["block", "evade"]:
			pass
	# removing consumed states happens on the primary target before the hits (payoff computed above)
	if e != null:
		for s in ctx["remove"]:
			_consume_state(h, e, s, ctx, "skill:" + str(k["id"]))
	if int(h["cast_flags"].get("stagger_all", -1)) == int(ctx["cast_id"]):
		ctx["stagger_all"] = true
	if ctx.get("spent", 0) and float(ctx.get("spent_shield", 0.0)) > 0.0:
		_gain_shield(h, h, float(ctx["spent_shield"]), "skill:" + str(k["id"]))
		ctx["outs"]["shielded"] = true


func _skill_move(h: Dictionary, k: Dictionary, e, ctx: Dictionary) -> void:
	var mv := str(k["shape"].get("move", ""))
	var before: Vector2 = h["pos"]
	match mv:
		"leap", "dash":
			if e != null:
				var v: Vector2 = (e["pos"] as Vector2) - before
				var reach := float(k["shape"].get("range", 6.0))
				var dist := minf(reach, maxf(0.0, v.length() - 1.0))
				h["pos"] = before + v.normalized() * dist if v.length() > 0.01 else before
		"back":
			var away = _nearest_enemy(before)
			if away != null:
				var v2: Vector2 = before - (away["pos"] as Vector2)
				if v2.length() < 0.01:
					v2 = Vector2(-1, 0)
				h["pos"] = before + v2.normalized() * 3.5
			if not h["flags"].has("no_evade"):
				h["st"]["iframes"] = t + float(k["shape"].get("iframes", 0.3))
		"ally":
			var w = null
			for o in heroes:
				if o != h and o["alive"] and _hero_has(o, "low_hp"):
					w = o
			if w == null:
				w = _most_hurt(h, 99.0)
			if w != null and w != h:
				h["pos"] = (w["pos"] as Vector2) + Vector2(-0.8, 0)
	var moved := (h["pos"] as Vector2).distance_to(before)
	h["moves"].append(moved)
	h["still_s"] = 0.0
	if mv in ["back"] and (k["def"].get("produces", []) as Array).has("evade") and not h["flags"].has("no_evade"):
		ctx["outs"]["evade"] = true
		_hero_evade(h, k)
	ctx["dash_end"] = true


func _deliver(h: Dictionary, k: Dictionary, e: Dictionary, ctx: Dictionary) -> void:
	var kind := str(k["shape"].get("kind", "single"))
	var targets: Array = []
	var r := _radius(h, k) + float(ctx["radius_add"])
	if k["fx"].has("narrow"):
		if not e["st"].has("gathered"):
			r *= float(k["fx"]["narrow"])
		else:
			_count_c("gathered")
			_link(h, "rune", "narrow_stroke", "gathered", "hit")
	if k["fx"].has("pull"):
		var center: Vector2 = h["pos"] if kind in ["nova", "arc"] else e["pos"]
		for x in _enemies_in(center, r + float(k["fx"]["pull"])):
			var v: Vector2 = center - (x["pos"] as Vector2)
			if v.length() > 0.5:
				x["pos"] = (x["pos"] as Vector2) + v.normalized() * minf(float(k["fx"]["pull"]), v.length() - 0.5)
			_apply_state(h, x, "gathered", {"src": "rune:undertow", "link": ["rune", "undertow", "hit", "gathered"]})
	match kind:
		"single":
			targets = [e]
		"nova", "arc":
			targets = _enemies_in(h["pos"], r + 0.6)
			if targets.is_empty():
				targets = [e]
		"area":
			if k["shape"].has("delay"):
				scheduled.append({"t": t + float(k["shape"]["delay"]), "kind": "area", "hero": h["i"], "skill": k,
					"pos": e["pos"], "r": r, "ctx": ctx})
				return
			targets = _enemies_in(e["pos"], r)
		"line":
			targets = _line_targets(h["pos"], e["pos"], float(k["shape"].get("length", 6.0)), 1 + int(k["shape"].get("pierce", 99)) + int(ctx["pierce_add"]))
			if targets.is_empty():
				targets = [e]
		"projectile", "hitscan":
			targets = _projectile_targets(h, k, e, ctx)
	_resolve_targets(h, k, targets, ctx)


func _projectile_targets(h: Dictionary, k: Dictionary, e: Dictionary, ctx: Dictionary) -> Array:
	var s: Dictionary = k["shape"]
	var pierce := int(s.get("pierce", 0)) + int(ctx["pierce_add"])
	if h["flags"].has("pierce_vs_mark") and e["st"].has("mark") and (k["tags"] as Array).has("projectile"):
		pierce += 1
	if h["flags"].has("painted_arrow") and (k["tags"] as Array).has("spell") and (k["tags"] as Array).has("projectile"):
		pierce += 1
	for nh in h["next_hits"]:
		if nh.has("pierce") and float(nh["until"]) >= t:
			pierce += int(nh["pierce"])
			nh["until"] = -1.0
	var chain := int(s.get("chain", 0)) + int(ctx["chain_add"])
	var count := mini(int(s.get("count", 1)), 12)
	var out: Array = []  # [enemy, mul, tag]
	var falloff := float(C.data.skill_rules().get("chain_falloff", 0.15))
	# projectile 0: primary line (pierce), then chains
	var line := _line_targets(h["pos"], e["pos"], _skill_range(h, k) + 2.0, 1 + pierce)
	if not line.has(e):
		line.push_front(e)
		if line.size() > 1 + pierce:
			line.pop_back()
	var hit_ids := []
	for x in line:
		out.append([x, 1.0, ""])
		hit_ids.append(x["i"])
	var last = line[line.size() - 1]
	for c in chain:
		var nx = _nearest_enemy(last["pos"], hit_ids)
		if nx == null or (nx["pos"] as Vector2).distance_to(last["pos"]) > float(R["geometry"]["chain_range"]):
			break
		out.append([nx, pow(1.0 - falloff, c + 1), "chain"])
		hit_ids.append(nx["i"])
		last = nx
	# extra projectiles (fan / volley): the nearest other enemies to the primary within 3 m, else wasted
	var near := _enemies_in(e["pos"], 3.0)
	near.sort_custom(func(a, b): return (a["pos"] as Vector2).distance_to(e["pos"]) < (b["pos"] as Vector2).distance_to(e["pos"]) if a["i"] != b["i"] else false)
	var pj := 1
	for x in near:
		if pj >= count:
			break
		if x == e:
			continue
		out.append([x, 1.0, "volley"])
		pj += 1
	# point blank: remaining fan pellets hit the primary when it stands within 4 m
	while pj < count and (e["pos"] as Vector2).distance_to(h["pos"]) <= 4.0:
		out.append([e, 1.0, "volley"])
		pj += 1
	return out


## targets: [enemy] or [[enemy, mul, tag]]
func _resolve_targets(h: Dictionary, k: Dictionary, targets: Array, ctx: Dictionary) -> void:
	var strikes := 0
	var cap := int(C.data.skill_rules().get("caps", {}).get("hits_per_cast", 24))
	var n_targets := 0
	for x in targets:
		n_targets += 1
	var per_target := 1.0
	if k["def"].has("per_target_more"):
		per_target = 1.0 + minf(float(k["def"]["per_target_cap"]), float(k["def"]["per_target_more"]) * float(n_targets))
	if k["fx"].has("crowd"):
		if n_targets <= 1:
			per_target *= 1.0 - float(k["fx"]["crowd_less"])
		else:
			per_target *= 1.0 + minf(float(k["fx"]["crowd_cap"]), float(k["fx"]["crowd"]) * float(n_targets - 1))
			if targets.any(func(x): return (x[0] if x is Array else x)["st"].has("gathered")):
				_count_c("gathered")
				_link(h, "rune", "crowd_breaker", "gathered", "hit")
	var first = targets[0][0] if not targets.is_empty() and targets[0] is Array else (targets[0] if not targets.is_empty() else null)
	for x in targets:
		var en: Dictionary = x[0] if x is Array else x
		var mul := float(x[1]) if x is Array else 1.0
		var tagx := str(x[2]) if x is Array else ""
		if not en["alive"]:
			continue
		for pi in (k["parts"] as Array).size():
			var p: Dictionary = k["parts"][pi]
			if p.has("radius") and en != first:
				pass
			var hits := int(p.get("hits", 1)) + (int(ctx["extra_hits"]) if en == first or not ctx.has("extra_first") else 0)
			if p.has("delay"):
				scheduled.append({"t": t + float(p["delay"]), "kind": "part", "hero": h["i"], "skill": k, "part": pi,
					"enemy": en["i"], "radius": float(p.get("radius", 0.0)), "ctx": ctx})
				continue
			for hh in hits:
				if strikes >= cap:
					break
				strikes += 1
				if float(k.get("weapon_part", 0.0)) > 0.0 and pi == (k["parts"] as Array).size() - 1:
					_strike(h, k, {"set": "phys", "power": float(k["weapon_part"]), "split": {"neutral": 1.0}, "weapon": true}, en,
						{"mul": mul * per_target * float(ctx["mul"]), "ctx": ctx, "label": str(ctx["label"]), "part_index": -1})
				_strike(h, k, p, en, {"mul": mul * per_target * float(ctx["mul"]), "ctx": ctx, "label": str(ctx["label"]), "part_index": pi, "tag": tagx})
			# a second part with its own radius (Anvil Toll's ringing pulse) hits everyone around the first target
			if p.has("radius") and en == first and pi > 0:
				for o in _enemies_in(first["pos"], float(p["radius"]) * float(k["area_mul"])):
					if o == first or targets.any(func(y): return (y[0] if y is Array else y) == o):
						continue
					_strike(h, k, p, o, {"mul": per_target * float(ctx["mul"]), "ctx": ctx, "label": str(ctx["label"]), "part_index": pi})
		ctx["targets"][en["i"]] = true
	# rune shapes on the primary hit
	if first != null:
		_rune_shapes(h, k, first, ctx)


## Fork, Burst Tip, Boomerang, Aftershock, Delayed Seal, Lingering Ink.
func _rune_shapes(h: Dictionary, k: Dictionary, first: Dictionary, ctx: Dictionary) -> void:
	var fx: Dictionary = k["fx"]
	if fx.has("fork") and not h["flags"].has("no_fork_chain"):
		var pieces := int(fx["fork"])
		var ex: Array = [first["i"]]
		var hit_n := 0
		for i in pieces:
			var nx = _nearest_enemy(first["pos"], ex)
			if nx == null or (nx["pos"] as Vector2).distance_to(first["pos"]) > float(R["geometry"]["fork_range"]):
				break
			ex.append(nx["i"])
			hit_n += 1
			_strike(h, k, k["parts"][k["parts"].size() - 1], nx, {"mul": float(ctx["mul"]) * (1.0 - float(fx["fork_less"])), "ctx": ctx, "label": "rune:" + _rune_id(k, ["fork", "thousand_strokes"])})
		_count_c("hit")
		if hit_n >= 1:
			for id in ex:
				if enemies[int(id)]["alive"]:
					_apply_state(h, enemies[int(id)], "gathered", {"src": "rune:fork"})
			_link(h, "rune", _rune_id(k, ["fork", "thousand_strokes"]), "hit", "gathered")
	if fx.has("burst_radius"):
		for o in _enemies_in(first["pos"], float(fx["burst_radius"])):
			_strike(h, k, k["parts"][k["parts"].size() - 1], o, {"mul": float(ctx["mul"]) * float(fx["burst_power"]), "ctx": ctx, "label": "rune:burst_tip"})
		_count_c("hit")
		_link(h, "rune", "burst_tip", "hit", "hit")
	if fx.has("boomerang"):
		var tgt = first
		for x in enemies:
			if x["alive"] and x["st"].has("mark") and (x["pos"] as Vector2).distance_to(h["pos"]) <= 12.0:
				tgt = x
				_count_c("mark")
				_link(h, "rune", "boomerang", "mark", "hit")
				break
		if tgt["alive"]:
			_strike(h, k, k["parts"][k["parts"].size() - 1], tgt, {"mul": float(ctx["mul"]) * float(fx["boomerang"]), "ctx": ctx, "label": "rune:boomerang"})
	if fx.has("aftershock"):
		scheduled.append({"t": t + float(fx.get("aftershock_delay", 0.5)), "kind": "aftershock", "hero": h["i"], "skill": k,
			"pos": first["pos"], "r": _radius(h, k) * float(fx.get("aftershock_radius", 1.5)), "mul": float(fx["aftershock"]), "ctx": ctx})
	if fx.has("seal"):
		scheduled.append({"t": t + float(fx.get("seal_delay", 1.5)), "kind": "seal", "hero": h["i"], "skill": k, "enemy": first["i"],
			"mul": float(fx["seal"]), "ctx": ctx})
	if fx.has("pool"):
		h["zones"].append({"pos": first["pos"], "r": _radius(h, k), "until": t + float(fx["pool"]), "next": t + 1.0, "pulse": 1.0,
			"skill": k, "power": float(fx.get("pool_power", 0.15)), "pool": true, "label": "rune:lingering_ink", "pulses": 0})
		_link(h, "rune", "lingering_ink", "hit", "still")


func _rune_id(k: Dictionary, ids: Array) -> String:
	for r in k["runes"]:
		if ids.has(r["id"]):
			return str(r["id"])
	return str(ids[0])


## One damage hit of part `p` of skill k (or a basic: k = null) on enemy `en`: the roll (_strike_roll), then the
## landing (_strike_land: damage, runes, states, events). The real fight (logic/build/live_fight.gd) runs the two halves
## around the game's own basic-attack hit.
func _strike(h: Dictionary, k, p: Dictionary, en: Dictionary, o: Dictionary) -> float:
	if not en["alive"]:
		return 0.0
	return _strike_land(h, k, p, en, o, _strike_roll(h, k, p, en, o))


## The amount and crit of one hit (one crit draw from the fight RNG; next-hit buffs are spent here).
## Returns {amount, crit, tags, set, label, exploited, nh_apply}.
func _strike_roll(h: Dictionary, k, p: Dictionary, en: Dictionary, o: Dictionary) -> Dictionary:
	var ctx: Dictionary = o.get("ctx", {})
	var basic := k == null
	var tags: Array = (ctx.get("tags", []) as Array).duplicate() if not ctx.is_empty() else ((k["tags"] as Array).duplicate() if k != null else [])
	if basic:
		tags = o["tags"]
	var set := "magic" if str(p.get("set", "phys")) == "mag" else "physical"
	if bool(p.get("weapon", false)):
		tags = ["attack", "melee" if (h["kit"] as Array).has("melee") else "projectile"]
		if ctx.get("triggered", false):
			tags.append("triggered")
	var hs := _hero_state_tags(h)
	var ktags: Array = h["kit"]
	var all_tags: Array = tags.duplicate()
	all_tags.append_array(hs)
	all_tags.append_array(ktags)
	var mods: Array = [] if basic else (k["static_mods"] as Array).duplicate()
	if not basic and p.has("set") and set == "physical" and k["fx"].has("more_phys"):
		mods.append({"stat": "damage", "kind": "more", "value": float(k["fx"]["more_phys"])})
	if ctx.get("triggered", false):
		mods.append({"stat": "damage", "kind": "more", "value": float(C.data.skill_rules().get("triggered_more", -0.2))})
	var crit_add := float(ctx.get("crit_add", 0.0))
	var pen_add := float(ctx.get("pen_add", 0.0))
	var forced := bool(ctx.get("forced_crit", false))
	var runtime := float(o.get("mul", 1.0))
	if ctx.has("part_only_more") and int(o.get("part_index", -9)) == int(ctx["part_only_more"]):
		if _has_state(en, "shock"):
			runtime *= 1.0 + float(ctx["part_more"])
	var cannot := bool(k["cannot_crit"]) if not basic else false
	if h["flags"].has("crit_to_pen"):
		cannot = true
	# next-hit buffs (Long Stride, Still Breath, Spellstrike, Answering Blow)
	var nh_apply := ""
	for nh in h["next_hits"]:
		if float(nh["until"]) < t:
			continue
		var ta: Array = nh.get("tags_any", [])
		if not ta.is_empty() and not ta.any(func(x): return tags.has(x)):
			continue
		if nh.has("pierce"):
			continue
		pen_add += float(nh.get("pen", 0))
		crit_add += float(nh.get("crit_rate", 0))
		runtime *= 1.0 + float(nh.get("more", 0))
		if bool(nh.get("forced_crit", false)):
			forced = true
		if nh.has("apply"):
			nh_apply = str(nh["apply"])
		nh["until"] = -1.0
	# hero flags
	var fl: Dictionary = h["flags"]
	if fl.has("crit_per_poison"):
		crit_add += float(fl["crit_per_poison"]) * float(en["st"].get("poison", {}).get("stacks", 0))
	if fl.has("execution_eye") and (en["st"].has("stagger") or en["st"].has("broken")) and float(en["hp"]) < float(en["max_hp"]) * float(fl["execution_eye"]):
		forced = true
	if fl.has("momentum"):
		var moved := 0.0
		for m in h["moves"]:
			moved += float(m)
		runtime *= 1.0 + minf(0.4, float(fl["momentum"]) * moved)
	if fl.has("hit_less"):
		runtime *= 1.0 - float(fl["hit_less"])
	if fl.has("shot_practice") and basic and tags.has("projectile") and en["st"].has("mark"):
		runtime *= 1.0 + float(fl["shot_practice"])
	if fl.has("fine_line"):
		var over := 5.0 + float(h["static_crit"]) + crit_add - float(en["prof"].get("crit_guard", 0.0)) - 100.0
		if over > 0.0:
			mods.append({"stat": "crit_damage", "kind": "add", "value": snappedf(over * 1.5, 5.0)})
	if crit_add != 0.0:
		mods.append({"stat": "crit_rate", "kind": "add", "value": snappedf(crit_add, 1.0)})
	if pen_add != 0.0:
		mods.append({"stat": "pen", "kind": "add", "value": pen_add})
	# runtime rune payoffs
	if not basic:
		var fx: Dictionary = k["fx"]
		if fx.has("finisher"):
			runtime *= (1.0 + float(fx["finisher"])) if float(en["hp"]) < float(en["max_hp"]) * 0.35 else (1.0 - float(fx["finisher_less"]))
		if fx.has("giant"):
			runtime *= (1.0 + float(fx["giant"])) if (en["boss"] or en["elite"]) else (1.0 - float(fx["giant_less"]))
	# states on the target
	var st_tags := _state_tags(en)
	var target_mods: Array = []
	if en["st"].has("broken"):
		target_mods.append({"stat": "def", "kind": "more", "value": -float(R["states"]["broken"]["def_less"])})
		target_mods.append({"stat": "mdef", "kind": "more", "value": -float(R["states"]["broken"]["def_less"])})
	if en["st"].has("hexed"):
		target_mods.append({"stat": "mdef", "kind": "more", "value": -float(R["states"]["hexed"]["mdef_less"])})
	if en["st"].has("mark"):
		runtime *= 1.0 + float(R["states"]["mark"]["more"])
	if en["st"].has("shock"):
		runtime *= 1.0 + float(en["st"]["shock"].get("value", R["states"]["shock"]["taken"]))
	if en["st"].has("stagger") and tags.has("heavy"):
		runtime *= 1.0 + float(R["states"]["stagger"]["heavy_more"])
	# Exploit: consume the highest-value state for more
	var exploited := ""
	if not basic and k["fx"].has("exploit"):
		for s in EXPLOIT_ORDER:
			if en["st"].has(s):
				exploited = s
				break
		if exploited != "":
			runtime *= 1.0 + float(k["fx"]["exploit"])
	var power := float(p.get("power", 1.0))
	var hit := {"power": 1.0, "split": p.get("split", {"neutral": 1.0}), "tags": tags + hs + ktags, "set": set, "mods": mods, "cannot_crit": cannot}
	var key := "%d|%s|%s|%s|%s|%s|%s|%s" % [int(h["i"]), str(k["id"]) if not basic else "basic", str(o.get("part_index", 0)), set,
		en["id"], ",".join(st_tags), ",".join(hs), _mods_key(mods) + ("w" if p.get("weapon", false) else "") + ",".join(tags)]
	var ex = cache.get(key)
	if ex == null:
		var target: Dictionary = (en["prof"] as Dictionary).duplicate()
		target["tags"] = (en["prof"]["tags"] as Array) + st_tags
		target["mods"] = target_mods
		ex = Damage.expected(hit, h["atk"], target, drules)
		cache[key] = ex
	var chance := float(ex["crit_chance"])
	if forced and not cannot:
		chance = 100.0
	var crit := rng.randf() * 100.0 < chance
	var amount := float(ex["crit_total"] if crit else ex["normal_total"]) * power * runtime
	if crit and forced and float(ex["crit_chance"]) <= 0.0:
		amount = float(ex["normal_total"]) * power * runtime * maxf(1.0, (150.0 + float(h["atk"]["crit_damage"]) - float(en["prof"].get("crit_resist", 0.0))) / 100.0)
	if ctx.has("max_hp_pct"):
		amount += float(en["max_hp"]) * float(ctx["max_hp_pct"])
		ctx.erase("max_hp_pct")
	amount = maxf(1.0, amount)
	return {"amount": amount, "crit": crit, "tags": tags, "set": set, "label": str(o.get("label", "basic")), "exploited": exploited,
		"nh_apply": nh_apply}


## The landing of a rolled hit `r` (_strike_roll): deals it (unless o.dealt: the real fight already took the HP), then
## first-hit bookkeeping, Exploit, element memory, on-hit runes and gives, events, kill. Returns the amount.
func _strike_land(h: Dictionary, k, p: Dictionary, en: Dictionary, o: Dictionary, r: Dictionary) -> float:
	var ctx: Dictionary = o.get("ctx", {})
	var basic: bool = k == null
	var amount := float(r["amount"])
	var crit: bool = r["crit"]
	var tags: Array = r["tags"]
	var set := str(r["set"])
	var exploited := str(r["exploited"])
	var nh_apply := str(r["nh_apply"])
	var label := str(r["label"])
	if not bool(o.get("dealt", false)):
		_deal(h, en, amount, label, crit)
	h["dmg_done"] = float(h.get("dmg_done", 0.0)) + amount
	if not ctx.is_empty():
		ctx["outs"]["hit"] = true
		if crit:
			ctx["outs"]["crit"] = true
	# first hit bookkeeping
	var first_hit: bool = not en["first_hit_by"].has(h["i"])
	en["first_hit_by"][h["i"]] = true
	var hctx := {"target": en, "tags": tags, "crit": crit, "basic": basic, "triggered": ctx.get("triggered", false),
		"cast_id": ctx.get("cast_id", -1), "skill": k, "first_hit": first_hit, "amount": amount, "proc": o.get("proc", false),
		"part": "attack" if set == "physical" else "spell", "dual": (not basic) and _is_dual(k), "label": label,
		"ctx": ctx, "distance": (en["pos"] as Vector2).distance_to(h["pos"])}
	if exploited != "" and en["alive"]:
		_consume_state(h, en, exploited, ctx, "rune:exploit")
		_link(h, "rune", "exploit", exploited, "consume")
	# element memory
	for el in (p.get("split", {}) as Dictionary):
		if el != "neutral":
			h["last_element"] = el
	if not basic:
		for to in k["convert"]:
			h["last_element"] = to
	# ailments and applies from the skill's runes and gives (main part only)
	if not basic and not bool(p.get("weapon", false)) and en["alive"]:
		_on_hit_runes(h, k, en, hctx, ctx, crit, amount)
	if nh_apply != "" and en["alive"]:
		_apply_state(h, en, nh_apply, {"src": "next_hit"})
	if not basic and ctx.get("stagger_all", false) and en["alive"]:
		_apply_state(h, en, "stagger", {"src": "spent_fury"})
	if float(ctx.get("stun", 0.0)) > 0.0 and en["alive"]:
		_stun(en, float(ctx["stun"]))
	# events
	_event(h, "hit", hctx)
	if crit:
		_event(h, "crit", hctx)
	for oh in heroes:
		if oh != h and oh["alive"] and en["st"].has("mark"):
			_procs(oh, "ally_hit", {"target": en, "from": h})
	if not en["alive"]:
		_on_kill(h, en, hctx)
	return amount


func _is_dual(k: Dictionary) -> bool:
	var sets := {}
	for p in k["parts"]:
		sets[p["set"]] = true
	if float(k.get("weapon_part", 0.0)) > 0.0:
		sets["phys"] = true
	return sets.size() >= 2


func _mods_key(mods: Array) -> String:
	var s := ""
	for m in mods:
		s += "%s%s%.2f%s;" % [m.get("stat", ""), m.get("kind", ""), float(m.get("value", 0.0)), m.get("to", m.get("type", ""))]
	return s.md5_text() if s.length() > 64 else s


func _state_tags(en: Dictionary) -> Array:
	var out: Array = []
	for s in Vocab.HOOK_ENEMY_STATES:
		if _has_state(en, s):
			out.append(s)
	return out


## Removes `amount` HP from enemy `en` (crit: shown only; the real fight overrides this to hit the real monster).
func _deal(h: Dictionary, en: Dictionary, amount: float, label: String, _crit: bool = false) -> void:
	en["hp"] = float(en["hp"]) - amount
	var key := "%d|%s" % [int(h["i"]), label]
	dmg[key] = float(dmg.get(key, 0.0)) + amount
	if float(en["hp"]) <= 0.0:
		en["hp"] = 0.0
		en["alive"] = false


func _on_hit_runes(h: Dictionary, k: Dictionary, en: Dictionary, hctx: Dictionary, ctx: Dictionary, crit: bool, amount: float) -> void:
	var fx: Dictionary = k["fx"]
	if not ctx.has("ins"):
		ctx["ins"] = {}
		ctx["outs"] = {}
	# ailments (one draw each, always drawn)
	var sc := float(h["atk"].get("status_chance", 0.0)) + Mods.added(h["mods"], "status_chance", ctx.get("tags", k["tags"]))
	if h["flags"].has("prismatic_eye") and crit:
		sc += float(h["flags"]["prismatic_eye"]) * 100.0
	var sres := float(en["prof"].get("status_resist", {}).get("all", 0.0))
	for ai in k["ailments"]:
		var roll := rng.randf() * 100.0
		if roll < float(ai["chance"]) + sc - sres:
			var st := str(ai["type"])
			var opts := {"src": "rune:" + str(ai["rune"]), "amount": amount, "value": float(ai.get("value", 0.0)), "crit": crit, "outs": {},
				"link": ["rune", str(ai["rune"]), "hit", st]}
			if st == "chill" and fx.has("freeze_dur"):
				opts["freeze_dur"] = float(fx["freeze_dur"])
			if st == "shock" and fx.has("shock_taken"):
				opts["value"] = float(fx["shock_taken"])
			if st == "poison" and fx.has("poison_max"):
				opts["max_stacks"] = int(fx["poison_max"])
			_apply_state(h, en, st, opts)
	for ap in k["applies"]:
		if bool(ap.get("first_hit", false)) and en["st"].has(ap["state"]):
			continue
		var roll2 := rng.randf() * 100.0
		if roll2 < float(ap["chance"]):
			var o2 := {"src": "rune:" + str(ap["rune"]), "link": ["rune", str(ap["rune"]), "hit", str(ap["state"])]}
			if fx.has("taunt_dur") and str(ap["state"]) == "taunted":
				o2["dur"] = float(fx["taunt_dur"])
			if fx.has("hex_dur") and str(ap["state"]) == "hexed":
				o2["dur"] = float(fx["hex_dur"])
			_apply_state(h, en, str(ap["state"]), o2)
			if str(ap["rune"]) == "provoke":
				h["st"]["guarding"] = maxf(float(h["st"].get("guarding", -1.0)), t + float(fx.get("guard_dur", 2.0)))
				_count_p("guarding")
				_link(h, "rune", "provoke", "hit", "guarding")
	if fx.has("knockback"):
		var v: Vector2 = (en["pos"] as Vector2) - (h["pos"] as Vector2)
		if v.length() > 0.01:
			en["pos"] = (en["pos"] as Vector2) + v.normalized() * float(fx["knockback"])
		if rng.randf() * 100.0 < float(fx.get("wall_stagger", 0)):
			_apply_state(h, en, "stagger", {"src": "rune:keep_away", "link": ["rune", "keep_away", "hit", "stagger"]})
	if fx.has("leech"):
		var lmul := 2.0 if _hero_has(h, "low_hp") else 1.0
		if lmul > 1.0:
			_count_c("low_hp")
			_link(h, "rune", "ink_leech", "low_hp", "mend")
		_heal_flat(h, h, amount * float(fx["leech"]) * lmul, "rune:ink_leech")
	if fx.has("twin_hue"):
		var any_ail := false
		for a in Vocab.AILMENTS:
			any_ail = any_ail or en["st"].has(a)
		if any_ail and rng.randf() < 0.3:
			_count_c("ailment")
			var order := ["burn", "chill", "shock", "poison"]
			var mine := "burn"
			for el in ["fire", "frost", "storm", "blight"]:
				if (k["tags"] as Array).has(el):
					mine = ELEMENT_AILMENT[el]
			_apply_state(h, en, order[(order.find(mine) + 1) % 4], {"src": "rune:twin_hue", "amount": amount, "value": 0.3})
			_link(h, "rune", "twin_hue", "ailment", "hit")
	# the skill's own gives (state applications)
	var gives: Dictionary = k["def"].get("give", {})
	var pi := int(hctx.get("part_index", -1))
	for s in gives:
		if not Vocab.HOOK_ENEMY_STATES.has(s):
			continue
		var g: Dictionary = gives[s]
		if g.has("part") and int(g["part"]) != int(hctx.get("ctx", {}).get("_pi", -99)) and false:
			continue
		if g.has("if") and not ctx["ins"].has(str(g["if"])) and not _has_state(en, str(g["if"])):
			continue
		if bool(g.get("primary", false)) and en != _enemy(h["target"]):
			continue
		if g.has("every_pulses"):
			continue
		if g.has("chance") and rng.randf() * 100.0 >= float(g["chance"]):
			continue
		var opts3 := {"src": "skill:" + str(k["id"]), "amount": amount, "outs": ctx["outs"], "stacks": int(g.get("stacks", 1)) + (int(k["def"].get("if", {}).get("hasted", {}).get("stacks", 0)) if ctx["ins"].has("hasted") else 0),
			"dur_add": float(ctx.get("dur_add", 0.0)) if s == "hexed" else 0.0}
		if s == "freeze":
			opts3["force_freeze"] = true
		if _apply_state(h, en, s, opts3):
			ctx["outs"][s] = true


func _on_kill(h: Dictionary, en: Dictionary, hctx: Dictionary) -> void:
	h["kill_t"] = t
	var ctx: Dictionary = hctx.get("ctx", {})
	if not ctx.is_empty():
		ctx["outs"]["kill"] = true
	_event(h, "kill", hctx)
	var k = hctx.get("skill")
	if k != null:
		# Spreading Rot: ailments of a dying enemy spread r4
		if k["fx"].has("spread"):
			var spread_n := 0
			for o in _enemies_in(en["pos"], float(k["fx"]["spread"])):
				for a in Vocab.AILMENTS:
					if en["st"].has(a):
						_apply_state(h, o, a, {"src": "rune:spreading_rot", "value": float(en["st"][a].get("value", 0.3)), "amount": float(en["st"][a].get("dps", 10.0)) * 3.0})
						spread_n += 1
			if spread_n > 0:
				_count_c("kill")
				_link(h, "rune", "spreading_rot", "kill", "ailment")
		# Rot Bloom re-blooms once on a kill inside it
		if k["def"].get("if", {}).get("kill", {}).get("rebloom", false) and not ctx.get("rebloomed", false) and not ctx.is_empty():
			ctx["rebloomed"] = true
			_count_c("kill")
			ctx["ins"]["kill"] = true
			for o in _enemies_in(en["pos"], _radius(h, k)):
				_strike(h, k, k["parts"][0], o, {"mul": 1.0, "ctx": ctx, "label": str(k["id"]), "part_index": 0})


func _gives_per_cast(h: Dictionary, k: Dictionary, ctx: Dictionary) -> void:
	var gives: Dictionary = k["def"].get("give", {})
	var n := (ctx["targets"] as Dictionary).size()
	for s in gives:
		var g: Dictionary = gives[s]
		match s:
			"grit", "ward", "flow":
				if g.has("per_targets"):
					var amt := n / int(g["per_targets"]) if int(g["per_targets"]) > 1 else n
					if g.has("cap"):
						amt = mini(amt, int(g["cap"]))
					# "at least N when the cast read <hook>" (Wide Reap: 1 grit whenever it hits a gathered target)
					if g.has("min_if") and ctx["ins"].has(str(g["min_if"])):
						amt = maxi(amt, int(g.get("min", 1)))
					if amt > 0:
						_gain(h, s, amt, "skill:" + str(k["id"]))
						ctx["outs"][s] = true
				elif g.has("n"):
					_gain(h, s, int(g["n"]), "skill:" + str(k["id"]))
					ctx["outs"][s] = true
				elif g.has("every_hits"):
					var hits := int(k["parts"][0].get("hits", 1)) + int(ctx["extra_hits"])
					var amt2 := hits / int(g["every_hits"])
					if amt2 > 0:
						_gain(h, s, amt2, "skill:" + str(k["id"]))
						ctx["outs"][s] = true
				elif g.has("per_crits"):
					if ctx["outs"].has("crit"):
						_gain(h, s, 1, "skill:" + str(k["id"]))
						ctx["outs"][s] = true
			"guarding":
				h["st"]["guarding"] = maxf(float(h["st"].get("guarding", -1.0)), t + float(g.get("dur", 1.0)))
				_count_p("guarding")
				ctx["outs"]["guarding"] = true
			"near_ally":
				h["st"]["near_ally"] = t + float(g.get("dur", 3.0))
				_count_p("near_ally")
				ctx["outs"]["near_ally"] = true
	if ctx.get("dash_end", false):
		h["dash_t"] = t
		ctx["outs"]["dash_end"] = true
		_event(h, "dash_end", {"skill": k, "triggered": ctx["triggered"], "target": _enemy(h["target"])})
	if (k["def"].get("produces", []) as Array).has("evade") and str(k["shape"].get("move", "")) == "dash" and str(k["id"]) == "ink_step":
		pass
	if str(k["id"]) == "ink_step" or str(k["id"]) == "feint_step":
		if not h["flags"].has("no_evade"):
			h["st"]["iframes"] = t + float(k["shape"].get("iframes", 0.3))
			ctx["outs"]["evade"] = true
			_hero_evade(h, k)
	if str(k["id"]) == "vaulting_spear" and not h["flags"].has("no_evade"):
		ctx["outs"]["evade"] = true
	if str(k["id"]) == "snap_shot" and not h["flags"].has("no_evade"):
		ctx["outs"]["evade"] = true


# ---------------------------------------------------------------------------------------------- non-standard deliveries
func _self_skill(h: Dictionary, k: Dictionary, ctx: Dictionary) -> void:
	if k["def"].has("stance"):
		var dur := float(k["shape"].get("duration", 2.5)) * float(k["dur_mul"])
		k["stance_until"] = t + dur
		h["st"]["stance"] = t + dur
		h["st"]["guarding"] = maxf(float(h["st"].get("guarding", -1.0)), t + dur)
		_count_p("guarding")
		ctx["outs"]["guarding"] = true
		for x in _enemies_in(h["pos"], float(k["shape"].get("radius", 4.0))):
			if _apply_state(h, x, "taunted", {"src": "skill:" + str(k["id"]), "dur": dur}):
				ctx["outs"]["taunted"] = true
		if ctx["ins"].has("shielded"):
			pass
		ctx["outs"]["block"] = true  # stance blocks (counted when hits are actually blocked: block event)
	# Ink Step and other self-moves: handled by move + gives


func _ally_skill(h: Dictionary, k: Dictionary, ctx: Dictionary) -> void:
	var buff: Dictionary = k["def"].get("buff", {})
	var who := str(buff.get("who", "most_hurt"))
	var target = h
	match who:
		"most_hurt":
			target = _most_hurt(h, 9.0)
		"hurt_recent":
			var best = null
			var bt := -99.0
			for o in heroes:
				if o["alive"] and float(o["hurt_t"]) > bt:
					bt = float(o["hurt_t"])
					best = o
			target = best if best != null else h
		"frailest":
			var bm := 1e9
			for o in heroes:
				if o != h and o["alive"] and float(o["max_hp"]) < bm:
					bm = float(o["max_hp"])
					target = o
	if target == null:
		target = h
	var more := float(ctx["mul"])
	if buff.has("heal"):
		var lowb := _hero_has(target, "low_hp")
		var pct := float(buff["heal"]) * (1.4 if lowb else 1.0)
		_heal(h, target, pct * more, "skill:" + str(k["id"]), true)
		ctx["outs"]["mend"] = true
		_share(h, k, ctx, "heal", pct)
	if buff.has("shield"):
		_gain_shield(h, target, float(buff["shield"]) * more, "skill:" + str(k["id"]))
		ctx["outs"]["shielded"] = true
		if k["def"].get("give", {}).has("ward"):
			_gain(h, "ward", 1, "skill:" + str(k["id"]))
			ctx["outs"]["ward"] = true
		_share(h, k, ctx, "shield", float(buff["shield"]))
	if buff.has("link"):
		var dur := float(buff.get("dur", 6.0)) + float(ctx.get("dur_add", 0.0))
		target["st"]["linked_to"] = h["i"]
		target["st"]["link_until"] = t + dur
		h["link_taken"] = 0.0
		ctx["outs"]["hurt"] = true


func _share(h: Dictionary, k: Dictionary, ctx: Dictionary, what: String, pct: float) -> void:
	if not k["fx"].has("share"):
		return
	var n := int(k["fx"]["share"])
	var got := 0
	for o in heroes:
		if got >= n:
			break
		if o == h or not o["alive"] or (o["pos"] as Vector2).distance_to(h["pos"]) > float(k["fx"].get("share_range", 6.0)):
			continue
		got += 1
		if what == "heal":
			_heal(h, o, pct * float(k["fx"]["share_power"]), "rune:shared_ink", true)
		else:
			_gain_shield(h, o, pct * float(k["fx"]["share_power"]), "rune:shared_ink")
	if got > 0:
		_count_c("near_ally")
		_link(h, "rune", "shared_ink", "near_ally", "mend")


func _warcry(h: Dictionary, k: Dictionary, ctx: Dictionary) -> void:
	var buff: Dictionary = k["def"].get("buff", {})
	var r := float(k["shape"].get("radius", 8.0))
	if buff.has("haste"):
		var n := 0
		for o in heroes:
			if o["alive"] and (o["pos"] as Vector2).distance_to(h["pos"]) <= r:
				_haste(o, float(buff["haste"]) * float(k["dur_mul"]))
				if o != h:
					n += 1
					_event(o, "ally_cast", {"from": h, "triggered": ctx["triggered"]})
		ctx["outs"]["hasted"] = true
		ctx["outs"]["ally_cast"] = true
		_share(h, k, ctx, "shield", 0.0)
	if buff.has("taunt"):
		var n2 := 0
		var dur := float(buff["taunt"]) * float(k["dur_mul"]) + float(ctx.get("dur_add", 0.0))
		for x in _enemies_in(h["pos"], r):
			if _apply_state(h, x, "taunted", {"src": "skill:" + str(k["id"]), "dur": dur}):
				n2 += 1
		if n2 > 0:
			ctx["outs"]["taunted"] = true
			_gain(h, "ward", mini(n2, int(k["def"]["give"]["ward"].get("cap", 3))), "skill:" + str(k["id"]))
			ctx["outs"]["ward"] = true


func _place_zone(h: Dictionary, k: Dictionary, e, ctx: Dictionary, opts: Dictionary) -> void:
	var pos: Vector2 = e["pos"] if e != null else (h["pos"] as Vector2) + Vector2(4, 0)
	var buff: Dictionary = k["def"].get("buff", {})
	if buff.has("heal_ps"):
		pos = (h["pos"] as Vector2) + Vector2(2, 0)
	var dur := float(k["shape"].get("duration", 4.0)) * float(k["dur_mul"])
	var z := {"pos": pos, "r": _radius(h, k) + float(ctx["radius_add"]), "until": t + dur, "next": t + 0.05,
		"pulse": float(k["shape"].get("pulse", 0.5)), "skill": k, "ctx": ctx, "pulses": 0, "label": str(k["id"]),
		"heal": buff.has("heal_ps")}
	h["zones"].append(z)
	if buff.has("heal_ps"):
		for o in heroes:
			if o["alive"]:
				o["st"]["near_ally"] = t + dur
		_count_p("near_ally")
		ctx["outs"]["near_ally"] = true


func _place_trap(h: Dictionary, k: Dictionary, e, ctx: Dictionary, opts: Dictionary) -> void:
	var pos: Vector2
	if opts.get("preplace", false):
		pos = Vector2(float(R["geometry"]["spawn_distance"]) * 0.45, 0.0)
		ctx["ins"]["wave_start"] = true
		_count_c("wave_start")
	elif e != null:
		pos = e["pos"]
	else:
		pos = (h["pos"] as Vector2) + Vector2(5, 0)
	var arm := float(k["shape"].get("arm", 1.0)) * (float(h["flags"].get("trap_arm", 1.0)) if h["flags"].has("trap_arm") else 1.0)
	h["traps"].append({"pos": pos, "r": _radius(h, k), "armed": t + arm, "skill": k, "ctx": ctx, "wave_trap": opts.get("preplace", false)})


func _channel(h: Dictionary, k: Dictionary, ctx: Dictionary) -> void:
	var dur := float(k["shape"].get("duration", 2.5)) + float(ctx.get("dur_add", 0.0))
	var pulse := float(k["shape"].get("pulse", 0.5))
	var n := int(round(dur / pulse))
	for i in n:
		scheduled.append({"t": t + pulse * float(i), "kind": "pulse", "hero": h["i"], "skill": k, "ctx": ctx, "last": i == n - 1})
	h["lock"] = dur


func _zones_tick() -> void:
	for h in heroes:
		if not h["alive"]:
			continue
		var keep: Array = []
		for z in h["zones"]:
			if float(z["until"]) < t:
				continue
			keep.append(z)
			if float(z["next"]) > t + 0.0001:
				continue
			z["next"] = float(z["next"]) + float(z["pulse"])
			z["pulses"] = int(z["pulses"]) + 1
			var k: Dictionary = z["skill"]
			if z.get("heal", false):
				var buff: Dictionary = k["def"]["buff"]
				var chilled := 0
				for x in _enemies_in(z["pos"], float(z["r"]) + 3.0):
					if _has_state(x, "chill"):
						chilled += 1
				chilled = mini(chilled, int(buff.get("cap_chilled", 3)))
				if chilled > 0:
					_count_c("chill")
					_link(h, "skill", k["id"], "chill", "mend")
				var pct := (float(buff["heal_ps"]) + float(buff["per_chilled"]) * chilled) * float(z["pulse"])
				for o in heroes:
					if o["alive"]:
						_heal(h, o, pct, "skill:" + str(k["id"]), false)
				_link(h, "skill", k["id"], "cast", "near_ally")
				continue
			if z.get("pool", false):
				for x in _enemies_in(z["pos"], float(z["r"])):
					_strike(h, k, k["parts"][0], x, {"mul": float(z["power"]) / maxf(0.01, float(k["parts"][0]["power"])) * float(k["parts"][0]["power"]) / maxf(0.01, float(k["parts"][0]["power"])), "label": "rune:lingering_ink", "proc": true})
				continue
			var ctx: Dictionary = z["ctx"]
			var gathered_in := false
			for x in _enemies_in(z["pos"], float(z["r"])):
				gathered_in = gathered_in or x["st"].has("gathered")
				_strike(h, k, k["parts"][0], x, {"mul": float(ctx["mul"]), "ctx": ctx, "label": str(z["label"]), "part_index": 0})
				var gv: Dictionary = k["def"].get("give", {})
				if gv.has("freeze") and gv["freeze"].has("every_pulses") and int(z["pulses"]) % int(gv["freeze"]["every_pulses"]) == 0 and x["alive"]:
					if _apply_state(h, x, "freeze", {"src": "skill:" + str(k["id"]), "force_freeze": true}):
						_link(h, "skill", k["id"], "cast", "freeze")
				if gv.has("energy"):
					_energy_all(h, float(gv["energy"]["n"]), "skill:" + str(k["id"]), false)
					_link(h, "skill", k["id"], "gathered" if x["st"].has("gathered") else "cast", "energy")
			for i in ctx["ins"]:
				for o in ctx["outs"]:
					_link(h, "skill", k["id"], i, o)
		h["zones"] = keep
		var tkeep: Array = []
		for tr in h["traps"]:
			if float(tr["armed"]) > t:
				tkeep.append(tr)
				continue
			var inside := _enemies_in(tr["pos"], float(tr["r"]))
			if inside.is_empty():
				if wave_clear_t < 0.0:
					tkeep.append(tr)
				continue
			var k2: Dictionary = tr["skill"]
			var ctx2: Dictionary = tr["ctx"]
			ctx2["wave_trap"] = tr["wave_trap"]
			if inside.any(func(x): return x["st"].has("gathered")):
				ctx2["ins"]["gathered"] = true
				_count_c("gathered")
			for x in inside:
				for pi in (k2["parts"] as Array).size():
					_strike(h, k2, k2["parts"][pi], x, {"mul": float(ctx2["mul"]), "ctx": ctx2, "label": str(k2["id"]), "part_index": pi})
				if x["alive"]:
					for s in k2["def"].get("give", {}):
						if Vocab.HOOK_ENEMY_STATES.has(s) and _apply_state(h, x, s, {"src": "skill:" + str(k2["id"])}):
							ctx2["outs"][s] = true
			for i in ctx2["ins"]:
				for o in ctx2["outs"]:
					_link(h, "skill", k2["id"], i, o)
		h["traps"] = tkeep


func _do_scheduled(s: Dictionary) -> void:
	var h: Dictionary = heroes[int(s["hero"])]
	if not h["alive"]:
		return
	var k: Dictionary = s["skill"]
	match str(s["kind"]):
		"repeat":
			var e = _enemy(h["target"])
			if e == null:
				e = _nearest_enemy(h["pos"])
			if e == null:
				return
			var ctx := {"cast_id": cast_seq + 1, "skill": k, "triggered": false, "ins": {"hit": true}, "outs": {}, "label": "rune:" + str(s["rune"]),
				"targets": {}, "mul": float(s["mul"]), "crit_add": 0.0, "pen_add": 0.0, "forced_crit": false, "extra_hits": 0,
				"radius_add": 0.0, "chain_add": 0, "pierce_add": 0, "stun": 0.0, "dur_add": 0.0, "remove": [], "tags": (k["tags"] as Array).duplicate()}
			cast_seq += 1
			if str(k["shape"].get("kind", "")) in ["zone", "trap", "channel", "self", "ally", "warcry"]:
				return
			_deliver(h, k, e, ctx)
			_link(h, "rune", str(s["rune"]), "hit", "hit")
			_count_c("hit")
		"area":
			var ctx2: Dictionary = s["ctx"]
			var list := _enemies_in(s["pos"], float(s["r"]))
			_resolve_targets(h, k, list, ctx2)
			_gives_per_cast(h, k, {"targets": ctx2["targets"], "outs": ctx2["outs"], "extra_hits": 0, "triggered": ctx2["triggered"]})
			for i in ctx2["ins"]:
				for o in ctx2["outs"]:
					_link(h, "skill", k["id"], i, o)
		"part":
			var en = _enemy(s["enemy"])
			var ctx3: Dictionary = s["ctx"]
			var p: Dictionary = k["parts"][int(s["part"])]
			if en == null:
				return
			var tg: Array = [en]
			if float(s["radius"]) > 0.0:
				tg = _enemies_in(en["pos"], float(s["radius"]))
			for x in tg:
				_strike(h, k, p, x, {"mul": float(ctx3["mul"]), "ctx": ctx3, "label": str(k["id"]), "part_index": int(s["part"])})
			for i in ctx3["ins"]:
				for o in ctx3["outs"]:
					_link(h, "skill", k["id"], i, o)
		"aftershock":
			var any := false
			for x in _enemies_in(s["pos"], float(s["r"])):
				var was: bool = x["st"].has("stagger")
				var mul := float(s["mul"]) * (2.0 if was else 1.0)
				_strike(h, k, k["parts"][0], x, {"mul": mul, "label": "rune:aftershock", "proc": true})
				if was and x["alive"]:
					_count_c("stagger")
					_apply_state(h, x, "stagger", {"src": "rune:aftershock"})
					any = true
			if any:
				_link(h, "rune", "aftershock", "stagger", "stagger")
		"seal":
			var en2 = _enemy(s["enemy"])
			if en2 == null:
				return
			_strike(h, k, k["parts"][k["parts"].size() - 1], en2, {"mul": float(s["mul"]), "label": "rune:delayed_seal", "proc": true})
			_count_p("consume")
			_event(h, "consume", {"target": en2, "state": "seal", "triggered": false})
			if en2["alive"]:
				_apply_state(h, en2, "stagger", {"src": "rune:delayed_seal"})
			_link(h, "rune", "delayed_seal", "hit", "consume")
			_link(h, "rune", "delayed_seal", "hit", "stagger")
		"pulse":
			var ctx4: Dictionary = s["ctx"]
			for x in _enemies_in(h["pos"], _radius(h, k)):
				_strike(h, k, k["parts"][0], x, {"mul": float(ctx4["mul"]), "ctx": ctx4, "label": str(k["id"]), "part_index": 0})
				if x["alive"] and k["def"].get("give", {}).has("bleed") and rng.randf() * 100.0 < float(k["def"]["give"]["bleed"].get("chance", 100)):
					if _apply_state(h, x, "bleed", {"src": "skill:" + str(k["id"]), "amount": 30.0}):
						ctx4["outs"]["bleed"] = true
				ctx4["targets"][x["i"]] = true
			var e5 = _enemy(h["target"])
			if e5 != null:
				_move_to(h, e5["pos"], 1.0)
			if s.get("last", false):
				_procs(h, "cast_end", {"cast_id": ctx4["cast_id"], "skill": k, "targets_n": (ctx4["targets"] as Dictionary).size(), "tags": ctx4["tags"]})
				for i in ctx4["ins"]:
					for o in ctx4["outs"]:
						_link(h, "skill", k["id"], i, o)


func _basic(h: Dictionary, e: Dictionary) -> void:
	var ranged: bool = h["ranged"]
	var interval := float(R["hero"]["basic_interval"]["ranged" if ranged else "melee"])
	if _hero_has(h, "hasted"):
		interval /= 1.0 + float(R["hero_states"]["hasted"]["speed"])
	h["basic_t"] = interval
	var tags: Array
	var set := "phys"
	if h["focus"]:
		tags = ["spell", "projectile", "single"]
		set = "mag"
	elif ranged:
		tags = ["attack", "projectile", "single"]
	else:
		tags = ["attack", "melee", "single"]
	var power := float(R["hero"]["basic_power"]["ranged" if ranged else "melee"])
	_strike(h, null, {"set": set, "power": power, "split": {"neutral": 1.0}}, e, {"tags": tags, "label": "basic", "mul": 1.0})


# ================================================================================================ states
func _has_state(e: Dictionary, s: String, counts_as: bool = true) -> bool:
	if e["st"].has(s):
		return true
	if counts_as and COUNTS_AS_ELEMENT.has(s):
		for x in COUNTS_AS_ELEMENT:
			if e["st"].has(x) and e["st"][x].get("one_hue", false):
				return true
	return false


func _stun(e: Dictionary, s: float) -> void:
	if e["boss"]:
		if float(e["ctrl_immune"]) > t:
			return
		e["ctrl_immune"] = t + float(R["monsters"]["boss_control_immunity_s"])
		s *= 0.4
	e["stun"] = maxf(float(e["stun"]), t + s)


## Applies enemy state `s` from hero h. opts: src, link [layer, id, in, out], dur, value, amount, stacks, max_stacks,
## freeze_dur, force_freeze. Returns true when applied. Raises `apply` (+ `ailment` for ailments).
func _apply_state(h: Dictionary, e: Dictionary, s: String, opts: Dictionary) -> bool:
	if not e["alive"]:
		return false
	var S: Dictionary = R["states"].get(s, {})
	var dur := float(opts.get("dur", S.get("dur", 3.0))) + float(opts.get("dur_add", 0.0))
	if s == "stagger" and h["flags"].has("stagger_dur"):
		dur *= 1.0 + float(h["flags"]["stagger_dur"])
	if Vocab.AILMENTS.has(s):
		dur *= Mods.multiplier(h["mods"], "duration", ["ailment"])
	var one_hue: bool = h["flags"].has("one_hue")
	match s:
		"freeze":
			if e["boss"]:
				if float(e["ctrl_immune"]) > t:
					return false
				e["ctrl_immune"] = t + float(R["monsters"]["boss_control_immunity_s"])
				dur = float(S.get("boss_dur", 0.4))
			else:
				dur = float(opts.get("freeze_dur", S.get("dur", 1.0)))
			e["st"]["freeze"] = {"until": t + dur, "src": h["i"]}
		"chill":
			var cl: Array = e["chills"]
			cl.append({"t": t, "hero": h["i"], "link": opts.get("link", []), "outs": opts.get("outs", null)})
			while not cl.is_empty() and t - float(cl[0]["t"]) > float(R["states"]["chill_window"]):
				cl.pop_front()
			e["st"]["chill"] = {"until": t + dur, "src": h["i"], "one_hue": one_hue}
			if cl.size() >= int(R["states"]["chill_to_freeze"]):
				# every chill source in the window shares the freeze (3 chills from any pieces freeze)
				var sources: Array = cl.duplicate()
				cl.clear()
				var froze: bool = not e["boss"] or float(e["ctrl_immune"]) <= t
				if froze:
					for c in sources:
						if int(c["hero"]) == int(h["i"]) and not (c["link"] as Array).is_empty():
							var cl2: Array = c["link"]
							_link(h, str(cl2[0]), str(cl2[1]), str(cl2[2]), "freeze")
						if c["outs"] != null:
							c["outs"]["freeze"] = true
				_count_p("chill")
				_event(h, "apply", {"target": e, "state": "chill"})
				_event(h, "ailment", {"target": e, "state": "chill", "crit": opts.get("crit", false)})
				var fo := {"src": opts.get("src", ""), "freeze_dur": float(opts.get("freeze_dur", 1.0))}
				if opts.has("link"):
					var l: Array = opts["link"]
					_link(h, str(l[0]), str(l[1]), str(l[2]), "chill")
				if opts.has("outs"):
					opts["outs"]["chill"] = true
				_apply_state(h, e, "freeze", fo)
				return true
		"poison":
			var cur: Dictionary = e["st"].get("poison", {"stacks": 0, "dps": 0.0})
			var mx := int(opts.get("max_stacks", S.get("max_stacks", 10)))
			var add := int(opts.get("stacks", 1))
			var per := float(opts.get("amount", 20.0)) * float(S.get("dot", 0.3)) / float(S.get("dur", 4.0))
			e["st"]["poison"] = {"until": t + dur, "stacks": mini(mx, int(cur["stacks"]) + add), "src": h["i"],
				"dps_each": maxf(float(cur.get("dps_each", 0.0)), per), "label": opts.get("src", ""), "one_hue": one_hue, "next": t + 1.0}
		"burn", "bleed":
			var val := float(opts.get("value", S.get("dot", 0.4)))
			if val <= 0.0:
				val = float(S.get("dot", 0.4))
			var dps := float(opts.get("amount", 20.0)) * val / maxf(1.0, dur)
			var old: Dictionary = e["st"].get(s, {})
			if not old.is_empty() and float(old.get("dps", 0.0)) > dps and float(old["until"]) > t:
				old["until"] = maxf(float(old["until"]), t + dur)
			else:
				e["st"][s] = {"until": t + dur, "dps": dps, "src": h["i"], "label": opts.get("src", ""), "one_hue": one_hue, "next": t + 1.0, "value": val}
		"shock":
			var v := float(opts.get("value", S.get("taken", 0.15)))
			if v > 1.0 or v <= 0.0:
				v = float(S.get("taken", 0.15))
			e["st"]["shock"] = {"until": t + dur, "src": h["i"], "value": v, "one_hue": one_hue}
		"taunted":
			e["st"]["taunted"] = {"until": t + dur, "src": h["i"]}
			e["taunt_by"] = h["i"]
			e["taunt_until"] = t + dur
		"stagger":
			e["st"]["stagger"] = {"until": t + dur, "src": h["i"]}
			_stun(e, float(S.get("stun", 0.3)))
		"hexed":
			e["st"]["hexed"] = {"until": t + dur, "src": h["i"]}
		_:
			e["st"][s] = {"until": t + dur, "src": h["i"]}
	_count_p(s)
	if opts.has("outs"):
		opts["outs"][s] = true
	if opts.has("link"):
		var l2: Array = opts["link"]
		_link(h, str(l2[0]), str(l2[1]), str(l2[2]), str(l2[3]))
	var ev := {"target": e, "state": s, "crit": opts.get("crit", false), "triggered": false}
	_event(h, "apply", ev)
	if Vocab.AILMENTS.has(s):
		_event(h, "ailment", ev)
	return true


func _consume_state(h: Dictionary, e: Dictionary, s: String, ctx: Dictionary, src: String) -> void:
	var real := s
	if not e["st"].has(s):
		for x in COUNTS_AS_ELEMENT:
			if e["st"].has(x) and e["st"][x].get("one_hue", false):
				real = x
				break
	e["st"].erase(real)
	if real == "poison":
		pass
	_count_c(s)
	if not ctx.is_empty():
		ctx["outs"]["consume"] = true
	var trig := bool(ctx.get("triggered", false))
	_event(h, "consume", {"target": e, "state": s, "triggered": trig, "src": src})
	for o in heroes:
		if o != h and o["alive"] and (o["pos"] as Vector2).distance_to(h["pos"]) <= 6.0:
			for k in o["skills"]:
				if not k["trigger"].is_empty() and str(k["trigger"]["event"]) == "consume" and k["trigger"].has("squad_range"):
					_trigger_gain(o, k, {"triggered": trig})


func _dots_tick() -> void:
	var tickd := float(R["states"]["dot_tick"])
	for e in enemies:
		if not e["alive"]:
			continue
		for s in (e["st"] as Dictionary).keys():
			var st: Dictionary = e["st"][s]
			if float(st["until"]) <= t:
				e["st"].erase(s)
				if s == "taunted" and int(e["taunt_by"]) >= 0:
					e["taunt_by"] = -1
				continue
			if not s in ["burn", "bleed", "poison"]:
				continue
			if float(st.get("next", 0.0)) > t:
				continue
			st["next"] = float(st.get("next", t)) + tickd
			var h: Dictionary = heroes[int(st["src"])]
			var amount := 0.0
			if s == "poison":
				amount = float(st.get("dps_each", 0.0)) * int(st["stacks"]) * tickd
			else:
				amount = float(st.get("dps", 0.0)) * tickd
				if s == "bleed":
					if e["moving"]:
						amount *= float(R["states"]["bleed"]["moving_mul"])
					if h["flags"].has("bleed_vs_stagger") and e["st"].has("stagger"):
						amount *= float(h["flags"]["bleed_vs_stagger"])
			if h["flags"].has("dot_more"):
				amount *= 1.0 + float(h["flags"]["dot_more"])
			if amount <= 0.0:
				continue
			var label := "dot:" + str(st.get("label", s))
			_deal(h, e, amount, label)
			h["dmg_done"] = float(h.get("dmg_done", 0.0)) + amount
			if h["alive"] and h["flags"].has("dot_hit"):
				var c := int(h["counters"].get("dot_hit_" + str(int(t)), 0))
				if c < int(h["flags"]["dot_hit"]):
					h["counters"]["dot_hit_" + str(int(t))] = c + 1
					_procs(h, "dot", {})
					_event(h, "hit", {"target": e, "tags": ["ailment"], "crit": false, "basic": false, "triggered": false, "cast_id": -1, "skill": null, "first_hit": false, "amount": amount, "proc": true, "part": "", "dual": false, "ctx": {}})
			if not e["alive"]:
				_on_kill(h, e, {"target": e, "skill": null, "ctx": {}})
				break


# ================================================================================================ resources / heals
func _res_cap(h: Dictionary, r: String) -> int:
	var cap := int(R["resources"]["cap"])
	if r == "grit" and h["flags"].has("grit_cap"):
		cap += int(h["flags"]["grit_cap"])
	return cap


func _res_avail(h: Dictionary, r: String) -> int:
	var n := int(h["res"].get(r, 0))
	if r == "ward":
		for o in heroes:
			if o != h and o["alive"] and o["flags"].has("share_ward"):
				n += int(o["res"]["ward"])
	return n


func _gain(h: Dictionary, r: String, n: int, src: String) -> void:
	if n <= 0:
		return
	h["res"][r] = mini(_res_cap(h, r), int(h["res"][r]) + n)
	if r == "flow":
		h["flow_t"] = t
	for i in n:
		_count_p(r)


func _spend(h: Dictionary, r: String, n: int, src: String) -> void:
	var left := n
	var own := mini(left, int(h["res"][r]))
	h["res"][r] = int(h["res"][r]) - own
	left -= own
	if left > 0 and r == "ward":
		for o in heroes:
			if left > 0 and o != h and o["alive"] and o["flags"].has("share_ward"):
				var take := mini(left, int(o["res"]["ward"]))
				o["res"]["ward"] = int(o["res"]["ward"]) - take
				left -= take
	for i in n - left:
		_count_c(r)
	_procs(h, "spend", {"res": r, "spent": n - left})


func _heal(h: Dictionary, target: Dictionary, pct: float, src: String, own_cast: bool) -> void:
	if not target["alive"]:
		return
	if target != h and target["flags"].has("no_ally_heal"):
		return
	var amount := pct * float(target["max_hp"]) * float(h["heal_power"])
	if h["flags"].has("heal_low_more") and _hero_has(target, "low_hp"):
		amount *= 1.0 + float(h["flags"]["heal_low_more"])
	_heal_flat(h, target, amount, src, own_cast)


func _heal_flat(h: Dictionary, target: Dictionary, amount: float, src: String, own_cast: bool = false) -> void:
	if target["flags"].has("heal_recv_less"):
		amount *= 1.0 - float(target["flags"]["heal_recv_less"])
	var before := float(target["hp"])
	target["hp"] = minf(float(target["max_hp"]), before + amount)
	var real := float(target["hp"]) - before
	h["healed"] = float(h["healed"]) + real
	_count_p("mend")
	_event(h, "mend", {"target_hero": target, "own_cast": own_cast, "amount": real})


func _gain_shield(h: Dictionary, target: Dictionary, pct: float, src: String) -> void:
	if not target["alive"]:
		return
	var amount := pct * float(target["max_hp"]) * float(h["shield_power"])
	var cap := float(target["max_hp"]) * float(R["hero"]["shield_cap_frac"])
	var new := float(target["shield"]) + amount
	if new > cap:
		_procs(h, "shield_overflow", {})
		new = cap
	target["shield"] = new
	h["shielded_amt"] = float(h["shielded_amt"]) + amount
	_count_p("shielded")


func _haste(h: Dictionary, s: float) -> void:
	h["st"]["hasted"] = maxf(float(h["st"].get("hasted", -1.0)), t + s)
	_count_p("hasted")


func _energy_all(h: Dictionary, n: float, src: String, from_triggered: bool) -> void:
	for k in h["skills"]:
		if not k["trigger"].is_empty():
			k["energy"] = float(k["energy"]) + n * float(h["energy_mul"])
			_count_p("energy")


func _trigger_gain(h: Dictionary, k: Dictionary, ev: Dictionary) -> void:
	var tr: Dictionary = k["trigger"]
	if bool(ev.get("triggered", false)):
		var allow: bool = str(tr["event"]) == "consume" and h["flags"].has("triggered_consume")
		if not allow:
			energy_gain_log["from_triggered_rejected"] = int(energy_gain_log["from_triggered_rejected"]) + 1
			return
	var g := float(tr["gain"])
	if tr.get("per_weight", false):
		var tg = ev.get("target")
		g *= 3.0 if tg != null and tg["boss"] else (2.0 if tg != null and tg["elite"] else 1.0)
	if tr.get("per_hp_frac", false):
		g *= float(ev.get("frac", 0.05))
	g *= float(tr["tier_mul"]) * float(h["energy_mul"])
	k["energy"] = minf(float(k["trigger"]["need"]) * 1.5, float(k["energy"]) + g)
	energy_gain_log["accepted"] = int(energy_gain_log["accepted"]) + 1
	_count_c(str(tr["event"]))
	_count_p("energy")
	_link(h, "rune", str(tr["rune"]), str(tr["event"]), "energy")


func _fire_trigger(h: Dictionary, k: Dictionary) -> void:
	var e = _enemy(h["target"])
	if e == null:
		e = _nearest_enemy(h["pos"])
	var damaging := not (k["parts"] as Array).is_empty()
	if e == null and damaging:
		return
	var need := float(k["trigger"]["need"])
	trigger_log.append({"t": t, "hero": h["i"], "skill": k["id"], "energy": float(k["energy"]), "need": need, "last": float(k["last_fire"])})
	k["energy"] = float(k["energy"]) - need
	if bool(k["trigger"].get("refund", false)):
		k["energy"] = float(k["energy"]) + float(R["trigger"]["t3_refund"])
	_count_c("energy")
	var key := "%d|%s" % [int(h["i"]), k["id"]]
	triggers[key] = int(triggers.get(key, 0)) + 1
	_link(h, "rune", str(k["trigger"]["rune"]), "energy", "cast")
	_link(h, "rune", str(k["trigger"]["rune"]), str(k["trigger"]["event"]), "cast")
	_procs(h, "trigger", {"skill": k})
	_cast(h, k, true, {})


# ================================================================================================ events and procs
func _event(h: Dictionary, ev: String, ctx: Dictionary) -> void:
	if not h["alive"]:
		return
	if Vocab.HOOK_EVENTS.has(ev):
		_count_p(ev)
	if log_events and trace.size() < 4000:
		trace.append("%.1f h%d %s%s" % [t, int(h["i"]), ev, (" " + str(ctx.get("state", ""))) if ctx.has("state") else ""])
	if depth > MAX_DEPTH:
		return
	depth += 1
	for k in h["skills"]:
		if not k["trigger"].is_empty() and str(k["trigger"]["event"]) == ev and not k["trigger"].has("squad_range") or \
				(not k["trigger"].is_empty() and str(k["trigger"]["event"]) == ev and ev == "consume"):
			_trigger_gain(h, k, ctx)
	_procs(h, ev, ctx)
	depth -= 1


func _procs(h: Dictionary, on: String, ctx: Dictionary) -> void:
	if not h["alive"]:
		return
	for p in h["procs"]:
		if str(p["on"]) != on:
			continue
		if not _proc_if(h, p, ctx):
			continue
		var key := str(p["node"]) + ":" + str(p.get("counter", on + str(p.get("pi", 0))))
		if p.has("icd"):
			if t - float(h["icd"].get(key, -99.0)) < float(p["icd"]) - 0.0001:
				continue
		if p.get("once_per_cast", false):
			var ck := key + "#cast"
			if int(h["icd"].get(ck, -1)) == int(ctx.get("cast_id", -2)):
				continue
			h["icd"][ck] = int(ctx.get("cast_id", -2))
		if p.has("every") and on != "tick":
			var c := int(h["counters"].get(key, 0)) + 1
			h["counters"][key] = c
			if c % int(p["every"]) != 0:
				continue
		if p.has("every") and on == "tick":
			if t - float(h["icd"].get(key + "#tick", -99.0)) < float(p["every"]) - 0.0001:
				continue
			h["icd"][key + "#tick"] = t
		if p.has("per_target_every"):
			var tg = ctx.get("target")
			if tg == null:
				continue
			var pk := key + "@" + str(tg["i"]) + "@" + str(wave)
			var c2 := int(h["per_target"].get(pk, 0)) + 1
			h["per_target"][pk] = c2
			if c2 % int(p["per_target_every"]) != 0:
				continue
		if p.has("chance"):
			if rng.randf() * 100.0 >= float(p["chance"]):
				continue
		h["icd"][key] = t
		var did := _proc_do(h, p, ctx)
		if not did:
			continue
		for l in (p["links"] if p.has("links") else [p.get("link", ["", ""])]):
			if str(l[0]) != "":
				_count_c(str(l[0]))
			_link(h, "tree", str(p["node"]), str(l[0]) if str(l[0]) != "" else "-", str(l[1]) if str(l[1]) != "" else "-")


func _proc_if(h: Dictionary, p: Dictionary, ctx: Dictionary) -> bool:
	var c: Dictionary = p.get("if", {})
	if c.is_empty():
		return true
	var tags: Array = ctx.get("tags", [])
	var tg = ctx.get("target")
	for key in c:
		var v = c[key]
		match key:
			"tags":
				for x in v:
					if not tags.has(x):
						return false
			"tags_any":
				if not (v as Array).any(func(x): return tags.has(x)):
					return false
			"target":
				if tg == null:
					return false
				for x in v:
					# a consume event still sees the state it just removed (Wilting: consuming on a hexed enemy)
					if not _has_state(tg, x) and str(ctx.get("state", "")) != str(x):
						return false
				for x in v:
					_note_enemy_state(h, tg, x)
			"target_any":
				if tg == null or not (v as Array).any(func(x): return _has_state(tg, x)):
					return false
			"hero":
				for x in v:
					if not _hero_has(h, x):
						return false
				for x in v:
					_note_state(h, x)
			"crit":
				if bool(ctx.get("crit", false)) != bool(v):
					return false
			"basic":
				if bool(ctx.get("basic", false)) != bool(v):
					return false
			"first_hit":
				if bool(ctx.get("first_hit", false)) != bool(v):
					return false
			"triggered":
				if bool(ctx.get("triggered", false)) != bool(v):
					return false
			"state":
				if str(ctx.get("state", "")) != str(v):
					return false
			"state_any":
				if not (v as Array).has(str(ctx.get("state", ""))):
					return false
			"res":
				if str(ctx.get("res", "")) != str(v):
					return false
			"spent_min":
				if int(ctx.get("spent", 0)) < int(v):
					return false
			"min_targets":
				if int(ctx.get("targets_n", 0)) < int(v):
					return false
			"hurt_frac":
				if float(ctx.get("frac", 0.0)) < float(v):
					return false
			"attacker":
				var a = ctx.get("attacker")
				if a == null:
					return false
				for x in v:
					if not _has_state(a, x):
						return false
			"boss_or_elite":
				if tg == null or not (tg["boss"] or tg["elite"]):
					return false
			"target_hp_below":
				if tg == null or float(tg["hp"]) >= float(tg["max_hp"]) * float(v):
					return false
			"still_s":
				if float(h["still_s"]) < float(v) and not _hero_has(h, "still"):
					return false
				_note_state(h, "still")
			"runes_min":
				if int(ctx.get("runes_n", 0)) < int(v):
					return false
			"ally_near":
				if _allies_within(h, float(v)) < 1:
					return false
			"in_zone":
				if (h["zones"] as Array).is_empty():
					return false
			"dual":
				if bool(ctx.get("dual", false)) != bool(v):
					return false
			"part":
				if str(ctx.get("part", "")) != str(v):
					return false
			"kit_any":
				if not (v as Array).any(func(x): return (h["kit"] as Array).has(x)):
					return false
			"distance_min":
				if float(ctx.get("distance", 0.0)) < float(v):
					return false
			"enemy_any":
				var found := false
				for e in enemies:
					if e["alive"]:
						for x in v:
							found = found or e["st"].has(x)
				if not found:
					return false
			"zone_chilled":
				var zc := false
				for z in h["zones"]:
					for x in _enemies_in(z["pos"], float(z["r"]) + 2.0):
						zc = zc or _has_state(x, "chill")
				if not zc:
					return false
			"has_zone":
				if (h["zones"] as Array).filter(func(z): return not z.get("pool", false)).is_empty():
					return false
			"near_cast":
				if not bool(ctx.get("ctx", {}).get("near_cast", false)):
					return false
			"wave_trap":
				if not bool(ctx.get("ctx", {}).get("wave_trap", false)):
					return false
			"own_cast":
				if not bool(ctx.get("own_cast", false)):
					return false
			"moving":
				if not h["moving"]:
					return false
			"rune":
				if str(ctx.get("rune", "")) != str(v):
					return false
			"single_or_basic":
				if not (tags.has("single") or bool(ctx.get("basic", false))):
					return false
			"proc":
				if bool(ctx.get("proc", false)) != bool(v):
					return false
			"target_hero":
				var th = ctx.get("target_hero")
				if th == null:
					return false
				for x in v:
					if not _hero_has(th, x):
						return false
	return true


func _proc_do(h: Dictionary, p: Dictionary, ctx: Dictionary) -> bool:
	var did := (p.get("do", []) as Array).is_empty()
	var tg = ctx.get("target")
	var label := "tree:" + str(p["node"])
	for d in p.get("do", []):
		if d.has("apply"):
			var s := str(d["apply"])
			if s == "last_element":
				s = str(ELEMENT_AILMENT.get(str(h["last_element"]), "chill"))
			var to := str(d.get("to", "target"))
			var list: Array = []
			match to:
				"target":
					if tg != null:
						list = [tg]
				"near":
					if tg != null:
						list = _enemies_in(tg["pos"], float(d.get("radius", 2.0)))
					else:
						list = _enemies_in(h["pos"], float(d.get("radius", 2.0)))
				"nearest":
					if tg != null:
						var nx = _nearest_enemy(tg["pos"], [tg["i"]])
						if nx != null and (nx["pos"] as Vector2).distance_to(tg["pos"]) <= 5.0:
							list = [nx]
				"nearest_any":
					if tg != null:
						var nx2 = _nearest_enemy(tg["pos"], [tg["i"]])
						list = [nx2] if nx2 != null else [tg]
				"attacker":
					var a = ctx.get("attacker")
					if a != null:
						list = [a]
				"near_hero":
					var hh = ctx.get("hero", h)
					list = _enemies_in(hh["pos"], float(d.get("radius", 3.0)))
				"zone":
					for z in h["zones"]:
						list.append_array(_enemies_in(z["pos"], float(z["r"])))
					if list.is_empty():
						var n = _nearest_enemy(h["pos"])
						if n != null:
							list = [n]
			for x in list:
				if x != null and x["alive"]:
					if _apply_state(h, x, s, {"src": label, "stacks": int(d.get("stacks", 1)), "amount": float(ctx.get("amount", 20.0))}):
						did = true
		if d.has("gain"):
			_gain(h, str(d["gain"]), int(d.get("n", 1)), label)
			did = true
		if d.has("energy"):
			var n := float(d["energy"])
			if d.get("per_spent", false):
				n *= float(ctx.get("spent", 1))
			_energy_all(h, n, label, false)
			did = true
		if d.has("heal"):
			var hd: Dictionary = d["heal"]
			var who := str(hd["who"])
			var pct := float(hd["pct"])
			var targets: Array = []
			match who:
				"self":
					targets = [h]
				"most_hurt":
					var w = _most_hurt(h, 99.0)
					if w != null:
						targets = [w]
				"allies":
					targets = heroes.filter(func(o): return o["alive"])
				"target_ally":
					if ctx.get("hero") != null:
						targets = [ctx["hero"]]
				"near_frozen":
					for o in heroes:
						if o["alive"]:
							for e in enemies:
								if e["alive"] and e["st"].has("freeze") and (e["pos"] as Vector2).distance_to(o["pos"]) <= 4.0:
									targets.append(o)
									break
					pct *= dt
			for o in targets:
				if str(hd.get("of", "")) == "self_max_hp":
					_heal_flat(h, o, pct * float(h["max_hp"]) * float(h["heal_power"]), label)
				else:
					_heal(h, o, pct, label, false)
				did = true
		if d.has("shield"):
			var sd: Dictionary = d["shield"]
			var pct2 := float(sd["pct"])
			if sd.has("per_zone_chilled"):
				var nch := 0
				for z in h["zones"]:
					for x in _enemies_in(z["pos"], float(z["r"]) + 2.0):
						if _has_state(x, "chill"):
							nch += 1
				pct2 = minf(float(sd.get("cap", 0.05)), pct2 * nch) * dt
			var who2 := str(sd["who"])
			var tl: Array = []
			match who2:
				"self":
					tl = [h]
				"allies":
					tl = heroes.filter(func(o): return o["alive"])
				"allies_near":
					tl = heroes.filter(func(o): return o["alive"] and (o["pos"] as Vector2).distance_to(h["pos"]) <= 6.0)
				"nearest_ally", "self_and_nearest":
					var best = null
					var bd := 1e9
					for o in heroes:
						if o != h and o["alive"] and (o["pos"] as Vector2).distance_to(h["pos"]) < bd:
							bd = (o["pos"] as Vector2).distance_to(h["pos"])
							best = o
					tl = [best] if best != null else [h]
					if who2 == "self_and_nearest" and best != null:
						tl.append(h)
			for o in tl:
				_gain_shield(h, o, pct2, label)
				did = true
		if d.has("haste"):
			var hd2: Dictionary = d["haste"]
			match str(hd2["who"]):
				"self":
					_haste(h, float(hd2["s"]))
				"allies_near":
					for o in heroes:
						if o["alive"] and (o["pos"] as Vector2).distance_to(h["pos"]) <= 6.0:
							_haste(o, float(hd2["s"]))
				"both":
					_haste(h, float(hd2["s"]))
					for o in heroes:
						if o != h and o["alive"] and (o["pos"] as Vector2).distance_to(h["pos"]) <= 4.0:
							_haste(o, float(hd2["s"]))
							break
			did = true
		if d.has("raise"):
			match str(d["raise"]):
				"consume":
					_count_p("consume")
					var ce := ctx.duplicate()
					ce["state"] = "none"
					_event(h, "consume", ce)
				"block":
					h["block_t"] = t
					_event(h, "block", ctx)
				"dash_end":
					h["dash_t"] = t
					_event(h, "dash_end", {"target": _enemy(h["target"])})
				"ally_cast_allies":
					for o in heroes:
						if o != h and o["alive"]:
							_event(o, "ally_cast", {"from": h, "triggered": false})
				"ally_cast_self":
					_event(h, "ally_cast", {"from": h, "triggered": false})
			did = true
		if d.has("next_hit"):
			var nh: Dictionary = (d["next_hit"] as Dictionary).duplicate()
			nh["until"] = t + float(nh.get("window", 3.0))
			h["next_hits"].append(nh)
			if (h["next_hits"] as Array).size() > 8:
				h["next_hits"].pop_front()
			did = true
		if d.has("cd_refund"):
			var cr: Dictionary = d["cd_refund"]
			if str(cr["which"]) == "all":
				for k in h["skills"]:
					k["cd_left"] = maxf(0.0, float(k["cd_left"]) - float(cr["s"]))
			else:
				var best_k = null
				for k in h["skills"]:
					if k["manual"] and float(k["cd_left"]) > 0.0 and (best_k == null or float(k["cd_left"]) < float(best_k["cd_left"])):
						best_k = k
				if best_k != null:
					best_k["cd_left"] = 0.0
			did = true
		if d.has("shockwave"):
			var sw: Dictionary = d["shockwave"]
			var center: Vector2 = tg["pos"] if tg != null else h["pos"]
			for x in _enemies_in(center, float(sw["radius"])):
				if sw.has("pull"):
					var v: Vector2 = center - (x["pos"] as Vector2)
					if v.length() > 0.3:
						x["pos"] = (x["pos"] as Vector2) + v.normalized() * minf(float(sw["pull"]), v.length() - 0.3)
				var part := {"set": "mag" if str(sw.get("set", "")) == "magic" else ("mag" if h["focus"] else "phys"),
					"power": float(sw["power"]), "split": {str(sw.get("element", "neutral")): 1.0}}
				_strike(h, null, part, x, {"tags": ["area", "spell" if part["set"] == "mag" else "attack"], "label": label, "mul": 1.0, "proc": true})
			did = true
		if d.has("burst"):
			var bd2: Dictionary = d["burst"]
			if tg != null:
				# the shattered enemy itself is hit too when it is still alive (a consumed freeze)
				var hit_list: Array = _enemies_in(tg["pos"], float(bd2["radius"]))
				if tg["alive"] and not hit_list.has(tg):
					hit_list.append(tg)
				for x in hit_list:
					if x["alive"]:
						_deal(h, x, float(tg["max_hp"]) * float(bd2["max_hp_pct"]), label)
						if bd2.get("freeze_chilled", false) and x["alive"] and _has_state(x, "chill"):
							_apply_state(h, x, "freeze", {"src": label, "force_freeze": true})
						if not x["alive"]:
							_on_kill(h, x, {"target": x, "skill": null, "ctx": {}})
			did = true
		if d.has("cast_flag"):
			# spend happens inside the cast's payoff step: the flag lives on the hero for this cast id
			h["cast_flags"][str(d["cast_flag"])] = cast_seq
			did = true
		if d.has("self_damage"):
			_hero_damage(h, float(h["max_hp"]) * float(d["self_damage"]), null, true)
			did = true
		if d.has("move_mark"):
			if tg != null:
				var nx3 = _nearest_enemy(tg["pos"], [tg["i"]])
				if nx3 != null:
					_apply_state(h, nx3, "mark", {"src": label})
			did = true
		if d.has("refresh"):
			if tg != null and tg["st"].has(str(d["refresh"])):
				tg["st"][str(d["refresh"])]["until"] = t + float(R["states"][str(d["refresh"])]["dur"])
			did = true
		if d.has("add_moved"):
			h["moves"].append(float(d["add_moved"]))
			did = true
		if d.has("extra_hit"):
			if tg != null and ctx.get("skill") != null:
				var nx4 = _nearest_enemy(tg["pos"], [tg["i"]])
				if nx4 != null and (nx4["pos"] as Vector2).distance_to(tg["pos"]) <= 5.0:
					var k4: Dictionary = ctx["skill"]
					_strike(h, k4, k4["parts"][k4["parts"].size() - 1], nx4, {"mul": float(d["extra_hit"]["mul"]), "label": label, "proc": true})
					did = true
		if d.has("consume"):
			if tg != null and tg["st"].has(str(d["consume"])):
				_consume_state(h, tg, str(d["consume"]), ctx.get("ctx", {}), label)
				did = true
	return did


# ================================================================================================ counters
func _count_p(hook: String) -> void:
	produced[hook] = int(produced.get(hook, 0)) + 1


func _count_c(hook: String) -> void:
	consumed[hook] = int(consumed.get(hook, 0)) + 1


func _link(h: Dictionary, layer: String, id: String, i: String, o: String) -> void:
	var key := "%d|%s:%s:%s>%s" % [int(h["i"]), layer, id, i, o]
	links[key] = int(links.get(key, 0)) + 1


# ================================================================================================ result
func _result(scenario_id: String, seed_value: int) -> Dictionary:
	var hs: Array = []
	for h in heroes:
		var by_src := {}
		var total := 0.0
		for key in dmg:
			var parts: PackedStringArray = str(key).split("|", true, 1)
			if int(parts[0]) == int(h["i"]):
				by_src[parts[1]] = float(dmg[key])
				total += float(dmg[key])
		var cs := {}
		for key in casts:
			var p2: PackedStringArray = str(key).split("|", true, 1)
			if int(p2[0]) == int(h["i"]):
				cs[p2[1]] = casts[key]
		var tr := {}
		for key in triggers:
			var p3: PackedStringArray = str(key).split("|", true, 1)
			if int(p3[0]) == int(h["i"]):
				tr[p3[1]] = triggers[key]
		var lk := {}
		for key in links:
			var p4: PackedStringArray = str(key).split("|", true, 1)
			if int(p4[0]) == int(h["i"]):
				lk[p4[1]] = links[key]
		hs.append({"card": h["card"], "weapon": h["weapon"], "damage": total, "by_source": by_src, "taken": h["dmg_taken"],
			"healed": h["healed"], "shielded": h["shielded_amt"], "alive": h["alive"], "hp_end": h["hp"], "max_hp": h["max_hp"],
			"casts": cs, "triggers": tr, "links": lk})
	return {"scenario": scenario_id, "seed": seed_value, "won": won, "time": t, "waves_cleared": wave_times.size(),
		"wave_times": wave_times, "heroes": hs, "produced": produced, "consumed": consumed, "trigger_log": trigger_log,
		"energy_gain": energy_gain_log, "trace": trace}
