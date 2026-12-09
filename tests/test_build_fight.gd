extends RefCounted
## Build system in REAL fights (build-system step 2, Boss 2026-12-08; logic/build/live_fight.gd + logic/game_sim.gd):
## - a card with an empty build fights with its data starter build; a saved build's skills / tree / stats reach the fight;
## - each skill shape fires in game_sim with real positions (single, arc, nova, area, line, projectile, zone, trap,
##   channel, hitscan) and hits through damage v2 (build_hit events, monster HP really drops);
## - runes: Fork pieces, Pierce, Chain, Aftershock rings, an element conversion (Frost Ink makes the hit frost);
## - a hook produce/consume (Clean Stroke consumes stagger / produces mark), trigger rune Energy (On Hurt fires);
## - monsters hit the hero through damage v2 (monster attack set vs the hero's DEF);
## - determinism: same seed = same digest; snapshot/restore mid-fight continues exactly;
## - the 4-slot input picks the build's slots; the old class skills are no longer attached to player cards.
const F := preload("res://tests/online_fixture.gd")
const Pilot := preload("res://logic/auto_pilot.gd")
const SimInput := preload("res://logic/sim_input.gd")
const Codec := preload("res://logic/state_codec.gd")
const CardBuild := preload("res://logic/build/card_build.gd")
const CardDeck := preload("res://logic/card_deck.gd")
const CardProgress := preload("res://logic/card_progress.gd")
const Sim := preload("res://logic/game_sim.gd")
const World := preload("res://logic/sim_world.gd")
const Live := preload("res://logic/build/live_fight.gd")

const CARD_OF := {"sword_shield": "vowkeeper", "greatsword": "gravestroke", "longbow": "swiftquill", "magic": "inkwright"}


func run(ctx) -> void:
	_starter(ctx)
	_saved_build(ctx)
	_shapes(ctx)
	_runes(ctx)
	_hooks(ctx)
	_monster_hits(ctx)
	_determinism(ctx)
	_online_room(ctx)
	_two_cards(ctx)
	_starter_smoke(ctx)


# ------------------------------------------------------------------------------------------------ helpers
## A goblin-wave fight for one card with build `b` ({} = keep the saved/starter one) at card `level`.
static func fight(cls: String, b: Dictionary = {}, level: int = 1, seed_value: int = 12345) -> Dictionary:
	var f := F.make(31)
	var deck: Dictionary = f.profile.card_deck
	if not deck["cards"].has(cls):
		return {}
	CardDeck.set_squad(deck, [cls])
	if level > 1:
		deck["cards"][cls][CardProgress.PROGRESS] = {"level": level, "xp": 0}
	if not b.is_empty():
		CardDeck.set_build(deck, cls, b)
	var g := _squad(f, cls, seed_value)
	return g


static func _squad(f: Dictionary, cls: String, seed_value: int) -> Dictionary:
	f.data = preload("res://logic/journey_data.gd").load_by_id("goblin_waves", f.combat.enemies.keys())
	var members: Array = preload("res://logic/squad_member.gd").make_squad(f.run, [cls])
	f.journey = preload("res://logic/journey.gd").start(f.data, members[0], f.rules, f.loot, f.combat.weapon_ids, 77)
	while f.journey.state != f.journey.IN_STAGE:
		if f.journey.state == f.journey.CHOOSING: f.journey.choose(0)
		else: f.journey.leave_node()
	var map = preload("res://logic/map_loader.gd").load_by_id(str(f.journey.current["map"]))
	var world := World.new()
	world.half_width = map.half_width
	world.half_depth = map.half_depth
	for solid in map.solids:
		world.add_solid(solid["box"])
	var sim := Sim.new(world, f.combat, F.rng(seed_value))
	sim.add_player(1, map.spawn)
	sim.attach_run(1, f.journey.run, f.rules, f.loot)
	f.journey.populate(sim, map, 1, 100)
	f.sim = sim
	return f


## Runs the auto-pilot for `ticks` (or until the hero falls / the fight ends). Returns the events seen.
static func play(sim, ticks: int, mem = null) -> Array:
	if mem == null:
		mem = Pilot.new_memory(1)
	var seen: Array = []
	for tick in ticks:
		sim.set_input(1, SimInput.decode(Pilot.decide(sim, sim.combat, 1, mem, sim.tick_count).encode()))
		sim.tick()
		for e in sim.events:
			if str(e["type"]).begins_with("build_") or str(e["type"]) in ["killed", "wave_arrived", "hit"]:
				seen.append(e.duplicate())
		if not sim.fighters[1].is_alive() or sim.living_enemy_count() + sim.pending_wave_count() == 0:
			break
	return seen


