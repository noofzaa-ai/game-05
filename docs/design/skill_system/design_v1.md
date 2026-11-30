# zorx build system: design v1 (skills, runes, round tree)

Combat designer, 2026-11-30. This is a design document only. No code or data has been changed.
Inputs: `research_poe2.md` (same folder), `current_state.md` (same folder), `docs/handoff/auto_battler_handoff.md`.
Every name, text and rule here is our own. We take mechanic patterns only, with no PoE names, wording or art.
All numbers are placeholders. They get tuned with scripted sims at the Phase 1 baseline and then by the Boss's play.

---

## สรุปสำหรับ Boss (ภาษาไทย อ่านง่าย)

**เป้าหมาย:** ทำให้การจัดการ์ดลึกแบบ PoE2 แต่ยังเป็นเกม auto-battler ที่ผู้เล่นจัดก่อนสู้แล้วนั่งดู AI เล่น และต้องอ่านง่ายบนมือถือ

**การ์ด 1 ใบประกอบด้วย 5 ชั้น**
1. **คลาส** (ดาบโล่ / ดาบใหญ่ / ธนู / เวท) เป็นตัวกำหนดท่าทางและกลุ่มสกิลที่เลือกได้
2. **สกิล 4 ช่อง** เลือกจากสกิลของคลาส (6-7 ท่า) และสกิลกลางที่ทุกคลาสใช้ได้ (6 ท่า) รวมทั้งเกม 31 ท่า
3. **รูน** ใส่ในสกิล ช่องละ 1 รูน สกิลหนึ่งมีได้สูงสุด 3 รูน (ปลดล็อกตามเลเวลการ์ด) รูนเปลี่ยน "หน้าตา" ของสกิลให้เห็นในฉากสู้ เช่น ลูกธนูแตกเป็น 2 ลูก, เวทเด้งไปโดนตัวถัดไป, สกิลระเบิดซ้ำ, หรือเปลี่ยนเป็นไฟ/น้ำแข็ง
4. **ต้นไม้วงกลม** ใช้แผนผังเดียวกันทั้ง 4 คลาส แต่การ์ดแต่ละใบลงแต้มของตัวเอง คลาสเริ่มจากคนละทิศ แต่เดินข้ามไปฝั่งคลาสอื่นได้ มีราว 210 จุด และมี "คีย์สโตน" 14 อัน ซึ่งแต่ละอันเปลี่ยนกติกาใหญ่ 1 ข้อแลกกับข้อเสีย 1 ข้อ
5. **เผ่า** ยังเก็บอัลติของเผ่าไว้ตามเดิม และเพิ่ม "พรเผ่า" 1 ข้อที่แหกกฎของระบบรูน เช่น มนุษย์ใส่รูนประเภทเดียวกันซ้ำได้ 1 ครั้ง

**รูนมี 7 ประเภท รวม 59 อัน** (รูนปกติ 53 + รูนตำนาน 6)
- รูปทรง: แตก / เด้ง / ทะลุ / ยิงหลายลูก / ขยายวง / ระเบิดซ้ำ ฯลฯ
- จังหวะ: ซ้ำ / เร็วขึ้น / ชาร์จแรง
- สถานะ: ไฟไหม้ / เยือกแข็ง / ช็อต / เลือดออก / พิษ / ดึงศัตรูเข้ากลาง
- ธาตุ: เปลี่ยนความเสียหายเป็นไฟ, น้ำแข็ง, สายฟ้า หรือพิษ
- พลัง: แรงขึ้นแต่มีข้อเสีย เช่น "แรงขึ้น 30% แต่คริไม่ได้"
- ทริกเกอร์: สกิลยิงเองเมื่อเกิดเหตุการณ์ เช่น คริ, หลบ, ฆ่า หรือเพื่อนร่ายสกิล
- ป้องกัน: ดูดเลือด / โล่ / ยั่วยุ / แบ่งบัฟให้เพื่อน

**กติกาสำคัญ**
- สกิลหนึ่งใส่รูนประเภทเดียวกันได้แค่ 1 อัน
- การ์ดมี "หมึก" เป็นงบประมาณ และรูนที่แรงใช้หมึกมาก ถ้าหมึกเกิน รูนอันนั้นจะดับไปอันเดียว ไม่ทำให้สกิลพัง
- เกมโชว์เฉพาะรูนที่ใส่สกิลนั้นได้จริง จึงไม่มีตัวเลือกกับดัก
- รูนได้จาก "รูนเปล่า" ที่ดรอปมา แล้วผู้เล่นเลือกเองว่าจะสลักเป็นรูนอะไร ไม่ต้องลุ้นดวง รวม 3 อันขึ้นระดับได้ ส่วนรูนตำนานได้จากบอสเท่านั้น และใส่ได้ 1 อันต่อทัพ

**ในฉากสู้** ผู้เล่นยังไม่กดสกิลเอง AI จะอ่าน "รูปทรง" ของสกิล (วงกว้างแค่ไหน ยิงไกลแค่ไหน โดนกี่ตัว) แล้วเลือกจังหวะเอง จึงไม่ต้องเขียนกฎแยกทุกสกิลอีก ผู้เล่นตั้งได้เบาๆ ต่อสกิลว่า "อัตโนมัติ / เก็บไว้ใช้ตอนสำคัญ / ใช้ทันทีที่พร้อม" ส่วนการปักหมุดทำงานเหมือนเดิม

**หลังสู้** มีตารางบอกว่าแต่ละสกิลทำดาเมจเท่าไร รูนไหนช่วยมาก รูนไหนไม่เคยทำงาน (เช่น ใส่พิษแต่มอนภูมิคุ้มกันพิษ) ผู้เล่นจะได้รู้ว่าควรแก้บิลด์ตรงไหน

**รีเซ็ตแต้มฟรี** ทำได้ที่หน้าค่ายเท่านั้น ระหว่างรอบทำไม่ได้ แต้มต้นไม้เดิมคืนให้ทั้งหมด เลเวลการ์ดไม่หาย

**ของเดิม:** อัลติเผ่า ซินเนอร์จีเผ่า และคอมโบข้ามคลาสยังอยู่ ส่วนพาสซีฟเผ่าแยกตามคลาสกับต้นไม้ 3 สาขาเดิมจะถูกแทนที่ และเนื้อหาที่ดีถูกย้ายไปเป็นรูนหรือโหนดในต้นไม้ใหม่

**ลำดับงาน:** (0) รื้อเครื่องยนต์ดาเมจให้เป็นระบบเดียว ผลต้องเหมือนเดิมเป๊ะ → (1) ต้นแบบออฟไลน์เล็กๆ ให้ Boss ลองเล่น → (2) เนื้อหาครบ → (3) ออนไลน์

**ความเสี่ยงใหญ่:** AI แบบอ่านรูปทรงอาจเล่นแย่กว่ากฎที่เขียนมือ, ผู้เล่นอาจมองไม่ออกบนจอมือถือว่ารูนทำอะไร, คอมโบบางชุดอาจแรงเกินไป และต้นไม้วงกลมอาจใช้ยากบนมือถือ ทั้งหมดนี้ต้องพิสูจน์ใน Phase 1

**เรื่องที่ต้องให้ Boss ตัดสิน** อยู่ในข้อ 14 ทุกข้อมีคำแนะนำไว้แล้ว

---

## 1. Pillars and player loop

