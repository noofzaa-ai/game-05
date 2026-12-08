extends RefCounted
const Rules := preload("res://logic/item_rules_loader.gd")
const Camp := preload("res://logic/camp_data_loader.gd")
const Loot := preload("res://logic/loot_data_loader.gd")
const Combat := preload("res://logic/combat_data_loader.gd")
const Profile := preload("res://logic/profile.gd")
const Deck := preload("res://logic/card_deck.gd")
const Run := preload("res://logic/run.gd")
const Journey := preload("res://logic/journey.gd")
const JourneyData := preload("res://logic/journey_data.gd")
const Map := preload("res://logic/map_loader.gd")
const World := preload("res://logic/sim_world.gd")
const Sim := preload("res://logic/game_sim.gd")
const Cosmetic := preload("res://logic/cosmetic_options.gd")

static func rng(seed_value: int = 77) -> RandomNumberGenerator:
	var result := RandomNumberGenerator.new()
	result.seed = seed_value
	return result

## A new player who finished the tutorial (design/gdd/tutorial.md 2): the starter squad, Magic unlocked. Most fixtures test a ready account; tests/test_tutorial_unlocks.gd covers the raw new player.
static func past_tutorial(profile):
	Deck.set_squad(profile.card_deck, Deck.STARTER_SQUAD.slice(0, Deck.NEW_PLAYER_SQUAD))  # (one card, as a new player; tests that need two set them)
	profile.tutorial = Profile.done_tutorial()
	profile.unlocks[preload("res://logic/unlocks.gd").flag()] = true
	return profile

static func make(seed_value: int = 77) -> Dictionary:
	var rules = Rules.load_default()
	var camp = Camp.load_default(rules.tiers.size())
	var loot = Loot.load_default(camp.materials.keys(), rules.tiers.size())
	var combat = Combat.load_default()
	var profile = past_tutorial(Profile.new_player(rules, camp, rng(seed_value)))
	var trip = Run.start(profile, camp)
	var data = JourneyData.load_by_id("ink_road", combat.enemies.keys())
	return {"profile": profile, "run": trip, "rules": rules, "camp": camp,
		"loot": loot, "combat": combat, "data": data, "location": "camp",
		"cosmetics": Cosmetic.load_default(),
		"journey": Journey.start(data, trip, rules, loot, combat.weapon_ids, seed_value)}

static func simulation(f: Dictionary, boss: bool = false):
	var journey = f["journey"]
	if boss:
		journey.completed = journey.data.stage_count - 1
	journey.choose(0)
	var map = Map.load_by_id(journey.current["map"])
	var world := World.new()
	world.half_width = map.half_width
	world.half_depth = map.half_depth
	for solid in map.solids:
		world.add_solid(solid["box"])
	var sim := Sim.new(world, f["combat"], rng(12345))
	sim.add_player(1, map.spawn)
	sim.attach_run(1, f["run"], f["rules"], f["loot"])
	journey.populate(sim, map, 1, 100)
	return sim


## A squad fight of the goblin wave journey with `cards` (class ids, one fighter each), in stage 1 with its enemies.
## (Was tests/test_race_passives.gd squad(), without the races: Boss 2026-12-06.) {fixture fields..., "journey", "sim"}.
static func squad_fight(cards: Array = ["sword_shield", "greatsword", "longbow"]) -> Dictionary:
	var f := make()
	f.data = JourneyData.load_by_id("goblin_waves", f.combat.enemies.keys())
	var members: Array = preload("res://logic/squad_member.gd").make_squad(f.run, cards)
	var trips := {}
	for i in members.size():
		trips[i + 1] = members[i]
	f.journey = preload("res://logic/coop_journey.gd").start_party(f.data, trips, f.rules, f.loot, f.combat.weapon_ids, 77) if members.size() > 1 else Journey.start(f.data, members[0], f.rules, f.loot, f.combat.weapon_ids, 77)
	while f.journey.state != f.journey.IN_STAGE:
		if f.journey.state == f.journey.CHOOSING: f.journey.choose(0)
		else: f.journey.leave_node()
	var map = Map.load_by_id(str(f.journey.current["map"]))
	var world := World.new()
	world.half_width = map.half_width
	world.half_depth = map.half_depth
	for solid in map.solids:
		world.add_solid(solid["box"])
	var sim := Sim.new(world, f.combat, rng(12345))
	if members.size() == 1:
		sim.add_player(1, map.spawn)
		sim.attach_run(1, f.journey.run, f.rules, f.loot)
	f.journey.populate(sim, map, 1, 100)
	f.sim = sim
	return f
