# Drawn battle look (ink-and-wash), tech-artist 2026-11-13

Boss 2026-11-13: the battles should feel like watching a cartoon. Boss played the three prototypes on a phone and
picked **ink_c, now the default** (materials + screen pass).

## "On" removed (Boss 2026-11-30)

The full-screen ink pass (`ink_screen.gdshader`, the "On" / ink_c / ink_b looks) still flickered on staging
431ac94858d9 after the soft-band fix (commit 7d60f6cf, see the flicker section below). Boss: "remove that line system;
Lite already has lines". The pass is gone: no screen quad is built, the shader file is deleted, `drawn_style` takes only
`lite` / `off`, and **Lite (stage ink materials + model ink outlines/hulls) is the default on every device**. The panel
shows Drawn style **On** (= lite) / **Off**. A saved `on` (or `ink_a/b/c`) loads as `lite` (graphics.cfg preset
version 5; a player who had picked On keeps a picked Lite, so a phone keeps the hero hulls they asked for); URL /
command line `?style=on|ink_c|ink_b` also mean lite. Phone auto default and the slow-device cut (no hero hulls) are
unchanged. The tables below about On / ink_b / ink_c are history.

## Switch (history: before 2026-11-30)

| Where | How |
|---|---|
| Player | Settings > Graphics > "Drawn style": On / Lite / Off (`drawn_style` in `client/graphics_options.gd`, default on) |
| On | materials + full-screen ink pass; the pass runs only at render scale 0.5 and turns itself off for the session when the battle runs under 27 fps for 2x2 s (after a 3 s warm-up). The materials stay. |
| Lite | materials only (prototype ink_a) |
| Off | the old look |
| Debug | web `?style=on|lite|off|ink_b` (ink_a = lite, ink_c = on), native `-- --style=...`; an override keeps the pass at any scale |

Code: `client/draw_style/draw_style.gd` (one call at the end of `StageView._ready`), shaders in the same folder.
Test: `tests/test_draw_style.gd`. HP bars are made alpha-blended (alpha 1, same look) so they draw after the pass.

| Option | What it does |
|---|---|
| ink_a (material) | Stage scenery gets `ink_world.gdshader`: 3 flat light bands, hatching on faces turned from the sun, watercolour wash + paper grain, muted warm colour; inverted-hull brush outlines (`ink_outline_brush.gdshader`, 1.5-4.5 px, width wobbles) on closed props; monsters' ink outline becomes the brush line. |
| ink_b (screen) | One full-screen pass (`ink_screen.gdshader`) on a quad in front of the camera, drawn first among transparent objects (VFX, bars, numbers stay clean): depth silhouette + crease lines, posterized value bands, hatching in dark areas (world-anchored), paper grain/wash, desaturation + warmth. Uses the depth and screen textures (both available in Compatibility). |
| ink_c (both) | ink_a + ink_b's pass at reduced strength. Tuned for the default: soft centred wash (4-6 m pools, +-10%), grain +-5%, saturation 0.9 in the material and 0.95 in the environment, no screen wash. |

Limits found: in Compatibility a shadowed sun is drawn in an additive pass, so a material's `light()` cannot darken
(hatch) inside cast shadows; only the screen pass can. The screen pass reads the screen and depth copies that
Godot makes after the opaque pass; on ANGLE/WebGL2 that copy is the main cost (render CPU 2 -> 6-22 ms at scale 1.0).

## Tools

- `tools/shots/draw_style_shots.gd`: windowed native run, PNGs + frame time per style/view, `--audit` lists every
  drawn material. Output `build/draw_style/<style>/`.
- `client/draw_style/draw_style_bench.gd/.tscn`: the same run in the web export. For a bench build the main
  scene is pointed at the bench scene only for the export (release web templates ignore `--script` and scene
  arguments), then `project.godot` is restored. Page and runner: `build/draw_style/web/bench.html`,
  `build/draw_style/run_web_bench.sh` (Chrome, `--disable-gpu-vsync --disable-frame-rate-limit`).

