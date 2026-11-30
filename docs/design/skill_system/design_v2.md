# zorx build system: design v2 (classless builds, weapon kits, deep round tree)

Combat designer, 2026-11-30. Design document only: no code, no data, no commit.
Replaces `design_v1.md` (kept unchanged for history) wherever they conflict.
Inputs: `design_v1.md`, `research_poe2.md`, `current_state.md` (same folder), `docs/handoff/auto_battler_handoff.md`,
and the Boss direction of 2026-11-30:

> We will not keep adding classes. A class should emerge from how the player builds; never be locked into what class you
> are. The skill tree must be extremely deep. The round tree is laid out by power axes, not by class. A spell-sword must
> be fully possible as a build.

Every name and text here is our own; we take mechanic patterns only (no PoE names, wording or art). All numbers are
placeholders, tuned by scripted sims at phase exits and then by the Boss's play.

---

## สรุปสำหรับ Boss (ภาษาไทย อ่านง่าย)

**แนวคิดใหม่:** เกมนี้**ไม่มีคำว่า "คลาส" เลย** ตัวละครแค่ถืออาวุธอะไรอยู่ แล้วกลายเป็นอะไรก็ได้ตามต้นไม้ที่เดิน

**การ์ดฮีโร่ 1 ใบ = ตัวละคร + เผ่า + อาวุธที่ถืออยู่ + บิลด์**
1. **ตัวละครและเผ่า:** หน้าตา ชุด เลเวล เผ่า (อัลติ, พรเผ่า) เหมือนเดิม
2. **อาวุธที่ถือ:** ดาบ+โล่ / ดาบใหญ่ / ธนู / คทาเวท เปลี่ยนได้ฟรีในค่ายแค่ใส่อาวุธอื่น อาวุธกำหนด**แค่ 2 อย่าง**: ท่าทาง (แอนิเมชันและการโจมตีปกติ) กับสกิลที่ต้องใช้อาวุธนั้นจริงๆ (สกิลธนูต้องถือธนู สกิลโล่ต้องมีโล่) **นอกนั้นทั้งหมดมาจากต้นไม้** ไม่ล็อกต้นไม้ ไม่ล็อกเวท ไม่ให้พลังพิเศษ
3. **บิลด์:** สกิล 4 ช่อง + รูน + ต้นไม้วงกลม + "สำนัก" (Discipline) + ของสวมใส่

**ตัวอย่าง:** คนถือดาบใหญ่คนเดียวกัน เดินต้นไม้คนละทาง กลายเป็น **แทงก์น้ำแข็ง**, **ดาบเวทไฟ** หรือ **นักรบคลั่งพิษ** ได้ทั้งหมด (ข้อ 3.9)

**สิ่งที่เปลี่ยนชื่อในเกม:** การ์ดคลาส → การ์ดฮีโร่, ไฟล์คลาส → ไฟล์ชุดอาวุธ (weapon kit), ทัพห้ามคลาสซ้ำ → ถือดาบใหญ่ 2 คนในทัพเดียวได้ (รายการเต็มข้อ 1.6)

**สกิล:** มีคลังสกิลกลาง 48 ท่า ทุกการ์ดใช้ได้ทุกท่า เวท 25 ท่าไม่ต้องใช้อาวุธเฉพาะ ใครก็ร่ายได้ ท่าอาวุธ 23 ท่าต้องใช้ชุดอาวุธที่ตรง สกิลปลดล็อกครั้งเดียวใช้ได้ทั้งบัญชี (เริ่มมี 16 ท่าเดิม ที่เหลือได้จากเลเวลและบอส เลือก 1 จาก 3)

**ต้นไม้วงกลมแบบลึกมาก (~540 จุด)** แบ่งตาม "แกนพลัง" 4 แกน
- **Might** (พลัง เลือด เกราะ ท่าหนัก) / **Grace** (ความเร็ว คริ กระสุน หลบ) / **Arcana** (ธาตุ เวท รูน ทริกเกอร์) / **Spirit** (ฮีล โล่ บัฟ ปกป้องเพื่อน อัลติ)
- ระหว่างทุกคู่แกนมี "โซนลูกผสม" ครบ 6 คู่ เช่น Might+Arcana = **ดาบเวท (Spellblade)**, Might+Spirit = แทงก์ฮีลเลอร์, Grace+Arcana = ธนูธาตุ/กับดัก
- จุดเริ่มต้นมี 8 จุด **ผู้เล่นเลือกเอง** ไม่ขึ้นกับอาวุธ
- คีย์สโตน 24 อัน (เปลี่ยนกติกา 1 ข้อ แลกกับข้อเสีย 1 ข้อ), โหนดเด่น 96 อัน รวมเป็นกลุ่ม ~35 กลุ่ม แต่ละกลุ่มคือสไตล์ย่อย, ช่องใส่ "ตรา" (Seal) 12 ช่องสำหรับปรับต้นไม้
- เลเวลสูงสุดขยายจาก 25 เป็น 40 ได้แต้มรวม ~63 แต้ม (ประมาณ 12% ของต้นไม้) รีเซ็ตฟรีในค่าย
- ใช้บนมือถือได้: ซูม 3 ระดับ (แผนที่โซน / กลุ่ม / จุด), กดจุดไกลแล้วเดินทางให้อัตโนมัติ, ค้นหาตามแท็ก, ไฮไลต์ "จุดนี้ช่วยสกิลที่ใส่อยู่กี่ท่า"

**สำนัก (Discipline) เป็นชั้นตัวตนเสริม (ไม่ใช่คลาส):** มี 10 สำนัก การ์ดไหนก็เลือกได้ เลือก 1 สำนักต่อการ์ด (เลเวล 30 ได้หยิบโหนดแรกของสำนักที่สองเพิ่ม) แต่ละสำนักแหกกฎ 1-2 ข้อ เช่น **Inkblade** ทำให้เวทนับเป็นท่าโจมตีด้วย (ดาบเวทเต็มตัว), **Iron Vow** ใช้สกิลโล่ได้โดยไม่ต้องถือโล่ เปลี่ยนสำนักได้ฟรีในค่าย

**ชื่อบิลด์อัตโนมัติ:** เกมตั้งชื่อเล่นให้จากบิลด์ เช่น "Storm Spellblade", "Frost Archer", "Mending Bastion" ใช้โชว์อย่างเดียว ไม่มีผลกับพลัง เปลี่ยนชื่อเองได้

**ตัวอย่าง ดาบเวท:** ถือดาบใหญ่ ใส่สกิล Searing Edge + Thunder Leap + Frost Lance (ใส่รูน Edge Cast ให้ฟันออกเป็นเวท) + Ink Blades เดินต้นไม้จากจุดเริ่ม Runed Steel เอาคีย์สโตน Edge Conduit และสำนัก Inkblade

**รูน:** คง 7 ประเภทเดิม เพิ่ม 2 อัน (Edge Cast: ร่ายเวทผ่านการฟันดาบ, Fletched Spell: ร่ายเวทผ่านลูกธนู) รวม 61 อัน

**เผ่า:** คงอัลติเผ่า 16 แบบ (เปลี่ยนจาก เผ่า x คลาส เป็น เผ่า x ชุดอาวุธ), คงพรเผ่า (Birthright) และซินเนอร์จีเผ่า

**ทัพ:** ยังรอ Boss ตัดสิน (3 ใบเท่ากัน / 1 หลัก + 2 ผู้ช่วย / ฮีโร่เดียว) ดีไซน์นี้รองรับทั้ง 3 แบบ ต่างกันแค่จำนวนแต้มและช่อง ตั้งค่าเป็นไฟล์

**AI:** ยังใช้ AI ที่อ่าน "รูปทรงและแท็ก" ของสกิล ไม่เขียนกฎแยกรายสกิล และระยะยืนคำนวณจากบิลด์เอง

**สมดุล:** ทุกโหนดมี "ค่าพลัง" ตามงบ, มีเครื่องจำลองการสู้อัตโนมัติ, มีตัวค้นหาคอมโบที่แรงเกิน และมีเพดานกันระเบิด

**ลำดับงาน (ตามที่ Boss อยากได้):** สร้างระบบใหม่เป็นโมดูลแยก ทดลองในลานฝึกก่อน ไม่แตะของเก่า เมื่อพร้อมค่อยสลับทีละด่านแล้วลบของเก่า