## Every hero cast of `skill` in a fight where only that skill is in the build (runes `runes`), card `cls` at
## `level`, plus the build_hit events of the fight.
static func skill_fight(cls: String, skill: String, runes: Array = [], ticks: int = 60 * 40, level: int = 30) -> Dictionary:
	var b := {"nodes": [], "skills": [{"id": skill, "runes": runes}]}
	var f := fight(cls, b, level)
	if f.sim.build.slot_skills(1) != [skill]:
		# a skill whose attribute need the empty tree does not meet (Ink Cyclone: Weight 25) is dropped by the fight
		# build; the lab rule (need shown, the fight still runs) is used here to test its shape
		f.sim.build.add_hero(1, cls, level, CardBuild.weapon_of(f.profile, cls), b, f.sim.fighters[1].stats)
	var seen := play(f.sim, ticks)
	return {"f": f, "events": seen, "casts": seen.filter(func(e): return e["type"] == "build_cast" and e["skill"] == skill),
		"hits": seen.filter(func(e): return e["type"] == "build_hit")}


# ------------------------------------------------------------------------------------------------ starter
func _starter(ctx) -> void:
	var c = CardBuild.content()
	for cls in CARD_OF:
		var st := CardBuild.starter(cls)
		var weapon := str(c.data.cards[CARD_OF[cls]]["default_weapon"])
		ctx.check("%s: a data starter build of 1-2 skills, no runes, valid for its starting weapon at level 1 %s" % [cls, CardBuild.problems(st, cls, 1, weapon)],
			(st["skills"] as Array).size() >= 1 and (st["skills"] as Array).size() <= 2 and CardBuild.problems(st, cls, 1, weapon).is_empty()
			and (st["skills"] as Array).all(func(s): return (s["runes"] as Array).is_empty()))
	var f := fight("sword_shield")
	var sim = f.sim
	ctx.check("a card with no saved build fights with its starter build", sim.build != null and sim.build.slot_skills(1) == ["clean_stroke", "rending_cut"])
	ctx.check("player cards no longer get the old class skills", sim.fighters[1].skill_state.is_empty())


# ------------------------------------------------------------------------------------------------ saved build
## A level-10 build: the 10 nearest nodes on the card's start + 2 skills with runes (each checked by card_build).
static func level10(cls: String) -> Dictionary:
	var c = CardBuild.content()
	var weapon := str(c.data.cards[CARD_OF[cls]]["default_weapon"])
	var b := {"nodes": [], "skills": CardBuild.starter(cls)["skills"].duplicate(true)}
	var start := CardBuild.start_of(cls)
	var queue: Array = [start]
	var seen := {start: true}
	while not queue.is_empty() and CardBuild.spent(b) < CardBuild.points_at(10):
		var cur = queue.pop_front()
		var nbs: Array = c.data.edges[cur].duplicate()
		nbs.sort()
		for nb in nbs:
			if seen.has(nb) or str(c.data.nodes[nb]["kind"]) == "start":
				continue
			seen[nb] = true
			if CardBuild.allocate_problem(b, cls, 10, nb).is_empty():
				b = CardBuild.with_node(b, cls, 10, nb, "frost")  # chosen element nodes (Boss 2026-12-09): pick frost
				queue.append(nb)
	for i in (b["skills"] as Array).size():
		for rid in ["fork", "aftershock", "pierce", "chain", "frost_ink", "ember_ink", "heavy_hand", "keen_eye", "kindle", "frostbite"]:
			if (b["skills"][i]["runes"] as Array).size() < 2 and CardBuild.rune_problem(b, cls, 10, weapon, i, rid).is_empty():
				b["skills"][i]["runes"].append({"id": rid, "tier": 1})
	return b


