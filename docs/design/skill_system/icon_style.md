# Build-system icons: style and system (50 skills + 61 runes)

UX/UI, 2026-12-01. Status: **proposal, waiting for Boss review of style samples.** Content source:
`phase1_skills.md`, `phase1_runes.md`. Image workflow: `docs/tech/codex_image_workflow.md`.

## 1. Style recommendation

**New ink-brush style, not the existing skill_tree set.**

The current icons (`art/ui/skills/128/*`, `art/ui/skill_tree/icons/*`) are glossy painted fantasy: gradients, bevelled
gold and steel, gem faceting, painted circular backdrops. They break the Boss's image rule (no realistic metal, no
engraving) and they sit badly on the chosen popup look A (dry ink strokes on paper, cream text). They also blur at 48 px:
the subject and the painted background are the same value.

New icons:
- **Glyph:** one bold subject, thick black sumi-ink outline (about 6% of the icon width at 256 px) with a dry-brush edge,
  flat cel colour (2-3 tones per area, no gradients, no gloss), rounded chunky shapes, cream paper behind it.
- **Frame, badges, tier marks:** drawn in code from the shapes below (0 KB, 0 Codex calls, exact and consistent), in the
  same ink + cream + one accent colour.
- The glyph is generated on chroma green #00FF00, keyed out, then clipped into the frame's paper field. The same glyph can
  also be shown without a frame (tooltips, combat banner).

If the Boss prefers to keep the old painted look, sections 2-4 still apply; only the glyph prompt changes.

## 2. Skill icons (50)

| Layer | Encodes | Rule |
|---|---|---|
| Frame shape | Damage set | `attack` (phys) = rounded square; `spell` (mag) = circle; two parts with both sets (`ebb_cut`, `anvil_toll`, `sundering_peal`, `snare_seal`) = squircle (between the two); no damage (support, movement, buffs) = hexagon point-up |
| Accent ring colour | Element | see 2b: neutral ink grey, fire orange-red, frost pale sky blue, storm yellow, blight acid yellow-green; no-damage (heal / support / movement) skills = pink. Two-part skills use the non-neutral element |
| Element pip (top-left) | Element, colour-blind safe | shape + colour: fire = triangle, frost = diamond, storm = bolt, blight = drop. Neutral = no pip |
| Weapon badge (bottom-right) | `requires` | `none` = no badge; `weapon` (adaptive) = sword + small bolt dot; `melee` = sword; `one_hand` = short sword + buckler; `two_hand` = long sword + long grip; `shield` = shield; `bow` = bow; `light` = dagger; `reach` = spear; `blunt` = hammer; `focus` = orb on a tome. Badges show only at 64 px and up (128/256); at 48 px the weapon goes in the tooltip. Badges are a shared set of 11 small drawings |
| Glyph | The skill's action | the delivery shown as a verb: leap+crater, fan of arrows, chained spark, drop of healing ink |
| Attribute gate (12 skills) | Not on the icon | shown as a text line in the tooltip and a lock state on the card; adding a 4th corner mark would crowd 48 px |

Delivery (single, area, line, dash ...) is told by the glyph, not the frame: 13 deliveries are too many shapes to learn.

## 2b. Colour scheme (Boss approved 2026-12-02)

