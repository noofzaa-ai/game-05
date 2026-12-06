extends RefCounted
## Language setting (Boss 2026-11-25): a device-local "Language: EN / TH" row in Settings that switches ONLY the
## descriptions (skills, item set/relic/boss option text, quest text).
## Menus stay English. Every description source has non-empty Thai.
const Lang := preload("res://client/language_options.gd")
const CardTokens := preload("res://client/card_tokens.gd")
const GraphicsPanel := preload("res://client/graphics_panel.gd")


func _json(path: String):
	return JSON.parse_string(FileAccess.get_file_as_string(path))


func run(ctx) -> void:
	var saved_desc := Lang.value()
	var saved_menu := CardTokens.language
	# persistence + flip
	Lang.set_value("th")
	Lang.reload_settings()
	ctx.check("language: TH persists in user://", Lang.value() == "th" and CardTokens.desc_language() == "th")
	Lang.set_value("xx")
	ctx.check("language: unknown value ignored", Lang.value() == "th")
	Lang.set_value("en")
	Lang.reload_settings()
	ctx.check("language: EN persists", Lang.value() == "en")
	ctx.check("language: default is en", Lang.DEFAULT == "en")
	var cfg := ConfigFile.new()
	ctx.check("language: saved to its own file", cfg.load(Lang.PATH) == OK and cfg.get_value("language", "descriptions", "") == "en")

	# the settings row exists, pressing TH flips the description language, menus stay English
	var panel := GraphicsPanel.contents(true, 0.6, false)
	var th_btn: Button = panel.find_child("language_th", true, false)
	var row_labels: Array = []
	ctx.check("language: Settings has an EN / TH row", th_btn != null and panel.find_child("language_en", true, false) != null)
	if th_btn != null:
		th_btn.pressed.emit()
		ctx.check("language: TH plate sets Thai descriptions", Lang.value() == "th")
		ctx.check("language: TH plate is marked", th_btn.text.begins_with("✓"))
	ctx.check("language: menus stay English in TH", CardTokens.language == "en")
	for key in ["gfx_sec_quality", "gfx_shadows", "close", "lang_row", "lang_hint"]:
		ctx.check("language: menu word %s English in TH" % key, CardTokens.t(key) == CardTokens.STRINGS[key][1])
	panel.free()

	# descriptions are Thai in TH
	var desc := CardTokens.desc({"text": "A", "text_th": "ก"})
	ctx.check("language: desc() picks text_th", desc == "ก" and CardTokens.desc({"text": "A"}) == "A")
	Lang.set_value("en")
	ctx.check("language: EN back to English", CardTokens.desc({"text": "A", "text_th": "ก"}) == "A")

	# coverage: every description source has non-empty Thai
	var missing: Array = []
	var sets: Dictionary = _json("res://data/items/sets.json")["sets"]
	for set_id in sets:
		for step in sets[set_id].get("steps", []):
			if step.has("text") and str(step.get("text_th", "")).is_empty(): missing.append(set_id)
			for c in step.get("by_class", {}):
				if str(step["by_class"][c].get("text_th", "")).is_empty(): missing.append("%s %s" % [set_id, c])
	var relics: Dictionary = _json("res://data/items/catalog.json")["relics"]
	for id in relics:
		if str(relics[id].get("text_th", "")).is_empty(): missing.append(id)
	var procs: Dictionary = _json("res://data/items/boss_options.json")
	for status in procs.get("status_names", {}):
		if str(procs["status_names"][status][0]).is_empty(): missing.append("status " + status)
	ctx.check("language: every item set / relic / boss option text has Thai (%s)" % str(missing), missing.is_empty())

	Lang.set_value(saved_desc)
	CardTokens.language = saved_menu
