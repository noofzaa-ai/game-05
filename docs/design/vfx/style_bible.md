# zorx VFX style bible: ink first (vfx-artist, 2026-12-05)

Status: PROTOTYPE direction for Boss review (Boss 2026-12-05: see prototypes before full production). Problems it
answers: `docs/design/vfx/audit.md`. Data: `data/vfx/ink_recipes.json`. Code: `client/vfx/ink_recipe.gd` (composer),
`client/vfx/ink_brush.gdshader` (the one brush shader), `client/effects.gd` (draws it, pooled), `client/vfx/vfx_preview.gd`
(preview viewport). Textures: `art/vfx/ink/ink_atlas.png`, `art/vfx/ink/glyphs.png` (made by `tools/vfx/make_ink_textures.py`).

## 1. The rule in one line

**Every effect is a brush stroke on paper: a coloured wash inside a dark pen rim that grows, lands, holds and dries.**
Glow is an accent on the loaded tip of a stroke, never the effect itself. No additive light layers in the new language.

## 2. Ink rules

1. **Pen rim on everything.** Each brush thresholds a density map and draws the threshold band as a dark rim in the
   shape's own hue (mixed toward the stage ink `#1A1612`). This is what keeps an effect readable on light paper, green
   grass and the dark orc camp alike, without glow.
2. **Wash, not light.** Inside the rim: the element colour, pooled unevenly by the paper grain (atlas R). Blend mode mix.
3. **Grow, don't pop.** Splashes spread from the centre out, rings draw on round the circle, cuts draw across, pillars
   rise. A shape appears by lowering its threshold, so it has a brush-shaped leading edge.
4. **Dry, don't fade.** Effects end by an ink-dry dissolve: the threshold rises past the thin parts first, broken by
   paper grain. Never a uniform alpha fade.
5. **Flowing ink for anything held** (zones, sigils): 2-phase flow of the grain so the wash moves instead of sitting.
6. **The hot accent** (element light tone) lives only in the first third of an impact, on the densest part of the stroke.

## 3. Element palette (Boss-approved build-system colours, icon_style.md 2b)

| element | main (brush) | light (accent) | dark (pen hue) | used by |
|---|---|---|---|---|
| neutral | `#6E665C` ink grey | `#ECE2CC` | `#2A241E` | physical / basic hits, plain attacks |
| fire | `#DE5626` | `#F4BE33` | `#5A1A08` | Ember Ink, burn |
| frost | `#78BCE6` | `#E4F1F6` | `#123A5A` | Frost Ink, chill, freeze, sleep |
| storm | `#E6BE2A` | `#F6E08A` | `#3A3446` | Storm Ink, shock, stun, haste |
| blight | `#A4C230` | `#D8E89A` | `#2E3A0E` | Blight Ink, poison, the Elder Grove family |
| heal | `#E07A9E` | `#F7E5BB` | `#5A1E34` | heal / shield / support skills, mend |

Rune-category accents keep their icon colours where an effect needs them: Trigger indigo `#5050B4` (the trigger seal),
Affliction purple `#8C50AA` (hex), Ward bronze `#B0783A` (guard), Legend gold `#D6A034` (mark, legendary loot only).
**Gold means legendary**: basic hits no longer use gold. Rarity colours of loot come from the item rarity (ctx colour).

## 4. Shape grammar

Eight brushes (one shader, `brush` uniform), each a density map from the shared 256 px atlases:

| brush | reads as | billboard | used for |
|---|---|---|---|
| splash | an ink splat spreading out, droplets last | camera / ground | hit marks, impacts, ground stains |
| enso | a brush circle drawn on round the ring, expanding | ground / camera | shock rings, AoE edges, trigger seal |
| sigil | enso rim drawn on + 8 seal ticks + a wash creeping to the rim at release | ground | every telegraph (boss, skill zones) |
| wash | flowing held pool with dashed inner ring | ground | lingering zones (Lingering Ink, Cinder Field) |
| glyph | a status glyph popping in with overshoot | camera | state markers |
| comet | loaded brush head + dry bristle tail | own axis | projectiles in flight |
| pillar | a vertical stroke rising from the ground | y | loot beams, pillars |
| cut | a straight slash drawn across | camera | hit marks, Pierce |

