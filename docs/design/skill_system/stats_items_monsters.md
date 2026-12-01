# Damage model v2: stats, items, monster defences (draft)

Status: Boss approved the PEN/CRIT model 2026-12-01 (inspired by a player-made damage calculator sheet), with the
same-day additions: **physical vs magic stat sets** and **physical is not an element** (elements are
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

Set by tags: `attack` -> physical, `spell` -> magic, neither -> `default_set` (physical), **both** -> `dual_set`
(`higher`: whichever set's ATK x A(non-crit) is larger against *this* target; deterministic, no RNG). Why `higher`:
a hit with both tags only exists because the player paid for it (Edge Cast style rune, hybrid node), so it should
reward them on every target; it is one comparison, no averaging, and the data can pin it to `physical`/`magic`.
A fire sword hit is physical fire; a fireball is magic fire; a neutral attack is a plain physical hit and a neutral
spell is pure magic (replaces the "ink element" idea).

Order (fixed):
1. Base per element portion: set ATK x power x split; conversion (forward only: neutral -> fire -> frost -> storm ->
   blight), gain-as-extra, increased/more by tags (unchanged from Phase 0).
2. **Crit roll** (one `randf()`, always drawn): chance = 5 + crit_rate - target crit_guard, clamped 0..100.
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

Monsters attack players with the same formula: monster PEN/MPEN vs player DEF/MDEF, monster crit (0 for now) vs
player crit_resist/crit_guard, B vs player damage_reduction. Player defence stats are therefore the same list.

## 3. Items (`data/build/item_stats.json`)

Gear bands follow the zones (gear level = catalog `req_level`): band1 goblin_base (1), band2 pyramid (15), band3
orc_camp (20), band4 elder_tree (30, not built). Values = epic mid roll; a roll is mid x (1 +- 15%) x rarity roll_mul
(normal 0.85 / rare 0.95 / epic 1.0 / legendary 1.1); substats per rarity 1/2/3/4.

| Stat | Main b1 / b2 / b3 / b4 | Sub b1 / b2 / b3 / b4 | Note |
|---|---|---|---|
| ATK / MATK | 20 / 34 / 50 / 68 | 4 / 6.5 / 9.5 / 13 | weapon main (physical family -> ATK, focus -> MATK) |
| PEN / MPEN | 26 / 35 / 45 / 56 | 6.5 / 8.5 / 11 / 14 | weapon implicit 35 / 75 / 125 / 180 |
| crit_rate % | 16 | 6 | flat across bands: ~100% needs 3 mains + 6 subs |
| crit_damage % | 45 / 50 / 56 / 62 | 11 / 12.5 / 14 / 15.5 | grows with bands like PEN |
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

Slots (main stat choices; every slot rolls substats from the whole list minus its main):
- **weapon**: ATK or MATK main + PEN or MPEN implicit (hybrid weapons rare+).
- **necklace, earring, bracelet, back** (offence jewellery): PEN / MPEN / crit_rate / crit_damage (+ damage_bonus,
  status_chance, attack_speed, element_bonus by slot).
- **ring**: element_pen / flat_damage / element_resist / status_resist.
- **shirt, pants, armband, offhand**: DEF / MDEF / max_hp (+ crit_resist, damage_reduction, flat_reduction).
- **shoes**: move_speed / crit_guard / damage_reduction.
- **Hybrid lines** (rare+): one line gives both stats of a pair (ATK+MATK or PEN+MPEN) at x0.65 each.

So gear choice matters: a jewellery slot is PEN *or* MPEN *or* crit, never all; a weapon commits to a set.

Targets met (measured, section 5): a focused PEN build ends at PEN 269 / 387 / 527 / 684, i.e. above the band's
boss DEF 100 / 220 / 360 / 520 (A 2.4-2.7 on the average boss); a crit build reaches 89% crit rate only with 3 crit
mains + 6 crit subs (a PEN build sits at 5%).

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

Profile = band average x family x rank x monster override (def/mdef multiply; crit_resist, crit_guard,
damage_reduction, status_resist add). Ranks: normal (x0.6 DEF/MDEF, -10 crit_resist, -5 guard, -5 DR, -10 status),
elite (x0.85), boss (x1.0, +10 status_resist).

Band average boss: DEF=MDEF 100 / 220 / 360 / 520, crit_resist 10 / 20 / 30 / 40, crit_guard 5 / 10 / 15 / 20,
damage_reduction 5 / 10 / 10 / 15. Monster attack PEN/MPEN 20 / 30 / 40 / 50, crit 0.

| Boss | DEF | MDEF | crit_resist | crit_guard | DR % | status_resist | Elements | Favours |
|---|---|---|---|---|---|---|---|---|
| Goblin Chief (band1) | 100 | 100 | 10 | 5 | 5 | 20 | - | none (the average boss) |
| Mummy Pharaoh (band2) | 297 | 143 | 20 | 10 | 10 | 25 | fire -25, frost +20, blight +30 | magic (physical wall) |
| Mummy High Wizard (band2) | 143 | 297 | 20 | 10 | 10 | 25 | same | PEN (magic wall) |
| Pyramid pair (fought together) | | | | | | | | hybrid |
| Orc Warlock (band3) | 468 | 468 | 0 | 0 | 10 | 30 | blight +20, storm -15 | crit (armour, no weak-point cover) |
| Grove Warden (band4) | 468 | 468 | 60 | 30 | 15 | 35 | fire -20, frost +15, blight +40 | PEN / MPEN (crit-proof bark) |

Families: goblin even; mummy fire-weak with opposite-wall bosses; orc high DEF and MDEF but no crit cover; grove
lower DEF/MDEF but very crit-proof. Normals and elites vary by role (mages high MDEF, knights high DEF).

## 5. Balance check (`tools/balance/build_balance.gd`, locked by `tests/test_build_balance.gd`)

Same slot budget for every build: weapon (main + implicit) + 6 offence mains + 12 offence subs, epic mid rolls.
pen = 6 PEN mains + 12 PEN subs; crit = 3+3 crit_rate/crit_damage mains, 6+6 subs; mixed = half and half;
magic = the pen build on a focus (MATK/MPEN); hybrid = the pen build + the tree's hybrid keystone (ATK and PEN also
count 100% as MATK/MPEN) paying the detour as 10% less damage, casting half attacks, half spells.
Expected damage per hit (no RNG), ratio to pure PEN:

| Target | crit | mixed | magic | hybrid |
|---|---|---|---|---|
| band1 average | 1.01 | 0.63 | 1.00 | 0.90 |
| band2 average | 1.00 | 0.56 | 1.00 | 0.90 |
| band3 average | 0.99 | 0.46 | 1.00 | 0.90 |
| band4 average | 0.99 | 0.34 | 1.00 | 0.90 |
| Goblin Chief | 1.01 | 0.63 | 1.00 | 0.90 |
| Mummy Pharaoh | 1.50 | 0.64 | **2.31** | 1.49 |
| Mummy High Wizard | 0.66 | 0.45 | 0.43 | 0.65 (PEN wins) |
| Pyramid pair (kill both) | 1.08 | 0.57 | 1.00 | **1.49** |
| Orc Warlock | **2.27** | 0.95 | 1.00 | 0.90 |
| Grove Warden | 0.59 | 0.26 | 1.00 | 0.90 (PEN/MPEN win) |

Monsters vs players (pair A of a monster hit): a tank (3 DEF mains + 6 subs) takes x0.75 / 0.67 / 0.59 / 0.51, a
damage hero (1 + 2) x1.05 / 1.09 / 1.13 / 1.17 across the bands.

Observations: half-and-half PEN/crit is clearly worse than focusing (the knee makes PEN superlinear, crit rate is
linear), which is the intended "commit" pressure; hybrid sits at 90% on even bosses and wins mixed-defence fights.

## 6. Open questions for the Boss
1. Hybrid keystone strength: the check assumes ATK/PEN count 100% as MATK/MPEN for a 10% damage detour (lands 90%).
   The Phase 0 test tree has a small 25% connector; the real keystone value is Phase 1 content.
2. The `dual_set` rule for attack+spell hits: `higher` (recommended) vs fixed physical.
3. Crit rate per item is flat across bands (16 main / 6 sub): crit builds reach ~89% at every band; should late bands
   allow 100%?
4. Monster crits: all monsters have crit 0 today, so player crit_resist/crit_guard only matter in PvP or later bosses.
5. Ink as a 6th element: not added (neutral spell = pure magic covers it); a data-only change if wanted.
6. Migration numbers (jewellery ATK -> PEN rate, DEF -> MDEF split) need the Boss's OK before the live switch.
