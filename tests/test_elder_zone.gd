extends RefCounted
## The Elder Grove zone, end to end (combat-designer 2026-12-05; Boss: "start now; add a quest that unlocks this map = defeat
## the Orc Warlock boss; the boss drops items too, the gold ones"). Mirrors tests/test_orc_zone.gd:
## elder_waves.json (9 waves on the 3 grove boards, the grove family only, the Bramble Knight mini-boss at wave 6, the Grove
## Warden at wave 9, no heal), zones.json wiring, the quest gate (Orc Warlock beaten) on fixture profiles -> the zone OPENS;
## the room manager hosts elder_waves for an open profile and refuses a locked one; a driven room reaches the Warden, wins,
## pays the Warden's boss loot and flags boss_elder_tree; the Warden's GOLD drops (legendary weapons, gold first-kill piece);
## every grove enemy id has its model, library and every move's clip; the Warden is a slow, thick-barked, telegraphing giant.
const Zones := preload("res://logic/world_zones.gd")
const Quests := preload("res://logic/zone_quests.gd")
const Daily := preload("res://logic/daily_quests.gd")
const GearLevels := preload("res://logic/gear_levels.gd")
const Commands := preload("res://logic/commands.gd")
const JourneyData := preload("res://logic/journey_data.gd")
const Journey := preload("res://logic/journey.gd")
const BossLoot := preload("res://logic/boss_loot.gd")
const Profile := preload("res://logic/profile.gd")
const AnimationSet := preload("res://client/animation_set.gd")
const F := preload("res://tests/online_fixture.gd")
const Squads := preload("res://tests/test_online_squads.gd")
const OrcZone := preload("res://tests/test_orc_zone.gd")
const JOURNEY := "elder_waves"
const ZONE := "elder_tree"
const MAPS := ["elder_grove_gate", "elder_grove_shrine", "elder_grove_heart"]
const GROVE := ["grove_sapling", "grove_thorn_guard", "grove_spore_archer", "grove_moss_druid", "grove_bramble_knight", "grove_warden"]
## enemy id -> the art folder of its model (art/monsters/<folder>/<folder>.glb)
const MODEL := {"grove_sapling": "sapling", "grove_thorn_guard": "thorn_guard", "grove_spore_archer": "spore_archer",
	"grove_moss_druid": "moss_druid", "grove_bramble_knight": "bramble_knight", "grove_warden": "grove_warden"}
const GOLD_WEAPONS := ["boss_grove_warden_bow", "boss_grove_warden_staff"]


## A profile that beat the Orc Warlock (and the two bosses before it) with the given card levels.
static func after_orc(f: Dictionary, levels: Array, seed_value: int = 61, warlock: bool = true):
	var p = OrcZone.after_pyramid(f, levels, seed_value)
	if warlock:
		p.unlocks[Zones.boss_key("orc_camp")] = true
	return p


func run(ctx) -> void:
	var f := F.make()
	_journey_data(ctx, f)
	_monsters(ctx, f)
	_gate(ctx, f)
	_rooms(ctx, f)
	_gold_loot(ctx, f)


