# Phase 1 content: engines (build loops) and the diversity test

Combat designer, 2026-12-01. Design only. An **engine** = a closed loop through the hook vocabulary
(`phase1_connection_grammar.md`) built from equipped skills, runes and allocated tree nodes, on one card with one weapon.
All 40 engines below were **checked by a throwaway script against the Phase 1 tables** (not committed; the real test is
specified in section 5): every piece exists, every skill's weapon requirement is met by the weapon, every loop step
consumes a hook the piece really lists, produces one it really lists, and hands it to the next step. Points are an
**estimate** from a region-level graph (section 4); the build lab replaces them with real node paths in Phase 1.

## 1. Targets and results
| Target (`research_build_emergence.md` 6.5) | Result |
|---|---|
| >= 30 engines | **40** (40 distinct loop signatures; effective diversity exp(H) = 40.0) |
| >= 6 two-axis | **31** (16 adjacent, 15 opposite) |
| >= 2 opposite-axis (Might-Spirit or Arcana-Grace) | **15** (6 Might-Spirit, 9 Arcana-Grace) |
| every card reaches >= 15 engines within budget | cap 50 (57 points): **40 / 40 / 40 / 40**; cap 30 (34 points assumed): Gravestroke 31, Inkwright 31, Vowkeeper 31, Swiftquill 27 |
| every weapon in several engines | longbow 8, staff 5, sword & shield 5, greatsword 5, dagger 5, hammer 4, spear 4, tome/orb 4 |
| home card spread | Gravestroke 9, Inkwright 9, Vowkeeper 11, Swiftquill 11 |
| no piece in > 25% of engines (meta-connector) | top: Ink Veil 25% (filler support skill, not a loop piece), Mending Ink 22%, Crater Drop 18%, Ink Step 18%. Nothing above 25%. |
| keystones that open an engine | 15 of 25 used here (the other 10 create loops listed in `phase1_tree.md`, not yet catalogued) |
| skills used | 49 of 50 (Skipping Shield unused: add a shield-throw engine in Phase 2) |

Hooks most used in loops: `hit` 16, `cast` 9, `stagger` 9, `grit` 8, `consume` 6, `shock` 6, `mark` 6, `mend` 5. Least:
`hexed`, `still`, `kill`, `ally_cast` (1 each). Every enemy state, hero state and resource appears in >= 1 engine.
22 of 61 runes are not in any loop (mostly pure-number and Legend runes, which tune engines rather than close them).

Cost to assemble, average points (band-4 weapon, cap 50):
| Card | Engines homed here | Avg on its home engines | Avg on other cards' engines |
|---|---|---|---|
| Gravestroke | 9 | 25.4 | 34.4 |
| Inkwright | 9 | 28.3 | 34.3 |
| Vowkeeper | 11 | 31.1 | 34.7 |
| Swiftquill | 11 | 30.8 | 34.4 |

Reading: cross engines cost a card ~3-9 more points than home ones, inside the 57-point budget (cap 50) for every
card. At cap 30 Swiftquill reaches the fewest (27) because the band-3 weapons other engines use need Weight or Wit,
which Grace only reaches through a hybrid: this is the intended "long way round", to confirm in the build lab.
Caveat: the estimator is generous (regions treated as internally connected), so "every card reaches all 40 at cap 50"
is an upper bound. The real-graph test will be lower; the lock is >= 15 per card.

