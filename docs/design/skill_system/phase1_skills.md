# Phase 1 content: v1 skill pool (50 skills)

Combat designer, 2026-12-01. Design only (no code, no data). Hook ids, attribute ids and rules come from
`phase1_connection_grammar.md`; read that first. All numbers are placeholders until scripted sims and the Boss's play.
Names are our own (ink theme); old zorx skill names are not reused except where noted as ours.

## 0. Rules every skill follows
- **Skill = delivery + 1-2 damage parts (or a buff) + tags + hooks + requirement.** A part has its own stat set:
  `phys` = ATK, PEN vs DEF (attack parts), `mag` = MATK, MPEN vs MDEF (spell parts). A skill with both resolves each part
  with its own set (Boss 2026-12-01). Data shape proposal: `parts: [{set, power, split, ailments}]`; the current Phase 0
  code resolves a dual-tag hit as one hit with `dual_set: higher` -> open item O1 in `phase1_plan.md`.
- **Element** = neutral / fire / frost / storm / blight (physical is a set, not an element). A neutral attack part is a
  plain physical hit; a neutral spell part is pure magic.
- **Hooks:** every skill lists `consumes` (>= 1) and `produces` (>= 2 outputs counting tags is not enough: at least 1
  event/state/resource beyond tags). Max 4 listed hooks per skill (readability). Hooks shown here are the skill's own;
  runes add more.
- **Weapon requirement (`requires`)** names what the body holds, never a card. Values: `none`, `weapon` (adaptive),
  `melee`, `two_hand`, `one_hand`, `shield`, `light`, `reach`, `blunt`, `bow`, `focus`. Kit -> requirement tags
  (proposal for `data/build/kits.json`; the four new tags `one_hand`, `light`, `reach`, `blunt` are a reviewed vocab
  change in Phase 2 when the new weapons arrive):

| Weapon (family id) | Kit tags | Status |
|---|---|---|
| Sword & shield (`blade`) | melee, one_hand, shield | now |
| Greatsword (`greatsword`) | melee, two_hand | now |
| Longbow (`longbow`) | bow | now |
| Staff (`magic`) | focus | now |
| Dual daggers (`dagger`) | melee, one_hand, light, dual_wield | later |
| Spear (`spear`) | melee, two_hand, reach | later |
| Hammer (`hammer`) | melee, two_hand, blunt | later |
| Tome / orb (`tome`) | focus | later |

- **Adaptive (`weapon`) skills** resolve per kit: physical kits -> `attack` part, `phys` set, kit delivery (arc, thrust,
  arrow); focus kits -> `spell` part, `mag` set, ink bolt. Runes and nodes see the resolved tags.
- **Attribute requirement** (`req`): 12 skills need an attribute threshold (Weight / Wit / Flick / Heart, grammar §6).
  The others need nothing, so a new card can try any skill its weapon allows.
- **AI shape note** = what the generic pilot score needs to know (grammar §9 derives the rest from hooks).
- Cooldowns, power and radii are placeholders; the Phase 0 caps (hits per cast 24, projectiles 12, cooldown floor 1 s)
  apply.

Hook legend (full list in the grammar): events `hit crit kill cast evade block hurt ailment consume ally_cast mend
dash_end wave_start`; enemy states `burn chill freeze shock poison bleed mark broken stagger gathered hexed taunted`;
hero states `still low_hp shielded guarding hasted near_ally`; resources `grit flow ward energy`.

## 1. The pool

### 1.1 Adaptive attacks (`requires: weapon`, every kit) — 5
| # | id | Name | Req attr | Parts (set) | Element | Delivery | Tags | Consumes | Produces | AI shape note |
|---|---|---|---|---|---|---|---|---|---|---|
| 1 | `clean_stroke` | Clean Stroke | - | 1 (phys; mag on focus) | neutral | kit single (arc 60° / arrow / bolt) | attack, single | `stagger` | `hit`, `mark` | single-target opener; prefers staggered target (strikes twice) |
| 2 | `stroke_flurry` | Stroke Flurry | - | 1 (phys/mag), 4 hits | neutral | kit multi-hit | attack, single | `hasted` | `hit`, `flow` | fast filler; +2 hits while hasted; every 4th hit gives 1 flow |
| 3 | `rising_stroke` | Rising Stroke | - | 1 | neutral | kit short arc / lobbed shot / rising bolt | attack, area | `gathered` | `stagger` | hits all gathered enemies; use when >= 3 grouped |
| 4 | `ebb_cut` | Ebb Cut | - | 2: cut (phys) + rime burst (mag) | neutral + frost | kit single | attack, spell, single | `chill` | `freeze`, `consume` | consumes chill on target: 40% more and freezes it; hold if no chilled target and a chiller is ready <= 2 s |
| 5 | `drawn_line` | Drawn Line | - | 1 | neutral | kit line 6 m (wave / piercing arrow / beam) | attack, line | `mark` | `bleed`, `hit` | pierces all marked enemies first; aim along the most enemies |

