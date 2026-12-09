# Damage A x B x C v3 (Boss 2026-12-09, wired into the live game)

## สรุปสำหรับ Boss (ไทย)

- **ดาเมจ = A x B x C** (A = เจาะเกราะหรือคริ, B = ดาเมจ% vs ลดดาเมจ, C = ความแรงธาตุ vs ต้านธาตุ) เพราะเป็น **ผลคูณ การกระจาย 3 แกนดีกว่ากองแกนเดียว** และระบบวัดแล้วว่าเป็นอย่างนั้นทุกโซนตั้งแต่ Lv20
- **ธาตุเหลือค่าเดียว** "ความแรงธาตุ" ตัด "เจาะธาตุ" ออกทั้งหมด (ไอเทม แหวน รูน Bleach การ์ดเงิน Mummy Mage ต้นไม้ UI Game Studio)
- **โหนดธาตุในต้นไม้เลือกธาตุได้** ตอนลงแต้มจะมีหน้าต่างให้เลือก ไฟ / น้ำแข็ง / สายฟ้า / พิษ / **ไร้ธาตุ** (Boss 2026-12-09: ไร้ธาตุเป็นธาตุที่ 5 ดันได้เหมือนธาตุอื่น สีหมึกเทา ตีไร้ธาตุใช้ความแรงไร้ธาตุ vs ต้านไร้ธาตุ ฮีโร่กายภาพเลือกไร้ธาตุเพื่อได้ C) เปลี่ยนได้เมื่อคืนแต้มหรือรีเซ็ต บันทึกในบิลด์ของการ์ด เซิร์ฟเวอร์ตรวจ โหนดแสดงสีธาตุ + ตัวอักษร
  มีโหนดธาตุ 92 โหนด (เดิม 16) และหาง่ายกว่า B: ทุกการ์ดมีโหนดธาตุ >= 3 โหนดภายใน 8 แต้ม
- **B (ดาเมจ%) หายากและอยู่ไกลเท่านั้น** เหลือ 41 โหนด (เดิม 173 โหนด "increased damage") ไม่มีโหนด B ใกล้จุดเริ่มกว่า 9 แต้ม (เฉลี่ย 11.4 แต้ม) ไม่มี B บนอุปกรณ์/การ์ด/เซ็ตเลย
- **เส้นใหม่ (บอสเฉลี่ยของแต่ละโซน)**: ใส่ของครบแต่ลงต้นไม้ด้านดาเมจแค่ A = **x2.7** ทุกเลเวล; ลงต้นไม้แบบสมดุล (แต้มดาเมจ 1/3 ไป A, 1/3 ไป B ไกล, 1/3 ไปธาตุ) = **x2.87 (Lv15), x3.01 (Lv20), x3.25 (Lv30)**, สูงสุด (แบ่งที่ดีที่สุด) x3.27 ที่ Lv30
- **บอสมีลดดาเมจ + ต้านธาตุ ตามเลเวล**: 3 / 28 / 31 / 34 (Lv1 / 15 / 20 / 30) ทั้งสองค่า, +0.2 ต่อเลเวลหลัง 30; ต้านธาตุใช้กับทุกส่วนของดาเมจ (ธาตุกลางด้วย) ธาตุที่บอสอ่อนยังอ่อนเหมือนเดิม; มอนธรรมดา 80% อีลิต 90% ทุกค่า
- **ช่องว่างเจาะ vs คริ <= 0.5 ทุกบอส** ทั้งกายภาพ/เวท ทั้ง 0/1/2 การ์ด ทั้งแบบไม่ลง B/C แบบสมดุล และแบบดีที่สุด (แย่สุด 0.48 ที่ Grove Warden แบบสมดุล)
- ค่าเครื่องประดับคำนวณใหม่จากเส้น (โอกาสคริยังมาจากเครื่องประดับล้วน 4+4 = 89%, การ์ดฟาโรห์ -> 100% ยังจริง ไม่ต้องแก้การ์ด)
- การ์ดเงิน Mummy Mage: เจาะธาตุ +5 -> PEN +2 (เท่าการ์ดเงิน PEN ระดับปกติ)
- การ์ดเริ่มต้น Lv1 ยังผ่านเวฟ 1-3 ฐานก็อบลินได้ (เทสต์ผ่าน)

