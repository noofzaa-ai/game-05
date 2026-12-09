# Skill and rune read, for ink VFX

Read only. Sources: `data/build/skills_full.json` (50), `runes_full.json` (61), `build_text.json`, `cards.json`, `kits.json`, `data/vfx/ink_recipes.json`, `docs/design/skill_system/icon_style.md` 2b, `docs/design/vfx/style_bible.md`, `docs/design/vfx/codex_ink_vfx_review_2026-12-09.md`, `art_source/vfx_concepts/grok_vfx_review.md`, `logic/build/damage.gd` and `sim_content.gd` for how a portion becomes a colour. No game files were edited.

A skill's picture is its **gesture** (how it is delivered). Colour is the **portion** (`parts[].split`, else neutral). A rune may change the count, the spread, the size, a later echo, or the rim. It does not invent a second gesture. The tree's chosen element is `element_bonus` only. It does not recolour a skill.

Damage portions resolve in `logic/build/damage.gd`: each part is its own hit, split by element, then conversion runs forward only (`neutral → fire → frost → storm → blight`) and an element rune adds one "any → this element" convert. Pair C (element damage % vs resist) never changes the picture.

## 1. Skill map

Fifty skills, one primary family each. Cross-notes are the second thing the player must still see.

| Family | Skills | Read at a glance | Ink signature |
|---|---|---|---|
| Short strike | `clean_stroke`, `stroke_flurry`, `twin_flick`, `riposte`, `ebb_cut`, `vein_needle`, `sundering_peal` | Who was hit, and whether it was one cut, a flurry, or a pair | One diagonal, 2.5–4 m, dry tail. Flurry = several smaller cuts, not one thicker smear. Twin = two close parallels. Riposte = the same cut, held back until the block. Ebb = that cut plus a small frost burst. Sundering = the blunt cut, then a late storm pop (1 s). |
| Arc sweep | `rending_cut`, `wide_reap` | A crescent in front of the fighter, empty inside | `rending_cut`: ~150° arc, radius 3 m, bleed glyph. `wide_reap`: heavier crescent, radius 3.5 m (4.5 m while gathered). Same family, different weight and arc. Not the same mesh with a scale knob only. |
| Line / thrust | `drawn_line`, `long_thrust`, `dash_cut`, `heavy_draw` | A straight path, and how far it reaches | One thrust along the line. Lengths are the data: 6 m, 5 m (pierce all), 6 m while the body dashes, 14 m for the heavy draw. Punctures at bodies, not a blob at the first target. |
| Projectile / needle | `tracer_shot`, `snap_shot`, `ember_bolt`, `frost_lance`, `skipping_shield`, `shatter_word` | Something flew, and what element it was | One comet. Tracer and snap are grey shafts (snap steps back). Ember is a short fire bolt. Frost lance is the long needle (it is also tagged `line`, pierce 1). Skipping shield is one bronze-grey bolt that hops. Shatter Word is a frost **word** at 9 m, not a second lance: a snapped shard on one body. |
| Fan | `scatter_fan` | Five separate shafts, ~50° | Five quills, centre one slightly heavier, a small puncture each. The burn it consumes is +30% damage, not a fire portion. Do not paint the fan red. |
| Hitscan | `chain_spark` | An instant jagged link, not a travelling bolt | One broken fork through the chain (3, or 4 if the first target is already shocked). No flight time. |
| Held zone | `cinder_field`, `hail_well`, `quill_rain`, `ink_orb`, `lantern_ground` | A patch of floor that stays, and which element owns it | One footprint at the real radius (3 m, 3 m, 3 m, 2 m, 3 m). Quiet wash for the real duration (4 s, 4 s, 2 s, 3 s, 5 s). A few strokes above it tell the element: fire tongues, frost shards, falling quills, a slow ink orb, a pink mend. |
| Burst / nova | `rising_stroke`, `tidal_sweep`, `vaulting_spear`, `anvil_toll`, `sumi_burst`, `rot_bloom`, `withering_word`, `thunder_seal` | A ring or a bloom, once | One ring, sized to the radius. Rising 2.5 m (wider if gathered). Tidal is a **neutral** nova, 3 m, that gathers; the recipe's frost is wrong. Vault is that nova while stepping back. Anvil is a blunt nova (phys 1.6, r3) plus a **wider storm ring** (mag 0.8, r5). Sumi is a neutral caster nova. Rot is a blight bloom that may rebloom once on a kill. Wither is a blight field that leaves hex. Thunder Seal is a storm **sigil that waits 1.2 s**, then one strike. It is not a held zone. |
| Trap | `snare_seal`, `spark_mine` | An armed mark, then one snap | Small seal while armed (arm 1.0 s / 0.8 s). Snare closes and chills (phys + frost). Spark mine forks once and shocks. |
| Dash / leap / step | `crater_drop`, `bulwark_charge`, `feint_step`, `venom_nick`, `ink_step`, `brushwind_leap` | The body moved, and where it arrived | A smear along the real from→to. Crater: leap 7 m, then a floor break of radius 2.5 m (grit widens it). Bulwark: a shield-bronze dash of 6 m. Feint and venom: a short step back plus one nick (venom is 70% neutral / 30% blight). Ink step: departure gap and arrival comma, no victim splat. Brushwind: a leap **to an ally**, not onto an enemy. |
| Channel | `ink_cyclone` | A body spinning inside a ribbon for 2.5 s | A waist-high ribbon, radius 2.5 m, pulsing every 0.5 s. Grit lengthens it. Not a nova ring. |
| Guard / warcry / ally | `holding_stance`, `taunting_gong`, `rallying_cry`, `mending_ink`, `ink_veil`, `binding_thread` | Who is protected, taunted, or linked | Stance: a bronze guard on **self** for 2.5 s, taunt 4 m. Gong: one calligraphic wave, 6 m, then taunt glyphs. Rally: a pink/bronze cry, 8 m, haste. No fire. Mend: an upward pink stroke on the most-hurt ally. Veil: a shell on the ally who was just hurt, plus a ward pip. Thread: one ribbon between caster and the frailest ally for 6 s. |
| Heavy crush | `mountain_fall` | One body, crushed | A column on **that** target (range 2 m, single, power 3.0). The floor stain sits under the body. It is not an area skill. An 8 m kill circle would lie. |

