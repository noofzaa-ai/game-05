# Phase 1 plan: practice-yard prototype scope

Combat designer, 2026-12-01. Design only. Content sources: `phase1_connection_grammar.md`, `phase1_skills.md`,
`phase1_runes.md`, `phase1_tree.md`, `phase1_engines.md`. ADR 0002 rules apply: everything in `logic/build/`, behind the
dev-only yard flag (off by default), live game untouched.

## สรุปสำหรับ Boss (ภาษาไทย)
- รอบแรกในลานฝึก: อาวุธ 4 แบบที่มีท่าแล้ว, สกิล 16, รูน 20, ต้นไม้ 120 จุด, ตะขอครบ 35 คำ, ค่าแกน 4 ค่า (Weight/Wit/Flick/Heart)
- วงจรบิลด์ 9 แบบจากแคตตาล็อก 40 แบบเล่นได้ทันทีในรอบนี้ (สายเดียว 3, ข้ามแกนข้างบ้าน 3, ข้ามแกนตรงข้าม 3)
- AI เลือกใช้สกิลจาก "กิน/ให้" ของแต่ละชิ้นเอง ไม่ต้องเขียนกฎรายสกิล
- คำถามถึง Boss 6 ข้อ อยู่ท้ายไฟล์ (ทุกข้อมีคำแนะนำแล้ว)

## 1. Prototype scope
| Layer | Phase 1 subset | Full v1 (Phase 2) |
|---|---|---|
| Weapons | sword & shield, greatsword, longbow, staff (clips exist) | + dagger, spear, hammer, tome/orb |
| Hooks | all 35 + 12 counts-as rules (cheap: they are words) | same |
| Attributes | all 4, from tree nodes; weapon band requirements; 3 gated skills | all gated skills, rune tiers II/III |
| Skills | 16: `clean_stroke`, `ebb_cut`, `crater_drop`, `riposte`, `mountain_fall`, `wide_reap`, `bulwark_charge`, `holding_stance`, `tracer_shot`, `heavy_draw`, `scatter_fan`, `frost_lance`, `chain_spark`, `shatter_word`, `ink_veil`, `taunting_gong` | 50 |
| Runes | 20 (Tier I only + Tier II gate test): `fork`, `pierce`, `volley`, `wide_stroke`, `aftershock`, `edge_cast`, `fletched_spell`, `ember_ink`, `frost_ink`, `storm_ink`, `steady_hand`, `keen_eye`, `exploit`, `echo`, `frostbite`, `crack_armour`, `hunters_ink`, `brush_shield`, `on_crit`, `on_consume` | 61 |
| Tree | ~120-node slice (§2) | 543 |
| Inkstones | sockets in data, Inkstones off | Phase 3 |
| Engines playable | 9 of the 40: Shatterline, Cold Eye Archer, Storm Bulwark, Restless Storm, Mirror Wall, Kindled Quarry, Quake Reaper, Moonlit Stillness, Gong and Charge (checked by script against the subset) | 40 + diversity test |
Coverage of the 9: home cards Gravestroke 3, Swiftquill 3, Vowkeeper 2, Inkwright 1 (every card can still build all 9
within the slice); 1-axis 3, adjacent 3, opposite 3; all 4 current weapons. Gap: add one Inkwright-home cross engine to
the yard (Glyph Bow needs `glyph_shot`/`elemental_arrows` + `spark_mine`: +3 pieces) if the PO wants an even spread.

## 2. Tree slice (~120 nodes)
| Region | Nodes in the slice |
|---|---|
| 4 starts + Thresholds | 4 + 12 |
| Might | Quake (`ground_shaker`, `second_tremor`, `stone_patience`), `split_plate`, Grips (`hewing_grip`, `close_grip`, `planted_grip`), keystone `heavy_brush` + 12 smalls |
| Arcana | Rime (`shatter_lore`, `cold_margin`, `deep_rime`), Grips (`runed_haft`, `inlaid_edge`, `steady_focus`), `kindled_page`, `forked_sky`, keystone `bound_echoes` + 12 smalls |
| Spirit | Ward (`layered_veil`, `steady_hearth`), `drawn_ire`, `bearing_wall`, Grips (`shepherds_haft`, `vow_shield`, `lantern_wick`), keystone `martyrs_thread` + 12 smalls |
| Grace | Hunter's Mark (`trained_eye`), Precision (`cold_eye`, `fine_line`), `still_breath`, Grips (`swift_haft`, `needle_grip`, `loose_string`), keystone `stillness` + 12 smalls |
| Runed Steel + its 2 connectors | `twofold_edge` (Confluence), `spellstrike`, `runic_edge`, `tempered_ink`, keystones `edge_conduit`, `restless_hand` + 6 smalls + 10 connector nodes |
| Wayfarer (part) | `moonlit_arrow` + 2 smalls (reached through a Grace connector, 5) |
| Bastion Bridge (Spirit half) | `wall_of_mercy` (Confluence) + 4 smalls |
| Prism Bridge (Grace half) | `painted_arrow` (Confluence) + 4 smalls |
| Still Pool | `arc_practice`, `shot_practice`, `bolt_practice`, `block_practice` + 4 smalls |
Total ~ 16 + 47 notables/keystones + ~58 smalls/connectors ≈ 121. Distances in the slice must already pass the
path-cost lint bands (own core 4-6, adjacent hybrid 9-11, centre 10-12).

