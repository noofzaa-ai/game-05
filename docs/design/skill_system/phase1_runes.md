# Phase 1 content: runes in the connection grammar (61)

Combat designer, 2026-12-01. Design only. Hook and attribute ids: `phase1_connection_grammar.md`. Based on the v1 rune
table (`design_v1.md` §4.6) + v2's Edge Cast / Fletched Spell, re-expressed as hooks, with one swap (Quick Hand out,
Spark on Consume in) so the rune layer has a consumer for the `consume` event. Numbers are placeholders.

## 0. Rules (unchanged from v1/v2 unless stated)
- 7 categories, applied in the fixed order Shape -> Element -> Power/Tempo -> Affliction -> Ward -> Trigger; at most
  one rune per category per skill; max 3 runes per skill (4th only from the Glass Scroll / Single Stroke keystones).
- **Ink** per card: cap `4 + floor(level x 0.4)` (24 at L50) + tree bonuses. Rune cost 1-3 Ink. Ink is the loadout
  budget that forces a choice *between* connections (grammar §5).
- **Price contract** (v1 §4.3): >= 25% more damage carries a restriction and costs 2 Ink; added hits lower per-hit
  damage; Ward runes always cost something; Legend runes squad-unique with a felt cost.
- **New: attribute requirement by tier.** Each rune has one **rune attribute** (column Attr). Tier I: none. Tier II:
  15 of that attribute. Tier III: 35. Legend runes need two attributes (30 + 15). A rune socketed above the hero's
  attribute works at the highest tier the hero meets (never switches off). This makes runes pull a build toward an axis:
  a Might card that wants Tier III Frostbite must bring 35 Wit (grammar §6).
- **Hooks:** `Adds` = hooks the rune makes the skill produce; `Reads` = hooks it consumes; `Changes` = conversions or
  counts-as it applies. Each rune touches at most 2 hooks (readability, grammar §8).
- `needs_kit` only on Edge Cast and Fletched Spell (runes never otherwise read the kit).

Verb share: 45 of 55 standard runes (82%) add, read or change a hook; 10 are pure-number (`chain`, `pierce`, `volley`,
`wide_stroke`, `heavy_hand`, `steady_hand`, `keen_eye`, `deep_cut`, `finisher`, `giant_slayer`: 18%, under the 1/3
ceiling).

## 1. Shape (12) — attribute default Flick
| id | Name | Needs | Reads | Adds / Changes | Effect (T1/T2/T3) | Price | Ink | Attr |
|---|---|---|---|---|---|---|---|---|
| `fork` | Fork | projectile | `hit` | `gathered`(splits into a pack) | on first hit splits in 2 (T3: 3); split pieces 30/25/20% less | less per hit | 1 | Flick |
| `chain` | Chain | projectile, hitscan | `hit` | - | jumps to 1/2/3 more within 5 m, 15% less per jump | falloff | 1 | Flick |
| `pierce` | Pierce | projectile, hitscan, line | - | - | passes 1/2/all | - | 1 | Flick |
| `volley` | Volley | projectile, hitscan | - | - | +2 projectiles 30° fan, 25/20/15% less each | less per hit | 2 | Flick |
| `boomerang` | Boomerang | projectile | `mark` | - | returns and hits again (50/60/100%); return always hits marked targets first | longer travel | 1 | Flick |
| `burst_tip` | Burst Tip | projectile, hitscan | `hit` | +tag `area` | bursts r1.5/2/2.5 for 50% | - | 2 | Wit |
| `wide_stroke` | Wide Stroke | area, nova, melee, zone | - | - | radius +30/40/50% | 10% less | 1 | Weight |
| `narrow_stroke` | Narrow Stroke | area, nova, ground, zone | `gathered` | - | radius -35%, 35/45/55% more; vs gathered no radius loss | small area | 1 | Weight |
| `aftershock` | Aftershock | area, ground, leap, heavy | `stagger` | `stagger` | second ring 0.5 s later x1.5 radius, 40/50/60%; hits staggered enemies for double | - | 2 | Weight |
| `lingering_ink` | Lingering Ink | area, ground, nova | - | +tag `zone`, `still`(standing in it counts as still) | leaves a pool 2/3/4 s, 15%/s, slows 20% | - | 2 | Heart |
| `edge_cast` | Edge Cast | spell + (projectile or hitscan); kit melee | - | +tag `melee`; spell part released by a swing, triggers `hit` on the swing | spell fires from the blade at 2.5 m; 25/30/35% more | range 2.5 m | 1 | Weight |
| `fletched_spell` | Fletched Spell | spell + projectile; kit bow | - | +tag `attack` (adds a phys arrow part 40% beside the spell part) | spell flies as an arrow, range +30% | 15% less, no area in flight | 1 | Flick |