`dash_cut` sits in Line because the 6 m cut is the attack; the dash is how the body draws it. `snap_shot` sits in Projectile; the step back is the tell that it was the reactive shot.

### Starters (`cards.json`)

| Card | Kit | Starts with | What the first fight teaches |
|---|---|---|---|
| Gravestroke | greatsword (melee, two_hand) | `wide_reap`, `clean_stroke` | Heavy crescent vs one cut. Both neutral. |
| Vowkeeper | blade (melee, shield) | `clean_stroke`, `rending_cut` | One cut vs a bleed arc. Both neutral. |
| Swiftquill | longbow (bow) | `tracer_shot`, `scatter_fan` | One shaft vs five. Both neutral. |
| Inkwright | magic (focus) | `ember_bolt`, `frost_lance` | The only starter pair with two elements. |

Three of four starters never show fire, frost, storm, or blight until the player sockets a rune or picks a `requires: none` spell.

### Weapon gates

`kits.json` grants only `melee+shield`, `melee+two_hand`, `bow`, `focus`. `requirement_met` is "none", "any weapon", or "kit has this tag".

These eight skills match no shipped kit. Their badges exist in `icon_style.md` (dagger, spear, hammer, one-hand) but the families do not:

| Requires | Skills | Unusable on the 4 kits |
|---|---|---|
| `one_hand` | `twin_flick`, `feint_step` | yes |
| `light` | `venom_nick`, `vein_needle` | yes |
| `reach` | `long_thrust`, `vaulting_spear` | yes |
| `blunt` | `anvil_toll`, `sundering_peal` | yes |

`requires: none` (21 skills) is every spell, both traps, both movement skills, and the warcries. Any card can take them. `weapon` fits every kit. `melee` fits blade and greatsword. `two_hand` is greatsword only. `shield` is blade only. `bow` is longbow only.

## 2. Element language

Boss-approved icon colours are `icon_style.md` 2b (2026-12-02) and the style bible. The bible's storm row is yellow `#E6BE2A` / `#F6E08A` / `#3A3446`. On 2026-12-02 the icon pass explicitly recolored **storm violet → yellow/slate**. Purple is reserved for Affliction `#8C50AA`. Indigo `#5050B4` is Trigger. Gold `#D6A034` is Legend, and the same gold is the mark glyph. Loot is a separate ctx colour (HUD gold sits near `#FFA00D`).

`ink_recipes.json` currently has storm main `#6B46A8` (violet). That is the mistaken direction. Codex's review says to keep violet; it was written to that same wrong brief. Do not follow it.

