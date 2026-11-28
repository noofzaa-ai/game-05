extends RefCounted
## Orc boss fight VFX upgrade (vfx-artist 2026-11-28): ink-dry dissolve endings (shared shader function, data "dry"),
## brush-sigil ground telegraphs on the Orc Warlock's telegraphed moves, the impact frame (hold 2-3 frames, one-frame
## ink flash, short shockwave; never Engine.time_scale; reduced motion and the low-end tier respected), preallocated
## bundle pools and the cap on stacked large additive layers.

const Effects := preload("res://client/effects.gd")
const VfxLibrary := preload("res://client/vfx/vfx_library.gd")
const Violence := preload("res://client/vfx/violence.gd")
const ViolentVfx := preload("res://client/vfx/violent_vfx.gd")
const ImpactFrame := preload("res://client/vfx/impact_frame.gd")
const MonsterVfx := preload("res://client/monster_vfx.gd")
const AREA_TELEGRAPHED := ["orc_warlock_cataclysm"]  ## telegraphed AND an area round the boss (skyfall / bulwark hit in front: the stage lane warning shows them)


func run(ctx) -> void:
	var lib = VfxLibrary.load_default()
	ctx.check("orc boss: vfx.json valid %s" % [lib.errors], lib.is_valid())
	ctx.check("orc boss: sigil is a ground mode", "sigil" in VfxLibrary.GROUND_MODES)
	# 4: every area-telegraphed Warlock move has a brush sigil on its wind-up, ending in a dissolve
	var combat = JSON.parse_string(FileAccess.get_file_as_string("res://data/combat/combat.json"))
	for move in AREA_TELEGRAPHED:
		ctx.check("orc boss: %s is telegraphed in the rules" % move, bool(combat["moves"][move].get("telegraph", false)))
		var sigil: Array = lib.layers("windup/" + move).filter(func(l): return str(l.get("mode", "")) == "sigil")
		ctx.check("orc boss: windup/%s draws a brush sigil" % move, sigil.size() == 1)
		ctx.check("orc boss: windup/%s sigil dries away" % move, not sigil.is_empty() and Effects.dry_of(sigil[0]).x < 1.0)
	# 3: dissolve maths + shaders
	ctx.check("dry_of default = off", Effects.dry_of({}).x >= 1.0)
	ctx.check("dry_of reads [from, edge]", Effects.dry_of({"dry": [0.6, 0.12]}).is_equal_approx(Vector2(0.6, 0.12)))
	ctx.check("dissolve 0 before from", Effects.dissolve_at(0.5, 0.6) == 0.0)
	ctx.check("dissolve 1 at the end", is_equal_approx(Effects.dissolve_at(1.0, 0.6), 1.0))
	ctx.check("dissolve rises", Effects.dissolve_at(0.9, 0.6) > Effects.dissolve_at(0.7, 0.6))
	for path in ["res://client/vfx/ink_flipbook.gdshader", "res://client/vfx/vfx_ground.gdshader", "res://client/vfx/vfx_sprite_body.gdshaderinc"]:
		ctx.check("dissolve uniform + shared vfx_dry in %s" % path.get_file(), FileAccess.get_file_as_string(path).contains("vfx_dry(") and FileAccess.get_file_as_string(path).contains("uniform float dissolve"))
	var spec := MonsterVfx.load_spec()
	for key in spec:
		if str(spec[key].get("vfx", "")).begins_with("orc_warlock/"):
			ctx.check("orc boss bundle %s dries + preallocates" % key, Effects.dry_of(spec[key]).x < 1.0 and int(spec[key].get("preallocate", 1)) >= 2)
	# 5: impact frame
	var cfg := ImpactFrame.load_cfg()
	ctx.check("impact frame data exists", cfg.has("triggers") and cfg["triggers"].has("combo") and cfg["triggers"].has("monster/orc_warlock_cataclysm"))
	for key in cfg.get("triggers", {}):
		var h := int(cfg["triggers"][key].get("hold_frames", cfg.get("hold_frames", 2)))
		ctx.check("impact %s holds 2-3 frames" % key, h >= 2 and h <= 3)
	ctx.check("impact flash is one frame", int(cfg.get("flash", {}).get("frames", 9)) == 1)
	var scale_before := Engine.time_scale
	var tree: SceneTree = ctx
	var imp = ImpactFrame.new()
	imp.low_end = false
	imp.calm = false
	tree.root.add_child(imp)
	imp.prepare()
	imp.step(0.016); imp.step(0.016)  # (warm frames)
	ctx.check("impact: unknown key does nothing", not imp.fire("monster/nope", Vector3.ZERO))
	ctx.check("impact: cataclysm fires", imp.fire("monster/orc_warlock_cataclysm", Vector3.ZERO))
	ctx.check("impact: effects held", ImpactFrame.held() and ImpactFrame.hold_left() == 3)
	ctx.check("impact: time_scale untouched", Engine.time_scale == scale_before)
	ctx.check("impact: min_gap blocks a second one", not imp.fire("combo", Vector3.ZERO))
	for i in 3: imp.step(0.016)
	ctx.check("impact: hold ends after 3 frames", not ImpactFrame.held())
	ctx.check("impact: flash is gone after one frame", not imp._flash.visible)
	imp.queue_free()
	var low = ImpactFrame.new()
	low.low_end = true
	low.calm = false
	tree.root.add_child(low)
	low.prepare(); low.step(0.016); low.step(0.016)
	low.fire("combo", Vector3.ZERO)
	ctx.check("impact low-end (phone trim): hold only, no ink flash, no shockwave", ImpactFrame.held() and not low._flash.visible and not low.wave_active())
	low.queue_free()
	ImpactFrame.reset()
	var calm = ImpactFrame.new()
	calm.low_end = false
	calm.calm = true
	tree.root.add_child(calm)
	calm.prepare(); calm.step(0.016); calm.step(0.016)
	calm.fire("combo", Vector3.ZERO)
	var s := float((calm._flash.material as ShaderMaterial).get_shader_parameter("strength"))
	ctx.check("impact reduced motion: no hold, no shockwave, softer flash", not ImpactFrame.held() and not calm.wave_active() and s < 0.3 * 0.5)
	calm.queue_free()
	ImpactFrame.reset()
	ctx.check("combo_moment fires the impact frame", FileAccess.get_file_as_string("res://client/combo_moment.gd").contains("impact.fire(\"combo\""))
	ctx.check("impact frame never sets time_scale", not FileAccess.get_file_as_string("res://client/vfx/impact_frame.gd").contains("time_scale ="))
	# overdraw: large additive layers capped at once
	var v = ViolentVfx.new()
	v.load_data(Violence.DATA_PATH)
	ctx.check("glow caps exist, phone lower", int(v.budget.get("glow_phone", 99)) < int(v.budget.get("glow", 0)) and int(v.budget.get("glow_phone", 99)) <= 2)
	var boss_layers: Array = lib.layers("violent/boss/L3_phone")
	var first := v.glow_keep(boss_layers, true)
	var second := v.glow_keep(boss_layers, true)
	ctx.check("phone: two boss blows together stack <= glow_phone large additive layers (%d + %d)" % [first, second], first + second <= int(v.budget["glow_phone"]))
	v.tick_budget(5.0)
	ctx.check("glow budget frees after the layers end", v.glow_keep(boss_layers, true) == int(v.budget["glow_phone"]))
	v.free()
	# 7: preallocate: playing a pooled bundle builds nothing
	var mv = MonsterVfx.new()
	tree.root.add_child(mv)
	var ids := ["orc_warlock/cataclysm"]
	if MonsterVfx.scene_path(ids[0]) != "":
		mv.prewarm(ids, Vector3(0, -50, 0))
		var before := mv.get_child_count()
		mv._play(spec["attack_active/orc_warlock_cataclysm"], Vector3.ZERO, 1.0, -1)
		mv._play(spec["attack_active/orc_warlock_cataclysm"], Vector3.ZERO, 1.0, -1)
		ctx.check("orc boss: two cataclysms at once build no node mid-fight", mv.get_child_count() == before)
	mv.queue_free()
	MonsterVfx.current = null
	ImpactFrame.reset()
	_phone_trim(ctx, lib, spec)


