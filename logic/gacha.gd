extends RefCounted
## Gacha (Boss 2026-12-15): two cosmetic-only boxes (Summoner outfits, hero Card looks) paid with gacha coins. Pure rules.
## Data: data/cosmetics/gacha.json (rates, pity, cost, shards, boxes); numbers are PO defaults (docs/po_defaults.md).
## - Coins: each account gets coins_per_boss_kill per zone boss killed on a WON run (Journey.pay_card_xp on the authority,
##   award_boss_kills below). The client never grants coins: no command adds them.
## - Pull (command "gacha_pull", server only): costs cost_per_pull coins each. Per pull two draws (rarity roll, item pick)
##   are always taken, so a seed repeats whatever is owned. The per-box pity counter counts pulls since the last legendary;
##   the pity_pulls-th one is forced legendary. A duplicate becomes duplicate_shards[rarity] shards of that box.
## - Shard exchange (command "gacha_shard_exchange", Boss 2026-12-16): shards of a box buy one CHOSEN item of that box's
##   pool that is not owned yet, priced by the item's rarity (shard_exchange_cost_by_rarity: 10/20/40). No coins, no pity.
##   shard_offer() is the UI's read-only view (per-item cost and affordable).
## - Exchange (command "gacha_exchange"): diamonds -> coins, refused until data exchange.enabled (no payment is built).
## Profile state (Profile.gacha, sanitized on load):
##   {"coins": int, "owned": {box: [id]}, "pity": {box: int}, "shards": {box: int}}

const PATH := "res://data/cosmetics/gacha.json"
const SUMMONER_PATH := "res://data/cosmetics/summoner.json"
const SUMMONER := "summoner"
const CARD := "card"

static var _cached: Dictionary = {}


static func config() -> Dictionary:
	if _cached.is_empty():
		var text := FileAccess.get_file_as_string(PATH) if FileAccess.file_exists(PATH) else ""
		var parsed = JSON.parse_string(text) if not text.is_empty() else null
		_cached = parsed if parsed is Dictionary else {"boxes": {}}
	return _cached


static func box_ids(cfg: Dictionary = {}) -> Array:
	var c := cfg if not cfg.is_empty() else config()
	var ids: Array = c.get("boxes", {}).keys()
	ids.sort()
	return ids


static func box(box_id: String, cfg: Dictionary = {}) -> Dictionary:
	var c := cfg if not cfg.is_empty() else config()
	var b = c.get("boxes", {}).get(box_id)
	return b if b is Dictionary else {}


static func pool(box_id: String, cfg: Dictionary = {}) -> Array:
	var p = box(box_id, cfg).get("pool", [])
	return p if p is Array else []


static func rarities(cfg: Dictionary = {}) -> Array:
	var c := cfg if not cfg.is_empty() else config()
	return Array(c.get("rarities", ["common", "rare", "legendary"]))


static func cost(cfg: Dictionary = {}) -> int:
	var c := cfg if not cfg.is_empty() else config()
	return maxi(1, int(c.get("cost_per_pull", 1)))


# --- profile state -----------------------------------------------------------------------------------------------

static func empty_state() -> Dictionary:
	return {"coins": 0, "owned": {}, "pity": {}, "shards": {}}


## A saved gacha block made safe: non-negative ints, string ids without repeats, only known boxes kept for owned/pity/
## shards (an unknown box's data is kept too, so content removed later is never silently lost). null/garbage -> empty.
static func sanitized(raw) -> Dictionary:
	var out := empty_state()
	if not raw is Dictionary:
		return out
	out["coins"] = maxi(0, int(raw.get("coins", 0))) if typeof(raw.get("coins")) in [TYPE_INT, TYPE_FLOAT] else 0
	var owned = raw.get("owned", {})
	if owned is Dictionary:
		for b in owned:
			if not owned[b] is Array:
				continue
			var ids: Array = []
			for id in owned[b]:
				if id is String and not id.is_empty() and not ids.has(id):
					ids.append(id)
			out["owned"][str(b)] = ids
	for key in ["pity", "shards"]:
		var counters = raw.get(key, {})
		if counters is Dictionary:
			for b in counters:
				if typeof(counters[b]) in [TYPE_INT, TYPE_FLOAT]:
					out[key][str(b)] = maxi(0, int(counters[b]))
	return out


