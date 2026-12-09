extends SceneTree
## Evidence shots of the per-card fight HUD (client/squad_panel.gd, Boss 2026-12-09): a REAL build fight with a squad
## of two cards, each with several build skills, so the skill frames around each card's circle show ready, cooling
## down and just-used states. Run windowed (not headless):
##   godot --path . --script res://tools/shots/fight_hud_shots.gd -- <out_dir> <W>x<H> <tag> [shots] [every_frames]
## In-memory profile only (never saved).
const SQUAD := {
	"greatsword": {"nodes": [], "skills": [
		{"id": "wide_reap", "runes": []}, {"id": "clean_stroke", "runes": []},
		{"id": "crater_drop", "runes": [{"id": "on_kill", "tier": 1}]}, {"id": "rising_stroke", "runes": []}]},
	"magic": {"nodes": [], "skills": [
		{"id": "ember_bolt", "runes": []}, {"id": "frost_lance", "runes": []}, {"id": "chain_spark", "runes": [{"id": "on_crit", "tier": 1}]}]},
}


func _initialize() -> void:
	call_deferred("run")


func run() -> void:
	var args := OS.get_cmdline_user_args()
	var out := str(args[0]) if args.size() > 0 else "res://build/fight_hud"
	var dims := (str(args[1]) if args.size() > 1 else "1280x720").split("x")
	var tag := str(args[2]) if args.size() > 2 else "after"
	var frames := int(args[3]) if args.size() > 3 else 3
	var every := int(args[4]) if args.size() > 4 else 50
	var size := Vector2i(int(dims[0]), int(dims[1]))
	DisplayServer.window_set_size(size)
	root.size = size
	await process_frame
	await process_frame
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(out))
	var gs = root.get_node("GameState")
	gs.ensure_profile()
	var Deck := preload("res://logic/card_deck.gd")
	var Profile := preload("res://logic/profile.gd")
	gs.profile.tutorial = Profile.done_tutorial()
	Deck.set_squad(gs.profile.card_deck, SQUAD.keys())
	for card in SQUAD:
		gs.profile.card_deck["cards"][card]["progress"] = {"level": 30, "xp": 0}
		Deck.set_build(gs.profile.card_deck, card, SQUAD[card])
	gs.squad_size = SQUAD.size()
	if not gs.start_journey("goblin_waves", 4242):
		print("START FAILED")
		quit(1)
		return
	var casts := 0
	var shot := 0
	var waited := 0
	var first := -1
	while shot < frames and waited < 60 * 120:
		await process_frame
		waited += 1
		var session = gs.get_session()
		if session != null:
			for e in session.events:
				if str(e.get("type", "")) == "build_cast":
					casts += 1
					if first < 0:
						first = waited
						print("FIRST CAST ", e["skill"], " at frame ", waited)
		# a few seconds after the first cast: several skills are cooling down while others are ready
		if first >= 0 and waited >= first + 150 and (waited - first - 150) % every == 0:
			await RenderingServer.frame_post_draw
			var path := "%s/%s_%dx%d_%02d.png" % [out, tag, size.x, size.y, shot]
			root.get_texture().get_image().save_png(path)
			print("SHOT ", path, " casts ", casts)
			shot += 1
	quit()
