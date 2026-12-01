# Phase 1: the connection grammar (closed hook vocabulary)

Combat designer, 2026-12-01. Design only: no code, no data, no commit. This is THE core document of Phase 1 content:
every skill (`phase1_skills.md`), rune (`phase1_runes.md`), tree node (`phase1_tree.md`), Inkstone and later gear proc
is written as **consumes -> produces** in the words below, and nothing else. Engines (`phase1_engines.md`) are paths
through this vocabulary. Basis: `research_build_emergence.md` §6, `design_v3.md` + v3.1, damage model v2
(`stats_items_monsters.md`), Boss decisions of 2026-11-30 / 12-01 (incl. **attributes**, §6). Numbers are placeholders.

## สรุปสำหรับ Boss (ภาษาไทย)
- ความหลากหลายมาจาก "ตะขอ" (hook) ชุดปิด 35 คำ + ค่าแกน 4 ค่า: เหตุการณ์ 13, สถานะศัตรู 12, สถานะตัวเอง 6, ทรัพยากร 4
- ทุกชิ้น (สกิล รูน โหนด หิน) เขียนว่า "กินอะไร -> ให้อะไร" เท่านั้น บิลด์ = วงจรที่ต่อกันได้
- แต่ละแกน "ผลิต" ของที่แกนข้างๆ "ใช้" ได้ดีที่สุด จึงเกิดวงจรข้ามแกนเอง
- **ค่าแกน 4 ค่า (Boss สั่ง 2026-12-01):** Weight (Might), Wit (Arcana), Flick (Grace), Heart (Spirit) ได้จากโหนดในต้นไม้เท่านั้น
  ใช้เป็นทั้งพลัง (แปลงเป็นค่าสเตต) และ "กุญแจ" (อาวุธเกรดสูง สกิลบางอัน รูนระดับ II/III ต้องมีค่าถึง) บิลด์ข้ามแกนต้องเก็บค่าของแกนอื่น

---

## 1. Hook kinds (exact ids)

### 1.1 Events (13) — something happens, once
| id | Raised when | Main producers | Main consumers |
|---|---|---|---|
| `hit` | a damage part of yours lands (per target, per part) | every damaging skill, Echo, Withering Line (DoT ticks, max 2/s) | Twofold Edge, Trained Eye, Runic Edge, Duelist's Rhythm, Glyph Shot, Fork/Burst Tip |
| `crit` | a hit crits | Twin Flick, Vein Needle, Snap Shot, Still Breath, Execution Eye, Swift Haft, Cold Eye | Spark on Crit, Deep Rime, Needle Grip, Lantern Wick, Moonlit Arrow, Prismatic Eye, Fine Line |
| `kill` | an enemy dies from your damage | Thunder Seal, Shatter Word, Spark Mine, all damage | Spark on Kill, Marked Quarry, Headhunter, Blood on the Run, Rot Bloom, Spreading Rot |
| `cast` | you start a skill (not a basic) | every skill, triggers, Spellstrike | Echoing Script, Measured Ink, Relay, Blood Ink, Restless Hand |
| `evade` | you dodge/backflip/sidestep or an i-frame avoids a hit | Ink Step, Snap Shot, Feint Step, Venom Nick, Vaulting Spear, basic dodge | Riposte, Close Grip, Loose String, Wind Step, Lifted Step, Spark on Evade, Quicksilver, Block Practice |
| `block` | a guard/shield stops a hit | Holding Stance, shield basic guard, Rooted Mountain (still), Martyr's Thread | Riposte, Close Grip, Vow Shield, Wall of Mercy, Block Practice |
| `hurt` | you take damage (> 0) | enemies, Blood Ink, Binding Thread | Iron Reserve, Snap Shot, Sumi Burst, Ink Veil, Clear Water, Spark on Hurt, Brittle Aegis |
| `ailment` | you apply any ailment (burn chill shock poison bleed) | Affliction runes, element runes, Rot Bloom, Cinder Field, Margin Notes, Steeping Ink, Painted Arrow | Spark on Affliction, Twin Hue, Bloomcaster |
| `consume` | a piece removes an enemy state for a payoff | Ebb Cut, Mountain Fall, Vein Needle, Heavy Draw, Shatter Word, Exploit, Delayed Seal, Quenching Strike, Heavy Brush | Spark on Consume, Second Tremor, Shatter Lore, Rot Reading, Wilting, Restless Hand |
| `ally_cast` | an **ally** casts a skill (within 8 m unless stated) | Rallying Cry, Relay, Open Hand, Brimming, Many Hands, Lone Lantern | Spark on Ally, Rallying Drill, Open Gate |
| `mend` | you heal someone (incl. leech) | Mending Ink, Lantern Ground, Shepherd's Haft, Frost Calm, Moving Lantern, Windwalk, Wilting, Stone Psalm, Ink Leech, Shared Ink | Tidal Mercy, Steeping Ink, Penitent Blow, Clear Water, Open Hand |
| `dash_end` | a dash or leap of yours ends | Crater Drop, Dash Cut, Feint Step, Bulwark Charge, Vaulting Spear, Ink Step, Brushwind Leap, Momentum (grit spent) | Feint Step, Moving Lantern, Relay Runner, Long Stride |
| `wave_start` | a wave begins | the fight | Opening Stroke, Snare Seal, Snarecraft, Energy Well |