static func coins(profile) -> int:
	return int(profile.gacha.get("coins", 0))


## Ids the account owns in `box_id`: the box's starter_owned plus everything pulled.
static func owned(profile, box_id: String, cfg: Dictionary = {}) -> Array:
	var out: Array = Array(box(box_id, cfg).get("starter_owned", [])).duplicate()
	for id in profile.gacha.get("owned", {}).get(box_id, []):
		if not out.has(id):
			out.append(id)
	return out


static func owns(profile, box_id: String, id: String, cfg: Dictionary = {}) -> bool:
	return owned(profile, box_id, cfg).has(id)


static func shards(profile, box_id: String) -> int:
	return int(profile.gacha.get("shards", {}).get(box_id, 0))


static func pity(profile, box_id: String) -> int:
	return int(profile.gacha.get("pity", {}).get(box_id, 0))


## The summoner outfits the avatar may wear (in data/cosmetics/summoner.json order): the default outfit plus every owned one.
static func summoner_outfits(profile, cfg: Dictionary = {}) -> Array:
	var text := FileAccess.get_file_as_string(SUMMONER_PATH) if FileAccess.file_exists(SUMMONER_PATH) else ""
	var summoner = JSON.parse_string(text) if not text.is_empty() else null
	if not summoner is Dictionary:
		return []
	var have := owned(profile, SUMMONER, cfg)
	var out: Array = []
	for outfit in summoner.get("outfits", []):
		var id := str(outfit.get("id", ""))
		if id == str(summoner.get("default_outfit", "")) or have.has(id):
			out.append(id)
	return out


# --- coins -------------------------------------------------------------------------------------------------------

## Zone bosses in a journey: enemy entries with boss: true whose type is a boss type (data/combat/enemy_ranks.json),
## times their count. A mini-boss (boss: true, not a boss type) does not count.
static func boss_kills(journey_data) -> int:
	if journey_data == null:
		return 0
	var EnemyRanks := preload("res://logic/enemy_ranks.gd")
	var kills := 0
	for stage in journey_data.stages:
		for enemy in stage.get("enemies", []):
			if bool(enemy.get("boss", false)) and EnemyRanks.is_boss_type(str(enemy.get("type", ""))):
				kills += maxi(1, int(enemy.get("count", 1)))
	return kills


## Authority only (Journey.pay_card_xp of a WON run): coins_per_boss_kill x `kills` into the account. Returns the coins added.
static func award_boss_kills(profile, kills: int, cfg: Dictionary = {}) -> int:
	var c := cfg if not cfg.is_empty() else config()
	var amount := maxi(0, kills) * maxi(0, int(c.get("coins_per_boss_kill", 1)))
	if profile == null or amount <= 0:
		return 0
	profile.gacha["coins"] = coins(profile) + amount
	return amount


# --- pull --------------------------------------------------------------------------------------------------------

## `count` pulls from `box_id` (server only; `rng` = the authority's generator). All or nothing: refused without enough
## coins. Returns {"ok", "box", "pulls": [{"id", "rarity", "new", "shards", "pity"}], "coins"} or {"ok": false, "error"}.
static func pull(profile, box_id: String, count: int, rng: RandomNumberGenerator, cfg: Dictionary = {}) -> Dictionary:
	var c := cfg if not cfg.is_empty() else config()
	var b := box(box_id, c)
	if b.is_empty():
		return {"ok": false, "error": "unknown_box"}
	if count < 1 or count > maxi(1, int(c.get("max_pulls_per_command", 10))):
		return {"ok": false, "error": "invalid_count"}
	var by_rarity := _by_rarity(box_id, c)
	if by_rarity.is_empty():
		return {"ok": false, "error": "box_empty"}
	var price := cost(c) * count
	if coins(profile) < price:
		return {"ok": false, "error": "not_enough_coins"}
	profile.gacha["coins"] = coins(profile) - price
	var results: Array = []
	for i in count:
		results.append(_one(profile, box_id, by_rarity, rng, c))
	return {"ok": true, "box": box_id, "pulls": results, "coins": coins(profile)}


