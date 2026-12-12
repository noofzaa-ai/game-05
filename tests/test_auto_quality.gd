extends RefCounted
## Automatic graphics step-down (client/auto_quality.gd, Boss 2026-12-12): fake frame times and battery states.
## - battery steps straight to "no shadow + no MSAA", plugging back in recovers only after a long fast stretch;
## - sustained low fps steps down one cut at a time (shadow -> MSAA -> decorative lights -> render scale), a short dip
##   or a loading hitch does not; recovery needs RECOVER_SECONDS fast windows (hysteresis), a relapse doubles it;
## - a step that would change nothing (already off, or the player picked it) is skipped; the ink options are never cut,
##   not by the decision logic and not by graphics_options.gd set_auto_cuts;
## - a frame cap scales the bars (a phone at its 30 fps cap is not "slow").
## The player's user://graphics.cfg is put back afterwards.

const AutoQuality := preload("res://client/auto_quality.gd")
const Options := preload("res://client/graphics_options.gd")

const FULL := {"shadows": true, "antialiasing": 2, "decorative_lights": true, "render_scale": 0.75}


func run(ctx) -> void:
	_battery(ctx)
	_low_fps(ctx)
	_skips(ctx)
	_cap(ctx)
	_options_layer(ctx)


## Feeds `seconds` of frames at `fps`; returns how many level changes happened.
static func _feed(q, fps: float, seconds: float, battery: bool = false, base: Dictionary = FULL, chosen: Array = [], cap: int = 0) -> int:
	var changed := 0
	var frames := int(seconds * fps)
	for i in frames:
		if q.frame(1.0 / fps, battery, base, chosen, cap): changed += 1
	return changed


func _battery(ctx) -> void:
	var q := AutoQuality.new()
	_feed(q, 60.0, 5.0)
	ctx.check("auto quality: plugged in at 60 fps stays at full quality", q.level == 0 and q.cuts(FULL, []).is_empty() and not q.lowered_once)
	q.frame(1.0 / 60.0, true, FULL, [])
	ctx.check("auto quality: on battery the sun shadow and MSAA go at once", q.level == 2 and q.cuts(FULL, []) == {"shadows": false, "antialiasing": 0} and q.reason == "battery" and q.lowered_once)
	_feed(q, 60.0, 60.0, true)
	ctx.check("auto quality: still on battery, a fast device never climbs above the battery floor", q.level == 2)
	_feed(q, 60.0, 10.0, false)
	ctx.check("auto quality: plugged back in, 10 fast seconds are not enough to recover (hysteresis)", q.level == 2)
	_feed(q, 60.0, 60.0, false)
	ctx.check("auto quality: plugged in and fast long enough, it climbs back to full quality one step at a time", q.level == 0 and q.cuts(FULL, []).is_empty() and q.changes == 3)


func _low_fps(ctx) -> void:
	var q := AutoQuality.new()
	_feed(q, 30.0, 2.5)
	ctx.check("auto quality: a 2.5 s dip below 40 fps does not step down", q.level == 0)
	_feed(q, 60.0, 2.0)
	_feed(q, 30.0, float(AutoQuality.LOW_SECONDS) + 1.0)
	ctx.check("auto quality: %d s below the bar steps down one level: the sun shadow first" % AutoQuality.LOW_SECONDS, q.level == 1 and q.cuts(FULL, []) == {"shadows": false} and q.reason == "low_fps")
	_feed(q, 30.0, 2.0)
	ctx.check("auto quality: after a step it settles before judging again", q.level == 1)
	_feed(q, 30.0, 60.0)
	ctx.check("auto quality: still slow, it walks down to the last step (MSAA, lights, render scale one lower)", q.level == 4 and q.cuts(FULL, []) == {"shadows": false, "antialiasing": 0, "decorative_lights": false, "render_scale": 0.5})
	var hitch := AutoQuality.new()
	for i in 20: hitch.frame(2.5, false, FULL, [])  # (loading frames / a hidden tab)
	_feed(hitch, 60.0, 3.0)
	ctx.check("auto quality: frames over 1 s (loading, a hidden tab) never count as slow", hitch.level == 0)
	# Relapse: recover, drop again soon after -> the next recovery waits twice as long.
	var r := AutoQuality.new()
	_feed(r, 30.0, 6.0)
	_feed(r, 60.0, float(AutoQuality.SETTLE_SECONDS + AutoQuality.RECOVER_SECONDS) + 1.0)
	var recovered := r.level == 0
	_feed(r, 30.0, float(AutoQuality.SETTLE_SECONDS + AutoQuality.LOW_SECONDS) + 0.5)
	var relapsed := r.level == 1
	_feed(r, 60.0, float(AutoQuality.SETTLE_SECONDS + AutoQuality.RECOVER_SECONDS) + 1.0)
	ctx.check("auto quality: a relapse right after a recovery doubles the next recovery wait (no flip-flop)", recovered and relapsed and r.level == 1)
	_feed(r, 60.0, float(AutoQuality.RECOVER_SECONDS) + 1.0)
	ctx.check("auto quality: ... and it does recover after the doubled wait", r.level == 0)
	_feed(r, 55.0, 4.0)
	ctx.check("auto quality: 45-55 fps neither steps down nor counts as slow (between the bars)", r.level == 0)


