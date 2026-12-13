extends RefCounted
## Boss 2026-12-14: the test diamonds are deleted. New accounts start at 0 (data/cosmetics/mall.json initial_diamonds);
## every older save has its diamonds reset to 0 exactly once (Profile.diamond_reset_version), after the legacy fashion
## refund, so neither the 9999 nor a refund remains. Diamonds earned after the reset are never wiped.
const Profile := preload("res://logic/profile.gd")


func run(ctx) -> void:
	var rules = preload("res://logic/item_rules_loader.gd").load_default()
	var camp = preload("res://logic/camp_data_loader.gd").load_default(rules.tiers.size())
	var rng := RandomNumberGenerator.new()
	rng.seed = 1214
	ctx.check("diamonds: mall.json starts new accounts at 0", int(preload("res://logic/mall.gd").config().initial_diamonds) == 0)
	var fresh = Profile.new_player(rules, camp, rng)
	ctx.check("diamonds: a new account has 0 (%d)" % fresh.diamonds, fresh.diamonds == 0)
	ctx.check("diamonds: a new account is already at the reset version", fresh.diamond_reset_version == Profile.DIAMOND_RESET_VERSION)

	# An old save: the 9999 test diamonds and no reset field.
	var old: Dictionary = JSON.parse_string(JSON.stringify(fresh.to_dict()))
	old.erase("diamond_reset_version")
	old["diamonds"] = 9999
	var loaded = Profile.from_dict(old, rules, camp)
	ctx.check("diamonds: an old save with 9999 loads at 0", loaded != null and loaded.diamonds == 0)
	ctx.check("diamonds: the reset marks the version", loaded != null and loaded.diamond_reset_version == Profile.DIAMOND_RESET_VERSION and int(loaded.to_dict().get("diamond_reset_version", 0)) == Profile.DIAMOND_RESET_VERSION)

	# An old save holding removed fashion: the refund is paid first and then wiped by the reset (no 9999 + refund).
	var fashion: Dictionary = old.duplicate(true)
	fashion["mall_owned"] = ["fashion:purple", "fashion_back:angel_wings"]
	var refunded = Profile.from_dict(fashion, rules, camp)
	ctx.check("diamonds: an old save's legacy refund does not survive the reset", refunded != null and refunded.diamonds == 0 and refunded.mall_owned.is_empty())

	# After the reset: diamonds earned later are kept, through every reload.
	if loaded != null:
		loaded.diamonds = 120
		var saved: Dictionary = JSON.parse_string(JSON.stringify(loaded.to_dict()))
		var again = Profile.from_dict(saved, rules, camp)
		ctx.check("diamonds: a save at the reset version keeps its diamonds", again != null and again.diamonds == 120)
		var third = Profile.from_dict(JSON.parse_string(JSON.stringify(again.to_dict())) if again != null else {}, rules, camp)
		ctx.check("diamonds: round trip to_dict/from_dict is stable", third != null and third.to_dict() == again.to_dict())
	var future: Dictionary = old.duplicate(true)
	future["diamond_reset_version"] = Profile.DIAMOND_RESET_VERSION + 1
	future["diamonds"] = 40
	var ahead = Profile.from_dict(future, rules, camp)
	ctx.check("diamonds: a later version is not reset or lowered", ahead != null and ahead.diamonds == 40 and ahead.diamond_reset_version == Profile.DIAMOND_RESET_VERSION + 1)
	var negative: Dictionary = old.duplicate(true)
	negative["diamond_reset_version"] = -5
	var neg = Profile.from_dict(negative, rules, camp)
	ctx.check("diamonds: a negative version is treated as not reset", neg != null and neg.diamonds == 0 and neg.diamond_reset_version == Profile.DIAMOND_RESET_VERSION)

	# Server authority (server/profile/runner.gd, what nakama's /profile calls): same result, once.
	var runner := preload("res://server/profile/runner.gd").new()
	var made: Dictionary = runner.execute({"v": 1, "state": null, "seed": "00000000000004e", "name": "Hero", "command": null})
	ctx.check("diamonds: the authority's new account has 0 and the version", made.ok and int(made.profile.diamonds) == 0 and int(made.profile.diamond_reset_version) == Profile.DIAMOND_RESET_VERSION)
	var stored: Dictionary = made.profile.duplicate(true)
	stored.erase("diamond_reset_version")
	stored["diamonds"] = 9999
	var migrated: Dictionary = runner.execute({"v": 1, "state": {"profile": stored, "rng_state": made.rng_state}, "seed": "00000000000004e", "name": "Hero", "command": null})
	ctx.check("diamonds: the authority resets a stored 9999 to 0", migrated.ok and int(migrated.profile.diamonds) == 0 and int(migrated.profile.diamond_reset_version) == Profile.DIAMOND_RESET_VERSION)
	if migrated.ok:
		var earned: Dictionary = migrated.profile.duplicate(true)
		earned["diamonds"] = 75
		var kept: Dictionary = runner.execute({"v": 1, "state": {"profile": earned, "rng_state": migrated.rng_state}, "seed": "00000000000004e", "name": "Hero", "command": null})
		ctx.check("diamonds: the authority keeps diamonds earned after the reset", kept.ok and int(kept.profile.diamonds) == 75)