## 2. Summary
Cost columns: points to assemble the engine (region travel + key nodes + attribute requirements of the weapon tier and
gated skills), from each card's start: Gravestroke / Inkwright / Vowkeeper / Swiftquill.
| # | Engine | Home card | Weapon | Axes | Kind | Cap 50, band 4 (57 pts) | Cap 30, band 3 (34 pts) |
|---|---|---|---|---|---|---|---|
| E01 | Shatterline | Inkwright | Staff | A | 1-axis | 21 / 11 / 21 / 31 | 21 / 11 / 21 / 31 |
| E02 | Cold Eye Archer | Swiftquill | Longbow | A+G | opposite | 48 / 40 / 48 / 40 | 48 / 40 / 48 / 40 |
| E03 | Storm Bulwark | Gravestroke | Sword & shield | M+A | adjacent | 33 / 33 / 33 / 43 | 33 / 28 / 28 / 38 |
| E04 | Restless Storm | Gravestroke | Greatsword | M+A | adjacent | 22 / 29 / 39 / 32 | 21 / 21 / 31 / 31 |
| E05 | Anvil Peal | Gravestroke | Hammer | M+A | adjacent | 33 / 33 / 33 / 38 | 33 / 33 / 33 / 38 |
| E06 | Mirror Wall | Vowkeeper | Sword & shield | M+S | opposite | 40 / 42 / 24 / 42 | 40 / 38 / 20 / 38 |
| E07 | Gong and Grit | Vowkeeper | Hammer | M+S | opposite | 40 / 48 / 40 / 48 | 40 / 48 / 40 / 48 |
| E08 | Martyr's Ledger | Vowkeeper | Spear | S | 1-axis | 45 / 47 / 39 / 47 | 45 / 45 / 35 / 45 |
| E09 | Venom Sprint | Swiftquill | Dagger | M+G | adjacent | 23 / 33 / 31 / 21 | 23 / 33 / 28 / 18 |
| E10 | Kindled Quarry | Swiftquill | Longbow | A+G | opposite | 48 / 40 / 48 / 40 | 48 / 40 / 48 / 40 |
| E11 | Glyph Bow | Inkwright | Longbow | A+G | opposite | 47 / 29 / 47 / 40 | 39 / 21 / 39 / 40 |
| E12 | Ember Lettering | Inkwright | Longbow | A | 1-axis | 37 / 37 / 37 / 35 | 34 / 34 / 34 / 32 |
| E13 | Cold Spark | Swiftquill | Staff | A+G | opposite | 34 / 33 / 34 / 34 | 33 / 33 / 33 / 33 |
| E14 | Vein Reader | Inkwright | Dagger | A+G | opposite | 31 / 31 / 41 / 31 | 31 / 31 / 41 / 31 |
| E15 | Wilting Garden | Vowkeeper | Tome/orb | A+S | adjacent | 28 / 18 / 18 / 28 | 28 / 18 / 18 / 28 |
| E16 | Frost Lantern | Vowkeeper | Staff | A+S | adjacent | 36 / 26 / 33 / 43 | 33 / 23 / 26 / 36 |
| E17 | Quake Reaper | Gravestroke | Greatsword | M | 1-axis | 13 / 23 / 33 / 23 | 13 / 23 / 33 / 23 |
| E18 | Heavy Spear | Gravestroke | Spear | M | 1-axis | 24 / 34 / 34 / 24 | 24 / 34 / 34 / 24 |
| E19 | Running Red | Swiftquill | Greatsword | M+G | adjacent | 24 / 33 / 38 / 28 | 23 / 33 / 31 / 21 |
| E20 | Vaulting Line | Gravestroke | Spear | M+G | adjacent | 19 / 29 / 30 / 20 | 19 / 29 / 29 / 19 |
| E21 | Feint and Fall | Gravestroke | Dagger | M | 1-axis | 24 / 34 / 31 / 22 | 21 / 31 / 31 / 21 |
| E22 | Lantern Runner | Vowkeeper | Longbow | S+G | adjacent | 28 / 33 / 23 / 18 | 28 / 33 / 23 / 18 |
| E23 | Moonlit Stillness | Swiftquill | Longbow | S+G | adjacent | 33 / 36 / 26 / 24 | 33 / 33 / 23 / 23 |
| E24 | Hoarfrost Shatter | Inkwright | Tome/orb | A+G | opposite | 39 / 31 / 39 / 41 | 39 / 31 / 39 / 41 |
| E25 | Gong and Charge | Vowkeeper | Sword & shield | S | 1-axis | 34 / 36 / 36 / 36 | 33 / 33 / 33 / 33 |
| E26 | Open Gate Choir | Vowkeeper | Tome/orb | S | 1-axis | 34 / 25 / 27 / 37 | 34 / 24 / 24 / 34 |
| E27 | Iron Hymn | Gravestroke | Hammer | M+S | opposite | 16 / 24 / 16 / 24 | 16 / 24 / 16 / 24 |
| E28 | Blood Cyclone | Vowkeeper | Greatsword | M+S | opposite | 34 / 34 / 34 / 34 | 34 / 34 / 34 / 34 |
| E29 | Pinning Reach | Swiftquill | Spear | M+G | adjacent | 23 / 33 / 33 / 23 | 23 / 33 / 28 / 18 |
| E30 | Thunder Warden | Vowkeeper | Sword & shield | A+S | adjacent | 32 / 34 / 34 / 41 | 31 / 31 / 31 / 41 |
| E31 | Painted Volley | Inkwright | Longbow | A+G | opposite | 47 / 29 / 47 / 40 | 39 / 21 / 39 / 40 |
| E32 | Inlaid Needle | Inkwright | Dagger | A | 1-axis | 34 / 34 / 41 / 32 | 31 / 31 / 41 / 31 |
| E33 | Iron Psalm | Gravestroke | Staff | M+S | opposite | 45 / 39 / 37 / 51 | 41 / 39 / 34 / 44 |
| E34 | Tidal Hearth | Vowkeeper | Greatsword | M+S | opposite | 33 / 34 / 34 / 34 | 33 / 33 / 33 / 33 |
| E35 | One Hue Pyre | Inkwright | Staff | A+G | opposite | 34 / 34 / 34 / 34 | 34 / 34 / 34 / 34 |
| E36 | Quicksilver Dance | Swiftquill | Dagger | S+G | adjacent | 29 / 39 / 34 / 29 | 29 / 39 / 34 / 29 |
| E37 | Last Light Hunt | Swiftquill | Sword & shield | M+G | adjacent | 34 / 42 / 32 / 32 | 34 / 39 / 29 / 29 |
| E38 | Long Draw Sniper | Swiftquill | Longbow | A+G | opposite | 34 / 34 / 34 / 34 | 34 / 34 / 34 / 34 |
| E39 | Unwavering Breaker | Swiftquill | Hammer | M+G | adjacent | 34 / 44 / 34 / 34 | 34 / 44 / 34 / 34 |
| E40 | Patient Zone | Inkwright | Tome/orb | A+S | adjacent | 29 / 19 / 20 / 30 | 29 / 19 / 19 / 29 |

## 3. Engine details
Loop notation: piece (`consumes` -> `produces`); the last step feeds the first. Skills, runes and nodes not in the loop
are the build's support (defence, setup, filler).

### E01 Shatterline
- **Home card:** Inkwright | **Weapon:** Staff | **Axis span:** A (1-axis)
- **Skills:** Frost Lance, Shatter Word, Hail Well, Ink Veil
- **Runes:** Frostbite on Hail Well, Spark on Consume (new) on Frost Lance
- **Key nodes:** Shatter Lore, Cold Margin, Deep Well
- **Loop:** Hail Well (`cast` -> `hit`) -> Frostbite (`hit` -> `freeze`) -> Shatter Word (`freeze` -> `consume`) -> Spark on Consume (new) (`consume` -> `cast`) -> back to the start
- **Judged in:** orc_wave (bosses freeze 0.4 s only: the loop is a pack engine)
- **Points to assemble (band-4 weapon, cap 50) G / I / V / S:** 21 / 11 / 21 / 31; band 3 at cap 30: 21 / 11 / 21 / 31
- Hail Well with Frostbite freezes, Shatter Word cashes the freeze, the consume fires the triggered Frost Lance whose chill starts the next freeze; pure Arcana reference engine. (2026-12-02: Frostbite moved from the triggered-only Frost Lance, which could never build 3 chills, to the pulsing Hail Well.)

### E02 Cold Eye Archer
- **Home card:** Swiftquill | **Weapon:** Longbow | **Axis span:** A+G (opposite)
- **Skills:** Tracer Shot, Scatter Fan, Frost Lance, Snap Shot
- **Runes:** Frost Ink on Scatter Fan, Keen Eye on Tracer Shot
- **Key nodes:** Cold Eye, Deep Rime, Fine Line, Painted Arrow
- **Loop:** Cold Eye (`chill` -> `crit`) -> Deep Rime (`crit` -> `chill`) -> back to the start
- **Points to assemble (band-4 weapon, cap 50) G / I / V / S:** 48 / 40 / 48 / 40; band 3 at cap 30: 48 / 40 / 48 / 40
- Crits chill, chilled targets are crit: crit_rate climbs past 100 and Fine Line turns the overflow into damage vs crit_guard. Arcana-Grace (opposite) via the Prism Bridge.

