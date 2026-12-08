# Item slot layout v1 (draft, Boss 2026-12-08)

## สรุปสำหรับ Boss (ไทย)

- **เครื่องประดับ 8 ชิ้นเท่านั้นที่มีค่าเจาะเกราะ** (สร้อยคอ, ต่างหู x2, กำไล x2, แหวน x2, ผ้าคลุม) ชิ้นละ **1 ค่า** ขนาดเท่ากันทุกชิ้น
  อาวุธให้ ATK/MATK เท่านั้น ชุดเกราะ (เสื้อ กางเกง ปลอกแขน รองเท้า โล่) ให้แค่ค่าป้องกัน/HP/ความเร็ว ไม่มีค่าเจาะเกราะเลย
  โล่ (ชิ้นที่ 14 ของดาบ+โล่) จึงไม่ทำให้การ์ดอื่นเสียเปรียบ
- **สายคม (keen) ต้องกระจาย:** ต่างหู = โอกาสคริตเท่านั้น, สร้อยคอ+ผ้าคลุม = แรงคริตเท่านั้น, กำไล+แหวน = เลือกได้อย่างใดอย่างหนึ่ง
  แบ่ง 4+4 ถึงเป้าพอดี ถ้าเทไปฝั่งเดียวหายไป 25-94% (ยิ่งเลเวลสูงยิ่งหาย)
- **ค่าตามเลเวลไอเทม 1-50** (สูตร ไม่ใช่ 4 ขั้น) ใส่ครบชุดของเลเวลไหนก็ได้ **x3.1 ต่อบอส ทั้งสายเจาะและสายคม ทุกเลเวล** (ทดสอบทุกเลเวล 1-50)
  ค่าเจาะเกราะไม่สุ่มตามระดับความหายาก (หายากขึ้น = ค่ารองมากขึ้น) เพื่อไม่ให้หลุดเส้น
- **เกราะบอสโตตามเส้นของ Boss**: DEF 100 → 811, crit_guard 10 → 302, crit_resist 10 → 441; มอนธรรมดา 80%, อีลิต 90%
- **คำแนะนำ: สายเจาะใช้ PEN อย่างเดียว (ตัวเลือก A)** ส่วน "สองค่าให้เลือก" ของสายเจาะ = แหวนเลือก PEN หรือ PEN ธาตุ
  PEN% (ตัวเลือก B) ต้องลดค่าลงตามเลเวล (31.5% → 13.7% ต่อชิ้น) จึงจะอยู่บนเส้น และไปแย่งเอกลักษณ์ "สายคมชนะบอสเกราะหนา"
- **อาวุธเริ่มต้นเผ่าเดิม → อาวุธประจำโซน**: ฐานก็อบลิน = ลายมนุษย์, พีระมิด = Runeborn, ค่ายออร์ค = ไวกิ้ง, ป่าโบราณ = เอลฟ์ (เช่น "Grove Sword")
- ตัดค่าเก่า STAMINA / STAREGEN / ULTREGEN / HPREGEN ทิ้ง (เซฟถูกล้าง ไม่ต้องย้ายข้อมูล)
- ยังเป็นแบบร่าง: ไอเทมในเกมจริงยังใช้ค่าเก่า ส่วนเกราะมอนสเตอร์ใหม่มีผลกับการต่อสู้จริงแล้ว (ปรับ pen_base ของสะพานให้มอนก็อบลินรู้สึกเท่าเดิม)

Status: design + data draft. Data: `data/build/item_stats.json` (v2), `data/build/monster_defense.json` (v2, `curve`).
Code: `logic/build/stat_tables.gd` (loader, rules, generator), `logic/build/balance_check.gd` (`curve_check`, keen
variants). Tests: `tests/test_item_slots.gd` (new), `tests/test_build_balance.gd`. Table tool:
`godot --headless --path . --script res://tools/balance/build_balance.gd`. Visual: the item-slots HTML page.
Live gear is NOT migrated (live items still carry the old stats through `data/build/live_bridge.json`); the monster
curve IS read by live fights (step 2), see section 8. Every number is a placeholder until the Boss plays.

