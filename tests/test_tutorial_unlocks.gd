extends RefCounted
## New-player tutorial rules (design/gdd/tutorial.md 7, acceptance 1-6, 7 (data part) and 9): starter cards and the
## first card in the squad, the Magic gate, old-save migration, server guards, the unlock hook, step order and room refusal.
## Races were removed (Boss 2026-12-06): no race picks, no card_race command; the first card joins the squad at once.
const Deck := preload("res://logic/card_deck.gd")
const Profile := preload("res://logic/profile.gd")
const Commands := preload("res://logic/commands.gd")
const Unlocks := preload("res://logic/unlocks.gd")
const Tutorial := preload("res://logic/tutorial.gd")
const F := preload("res://tests/online_fixture.gd")
const Journey := preload("res://logic/journey.gd")
const JourneyData := preload("res://logic/journey_data.gd")
const SquadMember := preload("res://logic/squad_member.gd")
const Manager := preload("res://server/rooms/manager.gd")
const Runner := preload("res://server/profile/runner.gd")


class FakeSim:
	var _waves_released := 0


func run(ctx) -> void:
	var f := F.make()
	var p = Profile.new_player(f.rules, f.camp, F.rng(3))  # a raw new player (F.make() is past the tutorial)
	# 1. initial(): starter cards with no race field, the first card in the squad, a locked magic card, new-profile flags.
	var deck := Deck.initial()
	ctx.check("AC1 no new card has a race field", deck["cards"].values().all(func(c): return not c.has("race")))
	ctx.check("AC1 the starter classes and magic exist", deck["cards"].has_all(["sword_shield", "greatsword", "longbow", "magic"]))
	ctx.check("AC1 the first two cards are in the new squad (2026-12-08)", deck["squad"] == ["sword_shield", "greatsword"])
	ctx.check("AC1 a new deck validates", Deck.validate(deck) == "")
	ctx.check("AC1 magic is locked for a new profile", not Unlocks.is_class_unlocked(p, "magic") and Unlocks.is_class_unlocked(p, "longbow"))
	ctx.check("AC1 new profile: unlock false, step ''", p.unlocks.get("magic_runeborn") == false and p.tutorial["step"] == "")
	ctx.check("AC1 new cards wear their class kit", p.loadout_of("greatsword") != null and p.loadout_of("greatsword").item_at("weapon", 0) != null)
	ctx.check("AC1 a new player may fight at once", Commands.fight_problem(p) == "")
	var saved = Profile.from_dict(JSON.parse_string(JSON.stringify(p.to_dict())), f.rules, f.camp)
	ctx.check("AC1 a new profile survives save/load", saved != null and saved.tutorial == p.tutorial and saved.unlocks == p.unlocks and saved.card_deck == p.card_deck)

	# 2. Migration of an old save (no tutorial block, old race fields, a 3-card squad).
	var old: Dictionary = JSON.parse_string(JSON.stringify(p.to_dict()))
	old.erase("tutorial")
	old.erase("unlocks")
	var cards_before: Dictionary = old["card_deck"]["cards"].duplicate(true)
	for c in old["card_deck"]["cards"]:
		old["card_deck"]["cards"][c]["race"] = "elf"
	old["card_deck"]["squad"] = ["sword_shield", "greatsword", "longbow"]
	var m = Profile.from_dict(old.duplicate(true), f.rules, f.camp)
	ctx.check("AC2 old save: step done, tour done, unlocked", m != null and m.tutorial["step"] == "done" and m.tutorial["tour_done"] and m.tutorial["unlock_seen"] and Unlocks.unlocked(m))
	ctx.check("AC2 old save: race dropped, cards otherwise unchanged, squad cut to its first two cards (SQUAD_MAX 2)", m.card_deck["cards"] == cards_before and m.card_deck["squad"] == ["sword_shield", "greatsword"])
	var m2 = Profile.from_dict(JSON.parse_string(JSON.stringify(m.to_dict())), f.rules, f.camp)
	ctx.check("AC2 migration is idempotent", m2.to_dict() == m.to_dict())

	# 3. card_race and the old tree commands are gone: rejected cleanly by the authority.
	for cmd in [{"type": "card_race", "class": "longbow", "race": "elf"}, {"type": "tree_learn", "card": "longbow", "node": "x"},
			{"type": "tree_save", "card": "longbow", "draft": {}}, {"type": "tree_reset_class", "card": "longbow"}, {"type": "tree_reset_race", "card": "longbow"}]:
		var before: Dictionary = p.to_dict()
		ctx.check("AC3 removed command %s -> unknown_command, nothing changes" % cmd["type"], _cmd(f, p, cmd) == "unknown_command" and p.to_dict() == before)
	ctx.check("AC3 the profile runner no longer allows card_race / tree_*", not Runner.ALLOWED.has("card_race") and not Runner.ALLOWED.any(func(c): return str(c).begins_with("tree_")))
	var runner := Runner.new()
	var made_new: Dictionary = runner.execute({"v": 1, "state": null, "seed": "abcdef012345678", "name": "", "command": null})
	var online: Dictionary = runner.execute({"v": 1, "state": {"profile": made_new.profile, "rng_state": made_new.rng_state}, "seed": "abcdef012345678", "name": "", "command": {"type": "card_race", "class": "longbow", "race": "elf"}})
	ctx.check("AC3 the profile runner refuses card_race without crashing (%s)" % str(online.get("error", "")), not online.get("ok", false) and not str(online.get("error", "")).is_empty())

	# 4. Squad/fight with locked cards.
	ctx.check("AC4 squad with a locked card refused", _cmd(f, p, {"type": "card_squad", "squad": ["magic"]}) == "locked")
	ctx.check("AC4 squad of an unlocked card ok", _cmd(f, p, {"type": "card_squad", "squad": ["longbow"]}) == "ok")
	var g = Profile.from_dict(JSON.parse_string(JSON.stringify(p.to_dict())), f.rules, f.camp)
	g.card_deck["squad"] = []
	ctx.check("AC4 fight guard: empty squad refused", Commands.fight_problem(g) == "no_squad")
	g.card_deck["squad"] = ["magic"]
	ctx.check("AC4 fight guard: locked card refused", Commands.fight_problem(g) == "locked")
	g.card_deck["squad"] = ["longbow"]
	ctx.check("AC4 fight guard: an unlocked squad may fight", Commands.fight_problem(g) == "")
	var mgr = Manager.new()
	mgr.squad_rooms = true  # the card-squad (auto-battler) rooms carry the guards
	var locked: Dictionary = g.to_dict()
	locked["card_deck"]["squad"] = ["magic"]  # tampered: magic is locked
	var made: Dictionary = mgr.create("tutorialfightguard", 5, [{"id": 1, "profile": locked}], false, 1)
	ctx.check("AC4 room fight start refused for a locked squad %s" % [made], not made.get("ok", true))

	# 5. Battle-result unlock hook.
	ctx.check("AC5 cleared 8 does not unlock", not Unlocks.on_battle_result(p, "goblin_waves", 8) and not Unlocks.unlocked(p))
	ctx.check("AC5 another journey does not unlock", not Unlocks.on_battle_result(p, "ink_road", 12) and not Unlocks.unlocked(p))
	var j = _wave_journey(f, p)
	var sim := FakeSim.new()
	sim._waves_released = 8
	j.note_waves(sim)
	j.died()
	ctx.check("AC5 a goblin_waves run ending at 8 cleared does not unlock", not Unlocks.unlocked(p))
	var p2 = Profile.from_dict(JSON.parse_string(JSON.stringify(p.to_dict())), f.rules, f.camp)
	var j2 = _wave_journey(f, p2)
	var sim2 := FakeSim.new()
	sim2._waves_released = 9
	j2.note_waves(sim2)
	j2.died()
	ctx.check("AC5 a goblin_waves run with 9 cleared (the Chief) unlocks", Unlocks.unlocked(p2) and j2.cleared_wave() == 9)

	# 6. tutorial_step order, skip, replay.
	var t = Profile.new_player(f.rules, f.camp, F.rng(9))
	ctx.check("AC6 out-of-order step refused, step unchanged", _cmd(f, t, {"type": "tutorial_step", "step": "battle_tip"}) == "invalid_step" and t.tutorial["step"] == "")
	ctx.check("AC6 the next step is accepted", _cmd(f, t, {"type": "tutorial_step", "step": "welcome"}) == "ok" and t.tutorial["step"] == "fight")
	ctx.check("AC6 skip_tour refused outside the tour", _cmd(f, t, {"type": "tutorial_step", "step": "skip_tour"}) == "invalid_step")
	ctx.check("AC6 replay refused before the tour", _cmd(f, t, {"type": "tutorial_replay"}) != "ok")
	for id in ["fight", "battle_tip"]:
		_cmd(f, t, {"type": "tutorial_step", "step": id})
	ctx.check("AC6 walked to the tour %s" % [t.tutorial], t.tutorial["step"] == "tour_equip")
	ctx.check("AC6 skip_tour sets tour_done", _cmd(f, t, {"type": "tutorial_step", "step": "skip_tour"}) == "ok" and t.tutorial["tour_done"] and t.tutorial["step"] == "done")
	var deck_before: Dictionary = t.card_deck.duplicate(true)
	ctx.check("AC6 replay resets the tour fields only", _cmd(f, t, {"type": "tutorial_replay"}) == "ok" and t.tutorial["step"] == "tour_equip" and not t.tutorial["tour_done"] and t.card_deck == deck_before)
	t.unlocks["magic_runeborn"] = true
	t.tutorial["step"] = "done"
	ctx.check("AC6 the unlock steps open once unlocked", Tutorial.current(t) == "unlock_ceremony")
	ctx.check("AC6 the unlock ceremony is the last step (no race pick)", _cmd(f, t, {"type": "tutorial_step", "step": "unlock_ceremony"}) == "ok" and t.tutorial["step"] == "done" and t.tutorial["unlock_seen"])
	ctx.check("AC6 the profile runner allows the tutorial commands", Runner.ALLOWED.has("tutorial_step") and Runner.ALLOWED.has("tutorial_replay"))
	# An old save standing on a removed step resumes at the step after it.
	var r = Profile.new_player(f.rules, f.camp, F.rng(10))
	r.tutorial["step"] = "race_gs_pick"
	ctx.check("AC6 old save on a removed race step resumes at fight", Tutorial.current(r) == "fight" and _cmd(f, r, {"type": "tutorial_step", "step": "fight"}) == "ok" and r.tutorial["step"] == "battle_tip")
	r.tutorial["step"] = "tour_skills"
	ctx.check("AC6 old save on the removed skill-tree tour step resumes at tour_smith", Tutorial.current(r) == "tour_smith")
	r.tutorial["step"] = "alliance"
	ctx.check("AC6 an old save on the removed alliance step is not past battle_tip", not Tutorial.past(r, "battle_tip"))

	# 7 (data part). steps.json loads and is sound.
	ctx.check("AC7 steps.json version 1", Tutorial.version() == 1)
	ctx.check("AC7 steps.json has no problems %s" % [Tutorial.problems(Tutorial.data())], Tutorial.problems(Tutorial.data()).is_empty())
	ctx.check("AC7 no race / alliance / skill-tree steps remain", Tutorial.steps().all(func(st): return not str(st["id"]).begins_with("race_") and not str(st["id"]) in ["alliance", "tour_skills", "unlock_pick"] and str(st["screen"]) != "race_picker"))
	ctx.check("AC7 the unlock journey is a real journey file", JourneyData.load_by_id(Unlocks.unlock_journey(), f.combat.enemies.keys()).id == Unlocks.unlock_journey())

	# 9. Online rooms refused before battle_tip.
	var fresh = Profile.new_player(f.rules, f.camp, F.rng(11))
	ctx.check("a new player's squad is fight-ready without any pick", fresh.card_deck["squad"] == ["sword_shield", "greatsword"] and Commands.fight_problem(fresh) == "")
	var lobby: Dictionary = mgr.create("tutorialroomguard1", 6, [{"id": 1, "profile": fresh.to_dict()}], true, 2)
	ctx.check("AC9 a shared room is refused with tutorial", lobby.get("error") == "tutorial")
	ctx.check("AC9 not past battle_tip", not Tutorial.past(fresh, "battle_tip"))
	fresh.tutorial["step"] = "tour_equip"
	ctx.check("AC9 past battle_tip after the fight steps", Tutorial.past(fresh, "battle_tip"))
	var lobby2: Dictionary = mgr.create("tutorialroomguard2", 6, [{"id": 1, "profile": fresh.to_dict()}], true, 2)
	ctx.check("AC9 the room is not refused after battle_tip %s" % [lobby2], lobby2.get("error", "") != "tutorial")


func _cmd(f: Dictionary, p, command: Dictionary) -> String:
	var result: Dictionary = Commands.apply({"profile": p, "rules": f.rules, "camp": f.camp, "location": "camp", "cosmetics": f.cosmetics}, command, F.rng(1))
	return "ok" if result.get("ok", false) else str(result.get("error", ""))


func _wave_journey(f: Dictionary, p):
	var data = JourneyData.load_by_id("goblin_waves", f.combat.enemies.keys())
	var trip = preload("res://logic/run.gd").start(p, f.camp)
	return Journey.start(data, SquadMember.make_squad(trip, ["longbow"])[0], f.rules, f.loot, f.combat.weapon_ids, 77)
