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
| Accent ring colour | Element | neutral = warm grey, fire = orange-red, frost = sky blue, storm = violet, blight = olive green. Two-part skills use the non-neutral element |
| Element pip (top-left) | Element, colour-blind safe | shape + colour: fire = triangle, frost = diamond, storm = bolt, blight = drop. Neutral = no pip |
| Weapon badge (bottom-right) | `requires` | `none` = no badge; `weapon` (adaptive) = sword + small bolt dot; `melee` = sword; `one_hand` = sword + "1"; `two_hand` = sword + "2"; `shield` = shield; `bow` = bow; `light` = dagger; `reach` = spear; `blunt` = hammer; `focus` = staff. Badges are a shared set of 11 small drawings |
| Glyph | The skill's action | the delivery shown as a verb: leap+crater, fan of arrows, chained spark, drop of healing ink |
| Attribute gate (12 skills) | Not on the icon | shown as a text line in the tooltip and a lock state on the card; adding a 4th corner mark would crowd 48 px |

Delivery (single, area, line, dash ...) is told by the glyph, not the frame: 13 deliveries are too many shapes to learn.

## 3. Rune icons (61)

| Layer | Encodes | Rule |
|---|---|---|
| Frame shape | Category | Shape = diamond, Element = circle, Power = square, Tempo = hexagon flat-top, Affliction = triangle, Ward = shield, Trigger = octagon, Legend = 8-point star with a gold rim |
| Accent ring colour | Category | Shape teal, Element blue, Power red, Tempo amber, Affliction purple, Ward green, Trigger yellow, Legend gold. Element runes may swap to their element colour (Ember Ink = fire orange) since the glyph already says it |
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