### 1.2 Melee attacks (`requires: melee`: sword&shield, greatsword, dagger, spear, hammer) — 5
| # | id | Name | Req attr | Parts | Element | Delivery | Tags | Consumes | Produces | AI shape note |
|---|---|---|---|---|---|---|---|---|---|---|
| 6 | `crater_drop` | Crater Drop | - | 1 phys | neutral | leap 7 m + area r2.5 | attack, melee, leap, area, heavy | `grit` | `stagger`, `dash_end` | engage: leap to densest cluster; spends all grit for +0.3 m radius each |
| 7 | `rending_cut` | Rending Cut | - | 1 phys | neutral | arc 150° r3 | attack, melee, area | `flow` | `bleed`, `hit` | spend up to 3 flow: +15 crit_rate each; bleed doubled while enemy moves |
| 8 | `riposte` | Riposte | - | 1 phys | neutral | counter-strike r2.5 | attack, melee, counter, single | `block`, `evade` | `broken` | readied stance: fires within 1 s after a block or evade; pilot casts it when an enemy windup targets this hero |
| 9 | `tidal_sweep` | Tidal Sweep | - | 1 phys | neutral | arc 200° r3, pull 2 m | attack, melee, area, control | `taunted` | `gathered` | pulls; taunted enemies are pulled 2 m further; use when >= 2 in arc |
| 10 | `dash_cut` | Dash Cut | - | 1 phys | neutral | dash 6 m line | attack, melee, dash, movement, line | `bleed` | `dash_end`, `hit` | dashes to a bleeding enemy (+40% vs it); also an escape |

### 1.3 Two-handed attacks (`requires: two_hand`: greatsword, spear, hammer) — 3
| # | id | Name | Req attr | Parts | Element | Delivery | Tags | Consumes | Produces | AI shape note |
|---|---|---|---|---|---|---|---|---|---|---|
| 11 | `mountain_fall` | Mountain Fall | Weight 25 | 1 phys | neutral | overhead single r1.5 | attack, melee, heavy, single | `stagger` | `broken`, `consume` | consumes stagger: x2 damage + 0.6 s stun; hold <= 2 s for a staggerer |
| 12 | `wide_reap` | Wide Reap | - | 1 phys | neutral | arc 220° r3.5 | attack, melee, area, heavy | `gathered` | `hit`, `grit` | +8% per enemy hit (cap 48%); 1 grit per 2 enemies hit, at least 1 when the target is gathered (2026-12-02) |
| 13 | `ink_cyclone` | Ink Cyclone | Weight 25 | 1 phys, pulses | neutral | channel spin 2.5 s r2.5, moves | attack, melee, area, duration, movement | `grit` | `bleed`, `hit` | each grit spent adds 0.5 s; pilot channels into the densest group |

### 1.4 One-handed attacks (`requires: one_hand`: sword&shield, dagger) — 2
| # | id | Name | Req attr | Parts | Element | Delivery | Tags | Consumes | Produces | AI shape note |
|---|---|---|---|---|---|---|---|---|---|---|
| 14 | `twin_flick` | Twin Flick | Flick 15 | 1 phys, 2 hits | neutral | thrust x2 r2 | attack, melee, single | `mark` | `crit`, `flow` | +25 crit_rate vs marked; each crit gives 1 flow |
| 15 | `feint_step` | Feint Step | - | 1 phys | neutral | sidestep 3 m + strike from behind | attack, melee, movement, dash | `dash_end` | `evade`, `dash_end` | dodge-attack; right after another dash/leap the strike is from behind (+30 crit_rate) |

### 1.5 Shield attacks (`requires: shield`: sword&shield) — 3
| # | id | Name | Req attr | Parts | Element | Delivery | Tags | Consumes | Produces | AI shape note |
|---|---|---|---|---|---|---|---|---|---|---|
| 16 | `bulwark_charge` | Bulwark Charge | - | 1 phys | neutral | dash 6 m, shove | attack, melee, dash, movement, control | `ward` | `stagger`, `dash_end`, `guarding` | engage/peel: charge the enemy on the backline; spend 1 ward: shield 6% on impact; guards 1 s after impact |
| 17 | `holding_stance` | Holding Stance | - | 1 phys (counters) | neutral | self stance 2 s, counters r2 | melee, counter, taunt, self, duration | `shielded` | `block`, `taunted`, `guarding` | defend role: use when threat on self/allies is high; counters x1.5 while shielded |
| 18 | `skipping_shield` | Skipping Shield | Heart 20 | 1 phys | neutral | thrown, chains 3 | attack, projectile, single | `gathered` | `stagger`, `hit` | +1 chain per gathered enemy; ranged option for the shield kit |

