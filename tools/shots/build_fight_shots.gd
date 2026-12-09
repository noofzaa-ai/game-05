extends SceneTree
## Evidence shots of a REAL fight with a build (build-system step 2, Boss 2026-12-08). Run windowed (not headless):
##   godot --path . --script res://tools/shots/build_fight_shots.gd -- <case> <out_dir> [frames] [every_frames]
## case: fork   = Inkwright (magic), Ember Bolt + Fork (a projectile that splits)
##       zone   = Gravestroke (greatsword), Crater Drop + Aftershock (a ground area, then a second ring)
##       slash  = Gravestroke (greatsword), Wide Reap (a melee arc slash)
##       lance  = Inkwright (magic), Frost Lance (one needle)
##       fan    = Swiftquill (longbow), Scatter Fan (five shafts)
##       ebb    = Gravestroke, Ebb Cut. tidal = Gravestroke, Tidal Sweep.
##       spark  = Inkwright, Chain Spark. snare / orb / rally = Inkwright, those skills.
## In-memory profile only (never saved). Starts the Goblin Base wave journey with one card and saves a PNG every
## `every_frames` frames once the first cast of the case's skill has been seen (frames: how many PNGs).
const CASES := {
	"fork": {"card": "magic", "build": {"nodes": [], "skills": [{"id": "ember_bolt", "runes": [{"id": "fork", "tier": 1}]}]}, "skill": "ember_bolt"},
	"zone": {"card": "greatsword", "build": {"nodes": [], "skills": [{"id": "crater_drop", "runes": [{"id": "aftershock", "tier": 1}]}]}, "skill": "crater_drop"},
	"slash": {"card": "greatsword", "build": {"nodes": [], "skills": [{"id": "wide_reap", "runes": []}]}, "skill": "wide_reap"},
	"lance": {"card": "magic", "build": {"nodes": [], "skills": [{"id": "frost_lance", "runes": []}]}, "skill": "frost_lance"},
	"fan": {"card": "longbow", "build": {"nodes": [], "skills": [{"id": "scatter_fan", "runes": []}]}, "skill": "scatter_fan"},
	"ebb": {"card": "greatsword", "build": {"nodes": [], "skills": [{"id": "ebb_cut", "runes": []}]}, "skill": "ebb_cut"},
	"tidal": {"card": "greatsword", "build": {"nodes": [], "skills": [{"id": "tidal_sweep", "runes": []}]}, "skill": "tidal_sweep"},
	"spark": {"card": "magic", "build": {"nodes": [], "skills": [{"id": "chain_spark", "runes": []}]}, "skill": "chain_spark"},
	"snare": {"card": "magic", "build": {"nodes": [], "skills": [{"id": "snare_seal", "runes": []}]}, "skill": "snare_seal"},
	"orb": {"card": "magic", "build": {"nodes": [], "skills": [{"id": "ink_orb", "runes": []}]}, "skill": "ink_orb"},
	"rally": {"card": "magic", "build": {"nodes": [], "skills": [{"id": "rallying_cry", "runes": []}]}, "skill": "rallying_cry"},
	"cut": {"card": "greatsword", "build": {"nodes": [], "skills": [{"id": "clean_stroke", "runes": []}]}, "skill": "clean_stroke"},
	"cutb": {"card": "sword_shield", "build": {"nodes": [], "skills": [{"id": "clean_stroke", "runes": []}]}, "skill": "clean_stroke"},
	"flurry": {"card": "greatsword", "build": {"nodes": [], "skills": [{"id": "stroke_flurry", "runes": []}]}, "skill": "stroke_flurry"},
	"rend": {"card": "sword_shield", "build": {"nodes": [], "skills": [{"id": "rending_cut", "runes": []}]}, "skill": "rending_cut"},
	"tracer": {"card": "longbow", "build": {"nodes": [], "skills": [{"id": "tracer_shot", "runes": []}]}, "skill": "tracer_shot"},
	"ember": {"card": "magic", "build": {"nodes": [], "skills": [{"id": "ember_bolt", "runes": []}]}, "skill": "ember_bolt"},
	"hail": {"card": "magic", "build": {"nodes": [], "skills": [{"id": "hail_well", "runes": []}]}, "skill": "hail_well"},
	"cinder": {"card": "magic", "build": {"nodes": [], "skills": [{"id": "cinder_field", "runes": []}]}, "skill": "cinder_field"},
	"mine": {"card": "magic", "build": {"nodes": [], "skills": [{"id": "spark_mine", "runes": []}]}, "skill": "spark_mine"},
	"sumi": {"card": "magic", "build": {"nodes": [], "skills": [{"id": "sumi_burst", "runes": []}]}, "skill": "sumi_burst"},
	"mend": {"card": "magic", "build": {"nodes": [], "skills": [{"id": "mending_ink", "runes": []}]}, "skill": "mending_ink"},
	"veil": {"card": "magic", "build": {"nodes": [], "skills": [{"id": "ink_veil", "runes": []}]}, "skill": "ink_veil"},
	"line": {"card": "greatsword", "build": {"nodes": [], "skills": [{"id": "drawn_line", "runes": []}]}, "skill": "drawn_line"},
	"riposte": {"card": "sword_shield", "build": {"nodes": [], "skills": [{"id": "riposte", "runes": []}]}, "skill": "riposte"},
	"dashcut": {"card": "greatsword", "build": {"nodes": [], "skills": [{"id": "dash_cut", "runes": []}]}, "skill": "dash_cut"},
	"bulk": {"card": "sword_shield", "build": {"nodes": [], "skills": [{"id": "bulwark_charge", "runes": []}]}, "skill": "bulwark_charge"},
	"stance": {"card": "sword_shield", "build": {"nodes": [], "skills": [{"id": "holding_stance", "runes": []}]}, "skill": "holding_stance"},
	"snap": {"card": "longbow", "build": {"nodes": [], "skills": [{"id": "snap_shot", "runes": []}]}, "skill": "snap_shot"},
	"quill": {"card": "longbow", "build": {"nodes": [], "skills": [{"id": "quill_rain", "runes": []}]}, "skill": "quill_rain"},
	"rise": {"card": "greatsword", "build": {"nodes": [], "skills": [{"id": "rising_stroke", "runes": []}]}, "skill": "rising_stroke"},
	"rot": {"card": "magic", "build": {"nodes": [], "skills": [{"id": "rot_bloom", "runes": []}]}, "skill": "rot_bloom"},
	"step": {"card": "magic", "build": {"nodes": [], "skills": [{"id": "ink_step", "runes": []}]}, "skill": "ink_step"},
	"gong": {"card": "magic", "build": {"nodes": [], "skills": [{"id": "taunting_gong", "runes": []}]}, "skill": "taunting_gong"},
	"wind": {"card": "magic", "build": {"nodes": [], "skills": [{"id": "brushwind_leap", "runes": []}]}, "skill": "brushwind_leap"},
}