### E03 Storm Bulwark
- **Home card:** Gravestroke | **Weapon:** Sword & shield | **Axis span:** M+A (adjacent)
- **Skills:** Crater Drop, Ebb Cut, Chain Spark, Holding Stance
- **Runes:** Edge Cast on Chain Spark, Storm Ink on Crater Drop
- **Key nodes:** Twofold Edge, Forked Sky, Inlaid Edge, Tempered Ink
- **Loop:** Twofold Edge (`hit` -> `grit`) -> Crater Drop (`grit` -> `stagger`) -> Forked Sky (`stagger` -> `shock`) -> Inlaid Edge (`shock` -> `hit`) -> back to the start
- **Points to assemble (band-4 weapon, cap 50) G / I / V / S:** 33 / 33 / 33 / 43; band 3 at cap 30: 33 / 28 / 28 / 38
- Spell-sword on a shield: two-part hits build grit, leaps stagger, staggers spread shock, shock adds a storm part.

### E04 Restless Storm
- **Home card:** Gravestroke | **Weapon:** Greatsword | **Axis span:** M+A (adjacent)
- **Skills:** Chain Spark, Mountain Fall, Wide Reap, Thunder Seal
- **Runes:** Edge Cast on Chain Spark, Exploit on Mountain Fall
- **Key nodes:** Runic Edge, Restless Hand (keystone), Edge Conduit (keystone), Tempered Ink
- **Loop:** Chain Spark (`cast` -> `hit`) -> Runic Edge (`hit` -> `shock`) -> Exploit (`shock` -> `consume`) -> Restless Hand (`consume` -> `cast`) -> back to the start
- **Points to assemble (band-4 weapon, cap 50) G / I / V / S:** 22 / 29 / 39 / 32; band 3 at cap 30: 21 / 21 / 31 / 31
- Every consumed shock shaves all cooldowns; Edge Conduit makes the blade-range spells count as melee attacks.

### E05 Anvil Peal
- **Home card:** Gravestroke | **Weapon:** Hammer | **Axis span:** M+A (adjacent)
- **Skills:** Anvil Toll, Sundering Peal, Crater Drop, Taunting Gong
- **Runes:** Wide Stroke on Anvil Toll, Static on Sundering Peal
- **Key nodes:** Spellstrike, Runic Edge, Tempered Ink, Split Plate
- **Loop:** Anvil Toll (`broken` -> `shock`) -> Sundering Peal (`shock` -> `broken`) -> back to the start
- **Points to assemble (band-4 weapon, cap 50) G / I / V / S:** 33 / 33 / 33 / 38; band 3 at cap 30: 33 / 33 / 33 / 38
- Hammer-only two-skill loop: broken rings into shock, shock rings into broken; both parts (phys + magic) beat mixed-defence bosses.

### E06 Mirror Wall
- **Home card:** Vowkeeper | **Weapon:** Sword & shield | **Axis span:** M+S (opposite)
- **Skills:** Holding Stance, Ink Veil, Mending Ink, Clean Stroke
- **Runes:** Brush Shield on Holding Stance, Shared Ink on Ink Veil
- **Key nodes:** Vow Shield, Wall of Mercy, Bearing Wall, Iron Vigil
- **Loop:** Holding Stance (`shielded` -> `block`) -> Vow Shield (`block` -> `shielded`) -> back to the start
- **Points to assemble (band-4 weapon, cap 50) G / I / V / S:** 40 / 42 / 24 / 42; band 3 at cap 30: 40 / 38 / 20 / 38
- Blocks shield the squad, shields power the stance; Wall of Mercy turns every block into a heal (Might-Spirit opposite pair).

### E07 Gong and Grit
- **Home card:** Vowkeeper | **Weapon:** Hammer | **Axis span:** M+S (opposite)
- **Skills:** Taunting Gong, Crater Drop, Clean Stroke, Ink Veil
- **Runes:** Provoke on Clean Stroke, Jolt on Crater Drop
- **Key nodes:** Answering Blow, Bearing Wall, Wall of Mercy, Spent Fury
- **Loop:** Taunting Gong (`guarding` -> `taunted`) -> Answering Blow (`taunted` -> `grit`) -> Crater Drop (`grit` -> `stagger`) -> Clean Stroke (`stagger` -> `hit`) -> Provoke (`hit` -> `guarding`) -> back to the start
- **Points to assemble (band-4 weapon, cap 50) G / I / V / S:** 40 / 48 / 40 / 48; band 3 at cap 30: 40 / 48 / 40 / 48
- Taunted enemies feed grit; grit leaps stagger; Provoke keeps the guard up so the gong re-taunts.

### E08 Martyr's Ledger
- **Home card:** Vowkeeper | **Weapon:** Spear | **Axis span:** S (1-axis)
- **Skills:** Binding Thread, Riposte, Long Thrust, Mending Ink
- **Runes:** Brush Shield on Mending Ink, Provoke on Riposte
- **Key nodes:** Martyr's Thread (keystone), Block Practice, Living Ink, Vow Shield
- **Loop:** Binding Thread (`ward` -> `hurt`) -> Martyr's Thread (`hurt` -> `block`) -> Block Practice (`block` -> `ward`) -> back to the start
- **Points to assemble (band-4 weapon, cap 50) G / I / V / S:** 45 / 47 / 39 / 47; band 3 at cap 30: 45 / 45 / 35 / 45
- Takes the squad's pain as blocks, blocks pay ward, ward re-links the thread; Riposte cashes the blocks.

### E09 Venom Sprint
- **Home card:** Swiftquill | **Weapon:** Dagger | **Axis span:** M+G (adjacent)
- **Skills:** Venom Nick, Vein Needle, Ink Step, Rallying Cry
- **Runes:** Venom on Venom Nick, Deep Cut on Vein Needle
- **Key nodes:** Needle Grip, Blood on the Run, Slow Venom, Wind Step
- **Loop:** Venom Nick (`hasted` -> `poison`) -> Vein Needle (`poison` -> `crit`) -> Needle Grip (`crit` -> `bleed`) -> Blood on the Run (`bleed` -> `hasted`) -> back to the start
- **Points to assemble (band-4 weapon, cap 50) G / I / V / S:** 23 / 33 / 31 / 21; band 3 at cap 30: 23 / 33 / 28 / 18
- Hit-and-run poison, cashed as crits, crits bleed, bleeding kills haste you again (Grace-Might via Hunt).

