extends SceneTree
## A state sheet of the per-card fight HUD (client/squad_panel.gd + squad_skill_orbit.gd) with fixed numbers: card 1
## has a ready skill, one at 75 % / 25 % cooldown, a charging trigger skill; card 2 has a just-used skill; then the
## same with card 2 down (locked). Run windowed:
##   godot --path . --script res://tools/shots/fight_hud_states.gd -- <out_dir> <W>x<H>
const Fighter := preload("res://logic/fighter.gd")


func _initialize() -> void:
	call_deferred("run")


func run() -> void:
	var args := OS.get_cmdline_user_args()
	var out := str(args[0]) if args.size() > 0 else "res://build/fight_hud"
	var dims := (str(args[1]) if args.size() > 1 else "1280x720").split("x")
	var size := Vector2i(int(dims[0]), int(dims[1]))
	DisplayServer.window_set_size(size)
	root.size = size
	await process_frame
	var back := ColorRect.new()
	back.color = Color("6E5A45")
	back.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.add_child(back)
	var panel = preload("res://client/squad_panel.gd").new()
	root.add_child(panel)
	await process_frame
	panel.classes = {1: "greatsword", 2: "magic"}
	panel.reduced_motion = true
	var a := _fighter([{"skill": "wide_reap", "left": 0.0}, {"skill": "clean_stroke", "left": 3.0}, {"skill": "rising_stroke", "left": 0.0},
		{"skill": "crater_drop", "left": 0.0, "trigger": true, "energy": 0.4}])
	var b := _fighter([{"skill": "ember_bolt", "left": 0.0}, {"skill": "frost_lance", "left": 0.0}, {"skill": "chain_spark", "left": 0.0, "trigger": true, "energy": 1.0}])
	var fighters := {1: a, 2: b}
	panel.update_from(fighters, 1, {"rules": {}})
	# cooldown totals: clean_stroke 4 s -> now 3 s (75 %); rising_stroke cast now (6 s), then 1.5 s left (25 %)
	a.skill_view["build"]["slots"][1]["left"] = 4.0
	a.skill_view["build"]["slots"][2]["left"] = 6.0
	panel.update_from(fighters, 1, {"rules": {}})
	await create_timer(0.7).timeout  # their "just used" rings fade; only frost_lance's shows below
	a.skill_view["build"]["slots"][1]["left"] = 3.0
	a.skill_view["build"]["slots"][2]["left"] = 1.5
	b.skill_view["build"]["slots"][1]["left"] = 4.0  # frost_lance just fired: the used ring
	panel.update_from(fighters, 1, {"rules": {}})
	panel.callout(2, "Frost Lance", Color("9FD3F0"))
	await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("%s/states_%dx%d.png" % [out, size.x, size.y])
	b.hp = 0.0
	b.state = Fighter.State.DEAD
	a.energy = 10.0  # low stamina: the stroke turns red
	panel.set_pinned(1, true)
	panel.update_from(fighters, 1, {"rules": {}})
	await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("%s/states_down_%dx%d.png" % [out, size.x, size.y])
	for id in [1, 2]:
		print("UNIT ", id, " ", panel.unit_rect(id), " plate ", panel.card_rect(id))
	print("STATES saved k=", panel.unit_scale(), " vis=", panel.get_viewport().get_visible_rect().size, " win=", root.size, " final=", root.get_final_transform())
	quit()


func _fighter(slots: Array) -> Fighter:
	var f := Fighter.new()
	f.team = "player"
	f.stats = {"HP": 140.0, "STAMINA": 120.0}
	f.hp = 120.0
	f.energy = 80.0
	var full: Array = []
	for s in slots:
		full.append({"skill": s["skill"], "left": s["left"], "trigger": s.get("trigger", false), "energy": s.get("energy", 0.0)})
	f.skill_view["build"] = {"slots": full, "res": {}}
	return f
