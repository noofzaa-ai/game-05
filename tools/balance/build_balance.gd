extends SceneTree
## Damage model v2 balance table (Boss 2026-12-01): pure PEN / pure crit / mixed / pure magic / hybrid builds from
## data/build/item_stats.json against every band's average boss, every boss profile and every boss pair in
## data/build/monster_defense.json (expected damage per hit, ratio to pure PEN), plus how hard monsters hit players.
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
	print("== bosses (ratio vs pure PEN; favours = intended winner)")
	for id in r["bosses"]:
		var x: Dictionary = r["bosses"][id]
		print("%-18s %s favours %-6s winner %-6s %s" % [id, x["band"], x["favours"], x["winner"], _fmt(x["ratios"])])
	print("== boss pairs (kill both)")
	for id in r["pairs"]:
		var x: Dictionary = r["pairs"][id]
		print("%-18s favours %-6s winner %-6s %s" % [id, x["favours"], x["winner"], _fmt(x["ratios"])])
	print("== monsters hitting players (pair A of a monster hit; 1.0 = unmitigated)")
	for d in r["defense"]:
		print("%s monster PEN %d: tank DEF %d -> x%.2f, damage hero DEF %d -> x%.2f" % [d["band"], d["monster_pen"], d["tank_def"], d["tank_a"], d["light_def"], d["light_a"]])
	quit(0)


func _fmt(ratios: Dictionary) -> String:
	var out := ""
	for n in Balance.BUILDS:
		out += "%s=%.2f " % [n, ratios[n]]
	return out