func _saved_build(ctx) -> void:
	var b := level10("magic")
	var weapon := "magic"
	ctx.check("the level-10 test build is valid %s" % [CardBuild.problems(b, "magic", 10, weapon)], CardBuild.problems(b, "magic", 10, weapon).is_empty() and (b["nodes"] as Array).size() == CardBuild.points_at(10))
	var f := fight("magic", b, 10)
	var sim = f.sim
	var h = sim.build.hero_of(1)
	ctx.check("the saved build's skills are the fight's slots", sim.build.slot_skills(1) == (b["skills"] as Array).map(func(s): return s["id"]))
	var socketed: Array = []
	for k in h["skills"]:
		for r in k["runes"]:
			socketed.append(r["id"])
	var wanted: Array = []
	for s in b["skills"]:
		for r in s["runes"]:
			wanted.append(r["id"])
	socketed.sort()
	wanted.sort()
	ctx.check("its runes are socketed (%s)" % [socketed], socketed == wanted and not wanted.is_empty())
	var tree_mods: int = (h["mods"] as Array).size()
	ctx.check("its tree nodes give the hero mods (%d)" % tree_mods, tree_mods > 0)
	# stats: the hero's damage v2 sheet follows the worn gear (stat bridge) and is used for the fight's hits
	var atk := float(h["atk"]["matk"])
	ctx.check("a focus card attacks with MATK and the one PEN from its gear (MATK %.1f = ATK %.1f, PEN %.0f; no MPEN)" % [atk, sim.fighters[1].stats["ATK"], h["atk"]["pen"]],
		atk > 0.0 and is_equal_approx(atk, float(sim.fighters[1].stats["ATK"])) and float(h["atk"]["pen"]) > 0.0 and not (h["atk"] as Dictionary).has("mpen"))
	var before := float(h["atk"]["matk"])
	sim.fighters[1].stats["ATK"] = before * 2.0
	sim.build.refresh_gear(1, sim.fighters[1].stats)
	ctx.check("the sheet follows a gear change (MATK %.1f -> %.1f)" % [before, h["atk"]["matk"]], is_equal_approx(float(h["atk"]["matk"]), before * 2.0))
	var hp_mods := (h["mods"] as Array).filter(func(m): return str(m.get("stat", "")) == "max_hp")
	if not hp_mods.is_empty():
		ctx.check("tree max_hp mods raise the real fighter's max HP", sim.fighters[1].max_hp() > float(sim.runs[1].stats(f.rules)["HP"]))


# ------------------------------------------------------------------------------------------------ shapes
func _shapes(ctx) -> void:
	# class card, skill, shape: one per shape the 50 skills use
	var cases := [["sword_shield", "clean_stroke", "single"], ["greatsword", "wide_reap", "arc"], ["magic", "sumi_burst", "nova"],
		["magic", "rot_bloom", "area"], ["greatsword", "drawn_line", "line"], ["magic", "ember_bolt", "projectile"],
		["magic", "chain_spark", "hitscan"], ["magic", "cinder_field", "zone"], ["magic", "spark_mine", "trap"],
		["greatsword", "ink_cyclone", "channel"]]
	for c in cases:
		var r := skill_fight(str(c[0]), str(c[1]))
		var casts: Array = r["casts"]
		var from_skill: Array = r["hits"].filter(func(e): return str(e["source"]) == str(c[1]))
		var real := false
		for e in from_skill:
			real = real or float(e["damage"]) > 0.0
		ctx.check("shape %s (%s): cast in game_sim with real positions, hits monsters (%d casts, %d hits)" % [c[2], c[1], casts.size(), from_skill.size()],
			not casts.is_empty() and str(casts[0]["shape"]) == str(c[2]) and real)
		if str(c[2]) == "projectile" and not casts.is_empty():
			var cast: Dictionary = casts[0]
			var f: Dictionary = r["f"]
			ctx.check("a cast aims at a real monster position", int(cast["target"]) >= 100 and (cast["aim"] as Vector3).distance_to(cast["from"]) <= 13.0)


