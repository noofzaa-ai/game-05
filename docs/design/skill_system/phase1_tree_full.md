# Phase 1: the full round tree (543 nodes) — generator, layout, measurements

Combat designer, 2026-12-01. This is the build of `phase1_tree.md` (content) into real data: every node individually
defined in `data/build/tree.json`, generated from the hand-authored `data/build/tree_spec.json`. Numbers are
placeholders until the Boss plays. Hooks and attributes: `phase1_connection_grammar.md`.

## สรุปสำหรับ Boss (ภาษาไทย)
- ต้นไม้ครบ 543 จุดแล้ว: โหนดเล็ก 366 + ทางเดิน 40, โหนดเด่น 90 + Confluence 6, คีย์สโตน 25, ช่อง Inkstone 12, จุดเริ่ม 4
- ทุกโหนดมีค่าจริง (ค่าแกน Weight/Wit/Heart/Flick + ค่าสเตตแบบมีแท็ก) โหนดเด่นเกือบทั้งหมดเป็น "กินตะขอหนึ่ง ให้อีกตะขอหนึ่ง"
- **ผังใหม่ (Boss 2026-12-02):** จุดเริ่ม 4 การ์ดอยู่วงในติดศูนย์กลาง (แบบ PoE2) หันออกไปทางแกนของตัวเอง ใกล้กันแต่ไม่ถูก:
  ราคามาจาก "การออกแบบเส้นทาง" ไม่ใช่ระยะ (ประตูเดียวต่อจุดเริ่ม, ไม่มีเส้นเชื่อมระหว่างจุดเริ่ม, ศูนย์กลางเข้าได้ทางสะพานเท่านั้น)
- วัดบนกราฟจริงแล้ว: แกนตัวเอง 5, ลูกผสมข้างบ้าน 11, ศูนย์กลาง 11, แกนตรงข้าม 18, ลูกผสมไกล 24 แต้ม (ตรงแถบที่ Boss กำหนด)
- ไม่มีทางลัด: Inkstone เป็นปลายทางเดี่ยว ไม่เพิ่มเส้น, แต่ละภูมิภาคเข้าได้หลายทาง (ตัดโหนดไหนก็ยังมีทางอื่น แต่แพงกว่า)
- วงจรบิลด์ 40 แบบในแคตตาล็อก: การ์ดละ 39-40 แบบทำได้ใน 57 แต้ม (เลเวล 50) และ 17-19 แบบใน 34 แต้ม (เลเวล 30)
- ดูต้นไม้จริงทุกจุดได้ใน Game Studio แท็บ "ต้นไม้วงกลม" (ซูม/เลื่อน, กดโหนดดูรายละเอียด, เส้นทางสั้นสุดจากการ์ดที่เลือก)

## 0. Level gates (Boss 2026-12-10) - supersedes the bands in sections 2, 5, 6 where they differ

Boss: mixed zones (the 4 rims) open at **Lv15**, Bastion and its mirror Prism at **Lv20**; nothing foreign (a neighbouring
axis, the other bridge, the Still Pool, a far rim) before Lv20. Points (card_build points_at): Lv14 = 14, Lv15 = 16,
Lv19 = 20, Lv20 = 22. Done in the generator by lengthening travel only (no content removed, no stat on the extra nodes):

- **Rim trails**: still leave the flank wheel P1/P2 on the rim's side; length = whatever makes the rim's first node cost
  `layout.rim_entry` [15, 16] (8 travel nodes; the first 5 keep the connector lines, 3 plain travel).
- **Bridge trails** (new regions `conn_<axis>_bastion|prism`, 14 travel each, 5 with connector lines): the bridge spine no
  longer hangs off T3; it is entered only by a trail from an axis wheel to its gate end, so the bridge's first node costs
  `layout.bridge_entry` 21 (Lv20). Port and bend chosen by fewest edge crossings, then fewest nodes, then least crowding.
- Nodes 543 -> **623** (+80 travel), edges 629 -> 709, regions 19 -> 23; crossings 5 (all in the Still Pool, unchanged).

First node of a region, points (before -> after; every start sees the same by symmetry):

