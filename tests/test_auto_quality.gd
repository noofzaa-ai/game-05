extends RefCounted
## Automatic graphics step-down (client/auto_quality.gd, Boss 2026-12-12): fake frame times and battery states.
## - battery steps straight to "no shadow + no MSAA", plugging back in recovers only after a long fast stretch;
## - sustained low fps steps down one cut at a time (shadow -> MSAA -> decorative lights -> render scale), a short dip
##   or a loading hitch does not; recovery needs RECOVER_SECONDS fast windows (hysteresis), a relapse doubles it;
## - a step that would change nothing (already off, or the player picked it) is skipped; the ink options are never cut,
##   not by the decision logic and not by graphics_options.gd set_auto_cuts;
## - a frame cap scales the bars (a phone at its 30 fps cap is not "slow"), and so does a browser-held 30 fps plateau;
## - an edge device that relapses MAX_RELAPSES times stays at the level it fell back to.
## (Slow stretches use 25 fps: an exactly even 30 fps is a browser cap, see _browser_cap.)
## The player's user://graphics.cfg is put back afterwards.

const AutoQuality := preload("res://client/auto_quality.gd")
const Options := preload("res://client/graphics_options.gd")

const FULL := {"shadows": true, "antialiasing": 2, "decorative_lights": true, "render_scale": 0.75}


func run(ctx) -> void:
	_battery(ctx)
	_low_fps(ctx)
	_skips(ctx)
	_cap(ctx)
	_edge_device(ctx)
	_browser_cap(ctx)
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
	_feed(q, 25.0, 2.5)
	ctx.check("auto quality: a 2.5 s dip below 40 fps does not step down", q.level == 0)
	_feed(q, 60.0, 2.0)
	_feed(q, 25.0, float(AutoQuality.LOW_SECONDS) + 1.0)
	ctx.check("auto quality: %d s below the bar steps down one level: the sun shadow first" % AutoQuality.LOW_SECONDS, q.level == 1 and q.cuts(FULL, []) == {"shadows": false} and q.reason == "low_fps")
	_feed(q, 25.0, 2.0)
	ctx.check("auto quality: after a step it settles before judging again", q.level == 1)
	_feed(q, 25.0, 60.0)
	ctx.check("auto quality: still slow, it walks down to the last step (MSAA, lights, render scale one lower)", q.level == 4 and q.cuts(FULL, []) == {"shadows": false, "antialiasing": 0, "decorative_lights": false, "render_scale": 0.5})
	var hitch := AutoQuality.new()
	for i in 20: hitch.frame(2.5, false, FULL, [])  # (loading frames / a hidden tab)
	_feed(hitch, 60.0, 3.0)
	ctx.check("auto quality: frames over 1 s (loading, a hidden tab) never count as slow", hitch.level == 0)
	# Relapse: recover, drop again soon after -> the next recovery waits twice as long.
	var r := AutoQuality.new()
	_feed(r, 25.0, 6.0)
	_feed(r, 60.0, float(AutoQuality.SETTLE_SECONDS + AutoQuality.RECOVER_SECONDS) + 1.0)
	var recovered := r.level == 0
	_feed(r, 25.0, float(AutoQuality.SETTLE_SECONDS + AutoQuality.LOW_SECONDS) + 0.5)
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
	_feed(q, 25.0, 6.0, false, phone)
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


