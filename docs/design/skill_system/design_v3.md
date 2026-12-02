# zorx build system: design v3 (no races, 4 axis cards, cross-axis builds)

Combat designer, 2026-11-30. Design document only: no code, no data, no commit.
Replaces `design_v2.md` (kept unchanged for history) wherever they conflict; anything not restated here is as in v2.
Inputs: `design_v2.md`, `design_v1.md`, `research_poe2.md`, `current_state.md` (same folder), a grep of the current
branch for race code, and the Boss decisions of 2026-11-30:

> 1. No races. No race passives, Birthrights, race synergy/alliance, race-keyed ultimates or race picker.
> 2. The 4 hero cards are locked to the round tree's 4 start points, one card per axis ("we have 4 kinds, round
>    table"): card 1 = Might (N), card 2 = Arcana (E), card 3 = Spirit (S), card 4 = Grace (W). No starts on hybrids.
> 3. Still no class anywhere. Weapons are NOT locked to cards or axes: any card holds any weapon, each card only has a
>    sensible default weapon. "Weird builds must happen (magic bow, spell sword); cross-axis mixing IS the heart of the
>    game."

All names and texts are our own (mechanic patterns only). All numbers are placeholders until scripted sims and the Boss's
play; the distance and travel-cost figures below are design estimates to be confirmed by the build lab (§9).

> **v3.1 (2026-11-30): see "v3.1 changes" at the end. They override this document: no ultimates at all, skills
> designed fresh, squad = 3 equal cards.**

---

## สรุปสำหรับ Boss (ภาษาไทย)

**เปลี่ยนจาก v2 สามข้อใหญ่:** ไม่มีเผ่าแล้ว, การ์ด 4 ใบผูกกับจุดเริ่ม 4 จุดของต้นไม้วงกลม, และ "การผสมข้ามแกน" คือหัวใจของเกม

**การ์ด 4 ใบ = 4 แกนของโต๊ะกลม** (จุดเริ่มอยู่บนแกนเท่านั้น ไม่อยู่บนโซนลูกผสม)
1. **Gravestroke** (Might, ทิศเหนือ) "ทุกเส้นพู่กันหนักเหมือนกำแพงล้ม" อาวุธตั้งต้น: ดาบใหญ่
2. **Inkwright** (Arcana, ทิศตะวันออก) "อ่านเวทที่ซ่อนในหมึกเปียก แล้วเขียนมันลงกลางอากาศ" อาวุธตั้งต้น: คทาเวท
3. **Vowkeeper** (Spirit, ทิศใต้) "ถือทั้งแนวรบและตะเกียง ทัพหายเจ็บในเงาของมัน" อาวุธตั้งต้น: ดาบ+โล่
4. **Swiftquill** (Grace, ทิศตะวันตก) "เร็วเหมือนสะบัดพู่กันแห้ง ไม่เคยอยู่ตรงที่ดาบฟันลง" อาวุธตั้งต้น: ธนู

**อาวุธไม่ล็อก:** การ์ดไหนถืออาวุธอะไรก็ได้ เปลี่ยนฟรีในค่าย อาวุธตั้งต้นเป็นแค่ค่าเริ่ม ไม่มีกฎไหนลงโทษอาวุธ
**ข้ามแกนได้เสมอ แต่ต้อง "เดินอ้อม" แบบ PoE2:** ไม่มีทางลัด ไม่มีวาร์ป ต้องเดินผ่าน "โหนดทางผ่าน" ที่อ่อน (แต้มเกือบเปล่า)
- **เลเวลตัน 50** (เปิดทีละขั้นตามโซน 30→35→40→45→50) แต้มรวม **73** (เลเวล 49 + โบนัสทุก 5 เลเวล 8 + แต้มบัญชี 16) ≈ 13.5% ของต้นไม้ ~543 จุด
- ค่าเดินจากจุดเริ่ม: แกนตัวเอง ~5, โซนลูกผสมข้างๆ ~10, ศูนย์กลาง ~11, แกนตรงข้าม ~18, โซนลูกผสมฝั่งไกล ~22
- บิลด์สายเดียว เสียแต้มเดินทาง ~8 (เหลือลงพลัง 65) / ลูกผสมข้างบ้าน ~16 (57) / ข้ามไกล ~27-30 (43-46) จึงมีโหนดพลังน้อยกว่าชัดเจน
- ของที่ได้กลับ: โหนด/คีย์สโตนลูกผสมแรงกว่าปกติและมีคอมโบที่สายเดียวไม่มี เป้าหมาย: ลูกผสมข้างบ้าน ≈ 95-105% ของสายเดียว, ข้ามไกล ≈ 82-90% แต่เล่นได้หลากหลายกว่า (วัดด้วยเครื่องจำลองแล้วล็อกเป็นเทส)

**ผสมข้ามแกน (เสาหลัก):** โซนลูกผสมครบ 6 คู่, โหนด "Confluence" แรงพิเศษเมื่อลงแต้มสองแกน, คีย์สโตนใหม่ **Crossed Brushes** (แกนรองแรงขึ้น),
รูน Edge Cast (เวทผ่านดาบ) และ Fletched Spell (เวทผ่านลูกธนู); ตรา (Seal) ห้ามใช้เป็นทางลัด (ตัด Crossing Seal ออก)
ตัวอย่างบิลด์ตั้งใจข้ามแกน: Swiftquill ถือคทายิงสายฟ้า, Inkwright ถือธนูยิงลูกไฟ, Vowkeeper เป็นนักรบคลั่งเลือด, Gravestroke เป็นหมอถือดาบใหญ่

**อัลติ (ไม่มีเผ่าแล้ว):** ทุกการ์ดมีช่องอัลติ 1 ช่อง เลือกจากคลังกลาง **16 อัลติเดิม** (ตัดคำว่าเผ่าออก ใส่แท็ก) ใครใส่อันไหนก็ได้ ทุกอันไม่ต้องใช้อาวุธเฉพาะ
ใส่รูนได้ 1 ช่อง (เลเวล 15), เกจเติมด้วยสูตรเดิม; เริ่มรู้ 4 อัน (อันละการ์ด) ที่เหลือได้จากบอส/Tome; ในทัพเดียวห้ามอัลติซ้ำ

**สิ่งที่มาแทนเผ่า:** ลบพรเผ่า (Birthright) ทั้งหมด, ลบซินเนอร์จีเผ่าและ Alliance (+8% ที่เคยติดตลอดรวมเข้าค่าพื้นฐานเพื่อให้ด่านเดิมยากเท่าเดิม)
ซินเนอร์จีทัพมาจาก combo states, รูนส่งต่อเพื่อน และโหนดสาย Spirit; พาสซีฟเผ่า 16 อันที่ดีย้ายไปเป็นโหนดเด่น/คีย์สโตนในต้นไม้ (ส่วนใหญ่อยู่ในโซนลูกผสม)

**หน้าตา:** หัว 4 แบบของเผ่าเดิม (มีโมเดลแล้ว) กลายเป็น "สไตล์หน้า" เลือกฟรี ไม่มีผลพลัง อาวุธเผ่าเดิมกลายเป็น "ลายอาวุธ" 4 แบบ (ไอดีเดิม ไม่ทิ้งงานศิลป์)
ชุดตั้งต้น: แนะนำให้ผูกกับการ์ด (ไม่เปลี่ยนเมื่อเปลี่ยนอาวุธ) รอ Boss ตัดสิน

