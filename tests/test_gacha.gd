extends RefCounted
## Gacha economy (Boss 2026-12-15, logic/gacha.gd, data/cosmetics/gacha.json): a zone boss kill on a won run gives 1 gacha
## coin per account (authority), a pull costs 1 coin and rolls on the server only, rates 80/17/3, a legendary within 60
## pulls (per box), duplicates become shards, two cosmetic boxes (Summoner outfits; Card looks, empty for now), the
## profile block migrates once (Profile.gacha_version) and round-trips, and the server refuses client-forged results.
const F := preload("res://tests/online_fixture.gd")
const Gacha := preload("res://logic/gacha.gd")
const Commands := preload("res://logic/commands.gd")
const Profile := preload("res://logic/profile.gd")
const Journey := preload("res://logic/journey.gd")
const JourneyData := preload("res://logic/journey_data.gd")
const SquadMember := preload("res://logic/squad_member.gd")
const Runner := preload("res://server/profile/runner.gd")


func run(ctx) -> void:
	_data(ctx)
	_coins(ctx)
	_pull_cost(ctx)
	_rates(ctx)
	_pity(ctx)
	_duplicates(ctx)
	_migration(ctx)
	_server(ctx)
	_shard_exchange(ctx)
	_shard_server(ctx)


func _data(ctx) -> void:
	var c := Gacha.config()
	ctx.check("gacha: data is sound %s" % [Gacha.problems()], Gacha.problems().is_empty())
	ctx.check("gacha: PO defaults 1 coin per boss kill, 1 coin per pull, 80/17/3, pity 60",
		int(c.coins_per_boss_kill) == 1 and Gacha.cost() == 1 and int(c.rates.common) == 80 and int(c.rates.rare) == 17 and int(c.rates.legendary) == 3 and int(c.pity_pulls) == 60)
	ctx.check("gacha: two boxes, summoner and card", Gacha.box_ids() == ["card", "summoner"])
	var ids: Array = Gacha.pool("summoner").map(func(e): return str(e.id))
	ids.sort()
	ctx.check("gacha: the summoner box holds the 3 pullable outfits, not the default Academy (%s)" % [ids], ids == ["alchemist", "ranger", "royal"])
	var rarity_of := {}
	for entry in Gacha.pool("summoner"):
		rarity_of[str(entry.id)] = str(entry.rarity)
	ctx.check("gacha: ranger common, royal rare, alchemist legendary", rarity_of == {"ranger": "common", "royal": "rare", "alchemist": "legendary"})
	ctx.check("gacha: the card box exists with no content yet", Gacha.pool("card").is_empty())
	var stat_free := true
	for b in Gacha.box_ids():
		for entry in Gacha.pool(b):
			stat_free = stat_free and entry.keys().all(func(k): return k in ["id", "rarity"])
	ctx.check("gacha: box entries carry no stats (cosmetic only)", stat_free)
	ctx.check("gacha: the diamond exchange is off (no payment built)", not bool(c.exchange.enabled))


static func _journey(f: Dictionary, p, journey_id: String, seed_value: int = 77):
	var data = JourneyData.load_by_id(journey_id, f.combat.enemies.keys())
	var trip = F.Run.start(p, f.camp)
	return Journey.start(data, SquadMember.make_squad(trip, ["longbow"])[0], f.rules, f.loot, f.combat.weapon_ids, seed_value)


