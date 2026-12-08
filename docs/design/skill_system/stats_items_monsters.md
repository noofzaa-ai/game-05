# Damage model v2: stats, items, monster defences (draft)

Status: Boss approved the PEN/CRIT model 2026-12-01 (inspired by a player-made damage calculator sheet), with the
same-day additions: **physical vs magic stat sets** and **physical is not an element**. **Build axes (Boss 2026-12-03):**
ATTACK = physical / magic / hybrid (both allowed); BEAT-DEFENCE = **pierce (PEN) XOR keen (crit), no hybrid**, forced by
gear: every item rolls one edge (section 3) (elements are
neutral / fire / frost / storm / blight). Code: `logic/build/damage.gd` (formula), `logic/build/stat_tables.gd`
(loaders), `logic/build/balance_check.gd` (calculator). Data: `data/build/rules.json` (damage block),
`data/build/item_stats.json`, `data/build/monster_defense.json`. Tests: `tests/test_build_damage.gd`,
`tests/test_build_balance.gd`. Table tool: `godot --headless --path . --script res://tools/balance/build_balance.gd`.
**Nothing here is wired into the live game.** Every number is a placeholder until the Boss plays.

## 1. The formula

Two separate axes on every hit (player or monster, the same formula both ways):

| Axis | Values | Decides |
|---|---|---|
| **Set** | physical (ATK, PEN vs DEF) / magic (MATK, MPEN vs MDEF) | base damage and pair A |
| **Element** | neutral (none), fire, frost, storm, blight (data list `rules.damage.types`) | pair C, ailments, tags |

Set: **one set per hit, never "the better one"** (Boss 2026-12-01). The hit's explicit part set if it has one, else
`spell` -> magic (a spell stays magic even when a node makes it also count as `attack` for modifiers), else `attack`
-> physical, else `default_set` (physical). A **spellblade skill is several hits**: a weapon-delivery rune (op
`weapon_part`) gives the spell a weapon part, and each strike resolves its parts in a fixed order:

| Part | Set | Element | Crit | Ailments |
|---|---|---|---|---|
| 1 weapon (blade swing / arrow) | physical: ATK x part power, PEN vs DEF | neutral | own roll | none |
| 2 main (the released spell) | magic: MATK x skill power, MPEN vs MDEF | the spell's split | own roll | the spell's |

RNG draw order per strike: weapon crit, spell crit, then the spell's ailment draws (each part draws its crit even when
it cannot crit). Rune mods (more/less) apply to both parts. A spellblade scales the spell part from ATK only through
hybrid `stat_as` nodes ("ATK counts as MATK X%"). Runes: **Edge Cast** (shape, needs spell + projectile/hitscan, melee
kit, weapon part 0.6 x ATK, +melee tag, 25% more), **Fletched Spell** (shape, needs spell + projectile, bow kit, arrow
part 0.5 x ATK, 15% less). Tested: an Edge Cast Ember Bolt (ATK = MATK = 100, no PEN) on DEF 300 / MDEF 0 deals
blade 15 + spell 225; on DEF 0 / MDEF 300 blade 75 + spell 45.
A fire sword hit is physical fire; a fireball is magic fire; a neutral attack is a plain physical hit and a neutral
spell is pure magic (replaces the "ink element" idea).

Order (fixed):
1. Base per element portion: set ATK x power x split; conversion (forward only: neutral -> fire -> frost -> storm ->
   blight), gain-as-extra, increased/more by tags (unchanged from Phase 0).
2. **Crit roll** (one `randf()`, always drawn): chance = 5 + crit_rate - target crit_guard; only the RESULT is clamped
   0..100. crit_rate itself is uncapped, so a crit build can carry 117-164 crit_rate and still crit 100% of the time
   against a boss with 10-50 crit_guard.