| from a start to | before | after | gate |
|---|---|---|---|
| own rim (x2) | 10 | **15** | Lv15 (16 pts), not Lv14 |
| own bridge (Bastion / Prism) | 4 | **21** | Lv20 (22 pts), not Lv19 |
| Still Pool | 10 | **22** | after Lv20 |
| other bridge | 11 | **23** | after Lv20 |
| neighbouring axis | 16-17 | **25** | after Lv20 |
| opposite axis | 16 | **37** | later still |
| far rim | 23 | **38** | later still |

Side effects measured (tests/test_build_tree.gd, test_build_sim.gd): engines a card reaches in 57 points 40/40/39/39 ->
Gravestroke 20, Inkwright 21, Vowkeeper 22, Swiftquill 23; in 34 points (cap 30) 17-19 -> 6/5/4/4; E14 Vein Reader and E39 Unwavering Breaker fit no card in 57 points
(Build Lab builds them with Insight 73), E03/E33 moved to Inkwright (cheaper there); Gravestroke to 40 Wit 26 -> 33;
Vowkeeper's nearest B (damage_bonus) node 11 -> 16 points (its own core has none). Engines still closing: 39/40.

## 1. Files and how to re-run
| File | Role |
|---|---|
| `data/build/tree_spec.json` | **Hand-authored.** Every notable, keystone, Confluence, socket: id, name, effect text, mods, hooks, price, loop, grip group, keystone guard length; per-cluster lead-in lines; per-axis defence / stat-set / verb small lines and names; hybrid dual/extra/grip lines; connector lines; Still Pool content; layout constants. |
| `tools/build_tree/gen_tree.py` | **Deterministic generator** (no randomness, fixed insertion order, rounded floats). Places the spec on the fixed layout (§2), fills attribute grants, measures region links, socket radii and the path-cost table, writes `tree.json`. `--check` fails if `tree.json` is stale. |
| `data/build/tree.json` | **Generated.** `meta` (path costs), `regions` (19), `nodes` (543, one line each), `edges` (629). |
| `data/build/tree_test.json` | The old Phase 0 20-node test tree, still used by `test_build_skills.gd` / `test_build_data.gd` (`BuildData.load_from(dir, BuildData.TEST_TREE)`). |
| `tools/build_tree/gen_engines.py` | Exports the 50 design skills, 61 design runes (hooks, kit needs, attribute gates), weapon kits/requirements and the 40 engines of `phase1_engines.md` to `data/build/engines_catalogue.json` (the diversity-test fixture, §5.9). |
| `tests/test_build_tree.gd` | Counts, bands, shortcuts, routes, grips, keystones, attributes, diversity test. |

Re-run after editing the spec: `python tools/build_tree/gen_tree.py && python tools/build_tree/gen_engines.py && python tools/game_studio/extract.py`.

### Node fields (tree.json)
`kind` start | small | travel | notable | confluence | keystone | socket · `name` · `region` · `axis` (single-axis regions) or `axes`
(two-axis regions) · `cluster` · `role` (threshold, lead_in, grip, defence, stat, verb, dual, stat_as, connector, gate,
bridge, payoff, enabler, amplifier, convert, ink, energy, attributes) · `attributes` {weight|wit|heart|flick: n} ·
`choice` (travel only: `{from: [two attributes], value: 2}` = the player may take +2 of one instead of +1/+1) · `mods`
(modifier language) · `text` · `consumes`/`produces` (hook ids) · `weapons`/`grip` · `requires` (Confluence axis points)
· `price`/`loop` (keystones) · `pos` [x, y] and `polar` [r, deg] for drawing · `radius` (sockets: node ids within 3 hops).

### Loader / validator changes (logic/build)
- `vocab.gd`: node kinds `travel`, `confluence`, `socket`; region kinds; the closed **hook vocabulary** (13 events, 12
  enemy states, 6 hero states, 4 resources) + `FIGHT_HOOKS`; attributes; grip groups; kit words `one_hand`, `light`,
  `reach`, `blunt` (plan O3/Q6); new stat words `ink`, `energy_gain`, `attack_speed`, `cast_speed`, `heal_power`,
  `shield_power`, `move_speed` (grammar §6.1); mod fields `while` (hero states) and `kit` (held weapon kit).
