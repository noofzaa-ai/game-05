extends RefCounted
## Old saves after races, ultimates, combos and the per-card skill tree were removed (Boss 2026-12-06, build system
## step 1). A realistic save from before (cards with "race" and "skill_tree", race-art weapons of another class's art, a
## 3-card squad, levels, looks, gear, gold, quests, unlocks, tutorial mid-way on a removed step) must load with every
## card, level, look, item, gold, material, quest and unlock kept; only the race / tree fields go and the squad is cut
## to its first card. Loading is idempotent, and the server profile runner accepts the same save.
const Profile := preload("res://logic/profile.gd")
const Deck := preload("res://logic/card_deck.gd")
const ItemSystem := preload("res://logic/item_system.gd")
const Tutorial := preload("res://logic/tutorial.gd")
const Runner := preload("res://server/profile/runner.gd")
const LOOK_PARTS := ["hair", "outfit", "eye_color", "skin", "makeup", "iris_style", "hair_color"]


func run(ctx) -> void:
	var rules = preload("res://logic/item_rules_loader.gd").load_default()
	var camp = preload("res://logic/camp_data_loader.gd").load_default(rules.tiers.size())
	var old := _old_save(rules, camp)
	var raw: Dictionary = JSON.parse_string(JSON.stringify(old))  # as stored (JSON numbers are floats)
	var p = Profile.from_dict(raw.duplicate(true), rules, camp)
	ctx.check("old save: loads", p != null)
	if p == null:
		return
	var deck: Dictionary = p.card_deck
	ctx.check("old save: every card is kept", deck["cards"].keys().size() == 4 and Deck.validate(deck) == "")
	ctx.check("old save: no card keeps a race or a skill tree", deck["cards"].values().all(func(c): return not c.has("race") and not c.has("skill_tree")))
	var looks_ok := true
	for card in raw["card_deck"]["cards"]:
		for part in LOOK_PARTS:
			looks_ok = looks_ok and str(deck["cards"][card].get(part, "?")) == str(raw["card_deck"]["cards"][card].get(part, "?"))
	ctx.check("old save: every look (hair, outfit, eyes, skin, makeup, iris, hair colour) is kept", looks_ok)
	ctx.check("old save: card levels and XP are kept (tree points dropped, levels stay)",
		int(deck["cards"]["greatsword"]["progress"]["level"]) == 18 and int(deck["cards"]["greatsword"]["progress"]["xp"]) == 40
		and int(deck["cards"]["longbow"]["progress"]["level"]) == 7 and int(deck["cards"]["magic"]["progress"]["level"]) == 12)
	ctx.check("old save: the 3-card squad keeps its first two cards (SQUAD_MAX 2, director 2026-12-08)", deck["squad"] == ["greatsword", "longbow"])
	ctx.check("old save: gold and materials are kept", p.stash.gold == 12345 and p.stash.materials.hash() == _materials(raw))
	ctx.check("old save: every item is kept (same instance ids, item ids, tiers, refine)", _items(p) == _items_raw(rules, camp, raw))
	ctx.check("old save: a Viking-art longbow stays the same item (art is not a race)", _worn_id(p, "longbow", "weapon") == "race_viking_longbow_weapon")
	ctx.check("old save: the race shield in the stash is kept", p.stash.items.any(func(it): return it.item_id == "race_elf_shield"))
	ctx.check("old save: unlocks and boss flags are kept", p.unlocks.get("magic_runeborn") == true and p.unlocks.get("boss_goblin_base") == true)
	ctx.check("old save: name, camp level and appearance are kept", p.name == "Oldtimer" and p.camp_level == int(raw["camp_level"]) and str(p.appearance.get("hair", "")) == str(raw["appearance"].get("hair", "")))
	ctx.check("old save: a tutorial stopped on a removed race step resumes at the fight step", Tutorial.current(p) == "fight")
	var again = Profile.from_dict(JSON.parse_string(JSON.stringify(p.to_dict())), rules, camp)
	ctx.check("old save: loading again changes nothing (idempotent)", again != null and again.to_dict() == p.to_dict())
	var runner := Runner.new()
	var out: Dictionary = runner.execute({"v": 1, "state": {"profile": raw.duplicate(true), "rng_state": "123"}, "seed": "abcdef012345678", "name": "Oldtimer", "command": {"type": "card_look", "class": "magic", "part": "hair", "choice": str(raw["card_deck"]["cards"]["magic"]["hair"])}})
	ctx.check("old save: the server profile runner accepts it (%s)" % str(out.get("error", "")), out.get("ok", false))
	if out.get("ok", false):
		var cards: Dictionary = out["profile"]["card_deck"]["cards"]
		ctx.check("old save: the runner's saved profile has no race / tree fields and the same levels",
			cards.values().all(func(c): return not c.has("race") and not c.has("skill_tree")) and int(cards["greatsword"]["progress"]["level"]) == 18)
	var removed: Dictionary = runner.execute({"v": 1, "state": {"profile": raw.duplicate(true), "rng_state": "123"}, "seed": "abcdef012345678", "name": "Oldtimer", "command": {"type": "tree_learn", "card": "magic", "node": "mg_t1_a"}})
	ctx.check("old save: a removed command (tree_learn) is refused cleanly (%s)" % str(removed.get("error", "")), not removed.get("ok", false))