## 2. Element (6) — attribute Wit
| id | Name | Needs | Reads | Adds / Changes | Effect | Price | Ink | Attr |
|---|---|---|---|---|---|---|---|---|
| `ember_ink` | Ember Ink | damaging | - | convert -> fire; `burn` 15% free chance | converts 50/75/100% to fire | fire-resist foes | 1 | Wit |
| `frost_ink` | Frost Ink | damaging | - | convert -> frost; `chill` 15% | 50/75/100% to frost | same | 1 | Wit |
| `storm_ink` | Storm Ink | damaging | - | convert -> storm; `shock` 15% | 50/75/100% to storm | same | 1 | Wit |
| `blight_ink` | Blight Ink | damaging | - | convert -> blight; `poison` 15% | 50/75/100% to blight | same | 1 | Wit |
| `twin_hue` | Twin Hue | fire, frost, storm, blight | `ailment` | gain 25/30/35% as a second element | two-colour VFX; second element's ailment only on targets already afflicted | - | 2 | Wit |
| `bleach` | Bleach | fire, frost, storm, blight | `hexed` | - | element_pen 15/25; T3: vs hexed ignores all resist of the main element (not immunity) | - | 2 | Wit |

## 3. Power (8) — attribute default Weight
| id | Name | Needs | Reads | Adds / Changes | Effect | Price | Ink | Attr |
|---|---|---|---|---|---|---|---|---|
| `heavy_hand` | Heavy Hand | attack | - | - | 35/42/50% more on phys parts | no conversion (stays neutral) | 2 | Weight |
| `steady_hand` | Steady Hand | damaging | - | - | 30/35/40% more | cannot crit (PEN path only) | 2 | Weight |
| `keen_eye` | Keen Eye | damaging | - | - | +10/15/20 crit_rate | 20% less crit_damage | 1 | Flick |
| `deep_cut` | Deep Cut | damaging | - | - | +60/80/100 crit_damage | 30% less crit_rate | 1 | Flick |
| `finisher` | Finisher | damaging | - | - | 60/80/100% more vs < 35% HP | 15% less vs others | 1 | Flick |
| `giant_slayer` | Giant Slayer | damaging | - | - | 30/40/50% more vs boss/elite | 20% less vs normals | 1 | Weight |
| `crowd_breaker` | Crowd Breaker | area, nova, zone | `gathered` | - | 8% more per extra enemy (cap 48/56/64%) | 20% less on one | 1 | Weight |
| `exploit` | Exploit | damaging | any enemy state | `consume` | 40/50/60% more vs a target in any state; consumes it | uses up allies' setup | 2 | Wit |

## 4. Tempo (6) — attribute default Flick
| id | Name | Needs | Reads | Adds / Changes | Effect | Price | Ink | Attr |
|---|---|---|---|---|---|---|---|---|
| `echo` | Echo | damaging, not triggered | - | `hit` x2 | repeats 0.4 s later at 60/70/80%; T3 re-aims | cooldown +30% | 2 | Flick |
| `gathered_breath` | Gathered Breath | damaging | `still` | - | 0.5 s visible wind-up, 40/50/60% more; no wind-up while still | slower, interruptible | 1 | Weight |
| `twin_charge` | Twin Charge | base cooldown >= 10 s | `flow` | - | 2 charges; spending 2 flow refills a charge | each charge 40% slower | 2 | Flick |
| `opening_stroke` | Opening Stroke | any | `wave_start` | - | ready at wave start, first cast 40/60/80% more | - | 1 | Flick |
| `delayed_seal` | Delayed Seal | damaging + (single, melee or projectile) | - | `consume`(the seal), `stagger` on burst | seal bursts 1.5 s later for 50/65/80% of the hit, staggers | - | 1 | Wit |
| `relay` | Relay | any | `cast` | `ally_cast` | the next ally skill within 2 s deals 20/25/30% more (link line) | - | 1 | Heart |