3. **Pairs** - attacker stat minus target stat FIRST, then a multiplier; every pair floored at `pair_floor` 0.2
   (at most 80% reduction):
   - **A (penetrate)**, whole hit. Non-crit: d = (PEN - DEF)/100; d < 1.5 -> d + 1, else 2d - 0.5 (continuous at the
     knee; knee/slope/offset are data). Crit: (crit_damage - crit_resist)/100 and **ignores DEF/MDEF**. Both paths
     share the cap `a_cap` x8. Spells use MPEN vs MDEF the same way.
   - **B (bonus)**: 1 + (damage_bonus - damage_reduction)/100.
   - **C (element)**, per portion: 1 + (element_bonus[el] - eff_resist[el])/100, eff_resist = resist - element_pen,
     pen stops at 0 (cannot create a weakness; an authored negative resist stays). Neutral: C = 1. Immune element: 0.
   - A applies to the whole hit whatever its elements: toughness is DEF/MDEF only, elements never touch A. This keeps
     "PEN vs DEF" readable and makes the element axis a pure bonus/resist layer.
4. Multiply: portion x A x B x C, summed.
5. **Flat**: + max(0, flat_damage - flat_reduction) x B x C (amount-weighted C of the hit), **not x A**.
6. Round, min 1 (0 when everything was immune). No final bonus% / final reduction% (removed).

Ailments (separate from damage): chance + status_chance - status_resist (all + that ailment); immune = 0; one
`randf()` per ailment entry, always drawn (unchanged determinism rule).

Sheet check (tested): PEN 1000 vs DEF 371, cap off -> A = 12.08; crit damage 671 vs crit resist 0 -> A = 6.71.

## 2. Stat vocabulary (`logic/build/vocab.gd`)

| Side | Stats |
|---|---|
| Attacker (gear, tree, runes, buffs, monsters) | `atk`, `matk`, `pen`, `mpen`, `crit_rate`, `crit_damage`, `damage_bonus`, `flat_damage`, `element_bonus.<el>`, `element_pen.<el>`, `status_chance`; also `damage` (increased/more), `cooldown`, `area`, `duration`, `max_hp` |
| Defender (monsters AND players) | `def`, `mdef`, `crit_resist`, `crit_guard`, `damage_reduction`, `flat_reduction`, `element_resist.<el>`, `status_resist` (all or one `ailment`), `immune` list |
| Hybrid | `stat_as` {from, to, value}: "gain X% of ATK as MATK", "PEN also counts as MPEN at 50%". From/to in atk/matk/pen/mpen; shares are computed from the pre-share values (no chains, no loops) |
| Data hooks only (not used yet) | size, per-delivery reduction (later stats; a new word is a reviewed `vocab.gd` change) |

Removed v1 words: `crit_chance` (-> `crit_rate`), `defense` (-> `def`/`mdef`), `resist`/`penetration` (-> `element_resist`/`element_pen`), `damage_taken` (-> `damage_reduction`), physical as a damage type (-> `neutral`).

Monsters attack players with the same formula: monster PEN/MPEN vs player DEF/MDEF, **monster crit_rate - player
crit_guard = monster crit chance, monster crit_damage (+150 base) - player crit_resist = crit A**, B vs player
damage_reduction. Player defence stats are therefore the same list.

## 3. Items (`data/build/item_stats.json`)

> **Superseded 2026-12-08 by `item_slots_v1.md`** (slot layout v1: beat lines only on the 8 jewellery pieces, one per
> piece, values by item level 1-50 on the boss curve; no weapon edge implicit; no path points). The band tables below are
> history.

Gear bands follow the zones (gear level = catalog `req_level`): band1 goblin_base (1), band2 pyramid (15), band3
orc_camp (20), band4 elder_tree (30, not built). Values = epic mid roll; a roll is mid x (1 +- 15%) x rarity roll_mul
(normal 0.85 / rare 0.95 / epic 1.0 / legendary 1.1); substats per rarity 1/2/3/4.

