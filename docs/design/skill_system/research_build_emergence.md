# Research: how new builds emerge from connections (not power)

Status: research input for the zorx build system (design_v3: 4-axis round tree, shared skill pool, runes, gear). Written 2026-12-01.
Boss pillar: *"We don't care about raw power. We care about the CONNECTIONS between nodes, skills, runes, gems/jewels."*
Companion to `research_poe2.md`, which covers PoE2's systems in general. This file covers only **why connections create new builds** and what zorx should copy structurally.

Legend: **[official]** GGG patch notes or dev statement. **[data]** ladder/datamine. **[guide]** third-party. **[mem]** from general knowledge of the games, no fresh source fetched this session, so treat details as uncertain. **[?]** sources disagree.
We copy mechanisms only, never names, text or art.

---

## 0. The one-paragraph answer

New builds appear when a game has a **shared vocabulary of hooks** (tags, events, states, resources) and many pieces that **produce** one hook and **consume** another. A build is then a *path through the hook graph* ("crit → triggers spell → spell freezes → freeze is shattered → shatter gives charge → charge powers the crit"). Raw power only makes one path longer or shorter. A new piece that adds a new edge to the graph creates many new paths at once. That is why one new support gem, unique or keystone can create several builds, while a +10% node creates none. PoE, Last Epoch, Grim Dawn, Slay the Spire, Balatro, Hades and Backpack Battles all use versions of this.

---

## 1. Connection mechanisms and the builds they spawned

The common question for every row is **why this creates combinations and not just bigger numbers.**