## Measured 2026-11-13 (Chrome 157 WebGL2/ANGLE D3D11, RTX 3070 Ti, 1296x800, vsync off, MSAA 2x, frozen fight)

Mean frame ms, goblin_base_gate overview / close, mummy_arena_a overview / close. Run-to-run noise is about 3 ms.

| Render scale | default | ink_a | ink_b | ink_c |
|---|---|---|---|---|
| 0.5 (shipped default) | 14.9 / 12.4 / 12.9 / 12.1 | 14.7 / 13.7 / 12.1 / 11.6 | 16.4 / 14.2 / 13.3 / 13.1 | 17.4 / 15.4 / 12.9 / 12.7 |
| 1.0 | 22.7-26.0 / 15.7-18.7 / 12.3 / 9.7 | 27.0 / 18.7 / 11.2 / 8.9 | 31.9-38.4 / 21.4-24.1 / 23.7-28.7 / 21.0-22.8 | 32.2-45.6 / 22.3-32.4 / 15.3-24.1 / 13.0-20.3 |

Mobile not measured. The screen pass is per pixel, so phones pay for it in proportion to the pixels drawn.

## Live battle, phone landscape size (2026-11-13)

Same PC and Chrome, window 860x470 (canvas ~844x390), render scale 0.5, MSAA 2x, the real wave journey with the
3-card squad and class VFX (alive in 55-75% of frames, up to 4 at once), 30 s per run, 2 runs:

| Drawn style | fps run 1 / run 2 | p95 ms | frames over 50 ms |
|---|---|---|---|
| off | 29.1 / 29.8 | 58.6 / 53.0 | 84 / 60 |
| lite | (invalid: window hidden) / 31.4 | 52.0 | 52 |
| on | 30.1 / 31.1 | 57.0 / 57.4 | 70 / 80 |

At this size the battle is bound by something other than the drawn style (all three within run noise). No phone
was measured: the slow guard is the safety net there.

## Watercolour repaint (2026-11-13, Codex set, PO-approved for Boss)

Raw images: `art_source/codex_review/repaint/` (review only, gitignored). Shipped at 512 px (sky 1024x512), VRAM
compressed (s3tc + etc2), all in the `stages` battle pack:

| Texture | Use | How |
|---|---|---|
| `art/maps/goblin_base/painted/dirt.png`, `grass.png` | goblin camp ground | `ink_world` overlay in world XZ (grass where the art is green); tint 0.15, saturation 0.4: muted warm grey-brown |
| `art/maps/goblin_base/painted/relic_colour_ink.png` | goblin kit atlas | recoloured from the palette sheet in Blender (`tools/blender/recolour_atlas_from_palette.py`); swapped in only under the drawn style |
| `art/maps/mummy_tomb/painted/floor_tile.png`, `sand.png` | mummy floors | warm greyscale, baked into the floor/sand UVs of new `*_painted.glb` copies (`tools/blender/bake_mummy_floor_tile.py`, originals untouched); 1 painted slab per modelled 2 m slab |
| `art/environment/draw_style/paper_grain.png` | every stage material | replaces the procedural grain in `ink_world` |
| `art/environment/draw_style/sky_backdrop.png` | panorama sky | replaces the procedural sky (not under a night mood) |

Settings per stage: `data/ui/draw_style.json`. Under the drawn style the mummy maps' collider floor box (seen
through the slab gaps; its grey-green ink wash read as green grout) is drawn dark warm brown. Debug A/B: web
`?painted=0` / native `-- --painted=0` skips the painted set.

## Flicker with Drawn style On (2026-11-30, tech-artist)

Boss: the screen flickers on every hit with Drawn style "On"; "Lite"/"Off" do not.

