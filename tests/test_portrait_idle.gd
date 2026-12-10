extends RefCounted
## Boss 2026-12-11: a card hero holding a new weapon (dual daggers, spear, hammer, their lv15 tiers) stood frozen on the card
## portrait / Equipment tab. For every weapon family the card portrait (client/card_portrait.gd) dressed from a real card
## loadout plays a looping idle clip that exists in the clip set on show, its idle variants exist, and the bones move over
## time. Cause on the split web build: the families' own clip files (art/animations/player_clips_*) shipped in a 'battle'
## pack that mounts after the card screen opens, and AnimationSet.load_file remembered the missing file as null for the
## whole session. Covered: the pack layout ships them at boot, a missing file is not cached, and a portrait asked for a
## set before its file exists plays the family's class set and switches once the file is there.
const CardPortrait := preload("res://client/card_portrait.gd")
const StudioModel := preload("res://client/characters/studio05_character_model.gd")
const AnimationSet := preload("res://client/animation_set.gd")
const ItemAssets := preload("res://client/item_assets.gd")
const ItemSystem := preload("res://logic/item_system.gd")
const PackLayout := preload("res://client/pack_layout.gd")
const F := preload("res://tests/online_fixture.gd")
const FAMILIES := ["blade", "greatsword", "longbow", "magic", "dagger", "spear", "hammer"]
## The families whose card idles were authored for the classless weapons (Boss 2026-12-11: they looked frozen / turned
## their back); the four original class idles are the Studio's own and only have to play and move.
const NEW_FAMILIES := ["dagger", "spear", "hammer", "greatsword"]
## Card idle liveliness floor: head + hands path per second (model units). Measured 2026-12-11 on the card rest idles:
## see the "liveliness" print; the breathing-only gs_idle / old sp_idle fall below it.
const MIN_PATH := 0.06
## The head never turns further than this from the camera on a card idle (the old dagger idle: ~120 deg, the back of the head).
const MAX_AWAY := 75.0


func run(ctx) -> void:
	_pack_layout(ctx)
	await _every_family(ctx)
	await _set_before_its_file(ctx)


func _pack_layout(ctx) -> void:
	var layout := PackLayout.read_layout("res://tools/web/pack_layout.json")
	var ok := true
	for set_id in ItemAssets.motion_sets():
		var glb := str(StudioModel.class_data(set_id).get("animations", ""))
		ok = ok and PackLayout.stage_of(layout, PackLayout.pack_for_path(layout, glb + ".import")) == PackLayout.BOOT
	ctx.check("portrait idle: the weapon families' own clip sets ship in a boot pack (card screen), not with the battle art", ok and not ItemAssets.motion_sets().is_empty())
	ctx.check("portrait idle: monster clips still go with the battle art", PackLayout.stage_of(layout, PackLayout.pack_for_path(layout, "res://art/animations/goblin.glb.import")) == PackLayout.BATTLE)


static func _pose(model) -> Array:
	var sk: Skeleton3D = model._skeleton
	var out := []
	for i in sk.get_bone_count():
		out.append(sk.get_bone_pose_rotation(i))
	return out


static func _moved(a: Array, b: Array) -> float:
	var d := 0.0
	for i in a.size():
		d += (a[i] as Quaternion).angle_to(b[i])
	return d


## Head + both hands: how far they travel (sum of their per-frame paths, model units) and the head's widest turn away
## from the camera (deg, model space), over `seconds` of the portrait's own idle cycle (variants off).
static func _liveliness(portrait, seconds: float) -> Dictionary:
	var sk: Skeleton3D = portrait.model._skeleton
	var bones := [sk.find_bone("mixamorig_Head"), sk.find_bone("mixamorig_LeftHand"), sk.find_bone("mixamorig_RightHand")]
	var last := []
	var path := 0.0
	var away := 0.0
	for i in int(seconds * 30.0):
		portrait._process(1.0 / 30.0)
		var now := []
		for b in bones:
			now.append(sk.get_bone_global_pose(b).origin)
		if not last.is_empty():
			for k in now.size():
				path += (now[k] as Vector3).distance_to(last[k])
		last = now
		var head_turn: Basis = sk.get_bone_global_pose(bones[0]).basis * sk.get_bone_global_rest(bones[0]).basis.inverse()
		var across: Vector3 = head_turn * Vector3.RIGHT
		away = maxf(away, absf(rad_to_deg(atan2(-across.z, across.x))))
	return {"path": path / seconds, "away": away}


## Steps the portrait like the screen does (LIVE: apply_pose every frame) and returns how far the bones moved.
static func _motion_over(portrait, seconds: float) -> float:
	for i in 5:
		portrait._process(1.0 / 30.0)
	var a := _pose(portrait.model)
	for i in int(seconds * 30.0):
		portrait._process(1.0 / 30.0)
	return _moved(a, _pose(portrait.model))