| Stat | Main b1 / b2 / b3 / b4 | Sub b1 / b2 / b3 / b4 | Note |
|---|---|---|---|
| ATK / MATK | 20 / 34 / 50 / 68 | 4 / 6.5 / 9.5 / 13 | weapon main (physical family -> ATK, focus -> MATK) |
| PEN / MPEN | 26 / 35 / 45 / 56 | 6.5 / 8.5 / 11 / 14 | weapon implicit 35 / 75 / 125 / 180 |
| crit_rate % | 22 / 24 / 27 / 30 | 6 / 7 / 7.5 / 8.5 | grows with bands: boss crit_guard grows too |
| crit_damage % | 38 / 41 / 45 / 48 | 9.5 / 10.3 / 11.3 / 12 | grows with bands like PEN |
| damage_bonus % | 6 / 8 / 10 / 12 | 1.5 / 2 / 2.5 / 3 | |
| flat_damage | 8 / 14 / 22 / 32 | 2 / 3.5 / 5.5 / 8 | not x A: best for many small hits |
| element_bonus / element_pen % | 12-24 / 10-22 | 3-6 / 2.5-5.5 | per element |
| status_chance % | 8-14 | 2-3.5 | |
| DEF / MDEF | 10 / 14 / 18 / 22 | 2.5 / 3.5 / 4.5 / 5.5 | small numbers: monster PEN is small too |
| max_hp | 40 / 70 / 110 / 160 | 8 / 14 / 22 / 32 | |
| crit_resist % / crit_guard | 20-35 / 6-9 | 5-8 / 2-2.5 | |
| damage_reduction % / flat_reduction | 5-8 / 6-24 | 1.2-2 / 1.5-6 | |
| element_resist % / status_resist % | 12-24 / 10-16 | 3-6 / 2.5-4 | |
| attack_speed % / move_speed % | 6-12 | 1.5-3 | |

### Item edge: pierce XOR keen (Boss 2026-12-03, `item_stats.json edges`, enforced by `stat_tables.gd check_item` /
`roll_item` and tested in `tests/test_build_balance.gd`)

Every item rolls **one edge when it drops** (weights pierce 1 : keen 1, every slot and rarity):

| Edge | Its defence-beating family (the ONLY one that can appear on the item) | Weapon implicit |
|---|---|---|
| **pierce** | `pen`, `mpen`, `element_pen` | PEN (physical weapon) / MPEN (focus) |
| **keen** | `crit_rate`, `crit_damage` | crit_rate (8 / 9 / 10 / 11 per band) |

- The main, the weapon implicit, every substat and every hybrid line of the item come from its edge's family or from
  edge-free stats. A PEN-type line and a crit-type line **never share an item** (a load/roll error, tested over every
  slot x rarity x band).
- **Attack lines are edge-free**: ATK / MATK and the ATK+MATK hybrid line roll on both edges, so the physical / magic /
  hybrid choice stays independent of pierce / keen. The PEN+MPEN hybrid line is pierce-only; a PEN+crit pair is a load
  error.
- Defence and utility stats (DEF, MDEF, HP, crit_resist, crit_guard, ...) are edge-free: a keen item can still roll DEF.
- Every slot offers at least one main per edge (necklace / earring / bracelet / back: PEN, MPEN *or* crit; ring:
  element_pen on pierce, flat_damage / resists on either).
- Why the gear forces the choice: a hero fills 6 offence mains + 12 subs; the keen path only pays at ~100% crit chance
  (below), so splitting the slots between edges lands under both caps. Edge is shown on the item (UI: tag colour).