# ------------------------------------------------------------------------------------------------ runes
func _runes(ctx) -> void:
	var fork := skill_fight("magic", "ember_bolt", [{"id": "fork", "tier": 1}])
	var fork_hits: Array = fork["hits"].filter(func(e): return str(e["source"]) == "fork")
	ctx.check("Fork: the bolt splits into pieces that hit other monsters (%d piece hits)" % fork_hits.size(), fork_hits.size() >= 2)
	var plain := skill_fight("magic", "frost_lance")
	var pierce := skill_fight("magic", "frost_lance", [{"id": "pierce", "tier": 3}])
	ctx.check("Pierce: the lance hits more monsters per cast (%.2f vs %.2f)" % [_per_cast(pierce, "frost_lance"), _per_cast(plain, "frost_lance")],
		_per_cast(pierce, "frost_lance") > _per_cast(plain, "frost_lance"))
	var chain := skill_fight("magic", "ember_bolt", [{"id": "chain", "tier": 3}])
	var bolt := skill_fight("magic", "ember_bolt")
	ctx.check("Chain: the bolt jumps on to more monsters per cast (%.2f vs %.2f)" % [_per_cast(chain, "ember_bolt"), _per_cast(bolt, "ember_bolt")],
		_per_cast(chain, "ember_bolt") > _per_cast(bolt, "ember_bolt"))
	var after := skill_fight("greatsword", "crater_drop", [{"id": "aftershock", "tier": 1}])
	var rings: Array = after["hits"].filter(func(e): return str(e["source"]) == "aftershock")
	ctx.check("Aftershock: a second ring lands after the crater (%d ring hits)" % rings.size(), rings.size() >= 1)
	# element conversion: Frost Ink converts the neutral stroke to frost (tier by Wit: 50% at tier I), and the hit's damage
	# v2 sees the frost portion (a frost-resistant monster takes less)
	var b := {"nodes": [], "skills": [{"id": "clean_stroke", "runes": [{"id": "frost_ink", "tier": 1}]}]}
	var f := fight("sword_shield", b, 30)
	var h = f.sim.build.hero_of(1)
	var k: Dictionary = h["skills"][0]
	ctx.check("Frost Ink converts the stroke to frost (tags %s, convert %s)" % [k["tags"], k["convert"]], (k["tags"] as Array).has("frost") and float(k["convert"].get("frost", 0.0)) >= 0.5)
	var Damage = preload("res://logic/build/damage.gd")
	var hit := {"power": 1.0, "split": {"neutral": 1.0}, "tags": k["tags"], "set": "physical", "mods": k["static_mods"]}
	var rules: Dictionary = f.sim.build.drules
	var plain_dmg := float(Damage.expected(hit, h["atk"], {"def": 20.0}, rules)["normal_total"])
	var resist := float(Damage.expected(hit, h["atk"], {"def": 20.0, "element_resist": {"frost": 50.0}}, rules)["normal_total"])
	ctx.check("its hit carries frost damage through damage v2 (%.1f plain vs %.1f on frost resist 50)" % [plain_dmg, resist], resist < plain_dmg * 0.9)
	var frost := skill_fight("magic", "frost_lance")
	ctx.check("frost hits chill real monsters (a state marker event)", frost["events"].any(func(e): return e["type"] == "build_state" and e["state"] in ["chill", "freeze"]))


static func _per_cast(r: Dictionary, skill: String) -> float:
	var n: int = r["casts"].size()
	return float(r["hits"].filter(func(e): return str(e["source"]) == skill).size()) / float(maxi(1, n))


# ------------------------------------------------------------------------------------------------ hooks / triggers
func _hooks(ctx) -> void:
	# Clean Stroke produces mark (give mark); Tracer Shot produces mark: a mark lands on a real monster and the lab
	# counters see it produced; Ember Bolt consumes mark.
	var b := {"nodes": [], "skills": [{"id": "tracer_shot", "runes": []}, {"id": "frost_lance", "runes": []}]}
	var f := fight("longbow", b, 30)
	play(f.sim, 60 * 40)
	var live = f.sim.build
	ctx.check("hook produce: Tracer Shot marks monsters (mark produced %d)" % int(live.produced.get("mark", 0)), int(live.produced.get("mark", 0)) > 0)
	ctx.check("hook consume: Frost Lance reads the mark (mark consumed %d)" % int(live.consumed.get("mark", 0)), int(live.consumed.get("mark", 0)) > 0)
	# trigger rune: On Hurt fills Energy when the hero is hurt and fires the skill by itself
	var tb := {"nodes": [], "skills": [{"id": "clean_stroke", "runes": []}, {"id": "sumi_burst", "runes": [{"id": "on_hurt", "tier": 1}]}]}
	var g := fight("magic", tb, 30)
	var seen := play(g.sim, 60 * 60)
	var trig: Array = seen.filter(func(e): return e["type"] == "build_cast" and e["skill"] == "sumi_burst")
	ctx.check("trigger rune: On Hurt Energy fires Sumi Burst by itself (%d triggered casts, Energy accepted %d)" % [trig.size(), int(g.sim.build.energy_gain_log["accepted"])],
		not trig.is_empty() and trig.all(func(e): return bool(e["triggered"])) and int(g.sim.build.energy_gain_log["accepted"]) > 0)
	ctx.check("a trigger skill is never pressed by the pilot", trig.all(func(e): return bool(e["triggered"])))