**สำนัก (Discipline):** คงเดิม ปลดด้วย Trial ระดับบัญชี การ์ดไหนก็เลือกสำนักไหนก็ได้
**โหมดทัพ (ยังรอ Boss):** 3 ใบเท่ากัน = เลือก 3 จาก 4 การ์ด / 1 หลัก + 2 ผู้ช่วย / ฮีโร่เดียว = เลือก 1 การ์ด (ได้แต้มเพิ่มชดเชยทางเดิน)
**ย้ายข้อมูลเซฟ:** การ์ดคลาสเดิมย้ายไปการ์ดแกน (ดาบใหญ่→1, เวท→2, ดาบโล่→3, ธนู→4) เก็บเลเวล ของ หน้าตา และอัลติที่ใช้อยู่ไว้, คืนแต้มต้นไม้ทั้งหมด
**ความเสี่ยงหลัก:** ท่าร่ายเวท/ท่าอัลติต้องเล่นได้กับทุกอาวุธ, ความต่างของระยะเดินระหว่างการ์ด, อัลติ 16 อันไม่เคยถูกปรับให้ใช้ข้ามอาวุธ, ต้นไม้ใหญ่บนมือถือ
**เรื่องที่ Boss ต้องตัดสิน** เหลือ 10 ข้อ (ข้อ 12) ทุกข้อมีคำแนะนำแล้ว

---

## 1. Identity model

### 1.1 A hero card now
```
HERO CARD = CARD (1 of 4, fixed)   + HELD WEAPON (kit)            + BUILD                                + GEAR
            name, axis start,        any of the 4 families;         4 skills (shared pool)                 stats, refine,
            default weapon,          decides ONLY:                  1 ultimate (shared pool) + its rune    sets, procs
            level, XP, look          - animations + basic moves     runes in skill sockets                 (fashion overlays)
            (face style: cosmetic)   - which weapon-requiring       round-tree allocation (own points)
                                       skills are usable            1 Discipline (+1 minor at L35)
                                                                    pilot chips (Auto/Save/Spam)
```
- **No race, no class, no field that says what a card "is".** The card's only rule-relevant fact is **where its tree
  starts**. The cosmetic build name (v2 §1.5) still shows the archetype the build has become.
- **The deck is exactly 4 cards**, one per axis start. A card cannot be duplicated, so two "Might starts" in one squad
  cannot happen; two cards may still hold the same weapon.
- **Weapons are free** (v2 §1.2-1.4 unchanged): kit = equipped weapon family; it gives animations, basic moves and
  `requires` satisfaction only. Swap free in camp. The card's default weapon is only the starter item and the starter
  pilot line.

### 1.2 The four cards
| # | Card (id) | Start | Default weapon | One-line flavour | Start area leads to |
|---|---|---|---|---|---|
| 1 | **Gravestroke** `gravestroke` | Might (N) | Greatblade | "Every line it paints lands with the full weight of the brush, like a falling wall." | Might core; rims Hunt (NW) and Runed Steel (NE); Bastion Bridge (S) |
| 2 | **Inkwright** `inkwright` | Arcana (E) | Focus (staff) | "Reads the spells hidden in wet ink and writes them into the air." | Arcana core; rims Runed Steel (NE) and Slow Ink (SE); Prism Bridge (W) |
| 3 | **Vowkeeper** `vowkeeper` | Spirit (S) | Blade & Shield | "Holds the line and the lantern; the squad heals in its shadow." | Spirit core; rims Slow Ink (SE) and Wayfarer (SW); Bastion Bridge (N) |
| 4 | **Swiftquill** `swiftquill` | Grace (W) | Longbow | "Quick as a dry flick of the brush, never where the blow lands." | Grace core; rims Wayfarer (SW) and Hunt (NW); Prism Bridge (E) |

Each card has a colour and ground ring (taking over the race ring, §7) and an axis badge. The player may rename a card
(display only). Card unlock gate: Inkwright keeps today's Magic/Runeborn gate (opens at Goblin Chief, wave 9) unless the
Boss says otherwise (D8).

### 1.3 Cards differ in where they begin, not what they can become
- A start gives **no stats** (0 PP). The **start area** is the start node plus a 3-node "Threshold" of generic small
  nodes (+4% HP, +5% all damage, +1 Ink). After the Threshold the path forks **four ways**: axis core, left connector
  (to the left rim hybrid), right connector (to the right rim hybrid), inward bridge toward the centre.
- Every card can reach every region. What differs is **cost**: leaving your lane is always possible but always paid in
  points, the long way round (Boss 2026-11-30, PoE2-style). See §2.3.
- Nothing else about a card is axis-flavoured: no stat bias, no skill, no ultimate, no rune or Discipline restriction.

---

## 2. Pillar: cross-axis mixing (the heart of the game)

### 2.1 What makes mixing work
| Layer | Mixing support |
|---|---|
| **Tree regions** | All 6 axis pairs have a home: 4 rim hybrids (Runed Steel M-A, Slow Ink A-S, Wayfarer S-G, Hunt G-M) and 2 bridges crossing the centre (Bastion M-S, Prism A-G). |
| **Connectors (new, the price)** | Hybrids and foreign regions are reached only through **connector nodes** (5 per connector): weak smalls (0.5 PP, e.g. +2% HP or +3% damage). No spokes, warps or skip items. The detour is the price of mixing (§2.3). |
| **Confluence notables (new, the payoff)** | One per hybrid region and bridge (6). Each needs ≥ 8 points in **each** of its two axes (hybrid/bridge points count half to both, as the label rule) and is worth ~6 PP, about double a normal notable, rewarding skills that carry tags of both axes (§3.4). |
| **Crossed Brushes keystone (new)** | Centre. Rewards having a strong second axis (§3.5). |
| **Hybrid keystones** | Edge Conduit, Restless Hand, Patient Brush, Withering Line, Many Hands, Quicksilver, Momentum, Last Light, Heart of the Wall, Hoarfrost Ground (v2). |
| **Weapon-delivery runes** | **Edge Cast** (spell through a melee swing) and **Fletched Spell** (spell shot as an arrow) (v2 §5). Focus users get attacks through adaptive skills (Focused Strike, Flurry resolve to spell bolts). |
| **Disciplines** | Inkblade (spells count as attacks), Iron Vow (shield arts without a shield), Prism Hand (two elements) etc. Any card, any Discipline. |
| **Shared pools** | 48 skills and 16 ultimates; no ultimate needs a weapon (§4). |
| **Re-homed race passives** | Most land in hybrid regions as mixing notables (§5.3), e.g. Runic Edge in Runed Steel, Moonlit Arrow in Wayfarer, Glyph Shot in Prism. |

