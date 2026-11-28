extends RefCounted
## Web flicker regression (tech-artist 2026-11-28, Boss "the screen flickers in fights"): the HUD's full-screen flash
## (client/hud.gd flash, fed by effects.gd "flash" layers and stage events) used to jump to its full alpha in ONE
## frame on every blow. With the impact frame / boss blows / combos firing it close together, the browser showed
## one-frame brightness pops (Chrome WebGL2 capture: luminance 0.17 -> 0.23 -> 0.18 on a single frame). The flash
## now rises over a few frames, is capped, and a flash within FLASH_GAP of the last is dropped.

const Hud := preload("res://client/hud.gd")


func run(ctx) -> void:
	var hud: CanvasLayer = Hud.new()
	hud.compact_override = 0
	ctx.root.add_child(hud)
	await ctx.process_frame
	hud.set_process(false)  # (the test steps it by hand)
	var step := 1.0 / 60.0
	hud._flash.color.a = 0.0
	hud._flash_clock = 99.0
	hud.flash(Color(1, 0.97, 0.9, 0.5), 0.08)
	var alphas: Array = []
	for i in 12:
		hud._process(step)
		alphas.append(hud._flash.color.a)
	var first_jump: float = alphas[0]
	var biggest := first_jump
	for i in range(1, alphas.size()):
		biggest = maxf(biggest, absf(alphas[i] - alphas[i - 1]))
	var peak: float = alphas.max()
	ctx.check("screen flash never jumps more than 0.1 alpha in one 60 fps frame (%s)" % [alphas], biggest <= 0.1)
	ctx.check("screen flash still shows (peak %.2f) and is capped at FLASH_MAX" % peak, peak > 0.15 and peak <= Hud.FLASH_MAX + 0.001)
	# a second blow right away does not restart / pump the flash
	hud.flash(Color(1, 1, 1, 0.5), 0.08)
	ctx.check("a flash within FLASH_GAP does not restart the ramp", hud._flash_peak == 0.0)
	for i in 120: hud._process(step)
	ctx.check("the flash fades out", hud._flash.color.a < 0.001)
	hud.queue_free()