## 5. Affliction (9) — attribute default Wit
| id | Name | Needs | Reads | Adds / Changes | Effect | Price | Ink | Attr |
|---|---|---|---|---|---|---|---|---|
| `kindle` | Kindle | damaging | - | `burn`, `ailment` | burn 40/55/70% of hit over 3 s | - | 1 | Wit |
| `frostbite` | Frostbite | damaging | - | `chill`, `freeze` | chill; 3 chills in 4 s freeze 1 s (T3 1.5 s) | - | 1 | Wit |
| `static` | Static | damaging | - | `shock`, `ailment` | shock: +10/15/20% damage taken 3 s | - | 1 | Wit |
| `open_wound` | Open Wound | attack | - | `bleed`, `ailment` | bleed 50/65/80% over 4 s, doubled while target moves | - | 1 | Flick |
| `venom` | Venom | damaging | - | `poison`, `ailment` | poison stack (max 5/7/10), 30% of hit over 4 s | slow ramp | 1 | Flick |
| `crack_armour` | Crack Armour | melee, heavy, attack | - | `broken` | DEF/MDEF -40% 4 s; T3 also -15 element resist | - | 1 | Weight |
| `jolt` | Jolt | melee, heavy, area | - | `stagger` | stun 0.3 s + stagger (control immunity applies) | - | 2 | Weight |
| `hunters_ink` | Hunter's Ink | projectile, hitscan, single | - | `mark` | first hit marks; squad 15% more vs it; pilots prefer it | 1 mark per card | 1 | Flick |
| `undertow` | Undertow | area, nova, ground | - | `gathered` | pulls 2/2.5/3 m before the hit | 0.2 s longer cast | 2 | Heart |

## 6. Ward (7) — attribute default Heart
| id | Name | Needs | Reads | Adds / Changes | Effect | Price | Ink | Attr |
|---|---|---|---|---|---|---|---|---|
| `ink_leech` | Ink Leech | damaging | `low_hp` | `mend`(self) | heals 3/4/5% of damage; doubled while low_hp | 10% less | 1 | Heart |
| `brush_shield` | Brush Shield | any | - | `shielded`, `ward` | on cast shield 6/8/10% max HP; T3 +1 ward | cooldown +15% | 1 | Heart |
| `provoke` | Provoke | melee, area, nova | - | `taunted`, `guarding` | hits taunt 2 s | +10% damage taken while taunting | 1 | Weight |
| `dull_edge` | Dull Edge | damaging | - | `hexed` | hits weaken (enemy damage -20/25/30%) 3 s = a hex | 10% less | 1 | Heart |
| `shared_ink` | Shared Ink | buff, shield, heal, ally, warcry | `near_ally` | `mend` | also reaches 1/2/all allies within 6 m at 50/60/70% | cooldown +20% | 2 | Heart |
| `clear_water` | Clear Water | buff, ally, nova, heal, shield | `mend` | - | when the heal/shield lands it removes 1 debuff/control; T3 1 s control immunity | - | 1 | Heart |
| `keep_away` | Keep Away | melee, nova, area, projectile | - | `stagger` (on wall impact) | knockback 2/2.5/3 m | 10% less | 1 | Weight |

