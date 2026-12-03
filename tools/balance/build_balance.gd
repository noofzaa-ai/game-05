extends SceneTree
## Damage model v2 balance table (Boss 2026-12-01; axes 2026-12-03): the 3 x 2 grid {physical, magic, hybrid} x
## {pierce, keen} from
## data/build/item_stats.json against every band's average boss, every boss profile and every boss pair in
## data/build/monster_defense.json (expected damage per hit, ratio to pure PEN), the crit path's all-or-nothing
## variants, the spellblade part split, and how hard monsters (crits included) hit players.
##   godot --headless --path . --script res://tools/balance/build_balance.gd
## Tool only: nothing in the game loads this file. The targets are locked by tests/test_build_balance.gd.

const BuildData := preload("res://logic/build/build_data.gd")
const Tables := preload("res://logic/build/stat_tables.gd")
const Balance := preload("res://logic/build/balance_check.gd")


func _init() -> void:
	var data = BuildData.load_default()
	var items := Tables.load_items()
	var monsters := Tables.load_monsters()
	var errs: Array = data.errors + items["errors"] + monsters["errors"]
	if not errs.is_empty():
		print("DATA ERRORS: ", errs)
		quit(1)
		return
	var r := Balance.report(items["items"], monsters["monsters"], data.damage_rules())
	print("== build stats (PEN, MPEN, crit rate, crit dmg) and ratio vs pure PEN on the band's AVERAGE boss")
	for b in r["bands"]:
		var line := "%s  A(pen)=%.2f " % [b["band"], b["a_pen"]]
		for n in Balance.BUILDS:
			var s: Dictionary = b["stats"][n]
			line += " | %s %.2f (pen %d mpen %d cr %d cd %d)" % [n, b["avg"][n], s["pen"], s["mpen"], s["crit_rate"], s["crit_damage"]]
		print(line)
	print("== crit chance on the band's average boss (crit_guard) and the keen path's all-or-nothing variants")
	for b in r["bands"]:
		var v: Dictionary = b["variants"]
		var cc := ""
		for n in Balance.BUILDS:
			cc += "%s %d%% " % [n, b["crit_chance"][n]]
		print("%s guard %d: %s| crit_dmg_only x%.2f (%d%%) | under-capped keen (half the crit_rate lines -> crit_damage) x%.2f (%d%%)" % [
			b["band"], b["boss_guard"], cc, v["crit_dmg_only"]["ratio"], v["crit_dmg_only"]["chance"], v["crit_half_rate"]["ratio"], v["crit_half_rate"]["chance"]])
	print("== bosses (ratio vs pure PEN; favours = intended winner; crit build rate - boss guard = chance)")
	for id in r["bosses"]:
		var x: Dictionary = r["bosses"][id]
		print("%-18s %s favours %-6s winner %-15s %s | cr %d - guard %d -> %d%% (crit_resist %d)" % [id, x["band"], x["favours"], x["winner"], _fmt(x["ratios"]),
			x["crit_rate"], x["crit_guard"], x["crit_chance"], x["crit_resist"]])
	print("== boss pairs (kill both)")
	for id in r["pairs"]:
		var x: Dictionary = r["pairs"][id]
		print("%-18s favours %-6s winner %-15s %s" % [id, x["favours"], x["winner"], _fmt(x["ratios"])])
	print("== monsters hitting players (expected pair A of a monster hit incl. crits; 1.0 = unmitigated)")
	for d in r["defense"]:
		for who in ["boss", "normal"]:
			if not d.has(who):
				continue
			var x: Dictionary = d[who]
			print("%s %-6s %-14s pen %d cr %d cd +%d | tank (DEF %d, cres %d, guard %d): %d%% crit, x%.2f (no-crit x%.2f) | damage hero (DEF %d): %d%% crit, x%.2f (no-crit x%.2f)" % [
				d["band"], who, x["id"], x["attack"]["pen"], x["attack"]["crit_rate"], x["attack"]["crit_damage"],
				d["tank"]["def"], d["tank"]["crit_resist"], d["tank"]["crit_guard"], x["tank_chance"], x["tank_a"], x["tank_a_nocrit"],
				d["light"]["def"], x["light_chance"], x["light_a"], x["light_a_nocrit"]])
	quit(0)


func _fmt(ratios: Dictionary) -> String:
	var out := ""
	for n in Balance.BUILDS:
		out += "%s=%.2f " % [n, ratios[n]]
	return out
