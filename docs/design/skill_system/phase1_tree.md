# Phase 1 content: the round tree (543 nodes)

Combat designer, 2026-12-01. Design only. Structure as `design_v3.md` §3 (regions, connectors, path-cost bands,
no shortcuts) with v3.1 (no ultimates; points at cap 57 while Insight = 0) and the Boss's 2026-12-01 **attributes**.
Hook and attribute ids: `phase1_connection_grammar.md`. Numbers are placeholders.

## 0. Rules for every node
- **Small nodes** = attribute + one tag-scoped line (mostly adjectives, ~10% verbs). Never a global "all damage" line
  outside the Threshold (no stackers).
- **Notables** = >= 60% bridges (consume 1 hook, produce 1 hook); the rest conditional amplifiers ("while X"). Each
  notable touches 1-2 hooks.
- **Keystones** = flip a rule, carry a price, and **create >= 1 new loop** (named in the table) that did not exist
  without them.
- **Weapon scoping:** a node may say "while wielding <requirement group>" using the kit requirement tags (`two_hand`,
  `one_hand`, `shield`, `light`, `reach`, `blunt`, `bow`, `focus`, `melee`). This needs a new mod field `kit`
  (reviewed vocab change, `phase1_plan.md` O3). Grip notables cover three groups so **every weapon has nodes on every
  axis**:
  - **Heavy grip** = `two_hand` (greatsword, spear, hammer)
  - **Close grip** = `one_hand` (sword & shield, dagger)
  - **Far grip** = `bow` or `focus` (longbow, staff, tome/orb)
- **Attributes come only from the tree** (Boss 2026-12-01). Per node:

| Node | Attribute given |
|---|---|
| Start | 0 |
| Threshold small (3 per axis) | +2 own |
| Axis small | +4 own |
| Connector (0.5 PP travel) | +1 to each of its hybrid's two attributes |
| Hybrid / bridge small | +2 to each of its two |
| Still Pool small | +1 to all four |
| Axis notable | +6 own |
| Hybrid / bridge notable (incl. Confluence) | +3 to each of its two |
| Still Pool notable | +2 to all four |
| Keystone, socket | 0 |

Estimated totals at cap 57 (design estimate; the build lab measures): pure build ~230 own, 0 others. Adjacent hybrid
(e.g. Runed Steel from Might) ~150 own + ~45 neighbour. Far cross ~110 own + ~60 far. Attribute requirements
(`phase1_connection_grammar.md` §6) are set so that tier-4 gear of a **foreign** attribute (40) needs ~10-14 points of
real travel into that attribute's regions, never a free pass.

## 1. Size and layout (unchanged totals from v3)
| Region | Nodes | Small | Notables (clusters) | Keystones | Sockets | Start |
|---|---|---|---|---|---|---|
| 4 axis regions (each) | 74 | 54 (incl. 3 Threshold) | 14 (5) | 3 | 2 | 1 |
| 4 rim hybrids (each) | 30 | 23 | 5 (2) incl. 1 Confluence | 2 | 0 | 0 |
| 8 connectors (each) | 5 | 5 | 0 | 0 | 0 | 0 |
| 2 bridges (each) | 30 | 22 | 6 (2) incl. 1 Confluence | 1 | 1 | 0 |
| Still Pool | 27 | 14 | 8 (3) | 3 | 2 | 0 |
| **Total** | **543** | **406** | **96 (35)** | **25** | **12** | **4** |