### 1.2 Enemy states (12) — applied by one piece, read or consumed by another; work across heroes
| id | What it is | Duration rule | Consumed by (removes it) | Read by (keeps it) |
|---|---|---|---|---|
| `burn` | fire ailment, DoT | 3 s, strongest wins | Quenching Strike, Exploit, Rot Reading | Scatter Fan, Cinder Crown, One Hue (counts-as) |
| `chill` | frost ailment, slow | 4 s; 3 chills -> `freeze` | Ebb Cut, Exploit | Quill Rain, Lantern Ground, Cold Eye, Cold Margin, Cold Comfort |
| `freeze` | cannot act 1 s (boss 0.4 s, control immunity) | 1 s | Shatter Word, Exploit | Frost Calm, Cold Sight |
| `shock` | +10-20% damage taken | 3 s | Exploit | Chain Spark, Sundering Peal, Inlaid Edge, Static Memory, Storm Warden, Elemental Arrows |
| `poison` | blight ailment, stacks | 4 s per stack | Vein Needle, Exploit | Withering Word, Slow Venom |
| `bleed` | physical-set DoT, x2 while moving | 4 s | Exploit | Dash Cut, Crushing Weight, Blood on the Run |
| `mark` | squad +15% vs it; pilots prefer it | until death / moved | Exploit, Marked Quarry (moves it) | Clean Stroke, Drawn Line, Dash Cut, Twin Flick, Long Thrust, Ember Bolt, Frost Lance, Boomerang, Kindled Page, Steady Focus, Quickened Ink, Painted Arrow, Shot Practice |
| `broken` | DEF and MDEF -40% | 4 s | Heavy Draw, Exploit | Anvil Toll, Weak Point, Spellstrike, Open Seams, Stone Psalm, Unwavering Brush |
| `stagger` | primed: 0.3 s stun, next heavy hit bonus | 2 s | Mountain Fall, Exploit, Second Tremor | Clean Stroke, Vaulting Spear, Thunder Seal, Aftershock, Split Plate, Stone Patience, Forked Sky, Swift Haft, Opened Veins, Execution Eye |
| `gathered` | pulled into a cluster (counts nearby enemies) | 2 s | Exploit | Rising Stroke, Wide Reap, Skipping Shield, Scatter Fan, Cinder Field, Hail Well, Ink Orb, Spark Mine, Narrow Stroke, Crowd Breaker, Hewing Grip |
| `hexed` | weakened (enemy damage -20%) + MDEF -20% | 3-5 s | Exploit | Bleach, Hex Script, Wilting |
| `taunted` | must attack the taunter | 2-3 s | Exploit | Tidal Sweep, Answering Blow, Drawn Ire |
Rules: a consumer removes **one** state it names and raises `consume`; Exploit (rune) may consume any one state (the
highest-value one). Reading a state never removes it. States from any hero count for every hero (squad links).