**Cause.** The screen pass posterises brightness into value bands with a HARD step per pixel (`floor(value * bands + 0.5)`).
The painted ground, walls and paper grain sit on band edges everywhere, so any tiny frame-to-frame change of a pixel
(the camera's auto-framing glide and hit shake moving the texture by a sub-pixel, the fire lights' flicker) flipped it
a whole band (1/3 of the value range x band_mix). During a fight the camera moves nearly every frame (hits trigger
shake and re-framing), so the whole ground sparkled. Not the lines, hatching or grain (each set to 0: no change), not
VFX ordering (VFX hidden: no change), not NaN.

Evidence (native Godot, `--rendering-driver opengl3_angle` = ANGLE/D3D11 like Chrome on Windows, orc_waves boss wave,
1280x720, scale 0.5, `client/perf/fight_bench.tscn -- --flicker`):
- camera locked, fight running: on 1 pop frame / 600 vs lite 36: the pass itself is still when the view is still;
- fight frozen, camera only shaking: on 2 vs lite 1;
- `band_mix=0` (no bands) in the live fight: 340 -> 46 pop frames: the bands are the source.

**Fix** (`client/draw_style/ink_screen.gdshader`): the band is picked from a 3 px neighbourhood (4 taps of the screen
copy, `band_blur_px`) with a soft step (`band_soft` 0.15 band units each side of the edge); the pixel's own texture
detail stays (colour is scaled by band / neighbourhood value). Same bands, band_mix, lines, hatching and grain; the
look keeps its contrast (luma std 38.6 -> 38.8 of 255 on the same frame, mean abs pixel difference 3.6/255).
Also: the depth is clamped to >= 0 and the output colour to [0, 4] (no NaN/inf single-frame pops). Cost: 4 more
screen taps per pixel, no fps change measured (live on 34-38 -> 38-40 fps on the same PC).

**Meter.** `fight_bench.tscn -- --flicker [--frames=600]`: per frame, a 240 px wide nearest-shrunk luma copy;
a pixel "pops" when it differs from both neighbour frames by > 0.10 while they agree (< 0.04); a pop frame has > 1%
of the pixels popping. Prints `FLICKER pop_frames=.. pop_px_mean=.. mean_luma_delta=..`. Switches: `--freeze`
(fight stopped, hit shake every 20 frames), `--pan=<m/frame>` (frozen fight, the camera glides sideways: the same
every run), `--noshake`, `--lockcam`, `--novfx`, `--steadylights`, `--ink=uniform:value,...`, `--shots=<dir>` (3-frame
PNG strips of pop frames), `--lookab=<dir> --look0=.. --look1=..` (the same frozen frame with different uniforms).
Web: `play.html?bench=fight&flicker&style=on&...` (same switches).

| ANGLE/D3D11 native, orc_waves | old on | new on | lite |
|---|---|---|---|
| live fight, pop frames / 600 (3 runs) | 212 / 287 / 382 | 172 / 113 / 83 | 205 / 78 / 46 |
| live fight, mean popping pixels | 0.94-1.34% | 0.62-0.88% | 0.59-0.91% |
| pan 0.15 m/frame, pop frames / 240 | 238 | 74 | 46 |
| pan 0.15, mean popping pixels | 2.11% | 1.00% | 0.98% |

Chrome 158 (WebGL2, ANGLE D3D11, RTX 3070 Ti, 1280x720): before (old build) on 349 pop frames / 600, lite 268;
after on 185 / 194, lite 142 / 174; pan 0.15 old-uniforms 238 / 240 (2.47%) vs new 134 (1.06%). Live fight
fps on 33-34 / lite 32-36 (same as before). Strips: `build/flicker/strip_compare_pan.png` (red = one-frame pops),
`build/flicker/strip_{before_on,after_on,lite}/`; still look A/B: `build/flicker/look_compare.png`.
Not measured: a real phone (no device here); a phone at scale 0.5 has fewer pixels per texel, so the old hard bands
flickered at least as much there.