## 7. Trigger (7) — attribute Wit (the skill becomes `triggered`; Energy meter, needed = 100 x clamp(cd/10, 0.6, 2.5))
| id | Name | Needs | Reads (Energy gain) | Adds | Ink | Attr |
|---|---|---|---|---|---|---|
| `on_crit` | Spark on Crit | not movement | `crit`: 10 x target weight | `energy`, `cast` | 2 | Flick |
| `on_evade` | Spark on Evade | not movement | `evade` 40 (`block` counts if Steady Mirror keystone) | `energy`, `cast` | 2 | Flick |
| `on_kill` | Spark on Kill | not movement | `kill` 35 | `energy`, `cast` | 2 | Weight |
| `on_affliction` | Spark on Affliction | not movement | `ailment` 8 per target | `energy`, `cast` | 2 | Wit |
| `on_hurt` | Spark on Hurt | not movement | `hurt` 200 x dmg/maxHP | `energy`, `cast` | 2 | Heart |
| `on_ally_cast` | Spark on Ally | not movement | `ally_cast` 15 | `energy`, `cast` | 2 | Heart |
| `on_consume` | Spark on Consume (new) | not movement | `consume` 30 (any of your or an ally's consumes within 6 m) | `energy`, `cast` | 2 | Wit |
Tier scaling: Energy x1.0 / 1.25 / 1.5; T3 refunds 20 Energy. Hard rules kept: triggered casts never raise trigger
events, min interval 1 s, triggered casts 20% less.

## 8. Legend (6, one per squad, boss-only, Ink 3, no tiers, counts as its category)
| id | Cat | Name | Reads | Adds / Changes | Effect | Price | Attr req |
|---|---|---|---|---|---|---|---|
| `thousand_strokes` | Shape | Thousand Strokes | `hit` | - | projectiles fork, chain and pierce once each | cooldown x2 | Flick 30 + Wit 15 |
| `endless_echo` | Tempo | Endless Echo | - | `hit` x4 | repeats 3 times at 50% | +6 s cooldown | Flick 30 + Weight 15 |
| `spreading_rot` | Affliction | Spreading Rot | `kill` | `ailment` (spread r4) | ailments of a dying enemy spread | hits 25% less | Wit 30 + Flick 15 |
| `prism` | Element | Prism | - | `burn`, `chill`, `shock` at 50% | splits evenly fire/frost/storm | no further conversion | Wit 30 + Heart 15 |
| `chorus` | Trigger | Chorus | `energy` | `cast` (next slot skill too) | trigger also fires the next slot | Energy x1.5 | Wit 30 + Weight 15 |
| `last_seal` | Ward | Last Seal | `low_hp` (ally, lethal) | `mend`, `shielded` | once per wave saves an ally at 1 HP by casting on them | cooldown x2 | Heart 30 + Flick 15 |

## 9. Summary tables

Per category: Shape 12, Element 6, Power 8, Tempo 6, Affliction 9, Ward 7, Trigger 7 = **55 standard** + **6 Legend =
61**.

Rune attribute spread (standard 55): Flick 17, Wit 14, Weight 14, Heart 10 (Heart's runes are support-side; Heart
also gates 3 skills, shields and the support Confluences). Legend primary: Flick 2, Wit 3, Heart 1; secondary covers all 4.

Hook role of runes (standard): producers of enemy states 19 (burn, chill, freeze, shock, poison, bleed, broken, stagger
x3, mark, gathered x2, taunted, hexed x2, + element free chances), consumers 13 (`gathered` x2, `stagger`, `mark`,
`hexed`, `still`, `flow`, `low_hp`, `hurt`, `wave_start`, `ailment`, `hit`, any-state via Exploit), triggers 7 (each
consumes one event and produces `energy` + `cast`).

Phase 1 subset (20): `fork`, `pierce`, `volley`, `wide_stroke`, `aftershock`, `edge_cast`, `fletched_spell`,
`ember_ink`, `frost_ink`, `storm_ink`, `steady_hand`, `keen_eye`, `exploit`, `echo`, `frostbite`, `crack_armour`,
`hunters_ink`, `brush_shield`, `on_crit`, `on_consume`. Every subset rune is used by >= 1 engine in
`phase1_engines.md` §3.