- `modifiers.gd`: a mod with `while`/`kit` only applies when those words are in the hit tags (nothing raises them yet,
  so conditional lines stay **off**, never always-on). `against` may name an enemy state.
- `build_data.gd`: strict tree parse (unknown key, stat, tag, hook, attribute, kit, weapon, region or grip = load error);
  sockets must be leaves; starts never touch; each card start reaches every node with other starts as walls; a
  Confluence needs `requires` in exactly 2 axes; keystones/sockets/starts give no attributes; sockets no stats.
- `tree.gd`: `distances`, `attributes_of`, `axis_points_of`, `grow_to`, `assemble_cost` (greedy Steiner estimate
  incl. attribute and Confluence needs, phase1_engines §5.4). Nothing may add an edge.

## 2. Layout (what the generator builds)

### 2.0 Inner-ring starts; cost from route design, not distance (Boss 2026-12-02)
The 4 card starts sit on a small inner ring right around the Still Pool (r = 240 of an 886 tree radius, 27%; before:
r = 560, 64%), each facing outward toward its axis (Might N, Arcana E, Spirit S, Grace W). The tree grows outward from
there. Starts are physically side by side (339 units between neighbours, 480 across) but the **graph** keeps every
band. Positions are drawing-only (`layout.geometry` in the spec); path costs come only from edges.
```
                        . . . MIGHT core (outer wheels P3 P4 P5, keystones) . . .
          HUNT ===trail(5)=== P1 ---+--- P2 ===trail(5)=== RUNED STEEL
                               \    |    /
                                 T3 (hub)          <- the ONLY door: [M] -> T1 -> T2 -> T3, walking outward
                                 T2   \
                                 T1    s1..s5  Bastion spine curls back AROUND the start
                                [M]      |
     GRACE ..T3-T2-T1-[G]   s6 gate . . s6 gate . . s6 gate   [A]-T1-T2-T3.. ARCANA
                             (Prism)  ( STILL POOL )  (Prism)
                                        s6 gate
                                [S]      |
                                 T1    s1..s5  Bastion spine from Spirit's T3
                                 T2   /
                                 T3 (hub)
                               /    |    \
      WAYFARER ===trail(5)=== P1 ---+--- P2 ===trail(5)=== SLOW INK
                        . . . SPIRIT core (outer) . . .
 [M] [A] [S] [G] = Gravestroke, Inkwright, Vowkeeper, Swiftquill starts on the inner ring. No edge between any two of
 them or their Thresholds; the Still Pool sits between them but only the four s6 gates open into it.
```
**Routing rules that make "close" expensive** (Boss: "close does not mean cheap"):
1. **One door per start.** A start has exactly one edge, to its own Threshold, and the Threshold walks **outward**,
   away from the centre and the neighbouring starts (test lock).
2. **No direct links between start areas.** Neighbouring starts are 339 units apart with only empty space and their
   own spines between them; start to start costs 19-20 points (opposite 19, adjacent 20).
3. **The centre is next to every start but gated.** The Still Pool is reached only through a bridge spine: from the
   hub T3 (3 points out) the spine runs 6 nodes and **curls back around the start** to a gate just inside it. On
   screen the gate is ~60 units from the start; on the graph it is 9 points. First Pool node 10, first notable 11. The
   Pool has 8 doorways in total (2 per gate) and no other entry.
4. **Few doorways between regions.** 28 inter-region edges in the whole tree. A core has exactly 3 exits (two rim
   trails leaving its flank wheels P1/P2, and its bridge spine); a rim hybrid has exactly 2 entries (one 5-node
   connector from each of its axes); a far hybrid or a foreign core is reachable only through a foreign region.
5. **Long connector chains.** Every rim trail is 5 travel nodes with no side branches (test), so an adjacent hybrid
   costs 11 although its nearest node is a short hop on screen.
6. **Multiple routes per region, each priced** (unchanged): cutting any node on a card's shortest route to a region
   still leaves another, dearer route (test).

Measured "close is not cheap" (new test lock): within 35% of the tree radius of each start there are 53-56 foreign
nodes (before: ~27); the cheapest is 4 points (the first bridge node), the mean 10.7-11.1, the nearest Still Pool node 10.