### Pillars
1. **You see your build.** Every rune or keystone that matters changes what the fight *looks like*: shape, count, colour or timing. Pure numbers come second.
2. **Every strong choice has a price.** Big gains carry a restriction (cannot crit, longer cooldown, less HP). Free power gets cut.
3. **No trap picks.** Compatibility uses tags, and the UI shows only valid options. All damage scales from one stat (ATK), so a rune is never dead for lack of a second attribute.
4. **The pilot plays any build.** The AI reads a skill's tags and its *shape* after runes are applied. Adding content never needs new AI code.
5. **The squad is the build.** Three cards feed each other through combo states, relay runes, cross-card triggers and race synergy.
6. **Experiment freely.** Respec is free in camp, nothing is permanent, and a deterministic practice sim gives feedback before a real run.
7. **Content is data.** Skills, runes, nodes and keystones are data files checked by strict validators. Rules are locked before launch, and later growth is new data, not rule churn.

### Player loop
```
Camp (between runs)                     Fight (wave run)                    After fight
-----------------------                 -----------------------------       ---------------------------
pick 3 cards for squad                  watch the 3 cards; pin 1 card       per-skill damage + rune
per card: 4 skills from pool            see rune behaviour (forks,          contribution table
  + runes in sockets (Ink budget)         chains, colours, echoes)          "dead rune" warnings
  + tree points (round tree)            trigger glyph flashes over card     drops: blank runes, boss
  + skill chips (Auto/Save/Spam)        ultimate gauge, combo badges          runes, gear, XP
practice yard (20 s deterministic sim)  (no skill buttons, HUD stays clean) -> back to camp, adjust build
```
- **Where:** builds are made only in camp, in the card screen (Skills / Runes / Tree / Race tabs). Nothing about the build can change during a run.
- **When:** before each run. Every card level-up and every new rune is a reason to come back.
- **What the player watches:** whether the shape lands (the fork hits the pack, the nova catches the clustered enemies), how often triggers fire, and who goes down first.
- **What makes them change the build:** a loss, or a clear weakness in the after-fight table (one skill doing 4% of the damage, a rune that never fired, a wave of fire-resistant enemies), a new rune or tier, a new level (more sockets, Ink and points), or a new zone with different resistances.

---

## 2. Layer map

| Layer | Owns | Changes per | Limits |
|---|---|---|---|
| **Class (card)** | Animation set and weapon, class skill pool, start point on the tree, pilot profile (front/back line, targeting), class signature | Card (fixed) | 4 classes |
| **Skills** | What the card *does*: 4 active slots, filled from class pool plus shared pool | Camp | 4 slots, no duplicates |
| **Runes** | *How* each skill does it: shape, tempo, affliction, element, power, trigger, ward | Camp | 1-3 sockets per skill, 1 per category per skill, Ink budget per card |
| **Round tree** | *How strong and in which direction*: increased %, Ink, resists, notables, keystone rule changes | Camp, free respec | ~34 points at level 25 out of 210 nodes |
| **Race (identity)** | Race ultimate (kept), **Birthright** (one rune-system rule-breaker), race squad synergy | Card (race choice) | 1 per card |
| **Items** | Flat stats, armour weight, refine, boss sets, boss procs, relic socket; later increased-% and resist affixes | Camp | 14 slots |
| **Squad synergy** | Combo states (kept, now set by tags), race synergy and alliance, relay runes, ally-cast triggers, one Legend rune per squad | Squad pick | 3 cards |

```
                    +-------------------- SQUAD (3 cards) ---------------------+
                    | combo states (tags set/consume) | race synergy | 1 Legend |
                    +----------------------------------------------------------+
                                 ^ feeds            ^ feeds
   +------------------------------ CARD ------------------------------------------+
   |  CLASS --(pool + clips)--> SKILLS x4 --(tags)--> RUNES (1-3 per skill)       |
   |    |                         |  shape+tags          | behaviour / price / Ink |
   |    | start point             v                      v                         |
   |    +--------------------> ROUND TREE ---increased%/Ink/keystones--+           |
   |  RACE --> Birthright (rule-breaker on runes) + Ultimate (gauge)  |           |
   |  ITEMS --> ATK/DEF/HP/crit/resist (+ procs, relic)               v           |
   |                                     ONE DAMAGE PIPELINE (typed, incr/more)  |
   +-------------------------------------------------------------------------------+
                                 |
                                 v
                 AUTO PILOT reads final skill shape + tags -> scores -> casts
```

How the layers interact, with one example per seam:
- **Skill tags gate runes.** Fork needs `projectile`, so it never appears for Breaker Slam.
- **Runes change tags.** Burst Tip adds `area` to a projectile, so area nodes now scale it. Lingering Ink adds `zone`.
- **Tree and keystones change rune value.** One Color (frost) makes every Frost Ink conversion free and amplifies chill, and Bound Echoes doubles trigger rates.
- **Race changes rune rules.** Human may double a category, Viking may overspend Ink, Elf's Ward runes are free, and Runeborn's triggered skills stay castable.
- **Skills set squad states.** A `control` hit sets stagger and a pull sets cluster. Exploit runes and per-skill payoffs consume them on any card.

---

## 3. Skills

### 3.1 Source (recommendation)
**Class pool plus a shared pool, unlocked by card level.** Skills do not come from weapons and do not drop.
- Class = weapon = animation set (handoff §1). A weapon-granted pool would only rename the class, and skill drops would add RNG to the identity layer. Runes are the drop chase.
- Each class has 6-7 skills, and the 4 current ones are equipped at level 1. New class skills unlock at card levels 4 and 9. Shared skills unlock at levels 3, 6, 12, 15, 18 and 21, and any class can equip them.
- Shared skills need three generic clips per class animation set (shout, throw, short step). This is an art cost for the animator, and we flag it as a risk.

### 3.2 Slots
- **4 active slots per card, unchanged.** `SimInput.skill_slot` stays 0..3, so the input byte does not change.
- A skill with a Trigger rune leaves the pilot's manual list. The logic fires it with no input, so triggered casts never need a slot.
- What has to change online is only `logic/net/skill_net.gd` v1 → v2. v2 allows several casts per fighter per tick (manual plus triggered) and carries rune visual ids (element tint, shape flags) per cast. Budget: 128 B → 192 B per fighter.

### 3.3 Categories and tags
Skill categories, which double as the role the pilot reads: **damage, control, setup, defend, support, move**.

Full tag list (31):

| Group | Tags |
|---|---|
| Delivery | `melee`, `projectile`, `hitscan`, `area`, `nova`, `ground`, `zone`, `line`, `dash`, `leap`, `trap`, `summon` (reserved, Phase 4) |
| Kind | `attack`, `spell`, `warcry`, `movement` |
| Target | `self`, `ally`, `single` |
| Effect | `buff`, `shield`, `heal`, `control`, `taunt`, `counter`, `ailment`, `duration`, `heavy` |
| Damage type | `physical`, `fire`, `frost`, `storm`, `blight` |

`damaging` is derived (the skill has a damage payload) and is not authored. `triggered` is a runtime flag. Damage-type tags follow conversion, so a skill converted 100% to fire loses `physical` and gains `fire`.

### 3.4 v1 skill list (31)
Shape = what the pilot reads: delivery, reach (m), footprint, role. The 16 existing skills keep today's numbers, with damage as a % of ATK.