func _journey_data(ctx, f: Dictionary) -> void:
	var data = JourneyData.load_by_id(JOURNEY, f.combat.enemies.keys())
	ctx.check("elder_waves loads with no errors %s" % [data.errors], data.is_valid())
	ctx.check("elder_waves: wave mode, 9 waves, no between-wave heal", data.wave_mode and data.stage_count == 9 and data.stages.size() == 9 and is_zero_approx(data.wave_heal_fraction))
	ctx.check("elder_waves: the three grove boards are the arenas, the heart is the boss/camp board %s" % [data.arena_maps],
		data.arena_maps == MAPS and data.boss_map == "elder_grove_heart" and data.camp_map == "elder_grove_heart")
	ctx.check("elder_waves: wave_power_by_squad covers 1..6 players", data.wave_power_by_squad.size() == 6 and data.wave_power_by_squad.all(func(x): return float(x) > 0.0))
	var types := {}
	for stage in data.stages:
		for e in stage["enemies"]:
			types[str(e["type"])] = true
		for e in stage.get("challenge", {}).get("enemies", []):
			types[str(e["type"])] = true
	ctx.check("elder_waves: only the grove family, every grove type used %s" % [types.keys()], types.keys().all(func(t): return GROVE.has(t)) and GROVE.all(func(t): return types.has(t)))
	var last: Array = data.stages[-1]["enemies"].filter(func(e): return bool(e.get("boss", false)))
	ctx.check("wave 9: the Grove Warden alone is the boss", last.size() == 1 and str(last[0]["type"]) == "grove_warden" and int(last[0]["count"]) == 1)
	var knight_waves: Array = range(9).filter(func(i): return data.stages[i]["enemies"].any(func(e): return e["type"] == "grove_bramble_knight"))
	ctx.check("the Bramble Knight mini-boss comes once, alone, in wave 6 (mid/late, the Pharaoh mini-boss treatment) %s" % [knight_waves],
		knight_waves == [5] and data.stages[5]["enemies"].filter(func(e): return e["type"] == "grove_bramble_knight").all(func(e): return int(e["count"]) == 1 and bool(e.get("boss", false))))
	ctx.check("the Warden never appears before wave 9", range(8).all(func(i): return data.stages[i]["enemies"].all(func(e): return e["type"] != "grove_warden")))
	ctx.check("the archer debuts in wave 2, the Thorn Guard in 3, the druid in 4",
		data.stages[1]["enemies"].any(func(e): return e["type"] == "grove_spore_archer") and data.stages[2]["enemies"].any(func(e): return e["type"] == "grove_thorn_guard")
		and data.stages[3]["enemies"].any(func(e): return e["type"] == "grove_moss_druid"))
	ctx.check("waves ramp in level 1 -> 4", int(data.stages[0]["level"]) == 1 and int(data.stages[8]["level"]) == 4 and range(8).all(func(i): return int(data.stages[i + 1]["level"]) >= int(data.stages[i]["level"])))
	var orc = JourneyData.load_by_id("orc_waves", f.combat.enemies.keys())
	ctx.check("the tuning note records the first baseline (level 25 tier 2: starter 64%, magic 83%)", str(JSON.parse_string(FileAccess.get_file_as_string("res://data/journeys/elder_waves.json")).get("_tuning", "")).contains("STARTER 64% (23/36), MAGIC 83% (30/36)"))
	ctx.check("elder squad powers sit at or above the orc camp's (zone 4 > zone 3)", range(6).all(func(i): return float(data.wave_power_by_squad[i]) >= float(orc.wave_power_by_squad[i])))
	for id in MAPS:
		var raw: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/maps/%s.json" % id))
		ctx.check("%s: its spot fixtures are grove ids (no placeholder left)" % id, Array(raw["enemy_spawns"]).all(func(s): return GROVE.has(str(s["type"]))))