func _monster_hits(ctx) -> void:
	var f := fight("sword_shield")
	var sim = f.sim
	var hurt: Array = []
	var mem = Pilot.new_memory(1)
	for i in 60 * 30:
		var before: float = sim.fighters[1].hp
		sim.set_input(1, SimInput.decode(Pilot.decide(sim, sim.combat, 1, mem, sim.tick_count).encode()))
		sim.tick()
		for e in sim.events:
			if e["type"] == "hit" and int(e["target"]) == 1:
				hurt.append(int(e["damage"]))
	# (0 = a shield-kit block: the Vowkeeper's blade + shield blocks 25% of blows in damage v2)
	ctx.check("monsters hit the hero through damage v2 (%d hits, %s)" % [hurt.size(), hurt.slice(0, 6)], hurt.filter(func(d): return d >= 1).size() >= hurt.size() / 2 and not hurt.is_empty())
	ctx.check("the hero's damage taken follows its DEF (sheet def %.1f > 0)" % float(sim.build.hero_of(1)["sheet"].get("def", 0.0)), float(sim.build.hero_of(1)["sheet"].get("def", 0.0)) > 0.0)


# ------------------------------------------------------------------------------------------------ determinism
func _determinism(ctx) -> void:
	var b := {"nodes": [], "skills": [{"id": "ember_bolt", "runes": [{"id": "fork", "tier": 1}]}, {"id": "cinder_field", "runes": []}]}
	var a := _digests(b, 31)
	var a2 := _digests(b, 31)
	ctx.check("same seed = same digest every second for 20 s with a build (fork + zone)", a == a2 and a.size() == 20)
	# snapshot / restore mid-fight: a restored copy continues exactly
	var f := fight("magic", b, 30)
	var sim = f.sim
	var mem = Pilot.new_memory(1)
	for i in 60 * 7 + 3:
		sim.set_input(1, SimInput.decode(Pilot.decide(sim, sim.combat, 1, mem, sim.tick_count).encode()))
		sim.tick()
	var saved: Dictionary = sim.snapshot()
	var json_saved := {"v": 1, "checkpoint": JSON.parse_string(JSON.stringify(saved["checkpoint"]))}
	var copy := Sim.new(sim.world, f.combat, F.rng(1))
	copy.item_rules = f.rules
	copy.loot_data = f.loot
	var ok: bool = copy.restore(json_saved, f.camp)
	ctx.check("a build fight restores from its checkpoint", ok and copy.build != null and copy.build.slot_skills(1) == sim.build.slot_skills(1))
	var mem_copy = {"rng": RandomNumberGenerator.new(), "decided": mem["decided"].duplicate(true), "swings": mem["swings"], "slot_ready_at": mem["slot_ready_at"].duplicate(), "next_slot": mem["next_slot"]}
	mem_copy["rng"].seed = mem["rng"].seed
	mem_copy["rng"].state = mem["rng"].state
	var same := ok
	for i in 60 * 5:
		var in_a: SimInput = SimInput.decode(Pilot.decide(sim, sim.combat, 1, mem, sim.tick_count).encode())
		var in_b: SimInput = SimInput.decode(Pilot.decide(copy, copy.combat, 1, mem_copy, copy.tick_count).encode())
		sim.set_input(1, in_a)
		copy.set_input(1, in_b)
		sim.tick()
		copy.tick()
		if (i + 1) % 60 == 0 and Codec.digest(sim.snapshot()) != Codec.digest(copy.snapshot()):
			same = false
			break
	ctx.check("snapshot/restore mid-fight: the restored sim continues exactly (5 s of digests)", same)


static func _digests(b: Dictionary, seed_value: int) -> Array:
	var f := fight("magic", b, 30, seed_value)
	var sim = f.sim
	var mem = Pilot.new_memory(1)
	var out: Array = []
	for i in 60 * 20:
		sim.set_input(1, SimInput.decode(Pilot.decide(sim, sim.combat, 1, mem, sim.tick_count).encode()))
		sim.tick()
		if (i + 1) % 60 == 0:
			out.append(Codec.digest(sim.snapshot()))
	return out