| # | Class | Skill (id) | Tags | Base behaviour | Shape (AI) |
|---|---|---|---|---|---|
| 1 | S&S | Shield Rush `shield_rush` | melee dash attack physical control single | dash 6 m, 110%, stun 0.8 s | dash 6 / single / engage+control |
| 2 | S&S | Iron Guard `iron_guard` | self buff duration counter | 3 s stance, taken x0.5, 2 counters 200% | self / defend |
| 3 | S&S | Intercept `intercept` | ally leap taunt duration | leap to ally 8 m, taunt, 40% link | ally 8 / protect |
| 4 | S&S | Breaker Slam `breaker_slam` | melee area nova attack physical heavy | 130% r3, weaken | nova r3 / damage+setup |
| 5 | S&S | Shield Toss `shield_toss` (new) | projectile attack physical | shield flies 10 m, 160%, native chain 2, returns | projectile 10 / chain / damage |
| 6 | S&S | Rampart `rampart` (new) | ground zone buff duration warcry | banner zone r4 5 s: allies -20% damage taken, enemies slowed | zone r4 at self/ally / defend |
| 7 | GS | Reaping Arc `reaping_arc` | melee area attack physical heavy | 550% 240-degree arc r3 | arc r3 / damage |
| 8 | GS | Crater Leap `crater_leap` | leap area attack physical control heavy | leap 7 m, 350% r2.5, stun | leap 7 / circle r2.5 / damage+control |
| 9 | GS | Hook Sweep `hook_sweep` | melee area nova attack physical control | pull 2 m in r5, 300% r2.5, slow | nova r5 / setup |
| 10 | GS | Battle Trance `battle_trance` | self buff duration | 6 s: every 2nd swing heavy, armored | self / amplify |
| 11 | GS | Ground Splitter `ground_splitter` (new) | melee projectile line area attack physical heavy | fissure travels 8 m, 400% in 1.2 m width (counts as projectile for runes) | line 8 x1.2 / damage |
| 12 | GS | Iron Cyclone `iron_cyclone` (new) | melee area nova attack physical duration | spin 1.5 s drifting to densest, 5 x120% r2.5, armored | moving nova r2.5 / damage |
| 13 | LB | Heartseeker `heartseeker_shot` | hitscan attack physical single | 950% at 12 m, +25 crit | line 12 / single / damage |
| 14 | LB | Pinning Shot `pinning_shot` | hitscan attack physical control single | 275%, snare 1.5 s | line 12 / control (peel) |
| 15 | LB | Rapid Fire `rapid_fire` | projectile attack physical | 4 arrows x155% | projectile 12 / single x4 / damage |
| 16 | LB | Vault Shot `vault_shot` | projectile movement attack physical | backflip 4 m, 225%, slow | escape+shot / move |
| 17 | LB | Arrow Rain `arrow_rain` (new) | ground area attack physical duration | after 1 s, r2.5 circle, 6 pulses x90% over 1.5 s | ground r2.5 reach 12 / damage |
| 18 | LB | Scatter Shot `scatter_shot` (new) | projectile attack physical | 5 arrows in 50-degree cone 8 m, 140% each, knockback within 3 m | cone 8 / damage+peel |
| 19 | Magic | Arcane Orb `arcane_orb` | projectile area spell storm | orb 12 m/s, bursts 1800% r2 | projectile 12 then circle r2 / damage |
| 20 | Magic | Repulse Nova `repulse_nova` | nova area spell frost control | 550% r3, knockback 2.5 m | nova r3 / peel |
| 21 | Magic | Starfall `starfall` | ground area spell fire control | 0.8 s telegraph, 1250% r2.5 | ground r2.5 reach 9 / damage |
| 22 | Magic | Warding Veil `warding_veil` | ally buff duration spell | ally taken x0.7 5 s + haste | ally 9 / support |
| 23 | Magic | Frost Lance `frost_lance` (new) | projectile spell frost | lance 12 m, 700%, native pierce 1 | line 12 / damage |
| 24 | Magic | Chain Spark `chain_spark` (new) | hitscan spell storm | 450% then native chain 3 (-15% per jump) | single then chain / damage |
| 25 | Magic | Ember Field `ember_field` (new) | ground zone area spell fire duration | 3 m fire pool 4 s, 120% per 0.5 s | zone r3 reach 9 / damage |
| 26 | Shared | Rally Cry `rally_cry` | warcry nova buff ally duration | allies in 6 m: +20% damage 5 s | nova r6 allies / support |
| 27 | Shared | Ink Step `ink_step` | movement dash | blink 4 m from threat, decoy taunts 1.5 s | escape / move |
| 28 | Shared | Snare Glyph `snare_glyph` | trap ground area spell control physical | glyph at 8 m, first enemy in r2 triggers: snare 1.5 s + 200% | ground r2 reach 8 / control |
| 29 | Shared | Ink Ward `ink_ward` | self shield buff duration | shield 15% max HP for 4 s | self / defend |
| 30 | Shared | Sumi Bomb `sumi_bomb` | projectile area spell blight ailment | lobbed 8 m, 250% r2 + 1 poison stack | lob 8 / circle r2 / damage |
| 31 | Shared | Mending Ink `mending_ink` | ally heal buff duration spell | most-hurt ally in 9 m heals 20% max HP over 3 s | ally 9 / support |

Reserved for Phase 4 (not in v1): Ink Familiar (`summon`).

Each skill keeps its combo `sets` and `payoffs` data. For new skills these come from their tags, as listed in §12.

---

## 4. Runes (skill modifiers)

### 4.1 Naming decision
- **"Rune" is the skill modifier.** It is the Boss's word and a generic English word, so there is no IP issue. In Thai it is "รูน".
- **Runeborn's charge counter is renamed "Glyphs" in UI text only.** The data ids (`runes`, `RUNE_GAIN`) stay as they are, so nothing breaks.
- **Gear socketables are not a v1 layer** (§5). In our game, a rune always means "goes into a skill". In PoE2 a rune is a gear item. We do not copy that meaning, and that keeps our term unambiguous.
- Visual identity: each rune is a brush-stroke glyph stamped like an ink seal. The 7 categories each have their own glyph outline and ink colour.

### 4.2 Structure
| Rule | Value |
|---|---|
| Categories | **7**: Shape, Tempo, Affliction, Element, Power, Trigger, Ward |
| v1 count | **59** = 53 standard (Shape 10, Tempo 7, Affliction 9, Element 6, Power 8, Trigger 6, Ward 7) + 6 Legend |
| Sockets per skill | 1 at card level 1, 2 at level 6, 3 at level 14. A 4th only from the Glass Scroll keystone. |
| Category rule | At most **one rune per category per skill**. Human Birthright breaks this once per skill. |
| Compatibility | Each rune lists `needs_any` tags (and sometimes `needs_none`). Invalid runes are hidden in the picker. |
| Budget: **Ink** | Per card. Ink cap = `4 + floor(level / 2)` (4 at level 1, 16 at level 25), plus up to +4 from tree notables. Rune cost is 1, 2 or 3 Ink (Legend 3). If the cap is exceeded, the most recently socketed runes are disabled one at a time (greyed), and the skill keeps working. |
| Copies | Unlimited copies across skills. Legend runes are one copy per **squad** (validated at squad pick). |
| Same rune, same effect | Behaviour is not slot-aware. It is shown once per skill and reads the same everywhere. |
| Natives | If a skill has a native version (Frost Lance pierce 1), the rune adds to it (pierce 1 + 2). |
| Order of application | base → Shape → Element (conversion) → Power/Tempo multipliers → Affliction payload → Ward → Trigger wrapper. Fixed and documented. |