### 1.6 Dagger attacks (`requires: light`) — 2 (later weapon)
| # | id | Name | Req attr | Parts | Element | Delivery | Tags | Consumes | Produces | AI shape note |
|---|---|---|---|---|---|---|---|---|---|---|
| 19 | `venom_nick` | Venom Nick | - | 1 phys | blight 30% | cut + backstep 3 m | attack, melee, movement, ailment | `hasted` | `poison`, `evade` | hit-and-run; 2 poison stacks while hasted |
| 20 | `vein_needle` | Vein Needle | Flick 25 | 1 phys | neutral | thrust single | attack, melee, single | `poison` | `consume`, `crit` | consumes all poison stacks: +10 crit_rate and +20% per stack; hold until >= 4 stacks |

### 1.7 Spear attacks (`requires: reach`) — 2 (later weapon)
| # | id | Name | Req attr | Parts | Element | Delivery | Tags | Consumes | Produces | AI shape note |
|---|---|---|---|---|---|---|---|---|---|---|
| 21 | `long_thrust` | Long Thrust | - | 1 phys | neutral | line 5 m, pierce | attack, melee, line | `mark` | `stagger`, `hit` | pins (staggers) the last enemy hit; marked enemies count as first in line |
| 22 | `vaulting_spear` | Vaulting Spear | - | 1 phys | neutral | vault back 5 m + sweep | attack, melee, movement, leap | `stagger` | `evade`, `dash_end` | escape; vaulting off a staggered enemy resets 50% of its cooldown |

### 1.8 Hammer attacks (`requires: blunt`) — 2 (later weapon)
| # | id | Name | Req attr | Parts | Element | Delivery | Tags | Consumes | Produces | AI shape note |
|---|---|---|---|---|---|---|---|---|---|---|
| 23 | `anvil_toll` | Anvil Toll | Weight 20 | 2: slam (phys) + ringing pulse (mag) | neutral + storm | area r3 + pulse r5 | attack, spell, melee, area, nova, heavy | `broken` | `shock`, `stagger` | broken enemies in the slam ring twice; use when >= 3 in r3 |
| 24 | `sundering_peal` | Sundering Peal | - | 2: blow (phys) + echo 1 s later (mag) | neutral + storm | single + delayed area r2 | attack, spell, melee, heavy | `shock` | `broken`, `hit` | the echo deals 50% more to shocked targets; good on bosses |

### 1.9 Bow attacks (`requires: bow`) — 5
| # | id | Name | Req attr | Parts | Element | Delivery | Tags | Consumes | Produces | AI shape note |
|---|---|---|---|---|---|---|---|---|---|---|
| 25 | `scatter_fan` | Scatter Fan | - | 1 phys | neutral | 5 arrows 40° fan | attack, projectile, area | `burn` | `bleed`, `hit` | close-mid range; arrows through a burning enemy catch fire (+30%, fire part); best on packs |
| 26 | `quill_rain` | Quill Rain | - | 1 phys, pulses | neutral | ground area r3, 2 s | attack, projectile, area, ground, duration | `chill` | `stagger` | aim at slowed packs; chilled enemies in it are staggered |
| 27 | `tracer_shot` | Tracer Shot | - | 1 phys | neutral | fast arrow, pierce 1 | attack, projectile, single | `still` | `mark` | opener; from stillness pierces 2 more |
| 28 | `snap_shot` | Snap Shot | - | 1 phys | neutral | backflip 4 m + arrow | attack, projectile, movement | `hurt` | `evade`, `crit` | reactive: after taking a hit, next Snap Shot is a forced crit |
| 29 | `heavy_draw` | Heavy Draw | Flick 25 | 1 phys | neutral | charged 1 s, pierce all | attack, projectile, line, heavy | `broken`, `still` | `consume`, `stagger` | consumes broken: x1.6 and PEN +40; only from stillness |