Slots (main stat choices; every slot rolls substats from the whole list minus its main and the other edge's family):
- **weapon**: ATK or MATK main + the edge's implicit (pierce: PEN/MPEN, keen: crit_rate) (ATK+MATK hybrid weapons rare+).
- **necklace, earring, bracelet, back** (offence jewellery): PEN / MPEN / crit_rate / crit_damage (+ damage_bonus,
  status_chance, attack_speed, element_bonus by slot).
- **ring**: element_pen / flat_damage / element_resist / status_resist.
- **shirt, pants, armband, offhand**: DEF / MDEF / max_hp (+ crit_resist, damage_reduction, flat_reduction).
- **shoes**: move_speed / crit_guard / damage_reduction.
- **Hybrid lines** (rare+): one line gives both stats of a pair (ATK+MATK, or PEN+MPEN on pierce items) at x0.65
  each. Never PEN+crit.

So gear choice matters: an item is pierce *or* keen, a jewellery slot is PEN *or* MPEN *or* crit, a weapon commits to a
set and an edge.

**Path points** (tree nodes + one Power rune along a committed path, per band; `budget.path_points`): the same points
buy PEN +12 / 16 / 20 / 24 (MPEN on the magic path) on the pierce path or crit_rate +10 / 12 / 15 / 18 on the keen path. The Phase 0 tree has one source (Keen Eye +3 crit_rate); Phase 1 tree/runes must provide the rest.

**Crit sources per band vs boss crit_guard** (keen build = 3 crit_rate mains + 6 subs + the keen weapon implicit + path
points + base 5):

| Band | Mains 3 x | Subs 6 x | Path | Total crit_rate | Avg boss guard | Band boss guard | Chance on every boss |
|---|---|---|---|---|---|---|---|
| band1 | 66 | 36 | 10 (+8 implicit) | **125** | 10 | 10 (Goblin Chief) | 100% |
| band2 | 72 | 42 | 12 (+9 implicit) | **140** | 20 | 20 (Pharaoh / Wizard) | 100% |
| band3 | 81 | 45 | 15 (+10 implicit) | **156** | 30 | 0 (Orc Warlock) | 100% |
| band4 | 90 | 51 | 18 (+11 implicit) | **175** | 40 | 50 (Grove Warden) | 100% |

Margin over 100 + guard on the average boss: 15 / 20 / 26 / 35 (Grove Warden: 25). A crit player may swap about one
crit_rate sub for crit_damage and keep 100%, not more. A PEN build sits at the base 5% (0% after guard).

**Crit is all-or-nothing (Boss 2026-12-01, intended):** crit_damage only pays on crits, and a crit build only matches a
PEN build when it crits on (nearly) every hit, because its non-crit hits have almost no PEN (weapon implicit only) and
DEF crushes them. Measured on the average boss: every crit line in crit_damage, no crit_rate (0% after guard) =
**x0.06-0.11** of pure PEN (dead); half the crit_rate lines moved to crit_damage (~67% chance) = **x0.83-0.88**; the
full crit build (100%) = x1.00. So crit_damage items are worthless without crit_rate. Half-and-half PEN/crit is no
longer possible at all (every item is one edge).

**Refine / enhance / sets mapped to the new stats:** enhancement +8%/level keeps scaling the main stat (now ATK/MATK,
PEN/MPEN, DEF/MDEF, crit...); refine keeps its +1.3%/level but applies to the item's DEF/MDEF and ATK/MATK lines only
(so refine is a toughness/base knob, not a PEN knob). Boss sets: 2-piece ATK% becomes "ATK and MATK +5-7%"; 4-piece HP%
stays; 6-piece ATK% becomes the set's identity line (Goblin: damage_bonus +6; Mummy: MPEN +X and fire element_bonus;
Orc: PEN +X and crit_damage). Exact numbers in Phase 1.

**Migration of existing items (apply when the system goes live; one-time, idempotent, with the save migration):**

| Old stat | New stat |
|---|---|
| ATK | ATK (physical weapons) or MATK (magic weapons); jewellery ATK -> PEN at x(band PEN main / old ATK main) |
| DEF | DEF on shirt/armband/offhand; pants HP stays; half of armour DEF lines -> MDEF (alternating by slot) |
| CRIRATE | crit_rate (same %) |
| CRIDMG | crit_damage (old CRIDMG is a total %, the new one is added to the 150 base: new = old - 100, floored at 0) |
| EFFECT_ACC | status_chance |
| EFFECT_RES | status_resist (all) |
| ATKSPD / MOVESPD | attack_speed / move_speed |
| HP | max_hp |
| STAMINA, STAREGEN, ULTREGEN, HPREGEN | dropped (no ultimates; stamina outside the build system) -> refunded as gold by tier |
Values are re-rolled to the band's mid roll of the new stat at the item's tier/level (keeps rarity, enhancement and
refine levels); no item becomes useless (each maps to a real line).