## 1. Rules this layout follows (Boss 2026-12-08)

1. Target A against a boss = **x3.1** for the pierce build and the keen build at **every** level 1-50.
2. The boss curve (`monster_defense.json curve`): DEF = MDEF = 100 + 14.5 (L - 1); g(L) = (DEF(L) + 180) / 280;
   crit_guard = 115 g - 105; crit_resist = 170 g - 160. Normal monsters x0.8 on all four, elites x0.9.
3. 10% of the needed pierce / crit totals from the skill tree, 90% from gear.
4. One beat-defence line per piece, crit_rate and crit_damage never on one piece, an equal share per piece.
   **Correction (same day): beat lines live ONLY on jewellery; armour = defence / HP only; the weapon = ATK / MATK.**
5. Jewellery drops with ONE edge (pierce: PEN / MPEN / element_pen; keen: crit_rate / crit_damage). ATK / MATK and
   every defence / utility stat are edge-free.
6. Race starter weapons become zone weapon tiers (section 7).
7. STAMINA, STAREGEN, ULTREGEN, HPREGEN dropped (no migration, saves wiped on staging).

## 2. The slot table

Beat line = the piece's main (jewellery) and its only pierce / keen line. Implicit = a fixed edge-free identity line.
Subs = substat pool, edge-free only (rarity normal / rare / epic / legendary = 1 / 2 / 3 / 4 subs; rare+ may roll the
ATK+MATK hybrid sub at x0.65 each).

| Slot (pieces) | Kind | Main | Pierce line | Keen line | Implicit | Subs | Identity |
|---|---|---|---|---|---|---|---|
| Weapon (1) | weapon | ATK or MATK (staff) | - | - | - | damage_bonus, attack_speed, status_chance, flat_damage, element_bonus, max_hp | Your attack; zone weapon tier. No edge: every build wields every drop |
| Necklace (1) | jewellery | its beat line | PEN / MPEN | **crit_damage** | damage_bonus | ATK, MATK, max_hp, flat_damage, status_chance | Heavy charm: bigger hits |
| Earring (2) | jewellery | its beat line | PEN / MPEN | **crit_rate** | status_chance | ATK, MATK, element_bonus, damage_bonus, status_resist | Keen eye: precision, ailments |
| Bracelet (2) | jewellery | its beat line | PEN / MPEN | crit_rate **or** crit_damage (flex) | attack_speed | ATK, MATK, flat_damage, damage_bonus, max_hp | The swing: speed |
| Ring (2) | jewellery | its beat line | PEN / MPEN **or element_pen** | crit_rate **or** crit_damage (flex) | element_bonus | ATK, MATK, status_chance, element_resist, flat_damage | Element band |
| Back / cloak (1) | jewellery | its beat line | PEN / MPEN | **crit_damage** | status_resist | ATK, MATK, damage_bonus, max_hp, element_resist | Ward cloak (an accessory, like the boss accessory sets) |
| Shirt (1) | armour | DEF or MDEF | - | - | - | max_hp, crit_resist, damage_reduction, element_resist, status_resist, flat_reduction | Body armour |
| Pants (1) | armour | max_hp | - | - | - | DEF, MDEF, crit_guard, element_resist, status_resist, flat_reduction | Legs: HP |
| Armband (1) | armour | crit_resist or crit_guard | - | - | - | DEF, MDEF, max_hp, damage_reduction, status_resist | Bracer: blunts monster crits |
| Shoes (1) | armour | move_speed | - | - | - | DEF, MDEF, max_hp, crit_guard, damage_reduction, status_resist | Footwork |
| Offhand / shield (1, Sword & Shield only) | armour | DEF or MDEF | - | - | damage_reduction | max_hp, crit_resist, flat_reduction, element_resist, status_resist | Shield |

Why the back counts as jewellery: the boss accessory sets already treat necklace / earring / bracelet / ring / back as
one family (2D icons, never on the 3D model), and 8 jewellery pieces is the same for every card. The shield is armour,
so the Sword & Shield card's 14th piece adds toughness only and the 13-piece cards miss nothing on the beat budget.