### Storm

A filled `#E6BE2A` is the wrong **stroke**, even though it is the right **icon chip**.

- It is almost fire's light `#F4BE33` (the hot edge of every fire hit).
- It is the same warm band as legend gold `#D6A034` and gold loot. On the fight camera the brightest warm pixel already reads as coins. A yellow flood would do that again.
- On paper `#F2E6D0` and on sand it is the brightest thing in the frame. Lightning in ink has to be a dark stroke or it becomes a lamp.
- Violet `#6B46A8` is ~30 RGB units from both hex purple and trigger indigo. Chain Spark, Thunder Seal, and Spark Mine would read as hexes. The 2026-12-02 recolor already rejected this.

**Recommendation.** Icons keep the approved yellow chip `#E6BE2A`. The world stroke does not fill with it.

| Tone | Hex | Role |
|---|---|---|
| main | `#8C7018` | Dark ochre wash. Most of the pixels. Separates from fire vermilion, from fire's gold edge, from blight lime, from neutral grey, and from loot gold. |
| light | `#F3E6A4` | A broken straw **crack** only. Under about a tenth of the stroke. Never a fill, never a stripe. |
| dark | `#2C2618` | Pen. Jagged, not a smooth rim. |

Motion: an angular fork, snapped, gaps in the tail. That is what says lightning once the fill is not allowed to glow. Shock, stun, and haste glyphs use this palette. Haste is a small glyph, not a yellow aura.

### The other elements

Confirm the hexes. Change how the light tone is allowed to cover the stroke. Round 3 showed frost light `#E4F1F6` as a stripe turns a needle into metal, and fire light `#F4BE33` as a fill turns a hit into loot.

| Element | main | light (accent only) | dark (pen) | Motion | Status from the data | Who uses it |
|---|---|---|---|---|---|---|
| fire | `#DE5626` | `#F4BE33` | `#5A1A08` | Hooked tongues, upward, dry sparks. Light is the hot tip. | burn | `ember_bolt`, `cinder_field`. Runes: Ember Ink, Kindle (burn without converting). |
| frost | `#78BCE6` | `#E4F1F6` | `#123A5A` | Narrow wedge, snapped shards, one clean needle. Light is paper showing through, not a white core. | chill, freeze, sleep | `frost_lance`, `hail_well`, `shatter_word`. Hybrids: `ebb_cut` (mag 0.8 of frost beside phys 1.2), `snare_seal` (half and half). Runes: Frost Ink, Frostbite. |
| storm | `#8C7018` | `#F3E6A4` | `#2C2618` | Jagged fork, dark body, thin straw crack. | shock, stun | `chain_spark`, `thunder_seal`, `spark_mine`. Hybrids: `anvil_toll` (storm is the **smaller** part, on a wider ring), `sundering_peal` (storm is the delayed pop). Runes: Storm Ink, Static. |
| blight | `#A4C230` | `#D8E89A` | `#2E3A0E` | Lobed bloom, hanging drops, slow creep. The dark pen is mandatory on grass or the lime dies. | poison | `rot_bloom`, `withering_word`. Partial: `venom_nick` is 70% neutral / 30% blight. Runes: Blight Ink, Venom, Spreading Rot. |
| neutral | `#6E665C` | `#ECE2CC` | `#2A241E` | One dry calligraphic stroke. Pen mixes toward ink `#1A1612` so it survives sand. | stagger, broken, mark (mark tint stays gold `#D6A034`, a glyph, not a stroke) | Every skill with no `split`. 27 damaging skills. |
| heal | `#E07A9E` | `#F7E5BB` | `#5A1E34` | Upward closing stroke. No enemy splat. | mend | `mending_ink`, `lantern_ground`. Pink is the no-damage family in the icon rules, so veil, rally, and the leap-to-ally sit here too unless they are specifically a ward (bronze). |

Reserved, not elements. Do not wash a skill with these:

| Accent | Hex | Means |
|---|---|---|
| Ward | `#B0783A` | guard, shield, taunt shell |
| Affliction / hex | `#8C50AA` | hexed glyph |
| Trigger | `#5050B4` | the seal when a Spark rune fires |
| Legend / mark | `#D6A034` | legend rune frame, mark glyph |
| Shape rune | `#28968C` | shape-rune **icon** only. Not a stroke colour. |