## 4. Monster defences (`data/build/monster_defense.json`)

> **Superseded 2026-12-08 by the boss CURVE** (`monster_defense.json curve`, `item_slots_v1.md` 1 and 4): DEF 100 + 14.5
> (L - 1), crit_guard / crit_resist by the gear factor, ranks x0.8 / x0.9 on all four. Section 5 tables below predate it;
> current numbers: `tools/balance/build_balance.gd`.

Profile = band average x family x rank x monster override (def/mdef multiply; crit_resist, crit_guard,
damage_reduction, status_resist add). Ranks: normal (x0.6 DEF/MDEF, -10 crit_resist, -5 guard, -5 DR, -10 status),
elite (x0.85), boss (x1.0, +10 status_resist).

Band average boss: DEF=MDEF 100 / 220 / 360 / 520, crit_resist 10 / 20 / 30 / 40, **crit_guard 10 / 20 / 30 / 40**
(rises band to band, so later bands need more crit_rate), damage_reduction 5 / 10 / 10 / 15. Ranks: normal -10 guard,
elite -5, boss 0.

**Monster attack** (band boss; `bands.<id>.attack`; ranks lower crit with `add_attack_crit_rate/_crit_damage`):

| Band | PEN / MPEN | Boss crit_rate / crit_damage (+150) | Elite | Normal |
|---|---|---|---|---|
| band1 | 20 | 10 / +20 | 5 / +10 | 0 / +0 |
| band2 | 30 | 15 / +30 | 10 / +20 | 5 / +10 |
| band3 | 40 | 20 / +40 | 15 / +30 | 10 / +20 |
| band4 | 50 | 25 / +50 | 20 / +40 | 15 / +30 |

| Boss | DEF | MDEF | crit_resist | crit_guard | DR % | status_resist | Elements | Favours |
|---|---|---|---|---|---|---|---|---|
| Goblin Chief (band1) | 100 | 100 | 10 | 10 | 5 | 20 | - | none (the average boss) |
| Mummy Pharaoh (band2) | 297 | 143 | 20 | 20 | 10 | 25 | fire -25, frost +20, blight +30 | magic (physical wall) |
| Mummy High Wizard (band2) | 143 | 297 | 20 | 20 | 10 | 25 | same | PEN (magic wall) |
| Pyramid pair (fought together) | | | | | | | | hybrid |
| Orc Warlock (band3) | 468 | 468 | 0 | 0 | 10 | 30 | blight +20, storm -15 | crit (armour, no weak-point cover) |
| Grove Warden (band4) | 468 | 468 | 60 | 50 | 15 | 35 | fire -20, frost +15, blight +40 | PEN / MPEN (crit-proof bark) |

Families: goblin even; mummy fire-weak with opposite-wall bosses; orc high DEF and MDEF but no crit cover; grove
lower DEF/MDEF but very crit-proof. Normals and elites vary by role (mages high MDEF, knights high DEF).

## 5. Balance check (`tools/balance/build_balance.gd`, locked by `tests/test_build_balance.gd`)