Keen layout = the split is a real decision: 2 crit_rate-only pieces (earrings), 2 crit_damage-only pieces (necklace,
back), 4 flex pieces (bracelets, rings). A keen hero must wear pieces from both kinds of slot and choose how to spend
the 4 flex pieces; the intended answer is 2 + 2 (4 crit_rate + 4 crit_damage overall).

Pierce "second stat": on a ring, PEN or element_pen (element_pen 12 at Lv1 + 2%/level: pays only against an element
the boss resists; it never makes a weakness). The weapon has no edge implicit any more (recommendation: keep it so;
an edge on the weapon would make a weapon drop useless to half the players and add a 9th beat line of a different size).

## 3. Level scaling (item level 1-50)

`value(stat, kind, L) = value_lv1 x (1 + per_level x (L - 1))` (`stat_tables.gd value_at`).

| Line | Lv1 | per_level | Lv15 | Lv20 | Lv30 | Lv50 | Rolls? |
|---|---|---|---|---|---|---|---|
| PEN / MPEN (per piece) | 31.5 | 14.5/280 = 0.05179 | 54.3 | 62.5 | 78.8 | 111.4 | no (fixed) |
| crit_rate (per piece) | 25.875 | 0.05179 | 44.6 | 51.3 | 64.7 | 91.5 | no |
| crit_damage (per piece) | 38.25 | 0.05179 | 66.0 | 75.9 | 95.7 | 135.3 | no |
| element_pen (ring) | 12 | 0.02 | 15.4 | 16.6 | 19.0 | 23.8 | no |
| ATK / MATK (weapon) | 20 | 0.0828 | 43.2 | 51.5 | 68.0 | 101.1 | yes |
| DEF / MDEF main | 10 | 0.0414 | 15.8 | 17.9 | 22.0 | 30.3 | yes |
| max_hp main | 40 | 0.1034 | 97.9 | 118.6 | 160.0 | 242.7 | yes |
| other edge-free mains / subs / implicits | see `item_stats.json stats` | 0.017-0.10 | | | | | yes |

Per-piece beat value = need x 0.9 / pieces: PEN 280 x 0.9 / 8; crit_rate 115 x 0.9 / 4; crit_damage 170 x 0.9 / 4.
All beat lines grow with exactly g(L), the same factor as the boss (tested at every level). Beat lines do not roll
with rarity or spread: a full set of any rarity lands on the curve, rarity buys substats. (Measured: if they rolled
with rarity like before, an all-normal set falls to x0.47-0.78 of the target and an all-legendary set rises to
x1.16-1.58 at Lv1-50, so "no drift" would break.) Enhancement +8%/level and refine stay main-stat knobs on edge-free
lines only (open question 3).

## 4. Totals vs the curve (measured, `tests/test_item_slots.gd`, `build_balance.gd`)

Full set = 8 jewellery beat lines at the same item level + the tree's 10% (PEN 28 g, crit_rate 11.5 g, crit_damage 17 g).

| Lv | Boss DEF / guard / resist | Pierce PEN (gear + tree) | Pierce A | Keen crit_rate / crit_damage (+150) | Keen A (chance) | Elite pierce / keen | Normal pierce / keen |
|---|---|---|---|---|---|---|---|
| 1 | 100 / 10 / 10 | 252 + 28 = 280 | **3.10** | 103.5+11.5 = 115 / 153+17 = 170 | **3.10** (100%) | 3.30 / 3.11 | 3.50 / 3.12 |
| 15 | 303 / 93 / 133 | 435 + 48 = 483 | **3.10** | 198 / 293 | **3.10** (100%) | 3.71 / 3.23 | 4.31 / 3.37 |
| 20 | 376 / 123 / 177 | 500 + 56 = 555 | **3.10** | 228 / 337 | **3.10** (100%) | 3.85 / 3.28 | 4.60 / 3.45 |
| 30 | 521 / 183 / 265 | 630 + 70 = 700 | **3.10** | 288 / 425 | **3.10** (100%) | 4.14 / 3.37 | 5.18 / 3.63 |
| 50 | 811 / 302 / 441 | 891 + 99 = 990 | **3.10** | 407 / 601 | **3.10** (100%) | 4.72 / 3.54 | 6.34 / 3.98 |