func _coins(ctx) -> void:
	var f := F.make()
	var kills := {}
	for id in ["goblin_waves", "mummy_waves", "orc_waves", "elder_waves"]:
		kills[id] = Gacha.boss_kills(JourneyData.load_by_id(id, f.combat.enemies.keys()))
	ctx.check("gacha: zone bosses per journey (goblin 1, pyramid pair 2, orc 1, grove 1: the Bramble Knight mini-boss is not one) %s" % [kills],
		kills == {"goblin_waves": 1, "mummy_waves": 2, "orc_waves": 1, "elder_waves": 1})
	ctx.check("gacha: a new account has 0 coins", Gacha.coins(f.profile) == 0)
	# Won run: the boss is down -> 1 coin, paid once.
	var p = f.profile
	var j = _journey(f, p, "goblin_waves")
	j.state = Journey.WON
	j.pay_card_xp()
	ctx.check("gacha: a won goblin run gives 1 coin (%d)" % Gacha.coins(p), Gacha.coins(p) == 1 and int(j.gacha_coins.get("1", 0)) == 1)
	j.pay_card_xp()
	ctx.check("gacha: a repeated run end does not pay again", Gacha.coins(p) == 1)
	var restored = Journey.from_dict(JSON.parse_string(JSON.stringify(j.to_dict())), j.data, f.rules, f.camp, f.loot, f.combat.weapon_ids)
	ctx.check("gacha: the journey checkpoint keeps the paid coins", restored != null and int(restored.gacha_coins.get("1", 0)) == 1)
	# Normal kills only: a lost run that cleared 8 waves of normal monsters gives nothing.
	var g := F.make(78)
	var lost = _journey(g, g.profile, "goblin_waves")
	lost.waves_cleared = 8
	lost.died()
	lost.pay_card_xp()
	ctx.check("gacha: a lost run (normal kills only, no boss) gives 0 coins", Gacha.coins(g.profile) == 0 and lost.gacha_coins.is_empty())
	# The pyramid's boss pair = 2 boss kills.
	var h := F.make(79)
	var pyramid = _journey(h, h.profile, "mummy_waves")
	pyramid.state = Journey.WON
	pyramid.pay_card_xp()
	ctx.check("gacha: a won pyramid run (Pharaoh + High Wizard) gives 2 coins (%d)" % Gacha.coins(h.profile), Gacha.coins(h.profile) == 2)
	# A normal monster's kill in the sim never touches coins (no per-kill grant exists).
	ctx.check("gacha: no client-reachable command grants coins", not Runner.ALLOWED.any(func(k): return str(k).contains("coin") or str(k) == "gacha_grant"))


func _pull_cost(ctx) -> void:
	var f := F.make()
	var p = f.profile
	var r: Dictionary = Commands.apply(f, {"type": "gacha_pull", "box": "summoner"}, F.rng(5))
	ctx.check("gacha: a pull at 0 coins is refused and changes nothing", not r.ok and r.error == "not_enough_coins" and Gacha.coins(p) == 0 and Gacha.owned(p, "summoner").is_empty())
	p.gacha.coins = 1
	r = Commands.apply(f, {"type": "gacha_pull", "box": "summoner"}, F.rng(5))
	ctx.check("gacha: a pull costs 1 coin and gives one outfit", r.ok and Gacha.coins(p) == 0 and r.pulls.size() == 1 and Gacha.owns(p, "summoner", str(r.pulls[0].id)))
	r = Commands.apply(f, {"type": "gacha_pull", "box": "summoner"}, F.rng(5))
	ctx.check("gacha: the next pull at 0 coins is refused again", not r.ok and r.error == "not_enough_coins")
	p.gacha.coins = 3
	r = Commands.apply(f, {"type": "gacha_pull", "box": "summoner", "count": 5}, F.rng(5))
	ctx.check("gacha: a 5-pull with 3 coins is refused whole", not r.ok and Gacha.coins(p) == 3)
	r = Commands.apply(f, {"type": "gacha_pull", "box": "summoner", "count": 3}, F.rng(5))
	ctx.check("gacha: a 3-pull costs 3 coins", r.ok and r.pulls.size() == 3 and Gacha.coins(p) == 0)
	p.gacha.coins = 50
	r = Commands.apply(f, {"type": "gacha_pull", "box": "card"}, F.rng(5))
	ctx.check("gacha: the empty card box refuses a pull and keeps the coins", not r.ok and r.error == "box_empty" and Gacha.coins(p) == 50)
	r = Commands.apply(f, {"type": "gacha_pull", "box": "nope"}, F.rng(5))
	ctx.check("gacha: an unknown box is refused", not r.ok and Gacha.coins(p) == 50)
	r = Commands.apply(f, {"type": "gacha_pull", "box": "summoner", "count": 11}, F.rng(5))
	ctx.check("gacha: more than 10 pulls in one command is refused", not r.ok and Gacha.coins(p) == 50)
	r = Commands.apply(f, {"type": "gacha_pull", "box": "summoner", "count": 0}, F.rng(5))
	ctx.check("gacha: 0 pulls is refused", not r.ok and Gacha.coins(p) == 50)
	var away := f.duplicate()
	away["location"] = "rest"
	away["run"] = f.run
	r = Commands.apply(away, {"type": "gacha_pull", "box": "summoner"}, F.rng(5))
	ctx.check("gacha: pulls happen in camp only", not r.ok and Gacha.coins(p) == 50)
	ctx.check("gacha: owned summoner outfits are exposed for the avatar (default + owned)", Gacha.summoner_outfits(p).has("academy") and Gacha.owned(p, "summoner").all(func(id): return Gacha.summoner_outfits(p).has(id)))