### 1.3 Hero states (6) — conditions on one of your heroes
| id | True while | Producers | Readers |
|---|---|---|---|
| `still` | not moved for 1 s (or the stated exception) | standing; Steady Hearth, Patient Brush, Anchor Stance, Lingering Ink | Tracer Shot, Heavy Draw, Gathered Breath, Planted Grip, Still Breath, Stillness |
| `low_hp` | below 35% max HP (self or the targeted ally) | enemy damage, Blood Ink, Last Light build-up | Mending Ink, Brushwind Leap, Blood Tithe, Living Ink, Ink Leech, Last Seal, Last Light |
| `shielded` | has a shield > 0 | Ink Veil, Brush Shield, Vow Shield, Bearing Wall, Moonlit Arrow, Cold Comfort, Last Seal | Holding Stance, Shell Breaker, Layered Veil, Steady Hearth, Lifted Step, Warden's Grove |
| `guarding` | in a guard or taunt stance | Holding Stance, Provoke, guard basic | Taunting Gong, Bearing Wall, Anchor Stance |
| `hasted` | has haste | Rallying Cry, Wind Step, Shared Tempo, Relay Runner, Blood on the Run, Last Light | Stroke Flurry, Venom Nick, Ink Step, Windwalk |
| `near_ally` | an ally within 4 m | positioning; Lantern Ground, Brushwind Leap, Patient Brush | Rallying Cry, Shared Ink, Relay Runner (Lone Lantern reads its absence) |

### 1.4 Resources (4) — produce now, spend later; one per axis, used by all
| id | Axis home | Cap | Produced by | Spent by | Lost |
|---|---|---|---|---|---|
| `grit` | Might | 5 (+2 Iron Reserve) | Wide Reap, Binding Thread, Hewing Grip, Close Grip, Iron Reserve, Blood Tithe, Answering Blow, Twofold Edge, Penitent Blow, Blood on the Run, Headhunter | Crater Drop, Ink Cyclone, Spent Fury, Wall of Mercy, Momentum | wave end |
| `flow` | Grace | 5 | Stroke Flurry, Twin Flick, Static Memory, Weak Point, Marked Quarry, Quickened Ink, Loose String, Moving Lantern, Headhunter, Cold Sight | Rending Cut, Twin Charge, Flowing Cut | 4 s after last gain |
| `ward` | Spirit | 5 | Ink Veil, Taunting Gong, Brush Shield, Lantern Wick, Living Ink, Layered Veil, Rallying Drill, Hex Script, Lifted Step, Block Practice, Stillness, Open Gate | Bulwark Charge, Binding Thread, Shared Tempo, Open Gate (allies) | never in a wave |
| `energy` | Arcana | per triggered skill, 0-100 | Trigger runes (from their event), Ink Orb, Runed Haft, Shatter Lore, Echoing Script, Tidal Mercy, Flowing Cut, Twofold Edge, Measured Ink, Energy Well | the triggered skill when full; Chorus, Brimming, Margin Notes | wave start (reset) |
Shared-budget rule (research §4.5): resources are capped small (5) so they force choices between spenders.

### 1.5 Conversions and counts-as (closed list of 12 rules)
| id | Rule | Where | Why it is a connection |
|---|---|---|---|
| `cv_element` | element runes convert neutral -> element (forward order only) | Element runes, One Hue | moves a skill into that element's ailment consumers |
| `cv_gain_as` | gain X% as a second element | Twin Hue, Painted Arrow, Inlaid Edge | one skill feeds two element consumer sets |
| `cv_stat_as` | ATK/PEN count as MATK/MPEN (or back) | Tempered Ink, Edge Conduit, Runed Steel smalls | lets physical gear power spell parts |
| `cv_crit_to_pen` | crit_rate counts as PEN/MPEN; cannot crit | Unwavering Brush | crit gear joins the PEN path (never half-and-half) |
| `ca_spell_attack` | near spells count as `attack` + `melee` | Edge Conduit, Edge Cast (`melee`), Fletched Spell (`attack`) | attack consumers accept spells |
| `ca_one_hue` | one ailment counts as burn+chill+shock | One Hue | any one ailment feeds every element reader |
| `ca_block` | hits taken while still / redirected count as `block` | Rooted Mountain, Martyr's Thread | `hurt` becomes `block` |
| `ca_still` | shielded / guarding / in own zone counts as `still` | Steady Hearth, Anchor Stance, Patient Brush | Spirit states feed Grace's still payoffs |
| `ca_moving` | spending grit counts as moving 3 m and as `dash_end` | Momentum | Might resource feeds Grace/Spirit payoffs |
| `ca_hasted` | low_hp counts as hasted | Last Light | survival state feeds tempo |
| `ca_ally_cast` | your mend / relay / trigger counts as ally_cast | Open Hand, Many Hands, Brimming, Lone Lantern | self-loops for support pieces |
| `ca_attribute` | one attribute counts as another for requirements | Heart of the Wall (Weight as Heart), Crossed Brushes (second x1.5), Attuned Inkstone (x0.75) | requirement help that never adds a tree edge |