**ความเสี่ยงหลัก:** งานแอนิเมชัน (ทุกชุดอาวุธต้องมีท่าร่ายเวท ~21 คลิปใหม่), ต้นไม้ใหญ่ใช้ยากบนมือถือ, คอมโบแรงเกินเมื่ออะไรก็ผสมได้, AI สับสนกับบิลด์ลูกผสม และการมีสองระบบคู่กันช่วงเปลี่ยนผ่าน

**เรื่องที่ต้องให้ Boss ตัดสิน** อยู่ข้อ 10 ทุกข้อมีคำแนะนำไว้แล้ว

---

## 1. Identity model: there is no class

Boss clarification 2026-11-30: "There is practically no definition of 'class' at all; a character just holds that weapon,
and becomes something completely different through the skill tree." The design therefore has **no class concept anywhere**:
no class pools, class start nodes, class labels, class-based Disciplines or class-keyed data. Where this document says
"kit" it means only "the family of the weapon the hero is holding right now".

### 1.1 What a card is now (a hero card)
```
HERO CARD = BODY + RACE         + HELD WEAPON (kit)          + BUILD                               + GEAR
            look, level, XP,      family of the equipped       4 skills (shared pool)                stats, refine,
            race ultimate,        weapon item; decides ONLY:   runes in skill sockets                sets, procs
            Birthright            - animations + basic moves   round-tree allocation (own points)    (fashion overlays)
                                  - which weapon-requiring     1 Discipline (+1 minor at L30)
                                    skills are usable          pilot chips (Auto/Save/Spam)
```
- **No field on the card says what it "is".** The optional player-facing title is the auto-derived, purely cosmetic
  **build name** (§1.5).
- **Today's 4 class files become 4 weapon-kit files.** `data/classes/<id>.json` becomes `data/kits/<kit>.json`: weapon
  style, clip set, basic moves, reach, default pilot line. Nothing in a kit unlocks or locks a skill, a tree node, a
  Discipline or a rune (except the two weapon-delivery runes in §5, which need the weapon to swing or shoot).
- **Kit = the equipped weapon's family.** Equip a longbow item and the card is on the Longbow kit. Swapping is free in camp
  (it is just equipping). The card keeps its level, tree, runes and Discipline. Skills whose kit requirement is no longer
  met are shown greyed "needs Melee weapon" and are skipped by the pilot; they are not removed.