**The 3 x 2 build grid (Boss 2026-12-03):** ATTACK {physical, magic, hybrid} x EDGE {pierce, keen}. Same slot budget
for every cell: weapon (main + its edge's implicit) + 6 offence mains + 12 offence subs, epic mid rolls, + path points.
pierce = 6 PEN mains + 12 PEN subs + PEN points (MPEN on a focus); keen = 3+3 crit_rate/crit_damage mains, 6+6 subs, the
crit_rate weapon implicit + crit points; magic = a focus (MATK + MPEN or crit lines); hybrid = the physical gear of its
edge + the tree's hybrid keystone (ATK and PEN also count 100% as MATK/MPEN) paying the detour as 10% less damage, half
attacks, half spells (each hit its own set, per-part model). No PEN+crit cell exists (items are one edge). Expected
damage per hit (no RNG), ratio to physical_pierce (2026-12-03):

| Target | physical pierce | physical keen | magic pierce | magic keen | hybrid pierce | hybrid keen |
|---|---|---|---|---|---|---|
| band1-4 average (each) | 1.00 | 1.00 (100%) | 1.00 | 1.00 (100%) | 0.90 | 0.90 (100%) |
| Goblin Chief | 1.00 | 1.00 | 1.00 | 1.00 | 0.90 | 0.90 (no favourite: 4 single-set cells equal) |
| Mummy Pharaoh (physical wall) | 1.00 | 1.53 | **2.28** | 1.53 | 1.48 | 1.38 |
| Mummy High Wizard (magic wall) | **1.00** | 0.67 | 0.44 | 0.67 | 0.65 | 0.60 |
| Pyramid pair (kill both) | 1.00 | 1.10 | 1.00 | 1.10 | **1.48** | 0.99 |
| Orc Warlock (no crit cover) | 1.00 | **1.99** | 1.00 | **1.99** | 0.90 | 1.79 |
| Grove Warden (crit-proof) | **1.00** | 0.71 | **1.00** | 0.71 | 0.90 | 0.64 |

Keen chance on every boss = 100% (guard beaten at every band); pierce cells sit at 0% after guard. Under-capped keen
(half the crit_rate lines on crit_damage, 49-53% chance): **x0.71-0.74**; crit_damage only: x0.06-0.11. Keen collapses
without the cap, so a keen hero must spend most offence lines on crit_rate: the gear edge forces the commitment.

Finding (formula, Boss decision): a crit ignores DEF/MDEF, so in the expected model **magic keen = physical keen** on
every target and **hybrid keen never gains from mixed defences** (pair 0.99 < physical keen 1.10): the attack axis only
matters on the pierce side. The sim grid below differs because skills, partial crits and non-crit parts differ.

The Grove Warden still beats crit builds although crits land 100%: crit_resist 60 cuts crit A. Now that guard can
always be beaten by a focused build, crit_resist is what makes a boss crit-proof.

Monsters vs players (expected A of a physical monster hit incl. crits; tank = 3 DEF mains + 6 subs + 1 crit_resist
main + 2 subs + 1 crit_guard main + 2 subs; damage hero = 1 DEF main + 2 subs, no crit defence):

| Band | Boss vs tank (crit %) | Boss vs damage hero (crit %) | Normal vs tank | Normal vs damage hero |
|---|---|---|---|---|
| band1 | x0.78 (5%) | x1.15 (15%) | x0.75 (0%) | x1.07 (5%) |
| band2 | x0.74 (9%) | x1.23 (20%) | x0.67 (0%) | x1.14 (10%) |
| band3 | x0.69 (12%) | x1.32 (25%) | x0.60 (2%) | x1.22 (15%) |
| band4 | x0.67 (16%) | x1.42 (30%) | x0.56 (6%) | x1.30 (20%) |

Without monster crits a damage hero took x1.05-1.17 from a boss; boss crits add +0.10-0.25 to that, while a tank's
crit_guard/crit_resist hold its increase to +0.03-0.16. The tank takes 0.47-0.68x what the damage hero takes.

Observations: the edge forces pierce XOR keen at the item level; on even bosses all four single-set cells tie and
hybrid pays 10%; each wall boss favours its intended cells and the mixed-defence pair favours hybrid pierce.

### Build Lab grid (fight sim, `tools/balance/build_lab.gd`, 24 reference builds + 4 under-capped keen probes)

2026-12-03, 6 seeds per reference per scenario (`--ref_seeds`), mean DPS of the 4 cards / physical_pierce mean DPS,
(win rate). Refreshed into `tools/game_studio/build_lab.json` (`grid`).

| Scenario | physical_pierce | physical_keen | magic_pierce | magic_keen | hybrid_pierce | hybrid_keen | under-capped keen |
|---|---|---|---|---|---|---|---|
| avg_boss | 1.00 (94%) | 1.40 (100%) | 1.24 (100%) | 1.54 (100%) | 1.02 (97%) | 1.32 (97%) | 1.09 (94%) |
| avg_wave | 1.00 (100%) | 0.73 (100%) | 0.96 (100%) | 0.72 (100%) | 1.07 (100%) | 0.79 (100%) | 0.56 (100%) |
| goblin_boss | 1.00 (100%) | 1.06 (100%) | 0.94 (100%) | 1.04 (100%) | 1.02 (100%) | 1.01 (100%) | 0.82 (100%) |
| goblin_wave | 1.00 (100%) | 0.90 (100%) | 0.90 (100%) | 0.91 (100%) | 1.05 (100%) | 1.03 (100%) | 0.81 (100%) |
| grove_boss | 1.00 (100%) | 0.67 (100%) | 0.84 (100%) | 0.69 (100%) | 0.73 (92%) | 0.52 (92%) | 0.38 (96%) |
| grove_wave | 1.00 (100%) | 0.56 (100%) | 1.02 (100%) | 0.56 (100%) | 1.02 (100%) | 0.59 (100%) | 0.36 (100%) |
| orc_boss | 1.00 (97%) | 2.06 (100%) | 0.89 (100%) | 2.00 (100%) | 0.90 (97%) | 1.88 (97%) | 1.93 (100%) |
| orc_wave | 1.00 (100%) | 0.52 (100%) | 0.72 (100%) | 0.49 (100%) | 1.13 (100%) | 0.58 (100%) | 0.41 (100%) |
| pyramid_boss | 1.00 (79%) | 1.81 (100%) | 2.28 (100%) | 2.42 (100%) | 1.43 (100%) | 1.86 (100%) | 1.22 (79%) |
| pyramid_wave | 1.00 (100%) | 0.93 (100%) | 1.19 (100%) | 0.91 (100%) | 1.09 (100%) | 0.95 (100%) | 0.67 (100%) |

Read: goblin_boss (the average boss) keeps all 6 cells within 0.94-1.06; Pharaoh+Wizard pair: magic and hybrid win,
physical pierce weakest; Orc Warlock: every keen cell ~2x; Grove Warden: physical pierce wins, keen 0.67-0.69. Off target
(open): keen is weak on WAVES (0.49-0.93: crits overkill normals and leave AoE no faster); hybrid is ~1.0 not 0.85-0.95 on
the even boss (Twofold Edge +20% more pays the detour back); the under-capped keen probe only collapses where the boss has
crit_guard (orc_boss guard 0: 1.93 vs keen 2.06).

## 6. Open questions for the Boss
1. Hybrid keystone strength: the check assumes ATK/PEN count 100% as MATK/MPEN for a 10% damage detour (lands 90%).
   The Phase 0 test tree has a small 25% connector; the real keystone value is Phase 1 content.
2. ~~`dual_set` for attack+spell hits~~ decided 2026-12-01: each part uses its own set (section 1).
3. ~~Flat crit rate per band~~ decided 2026-12-01: crit_rate grows per band and is uncapped; 100% on every boss.
4. ~~Monster crits~~ decided 2026-12-01: monsters crit (section 4 numbers are placeholders).
5. Ink as a 6th element: not added (neutral spell = pure magic covers it); a data-only change if wanted.
6. Migration numbers (jewellery ATK -> PEN rate, DEF -> MDEF split) need the Boss's OK before the live switch.
7. Path points (10-18 crit_rate / 12-24 PEN per band) must exist as Phase 1 tree nodes and runes; the Phase 0 tree
   only has Keen Eye (+3).
8. Edge Cast / Fletched Spell weapon-part power (0.6 / 0.5 x ATK) are placeholders.
9. Edge (2026-12-03): edge weights 1 : 1 at every slot and rarity, keen weapon implicit crit_rate 8-11, and whether
   crits should keep ignoring DEF/MDEF completely (today keen makes the attack axis irrelevant: magic keen = physical
   keen in expected damage, hybrid keen never benefits from mixed defences).