## QA 2026-12-12: a device at 35 fps on L0-1 and 60 fps from L2 flipped L1 <-> L2 every ~170 s forever.
func _edge_device(ctx) -> void:
	var q := AutoQuality.new()
	for second in 900:
		var fps := 35.0 if q.level < 2 else 60.0
		for i in int(fps):
			q.frame(1.0 / fps, false, FULL, [])
	ctx.check("auto quality: an edge device stops flip-flopping after %d relapses (%d changes in 15 min, level %d)" % [AutoQuality.MAX_RELAPSES, q.changes, q.level],
		q.level == 2 and q.relapses == AutoQuality.MAX_RELAPSES and q.locked_level == 2 and q.changes <= 2 + 2 * AutoQuality.MAX_RELAPSES)
	var changes := q.changes
	_feed(q, 60.0, 600.0)
	ctx.check("auto quality: ... and stays at the level it fell back to for the session", q.level == 2 and q.changes == changes)
	ctx.check("auto quality: the report names the relapses and the lock", q.report().get("relapses") == AutoQuality.MAX_RELAPSES and q.report().get("locked_level") == 2)
	# The lock does not hold a plugged-in device above its battery floor: battery is still a floor, not a lock.
	var b := AutoQuality.new()
	b.frame(1.0 / 60.0, true, FULL, [])
	_feed(b, 60.0, 30.0, false)
	ctx.check("auto quality: a single recovery is not a relapse (no lock)", b.locked_level == 0 and b.relapses == 0)


## QA 2026-12-12: Chrome Energy Saver / Safari Low Power Mode hold rAF at 30 fps with no frame_cap set: cutting
## quality cannot raise that, so a steady ~33.3 ms plateau is judged with cap-30 bars.
func _browser_cap(ctx) -> void:
	var q := AutoQuality.new()
	_feed(q, 30.0, 300.0)
	ctx.check("auto quality: a browser-held 30 fps plateau (no frame cap) cuts nothing (level %d)" % q.level, q.level == 0 and not q.lowered_once and q.browser_cap)
	var jitter := AutoQuality.new()
	for second in 30:
		for i in 15:
			jitter.frame(0.020, false, FULL, [])  # (a really slow device: uneven 20 / 47 ms frames, ~30 fps on average)
			jitter.frame(0.0466, false, FULL, [])
	ctx.check("auto quality: an uneven ~30 fps (a slow GPU, not a cap) still steps down", jitter.level >= 1 and not jitter.browser_cap)
	var slow := AutoQuality.new()
	_feed(slow, 30.0, 5.0)
	_feed(slow, 22.0, 10.0)
	ctx.check("auto quality: under the browser's 30 fps, 22 fps is still slow", slow.level >= 1)
	var phone := AutoQuality.new()
	_feed(phone, 29.5, 300.0, false, FULL, [], 30)
	ctx.check("auto quality: a frame-capped phone at 29.5 fps stays at full quality", phone.level == 0)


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
	var Panel := preload("res://client/graphics_panel.gd")
	ctx.check("settings panel: a row marks the player's value, not the automatic cut (shadows On, MSAA 2x)", Panel.marked_value("shadows") == true and Panel.marked_value("antialiasing") == 2)
	Options.set_value("shadows", true)
	ctx.check("graphics options: a value the player picks wins over an automatic cut", Options.enabled("shadows"))
	ctx.check("graphics options: the lag report lists the automatic cuts", Options.report().get("auto_cuts", {}).has("antialiasing"))
	Options.set_auto_cuts({})
	ctx.check("graphics options: clearing the cuts restores MSAA", int(Options.effective("antialiasing")) == 2)
	var runtime: Node = Engine.get_main_loop().root.get_node_or_null("Graphics")
	var section: Dictionary = Options.report().get("auto_quality", {})
	ctx.check("graphics options: the lag report carries the auto quality level, reason, change count and relapses",
		runtime != null and section.has("level") and section.has("reason") and section.has("changes") and section.has("relapses") and section.has("browser_cap") and section.has("enabled"))
	if runtime != null:
		runtime._show_toast()
		var toast: Label = runtime._toast
		ctx.check("the auto quality notice is centred (anchored at the middle, grows both ways)",
			toast.grow_horizontal == Control.GROW_DIRECTION_BOTH and is_equal_approx(toast.anchor_left, 0.5) and is_equal_approx(toast.anchor_right, 0.5))
		runtime._toast_left = 0.0
		toast.get_parent().visible = false
	if FileAccess.file_exists(Options.PATH): DirAccess.remove_absolute(ProjectSettings.globalize_path(Options.PATH))
	if had:
		var f := FileAccess.open(Options.PATH, FileAccess.WRITE)
		f.store_string(text)
		f.close()
	Options.force_device(saved_override)