Test: both sets hit 3.10 +- 0.02 at every level 1..50 (worst error < 0.0001); gear = exactly 90% of the PEN need.

The keen split (physical keen, average boss, ratio to the target):

| Lv | 4 rate + 4 damage | 3 + 5 (one flex off) | 2 + 6 (all flex on damage) | 6 + 2 (all flex on rate) |
|---|---|---|---|---|
| 1 | 1.00 | 0.96 (84%) | 0.75 (58%) | 0.75 |
| 15 | 1.00 | 0.82 (65%) | 0.35 (20%) | 0.57 |
| 20 | 1.00 | 0.76 (58%) | 0.17 (7%) | 0.51 |
| 30 | 1.00 | 0.63 (45%) | 0.06 (0%) | 0.38 |
| 50 | 1.00 | 0.32 (18%) | 0.06 (0%) | 0.13 |

Lv1 forgives a small mistake (boss guard is only 10); from the Pyramid on every lopsided split is 18-94% short.

Lower ranks: both builds hit harder on elites / normals than on the boss, but pierce gains much more (PEN beats a
lower DEF linearly, then doubles past the knee; keen only gains the guard / resist cut). Normals: pierce x3.5-6.3,
keen x3.1-4.0. This widens the old "keen is weak on waves" finding (open question 1).

## 5. Pierce's pair: PEN only (A) vs PEN + PEN% (B)

B = 6 PEN pieces + 2 PEN% pieces ("ignore p% of target DEF", on different slots), tree 10% PEN. To land on x3.1 at
the average boss, p per piece must be **31.5% at Lv1, 17.9% at Lv15, 16.6% at Lv20, 15.1% at Lv30, 13.7% at Lv50**:
a % stat whose value falls as items get better. Any fixed p drifts off the curve (fixed 12.5%: x2.42 at Lv1 to
x2.70 at Lv50), which breaks decision 1.

| Target (A of a full set) | A: 8 PEN | B: 6 PEN + 2 PEN% |
|---|---|---|
| Average boss, Lv1 / 30 / 50 | 3.10 / 3.10 / 3.10 | 3.10 / 3.10 / 3.10 (by construction) |
| Wall boss DEF x1.35 (Pharaoh, Warlock), Lv1 / 30 / 50 | 2.45 / 0.98 / 0.20 | 2.84 / 1.53 / 0.74 |
| Elite (x0.9), Lv1 / 30 / 50 | 3.30 / 4.14 / 4.72 | 3.17 / 3.83 / 4.28 |
| Normal (x0.8), Lv1 / 30 / 50 | 3.50 / 5.18 / 6.34 | 3.25 / 4.55 / 5.45 |

**Recommendation: A (PEN only).** Reasons: (1) B's per-piece % must fall with level to stay on the curve, which reads
badly and fights decision 1; (2) B's win is against high-DEF walls, exactly where keen is meant to win (keen ignores
DEF: Orc Warlock), so B blurs the pierce / keen identity; (3) pierce already has a slot decision: rings choose PEN or
element_pen. B's one real upside is narrower pierce / keen gap on normals (5.45 vs 3.98 instead of 6.34 vs 3.98 at
Lv50); if the Boss wants that, the better knob is the wave side (open question 1), not a new stat.
If the Boss prefers B: add `pen_pct` to `edges.families.pierce`, put it on 2 slots that today offer PEN (bracelets),
store a per-level table instead of `per_level`, and change `need_lv1` to the 6 + 2 form; the loader and tests are
written around the 8-piece equal share, so B is a data + `_check_budget` change.

## 6. Data shape (`data/build/item_stats.json` v2)

- `stats.<id>`: `main` / `sub` / `implicit` = Lv1 values, `per_level` growth. Beat stats have no `sub` / `implicit`.
- `slots.<id>`: `kind` (weapon / jewellery / armour), `count`, `main` (weapon / armour), `beat` {pierce, keen}
  (jewellery), `implicit`, `subs`, `classes`, `identity`.