**Drawing changes inside a core (no cost change):** wheels P1/P2 flank the hub T3 (r 455), P3/P5 (r 705) and P4 (r 770)
sit outward; grip fans turn (3-degree sweep) to the direction that crosses no edge; the central spoke T3 -> P4 now
passes through the P1-P2 cross-road small (a "+" junction drawn as one node, +1 edge per axis) so the two roads never
cross; a deterministic tidy pass pushes overlapping discs apart (starts and Thresholds fixed). Result: 0 overlapping
nodes, 0 nodes lying on a foreign edge, 5 edge crossings, all inside the Still Pool where the two bridge crossings
meet (before: 29 crossings, 65 overlaps). The Game Studio tree tab puts each card label on the free side of its start
(the spine curls round the other side), Still Pool keystone labels sideways, and bridge names beside their wheel.

### 2.1 Region structure (unchanged topology)
```
 axis region (74) = start -> Threshold T1-T2-T3 (hub)
                    T3 -> wheel P1 (m1) and wheel P2 (m1)         (P1/P2 flank the start, 2 points from it)
                    P1 -m3..road(2)..m1- P3 -m3..road(1)..m2- P4 -m5..road(1)..m3- P5 -m1..road(2)..m3- P2
                    P1 -m2==m2- P2 ; T3 ..road(3).. P4 (the central spoke)
                    5 wheels x 5 lead-ins = 25; notables hang off ring nodes; the grip wheel feeds 3 grip notables
                    through 8 weapon grip smalls (a fan); 3 keystones at the end of guard spurs (2-3 smalls);
                    2 socket leaves.
 connector (5)    = flank wheel m1 (P1 or P2, the side of the rim) .. 5 travel nodes .. rim wheel m1
 rim hybrid (30)  = two wheels (one per axis side), entries joined; outer road m4 - x1 - CONFLUENCE - x2 - x3 - m4;
                    inner grip arc m5 - 4 grip smalls - m5; 2 keystones on 3-small guard spurs.
 bridge (30)      = two spines T3 -> s1..s6 (gate) toward the centre, gates of the two opposite axes joined (the
                    crossing); a 5-lead-in wheel off s2 on each half with its notables; 1 keystone, 1 socket.
 Still Pool (27)  = 4 corners (each joined to the gates of its two axes), 4 Basics notables, 4 inner ring smalls,
                    4 inner notables, 3 keystones on 2-small guard spurs, 2 socket leaves.
```
Region-level map (no spokes from the centre to the rims; a far hybrid is reached only through a foreign axis):
```
                 HUNT ==trail(5)== [P1 MIGHT P2] ==trail(5)== RUNED STEEL
                  ||                 |  spine                    ||
               trail(5)              |  (Bastion, N half)     trail(5)
                  ||                 |                           ||
  [GRACE] --spine (Prism W)-- ( STILL POOL corners ) --spine (Prism E)-- [ARCANA]
                  ||                 |                           ||
               trail(5)              |  (Bastion, S half)     trail(5)
                  ||                 |                           ||
              WAYFARER ==trail(5)== [P1 SPIRIT P2] ==trail(5)== SLOW INK
```