Plus the existing pooled layer types: trail (swing arcs), burst (ink chunks/streaks/motes, one mesh up to 32 quads),
shake, punch. Base shapes (recipes of these) today: slash, projectile, area, ground_zone, buff_aura, trigger_flash,
boss_slam, loot_drop. Planned to reach ~14: beam/line, cone, nova, leap/dash, shield/dome, summon, tether.

**Readability from the steep camera:** ground shapes carry the "where", camera-facing marks carry the "what hit".
Ground marks are flat on the floor (lifted 5 cm), so their size reads correctly from any zoom; camera marks are pulled
0.8 m toward the camera so bodies never hide them. One strong silhouette per beat; never more than one ring at once
per effect (Aftershock's ring is later, not concurrent).

## 5. The 5 beats and the hierarchy

anticipation -> telegraph -> impact (short hold) -> payload -> fade. Times live in the shape (`beats`, seconds at weight
basic). Each tier scales size, pen weight, camera and impact hold:

| weight | size | pen | shake | zoom punch | impact hold (frames) | max layers (phone) | for |
|---|---|---|---|---|---|---|---|
| boss | 2.0 | 0.85 | 0.22 | 4 | 3 | 8 (4) | boss telegraphed blows |
| ult | 1.6 | 0.75 | 0.08 | 3 | 2 | 7 (4) | ultimates, combo payoffs |
| skill | 1.25 | 0.65 | 0.03 | 0 | 0 | 5 (3) | skills, monster specials |
| basic | 1.0 | 0.55 | 0.012 | 0 | 0 | 3 (2) | basic hits, plain shots |

Rules: a lower tier never uses a higher tier's signature (sigil telegraph, impact hold, screen flash). Basic hits are
neutral grey ink with one small accent; the colour budget goes to skills and states. Only boss and ult/combo may hold
frames (impact_frame.gd, visual only, never the network clock).

## 6. Composition (Boss decision 2026-12-05)

An effect is composed at runtime, never baked per skill x rune:

```
what plays = base shape (~12-15) x element tint (6) x rune modifiers (~15-20) x state markers (~12) x impact weight (4)
             + ~10-15 bespoke hero effects (ultimates, legend runes, boss signatures)
```

- **base shape**: from the skill's delivery tag (projectile, area, ground, melee, nova, beam, leap...).
- **element**: from the skill's element after conversions (Ember Ink re-tints the whole recipe; Twin Hue = second
  element on the accent; Prism = three-way split later).
- **rune modifiers** (pure data, `modifiers`): count + fan (Fork, Volley), extra stroke layers (Pierce cut, Chain
  streaks, Burst Tip ring, Lingering Ink pool), ring2 (Aftershock), echo (Echo replays the impact at 0.6 opacity),
  scale (Wide/Narrow Stroke, Heavy Hand), weight_up (Heavy Hand one tier up), trigger (the indigo seal on the caster),
  marker (Affliction/Element runes add the state glyph on hit). Max 3 runes, composed in the fixed order
  Shape -> Element -> Power/Tempo -> Affliction -> Ward -> Trigger.
- **state markers**: the build-system states (burn chill freeze shock poison bleed mark broken stagger hexed taunted +
  stun sleep haste guard mend) as ink glyphs (section 7).
- **impact weight**: basic / skill / ult / boss (section 5); crits use the next tier's impact layers.

The phone cap is applied after composition (payload dropped first), so a 3-rune skill on a phone stays inside its tier.

## 7. State glyphs

One 64 px glyph per state in a 4x4 atlas (R = fill, G = dilated pen rim), drawn as ONE camera quad (1 draw) instead of
a 40-56 mesh particle loop. Colour = the state's element. Slots: **head** = control states (stun, freeze, sleep,
taunted, stagger: read first), **chest** = damage-over-time and marks (beside the head, offset to the side). Max 2 per
fighter (lowest rank wins per slot). Pop-in with overshoot, slow bob; stays until the state ends. Buff/debuff without a
glyph and the immune ring keep their old loop for now.

## 8. Recipe format (engine-neutral JSON, `data/vfx/ink_recipes.json`)

The same file drives the Godot composer and the Game Studio web preview (mirror 1:1; no Godot types inside):