### 1.6 Radius transforms (Inkstones, tree only; 6) — see `phase1_tree.md` §8
`rx_stat` (no radius), `rx_echo` (smalls +50%), `rx_retag` (tag family swap), `rx_verb` (smalls gain a micro-verb),
`rx_hush` (smalls off, notables +60%), `rx_attune` (smalls' attribute as another, x0.75).

### 1.7 Attributes (4) — requirement and stat hooks (Boss 2026-12-01), see §6

Totals: **35 hooks** (13 events + 12 enemy states + 6 hero states + 4 resources) + **12 conversion/counts-as rules** +
**6 radius transforms** + **4 attributes**. Phone icons: 35 hook icons in 4 shape families (circle = event, diamond =
enemy state, square = hero state, drop = resource), element colour on burn/chill/freeze/shock/poison.

---

## 2. Which axis produces vs consumes what (the cross-axis map)
Principle: **each axis produces what a neighbour consumes best**, so the natural loops cross axes.

| Axis | Produces mainly | Consumes best | Partner it feeds -> |
|---|---|---|---|
| **Might** (Weight) | `stagger`, `broken`, `gathered`, `grit`, `hurt` | `bleed`, `shielded`, `taunted`, `chill` | Grace (stagger/broken -> crit), Arcana (stagger -> shock) |
| **Arcana** (Wit) | `burn`, `chill`, `freeze`, `shock`, `poison`, `energy`, `consume` | `mark`, `crit`, `gathered`, `stagger` | Grace (chill -> crit), Spirit (freeze -> mend), Might (chill -> PEN) |
| **Spirit** (Heart) | `shielded`, `ward`, `block`, `taunted`, `mend`, `guarding`, `near_ally`, `ally_cast` | `freeze`, `shock`, `hurt`, `low_hp`, `crit` | Might (shielded/taunted -> grit/broken), Arcana (mend -> energy) |
| **Grace** (Flick) | `crit`, `mark`, `bleed`, `flow`, `evade`, `hasted`, `dash_end` | `stagger`, `broken`, `chill`, `still`, `poison` | Arcana (mark/crit -> burn/chill), Might (bleed -> PEN), Spirit (crit -> ward) |

```mermaid
flowchart LR
  M[Might / Weight]
  A[Arcana / Wit]
  S[Spirit / Heart]
  G[Grace / Flick]
  M -- "stagger, broken" --> G
  M -- "stagger" --> A
  M -- "grit (via Twofold/Wall)" --> S
  A -- "chill, poison" --> G
  A -- "freeze, shock" --> S
  A -- "chill, burn" --> M
  S -- "shielded, taunted" --> M
  S -- "mend, ally_cast" --> A
  S -- "ward" --> M
  G -- "mark, crit" --> A
  G -- "bleed" --> M
  G -- "crit" --> S
```
ASCII view (arrow = "produces what the target consumes best"):
```
                MIGHT (Weight)
          bleed ^   | stagger/broken      shielded/taunted
  GRACE  <------+---+--------------------------------> ... <--- SPIRIT
 (Flick) --mark/crit--> ARCANA (Wit) --freeze/shock/--> SPIRIT (Heart)
     ^  <--chill/poison--      |  mend/ally_cast <--         |
     |____ crit -> ward ________________________________________|
```
Every axis has **>= 3 inbound** best-consumer links from other axes (Might 3: bleed, shielded/taunted, chill; Arcana 3:
mark/crit, stagger, mend; Spirit 3: freeze/shock, crit, grit; Grace 2+1: stagger/broken, chill/poison, plus `still` from
Spirit counts-as). Opposite pairs meet through bridge pieces and counts-as rules: Might-Spirit (`shielded`->`broken`,
`block`->`mend`, Weight-as-Heart), Arcana-Grace (`mark`->`burn`, `chill`->`crit`, `crit`->ailment).

---

## 3. Rules every piece must follow (validator contract)
| Piece | Min hooks | Max hooks shown | Extra rule |
|---|---|---|---|
| Skill | consumes >= 1 AND produces >= 2 (>= 1 event/state/resource beyond tags) | 4 | a consumer skill must also be castable without its state (no dead skill); payoff <= +100% |
| Small node | 0 (attribute + adjective) | 1 | verb smalls <= 10% per region |
| Notable | >= 1 (>= 60% of notables per region are bridges: 1 in + 1 out) | 2 | Confluence = bridge + reads both attributes |
| Keystone | >= 1 rule change + **>= 1 new loop** (a cycle in the hook graph that does not exist without it) | 3 | must carry a price; no keystone multiplies *all* connections |
| Rune | standard: >= 50% of the pool add/read/change a hook; pure-number <= 1/3 | 2 | price contract (`phase1_runes.md` §0) |
| Inkstone | 1 transform | 1 | never an edge, path, connector, keystone or PP-band change |
| Gear proc (later) | 1 in + 1 out | 3 per item | never the only source of an edge (>= 2 non-gear sources) |

Per hook (enemy state, hero state, resource): **>= 3 producers and >= 3 consumers**, spread over **>= 2 axes** and
**>= 2 layers** (skill / rune / tree / gear). Enabler:payoff about 2:1. Measured in §7. Orphan or single-consumer hooks
fail the test.

Loop limiters (stable AI, readable fights): resources capped at 5; triggers need Energy and never fire from triggered
casts; min trigger interval 1 s; ICDs of 1-3 s on every "gain X on Y" bridge that could self-feed; hits per cast 24.

---

## 4. Order of resolution (one hit)
1. Cast: `cast` event (and `ally_cast` for allies), rune ops applied in category order.
2. Per part: set (phys/mag) -> damage model v2 -> `hit`; crit roll -> `crit`.
3. Reads (state conditions) evaluated **before** consumes on the same hit; one consumer per hit per state, first by
   skill, then rune, then tree (sorted id) for determinism.
4. Applies (ailments, states) after damage -> `ailment` events.
5. Deaths -> `kill`. Resource gains are applied in sorted-id order; caps clamp.
6. Trigger runes add Energy from the events above; full meters cast at the next action boundary (existing rule).

---

## 5. Budgets that force choice between connections
- **Ink** (runes): `4 + floor(level x 0.4)` + Deep Well / Ink Reservoir.
- **Skill slots**: 4 (3 with Single Stroke).
- **Tree points**: 57 at cap 50 (73 once Insight exists); detour bands as v3.
- **Attributes** (§6): requirements make the build spend points on the axes its gear/skills/runes need.
- **Resource caps** 5, **one rune per category per skill**, **one Legend rune per squad**, **one Inkstone of a kind**.

---

## 6. Attributes (Boss 2026-12-01)

### 6.1 The four attributes
| Axis | Attribute (id) | Ink-theme meaning | Converts to (per point) | Example at 100 points |
|---|---|---|---|---|
| Might | **Weight** `weight` | the press of the brush | +0.1% ATK (increased), +0.5 max_hp | +10% ATK, +50 HP |
| Arcana | **Wit** `wit` | reading wet ink | +0.1% MATK (increased), +0.2 MDEF | +10% MATK, +20 MDEF |
| Grace | **Flick** `flick` | the dry flick of the tip | +0.04 crit_rate, +0.05% attack and cast speed | +4 crit_rate, +5% speed |
| Spirit | **Heart** `heart` | the hand that steadies the page | +0.1% heal and shield power, +0.2 DEF, +0.05 status_resist | +10% heal/shield, +20 DEF, +5 status_resist |
- **Source: tree nodes only** (no separate allocation, no gear/rune/item attribute lines). Per-node values in
  `phase1_tree.md` §0. Estimated at cap 57: pure ~230 own; adjacent hybrid ~150 + ~45; far cross ~110 + ~60.
- Conversions are deliberately modest (a pure build gets ~+23% of its main stat): attributes are mostly **keys**, the
  power stays in gear, notables and runes (Boss: connections over raw power).
- New stat words needed in `vocab.gd` (reviewed change): `weight`, `wit`, `flick`, `heart` (attribute stats, `add` only),
  `attack_speed`, `cast_speed`, `heal_power`, `shield_power` (item tables already list attack_speed).

### 6.2 Attributes as hooks (requirements and readers)
An attribute is a **requirement hook** (gate) and, on a few pieces, a **reader** (scales with it). Rules:
1. **Requirements are thresholds, never costs.** Meeting one spends nothing.
2. **Starter tier never needs an attribute**: every card can hold every weapon and try every ungated skill at level 1
   (weapons-free pillar). Requirements start at gear band 2.
3. **Below the requirement:** gear cannot be equipped (shown with the missing amount and the cheapest tree path to it);
   gated skills cannot be slotted; runes work at the highest tier met (never switch off). Practice yard: requirements
   shown but ignored with a "would need" banner (open question Q3).
4. **Readers:** Confluences (+1% per 10 of the lower of their two attributes, cap 15%), Iron Vigil, Fine Line style nodes
   may scale with an attribute. Max 1 attribute reader per piece.
5. **Counts-as** (`ca_attribute`) only from Heart of the Wall, Crossed Brushes and Attuned Inkstone; never from gear.

### 6.3 Weapon requirements per tier (gear band = zone)
Band 1 = goblin (req_level 1), band 2 = pyramid (15), band 3 = orc camp (20), band 4 = elder tree (30); later bands
follow +12 per band. Weapons with two attributes split the requirement.
| Weapon | Attribute(s) | Band 1 | Band 2 | Band 3 | Band 4 | Why |
|---|---|---|---|---|---|---|
| Sword & shield | Weight + Heart | - | 10 + 5 | 15 + 10 | 25 + 15 | front-liner: Might's force, Spirit's guard |
| Greatsword | Weight | - | 15 | 25 | 40 | pure force |
| Longbow | Flick | - | 15 | 25 | 40 | pure precision |
| Staff | Wit | - | 15 | 25 | 40 | pure casting (Boss's example: high-tier staff = 40) |
| Dagger | Flick + Weight | - | 10 + 5 | 15 + 10 | 25 + 15 | quick cuts |
| Spear | Weight + Flick | - | 10 + 5 | 15 + 10 | 25 + 15 | reach and thrust |
| Hammer | Weight + Heart | - | 10 + 5 | 15 + 10 | 25 + 15 | crushing, tank-friendly |
| Tome / orb | Wit + Heart | - | 10 + 5 | 15 + 10 | 25 + 15 | support caster |
| Shield (offhand item) | Heart | - | 10 | 15 | 25 | |
Armour pieces: no requirement in Phase 1 (open question Q4: optional heavy armour = Weight, cloth = Wit).
Hybrid weapon lines (rare+, ATK+MATK on one weapon) add +10 of the second set's attribute (Wit for MATK, Weight for ATK).

Reach check (design estimate; the build lab measures with the real graph): an off-axis card needs 40 of a foreign
attribute for a band-4 single-attribute weapon. Inkwright (Arcana) with a band-4 longbow: Prism Bridge (~10 points,
~+24 Flick) + Grace Threshold and 3 Grace smalls (~+18) = ~42 Flick for ~14 points, which sits inside the 88-95%
"bridge / opposite" band. A far card with a band-4 weapon of the far axis pays ~20-22 points: the "long way round",
visible in the auto-path ("Flick 40: 14 more points via Prism Bridge").

### 6.4 Skill requirements (12 gated skills of 50)
| Attribute | Skills (requirement) |
|---|---|
| Weight | Mountain Fall 25, Ink Cyclone 25, Anvil Toll 20 |
| Wit | Withering Word 20, Thunder Seal 25, Shatter Word 30 |
| Flick | Twin Flick 15, Vein Needle 25, Heavy Draw 25 |
| Heart | Skipping Shield 20, Lantern Ground 20, Binding Thread 25 |
Gated skills are the strongest *consumers* (Mountain Fall, Shatter Word, Vein Needle, Heavy Draw) or the most
cross-linking supports, so a cross build that wants a foreign payoff must travel for it.

### 6.5 Rune requirements
Tier I: none. Tier II: 15 of the rune's attribute. Tier III: 35. Legend: 30 + 15 of two attributes (`phase1_runes.md`).
Standard rune attribute spread: Flick 17, Wit 14, Weight 14, Heart 10.

---

## 7. Coverage check (measured from the Phase 1 tables)
Producer/consumer counts per enemy state, hero state and resource across the three content files (skills, runes, tree
notables/keystones). Counted with a throwaway script over the tables (each listed piece once per hook; "any state"
Exploit counted as a consumer of every enemy state). Target: >= 3 / >= 3, >= 2 axes, >= 2 layers.

| Hook | Kind | Producers (skill/rune/tree) | Consumers (skill/rune/tree) | Producer axes | Consumer axes | OK |
|---|---|---|---|---|---|---|
| `burn` | enemy state | 6 (2/3/1) | 4 (1/1/2) | 1 | 2 | yes |
| `chill` | enemy state | 7 (3/3/1) | 7 (3/1/3) | 1 | 3 | yes |
| `freeze` | enemy state | 3 (2/1/0) | 4 (1/1/2) | 1 | 3 | yes |
| `shock` | enemy state | 10 (4/3/3) | 7 (2/1/4) | 3 | 3 | yes |
| `poison` | enemy state | 5 (2/2/1) | 4 (2/1/1) | 2 | 2 | yes |
| `bleed` | enemy state | 7 (4/1/2) | 4 (1/1/2) | 1 | 3 | yes |
| `mark` | enemy state | 7 (2/1/4) | 12 (5/2/5) | 3 | 2 | yes |
| `broken` | enemy state | 6 (3/1/2) | 7 (2/1/4) | 1 | 4 | yes |
| `stagger` | enemy state | 21 (9/4/8) | 12 (4/2/6) | 4 | 3 | yes |
| `gathered` | enemy state | 5 (2/2/1) | 11 (7/3/1) | 3 | 2 | yes |
| `hexed` | enemy state | 4 (1/1/2) | 3 (0/2/1) | 3 | 2 | yes |
| `taunted` | enemy state | 4 (2/1/1) | 4 (1/1/2) | 2 | 3 | yes |
| `still` | hero state | 3 (0/1/2) | 6 (2/1/3) | 2 | 2 | yes |
| `low_hp` | hero state | 1 (0/0/0 +fight) | 7 (2/2/3) | 0 | 3 | yes |
| `shielded` | hero state | 7 (1/2/4) | 5 (1/0/4) | 3 | 2 | yes |
| `guarding` | hero state | 3 (2/1/0) | 3 (1/0/2) | 1 | 2 | yes |
| `hasted` | hero state | 5 (1/0/4) | 4 (3/0/1) | 3 | 2 | yes |
| `near_ally` | hero state | 3 (2/0/0 +fight) | 3 (1/1/1) | 0 | 2 | yes |
| `grit` | resource | 11 (2/0/9) | 3 (2/0/1) | 4 | 1 | yes |
| `flow` | resource | 8 (2/0/6) | 3 (1/1/1) | 3 | 1 | yes |
| `ward` | resource | 10 (2/1/7) | 3 (2/0/1) | 3 | 1 | yes |
| `energy` | resource | 16 (1/7/8) | 3 (0/1/2) | 4 | 1 | yes |
| `hit` | event | 24 (15/3/5 +fight) | 14 (0/4/10) | 3 | 4 | yes |
| `crit` | event | 9 (3/0/5 +fight) | 7 (0/1/6) | 2 | 3 | yes |
| `kill` | event | 4 (3/0/0 +fight) | 6 (1/2/3) | 0 | 3 | yes |
| `cast` | event | 10 (0/8/1 +fight) | 5 (0/1/4) | 4 | 3 | yes |
| `evade` | event | 6 (5/0/0 +fight) | 8 (1/1/6) | 0 | 3 | yes |
| `block` | event | 2 (1/0/0 +fight) | 6 (1/1/4) | 0 | 3 | yes |
| `hurt` | event | 2 (1/0/0 +fight) | 7 (3/1/3) | 0 | 2 | yes |
| `ailment` | event | 12 (2/5/5) | 3 (0/2/1) | 3 | 2 | yes |
| `consume` | event | 8 (5/2/1) | 6 (0/1/5) | 2 | 3 | yes |
| `ally_cast` | event | 3 (1/1/1) | 4 (0/1/3) | 1 | 2 | yes |
| `mend` | event | 12 (2/3/7) | 5 (0/1/4) | 4 | 3 | yes |
| `dash_end` | event | 8 (7/0/0 +fight) | 4 (1/0/3) | 0 | 3 | yes |
| `wave_start` | event | 1 (0/0/0 +fight) | 4 (1/1/2) | 0 | 2 | yes |

Notes: `+fight` = also raised by the fight itself (basic attacks, basic dodge/guard, enemy hits, wave timer), so events
and `low_hp`/`near_ally` are never orphaned even with no piece producing them. Keystone readers written in prose
(Blood Ink, Restless Hand, Open Gate, Many Hands, Last Light, Quicksilver, Martyr's Thread, Stillness, Open Hand) are
counted as tree consumers. Axis columns count axes of runes (by rune attribute) and tree regions; skills are
axis-neutral. Result: **35 of 35 hooks pass** (>= 3 producers, >= 3 consumers, >= 2 layers, >= 2 axes on one side).
Thinnest hooks to watch when adding content: `freeze` (3 producers), `hexed` (3 consumers), `still` (3 producers),
the four resources (3 spenders each: intended scarcity, add 1 spender per axis in Phase 2).
`moving` was dropped from the vocabulary during this check (2 producers, 0 consumers); its readers now use `dash_end`.


---

## 8. Readability rules (phone)
- Each piece shows its hooks as icons: inputs left, outputs right; max 4 on skills, 2 on notables/runes.
- Tooltip "links" line: "Your Frost Lance applies chill -> Cold Eye reads it". Grey "0 links" when nothing connects.
- Build card lists auto-detected engines (loop signatures, `phase1_engines.md` §4).
- Post-fight report: how many times each link fired.
- Attribute bar (4 numbers) on the build screen; requirements show "Flick 32/40 (8 more = 3 points via Prism)".

---

## 9. AI pilot rules derived from hooks (no per-skill hand rules)
Added to the generic score (`design_v1.md` §9.1):
| Hook relation | Pilot rule |
|---|---|
| skill **consumes** state S | +value on targets with S; if none and an applier (own or ally) is ready within 2 s, **hold** up to 0.6 s (existing combo hold); never hold more than 1 skill |
| skill **produces** state S | +setup value when an own/ally ready consumer of S exists; -waste if the target already has S and nothing consumes it |
| skill **reads** a hero state (`still`, `hasted`, `shielded`, `low_hp`) | cast while the state is true; `still` skills suppress movement for 1 s when the hero is in range (kite rule yields) |
| skill **spends** a resource | cast at >= 3 of the resource or at cap, unless the enemy is a boss below 20% HP |
| skill **produces** `evade`/`block` (reactive) | reserve for enemy wind-ups aimed at this hero |
| target choice | prefer enemies with states that the squad's ready skills consume (existing rule, now from hooks) |
| engine readout | the pilot logs consumes per wave (post-fight report) |

---

## 10. Validator checks (to implement with Phase 1 data)
1. Every hook id used anywhere is in this list (closed vocabulary).
2. Per-piece minimum/maximum hooks (§3).
3. Per hook: >= 3 producers, >= 3 consumers, >= 2 axes, >= 2 layers.
4. Every keystone adds >= 1 new cycle (graph diff with and without it).
5. No Inkstone/keystone/rune/gear creates a tree edge or allocates an unconnected node.
6. Attribute requirements: band 1 always 0; every gated skill reachable by every card within 57 points (path estimator).