### 1.10 Damage spells (`requires: none`, magic set) — 11
| # | id | Name | Req attr | Parts | Element | Delivery | Tags | Consumes | Produces | AI shape note |
|---|---|---|---|---|---|---|---|---|---|---|
| 30 | `ember_bolt` | Ember Bolt | - | 1 mag | fire | projectile 12 m | spell, projectile, single | `mark` | `burn`, `hit` | homes to a marked enemy |
| 31 | `cinder_field` | Cinder Field | - | 1 mag, pulses | fire | ground zone r3, 4 s | spell, area, ground, zone, duration | `gathered` | `burn`, `ailment` | place on gathered pack |
| 32 | `frost_lance` | Frost Lance | - | 1 mag | frost | projectile, pierce 1 | spell, projectile, line | `mark` | `chill`, `hit` | +1 pierce per marked enemy in line |
| 33 | `hail_well` | Hail Well | - | 1 mag, pulses | frost | ground zone r3, 4 s | spell, area, ground, zone, duration | `gathered` | `chill`, `freeze` | chill pulses; 3rd pulse freezes |
| 34 | `chain_spark` | Chain Spark | - | 1 mag | storm | hitscan, chains 3 | spell, hitscan, single | `shock` | `shock`, `hit` | +1 chain per shocked enemy within 5 m |
| 35 | `thunder_seal` | Thunder Seal | Wit 25 | 1 mag | storm | delayed area r2.5, 1.2 s | spell, area, ground | `stagger` | `shock`, `kill` | lands on a staggered enemy (cannot step out): 50% more |
| 36 | `rot_bloom` | Rot Bloom | - | 1 mag | blight | area r2 on target, poison 3 stacks | spell, area, ailment | `kill` | `poison`, `ailment` | re-blooms once on a kill inside it |
| 37 | `withering_word` | Withering Word | Wit 20 | 1 mag | blight | area r3 hex | spell, area, control, duration | `poison` | `hexed` | hexes; poisoned enemies hexed 2 s longer; cast before big hits |
| 38 | `ink_orb` | Ink Orb | - | 1 mag, pulses | neutral | slow projectile, pulses r2 | spell, projectile, area, duration | `gathered` | `hit`, `energy` | each pulse +3 energy to your trigger runes |
| 39 | `sumi_burst` | Sumi Burst | - | 1 mag | neutral | nova r3 + knockback | spell, area, nova, control | `hurt` | `stagger` | defensive: when melee enemies are on this hero |
| 40 | `shatter_word` | Shatter Word | Wit 30 | 1 mag | frost | single, 9 m | spell, single | `freeze` | `consume`, `kill` | consumes freeze: shatter for 12% target max HP (boss 4%) + hit; hold for frozen |

### 1.11 Support spells and warcries (`requires: none`) — 6
| # | id | Name | Req attr | Parts | Element | Delivery | Tags | Consumes | Produces | AI shape note |
|---|---|---|---|---|---|---|---|---|---|---|
| 41 | `mending_ink` | Mending Ink | - | heal | - | ally_buff 9 m | spell, ally, heal | `low_hp` | `mend` | support role: most-hurt ally; +40% on a low_hp ally |
| 42 | `ink_veil` | Ink Veil | - | shield | - | ally_buff 9 m | spell, ally, shield, buff | `hurt` | `shielded`, `ward` | shields the ally hurt most in the last 2 s; +1 ward |
| 43 | `rallying_cry` | Rallying Cry | - | buff | - | self + allies r8 | warcry, ally, buff, duration | `near_ally` | `hasted`, `ally_cast` | use when >= 2 allies within 8 m |
| 44 | `lantern_ground` | Lantern Ground | Heart 20 | heal zone | - | ground zone r3, 5 s | spell, ground, zone, heal, duration | `chill` | `mend`, `near_ally` | place between allies and chilled enemies; heals 2%/s, +1%/s per chilled enemy inside (cap +3%) |
| 45 | `taunting_gong` | Taunting Gong | - | taunt | - | warcry r6 | warcry, taunt, self, duration | `guarding` | `taunted`, `ward` | peel: taunts enemies on allies; 1 ward per taunted enemy (cap 3) |
| 46 | `binding_thread` | Binding Thread | Heart 25 | link | - | ally link 8 m, 6 s | spell, ally, buff, duration | `ward` | `hurt`, `grit` | links the frailest ally; 25% of their damage comes to you; 1 grit per 10% max HP taken |

### 1.12 Movement (`requires: none`) — 2
| # | id | Name | Req attr | Parts | Element | Delivery | Tags | Consumes | Produces | AI shape note |
|---|---|---|---|---|---|---|---|---|---|---|
| 47 | `ink_step` | Ink Step | - | - | - | dash 5 m, i-frames 0.3 s | movement, dash, self | `hasted` | `evade`, `dash_end` | escape / reposition; 2 charges while hasted |
| 48 | `brushwind_leap` | Brushwind Leap | - | - | - | leap 8 m to an ally | movement, leap, ally | `low_hp` | `dash_end`, `near_ally` | goes to a low_hp ally (lets supports reach the front) |

