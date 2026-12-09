## 1. Honest critique

> **PO correction 2026-12-09:** the "storm = violet" premise in this review came from a wrong PO brief. Boss confirmed storm stays YELLOW (#e6be2a, the icon_style.md 2b colour). Ignore the violet advice below.

The ink treatment exists. The missing ingredient is a commanding gesture: a clear direction, a sudden change of scale, and a convincing aftermath. More grain or more particles alone will not make these effects grand.

- **Melee reads as damage stickers.** "'`clean_stroke`, `stroke_flurry`, `rending_cut`, and `wide_reap` share `slash`; `twin_flick`, `riposte`, `vein_needle`, and `long_thrust` share `thrust`. Most visible mass sits on the victim. Flurry does not communicate a sequence; Wide Reap lacks a dominant scything crescent; Long Thrust lacks a continuous spear line. Clean Stroke is barely visible in its bare impact sample.
- **Heavy attacks lack a distinct silhouette.** `mountain_fall` is an enlarged `leap`, close to `crater_drop` and `brushwind_leap`. Its ring is bigger, but there is no unmistakable downward column or crushing ink mass. `rising_stroke`, `tidal_sweep`, `anvil_toll`, and `sumi_burst` are substantially the same ring-and-splat grammar.
- **Too much floor, too little volume.** The steep camera exposes ground circles clearly, but circles alone resemble UI ranges. `hail_well`, `quill_rain`, and `thunder_seal` need descending strokes; `ink_cyclone` needs a moving waist-height ribbon. A wide footprint plus one elevated stroke would feel larger than several concentric rings.
- **Projectiles lose their identity at impact.** `tracer_shot`, `snap_shot`, `heavy_draw`, `ember_bolt`, and `frost_lance` use the same circular impact. Flight is absent from these samples. Frost Lance should remain a narrow piercing spear; Heavy Draw should read as a forceful line, not another round pop.
- **Support is interchangeable.** `mending_ink` and `binding_thread` share `ally_aura`; `ink_veil` changes its tint. There is no readable thread between allies or shield surface. `holding_stance` and `taunting_gong` both look like brown perimeter circles.
- **Neutral has weak value separation.** Warm grey ink merges with beige floor and capsule stand-ins. Tiny bristles dissolve into visual dust at contact-sheet scale. Use a dark structural stroke, a readable grey body, and a small paper cutout; leave clean gaps between them.
- **Rune variants exaggerate repetition.** Wide Stroke makes the preview hit every dummy; Fork produces multiple round impacts. Ember conversion makes many rows into similar vermilion victim blots. Conversion is legitimate, but the original gesture must survive it. These third-column splats are often the only convincing mass in a row.
- **Element colour has drifted.** Current `elements.storm.main` is yellow `#e6be2a`, contrary to the supplied violet direction; `anvil_toll`, `chain_spark`, `thunder_seal`, and `spark_mine` expose this. Fire uses a large yellow light tone, making some rings read as gold. `shatter_word` is frost damage in `skills_full.json` but neutral in its recipe. Neutral purple `ink_orb` and bronze wards need explicit semantic accents rather than looking like extra elements.
- **Timing cannot be judged fully from these sheets.** Captures sample about 120/420 ms after a nominal landing, not the actual peak of each effect. A short arc can already be gone. The code confirms mostly zero anticipation, shared beat lengths, and brief zone impacts, but these stills do not prove every animation is slow or weak. Review flight and anticipation separately.

## 2. Epic ink direction: nine techniques

**Visual thesis: a giant calligraphic gesture hits the world, fractures, then soaks into it.** Grandness comes from contrast and consequence, with one dominant silhouette at a time.

All frame counts below assume 60 fps; store time in seconds. H = actual standing character height, not capsule height. At H = 1.35 m, a 3H stroke is approximately 4.05 m. `size: [a,b]` currently means **start/end scalar size**, not width/height; weight and recipe scale multiply it. Account for those multipliers when tuning metres.

| Technique | Concrete target | Existing implementation / required extension |
|---|---|---|
| **1. Load, lash, settle** | Within the existing cast window: load for 50-100 ms, reveal in 33-67 ms, hold the complete silhouette 33-50 ms, break into fragments for 120-200 ms, dry for 350-700 ms. Ordinary skills remain responsive; reserve longer 150-250 ms loading for existing heavy windups. | Use `beats`, layer `after`, `seconds`, and trail `sweep`/`tail`. Add independent `reveal_s`, `hold_s`, `dry_start_s`: current brush reveal/drying are fixed fractions of lifetime. Do not delay damage to fit the artwork. |
| **2. One oversized brush gesture** | Main melee sweep spans 2-3H, thickness 0.25-0.45H; thrust 3-5H long and 0.15-0.3H wide. Heavy strike: elevated mass 2.5-3.5H tall. Keep the actor silhouette visible through a clear wedge. | Retune trail `radius`, `width`, `from/to`, `rise`, `tilt`, `sweep`; use `pillar` + `height` for the heavy stroke. Add stable orientation and independent width/length for camera cuts. Avoid globally increasing `weights.size`. |
| **3. Three-value pigment** | Start with roughly 30% dark structure, 60% element/grey body, 10% paper accents within the mark. Keep holes large enough to read at 844x390. On dark stone, increase the narrow paper/colour edge, not brightness beyond 1. | Existing `paint()` has grain and a dark threshold rim. Pass the element'"'s actual "'`dark` tone as a new `rim_color`; currently it largely derives the rim from body colour plus common ink. Add `paper_amount` and directional bristle gaps. No emission, additive blend, bloom, or blur. |
| **4. Impact separates into three scales** | At impact: one body mark around 1-1.5H. After 17-33 ms: 3-5 broad directional fragments, 0.15-0.35H each. After 33-67 ms: 6-10 small droplets in one batched burst. Floor residue spreads to 1.5-2.5H and lasts 450-800 ms. | Existing `cut`/`splash`, `burst`, `after`, `offset`, `dry`. Reuse existing splat atlas with 2-4 authored density variants. Combine major fragments into one atlas silhouette or mesh, rather than spawning a node per fleck. |
| **5. Ground and air have different jobs** | Ground: footprint and residual bleed. Air: action direction and impact. Area release gets one vertical/oblique ink stroke, roughly 1-2H high, for 80-150 ms; ground stays visible 400-800 ms. True zones retain one quiet wash for their actual duration. | `billboard: ground/camera/y/axis`, `at`, `offset`, `height`, `pull`. Add duration/follow lifecycle to live playback and expose shader `hold`. Use flat floor quads, not renderer-specific deferred decals. |
| **6. Ink creeps, then stains** | Let the ground boundary move only another 5-10% over 180-300 ms after the fast hit. Dark pigment pools at the wet edge, then thin sections disappear first. This is material behaviour, not a continuously expanding shock ring. | Extend existing `threshold()`/`paint()` and `wash` with `bleed_amount`, `bleed_s`, `wet_edge`. Grain, threshold dissolution, and rims already exist: parameterize them, do not rebuild them. Static grain during a held beat; slow flow only in living zones. |
| **7. Colour changes motion vocabulary** | Fire: hooked upward tongues; frost: narrow wedges and snapped shards; storm: violet angular forks; blight: heavy lobed blooms and hanging drops; neutral: dry grey calligraphy. Same delivery, different edge silhouette. Keep conversion subordinate to the delivery gesture. | Correct `elements`, then add a small `element_style`/atlas-variant selection to the composer and shaders. Keep fire vermilion, frost blue/indigo, storm violet, blight green. Preserve pink healing and bronze ward accents where they communicate support; neutral damage remains grey. |
| **8. Sigils promise an actual event** | Boss warning: fixed, accurate danger footprint, brush rim reveals during the existing warning window; sparse wash/ticks build toward release. Final 50-80 ms: the ink becomes dense, then the attack erupts. Trap: restrained armed seal, one decisive snap on activation. | Existing `sigil`, `telegraph_size`, `telegraph_seconds`, and telegraph flags. Derive diameter from event radius, not arbitrary weight scaling. Never shorten a boss warning or let decorative stain imply a larger damage radius. Separate warning and residual states. |
| **9. Finisher punctuation** | A selected finisher can show a local paper-white cut for 17-33 ms, a 33-50 ms visual pose hold, and a single 100-160 ms camera impulse. Optional identity: one huge crane-wing, tiger-jaw, or mountain-brush silhouette for 100-180 ms; 1-2 atlas cards, not a rig or particle cloud. | Reuse `impact_frame.gd` for visual hold only after explicit build trigger wiring; retain reduced motion. Use a local opaque/mix paper mark first. Current fullscreen flash profiles are disabled and its multiply shader cannot brighten to white. Do not silently re-enable them. `weights.hold` currently stretches the impact beat, not an actual freeze. |

Camera response is punctuation for an exceptional local hit, never a shake for every target or pulse. Keep telegraphs and HP bars readable. Hold shader time as well as CPU ages, and include projectile/trail animation if a visual hold is intended; `TIME` otherwise keeps ink moving.

## 3. Short recipes by delivery

| Delivery | What the player should see |
|---|---|
| **Slash / melee arc** | `wide_reap`: one 150-210 degree crescent at waist height, 2.5-3H outer span; dark leading structure, grey/element body, a thin paper tear. Reveal 50 ms, complete silhouette 33 ms, dry tail 150 ms; compact contact splat and one floor smear. `stroke_flurry`: three smaller alternating cuts 50-70 ms apart only within its existing multi-hit presentation. `clean_stroke`: one decisive diagonal, no mandatory ring. |
| **Thrust / projectile / line** | `frost_lance`: compressed pointed head, 1.5-2H directional tail, fractured blue edges; a narrow exit slash plus forward shards on impact. `heavy_draw` and `long_thrust`: continuous authored brush line along the actual pierce path, small individual punctures. `chain_spark`: connected violet angular strokes through actual chain targets, not slow generic comets. Use the existing timing contract: these are visual interpretations, not new damage travel. |
| **Fan / multi-shot** | `scatter_fan`: five clearly separated quill strokes, centre strongest, outer strokes around 70-80% of centre width. At `fan:14`, five shots span 56 degrees total: the field is spacing between shots. One compact muzzle stamp; flight reads as an opening hand fan; tiny directional punctures replace five large circles. No per-pellet camera shake. Fork keeps the skill'"'s flight shape and changes count/spread. |
| **Ground area / zone / trap** | One shared footprint sized to actual radius. "'`hail_well`: three brief descending wedge strokes per visual pulse above one retained blue wash. `cinder_field`: low vermilion hooked strokes above a dark irregular stain. `rot_bloom`: three unequal petals spread and bleed; only a confirmed rebloom event repeats it. `thunder_seal`: violet sigil contracts at release, then one jagged vertical stroke. `snare_seal`: quiet armed stamp, then four closing brush jaws. |
| **Dash / leap** | `dash_cut`: one tapered smear following actual `from -> to`, 0.4-0.6H wide; 1-2 broken parallel bristles, not a long spike pointing behind an unmoved capsule. Keep the corridor 100-180 ms, dry by 350 ms. Add a crisp endpoint cut only when it hits. `ink_step`: departure gap and arrival brush comma, no fake victim impact. `crater_drop`: downward stroke, then floor fracture, then residual bleed. |
| **Buff / aura / link** | `mending_ink`: upward closing petal, 0.8-1.2H, plus a small base stamp. `ink_veil`: two curved side strokes form a partial protective shell while leaving the face clear. `binding_thread`: one fine ribbon physically connecting caster and selected ally; slow ink beads travel along it. `taunting_gong`: one outward calligraphic pressure wave, then sparse taunt markers. Sustained buffs retain a quiet mark, not repeated full-size impacts. |
| **Big finisher** | `mountain_fall`: use its existing cast window for a suspended compressed brush mass; drop a 2.5-3.5H column in 50-67 ms; a local paper cut, 33-50 ms visual hold, then a broken ground stroke up to the real footprint. One debris batch, 500-900 ms stain. An ink-creature silhouette is optional later art work, not needed for the first successful prototype. |

## 4. Prioritized implementation plan

Estimates are focused developer/technical-artist days including visual iteration, not a full 50-skill production commitment. All proposed changes stay in presentation/data; the task does not authorize changes to combat rules.

### P0 — Repair the visual foundation (0.5-1.5 days)

In `client/vfx/build_skill_vfx.gd`, `ink_recipe.gd`, `client/effects.gd`, and `vfx_preview.gd`:

1. **Fix live comet binding:** `_shot()` sets nonexistent shader parameter `atlas`; the shader reads `ink_tex`. Preview binds it correctly. Set `ink_tex`, flight `hold`, and consistent progress. Live flight currently hardcodes 0.55 x 1.6 and speed 22 m/s, while preview reads `shape.flight` x weight and uses 11 m/s. Share the visual flight specification.
2. **Fix stage selection:** `compose(..., "hit")` excludes every trail. `ink_cyclone` contains its principal full-circle trail in its channel shape, but live/preview caster paths play only the hit list, so that ribbon is dropped. Introduce an explicit release/swing stage for caster trails without duplicating melee swings.
3. **Pass phone mode:** build and preview compose calls omit `phone`, selecting desktop layer caps. Pass the device tier on every composition and enforce a fight-wide budget as well as per-recipe caps.
4. **Make preview honest:** its zone path stamps a full area under each dummy, while live stamps one at `aim`; its `_wide()` makes any scale-increasing rune hit every dummy. Preview actual footprint intersections and real targeting. Ally live playback currently centres on caster, not the selected recipient. Correct that before approving support art.
5. **Anchor to real events:** live base hit visuals are mostly scheduled from `build_cast`; `build_hit` is handled only for rune hits. Support, persistent zones, traps, dash endpoints, and chains need presentation state tied to available event data. Build windup anticipation also does not share one consistent clock across placements. Where events lack duration/recipient/target lists, identify a separate event-contract change instead of inventing VFX-only hit locations. Do not slow gameplay to match the current 1.1 s generic zone telegraph.
6. Correct storm to violet in `elements` and review frost `shatter_word`. Retain the supplied Boss palette over the older style-bible yellow storm table.

### P1 — Biggest visible art win: three reference effects (1.5-2.5 days)

Art-direct **Wide Reap, Frost Lance, Mountain Fall** first. They prove sweep, directional flight, and heavy vertical impact. Retune existing trail geometry, impact sizes, layer timing and values; remove unnecessary hit rings. Add **Hail Well** as the sustained-zone check after lifecycle support exists. Review at gameplay camera size with actual chibi actors, not only capsule contact sheets.

Do this before commissioning 50 bespoke effects or an ink creature. A successful Wide Reap should be recognizable in greyscale without its label or rune markers.

### P2 — Parameterize the two missing material controls (1-2 days)

- `ink_brush.gdshader`: independent reveal/hold/dry envelope, deterministic stroke direction, dry bristle gaps, controlled bleed, configurable element-dark wet edge. Existing `cut` angle depends on random seed; separate texture variation from authored rotation.
- `vfx_trail.gdshader`: reuse its existing sweep and bristle noise; strengthen the head/body contrast and add a few large longitudinal gaps. Do not layer another full ink treatment over it blindly.
- `ink_recipe.gd`: explicitly resolve/validate new `reveal_s`, `hold_s`, `dry_start_s`, `rotation_deg`, `aspect`, `rim_color`, `paper_amount`, `bleed_amount`, `bleed_s`, `priority`, `role` fields. Recipe-level per-skill shape/layer overrides also need implementation; arbitrary fields in a recipe do not currently alter shared layers.
- `client/effects.gd`: bind/reset every new pooled uniform; support independent width/length while retaining scalar start/end sizing. Forward held/follow state rather than always setting shader `hold` to zero. Preserve intended layer delays: `_brush()` currently advances non-telegraph impacts by 10% of life, also reducing delayed-layer waits.
- Mirror composition and shader changes in `tools/game_studio/js/vfx/ink_recipe.js` and the corresponding Studio shader; the current composer explicitly requires parity.

### P3 — Differentiate the seven families (2-4 days)

Change `data/vfx/ink_recipes.json` shared shapes first, then per-skill overrides. Add a small authored density-variant atlas through `tools/vfx/make_ink_textures.py` / `art/vfx/ink/`, within asset budgets. Add line/tether and retained-zone presentation. Extend `vfx_ground.gdshader` only for legacy ground callers; the build recipes primarily use `ink_brush.gdshader`. `ink_vfx.gd` and `ink_flipbook.gdshader` are legacy imported-effect treatment, not the main lever for these 50 skills. `blade_trail.gd` needs UVs/an ink material only if the sampled weapon ribbon is visibly contributing; it currently uses a plain alpha vertex-colour material under drawn style.

### P4 — Finishers and budget/acceptance (1-2 days; bespoke creature art extra)

Wire exceptional build moments to `impact_frame.gd` and `data/combat/vfx.json`; apply holds once per event group. `weights.punch` is not automatically emitted by the composer; explicit punch layers work. Do not interpret tier fields as already connected camera features. Keep fullscreen flash disabled by default and retain reduced-motion behavior.

Performance requirements:

- Stay within the existing **20 extra VFX draws phone / 45 desktop peak per fight** target; shared materials alone do not batch separate mesh instances. Pool/prewarm all variants, materials and nodes. Live `_shot()` currently allocates lazily.
- Phone ordinary skill: one main gesture, one contact mark, one combined debris/stain layer as budget permits; 3-4 draws total across a volley, not 3 layers per projectile. Batch pellets/fragments using a single mesh or compatible MultiMesh with per-instance data. Include status glyphs and flight draws in the total.
- Only 1-2 large overlapping translucent layers across the fight. Cut empty quad area; alpha discard still incurs fragment work. Let the principal effect win and drop low-priority duplicate victim splats first.
- Replace insertion-order truncation with priority/role selection: keep warning, main gesture, and contact cue; drop decorative motes first. Current caps simply keep early drawn layers, despite the comment promising payload-first removal.
- Use Compatibility/WebGL2-safe texture sampling and flat quads. No compute, volumetrics, dynamic lights, screen-space bleed, or screen-copy distortion for phone. Keep the two shared 256 px atlases unless measured quality requires a justified addition; report compressed web-pack delta.
- Accept with event-aligned anticipation/flight/impact/settle strips and a short loop at 1280x720 and 844x390 on paper, grass, dark stone. Check 4 simultaneous casters plus boss, p95 frame time and peak draws on a real phone. A screenshot cannot establish timing or phone performance. Run the repository'"'s full headless suite before any future push; update AI_SYNC then. No tests or imports were run for this read-only review.

## 5. Top two technique sketches

These are integration sketches, not drop-in tested shaders. New uniforms/fields must be bound and reset in the pool and mirrored in Studio. Preserve existing brush density generation and "'`paint()`.

### A. Fast directional reveal, independently held, then dry

```glsl
// New uniforms: age_s, reveal_s, hold_s, dry_s, stroke_angle.
// q = UV rotated about centre by authored stroke_angle.
// density = existing cut/trail atlas density; grain is stationary in mark space.
float reveal = clamp(age_s / max(reveal_s, 0.001), 0.0, 1.0);
float head = 1.0 - (1.0 - reveal) * (1.0 - reveal);
float aa = max(fwidth(q.x), 0.002);
float visible = 1.0 - smoothstep(head - aa, head + aa, q.x);
float dry = clamp((age_s - reveal_s - hold_s) / max(dry_s, 0.001), 0.0, 1.0);
float tooth = texture(ink_tex, vec2(q.x * 0.7, q.y * 6.0) + seed).r;
float d = density * visible;
float cutoff = mix(0.18, 1.05, dry) + (tooth - 0.5) * 0.12;
vec4 mark = paint(d, cutoff, grain, color.rgb, paper_amount);
```

Use reveal 0.050 s, hold 0.033 s, dry 0.150 s for a principal slash. Keep existing trail `sweep` for arc traversal. The new envelope mainly fixes camera cuts and brush marks whose reveal speed currently scales with their entire lifetime. With the old lifetime model, disable the automatic 10% start advance for layers using this envelope.

### B. Slow bleed and wet pigment edge in the same floor draw

```glsl
// Ground-only extension. Splash density comes from ink_tex.b.
// This is decorative residue; warning radius remains exact and unchanged.
float soak = clamp((age_s - 0.067) / max(bleed_s, 0.001), 0.0, 1.0);
float spread = 1.0 + bleed_amount * soak; // bleed_amount = 0.05..0.10
vec2 p = (UV - 0.5) * 2.0 / spread;
vec2 sample_uv = p * 0.5 + 0.5;
// Clamp/bounds-mask if atlas subregions are used; avoid repeating adjacent cells.
float d = texture(ink_tex, clamp(sample_uv, vec2(0.0), vec2(1.0))).b;
float cutoff = mix(0.25, 0.18, soak);
float aa = max(fwidth(d), 0.015);
float cover = smoothstep(cutoff - aa, cutoff + aa, d);
float wet = cover * (1.0 - smoothstep(cutoff + aa, cutoff + 0.12, d));
vec3 pigment = mix(color.rgb, rim_color.rgb, wet * wet_edge);
// Apply existing grain-based dry dissolve near the end; blend_mix only.
ALBEDO = pigment;
ALPHA = cover * opacity * dry_keep;
```

Reserve 10% empty padding around the source splash to avoid clipping the bleed. Start with `bleed_s: 0.25`, `wet_edge: 0.7`, total residue life 0.65 s. This produces weight and aftermath without another draw or a persistent render texture.
'"'@