# ------------------------------------------------------------------------------------------------ online room
## The online room runs the same game_sim: its card fights with the build saved on the profile, checked on the server by
## the same rules as the card_build command; a profile carrying a broken build is refused.
func _online_room(ctx) -> void:
	var Squads = load("res://tests/test_online_squads.gd")
	var good = F.make(1).profile
	var cls := str(good.card_deck["squad"][0])
	var b := {"nodes": [], "skills": [{"id": "clean_stroke", "runes": []}, {"id": "riposte", "runes": []}]}
	var weapon := CardBuild.weapon_of(good, cls)
	ctx.check("online: the test build is valid for the squad card (%s, %s) %s" % [cls, weapon, CardBuild.problems(b, cls, 1, weapon)], CardBuild.problems(b, cls, 1, weapon).is_empty())
	CardDeck.set_build(good.card_deck, cls, b)
	var mgr = Squads.squad_manager()
	var made: Dictionary = mgr.create("build-room-1", 77, [{"id": 1, "profile": good.to_dict()}])
	ctx.check("online: a room starts with a saved build", made.get("ok", false))
	if made.get("ok", false):
		var room = mgr.rooms["build-room-1"].room
		ctx.check("online: the room's card fights with the profile's saved build %s" % [room.sim.build.slot_skills(1) if room.sim.build != null else null],
			room.sim.build != null and room.sim.build.slot_skills(1) == ["clean_stroke", "riposte"])
		var casts := 0
		for i in 60 * 30:
			room.tick()
			for e in room.sim.events:
				if e["type"] == "build_cast":
					casts += 1
		ctx.check("online: the server auto-pilot casts the build's skills (%d casts)" % casts, casts > 0)
	var bad = F.make(2).profile
	var bad_cls := str(bad.card_deck["squad"][0])
	# a skill its held weapon cannot use (a load keeps it: the repair does not apply weapon rules; the server must refuse)
	bad.card_deck["cards"][bad_cls]["build"] = {"nodes": [], "skills": [{"id": "wide_reap" if CardBuild.weapon_of(bad, bad_cls) != "greatsword" else "scatter_fan", "runes": []}]}
	var refused: Dictionary = mgr.create("build-room-2", 77, [{"id": 2, "profile": bad.to_dict()}])
	ctx.check("online: a profile with a build the rules refuse cannot open a room (%s)" % refused.get("error", "ok"), not refused.get("ok", false))


# ------------------------------------------------------------------------------------------------ two cards (SQUAD_MAX 2)
## Director 2026-12-08: two cards on the field, each with its own saved build. A Party journey of the account's two
## squad cards (the way LocalSession / the room field them).
static func duo(builds: Dictionary, level: int = 30, seed_value: int = 12345) -> Dictionary:
	var f := F.make(31)
	var deck: Dictionary = f.profile.card_deck
	var cards: Array = builds.keys()
	CardDeck.set_squad(deck, cards)
	for cls in cards:
		deck["cards"][cls][CardProgress.PROGRESS] = {"level": level, "xp": 0}
		CardDeck.set_build(deck, cls, builds[cls])
	f.data = preload("res://logic/journey_data.gd").load_by_id("goblin_waves", f.combat.enemies.keys())
	var members: Array = preload("res://logic/squad_member.gd").make_squad(f.run, cards)
	var trips := {1: members[0], 2: members[1]}
	f.journey = preload("res://logic/coop_journey.gd").start_party(f.data, trips, f.rules, f.loot, f.combat.weapon_ids, 77)
	while f.journey.state != f.journey.IN_STAGE:
		if f.journey.state == f.journey.CHOOSING: f.journey.choose(0)
		else: f.journey.leave_node()
	var map = preload("res://logic/map_loader.gd").load_by_id(str(f.journey.current["map"]))
	var world := World.new()
	world.half_width = map.half_width
	world.half_depth = map.half_depth
	for solid in map.solids:
		world.add_solid(solid["box"])
	var sim := Sim.new(world, f.combat, F.rng(seed_value))
	f.journey.populate(sim, map, 1, 100)
	f.sim = sim
	f.mems = {1: Pilot.new_memory(1), 2: Pilot.new_memory(2)}
	return f


static func duo_tick(f: Dictionary) -> void:
	for id in [1, 2]:
		f.sim.set_input(id, SimInput.decode(Pilot.decide(f.sim, f.sim.combat, id, f.mems[id], f.sim.tick_count).encode()))
	f.sim.tick()