Ailment map used by the sim: fire→burn, frost→chill, storm→shock, blight→poison. Neutral's fallback ailment in the sim table is chill; skills do not rely on that. They grant bleed, mark, stagger, and the rest by name.

### Data mismatches (skill portion vs recipe element)

| Skill | Skill data | Recipe now | What to draw |
|---|---|---|---|
| `shatter_word` | mag, frost 1.0, shape **single** range 9 | `projectile`, element **neutral** | A frost shard on one target. Not a lance, not grey. |
| `tidal_sweep` | phys only, nova r3 | element **frost** | Neutral nova. "Tidal" is not frost. Frost means chill. |
| `withering_word` | mag, blight 1.0, leaves hex | neutral + tint `#8C50AA` | Blight field. Hex is the glyph, not the wash. |
| `ebb_cut` | phys 1.2 + frost mag 0.8 | frost slash only | Grey cut, frost burst on the chilled target. |
| `anvil_toll` | phys 1.6 nova r3 + storm mag 0.8 r5 | element storm, shape nova | Neutral crush, storm on the outer ring only. |
| `sundering_peal` | phys 1.6 now, storm mag 1.0 after 1 s, r2 | thrust, element storm | Neutral hit, then a storm pop. |
| `venom_nick` | 70% neutral, 30% blight | element blight | Neutral nick, blight on the rim and the poison glyph. |
| `snare_seal` | phys 0.6 + frost 0.6 | frost | Frost accent on a trap seal. Honest enough if the seal stays small. |
| `heavy_draw` | **line** 14 m, pierce all | `projectile` scale 1.3 | A 14 m thrust. Not a fat comet. |
| `chain_spark` | **hitscan**, chain 3 | `projectile` + hops | Instant fork. |
| `thunder_seal` | area, delay 1.2 s, one hit | `ground_zone` | A sigil that waits, then strikes. Not a 4 s wash. |
| `ink_orb` | mag, no element (neutral) | tint `#5050B4` (trigger indigo) | Neutral ink orb. Indigo is a trigger seal. |
| `rallying_cry` | haste, no damage | element **fire** | Pink or bronze cry. Fire means burn. |
| `mountain_fall` | single, range 2 m | column + large floor stain | Column yes. Stain must not read as an AoE the skill does not have. |
| `scatter_fan` | neutral; burn is only +30% damage | neutral | Correct. Do not add fire when the target is burning. |

`quill_rain` consuming chill, and `scatter_fan` consuming burn, do not add a portion. The glyph on the target is enough.

## 3. Rune analysis

Sixty-one runes. Stage order is Shape → Element → Power/Tempo → Affliction → Ward → Trigger (`vocab.gd`). Up to 3 runes. The gesture stays. The group says what may change.

### Shape (13) — the only runes that change the silhouette, and only by a rule

| Rune | Needs | What changes | What must stay |
|---|---|---|---|
| Fork | projectile | On hit, extra pieces to nearby enemies (2 / 2 / 3). Shorter and thinner than the parent. | The parent's flight shape. |
| Volley | projectile, hitscan | +2 projectiles, each a bit weaker. | The parent's shaft. |
| Chain | projectile, hitscan | +1 / +2 / +3 hops. A thin link, not a new comet per hop. | The first hit's shape. |
| Pierce | projectile, hitscan, line | The same stroke continues through +1 / +2 / all. | Width. |
| Boomerang | projectile | The same shaft comes back. Needs a mark. | One shaft, not a ring. |
| Burst Tip | projectile, hitscan | A small splash at the end (r 1.5–2.5). Adds the `area` tag. | The flight. |
| Wide Stroke | area, nova, melee, zone | Radius ×1.3 / 1.4 / 1.5. | The same crescent, ring, or footprint. Empty inside stays empty. |
| Narrow Stroke | area, nova, ground, zone | Footprint ×0.65, harder hit. Needs gathered. | The element's wash. |
| Aftershock | area, ground, leap, heavy | A **second** ring 0.5 s later, ×1.5 radius. | One ring at a time. The first ring is gone before the second starts. |
| Lingering Ink | area, ground, nova | A pool for 2–4 s, 15% power per second. Adds `zone`. | The impact gesture. The pool is the quiet wash, not a second explosion. |
| Edge Cast | spell projectile, and a melee kit | Adds a melee cut (range 2.5) beside the spell. | Both gestures, in that order. Not a fused blob. |
| Fletched Spell | spell projectile, and a bow | The bolt is also an attack. Weapon portion 0.4. | The bolt's shape. A grey core with the spell's rim is enough. |
| Thousand Strokes (legend) | projectile | Fork + chain + pierce together, cooldown ×2. | One parent shaft. The extras stay thin. This is the clutter ceiling. |

