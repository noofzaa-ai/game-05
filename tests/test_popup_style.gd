extends RefCounted
## Popup/name-plate look options (client/ink_popups.gd, data/ui/popup_style.json, ux-ui 2026-11-30 study): the shipped
## default stays "current", each option's art loads, the one key flips every surface, and paint() draws inside a sane rect.
const InkPopups := preload("res://client/ink_popups.gd")
const SquadPanel := preload("res://client/squad_panel.gd")
const Hud := preload("res://client/hud.gd")


func run(ctx) -> void:
	InkPopups.override_style = ""
	var data := InkPopups.data()
	ctx.check("popup style: data loads with options A/B/C", data.get("options", {}).has_all(["A", "B", "C"]))
	ctx.check("popup style: the shipped default is A, brush stroke (Boss 2026-11-30)", str(data.get("style", "")) == "A" and InkPopups.style() == "A")
	ctx.check("popup style A: enemy bar is the approved brush bar, kept to its overview size", InkPopups.bar_look() == "brush" and float(InkPopups.section("enemy_bar").get("ref_distance", 0.0)) > 0.0)
	ctx.check("popup style A: card/boss names keep the readable face (no names block)", InkPopups.section("names").is_empty())
	ctx.check("popup style A: brush wipe-in is short", InkPopups.wipe_seconds() > 0.0 and InkPopups.wipe_seconds() <= 0.35)
	InkPopups.override_style = "current"
	ctx.check("popup style: current = no option, no enemy-bar change", not InkPopups.on() and InkPopups.bar_look() == "" and InkPopups.wipe_seconds() == 0.0)
	InkPopups.override_style = "nope"
	ctx.check("popup style: an unknown key falls back to current", InkPopups.style() == "current")
	for key in ["brush_stroke", "bar_brush", "ink_splash", "seal"]:
		ctx.check("popup style: art %s loads" % key, InkPopups.tex(key) != null)
	ctx.check("popup style: the brush face has Thai glyphs", InkPopups.font("brush") != null and InkPopups.font("brush").has_char(0x0E01))
	var canvas := Control.new()
	ctx.root.add_child(canvas)
	for opt in ["A", "B", "C"]:
		InkPopups.override_style = opt
		ctx.check("popup style %s: switched on, enemy bar look set" % opt, InkPopups.on() and InkPopups.bar_look() != "")
		var holder := Control.new()
		holder.size = Vector2(1280, 720)
		canvas.add_child(holder)
		var panel = SquadPanel.new()
		holder.add_child(panel)
		await ctx.process_frame
		panel._order = [1]
		panel.classes = {1: "greatsword"}
		panel._rebuild()
		panel.ultimate_callout(1, "Ragnarok Whirl", "viking")
		var card: Dictionary = panel._cards[1]
		ctx.check("popup style %s: ult callout draws the option node, labels kept for tests" % opt, panel.ultimate_banner_shown(1) and card.has("ult_ink") and card["ult_ink"].visible and card["ult_name"].text == "Ragnarok Whirl")
		var hud: CanvasLayer = Hud.new()
		holder.add_child(hud)
		await ctx.process_frame
		hud.reduced_motion = opt != "A"
		hud.show_skill_banner("Wave 3")
		if opt == "A":
			ctx.check("popup style A: a banner wipes in (starts unpainted)", hud._skill_ink._wipe < 1.0)
		else:
			ctx.check("popup style %s: reduced motion = no wipe-in" % opt, hud._skill_ink._wipe == 1.0)
		ctx.check("popup style %s: wave banner puts the number in its parts" % opt, hud._skill_label.text == "Wave 3" and hud._skill_ink != null and str(hud._skill_ink.parts.get("seal", "")) == "3")
		hud.set_banner("STAGE CLEAR")
		ctx.check("popup style %s: STAGE CLEAR drawn by the option" % opt, hud._clear_ink != null and hud._clear_ink.visible)
		await ctx.process_frame
		var cover: Rect2 = hud._skill_ink.cover
		ctx.check("popup style %s: banner cover is a real rect near its box (%s)" % [opt, cover], cover.has_area() and cover.size.x < 900.0 and cover.size.y < 300.0)
		holder.queue_free()
		await ctx.process_frame
	# Battle buttons + name tags (Boss 2026-11-30): ink stroke, readable face, >= 44 px tap height; off with "current".
	InkPopups.override_style = ""
	var InkBattle = preload("res://client/ink_battle_ui.gd")
	var lag := Button.new()
	lag.custom_minimum_size = Vector2(100, 28)
	canvas.add_child(lag)
	ctx.check("battle ui A: the Lag Report gets the quiet ink stroke and a >= 44 px tap height", InkBattle.button(lag, true) and lag.get_node_or_null("InkStroke") != null and lag.custom_minimum_size.y >= InkBattle.MIN_TAP)
	var tag3d: Label3D = InkBattle.name_tag()
	ctx.check("battle ui A: the hero name tag is the ink tag in the readable face", tag3d != null and tag3d.has_method("set_friend") and tag3d.font != null and tag3d.font.resource_path.ends_with("Sarabun-SemiBold.woff2"))
	if tag3d != null: tag3d.free()
	InkPopups.override_style = "current"
	var plain := Button.new()
	ctx.check("battle ui current: buttons and tags keep the old look", not InkBattle.button(plain) and InkBattle.name_tag() == null)
	plain.free()
	InkPopups.override_style = ""
	canvas.queue_free()