### 4.3 Price rules (the design contract)
1. Any rune worth ≥ 25% "more" damage carries a restriction (cannot crit, no elemental, slower, smaller, a condition) **and** costs 2 Ink.
2. Runes that add targets or hits (fork, chain, volley, echo) lower per-hit damage, so total damage rises only when the extra hits land.
3. Triggered skills deal 20% less by rule, and Energy throttles them by how heavy the skill is (§8.6).
4. Ward runes cost damage, cooldown or self-exposure, never nothing.
5. Legend runes bend a rule and carry a visible, felt cost (cooldown doubling, less damage, more Energy). Squad-unique.
6. Tier III may change **behaviour**, not just numbers, for about a third of the runes (noted as "T3:").

### 4.4 Tiers, acquisition, upgrade
- **Tiers I / II / III.** Tier II unlocks at card level 8 and tier III at level 16. A higher tier socketed into a lower-level card works at the highest tier that card allows.
- **Blank runes** drop (1 per 3 waves cleared, plus 1 per boss). The tier depends on journey depth. The player **carves** a blank into any rune of that tier or lower, choosing from a menu rather than hoping for a drop. Bosses also drop one named rune from their theme.
- **Fuse:** 3 copies of the same rune and tier make 1 of the next tier. 3 runes of any kind at the same tier make 1 blank of the next tier.
- **Legend runes** come only from bosses (a ~5% chance per boss kill, with bad-luck protection after 15 kills). They have no tiers.
- Runes are account inventory items. A rune sits in one skill at a time, and socketing or unsocketing is free in camp.

### 4.5 Phone display
- **Skill row:** skill icon, then 1-3 socket circles (empty or rune glyph). Tier shows as 1-3 dots under the glyph. Ink meter for the card: "Ink 11/16" as a brush-stroke bar.
- **Picker:** a bottom sheet with only valid runes, grouped by category tabs (7 coloured tabs). A category already used on this skill is shown as "replace".
- **Rune card:** line 1 is **what you will see** ("Arrows split in two on first hit"). Line 2 is the number ("split arrows deal 30% less"). Line 3 is the price and Ink. Tap and hold for a 2 s looping preview clip of the shape, in Phase 2.
- **In fight:** no new HUD. Element runes tint the skill VFX, shape runes change the VFX geometry, and triggered casts flash the rune glyph above the caster. A thin ring on the squad card frame shows trigger Energy.

### 4.6 Full v1 rune table
Columns: id, category, needs any tag, effect (visible behaviour first, then T1/T2/T3 values), price or restriction, Ink.

**Shape (10)**
| id | Name | Needs | Effect | Price | Ink |
|---|---|---|---|---|---|
| `fork` | Fork | projectile | On first hit, splits into 2 that fly to the sides. Split pieces deal 30/25/20% less. T3: splits into 3. | less per hit | 1 |
| `chain` | Chain | projectile, hitscan | After a hit, jumps to 1/2/3 more enemies within 5 m. Each jump deals 15% less. | falloff | 1 |
| `pierce` | Pierce | projectile, hitscan, line | Passes through 1/2/all enemies. | - | 1 |
| `volley` | Volley | projectile, hitscan | +2 projectiles in a 30-degree fan. All deal 25/20/15% less. | less per hit | 2 |
| `boomerang` | Boomerang | projectile | Flies back to the caster and hits again on the way (return hits 50/60/100%). | longer travel | 1 |
| `burst_tip` | Burst Tip | projectile, hitscan | On hit, bursts in r1.5/2/2.5 for 50% of the hit. Adds `area`. | - | 2 |
| `wide_stroke` | Wide Stroke | area, nova, melee, zone | Radius +30/40/50%. | 10% less damage | 1 |
| `narrow_stroke` | Narrow Stroke | area, nova, ground, zone | Radius -35%. 35/45/55% more area damage. | small area | 1 |
| `aftershock` | Aftershock | area, ground, leap, heavy | A second ring bursts 0.5 s later at 1.5x radius for 40/50/60%. | - | 2 |
| `lingering_ink` | Lingering Ink | area, ground, nova | Leaves an ink pool for 2/3/4 s. It deals 15% of the hit per second as the skill's element and slows by 20%. Adds `zone`. | - | 2 |

**Tempo (7)**
| id | Name | Needs | Effect | Price | Ink |
|---|---|---|---|---|---|
| `echo` | Echo | damaging, not triggered | Repeats 0.4 s later at 60/70/80%. T3: if the first target died, the echo re-aims. | cooldown +30% | 2 |
| `quick_hand` | Quick Hand | any | Cooldown -15/20/25%. | 10% less damage | 1 |
| `gathered_breath` | Gathered Breath | damaging | Visible 0.5 s ink wind-up before the cast. 40/50/60% more damage. | slower, can be interrupted by stun | 1 |
| `twin_charge` | Twin Charge | base cooldown ≥ 10 s | Holds 2 charges, so it can cast twice in a row. | each charge recharges 40% slower | 2 |
| `opening_stroke` | Opening Stroke | any | Ready at wave start. First cast each wave deals 40/60/80% more. | - | 1 |
| `delayed_seal` | Delayed Seal | damaging, single, melee, projectile | Hit targets get a seal that bursts 1.5 s later for 50/65/80% of the hit. | - | 1 |
| `relay` | Relay | any | When this skill ends, the next skill an **ally card** casts within 2 s deals 20/25/30% more. Link line visible. | - | 1 |

**Affliction (9)** (ailment strength comes from the hit, §8.4)
| id | Name | Needs | Effect | Price | Ink |
|---|---|---|---|---|---|
| `kindle` | Kindle | damaging | Hits burn: 40/55/70% of the hit as fire over 3 s. | - | 1 |
| `frostbite` | Frostbite | damaging | Hits chill (slow 20-40%, scaled by hit/maxHP). 3 chills within 4 s freeze for 1 s. T3: freeze 1.5 s. | - | 1 |
| `static` | Static | damaging | Hits shock: the target takes 10/15/20% more damage for 3 s (visible sparks). | - | 1 |
| `open_wound` | Open Wound | attack | Hits bleed: 50/65/80% of the hit over 4 s, doubled while the target moves. | - | 1 |
| `venom` | Venom | damaging | Hits add a poison stack (max 5/7/10), each 30% of the hit over 4 s. | slow ramp | 1 |
| `crack_armour` | Crack Armour | melee, heavy, attack | Hits sunder (DEF -40%) for 4 s. T3: also -15% to all resists. | - | 1 |
| `stagger` | Stagger | melee, heavy, area | Hits stun for 0.3 s and set the combo state `stagger`. Control immunity still applies. | - | 2 |
| `hunters_ink` | Hunter's Ink | projectile, hitscan, single | The first hit marks the target. The squad deals 15% more to it and pilots prefer it. | 1 mark per card | 1 |
| `undertow` | Undertow | area, nova, ground | Pulls enemies 2/2.5/3 m toward the centre before the hit, and sets `cluster`. | 0.2 s longer cast | 2 |

**Element (6)**
| id | Name | Needs | Effect | Price | Ink |
|---|---|---|---|---|---|
| `ember_ink` | Ember Ink | damaging | Converts 50/75/100% of damage to fire. VFX turns red-orange. | resisted by fire-resistant enemies | 1 |
| `frost_ink` | Frost Ink | damaging | Converts 50/75/100% to frost (blue-white). | same | 1 |
| `storm_ink` | Storm Ink | damaging | Converts 50/75/100% to storm (violet). | same | 1 |
| `blight_ink` | Blight Ink | damaging | Converts 50/75/100% to blight (green-black). | same | 1 |
| `twin_hue` | Twin Hue | fire, frost, storm, blight | Adds 25/30/35% of the damage as extra of a second element, chosen when socketed. Two-colour VFX. | - | 2 |
| `bleach` | Bleach | fire, frost, storm, blight | Hits ignore 15/25% of resist. T3: ignores **all** resist of the skill's main element (not immunity). | - | 2 |