### E10 Kindled Quarry
- **Home card:** Swiftquill | **Weapon:** Longbow | **Axis span:** A+G (opposite)
- **Skills:** Scatter Fan, Tracer Shot, Drawn Line, Ember Bolt
- **Runes:** Ember Ink on Drawn Line, Hunter's Ink on Tracer Shot
- **Key nodes:** Trained Eye, Kindled Page, Painted Arrow, Marked Quarry
- **Loop:** Kindled Page (`mark` -> `burn`) -> Scatter Fan (`burn` -> `hit`) -> Trained Eye (`hit` -> `mark`) -> back to the start
- **Points to assemble (band-4 weapon, cap 50) G / I / V / S:** 48 / 40 / 48 / 40; band 3 at cap 30: 48 / 40 / 48 / 40
- Marks ignite, burning packs catch the fan, every new hit marks: an Arcana fire payoff fed by Grace marks (opposite).

### E11 Glyph Bow
- **Home card:** Inkwright | **Weapon:** Longbow | **Axis span:** A+G (opposite)
- **Skills:** Frost Lance, Scatter Fan, Tracer Shot, Spark Mine
- **Runes:** Fletched Spell on Frost Lance, Storm Ink on Scatter Fan
- **Key nodes:** Glyph Shot, Elemental Arrows, Painted Arrow, Steady Focus
- **Loop:** Glyph Shot (`hit` -> `shock`) -> Elemental Arrows (`shock` -> `hit`) -> back to the start
- **Points to assemble (band-4 weapon, cap 50) G / I / V / S:** 47 / 29 / 47 / 40; band 3 at cap 30: 39 / 21 / 39 / 40
- Inkwright with a bow: glyphs shock, shocked targets make arrows chain; spells fly as arrows (Fletched Spell).

### E12 Ember Lettering
- **Home card:** Inkwright | **Weapon:** Longbow | **Axis span:** A (1-axis)
- **Skills:** Ember Bolt, Clean Stroke, Cinder Field, Ink Step
- **Runes:** Fletched Spell on Ember Bolt, Kindle on Clean Stroke
- **Key nodes:** Cinder Crown, Kindled Page, Steady Focus
- **Loop:** Ember Bolt (`mark` -> `burn`) -> Cinder Crown (`burn` -> `stagger`) -> Clean Stroke (`stagger` -> `mark`) -> back to the start
- **Points to assemble (band-4 weapon, cap 50) G / I / V / S:** 37 / 37 / 37 / 35; band 3 at cap 30: 34 / 34 / 34 / 32
- Pure Arcana on a bow: fire staggers, stagger opens a marked follow-up, the mark homes the next bolt.

### E13 Cold Spark
- **Home card:** Swiftquill | **Weapon:** Staff | **Axis span:** A+G (opposite)
- **Skills:** Frost Lance, Hail Well, Chain Spark, Ink Step
- **Runes:** Spark on Crit on Hail Well, Frost Ink on Frost Lance
- **Key nodes:** Cold Eye, Cold Margin, Deep Rime, Loose String
- **Loop:** Cold Eye (`chill` -> `crit`) -> Spark on Crit (`crit` -> `cast`) -> Hail Well (`cast` -> `chill`) -> back to the start
- **Points to assemble (band-4 weapon, cap 50) G / I / V / S:** 34 / 33 / 34 / 34; band 3 at cap 30: 33 / 33 / 33 / 33
- Swiftquill holding a staff: manual Frost Lance crits on chilled targets fire the triggered Hail Well, which chills more (opposite axis).