## Phone-only draw-call trim (vfx-artist 2026-11-28): sigil telegraph = one ground decal, Warlock bundles keep their core
## emitter groups, one large additive glow at once; desktop plays everything.
func _phone_trim(ctx, lib, spec: Dictionary) -> void:
	var v = ViolentVfx.new()
	v.load_data(Violence.DATA_PATH)
	ctx.check("phone trim: glow_phone is 1", int(v.budget.get("glow_phone", 0)) == 1)
	v.free()
	var cat: Array = lib.layers("windup/orc_warlock_cataclysm")
	var drawn_phone := cat.filter(func(l): return str(l["type"]) in ["sprite", "ground", "burst", "trail"] and bool(l.get("phone", true)))
	ctx.check("phone trim: sigil wind-up is one ground decal on phone", drawn_phone.size() == 1 and str(drawn_phone[0]["mode"]) == "sigil")
	ctx.check("phone trim: desktop keeps the brush layers", cat.filter(func(l): return str(l["type"]) == "sprite").size() >= 2)
	ctx.check("phone trim: impact flash off on low end", ImpactFrame.load_cfg().get("flash_low_end", true) == false)
	var saved := Violence.override_phone
	for key in spec:
		var vfx := str(spec[key].get("vfx", ""))
		if not vfx.begins_with("orc_warlock/"):
			continue
		var keep: Array = spec[key].get("phone_layers", [])
		ctx.check("phone trim: %s lists phone_layers" % vfx, not keep.is_empty())
		var path := MonsterVfx.scene_path(vfx)
		if path == "":
			continue
		var inst: Node = load(path).instantiate()
		var dropped := MonsterVfx.dropped_layers(inst, keep)
		var kept_groups := {}
		for mi in inst.find_children("*", "MeshInstance3D", true, false):
			if not dropped.has(mi.get_parent()):
				kept_groups[str(mi.get_parent().name).rsplit(" ", true, 1)[0].trim_prefix("effect_")] = true
		ctx.check("phone trim: %s drops secondary groups, keeps core %s" % [vfx, kept_groups.keys()], not dropped.is_empty() and not kept_groups.is_empty() and kept_groups.keys().all(func(g): return keep.has(g)))
		inst.free()
		var mv = MonsterVfx.new()
		Violence.override_phone = 0
		ctx.check("phone trim: desktop %s keeps every group" % vfx, mv.phone_layers_of(vfx).is_empty())
		Violence.override_phone = 1
		ctx.check("phone trim: phone %s uses phone_layers" % vfx, mv.phone_layers_of(vfx) == keep)
		mv.free()
	Violence.override_phone = saved