## Every grove enemy: in combat.json with family 'grove' (first id part), its model and clip library exist, every move has its
## clip, run clip speed = the library's run foot speed; the boss/elite ranks; one band above the orc counterpart; the Warden a
## slow thick-barked giant whose big moves are all telegraphed with cooldowns; grove monsters spawn only in the Elder Grove.
func _monsters(ctx, f: Dictionary) -> void:
	var combat = f.combat
	for id: String in GROVE:
		var e: Dictionary = combat.enemies.get(id, {})
		ctx.check("%s: in combat.json, family 'grove'" % id, not e.is_empty() and id.split("_")[0] == "grove")
		if e.is_empty():
			continue
		var model := "res://art/monsters/%s/%s.glb" % [MODEL[id], MODEL[id]]
		ctx.check("%s: plays its own model %s" % [id, model], str(e["model"]) == model and ResourceLoader.exists(model))
		var library := AnimationSet.load_file(str(e["animations"]))
		var missing: Array = []
		for move_id in e["clips"]:
			if library == null or not library.has_clip(str(e["clips"][move_id])):
				missing.append(move_id)
		for clip in ["idle", "run", "hit", "death"]:
			if library == null or not library.has_clip(clip):
				missing.append(clip)
		var style: Dictionary = combat.styles[e["style"]]
		var unclipped: Array = []
		for key in style:
			if not e["clips"].has(str(style[key])):
				unclipped.append(style[key])
		for s in e["ai"].get("skills", []):
			if not e["clips"].has(str(s["move"])):
				unclipped.append(s["move"])
		ctx.check("%s: its library has idle/run/hit/death and every move's clip %s; every move it can use has a clip %s" % [id, missing, unclipped], library != null and missing.is_empty() and unclipped.is_empty())
		var marks: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(str(e["animations"]).get_basename() + ".json"))
		ctx.check("%s: run_clip_speed = its run foot speed" % id, absf(float(e["run_clip_speed"]) - float(marks["run"].get("foot_speed", 0.0))) < 0.002)
	var bosses: Array = load("res://logic/race_data.gd").load_default().rules.get("boss_types", [])
	var elites: Array = load("res://logic/race_data.gd").load_default().rules.get("elite_types", [])
	ctx.check("ranks: the Warden is a boss, the Bramble Knight an elite (not a boss type)", bosses.has("grove_warden") and elites.has("grove_warden") and elites.has("grove_bramble_knight") and not bosses.has("grove_bramble_knight"))
	var st := func(id: String, stat: String) -> float: return float(combat.enemies[id]["stats"].get(stat, 0.0))
	var band := true
	for pair in [["grove_sapling", "orc_grunt"], ["grove_spore_archer", "orc_archer"], ["grove_moss_druid", "orc_mage"], ["grove_thorn_guard", "mummy_knight"], ["grove_warden", "orc_warlock"]]:
		for stat in ["HP", "ATK", "DEF"]:
			band = band and st.call(pair[0], stat) >= st.call(pair[1], stat)
	ctx.check("one band above: every grove type has HP/ATK/DEF at least its orc (knight: mummy knight) counterpart's", band)
	ctx.check("the Bramble Knight is about 2x the Thorn Guard (HP %d vs %d) and above it in ATK/DEF/poise" % [st.call("grove_bramble_knight", "HP"), st.call("grove_thorn_guard", "HP")],
		st.call("grove_bramble_knight", "HP") >= 2.0 * st.call("grove_thorn_guard", "HP") and st.call("grove_bramble_knight", "ATK") > st.call("grove_thorn_guard", "ATK")
		and st.call("grove_bramble_knight", "DEF") > st.call("grove_thorn_guard", "DEF") and float(combat.enemies["grove_bramble_knight"]["poise"]) > float(combat.enemies["grove_thorn_guard"]["poise"]))
	var knight_skills: Array = combat.enemies["grove_bramble_knight"]["ai"]["skills"].map(func(s): return str(s["move"]))
	ctx.check("the Bramble Knight: whip lash (bleed), shield bash, bark wall (guard: invulnerable + fortify)", combat.enemies["grove_bramble_knight"]["clips"].has("grove_bramble_knight_lash")
		and knight_skills.has("grove_bramble_knight_bash") and knight_skills.has("grove_bramble_knight_wall")
		and int(combat.moves["grove_bramble_knight_wall"]["invuln_to"]) > int(combat.moves["grove_bramble_knight_wall"]["invuln_from"])
		and combat.moves["grove_bramble_knight_wall"]["effects"].any(func(x): return x["id"] == "fortify" and x["target"] == "self")
		and combat.moves["grove_bramble_knight_lash"]["effects"].any(func(x): return x["id"] == "bleed"))
	# The Warden: boss rules, thick bark, slow, every big move telegraphed with a cooldown
	var w: Dictionary = combat.enemies["grove_warden"]
	var dr := func(id: String) -> float: return st.call(id, "DEF") / (st.call(id, "DEF") + float(combat.rules["defense_constant"]))
	ctx.check("Warden: CTRL_RES 100, debuffs still land (EFFECT_RES %d < 60)" % st.call("grove_warden", "EFFECT_RES"), st.call("grove_warden", "CTRL_RES") >= 100.0 and st.call("grove_warden", "EFFECT_RES") < 60.0)
	ctx.check("Warden: thick bark, the highest DEF of any monster, cuts %.0f%% of a hit (Warlock %.0f%%)" % [100.0 * dr.call("grove_warden"), 100.0 * dr.call("orc_warlock")],
		combat.enemies.keys().all(func(id): return id == "grove_warden" or st.call(id, "DEF") < st.call("grove_warden", "DEF")) and dr.call("grove_warden") >= 0.55)
	ctx.check("Warden: a slow giant, slower than the Warlock (MOVESPD %d vs %d) and its rest longer (%d-%d vs %d-%d)" % [st.call("grove_warden", "MOVESPD"), st.call("orc_warlock", "MOVESPD"),
		w["ai"]["cooldown_min"], w["ai"]["cooldown_max"], combat.enemies["orc_warlock"]["ai"]["cooldown_min"], combat.enemies["orc_warlock"]["ai"]["cooldown_max"]],
		st.call("grove_warden", "MOVESPD") < st.call("orc_warlock", "MOVESPD") and int(w["ai"]["cooldown_min"]) > int(combat.enemies["orc_warlock"]["ai"]["cooldown_min"]))
	var skills: Array = w["ai"]["skills"].map(func(s): return str(s["move"]))
	ctx.check("Warden: stomp, sweep and rally as ai.skills %s, each telegraphed (>= 20 ticks) with a cooldown" % [skills],
		["grove_warden_stomp", "grove_warden_sweep", "grove_warden_rally"].all(func(m): return skills.has(m) and bool(combat.moves[m]["telegraph"]) and int(combat.moves[m]["startup"]) >= 20 and int(combat.moves[m]["cooldown"]) > 0))
	ctx.check("Warden: the stomp and sweep wind up longer than the Warlock's skyfall (slow, readable)", int(combat.moves["grove_warden_stomp"]["startup"]) > int(combat.moves["orc_warlock_skyfall"]["startup"]) and int(combat.moves["grove_warden_sweep"]["startup"]) > int(combat.moves["orc_warlock_skyfall"]["startup"]))
	ctx.check("Warden: 3.4-3.8 m, the biggest boss", float(w["model_height"]) >= 3.4 and float(w["model_height"]) <= 3.8 and float(w["model_height"]) > float(combat.enemies["orc_warlock"]["model_height"]))
	# one family per zone: grove ids appear only in elder_waves and the three grove boards
	var leaked := []
	for dir_path in ["res://data/journeys", "res://data/maps"]:
		for file in DirAccess.get_files_at(dir_path):
			var text := FileAccess.get_file_as_string(dir_path.path_join(file)) if file.ends_with(".json") else ""
			if GROVE.any(func(t): return text.contains("\"%s\"" % t)):
				leaked.append(file)
	leaked.sort()
	ctx.check("grove monsters spawn only in the Elder Grove (elder_waves + its three boards) %s" % [leaked], leaked == ["elder_grove_gate.json", "elder_grove_heart.json", "elder_grove_shrine.json", "elder_waves.json"])
	ctx.check("every grove type has a loot table", GROVE.all(func(t): return f.loot.tables.has(str(f.loot.by_enemy.get(t, "")))))