## A profile stand-in with only the gacha block (the pull rules read nothing else).
class Holder:
	var gacha: Dictionary = Gacha.empty_state()
	var diamonds := 0


func _rates(ctx) -> void:
	var c: Dictionary = Gacha.config().duplicate(true)
	c["pity_pulls"] = 0  # rates alone
	var holder := Holder.new()
	var rng := F.rng(2026)
	var n := 30000
	holder.gacha.coins = n
	var counts := {"common": 0, "rare": 0, "legendary": 0}
	for i in n / 10:
		var r: Dictionary = Gacha.pull(holder, "summoner", 10, rng, c)
		for one in r.pulls:
			counts[one.rarity] += 1
	var pct := func(k): return 100.0 * float(counts[k]) / float(n)
	ctx.check("gacha: %d seeded pulls land on the rates (common %.2f%%, rare %.2f%%, legendary %.2f%%)" % [n, pct.call("common"), pct.call("rare"), pct.call("legendary")],
		absf(pct.call("common") - 80.0) < 1.0 and absf(pct.call("rare") - 17.0) < 1.0 and absf(pct.call("legendary") - 3.0) < 0.5)
	ctx.check("gacha: roll edges follow the weights", Gacha.roll_rarity(0.0) == "common" and Gacha.roll_rarity(0.7999) == "common" and Gacha.roll_rarity(0.80) == "rare" and Gacha.roll_rarity(0.9699) == "rare" and Gacha.roll_rarity(0.97) == "legendary" and Gacha.roll_rarity(0.99999) == "legendary")
	# Same seed -> same results (the server's rng_state decides, nothing else).
	var a := Holder.new(); a.gacha.coins = 10
	var b := Holder.new(); b.gacha.coins = 10
	var ra: Dictionary = Gacha.pull(a, "summoner", 10, F.rng(9))
	var rb: Dictionary = Gacha.pull(b, "summoner", 10, F.rng(9))
	ctx.check("gacha: a seed repeats", ra.pulls == rb.pulls)
	# With pity on (real data): effective legendary rate and the longest gap.
	var live := Holder.new()
	live.gacha.coins = n
	var lrng := F.rng(77)
	var gap := 0
	var longest := 0
	var legendaries := 0
	for i in n / 10:
		for one in Gacha.pull(live, "summoner", 10, lrng).pulls:
			gap += 1
			if one.rarity == "legendary":
				legendaries += 1
				longest = maxi(longest, gap)
				gap = 0
	ctx.check("gacha: with pity, %d pulls: legendary %.2f%%, longest wait %d pulls (<= 60)" % [n, 100.0 * legendaries / n, longest], longest <= 60 and longest >= 40)