func _initialize() -> void:
	call_deferred("run")


func run() -> void:
	var args := OS.get_cmdline_user_args()
	var kind := str(args[0]) if args.size() > 0 else "fork"
	var out := str(args[1]) if args.size() > 1 else "res://build/fight_build"
	var frames := int(args[2]) if args.size() > 2 else 6
	var every := int(args[3]) if args.size() > 3 else 6
	var case: Dictionary = CASES[kind]
	var size := Vector2i(1280, 720)
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	DisplayServer.window_set_size(size)
	root.size = size
	await process_frame
	var gs = root.get_node("GameState")
	gs.ensure_profile()
	var Deck := preload("res://logic/card_deck.gd")
	var Profile := preload("res://logic/profile.gd")
	gs.profile.tutorial = Profile.done_tutorial()
	Deck.set_squad(gs.profile.card_deck, [str(case["card"])])
	gs.profile.card_deck["cards"][str(case["card"])]["progress"] = {"level": 30, "xp": 0}
	Deck.set_build(gs.profile.card_deck, str(case["card"]), case["build"])
	gs.squad_size = 1
	if not gs.start_journey("goblin_waves", 4242):
		print("START FAILED")
		quit(1)
		return
	var seen := false
	var shot := 0
	var waited := 0
	while shot < frames and waited < 60 * 120:
		await process_frame
		waited += 1
		var session = gs.get_session()
		if not seen and session != null:
			for e in session.events:
				if str(e.get("type", "")) == "build_cast" and str(e.get("skill", "")) == str(case["skill"]):
					seen = true
					print("CAST ", e["skill"], " runes ", e["runes"], " at frame ", waited)
		if seen and waited % every == 0:
			await RenderingServer.frame_post_draw
			var path := "%s/%s_%02d.png" % [out, kind, shot]
			root.get_texture().get_image().save_png(path)
			print("SHOT ", path)
			shot += 1
	quit()