func _gate(ctx, f: Dictionary) -> void:
	var z := Zones.zone(ZONE)
	ctx.check("zones.json: elder_tree plays elder_waves, order 4 after the orc camp, boss Grove Warden (th/en)",
		str(z.get("journey", "")) == JOURNEY and int(z.get("order", 0)) == int(Zones.zone("orc_camp").get("order", 0)) + 1 and str(z.get("boss_en", "")) == "Grove Warden" and not str(z.get("boss_th", "")).is_empty())
	ctx.check("zones.json has no problems %s" % [Zones.problems()], Zones.problems().is_empty())
	ctx.check("gear_levels: elder_tree = 25, no problems %s" % [GearLevels.problems()], GearLevels.zone_level(ZONE) == 25 and GearLevels.problems().is_empty())
	var steps: Array = Quests.quest(ZONE).get("steps", [])
	ctx.check("quest: ONE step, boss_beaten orc_camp (Boss 2026-12-05), th/en texts", steps.size() == 1 and str(steps[0]["type"]) == "boss_beaten" and str(steps[0]["zone"]) == "orc_camp"
		and not str(Quests.quest(ZONE).get("name_th", "")).is_empty() and not str(Quests.quest(ZONE).get("name_en", "")).is_empty() and not str(steps[0].get("text_th", "")).is_empty())
	ctx.check("quest chain keeps map order: pyramid, orc_camp, elder_tree %s" % [Quests.chain()], Quests.chain() == ["pyramid", "orc_camp", "elder_tree"])
	var locked = after_orc(f, [25, 25, 25, 25], 62, false)
	ctx.check("Warlock not beaten (even at max level): elder LOCKED, start refused, fight_problem zone_locked",
		not Quests.met(locked, ZONE) and Zones.state(locked, ZONE) == Zones.LOCKED and Zones.start_journey_for(locked, ZONE) == "" and Commands.fight_problem(locked, JOURNEY) == "zone_locked")
	var done = after_orc(f, [20, 10, 10, 10])
	ctx.check("Warlock beaten: quest met, the main quest is done", Quests.met(done, ZONE) and Quests.main_state(done, ZONE) == Quests.MAIN_DONE)
	ctx.check("... the Elder Grove is OPEN and the map start gives elder_waves", Zones.state(done, ZONE) == Zones.OPEN and Zones.start_journey_for(done, ZONE) == JOURNEY)
	ctx.check("... the furthest open zone is the Elder Grove", str(Zones.current_zone(done).get("id", "")) == ZONE)
	ctx.check("... the server-side fight gate lets elder_waves through", Commands.fight_problem(done, JOURNEY) == "")
	ctx.check("... the unlocked gear level is 25", GearLevels.unlocked_level(done) == 25)
	ctx.check("a player who beats the Warlock gets the boss_orc_camp flag from the orc win (the quest's only step)", Zones.boss_key("orc_camp") == "boss_orc_camp")