func _pity(ctx) -> void:
	var c: Dictionary = Gacha.config().duplicate(true)
	c["rates"] = {"common": 100, "rare": 0, "legendary": 0}  # only pity can give a legendary
	var holder := Holder.new()
	holder.gacha.coins = 200
	var rng := F.rng(3)
	var first_legendary := -1
	for i in 120:
		var one: Dictionary = Gacha.pull(holder, "summoner", 1, rng, c).pulls[0]
		if one.rarity == "legendary":
			if first_legendary < 0:
				first_legendary = i + 1
				ctx.check("gacha: the pity pull is flagged", bool(one.pity))
				ctx.check("gacha: the counter resets after the legendary", Gacha.pity(holder, "summoner") == 0)
		elif first_legendary < 0:
			pass
	ctx.check("gacha: pity gives the legendary on pull 60 exactly (%d)" % first_legendary, first_legendary == 60)
	ctx.check("gacha: after 120 pulls the counter is back at 0 (second pity at 120)", Gacha.pity(holder, "summoner") == 0)
	ctx.check("gacha: the pity counter is per box (card box untouched)", Gacha.pity(holder, "card") == 0)
	var natural := Holder.new()
	natural.gacha.coins = 10
	natural.gacha.pity["summoner"] = 30
	var nc: Dictionary = c.duplicate(true)
	nc["rates"] = {"common": 0, "rare": 0, "legendary": 100}
	var got: Dictionary = Gacha.pull(natural, "summoner", 1, F.rng(4), nc).pulls[0]
	ctx.check("gacha: a natural legendary resets the counter and is not flagged pity", got.rarity == "legendary" and not bool(got.pity) and Gacha.pity(natural, "summoner") == 0)
	var no_legend: Dictionary = c.duplicate(true)
	no_legend["boxes"] = {"summoner": {"pool": [{"id": "academy", "rarity": "common"}]}}
	var plain := Holder.new()
	plain.gacha.coins = 70
	var ok := true
	for i in 70:
		ok = ok and Gacha.pull(plain, "summoner", 1, rng, no_legend).pulls[0].id == "academy"
	ctx.check("gacha: a box without a legendary never breaks at the pity pull", ok and Gacha.pity(plain, "summoner") == 70)


func _duplicates(ctx) -> void:
	var holder := Holder.new()
	holder.gacha.coins = 400
	var rng := F.rng(11)
	var shards := 0
	var duplicates := 0
	var by_rarity := {"common": 1, "rare": 5, "legendary": 20}
	var ok := true
	for i in 40:
		for one in Gacha.pull(holder, "summoner", 10, rng).pulls:
			if bool(one.new):
				ok = ok and int(one.shards) == 0
			else:
				duplicates += 1
				shards += int(one.shards)
				ok = ok and int(one.shards) == by_rarity[one.rarity]
	ctx.check("gacha: each outfit is new once, then duplicates give shards by rarity", ok and duplicates == 400 - Gacha.owned(holder, "summoner").size())
	ctx.check("gacha: shards add up per box (%d)" % shards, Gacha.shards(holder, "summoner") == shards and Gacha.shards(holder, "card") == 0)
	ctx.check("gacha: an owned id is listed once", Gacha.owned(holder, "summoner").size() == 3)


func _migration(ctx) -> void:
	var f := F.make()
	var p = f.profile
	ctx.check("gacha: a new account is at the gacha version", p.gacha_version == Profile.GACHA_VERSION and p.gacha == Gacha.empty_state())
	var old: Dictionary = JSON.parse_string(JSON.stringify(p.to_dict()))
	old.erase("gacha")
	old.erase("gacha_version")
	var loaded = Profile.from_dict(old, f.rules, f.camp)
	ctx.check("gacha: an old save gets an empty gacha block and the version", loaded != null and loaded.gacha == Gacha.empty_state() and loaded.gacha_version == Profile.GACHA_VERSION)
	p.gacha = {"coins": 7, "owned": {"summoner": ["royal", "academy"]}, "pity": {"summoner": 12, "card": 3}, "shards": {"summoner": 25}}
	var saved: Dictionary = JSON.parse_string(JSON.stringify(p.to_dict()))
	var again = Profile.from_dict(saved, f.rules, f.camp)
	ctx.check("gacha: coins, owned, pity and shards survive a JSON save", again != null and again.gacha == p.gacha)
	var third = Profile.from_dict(JSON.parse_string(JSON.stringify(again.to_dict())), f.rules, f.camp) if again != null else null
	ctx.check("gacha: the round trip is stable", third != null and third.to_dict() == again.to_dict())
	var bad: Dictionary = saved.duplicate(true)
	bad["gacha"] = {"coins": -40, "owned": {"summoner": ["royal", "royal", 5, ""]}, "pity": {"summoner": "x", "card": -2}, "shards": "lots"}
	var cleaned = Profile.from_dict(bad, f.rules, f.camp)
	ctx.check("gacha: a broken block loads safe (no negative coins, no repeats)", cleaned != null and cleaned.gacha == {"coins": 0, "owned": {"summoner": ["royal"]}, "pity": {"card": 0}, "shards": {}})
	var ahead: Dictionary = saved.duplicate(true)
	ahead["gacha_version"] = Profile.GACHA_VERSION + 1
	var later = Profile.from_dict(ahead, f.rules, f.camp)
	ctx.check("gacha: a later version keeps its coins", later != null and Gacha.coins(later) == 7 and later.gacha_version == Profile.GACHA_VERSION + 1)


