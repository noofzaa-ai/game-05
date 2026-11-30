# Research: Path of Exile 2 build depth, and what transfers to zorx

Status: research input for zorx skill/rune/passive-tree design. Written 2026-11-30.
Scope: mechanics and structure only. We do not copy PoE2 names, art, text or content into zorx.

**Version warning.** The live game is Early Access **0.5.5**. PoE2 **1.0 ships 2026-12-11** with a reworked passive tree and support-gem rebalance, previewed at ExileCon but not yet final ([expcarry 1.0 rework](https://expcarry.com/poe-2-1-0-support-gem-rework), [outputlag](https://outputlag.com/news/path-of-exile-2-1-0-rebuilds-the-passive-tree-with-around-60-jewel-sockets-and-reworks-support-gems/)). Numbers below are from 0.3–0.5.x unless marked. poe2wiki.net blocks automated readers, so the main sources are official patch notes, poe2db.tw (datamined) and established guide sites. Treat exact percentages as illustrations, not as current values.

Legend: **[official]** GGG patch notes or announcements. **[data]** poe2db datamine. **[guide]** third-party guide. **[?]** uncertain or sources disagree.

---

## 1. Skill gems (the active skills)

| Aspect | How PoE2 does it | Source |
|---|---|---|
| Obtaining | Skills come from **Uncut Skill Gems**, which drop at the area level. You "cut" one into **any** skill whose tier is at or below the gem's level, so the player chooses from a menu rather than hoping for a specific drop. Uncut Spirit Gems do the same for persistent skills, and Uncut Support Gems create any support of that tier or lower. | [guides-factory (0.5)](https://guides-factory.com/guides/poe2-skill-gems-guide) [guide] |
| Levels / tiers | There is no gem XP. You level a gem by spending a higher-level uncut gem on it. The max level is 20, and level, attribute requirement and cost rise together. A skill's tier (I, III, V…) is the minimum uncut level needed to cut it, so stronger skills unlock later. | same [guide] |
| Skill count | poe2db lists about **421** skill gems, including item-granted and passive-granted skills. | [poe2db Skill Gems](https://poe2db.tw/us/Skill_Gems) [data] |
| Equipped limit | 9 skill gems by default, and a few sources add +1. Since 0.3.0 you cannot socket two copies of the same skill gem in the main slots. | [guides-factory](https://guides-factory.com/guides/poe2-skill-gems-guide), [0.3.0 notes](https://www.pathofexile.com/forum/view-thread/3826682) [official] |
| Categories | Attacks, spells, minions, warcries, marks/curses, movement, **persistent buffs** (heralds, auras, permanent minions) and **meta gems**. | [expcarry gems guide](https://expcarry.com/poe-2-skill-gems-support-gems-guide) [guide] |
| Weapon requirement | Attack skills belong to a weapon family (bow, crossbow, mace, quarterstaff, spear…). The skill only works if a matching weapon is in the **active weapon set**, and swapping to the wrong set disables it. Skills are grouped by weapon in the database, so the weapon you choose effectively selects your skill pool. | [expcarry](https://expcarry.com/poe-2-skill-gems-support-gems-guide), [poe2db](https://poe2db.tw/us/Skill_Gems) |
| Spirit | Spirit is a separate resource used **only for reservation**: buffs, auras, heralds, triggers and permanent minions reserve part of it for as long as they are on. You start with 0 and get 100 from three campaign quests (+30/+30/+40), plus more from sceptres, body armour, amulets and ascendancy. Buffs granted by items or ascendancy reserve nothing. Supports multiply reservation, so a fully supported aura can cost more than you have. | [guides-factory](https://guides-factory.com/guides/poe2-skill-gems-guide) [guide] |
| Meta gems (triggers) | A meta gem holds other skills and fires them when a condition is met. Examples are **Cast on Critical**, **Cast on Elemental Ailment** (three gems merged into this one in 0.3.0), **Cast on Dodge**, **Cast on Minion Death** and Cast on Block, plus "Invocations" that you activate manually once they hold enough Energy. You cannot put a meta gem inside another meta gem. | [poe2db](https://poe2db.tw/us/Skill_Gems), [0.3.0 notes](https://www.pathofexile.com/forum/view-thread/3826682), [expcarry](https://expcarry.com/poe-2-skill-gems-support-gems-guide) |
| Energy model | The meta gem gains Energy from its condition and fires every socketed spell when the bar is full. Example: crits grant Energy scaled by the target's "power", and Cast on Dodge grants 2 per metre rolled. The **maximum Energy scales with the socketed spell's cast time** ("10 max Energy per 0.1 s of base cast time"), so slow, heavy spells trigger less often, which works as a self-balancing throttle. Minion crits do not count. These gems reserve 30–100 Spirit. | [stratlore CoC](https://poe2.stratlore.com/en/skills/cast-on-critical-strike/), [game8 Cast on Dodge](https://game8.co/games/Path-of-Exile-2/archives/491237), [exiledb CoMD](https://exiledb.com/gems/cast-on-minion-death) [guide]; exact Spirit numbers [?] |
| Tags | Each skill carries tags such as Attack, Spell, Projectile, AoE, Duration, Minion, Persistent, Fire and Slam. Tags are "the first compatibility check, not the final answer": a support's wording can still exclude skills, for example "skills you use yourself" or "cannot support Persistent skills". | [expcarry](https://expcarry.com/poe-2-skill-gems-support-gems-guide) [guide] |

---

## 2. Support gems (modifying a skill)

### 2.1 Structure

| Rule | Detail | Source |
|---|---|---|
| Sockets live on the skill, not on gear | Every skill gem has its own linked support sockets. This replaced PoE1, where links were on gear. Commonly cited reasons are less gear lock-in, easier gear swaps while levelling, and several fully linked skills instead of one main skill. GGG called it "more user friendly" without reducing options (reported secondhand). | [PoE wiki fandom](https://pathofexile.fandom.com/wiki/Path_of_Exile_2), [PC Gamer via Yahoo](https://tech.yahoo.com/general/articles/path-exile-2-pushes-action-235124462.html) [guide/?] |
| Socket count | A gem starts with **2** sockets. Lesser, Greater and Perfect Jeweller's Orbs **set** the count to 3, 4 or 5 (they have done so since 0.2.0, so order doesn't matter). The maximum is 5, and corruption can exceed it. Passive-granted skills gain sockets with character level instead: 3 at level 36, 4 at 64, 5 at 90. | [guides-factory](https://guides-factory.com/guides/poe2-skill-gems-guide), [expcarry](https://expcarry.com/poe-2-skill-gems-support-gems-guide) |
| Copy rule (history) | Before 0.3.0 you could use **one copy of each support across the whole character**. 0.3.0 removed this. GGG's reason: "We didn't want builds to become just using the same 5 most powerful supports on every skill", but the limit itself was "one of the major issues". | [0.3.0 notes](https://www.pathofexile.com/forum/view-thread/3826682) [official] |
| Copy rule (now) | You can use any number of copies of a support. A single skill cannot hold two supports of the **same category**, so tier I and tier II of the same gem compete. **Lineage** supports and Spirit-adding supports are still limited to one copy per character. | [guides-factory](https://guides-factory.com/guides/poe2-skill-gems-guide) [guide] |
| Attribute capacity | Supports come in Str (red), Dex (green) and Int (blue). **Every 5 points of an attribute pays for one support of that colour across the whole character.** For example, 20/40/30 Str/Dex/Int gives 4/8/6 supports. Since 0.3.0, a support you can't afford is disabled on its own and the skill keeps working. | [guides-factory](https://guides-factory.com/guides/poe2-skill-gems-guide), [0.3.0 notes](https://www.pathofexile.com/forum/view-thread/3826682) |
| Cost | Each support carries a cost multiplier (e.g. 110%, 120%, 150%), and they compound. One example went from 142 to 463 mana after several supports. Efficiency-type supports pull it back down. On persistent skills the multiplier raises Spirit reservation instead. | [onlyfarms glossary](https://onlyfarms.gg/wiki/path-of-exile-2/support-gems-glossary), [guides-factory](https://guides-factory.com/guides/poe2-skill-gems-guide) |
| Tiers | Since 0.3.0 many supports have tiers I, II and III that unlock as you progress. A higher tier can change the mechanic, not just the numbers. Example: Fire Penetration I penetrates 30%, while tier II **ignores** fire resistance entirely. | [0.3.0 notes](https://www.pathofexile.com/forum/view-thread/3826682), [onlyfarms](https://onlyfarms.gg/wiki/path-of-exile-2/support-gems-glossary) |
| Lineage supports | Stronger, endgame-only supports (40 added in 0.3.0, more in 0.5.0). They can't be cut, you can only use one of each, and they often bend a rule. Example: a spell echoes three times but gains a 5 s cooldown. | [0.3.0 notes](https://www.pathofexile.com/forum/view-thread/3826682), [onlyfarms](https://onlyfarms.gg/wiki/path-of-exile-2/support-gems-glossary) |
| Count | poe2db lists about **558** support entries, counting every tier separately. Unique concepts are far fewer [?]. | [poe2db Support Gems](https://poe2db.tw/us/Support_Gems) [data] |
| 1.0 direction | Damage-dealing supports will **adapt** to attack or spell scaling depending on the skill. The three penetration gems merge into one, and Chain loses its first-hit penalty. The goal is to stop supports being traps when they scale from stats the build doesn't invest in. **Preview only.** | [expcarry 1.0](https://expcarry.com/poe-2-1-0-support-gem-rework) [?] |

### 2.2 Support categories (mechanics, 2–3 examples each)

| Category | What it does | Examples (effect / price) | Sources |
|---|---|---|---|
| Pure "more damage" | Multiplies a slice of damage, usually with a restriction | Brutality: more physical, but deals no elemental or chaos damage. Controlled Destruction: ~25% more hit damage, but **cannot crit**. | [hardcoregamer list](https://hardcoregamer.com/path-of-exile-2/all-support-gems/), [game8](https://game8.co/games/Path-of-Exile-2/archives/488702) [values ?] |
| Crit shaping | Trades crit chance against crit damage | Supercritical: +100% crit damage bonus, 20% less crit chance. Pinpoint Critical: 60% more crit chance, 30% less crit bonus. Inexorable Critical: crit chance ramps every second and resets when the skill crits. | [onlyfarms](https://onlyfarms.gg/wiki/path-of-exile-2/support-gems-glossary) |
| Projectile behaviour | **Changes the skill's geometry** | Fork: projectiles split, 30% less damage after forking. Chain: bounces to more targets. Pierce I–III. Multishot I/II (extra projectiles). | [onlyfarms](https://onlyfarms.gg/wiki/path-of-exile-2/support-gems-glossary), [poe2db](https://poe2db.tw/us/Support_Gems) |
| Area | Trades size against density | Concentrated Area: more area damage, much smaller area. Magnified Area: more area. | [hardcoregamer](https://hardcoregamer.com/path-of-exile-2/all-support-gems/) [values ?] |
| Element / conversion | Changes what the skill counts as, which changes what scales it | Fire/Cold/Lightning **Attunement** (renamed from Infusion in 0.3.0). Frostfire, Stormfire. Penetration I/II. | [0.3.0 notes](https://www.pathofexile.com/forum/view-thread/3826682), [poe2db](https://poe2db.tw/us/Support_Gems) |
| Ailments / debuffs | Adds a status or debuff payload | Ignite, Bleed I–IV, Impale (but then **this** skill can't consume Impale, so a second skill has to), Mark for Death (break armour). | [onlyfarms](https://onlyfarms.gg/wiki/path-of-exile-2/support-gems-glossary), [poe2db](https://poe2db.tw/us/Support_Gems) |
| Repeat / tempo | Changes when and how often the skill fires | Spell Echo: repeats once, 30% less cast speed, can't support triggered skills. Lineage version: echoes 3 times plus a cooldown. Rapid Attacks: +attack speed. | [onlyfarms](https://onlyfarms.gg/wiki/path-of-exile-2/support-gems-glossary) |
| Cost / resource | Changes what the skill costs | Lifetap: pay life instead of mana, not allowed on Spirit skills. Efficiency-type supports reduce cost. | [onlyfarms](https://onlyfarms.gg/wiki/path-of-exile-2/support-gems-glossary) |
| Trigger enablers | Change how a meta gem generates Energy | Boundless Energy I/II: faster Energy gain. Energy Retention. | [stratlore](https://poe2.stratlore.com/en/skills/cast-on-critical-strike/) |
| Minion | Scale summons | Minion Mastery: +1 level to minion skills. A lineage support gives more damage for each different command skill used recently. | [onlyfarms](https://onlyfarms.gg/wiki/path-of-exile-2/support-gems-glossary) |
| Weapon-family themed | Supports grouped by weapon fantasy | Mace: Armour Break, Execute, Aftershock. Spear: Impale, Caltrops. Crossbow: Ammo Conservation. | [poe2db](https://poe2db.tw/us/Support_Gems) |

**Behaviour-changing vs number supports.** Fork, Chain, Pierce, Multishot, Echo, Impale and the Cast-on-X triggers change *what the skill does* (shape, target count, timing, who consumes a debuff). Brutality, Controlled Destruction, Supercritical and Rapid Attacks change *how much*. Nearly every strong number support pays with a restriction such as "cannot crit" or "deals no elemental", which is what gives the choice its tension.

---

## 3. Runes and other socketables ("Augments")

| Aspect | Detail | Source |
|---|---|---|
| What they are | They are **socketed into gear, not into skills**. They add stat modifiers to the item. Patch 0.4.0 renamed Socketables to *Augments*, Rune Sockets to *Augment Sockets* and Talismans to *Idols* (names only). | [maxroll runes](https://maxroll.gg/poe2/resources/runes-and-soul-cores) |
| Same rune, different effect per slot | One rune gives a different stat depending on the item type. Desert Rune: martial weapon gets "adds 7–11 fire damage", wand/staff gets "8% of damage as extra fire", armour gets "+14% fire res". Body Rune: life leech / +40 ES / +45 life. Iron Rune: +16% phys / +25% spell damage / +16% defences. | [poe2db Runes](https://poe2db.tw/us/Runes) [data] |
| Count / tiers | About **64** rune items. Most families come in 4 tiers (Lesser, normal, Greater, Perfect; level requirements 15/30/50 above Lesser). Three of a kind upgrade at the bench, and a Masterwork Rune upgrades one already socketed. Maxroll lists only 3 tiers [?, likely older]. | [poe2db](https://poe2db.tw/us/Runes), [maxroll](https://maxroll.gg/poe2/resources/runes-and-soul-cores) |
| Soul Cores | Rare and stronger than runes, with effects runes don't offer (ailment scaling, large flat damage). Most are limited to one per character. | [maxroll](https://maxroll.gg/poe2/resources/runes-and-soul-cores) |
| Idols (was Talismans) | Conditional buffs, each restricted to particular gear slots, mostly one per character. | [maxroll](https://maxroll.gg/poe2/resources/runes-and-soul-cores) |
| Ancient augments | One per character, with effects that change per slot. | [maxroll](https://maxroll.gg/poe2/resources/runes-and-soul-cores) |
| Sockets on gear | Fixed caps: body armour and 2-handed weapons get 2, other weapons and armour get 1, jewellery normally 0. A martial build reaches about 7 in total. Artificer's Orbs (10 shards) add a socket, and corruption can exceed the cap. | [maxroll](https://maxroll.gg/poe2/resources/runes-and-soul-cores), [game8 sockets](https://game8.co/games/Path-of-Exile-2/archives/489096) |
| Permanence | Augments can't be removed normally, and socketing a new one destroys the old. An Orb of Extraction saves the augment but destroys the item. | [maxroll](https://maxroll.gg/poe2/resources/runes-and-soul-cores) |
| Quality | Little documented. A rune's increased physical damage stacks with the weapon's local physical mods and quality. Gem quality (Gemcutter's Prism, max 20%) is separate. [?] | [maxroll](https://maxroll.gg/poe2/resources/runes-and-soul-cores), [guides-factory](https://guides-factory.com/guides/poe2-skill-gems-guide) |

Takeaway: in PoE2, "runes" are a **gear-tuning layer** made of small, readable, slot-aware stats, with rare "one per character" pieces at the top. They are not part of the skill system.

---

## 4. Passive tree and ascendancy

| Aspect | Detail | Source |
|---|---|---|
| Shared tree | **All classes share one tree.** The class only decides where you start, and no node is locked to a class. | [poe2source passive tree (0.5.4)](https://poe2source.com/learn/poe2/foundations/passive-tree) |
| Size | Counts differ by method. Datamined planners give about **4,087–4,524** nodes: 33 keystones, 968 notables, about 2,800–3,000 small nodes, about 293 attribute nodes and 12 jewel sockets. Older press cites "1,500+" and Wikipedia "2,000" [?]. 1.0 adds about 60 jewel sockets inside clusters, up from 18. | [metabot/poe2ref via search](https://poe2ref.com/passive-tree), [outputlag 1.0](https://outputlag.com/news/path-of-exile-2-1-0-rebuilds-the-passive-tree-with-around-60-jewel-sockets-and-reworks-support-gems/) |
| Points | **123** in total: 99 from levels and 24 from quests. A build therefore takes roughly 3% of the tree. | [afktimes/stratlore via search](https://afktimes.com/en/path-of-exile-2/guides/passive-skill-tree-guide/) [guide] |
| Node types | Attribute travel nodes give **+5 to an attribute you pick** (str, dex or int) when you allocate them. Small nodes give modest stats. Notables give bigger themed bonuses. Keystones change a rule and always carry a drawback. | [poe2source](https://poe2source.com/learn/poe2/foundations/passive-tree) |
| Weapon-set points | Up to 24 points can be tied to Weapon Set 1 or 2, and the nodes switch on or off when you swap weapons. They can't be tied to keystones or jewel sockets. Most sources say they are **converted** regular points, not extra ones. | [poe2source](https://poe2source.com/learn/poe2/foundations/passive-tree) |
| Respec | Each refunded node costs gold at an NPC, and the price rises with level (about 2.9k gold per node at level 80). Re-choosing an attribute node costs half. There are no respec orbs. **Ascendancy cannot be changed.** | [poe2source](https://poe2source.com/learn/poe2/foundations/passive-tree), [PCGamesN interview](https://www.pcgamesn.com/path-of-exile-2/interview-exilecon-2026-death-recap-build-permanence) |
| Ascendancy | 8 classes and 22 ascendancies in 0.5.5, with 2–3 per class. 1.0 has 10 classes and 26 ascendancies. Each character has one ascendancy, a small separate tree and **8 points** earned 2 at a time from trials. | [timesaver 0.5.5](https://timesaver.gg/blog/poe2-all-ascendancies-explained-0-5-5), [search: 1.0 press](https://nextlevelguides.app/path-of-exile-2/ascendancies/) |

### Keystone examples (0.5.x; 33 total, effects paraphrased from [poe2db Keystone](https://poe2db.tw/us/Keystone))

| Keystone (PoE2 name, reference only) | Gain | Price | Design pattern |
|---|---|---|---|
| Resolute Technique | Accuracy doubled | Can never crit | Removes a random axis |
| Chaos Inoculation | Immune to chaos damage and bleeding | Max life = 1 | Swaps your defence layer |
| Avatar of Fire | 75% of damage becomes fire | Deals no non-fire damage | Forces an element identity |
| Blood Magic | No mana to manage | Skills cost life | Resource swap |
| Eldritch Battery | Energy shield becomes mana | Mana costs double | Resource swap |
| Iron Reflexes | Evasion becomes armour | Loses evasion | Converts one stat into another |
| Pain Attunement | +30% crit bonus at low life | -30% at full life | Conditional / risk |
| Whispers of Doom | +1 curse | Curses activate 2x slower | Capacity vs speed |
| Ancestral Bond | Double totem cap | Each totem reserves 75 Spirit | Count vs resource |
| Trusted Kinship | Two companions | Other skills' reservation is worse | Specialise in minions |
| Necromantic Talisman | Amulet stats go to your minions | You lose them | Redirects stats |
| Heartstopper | 50% less damage-over-time for the first second | 50% more after that | Timing trade |
| Wildsurge Incantation | Storm/plant spells: 50% more damage, 50% less cost | 75% less duration | Burst vs uptime |
| Resonance | Rotates charge types | (lateral) | Rule rewire, no loss |

1.0 adds at least Withering Disintegration, Arcane Archer and a "Darkness" keystone, which moves from an ascendancy onto the tree ([maxroll 1.0](https://maxroll.gg/poe2/news/everything-new-in-path-of-exile-2-1-0), [aoeah](https://www.aoeah.com/news/4932--poe-2-10-passive-tree-changes-new-keystones--notables)).

### Ascendancy identity nodes (examples; values from guides, possibly outdated)

- **Gemling Legionnaire** is built around gems. It has gained +2 levels to skills of a chosen attribute, extra skill slots, and (in early access) the right to use the same support twice ([fextralife](https://pathofexile2.wiki.fextralife.com/Implanted_Gems), [maxroll](https://maxroll.gg/poe2/news/all-ascendancy-nodes-revealed)). This is an ascendancy that **breaks the skill system's own rules**.
- **Chronomancer**: 33% chance for a skill not to use its cooldown, plus a granted time skill ([maxroll](https://maxroll.gg/poe2/news/all-ascendancy-nodes-revealed)).
- **Titan**: 15% more maximum life, a flat identity statement ([maxroll](https://maxroll.gg/poe2/news/all-ascendancy-nodes-revealed)).
- **Deadeye**: pick projectile damage that scales either up close or with distance ([fextralife Deadeye](https://pathofexile2.wiki.fextralife.com/Deadeye)). This is a "choose one of two" node.
- **Infernalist**: demon form and a hellhound companion ([timesaver](https://timesaver.gg/blog/poe2-all-ascendancies-explained-0-5-5)). The ascendancy grants whole skills.

---

## 5. What makes it deep, and what hurts

**Interaction layers.** A build multiplies together: skill (base behaviour and tags) × supports (shape, payload, tempo) × passive tree (scaling and keystone rule changes) × gear and augments (flat stats, sockets, uniques) × ascendancy (identity and rule-breakers) × meta triggers (skills firing other skills). Depth comes from the **multiplication**, and it is clearest when one layer changes a rule that another layer depends on. Examples: a keystone converting damage to fire makes every fire support better, and Impale makes one skill apply a debuff that a second skill has to consume.

**What players and devs value**
- Several linked skills instead of one main skill, which was the motivation for moving sockets onto gems ([fandom](https://pathofexile.fandom.com/wiki/Path_of_Exile_2)).
- Restrictions that force variety. GGG explicitly did not want "the same 5 most powerful supports on every skill" ([0.3.0](https://www.pathofexile.com/forum/view-thread/3826682)).
- Builds strong *with* gear but not *without* it. Rogers says builds that trivialise the game without good items get nerfed ([VGTimes](https://vgtimes.com/vgtimes-interviews/175343-poe-2-director-interview-what-angered-h-im-in-diablo-4.html)).
- "Build permanence": respec is for adapting slowly, not for switching builds, although GGG has softened this over time ([PCGamesN](https://www.pcgamesn.com/path-of-exile-2/interview-exilecon-2026-death-recap-build-permanence)).

**Common complaints**
- **Respec pain.** Refunding one point can cost more than a rare item sells for, and respec cost is cited in negative reviews ([Steam](https://steamcommunity.com/app/2694490/discussions/0/598525613283785828)). Ascendancy choice is permanent, so one wrong pick means a new character.
- **Trap supports.** Gems that fit a socket but scale from stats the build ignores. This is exactly what 1.0's adaptive damage types try to fix ([expcarry](https://expcarry.com/poe-2-1-0-support-gem-rework)).
- **Hidden math.** Triggers depend on monster "power" and on cast time, which tooltips don't explain well ([sportskeeda](https://www.sportskeeda.com/mmo/path-exile-2-triggered-metagem-nerf-explained-cast-freeze)). The difference between "increased" and "more" has to be taught by guides.
- **Cost stacking.** Five supports can triple a skill's cost.
- **Constant rule churn.** The copy rule, rune tiers and names have all changed between patches, as this report's own sources show.
- **Gear-gated difficulty.** One critique: once the difficulty is solved, gear stops mattering ([forum](https://www.pathofexile.com/forum/view-thread/3928605)) [opinion].

**Readability tools PoE2 relies on.** Recommended-support lists, which GGG reworked for 1.0. An "All Valid" filter that shows only compatible supports. Supports you can't afford are disabled individually instead of breaking the whole skill.

---

## 6. Lessons from low-input / auto-battle build games

**Last Epoch: one tree per skill.** Each equipped skill (up to 5, matching the action bar) gets its own small specialisation tree. The skill levels to 20 and gains one point per level, and those nodes reshape it, for example turning a projectile into a nova. Removing a point lowers the skill's level, and newly specialised skills catch up quickly. This is separate from the class passive tree ([maxroll LE](https://maxroll.gg/last-epoch/resources/passives-and-skills), [LE support](https://support.lastepoch.com/hc/en-us/articles/46363203944859-Skill-Specialization)). *For zorx:* per-card "branch" trees are the most readable way to get "free skill branching". Each node can be a visible change in behaviour, and cheap, gradual respec avoids PoE's respec pain.

**Vampire Survivors: evolutions.** The player only picks items, and the weapons fire themselves. An evolution needs the weapon at max level, a specific passive item (usually at any level) and a chest opened after minute 10 ([VS wiki](https://vampire.survivors.wiki/w/Evolution), [twinfinite](https://twinfinite.net/guides/vampire-survivors-evolution-chart/)). *For zorx:* a hidden-but-discoverable "A + B = transformed C" recipe creates a goal and a reveal with no input during the fight. It suits a 3-card squad well, for example "card skill at max rank + a matching rune = an evolved skill".

**Backpack Battles: spatial adjacency.** Fights are automatic, and all the agency happens in arranging the backpack. Adjacent compatible items show a glowing line and fuse after the next fight, some items buff neighbouring slots, and some recipes accept "any item with the Fire tag" ([dood.gg](https://dood.gg/en/backpack-battles/guides/crafting/), [hardcoregamer](https://hardcoregamer.com/backpack-battles-recipes-and-analysis/)). *For zorx:* **tag-based** synergy ("any fire rune") scales better than a fixed list of recipes. Visible link lines teach synergy before the fight, and a formation or slot position can itself be part of the build.

**TFT augments.** Three times per game the player picks 1 of 3 augments, each from a single tier (Silver, Gold or Prismatic, with odds tuned by stage), and can reroll ([tftodds](https://tftodds.com/augments/augments-distribution), [senseos](https://senseos.gg/guides/tft/how-augments-work/)). *For zorx:* a small number of high-impact "1 of 3" choices create run-to-run variety and a story for each run. Tier signals power and risk, and offering choices adapted to the current board prevents dead picks.

**Hades boons.** Gods offer 1 of 3 boons. **Duo** boons appear only if you already hold specific boons from two gods, and Legendaries need specific earlier boons ([hadesguides](https://hadesguides.com/hades/guides/legendary-duo-boons), [fextralife](https://hades.wiki.fextralife.com/Boons)). *For zorx:* "unlocked by prerequisites" synergy cards reward committing to a direction. A clear prerequisite list on the card avoids the hidden-requirement frustration Hades II players report.

**Diablo 4: skill tree vs Paragon.** The skill tree picks skills, their upgrades and one "Key Passive". Paragon boards add mostly stats, with one Legendary node per board and a Glyph socket that boosts nodes within a radius. In Vessel of Hatred the board limit became 5 so that each pick could carry more power ([game8 paragon](https://game8.co/games/Diablo-4/archives/410512), [senseos D4](https://senseos.gg/guides/diablo-4/diablo-4-paragon-and-glyphs/)). *For zorx:* keep "what my card does" (skills and branches) separate from "how strong it is" (stat tree). Radius-glyph sockets are a neat way to make *where* you path on a round tree matter. Fewer, stronger nodes read better than many +1% nodes.

---

## Numbers at a glance (PoE2 0.5.x unless noted)

| Thing | Number | Source |
|---|---|---|
| Skill gems in data | ~421 entries | [poe2db](https://poe2db.tw/us/Skill_Gems) |
| Support gem entries (all tiers) | ~558 | [poe2db](https://poe2db.tw/us/Support_Gems) |
| Equipped skill slots | 9 (+1 from some sources) | [guides-factory](https://guides-factory.com/guides/poe2-skill-gems-guide) |
| Support sockets per skill | 2 base, 5 max (orbs set 3/4/5) | same |
| Supports per attribute | 1 per 5 points of Str/Dex/Int | same |
| Gem max level | 20 | same |
| Lineage supports added in 0.3.0 | 40 | [0.3.0](https://www.pathofexile.com/forum/view-thread/3826682) |
| Spirit from quests | 100 (30+30+40) | [guides-factory](https://guides-factory.com/guides/poe2-skill-gems-guide) |
| Meta-gem Spirit cost | 30–100 | [exiledb](https://exiledb.com/gems/cast-on-minion-death), [game8](https://game8.co/games/Path-of-Exile-2/archives/491237) |
| Passive tree nodes | ~4,100–4,500 datamined (older press: 1,500–2,000) [?] | [poe2ref](https://poe2ref.com/passive-tree) |
| Keystones | 33 (more in 1.0) | [poe2db](https://poe2db.tw/us/Keystone) |
| Notables | ~968 | [poe2ref](https://poe2ref.com/passive-tree) |
| Passive points | 123 (99 level + 24 quest) | [afktimes](https://afktimes.com/en/path-of-exile-2/guides/passive-skill-tree-guide/) |
| Weapon-set points | up to 24 (converted) | [poe2source](https://poe2source.com/learn/poe2/foundations/passive-tree) |
| Ascendancies | 22 in 0.5.5, 26 in 1.0; 2–3 per class | [timesaver](https://timesaver.gg/blog/poe2-all-ascendancies-explained-0-5-5) |
| Ascendancy points | 8 (in pairs of 2) | same |
| Rune items | ~64; 4 tiers for most families | [poe2db](https://poe2db.tw/us/Runes) |
| Gear augment sockets | 1 per slot, 2 on body and 2H; ~7 total | [maxroll](https://maxroll.gg/poe2/resources/runes-and-soul-cores) |
| Respec | gold per node, ~2.9k/node at level 80; ascendancy permanent | [poe2source](https://poe2source.com/learn/poe2/foundations/passive-tree) |

---

## Transferable principles for zorx

1. **Put modifier sockets on the skill, not on gear.** Each card skill gets its own small set of modifier slots (2 growing to about 4–5). Gear then stays free for stats and fashion, which also fits our rule that "fashion overlays equipment".
2. **Prefer modifiers that change behaviour over pure numbers.** Fork, chain, pierce, echo, split and convert change what the AI's fight *looks like*. In an auto-battler the player only sees the fight, so a visible change is worth more than +12%.
3. **Every strong modifier pays a clear price** ("more damage but cannot crit", "repeats but slower"). Trade-offs create decisions, and free power creates a solved build.
4. **Use tags for compatibility, then show only valid options.** Skills carry tags such as projectile, area, melee and minion, and the UI filters out modifiers that can't apply. There should be no trap picks.
5. **Use a global budget to force variety, not hard uniqueness.** PoE2 dropped "one copy per character" because it frustrated players, and kept an attribute budget plus "one per category per skill". zorx can use a squad-wide budget (e.g. rune points) and "no duplicate category on one skill".
6. **Tier unlocks can change behaviour.** A tier II modifier should sometimes do something new ("penetrate" becomes "ignore"), not just bigger numbers.
7. **A few rare "one per squad" pieces at the top** (lineage supports, soul cores) give long-term chase goals and build-defining moments without flooding the common pool.
8. **Make runes slot-aware.** The same rune gives a different effect in a weapon, armour or caster slot. That is one item with three meanings, so we need fewer assets and get more choices.
9. **Keystones on the round tree should change a rule and always cost something** (convert element, swap resource, double a cap but slow it down). Aim for 8–15 keystones in total, not hundreds of +x% nodes.
10. **One shared tree with different start points per card role.** Each card class starts in its own area but can travel anywhere. That allows cross-role hybrids while keeping identity.
11. **Ascendancy-style identity layer:** a small, separate set of points (PoE2 uses 8) that grants whole new skills or **breaks one system rule** for that build.
12. **Triggers as the auto-battler's native language.** Energy-meter meta skills ("when this card crits/dodges/loses an ally, fill a meter and cast the held skill") are ideal when the AI plays. Throttle by the held skill's weight, as PoE2 ties max Energy to cast time.
13. **Cheap, gradual respec.** Last Epoch-style refunds plus a free respec preview in the build screen. PoE2's gold respec and permanent ascendancy are its most-cited pain points.
14. **Adaptive scaling to avoid trap picks.** As in 1.0, a modifier's damage should follow the card's own scaling (attack or spell), so it can't be dead weight.
15. **Show synergy before the fight.** Backpack Battles-style link lines and a DPS/effect preview per card, because the player can't correct mistakes mid-fight.

## Pitfalls to avoid

- **Hidden multipliers.** Monster "power", cast-time-scaled Energy and increased-vs-more maths are not readable. For zorx: one damage formula, shown in the tooltip.
- **Compounding cost.** If modifiers multiply cost or reservation, five slots can make a skill unusable. Keep cost additive and visible.
- **Huge trees with tiny nodes.** 4,000 nodes for 123 points works for PoE's audience but not for a 3-card squad game. Fewer, bigger nodes on a round tree are better.
- **Permanent irreversible choices** (ascendancy lock, augments destroyed on replace, expensive respec) produce rerolls and anger, not depth.
- **Trap options.** Modifiers whose scaling the card can't use should be filtered out or should adapt.
- **Rule churn.** PoE2 renamed and reworked core rules in nearly every patch. Lock the rules before launch and add content as data (which fits our `data/` architecture rule).
- **Uniqueness that cripples.** "One copy per character" was removed for good reason. Restrict per skill or with a budget, not globally.
- **Gear dependence.** If gear gates whether a build works at all, new players can't experiment. Build identity should come from skills, branches and tree, with gear as the multiplier.
- **Copying names or content.** Use only mechanic patterns. No PoE2 gem, keystone or ascendancy names, text or art in zorx.
