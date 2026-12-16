extends RefCounted
## Trusted state: {profile, rules, camp, location: camp|rest|stage, run?, cosmetics?}.
## The session/server creates this context; a request may never supply its own context/rules.
## Item references are stable instance IDs. No rule mutations happen before validation.
const Camp := preload("res://logic/camp.gd")
const Profile := preload("res://logic/profile.gd")
const Repair := preload("res://logic/repair.gd")
const Unlocks := preload("res://logic/unlocks.gd")
const Tutorial := preload("res://logic/tutorial.gd")
const BossLoot := preload("res://logic/boss_loot.gd")
const SummonerLook := preload("res://logic/summoner_look.gd")


static func apply(state: Dictionary, command: Dictionary, _rng: RandomNumberGenerator) -> Dictionary:
	if not state.has_all(["profile", "rules", "camp", "location"]) or not state["profile"] is Profile:
		return _error("invalid_state")
	if not command.get("type") is String:
		return _error("invalid_command")
	var kind: String = command["type"]
	if kind == "upgrade":
		return _error("deprecated")  # the substat Upgrade was replaced by tier_up (Boss 2026-11-16, logic/tier_up.gd)
	var schemas := {
		# "card" (optional, per-card gear, Boss 2026-11-11): the class card whose slots/build change. Missing =
		# the lead card (Profile.lead_card) with the old weapon-led skill rule, so older clients keep working.
		"equip": {"item": TYPE_STRING, "source": TYPE_STRING, "index": TYPE_INT, "card": TYPE_STRING},
		"unequip": {"slot": TYPE_STRING, "destination": TYPE_STRING, "index": TYPE_INT, "card": TYPE_STRING},
		"discard": {"item": TYPE_STRING, "source": TYPE_STRING},
		"discard_material": {"material": TYPE_STRING, "count": TYPE_INT, "source": TYPE_STRING},
		"repair": {"item": TYPE_STRING}, "repair_all": {"card": TYPE_STRING},
		"upgrade_camp": {}, "upgrade_facility": {"facility": TYPE_STRING},
		"appearance": {"part": TYPE_STRING, "choice": TYPE_STRING},
		"mall_buy": {"part": TYPE_STRING, "choice": TYPE_STRING},
		"set_name": {"name": TYPE_STRING},
		"card_look": {"class": TYPE_STRING, "part": TYPE_STRING, "choice": TYPE_STRING}, "card_squad": {"squad": TYPE_ARRAY},
		# The card's whole build (build system step 3, logic/build/card_build.gd): {nodes: [ids], skills: [{id, runes: [{id, tier}]}]};
		# refused ("invalid_build" + the problems) unless every build rule holds for the card's level and held weapon.
		"card_build": {"class": TYPE_STRING, "build": TYPE_DICTIONARY},
		# New-player tutorial (design/gdd/tutorial.md 2-3, logic/tutorial.gd): confirm the next step; replay the menu tour.
		"tutorial_step": {"step": TYPE_STRING}, "tutorial_replay": {},
		# Daily quests (Boss 2026-11-21, logic/daily_quests.gd): claim a done quest's gold once per server day.
		"daily_claim": {"quest": TYPE_STRING},
		# Gacha (Boss 2026-12-15, logic/gacha.gd): pull from a cosmetic box ("count" optional, 1 = default); the result is rolled
		# here with the authority's generator, so a request can only name the box. gacha_exchange (diamonds -> coins) is refused
		# while data/cosmetics/gacha.json exchange.enabled is false. No command adds coins: boss kills do (Journey.pay_card_xp).
		"gacha_pull": {"box": TYPE_STRING, "count": TYPE_INT}, "gacha_exchange": {"coins": TYPE_INT},
		# Shard exchange (Boss 2026-12-16): spend the chosen item's rarity price (shard_exchange_cost_by_rarity) in box shards on one chosen, not-yet-owned pool id.
		"gacha_shard_exchange": {"box": TYPE_STRING, "id": TYPE_STRING},
		# (card_race and the old skill tree's tree_learn / tree_save / tree_reset_* were removed with races and the per-card
		# tree, Boss 2026-12-06: they are unknown commands now.)
		"farm_seed": {"plot":TYPE_INT,"crop":TYPE_STRING}, "farm_plant": {"plot":TYPE_INT,"crop":TYPE_STRING}, "farm_harvest": {"plot":TYPE_INT},
		"shop_buy": {"sku": TYPE_STRING},
		# Boss Relics (design/gdd/boss-loot.md 2, logic/boss_loot.gd): free, camp only; unsocket returns the relic intact.
		# Weapon cards (Boss 2026-12-08: 2 sockets, gold boss + silver monster cards, logic/boss_cards.gd): unsocket takes
		# "boss_card" (optional) = which socketed card; without it the last one comes out.
		"boss_card_socket": {"item": TYPE_STRING, "boss_card": TYPE_STRING}, "boss_card_unsocket": {"item": TYPE_STRING, "boss_card": TYPE_STRING},
		"relic_socket": {"item": TYPE_STRING, "relic": TYPE_STRING}, "relic_unsocket": {"item": TYPE_STRING},
		"shop_sell": {"item": TYPE_STRING, "expected_price": TYPE_INT},
		"shop_sell_batch": {"entries": TYPE_ARRAY, "expected_price": TYPE_INT},
		"shop_sell_material": {"material": TYPE_STRING, "count": TYPE_INT, "expected_price": TYPE_INT},
		"refine": {"item": TYPE_STRING, "level": TYPE_INT},
		"storage_item": {"item": TYPE_STRING, "source": TYPE_STRING},
		"storage_material": {"material": TYPE_STRING, "count": TYPE_INT, "source": TYPE_STRING},
		# Tier-up (Boss 2026-11-16, logic/tier_up.gd): a level-1 starter piece becomes the level-15 piece. "card" = the card the
		# piece is for when it is in the stash (a worn piece uses its wearer).
		"tier_up": {"item": TYPE_STRING, "card": TYPE_STRING},
		"enhance": {"item": TYPE_STRING, "protect": TYPE_BOOL},
		"upgrade_tier": {"item": TYPE_STRING},
		"randomize_appearance": {}, "bank_bag": {}, "return_to_camp": {},
		"journey_choose": {"index": TYPE_INT}, "journey_leave": {}, "journey_abandon": {},
		"journey_retreat": {}, "journey_treasure": {}, "journey_finish": {}, "journey_camp_rest": {"point": TYPE_STRING},
	}
	if not schemas.has(kind):
		return _error("unknown_command")
	var schema: Dictionary = schemas[kind]
	for key in command:
		if key == "type":
			continue
		if not schema.has(key):
			return _error("invalid_command")
		# JSON has no integer type: accept integral finite JSON numbers for index/count only.
		var value = command[key]
		if schema[key] == TYPE_INT:
			if not (typeof(value) in [TYPE_INT, TYPE_FLOAT]) or not is_finite(float(value)) or float(value) != floorf(float(value)) or absf(float(value)) > 2147483647.0:
				return _error("invalid_command")
		elif typeof(value) != schema[key]:
			return _error("invalid_command")
	for key in schema:
		if not command.has(key) and not key in ["index", "protect", "card"] and not (kind == "gacha_pull" and key == "count") and not (kind == "boss_card_unsocket" and key == "boss_card"):
			return _error("invalid_command")
	var p: Profile = state["profile"]
	var card: String = command.get("card", "")
	if command.has("card") and not p.has_card(card):
		return _error("invalid_card")
	var location: String = state["location"]
	var trip = state.get("run")
	if not location in ["camp", "rest", "stage"]:
		return _error("invalid_state")
	if trip != null and trip.profile != p:
		return _error("invalid_state")
	var party_navigation: bool = state.get("journey") != null and state["journey"].has_method("player_ids") and kind in ["journey_choose", "journey_leave", "journey_treasure", "journey_camp_rest", "journey_retreat"]
	if not party_navigation and location != "camp" and (trip == null or trip.died) and not kind in ["journey_finish", "journey_abandon", "return_to_camp"]:
		return _error("trip_over")
	if kind.begins_with("journey_") or kind in ["bank_bag", "return_to_camp"]:
		return _journey_command(state, command)
	if kind.begins_with("gacha_"):
		if location != "camp": return _error("camp_only")
		var Gacha := preload("res://logic/gacha.gd")
		if kind == "gacha_exchange":
			return Gacha.exchange(p, int(command["coins"]))
		if kind == "gacha_shard_exchange":
			return Gacha.shard_exchange(p, str(command["box"]), str(command["id"]))
		return Gacha.pull(p, str(command["box"]), int(command.get("count", 1)), _rng)
	if kind.begins_with("farm_"):
		if location != "camp": return _error("camp_only")
		return preload("res://logic/farm.gd").apply(p,command,int(state.get("now",0)))
	# Reject ambiguous IDs across ALL containers, including destroyed worn entries of EVERY card: an item is
	# in the shared stash/vault/bag or worn by exactly one card.
	var owned := {}
	var containers: Array = [p.stash.items, p.vault.items]
	containers.append_array(p.worn_lists())
	if trip != null:
		containers.append(trip.bag.items)
	for list in containers:
		for item in list:
			if item.id.is_empty() or owned.has(item.id):
				return _error("duplicate_item_id")
			owned[item.id] = item
	var item = owned.get(command.get("item", ""))
	if command.has("item") and item == null:
		return _error("item_not_owned")
	if item != null and p.vault.items.has(item) and kind != "storage_item":
		return _error("item_not_in_container")
	if kind in ["enhance", "upgrade_tier"]:
		# Boss decision 2026-10-17: disabled until server-owned prices/protection config exists.
		return _error("not_configured")
	var before: Dictionary = p.to_dict()
	var bag_before: Dictionary = trip.bag.to_dict() if trip != null else {}
	var result := {}
	match kind:
		"equip", "unequip", "discard", "discard_material":
			var source: String = command.get("source", command.get("destination", ""))
			if not source in ["stash", "bag"]:
				return _error("invalid_container")
			if source == "bag" and trip != null and trip.died:
				return _error("trip_over")
			if (source == "stash" and location != "camp") or (source == "bag" and trip == null):
				return _error("not_available_here")
			if kind in ["equip", "unequip"] and location == "stage":
				return _error("not_available_here")
			var inventory = p.stash if source == "stash" else trip.bag
			var index := int(command.get("index", 0))
			if kind == "equip":
				var at: int = inventory.items.find(item)
				if at < 0:
					return _error("item_not_in_container")
				if item.destroyed:
					return _error("item_destroyed")
				var wear_problem: String = p.wear_problem(card, item, state["rules"])
				if not wear_problem.is_empty():
					return _error(wear_problem)  # level_too_low (req_level), offhand_two_hand (shield beside a two-handed weapon) or slot_closed
				if source == "bag" and not card.is_empty() and card != p.lead_card():
					return _error("not_available_here")  # run bags dress the fighting character only (plan step 4)
				if p.shield_pushed_out(p.loadout_of(card) if source == "stash" else trip.loadout(), item) != null and inventory.free_slots() < 1:
					return _error("stash_full" if source == "stash" else "bag_full")  # a two-handed weapon moves the worn shield out
				if not (p.equip_from_stash(at, index, card) if source == "stash" else trip.equip_from_bag(at, index)):
					return _error("invalid_slot")
			elif kind == "unequip":
				var unequip_problem: String = p.unequip_problem(str(command.slot))
				if not unequip_problem.is_empty():
					return _error(unequip_problem)  # weapon_required: a card always holds a weapon (equip another to swap)
				if source == "bag" and not card.is_empty() and card != p.lead_card():
					return _error("not_available_here")
				if p.loadout_of(card).item_at(command["slot"], index) == null:
					return _error("nothing_worn")
				if inventory.free_slots() < 1:
					return _error("bag_full")
				if source == "stash":
					p.unequip_to_stash(command["slot"], index, card)
				else:
					trip.unequip_to_bag(command["slot"], index)
			elif kind == "discard":
				var at: int = inventory.items.find(item)
				if at < 0:
					return _error("item_not_in_container")
				var relic_problem: String = BossLoot.release_problem(p, item)  # boss-loot.md 4: the relic returns to the stash first
				if not relic_problem.is_empty():
					return _error(relic_problem)
				BossLoot.release(p, item)
				inventory.take_item(at)
			else:
				var count := int(command["count"])
				if count <= 0 or count > inventory.material_count(command["material"]):
					return _error("invalid_count")
				inventory.remove_material(command["material"], count)
		"mall_buy":
			# Nothing is sold now (Boss 2026-11-13 removed the old fashion): every part is "invalid_cosmetic".
			if location != "camp": return _error("not_available_here")
			var bought: Dictionary = preload("res://logic/mall.gd").buy(p,state.get("cosmetics"),command.part,command.choice)
			if not bought.get("ok", false): return _error(str(bought.get("reason", "invalid_cosmetic")))
			result = bought
		"card_look", "card_squad", "card_build":
			if location != "camp": return _error("not_available_here")
			var deck_rules := preload("res://logic/card_deck.gd")
			if kind == "card_build":
				if not p.has_card(command["class"]):
					return _error("invalid_card")
				var CardBuild := preload("res://logic/build/card_build.gd")
				var level := preload("res://logic/card_progress.gd").level_of(p.card_deck, command["class"])
				var problems: Array = CardBuild.problems(command["build"], command["class"], level, CardBuild.weapon_of(p, command["class"]))
				if not problems.is_empty():
					return {"ok": false, "error": "invalid_build", "problems": problems}
				deck_rules.set_build(p.card_deck, command["class"], command["build"])
			elif kind == "card_look":
				if not deck_rules.set_look(p.card_deck, command["class"], command["part"], command["choice"], state.get("cosmetics")):
					return _error("invalid_card")
			else:
				var squad_problem := squad_problem(p, command["squad"])
				if not squad_problem.is_empty():
					return _error(squad_problem)
				if not deck_rules.set_squad(p.card_deck, command["squad"]):
					return _error("invalid_squad")
		"tutorial_step", "tutorial_replay":
			if location != "camp": return _error("not_available_here")
			result = Tutorial.step(p, command["step"]) if kind == "tutorial_step" else Tutorial.replay(p)
			if not result.get("ok", false): return _error(str(result.get("reason", "invalid_step")))
		"set_name", "appearance", "randomize_appearance":
			if location != "camp":
				return _error("not_available_here")
			if kind == "set_name":
				var problem := Profile.name_problem(command["name"])
				if not problem.is_empty():
					return _error(problem)
				p.create_character(command["name"])
			elif kind == "randomize_appearance":
				if state.get("cosmetics") == null:
					return _error("invalid_appearance")
				var randomized: Dictionary = state["cosmetics"].random(_rng)
				randomized["blink_mode"]="auto"
				p.appearance = randomized
			else:
				# Summoner look (hair, colour, eyes, skin, outfit). An outfit the account does not own is refused.
				if str(command.part).begins_with("summoner_"):
					if not SummonerLook.choose(p, str(command.part), str(command.choice)):
						return _error("invalid_appearance")
				else:
					var cosmetics = state.get("cosmetics")
					if command.part=="blink_mode" and command.choice!="auto":return _error("invalid_appearance")
					if cosmetics == null or not cosmetics.choose(p.appearance, command["part"], command["choice"]):
						return _error("invalid_appearance")
		_:
			if location != "camp":
				return _error("not_available_here")
			match kind:
				"storage_item": result = preload("res://logic/storage.gd").move_item(p, command.item, command.source)
				"storage_material": result = preload("res://logic/storage.gd").move_material(p, state["camp"], command.material, int(command.count), command.source)
				"shop_sell_batch": result = preload("res://logic/shop.gd").sell_batch(p, state["rules"], state["camp"], command.entries, int(command.expected_price))
				"shop_sell": result = preload("res://logic/shop.gd").sell_item(p, state["rules"], command.item, int(command.expected_price))
				"shop_sell_material": result = preload("res://logic/shop.gd").sell_material(p, state["camp"], command.material, int(command.count), int(command.expected_price))
				"shop_buy": result = preload("res://logic/shop.gd").buy(p, state["rules"], state["camp"], command.sku, _rng)
				"boss_card_socket": result = preload("res://logic/boss_cards.gd").socket(p, item, command.boss_card)
				"boss_card_unsocket": result = preload("res://logic/boss_cards.gd").unsocket(p, item, str(command.get("boss_card", "")))
				"relic_socket": result = BossLoot.socket(p, state["rules"], item, command.relic)
				"relic_unsocket": result = BossLoot.unsocket(p, item)
				"daily_claim": result = preload("res://logic/daily_quests.gd").claim(p, command.quest, int(state.get("now", 0)))
				"tier_up": result = preload("res://logic/tier_up.gd").apply(p, state["rules"], item, card)
				"refine": result = preload("res://logic/refine.gd").apply(item, p, state["rules"], state["camp"], int(command.level), _rng)
				"repair": result = Repair.repair(item, p, state["camp"])
				"repair_all": result = Repair.repair_all_worn(p, state["camp"], card)
				"upgrade_camp": result = Camp.upgrade_camp(p, state["camp"])
				"upgrade_facility": result = Camp.upgrade_facility(p, state["camp"], command["facility"])
			if result.has("ok") and not result["ok"]:
				return _error(str(result["reason"]))
	var changes := {}
	var after: Dictionary = p.to_dict()
	for key in after:
		if after[key] != before[key]:
			changes[key] = after[key]
	if trip != null and trip.bag.to_dict() != bag_before:
		changes["bag"] = trip.bag.to_dict()
	return {"ok": true, "changes": changes, "result": result}