```jsonc
{
  "version": 1,
  "elements": {"fire": {"main": "#de5626", "light": "#f4be33", "dark": "#5a1a08"}, ...},
  "weights":  {"skill": {"size": 1.25, "ink": 0.65, "shake": 0.03, "punch": 0, "hold": 0, "max_layers": 5, "phone_max_layers": 3}, ...},
  "glyphs":   ["burn", "chill", ...],                       // atlas order
  "markers":  {"burn": {"glyph": "burn", "element": "fire", "slot": "chest", "rank": 6, "size": 0.55}, ...},
  "shapes":   {"projectile": {
                 "beats": {"anticipation": 0, "telegraph": 0, "impact": 0.05, "payload": 0.25, "fade": 0.25},
                 "flight": {"brush": "comet", "length": 1.6, "width": 0.55, "color": "main"},
                 "layers": [{"beat": "impact", "at": "target", "brush": "enso", "billboard": "camera",
                             "size": [0.5, 1.5], "seconds": 0.36, "color": "main", "ink": 0.8, "pull": true}, ...]}},
  "modifiers": {"fork": {"category": "shape", "count": 3, "fan": 22}, "echo": {"category": "tempo", "echo": {"delay": 0.4, "opacity": 0.6}}, ...},
  "recipes":  {"frost_lance": {"shape": "projectile", "element": "frost", "weight": "skill"}, ...},
  "plays":    {"hit": {"recipe": "basic_melee", "part": "hit", "keep_camera": true}, ...}   // live-game wiring
}
```