func _rooms(ctx, f: Dictionary) -> void:
	var mgr = Squads.squad_manager()
	ctx.check("room worker: elder_waves is a hostable zone journey", mgr.zone_journey(JOURNEY) != null)
	ctx.check("room: a locked profile is refused with zone_locked", mgr.create("elder-locked-1", 77, [OrcZone._room_entry(after_orc(f, [25, 25, 25, 25], 63, false), 1)], false, 1, "", JOURNEY).get("error", "") == "zone_locked")
	var made: Dictionary = mgr.create("elder-solo-1", 77, [OrcZone._room_entry(after_orc(f, [20, 10, 10, 10], 64), 1)], false, 1, "", JOURNEY)
	ctx.check("room: the Warlock-beaten profile starts an elder_waves room %s" % [made.get("error", "")], made.get("ok", false) and mgr.rooms["elder-solo-1"].room.journey.data.id == JOURNEY)
	if not made.get("ok", false):
		return
	var room = mgr.rooms["elder-solo-1"].room
	var FS = preload("res://logic/fighter.gd").State
	var seen := {}
	var waves_seen := {}
	var boss_ticks := 0
	for i in 30000:
		room.tick()
		var any_enemy := false
		for fid in room.sim.fighters:
			var fighter = room.sim.fighters[fid]
			if fighter.team == "enemy" and fighter.is_alive():
				any_enemy = true
				seen[fighter.enemy_type] = true
				if fighter.enemy_type == "grove_warden":
					boss_ticks += 1
					if boss_ticks < 600: continue  # let the Warden act a moment
				fighter.hp = 0; fighter.state = FS.DEAD
		if any_enemy:
			waves_seen[int(room.sim._waves_released) + 1] = true
		if room.journey.state != Journey.IN_STAGE: break
	ctx.check("room drive: only grove monsters fought, the Bramble Knight and the Warden among them %s" % [seen.keys()],
		seen.has("grove_warden") and seen.has("grove_bramble_knight") and seen.keys().all(func(t): return GROVE.has(t)))
	ctx.check("room drive: all 9 waves came %s" % [waves_seen.keys()], waves_seen.size() == 9)
	ctx.check("room drive: the run is won", room.journey.state == Journey.WON)
	if room.journey.state != Journey.WON:
		return
	var viewer: int = room.connected.keys()[0]
	var meta: Dictionary = room.public_state(viewer).meta
	var mine: Dictionary = meta.get("boss_loot", {}).get(str(viewer), meta.get("boss_loot", {}).get(viewer, {}))
	ctx.check("room snapshot: the won run sends the Warden coin %s" % [meta.get("boss_loot", {}).keys()], meta.has("boss_loot") and str(mine.get("coin", "")) == "coin_grove_warden")
	var d: Dictionary = room.finalize().values()[0]
	ctx.check("settle: boss_elder_tree flagged", bool(d.unlocks.get(Zones.boss_key(ZONE), false)))
	ctx.check("settle: the Warden's coin paid", int(d.stash.materials.get("coin_grove_warden", 0)) >= 1)
	var back = Profile.from_dict(d, f.rules, f.camp)
	ctx.check("settle: the daily boss counts the Grove Warden", back != null and Daily.progress(back, int(Time.get_unix_time_from_system())).any(func(q): return q.id == "daily_boss" and q.current >= 1))
	var items: Array = d.stash.get("items", []) if d.stash is Dictionary else []
	ctx.check("settle: the first Warden kill paid a GOLD (legendary) set piece", items.any(func(raw): return str(raw.get("item_id", "")).begins_with("boss_grove_warden_") and int(raw.get("tier", -1)) == f.rules.tiers.size() - 1))