## "" when these cards may form the squad, "locked" for a locked class.
static func squad_problem(p, squad: Array) -> String:
	for class_id in squad:
		if class_id is String and not Unlocks.is_class_unlocked(p, class_id):
			return "locked"
	return ""


## Fight-start guard (the one that matters against modified clients): "" when the profile's squad may fight, else
## "zone_locked", "no_squad" (empty) or "locked". Every authority that starts a fight calls it.
static func fight_problem(p, journey_id: String = "") -> String:
	if preload("res://logic/world_zones.gd").journey_problem(p, journey_id) != "":
		return "zone_locked"  # a locked zone's journey cannot be started by a crafted request
	var squad: Array = p.card_deck.get("squad", [])
	if squad.is_empty():
		return "no_squad"
	return squad_problem(p, squad)


static func _error(reason: String) -> Dictionary:
	return {"ok": false, "error": reason}


## Journey economy is part of the same authority boundary as equipment commands.
static func _journey_command(state: Dictionary, request: Dictionary) -> Dictionary:
	var j = state.get("journey")
	var trip = state.get("run")
	var result := {}
	match request["type"]:
		"return_to_camp":
			if trip == null or j != null:
				return _error("not_available_here")
			result = trip.return_to_camp()
		_:
			if j == null or j.run != trip or j.run.profile != state["profile"]:
				return _error("no_journey")
			match request["type"]:
				"bank_bag":
					if not j.can_bank_bag(): return _error("not_available_here")
					result = j.bank_bag()
				"journey_choose":
					result = j.choose_next(int(request["index"]))
					if result.is_empty(): return _error("invalid_choice")
				"journey_leave":
					if j.state != j.AT_NODE: return _error("not_available_here")
					j.leave_node()
				"journey_abandon":
					if j.is_over() or j.state == j.IN_STAGE or j.is_at_camp(): return _error("not_available_here")
					result = j.abandon()
				"journey_retreat":
					if not j.is_at_camp(): return _error("not_available_here")
					result = j.retreat()
				"journey_treasure":
					result = j.open_treasure().duplicate(true)
					for key in ["items", "lost_items"]:
						if result.has(key): result[key] = result[key].map(func(item): return item.to_dict())
				"journey_camp_rest":
					if not j.is_at_camp() or request["point"] != "journey_camp_%d" % j.stage_number(): return _error("not_available_here")
					if not trip.used_rests.has(request["point"]): trip.used_rests.append(request["point"])
				"journey_finish":
					if not j.is_over(): return _error("not_available_here")
					if j.state == j.WON: result = j.finish_rewards() if j.has_method("finish_rewards") else j.run.return_to_camp()
	var changes := {"profile": state["profile"].to_dict()}
	if trip != null: changes["bag"] = trip.bag.to_dict()
	if j != null: changes["journey"] = j.to_dict()
	return {"ok": true, "changes": changes, "result": result}