Frame washes (code: `tools/ui/build_icon_brush_mock.py` `EL` / `CAT`) and glyph palettes (`tools/ui/icon_prompts.py`
`PALETTES`). The wash sits between the black ink rim and the cream field, so the rim carries the contrast on both
dark (#2E2824) and paper (#E2D6BA); the colour only has to differ from its neighbours. Muted ink-wash saturation; no
colour is closer than 180 (RGB distance) to the #00FF00 key. Purple is used only by Affliction, yellow mainly by storm
(Trigger moved to indigo, Tempo to silver), green only by blight (heal is pink, Ward is bronze).

| Group | Meaning | Frame wash | Glyph tones (prompt palette) |
|---|---|---|---|
| Element | neutral | ink grey `#6E665C` | stone grey `#928068`, light stone `#C4BCAE`, wood brown `#904F1F` |
| Element | fire | orange-red `#DE5626` (unchanged) | vermilion `#D03719`, ember `#EB6F1C`, ochre `#F4BE33` |
| Element | frost | pale sky blue `#78BCE6` | ice blue `#2B93D7`, pale sky `#97D1F3`, snow `#E4F1F6` |
| Element | storm | yellow `#E6BE2A` | storm yellow `#E6BE2A`, slate grey `#6E6A78`, pale yellow `#F6E08A` |
| Element | blight | acid yellow-green `#A4C230` | acid yellow-green `#A4C230`, dark moss `#5E7020`, pale lime `#D8E89A` |
| Skill | heal / support / no damage | pink `#E07A9E` | rose pink `#E07A9E`, pale pink `#F4BCD0`, cream `#F7E5BB` |
| Rune | Shape | teal `#28968C` (unchanged) | ink teal `#139085`, pale teal `#7FCCC0`, stone grey |
| Rune | Element | its element colour (Ember = fire, Frost = frost, Storm = storm, Blight = blight; Twin Hue / Bleach fall back to frost blue) | per element |
| Rune | Power | deep red `#B02A20` | deep red `#B02A20`, brick `#942712`, ochre `#E29C1B`, iron grey `#7C7470` |
| Rune | Tempo | silver-white `#BCC4CC` | silver `#BCC4CC`, slate `#7C8894`, cream |
| Rune | Affliction | purple `#8C50AA` | plum `#843F95`, pale plum `#BD8FC8`, vermilion (glyphs keep their effect's element colour, e.g. Kindle fire) |
| Rune | Ward | bronze `#B0783A` | bronze `#B0783A`, pale bronze `#DDB27A`, pine green `#2E844B` |
| Rune | Trigger | indigo `#5050B4` | indigo `#5050B4`, pale indigo `#A8A8DC`, vermilion spark `#D03719` (the shared trigger mark) |
| Rune | Legend | gold `#D6A034` + 8-point star (unchanged) | old gold `#CF9419`, pale gold `#F7D683`, seal red `#BF2C17` |

The Game Studio Icons tab shows this legend (values read from the frame code by `tools/ui/studio_icons.py`).

## 3. Rune icons (61)

| Layer | Encodes | Rule |
|---|---|---|
| Frame shape | Category | Shape = diamond, Element = circle, Power = square, Tempo = hexagon flat-top, Affliction = triangle, Ward = shield, Trigger = octagon, Legend = 8-point star with a gold rim |
| Accent ring colour | Category | see 2b: Shape teal, Element = its element colour, Power deep red, Tempo silver-white, Affliction purple, Ward bronze, Trigger indigo, Legend gold |
| Glyph | The effect | one sigil drawn with ink strokes: Fork = arrow splitting in a Y, Kindle = stroke catching flame, Spark on Crit = crit star throwing a spark |
| Tier | I / II / III | **one base image per rune + 3 shared overlays per frame shape**: I = one pip under the frame; II = two pips + two ink studs on the rim; III = three gold pips, gold studs and a gold crest on top. Count of pips carries the tier without colour |
| Legend | no tiers | star frame, gold rim, no pips |

Shapes are chosen so categories differ by outline alone (works in greyscale and for colour-blind players).
Overlays: 7 shapes x 3 tiers = 21 small PNGs, or drawn at runtime (recommended: drawn in `client/`, 0 KB).

## 4. Sizes and files

- Glyph master: 1024 px from Codex -> keyed -> 256 and 128 RGBA PNG.
- Final composed icon: 256 and 128 RGBA PNG (`<id>.png`), same names as the data ids.
- Proposed folders (after Boss approval only): `art/ui/build/skills/{128,256}/`, `art/ui/build/runes/{128,256}/`,
  manifest `art/ui/build/manifest.json` listing id -> glyph, frame kind, accent, badge. The frame/badge/tier is decided by
  data (`set`, `element`, `requires`, `category`), not hand-picked per icon.
- Must read at **48 px** (phone slot). Checks: downscale sheet at 48 px on dark ink and on look-A paper; the glyph must
  fill >= 65% of the paper field; no detail thinner than 2 px at 48 px (about 10 px at 256).

## 5. 48 px findings from the layout mock (`build/icon_samples/mock_layout_sheet_48_x3_view.png`)

The mock uses old icons as stand-in glyphs; it tests only the system.
- Frame outlines are clearly different at 48 px on both dark and paper backdrops (diamond / triangle / shield / octagon /
  hexagon / square / circle / star). Good.
- Element pip and weapon badge are readable as shapes; the bow badge reads; the sword badge's "2" for two-hand does **not**
  read at 48 px -> two-hand needs its own silhouette (big two-handed sword) instead of a digit.
- Tier pips: 1 vs 2 vs 3 reads; the rim studs of II/III read; the III crest reads.
- The glyph area is too small in the mock (badge + pip + ring eat about 30%). Final rule: ring 8% (not 10%), glyph 75% of
  the field, badge may overlap the ring.
- The old painted glyphs turn to mush at 48 px because the subject and its painted background have the same value; this is
  the main reason for flat ink glyphs on a plain paper field.

## 5b. Brush mock (Boss 2026-12-01: frames in the same brush direction)

`tools/ui/build_icon_brush_mock.py` draws everything in code (no Codex): frames as 3 clockwise dry-brush strokes
(uneven width, streaky dry tails, a brush-lift gap, wobble) over a cream paper field with grain; element / category colour
as an ink wash inside the rim; pips, badges and tier dots as brush dabs; tier III crest as a gold brush flick. Glyphs are
code-drawn placeholders, not final art. Output in `build/icon_samples/`: `brush_mock_sheet_128.png`,
`brush_mock_sheet_48.png` (dark + paper), `brush_mock_sheet_48_x3_view.png`, `brush_vs_clean_128.png`,
`brush_vs_clean_48_x3.png`.

At 48 px:
- Reads: all 8 rune frame outlines and the 4 skill frame outlines (on dark and on paper); the element wash colour; flat
  glyphs with a thick outline (heart, flame, star, ice drop, zig-zag bolt, Y fork, shield); tier pips 1/2/3 and the III
  gold crest; element pips.
- Does not read: the dry-brush texture itself (it becomes a slightly ragged edge, which is fine); weapon badges (sword
  is a scribble, bow only just); thin lines in glyphs (Tracer Shot arrow shaft, Ebb Cut, Crater Drop speed lines,
  Prism rays); tier II rim studs on paper are faint.
- Rules from this: glyph strokes >= 14 design px (>= 2.6 px at 48); one subject, no secondary speed lines; badges need
  a bigger, simpler silhouette (or show the weapon only at 64 px+ and in the tooltip).

## 5c. How images are generated now (2026-12-01)

The Codex CLI `image_gen` tool is not available on this machine (default provider is a router; the CLI says "The image
generation tool is unavailable in this session"). Images are made by calling the router's images endpoint directly:
`POST https://router-whiz.thairathaws.store/v1/images/generations`, header `Authorization: Bearer $ROUTER_API_KEY`
(Windows user env var; never print, log or commit it), body
`{"model": "cx/gpt-6-sol-image", "prompt": "...", "size": "1024x1024", "n": 1}`, PNG in `data[0].b64_json`
(returns 1254x1254 RGB). Text only: no reference image, so every prompt carries the full style text (section 6). One
image per call, raw results to `art_source/codex_review/build_icons/`, never into `art/` before Boss approval.
`tools/ui/build_icon_glyph_compare.py` keys the green (border-connected only, so green art inside an ink outline
survives), composites the glyph into the code-drawn brush frames and writes `build/icon_samples/codex_vs_code_128.png`
and `codex_vs_code_48_x3.png`.

First run (8 glyphs, 8 calls, 0 retries): generated glyphs read better than code glyphs at 48 px (bolder shapes,
cleaner ink, clear colour areas). Rules learnt: avoid key-like greens in the art (Mending Ink's drop is near #00FF00;
ask for "deep jade / teal green"); ask for "no motion streaks" (Tracer Shot kept pale-green streaks); keep the glyph
inside a circle of 70% of the canvas so triangle / diamond frames do not clip it (Kindle's flame base was clipped).

### Prompt template (round 2, `tools/ui/icon_prompts.py`)

`prompt = STYLE + PALETTE(theme) + SAFE + KEY + "Subject: " + subject + TAIL`, built from data in the script:
- **STYLE**: East-Asian sumi-ink brush, calm, bold, playful chunky shapes, one subject; black ink outline of even
  weight about 3% of the canvas width (~30 px at 1024) with a dry edge; flat muted ink-wash fills. Forbidden: neon,
  glow, bloom, gradients, glossy highlights, realistic metal, engraving, 3D render, photo, dark gothic, drop shadows,
  text, frames/plates.
- **PALETTE** per element / category (hex, max 3 tones + ink #1E1916 + cream #F0E4C8): neutral #8C8070 #C4BCAE
  #8A5A36; fire #C8442A #E27A34 #EBC25A; frost #4E9CCF #A9D2EA #E4F1F6; storm #7E58C8 #4C3C8E #EBCB4E; blight #7F9436
  #56602E #C9C27A; heal #2E7F70 #6AAE9C #F0E4C8 (deep jade, never bright green); runes: shape #2C8A82, power #B8402F,
  tempo #D99A30, affliction #83508F, ward #3F7F55, trigger #D7AE2E, legend #C7962F (+ 2 support tones each).
- **SAFE**: subject inside a centred circle of 62% of the canvas, wide empty margin, nothing cropped.
- **KEY**: flat #00FF00 only; no green near the key in the subject; no motion streaks, speed lines, sparkles,
  particles, dust, or cast shadows.
- **Auto-check** after keying (`check()`): % opaque pixels outside the 62% circle (<= 2), % near-key green pixels
  (<= 0.3), 90th-percentile RGB distance of the inner pixels from the allowed palette (<= 75). One retry on failure,
  results in `art_source/codex_review/build_icons/check_<round>.json`.
- **Code fit** (`build_icon_brush_mock.fit_glyph`): after keying, the glyph's bbox is fitted (binary search on scale)
  into the frame's inner safe polygon `shape(kind, SAFE_INSET=22)`, so no glyph can overflow any frame.

### Round 2 result (2026-12-01, 13 calls: 11 images + 2 HTTP 504 gateway timeouts)
| Glyph | Attempts | Outside 62% circle | Near-key | Palette p90 | Result |
|---|---|---|---|---|---|
| Mending Ink | 2 | 4.9 / 13.3 % | 0.00 | 9 | fail (slightly large) -> fitted in code |
| Crater Drop | 2 | 22.6 / 7.8 % | 0.15 | 18-25 | fail (slightly large) -> fitted in code |
| Tracer Shot | 1 | 0 | 0 | 24 | pass |
| Chain Spark | 2 | 7.0 / 0 | 0.13 | 16 | pass on retry |
| Ember Bolt | 1 | 0 | 0 | 17 | pass |
| Fork | 1 | 0 | 0 | 11 | pass |
| Kindle | 1 | 0 | 0 | 19 | pass |
| Spark on Crit | 1 | 0.9 | 0.07 | 14 | pass |
(Round 1 for comparison: 37-56% outside, palette p90 54-109, Mending Ink 33% near-key green.)

Improved: palette is on theme and muted (no neon, Mending Ink is deep jade), no streaks / particles, nothing clips any
frame, the set looks like one family. Worse: asking for a SMALL subject made the model draw small, thin, sparse
shapes (Chain Spark, Fork, Kindle, Spark on Crit are only 6-10% of the canvas), so after fitting they read weaker at
48 px than round 1. Next fix (not yet tried): ask for a LARGE, compact, blocky subject that fills the 62% circle
("its bounding box is 55-62% of the canvas; heavy, solid, filled shapes, few gaps") and let code fitting do the rest;
add a minimum-coverage check (>= 14% of the canvas opaque) so sparse glyphs retry.

### Round 3 result (2026-12-01, 10 calls: 8 images + 2 HTTP 504, counted and skipped)
Changes from round 2: the size rule is now `SIZE_R3` ("one LARGE, compact, blocky subject, bounding box 55-62% of the
canvas, heavy solid filled shapes, thick chunky parts, no thin stems or thin bolts"), subjects reworded chunkier
(`ICONS_R3`); STYLE / PALETTE / KEY unchanged. Frame safety is only done in code: `fit_glyph` fits each glyph to the
frame's inner edge (`SAFE_INSET = 22`, glyph_fill 0.86). Round-3 checks (`check(..., 'r3')`): near-key <= 0.3%,
palette p90 <= 75, no pixel touching the canvas edge, coverage >= 14% (retry once below). The 62% circle is reported
only.

| Glyph | Attempts | Coverage | Outside 62% (info) | Near-key | Palette p90 | Result |
|---|---|---|---|---|---|---|
| Mending Ink | 1 | 26.4% | 6.9% | 0.00 | 11 | pass |
| Crater Drop | 1 + 1x504 | 27.0% | 25.0% | 0.00 | 22 | pass |
| Tracer Shot | 1 | 23.8% | 10.2% | 0.01 | 16 | pass |
| Chain Spark | 1 | 21.4% | 22.0% | 0.00 | 15 | pass |
| Ember Bolt | 1 | 28.1% | 5.9% | 0.00 | 19 | pass |
| Fork | 1 + 1x504 | 18.2% | 8.7% | 0.05 | 7 | pass |
| Kindle | 1 | 33.2% | 18.5% | 0.14 | 21 | pass |
| Spark on Crit | 1 | 17.6% | 10.9% | 0.01 | 20 | pass |

Sheets: `build/icon_samples/round3_128.png`, `round3_48_x3.png` (round 1 / 2 / 3, dark + paper). Round 3 keeps round 2's
colour, mood and frame safety and gets back most of round 1's weight at 48 px. Round 3 is the prompt to use for the
full batch. Known weak spots: Crater Drop's broad blade reads as a shovel / gravestone; Kindle's flame is small in the
triangle frame (the triangle's inner area is the smallest: give triangle glyphs a wider, lower subject); Spark on Crit's
star is still a little thin. The router returns HTTP 504 on about 1 call in 5: budget ~25% extra calls.

### Phase 1 batch (Boss approved 2026-12-01): 36 icons
Scope = `phase1_plan.md` section 1 (16 skills + 20 runes), specs in `tools/ui/icon_specs_phase1.json` (id, name,
frame, element pip, weapon req, palette theme, subject text). Pipeline:
1. `ICON_MAX_CALLS=50 python -I tools/ui/icon_prompts.py gen p1` (one call per icon, one retry on a failed check;
   router 504s are counted and skipped; 401/402/403/429 stop the run). `rekey p1` re-keys and re-checks all raw images.
2. `python -I tools/ui/build_icon_phase1.py` composes frames + glyphs into `art_source/codex_review/build_icons/final/`
   (review only) and writes `build/icon_samples/phase1_36_128.png`, `phase1_36_48_x3.png`.

Four fixes over round 3:
- **Colour**: `PALETTES` raised one saturation step (HSV S x1.22 + 0.04, V x1.04, greys unchanged); STYLE now says
  "clear, warm, moderately saturated colours, never neon or fluorescent". Old values kept as `PALETTES_R3`. Palette check
  loosened to p90 <= 90 (`LIMITS_P1`).
- **Swords**: any subject with a sword gets `HINT_SWORD` (slim cross-guard sword, blade clearly narrower than the guard,
  pointed tip, round pommel).
- **Triangle (Affliction) frame**: `HINT_TRIANGLE` (wide, low subject, mass in the lower two thirds); the code safe area
  for the triangle uses inset 15 instead of 22 (diamond 18) via `SAFE_INSET_BY_KIND`.
- **Stars**: `HINT_STAR` (short, very broad, thick points).
- **Weapon badge**: drawn only in 128/256 outputs (`render(..., show_badge=False)` for 48 px). The weapon goes in the
  tooltip.
- **Tiers**: runes are saved as one base icon; tier I/II/III is a shared transparent overlay
  (`final/tiers/<frame>_t<N>_<px>.png`, `build_icon_brush_mock.tier_overlay`), drawn on top at runtime.
- **Key fix**: enclosed pockets of exact key green (background seen through a gap in the art, e.g. inside a slash arc)
  are now removed too (area >= 0.05% of the canvas).

Result 2026-12-01: 43 router calls (42 images + 1 HTTP 504), all 36 icons pass the checks. 7 icons used their retry
(ebb_cut, wide_reap, heavy_draw, taunting_gong, pierce, aftershock) or the 504 slot (holding_stance) because the old key
left enclosed key-green pockets; after the key fix (`rekey p1`) both attempts of every one pass, the latest is used.
Weapon badges added for `two_hand` (long sword + long grip) and `shield` (brown shield); `light`/`reach`/`blunt`/`focus`
badges are still to draw (Phase 2 weapons).

Redraws (Boss, 2026-12-01; 7 calls, all pass): Wide Reap (broad sword mid-swing), Mountain Fall (sword dominant, small
boulder), Riposte (crossed blades + return arrow, distinct from Clean Stroke), Brush Shield (spiral ink-splash emblem),
Ink Veil (round bubble shield with heart; 2nd try, the dome still read as a hood), Frostbite (claw marks in ice). Logs:
`check_p1b.json`, `check_p1c.json`; `build_icon_phase1.py` lets later rounds override single icons.

### Game Studio
`python -I tools/ui/studio_icons.py` copies the 48/128 icons and tier overlays into `tools/game_studio/img/icons/`
(8-bit palette PNG, about 5x smaller, visually identical), `extract.py` links each skill/rune row (`icon`: files +
frame, or `missing` + frame for a placeholder), the Skills/Runes tables show the icon (48 in the list, 128 in the
detail) and the Icons tab is a gallery (dark/paper, 48/128, tier I/II/III). Every icon is labelled
"review / ยังไม่อนุมัติเข้าเกม".

### Full set (Boss, 2026-12-01): remaining 75 (34 skills + 41 runes incl. 6 Legend)
Specs: `tools/ui/icon_specs_full.json` (ids checked against `phase1_skills.md` / `phase1_runes.md`: 50 + 61, no gaps).
Run: `ICON_SPECS=full ICON_MAX_CALLS=95 python -I tools/ui/icon_prompts.py gen full`, then
`python -I tools/ui/build_icon_phase1.py all` (all 111, sheets `build/icon_samples/full_111_128.png`,
`full_111_48_x3.png`), `python -I tools/ui/studio_icons.py`, `python tools/game_studio/extract.py`.
Result: 83 calls (77 images + 6 HTTP 504), all 75 pass (2 used their retry: rising_stroke, quill_rain).
Legend runes use the gold star frame and no tier overlay. New themes: `element` (Bleach), `prism` (Twin Hue, Prism),
`legend_blight` (Spreading Rot). Phase 2 weapon badges drawn in code: light (dagger), reach (spear), blunt (hammer),
focus (orb on a tome); one_hand is a short sword + buckler.

### Colour scheme redraw (Boss 2026-12-02)
Frames re-rendered in code with section 2b colours (0 calls). Glyphs redrawn (`gen recolor`, `check_recolor.json`,
34 calls: 32 images + 2 HTTP 504, all 32 pass; `build_icon_phase1.py` applies `check_recolor*.json` on top):
- storm violet -> yellow/slate: chain_spark, thunder_seal, storm_ink, sundering_peal, anvil_toll, spark_mine, static, prism
- heal jade -> pink: mending_ink, ink_veil, lantern_ground, binding_thread, brushwind_leap
- blight olive -> acid yellow-green: blight_ink, rot_bloom, withering_word (also polish: now a dripping curse eye)
- trigger yellow -> indigo: on_crit, on_consume (now a crescent mouth swallowing a drop), on_affliction (now three
  drops, distinct from on_consume), on_evade, on_kill, on_hurt, on_ally_cast
- tempo amber -> silver/slate: echo (crescent + paler echo copy), twin_charge (two stacked orbs), relay (baton)
- polish: drawn_line, deep_cut (V wound), heavy_hand (kettlebell), jolt, stroke_flurry (sword in a ring of tick
  slashes), endless_echo (infinity loop, distinct from Echo)
Not redrawn (budget): Tempo glyphs still amber (gathered_breath, opening_stroke, delayed_seal) and Ward glyphs still
pine green (ink_leech, brush_shield, provoke, shared_ink, clear_water, keep_away) inside the new silver / bronze
frames; spreading_rot keeps its olive drops; venom keeps an olive flask. They read, but are off-scheme (~10 calls).
Fixed 2026-12-02 (`gen recolor2`, `check_recolor2.json`, 13 calls, all pass first try): Tempo -> silver/slate
(gathered_breath, opening_stroke, delayed_seal), Ward -> bronze (ink_leech, brush_shield, provoke, shared_ink,
clear_water, keep_away; Ward glyph palette's pine green replaced by dark bronze `#6E4A26`), blight details -> acid
yellow-green (spreading_rot, venom), plus jolt (purple impact star) and rallying_cry (cream horn, pink band).

## 6. Glyph prompt template (Codex)

Skill:
> Game skill icon illustration, one centred subject filling about 75 percent of a square 1024x1024 canvas. Style:
> hand-drawn cartoon ink illustration, very thick black sumi-ink outlines with a slight dry-brush texture on the edges,
> flat cel colours (two or three flat tones per area, no gradients, no glossy highlights, no realistic metal, no engraving,
> not dark or gothic), rounded chunky shapes. Bold simple silhouette that still reads when shrunk to 48 pixels. No frame,
> no border, no circle or plate behind the subject, no text, no letters, no ground shadow. Background: flat solid pure
> chroma green #00FF00 filling the whole canvas edge to edge, nothing else on it. Subject: `<subject + 2-3 colours>`. Use
> the image generation tool, not code. Save the image as `<name>.png` in the current folder and reply with the file path
> only.

Rune: same, but "Game rune emblem glyph ... a bold simple sigil painted with very thick black dry-brush sumi-ink strokes,
filled with flat cel colour (one accent colour plus cream ...)". After the first approved sample, pass it with `-i` as a
style reference for every later call.

## 7. Open

- Samples not generated yet: Codex image generation is not available on this machine (see the PO report, 2026-12-01).
- Boss decisions: style (new ink vs old painted), frame by set vs by delivery, code-drawn frames vs painted frames.