static func _one(profile, box_id: String, by_rarity: Dictionary, rng: RandomNumberGenerator, c: Dictionary) -> Dictionary:
	var order := rarities(c)
	var roll := rng.randf()
	var pick := rng.randi()
	var pity_rarity := str(c.get("pity_rarity", "legendary"))
	var limit := int(c.get("pity_pulls", 0))
	var count := pity(profile, box_id) + 1
	var rarity := roll_rarity(roll, c)
	var forced := false
	if limit > 0 and count >= limit and by_rarity.has(pity_rarity) and rarity != pity_rarity:
		rarity = pity_rarity
		forced = true
	rarity = _available(rarity, by_rarity, order)
	var items: Array = by_rarity[rarity]
	var id: String = items[pick % items.size()]
	profile.gacha["pity"][box_id] = 0 if rarity == pity_rarity else count
	var result := {"id": id, "rarity": rarity, "new": false, "shards": 0, "pity": forced}
	if owns(profile, box_id, id, c):
		var gained := maxi(0, int(c.get("duplicate_shards", {}).get(rarity, 0)))
		profile.gacha["shards"][box_id] = shards(profile, box_id) + gained
		result["shards"] = gained
	else:
		if not profile.gacha["owned"].has(box_id):
			profile.gacha["owned"][box_id] = []
		profile.gacha["owned"][box_id].append(id)
		result["new"] = true
	return result


## The rarity a uniform roll in [0, 1) lands on, by the data weights in `rarities` order.
static func roll_rarity(roll: float, cfg: Dictionary = {}) -> String:
	var c := cfg if not cfg.is_empty() else config()
	var order := rarities(c)
	var rates: Dictionary = c.get("rates", {})
	var total := 0.0
	for r in order:
		total += maxf(0.0, float(rates.get(r, 0.0)))
	if total <= 0.0:
		return str(order[0])
	var at := roll * total
	for r in order:
		at -= maxf(0.0, float(rates.get(r, 0.0)))
		if at < 0.0:
			return str(r)
	return str(order[-1])


## {rarity: [ids]} of a box (only rarities that have items).
static func _by_rarity(box_id: String, c: Dictionary) -> Dictionary:
	var out := {}
	for entry in pool(box_id, c):
		if not entry is Dictionary:
			continue
		var id := str(entry.get("id", ""))
		var r := str(entry.get("rarity", ""))
		if id.is_empty() or not rarities(c).has(r):
			continue
		if not out.has(r):
			out[r] = []
		out[r].append(id)
	return out


## `rarity` if the box has items of it, else the nearest lower rarity that has, else the nearest higher.
static func _available(rarity: String, by_rarity: Dictionary, order: Array) -> String:
	if by_rarity.has(rarity):
		return rarity
	var at := order.find(rarity)
	for i in range(at - 1, -1, -1):
		if by_rarity.has(order[i]):
			return str(order[i])
	for i in range(at + 1, order.size()):
		if by_rarity.has(order[i]):
			return str(order[i])
	return str(by_rarity.keys()[0])


# --- shard exchange (Boss 2026-12-16) ----------------------------------------------------------------------------

## Fallback per-rarity price when the data has none for a rarity (problems() reports that case; never 0).
const SHARD_COST_FALLBACK := 20


## {rarity: shards} that buy one chosen item of `box_id`: top-level shard_exchange_cost_by_rarity, with the box's own
## shard_exchange_cost_by_rarity merged over it per rarity (Boss 2026-12-16: price rises with rarity).
static func shard_costs(box_id: String, cfg: Dictionary = {}) -> Dictionary:
	var c := cfg if not cfg.is_empty() else config()
	var out := {}
	var top = c.get("shard_exchange_cost_by_rarity", {})
	var own = box(box_id, c).get("shard_exchange_cost_by_rarity", {})
	for r in rarities(c):
		var value = SHARD_COST_FALLBACK
		if top is Dictionary and typeof(top.get(r)) in [TYPE_INT, TYPE_FLOAT]:
			value = top[r]
		if own is Dictionary and typeof(own.get(r)) in [TYPE_INT, TYPE_FLOAT]:
			value = own[r]
		out[str(r)] = maxi(1, int(value))
	return out