func _server(ctx) -> void:
	var runner := Runner.new()
	var made: Dictionary = runner.execute({"v": 1, "state": null, "seed": "00000000000004e", "name": "Hero", "command": null})
	ctx.check("gacha: the authority's new account has the gacha block", made.ok and made.profile.has("gacha") and int(made.profile.gacha.coins) == 0 and int(made.profile.gacha_version) == Profile.GACHA_VERSION)
	var stored: Dictionary = JSON.parse_string(JSON.stringify(made.profile))
	stored.erase("gacha"); stored.erase("gacha_version")
	var migrated: Dictionary = runner.execute({"v": 1, "state": {"profile": stored, "rng_state": made.rng_state}, "seed": "00000000000004e", "name": "Hero", "command": null})
	ctx.check("gacha: the authority migrates a stored save without the block", migrated.ok and int(migrated.profile.gacha_version) == Profile.GACHA_VERSION)
	var broke: Dictionary = runner.execute({"v": 1, "state": {"profile": made.profile, "rng_state": made.rng_state}, "seed": "00000000000004e", "name": "Hero", "command": {"type": "gacha_pull", "box": "summoner"}})
	ctx.check("gacha: the authority refuses a pull at 0 coins", not broke.ok and broke.error == "not_enough_coins")
	var rich: Dictionary = JSON.parse_string(JSON.stringify(made.profile))
	rich.gacha.coins = 2
	var state := {"profile": rich, "rng_state": made.rng_state}
	var forged := [
		{"type": "gacha_pull", "box": "summoner", "result": "alchemist"},
		{"type": "gacha_pull", "box": "summoner", "id": "alchemist", "rarity": "legendary"},
		{"type": "gacha_pull", "box": "summoner", "coins": 999},
		{"type": "gacha_pull", "box": "summoner", "pity": true},
		{"type": "gacha_pull", "box": "summoner", "count": "10"},
		{"type": "gacha_pull"},
		{"type": "gacha_grant", "coins": 50},
		{"type": "gacha_award", "kills": 9},
	]
	var refused := true
	for command in forged:
		var r: Dictionary = runner.execute({"v": 1, "state": state, "seed": "00000000000004e", "name": "Hero", "command": command})
		refused = refused and not r.ok
	ctx.check("gacha: the authority refuses forged pull results, extra fields and coin grants", refused)
	var pulled: Dictionary = runner.execute({"v": 1, "state": state, "seed": "00000000000004e", "name": "Hero", "command": {"type": "gacha_pull", "box": "summoner", "count": 2}})
	ctx.check("gacha: the authority pulls, spends the coins and records ownership", pulled.ok and int(pulled.profile.gacha.coins) == 0 and pulled.profile.gacha.owned.summoner.size() >= 1 and pulled.result.pulls.size() == 2)
	var replay: Dictionary = runner.execute({"v": 1, "state": state, "seed": "00000000000004e", "name": "Hero", "command": {"type": "gacha_pull", "box": "summoner", "count": 2}})
	ctx.check("gacha: the result comes from the stored rng_state (same state -> same pulls, the client cannot reroll by seed)", replay.ok and replay.result.pulls == pulled.result.pulls and pulled.rng_state != made.rng_state)
	var other_seed: Dictionary = runner.execute({"v": 1, "state": state, "seed": "00000000000099f", "name": "Hero", "command": {"type": "gacha_pull", "box": "summoner", "count": 2}})
	ctx.check("gacha: the request seed does not change a stored account's pulls", other_seed.ok and other_seed.result.pulls == pulled.result.pulls)
	var swap: Dictionary = runner.execute({"v": 1, "state": state, "seed": "00000000000004e", "name": "Hero", "command": {"type": "gacha_exchange", "coins": 1}})
	ctx.check("gacha: the diamond exchange is refused while off", not swap.ok and swap.error == "not_configured")