func _every_family(ctx) -> void:
	var rules = preload("res://logic/item_rules_loader.gd").load_default()
	var picks := {}
	var ids: Array = rules.catalog.items.keys()
	ids.sort()
	for id in ids:
		var e: Dictionary = rules.catalog.entry(id)
		if str(e.get("slot", "")) != "weapon" or str(id).begins_with("boss_"):
			continue
		var tier := "lv15" if int(e.get("req_level", 1)) >= 15 else ("lv1" if int(e.get("req_level", 1)) <= 1 else "")
		if not tier.is_empty() and not picks.has(str(e["weapon_type"]) + ":" + tier):
			picks[str(e["weapon_type"]) + ":" + tier] = str(id)
	var tree := Engine.get_main_loop() as SceneTree
	var lively := {}
	for family in FAMILIES:
		for tier in ["lv1", "lv15"]:
			var key: String = family + ":" + tier
			if not picks.has(key):
				ctx.check("portrait idle: the catalog has a %s weapon" % key, tier == "lv15")
				continue
			var f := F.make(31)
			var card := "sword_shield"
			var worn = f.profile.loadout_of(card)
			worn.unequip("offhand", 0)
			worn.equip(ItemSystem.create_item(rules, "pi-" + key, "weapon", 0, RandomNumberGenerator.new(), "", picks[key]))
			var looks: Dictionary = ItemAssets.looks(worn, rules.catalog, "blade", "")
			var portrait = CardPortrait.new()
			tree.root.add_child(portrait)
			portrait.set_class(card)
			portrait.model.dress({"weapon": looks["weapon"]})  # (what _card_looks hands dress() on the hub / Equipment tab)
			portrait.set_idle_variants(false)  # (the rest idle alone: the variants are checked to exist above/below)
			var model = portrait.model
			var spec: Dictionary = StudioModel.class_data(model.motion())
			var idle := str(spec.get("states", {}).get("idle", ""))
			var lib = model._library
			var active: Dictionary = model._active_clip()
			var variants_ok := true
			for clip in portrait.idle_variant_clips():
				variants_ok = variants_ok and lib != null and lib.has_clip(str(clip))
			var rest: String = model.portrait_idle()
			var moved := _motion_over(portrait, 0.5)
			ctx.check("portrait idle %s (%s): rests on %s, a looping idle clip in its set (variants exist), and moves (%.3f rad)" % [key, model.motion(), rest, moved],
				model.motion() == ItemAssets.motion_for(family) and lib != null and lib.has_clip(idle) and lib.is_looping(idle)
				and lib.has_clip(rest) and lib.is_looping(rest) and str(active.get("clip", "")) in [idle, rest] and variants_ok and moved > 0.05)
			if tier == "lv1" and family in NEW_FAMILIES:
				var live := _liveliness(portrait, 8.0)
				lively[family] = live
				# Boss 2026-12-11: the spear / hammer cards only breathed (head + hands ~0.02/s, the longbow control ~0.04/s)
				ctx.check("portrait idle %s: head and hands visibly move (%.3f units/s, >= %.3f)" % [family, live["path"], MIN_PATH], float(live["path"]) >= MIN_PATH)
				ctx.check("portrait idle %s: the head stays within a three-quarter view of the card (%.0f deg, <= %.0f)" % [family, live["away"], MAX_AWAY], float(live["away"]) <= MAX_AWAY)
				ctx.check("portrait idle %s: the card cycles more than one idle (%s)" % [family, portrait.idle_variant_clips()], not portrait.idle_variant_clips().is_empty())
			portrait.free()
			await tree.process_frame
	print("  portrait idle liveliness: ", lively)


## The split web build before the pack lands: the set's file does not exist yet.
func _set_before_its_file(ctx) -> void:
	var tree := Engine.get_main_loop() as SceneTree
	var missing := "res://art/animations/__not_mounted_yet.glb"
	ctx.check("portrait idle: a clip file that is not there is not remembered as missing", AnimationSet.load_file(missing) == null and not AnimationSet._cache.has(missing + "|"))
	var spec: Dictionary = StudioModel.class_data("spear")
	var real := str(spec["animations"])
	spec["animations"] = missing  # (class_data hands out its cached dictionary: restored below)
	var portrait = CardPortrait.new()
	tree.root.add_child(portrait)
	portrait.set_class("magic")
	portrait.model.dress({"weapon": {"path": "", "family": "spear", "style": "spear", "motion": "spear"}})
	var model = portrait.model
	var standin: String = model.motion()
	var moved := _motion_over(portrait, 0.5)
	ctx.check("portrait idle: a family set whose file is not mounted plays its class set meanwhile (%s), not a frozen pose (%.3f)" % [standin, moved],
		standin == "greatsword" and model._library != null and moved > 0.05)
	spec["animations"] = real  # the pack lands
	portrait._process(1.0 / 30.0)
	ctx.check("portrait idle: ... and switches to the family's own set once the file is there (%s)" % model.motion(),
		model.motion() == "spear" and model._library != null and model._library.has_clip("sp_idle") and str(model._active_clip().get("clip", "")) == "sp_idle")
	portrait.free()
	await tree.process_frame
