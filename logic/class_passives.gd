extends RefCounted
## Class passives at fight time: each class card's signature (data/classes/<id>.json "signature", e.g. Bulwark, Cleave,
## Hunter's Mark) and its solo block ("solo", only when the card fights with no allies). Pure rules.
## This is what stayed of the race engine (logic/race_passives.gd) when races, race passives, squad synergy, race
## ultimates and the per-card skill tree were removed (Boss 2026-12-06, build system step 1): the class identity that the
## old class skills still lean on, until the build system (logic/build/) replaces it.
## Each squad fighter carries `Fighter.class_state` (plain data, saved in GameSim checkpoints):
##   {"class", "effects": [{"src": "signature"|"solo", "effect": {...}}], "fx": {index: {"last", "target"}},
##    "heal_window": [tick, amount]}
## Effect types (the only ones the class files use):
##   stat_mod  {stat, add?, mul?}: (base + add) x (1 + mul) on the stat refresh (GameSim._refresh_run_stats).
##   trigger   {on: "hit", new_target?, actions: [apply_status {status, target: "target"} | heal {target: "self",
##             fraction_of: "max_hp"|"damage", fraction}]}: on this card's own landed basic hits.
##   aggro     {radius, every_ticks, duration_ticks}: once an enemy is within radius, taunt every enemy in it.
##   cleave    {per_extra, max_bonus}: a heavy swing deals 1 + min(max_bonus, per_extra x (hits - 1)) (logic/combat.gd).
## Events: class_proc {player, source, name, on}, class_taunt {player, enemies, radius, ticks, pos}, class_heal {player,
## target, amount}. Deterministic: no randomness.

const CardDeck := preload("res://logic/card_deck.gd")
const Effects := preload("res://logic/effects.gd")
const HEAL_CAP_PER_SECOND := 0.06  ## passive heals into one target within one second <= this x its max HP (the old race rule)
const PULSE_RADIUS := 5.0
const PULSE_TICKS := 180


## Gives a squad member's fighter its class signature (+ the solo block when it fights alone). A trip that is not a squad
## member (old single-profile runs, test trips) gets nothing.
static func attach(fighter, run) -> void:
	fighter.class_state = {}
	if run == null or not "card_id" in run or str(run.card_id).is_empty():
		return
	var class_id := str(run.card_id)
	var effects: Array = []
	for effect in CardDeck.class_data(class_id).get("signature", []):
		effects.append({"src": "signature", "effect": (effect as Dictionary).duplicate(true)})
	if fights_alone(run):
		for effect in CardDeck.class_data(class_id).get("solo", []):
			effects.append({"src": "solo", "effect": (effect as Dictionary).duplicate(true)})
	fighter.class_state = {"class": class_id, "effects": effects, "fx": {}, "heal_window": [-1, 0.0]}


## True when this squad card has no allies in the run: a squad of one that is not part of a party or room
## (logic/coop_journey.gd / server rooms give every member a `party` id then).
static func fights_alone(run) -> bool:
	if not "squad" in run or run.squad.size() != 1:
		return false
	return str(run.party).is_empty() if "party" in run else true


## stat_mod on real stats, applied to freshly computed base stats: (base + add) x (1 + mul).
static func apply_stats(fighter) -> void:
	for entry in fighter.class_state.get("effects", []):
		var effect: Dictionary = entry["effect"]
		if str(effect.get("type", "")) != "stat_mod" or not preload("res://logic/combat_data_loader.gd").is_stat_name(str(effect.get("stat", ""))):
			continue
		var stat := str(effect["stat"])
		fighter.stats[stat] = (float(fighter.stats.get(stat, 0.0)) + float(effect.get("add", 0.0))) * (1.0 + float(effect.get("mul", 0.0)))


## Cleave (class signature): damage multiplier for one heavy swing that hit `hit_count` enemies. 1.0 without it.
static func cleave_mul(fighter, hit_count: int) -> float:
	var bonus := 0.0
	for entry in fighter.class_state.get("effects", []):
		var effect: Dictionary = entry["effect"]
		if str(effect.get("type", "")) == "cleave":
			bonus += minf(float(effect["max_bonus"]), float(effect["per_extra"]) * float(maxi(0, hit_count - 1)))
	return 1.0 + bonus


## One authoritative tick: this tick's landed basic hits fire the `hit` triggers, then the aggro pulses. Call after hits,
## skills and wave releases resolved (GameSim.tick).
static func step(sim) -> void:
	var ids: Array = []
	for id in sim.fighters:
		if not sim.fighters[id].class_state.is_empty():
			ids.append(id)
	if ids.is_empty():
		return
	ids.sort()
	var seen: Array = sim.events.duplicate()
	for id in ids:
		var fighter = sim.fighters[id]
		if not fighter.is_alive():
			continue
		for event in seen:
			if str(event.get("type", "")) == "hit" and int(event.get("attacker", -1)) == id:
				_fire_hit(sim, id, event)
		_check_aggro(sim, id, fighter)