**Power (8)**
| id | Name | Needs | Effect | Price | Ink |
|---|---|---|---|---|---|
| `heavy_hand` | Heavy Hand | attack, physical | 35/42/50% more physical damage. | deals no elemental damage (conversion ignored) | 2 |
| `steady_hand` | Steady Hand | damaging | 30/35/40% more hit damage. | cannot crit | 2 |
| `keen_eye` | Keen Eye | damaging | +10/15/20 crit chance. | 20% less crit damage | 1 |
| `deep_cut` | Deep Cut | damaging | +60/80/100 crit damage. | 30% less crit chance | 1 |
| `finisher` | Finisher | damaging | 60/80/100% more vs enemies below 35% HP. | 15% less vs others | 1 |
| `giant_slayer` | Giant Slayer | damaging | 30/40/50% more vs bosses and elites. | 20% less vs normal enemies | 1 |
| `crowd_breaker` | Crowd Breaker | area, nova, zone | 8% more per enemy hit beyond the first (cap 48/56/64%). | 20% less when it hits only one | 1 |
| `exploit` | Exploit | damaging | 40/50/60% more vs targets in a combo state. **Consumes** the state. | uses up allies' setup | 2 |

**Trigger (6)** (the skill becomes `triggered`: it leaves the pilot's manual list and casts itself when its Energy is full, see §8.6)
| id | Name | Needs | Energy gain | Ink |
|---|---|---|---|---|
| `on_crit` | Spark on Crit | not movement | each crit by this card: 10 x target weight (normal 1, elite 3, boss 5) | 2 |
| `on_evade` | Spark on Evade | not movement | each dodge or backflip: 40; each hit avoided during i-frames: 25 | 2 |
| `on_kill` | Spark on Kill | not movement | each kill by this card: 35 | 2 |
| `on_affliction` | Spark on Affliction | not movement | each ailment applied: 8 per target | 2 |
| `on_hurt` | Spark on Hurt | not movement | damage taken: 200 x damage / maxHP | 2 |
| `on_ally_cast` | Spark on Ally | not movement | each skill cast by an **ally card**: 15 | 2 |
Tier scaling for triggers: Energy gain x1.0 / 1.25 / 1.5. T3 also refunds 20 Energy on cast.

**Ward (7)**
| id | Name | Needs | Effect | Price | Ink |
|---|---|---|---|---|---|
| `ink_leech` | Ink Leech | damaging | Heals 3/4/5% of damage dealt (inside the 6%/s heal cap). Red threads return to the caster. | 10% less damage | 1 |
| `brush_shield` | Brush Shield | any | On cast, gain a shield of 6/8/10% max HP (shield cap 30%). | cooldown +15% | 1 |
| `provoke` | Provoke | melee, area, nova | Hits taunt for 2 s. | +10% damage taken while taunting | 1 |
| `dull_edge` | Dull Edge | damaging | Hits weaken (enemy damage -20/25/30%) for 3 s. | 10% less damage | 1 |
| `shared_ink` | Shared Ink | buff, shield, heal, ally, warcry | The buff, shield or heal also reaches 1/2/all other allies within 6 m at 50/60/70% strength. | cooldown +20% | 2 |
| `clear_water` | Clear Water | buff, ally, nova, heal, shield | The cast removes one debuff or control from its targets. T3: also grants 1 s control immunity. | - | 1 |
| `keep_away` | Keep Away | melee, nova, area, projectile | Hits knock back 2/2.5/3 m. | 10% less damage | 1 |

**Legend (6, one per squad, boss-only, Ink 3, counts as its category)**
| id | Category | Name | Effect | Price |
|---|---|---|---|---|
| `thousand_strokes` | Shape | Thousand Strokes | Projectiles fork, chain and pierce once each. | cooldown x2 |
| `endless_echo` | Tempo | Endless Echo | Repeats 3 times at 50%. | +6 s cooldown |
| `spreading_rot` | Affliction | Spreading Rot | When an enemy carrying your ailments dies, they spread to enemies within 4 m. | your hits deal 25% less |
| `prism` | Element | Prism | Damage splits evenly into fire, frost and storm, and applies all three ailments at 50% effect. | cannot be converted further |
| `chorus` | Trigger | Chorus | The trigger also fires the card's next slot skill. | Energy needed x1.5 |
| `last_seal` | Ward | Last Seal | Once per wave, when an ally would die, this skill casts on them at once and they survive at 1 HP. | cooldown x2 |

---

## 5. Gear socketables

**No separate layer in v1.** Reasons:
- Gear already carries stats, refine, sets, procs and a fashion overlay, and a second socket system would cost a second phone screen.
- PoE2's own lesson is that the skill is the right home for behaviour sockets.
- We keep the existing `Item.relic` socket (one per boss item, stat relics) unchanged.

Phase 4 option (not v1): "Seals" socketed **into tree socket nodes**, which boost nodes within a radius. This makes *where* you path matter. Decide after Phase 2.

---

## 6. Round passive tree

### 6.1 Scope
**One shared graph. Each card allocates its own points.** Cards differ in level, class and squad role, and a profile-wide allocation would force all 4 cards into one direction. Each card starts at its class start node.

### 6.2 Size and node types (210 nodes)
| Type | Count | What it gives |
|---|---|---|
| Start | 4 | class start (free) |
| Small | 144 | one increased stat: e.g. +8% area damage, +6% fire damage, +4% max HP, +3 crit chance, +5% resist, +6% ailment damage, +5% cooldown recovery |
| Notable | 48 | a themed bundle or conditional "more", e.g. "+1 Ink, +15% Ward effect"; "Projectile skills: +1 chain while you have Hunter's Ink"; "Freeze lasts +0.5 s; frozen enemies take 15% more"; "+20 Energy on wave start" |
| Keystone | 14 | a rule change with a price (§6.4) |

### 6.3 Points and respec
- Points: 1 per level from 2 to 25 (24), plus 2 at each of levels 5/10/15/20/25 (10), for **34 points at level 25**. That is about 16% of the tree: roughly 7-9 notables and 1-2 keystones with travel.
- **Respec is free** in camp, as a draft edited freely and then saved whole. This is the existing `tree_save` pattern with server re-validation. There is no respec during a run.
- Tooling: a "path to here" auto-path (tap a far notable to preview the cheapest route and its cost), a per-class recommended path button, and tag search that highlights matching nodes.

### 6.4 Keystones (14)
| id | Name | Gain | Price |
|---|---|---|---|
| `unwavering_brush` | Unwavering Brush | +1% more damage per 1% crit chance you would have (cap 60%) | cannot crit |
| `one_color` | One Color | Choose an element: 50% of all damage converts to it, and its ailment is 30% stronger | other elements deal 50% less |
| `blood_ink` | Blood Ink | skills cost no stamina, cooldowns 25% faster | each cast costs 6% max HP (cannot drop below 10%) |
| `heavy_brush` | Heavy Brush | skills deal 80% more, area +30% | cooldowns 50% longer |
| `restless_hand` | Restless Hand | cooldowns 40% shorter | skills deal 30% less |
| `glass_scroll` | Glass Scroll | +1 rune socket on every skill (max 4) | 25% less max HP |
| `bound_echoes` | Bound Echoes | trigger Energy gain doubled | triggered skills deal a further 40% less |
| `stillness` | Stillness | after 1.5 s without moving, 50% more damage (pairs with pin) | move speed 30% less |
| `rooted_mountain` | Rooted Mountain | immune to stun and knockback, 30% less damage taken from hits | never dodges; the pilot only guards |
| `martyrs_thread` | Martyr's Thread | +40% max HP; 25% of damage dealt to allies within 6 m is redirected to you | you take it, and you cannot be healed by ally skills |
| `withering_line` | Withering Line | ailments last 100% longer and deal 50% more | hits deal 30% less |
| `last_light` | Last Light | 60% more damage while below 40% HP | 20% less max HP, 50% less healing received |
| `lone_lantern` | Lone Lantern | 40% more damage and +30% HP with no ally within 8 m | ally buffs, shields and heals do not affect you |
| `open_hand` | Open Hand | your heals, shields and buffs on allies are 60% stronger | your damage is 40% less |

### 6.5 Layout sketch
```
                               N: SWORD & SHIELD start
                         (guard, shield, taunt, HP, counter)
                 NW hybrid  .-'''''''''''''''''-.  NE hybrid
           "Ward & Light"  /   [martyrs_thread]   \  "Iron & Fury"
        shields/heal/buff /  o-o-o   N   o-o-o     \ heavy/stagger/HP
         [open_hand]     |  o   \  ring2   /   o    |  [rooted_mountain]
                         | o  .--\--------/--.  o   |
  W: MAGIC start ---- o-o-o--|   CENTER: STILL |--o-o-o ---- E: GREAT SWORD start
  (elements, spell,      |   |  POOL (Ink,     |    |   (area, heavy, cleave, ATK)
   ailment, trigger)     |   |  Energy, crit)  |    |
  [one_color]            | o '--/--------\--'  o    |  [heavy_brush]
                         |  o  /   ring2   \  o     |
        SW hybrid         \  o-o-o   S   o-o-o     /   SE hybrid
     "Storm & Venom"       \  [withering_line]    /  "The Hunt"
   ailments/elemental proj  '-.................-'   bleed/crit/execute
    [bound_echoes]           S: LONGBOW start         [last_light]
                     (projectile, crit, single target, mark)
   Centre keystones: unwavering_brush, glass_scroll, restless_hand, blood_ink, stillness, lone_lantern
```
- **Rings:** the outer ring is class wedges (starts and travel), ring 2 is notable clusters themed by tag, and the centre "Still Pool" holds Ink, Energy and crit notables plus 6 keystones.
- **Per wedge:** class wedge 30 nodes (22 small, 7 notable, 1 keystone) x4 = 120. Hybrid wedge 16 (11 small, 4 notable, 1 keystone) x4 = 64. Centre 22 (12 small, 4 notable, 6 keystones). Starts 4. Total **210**.
- **Distances:** start to centre is about 6 nodes, and start to the opposite start is about 12. A hybrid wedge is about 4 nodes from either adjacent start.
- **Phone UI:** two zoom levels. Zoomed out, the 9 regions are bubbles showing points spent in each region. Zoomed in, nodes are ≥ 44 px touch targets and pinch-zoom works. A notable shows "affects 2 of your 4 skills" so stats no build uses stand out.

---

## 7. Identity layer: race Birthright

**Recommendation:** race stays the identity layer. It already exists per card and carries ultimates. Each race gets one **Birthright** that breaks a rune-system rule. We **do not** add an ascendancy-like subclass in v1 (that is deferred to Phase 4 as "Paths", if wanted), because the card is already class x race x tree and a 4th axis costs phone UI.

| Race | Birthright | Rule broken |
|---|---|---|
| Human | **Versatile** | once per skill, may socket 2 runes of the same category |
| Viking | **Blood Price** | may exceed the Ink cap by up to 6; each Ink over the cap costs 3% max HP for the run |
| Elf | **Living Ink** | Ward runes cost 0 Ink, and rune heals and shields are 30% stronger |
| Runeborn | **Glyphbound** | triggered skills stay in the pilot's manual list (cast manually **and** triggered); Glyphs turn into trigger Energy (+10 per Glyph) |

Race ultimates (16 cells), the gauge, and race synergy at 2/3 plus alliance stay unchanged.

---

## 8. Damage model

### 8.1 Types
`physical`, `fire`, `frost`, `storm`, `blight`. Physical is mitigated by DEF as today. The four elements are mitigated by resist.

### 8.2 One pipeline (every hit: basic, skill, ultimate burst, zone pulse)
```
1  base_t       = ATK * power * (skill/move base type split)
2  convert      : skill native -> rune Element -> keystone; total converted <= 100%;
                  "gain as extra" (Twin Hue) computed from post-conversion, does not reconvert
3  per type t   : dmg_t = base_t * (1 + SUM increased[t, tags]) * PRODUCT(1 + more_i)
                  increased = tree small nodes, gear %, statuses;  more = runes, keystones, notables marked "more"
4  crit         : chance = 5 + CRIRATE + adds  (cap 100; 0 if "cannot crit")
                  roll on the sim RNG; on crit dmg_t *= CRIDMG/100  (base 150)
5  mitigate     : physical  : * (1 - DEF/(DEF+100))      (min 1)
                  element e : * (1 - clamp(res_e - pen_e, -50, 75)/100)   (immune = special flag, never pierced)
6  taken mods   : shock (+x% taken), mark (+15%), sunder (DEF earlier), guard/stance/link/shield (existing post-steps)
7  events       : hit, crit, ailment_applied, kill, ... -> triggers, Energy, combo states
```
- Every existing multiplier is moved into one aggregator: Pack Hunt, Called Target, cleave, bonus_status, combo payoffs, mark, Deadeye and so on.
- Phase 0 turns everything into `physical` with resist 0, so results are bit-identical to today.

### 8.3 Resists
- Monsters: per family, from -25 (weak) to 50, with a cap of 75. Bosses get 30 on all. Some families are immune to one ailment (for example, the mummy family cannot be frozen).
- Heroes: 0 base, raised by tree and (Phase 3) gear affixes, with a cap of 75.

### 8.4 Ailments scale with the hit
| Element | Ailment | Formula |
|---|---|---|
| physical | bleed | X% of the final physical hit over 4 s, doubled while the target moves |
| fire | burn | X% of the final hit as fire over 3 s (one instance, the strongest wins) |
| frost | chill → freeze | slow = clamp(20 + 100 x hit/maxHP, 20, 40)%; 3 chills within 4 s freeze 1 s (bosses: 0.4 s, control immunity applies) |
| storm | shock | +10-20% damage taken for 3 s (rune tier). Today's root-type "shock" becomes **snare** |
| blight | poison | stacking, each stack 30% of the hit over 4 s |

- Ailment damage ignores DEF and respects the element's resist.
- Affliction runes apply their ailment whatever the hit's type, so they are never dead. Element conversion adds a free 15% chance to apply that element's ailment.

### 8.5 Increased vs more on screen
The tooltip uses one formula line, e.g. "Rapid Fire hit: 155% ATK x (1 + 38% increased) x 1.25 more x 0.75 Volley". The terms "increased" and "more" are shown as "+38%" and "x1.25". We never mix them in one number.

### 8.6 Triggers and Energy
- Events are `crit`, `dodge`, `kill`, `ailment_applied`, `hurt` and `ally_cast` (the new ones are crit, ailment_applied and ally_cast).
- A triggered skill has an **Energy meter** of 0-100. Energy needed = `100 x clamp(base_cooldown / 10 s, 0.6, 2.5)`, so heavy skills fire less often. This is the self-throttle, and it is visible as a number in the tooltip.
- When the meter is full and the card can act, the skill casts at once: no stamina cost, no cooldown wait, minimum interval 1.0 s, 20% less damage. A triggered cast does not interrupt the current action, but queues it at the next action boundary (deterministic).
- Energy resets at wave start. Runeborn and some notables are the exceptions.

---

## 9. AI pilot and player control

### 9.1 Generic scoring (no per-skill hand rules)
Each tick, for every ready, non-triggered skill, the pilot computes the skill's **final shape** (after runes and keystones) from the same data the engine executes:
```
score = dmg_value + control_value + setup_value + defend_value + support_value - waste
dmg_value     = hit_estimate * predicted_targets(shape, best_aim)      (aims tried: each enemy, densest point, boss)
                predicted_targets: footprint count; chain/fork/pierce add min(nearby, n); echo x(1+echo_mul)
control_value = enemy telegraphing within reach * 1.5 + peel (enemy on backline ally) * 1.2   [control tag]
setup_value   = states this skill sets that an ally's ready skill/rune pays off
defend_value  = threat (incoming dmg/s / maxHP) * mitigation of the skill   [defend role]
support_value = SUM over allies in reach of missing HP% or threat            [support role]
waste         = overkill + targets already in a state the skill would set + movement out of pin circle
cast if score >= threshold(chip) ; highest score wins ; ties: priority, then distance, then id
```
- No RNG is used. The pilot uses the existing memory seed only for the existing reaction chances.
- Today's 24 `use` conditions become **inputs** to the score.
- An optional per-skill `use_override` stays for odd cases (Intercept's link, Vault Shot's escape). Phase 1 measures how many overrides are still needed.
- Movement skills use a separate "escape or engage" check from the pilot profile.

### 9.2 Player controls (light)
- **Per-skill chip:** Auto (default threshold) / Save (only high scores: 3+ targets, boss telegraph, or ally below 35%) / Spam (any valid target, on cooldown).
- **Per card:** the existing pilot profile (front or back line, target rule) is shown as 2 toggles: "Front/Back" and "Focus: Nearest / Weakest / Boss".
- There is no scripting and no cast order beyond the chips.

### 9.3 Pin
- A pinned card scores only aims reachable from the pin circle.
- Dash, leap and blink skills that would end outside the circle get `waste = inf`, except escapes that return.
- Triggered skills fire as usual. Stillness and Lone Lantern are pin-friendly keystones, so pinning becomes a build tool.

---

## 10. Readability

- **Tooltips:** behaviour first, then the formula line (§8.5), then price and Ink. A badge shows "affects N of your skills" for tree nodes.
- **Practice yard:** a deterministic 20 s sim against a fixed mixed pack plus a boss dummy, run locally with the real logic. It shows DPS per skill, targets per cast and trigger frequency. Two builds can be compared side by side (the draft against the saved build).
- **After-fight table (per card, per skill):** casts, damage, % of the card's damage, targets per cast, top rune contribution, and triggered casts. Contribution is tracked by logging each modifier's factor per hit (the marginal share of "more" factors).
- **Dead-rune warnings:** "Venom never applied: enemies were poison-immune", "Fork never split: no second target in range", "Ink over cap: Crowd Breaker disabled".
- **Trap prevention:**
  - tag filtering
  - one scaling stat (ATK)
  - every affliction applies regardless of damage type
  - over-budget runes disable individually
  - a notable that affects no equipped skill shows a grey "0 skills"
  - recommended runes (3 stars) per skill in the picker

---

## 11. Example builds

| # | Build | Card | Skills | Runes (key ones) | Tree / keystones | Birthright | Gear | In a fight | Weakness |
|---|---|---|---|---|---|---|---|---|---|
| 1 | **Iron Wall** | S&S Viking | Iron Guard, Breaker Slam, Rampart, Intercept | Slam: Provoke + Crack Armour + Wide Stroke; Rampart: Shared Ink; Guard: Brush Shield | N + NE, Rooted Mountain, Martyr's Thread | Blood Price (over Ink by 4) | heavy armour, HP | stands in the pack, wide grey slam rings, enemies glued to them, allies take little | low damage; blight DoT and ranged bosses wear it down |
| 2 | **Storm Cleaver** | GS Human | Reaping Arc, Crater Leap, Ground Splitter, Battle Trance | Arc: Static + Exploit + Wide Stroke; Leap: Aftershock + Stagger; Splitter: Storm Ink + Fork (+ Versatile: Pierce in Shape too) | E + NE, Heavy Brush | Versatile | ATK, crit damage | violet forking fissures, double-ring leaps, staggered packs eaten by the arc | slow cooldowns; lone bosses with storm resist |
| 3 | **Splinter Rain** | LB Elf | Rapid Fire, Arrow Rain, Scatter Shot, Mending Ink | Rapid Fire: Fork + Venom + Quick Hand; Rain: Lingering Ink + Venom; Mending: Shared Ink | S + SW, Withering Line, Stillness (pinned on a ledge) | Living Ink (Ward free) | ATK speed, effect accuracy | pinned archer, green poison pools, stacking numbers ramp | short waves and poison-immune enemies; ramp time |
| 4 | **Frost Lattice** | Magic Runeborn | Frost Lance, Repulse Nova, Chain Spark (triggered), Ink Ward | Lance: Pierce + Frostbite + Echo; Chain Spark: Spark on Crit + Frost Ink + Chain; Nova: Narrow Stroke | W + centre, One Color (frost), Bound Echoes | Glyphbound (Chain Spark also castable) | crit chance | blue lances pierce lines, frozen packs, frequent crit-triggered chain sparks | freeze-immune bosses; low HP |
| 5 | **Lantern Keeper** | Magic Elf | Warding Veil, Mending Ink, Rally Cry, Starfall | Veil: Shared Ink + Clear Water; Rally: Relay; Starfall: Opening Stroke + Dull Edge | NW, Open Hand | Living Ink | HP, effect resist | back line, white ink shields wash over the squad, relay lines to allies' big skills | kills slowly; useless if allies have no damage |
| 6 | **Glass Hunter** | LB Human | Heartseeker, Pinning Shot, Snare Glyph (triggered), Vault Shot | Heartseeker: Keen Eye + Deep Cut + Hunter's Ink + Giant Slayer (4th socket); Snare: Spark on Crit + Burst Tip | S + SE + centre, Glass Scroll, Last Light | Versatile (Keen + Deep both in Power) | crit chance and damage | huge single shots on the boss, crit-triggered snares lock adds | very fragile; divers and AoE bursts kill it |

Squad example: Iron Wall + Storm Cleaver + Frost Lattice.
- Taunt and cluster come from the S&S.
- Stagger and the payoff come from the GS.
- Freeze and crit triggers come from the Magic.
- Three races give the alliance bonus.

---

## 12. Fate of today's systems

| System | Fate |
|---|---|
| 16 class skills | **Kept**, re-expressed as delivery components (Phase 0) with tags. Hidden stat keys (`pierce`, `repeat`, `projectile_count`...) become rune effects and natives. |
| Class tree T1/T2 skill upgrades (Triple Orb vs Echo Orb etc.) | **Retired.** The behaviours move into runes (Volley, Echo, Wide/Narrow Stroke, Aftershock, remote origin = native of Starfall). |
| 33 tree `mechanic`s | About 12 become notables or keystones (e.g. `weave_rhythm` becomes a Tempo notable, `deadeye` part of The Hunt, `overcharge` an Energy notable). About 10 become runes. The rest are retired. A mapping table is due in Phase 2. |
| Class signature (Bulwark, cleave, Hunter's Mark) | **Kept** as class identity. |
| Race passives (16 cells) | **Retired**, replaced by Birthright (4). Strong cells are re-homed: Archmage becomes a W notable, Blood Rite becomes the Blood Ink keystone, Runeborn charges become Glyphbound, and Bloomcaster becomes a Ward notable. |
| Race ultimates, gauge, race synergy, alliance | **Kept unchanged.** |
| Race weapon set step | Now targets the **ultimate** cell (scale +10% plus a per-class tweak) instead of the retired passive. |
| Combo states | **Kept.** They are now set by tags and statuses (any `control` hit sets stagger, pull sets cluster, Hunter's Ink and the LB signature set mark, launch sets airborne, sunder sets sunder). The 16 skills keep their authored payoffs, and new skills get one each. The Exploit rune is the generic payoff. |
| Combo capstone (tree) | **Retired** (refunded). |
| Current per-card tree (class/race/combo branches) | Replaced by the round tree. **All points are refunded** and card levels and XP are kept. The class reset gold paid in the last 30 days is returned as gold. A one-tap "recommended path" is offered on first open. |
| Items, refine, sets, boss procs, relic socket | **Kept.** Phase 3 adds increased-% and resist affixes. Boss procs run through the new events. |
| Statuses | Kept. Shock is renamed snare, and chill, freeze and the new shock are added. DoTs move to hit-scaled values (§8.4). |

---

## 13. Phased delivery

| Phase | Scope | Size (agent-weeks, rough) | Exit proof |
|---|---|---|---|
| **0 Foundations** | Unify damage paths A-D into one `DamagePacket` pipeline with types, an increased/more aggregator, conversion and resist (all physical, resist 0). Skill tags on 16 skills. Composable delivery components replacing the 14 `kind`s. Skill projectiles routed through `logic/projectiles.gd` (fork/chain/return fields). New events (crit, ailment_applied, ally_cast). Per-modifier damage logging. | 3-4 | **Replays bit-identical** to today across the 3 wave-mode seeds and the existing test suite (same pass/fail list as baseline). |
| **1 Offline prototype** | Skill pool (16 + one new per class + 2 shared = 22). Runes: Shape 5, Affliction 4, Power 4, Tempo 2, Trigger 2, Element 2 (19). Ink budget. 60-node tree with 6 keystones. Generic scoring pilot. Minimal build screen and after-fight table. Practice yard. Elements on goblin waves. | 4-5 | Generic pilot win rate within 5 points of the hand-rule pilot on wave mode (scripted sim baseline). Boss plays and reads rune behaviour on a phone screen. |
| **2 v1 content** | All 31 skills, 59 runes, 210-node tree, 14 keystones, Birthrights, monster resists per family, blank/carve/fuse, drops, phone UI polish, rune preview clips, save migration. | 5-7 | All data validated at load. Tests lock rune ranges. After-fight shows no always-dead rune in sims. |
| **3 Online** | `skill_net` v2 (multi-cast, rune visual ids), `build_save` command (skills, runes, tree) server-validated, rune inventory server-side, rooms run the generic pilot, pin online (`docs/tech/pin_online_todo.md`), gear affixes. | 3-4 | Room replay equals offline sim for the same seed and inputs. |
| **4 Later** | Ink Familiar (summon), tree Seal sockets, optional Paths (ascendancy-like), more runes and skills as data. | - | - |

Riskiest assumptions, to prove in Phase 0-1:
1. **The generic shape-scoring pilot plays as well as the hand rules.** If not, the per-skill overrides grow back.
2. **Players can read rune behaviour** in a 3-card fight on a landscape phone. This depends on VFX differentiation (tint and geometry) and the after-fight table.
3. **The pipeline unification keeps determinism** and today's balance (bit-identical replays).
4. **Combinatorial blow-ups** (Volley + Echo + Chain + trigger loops). These need caps (max hits per cast 24, triggered casts never trigger other triggers) and sim checks.
5. **Web performance** with many projectiles and pools. Tech-artist budget: projectile count per card capped at 12 alive.
6. **The round tree is usable on a phone** (two zoom levels, auto-path).
7. **The art cost of shared skills** (3 generic clips x 4 classes) and 15 new VFX.

---

## 14. Decisions for Boss

| # | Question | Options | Recommendation and why |
|---|---|---|---|
| 1 | What "rune" means | (a) skill modifiers (b) gear socketables (c) both | **(a)** Runes go into skills, which is where behaviour lives and what the player sees. Runeborn's counter is renamed "Glyphs" in UI text only. No gear socketables in v1, and the relic socket stays. |
| 2 | Skill pool per card | (a) class pool only (b) skills from weapon (c) class pool + shared pool | **(c)** Class = weapon = animation set, so (b) only renames it. The shared pool gives cross-class freedom without new weapon types. |
| 3 | Active slots | (a) stay 4 (b) 5-6 | **(a) 4.** The input byte is unchanged and the pilot scoring stays light. Triggered skills add depth without slots. Only `skill_net` gets a v2 bump (Phase 3). |
| 4 | Tree scope; race nodes and combo capstone | (a) one allocation per profile (b) same graph, per-card points | **(b)** Each card has its own level and role. Race nodes become Birthright plus re-homed notables. The combo capstone is retired (combo states stay). |
| 5 | Keep race ultimates, passives, combos | keep all / replace some | Keep ultimates, gauge, synergy and combo states. **Replace race passives (16 cells) with 4 Birthrights**, because there are too many layers otherwise and the cells don't touch the new system. |
| 6 | Damage types | (a) untyped + tags (b) 4 elements + physical | **(b)** physical, fire, frost, storm, blight, with family resists. This gives zones identity and a reason to change builds. Phase 0 ships everything as physical, so there is no balance shock. |
| 7 | Player agency | (a) pilot only (b) per-skill chips (c) scripting | **(b)** Auto/Save/Spam per skill plus 2 card toggles. This is enough agency for a phone, and pin stays. |
| 8 | Respec and migration | paid / free; refund | **Free respec in camp.** Refund all old tree points, keep levels, return recent reset gold, and offer a recommended path. Free respec is the main fix for PoE's pain point and suits experimentation. |
| 9 | Online timing | same release / solo first | **Solo first, online in Phase 3.** Data is server-validatable from day 1, so there is no rework. |
| 10 (new) | Ink budget scope | per card / per squad | **Per card.** Cards rotate in and out of squads, and a squad budget would make swapping a card break the other two. |
| 11 (new) | Rune acquisition | random drops / carve blanks | **Carve blanks** (choose from a menu) plus fuse. Choice instead of RNG is better for a small audience and for testing. |
| 12 (new) | Ascendancy-like subclass | v1 / later / never | **Later (Phase 4, optional).** Race Birthright is v1's rule-breaker, so we avoid a 4th axis on the phone UI. |
| 13 (new) | Level cap 25 and tree points | keep 25 / raise | **Keep 25** (34 points). Raise the cap only with a new zone, and the tree has room for that. |
| 14 (new) | Triggered damage penalty | none / -20% | **-20% built in**, plus the Energy throttle. Triggers are free casts, and without a tax they would beat manual skills. |