Layer fields: `beat` (which of the 5), `at` (target | feet | caster | point | end), `brush` + `billboard` or `type`
(trail | burst | shake | punch), `size` [start, end] metres, `seconds`, `color` (main | light | dark | ink | paper |
element name | #hex), `ink` (pen weight), `opacity`, `pull`, `offset` [forward, up, side], `height` (pillar).
`compose(recipe, part, {runes, weight, phone})` returns plain layers + `count`/`fan` + markers + a text summary.
`part`: swing / windup / release / hit (how the stage splits a move) or all (the preview loop). "ctx" as element =
take the caller's colour (loot rarity, a monster family tint table).

## 9. Preview (Boss decision 2026-12-05: PoE2-style)

A preview viewport (hero + 3-5 dummies, the skill cast on a loop, toggling runes rebuilds the composition instantly,
with the summary line underneath). Godot: `client/vfx/vfx_preview.gd` - a SubViewport rendered only while it is open
(UPDATE_DISABLED when closed), its own small pooled effects node, the same recipes. Web Game Studio: reads the same JSON
and mirrors the composer + brush shader in three.js (to build). Prototype captures: `build/vfx_proto/preview_*.png`.

## 10. Mobile budget (per fight, peak; unchanged rules, stricter use)

- <= 20 extra VFX draw calls on phone (45 desktop). Every brush is 1 quad = 1 draw; a basic hit composes to 2-3 on a
  phone (was 4-6), a status is 1 glyph (was 40-56 meshes), a bolt in flight is 1 comet (was 8).
- 0 dynamic lights in the ink language; fake light = the accent tone in the wash.
- <= 1-2 large layers: ink brushes are mix-blended and discard below alpha 0.01; the large ground shapes are flat.
- Shared textures only: two 256 px atlases for every ink effect. All nodes pooled and prewarmed (every recipe drawn
  once at load). No material creation mid-fight (tinted comet/sigil materials are built per tint at prewarm).
- NaN-safe shader math: no pow; every division guarded with max().

## 11. Migration (what replaced what in the prototype)

`plays` in the recipe file maps old vfx.json keys to recipes; removing a line rolls that effect back. Prototype set:
basic melee (`swing/light_1-3`, `hit`), bolt in flight + impact (`shot/bolt`, `shot_end/bolt`, the comet), the hex/roots
ground zone (sigil + `area_burst/hex_circle`), state glyphs (status_vfx markers), the Grove Warden stomp (`windup/` +
`swing/grove_warden_stomp`, red box hidden, violent L3 look muted), the loot beam (`loot`). Everything else keeps its
vfx.json look until migrated by the production plan.

## 12. Prototype evidence (2026-12-05)

- Before/after (desktop 1280x720 and phone 844x390): `build/vfx_proto/before_after_{melee,projectile,zone,status,boss,loot}_{1280x720,844x390}.png`
- 5-beat strips (after): `build/vfx_proto/strip_<proto>_<size>.png`; raw frames `build/vfx_proto/raw/{before,after}_*`
  (same build, same scene; "before" = the ink recipes switched off: `tools/vfx/vfx_proto_shots.gd --tag=before`)
- Preview prototype: `build/vfx_proto/preview_*.png` (Frost Lance 0 / Fork / Fork + Ember Ink; Hail Well 0 / Aftershock /
  Aftershock + Blight Ink) with the summary text the panel shows.
- Brush grid (every brush through its life): `tools/vfx/ink_brush_check.gd`.
- Browser numbers: `build/vfx_proto/perf/{before,after}_*.json`.

## 13. Open for Boss (decisions, not defaults)

1. Approve the ink-first direction (no additive light in new looks) before the ults / class skills are migrated: it
   replaces the L3 "violent" light look Boss approved on 2026-11-19 for those effects.
2. Basic hits in neutral ink grey (gold reserved for legendary / crit): today every hit is gold.
3. Boss telegraphs as an ink sigil only (the red rectangle removed for migrated moves). Prototype: Grove Warden stomp.
   Pilots / tests still read the same hit box; only the drawing changes. Colour = seal red `#C8321E`.
4. State glyph designs (16 glyphs, `build/vfx_proto/ink_textures_review.png`): they are procedural placeholders in the
   right grammar; final glyphs should go through the icon pipeline (same brush as the rune icons).
5. Preview panel placement in the build screen (game) and the Game Studio tab (web mirror in three.js).

## 14. Production plan (after approval)

| step | what | size |
|---|---|---|
| P1 | Finish the shape set (~14): beam/line, cone, nova, leap/dash, shield/dome, summon, tether; crit = next tier impact | 2-3 days |
| P2 | Bind the build system: skill delivery tag -> shape, element after conversion -> tint, the 61 runes -> modifiers (data table, validator: every rune has a modifier or an explicit "no visual") | 2 days |
| P3 | Migrate by tier, hierarchy first: boss telegraphs (all 4 bosses) -> statuses (buff/debuff/immune glyphs, drop the daiyooo loops = -31 MB vfx pack) -> basic hits per weapon -> monster shots/zones per family -> class skills -> ults / combo as the 10-15 bespoke hero effects (ink first, one accent each) | 6-8 days |
| P4 | Preview: build-screen panel (vfx_preview.gd, rendered only while open) + Game Studio three.js mirror reading the same JSON (port the brush shader to GLSL, same atlases) | 3-4 days |
| P5 | Budgets & polish: perf gate rows with the ink looks, phone caps per tier, audio cue on impact beat with sound-designer, reduced-motion pass, remove dead vfx.json keys | 2 days |

Each step ships with before/after captures, the 5-beat strips and browser fps / draw calls, like this prototype.

## 15. Browser numbers (Chrome WebGL2 / ANGLE D3D11, RTX 3070 Ti, play.html?bench=fight, boss wave, 900 frames)

| journey / profile | fps before -> after | gate p95 ms | dc mean | dc peak | VFX nodes peak | dc at VFX peak |
|---|---|---|---|---|---|---|
| elder desktop | 53 -> 58 | 25.7 -> 20.2 | 214 -> 221 | 293 -> 296 | 59 -> 56 | 279 -> 269 |
| elder phone | 30 -> 30 (rAF 29.6 -> 49.1) | 40.8 -> 42.0 | 223 -> 216 | 311 -> 340 | 77 -> 59 | 242 -> 256 |
| orc desktop | 56 -> 56 | 21.8 -> 22.2 | 279 -> 270 | 378 -> 473 | 70 -> 70 | 315 -> 263 |
| orc phone | 30 -> 30 | 37.6 -> 36.0 | 224 -> 201 | 355 -> 315 | 74 -> 55 | 355 -> 196 |

Phone runs are capped at 30 fps by the bench (cap); the gate frame times are the comparable number. Orc runs barely use the
migrated effects (only basic hits / bolts / statuses), elder includes the Grove Warden stomp. One run each, so +-15% run
to run on dc peak (the boss-wave frame moves, see perf_gate.ps1): the dc_peak spikes (elder phone 340, orc desktop 473)
are single frames that are not at the VFX peak. orc desktop dc_mean 270 > 260 was already failing before (279).
Read: VFX nodes at peak drop 18-26% on phones (status glyphs 1 draw instead of 40-56 meshes, comet 1 instead of 8), no
fps regression; the prototype stays inside the budget. Raw: build/vfx_proto/perf/{before,after}_*.json.