## A save as the game wrote it before the removal (built from a real profile, then given the old fields).
func _old_save(rules, camp) -> Dictionary:
	var rng := RandomNumberGenerator.new()
	rng.seed = 4242
	var p = Profile.new_player(rules, camp, rng)
	p.name = "Oldtimer"
	p.created = true
	p.stash.gold = 12345
	for id in camp.materials.keys().slice(0, 3):
		p.stash.add_material(str(id), 7)
	p.unlocks = {"magic_runeborn": true, "boss_goblin_base": true}
	var levels := {"sword_shield": 3, "greatsword": 18, "longbow": 7, "magic": 12}
	for card in levels:
		p.card_deck["cards"][card]["progress"] = {"level": levels[card], "xp": 40 if card == "greatsword" else 0}
	p.card_deck["cards"]["magic"]["hair_color"] = "#3a5fcd"
	var bow = ItemSystem.create_item(rules, "drop-old-bow", "weapon", 2, rng, "", "race_viking_longbow_weapon")
	bow.refine_level = 4
	p.loadout_of("longbow").unequip("weapon", 0)
	p.loadout_of("longbow").equip(bow)
	p.stash.add_item(ItemSystem.create_item(rules, "drop-old-shield", "offhand", 1, rng, "", "race_elf_shield"))
	p.stash.add_item(ItemSystem.create_item(rules, "drop-old-staff", "weapon", 3, rng, "", "race_human_magic_weapon"))
	var d: Dictionary = p.to_dict()
	var races := {"sword_shield": "human", "greatsword": "viking", "longbow": "viking", "magic": "runeborn"}
	for card in races:
		d["card_deck"]["cards"][card]["race"] = races[card]
		d["card_deck"]["cards"][card]["skill_tree"] = {"class": ["x_t1_a"], "race": ["y_r1"], "combo": []}
	d["card_deck"]["squad"] = ["greatsword", "longbow", "sword_shield"]
	d["tutorial"] = {"version": 1, "step": "race_lb_pick", "tour_done": false, "unlock_seen": false}
	return d


func _materials(raw: Dictionary) -> int:
	var m := {}
	for k in raw["stash"].get("materials", {}):
		m[k] = int(raw["stash"]["materials"][k])
	return m.hash()


## [instance id, item id, tier, refine] of everything worn or stored, sorted.
func _items(p) -> Array:
	var out: Array = []
	for list in p.worn_lists() + [p.stash.items, p.vault.items]:
		for it in list:
			out.append([str(it.id), str(it.item_id), int(it.tier), int(it.refine_level)])
	out.sort()
	return out


func _items_raw(rules, camp, raw: Dictionary) -> Array:
	var clean: Dictionary = raw.duplicate(true)
	clean["card_deck"] = {}  # the same save without its deck: the gear does not depend on races
	return _items(Profile.from_dict(clean, rules, camp))


func _worn_id(p, card: String, slot: String) -> String:
	var it = p.loadout_of(card).item_at(slot, 0)
	return str(it.item_id) if it != null else ""