- `edges`: families + drop weights (jewellery only). The weapon implicit block is gone.
- `budget`: `beat_pieces` 8, `gear_share` 0.9, `need_lv1`, `keen_split` 4/4, `tree_share` (= 10%), tank / light lines.
- `weapon_tiers`: section 7.
- Load errors (tested): a beat stat on weapon / armour / as a sub / implicit / in a hybrid pair; a jewellery slot
  without a line per edge; no crit_rate-only or no crit_damage-only slot; per-piece values off the equal share; tree
  share not 10%; a keen split the slots cannot wear; beat stats growing apart; a slot without an identity.
- `monster_defense.json` v2: `curve` block (the formula above), `bands.<id>.level` (1 / 15 / 20 / 30), ranks with
  `mul_crit_guard` / `mul_crit_resist`. Family / boss flavour now multiplies the curve: orc family crit_resist x0.85,
  grove crit_resist x1.25, Orc Warlock DEF/MDEF x1.3 and crit_guard / crit_resist x0 (no crit cover), Pharaoh DEF x1.35 /
  MDEF x0.65, High Wizard the reverse.

## 7. Starter weapons become zone weapon tiers (`item_stats.json weapon_tiers`)

| Zone (level) | Old art | Sword & Shield | Greatsword | Longbow | Staff | Shield |
|---|---|---|---|---|---|---|
| Goblin Base (1, starter) | Human | Base Sword | Base Greatsword | Base Longbow | Base Staff | Base Shield |
| Pyramid (15) | Runeborn | Pyramid Sword | Pyramid Greatsword | Pyramid Longbow | Pyramid Staff | Pyramid Shield |
| Orc Camp (20) | Viking | Warcamp Sword | Warcamp Greatsword | Warcamp Longbow | Warcamp Staff | Warcamp Shield |
| Elder Grove (30) | Elf | Grove Sword | Grove Greatsword | Grove Longbow | Grove Staff | Grove Shield |

Catalog ids stay `race_<art>_<class>_weapon` / `race_<art>_shield` (art paths unchanged); name / name_th / drop and req
level change in `tools/items/build_race_gear.py` (it generates those entries; follow-up, not in this commit). Today all
16 weapons are drop_level 1 / req_level 15. Starter kits keep the Base (Human) tier. Boss gold weapons stay special.

## 8. Live-fight impact (step 2 reads `monster_defense.json`)

Live fights build monster profiles from this table. The curve raises normal monsters from 60% to 80% of the boss (goblin
DEF 60 -> 80) and gives every rank crit_guard / crit_resist by multiplier. Live heroes still use the old-gear bridge
(`live_bridge.json`): `pen_base` 40 -> 60 keeps PEN - DEF on a normal goblin at -20 as before (`test_build_fight` green;
without it the Pierce rune test lost its extra kills). Build Lab sims: E01 Shatterline (orc_wave) no longer closes its
loop (orc grunts are tougher, Shatter Word's 4 s hold misses the 1 s freeze, 0/10 seeds); the test floor is 39/40 and
the case is reported. Keen sims get the curve's 10% crit tree share as a stand-in (the Phase 1 tree has a few crit nodes,
not the 11.5 g / 17 g the curve needs).

## 9. Open questions for the Boss

1. Waves: on normals pierce hits x3.5-6.3 and keen x3.1-4.0 (Lv1-50). Keen clears waves slower. Keep (keen = boss
   killer, pierce = wave clearer), or give keen a wave tool (crit splash runes) later?
2. The 10% tree share needs real tree nodes: PEN 28 g, crit_rate 11.5 g, crit_damage 17 g along a committed path at each
   level (Lv50: PEN 99, crit_rate 41, crit_damage 60). Phase 1 tree content.
3. Enhancement (+8%/level) on jewellery: if it scales the beat line, a +10 set goes off the curve (+80% PEN). Proposed:
   enhancement and refine scale edge-free lines only (implicit + subs) on jewellery.
4. Mixing item levels: a Lv30 player wearing Lv20 jewellery is under the curve on a Lv30 boss (by design: gear tiers).
5. PEN% (section 5): recommended NO.