## Shards of `box_id` that buy the chosen item `id` (its rarity's price, min 1). An empty or unknown `id` gives the
## cheapest price among the rarities the box's pool has (a "from" price; the whole rarity list if the pool is empty).
static func shard_cost(box_id: String, id: String = "", cfg: Dictionary = {}) -> int:
	var c := cfg if not cfg.is_empty() else config()
	var costs := shard_costs(box_id, c)
	var by_rarity := _by_rarity(box_id, c)
	for r in by_rarity:
		if by_rarity[r].has(id):
			return int(costs.get(r, SHARD_COST_FALLBACK))
	var cheapest := -1
	for r in (by_rarity.keys() if not by_rarity.is_empty() else costs.keys()):
		var v := int(costs.get(r, SHARD_COST_FALLBACK))
		if cheapest < 0 or v < cheapest:
			cheapest = v
	return cheapest if cheapest > 0 else SHARD_COST_FALLBACK


## For the UI (pure, changes nothing): what shards can buy in `box_id`. Unknown box -> {}. Otherwise
## {"box", "shards", "costs" ({rarity: price}),
##  "items": [{"id", "rarity", "owned", "cost", "affordable" (not owned and shards >= cost)}] (every pool item, pool order),
##  "available": [ids not owned yet], "affordable" (any item affordable),
##  "cost" (cheapest price among available items, else among the pool; a "from" price for a button label)}.
static func shard_offer(profile, box_id: String, cfg: Dictionary = {}) -> Dictionary:
	var c := cfg if not cfg.is_empty() else config()
	if box(box_id, c).is_empty():
		return {}
	var have := owned(profile, box_id, c)
	var costs := shard_costs(box_id, c)
	var mine := shards(profile, box_id)
	var items: Array = []
	var available: Array = []
	var any_affordable := false
	var cheapest_free := -1
	for entry in pool(box_id, c):
		var id := str(entry.get("id", "")) if entry is Dictionary else ""
		if id.is_empty():
			continue
		var rarity := str(entry.get("rarity", ""))
		var price := int(costs.get(rarity, SHARD_COST_FALLBACK))
		var is_owned := have.has(id)
		var can := not is_owned and mine >= price
		items.append({"id": id, "rarity": rarity, "owned": is_owned, "cost": price, "affordable": can})
		any_affordable = any_affordable or can
		if not is_owned:
			available.append(id)
			if cheapest_free < 0 or price < cheapest_free:
				cheapest_free = price
	var from := cheapest_free if cheapest_free > 0 else shard_cost(box_id, "", c)
	return {"box": box_id, "cost": from, "costs": costs, "shards": mine, "affordable": any_affordable,
		"items": items, "available": available}


## Spend shard_cost(box, id) shards (the id's rarity price) of `box_id` on the chosen `id` (server command "gacha_shard_exchange"). Never touches
## coins or pity. Refusals, checked in this order: unknown_box, box_empty, not_in_pool, already_owned, not_enough_shards.
## Returns {"ok": true, "box", "id", "rarity", "cost", "shards" (left)} or {"ok": false, "error"}.
static func shard_exchange(profile, box_id: String, id: String, cfg: Dictionary = {}) -> Dictionary:
	var c := cfg if not cfg.is_empty() else config()
	if box(box_id, c).is_empty():
		return {"ok": false, "error": "unknown_box"}
	var by_rarity := _by_rarity(box_id, c)
	if by_rarity.is_empty():
		return {"ok": false, "error": "box_empty"}
	var rarity := ""
	for r in by_rarity:
		if by_rarity[r].has(id):
			rarity = str(r)
	if rarity.is_empty():
		return {"ok": false, "error": "not_in_pool"}
	if owns(profile, box_id, id, c):
		return {"ok": false, "error": "already_owned"}
	var price := int(shard_costs(box_id, c).get(rarity, SHARD_COST_FALLBACK))
	if shards(profile, box_id) < price:
		return {"ok": false, "error": "not_enough_shards"}
	profile.gacha["shards"][box_id] = shards(profile, box_id) - price
	if not profile.gacha["owned"].has(box_id):
		profile.gacha["owned"][box_id] = []
	profile.gacha["owned"][box_id].append(id)
	return {"ok": true, "box": box_id, "id": id, "rarity": rarity, "cost": price, "shards": shards(profile, box_id)}