### E14 Vein Reader
- **Home card:** Inkwright | **Weapon:** Dagger | **Axis span:** A+G (opposite)
- **Skills:** Vein Needle, Venom Nick, Rot Bloom, Withering Word
- **Runes:** Blight Ink on Venom Nick, Venom on Vein Needle
- **Key nodes:** Rot Reading, Slow Venom, Margin Notes
- **Loop:** Vein Needle (`poison` -> `consume`) -> Rot Reading (`consume` -> `poison`) -> back to the start
- **Points to assemble (band-4 weapon, cap 50) G / I / V / S:** 31 / 31 / 41 / 31; band 3 at cap 30: 31 / 31 / 41 / 31
- An Inkwright knife: Vein Needle drinks the poison, Rot Reading spills it back on everything nearby (Arcana with Grace's Flick).

### E15 Wilting Garden
- **Home card:** Vowkeeper | **Weapon:** Tome/orb | **Axis span:** A+S (adjacent)
- **Skills:** Mending Ink, Lantern Ground, Withering Word, Rot Bloom
- **Runes:** Exploit on Withering Word, Shared Ink on Mending Ink
- **Key nodes:** Steeping Ink, Bloomcaster, Wilting, Hex Script
- **Loop:** Steeping Ink (`mend` -> `ailment`) -> Bloomcaster (`ailment` -> `hexed`) -> Exploit (`hexed` -> `consume`) -> Wilting (`consume` -> `mend`) -> back to the start
- **Points to assemble (band-4 weapon, cap 50) G / I / V / S:** 28 / 18 / 18 / 28; band 3 at cap 30: 28 / 18 / 18 / 28
- Heals poison the zone, poison hexes, consumed hexes heal again: a support that damages (Arcana-Spirit rim).

### E16 Frost Lantern
- **Home card:** Vowkeeper | **Weapon:** Staff | **Axis span:** A+S (adjacent)
- **Skills:** Hail Well, Lantern Ground, Mending Ink, Ink Veil
- **Runes:** Spark on Hurt on Hail Well, Frostbite on Hail Well
- **Key nodes:** Frost Calm, Tidal Mercy, Living Ink, Cold Comfort
- **Loop:** Frost Calm (`freeze` -> `mend`) -> Tidal Mercy (`mend` -> `energy`) -> Spark on Hurt (`energy` -> `cast`) -> Hail Well (`cast` -> `freeze`) -> back to the start
- **Points to assemble (band-4 weapon, cap 50) G / I / V / S:** 36 / 26 / 33 / 43; band 3 at cap 30: 33 / 23 / 26 / 36
- Frozen enemies heal allies, heals charge the triggered Hail Well, which freezes again; Spirit fuelling an Arcana trigger.

### E17 Quake Reaper
- **Home card:** Gravestroke | **Weapon:** Greatsword | **Axis span:** M (1-axis)
- **Skills:** Wide Reap, Crater Drop, Mountain Fall, Rising Stroke
- **Runes:** Aftershock on Crater Drop, Crowd Breaker on Wide Reap
- **Key nodes:** Second Tremor, Stone Patience, Hewing Grip, Ground Shaker
- **Loop:** Wide Reap (`gathered` -> `grit`) -> Crater Drop (`grit` -> `stagger`) -> Mountain Fall (`stagger` -> `consume`) -> Second Tremor (`consume` -> `gathered`) -> back to the start
- **Points to assemble (band-4 weapon, cap 50) G / I / V / S:** 13 / 23 / 33 / 23; band 3 at cap 30: 13 / 23 / 33 / 23
- Pure Might reference: packs give grit, grit leaps stagger, the stagger is cashed and pulls the pack back in.

### E18 Heavy Spear
- **Home card:** Gravestroke | **Weapon:** Spear | **Axis span:** M (1-axis)
- **Skills:** Ink Cyclone, Long Thrust, Mountain Fall, Wide Reap
- **Runes:** Wide Stroke on Ink Cyclone, Gathered Breath on Long Thrust
- **Key nodes:** Heavy Brush (keystone), Second Tremor, Hewing Grip, Iron Reserve
- **Loop:** Heavy Brush (`hit` -> `consume`) -> Second Tremor (`consume` -> `gathered`) -> Hewing Grip (`gathered` -> `grit`) -> Ink Cyclone (`grit` -> `hit`) -> back to the start
- **Points to assemble (band-4 weapon, cap 50) G / I / V / S:** 24 / 34 / 34 / 24; band 3 at cap 30: 24 / 34 / 34 / 24
- Heavy Brush makes every heavy hit a consume; the tremors gather, the grip turns crowds into grit for longer spins. (2026-12-02: the build had no `heavy` skill, so Heavy Brush never fired; Mountain Fall and Wide Reap replace Rising Stroke and Taunting Gong.)

### E19 Running Red
- **Home card:** Swiftquill | **Weapon:** Greatsword | **Axis span:** M+G (adjacent)
- **Skills:** Ink Cyclone, Dash Cut, Rending Cut, Ink Step
- **Runes:** Open Wound on Ink Cyclone, Keen Eye on Rending Cut
- **Key nodes:** Duelist's Rhythm, Opened Veins, Blood on the Run, Headhunter
- **Loop:** Duelist's Rhythm (`hit` -> `stagger`) -> Opened Veins (`stagger` -> `bleed`) -> Blood on the Run (`bleed` -> `grit`) -> Ink Cyclone (`grit` -> `hit`) -> back to the start
- **Points to assemble (band-4 weapon, cap 50) G / I / V / S:** 24 / 33 / 38 / 28; band 3 at cap 30: 23 / 33 / 31 / 21
- A Swiftquill greatsword: rhythm staggers, staggers bleed, bleeding feeds Might's grit into longer spins (Hunt).

### E20 Vaulting Line
- **Home card:** Gravestroke | **Weapon:** Spear | **Axis span:** M+G (adjacent)
- **Skills:** Vaulting Spear, Long Thrust, Crater Drop, Clean Stroke
- **Runes:** Jolt on Long Thrust, Echo on Clean Stroke
- **Key nodes:** Long Stride, Duelist's Rhythm, Momentum (keystone), Execution Eye
- **Loop:** Long Stride (`dash_end` -> `hit`) -> Duelist's Rhythm (`hit` -> `stagger`) -> Vaulting Spear (`stagger` -> `dash_end`) -> back to the start
- **Points to assemble (band-4 weapon, cap 50) G / I / V / S:** 19 / 29 / 30 / 20; band 3 at cap 30: 19 / 29 / 29 / 19
- Vault off staggered enemies, land with PEN and crit, every third hit staggers again (Might into Hunt).

### E21 Feint and Fall
- **Home card:** Gravestroke | **Weapon:** Dagger | **Axis span:** M (1-axis)
- **Skills:** Feint Step, Crater Drop, Twin Flick, Dash Cut
- **Runes:** Open Wound on Twin Flick, Aftershock on Crater Drop
- **Key nodes:** Close Grip, Spent Fury, Iron Reserve
- **Loop:** Feint Step (`dash_end` -> `evade`) -> Close Grip (`evade` -> `grit`) -> Crater Drop (`grit` -> `dash_end`) -> back to the start
- **Points to assemble (band-4 weapon, cap 50) G / I / V / S:** 24 / 34 / 31 / 22; band 3 at cap 30: 21 / 31 / 31 / 21
- Dagger brawler: feints give grit, grit leaps, every landing sets up the next feint.

### E22 Lantern Runner
- **Home card:** Vowkeeper | **Weapon:** Longbow | **Axis span:** S+G (adjacent)
- **Skills:** Ink Step, Brushwind Leap, Mending Ink, Rallying Cry
- **Runes:** Relay on Ink Step, Shared Ink on Mending Ink
- **Key nodes:** Relay Runner, Moving Lantern, Windwalk, Wind Step
- **Loop:** Ink Step (`hasted` -> `dash_end`) -> Relay Runner (`dash_end` -> `hasted`) -> back to the start
- **Points to assemble (band-4 weapon, cap 50) G / I / V / S:** 28 / 33 / 23 / 18; band 3 at cap 30: 28 / 33 / 23 / 18
- Mobile support archer: dashes beside allies haste both, haste refunds dashes, every 5th dash heals.

### E23 Moonlit Stillness
- **Home card:** Swiftquill | **Weapon:** Longbow | **Axis span:** S+G (adjacent)
- **Skills:** Tracer Shot, Heavy Draw, Snap Shot, Ink Veil
- **Runes:** Gathered Breath on Heavy Draw, Deep Cut on Tracer Shot
- **Key nodes:** Moonlit Arrow, Steady Hearth, Still Breath, Lantern Wick
- **Loop:** Moonlit Arrow (`crit` -> `shielded`) -> Steady Hearth (`shielded` -> `still`) -> Still Breath (`still` -> `crit`) -> back to the start
- **Points to assemble (band-4 weapon, cap 50) G / I / V / S:** 33 / 36 / 26 / 24; band 3 at cap 30: 33 / 33 / 23 / 23
- Crits shield, the shield counts as stillness, stillness guarantees the next crit: a sniper who protects the squad.

### E24 Hoarfrost Shatter
- **Home card:** Inkwright | **Weapon:** Tome/orb | **Axis span:** A+G (opposite)
- **Skills:** Shatter Word, Snare Seal, Hail Well, Frost Lance
- **Runes:** Frostbite on Hail Well, Burst Tip on Frost Lance
- **Key nodes:** Hoarfrost Ground (keystone), Snarecraft, Cold Sight, Cold Margin
- **Loop:** Hoarfrost Ground (`consume` -> `freeze`) -> Shatter Word (`freeze` -> `consume`) -> back to the start
- **Points to assemble (band-4 weapon, cap 50) G / I / V / S:** 39 / 31 / 39 / 41; band 3 at cap 30: 39 / 31 / 39 / 41
- Zones and traps chill; Shatter Word consumes a freeze, the shatter freezes the chilled neighbours for the next Word: a pack-clearing chain on the Prism Bridge. (2026-12-02: the payoff moved from the kill to the consume; kills rarely landed on the Word.)

### E25 Gong and Charge
- **Home card:** Vowkeeper | **Weapon:** Sword & shield | **Axis span:** S (1-axis)
- **Skills:** Bulwark Charge, Taunting Gong, Holding Stance, Ink Veil
- **Runes:** Brush Shield on Bulwark Charge, Keep Away on Holding Stance
- **Key nodes:** Layered Veil, Drawn Ire, Bearing Wall, Shared Tempo
- **Loop:** Bulwark Charge (`ward` -> `guarding`) -> Taunting Gong (`guarding` -> `ward`) -> back to the start
- **Points to assemble (band-4 weapon, cap 50) G / I / V / S:** 34 / 36 / 36 / 36; band 3 at cap 30: 33 / 33 / 33 / 33
- Pure Spirit tank: ward pays the charge, the charge guards, the gong taunts for more ward.

### E26 Open Gate Choir
- **Home card:** Vowkeeper | **Weapon:** Tome/orb | **Axis span:** S (1-axis)
- **Skills:** Stroke Flurry, Rallying Cry, Ink Veil, Binding Thread
- **Runes:** Relay on Stroke Flurry, Shared Ink on Ink Veil
- **Key nodes:** Open Gate (re-designed, no gauge) (keystone), Shared Tempo, Rallying Drill, Layered Veil
- **Loop:** Relay (`cast` -> `ally_cast`) -> Open Gate (re-designed, no gauge) (`ally_cast` -> `ward`) -> Shared Tempo (`ward` -> `hasted`) -> Stroke Flurry (`hasted` -> `cast`) -> back to the start
- **Points to assemble (band-4 weapon, cap 50) G / I / V / S:** 34 / 25 / 27 / 37; band 3 at cap 30: 34 / 24 / 24 / 34
- Squad engine: casts relay to allies, ally casts build ward that every hero can spend as haste. Binding Thread is the build's own ward spender (2026-12-02: the loop had no spender before).

### E27 Iron Hymn
- **Home card:** Gravestroke | **Weapon:** Hammer | **Axis span:** M+S (opposite)
- **Skills:** Ink Cyclone, Anvil Toll, Mending Ink, Taunting Gong
- **Runes:** Brush Shield on Ink Cyclone, Wide Stroke on Anvil Toll
- **Key nodes:** Heart of the Wall (keystone), Penitent Blow, Iron Vigil, Wall of Mercy
- **Loop:** Heart of the Wall (`hit` -> `mend`) -> Penitent Blow (`mend` -> `grit`) -> Ink Cyclone (`grit` -> `hit`) -> back to the start
- **Points to assemble (band-4 weapon, cap 50) G / I / V / S:** 16 / 24 / 16 / 24; band 3 at cap 30: 16 / 24 / 16 / 24
- Gravestroke as a healer-brawler: hits heal from max HP, heals give grit, grit spins longer (Bastion Bridge, opposite pair).

### E28 Blood Cyclone
- **Home card:** Vowkeeper | **Weapon:** Greatsword | **Axis span:** M+S (opposite)
- **Skills:** Ink Cyclone, Crater Drop, Mending Ink, Rallying Cry
- **Runes:** Ink Leech on Ink Cyclone, Wide Stroke on Crater Drop
- **Key nodes:** Blood Ink (keystone), Iron Reserve, Blood Tithe, Living Ink
- **Loop:** Blood Ink (`cast` -> `hurt`) -> Iron Reserve (`hurt` -> `grit`) -> Ink Cyclone (`grit` -> `cast`) -> back to the start
- **Points to assemble (band-4 weapon, cap 50) G / I / V / S:** 34 / 34 / 34 / 34; band 3 at cap 30: 34 / 34 / 34 / 34
- Vowkeeper berserker (v3 build D): casts cost HP, HP lost becomes grit, grit spins; Living Ink heals it back.

### E29 Pinning Reach
- **Home card:** Swiftquill | **Weapon:** Spear | **Axis span:** M+G (adjacent)
- **Skills:** Long Thrust, Clean Stroke, Dash Cut, Rising Stroke
- **Runes:** Hunter's Ink on Long Thrust, Keen Eye on Clean Stroke
- **Key nodes:** Swift Haft, Execution Eye, Trained Eye, Duelist's Rhythm
- **Loop:** Long Thrust (`mark` -> `stagger`) -> Clean Stroke (`stagger` -> `mark`) -> back to the start
- **Points to assemble (band-4 weapon, cap 50) G / I / V / S:** 23 / 33 / 33 / 23; band 3 at cap 30: 23 / 33 / 28 / 18
- Spear duelist: pins stagger, staggered targets are marked by the follow-up, and staggered marked targets are crit.

### E30 Thunder Warden
- **Home card:** Vowkeeper | **Weapon:** Sword & shield | **Axis span:** A+S (adjacent)
- **Skills:** Thunder Seal, Holding Stance, Chain Spark, Ink Veil
- **Runes:** Storm Ink on Chain Spark, Edge Cast on Chain Spark
- **Key nodes:** Storm Warden, Forked Sky, Static Memory
- **Loop:** Storm Warden (`shock` -> `stagger`) -> Thunder Seal (`stagger` -> `shock`) -> back to the start
- **Points to assemble (band-4 weapon, cap 50) G / I / V / S:** 32 / 34 / 34 / 41; band 3 at cap 30: 31 / 31 / 31 / 41
- Shocked enemies that strike the tank are staggered, staggered enemies can't leave the seal (Spirit-Arcana).

### E31 Painted Volley
- **Home card:** Inkwright | **Weapon:** Longbow | **Axis span:** A+G (opposite)
- **Skills:** Scatter Fan, Tracer Shot, Ember Bolt, Cinder Field
- **Runes:** Hunter's Ink on Tracer Shot, Spark on Affliction on Scatter Fan
- **Key nodes:** Painted Arrow, Prismatic Eye, Kindled Page, Glyph Shot
- **Loop:** Hunter's Ink (`hit` -> `mark`) -> Painted Arrow (`mark` -> `ailment`) -> Spark on Affliction (`ailment` -> `cast`) -> Scatter Fan (`cast` -> `hit`) -> back to the start
- **Points to assemble (band-4 weapon, cap 50) G / I / V / S:** 47 / 29 / 47 / 40; band 3 at cap 30: 39 / 21 / 39 / 40
- Marked targets take the element's ailment on crit, ailments fire the triggered fan (Prism Bridge).

### E32 Inlaid Needle
- **Home card:** Inkwright | **Weapon:** Dagger | **Axis span:** A (1-axis)
- **Skills:** Rending Cut, Stroke Flurry, Chain Spark, Venom Nick
- **Runes:** Static on Stroke Flurry, Storm Ink on Rending Cut
- **Key nodes:** Inlaid Edge, Static Memory, Forked Sky
- **Loop:** Static (`hit` -> `shock`) -> Static Memory (`shock` -> `flow`) -> Rending Cut (`flow` -> `hit`) -> back to the start
- **Points to assemble (band-4 weapon, cap 50) G / I / V / S:** 34 / 34 / 41 / 32; band 3 at cap 30: 31 / 31 / 41 / 31
- Inkwright knife-dancer: shocks feed flow, flow crit-cuts, every cut shocks; pure Arcana on a dagger.

### E33 Iron Psalm
- **Home card:** Gravestroke | **Weapon:** Staff | **Axis span:** M+S (opposite)
- **Skills:** Sumi Burst, Mending Ink, Ink Veil, Frost Lance
- **Runes:** Spark on Ally on Sumi Burst, Shared Ink on Mending Ink
- **Key nodes:** Heart of the Wall (keystone), Tidal Mercy, Iron Vigil, Living Ink
- **Loop:** Heart of the Wall (`hit` -> `mend`) -> Tidal Mercy (`mend` -> `energy`) -> Spark on Ally (`energy` -> `cast`) -> Sumi Burst (`cast` -> `hit`) -> back to the start
- **Points to assemble (band-4 weapon, cap 50) G / I / V / S:** 45 / 39 / 37 / 51; band 3 at cap 30: 41 / 39 / 34 / 44
- Gravestroke with a staff as a big-HP healer (v3 build E): heals charge a triggered burst whose hits heal again.

### E34 Tidal Hearth
- **Home card:** Vowkeeper | **Weapon:** Greatsword | **Axis span:** M+S (opposite)
- **Skills:** Tidal Sweep, Wide Reap, Taunting Gong, Ink Veil
- **Runes:** Undertow on Wide Reap, Provoke on Tidal Sweep
- **Key nodes:** Hewing Grip, Answering Blow, Drawn Ire, Bearing Wall
- **Loop:** Taunting Gong (`guarding` -> `taunted`) -> Tidal Sweep (`taunted` -> `gathered`) -> Wide Reap (`gathered` -> `hit`) -> Provoke (`hit` -> `guarding`) -> back to the start
- **Points to assemble (band-4 weapon, cap 50) G / I / V / S:** 33 / 34 / 34 / 34; band 3 at cap 30: 33 / 33 / 33 / 33
- Greatsword tank: taunted enemies are pulled further, the reap cashes the pack, Provoke keeps the guard up (Spirit into Might).

### E35 One Hue Pyre
- **Home card:** Inkwright | **Weapon:** Staff | **Axis span:** A+G (opposite)
- **Skills:** Ember Bolt, Ebb Cut, Chain Spark, Cinder Field
- **Runes:** Ember Ink on Ebb Cut, Kindle on Ember Bolt
- **Key nodes:** One Hue (keystone), Kindled Page, Trained Eye, Cold Margin
- **Loop:** Ember Bolt (`mark` -> `burn`) -> One Hue (`burn` -> `chill`) -> Ebb Cut (`chill` -> `hit`) -> Trained Eye (`hit` -> `mark`) -> back to the start
- **Points to assemble (band-4 weapon, cap 50) G / I / V / S:** 34 / 34 / 34 / 34; band 3 at cap 30: 34 / 34 / 34 / 34
- One Hue makes every burn count as chill and shock, so frost and storm consumers cash a pure fire build; Trained Eye (Grace) keeps marking.

### E36 Quicksilver Dance
- **Home card:** Swiftquill | **Weapon:** Dagger | **Axis span:** S+G (adjacent)
- **Skills:** Venom Nick, Feint Step, Ink Step, Vein Needle
- **Runes:** Venom on Venom Nick, Gathered Breath on Vein Needle
- **Key nodes:** Quicksilver (keystone), Wind Step, Loose String, Lifted Step
- **Loop:** Quicksilver (`evade` -> `cast`) -> Venom Nick (`cast` -> `evade`) -> back to the start
- **Points to assemble (band-4 weapon, cap 50) G / I / V / S:** 29 / 39 / 34 / 29; band 3 at cap 30: 29 / 39 / 34 / 29
- Each evade refreshes the shortest cooldown; each refreshed Venom Nick evades again (ICD 3 s). Grace into Wayfarer. (2026-12-02: Twin Charge needs base cooldown >= 10 s and no dagger skill here has one; Gathered Breath on Vein Needle replaces it.)

### E37 Last Light Hunt
- **Home card:** Swiftquill | **Weapon:** Sword & shield | **Axis span:** M+G (adjacent)
- **Skills:** Stroke Flurry, Rending Cut, Dash Cut, Ink Step
- **Runes:** Open Wound on Rending Cut, Ink Leech on Stroke Flurry
- **Key nodes:** Last Light (keystone), Blood on the Run, Headhunter, Opened Veins
- **Loop:** Stroke Flurry (`hasted` -> `flow`) -> Rending Cut (`flow` -> `bleed`) -> Blood on the Run (`bleed` -> `hasted`) -> back to the start
- **Points to assemble (band-4 weapon, cap 50) G / I / V / S:** 34 / 42 / 32 / 32; band 3 at cap 30: 34 / 39 / 29 / 29
- Below 40% HP Last Light counts as haste; hasted flurries build flow, flow cuts bleed, bleeding kills haste again. The shield keeps blocks available.

### E38 Long Draw Sniper
- **Home card:** Swiftquill | **Weapon:** Longbow | **Axis span:** A+G (opposite)
- **Skills:** Tracer Shot, Heavy Draw, Drawn Line, Quill Rain
- **Runes:** Pierce on Drawn Line, Frost Ink on Tracer Shot
- **Key nodes:** Long Draw (keystone), Steady Focus, Cold Eye, Still Breath
- **Loop:** Long Draw (`hit` -> `mark`) -> Drawn Line (`mark` -> `hit`) -> back to the start
- **Points to assemble (band-4 weapon, cap 50) G / I / V / S:** 34 / 34 / 34 / 34; band 3 at cap 30: 34 / 34 / 34 / 34
- Long shots mark, the line pierces every marked enemy first; Quill Rain chills packs for Cold Eye. Pure Grace plus one Arcana node.

### E39 Unwavering Breaker
- **Home card:** Swiftquill | **Weapon:** Hammer | **Axis span:** M+G (adjacent)
- **Skills:** Anvil Toll, Mountain Fall, Rising Stroke, Clean Stroke
- **Runes:** Crack Armour on Mountain Fall, Heavy Hand on Anvil Toll
- **Key nodes:** Unwavering Brush (keystone), Weak Point, Split Plate, Swift Haft
- **Loop:** Split Plate (`stagger` -> `broken`) -> Anvil Toll (`broken` -> `stagger`) -> back to the start
- **Points to assemble (band-4 weapon, cap 50) G / I / V / S:** 34 / 44 / 34 / 34; band 3 at cap 30: 34 / 44 / 34 / 34
- Crit gear becomes PEN (Unwavering Brush, cannot crit); staggered targets break, broken targets ring twice under the anvil and stagger again. Grace card, hammer, Might nodes.

### E40 Patient Zone
- **Home card:** Inkwright | **Weapon:** Tome/orb | **Axis span:** A+S (adjacent)
- **Skills:** Hail Well, Lantern Ground, Ink Orb, Cinder Field
- **Runes:** Gathered Breath on Ink Orb, Lingering Ink on Hail Well
- **Key nodes:** Patient Brush (keystone), Steeping Ink, Cold Comfort, Bloomcaster
- **Loop:** Lantern Ground (`chill` -> `mend`) -> Steeping Ink (`mend` -> `chill`) -> back to the start
- **Points to assemble (band-4 weapon, cap 50) G / I / V / S:** 29 / 19 / 20 / 30; band 3 at cap 30: 29 / 19 / 19 / 29
- Healing ground in chilled packs heals more; heals apply the last element (frost) to everything in the zone. Patient Brush makes the caster count as still inside it for Gathered Breath.

## 4. Estimator used for the point columns (temporary)
- Region graph: start -> own core 5; core <-> rim hybrid 5 (connector); start -> bridge 7; bridge -> Still Pool 4;
  foreign starts are walls. An engine pays the travel to every region holding one of its key nodes (greedy Steiner:
  nearest region first) + 2 points per notable + 3 per keystone (the node and its lead-in small).
- Attributes gained per step follow `phase1_tree.md` section 0 (core walk +14 own, connector +5 to both, bridge half +8
  to both, notable +10 own / +5 to both in hybrids). A missing attribute for the weapon tier or a gated skill is filled at
  4 per point in a visited core, 2 in a visited hybrid; otherwise the walk extends to that axis.
- Known simplifications: no spacing between notables inside a region, no Inkstones, Insight points 0, regions treated as
  fully connected inside. The Phase 1 build lab replaces this with real shortest paths on `tree.json`.

## 5. Automated diversity test (spec for code, Phase 1)
A headless `tests/test_build_engines.gd` over `data/build/` (pure `logic/build/` code: no nodes, no sims).
1. **Hook graph.** Pieces = skills, runes, tree notables/keystones (gear procs later). Each piece declares `consumes`
   and `produces` (data fields, closed vocabulary). Fight-raised events (`hit`, `crit`, `kill`, `cast`, `evade`,
   `block`, `hurt`, `wave_start`, `dash_end`, `low_hp`, `near_ally`, `still`) also have a virtual producer "fight".
   Edge A -> B when `A.produces` and `B.consumes` share a hook.
2. **Vocabulary and coverage:** every hook used is known; per enemy state / hero state / resource >= 3 producers and >= 3
   consumers over >= 2 layers and >= 2 axes (grammar section 3). Failures name the hook.
3. **Loop enumeration:** simple cycles of length 2-5 in the piece graph, restricted to legal loadouts: <= 4 skills that
   one weapon family can hold; <= 3 runes per skill, one per category, `needs` satisfied after earlier runes; triggered
   skills raise no triggers. Engine signature = sorted set of hooks in the cycle + the set of keystones. Count distinct
   signatures. **Lock:** >= 30, >= 6 two-axis, >= 2 opposite-axis.
4. **Reachability within budget:** per card start, the minimum points to allocate all tree pieces of a cycle and meet the
   attribute requirements of its skills and of the weapon at the band of the tested cap (shortest paths on the real
   graph, greedy Steiner; budgets 57 at cap 50, 34 at cap 30). **Lock:** every card >= 15 engines at cap 50 and >= 10 at
   cap 30; no card's reachable engines are all single-axis.
5. **Weapon spread:** each of the 8 weapon families appears in >= 4 reachable engines, spanning >= 3 axes.
6. **Dominance:** share of each piece across distinct engines; **fail above 25%** (meta-connector); **warn** on any hook
   with a single consumer or single producer piece (tax risk). Plain support skills with no loop role are excluded.
7. **Effective diversity:** exp(Shannon entropy) over engine families (signature without keystones), printed by the test;
   a data change that lowers it by more than 15% fails until the new value is approved.
8. **Keystone check:** for each keystone, cycles(with it) minus cycles(without it) is non-empty.
9. **Catalogue fixture:** the 40 engines above become `data/build/engines_catalogue.json` (ids, pieces, loop). Each must
   keep validating (pieces exist, requirements met, loop closes); a content change that breaks one fails with the
   engine name, so designers see which build they removed.
Runtime budget: under 2 s headless (cycle length <= 5, pieces pre-filtered by weapon family). No win-rate or balance
sweeps in this test.