Conflicts:

- **Fork or Volley on `scatter_fan`.** The fan is already five. Full-size copies become a barcode. Extras are short ticks toward other targets, not five more fans.
- **Wide Stroke on `wide_reap` or `tidal_sweep`.** Legal. One larger crescent or ring. Do not add a second arc.
- **Wide Stroke and Narrow Stroke** cannot both read. If both are socketed, the resolved radius wins. Draw one footprint.
- **Aftershock on `mountain_fall`.** The second ring is 0.5 s later and must not imply the crush itself is an area.
- **Chain on `chain_spark`.** The skill already chains 3. The rune adds hops. Draw the real hop count once.
- **Edge Cast on `frost_lance`.** A melee nick at the caster plus the needle. Two beats, not a needle that starts at melee range.

### Element (7) — rim, then body only when the convert is total

| Rune | Effect | Picture |
|---|---|---|
| Ember / Frost / Storm / Blight Ink | Convert 50% / 75% / 100% to that element, 15% ailment. | Tier I–II: body stays the skill colour, rim is the rune. Tier III (100%): the wash becomes the rune colour. The gesture does not change. |
| Twin Hue | +25/30/35% as the **next** element (fire→frost→storm→blight→fire). The second ailment only if the target is already afflicted. | Two hues on one stroke. Body = main, rim = the next. |
| Bleach | +15/20/25 element damage. Tier III also vs hexed. | No new shape. A slightly drier, paler wash. Not a white stroke. |
| Prism (legend) | Replaces the split with 1/3 fire, 1/3 frost, 1/3 storm. Burn, chill, shock at 50%. Sets `no_convert` so a later element rune does not add more. | One gesture, three thin edges. Not three effects. |

The composer today always keeps the body on the skill element and only sets an edge (`ink_recipe.gd`: "an element rune only edges the stroke"). That is right for 50% and 75%. It under-shows a 100% convert and it under-shows Prism. Follow the resolved split, not the mere presence of the rune.

Socket order inside Element is alphabetical. Prism runs after blight/ember/frost and **replaces** their convert, then blocks `storm_ink` and `twin_hue` if those are also socketed. Draw Prism's three edges, not a stack of every element rune.

Heavy Hand's data has `no_convert`, but the sim never copies that flag onto the skill. Only Prism does. An Ember Ink + Heavy Hand skill still converts. Colour the stroke from `s["convert"]`, not from the Heavy Hand name.

The tree's chosen element does not enter this. A fire node on a neutral `wide_reap` is +element damage % of whatever portion the hit already has. The crescent stays grey until a rune or a split says otherwise.

### Power (8) — no new picture

Heavy Hand, Steady Hand, Keen Eye, Deep Cut, Finisher, Giant Slayer, Crowd Breaker, Exploit.

These change numbers (more damage, crit, bonus vs a state, consume a state). **Finisher is a damage bonus on a low target, not a visual ultimate.** Do not give it the mountain column. Crowd Breaker wants a gathered pack; the sweep does not grow unless a shape rune said so. Exploit consumes a state: the glyph pops off. That is the whole tell.

### Tempo (7) — the same gesture, again, drier

| Rune | Picture |
|---|---|
| Echo | The whole cast again at 0.4 s, 60–80% size and ink, thinner. Not a second design. |
| Endless Echo (legend) | Three repeats. Each drier than the last. Cap the ink or a flurry becomes noise. |
| Gathered Breath | +0.5 s windup. The sigil is the tell. The hit is the normal gesture. |
| Twin Charge | Two charges. No extra graphic on the hit. |
| Opening Stroke | First cast of a wave hits harder. A slightly wetter first stroke is enough. |
| Delayed Seal | The hit's damage waits 1.5 s on one body. A small seal on that body, then the **same** gesture. Needs single, melee, or projectile. |
| Relay | An ally casts and this skill pays off. A short thread toward that ally, not a recolour. |

Echo on `stroke_flurry` (already 4 hits, 6 if hasted) must ghost the **cast**, not duplicate every cut at full size.

### Affliction (10) — a glyph, not a dye