## 3. PoE2 principles applied (research_poe2.md §4, transferable principles, pitfalls)
| # | PoE2 principle | Where in the tree | Decision |
|---|---|---|---|
| 1 | **Shared tree, class-start areas** (principle 10) | 4 card starts (N/E/S/W) in one connected graph; no node is card-locked; any card can reach every node (validator). | Applied. |
| 2 | **Small nodes cluster around notables ("wheels")** | 35 clusters; every cluster is a 5-lead-in **wheel** (cycle) with 1-3 notables hanging off ring nodes. The wheel has an entry and 2-3 exits, so paths branch through it instead of a dead-end line. | Applied (axis 20 wheels, rim 8, bridge 4, pool 3 incl. the corner Basics). |
| 3 | **Attribute travel nodes on long paths** (PoE2: +5 of a chosen attribute) | The 40 connector nodes are `travel` nodes: +1/+1 of the hybrid's two attributes by default, or the player picks +2 of one (`choice`). | **Yes, limited to connectors.** Justification: connectors are exactly the "long way round" points; letting the player bend them toward the attribute their weapon needs makes the detour feel chosen, not taxed. It is restricted to the two attributes of that hybrid (never a foreign one), so it cannot shortcut a far requirement. Axis smalls keep fixed attributes so regions stay readable. |
| 4 | **Keystones at the end of short spurs, guarded by travel** | 25 keystones are leaves at the end of 2-3 guard smalls (axis 2-3, rim 3, pool 2; bridge keystones sit one ring step out of their wheel). Own-axis keystones cost 10-12 points. | Applied. |
| 5 | **Notable clusters as wheels with entry and exit** | P3/P4/P5 wheels are joined by roads on both sides; rim wheels are joined by 3 internal routes (entry link, Confluence road, grip arc). | Applied. |
| 6 | **Jewel sockets inside clusters with radius effects** | 12 Inkstone sockets, each a leaf next to a wheel or road; `radius` = nodes within 3 hops (6-17 smalls/notables). Inkstones transform allocated nodes in radius and **never add edges** (leaf rule in the validator). | Applied. |
| 7 | **Multiple routes between regions, each costs points** | Every core has 3 exits (two trails from the two flank wheels + its bridge spine); pool corners give two ways to each bridge; the test cuts every node on each card's shortest route to each region and finds another route every time. | Applied (no single chokepoint except each card's own 3 Threshold nodes, which are its door). |
| 8 | **Tag-scoped smalls, never global "all damage"** | Only the 4 Threshold "+5% damage" smalls are global (as phase1_tree §2). Every other damage small names tags, a weapon kit (`kit`) or a hero state (`while`); the test fails a global damage small. | Applied. |
| 9 | **Avoid huge trees of tiny nodes (mobile)** | 543 nodes, 57 points at cap (10.5% of the tree vs PoE2's 3%); notables are verbs, smalls carry a stat + attribute so each click matters. | Applied. |
| 10 | **Avoid trap nodes** | Grip nodes name the weapon groups (Heavy / Close / Far) so every weapon has a grip notable + grip small on all 4 axes; conditional lines name the hook that switches them on; Confluences show their axis-point requirement. | Applied. |
| 11 | **Keystones change a rule and pay a price** (principle 9) | All 25 keystones carry `price` and `loop`; 24 of 25 close a hook loop through other pieces (test). | Applied; Crossed Brushes is the deliberate exception (requirement amplifier, no hooks). |
| 12 | **No weapon-set split / no permanent choices** (pitfalls) | Not used: one allocation, free respec stays (design_v3 §3.6). | Not applied on purpose. |

## 4. Final counts (measured, tests/test_build_tree.gd)
| Type | Count | Design (phase1_tree §1) |
|---|---|---|
| start | 4 | 4 |
| small | 366 | } 406 smalls incl. 40 connectors |
| travel (connector) | 40 | } |
| notable | 90 | } 96 notables incl. 6 Confluences |
| confluence | 6 | } |
| keystone | 25 | 25 |
| socket | 12 | 12 |
| **total** | **543** | **543** |
Edges 629 (625 before the inner-ring layout; +1 per axis for the "+" junction, §2.0). Regions: 4 axes x 74, 4 rims x 30, 8 connectors x 5, 2 bridges x 30, Still Pool 27. Clusters 35.
Notable roles: 84 bridges + 3 enablers (all consume one hook and produce another: 87 of 96 = 91%), 4 conditional
payoffs, 3 amplifiers, 2 converts.
Small patterns per axis region (51 + 3 Threshold): 25 lead-ins, 8 grip (one per weapon), 8 defence, 6 stat-set,
4 verb (the 18 road/guard smalls cycle defence/stat/verb in a fixed order). Rims: 10 lead-ins, 6 dual, 3 extra
(Runed Steel = `stat_as` steps, others tag lines), 4 grip. Bridges: 10 lead-ins, 2 gates, 4 dual, 4 grip, + 6 notables
+ keystone + socket on the two halves. Pool: 4 corners, 4 inner, 4 Ink/attribute guard smalls.