## Shard exchange (Boss 2026-12-16): box shards buy 1 CHOSEN not-yet-owned item of that box, priced by rarity
## (common 10, rare 20, legendary 40).
func _shard_exchange(ctx) -> void:
	ctx.check("gacha: shard price rises with rarity (ranger 10, royal 20, alchemist 40)",
		Gacha.shard_cost("summoner", "ranger") == 10 and Gacha.shard_cost("summoner", "royal") == 20 and Gacha.shard_cost("summoner", "alchemist") == 40)
	ctx.check("gacha: no id gives the cheapest price of the box (summoner 10, empty card box 10)",
		Gacha.shard_cost("summoner") == 10 and Gacha.shard_cost("card") == 10 and Gacha.shard_costs("summoner") == {"common": 10, "rare": 20, "legendary": 40})
	var f := F.make()
	var p = f.profile
	var offer: Dictionary = Gacha.shard_offer(p, "summoner")
	ctx.check("gacha: the offer lists the pool (ranger, royal, alchemist) with per-item cost, none affordable at 0 shards %s" % [offer],
		offer.cost == 10 and offer.shards == 0 and not offer.affordable and offer.available == ["ranger", "royal", "alchemist"]
		and offer.items.map(func(e): return e.rarity) == ["common", "rare", "legendary"]
		and offer.items.map(func(e): return e.cost) == [10, 20, 40]
		and offer.items.map(func(e): return e.affordable) == [false, false, false])
	# Affordable for rare but not legendary.
	p.gacha.shards["summoner"] = 25
	offer = Gacha.shard_offer(p, "summoner")
	ctx.check("gacha: at 25 shards the common and rare are affordable, the legendary is not %s" % [offer],
		offer.affordable and offer.items.map(func(e): return e.affordable) == [true, true, false])
	var trial: Dictionary = Gacha.shard_offer(p, "summoner").duplicate(true)
	p.gacha.shards["summoner"] = 0
	ctx.check("gacha: the offer of an unknown box is empty", Gacha.shard_offer(p, "nope").is_empty())
	ctx.check("gacha: the empty card box offers nothing", Gacha.shard_offer(p, "card").items.is_empty() and not Gacha.shard_offer(p, "card").affordable)
	# Refusals change nothing.
	p.gacha.coins = 5
	p.gacha.pity["summoner"] = 17
	p.gacha.shards["summoner"] = 39
	var before: Dictionary = p.gacha.duplicate(true)
	var r: Dictionary = Commands.apply(f, {"type": "gacha_shard_exchange", "box": "summoner", "id": "alchemist"}, F.rng(5))
	ctx.check("gacha: 39 shards are not enough for the legendary (not_enough_shards)", not r.ok and r.error == "not_enough_shards" and p.gacha == before)
	p.gacha.shards["summoner"] = 9
	before = p.gacha.duplicate(true)
	r = Commands.apply(f, {"type": "gacha_shard_exchange", "box": "summoner", "id": "ranger"}, F.rng(5))
	ctx.check("gacha: 9 shards are not enough for the common (not_enough_shards)", not r.ok and r.error == "not_enough_shards" and p.gacha == before)
	p.gacha.shards["summoner"] = 45
	before = p.gacha.duplicate(true)
	r = Commands.apply(f, {"type": "gacha_shard_exchange", "box": "summoner", "id": "academy"}, F.rng(5))
	ctx.check("gacha: the default Academy is not in the pool (not_in_pool)", not r.ok and r.error == "not_in_pool" and p.gacha == before)
	r = Commands.apply(f, {"type": "gacha_shard_exchange", "box": "summoner", "id": "nope"}, F.rng(5))
	ctx.check("gacha: an unknown id is refused (not_in_pool)", not r.ok and r.error == "not_in_pool" and p.gacha == before)
	r = Commands.apply(f, {"type": "gacha_shard_exchange", "box": "nope", "id": "royal"}, F.rng(5))
	ctx.check("gacha: an unknown box is refused (unknown_box)", not r.ok and r.error == "unknown_box" and p.gacha == before)
	p.gacha.shards["card"] = 40
	before = p.gacha.duplicate(true)
	r = Commands.apply(f, {"type": "gacha_shard_exchange", "box": "card", "id": "royal"}, F.rng(5))
	ctx.check("gacha: the empty card box is refused (box_empty)", not r.ok and r.error == "box_empty" and p.gacha == before)
	r = Commands.apply(f, {"type": "gacha_shard_exchange", "box": "summoner", "id": "royal"}, F.rng(5))
	ctx.check("gacha: other boxes' shards do not pay (box shards only)", r.ok and Gacha.shards(p, "card") == 40)
	before = p.gacha.duplicate(true)
	ctx.check("gacha: the rare costs exactly 20 shards (45 -> 25), owned once, coins and pity untouched",
		r.id == "royal" and r.rarity == "rare" and r.cost == 20 and r.shards == 25 and Gacha.shards(p, "summoner") == 25
		and Gacha.owned(p, "summoner") == ["royal"] and Gacha.coins(p) == 5 and Gacha.pity(p, "summoner") == 17)
	r = Commands.apply(f, {"type": "gacha_shard_exchange", "box": "summoner", "id": "royal"}, F.rng(5))
	ctx.check("gacha: an owned id is refused (already_owned)", not r.ok and r.error == "already_owned" and p.gacha == before)
	ctx.check("gacha: the bought outfit is wearable", Gacha.summoner_outfits(p).has("royal"))
	offer = Gacha.shard_offer(p, "summoner")
	ctx.check("gacha: the offer drops the owned item; at 25 shards the common is affordable, the legendary not",
		offer.available == ["ranger", "alchemist"] and offer.affordable and offer.shards == 25
		and offer.items.map(func(e): return e.affordable) == [true, false, false])
	ctx.check("gacha: the offer's top-level cost is the cheapest not-owned price", offer.cost == 10 and trial.cost == 10)
	# Camp/hub only.
	var away := f.duplicate()
	away["location"] = "rest"
	away["run"] = f.run
	r = Commands.apply(away, {"type": "gacha_shard_exchange", "box": "summoner", "id": "alchemist"}, F.rng(5))
	ctx.check("gacha: shard exchange happens in camp only", not r.ok and r.error == "camp_only" and p.gacha == before)
	# The last two items: buy them, then nothing is left (not affordable even with shards).
	p.gacha.shards["summoner"] = 50
	var a: Dictionary = Commands.apply(f, {"type": "gacha_shard_exchange", "box": "summoner", "id": "alchemist"}, F.rng(5))
	var b: Dictionary = Commands.apply(f, {"type": "gacha_shard_exchange", "box": "summoner", "id": "ranger"}, F.rng(5))
	offer = Gacha.shard_offer(p, "summoner")
	ctx.check("gacha: legendary 40 + common 10 spend 50; a complete box has nothing to buy (shards 0, not affordable)",
		a.ok and a.cost == 40 and b.ok and b.cost == 10 and offer.available.is_empty() and not offer.affordable and offer.shards == 0)
	# Ownership survives a save.
	var again = Profile.from_dict(JSON.parse_string(JSON.stringify(p.to_dict())), f.rules, f.camp)
	ctx.check("gacha: exchanged ownership and the shard balance survive a JSON save", again != null and again.gacha == p.gacha
		and Gacha.owned(again, "summoner") == ["royal", "alchemist", "ranger"])
	# A per-box cost overrides the top-level one.
	var c: Dictionary = Gacha.config().duplicate(true)
	c.boxes.summoner["shard_exchange_cost_by_rarity"] = {"legendary": 7}
	ctx.check("gacha: a box override replaces only the rarities it names", Gacha.shard_costs("summoner", c) == {"common": 10, "rare": 20, "legendary": 7})
	var holder := Holder.new()
	holder.gacha.shards["summoner"] = 7
	var cheap: Dictionary = Gacha.shard_exchange(holder, "summoner", "alchemist", c)
	ctx.check("gacha: a box's own shard_exchange_cost_by_rarity overrides the default", cheap.ok and cheap.cost == 7 and Gacha.shards(holder, "summoner") == 0)
	# Data check: every price must be at least 1.
	var bad: Dictionary = Gacha.config().duplicate(true)
	bad.shard_exchange_cost_by_rarity["legendary"] = 0
	ctx.check("gacha: problems() flags a top-level price below 1", Gacha.problems(bad).has("shard_exchange_cost_by_rarity.legendary < 1"))
	bad = Gacha.config().duplicate(true)
	bad.shard_exchange_cost_by_rarity.erase("rare")
	ctx.check("gacha: problems() flags a missing rarity price", Gacha.problems(bad).has("shard_exchange_cost_by_rarity.rare < 1"))
	bad = Gacha.config().duplicate(true)
	bad.boxes.summoner["shard_exchange_cost_by_rarity"] = {"common": 0, "mythic": 5}
	var found: Array = Gacha.problems(bad)
	ctx.check("gacha: problems() flags a box price below 1 and an unknown rarity %s" % [found],
		found.has("summoner: shard_exchange_cost_by_rarity.common < 1") and found.has("summoner: shard_exchange_cost_by_rarity has unknown rarity mythic"))
	ctx.check("gacha: the old flat shard_exchange_cost is gone from the data", not Gacha.config().has("shard_exchange_cost"))