## Boss 2026-12-05 "the boss drops items too, the gold ones": gold = rules.json tier 'legendary' (color gold). The Warden's
## bow and staff drop at the fixed legendary tier ~10% each; the first kill guarantees a legendary set piece; later kills
## roll the set like the other bosses; pieces are level-25, wearable at 25 not 24; everything shows gold.
func _gold_loot(ctx, f: Dictionary) -> void:
	var rules = f.rules
	var gold: int = rules.tiers.size() - 1
	ctx.check("rules.json: the top tier is legendary and its colour is gold", str(rules.tiers[gold]["id"]) == "legendary" and str(rules.tiers[gold]["color"]) == "gold")
	var entry: Dictionary = BossLoot.boss(ZONE)
	ctx.check("boss_loot elder_tree: the Warden's own set, coin, relic; first kill guarantees legendary; bow + staff ON at fixed legendary 10%",
		entry.get("enemy", "") == "grove_warden" and entry.get("set", "") == "boss_grove_warden" and entry.get("coin", "") == "coin_grove_warden" and entry.get("relic", "") == "relic_grove_warden"
		and str(entry.get("first_kill_min_tier", "")) == "legendary" and bool(entry.get("weapon_drops_enabled", false))
		and Array(entry.get("weapon_drops", [])).map(func(w): return str(w.item)) == GOLD_WEAPONS
		and Array(entry.weapon_drops).all(func(w): return str(w.get("tier", "")) == "legendary" and is_equal_approx(float(w.chance), 0.10)))
	ctx.check("the Warden set has 5 pieces with icons, the coin/relic are camp materials with icons",
		BossLoot.set_pieces(rules, "boss_grove_warden").size() == 5 and BossLoot.set_pieces(rules, "boss_grove_warden").all(func(id): return ResourceLoader.exists(str(rules.catalog.entry(id).icon_path)))
		and f.camp.materials.has("coin_grove_warden") and f.camp.materials.has("relic_grove_warden") and rules.catalog.relics.has("relic_grove_warden"))
	for id in GOLD_WEAPONS:
		var e: Dictionary = rules.catalog.entry(id)
		ctx.check("%s: no_drop, no set, boss elder_tree, level 25, model + icon exist, fixed drop tier legendary" % id,
			bool(e.no_drop) and str(e.set) == "" and str(e.boss) == ZONE and rules.catalog.req_level(id) == 25 and int(e.drop_level) == 25
			and ResourceLoader.exists(str(e.asset_path)) and ResourceLoader.exists(str(e.icon_path)) and BossLoot.weapon_drop_tier(rules, id) == gold
			and not BossLoot.shop_offers(rules).any(func(o): return o.id == id))
	var data = JourneyData.load_by_id(JOURNEY, f.combat.enemies.keys())
	var weapons := {}
	var weapon_tiers_gold := true
	var pieces := 0
	var foreign := 0
	var first_gold := true
	var n := 2000
	for s in n:
		var p = F.past_tutorial(Profile.new_player(rules, f.camp, F.rng(s)))
		var rng := RandomNumberGenerator.new()
		rng.seed = s
		var first := s < 200
		var got: Dictionary = BossLoot.grant(p, rules, f.loot, data, first, 1.0, rng)
		var set_items: Array = got["items"].filter(func(i): return str(rules.catalog.entry(i.item_id).get("set", "")) == "boss_grove_warden")
		pieces += set_items.size()
		if first:
			first_gold = first_gold and set_items.size() == 1 and set_items[0].tier == gold
		for i in got["items"]:
			if GOLD_WEAPONS.has(i.item_id):
				weapons[i.item_id] = int(weapons.get(i.item_id, 0)) + 1
				weapon_tiers_gold = weapon_tiers_gold and i.tier == gold and i.refine_level == 0
			elif not str(i.item_id).begins_with("boss_grove_warden_"):
				foreign += 1
		if p.stash.material_count("coin_grove_warden") < 1 or p.stash.material_count("coin_orc_warlock") > 0:
			foreign += 1
	print("ELDER_LOOT %d wins: weapons %s, set pieces %d (first 200 = first kills)" % [n, weapons, pieces])
	ctx.check("Warden loot: %d wins pay only Warden coins / pieces / weapons (%d foreign)" % [n, foreign], foreign == 0)
	ctx.check("Warden loot: every first kill gives exactly one GOLD set piece", first_gold)
	ctx.check("Warden loot: bow and staff each ~10%% of %d wins (%s), always GOLD at refine +0" % [n, weapons],
		GOLD_WEAPONS.all(func(id): return int(weapons.get(id, 0)) >= 150 and int(weapons.get(id, 0)) <= 250) and weapon_tiers_gold)
	var later: int = pieces - 200
	ctx.check("Warden loot: later kills roll a set piece ~25%% (%d of %d)" % [later, n - 200], later >= int((n - 200) * 0.20) and later <= int((n - 200) * 0.30))
	for id in BossLoot.set_pieces(rules, "boss_grove_warden") + GOLD_WEAPONS:
		var item = preload("res://logic/item_system.gd").create_item(rules, "gw-" + id, str(rules.catalog.entry(id).slot), 0, F.rng(3), "", id)
		var cls := "longbow" if id == "boss_grove_warden_bow" else "magic"
		ctx.check("%s: shows gold at any rolled tier, wearable at card level 25 and not 24" % id,
			BossLoot.shown_tier(rules, id, 0) == gold and Profile.slot_problem(cls, item, rules, 25) == "" and Profile.slot_problem(cls, item, rules, 24) == "level_too_low")
