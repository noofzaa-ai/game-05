# VFX audit (vfx-artist, 2026-12-05)

Boss 2026-12-05: "VFX first, we're very serious, our VFX is still bad." This audit covers what the fight looks like now,
from the real captures (steep camera, drawn style on, desktop 1280x720 and phone 844x390):

- contact sheets: `build/vfx_audit/{desktop,phone}_{basic_hits,class_skills,race_ults,combo,statuses,monster_attacks,boss_telegraphs,death_loot}.png`
  (3 frames per moment: +2 / +8 / +18 rendered frames; raw shots in `build/vfx_audit/raw/`)
- 5-beat strips of the six prototype moments, before: `build/vfx_proto/raw/before_*`
- browser numbers before: `build/vfx_proto/perf/before_*.json` (Chrome, WebGL2/ANGLE D3D11, RTX 3070 Ti; play.html?bench=fight)

## Before numbers (real browser, boss wave)

| journey | profile | fps | p95 ms | dc mean | dc peak | vfx nodes peak | gate |
|---|---|---|---|---|---|---|---|
| elder_waves | desktop | 53 | 25.7 | 214 | 293 | 59 | PASS |
| elder_waves | phone | 30 | 40.8 | 223 | 311 | 77 | PASS |
| orc_waves | desktop | 56 | 21.8 | 279 | 378 | 70 | FAIL (dc 279 > 260) |
| orc_waves | phone | 30 | 37.6 | 224 | 355 | 74 | PASS |

Phone peak draw calls at the VFX peak reach 355 (orc). The VFX share of that is far above the 20-extra budget: a status
loop is 40-56 meshes per instance, a bolt is 8 meshes (sphere + glow + 6 trail glows), a violent boss look is 6-10 layers.

## Problems, ranked by player impact

1. **Boss telegraphs do not read as ours, and two systems draw them at once.** The Grove Warden stomp shows a flat red
   rectangle with a stripe gauge (`attack_telegraph.gdshader`) AND a pale green glyph ring (`windup/grove_warden_stomp`)
   AND a gold chest glow, all at once (`before_1280x720_boss_windup_26.png`). The red box is a debug-looking UI shape on
   a hand-drawn stage; the ring under it is hidden. Orc Warlock skyfall/cataclysm: a red square + a thin ring of the same
   orange as the camp floor, low contrast. This is the highest tier and it reads lowest-quality. (readability, clash,
   inconsistency)
2. **Boss impact has no payoff.** The stomp lands as 30 grey dust puffs + shake (`before_*_boss_impact_*`): no ground
   mark, no ring, no debris that says "this is where it hit". The violent L3 glow + white flash adds a light burst that
   is not ink at all. The 3-frame impact hold exists but nothing on screen is worth holding. (missing payoff, generic
   particles)
3. **Statuses are big, noisy and illegible.** A status = a daiyooo particle loop (40-56 meshes) at the feet or over the
   head: on the steep camera they become coloured smudges under bodies (statuses sheet: burn/slow/sunder all read as a
   blob). The player cannot tell chill from poison from sunder. With the build system (12 enemy states that other heroes
   read) the state must be readable at a glance, and today it is the most expensive and least readable VFX. (readability,
   perf, generic particles)
4. **Basic hits drown everything.** Every hit plays glow + 10-spike gold star + splat + 10 gold streaks (+ heavy ring,
   crack, puffs): a crowd of three melee heroes produces a constant gold-white sparkle over the boss (basic_hits sheets).
   It sits at the same visual weight as skills, which breaks the hierarchy boss > ult/combo > skill > basic. Gold on
   every hit also kills the meaning of gold (legendary loot, crit). (hierarchy, colour clash)
5. **Colour has no system.** Weapon/race colours are free hex picks (`#ff2a2a`, `#3fe6ff`, `#b48cff`, ...): neon cyan,
   violet and red next to the muted ink stage. Monster bolts are a saturated violet regardless of family (a moss druid's
   bolt is the goblin mage's purple). None of it matches the Boss-approved build-system element palette (neutral grey,
   fire, frost, storm, blight, heal). (colour clash, inconsistency)
6. **Additive light is the look, not the accent.** Race ults and class skills (violent L3) are white-hot additive stars,
   rays and beams (race_ults sheet: Rebirth Bloom, Masterstroke) with no ink edge: they read as a different game. They
   are also the stacked-overdraw risk the phone budget names (glow_phone = 1 already had to be capped). (ink clash,
   overdraw)
7. **Projectiles are a glowing ball with a dotted tail.** Sphere + additive glow + 6 fading glows behind: from the steep
   camera the tail reads as separate dots, direction is weak, and 8 draws per bolt. No anticipation at the caster, the
   impact is a thin ring + motes (`before_*_projectile_*`). (readability, perf, generic)
8. **Ground zones are UI circles.** The hex/roots wind-up is a purple dashed-ring decal with a flat fill that fills up
   (`before_*_zone_*`); the burst is a ring + crack + beam + 20 motes in purple for every family (grove roots included).
   It does not grow, draw or dry like ink. (ink clash, inconsistency)
9. **No ink-dry endings.** Most layers end on a uniform alpha fade or shrink; the drawn style turns their rims into
   scribbles but nothing ends by drying from the edges in. Effects pop off instead of finishing. (timing, style)
10. **No anticipation beat outside bosses, and no composition.** Skills fire with their payload at frame 0; nothing
    builds up. Every look is a hand-authored per-key layer list (536 actions in vfx.json, 4194 vfx files / 31 MB in the
    web vfx pack, over the 15 MB artifact limit): the build system's 50 skills x 61 runes cannot be authored this way.
    (timing, scaling, download size)

Also seen (lower impact): loot beam is a soft additive column that disappears on bright grass (death_loot sheets);
combo payoff reuses ult looks; death has no ink mark; hit sparks render inside bodies when the pull is not set; the
immune ring is cyan (outside every palette).

## Per category

| category | what is weak | why |
|---|---|---|
| basic hits | gold star + glow + streaks on every hit, as loud as skills | hierarchy, gold overuse, sparkle noise from the steep camera |
| class skills | additive L3 light bursts, per-skill neon colours, payload at frame 0 | ink clash, no anticipation, colour has no meaning |
| race ults | white star + rays, the best-looking but least "ink" | glow is the look, overdraw, one look for every race |
| combo | reuses ult light; short; no distinct shape | inconsistency, no signature |
| statuses | 40-56 mesh particle loops, unreadable blobs | perf + readability, no glyph language |
| monster attacks | violet bolts for every family, thin rings on hit | colour has no family, generic |
| boss telegraphs | red UI rectangle + hidden glyph + glow, 3 systems | readability at top tier, ink clash |
| death / loot | soft beam lost on grass, no ink mark | contrast, missing payoff |

## What is good and stays

- The pooled, data-driven effects node (`client/effects.gd`): no node creation mid-fight, every value a uniform,
  prewarm of every key. The new ink language plugs into it as one more layer type.
- The impact frame (hold + ripple, visual only) and the reduced-motion / phone tiers.
- The swing trail mesh (now drawn in the element colour with a brush tail).
- Glow budget caps (glow_phone = 1) and the debris / smoke caps.

The direction and the system that fixes these: `docs/design/vfx/style_bible.md`.