| # | Mechanism | How it works | Builds it spawned (examples) | Why it's a connection, not power |
|---|---|---|---|---|
| 1 | **Tags + tag-gated modifiers** | Skills carry tags (attack, spell, projectile, melee, fire…). Modifiers and supports apply only to matching tags. PoE2 shows only valid supports with an "All Valid" filter. | Any "projectile spell" build can borrow bow-side projectile nodes. Last Epoch judges builds "based on the tags of the skill in its actual active state" ([Inven](https://www.invenglobal.com/articles/26284/basic-concepts-of-build-crafting-in-last-epoch)) [guide]. | A tag is a socket. Adding one tag to a skill lets it plug into a whole family of existing modifiers. |
| 2 | **Conversion chains** | PoE1 converts damage in one direction: physical → lightning → cold → fire → chaos. "Added as extra" is checked again at each stage ([PoE forum](https://www.pathofexile.com/forum/view-thread/2594114), [forum](https://www.pathofexile.com/forum/view-thread/1303252)) [official forum, 2019, may be outdated]. Last Epoch conversion nodes also **re-tag** the skill: Acid Rain turns physical into poison **and turns bleed chance into poison chance** ([maxroll LE](https://maxroll.gg/last-epoch/resources/damage-explained)) [guide]. Flame Ward → Frost Ward gains a freeze rate and also converts Fire Aura globally ([LE official](https://support.lastepoch.com/hc/en-us/articles/46362122141467-Mage-Skill-Tree)) [official]. | PoE1 phys-to-cold melee scaled by both phys and cold nodes. LE poison Hail of Arrows. LE cold/lightning Flame Ward Runemaster [mem]. | A conversion moves a skill from one **consumer set** to another. The same skill now feeds different ailments and payoffs, so one node opens a whole new branch of the tree. |
| 3 | **"X counts as Y" / "gain X as Y"** | PoE1 "Iron Reflexes": evasion becomes armour. PoE2 keystones swap resources (Blood Magic, Eldritch Battery). zorx already has Inkblade, where "spells count as attack" ([research_poe2 §4](research_poe2.md)). | Spell-sword builds that use attack nodes. Mana-free casters that scale life. | A *bridge* rule. Two pools of modifiers that never met can now stack on one skill. |
| 4 | **Triggers / meta gems** | PoE2 meta gems such as Cast on Critical gain Energy from an event (crit, freeze, ES lost, minion death…) and fire the socketed spells at full Energy. They reserve Spirit, and max Energy scales with the spell's cast time ([fextralife CoC](https://pathofexile2.wiki.fextralife.com/Cast_on_Critical), [sportskeeda](https://www.sportskeeda.com/mmo/path-exile-2-triggered-metagem-nerf-explained-cast-freeze)) [guide]. Invocations bank Energy and release it on a button press. Grim Dawn Celestial Powers bind to a skill by **trigger type** (on attack, on hit taken…), and a power bound to a pet skill is triggered by the pet ([Grim Dawn guide](https://www.grimdawn.com/guide/character/devotion/)) [official]. | Spark Cast-on-Crit (with Comet) Gemling, a top 0.5.5 build ([lfcarry](https://lfcarry.com/guides/poe2-builds)) [guide]. Cast on Freeze automating Frostbomb / Cold Snap in a freeze Monk ([ResetEra](https://www.resetera.com/threads/path-of-exile-2-ot-this-is-a-buff.1039851/page-30)) [player]. Grim Dawn "pets proc your devotions" builds. | A trigger turns **an event from one skill into an input for another skill**. Each new event type multiplies the number of possible pairs. |
| 5 | **Ailments / states + consumers** | One skill **applies** a state and another **consumes** it for a big effect. In PoE2: Fully Broken Armour is consumed for more damage, stun or a guaranteed crit. Primed for Stun is consumed by Boneshatter's shockwave. Shard Scavenger consumes Freeze, Shock, Ignite or Broken Armour to reload a crossbow ([gamerant](https://gamerant.com/path-of-exile-2-armour-break-explained-poe2/), [game8 stun](https://game8.co/games/Path-of-Exile-2/archives/495713)) [guide]. In the 1.0 preview, Freezing Trap *extracts* Impale and turns it into an Ice Fragment ([poecurrency](https://www.poecurrency.com/news/poe-2-1-0-developer-interview-new-league-mechanics-anti-cheat-class-balance)) [guide]. | Herald of Ice shatter clears. Armour-break crossbow (Grenade/HVR). Shrapnel → Freezing Trap → Ice Fragment trap chains (1.0). | **States are the best connector type**: the applier and the consumer can come from any axis, weapon or skill. Rogers calls players doing "things designers didn't anticipate" a sign of a good system, citing freeze blown apart by fragmentation rounds ([Destructoid](https://www.destructoid.com/interview-path-of-exile-2-game-director-details-end-game-and-more/)) [official, interview]. |
| 6 | **Charges / resources** | Power, frenzy and endurance charges are produced by some events and consumed by others. Spirit is a pure reservation budget that decides which persistent connectors you can afford. PoE2 Resonance is a lateral keystone that rotates charge types ([research_poe2](research_poe2.md)). Combat Frenzy grants a frenzy charge on Freeze, Electrocute or Pin ([poe2db via search](https://poe2db.tw/us/Electrocute)) [data]. | Charge-stacking crit builds (PoE1 Assassin) [mem]. Herald pairs that cost 60 Spirit total ([sportskeeda heralds](https://www.sportskeeda.com/mmo/path-exile-2-herald-thunder-ice-combo-explained)) [guide]. | A resource is a **delayed connection**: produce now, spend later, in another skill. A shared budget (Spirit) forces choices *between* connectors, not just stats. |
| 7 | **Rule-flipping keystones** | A keystone changes a rule that other pieces depend on. Examples: CI (life = 1, immune to chaos), Avatar of Fire, Resolute Technique ([research_poe2 §3](research_poe2.md)). | CI with ES stacking. Avatar of Fire conversion builds. RT with non-crit heavy hitters [mem]. | It creates a new *context*. Pieces that were trap picks become good ("ES" nodes under CI), and good pieces become dead (crit under RT). A whole new valid set appears. |
| 8 | **Build-enabling uniques** | An item that adds a missing edge, e.g. "cast socketed spells on melee crit" or "shock explodes". | Cospri's Malice cold-spell melee, Mjolnir lightning-spell trigger, Inpulsa shock explosions [mem]. D4: Glacial aspect + Avalanche key passive. One guide says "if you don't have Glacial Aspect, you can't play this build" ([d4gold](https://d4gold.com/news/diablo-4-season-2-blizzard-sorcerer-best-boss-farming-build-guide)) [guide]. | It adds an edge nobody else provides. **Risk:** when the edge exists *only* on that item, the item becomes a mandatory tax. D4 players complained aspects became "required to use certain skills" ([Blizzard forum](https://us.forums.blizzard.com/en/d4/t/legendary-aspects-feedback/67907)) [player]. |
| 9 | **Radius / transform jewels** | Timeless (PoE2: Historic) jewels transform every node in a radius by a seed. Keystones in radius are always replaced and notables are replaced or added to by weight ([TimelessEmulator](https://github.com/majorregal/TimelessEmulator)) [data]. PoE2 Time-Lost jewels modify nodes in radius and have no stats of their own ([search: poe2wiki jewel](https://www.poe2wiki.net/wiki/Jewel_Socket)) [?]. Cluster jewels (3.10) graft new mini-trees with ~280 new notables onto outer sockets and can nest ([3.10 notes](https://www.pathofexile.com/forum/view-thread/2793799)) [official]. PoB precalculates the nodes inside each socket's radius ([PoB2 deepwiki](https://deepwiki.com/PathOfBuildingCommunity/PathOfBuilding-PoE2/4.4-passive-skill-tree)). | Glorious Vanity granting a keystone such as Divine Flesh or Corrupted Soul. Lethal Pride for strength / double-damage melee ([maxroll seeds](https://maxroll.gg/poe/resources/how-to-find-good-timeless-jewel-seeds)) [guide]. Cluster-jewel minion and herald builds [mem]. | **Cheapest variety in the whole genre**: one item × N socket positions × the nodes in each radius = many distinct trees with no new node art. The tree *itself* becomes a variable. |
| 10 | **Ascendancy rule-changers** | A small point pool that grants skills or breaks system rules. Pyromantic Pact replaces mana with Infernal Flame. Sanguimancy adds a life cost equal to the mana cost. Chronomancer gives a 33% chance to skip a cooldown ([fextralife Infernalist](https://pathofexile2.wiki.fextralife.com/Infernalist), [rpgstash](https://www.rpgstash.com/blog/path-of-exile-2-early-access-all-ascendancy-nodes-revealed)) [guide]. Gemling breaks the gem rules: it could use the same support twice and gets extra skill slots ([research_poe2](research_poe2.md)). | Gemling at 33.6% of the 0.5.5 ladder ([lfcarry](https://lfcarry.com/guides/poe2-builds)) [guide/data]. | It changes the *connection rules*. Gemling dominates because it multiplies every other connection: a meta-connector. |
| 11 | **Weapon-set passives** | Up to 24 points that are active only while weapon set I or II is equipped. Keystones and jewel sockets cannot be assigned to a set ([maxroll dual spec](https://maxroll.gg/poe2/resources/poe-2-passive-tree-and-dual-specialization), [thegamer](https://www.thegamer.com/path-of-exile-2-poe2-weapon-set-passive-skill-points-explained/)) [guide]. Witchhunter's Weapon Master converts up to 100 points. | Lightning on one set and cold on the other. Swap to a "setup" set to apply an ailment, then swap to a "payoff" set. | **Two contexts in one character.** The swap itself is a connection: setup state → payoff state. |
| 12 | **Synergy chains across 3+ layers** | One mechanism feeds the next. Herald of Thunder can't shock but *can freeze* once given cold damage, which feeds Herald of Ice shatters, which hit and feed Herald of Thunder ([sportskeeda](https://www.sportskeeda.com/mmo/path-exile-2-herald-thunder-ice-combo-explained)) [guide]. Trap chain (1.0): Shrapnel applies Impale → Freezing Trap extracts it into an Ice Fragment → Concussive Trap shatters frozen targets ([poecurrency](https://www.poecurrency.com/news/poe-2-1-0-developer-interview-new-league-mechanics-anti-cheat-class-balance)) [guide]. | The examples themselves. | These chains are the "discovery" moments players share. They exist only because every link uses a **public hook** (freeze, impale, hit) and not a private one. |

**Non-ARPG analogues**
- **Slay the Spire:** Corruption makes skills cost 0 and exhaust. Dead Branch adds a random card whenever a card is exhausted. Together they make a near-infinite engine. Players note Dead Branch "fixes exhaust's main problem: having enough cards to exhaust" ([Steam](https://steamcommunity.com/app/646570/discussions/0/1694914736017110344), [SpireSpy](https://maybelatergames.co.uk/spirespy/archetypes/ironclad/deadbranch/)). The same relic also enables Silent shiv decks through a different enabler ([SpireSpy](https://maybelatergames.co.uk/spirespy/archetypes/ironclad/deadbranch/)). One *consumer of a generic event* (exhaust) serves several archetypes.
- **Balatro:** score = Chips × Mult. Jokers fall into roles (chips, +Mult, xMult, retrigger, copy, economy) and fire **left to right**, so order is itself a connection. Blueprint copies the joker to its right ([dood.gg](https://dood.gg/en/balatro/guides/joker-synergy/), [destructoid](https://www.destructoid.com/how-to-order-jokers-in-balatro/)) [guide]. The game launched with 150 jokers ([Wikipedia](https://en.wikipedia.org/wiki/Balatro)). LocalThunk limited money and rerolls because players "could basically just force whatever build you want every single game" ([podcast transcript](https://sozai.app/transcript/balatro-creator-localthunk-inspirations-jokers/)) [auto-transcript, wording uncertain]. Variety needs **some** scarcity of connectors.
- **Hades:** Duo boons appear only if you hold specific boons from two gods ([hadesguides](https://hadesguides.com/hades/guides/legendary-duo-boons)). A **visible two-prerequisite payoff** pulls the player across two themes. This is the same pull as zorx Confluence notables.
- **Backpack Battles:** adjacency and tag recipes, e.g. food buffs other food but not the same kind ([Shetani](https://shetanislair.com/en/posts/backpack-battles)), and recipes that accept "any Fire item". Space is the budget. "A common item placed correctly inside a tight synergy cluster often outperforms a Godly item placed somewhere unconnected" ([pickingfavorites](https://pickingfavorites.com/best-backpack-battles-builds/)) [low-authority guide]. This is the Boss's pillar stated by players.
- **Grim Dawn / D4:** Grim Dawn binds procs to skills by trigger type and makes you choose which skill carries which proc ([Steam](https://steamcommunity.com/app/219990/discussions/0/1743395020136839181)) [player]. D4 Paragon glyphs boost nodes within a radius (see research_poe2 §6).

---

## 2. How players actually discover builds

**Data on diversity (ladder snapshots, not all players):**
| Game / patch | Concentration | Source |
|---|---|---|
| PoE1 3.30 (mature: 13 years of connectors) | Top ascendancy 16%, top skill+ascendancy pair 4.6% (RF Chieftain). 15 ascendancies ≥ 2%, the tail < 1%. 124k characters. | [poe.ninja Covens](https://poe.ninja/poe1/builds/covens), [guides-factory](https://guides-factory.com/guides/path-of-exile-329-best-builds-day-14-league-meta-tier-list) [data] |
| PoE1 league to league | 3.29's most-played skill (Winter Orb) fell to 0.4% in 3.30 with "very few skills changed", so most of the meta shift came from player discovery and the league mechanic, not from balance. | [guides-factory](https://guides-factory.com/guides/path-of-exile-329-best-builds-day-14-league-meta-tier-list) [guide] |
| PoE2 0.5.4 | Deadeye ~34% of top players, and ~80% of those ran Lightning Arrow. | [timesaver](https://timesaver.gg/blog/poe2-0-5-4-best-builds-tier-list) [guide] |
| PoE2 0.5.5 | Gemling (Twister / Spark CoC) 33.6%, Martial Artist 10.4%. | [lfcarry](https://lfcarry.com/guides/poe2-builds) [guide, cites ladder] |

**Reading:** the mature game, with many connectors (cluster and timeless jewels, a deep pool of uniques), is much flatter. The young game with fewer connectors concentrates on whichever **meta-connector** multiplies everything else (Gemling's gem-rule break, CoC). Caveat: poe.ninja over-represents top-DPS players, and a forum reply argues the ladder exaggerates sameness ([PoE forum](https://www.pathofexile.com/forum/view-thread/3879404)). No public study counts distinct main skills per league (searched, none found) [gap].

**How discovery happens**
1. **A planner with a full calculator.** Path of Building shows "exactly how each node will affect your character", suggests nodes and gems, and lists unsupported mods in red ([PoB GitHub](https://github.com/PathOfBuildingCommunity/PathOfBuilding)). Players theorycraft *offline* and share builds as links. In a game without such a tool, connections stay hidden.
2. **Ladder heatmaps and filters** (poe.ninja: tree heatmaps, "time machine" snapshots). Players copy what works, then mutate one piece.
3. **Creators** pick a new connector each patch (a new support, unique or ascendancy node) and explore it in public.
4. **Metrics loop for designers.** Mega Crit tracked per-card pick rate and win rate on a metrics server ("our secret sauce") ([Seattle Indies](https://seattleindies.org/seattle-indies-spotlight-mega-crit-games/), [GDC Vault](https://www.gdcvault.com/play/1025731/-Slay-the-Spire-Metrics)). Low pick rate can mean "hard to fit into an archetype", not "weak" ([podcast](https://podscripts.co/podcasts/think-like-a-game-designer/casey-yano-designing-with-detail-in-slay-the-spire-mastering-the-gaming-grind-marketing-dos-and-donts-and-building-a-high-trust-company-culture-58)).

**Design choices that raised diversity vs lowered it**
| Raised | Lowered |
|---|---|
| PoE2 0.3.0 removed "one of each support per character"; GGG wanted to "encourage comboing abilities", while "no same category twice in one skill" stays ([maxroll 0.3](https://maxroll.gg/poe2/news/patch-0-3-0-the-third-edict-reveal-summary), [game8 notes](https://game8.co/games/Path-of-Exile-2/archives/536361)) [official]. | One meta-connector that multiplies all others (Gemling 33.6%). |
| PoE2 1.0: supports that fire a secondary effect now **adapt** to the skill's damage type, which removes trap picks ([expcarry](https://expcarry.com/poe-2-1-0-support-gem-rework)) [guide, preview]. | Exclusive enablers on one item or aspect (the D4 "required aspect" complaint). |
| PoE2 1.0: jewel sockets moved *into* clusters (~60, up from 18), so a socket is a build decision instead of a "highway" errand ([expcarry tree](https://expcarry.com/poe-2-1-0-passive-tree-crit-jewel-changes), [outputlag](https://outputlag.com/news/path-of-exile-2-1-0-rebuilds-the-passive-tree-with-around-60-jewel-sockets-and-reworks-support-gems/)) [guide, preview]. | Stackers: "the highest damage/tankiness setups are some kind of attribute stacker… just swapping the skill" ([forum](https://www.pathofexile.com/forum/view-thread/3879404)) [player]. One generic stat that scales everything erases connections. |
| PoE1 3.10 cluster jewels: ~280 new notables grafted onto the tree as items ([3.10](https://www.pathofexile.com/forum/view-thread/2793799)). | Trigger math tied to hidden values (monster Power, cast time) that can't be read ([sportskeeda](https://www.sportskeeda.com/mmo/path-exile-2-triggered-metagem-nerf-explained-cast-freeze)). |
| PoE1 3.15 narrowed the gap between good and bad supports, "creating more interesting build opportunities" (quoted on [forum](https://www.pathofexile.com/forum/view-thread/3147830/page/7)) [official, quoted]. | Unlimited rerolls in Balatro, which let players force one build every run (see §1). |

---

## 3. Enabler → payoff catalogue

Card-game vocabulary: an **enabler** creates a game state, a **payoff** rewards that state, **glue** connects one package to other decks, and a **signpost** is a piece that announces an archetype ([Print A Cube](https://printacube.com/lands-matter-cube-archetypes-fixing-enablers-payoffs/), [Premodern Masters](https://premodernmagic.com/blog/designing-premodern-masters/)). The rule of thumb is about **2 enablers per payoff** (12–16 enablers and 6–10 payoffs per archetype in a 360-card pool) ([Print A Cube density](https://printacube.com/mtg-cube-archetype-density-how-many-payoffs-and-enablers-you-actually-need/)). A payoff without enablers is a dead card, and "if an archetype fails, replacing its payoff may not help when the real problem is missing enablers" ([Twobert](https://printacube.com/twobert-cube-design/)). Slay the Spire players use the same set-up / pay-off split ([TavroxGames](https://tavroxgames.com/archetypes-in-deckbuilding-games/)).

**Generic pairs (engine-neutral, all usable in zorx):**
| Enabler (produces) | Payoff (consumes) | Example in the wild |
|---|---|---|
| Crit → event | "on crit: trigger / apply X" | PoE CoC, Cospri |
| Apply ailment / state | "consume state: burst, reload, crit" | Broken Armour, Primed Stun, shatter |
| Hit count / multi-hit | "every Nth hit…" | Balatro retriggers, D4 procs |
| Kill | "on kill: explode / charge" | Herald explosions |
| Block / dodge / take hit | "when hit: gain Energy / retaliate" | PoE2 Barrier Invocation, Grim Dawn "on hit taken" |
| Spend resource | "per X spent: …" | PoE2 Feral Invocation (Energy per mana spent) |
| Exhaust / sacrifice / discard | "whenever you lose a piece: gain" | Dead Branch, Feel No Pain |
| Distance / position / adjacency | "if near / far / adjacent…" | Deadeye near/far, Backpack Battles |
| Low HP / full HP state | "while low: more X" | Pain Attunement |
| Tag count ("3 fire skills") | "per fire skill / tag" | Backpack "any Fire item", synergy traits |
| Conversion (Y counts as X) | every X payoff | Inkblade, LE conversion nodes |

**Piece archetypes to design deliberately**
- **Bridge (payoff-enabler):** consumes A's state and produces B's resource ("consuming Freeze grants a charge"). It is worth two cards in one slot ([Desolate Lighthouse](https://desolatelighthouse.wordpress.com/2020/12/18/banewhip-punisher-one-card-a-day/)), and this is what links two archetypes. Shard Scavenger is a pure bridge (4 states in, 3 resources out).
- **Build-around / signpost:** a rule-bender that is weak alone and huge with support (Corruption, Avatar of Fire). It must be *visibly* build-around.
- **Glue / flexible enabler:** a generic producer that fits many decks, e.g. "hits apply 1 random ailment". It keeps narrow payoffs alive.
- **Lenticular piece:** reads simply to a new player and hides a combo to a veteran, e.g. Black Cat ([Rosewater](https://magic.wizards.com/en/news/making-magic/lenticular-design-2014-03-31)). Synergies "reveal new possibilities as the player becomes more familiar" ([Rosewater 2025](https://magic.wizards.com/en/news/making-magic/designing-for-the-uninformed)).
- **Linear vs non-linear:** linear pieces clump into obvious groups and feel comfortable. Non-linear ones (double strike) fit anywhere ([Rosewater "Come Together"](https://magic.wizards.com/en/news/making-magic/come-together-2003-10-06-0)). A good pool has both.

**Rule of 3:** an archetype feels "real" once three pieces reinforce each other: enabler + payoff + a second enabler or a bridge. Dead Branch + Corruption + draw/Feel No Pain is the classic. One pair feels like a coincidence, while three or more feel like a build [design heuristic, not a sourced law]. Balatro's role chain (chips → +mult → xmult) is a built-in three-layer ladder. **Warning:** "synergy is a cliff, not a slope": before shipping an enabler, ask what the most degenerate payoff does with it ([gamedesign.gg](https://gamedesign.gg/articles/card-and-board-game-design/)).

---

## 4. Graph and structure lessons

1. **Transform-in-radius is the cheapest variety.** One jewel × socket positions × nodes in its radius gives many distinct trees with zero new nodes. PoE models it as "nodes in radius of socket S" precomputed per socket ([PoB2](https://deepwiki.com/PathOfBuildingCommunity/PathOfBuilding-PoE2/4.4-passive-skill-tree)). Transform types seen: replace a keystone, replace or add to notables, add a stat to every small node, "allocate nodes in a ring without a connection" (Thread of Hope [mem]), and "count allocated attributes in radius" (PoE1 threshold jewels [mem]). PoE2 1.0 moves sockets inside clusters so the *place* matters ([expcarry](https://expcarry.com/poe-2-1-0-passive-tree-crit-jewel-changes)).
2. **Verbs over adjectives.** "+8% fire damage" (adjective) connects only to fire skills and only scales one path. "When you consume Chill, gain 1 Edge charge" (verb) connects two pieces and can create a loop. Recommended mix by tier for zorx (estimate, tune):
   | Node tier | Verb share | Note |
   |---|---|---|
   | Small | ~10% | Mostly adjectives; tag-scoped, never global "all damage" (prevents stackers). |
   | Notable | ≥ 60% | Each is a verb or a conditional ("while X"). |
   | Keystone | 100% | Flips a rule others depend on. |
   | Rune | ≥ 50% | Shape/trigger/affliction change behaviour; at most ~1/3 of runes pure number. |
3. **Hooks per piece (readability ceiling).** Players read about 2–3 hooks per piece. Above that, tooltips become paragraphs, which is a problem on a phone. Target: **1 input hook + 1 output hook** on most notables and runes, **2–3 outputs** on skills (tags + at least one event/state), and at most 3 total hooks on any item.
4. **Every hook needs both sides.** Each state or resource needs at least 2 producers and 2 consumers that live in **different places** (axes, skill vs rune vs gear). An orphan hook (produced, never consumed) is noise. A hook with a single consumer becomes a mandatory tax.
5. **Shared budget for connectors.** PoE2 Spirit and Grim Dawn's one-power-per-skill rule force *choices between connections* rather than stacking them all. zorx's Ink and the one-rune-per-category rule already do this.

---

## 5. Pitfalls

| Pitfall | Seen in | Mitigation |
|---|---|---|
| **Hidden connections** | Trigger energy uses monster Power and cast time; PoE "increased vs more" | Show the link visibly: a "this enables…" line and link lines (Backpack Battles glow). One damage formula. |
| **Trap combos** | Supports scaling stats the skill ignores (fixed by 1.0 adaptive supports) | Filter invalid options; adaptive payoffs follow the skill's scaling. |
| **One dominant connector** | Gemling 33.6%, CoC, D4 "required aspects", stackers | Cap meta-connectors (no rule that multiplies *all* other connections); validator flags any piece in > 25% of viable loops. |
| **Exclusive enabler** | Dead Branch (only one relic), unique-locked builds | Every edge has at least 2 sources, one of them from the tree or skills (not gear only). |
| **Unreadable explosion** | 4,000-node trees, 500+ supports | Closed vocabulary (~20 hook icons); max 3 hooks per piece. |
| **Degenerate loops** | Corruption + Dead Branch infinites | Loops need a natural limiter (cooldown, Energy, per-wave cap). Acceptable in PvE (Mega Crit said combos were fine in a single-player game ([Wikipedia](https://en.wikipedia.org/wiki/Slay_the_Spire))), but zorx has a squad and PvE only, so cap mainly for readability and AI stability. |
| **Combo needs precise timing** | Primed-for-Stun breaks if stun buildup is too high ([game8](https://game8.co/games/Path-of-Exile-2/archives/495713)) | For an AI pilot, prefer passive or trigger links over manual sequencing (see §6.6). |

**Readability tools worth copying:** PoB-style "what this node changes" preview; PoE2 "All Valid" support filter and recommended supports; poe.ninja heatmaps ("what others took"); Backpack Battles glowing adjacency lines; Balatro left-to-right order made visible on the board.

---

## 6. Recommendations for zorx

### 6.1 A connection grammar (closed vocabulary)
Every node, skill, rune, Discipline, ultimate and gear proc is written as **inputs → outputs** using only these hook kinds. They are data fields, so `logic/` can read them and the UI can draw them.

| Hook kind | Meaning | Proposed v1 list (small, closed) |
|---|---|---|
| **TAG** | What a skill *is* (already 31 tags) | Keep the v1 31; tags are inputs for scaling only. |
| **EVENT** | Something that happens (verb) | `hit`, `crit`, `kill`, `cast`, `block`, `dodge`, `hit_taken`, `apply_state`, `consume_state`, `trigger`, `ink_spent`, `ally_low`, `wave_start`, `cooldown_ready` (~14) |
| **STATE** (on enemy) | Applied by one piece, consumed by another | `burn`, `chill→freeze`, `shock`, `poison`, `bleed`, `mark`, `broken` (armour), `stagger` (primed) (~8) |
| **SELF STATE** | Condition on the hero | `still`, `moving`, `low_hp`, `shielded`, `full_ink`, `near_ally` (~6) |
| **RESOURCE** | Produced now, spent later | `ink` (exists), `energy` (trigger meter, exists), 2–3 charge kinds (e.g. Edge / Flow / Ward) |
| **CONVERT / COUNTS-AS** | Moves a piece to another consumer set | element conversion, `spell counts as attack` (Inkblade), `block counts as dodge`, … |
| **RADIUS** (tree only) | Changes nodes around a socket | transform, amplify, re-tag, ring-allocate (see 6.4) |

Each piece declares `consumes: [...]` and `produces: [...]`. Tooltips and the validator read the same fields.

### 6.2 Target counts (starting values, tune with the validator)
- **Skills (48):** at least 2 output hooks (at least 1 EVENT or STATE beyond tags) and at least 1 input it can benefit from. No skill with only tags.
- **Notables:** at least 60% are bridges (consume 1, produce 1). The rest are conditional amplifiers ("while X").
- **Keystones (25):** each flips a rule that at least 3 other pieces read. Each must *create* at least one new valid loop, not only buff an existing one.
- **Runes:** at least half add or redirect a hook (shape, trigger, affliction, convert). Pure-number runes stay at or below a third of the pool.
- **Each STATE / RESOURCE:** at least 3 producers and at least 3 consumers, across at least 2 axes and at least 2 layers (tree / skill / rune / gear). Enabler:payoff ≈ 2:1 per hook (cube rule).
- **Gear / legend pieces:** may add a rare edge, but never be the *only* source of an edge.

### 6.3 Placing enablers and payoffs across the 4 axes
Principle: **an axis mostly produces what the neighbouring axis consumes best.** Then cross-axis builds are the natural shape of a loop instead of a detour tax. This also strengthens design_v3 §2.3/2.4.

| Axis | Produces mainly | Consumes best | Its natural partner |
|---|---|---|---|
| **Might** | `stagger`, `broken`, `hit_taken`, endurance-like charge | `bleed` (crush), `shielded` | Grace (bleed) / Spirit (shield) |
| **Grace** | `crit`, `bleed`, `poison`, `mark`, `dodge`, Flow charges | `stagger`/`broken` (execute), `chill` | Might / Arcana |
| **Arcana** | `burn`, `chill→freeze`, `shock`, `energy`, conversions | `mark` (spells home), `crit` events (triggers) | Grace / Spirit |
| **Spirit** | `shielded`, `block`, `ally_low`, Ward charges, `still` | `freeze`/`shock` (safe zones), `ink_spent` | Arcana / Might |

- Each axis has the **best** consumer for at least one state produced elsewhere. Pure builds still work through weaker same-axis consumers.
- **Confluence notables (6) = bridges by definition**: e.g. Runed Steel "consuming `broken` grants 1 Energy". Hybrid keystones change which axis a state counts for.
- Opposite axes (Might–Spirit, Arcana–Grace) meet at the bridges with **converts** ("block counts as hit", "mark counts as chill") so far crosses have a distinct identity.

### 6.4 Radius "Seals / Inkstones" (zorx's jewel layer, cheap variety)
design_v3 §3.6 keeps Seals unable to create edges or skip paths, which stays. Add **radius-transform** effects that only change nodes *already in reach*:
- **Re-tag** ("frost nodes in radius affect storm instead") is conversion in tree space.
- **Verbify** ("small nodes in radius also grant 1 Energy on crit").
- **Amplify the notable in radius** and disable the smalls.
- About 10–15 sockets placed *inside* regions (PoE2 1.0 lesson) and near region borders, so the same Seal in different sockets gives different results. Count = Seal types × sockets × radius contents. Precompute radius sets per socket at data load (the PoB method).

### 6.5 Checking diversity automatically (a `logic/` test, no sims needed)
Build a **hook graph** from data: nodes = pieces, edges = `A.produces ∩ B.consumes`. Then, as headless tests:
1. **No orphans:** every hook has ≥ 3 producers and ≥ 3 consumers. Every piece is part of at least 1 loop (dead-piece check).
2. **Loop enumeration:** cycles of length 2–4 (A→B→A, A→B→C→A). Count distinct **engines** = loop signatures (the set of hooks involved). Target: ≥ 30 engines in v1, with ≥ 6 crossing two axes and ≥ 2 crossing opposite axes.
3. **Reachability within budget:** for each of the 4 card starts, count engines whose pieces fit inside 73 points (and 40–44 at cap 30) using the existing path estimator. Every card should reach ≥ 15 engines, with no card limited to its own axis.
4. **Dominance:** betweenness/frequency of each piece across engines. Flag any piece in > 25% of engines (meta-connector risk, like Gemling) and any hook with a single consumer (tax risk).
5. **Effective diversity number:** exp(Shannon entropy) over engine families. Track it per data change in CI, so a new rune that collapses variety fails the test.
6. Power/win-rate sims stay out of this check (memory: balance sweeps only for a new zone baseline or when Boss asks). This graph check is static and cheap.

### 6.6 When an AI plays the fight
- **Prefer automatic links:** triggers, on-event procs and passive consumers are native to an auto-battler (research_poe2 principle 12). Avoid links that need human timing.
- **Pilot reads the hooks.** A skill tagged `consumes: freeze` gets the priority rule "cast on targets with freeze; hold if none and an applier is coming off cooldown within N s". A skill with `produces: freeze` is preferred when a consumer is ready. This is generated from data, not hand-written per skill, and it fits the existing pilot chips (Auto/Save/Spam).
- **Squad links:** STATE hooks work across heroes, so hero A's `chill` feeds hero B's consumer. This replaces race synergy (design_v3 §5.2) with a connection-based squad identity.
- **Loop caps** (Energy, per-wave limits) keep the AI's behaviour stable and the fight readable.

### 6.7 Readability on mobile
- **Hook icons** (~20, closed set) on every piece. Inputs on the left, outputs on the right, Balatro-style.
- **"Enables / enabled by" line** in each tooltip: "Your Frost Lance applies Chill → this node consumes it". Show "0 links" in grey when nothing connects (like design_v2's "0 skills").
- **Build summary card:** auto-detected engines ("Engine: Bleed → Stagger → Edge charge → Crit trigger"), shown with the cosmetic build name.
- **Post-fight connection report:** how many times each link fired in the wave. This teaches the hidden combos and turns discovery into a visible reward.
- **Link lines** on the tree and the skill bar light up when two equipped pieces connect (Backpack Battles glow).

---

## Sources (main)
Official/GGG: [0.3.0 notes via game8](https://game8.co/games/Path-of-Exile-2/archives/536361), [3.10 notes](https://www.pathofexile.com/forum/view-thread/2793799), [Destructoid Rogers interview](https://www.destructoid.com/interview-path-of-exile-2-game-director-details-end-game-and-more/), [Grim Dawn devotion guide](https://www.grimdawn.com/guide/character/devotion/), [Last Epoch Mage tree](https://support.lastepoch.com/hc/en-us/articles/46362122141467-Mage-Skill-Tree).
Data/guides: [poe.ninja](https://poe.ninja/poe1/builds/covens), [guides-factory 3.30 meta](https://guides-factory.com/guides/path-of-exile-329-best-builds-day-14-league-meta-tier-list), [lfcarry 0.5.5](https://lfcarry.com/guides/poe2-builds), [timesaver 0.5.4](https://timesaver.gg/blog/poe2-0-5-4-best-builds-tier-list), [expcarry 1.0 supports](https://expcarry.com/poe-2-1-0-support-gem-rework), [expcarry 1.0 tree](https://expcarry.com/poe-2-1-0-passive-tree-crit-jewel-changes), [maxroll LE damage](https://maxroll.gg/last-epoch/resources/damage-explained), [TimelessEmulator](https://github.com/majorregal/TimelessEmulator), [PoB](https://github.com/PathOfBuildingCommunity/PathOfBuilding).
Design theory: [Rosewater lenticular](https://magic.wizards.com/en/news/making-magic/lenticular-design-2014-03-31), [Rosewater linear](https://magic.wizards.com/en/news/making-magic/come-together-2003-10-06-0), [Print A Cube density](https://printacube.com/mtg-cube-archetype-density-how-many-payoffs-and-enablers-you-actually-need/), [gamedesign.gg synergy](https://gamedesign.gg/articles/card-and-board-game-design/), [StS metrics GDC](https://www.gdcvault.com/play/1025731/-Slay-the-Spire-Metrics), [SpireSpy Dead Branch](https://maybelatergames.co.uk/spirespy/archetypes/ironclad/deadbranch/), [Balatro joker synergy](https://dood.gg/en/balatro/guides/joker-synergy/).
Gaps: no public count of distinct main skills per league; no Supergiant source on duo-boon design; no Backpack Battles developer write-up; PoE2 1.0 numbers are previews until 2026-12-11.