- **Deck:** hero cards are no longer one-per-weapon. The deck keeps 4 hero slots at launch (today's count), each holding
  whatever weapon the player gives it; two heroes may hold the same weapon, and a squad may field two greatswords. More
  slots are a content/economy decision, not a system change.

### 1.2 The four kits
| Kit | Weapon items | Basic attacks (animation fact) | Satisfies `requires` | Default pilot line (overridable) |
|---|---|---|---|---|
| **Blade & Shield** | blade + offhand shield | light chain, shield bash heavy; can block (guard is a physical act of holding a shield) | `melee`, `shield`, `weapon` | front |
| **Greatblade** | greatsword | wide slow swings in an arc | `melee`, `two_hand`, `weapon` | front |
| **Longbow** | longbow | arrows (real projectiles) | `bow`, `weapon` | back |
| **Focus** | staff / orb | spell bolts (basics carry `spell` + `projectile`) | `weapon` | back |

**Kits carry no power.** Today's per-class signatures (Bulwark taunt pulse, Cleave, Hunter's Mark), solo multipliers,
gauge multipliers and the magic "ATK -25%" are removed from the weapon and re-homed as tree notables (Shieldwall, Cleave
and Hunter's Mark clusters, §3.4) that any hero can take with any weapon. v1's "+2 Ink on Focus" is also dropped: Ink
comes from the tree. The basic attacks' different shapes are balanced by power-costing them like skills (§8.2).

### 1.3 Skills on any card: requirement tags, not class locks
Each skill has one `requires` value. It describes what the body must physically hold, never who the card is.

| `requires` | Satisfied by | Typical skills |
|---|---|---|
| `none` | every kit | all spells, warcries, movement, traps, support |
| `melee` | Blade & Shield, Greatblade | weapon strikes, leap slams, dash strikes |
| `shield` | Blade & Shield (or Iron Vow Discipline) | Shield Rush, Iron Guard, Shield Toss |
| `two_hand` | Greatblade | Reaping Arc, Ground Splitter |
| `bow` | Longbow | shots, volleys, arrow rain |
| `weapon` (adaptive) | every kit; the delivery comes from the kit | Focused Strike, Flurry |

**Adaptive skills** resolve their delivery tags at load per kit: Focused Strike is a melee arc on a blade, an arrow on a
bow, a bolt on a Focus. Runes and tree nodes see the resolved tags, so a Fork rune appears for Focused Strike only on bow
and Focus cards.

### 1.4 Visual identity and animation when any card can use any skill
Every skill declares a **verb** (what the body does). The client picks the clip by `(kit, verb)`; the logic reads timing
windows from the same table (today's `motion` clip-window system, unchanged).

| Verb | Used by | Blade & Shield | Greatblade | Longbow | Focus |
|---|---|---|---|---|---|
| `strike_*` (kit-specific) | melee/bow attacks | exists | exists | exists | - |
| `cast_aim` (forward projectile spell) | Frost Lance, Arcane Orb, Chain Spark | new: blade points forward | new: blade tip | new: draws glowing arrow-less string | exists |
| `cast_ground` (target a point) | Starfall, Ember Field, Hailstorm | new | new: blade planted | new | exists |
| `cast_self` (nova/buff) | Repulse Nova, Ink Ward, Ink Blades | new: shield raised | new: blade raised | new | exists |
| `cast_ally` | Warding Veil, Mending Ink | new | new | new | exists |
| `shout` | warcries | new | new | new | new |
| `throw` | traps, Sumi Bomb, nets | new | new | new | new |
| `leap` | Intercept, Crater Leap, Thunder Leap | exists | exists | new | new |
| `dash` | Ink Step, Flash Step, Viper Lunge | exists | new | exists (backflip) | new |

- About **15 clips exist** and about **21 are new** (animator estimate needed). This is the main art cost of classless
  play and is flagged as a top risk. Mitigation: one generic upper-body cast layer per kit blended over the kit idle, so
  a "cast" clip is a short upper-body motion, not a full-body animation.
- **VFX spawn points:** each kit exposes `cast_origin` (blade tip, bow string, focus orb, free hand). A Frost Lance cast by
  a Greatblade card leaves the blade tip; that is what makes a spell-sword *look* like one.
- **Kit-own strike clips** are only needed by skills that already require that kit, so they never multiply.

### 1.5 Build names (auto-derived, cosmetic, optional)
Shown on the card face, squad pick and after-fight screen only if the player keeps the setting on (default on, one toggle
in settings). It is a nickname for the current build, not a class: the pilot and the rules never read it, it changes the
moment the tree changes, and the player can rename it or hide it.

**Label = [Adjective] + [Noun]**, recomputed when the build is saved. Deterministic, data-driven (`data/build/labels.json`).

1. **Axis shares.** Count allocated tree points per axis. A point in a rim hybrid or bridge counts half to each of its two
   axes; centre points count to none.
2. **Noun.** If the top axis has ≥ 55% of axis points, use its pure noun; otherwise the top-two pair noun.

| Pure | Noun | | Pair | Noun |
|---|---|---|---|---|
| Might | Vanguard | | Might + Arcana | Spellblade |
| Grace | Hunter | | Might + Grace | Skirmisher |
| Arcana | Mage | | Might + Spirit | Bastion |
| Spirit | Keeper | | Arcana + Spirit | Oracle |
| | | | Arcana + Grace | Spellshot |
| | | | Grace + Spirit | Wayfarer |

3. **Kit and delivery overrides** (first match): kit Longbow and noun in {Hunter, Spellshot, Skirmisher} → **Archer**;
   2+ equipped `trap` skills → **Trapper**; 3+ `support`/`heal` skills → **Keeper** (keeps the adjective).
4. **Adjective** (first match):
   a. a keystone with a title word (data field), e.g. Glass Scroll "Glass", Blood Ink "Blood", Rooted Mountain "Iron";
   b. dominant element: ≥ 50% of damaging skills end up mainly one element after runes/keystones → Ember / Frost / Storm /
      Blight;
   c. 2+ ailment runes → Withering; 2+ `heal` skills → Mending; 2+ triggered skills → Sparking;
   d. otherwise no adjective.
5. **Discipline** is shown as a small second line (e.g. "Storm Spellblade · Inkblade").

Examples: Greatblade + Might/Arcana tree + storm runes → "Storm Spellblade". Longbow + Grace/Arcana + Frost Ink → "Frost
Archer"; with 2 traps → "Frost Trapper". Blade & Shield + Might/Spirit + 2 heals → "Mending Bastion". The same
greatsword holder can read "Frost Bastion", "Ember Spellblade" or "Withering Skirmisher" depending only on its tree (§3.9).

### 1.6 What still says "class" today, and what it becomes
Inventory from a grep of the current branch (`logic/` 30 files / ~345 hits, `client/` 40 files / ~480 hits, `data/` 17
files). Everything below is renamed or removed in the switch-over phase (§9.2), not before; the old code stays frozen
until each journey switches. Save migration maps each old class card to a hero card holding that class's weapon.

| Today | Where | Becomes |
|---|---|---|
| "Class cards", one per class, squad "no class twice" | `logic/card_deck.gd` (`classes()`, `class_data()`, `CLASS_FOLDER`, deck `cards: {class_id: card}`), `client/card_deck_screen.gd`, `card_frame.gd`, `card_tokens.gd`, `docs/ui/class_card_ui_handoff.md` | **Hero cards** keyed by a hero id; deck holds N heroes; two heroes may hold the same weapon |
| Class files | `data/classes/{sword_shield,greatsword,longbow,magic}.json` (weapon, clips, pilot, signature, solo, gauge mults, tree) | **Weapon-kit files** `data/kits/*.json` (weapon, clips, basics, reach, default line). Signature/solo/gauge mults/tree removed |
| Class skills, class pools | `data/class_skills/class_skills.json` (`classes` map), `logic/class_skills/*`, `client/skills/class_skill_vfx.gd`, `class_skill_motion.gd`, VFX key `class_skill/<id>` | **Shared skill pool** `data/skills/skills.json` with `requires`; `logic/build/` delivery; VFX key `skill/<id>` (old keys aliased during switch) |
| Class branch of the tree, class reset gold, combo capstone per class | `logic/skill_tree*.gd`, `data/skill_tree/rules.json`, `client/skill_tree_tab.gd` | **Round tree** per hero, free respec; all old points refunded |
| Race passive/ultimate per class, `default_class` | `data/races/*.json` `classes.<class>`, `logic/race_*.gd` | Race ultimate **per held weapon** (same 16 cells keyed by kit); race passives retired (Birthright) |
| Item `class` field, `weapon_families`, `card_can_wear`, class armour | `data/items/catalog.json` (`"class"` on ~40 items), `rules.json`, `sets.json`, `logic/profile.gd`, `item_rules*.gd`, `tier_up.gd` | Weapons: `class` → `kit` (weapon family). Armour: no class lock; armour weight only (heavy/light/cloth) |
| Outfit "follows class" (Boss 2026-11-17), class armour "ชุดประจำคลาส" | `card_deck.gd` `OUTFITS`, `client/hub_tailor_panel.gd`, `studio05_character_model.gd` | Default outfit follows the **held weapon's kit** (needs Boss to restate, D9) |
| Class in tutorial, unlocks, quests, companions, race drops | `data/tutorial/*.json`, `logic/unlocks.gd`, `zone_quests.gd`, `data/companions/roster.json`, `data/loot/race_drops.json` | Reworded to weapon/hero; drops by weapon family |
| Class pilot profile | `data/classes/*.json` `pilot`, `logic/auto_pilot.gd` | Build-derived engage range + Front/Back toggle (§7) |
| Wire/net class ids | `logic/net/skill_net.gd`, `net_wire.gd` | Skill ids from the shared pool, kit id for clips (skill_net v2) |
| UI text "คลาส" / "Class" | `client/*` labels, `data/skill_tree/texts.json`, tutorial | "ฮีโร่" / "อาวุธ" / "บิลด์"; the word "class" is not shown anywhere |

---

## 2. Skills: one shared pool

### 2.1 Rules
- **One pool, 48 skills in v1, open to every card.** 4 active slots per card (wire unchanged), no duplicates on a card.
- Categories (pilot roles) unchanged: damage, control, setup, defend, support, move. Tags as v1 §3.3 (31 tags) plus the
  `requires` field (§1.3), which is **not** a tag and never gates runes.
- `attack` vs `spell` matters only through the tree and runes (attack nodes, spell nodes, Heavy Hand needs `attack`).
  All damage still scales from ATK, so no build has a dead stat.

### 2.2 Acquisition: account-wide Skill Library
- A skill, once learned, is known by **every card** on the account. No per-card unlocks, no skill levels (card level and
  the tree scale power).
- **Start: 16 known** (today's 16 skills).
- **+6** at account milestones: the first time any card reaches level 3/6/9/12/15/18, one fixed shared skill.
- **+26 from Tomes.** A boss first-kill or a journey milestone gives a Tome: choose 1 of 3 unknown skills. Offers are
  seeded per account (deterministic) and built as: 1 matching your most-used tags, 1 from your least-used axis, 1 random.
  Tomes after the library is complete become blank runes.
- **Try before learning:** any unknown skill can be equipped in the practice yard only. This lets players plan and lets
  the Boss test everything from day 1.

### 2.3 v1 skill list (48)
Shape and numbers as v1 for skills 1-31; `requires` is new. Verb drives the clip (§1.4).

| # | Skill (id) | Requires | Tags | Behaviour (placeholder) | Verb |
|---|---|---|---|---|---|
| 1 | Shield Rush `shield_rush` | shield | melee dash attack physical control single | dash 6 m, 110%, stun 0.8 s | kit |
| 2 | Iron Guard `iron_guard` | shield | self buff duration counter | 3 s stance, taken x0.5, 2 counters 200% | kit |
| 3 | Intercept `intercept` | none | ally leap taunt duration | leap to ally 8 m, taunt, 40% link | leap |
| 4 | Breaker Slam `breaker_slam` | melee | melee area nova attack physical heavy | 130% r3, weaken | kit |
| 5 | Shield Toss `shield_toss` | shield | projectile attack physical | 10 m, 160%, chain 2, returns | kit |
| 6 | Rampart `rampart` | none | ground zone buff duration warcry | banner r4 5 s, allies -20% taken, enemies slowed | shout |
| 7 | Reaping Arc `reaping_arc` | two_hand | melee area attack physical heavy | 550% 240° arc r3 | kit |
| 8 | Crater Leap `crater_leap` | melee | leap area attack physical control heavy | leap 7 m, 350% r2.5, stun | leap |
| 9 | Hook Sweep `hook_sweep` | melee | melee area nova attack physical control | pull 2 m in r5, 300% r2.5 | kit |
| 10 | Battle Trance `battle_trance` | none | self buff duration | 6 s: every 2nd basic is a heavy, armored | shout |
| 11 | Ground Splitter `ground_splitter` | two_hand | melee projectile line area attack physical heavy | fissure 8 m, 400% | kit |
| 12 | Iron Cyclone `iron_cyclone` | melee | melee area nova attack physical duration | spin 1.5 s, 5 x120% r2.5 | kit |
| 13 | Heartseeker `heartseeker_shot` | bow | hitscan attack physical single | 950% at 12 m, +25 crit | kit |
| 14 | Pinning Shot `pinning_shot` | bow | hitscan attack physical control single | 275%, snare 1.5 s | kit |
| 15 | Rapid Fire `rapid_fire` | bow | projectile attack physical | 4 x155% | kit |
| 16 | Vault Shot `vault_shot` | bow | projectile movement attack physical | backflip 4 m, 225% | kit |
| 17 | Arrow Rain `arrow_rain` | bow | ground area attack physical duration | r2.5, 6 x90% | kit |
| 18 | Scatter Shot `scatter_shot` | bow | projectile attack physical | 5 arrows 50° cone, 140% each | kit |
| 19 | Arcane Orb `arcane_orb` | none | projectile area spell storm | orb, bursts 1800% r2 | cast_aim |
| 20 | Repulse Nova `repulse_nova` | none | nova area spell frost control | 550% r3, knockback | cast_self |
| 21 | Starfall `starfall` | none | ground area spell fire control | 0.8 s telegraph, 1250% r2.5 | cast_ground |
| 22 | Warding Veil `warding_veil` | none | ally buff duration spell | ally taken x0.7 5 s + haste | cast_ally |
| 23 | Frost Lance `frost_lance` | none | projectile spell frost | 12 m, 700%, pierce 1 | cast_aim |
| 24 | Chain Spark `chain_spark` | none | hitscan spell storm | 450%, chain 3 | cast_aim |
| 25 | Ember Field `ember_field` | none | ground zone area spell fire duration | r3 pool 4 s, 120%/0.5 s | cast_ground |
| 26 | Rally Cry `rally_cry` | none | warcry nova buff ally duration | allies in 6 m +20% damage 5 s | shout |
| 27 | Ink Step `ink_step` | none | movement dash | blink 4 m, decoy taunts | dash |
| 28 | Snare Glyph `snare_glyph` | none | trap ground area spell control physical | r2 glyph, snare + 200% | throw |
| 29 | Ink Ward `ink_ward` | none | self shield buff duration | shield 15% max HP 4 s | cast_self |
| 30 | Sumi Bomb `sumi_bomb` | none | projectile area spell blight ailment | lob 8 m, 250% r2 + poison | throw |
| 31 | Mending Ink `mending_ink` | none | ally heal buff duration spell | most-hurt ally heals 20% over 3 s | cast_ally |
| 32 | **Searing Edge** `searing_edge` | melee | melee area attack fire | 260% arc r2.5; next 3 basics +40% as fire | kit |
| 33 | **Thunder Leap** `thunder_leap` | melee | leap area attack storm | leap 6 m, 280% r2, shock | leap |
| 34 | **Glacial Sweep** `glacial_sweep` | melee | melee area attack frost zone duration | 200% arc, frost line 3 s chills | kit |
| 35 | **Viper Lunge** `viper_lunge` | melee | melee dash attack physical single ailment | dash 5 m, 180%, bleed | dash |
| 36 | **Ink Blades** `ink_blades` | none | spell self nova area physical duration | 3 orbiting blades r2 for 4 s, 60% per touch | cast_self |
| 37 | **Storm Brand** `storm_brand` | none | spell single storm duration | brand: 120% every 0.5 s for 3 s, jumps on death | cast_aim |
| 38 | **Flash Step** `flash_step` | melee | movement dash melee attack | blink to enemy ≤ 8 m, 200% strike | dash |
| 39 | **Frost Shot** `frost_shot` | bow | projectile attack frost area | 220%, chill patch r2 2 s | kit |
| 40 | **Frost Trap** `frost_trap` | none | trap ground area spell frost control | arms 0.5 s, r2.5 260%, counts as 2 chills | throw |
| 41 | **Caltrops** `caltrops` | none | trap ground zone attack physical ailment duration | r2 for 4 s, bleed | throw |
| 42 | **Hunter's Net** `hunters_net` | none | projectile control single | 8 m, snare 1.5 s, 80% | throw |
| 43 | **Focused Strike** `focused_strike` | weapon | attack + kit delivery | kit heavy, 320%, +15 crit | kit |
| 44 | **Flurry** `flurry` | weapon | attack + kit delivery | 3 fast basics x90% | kit |
| 45 | **Challenge Roar** `challenge_roar` | none | warcry nova taunt control | taunt r5 3 s, self -15% taken | shout |
| 46 | **Sanctuary** `sanctuary` | none | spell ground zone heal ally duration | r3 5 s, allies 3%/s heal, enemies slowed | cast_ground |
| 47 | **Dawn Nova** `dawn_nova` | none | spell nova area heal ally fire | allies in r4 heal 8%, enemies 300% fire | cast_self |
| 48 | **Hailstorm** `hailstorm` | none | spell ground area frost duration | r3 at ≤ 9 m, 8 x110% over 2 s | cast_ground |

Counts by `requires`: none 25, melee 9, bow 7, shield 3, two_hand 2, weapon 2.
A hero holding a Focus can use 27 skills, a longbow 34, a greatsword 38, blade and shield 39. The gap is a physical fact
(you cannot shoot a bow without one), not a power layer: the Focus holder's basics are spells, so spell nodes scale its
auto-attacks, while weapon holders get weapon arts. A hero can always swap weapons in camp.

### 2.4 Spell-sword is a full build, not a half-measure
A spell-sword gets everything a pure caster gets (all 25 `none` skills, every spell node, every element rune) plus melee
arts. On top of that, four layers make the hybrid *better than the sum*, each from a different system:
- **Skills:** melee-element arts (Searing Edge, Thunder Leap, Glacial Sweep), close spells (Ink Blades, Storm Brand),
  Flash Step to stay in reach.
- **Rune:** **Edge Cast** (Shape, §5) delivers any projectile/hitscan spell through a weapon swing at 2.5 m.
- **Tree:** the Might-Arcana rim region "Runed Steel" (Spellstrike and Elemental Weapon clusters, keystone Edge Conduit).
- **Discipline:** **Inkblade** makes spells count as attacks too and attacks feed spell cooldowns.
Full path in §3.8.

---

## 3. The round tree (power axes)

### 3.1 Axes (recommend 4)
| Axis | Power it holds | Typical tags scaled |
|---|---|---|
| **Might** | HP, DEF, heavy hits, area melee, stun, physical, block/guard, low-HP fury | melee heavy area physical control |
| **Grace** | speed, crit, projectiles, single target, dodge, bleed/poison, movement | projectile hitscan single attack ailment movement |
| **Arcana** | elements, spells, conversion, Ink, rune sockets, triggers, area spells | spell fire frost storm blight area trap |
| **Spirit** | heal, shield, buff, warcry, taunt/protect, ultimate gauge, squad effects | ally heal shield buff warcry taunt duration |

**Ring order: Might (N), Arcana (E), Spirit (S), Grace (W).** This puts Might-Arcana (spell-sword) on the rim, as the Boss
asked for it first. The two opposite pairs, Might-Spirit and Arcana-Grace, get **bridges** that cross the centre as an X,
so all **6 pairs** have their own hybrid region.

3-axis alternative (Might/Grace/Arcana, Spirit spread thin): every pair is adjacent and the tree is simpler, but support
and tank-healer builds lose a home. Not recommended (decision D2).

### 3.2 Size and node types (542 nodes)
| Type | Count | What it gives | Power budget (§8.2) |
|---|---|---|---|
| Start | 8 | a position, nothing else; player picks | 0 PP |
| Small | 402 | one stat: +8% tagged damage, +4% HP, +3 crit, +6% ailment damage, +5% resist, +5% cooldown recovery... | 1 PP |
| Notable | 96 in 35 clusters | themed bundle or conditional "more"; a cluster defines a sub-archetype | 3-4 PP |
| Keystone | 24 | rule change with price | net 0 to +2 PP |
| Seal socket | 12 | holds a Seal (§3.7) | 0 PP + Seal |

### 3.3 Regions and layout
| Region | Nodes | Small | Notable (clusters) | Keystones | Sockets | Start |
|---|---|---|---|---|---|---|
| 4 axis regions (each) | 80 | 60 | 14 (5) | 3 | 2 | 1 |
| 4 rim hybrids (each) | 34 | 26 | 5 (2) | 2 | 0 | 1 |
| 2 bridges (each) | 30 | 22 | 6 (2) | 1 | 1 | 0 |
| Centre "Still Pool" | 26 | 14 | 8 (3) | 2 | 2 | 0 |
| **Total** | **542** | **402** | **96 (35)** | **24** | **12** | **8** |

Rings, from outside in: **outer ring** (starts, keystones of axis regions at the far rim), **middle ring** (axis cores and
rim hybrids with their notable clusters), **inner ring** (the two bridges as an X), **centre** (Still Pool hub where the
bridges cross). Distances: start to centre ~9 nodes; axis start to an adjacent rim hybrid ~5; start to opposite axis ~18.

```
                                    MIGHT (N)  [S1]
                      heavy_brush · rooted_mountain · blood_ink
          GRACE-MIGHT      .-''  Cleave  Shieldwall  Sunder  ''-.      MIGHT-ARCANA
            "Hunt" [S8]   /     Bloodlust   Giant's Grip         \   [S2] "Runed Steel"
    momentum · last_light/   Duel  Momentum      |     Spellstrike \  edge_conduit · restless_hand
                        /                   BASTION BRIDGE  Elemental\
                       |                    (Might-Spirit)    Weapon  |
                       |                   heart_of_the_wall          |
  GRACE (W) [S7] ------|-- PRISM BRIDGE ----+  STILL POOL  +---- PRISM |------ [S3] ARCANA (E)
 long_draw · stillness |   (Arcana-Grace)   | single_stroke|   BRIDGE  |  one_color · bound_echoes
 unwavering_brush      |   hoarfrost_ground | lone_lantern |           |  glass_scroll
 Hunter's Mark  Volley |   Snarecraft  Elemental Arrows                |  Ember Frost Storm Blight
 Precision Evasion     |                    |                          |  Rune Lore
 Venom & Bleed          \             BASTION BRIDGE                  /
                         \   Skirmish    (Holy Shield, Iron Vigil)  Zones /
          SPIRIT-GRACE    \  Windwalk                          Hexes /   ARCANA-SPIRIT
          "Wayfarer" [S6]  '-.                               .-'   [S4] "Slow Ink"
          many_hands · quicksilver   Mending  Ward  Banner          patient_brush · withering_line
                                     Rally   Protector
                                  SPIRIT (S)  [S5]
                         open_hand · open_gate · martyrs_thread
```
(The Bastion Bridge runs N-S through the centre, the Prism Bridge W-E; drawn split around the Still Pool.)

### 3.4 Region by region
| Region | Theme | Clusters (sub-archetypes) | Keystones |
|---|---|---|---|
| **Might** | tank and bruiser | Cleave (heavy hits hit more enemies, +% per extra target; old GS signature), Shieldwall (block, counters, taunt pulse; old S&S signature), Sunder (armour break, stagger), Bloodlust (low-HP fury, leech), Giant's Grip (HP, DEF, stun resist) | Heavy Brush, Rooted Mountain, Blood Ink |
| **Grace** | precise and fast | Hunter's Mark (first hit marks; old LB signature), Volley (projectile count, fork/chain), Venom & Bleed (physical ailments), Evasion (dodge, i-frames), Precision (crit) | Long Draw, Stillness, Unwavering Brush |
| **Arcana** | elemental caster | Ember, Frost, Storm, Blight (one mastery cluster per element: ailment strength, penetration), Rune Lore (Ink cap, sockets, trigger Energy) | One Color, Bound Echoes, Glass Scroll |
| **Spirit** | support and protector | Mending (heal power), Ward (shields), Banner (warcries, buffs reach), Rally (ultimate gauge, race synergy), Protector (link, intercept, damage redirect) | Open Hand, Open Gate, Martyr's Thread |
| **Runed Steel** (Might-Arcana rim) | spell-sword | Spellstrike (after an attack hits, the next spell within 2 s gains 30% more; Edge Cast spells +1 radius), Elemental Weapon (attacks gain 15% of damage as the element of your last spell; melee elemental hits apply ailments +20%) | Edge Conduit, Restless Hand |
| **Slow Ink** (Arcana-Spirit rim) | duration, zones, hexes | Zones (ground effects larger/longer), Hexes (weaken/curse strength, debuff duration) | Patient Brush, Withering Line |
| **Wayfarer** (Spirit-Grace rim) | mobile support | Skirmish (haste, Relay, ally-cast Energy), Windwalk (movement skills, dodge heals) | Many Hands, Quicksilver |
| **Hunt** (Grace-Might rim) | melee duelist | Duel (single-target melee, execute), Momentum (dash/leap damage, distance moved) | Momentum, Last Light |
| **Bastion Bridge** (Might-Spirit) | tank-healer | Holy Shield (blocks heal the most-hurt ally, shields on block), Iron Vigil (max HP raises heal/shield power) | Heart of the Wall |
| **Prism Bridge** (Arcana-Grace) | elemental archer, trapper | Snarecraft (trap arm time, trap count, trap damage), Elemental Arrows (projectile attacks gain element %, chill/shock from arrows) | Hoarfrost Ground |
| **Still Pool** (centre) | universal | Ink Reservoir (+Ink), Energy Well (trigger Energy), Basics (4 notables scaling basic attacks by delivery tag: melee arc, projectile, spell bolt, block; any hero can take any, "0 skills" shows when it does nothing for the held weapon) | Single Stroke, Lone Lantern |

### 3.5 Keystones (24)
14 from v1 (same rules) plus 10 new. Every keystone has a sim-measured gain and price (§8).

| id | Name | Region | Gain | Price |
|---|---|---|---|---|
| `heavy_brush` | Heavy Brush | Might | skills 80% more damage, area +30% | cooldowns 50% longer |
| `rooted_mountain` | Rooted Mountain | Might | immune to stun/knockback, 30% less hit damage taken | never dodges; pilot only guards |
| `blood_ink` | Blood Ink | Might | no stamina cost, cooldowns 25% faster | each cast costs 6% max HP |
| `long_draw` | Long Draw (new) | Grace | projectiles +50% speed and range; +2% damage per metre travelled (cap 40%) | projectiles cannot fork or chain |
| `stillness` | Stillness | Grace | 50% more damage after 1.5 s standing still | move speed 30% less |
| `unwavering_brush` | Unwavering Brush | Grace | +1% more damage per 1% crit chance (cap 60%) | cannot crit |
| `one_color` | One Color | Arcana | 50% of damage converts to a chosen element; its ailment 30% stronger | other elements 50% less |
| `bound_echoes` | Bound Echoes | Arcana | trigger Energy gain doubled | triggered skills a further 40% less |
| `glass_scroll` | Glass Scroll | Arcana | +1 rune socket on every skill (max 4) | 25% less max HP |
| `open_hand` | Open Hand | Spirit | heals, shields, buffs on allies 60% stronger | your damage 40% less |
| `open_gate` | Open Gate (new) | Spirit | ultimate gauge fills 50% faster | your race Birthright is disabled |
| `martyrs_thread` | Martyr's Thread | Spirit | +40% max HP; 25% of damage to allies within 6 m redirected to you | cannot be healed by ally skills |
| `edge_conduit` | Edge Conduit (new) | Runed Steel | spells cast within 3 m of their target gain 40% more and count as `melee` | spells cast farther deal 30% less |
| `restless_hand` | Restless Hand | Runed Steel | cooldowns 40% shorter | skills 30% less damage |
| `patient_brush` | Patient Brush (new) | Slow Ink | durations (zones, buffs, ailments, brands) 60% longer | cooldowns 30% longer |
| `withering_line` | Withering Line | Slow Ink | ailments last 100% longer, deal 50% more | hits deal 30% less |
| `many_hands` | Many Hands (new) | Wayfarer | Relay and ally-cast effects (incl. Energy) doubled | your own skill damage 25% less |
| `quicksilver` | Quicksilver (new) | Wayfarer | each dodge refreshes your shortest cooldown (ICD 3 s) | 15% less max HP, cannot guard |
| `momentum` | Momentum (new) | Hunt | +5% damage per metre moved in the last 2 s (cap 40%) | 15% less damage after 1 s still |
| `last_light` | Last Light | Hunt | 60% more damage below 40% HP | 20% less max HP, 50% less healing received |
| `heart_of_the_wall` | Heart of the Wall (new) | Bastion Bridge | heals and shields scale from max HP instead of ATK | your ATK-based damage 30% less |
| `hoarfrost_ground` | Hoarfrost Ground (new) | Prism Bridge | zones and traps chill; frozen enemies shatter on death for 10% of their max HP in r2 | non-zone, non-trap skills 20% less |
| `single_stroke` | Single Stroke (new) | Still Pool | max 3 equipped skills; each +1 rune socket and 30% more damage | one fewer skill |
| `lone_lantern` | Lone Lantern | Still Pool | 40% more damage and +30% HP with no ally within 8 m | ally buffs/shields/heals do not affect you |

### 3.6 Points, cap, respec, phone use
- **Level cap 25 → 40** (raise in steps with new zones: 30 now, 40 later; the tree is sized for 40).
- **Points:** 1 per level 2-40 (39) + 1 extra at every 5th level (8) + **16 Insight points** from account achievements
  (boss first kills, journey completions), which apply to every card so a new card is not behind. **63 at cap** (~12% of
  the tree: about 12-15 notables and 2-3 keystones with travel). At today's cap 25: 24 + 5 + Insight earned so far.
- **Respec free in camp**, as v1 (draft edited freely, saved whole, server re-validates). Discipline swap also free.
- **Phone UI** (with UX/UI designer):
  - **3 zoom levels.** Region map: 11 region bubbles with points spent and keystones owned. Cluster view: cluster cards
    with notable names and "affects N of your skills". Node view: ≥ 44 px targets, ~25 nodes on screen.
  - **Auto-path:** tap any node, see the cheapest route from your allocated nodes or any start, with point cost; confirm.
  - **Search and filter:** by tag ("frost", "trap"), by "affects my skills", by node type. Matches glow at every zoom.
  - **Guides:** each archetype label ships a suggested path (data) that fills the draft; the player edits from there.
  - **Draft compare:** the practice yard runs the draft vs the saved build side by side (v1 §10).

### 3.7 Seal sockets (12): worth it, but Phase 3
A Seal is a drop that goes into a socket node and affects allocated nodes within a radius (3 nodes). Three kinds only:
- **Stat Seal:** +X to one stat (simple, common).
- **Echo Seal:** allocated small nodes in radius are 50% stronger.
- **Crossing Seal:** allocated small nodes in radius also count as the other axis for adjacency, letting a path jump one
  node into a neighbour region (makes positions matter, enables odd hybrids).
Recommendation: lay out the 12 sockets in v1 (they are cheap data), ship Seals in Phase 3 (decision D8).

### 3.8 Example paths (63 points at cap)
**A. Storm Spellblade** (Greatblade, Inkblade). Skills: Searing Edge, Thunder Leap, Frost Lance (Edge Cast + Storm Ink +
Static), Ink Blades. Start **S2 Runed Steel** → Spellstrike + Elemental Weapon clusters (~16) → keystone **Edge Conduit**
(+3) → Might: Cleave cluster (~10) → Arcana: Storm cluster (~10) → Still Pool: Ink Reservoir (~8) → Might: Giant's Grip
partial for HP (~10) → Rune Lore one notable (~6). Second keystone option: Restless Hand. Plays: leaps in, cleaves with
burning arcs, swings out violet lances that pierce lines at blade range.

**B. Frost Archer / Trapper** (Longbow, Snarewright). Skills: Frost Shot, Scatter Shot (Frost Ink + Fork), Frost Trap
(Lingering Ink), Hailstorm or Caltrops. Start **S7 Grace** → Volley + Precision (~18) → **Prism Bridge**: Elemental
Arrows + Snarecraft (~14) → keystone **Hoarfrost Ground** (+2) → Arcana: Frost cluster (~10) → keystone **One Color
(frost)** (+5) → Still Pool Energy Well partial (~8) + travel. Label: "Frost Archer" (or "Frost Trapper" with 2 traps).
Plays: stays back, fans frost arrows, traps freeze anything that reaches it, frozen packs shatter.

**C. Mending Bastion** (Blade & Shield, Iron Vow or Lantern Vow). Skills: Iron Guard, Challenge Roar, Sanctuary, Dawn
Nova. Start **S1 Might** → Shieldwall + Giant's Grip (~18) → **Bastion Bridge**: Holy Shield + Iron Vigil (~14) →
keystone **Heart of the Wall** (+2) → Spirit: Mending + Ward (~18) → keystone **Martyr's Thread** or **Rooted Mountain**
(+4) → travel. Plays: front line taunting the pack, blocks pulse heals onto the squad, heals scale from its big HP.

### 3.9 One greatsword, three heroes (tree decides, weapon does not)
The same hero, same race, same greatsword item, same gear. Only skills, runes, tree and Discipline differ.

| Build name (auto) | Skills | Key runes | Tree path (start → regions → keystones) | Discipline | In a fight |
|---|---|---|---|---|---|
| **Frost Bastion** (tank) | Glacial Sweep, Challenge Roar, Ink Ward, Hailstorm | Sweep: Frostbite + Provoke + Wide Stroke; Hailstorm: Narrow Stroke | S1 Might (Giant's Grip, Sunder) → Bastion Bridge (Iron Vigil) → Arcana Frost cluster → **Rooted Mountain**, **One Color (frost)** | Iron Vow (spectral shield, can block with a greatsword) | stands in the pack, frost lines slow everything near it, chilled enemies hit softly, taunts constantly |
| **Ember Spellblade** (spell-sword DPS) | Searing Edge, Thunder Leap (Ember Ink), Starfall, Ink Blades | Searing Edge: Kindle + Wide Stroke; Starfall: Opening Stroke + Kindle; Ink Blades: Ember Ink | S2 Runed Steel (Spellstrike, Elemental Weapon) → Arcana Ember cluster → Might Cleave → **Edge Conduit**, **Heavy Brush** | Inkblade | burning arcs and leaps, Starfall on the pack it is already standing in, orbiting fire blades |
| **Withering Skirmisher** (blight berserker) | Viper Lunge (Blight Ink), Iron Cyclone (Venom), Sumi Bomb, Flash Step | Cyclone: Venom + Lingering Ink; Lunge: Open Wound + Blight Ink | S8 Hunt (Momentum, Duel) → Grace Venom & Bleed → Might Bloodlust → **Last Light**, **Withering Line** | Wither Script | darts between targets, green pools, poison stacks spread when packs die, gets stronger as it bleeds |

None of these needs a new weapon, a class, or a special unlock beyond the shared skill library.

---

## 4. Disciplines (optional rule-breaking layer, not a class) and race

A Discipline is not tied to any weapon or start point and never gates skills or nodes; it is a build choice like a
keystone, just bigger. Any hero holding any weapon can take any Discipline.

### 4.1 Rules
- A **Discipline** is a small 7-node tree (1 entry node + 6 nodes in 2 branches). Any card can take any Discipline.
- **Slots:** 1 Discipline per card, chosen at card level 12. At card level 30, a card may also take the **entry node** of a
  second Discipline (a "minor oath"). Free swap in camp.
- **Unlock (account-wide, once):** each Discipline opens when the account clears its **Trial** (a short themed challenge
  journey, e.g. "kill 3 elites with spells within 3 m" for Inkblade). This is the "build milestone" and gives content.
- **Points:** 2 Discipline points per Trial tier cleared (3 tiers) = 6 points, used inside the Discipline tree. Separate
  from tree points so a Discipline never competes with the tree.
- Each Discipline **breaks 1-2 rules**; the entry node holds the main rule break; branches choose between two flavours.

### 4.2 v1 Disciplines (10, + 2 reserved)
| Discipline | Fantasy | Rule break (entry node) | Branch examples | Price |
|---|---|---|---|---|
| **Inkblade** | spell-sword | your spells also count as `attack` (attack nodes and attack runes apply) and your attack hits cut spell cooldowns by 0.3 s | A: Edge Cast costs 0 Ink; B: every 4th melee hit casts your lowest-cooldown spell (triggered rules) | spell cooldowns +15% |
| **Iron Vow** | shield tank | `shield` skills ignore the kit requirement (a spectral shield appears); block works on any kit | A: blocks taunt; B: shield skills +1 rune socket | 15% less damage |
| **Far Brush** | sniper | +2% damage per metre to target beyond 5 m (cap 30%); Volley/Fork/Chain lose their per-hit penalty | A: first shot each wave crits; B: pin gives +1 chain | 30% less damage within 3 m |
| **Prism Hand** | elementalist | 2 Element runes allowed per skill; every element applies its ailment at 50% | A: penetration; B: Twin Hue free | cannot deal physical damage |
| **Snarewright** | trapper | traps hold 2 charges and are pre-placed in the pin circle at wave start; triggered traps skip the -20% triggered penalty | A: trap r +30%; B: traps taunt | non-trap skills 15% less |
| **Lantern Vow** | healer | overheal becomes shield (shield cap 30% → 50%); heals can crit | A: heals cleanse; B: heals grant haste | your self-heal halved |
| **Crimson Seal** | blood fury | skills with an HP cost (Blood Ink, Blood Price) ignore 50% of cooldown, floor 1.5 s | A: leech overflow to shield; B: kills refund HP cost | ally heals capped at 50% of normal |
| **Still Hour** | tempo | Echo runes allowed on triggered skills; once per wave, the first skill to come off cooldown is ready twice | A: Twin Charge free; B: Opening Stroke everywhere | trigger Energy needed x1.3 |
| **Banner Oath** | commander | warcries reach the whole squad regardless of distance; Relay stacks up to 2 | A: ultimate charges allies' gauge 20%; B: race synergy counts you twice | own damage 20% less |
| **Wither Script** | plague | burns stack (3) and poisons stack to 15; ailments spread on death within 4 m | A: ailments ignore 25% resist; B: hexes apply ailments | hit damage 25% less |
| *Inkbinder* (Phase 4) | summoner | grants Ink Familiar summons | - | - |
| *Wind Step* (Phase 4) | dodge dancer | movement skills may hold Trigger runes; dodges cast a free basic | - | - |

### 4.3 Race layer: kept and fitted
- **Race ultimates kept** (16 cells). The key changes from (race x class) to **(race x kit)**; the data is the same cells.
  Swapping a kit swaps the ultimate cell, which fits "the kit holds the animations". The race weapon set step keeps
  targeting the ultimate cell (v1 §12).
- **Birthrights kept** (4, v1 §7): Human Versatile, Viking Blood Price, Elf Living Ink, Runeborn Glyphbound. They break
  rune rules, Disciplines break build rules, keystones break combat rules; the three never overlap by design (validator
  rejects a Discipline/keystone text that edits a Birthright field, except Open Gate which disables it).
- **Race synergy (2/3 of a race) and alliance kept.** Race passives (16 cells) retired as v1.

---

## 5. Runes: re-check for classless play

**Keep the 7 categories.** Changes:

| Change | Why |
|---|---|
| **+2 kit-bound Shape runes** → 61 total (55 standard + 6 Legend) | lets a weapon user deliver spells through the weapon; the main spell-sword and spell-archer glue |
| `edge_cast` **Edge Cast**, Shape, needs `spell` + (`projectile` or `hitscan`), card kit `melee`: the spell is released by a weapon swing at 2.5 m reach and gains `melee` (not `attack`); 25/30/35% more damage. Price: range 2.5 m. Ink 1 | spell-sword |
| `fletched_spell` **Fletched Spell**, Shape, needs `spell` + `projectile`, card kit `bow`: the spell is shot as an arrow (bow clip, arrow speed, range +30%) and gains `attack`. Price: 15% less damage, no area on travel. Ink 1 | spell-archer |
| New rune field `needs_kit` (only these 2 use it) | runes never otherwise read the kit, so "any rune on any card" stays true |
| `needs` audit with tag resolution | tags are resolved per card (adaptive skills, Edge Cast `melee`, Inkblade `attack`) **before** filtering. Crack Armour, Stagger, Provoke and Heavy Hand now appear on spells only through Edge Cast / Inkblade. Heavy Hand still needs `physical`, so it does not appear on elemental spells. |
| Socket unlock re-timed to cap 40 | 1 socket at L1, 2 at L8, 3 at L18; 4th only from Glass Scroll / Single Stroke |
| Tier unlock re-timed | Tier II at L10, Tier III at L22 |
| Ink cap formula | `4 + floor(level / 2)` → 24 at L40 (same for every weapon); up to +6 from Ink Reservoir / Rune Lore; Inkblade makes Edge Cast free |
| Legend runes | unchanged, one per squad (single-hero mode: one per hero) |
| `on_ally_cast`, `relay`, `shared_ink` | unchanged in squad modes; in single-hero mode they read own casts / own summons (§6) |

Rune-power risk introduced by classless play: one card can now stack attack runes, spell runes and elemental runes via
Inkblade's dual tag. Covered by the per-skill category rule (still one per category) and by §8 interaction search.

---

## 6. Squad modes (decision still open with the Boss)

The tree, skills, runes, Disciplines and labels are **identical in all modes**. Only budgets change, and they live in one
data file (`data/build/squad_modes.json`), so the Boss's choice is a data switch, not a redesign.

| Item | **3 equal cards** (today) | **1 main + 2 support** | **Single hero** |
|---|---|---|---|
| Tree points | 63 each | main 63; supports 38 (60%) | 63 + 12 bonus |
| Skill slots | 4 each | main 4; supports 3 | 4 + 2 on a second weapon set (wire bump to 6 slots) |
| Discipline | 1 + minor at L30 | main 1 + full second at L30; supports minor only | 2 full |
| Rune sockets max | 3 (4 with keystone) | main 3; supports 2 | 3 |
| Kits | 1 per card | 1 per card | 2 weapon sets; pilot swaps when the score of the other set's skills is higher by 25% (cooldown 4 s) |
| Ally-based runes/keystones (Relay, Shared Ink, Many Hands, Open Hand, Martyr's Thread) | as written | as written | retarget to own next skill / self; Open Hand and Martyr's Thread hidden |
| Combo states | across cards | across cards | self-set/self-consume; Exploit no longer consumes |
| Race synergy / alliance | kept | kept | off; replaced by +1 Birthright effect |
| Legend runes | 1 per squad | 1 per squad | 1 per hero |

Support cards in mode 2 keep the full tree; they just reach less of it. Single hero is the most expensive (wire bump,
weapon-swap pilot logic, art for swap) and should be decided before Phase 2.

---

## 7. AI pilot with fully free builds

**Reaffirmed:** the pilot scores each ready skill by its **final shape and tags** after runes, keystones and Discipline
(v1 §9.1 formula unchanged), plus Auto/Save/Spam chips and pin. No per-skill rules for new content.

New for classless builds:
- **Engage range is derived from the build**, not from a class: damage-weighted median reach of the equipped damaging
  skills and the kit basic. A spell-sword with Edge Cast gets ~2.5 m (front); a Frost Archer ~10 m (back). The player's
  Front/Back toggle overrides it.
- **Requirement check:** skills whose `requires` is unmet are skipped (and greyed in camp).
- **Role mix:** a card with no damaging skill falls back to kit basics; a card with no defend/move skill uses guard/dodge
  as today.
- **Single-hero weapon swap** (if chosen): one extra score comparison between the two sets.

| Risk | Mitigation |
|---|---|
| Hybrid builds with mixed ranges make the pilot walk in and out (spell at 12 m, melee basic at 2 m) | single derived engage range; skills out of range score as "needs approach" with a movement cost; Edge Cast and Edge Conduit pull spell-swords to one range |
| Contradictory builds (all support, 0 damage; Stillness + Momentum) | validator warnings in camp ("These two keystones fight each other"), not hard blocks; practice yard shows it |
| Trigger chains and Discipline rule breaks (Inkblade 4th-hit cast, Still Hour echo on triggers) loop | hard rules: triggered casts never trigger triggers; min trigger interval 1.0 s; max hits per cast 24 |
| Score blind spots for new verbs (brands, traps pre-placed, orbiting blades) | each new delivery component ships with its `predicted_targets` function and a pilot test; Phase 1 counts remaining `use_override`s (target ≤ 5 of 48) |
| Determinism with more choices | no RNG in scoring; ties by priority, distance, id (as today) |
| CPU cost on web | 4 skills x ~6 aims per card per decision tick, decisions every 6 ticks; measured in Phase 1 with tech-artist |

---

## 8. Balance strategy for a very deep tree (realistic)

The team rule stands: no routine balance sweeps. The tools below run at **phase exits, new zones and on Boss request**,
and a small set of them run as **test locks** in the normal suite.

### 8.1 Hard caps (rules, not tuning)
Damage taken reduction ≤ 75%; resist ≤ 75%; cooldown multiplier floor 0.4 and absolute floor 1.0 s; crit chance ≤ 100%;
hits per cast ≤ 24; alive projectiles per card ≤ 12; triggered casts never trigger; min trigger interval 1.0 s; heal
≤ 6% max HP/s from passives; shield ≤ 30% (50% Lantern Vow); total "more" from keystones capped at 2 keystones that
multiply the same bucket (validator).

### 8.2 Node power budget
- Every stat has a **power cost** in `data/build/power_costs.json` (e.g. +8% tagged damage = 1 PP, +5% all damage = 1 PP,
  +4% HP = 1 PP, +3 crit = 1 PP). Small node = 1 PP, notable = 3 PP (4 if conditional), keystone net 0 to +2 PP.
- **Tree lint (test):** every node's PP matches its type band; any 10-node connected walk averages ≤ 1.3 PP per point;
  each region's total PP within ±10% of its peers; every notable affects at least one of the 48 skills.

### 8.3 Simulation tooling
- **Build lab** (`tools/build_lab/`, headless): runs reference builds through gauntlets with the real logic and the pilot.
  - **Reference builds:** ~30 data files, at least one per archetype label and one per Discipline, at levels 20 and 40.
  - **Gauntlets:** dense pack, elite pack, boss dummy, mixed-resist pack, ranged pack; 3 seeds each.
  - **Metrics:** time to kill, damage taken, deaths, skill share, trigger rate, rune contribution.
- **Fast estimator:** an analytic DPS/EHP estimate from the same modifier aggregator (no fight), cheap enough to score
  thousands of builds per second. The full sim confirms only what the estimator flags.

### 8.4 Degenerate-combo search
1. **Beam search** over tree allocations (and rune sets for fixed skills) maximising estimated DPS x EHP. Top 20
   are re-checked in the full sim.
2. **Interaction matrix:** keystone x keystone, keystone x Discipline, keystone x rune, Discipline x rune
   (~24 x 24 + 24 x 10 + 24 x 61 + 10 x 61 pairs, estimator only). Flag a pair when its gain is > 1.5x the product of
   the single gains.
3. **Outlier flags:** any build > 1.6x the median reference build of the same level; any node never picked by the
   optimiser in any archetype (dead content); any keystone whose price is never felt (gain ≥ price in every gauntlet).
4. **Test locks:** one locked range per keystone and per Discipline (measured in a fixed gauntlet), plus "no reference
   build exceeds 1.6x median" at the Phase 2 baseline.

---

## 9. Delta vs v1 and phase plan

### 9.1 Delta vs v1
| Topic | v1 | v2 |
|---|---|---|
| Class | fixed per card: animation, class skill pool, tree start, signature | **no class concept at all.** Hero card holds a weapon; the weapon gives animations + weapon-skill usability only; swappable; signatures become tree notables |
| Cards | one card per class, no class twice in squad | hero cards; any number may hold the same weapon |
| Skill pool | 6-7 per class + 6 shared = 31 | **48 shared**, `requires` tags for weapon arts; account Skill Library |
| Spell-sword | 6 shared skills only | full path: melee-element arts, Edge Cast rune, Runed Steel region, Edge Conduit, Inkblade |
| Tree layout | class wedges + hybrids, 210 nodes, 14 keystones, 4 class starts | **power axes** (4) + 6 pair hybrids + centre, **542 nodes**, **24 keystones**, **8 free starts**, 12 Seal sockets |
| Level cap / points | 25 / 34 | **40 / 63** (incl. 16 account Insight) |
| Identity layer | race Birthright only; ascendancy deferred | **Disciplines (10)** any card can take, + race Birthright kept |
| Class signatures, solo mults, Focus +2 Ink | kept as class identity | removed from weapons; signatures become tree notables; solo mults go to squad-mode data |
| Race ultimates | race x class | **race x kit** (same 16 cells) |
| Runes | 59 | **61** (+Edge Cast, +Fletched Spell), `needs_kit` field, retimed sockets/tiers |
| Archetype label | - | auto-derived from axes/keystones/elements, cosmetic |
| Pilot line | class profile | derived engage range |
| Phase 0 | rewrite old engine to bit-identical output | **new module alongside old**, prototyped in the practice yard, then switch over |
| Squad | 3 equal cards assumed | works for 3 equal / main + 2 support / single hero via one data file |

### 9.2 Phase plan (build alongside, then switch)
**Structure note:** a new `logic/build/` module beside `logic/class_skills/` is a logic-structure change. It needs the
Boss's approval and an ADR (`docs/adr/0002-build-module.md`) before Phase 0 starts (decision D11).

| Phase | Scope | Size (agent-weeks, rough) | Exit proof |
|---|---|---|---|
| **0 New pipeline in the practice yard** | `logic/build/`: one `DamagePacket` pipeline (typed, increased/more, conversion, resist), tag + `requires` resolution, delivery components, tree graph + validator, Discipline hooks, label deriver. Reuses `Fighter`, `effects`, `projectiles`, sim RNG and checkpoints. Old journeys untouched. Practice yard scene runs only the new module. Content slice: 12 skills (8 ported, 4 new incl. Searing Edge, Ink Blades), 12 runes incl. Edge Cast, a 120-node slice (Might + Runed Steel + Arcana edge + centre), 4 keystones, Inkblade. | 4-5 | Same seed twice = identical replay; layering test passes; Boss builds a spell-sword on a phone in the yard and sees it. |
| **1 Yard prototype** | all 4 kits, 24 skills, 30 runes, ~250 nodes, 10 keystones, 3 Disciplines, generic pilot, after-fight table, phone tree UI (3 zooms, auto-path, search), build lab + estimator | 5-6 | Generic pilot within 5 win-rate points of today's hand pilot on goblin waves (one baseline sim); Boss reads builds and labels on a phone. |
| **2 Content v1 + switch-over** | 48 skills, 61 runes, 542 nodes, 24 keystones, 10 Disciplines + Trials, Skill Library and Tomes, monster resists, level cap 30, save migration (refund all old points, map class → kit, keep levels). Journeys switch to the new module **per journey via a data flag**; the old engine stays frozen as fallback. | 7-9 | All data validated at load; keystone/Discipline range locks; degenerate search shows no flagged outlier; every journey runs on the new module. |
| **3 Retire old + online** | delete `logic/class_skills/` engine, old tree, 33 mechanics, old UI after one release on the flag; `skill_net` v2, `build_save` command, server-side Library/runes; Seals; level cap 40. | 4-6 | Room replay equals offline sim; no reference to old modules (test). |
| **4 Later** | Inkbinder, Wind Step, summons, more content as data | - | - |

Risks of the alongside approach: two systems to keep alive during Phases 0-2 (mitigated by freezing old code, no new old
features) and balance drift between them (only matters for the switch-over; journeys switch one at a time with a smoke
sim each).

### 9.3 Top risks
1. **Animation cost:** ~21 new cast/shout/throw clips across kits; without them spells on weapon kits look wrong.
2. **Phone usability of a 542-node tree** (zooms, auto-path, guides must work before content is final).
3. **Combinatorial power** with free mixing (Inkblade dual tags, Prism Hand double element, keystone stacks): needs §8.
4. **Pilot with hybrid ranges** and new verbs (traps pre-placed, brands, orbiting blades).
5. **Two systems in parallel** during switch-over.
6. **Content volume:** 17 new skills, 17 new VFX, 96 notable texts, 10 Disciplines with Trials.
7. **Squad mode undecided:** single hero needs a wire bump and weapon-swap pilot; decide before Phase 2.

---

## 10. Decisions for Boss

| # | Question | Options | Recommendation and why |
|---|---|---|---|
| D1 | Confirm: no class concept; hero card = body + race + held weapon + build | (a) as written (b) keep any per-weapon power trait | **(a)** Per the Boss's clarification; weapon = animations + weapon-skill usability only. Old signatures become tree notables anyone can take. |
| D1b | Deck shape without classes | (a) 4 hero slots, same weapon allowed twice (b) unlimited heroes (c) keep one per weapon | **(a)** Smallest change to today's deck/economy; more slots later as content. |
| D2 | Number of power axes | (a) 3: Might/Grace/Arcana (b) 4: + Spirit | **(b)** Support and tank-healer get a real home; the X bridges give all 6 pairs a hybrid region. |
| D3 | Tree size and level cap | (a) ~300 nodes, cap 25 (b) ~540 nodes, cap 40 (63 points) (c) 700+ | **(b)** Deep enough for many builds, still phone-usable with zoom/auto-path; cap rises with zones. |
| D4 | Start points | (a) 4 axis starts (b) 8 starts incl. hybrids (c) start anywhere | **(b)** Hybrids are reachable from turn one; (c) makes travel meaningless. |
| D5 | Disciplines per card | (a) 1 (b) 1 + minor oath at L30 (c) 2 full | **(b)** One clear identity, a late hybrid touch; (c) doubles rule breaks and balance risk. |
| D6 | Discipline unlock | (a) free at L12 (b) account Trial per Discipline (c) drop | **(b)** A real goal and content, once per account, no grind per card. |
| D7 | Skill acquisition | (a) all open (b) level milestones only (c) Library: 16 start + milestones + Tomes 1-of-3 | **(c)** Gives a chase and choice without RNG walls; practice yard can try any skill. |
| D8 | Seal sockets | (a) none (b) sockets in v1 layout, Seals Phase 3 (c) Seals v1 | **(b)** Cheap to reserve now, adds depth later without blocking v1. |
| D9 | Outfit rule (Boss 2026-11-17: armour outfit follows class) | (a) default outfit follows the held weapon (b) player picks per hero, no default | **(a)** Closest to the old rule with no class; fashion overlay unchanged. Needs the Boss to restate it as "outfit follows weapon". |
| D10 | Race ultimates | (a) race x kit (b) one per race | **(a)** Keeps all 16 cells and their art; kit swap swaps the cell. |
| D11 | Build alongside (new `logic/build/` module, practice yard first) | (a) yes, ADR 0002 (b) refactor old engine in place | **(a)** As the Boss leaned; old game keeps working until each journey switches. Structure change, so it needs the Boss's OK. |
| D12 | Archetype label | (a) auto only (b) auto + player rename (c) none | **(b)** Gives identity for free; rename keeps it personal. |
| D13 | Kit-bound runes (Edge Cast, Fletched Spell) | (a) yes (b) no | **(a)** The cleanest way to make spell-sword and spell-archer look and play right. |
| D14 | Squad mode (open) | 3 equal / main + 2 support / single hero | No change to this design; please decide before Phase 2. If single hero, budget a wire bump and weapon-swap pilot. |
| D15 | Respec | (a) free in camp (tree, Discipline, kit) (b) paid | **(a)** Experimentation is the point of a deep tree; nothing changes during a run. |