### 2.2 Audit: no rule quietly punishes off-axis weapons or builds
| Possible hidden penalty | v3 rule |
|---|---|
| Card stats favour its axis | None. Starts are 0 PP; the Threshold is generic. |
| Weapon "belongs" to an axis | No. Default weapon only seeds the starter item; no node, rune, ultimate or Discipline reads the card id. Validator: any data that names a card id outside `data/cards/` fails load. |
| Basic attacks of an off-axis weapon scale worse | Basics are scaled by delivery tag (melee arc / projectile / spell bolt / block) from 4 Still Pool notables at equal distance (11) from every start. |
| Ink cap, rune sockets, rune tiers per weapon | Same formula for every weapon and every card. |
| Ultimates tied to weapon | All 16 are `requires: none` (§4.2). |
| Pilot plays off-axis builds badly | Engage range is derived from the build's skills and kit, never from the card (v2 §7). |
| Armour weight vs weapon | Heavy/light/cloth is a stat trade (DEF vs speed) only; never gated or multiplied by weapon, card or skill type. |
| Drops favour "matching" weapons | Weapon family of a drop is uniform (today's `pick.class: uniform`), never the card's default. |
| Label shames hybrids | Build names are pair nouns (Spellblade, Spellshot...) and cosmetic. |
| **Travel distance** | Not a hidden penalty: it is the **intended, visible price** of leaving your lane (Boss 2026-11-30). It is the same for every weapon, so it never punishes a weapon, only a tree route. The auto-path shows the point cost before confirming. |

### 2.3 The long way round: path costs and the trade-off
**Principle:** a pure build spends few points walking and many on power; a cross build spends many points walking
(connector nodes at 0.5 PP) and fewer on power, and gets back **unique** payoffs (Confluences, hybrid keystones, dual-tag
skills) that a pure build cannot have. Versatility and synergy vs raw efficiency.

**Points (Boss 2026-11-30: cap 50).** 1 per level 2-50 (49) + 1 extra at L10, 15, 20, 25, 30, 35, 40, 45 (8) + 16
account Insight points = **73 at cap** (≈ 13.5% of 543 nodes). Cap raised by zone: **30** at switch-over (goblin / mummy /
orc), then **35 / 40 / 45 / 50** with each new zone. Points at cap 30 ≈ 29 + 5 + Insight earned (~6-10) ≈ 40-44.

**Path costs** (points from the start to the first payoff notable of the region; the start itself is free):
| Target | Points | Route | Boss range |
|---|---|---|---|
| Own axis core (first notable) | **5** | Threshold 3 + 2 | 4-6 |
| Own axis keystone | 12 | core interior | |
| Adjacent rim hybrid (entry / Confluence) | **10** / 13 | Threshold 3 + axis edge 2 + connector 5 | 8-10 |
| Own bridge entry | 7 | Threshold 3 + inward 4 | |
| Centre Still Pool | **11** | own bridge half 4 + 4 | 10-12 |
| Other bridge entry | 13 | via centre | |
| Adjacent foreign axis core | 17 | through the adjacent hybrid (10) + connector 5 + 2 | |
| Opposite axis core | **18** | own bridge → centre → far bridge half → far Threshold edge | 16-20 |
| Far rim hybrid (e.g. Runed Steel from Spirit) | 22 | via an adjacent foreign axis or the opposite axis + connector | |

Why connectors are 5 (not 4) at cap 50: with 73 points instead of 63, the same absolute detour would be a smaller share
of the budget and mixing would feel nearly free. 5-node connectors keep the far-cross pathing share at ~37-41% of points
(pure ~11%).

**Budget bands at cap 50** (pathing = Threshold + connector + bridge/centre crossing nodes not themed to the build):
| Build type | Pathing points | Payoff points | Target power (estimator DPS x EHP vs best pure build, same level) |
|---|---|---|---|
| Pure (one axis) | ~8 | ~65 | 100% (reference) |
| Adjacent hybrid (e.g. Runed Steel from Gravestroke) | ~16 | ~57 | **95-105%**: the Confluence and hybrid keystone pay back the detour |
| Bridge / opposite axis cross | ~20-22 | ~51-53 | **88-95%** |
| Far hybrid from a far card | ~27-30 | ~43-46 | **82-90%**: the real PoE2 price, still must clear the current zone |
These bands become test locks (§9). If a cross build falls below its band, raise its payoffs; never add a shortcut.

### 2.4 Payoffs that make the detour worth it
- **Confluence notables ~6 PP** (normal notable 3-4) and active only with ≥ 8 points in both axes.
- **Hybrid keystones net +2 to +3 PP** (axis keystones net 0 to +2) because their price is partly paid in travel.
- **Dual-tag scaling:** skills that resolve to tags of two axes (Edge Cast spells, Searing Edge, Painted Arrow shots) are
  scaled by both axes' nodes, so each payoff point counts twice for them. Their weapon part and spell part still use
  separate stat sets (physical / magic, damage model v2).
- **Crossed Brushes** (centre, 11 away from every card) strengthens the second axis.
- **No skip items:** Seals cannot create edges or allocate unconnected nodes (§3.6). Insight points add points, never
  paths. Single-hero bonus points (§8.2) are more points, not shorter paths.

---

## 3. The round tree (v3 layout)

### 3.1 Axes and ring (unchanged from v2)
Might (N), Arcana (E), Spirit (S), Grace (W). Opposite pairs bridged through the centre as an X.

### 3.2 Size and layout (543 nodes, Boss: keep ~542)
| Region | Nodes | Small | Notable (clusters) | Keystones | Sockets | Start |
|---|---|---|---|---|---|---|
| 4 axis regions (each) | 74 | 54 (incl. 3 Threshold) | 14 (5) | 3 | 2 | 1 (card start) |
| 4 rim hybrids (each) | 30 | 23 | 5 (2), incl. 1 Confluence | 2 | 0 | 0 |
| 8 connectors (axis ↔ hybrid, each, new) | 5 | 5 (0.5 PP) | 0 | 0 | 0 | 0 |
| 2 bridges (each) | 30 | 22 | 6 (2), incl. 1 Confluence | 1 | 1 | 0 |
| Centre "Still Pool" | 27 | 14 | 8 (3) | 3 | 2 | 0 |
| **Total** | **543** | **406** | **96 (35)** | **25** | **12** | **4** |

Change from v2 (542): -4 hybrid starts, +40 connector nodes (hybrids no longer touch the axis starts directly), +1
keystone (Crossed Brushes), axis regions -6 and rim hybrids -3 smalls each to hold the total. 73 points ≈ 13.5% of the
tree: about 15-18 notables and 2-3 keystones for a pure build, 10-13 notables and 2 keystones for a far cross build. There are **no spokes from the centre to the rim hybrids**: a hybrid is reached only through one of its two
axes.

```
                                  [1] GRAVESTROKE
                                     MIGHT (N)
       HUNT (G-M) ==connector== Threshold | core ==connector== RUNED STEEL (M-A)
           ||                            |                           ||
       connector                  BASTION BRIDGE                 connector
           ||                      (M-S, N half)                     ||
 [4] SWIFTQUILL                          |                            [2] INKWRIGHT
  GRACE (W) --Threshold-- PRISM BRIDGE --( STILL POOL )-- PRISM BRIDGE --Threshold-- ARCANA (E)
           ||                     (A-G)  |   (A-G)                   ||
       connector                  BASTION BRIDGE                 connector
           ||                      (M-S, S half)                     ||
     WAYFARER (S-G) ==connector== Threshold | core ==connector== SLOW INK (A-S)
                                     SPIRIT (S)
                                   [3] VOWKEEPER
```
`==connector==` = 5 weak travel nodes. Far hybrids are reached through a foreign axis region (adjacent or opposite).

### 3.3 Distances
The path cost table in §2.3 is the design target. A **tree lint test** computes shortest paths on the real graph and
fails when a start-to-region cost leaves its band (own core 4-6, adjacent hybrid 9-11, centre 10-12, opposite core 16-20,
far hybrid ≥ 20), so a later data edit cannot quietly create a shortcut.

### 3.4 Regions (changes from v2 §3.4 only)
| Region | Change |
|---|---|
| Might | + re-homed notables "Wide Arcs" (Cleave), "Unbroken" (Bloodlust), "Berserker's Thirst" (Bloodlust) |
| Grace | + "Trained Eye" (Hunter's Mark) |
| Arcana | + "Archmage" (Rune Lore; already in v1), "Runeweaver" (Rune Lore: every 5th cast shields the squad) |
| Spirit | Rally cluster: "race synergy" removed; now ultimate gauge + ally-cast effects. + "Rallying Drill" (Banner), "Living Bark" (Mending), "Rune Aegis" (Ward) |
| Runed Steel (M-A) | + **Confluence "Twofold Edge":** skills with both `melee` and `spell` after resolution deal 20% more and cost 1 less Ink. + "Runic Edge" (heavies build runes, burst at 4) |
| Slow Ink (A-S) | + **Confluence "Steeping Ink":** your zones heal allies inside for 1%/s; your heals apply your last element's ailment to enemies in the zone. + "Bloomcaster" |
| Wayfarer (S-G) | + **Confluence "Moving Lantern":** every 5th projectile or dash heals the most-hurt ally 5% ("Moonlit Arrow" re-homed as this cluster's notable) |
| Hunt (G-M) | + **Confluence "Blood on the Run":** kills grant 4 s Haste and 6% heal; +15% damage for skills with `movement` and `melee`. + "Headhunter" |
| Bastion Bridge (M-S) | + **Confluence "Wall of Mercy":** guards and blocks heal the most-hurt ally 2% ("Warden's Grove" re-homed); max-HP-based shields +20% |
| Prism Bridge (A-G) | + **Confluence "Painted Arrow":** projectile attacks gain 15% as your dominant element, projectile spells gain +1 pierce. + "Glyph Shot" |
| Still Pool | + keystone Crossed Brushes |

### 3.5 Keystones (25)
As v2 §3.5 with two changes:
| id | Name | Region | Gain | Price |
|---|---|---|---|---|
| `open_gate` | Open Gate (re-priced) | Spirit | ultimate gauge fills 50% faster | your skill cooldowns 20% longer (was: Birthright disabled) |
| `crossed_brushes` | **Crossed Brushes (new)** | Still Pool | nodes of your **second** axis (by points) are 40% stronger; Confluence needs drop to 5 points per axis | nodes of your top axis are 20% weaker |

### 3.6 Points, cap, respec, phone UI, Seals
- Points and cap pacing: §2.3 (73 at cap 50). Free respec in camp, 3 zooms, auto-path, search, guides as v2 §3.6.
- **Unlock levels rescaled to cap 50:** rune sockets 1 at L1, 2 at L10, 3 at L22 (4th only from Glass Scroll / Single
  Stroke); rune Tier II at L12, Tier III at L28; Ink cap `4 + floor(level x 0.4)` = 24 at L50 (same as v2 at L40);
  Discipline at **L15** (was 12), minor oath at **L35** (was 30); ultimate rune socket at **L18**. With cap 30 at
  switch-over a player already has 3 sockets, Tier II, a Discipline and the ultimate rune; Tier III and the minor oath
  are the reasons to push past 30.
- The region map shows the four card starts as fixed pins; auto-path always starts from the card's own start and shows
  "pathing N / payoff M" for the draft.
- **Seals (Phase 3), capped so they are never shortcuts:** only **Stat Seal** and **Echo Seal** ship. v2's **Crossing
  Seal is removed** (it let a path jump into a neighbour region). Echo Seal does **not** affect connector nodes. Hard rule
  in the validator: no item, Seal, Discipline, keystone or rune may add a tree edge, allocate an unconnected node or
  change a node's PP band.

---

## 4. Ultimates without races

### 4.1 Rules
- **Every card has 1 ultimate slot**, filled from a **shared pool of 16** (today's 16 race x class cells, renamed by
  dropping the race key, re-tagged). Any card, any weapon, any ultimate.
- **All 16 are `requires: none`.** Arrow ultimates cast with a bow use the bow clip and real arrows; on any other kit
  they conjure ink arrows from `cast_origin`. Melee-arc ultimates on a bow/Focus card are spectral ink arcs.
- **No duplicate ultimate within one squad** (like Legend runes). Keeps squads varied; trivial validator.
- **Gauge rule kept:** formula 4.7, max 100, no gain while casting or from `ultimate` events. The per-class
  `dealt/taken/support` multipliers move from class files to **each ultimate's own gauge block** (a support ultimate
  fills faster from support, a tank ultimate from damage taken). Tree `gauge_mod` and Open Gate unchanged. Cast rules,
  wind-up (armored), pilot `use.any_of` and `max_hold_ticks` unchanged.
- **Rune-able:** 1 ultimate rune socket from card level 18. Allowed categories: Element, Affliction, Ward, Power (no
  Shape, Tempo or Trigger, which would break ultimate timing). Costs Ink as normal.
- **Acquisition:** account-wide like skills. Start known: 4 (one per card's default, below). The other 12 come from the
  Skill Library flow (boss first kills and Tomes offer ultimates in their 1-of-3 picks). Practice yard: try any.
- **Weapon set step:** the 4 former race weapon sets now always work (no race match) and scale the equipped ultimate
  (+10% scale plus the existing per-family tweak).
- **Animation:** one `ultimate` wind-up clip per kit (4) reused by all 16; identity comes from the ultimate's VFX and
  camera. Animator to confirm which of today's ultimate clips can serve as the per-kit wind-up.

### 4.2 v1 ultimate pool (16)
Axis tag = search/label hint only; it does not restrict anything.
| # | Ultimate (id) | Old cell | Axis tag | Tags | Effect (as today) | Starter for |
|---|---|---|---|---|---|---|
| 1 | Masterstroke `masterstroke` | Human GS | Might | melee area burst control | 3 x110% arcs, 3rd stuns, hits cut CDs | **Gravestroke** |
| 2 | Unbowed Roar `unbowed_roar` | Viking S&S | Might | warcry taunt buff burst | taunt 7 m, Unbowed, fury burst | |
| 3 | Ruin Whirl `ruin_whirl` (was Ragnarok Whirl) | Viking GS | Might | zone melee duration | following 3 m zone, fury pulses, kills extend | |
| 4 | Thornbloom Cleave `thornbloom_cleave` | Elf GS | Might + Spirit | melee area heal | 180% sweep, 40% of damage heals squad | |
| 5 | Grand Recital `grand_recital` | Human Magic | Arcana | spell buff | all 4 skills ready + Recital 6 s | **Inkwright** |
| 6 | Arcane Singularity `arcane_singularity` | Runeborn Magic | Arcana + Spirit | spell zone shield | 4 m vortex, damage becomes squad shields | |
| 7 | Blood Moon `blood_moon` | Viking Magic | Arcana | spell zone hp_cost | pay 15% HP, 4 m zone 4 s at densest | |
| 8 | Runebreaker `runebreaker` | Runeborn GS | Arcana + Might | leap burst storm zone | leap, 200% + shock, burning glyph | |
| 9 | Commander's Call `commanders_call` | Human S&S | Spirit | warcry taunt ally | taunt 5 m, halve ally CDs, Valor 6 s | **Vowkeeper** |
| 10 | Heartwood Bastion `heartwood_bastion` | Elf S&S | Spirit | taunt zone heal control | taunt + 5 m heal/slow grove 6 s | |
| 11 | Rebirth Bloom `rebirth_bloom` | Elf Magic | Spirit | heal revive | revive 35%, heal 20%, regen | |
| 12 | Bastion Glyph `bastion_glyph` | Runeborn S&S | Spirit + Might | shield taunt | squad shield 15%, taunt | |
| 13 | Called Shot `called_shot` | Human LB | Grace | projectile single crit | 450% forced crit + sunder on toughest, kill readies skills | **Swiftquill** |
| 14 | Executioner's Volley `executioners_volley` | Viking LB | Grace | projectile execute chain | 220% at lowest HP, x2 < 30%, chains on kill | |
| 15 | Glyph Barrage `glyph_barrage` | Runeborn LB | Grace + Arcana | projectile area delayed | 6 spread shots, delayed glyph bursts | |
| 16 | Guardian Seedshot `guardian_seedshot` | Elf LB | Grace + Spirit | heal projectile | heal 15% + regen, then 4 shots | |

Each cell's numbers were tuned for one class's ATK and range. Before the pool opens, the build lab runs every ultimate
on all 4 kits once (64 runs, one gauntlet) and flags any ultimate whose output varies > 25% by kit (risk R3).

---

## 5. What replaces the race features

### 5.1 Birthrights: deleted
| Birthright | Fate |
|---|---|
| Versatile (2 runes of one category) | dropped (fewer rule-breakers to validate) |
| Blood Price (overspend Ink for HP) | becomes Crimson Seal Discipline branch B option |
| Living Ink (free Ward runes, +30% rune heals) | becomes Lantern Vow Discipline branch A option |
| Glyphbound (triggered skills also manual) | becomes Still Hour Discipline branch B option |

### 5.2 Squad synergy without races
- **Race synergy (2/3 of a race) and Alliance (3 different races): deleted.** Alliance was effectively always on for
  most squads (+8% HP, +8% ATK). Recommendation: fold it into base card stats in the switch-over so existing journeys keep
  their difficulty (no balance sweep needed; it is a numeric identity check). Pair/trio synergies were situational and
  are simply removed; the tree replaces them.
- **Squad synergy now comes from:** combo states (set/consume by tags, unchanged), Relay and Shared Ink runes, ally-cast
  triggers, Spirit's Banner/Rally/Protector clusters, Many Hands keystone, Banner Oath Discipline, one Legend rune per
  squad, and no-duplicate ultimates. No automatic "composition bonus" layer (D5 offers a tag-based one if the Boss wants).
- Banner Oath branch B ("race synergy counts you twice") becomes "your warcries also refresh 10 gauge on allies".

### 5.3 The 16 race passives
| Passive | Kept as | Where |
|---|---|---|
| Rallying Drill | notable | Spirit Banner |
| Wide Arcs | notable | Might Cleave |
| Trained Eye | notable | Grace Hunter's Mark |
| Archmage | notable | Arcana Rune Lore |
| Unbroken | notable | Might Bloodlust |
| Berserker | notable "Berserker's Thirst" | Might Bloodlust |
| Headhunter | notable | Hunt (G-M) |
| Blood Rite | keystone Blood Ink (exists) | Might |
| Warden's Grove | Confluence Wall of Mercy | Bastion Bridge (M-S) |
| Living Bark | notable | Spirit Mending |
| Moonlit Arrow | notable in Moving Lantern cluster | Wayfarer (S-G) |
| Bloomcaster | notable | Slow Ink (A-S) |
| Rune Aegis | notable | Spirit Ward |
| Runic Edge | notable | Runed Steel (M-A) |
| Glyph Shot | notable | Prism Bridge (A-G) |
| Runeweaver | notable | Arcana Rune Lore |
All 16 fit inside the 96 notable budget (they replace placeholder notables, so the count is unchanged). Their
`charges`/`trigger` effect types are absorbed into the shared effect vocabulary of `logic/build/`.

### 5.4 Race tree branch and combo capstone
Deleted; all points refunded in migration (as v2).

---

## 6. Example builds (deliberately cross-axis) and their point budgets

### 6.1 Builds
| # | Card (start) | Weapon | Build name (auto) | Skills (key runes) | Tree route | Ultimate | Discipline | In a fight |
|---|---|---|---|---|---|---|---|---|
| P | **Gravestroke** (Might) | Greatblade | Iron Vanguard (pure reference) | Reaping Arc, Crater Leap, Challenge Roar, Battle Trance | Might only: Cleave, Giant's Grip, Sunder, Bloodlust; **Heavy Brush**, **Rooted Mountain** | Masterstroke | Iron Vow | the efficiency baseline |
| A | **Gravestroke** (Might) | Greatblade | Storm Spellblade | Searing Edge, Thunder Leap, Frost Lance (Edge Cast + Storm Ink), Ink Blades | Might edge → connector → Runed Steel: Spellstrike, Elemental Weapon, **Twofold Edge** → **Edge Conduit** → connector → Arcana Storm | Runebreaker | Inkblade | leaps in, burning arcs, violet lances at blade range |
| B | **Swiftquill** (Grace) | **Focus staff** | Storm Spellshot | Chain Spark (Storm Ink), Frost Lance (Fork), Arcane Orb, Storm Brand | Grace Precision + Volley → own Prism Bridge: **Painted Arrow** → centre → Arcana Storm | Glyph Barrage | Far Brush | far back, forked lances and chain sparks, crits from Grace nodes |
| C | **Inkwright** (Arcana) | **Longbow** | Ember Archer | Scatter Shot (Ember Ink), Frost Lance as **Fletched Spell** (Kindle), Arrow Rain, Ember Field | Arcana Ember → own Prism Bridge: Elemental Arrows, **Painted Arrow** → centre → Grace Volley; **One Color (fire)** | Called Shot | Prism Hand | burning arrow fans, spells fly as arrows |
| D | **Vowkeeper** (Spirit) | **Greatblade** | Blood Skirmisher (berserker) | Iron Cyclone, Crater Leap, Battle Trance, Mending Ink | Spirit Mending (short) → Bastion Bridge → centre → Might Bloodlust → connector → Hunt: **Blood on the Run**; **Blood Ink**, **Last Light** | Ruin Whirl | Crimson Seal | pays HP to spin, heals back with Spirit nodes, stronger near death |
| E | **Gravestroke** (Might) | **Focus staff** | Mending Oracle (healer) | Sanctuary, Dawn Nova, Warding Veil, Frost Lance | Might Giant's Grip (HP) → Bastion Bridge: **Wall of Mercy**, **Heart of the Wall** → centre → Spirit Mending + Ward | Rebirth Bloom | Lantern Vow | big-HP healer, heals scale from max HP |
| F | **Swiftquill** (Grace) | Greatblade | Storm Spellblade (build A from the far card) | same as A | Grace → connector → Hunt → connector → Might edge → connector → Runed Steel → connector → Arcana Storm | Runebreaker | Inkblade | same fantasy, fewer power nodes |

### 6.2 Point budgets at cap 50 (73 points; design estimates, the estimator confirms)
| # | Build | Pathing points | Payoff points | Payoff notables / keystones | Target power vs P |
|---|---|---|---|---|---|
| P | Iron Vanguard (pure) | 8 (Threshold 3 + 5 between clusters) | 65 | ~17 / 3 | 100% |
| A | Storm Spellblade, near card | 16 (Threshold 3, axis edge 2, 2 connectors 10, misc 1) | 57 | ~14 + Twofold Edge / 2-3 | 95-105% |
| B | Staff Spellshot from Grace | 20 (Threshold 3, bridge interior 6, centre 4, far Threshold edge 4, misc 3) | 53 | ~13 + Painted Arrow / 2 | 88-95% |
| C | Bow Ember Archer from Arcana | 20 (mirror of B) | 53 | ~13 + Painted Arrow / 2 | 88-95% |
| D | Spirit berserker | 27 (Threshold 3, bridge 8, centre 4, far edge 4, connector 5, misc 3) | 46 | ~11 + Blood on the Run / 2 | 82-90% |
| E | Might healer with staff | 21 (Threshold 3, centre 4, far edge 4, bridge interior 6, misc 4) | 52 | ~13 + Wall of Mercy / 2 | 88-95% (support score) |
| F | Spellblade from far card | 30 (Threshold 3, 4 connectors 20, region edges 7) | 43 | ~10 + Twofold Edge / 2 | 82-90% |

At cap 30 (switch-over, ~42 points) the same shapes hold with fewer payoffs: pure ~34 payoff, adjacent hybrid ~26, far
cross ~12-15. A far cross build is therefore a **late** build: playable at 30 (it reaches its Confluence) but it only
comes into its own toward 40-50. That is intended and matches the PoE2 feel the Boss asked for.

Read: A and F are the same build; F pays 14 more points of travel, loses ~4 notables, and lands in the "far" band. That is the intended PoE2-style trade: Swiftquill *can* be a spell-sword, it is just less efficient at it
than Gravestroke, and in exchange keeps Grace's speed/crit nodes along the way.

---

## 7. Character look without races
- **Face style (cosmetic):** the 4 existing race heads (`art/characters/studio05/v1111/race/race_heads.glb`: Human,
  Viking with war paint, Elf, Runeborn) become free face styles in the look panel, renamed **Plain, Warpaint, Sylvan,
  Glyphmarked**. No stats. Cost: tiny; the head swap already works through the card look path. Recommended (D4).
- **Armour look variants:** class armour paths use `{race}` for the trim variant; it reads the face style instead
  (same 4 values, so every existing armour model is reused and no card changes appearance in migration).
- **Weapon styles:** the 16 race weapons (`race_<race>_<family>_weapon`) and 4 race shields become 4 **weapon styles**
  per family. Item ids are kept (cheap, saves stay valid); display names drop the race word. Drops pick the style
  uniformly (`pick.race` → `pick.style`).
- **Default outfit:** today "outfit follows class" (Boss 2026-11-17). Options: (a) follows the **card** (Gravestroke wears
  the old greatsword armour look, etc.; stable when weapons swap), (b) follows the **held weapon** (outfit changes when the
  weapon changes). Recommendation (a): cards map 1:1 to the old classes, so it is zero art and zero surprise. Fashion
  overlays are unchanged. Pending Boss (D6).
- **Ground ring and badge:** race colour ring → card colour ring; the Runeborn glyph ring goes to Inkwright.

---

## 8. Disciplines and squad modes

### 8.1 Disciplines
Confirmed as v2 §4: 10 Disciplines (+2 reserved), unlocked once per account by Trials, any card any Discipline, 1 per
card from L15 + minor oath at L35 (rescaled for cap 50), free swap. Changes: Living Ink, Blood Price, Glyphbound added as branch options (§5.1); Banner Oath
B reworded (§5.2); no Discipline text may name a card.

### 8.2 Squad modes with 4 fixed-start cards (still open, D2)
| Item | **3 equal** | **1 main + 2 support** | **Single hero** |
|---|---|---|---|
| Who fights | pick 3 of the 4 cards (today's SQUAD_MAX 3) | pick 1 main + 2 of the other 3 | pick 1 of the 4 |
| What the choice means | which axis start is missing; any build can cover it | main may be any card; supports keep full tree, reach less | the start is the hero's whole tree origin |
| Tree points | 73 each | main 73; supports 44 (60%) | 73 + 12 bonus (more points, never shorter paths) |
| Skill slots | 4 | main 4; supports 3 | 4 + 2 on a second weapon set (wire bump) |
| Ultimate | 1 each, no duplicates | main 1; supports 1 each, no duplicates | 1 (+1 second ultimate at L35 optional) |
| Discipline | 1 + minor at L35 | main 1 + full second at L35; supports minor only | 2 full |
| Ally-based runes/keystones | as written | as written | retarget to self / hidden (v2 §6) |
| Benched card | keeps level; XP share unchanged from today | same | same |
Budgets live in `data/build/squad_modes.json`; the Boss's choice is a data switch.

---

## 9. Balance additions (on top of v2 §8)
- **Path-cost lint (new test):** shortest start-to-region costs stay in the §3.3 bands; no edge may bypass connectors.
- **Detour-payoff locks (new test):** the estimator scores the best build of each archetype from each card at L50 and
  checks the §2.3 bands: pure 100%, adjacent hybrid 95-105%, bridge/opposite 88-95%, far hybrid 82-90%. Below band =
  payoffs too weak (raise Confluence/hybrid keystones); above band = mixing is free (lengthen connectors). At each zone
  cap (30/35/40/45) the bands widen by 3 points below. Every far build must still clear the current zone in the full sim (viability floor).
- **Ultimate kit spread:** one run per ultimate per kit; flag > 25% spread (§4.2).
- **Ultimate parity:** median gauntlet value of each ultimate within ±20% of the pool median (lock after Phase 2).
- **Confluence/Crossed Brushes** join the interaction matrix (25 keystones x 10 Disciplines x 61 runes x 6 Confluences).
- **Alliance fold-in check:** a fixed squad on goblin waves gives identical outcomes before/after migration (seeded).

---

## 10. Migration of race things

### 10.1 Code and data
| Today | Becomes |
|---|---|
| `data/races/{human,viking,elf,runeborn}.json` | `look` → `data/look/face_styles.json`; `classes.*.ultimate` → `data/ultimates/pool.json` (16, re-keyed); `classes.*.passive` → re-homed notables (§5.3), file content deleted; `synergy`, race `skill_tree`, `default_class` deleted; `color`/`mockup` → `data/cards/*.json`; `unlock` → card unlock |
| `data/races/rules.json` | gauge, caps, `fury_factor`, ultimate rules → `data/ultimates/rules.json`; `boss_types`/`elite_types` → `data/combat/` (pilot still needs them); `alliance` deleted (folded); `starter_races` → starter face style per card; vocabulary → `logic/build/` vocabulary |
| `data/loot/race_drops.json` | `weapon_drops.json`, `pick.style: uniform` |
| `data/items/catalog.json` race_* (24 ids), `sets.json` 4 race sets, `starter_kits.json` `{race}` | ids kept, names reworded; sets kind `weapon_style`, no race match, step scales the equipped ultimate; `{race}` → `{style}` |
| `data/tutorial/steps.json` race group, `unlocks.json` `races: [runeborn]` | race steps deleted (old progress counts them done); `locked.cards: [inkwright]` |
| `logic/race_data.gd` (373 lines) | deleted; split into `ultimate_data` + face styles in `logic/build/` |
| `logic/race_ultimates.gd` (545) | moved to `logic/build/ultimates.gd`, keyed by ultimate id (cast, burst, zone, jobs kept) |
| `logic/race_passives.gd` (707) | gauge + action runner + triggers move into `logic/build/`; passive cells deleted |
| `logic/race_sets.gd`, `race_drops.gd` | weapon-style sets / weapon drops |
| `logic/card_deck.gd` race fields (`race`, `NO_RACE`, `has_race`, `gear_race`, `squad_races`, `set_race`) | card ids `gravestroke/inkwright/vowkeeper/swiftquill`; `style` look part (cosmetic, via `card_look`); "can join squad" no longer needs a race |
| `logic/squad_member.gd` synergy | deleted |
| `logic/commands.gd` `card_race`, `tree_reset_race` | deleted (style through `card_look`) |
| `logic/auto_pilot.gd` race refs, `unlocks.gd` `locked_races`, `tutorial.gd` race group | ultimate slot; `locked_cards`; group removed |
| `logic/net/skill_net.gd` `race_net` v1, `logic/net_wire.gd` `FIGHTER_FIELDS` | `ult_net` v1 `[1, ult_id, fire_at, fire_below_hp, ult_move]`; wire VERSION 4 → 5 |
| `server/rooms/room.gd` tree branches class/race/combo | new tree allocation validation |
| `client/race_picker.gd`, `race_badge.gd`, `race_ground_ring.gd`, `card_tokens.gd` race colours, `item_assets.gd card_race`, `studio05_character_model.gd` race weapon naming, RaceButton in `card_deck_screen.gd`/`card_character_screen.gd`, tutorial overlay | picker deleted (face style in look panel); card badge/ring/colours; `card_style`; style naming |
| Tests: `test_races`, `test_race_passives`, `test_race_ultimates`, `test_race_ult_cells`, `test_race_ult_actions`, `test_race_sets`, `test_race_drops`, `test_race_weapon_swap`, `test_race_look`, `test_race_gear_v2`, `test_race_gear_lv15_look`, `test_race_weapons_lv15`, `test_item_look_by_race`, `test_tutorial_*`, `test_card_deck`, `test_skill_net` | ultimate action/cell tests kept and re-keyed by ultimate id; passive and synergy tests deleted (replaced by notable tests); look tests re-keyed by style; new tests: no-race-reference, travel parity, ultimate kit spread, save migration |
| Tools: `tools/localstack/fixtures/*_<race>.json`, race shot scripts | fixtures migrated by the same save migration; shot scripts renamed when touched |

### 10.2 Save migration (one-time, idempotent, profile version bump)
1. Class card → axis card: greatsword → Gravestroke, magic → Inkwright, sword_shield → Vowkeeper, longbow → Swiftquill.
   Level, XP, look, gear, fashion kept. Squad order kept.
2. `race` → look `style` (same value), so the head and armour trim look identical after migration. A raceless tutorial
   card gets its old starter race as style.
3. The card's current ultimate cell (race x old class) becomes its equipped ultimate and is marked known; the 4 card
   starters are also known. (Every player keeps the ultimate they had.)
4. All tree points refunded (class/race/combo branches); class reset gold of the last 30 days refunded (v1/v2 rule).
5. `unlocks.magic_runeborn` → Inkwright unlocked + Glyphmarked style unlocked (if styles are gated; recommended not).
6. Race tutorial steps marked done; race weapon items keep ids; race set bonuses now always active.
7. Online: server migrates on load; clients below wire v5 are refused with "update" (existing version check).

---

## 11. Phase plan (v2 §9.2 with race work placed)
**Structure note:** the new `logic/build/` module, the ultimate pool and the deletion of `logic/race_*` are
logic-structure changes; one ADR (`docs/adr/0002-build-module.md`) covers all three and needs the Boss's OK (D1).

| Phase | Scope (additions to v2 in bold) | Size (agent-weeks) | Exit proof |
|---|---|---|---|
| 0 Yard pipeline | as v2 + **4 card starts and Thresholds in the 120-node slice, 4 starter ultimates via the pool (no race lookup)** | 4-5 | deterministic replay; layering test; Boss builds a spell-sword from Gravestroke and from Swiftquill on a phone |
| 1 Yard prototype | as v2 + **all 16 ultimates in the pool with per-kit wind-up clips, ultimate rune socket, connectors, 3 Confluences, path-cost lint, pathing/payoff readout** | 5-6 | pilot within 5 win-rate points of today; ultimate kit-spread report; first detour-band measurement |
| 2 Content + switch-over | as v2 + **race removal: card ids, face styles, weapon styles, alliance fold-in, save migration, tutorial without race steps, wire v5** | 8-10 | detour-band and ultimate locks pass; alliance fold-in identity check; every journey on the new module; migration test on all localstack fixtures |
| 3 Retire old + online | as v2 (but no cap change here: the cap rises 35 / 40 / 45 / 50 only with new zones, each with a detour-band check) + **delete `logic/race_*`, race client files and tests; no-race-reference test** | 4-6 | room replay = offline sim; grep test finds no race module |
| 4 Later | as v2 | - | - |

---

## 12. Decisions for Boss (open only)
Settled by the Boss on 2026-11-30 and no longer asked: no class, no races, 4 axes, 4 cards locked to the 4 axis starts,
weapons free per card, cross-axis mixing as the core but paid by the long way round, level cap 50 with a ~542-node tree
(543 here, 73 points). v2's D5-D8, D12, D13 and D15 are carried
with the v2 recommendation unless the Boss objects.

| # | Question | Recommendation |
|---|---|---|
| D1 | Approve ADR 0002: new `logic/build/` module beside the old engine, ultimate pool, removal of `logic/race_*` | Yes; old game keeps working until each journey switches |
| D2 | Squad mode | Still open; design supports all three. Decide before Phase 2 |
| D3 | Ultimates: 1 slot per card from a shared pool of 16, no duplicates in a squad, 1 rune socket | Yes as written |
| D4 | Keep the 4 race heads as free cosmetic face styles (Plain/Warpaint/Sylvan/Glyphmarked) | Yes, art exists and cost is tiny |
| D5 | Squad synergy without races | No automatic composition bonus; fold Alliance +8% into base stats |
| D6 | Default outfit rule | Follows the card (1:1 with old classes, stable on weapon swap); alternative: follows held weapon |
| D7 | Card names and flavours (Gravestroke, Inkwright, Vowkeeper, Swiftquill) | Approve or rename (data only) |
| D8 | Inkwright stays locked until the Goblin Chief (today's Magic/Runeborn gate) | Keep; it is the tutorial's existing beat |
| D9 | Detour price bands (vs best pure build): adjacent hybrid 95-105%, bridge/opposite 88-95%, far hybrid 82-90%; path costs own core 5 / adjacent hybrid 9 / centre 11 / opposite core 18 | Yes; it makes mixing a real choice without making far builds unplayable. Boss may ask for a steeper or gentler price (one data change) |
| D10 | Ultimate acquisition: 4 known at start, 12 via boss first kills/Tomes | Yes; practice yard can try all |

---

## 13. Top risks
1. **Animation on any weapon:** ~21 cast/shout/throw clips (v2) plus 4 per-kit ultimate wind-ups; ultimates made for one
   class (arrow volleys, arcs) must read well on every kit.
2. **Ultimate balance across kits:** 16 cells were tuned for one class each; free choice may expose outliers (kit-spread
   and parity checks, §9).
3. **Detour price wrong in feel:** too steep and far builds feel like traps; too gentle and mixing is free and cards
   lose meaning. Bands are locked by test and tuned with connector length / payoff strength only (never shortcuts);
   the Boss's play decides the final steepness.
4. **Loss of race identity/content:** players who liked a race lose passives and synergy; mitigated by face styles,
   re-homed passives and migrating the equipped ultimate.
5. **Combinatorial power** with mixing rewards stacked (Crossed Brushes + Confluence + Inkblade + Edge Cast); interaction
   search must include them.
6. **Phone usability of a 543-node tree**, pilot with hybrid ranges, two systems in parallel (as v2).
7. **Migration breadth:** race appears in ~110 logic/client/data/test files (grep), wire bump, tutorial and fixtures.

## Boss decision log (PO, 2026-11-30)
- Insight points (16, account-wide) are KEPT. Source: quests, in a future quest system (not designed yet). Until quests exist, Insight stays 0 and only level + every-5th-level points apply (57 at cap 50).
- Boss answers on §Decisions (2026-11-30): D1 ADR / new logic/build module = YES, go. D2 squad = 3 equal cards (as today). D3 ultimates = REMOVED (no ultimate slot/pool/gauge; open: what happens to the 16 ult effects). D4 race heads = free cosmetic styles, yes. D6 default outfit follows the CARD. D7 card names = Boss asked what they mean (pending). D9 detour price bands = recommended values.
- Boss 2026-11-30: old skills and the 16 ultimate effects need not be preserved — new skills may be made from scratch ("just make new ones, why care"). Reuse old assets only where convenient. Start Phase 0 now.
- starts on inner ring; cost from route design, not distance (Boss 2026-12-02). The 4 card starts sit on a small ring around the Still Pool facing out to their axes; path-cost bands unchanged, enforced by one door per start, no links between start areas, gated bridge spines to the centre, few doorways and long connector chains (`phase1_tree_full.md` §2.0).

## v3.1 changes (Boss decisions 2026-11-30, authoritative over the sections above)
Phase 0 is built on these; ADR: `docs/adr/0002-build-system.md` (the ADR number 0002 was free; §11's `0002-build-module.md` is that file).
1. **No ultimates at all.** No ultimate slot, pool, gauge, ultimate rune socket, kit wind-ups or ultimate tests. §4 is
   void; §2.1/§2.2 rows about ultimates, §3.5 Open Gate's gain (gauge), §3.6 "ultimate rune socket at L18", §8.2
   "Ultimate" row, §9 "ultimate kit spread / parity" and §10.2 step 3 are dropped. Spirit's Rally cluster needs a new
   theme (ally-cast effects, no gauge); Open Gate gets a new gain in Phase 1. `data/combat/ultimates.json`,
   `logic/race_ultimates.gd` and the gauge are deleted in Phase 3 with nothing to migrate.
2. **Skills are designed fresh.** The 16 class skills, the v1/v2 skill lists and the 16 ultimate effects need not be
   preserved; Phase 1 designs a new pool on the new tags/deliveries/runes. Old code/assets are reused only where
   convenient (clips, VFX). Re-homed race passives (§5.3) are optional ideas, not obligations.
3. **Squad = 3 equal cards** (as today). §8.2 D2 closed: 3 equal; single-hero/main+support columns are not built.
4. **Cards:** 4 hero cards, one per axis start (Might/Arcana/Spirit/Grace); weapons free; default outfit follows the
   card (D6); race heads become free cosmetic face styles (D4). Names Gravestroke/Inkwright/Vowkeeper/Swiftquill are
   provisional (D7 pending).
5. **Cap 50, tree ~543 nodes, cross-axis = long way round with the recommended path-cost bands (D9).** Insight points
   kept but 0 until a quest system exists, so points at cap = 57 (49 + 8), not 73; §2.3 budgets are re-measured in Phase 1.
6. **Build alongside, prove in the practice yard, switch per journey later**; the live game keeps working throughout.

## Damage model v2 (Boss 2026-12-01, authoritative over every earlier damage/defence text)
- PEN/CRIT model from the players' damage calculator sheet. Every hit (player or monster) = set ATK x power x
  increased/more, then pairs that subtract first and floor at 0.2: **A** PEN vs DEF (or MPEN vs MDEF), knee at
  d = 1.5, or on a crit crit_damage vs crit_resist ignoring DEF/MDEF, one cap x8 for both paths; **B** damage_bonus vs
  damage_reduction; **C** element_bonus vs element_resist (after element_pen) per element; + flat (not x A).
- **Physical vs magic sets:** attacks use ATK/PEN vs DEF, spells MATK/MPEN vs MDEF; crit works for both. One set per hit:
  a spellblade skill (Edge Cast, Fletched Spell) is two parts, the weapon impact physical and the released spell magic,
  each mitigated and crit-rolled on its own (Boss 2026-12-01; never "the better set"). Monsters have DEF and MDEF; some bosses wall one set.
- **Elements:** neutral (no element), fire, frost, storm, blight. Physical is not an element; a neutral attack is a
  plain physical hit, a neutral spell pure magic. Element runes convert neutral into an element.
- **Hybrid** (sword/dagger holders who want magic, spellblades): tree/rune `stat_as` mods ("ATK also counts as MATK",
  "PEN as MPEN") sit in the Might-Arcana hybrid regions and cost the detour; measured: ~90% of a pure build on even
  bosses, best on mixed-defence fights (pyramid pair).
- Final bonus% / final reduction% do not exist. Tables, item tiers, monster profiles, balance results and the item
  migration map: `stats_items_monsters.md`. All numbers are placeholders until the Boss plays.
