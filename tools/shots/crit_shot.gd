extends SceneTree
## Crit ink proof (windowed, not headless). One Godot process:
##   godot --path <worktree> --script res://tools/shots/crit_shot.gd -- <abs out dir>
## preview_pop.png / preview_dry.png: the skill preview playing the player_crit recipe, with a crit number.
## fight_pop.png: a real goblin-base fight. The shot sets the hero's crit rate to 100 (this script only)
## and saves the frame a few frames after the first player crit (type "hit" or "build_hit", crit true).

const VfxPreview := preload("res://client/vfx/vfx_preview.gd")


func _initialize() -> void:
	call_deferred("run")


func run() -> void:
	var args := OS.get_cmdline_user_args()
	var out := str(args[0]) if args.size() > 0 else "res://build/vfx_grok/crit"
	DirAccess.make_dir_recursive_absolute(out)
	var size := Vector2i(1280, 720)
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	DisplayServer.window_set_size(size)
	root.size = size
	await _preview(out)
	var ok: bool = await _fight(out)
	print("CRIT SHOTS done" if ok else "CRIT SHOTS failed")
	quit(0 if ok else 1)


func _preview(out: String) -> void:
	var p := VfxPreview.new()
	p.size_px = Vector2i(1280, 720)
	root.add_child(p)
	await process_frame
	var numbers = preload("res://client/combat_numbers.gd").new()
	p.get_child(0).add_child(numbers)
	p.show_skill("player_crit", [])
	p._effects.clear()  # prewarm left every recipe playing under the floor; those billboards leak into the shot
	p._clock = 0.8  # the loop gap: the next frame casts, so the shot is the burst and not the idle wait
	print("PREVIEW ", p.summary)
	var seen := 0
	var saved_pop := false
	for _i in 240:
		await process_frame
		var live := 0
		for n in p._effects.get_children():
			if n is MeshInstance3D and n.visible and str(n.get_meta("vfx_type", "")) == "brush" and n.global_position.y > 0.4:
				live += 1
		if live <= 0:
			continue
		if seen == 0:
			print("PREVIEW LIVE ", live)
		seen += 1
		if seen == 16:
			numbers.show_amount(p._dummies[0].position, 248, 1)
		if seen == 18:
			await RenderingServer.frame_post_draw
			(p.get_child(0).get_texture().get_image() as Image).save_png(out.path_join("preview_pop.png"))
			print("SHOT preview_pop")
			saved_pop = true
		elif seen == 24:
			await RenderingServer.frame_post_draw
			(p.get_child(0).get_texture().get_image() as Image).save_png(out.path_join("preview_dry.png"))
			print("SHOT preview_dry")
			break
	if not saved_pop:
		print("PREVIEW MISSED")
	p.queue_free()
	await process_frame


func _fight(out: String) -> bool:
	var gs = root.get_node("GameState")
	gs.ensure_profile()
	var Deck := preload("res://logic/card_deck.gd")
	var Profile := preload("res://logic/profile.gd")
	gs.profile.tutorial = Profile.done_tutorial()
	Deck.set_squad(gs.profile.card_deck, ["greatsword"])
	gs.profile.card_deck["cards"]["greatsword"]["progress"] = {"level": 30, "xp": 0}
	Deck.set_build(gs.profile.card_deck, "greatsword", {"nodes": [], "skills": [{"id": "wide_reap", "runes": []}]})
	gs.squad_size = 1
	if not gs.start_journey("goblin_waves", 4242):
		print("START FAILED")
		return false
	var waited := 0
	var arm := -1
	var kind := ""
	while waited < 60 * 25:
		var session = gs.get_session()
		var sim = session._sim if session != null else null
		if sim != null and sim.build != null:
			for h in sim.build.heroes:
				if h.get("atk") is Dictionary:
					h["atk"]["crit_rate"] = 100.0
			sim.build.cache.clear()
		await process_frame
		waited += 1
		session = gs.get_session()
		if arm < 0 and session != null:
			for e in session.events:
				if bool(e.get("crit", false)) and str(e.get("type", "")) in ["hit", "build_hit"]:
					var attacker := int(e.get("attacker", -1))
					var team := ""
					if session.fighters.has(attacker):
						team = str(session.fighters[attacker].team)
					if team != "player":
						continue
					kind = str(e.get("type", ""))
					arm = waited
					print("CRIT ", kind, " kind ", e.get("kind", ""), " damage ", e.get("damage"), " at frame ", waited)
		if arm >= 0 and waited == arm + 4:
			await RenderingServer.frame_post_draw
			root.get_texture().get_image().save_png(out.path_join("fight_pop.png"))
			print("SHOT fight_pop ", kind)
			return true
	print("NO CRIT")
	return false