Kindle (burn), Frostbite (chill, and a short freeze), Static (shock), Open Wound (bleed, attacks only), Venom (poison), Crack Armour (broken), Jolt (stagger), Hunter's Ink (mark on the first hit), Undertow (pull, then gathered), Spreading Rot (legend: on kill, poison spreads 4 m).

The stroke keeps the skill's colour. The status atlas already has the glyph (`burn`, `chill`, `shock`, `poison`, `bleed`, `mark`, `broken`, `stagger`, `hexed`). Kindle on a grey slash is a grey slash plus a burn glyph. Ember Ink on the same slash is a vermilion rim. Those two must not look the same.

Spreading Rot is the exception that may draw: one blight splash at the kill, radius 4 m, then glyphs. Not a new skill.

### Ward (8) — bronze, on the hero or the ally

| Rune | Picture |
|---|---|
| Brush Shield | A small bronze shell on the caster at cast. |
| Provoke | Taunt glyph + a short guard on self. |
| Dull Edge | Hex glyph on the target. The hit is unchanged. |
| Ink Leech | A few pink motes back to a low-HP caster. |
| Shared Ink | The buff also ticks 1 / 2 / all nearby allies. A thin thread each, not a second full spell. |
| Clear Water | A small pale wash on the ally who was mended. Not a frost attack. |
| Keep Away | The bodies slide back 2–3 m. No extra ring. |
| Last Seal (legend) | On low HP, a pink mend and a bronze shell. Once. Cooldown ×2. |

### Trigger (8) — an indigo seal, then the skill's own gesture

Spark on Crit, Evade, Kill, Affliction, Hurt, Ally, Consume, and Chorus (legend).

The seal is `#5050B4`, small, on the caster, at the moment energy is gained. The cast that follows uses the skill's gesture and element. Chorus also casts the next slot: two gestures in sequence, not one blended effect. None of these recolour the stroke. `ink_orb` must not use this indigo.

## 4. Problems in the design itself

These make the picture hard before any shader choice.

1. **Neutral is the default attack.** 27 damaging skills have no element portion. That is fine if grey ink reads on sand. It is a problem if every melee is the same grey smear, because the element spells (the only coloured attacks a starter can add) then have nothing to contrast with. The short-strike family is seven skills that all want "one cut".

2. **Element coverage is a spell tax.** Fire has 2 skills, blight 2 plus a 30% nick, storm 3 plus 2 hybrids that no current kit can equip (`anvil_toll`, `sundering_peal`). Frost is the only element with a lance, a zone, a word, a hybrid cut, and a trap. A greatsword player who wants storm has `chain_spark` / `thunder_seal` / `spark_mine` or a rune, not a weapon skill.

3. **Eight skills have no legal weapon** on the four kits (one-hand, light, reach, blunt). Their silhouettes (twin hit, spear line, hammer nova, dagger nick) are designed and then absent from play. VFX spent on them will not show up in a starter fight.

4. **Arcs overlap.** `rending_cut` (r3, bleed) and `wide_reap` (r3.5, heavy, grit) are the same crescent unless weight and arc differ on purpose. `rising_stroke`, `tidal_sweep`, `sumi_burst`, and `vaulting_spear` are all "a ring of about 3 m".

5. **Zones overlap.** `cinder_field` and `hail_well` are the same footprint (r3, 4 s, pulse 0.5). Only the element strokes above the wash tell them apart. That is the right split. `thunder_seal` and `ink_orb` must not join that pair: one is a delayed strike, one is a slow neutral orb.

6. **Runes that erase identity.** Fork/Volley on the fan, Echo on the flurry, Prism drawn as three full effects, an element rune that repaints a lance into a generic blob, Wide Stroke turning every melee into `wide_reap`. The rule is in section 3. The current shared `slash` and `projectile` shapes are why the contact sheets looked like one skill.

7. **Names lie about elements.** Tidal Sweep is not frost. Rallying Cry is not fire. Withering Word's purple is hex, while its damage is blight. Ink Orb's indigo is the trigger colour. Shatter Word is frost in the skill file and neutral in the recipe.

8. **Hybrid parts are one colour in the recipe.** Ebb Cut, Anvil Toll, Sundering Peal, Venom Nick, and Snare Seal each have two portions. The icon rule (2b) says a two-part skill shows the non-neutral element. The fight should show both beats, or the player cannot learn which hit to consume (chill for Ebb Cut, shock for Sundering, broken for Anvil).