func _shard_server(ctx) -> void:
	var runner := Runner.new()
	ctx.check("gacha: the authority allows gacha_shard_exchange", Runner.ALLOWED.has("gacha_shard_exchange"))
	var made: Dictionary = runner.execute({"v": 1, "state": null, "seed": "00000000000004e", "name": "Hero", "command": null})
	var stored: Dictionary = JSON.parse_string(JSON.stringify(made.profile))
	stored.gacha.shards = {"summoner": 40}
	stored.gacha.coins = 3
	var state := {"profile": stored, "rng_state": made.rng_state}
	var forged := [
		{"type": "gacha_shard_exchange", "box": "summoner", "id": "alchemist", "cost": 0},
		{"type": "gacha_shard_exchange", "box": "summoner", "id": "alchemist", "shards": 999},
		{"type": "gacha_shard_exchange", "box": "summoner", "id": "alchemist", "rarity": "common"},
		{"type": "gacha_shard_exchange", "box": "summoner", "id": "alchemist", "count": 3},
		{"type": "gacha_shard_exchange", "box": "summoner", "ids": ["alchemist", "royal"]},
		{"type": "gacha_shard_exchange", "box": "summoner"},
		{"type": "gacha_shard_exchange", "id": "alchemist"},
		{"type": "gacha_shard_exchange", "box": "summoner", "id": 3},
		{"type": "gacha_shard_exchange", "box": "summoner", "id": "academy"},
		{"type": "gacha_shard_grant", "box": "summoner", "shards": 20},
	]
	var refused := true
	for command in forged:
		var r: Dictionary = runner.execute({"v": 1, "state": state, "seed": "00000000000004e", "name": "Hero", "command": command})
		refused = refused and not r.ok
	ctx.check("gacha: the authority refuses forged shard exchanges (extra fields, missing fields, wrong types, default outfit)", refused)
	var bought: Dictionary = runner.execute({"v": 1, "state": state, "seed": "00000000000004e", "name": "Hero", "command": {"type": "gacha_shard_exchange", "box": "summoner", "id": "alchemist"}})
	ctx.check("gacha: the authority exchanges 40 shards for the chosen legendary (coins kept)", bought.ok and bought.result.id == "alchemist"
		and int(bought.profile.gacha.shards.summoner) == 0 and bought.profile.gacha.owned.summoner == ["alchemist"] and int(bought.profile.gacha.coins) == 3)
	var twice: Dictionary = runner.execute({"v": 1, "state": {"profile": bought.profile, "rng_state": bought.rng_state}, "seed": "00000000000004e", "name": "Hero", "command": {"type": "gacha_shard_exchange", "box": "summoner", "id": "royal"}})
	ctx.check("gacha: the authority refuses the next exchange at 0 shards", not twice.ok and twice.error == "not_enough_shards")