func _skips(ctx) -> void:
	var phone := {"shadows": false, "antialiasing": 0, "decorative_lights": true, "render_scale": 0.5}
	var q := AutoQuality.new()
	_feed(q, 30.0, 6.0, false, phone)
	ctx.check("auto quality: steps that would change nothing are skipped (shadow/MSAA already off: lights go first)", q.level == 3 and q.cuts(phone, []) == {"decorative_lights": false})
	_feed(q, 20.0, 60.0, false, phone)
	ctx.check("auto quality: the render scale never goes below 50%", q.level == 3 and not q.cuts(phone, []).has("render_scale"))
	var b := AutoQuality.new()
	b.frame(0.016, true, phone, [])
	ctx.check("auto quality: on battery with shadow and MSAA already off, nothing changes and no notice is due", b.level == 0 and not b.lowered_once)
	var chosen := AutoQuality.new()
	chosen.frame(0.016, true, FULL, ["shadows"])
	ctx.check("auto quality: an option the player picked is never cut (shadow chosen: battery only drops MSAA)", chosen.cuts(FULL, ["shadows"]) == {"antialiasing": 0})
	_feed(chosen, 20.0, 80.0, true, FULL, ["shadows"])
	var cuts: Dictionary = chosen.cuts(FULL, ["shadows"])
	ctx.check("auto quality: walking all the way down still keeps the picked shadow", not cuts.has("shadows") and cuts.has("decorative_lights") and cuts.has("render_scale"))
	for key in AutoQuality.INK_KEYS:
		ctx.check("auto quality: the ink option %s is never a step" % key, not AutoQuality.STEPS.has(key) and not cuts.has(key))


func _cap(ctx) -> void:
	var q := AutoQuality.new()
	_feed(q, 30.0, 30.0, false, FULL, [], 30)
	ctx.check("auto quality: a phone holding its 30 fps cap is not slow", q.level == 0)
	_feed(q, 22.0, 10.0, false, FULL, [], 30)
	ctx.check("auto quality: under a 30 cap, 22 fps (below 85%% of the cap) is slow", q.level >= 1)
	_feed(q, 30.0, 60.0, false, FULL, [], 30)
	ctx.check("auto quality: back at the cap long enough, it recovers", q.level == 0)


func _options_layer(ctx) -> void:
	var had := FileAccess.file_exists(Options.PATH)
	var text := FileAccess.get_file_as_string(Options.PATH) if had else ""
	var saved_override := Options.device_override
	if had: DirAccess.remove_absolute(ProjectSettings.globalize_path(Options.PATH))
	Options.force_device("desktop")
	Options.set_slow(false)
	var rev := Options.revision
	Options.set_auto_cuts({"shadows": false, "antialiasing": 0, "outline": false, "drawn_style": "off"})
	ctx.check("graphics options: the automatic cuts apply on top (shadow and MSAA off)", not Options.enabled("shadows") and int(Options.effective("antialiasing")) == 0 and Options.revision > rev)
	ctx.check("graphics options: the ink options are refused as cuts (outline on, drawn style lite)", Options.enabled("outline") and str(Options.effective("drawn_style")) == "lite" and not Options.auto_cuts().has("outline"))
	ctx.check("graphics options: the panel still shows the player's values, the base is unchanged", bool(Options.value("shadows")) and bool(Options.base_effective("shadows")))
	Options.set_value("shadows", true)
	ctx.check("graphics options: a value the player picks wins over an automatic cut", Options.enabled("shadows"))
	ctx.check("graphics options: the lag report lists the automatic cuts", Options.report().get("auto_cuts", {}).has("antialiasing"))
	Options.set_auto_cuts({})
	ctx.check("graphics options: clearing the cuts restores MSAA", int(Options.effective("antialiasing")) == 2)
	if FileAccess.file_exists(Options.PATH): DirAccess.remove_absolute(ProjectSettings.globalize_path(Options.PATH))
	if had:
		var f := FileAccess.open(Options.PATH, FileAccess.WRITE)
		f.store_string(text)
		f.close()
	Options.force_device(saved_override)