Path costs (from the card's own start; lint bands): own core 5 (4-6), adjacent hybrid 10 (9-11), own bridge 7, centre
11 (10-12), opposite core 18 (16-20), far hybrid 22 (>= 20). Map: `design_v3.md` §3.2.

Axis attribute names (ink theme, grammar §6): **Might -> Weight** ("the press of the brush"), **Arcana -> Wit** ("the
reading of wet ink"), **Grace -> Flick** ("the dry flick of the tip"), **Spirit -> Heart** ("the hand that steadies the
page").

## 2. Small-node patterns (406)
Each axis region's 51 non-Threshold smalls follow one pattern (counts per axis region):
| Pattern | Count | Line (beside the attribute) | Example |
|---|---|---|---|
| Cluster lead-ins | 25 (5 per cluster) | the cluster's tag line, +6-8% | Quake: "+8% damage with `heavy`" |
| Grip paths | 8 (1 per weapon family) | "+6% damage while wielding X" + 1 extra attribute | "Spear: +6% damage, +1 Flick" |
| Defence line | 8 | the axis's defence: Might max_hp, Arcana MDEF, Spirit DEF/status_resist, Grace evade (move_speed) | |
| Stat-set line | 6 | Might ATK +2 / PEN +6; Arcana MATK +2 / MPEN +6; Grace crit_rate +2 / crit_damage +6; Spirit heal/shield power +4% | |
| Verb smalls (~10%) | 4 | tiny verbs that seed the axis hook: Might "heavy hits 5% stagger", Arcana "+5 Energy on cast", Grace "first hit 10% mark", Spirit "blocks give 1% shield" | |
Threshold (3 per axis): +4% max HP / +5% all damage / +1 Ink (generic, the only global-damage smalls).
Hybrids (23 smalls): 10 cluster lead-ins per cluster pair, 6 dual-attribute lines, 4 grip paths (the weapons that use
both attributes, §5), 3 `stat_as` steps (Runed Steel/Hunt only; elsewhere conversion-free tags).
Bridges (22): 12 lead-ins, 6 dual attribute, 4 grip paths. Still Pool (14): Ink +1 x4, Energy +5% x4, basic-attack lines
x4, +1 all attributes x2 (extra). Connectors (40): +2% HP or +3% damage, +1 to both attributes (0.5 PP).

## 3. Axis regions

### 3.1 Might (N) — card 1 Gravestroke — attribute Weight
Produces mainly `stagger`, `broken`, `grit`, `gathered`, `hurt`; consumes best `bleed`, `shielded`, `taunted`, `chill`.
| id | Name | Cluster | Role | Consumes | Produces | Grip | Effect |
|---|---|---|---|---|---|---|---|
| `hewing_grip` | Hewing Grip | Grips of Weight | bridge | `gathered` | `grit` | Heavy | heavy hits that hit >= 2 enemies give 1 grit (2026-12-02, was 3: packs died before the grit was spent) |
| `close_grip` | Close Grip | Grips of Weight | bridge | `block`, `evade` | `grit` | Close | blocks and evades give 1 grit (ICD 1 s) |
| `planted_grip` | Planted Grip | Grips of Weight | bridge | `still` | `stagger` | Far | while still, projectiles stagger on hit (15%) |
| `ground_shaker` | Ground Shaker | Quake | enabler | `hit` | `stagger` | - | area melee hits stagger 25% of the time |
| `second_tremor` | Second Tremor | Quake | bridge | `consume` | `gathered` | - | consuming stagger releases a shockwave r3 that pulls 2 m and gathers them (2026-12-02, was r2 / 1 m) |
| `stone_patience` | Stone Patience | Quake | payoff | `stagger` | - | - | staggered enemies take 15% more from heavy hits; stagger +30% duration |
| `split_plate` | Split Plate | Sunder | bridge | `stagger` | `broken` | - | heavy hits on staggered enemies break them (4 s) |
| `crushing_weight` | Crushing Weight | Sunder | payoff | `bleed` | - | - | hits on bleeding enemies gain PEN +30 |
| `open_seams` | Open Seams | Sunder | bridge | `broken` | `hexed` | - | broken enemies are also hexed (MDEF -20%) so spells follow |
| `iron_reserve` | Iron Reserve | Grit | enabler | `hurt` | `grit` | - | max grit +2; a hit for > 8% max HP gives 1 grit; up to 2 grit carries over to the next wave (2026-12-02) |
| `spent_fury` | Spent Fury | Grit | bridge | `grit` | `stagger` | - | spending >= 3 grit at once staggers everything the skill hits |
| `blood_tithe` | Blood Tithe | Grit | bridge | `low_hp` | `grit` | - | while low_hp gain 1 grit per 2 s |
| `shell_breaker` | Shell Breaker | Bulwark | bridge | `shielded` | `broken` | - | while shielded, melee hits break (Spirit's shields feed Might) |
| `answering_blow` | Answering Blow | Bulwark | bridge | `taunted` | `grit` | - | when a taunted enemy hits you, gain 1 grit; your next hit staggers |
Keystones:
| id | Name | Gain | Price | New loop it creates |
|---|---|---|---|---|
| `heavy_brush` | Heavy Brush | `heavy` skills 60% more damage, area +30%; every heavy hit raises a `consume` event even with nothing to consume | cooldowns 50% longer | heavy hit -> `consume` -> Spark on Consume / Second Tremor / Shatter Lore without any setup |
| `rooted_mountain` | Rooted Mountain | immune to stagger/knockback; hits taken while still count as `block` | cannot evade; pilot never dodges | `hurt` -> `block` -> Riposte / Close Grip / Wall of Mercy (tank counter loop) |
| `blood_ink` | Blood Ink | cooldowns 25% faster | each cast costs 6% max HP; HP paid raises `hurt` | `cast` -> `hurt` -> grit / Spark on Hurt / `low_hp` (self-fuelled berserker) |
Sockets: `might_socket_a` (between Quake and Sunder), `might_socket_b` (Grips of Weight, near the Hunt connector).

### 3.2 Arcana (E) — card 2 Inkwright — attribute Wit
Produces mainly `burn`, `chill`, `freeze`, `shock`, `energy`, `consume`; consumes best `mark`, `crit`, `gathered`, `stagger`.
| id | Name | Cluster | Role | Consumes | Produces | Grip | Effect |
|---|---|---|---|---|---|---|---|
| `runed_haft` | Runed Haft | Grips of Wit | bridge | `hit` | `energy` | Heavy | heavy hits charge 10 Energy into your triggered skills |
| `inlaid_edge` | Inlaid Edge | Grips of Wit | bridge | `shock` | `hit` | Close | attack hits on shocked enemies add 15% as storm (a second, magic part) |
| `steady_focus` | Steady Focus | Grips of Wit | bridge | `mark` | `hit` | Far | projectiles home to marked enemies and pierce them +1 |
| `kindled_page` | Kindled Page | Hearth | bridge | `mark` | `burn` | - | hits on marked enemies ignite (Grace's mark feeds fire) |
| `cinder_crown` | Cinder Crown | Hearth | bridge | `burn` | `stagger` | - | heavy or crit hits on a burning enemy erupt r2, staggering everything nearby (fire feeds Might/Grace) |
| `rot_reading` | Rot Reading | Hearth | bridge | `consume` | `poison` | - | consuming any ailment leaves 2 poison stacks on enemies within 2 m |
| `deep_rime` | Deep Rime | Rime | bridge | `crit` | `chill` | - | crits chill; a chilled enemy crit again freezes (Grace's crit feeds frost) |
| `shatter_lore` | Shatter Lore | Rime | bridge | `consume` | `energy` | - | consuming freeze gives 25 Energy |
| `cold_margin` | Cold Margin | Rime | payoff | `chill` | - | - | spells gain MPEN +25 vs chilled enemies |
| `forked_sky` | Forked Sky | Storm | bridge | `stagger` | `shock` | - | shocks on staggered enemies jump to 1 more enemy (Might's stagger feeds storm) |
| `static_memory` | Static Memory | Storm | bridge | `shock` | `flow` | - | crits on shocked enemies give 1 flow |
| `deep_well` | Deep Well | Rune Lore | amplifier | - | - | - | +4 Ink; rune Tier needs -5 Wit |
| `echoing_script` | Echoing Script | Rune Lore | bridge | `cast` | `energy` | - | every 4th cast gives 20 Energy |
| `margin_notes` | Margin Notes | Rune Lore | bridge | `energy` | `ailment` | - | triggered casts apply your last element's ailment |
Keystones:
| id | Name | Gain | Price | New loop |
|---|---|---|---|---|
| `one_hue` | One Hue | choose an element: 50% of all damage converts to it, its ailment 30% stronger and **counts as** chill, shock and burn for consumers (not freeze) | other elements 50% less | any single ailment feeds every element consumer (burn -> Ebb Cut, Chain Spark, Cold Eye) |
| `bound_echoes` | Bound Echoes | Energy gain doubled; triggered casts may raise `consume` (not trigger) events | triggered skills a further 40% less | triggered consumer -> `consume` -> Spark on Consume / Shatter Lore (capped by the 1 s trigger interval) |
| `glass_scroll` | Glass Scroll | +1 rune socket on every skill (Affliction or Trigger only) | 25% less max HP | lets one skill hold Affliction + Trigger + Shape: a self-feeding `ailment` -> `energy` skill |
Sockets: `arcana_socket_a` (Rime-Storm border), `arcana_socket_b` (Rune Lore, near the Runed Steel connector).

### 3.3 Spirit (S) — card 3 Vowkeeper — attribute Heart
Produces mainly `shielded`, `ward`, `block`, `taunted`, `mend`, `near_ally`, `guarding`; consumes best `freeze`,
`shock`, `hurt`, `low_hp`, `ally_cast`.
| id | Name | Cluster | Role | Consumes | Produces | Grip | Effect |
|---|---|---|---|---|---|---|---|
| `shepherds_haft` | Shepherd's Haft | Grips of Heart | bridge | `hit` | `mend` | Heavy | heavy hits heal the most-hurt ally 1.5% |
| `vow_shield` | Vow Shield | Grips of Heart | bridge | `block` | `shielded` | Close | blocks give allies within 6 m a 3% shield |
| `lantern_wick` | Lantern Wick | Grips of Heart | bridge | `crit` | `ward` | Far | projectile/spell crits give 1 ward |
| `living_ink` | Living Ink | Mending | bridge | `low_hp` | `ward` | - | heals on low_hp allies +40% and give you 1 ward |
| `tidal_mercy` | Tidal Mercy | Mending | bridge | `mend` | `energy` | - | each heal you cast gives 10 Energy (Spirit feeds Arcana triggers) |
| `frost_calm` | Frost Calm | Mending | bridge | `freeze` | `mend` | - | allies within 4 m of a frozen enemy regen 2%/s |
| `layered_veil` | Layered Veil | Ward | bridge | `shielded` | `ward` | - | shield over the cap becomes ward |
| `brittle_aegis` | Brittle Aegis | Ward | bridge | `hurt` | `stagger` | - | when a shield you gave breaks, attackers within 3 m are staggered |
| `steady_hearth` | Steady Hearth | Ward | bridge | `shielded` | `still` | - | while shielded you count as still; +20 status_resist |
| `rallying_drill` | Rallying Drill | Banner | bridge | `ally_cast` | `ward` | - | ally casts within 8 m give 1 ward (ICD 2 s) |
| `shared_tempo` | Shared Tempo | Banner | bridge | `ward` | `hasted` | - | spending ward hastes allies within 6 m for 2 s |
| `drawn_ire` | Drawn Ire | Protector | bridge | `taunted` | `mark` | - | enemies you taunt are marked |
| `bearing_wall` | Bearing Wall | Protector | bridge | `guarding` | `shielded` | - | while guarding, each hit you take gives allies a 1% shield |
| `storm_warden` | Storm Warden | Protector | bridge | `shock` | `stagger` | - | shocked enemies that hit you are staggered |
Keystones:
| id | Name | Gain | Price | New loop |
|---|---|---|---|---|
| `open_hand` | Open Hand | heals, shields, buffs on allies 60% stronger; your `mend` counts as an `ally_cast` for allies | your damage 40% less | `mend` -> ally's Spark on Ally / Rallying Drill -> ally casts -> your Rallying Drill -> ward |
| `open_gate` | Open Gate (re-designed, no gauge) | allies may spend your ward as their own; you gain 1 ward per ally_cast | your cooldowns 20% longer | squad-shared resource: ward from one hero fuels Bulwark Charge / Shared Tempo on another |
| `martyrs_thread` | Martyr's Thread | +40% max HP; 25% of damage to allies within 6 m comes to you and counts as `block` | cannot be healed by ally skills | ally `hurt` -> your `block` -> Riposte / Close Grip / Wall of Mercy |
Sockets: `spirit_socket_a` (Mending-Ward), `spirit_socket_b` (Protector, near the Wayfarer connector).

### 3.4 Grace (W) — card 4 Swiftquill — attribute Flick
Produces mainly `crit`, `mark`, `bleed`, `poison`, `flow`, `evade`, `hasted`, `dash_end`; consumes best `stagger`,
`broken`, `chill`, `still`.
| id | Name | Cluster | Role | Consumes | Produces | Grip | Effect |
|---|---|---|---|---|---|---|---|
| `swift_haft` | Swift Haft | Grips of Flick | bridge | `stagger` | `crit` | Heavy | +25 crit_rate vs staggered enemies |
| `needle_grip` | Needle Grip | Grips of Flick | bridge | `crit` | `bleed` | Close | crits bleed |
| `loose_string` | Loose String | Grips of Flick | bridge | `evade` | `flow` | Far | evades give 1 flow; next projectile pierces +1 |
| `cold_eye` | Cold Eye | Precision | bridge | `chill` | `crit` | - | +40 crit_rate vs chilled enemies (Arcana's chill feeds crit) |
| `weak_point` | Weak Point | Precision | bridge | `broken` | `flow` | - | crits on broken enemies give 1 flow and +50 crit_damage |
| `fine_line` | Fine Line | Precision | payoff | `crit` | - | - | every 2 crit_rate above (100 + target crit_guard) adds 3 crit_damage (beats crit_guard) |
| `trained_eye` | Trained Eye | Hunter's Mark | enabler | `hit` | `mark` | - | first hit on a new target marks it |
| `marked_quarry` | Marked Quarry | Hunter's Mark | bridge | `kill` | `mark` | - | killing a marked enemy gives 2 flow and moves the mark to the nearest enemy |
| `quickened_ink` | Quickened Ink | Hunter's Mark | bridge | `mark` | `flow` | - | allies' hits on your marked target give you 1 flow (ICD 1 s) |
| `opened_veins` | Opened Veins | Venom & Bleed | bridge | `stagger` | `bleed` | - | bleed on staggered enemies doubled; hits on staggered enemies bleed |
| `slow_venom` | Slow Venom | Venom & Bleed | bridge | `poison` | `crit` | - | +2 crit_rate per poison stack on the target |
| `wind_step` | Wind Step | Flow | bridge | `evade` | `hasted` | - | evades haste you 2 s |
| `flowing_cut` | Flowing Cut | Flow | bridge | `flow` | `energy` | - | each flow spent gives 10 Energy (Grace feeds Arcana triggers) |
| `still_breath` | Still Breath | Flow | bridge | `still` | `crit` | - | after 1 s still, your next hit crits |
Keystones:
| id | Name | Gain | Price | New loop |
|---|---|---|---|---|
| `long_draw` | Long Draw | projectiles +50% speed/range, +2%/m travelled (cap 40%); projectiles that travel >= 8 m mark | projectiles cannot fork or chain | distance -> `mark` -> Steady Focus / Kindled Page / Drawn Line from range |
| `stillness` | Stillness | 50% more damage after 1.5 s still; crits while still give 1 ward | move speed 30% less | `still` -> `crit` -> `ward` -> Spirit spenders on a Grace hero |
| `unwavering_brush` | Unwavering Brush | every 1 crit_rate converts to 1.5 PEN/MPEN; `flow` is gained from hits on broken enemies instead of crits | cannot crit | moves Grace's crit gear into the PEN path; `broken` -> `flow` (Might partner) |
Sockets: `grace_socket_a` (Precision-Hunter's Mark), `grace_socket_b` (Flow, near the Hunt connector).

## 4. Hybrid regions and bridges
Confluence rule (v3): needs >= 8 points in each of its two axes (hybrid/bridge points count half to each); ~6 PP. New:
every Confluence also gives **+1% damage (or heal power) per 10 of the lower of its two attributes** (cap 15%), so it
reads both attributes.

### 4.1 Runed Steel (Might-Arcana rim) — Weight + Wit
| id | Name | Cluster | Role | Consumes | Produces | Effect |
|---|---|---|---|---|---|---|
| `twofold_edge` | **Twofold Edge** (Confluence) | Spellstrike | bridge | `hit` | `energy`, `grit` | skills with an attack part and a spell part: attack-part hits give 10 Energy, spell-part hits give 1 grit (ICD 1 s each) |
| `spellstrike` | Spellstrike | Spellstrike | bridge | `broken` | `cast` | an attack hit on a broken enemy makes your next spell within 2 s 30% stronger |
| `runic_edge` | Runic Edge | Elemental Weapon | bridge | `hit` | `shock` | heavy hits inscribe a rune; the 4th rune bursts as storm and shocks |
| `tempered_ink` | Tempered Ink | Elemental Weapon | convert | - | - | `stat_as`: 35% of ATK counts as MATK and 35% of PEN as MPEN |
| `quenching_strike` | Quenching Strike | Elemental Weapon | bridge | `burn` | `consume` | melee hits consume burn on the target for PEN +40 on that hit (Arcana's fire feeds Might's PEN) |
Keystones: `edge_conduit` Edge Conduit — spells cast within 3 m of the target count as `melee` and `attack` and use the
higher set (spell-sword); spells farther 30% less. New loop: spell parts now feed attack consumers (Close Grip grit,
Needle Grip bleed). `restless_hand` Restless Hand — cooldowns 40% shorter; skills 30% less damage; each `consume` refunds
0.5 s on all cooldowns. New loop: `consume` -> `cast` tempo.

### 4.2 Slow Ink (Arcana-Spirit rim) — Wit + Heart
| id | Name | Cluster | Role | Consumes | Produces | Effect |
|---|---|---|---|---|---|---|
| `steeping_ink` | **Steeping Ink** (Confluence) | Zones | bridge | `mend` | `ailment` | your zones heal allies inside 1%/s; your heals apply your last element's ailment to enemies in the zone |
| `bloomcaster` | Bloomcaster | Zones | bridge | `ailment` | `hexed` | ailments you apply inside your zones also hex |
| `cold_comfort` | Cold Comfort | Zones | bridge | `chill` | `shielded` | allies inside your zone gain a 1% shield per chilled enemy inside (per s, cap 5%) |
| `hex_script` | Hex Script | Hexes | bridge | `hexed` | `ward` | when a hexed enemy hits an ally, you gain 1 ward |
| `wilting` | Wilting | Hexes | bridge | `consume` | `mend` | consuming an ailment on a hexed enemy heals the most-hurt ally 2% and refreshes the hex |
Keystones: `patient_brush` Patient Brush — durations 60% longer; inside your own zone you count as `still` and allies
count as `near_ally`; cooldowns 30% longer. New loop: zone -> `still` -> Gathered Breath / Still Breath / Steady Hearth.
`withering_line` Withering Line — ailments last 100% longer, deal 50% more; ailment ticks raise `hit` (max 2/s); hits
30% less. New loop: DoT -> `hit` -> Runic Edge / Trained Eye / Shepherd's Haft.

### 4.3 Wayfarer (Spirit-Grace rim) — Heart + Flick
| id | Name | Cluster | Role | Consumes | Produces | Effect |
|---|---|---|---|---|---|---|
| `moving_lantern` | **Moving Lantern** (Confluence) | Skirmish | bridge | `dash_end` | `mend` | every 5th projectile or dash end heals the most-hurt ally 5%; heals cast while moving give 1 flow |
| `relay_runner` | Relay Runner | Skirmish | bridge | `dash_end`, `near_ally` | `hasted` | a dash ending within 4 m of an ally hastes you both 2 s |
| `windwalk` | Windwalk | Skirmish | bridge | `hasted` | `mend` | while hasted your heals are 25% stronger and your dashes heal 2% |
| `moonlit_arrow` | Moonlit Arrow | Windwalk | bridge | `crit` | `shielded` | crits shield you and the nearest ally 3% (ICD 1 s) |
| `lifted_step` | Lifted Step | Windwalk | bridge | `evade` | `ward` | evading while shielded gives 1 ward |
Keystones: `many_hands` Many Hands — ally_cast effects doubled and your Relay counts as an `ally_cast` for yourself;
your skill damage 25% less. New loop: own `cast` -> Relay -> `ally_cast` -> Spark on Ally / Rallying Drill.
`quicksilver` Quicksilver — each evade refreshes your shortest cooldown (ICD 3 s); 15% less max HP, cannot block or
guard. New loop: `evade` -> `cast` (Ink Step / Feint Step / Snap Shot loops).

### 4.4 Hunt (Grace-Might rim) — Flick + Weight
| id | Name | Cluster | Role | Consumes | Produces | Effect |
|---|---|---|---|---|---|---|
| `blood_on_the_run` | **Blood on the Run** (Confluence) | Momentum | bridge | `kill`, `bleed` | `hasted`, `grit` | kills give 4 s haste and 6% heal; dash ends on bleeding enemies give 2 grit |
| `long_stride` | Long Stride | Momentum | bridge | `dash_end` | `hit` | after a dash or leap, the next hit gains PEN +30 and +20 crit_rate |
| `headhunter` | Headhunter | Duel | bridge | `kill` | `flow`, `grit` | killing a marked elite or boss add gives 3 flow and 3 grit |
| `duelists_rhythm` | Duelist's Rhythm | Duel | bridge | `hit` | `stagger` | every 3rd single-target hit you land staggers its target |
| `execution_eye` | Execution Eye | Duel | bridge | `stagger` | `crit` | staggered or broken enemies below 35% HP are crit by your hits |
Keystones: `momentum` Momentum — +5% damage per metre moved in the last 2 s (cap 40%); spending grit counts as moving 3 m and raises
`dash_end`; 15% less after 1 s still. New loop: `grit` -> `dash_end` -> Long Stride / Moving Lantern / Relay Runner (a Might
resource feeds Grace/Spirit payoffs). `last_light` Last Light —
60% more damage below 40% HP; while low_hp you count as `hasted`; 20% less max HP, 50% less healing received. New loop:
`low_hp` -> `hasted` -> Stroke Flurry / Venom Nick / Ink Step.

### 4.5 Bastion Bridge (Might-Spirit, crosses the centre N-S) — Weight + Heart
| id | Name | Cluster | Role | Consumes | Produces | Effect |
|---|---|---|---|---|---|---|
| `wall_of_mercy` | **Wall of Mercy** (Confluence) | Holy Shield | bridge | `block` | `mend` | blocks heal the most-hurt ally 2%; spending grit shields you 3% per grit |
| `wardens_grove` | Warden's Grove | Holy Shield | bridge | `shielded` | `taunted` | an enemy that breaks an ally's shield is taunted by you |
| `stone_psalm` | Stone Psalm | Holy Shield | bridge | `broken` | `mend` | broken enemies' hits on allies heal those allies 1% |
| `iron_vigil` | Iron Vigil | Iron Vigil | amplifier | - | - | heal/shield power +1% per 100 max HP (Weight's HP feeds Heart's power) |
| `penitent_blow` | Penitent Blow | Iron Vigil | bridge | `mend` | `grit` | each heal you cast gives 1 grit |
| `anchor_stance` | Anchor Stance | Iron Vigil | bridge | `guarding` | `still` | while guarding you count as still |
Keystone: `heart_of_the_wall` Heart of the Wall — heals/shields scale from max HP; **Weight counts as Heart** for
requirements; **your hits heal the most-hurt ally 1% of your max HP (ICD 1 s)** (`hit` -> `mend`, 2026-12-02); ATK-based
damage 30% less. New loop: hit -> `mend` -> grit (Penitent Blow) -> Ink Cyclone.
Socket: `bastion_socket` (centre-facing half).

### 4.6 Prism Bridge (Arcana-Grace, crosses the centre W-E) — Wit + Flick
| id | Name | Cluster | Role | Consumes | Produces | Effect |
|---|---|---|---|---|---|---|
| `painted_arrow` | **Painted Arrow** (Confluence) | Elemental Arrows | bridge | `mark` | `ailment` | projectile attacks gain 15% as your dominant element; projectile spells +1 pierce; crits on marked enemies apply your element's ailment |
| `elemental_arrows` | Elemental Arrows | Elemental Arrows | bridge | `shock` | `hit` | arrows that hit shocked enemies chain once |
| `prismatic_eye` | Prismatic Eye | Elemental Arrows | convert | `crit` | `ailment` | 50% of crit_rate counts toward ailment chance |
| `glyph_shot` | Glyph Shot | Snarecraft | bridge | `hit` | `shock` | every 4th projectile leaves a glyph that shocks the next enemy to step on it |
| `snarecraft` | Snarecraft | Snarecraft | bridge | `wave_start` | `mark` | traps arm 50% faster; wave-start traps mark everything they catch |
| `cold_sight` | Cold Sight | Snarecraft | bridge | `freeze` | `flow` | freezing a marked enemy gives 2 flow |
Keystone: `hoarfrost_ground` Hoarfrost Ground — zones and traps chill; a frozen enemy that dies **or has its freeze
consumed** shatters for 10% of its max HP in r2, freezing the chilled enemies it hits (2026-12-02: the payoff no
longer needs the kill); non-zone/trap skills 20% less. New loop: `consume` / `kill` -> shatter -> `freeze` -> `consume`. Socket:
`prism_socket`.

## 5. Still Pool (centre)
| id | Name | Cluster | Role | Consumes | Produces | Effect |
|---|---|---|---|---|---|---|
| `ink_reservoir` | Ink Reservoir | Reservoir | amplifier | - | - | +3 Ink |
| `measured_ink` | Measured Ink | Reservoir | bridge | `cast` | `energy` | casting a skill with 3 runes gives 15 Energy |
| `energy_well` | Energy Well | Well | bridge | `wave_start` | `energy` | triggered skills start each wave with 40 Energy |
| `brimming` | Brimming | Well | bridge | `energy` | `ally_cast` | when your trigger fires, it counts as an ally_cast for allies |
| `arc_practice` | Arc Practice | Basics | bridge | `hit` | `stagger` | every 3rd melee basic staggers |
| `shot_practice` | Shot Practice | Basics | bridge | `mark` | `hit` | projectile basics deal 25% more to marked and pierce them |
| `bolt_practice` | Bolt Practice | Basics | bridge | `hit` | `ailment` | focus basics apply your last element's ailment (30% chance) |
| `block_practice` | Block Practice | Basics | bridge | `block`, `evade` | `ward` | blocks and evades give 1 ward (ICD 2 s) |
Keystones:
| id | Name | Gain | Price | New loop |
|---|---|---|---|---|
| `crossed_brushes` | Crossed Brushes | nodes of your second axis 40% stronger; Confluence need 5/5; your second axis's attribute counts x1.5 for requirements | top-axis nodes 20% weaker | attribute -> requirement shortcut for the second axis only (pays in top-axis power, never in edges) |
| `single_stroke` | Single Stroke | max 3 skills, each +1 rune socket and 30% more; a triggered skill may also be cast manually (manual casts fill no Energy) | one fewer skill | manual cast of a consumer -> `consume` -> another skill's Spark on Consume |
| `lone_lantern` | Lone Lantern | 40% more damage and +30% HP with no ally within 8 m; your own heals count as `ally_cast` for you | ally buffs/shields/heals do not affect you | solo `mend` -> Spark on Ally / Rallying Drill on yourself |
Sockets: `pool_socket_n`, `pool_socket_s`.

## 6. Counts
- Notables: 56 axis + 20 hybrid + 12 bridge + 8 centre = **96** (incl. **6 Confluences**: Twofold Edge, Steeping Ink,
  Moving Lantern, Blood on the Run, Wall of Mercy, Painted Arrow).
- Roles (measured from the tables): **88 bridges** (consume 1 hook, produce 1; 92%, target >= 60%), 4 conditional
  payoffs (`stone_patience`, `crushing_weight`, `cold_margin`, `fine_line`), 4 amplifiers/converts (`deep_well`,
  `tempered_ink`, `iron_vigil`, `ink_reservoir`). Enabler-type bridges (consume a generic event such as `hit`) are
  counted as bridges: `ground_shaker`, `trained_eye`, `iron_reserve`, `runic_edge`, `glyph_shot`, ...
- Keystones: 12 axis + 8 hybrid + 2 bridge + 3 centre = **25**, each with a named new loop.
- Sockets 12, starts 4, smalls 406 (incl. 12 Threshold, 40 connectors).

## 7. Weapon coverage on the tree
| Weapon | Might | Arcana | Spirit | Grace | Hybrid/bridge grip smalls |
|---|---|---|---|---|---|
| Sword & shield | Close Grip | Inlaid Edge | Vow Shield | Needle Grip | Bastion (Weight+Heart) |
| Greatsword | Hewing Grip | Runed Haft | Shepherd's Haft | Swift Haft | Runed Steel, Hunt |
| Longbow | Planted Grip | Steady Focus | Lantern Wick | Loose String | Prism, Wayfarer |
| Staff | Planted Grip | Steady Focus | Lantern Wick | Loose String | Slow Ink, Prism |
| Dagger | Close Grip | Inlaid Edge | Vow Shield | Needle Grip | Prism, Hunt |
| Spear | Hewing Grip | Runed Haft | Shepherd's Haft | Swift Haft | Hunt, Bastion |
| Hammer | Hewing Grip | Runed Haft | Shepherd's Haft | Swift Haft | Runed Steel, Bastion |
| Tome / orb | Planted Grip | Steady Focus | Lantern Wick | Loose String | Slow Ink, Wayfarer |
Every weapon: 1 grip notable + 1 grip small on each axis (4 + 4) and 2 hybrid/bridge grip paths. The other 84 notables
are weapon-neutral (tag-scoped), so no weapon is locked out of a cluster.

## 8. Inkstones (radius transforms; Phase 3 items, sockets laid out now)
A socket node holds one Inkstone. **Radius** = nodes within 3 hops of the socket, precomputed per socket at data load.
Inkstones change only nodes the hero **has allocated** in that radius.
| id | Name | Transform | Example |
|---|---|---|---|
| `stat_inkstone` | Plain Inkstone | +X of one stat (no radius) | +12 PEN |
| `echo_inkstone` | Echo Inkstone | allocated smalls in radius +50% (not connectors) | Grips of Weight smalls x1.5 |
| `retag_inkstone` | Turned Inkstone | tag lines of smalls in radius read another tag of the same family (frost -> storm, melee -> projectile, heal -> shield) | Rime lead-ins scale storm |
| `verb_inkstone` | Speaking Inkstone | each allocated small in radius adds a micro-verb from a fixed list (e.g. "+2 Energy on crit", "1% chance to mark") summed, capped | Precision smalls feed Energy |
| `hush_inkstone` | Hushed Inkstone | smalls in radius give nothing; the notables in radius are 60% stronger | a sharper Sunder |
| `attune_inkstone` | Attuned Inkstone | allocated smalls in radius give their attribute as a chosen other attribute (amount x0.75) | Quake smalls give Heart |
**No-shortcut rules (validator):** no Inkstone adds an edge, allocates an unallocated node, touches connector nodes,
keystones or Confluence requirements, or changes a node's PP band. `attune` changes attribute *type* only (x0.75 value),
so it is a requirement aid, never a path. One Inkstone of each kind per hero. Same Inkstone in 12 sockets x radius
contents = distinct results (the cheap-variety lever).
Socket placement: two per axis (one interior, one near a connector), one per bridge, two in the centre: 12, as v3.

## 9. Phase 1 slice (~120 nodes)
Exact node list in `phase1_plan.md` §2. Shape: 4 starts + 12 Threshold; one core cluster + Grips per axis; Runed Steel
with its 2 connectors; the Prism Bridge's Painted Arrow half; the Still Pool Basics; 5 keystones (`heavy_brush`,
`bound_echoes`, `martyrs_thread`, `stillness`, `edge_conduit`) and 2 Inkstone sockets (data only, Inkstones off).