## v3.1 Rules (code: logic/build/damage.gd, stat_tables.gd, balance_check.gd, card_build.gd)

- Pair C per portion: `1 + (element_bonus[el] - element_resist[el]) / 100`, floor 0.2; no element pen anywhere (vocab
  refuses the stat). The boss curve resists every portion the same (neutral too). **Neutral is the 5th C element**
  (Boss 2026-12-09 follow-up, replaces the PO's "attunement" default): a neutral portion uses neutral element damage
  vs neutral resist, nothing is borrowed; a physical hero gets C by picking neutral on element nodes. Picker colour =
  grey ink, name ไร้ธาตุ / Neutral. Same numbers as any element (tested: a neutral spread = a fire spread).
- Tree: `element_bonus` with `type: "chosen"` = the player's pick (`build.elements {node: element}`); a chosen node with no
  pick gives nothing and is refused by `problems()`; `repaired()` drops bad / stray picks and refunds an unpicked node;
  `without_node` frees the pick. Command `card_build` validates (server).
- B = `damage_bonus` (add, %) only, on 41 far tree nodes (tag-scoped ones count as B). No item slot may carry it (load error).
- Curve v3 (`monster_defense.json curve`): `plain_total` 2.7, `reduction_points` = `element_resist_points` =
  [[1,3],[15,28],[20,31],[30,34]], +0.2/level after 30. `target_a_at(L) = 2.7 / ((1-DR)(1-ER))`; the jewellery + the
  tree's A share reach it. Ranks multiply DR / ER too (normal 0.8, elite 0.9).
- Tree budget (`item_stats.json budget.tree`): 45% of a card's points go to damage; one point buys PEN 9 / crit damage 18
  (A), damage_bonus 4 (B), element damage 4 (C) (measured on the real tree by greedy walks, roughly; see open question 2).
  Jewellery carries need minus the tree's A share; crit_rate has no tree share (89% from jewellery alone).
- Hybrid detour -0.10 -> -0.055 so the hybrid still wins the Pyramid pair once B / C carry part of the damage.

## v3.2 Per level (average boss, `tests/test_item_slots.gd` prints it)

| Lv | DEF | guard = crit resist | DR = ER | target A | tree pts / dmg pts | PEN / crit rate / crit dmg per piece |
|---|---|---|---|---|---|---|
| 1 | 100 | 15 | 3 | 2.87 | 0 / 0 | 26.1 / 24.8 / 38.0 |
| 15 | 303 | 30 | 28 | 5.21 | 16 / 7 | 58.2 / 28.5 / 68.7 |
| 20 | 376 | 45 | 31 | 5.67 | 22 / 10 | 66.8 / 32.3 / 70.5 |
| 30 | 521 | 60 | 34 | 6.20 | 34 / 15 | 82.6 / 36.0 / 65.0 |
| 50 | 811 | 90 | 38 | 7.02 | 57 / 26 | 111.6 / 43.5 / 43.6 |

## v3.3 Spread vs pile (average boss, pierce; keen + Pharaoh identical; total = A x B x C)

| Lv | plain (all A) | balanced 1/3 each | all B | all C | A+B | A+C | B+C | best |
|---|---|---|---|---|---|---|---|---|
| 15 | 2.70 | 2.87 | 2.84 | 2.84 | 2.82 | 2.82 | 2.92 | 2.92 (3B 4C) |
| 20 | 2.70 | 3.01 | 2.91 | 2.91 | 2.93 | 2.93 | 3.07 | 3.07 (5B 5C) |
| 30 | 2.70 | 3.25 | 2.91 | 2.91 | 3.06 | 3.06 | 3.22 | 3.27 (6B 6C) |

## v3.4 Zone bosses (zone level, physical, fire/plain-element hit)

| Boss | pierce plain / balanced / best | keen plain / balanced | keen + Pharaoh plain / balanced |
|---|---|---|---|
| Goblin Chief Lv1 | 2.70 / 2.70 / 2.70 (no points) | 2.47 / 2.47 | 2.70 / 2.70 |
| Pharaoh Lv15 | 2.45 / 2.56 / 2.57 | 2.41 / 2.57 | 2.70 / 2.87 |
| Orc Warlock Lv20 | 2.52 / 2.77 / 2.79 | 2.62 / 2.93 | 2.73 / 3.06 |
| Grove Warden Lv30 | 2.70 / 3.25 / 3.27 | 2.31 / 2.78 | 2.62 / 3.15 |

Gap (pierce - keen, best 0 / 1 / 2 gold cards each): worst 0.39 plain, 0.48 balanced, 0.48 best (Grove Warden); all <= 0.5.

## v3.5 Open

1. Lv15 balanced is x2.87 (B+C x2.92 edges it): only 7 damage points at Lv15 (accepted by the Boss).
2. Tree yields are a model of "what one point buys"; the real tree gives more A per point to Might/Grace and more C to
   Arcana. The live fight uses the real nodes.
3. Resolved (Boss): neutral is a pickable 5th element; Lv15 x2.87 and the B+C near-tie accepted.
4. Normal/elite DR / ER scale x0.8 / x0.9 like DEF.

---

# Item slot layout v2 (Boss 2026-12-08, FINAL, wired into the live game)

## สรุปสำหรับ Boss (ไทย)

- **เจาะเกราะเหลือค่าเดียว (PEN)** ใช้กับ DEF เมื่อโจมตีกายภาพ และกับ MDEF เมื่อใช้เวท (ไม่มี MPEN แล้ว) การแยกกายภาพ/เวทยังอยู่ที่ ATK กับ MATK
- **เครื่องประดับ 8 ชิ้น ชิ้นละ 1 ค่าเท่านั้น** สุ่มเลือก PEN / โอกาสคริ / แรงคริ (แหวนอาจได้ เจาะธาตุ แทน PEN) ทุกช่องได้ทั้งสามแบบ
  **ค่าไม่สุ่ม** ตายตัวตามเลเวลไอเทม (ระดับความหายากเพิ่มแค่ค่ารอง ตีบวก/รีไฟน์ไม่ขยายค่านี้)
- **บอส**: DEF/MDEF ตามสูตรเดิม; ต้านคริ (crit_guard = crit_resist) **+15 ต่อโซน**: ก็อบลิน 15, พีระมิด 30, ค่ายออร์ค 45, ป่าโบราณ 60
  ตัวคูณรายบอสตาม Boss ยกเว้นปรับเล็กน้อย 3 จุดเพื่อให้ห่างไม่เกิน 0.5 เท่าทั้งสายกายภาพและสายเวท (ตารางด้านล่าง)
- **สายคม 4 โอกาสคริ + 4 แรงคริ** จากเครื่องประดับอย่างเดียว = **คริ 89%** บนบอสเฉลี่ยทุกโซน; **ใส่การ์ดฟาโรห์ = 100%**
  สายเจาะ 8 ชิ้น = x3.10 ทุกเลเวล; ใส่การ์ดดีที่สุด 2 ใบ ทั้งสองสายขึ้นไปเท่ากันที่ ~106% ของเส้น
- **การ์ดบอสทอง: อาวุธมี 2 ช่อง เปิดทั้งคู่ ใส่ใบเดียวกันซ้ำไม่ได้** ค่าตายตัวต่อใบ:
  หัวหน้าก็อบลิน ATK/MATK +3%, ฟาโรห์ โอกาสคริ +12, มหาจอมเวท PEN +5, จอมเวทออร์ค แรงคริ +20, ผู้พิทักษ์พงไพร PEN +5
- **การ์ดมอนสเตอร์เงิน 16 ใบ** (ตัวเลข/กติกาอยู่ใน `data/items/monster_cards.json` ภาพ/อัลบั้มให้อีกทีมทำ): มอนธรรมดา 0.2% ต่อการฆ่า, มินิบอส 1%
  อ่อนกว่าการ์ดทองค่าเดียวกันเสมอ ค่ายออร์คไม่มีมินิบอส
- **อาวุธ 2 ขั้นตามโมเดลที่มี** ไม่ผูกโซน/เผ่า ใครอยากใส่ลายไหนก็ใส่: ขั้น 1 = โมเดลธรรมดาเลเวล 1 (ชื่อ คราม/อักขระ/เหล็ก/ใบไม้), ขั้น 2 = โมเดล _lv15 เลเวล 15 (ชื่อลงท้าย II, ATK x2.16) ดรอปตั้งแต่พีระมิด
- ทดสอบแล้ว: ทุกบอส ห่างกันไม่เกิน 0.5 เท่า ทั้งไม่มีการ์ด/1 ใบ/2 ใบ ทั้งกายภาพและเวท ทั้งการ์ดทองและทอง+เงิน

## v2.1 What changed from v1

| Topic | v1 (draft) | v2 (FINAL) |
|---|---|---|
| Pierce stat | PEN (physical) + MPEN (magic) | ONE `pen` vs DEF (physical hit) or MDEF (magic hit); vocab, damage.gd, tree, runes, monster attacks |
| Jewellery lines | forced split: earrings crit_rate, necklace + back crit_damage, flex bracelets / rings | every jewellery slot rolls ONE of pen / crit_rate / crit_damage (ring: + element_pen) |
| Values | authored Lv1 x per_level | DERIVED from the curve: need(L) x 0.9 / pieces, fixed, no roll |
| Boss crit cover | curve 10 -> 302 / 441 | crit_guard = crit_resist +15 per zone (15 / 30 / 45 / 60; +1.5 per level past Lv30, Lv50 = 90) |
| Keen target | 100% crit from gear | 4 + 4 = 89% from gear + tree, 100% with the Pharaoh card |
| Boss cards | 1 socket, +10 ATK / MATK | 2 sockets, five different fixed effects; silver monster cards on the same sockets |
| Live game | monster table only | beat lines on live jewellery, cards, PEN reach the live damage sheet |

## v2.2 The curve (data/build/monster_defense.json `curve`, logic/build/stat_tables.gd)

- DEF = MDEF = 100 + 14.5 (L - 1). crit_guard = guard_points [[1,15],[15,30],[20,45],[30,60]], linear between, +1.5 / level
  after Lv30. crit_resist = crit_guard x resist_mul 1.0.
- need(L) (full build, 90% gear + 10% tree; the hero base PEN 60 excluded):
  PEN = DEF + 180 - 60; crit_rate = keen_chance 89 - base 5 + guard; crit_damage = 3.1 x 100 + resist - base 150.
- Per piece = need x 0.9 / pieces (PEN over 8, crit_rate over 4, crit_damage over 4). No rarity, no roll, no
  enhancement / refine on these lines (logic/item.gd main_value).

Per-piece beat values by item level (`Tables.value_at`; any level 1..50 works, the zones are 1 / 15 / 20 / 30):

| Item Lv | Boss DEF | Boss guard = resist | PEN / piece | crit_rate / piece | crit_damage / piece |
|---|---|---|---|---|---|
| 1 | 100 | 15.0 | 24.8 | 22.3 | 39.4 |
| 5 | 158 | 19.3 | 31.3 | 23.2 | 40.3 |
| 10 | 230 | 24.6 | 39.4 | 24.4 | 41.5 |
| 15 | 303 | 30.0 | 47.6 | 25.7 | 42.8 |
| 20 | 376 | 45.0 | 55.7 | 29.0 | 46.1 |
| 25 | 448 | 52.5 | 63.9 | 30.7 | 47.8 |
| 30 | 520 | 60.0 | 72.1 | 32.4 | 49.5 |
| 35 | 593 | 67.5 | 80.2 | 34.1 | 51.2 |
| 40 | 666 | 75.0 | 88.4 | 35.8 | 52.9 |
| 45 | 738 | 82.5 | 96.5 | 37.5 | 54.6 |
| 50 | 810 | 90.0 | 104.7 | 39.1 | 56.2 |

Element pen (ring option): 12 at Lv1, +2% / level (unchanged, an authored line).

Why PEN per piece is lower than the PO's 78.8 at Lv30: every live hero already has the base PEN 60
(`live_bridge.json pen_base`, the value that keeps a normal goblin at PEN - DEF = -20), so the gear + tree need is
DEF + 180 - 60. The full set still lands on exactly x3.10.

Measured (no cards, `tests/test_item_slots.gd`, damage.gd expected): pierce x3.10 at every level 1..50; 4 + 4 keen
89% crit, x2.78-2.83 (Lv1 2.83 because the hero base PEN still bites through DEF 100 on the 11% non-crits).
5 + 3 "easy route": 100% crit from gear alone, 0.78-0.90 of pierce (tested range). Elites (x0.9) pierce x3.30-4.72,
keen x2.89-3.13; normals (x0.8) pierce x3.50-6.34, keen x2.94-3.28: pierce clears trash faster (accepted).

## v2.3 Per-boss multipliers (Boss 2026-12-08, 3 small corrections)

| Boss | DEF | MDEF | crit_guard / crit_resist | Note |
|---|---|---|---|---|
| goblin_chief | x1.0 | x1.0 | x1.0 | as decided |
| mummy_boss (Pharaoh) | x1.08 | **x0.98** (Boss: mirror 0.92) | x1.0 | 0.92 made MAGIC pierce 0.53 ahead of keen; 0.98 = 0.48 |
| mummy_high_wizard | **x0.98** (Boss: 0.92) | x1.08 | x1.0 | the mirror: physical pierce 0.53 -> 0.48 |
| orc_warlock | x1.05 | x1.05 | x0.85 | as decided |
| grove_warden | **x1.0** (Boss: 0.97) | **x1.0** | x1.06 | with 0.97, plain pierce was 0.53 ahead of plain keen |

Families keep only elements (mummy fire weakness, orc storm weakness, grove fire weakness / blight resist); the old
family DEF / crit multipliers are gone (the boss numbers carry the flavour). Ranks unchanged: normal x0.8, elite x0.9.

## v2.4 Boss cards (data/items/boss_cards.json, logic/boss_cards.gd)

Recommendation applied: **fixed per card** (not by weapon level). Pair A is additive in stat points and the keen gap
(89 -> 100) is a constant 11 points at every level, so a fixed +12 crit fills it at every zone and beyond; a card that
scaled with the weapon would turn a cheap low-level weapon into the wrong choice and break "card numbers are readable".
**Duplicates: not allowed** (two Pharaohs would be +24 crit wasted past 100%, two PEN cards would push pierce past the cap).

| Card | Effect | Why that size |
|---|---|---|
| Goblin Chief | ATK / MATK +3% (the weapon's set) | either build's best 2nd card lands ~+3% |
| Pharaoh | crit_rate +12 | 89% -> 100% (+1 spare) on the average boss at every level |
| High Wizard | PEN +5 | pierce +~3% per card on the knee-free part of A |
| Orc Warlock | crit_damage +20 | keen +0.2 A when crit is 100% |
| Grove Warden | PEN +5 | same as High Wizard (two pierce cards) |

Gap table (A per hit, best 0 / 1 / 2 distinct gold cards each build; physical = ATK vs DEF, magic = MATK vs MDEF):

| Boss | Side | Pierce 0 / 1 / 2 | Keen 0 / 1 / 2 (crit %) | Gap 0 / 1 / 2 |
|---|---|---|---|---|
| goblin_chief | phys = magic | 2.94 / 3.04 / 3.13 | 2.68 / 2.94 / 3.13 (89 / 100 / 100) | +0.26 / +0.10 / +0.00 |
| mummy_boss | physical | 2.35 / 2.44 / 2.53 | 2.50 / 2.79 / 2.97 | -0.15 / -0.35 / -0.44 |
| mummy_boss | magic | 2.90 / 2.99 / 3.08 | 2.50 / 2.79 / 2.97 | +0.40 / +0.20 / +0.11 |
| mummy_high_wizard | physical | 2.90 / 2.99 / 3.08 | 2.50 / 2.79 / 2.97 | +0.40 / +0.20 / +0.11 |
| mummy_high_wizard | magic | 2.35 / 2.44 / 2.53 | 2.50 / 2.79 / 2.97 | -0.15 / -0.35 / -0.44 |
| orc_warlock | phys = magic | 2.45 / 2.54 / 2.63 | 2.74 / 2.91 / 3.03 (95 / 95 / 100) | -0.29 / -0.37 / -0.40 |
| grove_warden | phys = magic | 2.64 / 2.72 / 2.80 | 2.25 / 2.54 / 2.71 (85 / 97 / 97) | +0.39 / +0.18 / +0.10 |

(The numbers include each boss's damage_reduction, so x3.10 shows as 2.94 on the Chief: the ratio is what matters.
Best two cards: pierce = High Wizard + Grove Warden; keen = Pharaoh + Orc Warlock.) Worst gap 0.44 (all <= 0.5).
On the average boss both builds reach the same ceiling, 3.13 / 2.94 = 106.5% of plain pierce. With gold + silver
cards together the worst gap is still <= 0.5 (tested).

## v2.5 Silver monster cards (data/items/monster_cards.json; visuals by another worker)

Fields per card: `id`, `tier` "silver", `rank` normal | miniboss, `monster`, `zone`, `name`, `name_th`,
`effect` {`stat`, `value`} (fixed), `drop_chance` (per kill). Stat words = the gold cards' (`logic/boss_cards.gd STATS`).
Drop: `logic/game_sim.gd _give_drop` -> `BossCards.grant_kill`, one draw per kill of that monster type on its own
generator (seed = sim seed, kill, player), x the player's loot factor; the card goes into `profile.boss_cards` and the
loot event carries `card`. Socket / unsocket / release / save = the gold cards' code.

| Zone | Monster | Rank | Effect | Drop |
|---|---|---|---|---|
| Goblin Base | goblin | normal | max_hp +3% | 0.2% (500 kills) |
| | goblin_archer | normal | crit_rate +4 | 0.2% |
| | goblin_mage | normal | attack_pct +1 | 0.2% |
| | goblin_knight | miniboss | pen +3 | 1% (100 kills) |
| Pyramid | mummy | normal | def +4% | 0.2% |
| | mummy_archer | normal | crit_damage +7 | 0.2% |
| | mummy_mage | normal | element_pen +5 | 0.2% |
| | mummy_knight | miniboss | crit_rate +8 | 1% |
| Orc Camp (no mini-boss) | orc_grunt | normal | attack_pct +1 | 0.2% |
| | orc_archer | normal | crit_rate +4 | 0.2% |
| | orc_mage | normal | pen +2 | 0.2% |
| Elder Grove | grove_sapling | normal | max_hp +3% | 0.2% |
| | grove_spore_archer | normal | crit_damage +7 | 0.2% |
| | grove_moss_druid | normal | status_chance +4 | 0.2% |
| | grove_thorn_guard | miniboss | def +8% | 1% |
| | grove_bramble_knight | miniboss | crit_damage +13 | 1% |

Normal tier ~1/3, miniboss ~2/3 of the gold card of the same stat (crit_rate 4 / 8 / 12, crit_damage 7 / 13 / 20,
pen 2 / 3 / 5, attack_pct 1 / - / 3); `BossCards.problems()` refuses a silver card >= the gold card of its stat.

## v2.6 Live wiring

- `data/items/rules.json beat_lines` + `logic/beat_lines.gd`: a jewellery piece made by `ItemSystem.create_item` rolls
  its ONE beat line (own generator seeded from the item id: loot streams unchanged) as its main stat; `Item.beat_stat`
  saved; value = curve value at the piece's item level (boss piece = its zone's gear level, else catalog req_level,
  starter = 1). Beat stats never roll as substats.
- `logic/stats.gd`: PEN / ELEMENT_PEN totals; weapon cards via `BossCards.apply_stats` (CARD_* channels, CRIRATE,
  CRIDMG, ATKSPD, MOVESPD, EFFECT_ACC).
- `logic/build/stat_bridge.gd hero_sheet`: pen = pen_base 60 + PEN + CARD_PEN; atk / matk x (1 + CARD_ATK_PCT %);
  element_pen -> live_fight / sim_fight element_pen mods.
- Load repair (`Profile.repair_beat_lines`, `Item.from_dict`): jewellery gets a beat line (old STAMINA / EFFECT_ACC /
  ... mains replaced), unknown and beat substats dropped; an old single `boss_card` becomes socket 1; unknown /
  duplicate / extra cards dropped.
- `client/boss_cards_screen.gd` (only the 2-socket change): one "Socket N: <card>" line per socket, the action
  sockets the opened card into the next free socket or removes THAT card, the effect line reads the new effect.
  `client/card_character_screen.gd`: unsocket sends the card id. `client/card_tokens.gd`: `card_effect_text` + strings.

## v2.7 Weapon tiers (Boss correction 2026-12-08; replaces v1 section 7)

Two tiers by the EXISTING art, not tied to any zone or race: the 4 arts (human, runeborn, viking, elf) are just looks;
anyone wears any look of their weapon family.

| Tier | Catalog ids | Model | Item / req / drop level | Main stat | Names (EN / TH) |
|---|---|---|---|---|---|
| 1 | race_<art>_<class>_weapon, race_<art>_shield | <class>.glb, shield.glb | 1 / 1 / 1 | x1.0 | Teal / Rune / Iron / Leaf + Sword, Greatsword, Longbow, Staff, Shield (คราม / อักขระ / เหล็ก / ใบไม้) |
| 2 | the same id + `_lv15` | <class>_lv15.glb, shield_lv15.glb | 15 / 15 / 15 | weapon x2.159 (= item_stats atk per_level at Lv15); shield x1.5 (level_stat_mul 15) | "... II" |

human = Teal, runeborn = Rune, viking = Iron, elf = Leaf. Drops: any zone whose gear level reaches the tier (tier 2 from
the Pyramid on; `logic/gear_levels.gd fit` now also lifts a level-1 weapon to its _lv15 sibling). Starter kit = tier 1.
Tier-up (data/items/tier_up.json) turns a tier-1 weapon into its _lv15 sibling. The client shows each entry's own file
(a tier-1 drop keeps the tier-1 model). Boss weapons keep the 2026-11-22 rule "level-20 boss weapon +0 = the level-15
weapon at refine +10": main_stat_mul 2.159 x 1.13 = 2.4397 (was 1.695). The per-zone `weapon_tiers` block is gone.

## v2.8 Open

1. No droppable jewellery exists yet outside the boss sets (all catalog jewellery is boss `no_drop`); the beat-line
   code covers any future jewellery drop.
2. The tree's 10% share is still a stand-in in the balance check (live heroes get it only from real tree nodes).
3. `tools/items/build_race_gear.py` still writes the OLD weapon names / req 15 if someone reruns it (it rewrites
   sets.json / starter_kits.json / shop.json wholesale, a 450-line diff today, so it was not rerun): update its tables
   to the two tiers below before the next run.
4. The Pharaoh card is the only route to 100% for 4 + 4; a player without it should take the 5 + 3 easy route.

---

# Item slot layout v1 (draft, Boss 2026-12-08; SUPERSEDED by v2 above)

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

## 7. Starter weapons become zone weapon tiers (SUPERSEDED: see v2.7, two tiers by art, levels 1 and 15)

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