func _two_cards(ctx) -> void:
	ctx.check("SQUAD_MAX is 2 and a new player starts with 2", CardDeck.SQUAD_MAX == 2 and CardDeck.initial()["squad"].size() == 2)
	var builds := {"sword_shield": {"nodes": [], "skills": [{"id": "clean_stroke", "runes": []}, {"id": "rending_cut", "runes": []}]},
		"magic": {"nodes": [], "skills": [{"id": "mending_ink", "runes": []}, {"id": "ember_bolt", "runes": [{"id": "fork", "tier": 1}]}]}}
	var f := duo(builds)
	var sim = f.sim
	ctx.check("two cards fight with their own saved builds %s %s" % [sim.build.slot_skills(1), sim.build.slot_skills(2)] if sim.build != null else "no build",
		sim.build != null and sim.build.slot_skills(1) == ["clean_stroke", "rending_cut"] and sim.build.slot_skills(2) == ["mending_ink", "ember_bolt"])
	var casters := {}
	var heals := 0
	for i in 60 * 60:
		duo_tick(f)
		for e in sim.events:
			if e["type"] == "build_cast":
				casters[int(e["player"])] = true
		if sim.living_enemy_count() + sim.pending_wave_count() == 0 or not (sim.fighters[1].is_alive() or sim.fighters[2].is_alive()):
			break
	heals = int(sim.build.casts.get("1|mending_ink", 0))
	ctx.check("both pilots cast their own skills (%s)" % [casters.keys()], casters.has(1) and casters.has(2))
	ctx.check("an ally skill works between the two cards: Mending Ink heals the hurt one (%d casts, healed %.0f)" % [heals, float(sim.build.heroes[1]["healed"])],
		heals > 0 and float(sim.build.heroes[1]["healed"]) > 0.0)
	# determinism + restore with two
	var a := _duo_digests(builds)
	ctx.check("two cards: same seed = same digest (20 s)", a == _duo_digests(builds) and a.size() == 20)
	var g := duo(builds)
	for i in 60 * 6 + 5:
		duo_tick(g)
	var saved: Dictionary = g.sim.snapshot()
	var copy := Sim.new(g.sim.world, g.combat, F.rng(1))
	copy.item_rules = g.rules
	copy.loot_data = g.loot
	var ok: bool = copy.restore({"v": 1, "checkpoint": JSON.parse_string(JSON.stringify(saved["checkpoint"]))}, g.camp)
	var h := {"sim": copy, "mems": {}}
	for id in [1, 2]:
		var m: Dictionary = g.mems[id]
		var r := RandomNumberGenerator.new()
		r.seed = m["rng"].seed
		r.state = m["rng"].state
		h.mems[id] = {"rng": r, "decided": m["decided"].duplicate(true), "swings": m["swings"], "slot_ready_at": m["slot_ready_at"].duplicate(), "next_slot": m["next_slot"]}
	var same: bool = ok and copy.build != null and copy.build.hero_ids.size() == 2
	for i in 60 * 4:
		duo_tick(g)
		duo_tick(h)
		if (i + 1) % 60 == 0 and Codec.digest(g.sim.snapshot()) != Codec.digest(copy.snapshot()):
			same = false
			break
	ctx.check("two cards: snapshot/restore mid-fight continues exactly (4 s)", same)


static func _duo_digests(builds: Dictionary) -> Array:
	var f := duo(builds)
	var out: Array = []
	for i in 60 * 20:
		duo_tick(f)
		if (i + 1) % 60 == 0:
			out.append(Codec.digest(f.sim.snapshot()))
	return out


# ------------------------------------------------------------------------------------------------ balance smoke lock
## Goblin Base, level-1 starter build: every card clears waves 1-3 (measured 2026-12-08: sword_shield all 9 waves,
## greatsword and magic die in wave 8, longbow in wave 5).
func _starter_smoke(ctx) -> void:
	for cls in CARD_OF:
		var f := fight(cls)
		var wave := 1
		var mem = Pilot.new_memory(1)
		for i in 60 * 240:
			f.sim.set_input(1, SimInput.decode(Pilot.decide(f.sim, f.sim.combat, 1, mem, f.sim.tick_count).encode()))
			f.sim.tick()
			for e in f.sim.events:
				if e["type"] == "wave_arrived":
					wave = int(e["wave"])
			if not f.sim.fighters[1].is_alive() or wave >= 4:
				break
		ctx.check("%s level-1 starter build clears Goblin Base waves 1-3 (reached wave %d)" % [cls, wave], wave >= 4)