### 1.13 Traps (`requires: none`) — 2
| # | id | Name | Req attr | Parts | Element | Delivery | Tags | Consumes | Produces | AI shape note |
|---|---|---|---|---|---|---|---|---|---|---|
| 49 | `snare_seal` | Snare Seal | - | 2: root (phys) + rime (mag) | neutral + frost | thrown trap, arms 1 s, r2.5 | trap, area, control, spell, attack | `wave_start` | `gathered`, `chill` | pre-placed at wave start in the pin circle; then on cooldown on the enemy path |
| 50 | `spark_mine` | Spark Mine | - | 1 mag | storm | thrown trap, arms 0.8 s, r2 | trap, spell, area | `gathered` | `shock`, `kill` | throw into gathered packs |

## 2. Counts
- 50 skills: 29 attacks (5 adaptive, 5 melee, 3 two-hand, 2 one-hand, 3 shield, 2 dagger, 2 spear, 2 hammer, 5 bow),
  11 damage spells, 6 support, 2 movement, 2 traps. 4 skills have two parts with different sets (`ebb_cut`,
  `anvil_toll`, `sundering_peal`, `snare_seal`).
- Elements on damaging skills: neutral 22, fire 2, frost 5, storm 5, blight 3 (element runes convert neutral, so every
  element is reachable from any skill; neutral-heavy is intended).
- Attribute-gated: 12 (Weight 3: `mountain_fall`, `ink_cyclone`, `anvil_toll`; Wit 3: `thunder_seal`, `withering_word`,
  `shatter_word`; Flick 3: `twin_flick`, `vein_needle`, `heavy_draw`; Heart 3: `skipping_shield`, `lantern_ground`,
  `binding_thread`).

## 3. Per-weapon coverage
Count of skills each kit can equip (attack = skills that use the weapon; spells/support/movement/traps = 21, usable by
all).
| Weapon | adaptive | melee | two_hand | one_hand | shield | own (light/reach/blunt/bow) | Weapon attacks total | + universal 21 | Total usable |
|---|---|---|---|---|---|---|---|---|---|
| Sword & shield | 5 | 5 | - | 2 | 3 | - | **15** | 21 | 36 |
| Greatsword | 5 | 5 | 3 | - | - | - | **13** | 21 | 34 |
| Longbow | 5 | - | - | - | - | 5 | **10** | 21 | 31 |
| Staff | 5 (as spells) | - | - | - | - | - | **5** | 21 | 26 |
| Dagger | 5 | 5 | - | 2 | - | 2 | **14** | 21 | 35 |
| Spear | 5 | 5 | 3 | - | - | 2 | **15** | 21 | 36 |
| Hammer | 5 | 5 | 3 | - | - | 2 | **15** | 21 | 36 |
| Tome / orb | 5 (as spells) | - | - | - | - | - | **5** | 21 | 26 |

Focus kits have the fewest weapon skills by design: their weapon is the spell list (11 damage spells all scale from the
focus MATK). Every kit has >= 4 damaging skills of each delivery family it needs (single, area, movement) and every kit
can fill 4 slots with **no** universal skill (bow 10, focus 5 adaptive).

Hook coverage per kit (can a kit produce and consume each enemy state with its own weapon skills + universal ones?):
every kit reaches all 12 enemy states through universal spells; with weapon skills only: melee kits produce `stagger`,
`broken`, `bleed`, `gathered`, `mark`(adaptive) and consume `stagger`, `mark`, `gathered`, `taunted`, `chill`; bow
produces `mark`, `bleed`, `stagger` and consumes `gathered`, `chill`, `broken`, `still`, `hurt`; focus kits produce via
adaptive + spells (all elements).

## 4. Phase 1 prototype subset (16 skills, 4 current weapons)
`clean_stroke`, `ebb_cut`, `crater_drop`, `riposte`, `mountain_fall`, `wide_reap`, `bulwark_charge`, `holding_stance`,
`tracer_shot`, `heavy_draw`, `scatter_fan`, `frost_lance`, `chain_spark`, `shatter_word`, `ink_veil`, `taunting_gong`.
Covers: every current kit has >= 3 own attacks; states `stagger broken mark chill freeze shock gathered taunted` and
resources `grit ward`; 3 attribute-gated skills (Weight, Flick, Wit). See `phase1_plan.md`.