Attributes from a greedy pure 57-point build (test): Gravestroke 237 Weight, Inkwright 229 Wit, Vowkeeper 240 Heart,
Swiftquill 229 Flick (+ <= 7 others from the grip smalls' extra point). Gravestroke reaching 40 Wit (band-4 staff):
23 points of real travel.

## 5. Path costs measured on the real graph
Points from each card's start to the region's **first notable/Confluence** (BFS, other starts are walls). Entry node /
nearest keystone in `tree.json` `meta.path_costs`.
| Card | Might | Arcana | Spirit | Grace | Runed Steel | Slow Ink | Wayfarer | Hunt | Bastion | Prism | Still Pool |
|---|---|---|---|---|---|---|---|---|---|---|---|
| Gravestroke (Might) | **5** | 18 | 18 | 18 | 11 | 24 | 24 | 11 | 7 | 17 | 11 |
| Inkwright (Arcana) | 18 | **5** | 18 | 18 | 11 | 11 | 24 | 24 | 17 | 7 | 11 |
| Vowkeeper (Spirit) | 18 | 18 | **5** | 18 | 24 | 11 | 11 | 24 | 7 | 17 | 11 |
| Swiftquill (Grace) | 19 | 18 | 18 | **5** | 24 | 24 | 11 | 11 | 17 | 7 | 11 |
Bands (design +-2): own core 5 (yes), adjacent hybrid 10 (11), centre 11 (11), opposite core 18 (18), far hybrid 22
(24), own bridge 7 (7). The adjacent foreign core is 18 (design 17): it is reached through the bridge+centre as fast as
through the rim. Own keystones 10-13; nearest foreign keystones 19-29. Start to start: opposite 19, adjacent 20.

**Inner-ring layout (2026-12-02): every first-payoff number above is unchanged** (re-measured on the new graph; the
only cost change is Might's own nearest keystone 12 -> 13 and foreign routes to Might's P4 keystone +1, from the "+"
junction). Entry / first payoff / nearest keystone per card:
| Region (band) | Gravestroke | Inkwright | Vowkeeper | Swiftquill |
|---|---|---|---|---|
| own core | 1/5/13 | 1/5/10 | 1/5/10 | 1/5/10 |
| adjacent hybrids | 10/11/16 (both) | 10/11/16 (both) | 10/11/16 (both) | 10/11/16 (both) |
| centre (Still Pool) | 10/11/14 | 10/11/14 | 10/11/14 | 10/11/14 |
| own bridge | 4/7/9 | 4/7/9 | 4/7/18 | 4/7/18 |
| adjacent cores | 17/18/23 (both) | Might 17/18/27, Spirit 17/18/24 | 17/18/24 (both) | Might 17/19/27, Spirit 17/18/23 |
| opposite core | 16/18/23 | 16/18/23 | 16/18/26 | 16/18/23 |
| other bridge | 11/17/19 | 11/17/19 | 11/17/19 | 11/17/19 |
| far hybrids | 23/24/29 (both) | 23/24/29 (both) | 23/24/29 (both) | 23/24/29 (both) |
Targets: own core ~5 (5), adjacent hybrid ~10-11 (11), centre ~11 (11), opposite core ~18 (18), far hybrid ~22-24 (24).

## 6. Diversity test results (phase1_engines.md §5)
| Check | Result | Lock |
|---|---|---|
| Hook coverage: every hook produced and consumed; states/resources >= 3 / >= 3 (fight-raised hero states need 1 producer) | pass (35 of 35) | yes |
| Loop enumeration (hook cycles length 2-5 per weapon family, signature = hooks + keystones) | **1667** signatures, 1108 hook families, effective diversity exp(H) 842 (~0.2 s) | >= 30 |
| 40 catalogued engines close their loops with the real pieces (skills incl. implicit `cast`/`hit`, runes incl. implicit `hit`/trigger `energy`, tree hooks from tree.json) | 40 / 40 | yes |
| Two-axis / opposite-axis engines (axes from the regions of their tree pieces) | 31 / 15 | >= 6 / >= 2 |
| Engines each card reaches within **57** points (band-4 weapon + gated skills, greedy Steiner on the real graph) | Gravestroke 40, Inkwright 40, Vowkeeper 39, Swiftquill 39 (inner ring; was 40/40/39/40) | >= 15 |
| Within **34** points (cap 30, band-3 weapon) | 17 / 19 / 17 / 17 (inner ring; was 18/19/18/17) | >= 10 |
| Each weapon in >= 4 engines over >= 3 axes | pass | yes |
| No piece in > 25% of engines | top: Cold Margin 4/40 (10%) | yes |
| Keystones that close a loop through other pieces | 24 / 25 (Crossed Brushes = amplifier, reported) | yes |
Real-graph costs per engine (G/I/V/S) are printed by the test; examples: E17 Quake Reaper 13/27/26/27, E27 Iron Hymn
22/28/22/28, E01 Shatterline 25/11/25/24, E32 Inlaid Needle 44/38/60/43 (the one engine out of Vowkeeper's reach).

Build Lab after the inner-ring regeneration (default run, 56 builds x 8 scenarios, 1624 fights): engine loops closed
in any scenario 37/40 (same), closed in >= 50% of intended fights 33/40 (same), mean intended closure 0.828 (same), win
rate 0.994 (same). Median DPS ratio vs scenario median: 1-axis 0.79 -> 0.83, adjacent 0.90 -> 0.91, opposite
0.98 -> 0.96. 22 of 56 sim builds swapped 1-12 filler nodes (mostly the new "+" junction small); no engine lost a piece.

## 7. Deviations from phase1_tree.md and why
1. **Notable/Confluence split** is 90 + 6 (Wall of Mercy and Painted Arrow are Confluences inside bridge clusters, as
   the doc says); kinds are separate in data so the UI can mark them.
2. **Keystone hooks** were prose in the doc; the spec now gives every keystone `consumes`/`produces`. Changes:
   Blood Ink also produces `low_hp` (its HP cost is what makes Last Light / Blood Tithe loops); One Hue produces
   `chill`/`shock` from `burn` (its counts-as rule); Glass Scroll `ailment -> energy`; Crossed Brushes has none.
3. **Steeping Ink** produces `chill` beside `ailment` (its heal applies "your last element", default frost), so the
   catalogued engine E40 Patient Zone closes with real hooks. **Moving Lantern** lists its `flow` output.
4. **Cluster count per axis:** the Grip cluster's 3 notables are reached through 8 weapon grip smalls (fan) instead of
   lead-ins; Bulwark (Might), Storm (Arcana), Banner (Spirit), Venom & Bleed (Grace) have 2 notables, as in the doc.
5. **Connectors leave from the flank wheels (P1/P2), not from T3**, so a core has three independent exits; adjacent
   hybrid first payoff = 11 (band 9-11 kept).
6. **Stats the modifier language cannot express yet** (grit/flow gains, "counts as", procs) live in `text` + hooks;
   `mods` carry only the numeric part. New stat words (`ink`, `energy_gain`, speeds, heal/shield power, move speed) are
   validated but inert in `damage.gd` until the fight layer reads them.
7. **Unwavering Brush** "cannot crit" is text only (no mod): a crit-rate -1000 line would fight the PEN conversion.
8. **Grip notables use the doc's groups** (Heavy = two_hand, Close = one_hand + shield, Far = bow + focus); weapon
   grip smalls use the narrower kit (`shield`, `light`, `reach`, `blunt`, `bow`, `focus`, `two_hand`).

## 8. Open questions (recommendation first)
| # | Question | Recommendation |
|---|---|---|
| T1 | Connector `choice` (+2 of one attribute instead of +1/+1)? | Yes (PoE2 attribute-node feel, limited to the hybrid's two attributes). Needs a per-node pick in the save (later). |
| T2 | Far hybrid first payoff is 24 (design 22). Shorten? | Keep: it is inside +-2 of "~22" and the 57-point budget still reaches every catalogued engine but one. |
| T3 | Crossed Brushes has no hook (an amplifier). Accept as the one non-loop keystone? | Yes; it is the second-axis requirement lever by design. |
| T4 | Socket radius 3 hops gives 6-17 nodes; road sockets (6) are small. | Fine for Phase 3; revisit when Inkstones ship. |