9. **`mountain_fall` is a single-target crush** with the visual budget of an ultimate. A grand column is right. A grand **area** stain is a different skill (`crater_drop`, `anvil_toll`).

10. **Gold is overloaded.** Legend, the mark glyph, fire's light tone, the old storm yellow, and loot. Any new bright warm fill will be read as coins. The loot mark stays a dark stain.

11. **Heavy Hand vs element colour** is a data trap. The rune says `no_convert`. The sim does not apply it. If combat later honors the flag, every Ember + Heavy Hand stroke changes colour. VFX should read the resolved split so it follows that fix for free.

## 5. VFX plan

The four prototypes stay the references: `wide_reap` (crescent), `frost_lance` (needle), `scatter_fan` (five shafts), `mountain_fall` (column on one body). Do not retune them while doing the next families, except the mountain stain if it still reads as an AoE.

### Order

| Priority | What | Why first |
|---|---|---|
| 0 | Put storm on `#8C7018` / `#F3E6A4` / `#2C2618` in `elements`. Leave the icon chip `#E6BE2A` alone. Fix the mismatch table in section 2 before drawing those skills. | Every later storm skill inherits the colour. Violet and filled yellow both fail. |
| 1 | Short strike, as one private shape distinct from the wide crescent: `clean_stroke`, then `stroke_flurry` (a run of cuts), then `rending_cut` (the other arc). | Two starters open on `clean_stroke`. If it still shares a smear with `wide_reap`, the first fight teaches nothing. |
| 2 | The other starter projectiles on the existing comet, not new meshes: `tracer_shot` (grey, long), `ember_bolt` (short, fire). | Swiftquill and Inkwright. Width and colour only. |
| 3 | The held-zone pair `hail_well` and `cinder_field`: same footprint, frost shards vs fire tongues, wash lasts the real 4 s. | This is the lesson that element lives in the stroke above a shared floor mark. |
| 4 | Storm's own gesture, only after priority 0: `chain_spark` as an instant fork. Then `thunder_seal` as a waiting sigil. Then `spark_mine`. | Hitscan is the one delivery the four prototypes do not cover. |
| 5 | One nova that is not a sweep: `sumi_burst` or `tidal_sweep` (neutral). Then `crater_drop` (leap, then a real radius). | Stops every ground circle looking like the finisher. |
| 6 | Support, once ally targeting is honest: `mending_ink`, `binding_thread`, `ink_veil`. | A pink stroke, a thread, a shell. Three silhouettes. |
| 7 | Lines that are not the lance: `drawn_line` (6 m), `heavy_draw` (14 m). | Pierce must read as a path. |
| Later | Orphan-kit skills (spear, hammer, dagger, one-hand), the channel, the traps, the warcries. | They are real designs. They are not in the four-kit fight until the kits exist. |

### Rules for the implementer

1. Gesture comes from the shape kind and the move (`leap`, `dash`, `back`, `ally`). A rune changes rim, count, spread, scale, a later echo, or a glyph.
2. Colour comes from the resolved portions. Partial convert = body of the skill, rim of the rune. Convert ≥ 1, or a native `split` of 1.0 = the wash is that element. Tree `element_bonus` changes nothing visual.
3. Affliction runes add a glyph. They do not dye the stroke. Element runes dye. Kindle ≠ Ember Ink.
4. Two portions = two beats (or body + rim), never a single average colour. The non-neutral accent matches the icon rule.
5. One ring at a time. Aftershock waits 0.5 s. Lingering Ink is a quiet pool.
6. Footprint metres follow the data (`radius`, `length`, `range`). Do not draw an area for a single-target skill.
7. Fan, fork, and echo stay thinner on the copies. Never a second full silhouette per extra hit.
8. Prism is three thin edges on one gesture.
9. Storm is the dark ochre fork above. Fire light and storm light are cracks, not fills. Frost light is paper holes, not a white stripe.
10. Gold is loot, legend, and the mark glyph. No gold column, no additive, no glow. `blend_mix`. Phone layer caps stay.
11. Shared shapes (`slash`, `projectile`, `nova`) are for skills that truly share a silhouette. A skill that must read differently gets a private shape, as `wide_sweep`, `ink_lance`, `ink_fan`, and `ink_column` already do.
12. Status glyphs already exist. Do not add a second status effect.
13. Studio JS still skips trails and non-brush layers. Godot is the proof until that preview is brought in line.