## 3. Code/data changes this needs (for the PO to schedule; I touched none)
| # | Change | Kind | Notes |
|---|---|---|---|
| O1 | **Per-part stat sets**: a skill with an attack part and a spell part resolves each with its own set (Boss 2026-12-01). Today `dual_set: higher` treats a dual-tag hit as one hit. Proposal: `payload.parts[]` with `set` per part; `dual_set` stays for counts-as hits (Edge Conduit). | `damage.gd`/`skill_build.gd` + data shape | coordinate with the agent editing `damage.gd` now; may need Boss OK as a damage-order change (ADR says it is the expensive part) |
| O2 | `consumes` / `produces` fields on skills, runes, nodes; hook vocabulary in `vocab.gd`; validator rules (grammar §10) | vocab + validator | the core of Phase 1 |
| O3 | Kit requirement words `one_hand`, `light`, `reach`, `blunt` and a mod field `kit` ("while wielding") | vocab | grip notables need it |
| O4 | Attributes `weight`, `wit`, `flick`, `heart` + conversions; requirement checks on weapons, skills, rune tiers | vocab + loadout | new stat words |
| O5 | Resources (`grit`, `flow`, `ward`) and states (`mark`, `broken`, `stagger`, `gathered`, `hexed`, `taunted`, `freeze`) as data-driven statuses | `logic/build/` on `logic/effects.gd` | `energy` exists as the trigger meter |
| O6 | New trigger events: `consume`, `block`, `ally_cast` already, `mend` (for nodes) | vocab `TRIGGER_EVENTS` | Spark on Consume |
| O7 | `stat_as` exists; `counts-as` rules (12) as a closed op list | `skill_build.gd` | |
| O8 | Diversity test (`phase1_engines.md` §5) + engines catalogue fixture | tests | static, < 2 s |

## 4. AI pilot rules from hooks (generic, no per-skill rules)
Implement the table in grammar §9 on top of the v1 score: consume-hold (max 0.6 s, one skill at a time), produce-when-a-
consumer-is-ready, hero-state casting windows (`still`, `hasted`, `shielded`, `low_hp`), spend resources at >= 3 or cap,
reserve reactive skills (`evade`/`block` producers) for enemy wind-ups, target enemies carrying states the squad's ready
skills consume. Engage range from the build (v2 §7). Pilot test per yard engine: the loop must fire >= 3 times in a
60 s seeded yard fight vs the training dummy pack (proves the pilot can run each engine). Count of remaining
`use_override`s reported (target 0 in the subset).

## 5. Practice-yard UI needs (UX/UI designer)
- Build screen: 4 skill slots + runes, weapon picker (4), tree slice view with auto-path ("pathing N / payoff M"),
  **attribute bar** (4 values) and requirement badges ("Flick 22/25").
- Hook icons on every piece (35 icons, 4 shape families), inputs left / outputs right; "links" line in tooltips; grey
  "0 links".
- **Engine readout**: detected loops listed by name on the build card ("Engine: chill -> crit -> chill").
- Post-fight connection report: times each link fired, consumes per wave, Energy fills.
- Yard toggles: ignore requirements (with banner), dummy pack presets (single boss, pack of 6, mixed DEF/MDEF pair).

## 6. Art / VFX / audio needs (subset first)
| Area | Need | Owner |
|---|---|---|
| Animation | cast clips on non-focus kits (`cast_aim`, `cast_self`) for sword&shield, greatsword, longbow; counter stance (Riposte, Holding Stance) on greatsword/bow (spectral); Edge Cast swing release; Fletched Spell draw | animator |
| VFX: states | readable markers for `mark`, `broken`, `stagger`, `gathered`, `hexed`, `taunted`, `chill`/`freeze`, `shock`, `burn` (one family style, element colours); ink seal for Twofold Edge parts | tech-artist / VFX |
| VFX: resources | grit / flow / ward pips on the hero frame (5 max), Energy ring (exists) | ux-ui + tech-artist |
| VFX: skills | 16 subset skills; Shatter Word shatter, Heavy Draw beam, Crater Drop ring reused | tech-artist |
| Audio | consume "snap" (one shared cue, pitch by state), resource gain ticks, trigger fire chime, shatter, block/riposte | sound-designer |
| UI icons | 35 hook icons, 4 attribute icons, 20 rune glyphs | ux-ui-designer |
| Later (Phase 2) | dagger, spear, hammer, tome kits: models (character-artist), full move sets (animator) | |

## 7. Exit proof for Phase 1 content
- Validator passes on the subset (closed vocabulary, per-piece hook rules, coverage counts measured on the subset).
- The 9 yard engines each fire their loop >= 3 times per seeded 60 s fight with the generic pilot.
- Diversity test on full v1 data (once written) meets the locks in `phase1_engines.md` §5.
- Boss plays the yard: at least one spell-sword and one bow-caster from a far card.

## 8. Open questions for the Boss (short; recommendation first)
| # | Question | Recommendation |
|---|---|---|
| Q1 | Attribute names: Weight (Might), Wit (Arcana), Flick (Grace), Heart (Spirit)? | Yes (ink theme: press, reading, flick, steady hand). Data-only rename. |
| Q2 | Attribute conversion strength: ~+23% main stat for a pure build (keys first, power second)? | Yes; keeps "connections over power". |
| Q3 | Requirements below threshold: weapon cannot be equipped / gated skill cannot be slotted / rune drops to the tier met | Yes; band 1 gear and 38 of 50 skills need nothing, so any card can try any weapon at once. |
| Q4 | Armour weight requirements (heavy = Weight, cloth = Wit)? | Not now; only weapons, shields, 12 skills and rune tiers. |
| Q5 | Two-part skills resolve each part with its own stat set (needs a damage-code change, O1) | Yes, as the Boss said; `dual_set: higher` stays only for counts-as hits. |
| Q6 | The 4 later weapons' kit words (`one_hand`, `light`, `reach`, `blunt`) and two-attribute weapons (dagger Flick+Weight, spear Weight+Flick, hammer Weight+Heart, tome Wit+Heart, sword&shield Weight+Heart) | Yes as listed. |