# --- exchange (future) -------------------------------------------------------------------------------------------

## Diamonds -> `amount` coins at exchange.diamonds_per_coin. Refused ("not_configured") while the data keeps it off.
static func exchange(profile, amount: int, cfg: Dictionary = {}) -> Dictionary:
	var c := cfg if not cfg.is_empty() else config()
	var ex: Dictionary = c.get("exchange", {}) if c.get("exchange") is Dictionary else {}
	var rate := int(ex.get("diamonds_per_coin", 0))
	if not bool(ex.get("enabled", false)) or rate <= 0:
		return {"ok": false, "error": "not_configured"}
	if amount < 1 or amount > 1000:
		return {"ok": false, "error": "invalid_count"}
	if int(profile.diamonds) < rate * amount:
		return {"ok": false, "error": "not_enough_diamonds"}
	profile.diamonds -= rate * amount
	profile.gacha["coins"] = coins(profile) + amount
	return {"ok": true, "coins": coins(profile), "diamonds": int(profile.diamonds)}


# --- data check --------------------------------------------------------------------------------------------------

## Problems in the gacha data ([] = sound): rates, pity, shards, pools (known rarities, no repeated id, summoner ids exist).
static func problems(cfg: Dictionary = {}) -> Array:
	var c := cfg if not cfg.is_empty() else config()
	var out: Array = []
	var order := rarities(c)
	var total := 0.0
	for r in order:
		var w := float(c.get("rates", {}).get(r, -1.0))
		if w < 0.0:
			out.append("rate missing: " + str(r))
		total += maxf(0.0, w)
		if int(c.get("duplicate_shards", {}).get(r, -1)) < 0:
			out.append("duplicate_shards missing: " + str(r))
	if absf(total - 100.0) > 0.001:
		out.append("rates do not sum to 100: %s" % total)
	if not order.has(str(c.get("pity_rarity", ""))):
		out.append("pity_rarity unknown")
	if int(c.get("pity_pulls", 0)) < 1:
		out.append("pity_pulls < 1")
	var top_costs = c.get("shard_exchange_cost_by_rarity")
	if not top_costs is Dictionary:
		out.append("shard_exchange_cost_by_rarity missing")
	else:
		for r in order:
			if not typeof(top_costs.get(r)) in [TYPE_INT, TYPE_FLOAT] or int(top_costs.get(r)) < 1:
				out.append("shard_exchange_cost_by_rarity.%s < 1" % r)
	for b in box_ids(c):
		var own = box(b, c).get("shard_exchange_cost_by_rarity")
		if own == null:
			continue
		if not own is Dictionary:
			out.append("%s: shard_exchange_cost_by_rarity is not an object" % b)
			continue
		for r in own:
			if not order.has(str(r)):
				out.append("%s: shard_exchange_cost_by_rarity has unknown rarity %s" % [b, r])
			elif not typeof(own[r]) in [TYPE_INT, TYPE_FLOAT] or int(own[r]) < 1:
				out.append("%s: shard_exchange_cost_by_rarity.%s < 1" % [b, r])
	var text := FileAccess.get_file_as_string(SUMMONER_PATH) if FileAccess.file_exists(SUMMONER_PATH) else ""
	var summoner = JSON.parse_string(text) if not text.is_empty() else null
	var outfit_ids: Array = []
	if summoner is Dictionary:
		for outfit in summoner.get("outfits", []):
			outfit_ids.append(str(outfit.get("id", "")))
	for b in box_ids(c):
		var seen: Array = []
		for entry in pool(b, c):
			var id := str(entry.get("id", "")) if entry is Dictionary else ""
			if id.is_empty() or seen.has(id):
				out.append("%s: empty or repeated id %s" % [b, id])
			seen.append(id)
			if entry is Dictionary and not order.has(str(entry.get("rarity", ""))):
				out.append("%s: %s has an unknown rarity" % [b, id])
			if b == SUMMONER and not outfit_ids.has(id):
				out.append("summoner: %s is not an outfit in summoner.json" % id)
	return out