static func _fire_hit(sim, id: int, event: Dictionary) -> void:
	var fighter = sim.fighters[id]
	var effects: Array = fighter.class_state.get("effects", [])
	for index in effects.size():
		var effect: Dictionary = effects[index]["effect"]
		if str(effect.get("type", "")) != "trigger" or str(effect.get("on", "")) != "hit":
			continue
		var fx: Dictionary = fighter.class_state["fx"].get(str(index), {"last": -1})
		fighter.class_state["fx"][str(index)] = fx
		var target := int(event.get("target", -1))
		if bool(effect.get("new_target", false)):  # Hunter's Mark: only the first hit on a target new to this card
			if target == int(fx.get("target", -1)):
				continue
			fx["target"] = target
		var done := 0
		for action in effect.get("actions", []):
			if _run_action(sim, id, action, event):
				done += 1
		if done > 0:
			fx["last"] = sim.tick_count
			sim.events.append({"type": "class_proc", "player": id, "source": str(effects[index]["src"]), "name": str(effect.get("name", "")), "on": "hit"})


static func _run_action(sim, id: int, action: Dictionary, event: Dictionary) -> bool:
	var source = sim.fighters[id]
	match str(action.get("action", "")):
		"apply_status":
			var target := int(event.get("target", -1)) if str(action.get("target", "target")) == "target" else id
			if not sim.fighters.has(target) or not sim.fighters[target].is_alive():
				return false
			var entry := {"id": str(action["status"]), "chance": 100.0, "duration": int(action.get("duration", 0))}
			return Effects.apply(id, source, target, sim.fighters[target], entry, sim.combat, sim.rng, sim.events)
		"heal":
			var base: float = float(event.get("damage", 0.0)) if str(action.get("fraction_of", "max_hp")) == "damage" else source.max_hp()
			var amount: float = _within_heal_cap(sim, source, float(action.get("fraction", 0.0)) * base * source.heal_factor())
			var healed: float = minf(amount, source.max_hp() - source.hp)
			if healed <= 0.0:
				return false
			source.hp += healed
			sim.events.append({"type": "class_heal", "player": id, "target": id, "amount": healed})
			return true
	return false


## Passive heals into one target within one second are capped at HEAL_CAP_PER_SECOND x its max HP.
static func _within_heal_cap(sim, target, amount: float) -> float:
	var window: Array = target.class_state.get("heal_window", [-1, 0.0])
	if int(window[0]) < 0 or sim.tick_count - int(window[0]) >= 60:
		window[0] = sim.tick_count
		window[1] = 0.0
	var given: float = minf(maxf(0.0, amount), maxf(0.0, HEAL_CAP_PER_SECOND * target.max_hp() - float(window[1])))
	window[1] = float(window[1]) + given
	target.class_state["heal_window"] = window
	return given


## Taunt: every living enemy within `radius` m of fighter `id` attacks it for `ticks` (the longer remaining taunt wins).
## Returns true when at least one enemy was taunted. Also used by class skills that taunt (Shield Rush, Intercept).
static func pulse_aggro(sim, id: int, radius: float = PULSE_RADIUS, ticks: int = PULSE_TICKS) -> bool:
	var me: Vector3 = sim.bodies[id].position
	var taunted: Array = []
	var ids: Array = sim.fighters.keys()
	ids.sort()
	for other in ids:
		var f = sim.fighters[other]
		if f.team == sim.fighters[id].team or not f.is_alive():
			continue
		var pos: Vector3 = sim.bodies[other].position
		if Vector2(pos.x - me.x, pos.z - me.z).length() <= radius and sim.taunt_enemy(other, id, ticks):
			taunted.append(other)
	if taunted.is_empty():
		return false
	sim.events.append({"type": "class_taunt", "player": id, "enemies": taunted, "radius": radius, "ticks": ticks, "pos": me})
	return true


## aggro (Bulwark): a pulse every `every_ticks`; it waits until an enemy is in range, so a pulse is never spent on nobody.
static func _check_aggro(sim, id: int, fighter) -> void:
	var effects: Array = fighter.class_state["effects"]
	for index in effects.size():
		var effect: Dictionary = effects[index]["effect"]
		if str(effect.get("type", "")) != "aggro":
			continue
		var fx: Dictionary = fighter.class_state["fx"].get(str(index), {"last": -1})
		fighter.class_state["fx"][str(index)] = fx
		if int(fx["last"]) >= 0 and sim.tick_count - int(fx["last"]) < int(effect["every_ticks"]):
			continue
		if pulse_aggro(sim, id, float(effect["radius"]), int(effect["duration_ticks"])):
			fx["last"] = sim.tick_count
			sim.events.append({"type": "class_proc", "player": id, "source": "signature", "name": str(effect.get("name", "")), "on": "aggro"})
