# Skill / build system: current state inventory

Combat designer, 2026-11-30. Read-only inventory of branch `fix/autopilot-checkpoint` (repo `game-05`), written to prepare the
PoE2-style redesign (free skill branching, runes, shared round passive tree). Nothing was changed. Line numbers are as of
this date. "Pilot" = `logic/auto_pilot.gd`, the AI that plays every card (players cannot press skills; they can pin one card).

---

## 0. One-paragraph summary

A card = one class (4 fixed class skills + a class signature passive + a class pilot profile) x one race (a race passive and
a race ultimate per class, plus a 2/3-race squad synergy). Builds come from a **per-card tree** (class branch 16 nodes, race
branch 8 nodes, 1 combo capstone; 35 points of nodes, 26 points earnable at level 25), from **gear** (flat base stats, one
race-weapon set step that tunes the race passive, boss accessory sets with % stats, boss status-on-hit procs, one relic
socket per item) and from **cross-class combo states**. The engine is deterministic and server-authoritative. Effects are
data-driven through a validated vocabulary (effect types, events, actions, targets, stats), but class skill *behaviour* is
14 hard-coded `kind`s and 33 tree "mechanics" are hard-coded by id. There are **four separate damage paths** (basic hit,
class skill hit, race burst, DoT/reflect), no damage types/elements, no tags, no support/rune slotting, and the input/wire
format caps a card at 4 skill slots.

---

## 1. Class skills

### 1.1 Data and wiring

| What | Where |
|---|---|
| Skill data (16 skills, 4 per class) | `data/class_skills/class_skills.json:8-13` (class -> 4 ids), `:14-118` (skills) |
| Loader + validator (kinds, conditions, clip windows -> ticks) | `logic/class_skills/skill_data.gd:12-13` (14 KINDS), `:15-18` (24 use CONDITIONS), `:65-122` parse, `:162-191` timing |
| Runtime (cast, travel, release, hit, jobs, incoming) | `logic/class_skills/engine.gd` (937 lines) |
| Pilot use rules (when/whom to cast) | `logic/class_skills/use_rules.gd:24` `pick()`, `:88` `matches()` |
| Cross-class combo states | `data/combat/combos.json`, `logic/class_skills/combos.gd` |
| Class file: weapon, clips, pilot profile, signature, gauge mults, tree | `data/classes/<class>.json` |
| Client VFX | `client/skills/class_skill_vfx.gd` (key `class_skill/<id>` -> `res://art/vfx/class_skills/<id>/effect.tscn`) |
| Class -> skills attach at fight start | `engine.gd:31` `attach()`; called from `logic/game_sim.gd:139,141,161` |

Tie to weapon/class: a card's class is `card_id` (= class id); `data/classes/<class>.json` `weapon` names the combat style
(`sword_shield -> blade`, `greatsword`, `longbow`, `magic`; `data/combat/weapons.json` builds basic moves from shared
templates x per-weapon numbers). `weapon_families` limits which catalog weapons the card may wear (`logic/profile.gd:174`
`card_can_wear`). Skills are bound to the **class**, not to the weapon item: the weapon item only adds stats (and a race set
step / boss proc). `skill_data.gd:54` `class_for_style()` maps style -> class for non-card fighters.

### 1.2 Every skill

Common fields: `stamina` (cost), `impact_tier` (hit-stop 0-3), `priority` (pilot order, lower first), `vfx`, `stats`
(numbers a tree `skill_upgrade` or race `skill_mod` may change), `use` (pilot rule), `motion` (Studio clip window: segments,
release times, travel frames, invulnerable travel). Damage = fraction of caster ATK. Times in s, distances in m.

| Class | Skill (id) | kind | CD s | Stam | Prio | What it does (base) | Pilot `use` (first match wins) |
|---|---|---|---|---|---|---|---|
| Sword & Shield | Shield Rush (`shield_rush`) | dash_strike | 16 | 14 | 1 | Dash up to 6 m (stop 1 m short, i-frames in travel), 110% + stun 0.8 s | peel enemy attacking an ally 2-7 m; or target within 3 m |
| | Iron Guard (`iron_guard`) | stance | 18 | 10 | 0.5 | 3 s stance: damage taken x0.5, up to 2 counters (200%, 0.3 s ICD) vs melee attackers | attacked by 2 within 3 m / boss telegraph within 4 m / self <50% with enemy near; AND enemy within 3 m |
| | Intercept (`intercept`) | ally_leap | 14 | 10 | 0 | Leap to hurt ally (8 m), taunt 3 m 2 s, link: tank takes 40% of the ally's raw damage for 6 s (breaks >10 m) | ally <60% HP being attacked (not self, not already linked) AND self >= 40% |
| | Breaker Slam (`breaker_slam`) | circle | 16 | 14 | 2 | 130% in 3 m, weaken 4 s | 2+ enemies in 3 m or boss in 3 m |
| Great Sword | Reaping Arc (`reaping_arc`) | arc | 14 | 16 | 2 | 550% in 240 deg arc 3 m; counts as a heavy (Cleave, race `heavy_hit`) | 2+ in arc / boss in arc / held 3 s with 1 in arc |
| | Crater Leap (`crater_leap`) | leap_slam | 26 | 14 | 1 | Leap up to 7 m, 350% in 2.5 m, stun 0.4 s | dense point (3 in 2.5 m within 7 m; or 2 farther than 3 m) / boss 3-7 m |
| | Hook Sweep (`hook_sweep`) | pull_circle | 22 | 16 | 2 | Pull enemies in 5 m by 2 m, then 300% in 2.5 m, slow 2 s | loose pack (3 in 5 m, <2 inside 2.5 m) |
| | Battle Trance (`battle_trance`) | self_buff | 24 | 16 | 3 (boss -1) | Haste + 6 s trance: every 2nd basic swing is a heavy; armored | 2+ enemies in 3 m / boss in 3 m |
| Longbow | Heartseeker (`heartseeker_shot`) | shot | 16 | 16 | 2 | 950% hitscan at 12 m, +25 crit, x1.5 vs sunder | best shot in 12 m |
| | Pinning Shot (`pinning_shot`) | shot | 20 | 14 | 0.5 | 275%, shock 1.5 s | enemy within 3 m of a backline ally / enemy closing within 8 m |
| | Rapid Fire (`rapid_fire`) | volley | 19 | 19 | 2 | 4 arrows x155% (retargets if target dies) | target within 12 m |
| | Vault Shot (`vault_shot`) | vault_shot | 20 | 16 | 0 | Backflip 4 m (i-frames), 225% + slow 3 s | nearest enemy within 3 m |
| Magic | Arcane Orb (`arcane_orb`) | orb | 7 | 14 | 2 | Travelling orb 12 m/s, explodes 1800% in 2 m on touch/range end; `count`, `spread_deg` exist | cluster of 2 in 2 m / boss / held 4 s |
| | Repulse Nova (`repulse_nova`) | circle | 14 | 16 | 0 | 550% in 3 m, knockback 2.5 m, slow 2 s | 1 enemy in 2.5 m or 2 in 3 m |
| | Starfall (`starfall`) | delayed_circle | 12 | 22 | 1 | Telegraph 0.8 s at a point within 9 m, then 1250% in 2.5 m, stun 0.3 s | dense point (3, or 2 with elite) / boss within 9 m |
| | Warding Veil (`warding_veil`) | ally_buff | 14 | 19 | 0.5 | Ally within 9 m: damage taken x0.7 for 5 s + haste 3 s | most-attacked ally <60% (self ok) / pilot_support |

Hidden stat keys the engine already reads when a tree node sets them (`engine.gd:375-476`): `knockback`, `repeat` +
`repeat_damage_mul` (echo), `aggro`/`aggro_radius`, `pre_pull`/`pre_pull_radius`, `aftershock`, `thorns`, `pierce`,
`projectile_count` + `spread_deg`, `marked_first`, `alternate`, `last_stun`, `smoke_radius`/`smoke_slow`, `count`,
`attacker_slow`, `link_reflect`, `boss_stun`, `cast_time` (scales the clip window), `origin: target` (remote circle),
`statuses` (list), `bonus_status`/`bonus_mul`, `crit_add`, `crit_chance`, `heavy`.

### 1.3 How the pilot picks and fires them

1. `auto_pilot.gd:66` `decide()` per tick per fighter, order: escape marked ground -> guard arrows -> dodge/guard close
   attacks -> class skill with priority < 1 (`:146-149`) -> walk/kite -> ultimate if `RaceUltimates.ready` and
   `wants_ultimate` (`:177`) -> other skills -> light chain with heavy every `heavy_every` (`:205`). Pinned card: `:222`.
2. `use_rules.gd:24` `pick()`: sort ready skills by `priority` (boss override `boss_priority`), skip cooldown / stamina,
   `choose()` evaluates `use.any_of` (+ `and`) with the 24 conditions; race conditions come from `auto_pilot.gd:420`
   `use_matches`. Deterministic, ties by distance then id. Combo hold: may wait up to 0.6 s for an ally's setup
   (`combos.json` `pilot.hold_max`, `combos.gd:328`).
3. The pick becomes `SimInput.skill_slot` (0..3) + aim (`auto_pilot.gd:280`), then `game_sim.gd:317,393` ->
   `engine.gd:109` `cast()`: checks, `cast_stats()` (base -> tree `skill_upgrade` -> race `skill_mod`, `engine.gd:92`),
   Weave Rhythm free cast, combo cast payoffs, cooldown + stamina paid up front, releases scheduled on clip ticks.
4. `engine.gd:260` `step()` runs travel, releases (`:357` `_release`, one `match kind`), counters, jobs (orbs, delayed
   circles, echo hits, `:733`).

### 1.4 Class-level passives (not in the tree)

| Class | Signature (`signature`) | Solo-only (`solo`) | Gauge mults dealt/taken/support |
|---|---|---|---|
| sword_shield | `aggro` Bulwark: taunt 5 m every 8 s for 3 s | ATK x1.3, HP x1.0, heal 4% on hit | 0.8 / 1.4 / 1.0 |
| greatsword | `cleave`: +15% per extra enemy on a heavy, max +45% | HP +10% | 1.0 / 1.0 / 1.0 |
| longbow | `trigger` Hunter's Mark: first hit on a new target applies sunder | none | 1.0 / 0.6 / 1.0 |
| magic | none | ATK -25% | 1.0 / 0.6 / 1.2 |

Pilot profiles (`pilot` block): line front/back, target rule (`peel`, `densest`, `lowest_hp`+`boss_first`, `nearest`),
shoot/kite range, `heavy_every`, reaction chances, retreat HP, stamina reserve, `skill_min_targets`, `support_skill`,
`prefer_marked`/`mark_status`.

---

## 2. Race ultimates, gauge, combos, statuses

### 2.1 Race passive + ultimate per class (16 cells + 4 defaults)

Data: `data/races/<race>.json` `classes.<class>.{passive, ultimate}`, `default_class`, `synergy` (2/3 of a race in squad).
Runtime: `logic/race_passives.gd` (passives, gauge, triggers, `run_action` `:484`), `logic/race_ultimates.gd` (cast,
burst, zone, jobs). Note: `data/combat/ultimates.json` is the **legacy weapon ultimate** (blade art packs, camera); the
player weapon-ultimate button is off (`auto_pilot.gd:198`); race ultimates replaced it.

| Race | Class | Passive (effect types) | Ultimate (actions) |
|---|---|---|---|
| Human (mastery) | S&S | Rallying Drill: skill cast -> Fortify all allies 3 s, 10 s ICD (trigger) | Commander's Call: taunt 5 m, halve ally skill CDs, Valor 6 s (pulse_aggro, skill_refresh, apply_status) |
| | GS | Wide Arcs: skill radius +25%, dmg +10% (skill_mod) | Masterstroke: 3 x110% arcs, 3rd stuns, hits cut CDs (burst) |
| | LB | Trained Eye: skill hits sunder, skill crit +20 (trigger, skill_mod) | Called Shot: 450% forced crit + sunder on boss/toughest, kill readies skills (burst) |
| | Magic | Archmage: skill dmg +30%, CD x0.85 (skill_mod) | Grand Recital: all 4 skills ready + Recital 6 s (skill_refresh, apply_status) |
| Viking (fury) | S&S | Unbroken: first <35% each wave: shield 25% + Bulwark pulse (trigger self_low_hp) | Unbowed Roar: taunt 7 m, Unbowed buff, 100% fury burst (pulse_aggro, apply_status, burst) |
| | GS | Berserker: ATK up to +40% at low HP, kill heals 6% (low_hp_scaling, trigger) | Ragnarok Whirl: following 3 m zone, 55% fury / 0.5 s, kills extend (zone) |
| | LB | Headhunter: kill -> Rage 8 s + Haste 4 s (trigger) | Executioner's Volley: 220% at lowest HP, x2 <30%, chains on kill x3 (burst) |
| | Magic | Blood Rite: skills cost 5% HP, +40% dmg (skill_mod) | Blood Moon: pay 15% HP, 4 m zone 4 s at densest (zone) |
| Elf (lifebloom) | S&S | Warden's Grove: block heals most-hurt ally 2% (trigger guard_block) | Heartwood Bastion: taunt + 5 m heal/slow grove 6 s (pulse_aggro, zone) |
| | GS | Living Bark: regen at wave start, kills refresh (trigger x2) | Thornbloom Cleave: 180% sweep, 40% of damage heals squad (burst, heal split) |
| | LB | Moonlit Arrow: every 5th shot heals most-hurt 6% (trigger every_n) | Guardian Seedshot: heal 15% + regen, then 4 arrows (heal, apply_status, burst) |
| | Magic | Bloomcaster: skill hits heal most-hurt 25% of dmg (trigger) | Rebirth Bloom: revive downed 35%, heal 20%, regen (heal, heal, apply_status) |
| Runeborn (runes) | S&S | Rune Aegis: +1 rune per hit taken/blocked, at 5 shield 20% + Fortify (charges) | Bastion Glyph: squad shield 15%, taunt (shield, pulse_aggro) |
| | GS | Runic Edge: +1 rune per heavy, at 4 burst 80% + shock (charges) | Runebreaker: leap, 200% + shock, burning glyph zone (burst, zone) |
| | LB | Glyph Shot: +1 rune per basic hit, at 6 Focus + shield (charges) | Glyph Barrage: 6 spread arrows, delayed glyph bursts (burst) |
| | Magic | Runeweaver: +1 rune per skill cast, at 5 squad shield (charges) | Arcane Singularity: 4 m vortex zone, damage -> squad shields (zone) |

Synergy (2 / 3 of a race in squad): Human skill dmg +10% / +20% & CD x0.9; Viking low-HP ATK; Elf healing received + wave
regen; Runeborn wave-start shield + rune gain. Alliance (3 different races): HP +8%, ATK +8% (`data/races/rules.json`).

### 2.2 Ultimate gauge and cast rules

- Gauge per tick (`race_passives.gd:243-246` formula 4.7): `charge_mul x (time/60 x 1.5 + 2.0 x dealt/ATK x class_dealt +
  1.2 x 100 x taken/maxHP x class_taken + 2.0 x support/ATK x class_support) + 4.0 x kills` (`data/races/rules.json:20`).
  No gain while the ultimate runs or from events tagged `ultimate`. Max `ultimate_gauge_max` 100 (`combat.json` rules).
  Tree `gauge_mod` changes start / charge_mul / kill_add / support_mul / low_hp_mul / fire_at / after_cast / discharge_add.
- Ready (`race_ultimates.gd:47`): gauge full, IDLE, grounded, not incapacitated/rooted, not mid class skill, HP >= min_hp.
- Cast (`:63`, `:89`, `:107`): synthetic move `<race>_<class>_ultimate` with `cast_ticks` wind-up (armored; stun/death loses
  it), then `actions` run in order with a shared context, then race event `ultimate_cast`.
- Pilot fires when the cell's `use.any_of` matches or the gauge has been full `max_hold_ticks` (`auto_pilot.gd:407`).

### 2.3 Combos (cross-class states, Boss 2026-11-25)

`data/combat/combos.json`: any hit on a `mark`ed enemy x1.15. 8 states, each with duration and side. Each class skill SETS
states and has payoffs (scope `target` per hit, or `cast` once).

| State | Side | Set by | Paid off by (effect) |
|---|---|---|---|
| stagger (also any stun/shock/sleep/hitstun) | enemy | Shield Rush, Crater Leap, Pinning Shot | Reaping Arc (x1.3), Rapid Fire (6 arrows), Starfall (x1.5 with cluster) |
| cluster | enemy | Hook Sweep | Iron Guard (counter hits cluster), Crater Leap (radius x1.5), Arcane Orb (+20%/target, max x2), Starfall |
| mark | enemy | Heartseeker, Vault Shot | Shield Rush (retarget, longer stagger), Rapid Fire |
| sunder (effects.json status) | enemy | Breaker Slam, Rapid Fire, Starfall | Reaping Arc, Heartseeker (forced crit) |
| airborne (= launched) | enemy | Reaping Arc, Repulse Nova | Intercept (daze), Breaker Slam (x2, consume), Hook Sweep (pull 9 m), Pinning Shot (stun 2 s, consume) |
| taunt | enemy | Iron Guard | Battle Trance (x1.5 duration), Vault Shot (extra shot), Warding Veil (reflect 30%) |
| guarded | ally | Intercept | Repulse Nova (stronger push, x1.2) |
| hasted (= haste status) | ally | Warding Veil | Battle Trance |

Pilot targeting prefers enemies carrying a state its ready skills pay off (`auto_pilot.gd:339-350`).

### 2.4 Statuses (`data/combat/effects.json`, `logic/effects.gd`)

| Status | Kind | Effect | Base ticks | Stacks |
|---|---|---|---|---|
| valor | buff | ATK +20%, DEF +20% | 360 | 1 |
| unbowed | buff | ATK +30%, DEF +40% | 360 | 1 |
| recital | buff | SKILL_DMG +30%, STAREGEN +40 | 360 | 1 |
| rage | buff | ATK +30%, DEF -15% | 480 | 1 |
| fortify | buff | DEF +50% | 480 | 1 |
| haste | buff | MOVESPD +25, ATKSPD +25 | 420 | 1 |
| regen | buff | heal 3% max HP/s | 480 | 1 |
| focus | buff | STAREGEN +30, ULTREGEN +1.5 | 480 | 1 |
| burn | dot | 45% source ATK/s, ignores DEF | 240 | 1 |
| bleed | dot | 15% source ATK/s | 240 | 1 |
| poison | dot | 20% source ATK/s | 480 | **3** |
| slow | debuff | MOVESPD -40, ATKSPD -25 | 300 | 1 |
| weaken | debuff | ATK -30% | 420 | 1 |
| sunder | debuff | DEF -40% | 420 | 1 |
| wound | debuff | HEALING -60% | 600 | 1 |
| curse | debuff | DEF -20%, HEALING -30% | 360 | 1 |
| exhaust | debuff | STAREGEN -60% | 420 | 1 |
| stun | control | cannot act | 75 | 1 |
| shock | control | cannot move/run/dodge (can attack/guard) | 100 | 1 |
| sleep | control | cannot act, breaks on damage | 180 | 1 |

Rules: DoT ticks every 30 ticks; control immunity 120 ticks after a control ends; chance = base +
(EFFECT_ACC + group ACC + per-effect ACC) - (EFFECT_RES + group RES + per-effect RES), RES >= 100 = immune
(`effects.gd:13-48`, `:55` apply). Groups: control, dot, debuff. Stacks refresh duration; DoT damage snapshot `dps` at
apply. Not yet: chill/freeze (named in tree vocabulary `skill_statuses` but no effect entries), stack-scaling ailments,
ailment magnitude from hit damage.

### 2.5 Generic effect machinery the engine already runs

| Capability | Where it exists | Who can use it |
|---|---|---|
| Direct damage, single target | `engine.gd:528` `_hit`, `combat.gd:324` `apply_hit`, `race_ultimates.gd:236` `hit_enemy` | skills / basics / ults |
| Circle AoE (self, remote point, delayed telegraph) | `engine.gd:480` `_circle`, jobs `circle` | skills |
| Arc / cone | `engine.gd:486` `_arc` | skills (+ tree Titan's Swing on heavies) |
| Line pierce (hitscan) | `engine.gd:872` `line_hits` + `pierce` stat | Heartseeker, Pinning Shot |
| Multiple projectiles in spread | `projectile_count`/`spread_deg` (shot), `count` (orb) | Heartseeker, Arcane Orb |
| Travelling projectile w/ pierce, homing, gravity | `logic/projectiles.gd` + `combat.json projectiles` (`combat_data_loader.gd:376-391`) | **basic attacks and monsters only**, not class skills |
| Echo / repeat | `repeat` + `repeat_damage_mul` jobs | Shield Rush, Arcane Orb |
| Chain to next target on kill | race `burst.chain_on_kill` | ultimates only |
| Delayed detonation on hit spot | race `burst.delayed` | ultimates only |
| Persistent / following zone with pulse actions | race `zone` (`race_ultimates.gd:301`) | ultimates and node extra_actions |
| Knockback / pull | `_push_from`, `pull` (`engine.gd:767-806`), node action `pull` | skills, nodes |
| Dash / leap / backflip with i-frames | `motion.travel`, `invulnerable` | skills |
| Taunt | `pulse_aggro` | signature, skills, ults |
| Shield (capped 30% / 50% ult) | `Fighter.add_shield`, action `shield` | race, nodes |
| Heal (capped 6% max HP/s for passives), revive | action `heal`, `revive` | race, nodes |
| Damage taken reduction, link/redirect, reflect | `engine.gd:618` `incoming`, `_taken_mods`, `reflect` action | specific skills/nodes |
| Counter-attack | Iron Guard stance | one skill |
| Cooldown refresh | `skill_refresh` action, `refresh_cooldowns` (`engine.gd:78`) | ults, nodes |
| Charges (runes) with discharge actions | `charges` effect type (`race_passives.gd:416`) | race passives (Runeborn) |
| HP cost per cast | `skill_mod hp_cost` | Blood Rite |
| Status on hit procs w/ ICD | `logic/boss_procs.gd` (own RNG) | boss gear |

---

## 3. Skill tree today

### 3.1 Structure (`data/skill_tree/rules.json`, `logic/skill_tree_data.gd`, `logic/skill_tree.gd`)

Per **card** (one per class), three branches. Tier gate = points already spent in this branch's earlier tiers.

| Branch | T1 | T2 | T3 | T4 | Points to buy all |
|---|---|---|---|---|---|
| Class (`data/classes/<c>.json skill_tree.nodes`) | 4 minor, cost 1, gate 0 (one per skill) | 8 major, cost 2, gate 3, **4 OR pairs** (2 per skill) | 2 major, cost 2, gate 8 | 2 capstone, cost 3, gate 13, OR pair | 19 max legal (4 + 4 pairs x 2 + 4 + 3) |
| Race (`data/races/<r>.json skill_tree.nodes`) | 2 minor, cost 1 | 2 major, cost 2, gate 2 | 2 major, cost 2, gate 6 | 2 capstone, cost 3, gate 8, OR pair | 13 max legal |
| Combo (race file `skill_tree.combo.<class>`) | 1 capstone, cost 3, needs class >= 8 AND race >= 6 | | | | 3 |

Total legal 35 points; earned `points(L) = (L-1) + milestones(10, 20)` = **26 at level 25** (`card_progress.gd:46`,
`data/progression/card_levels.json`). XP only at run end (`card_progress.gd:57`): 30+9w per wave (8), boss 100, win 50.

Class T2 pattern: each of the 4 skills gets a T1 minor upgrade then a choice of 2 majors (e.g. Arcane Orb: Triple Orb vs
Echo Orb; Repulse Nova: Remote Nova vs Dense Nova). This is the only "skill branching" in the game today: 2^4 class-T2
combos x 2 capstones per class.

Respec (`skill_tree.gd:202` reset_class, `:221` reset_race, `:236` on race change): class reset costs 50 gold per refunded
point, race reset free, race change refunds race+combo. Drafts are edited free on the client and saved whole
(`tree_save`); server re-validates (`check` `:70`) and repairs saved trees on load (`repaired` `:246`). Commands in
`logic/commands.gd` (camp only, not during a run).

### 3.2 Node effect vocabulary (validated at load: unknown word = load error)

| Group | Allowed values (source) |
|---|---|
| Effect types | race: `stat_mod`, `low_hp_scaling`, `skill_mod`, `trigger`, `charges`, `aggro`, `cleave`; node-only: `skill_upgrade`, `cell_mod`, `gauge_mod`, `signature_mod`, `pilot_mod`, `mechanic` |
| Events (trigger `on`) | `wave_start`, `hit`, `heavy_hit`, `skill_cast`, `skill_hit`, `kill`, `hurt`, `guard_block`, `self_low_hp`, `ultimate_cast`, + `signature_pulse`, `dodge`, `kite`, `block`, `overheal`, `rune_discharge`, `lethal_hit` (mapping `race_passives.gd:303`) |
| Trigger fields / filters | `chance`, `every_n`, `cooldown_ticks`, `once_per_wave`, `hp_below`, `new_target`; filters `skill`, `min_targets`, `target_has`, `self_below_hp` |
| Actions | `apply_status`, `heal`, `shield`, `burst`, `pulse_aggro`, `zone`, `skill_refresh`, + `pull`, `cleanse`, `skill_status`, `reflect`, `death_save` |
| Targets | `self`, `target`, `allies_all`, `ally_most_hurt`, `enemies_in_radius`, `ally_downed`, `allies_in_zone`, `enemies_in_zone`, `enemy_lowest_hp_pct`, `enemy_highest_hp`, `allies_in_radius` |
| Centers | `self`, `target`, `densest`, `boss_or_highest_hp`, `ally_most_hurt`, `zone` |
| Stats | real stats (sec. 5) + pseudo `HEALING`, `RUNE_GAIN`, `SKILL_DMG`, `CONTROL_IMMUNE` |
| `skill_upgrade` | `{skill, mods:[{stat, op 0 add / 1 mul / 2 set, value}], status?, behavior?}`; applied add -> mul -> set (`skill_tree_effects.gd:348`); behaviours `echo`, `remote`, `leech` (only `remote` changes the engine) |
| `skill_mod` | `damage_mul`, `cooldown_mul` (floor 0.60), `radius_mul`, `crit_add`, `hp_cost`, `min_hp` (`race_passives.gd:120,150`) |
| `cell_mod` | rewrites the race passive / ultimate numbers (`scale`, `*_mul`, `extra_actions`, `extra_effects`, charges/every_n/thresholds); passive scale cap 1.5 |
| `signature_mod`, `gauge_mod`, `pilot_mod` | listed fields in `rules.json:23-31` |
| `mechanic` | 33 ids implemented one by one in `logic/skill_tree_mechanics.gd` (814 lines), e.g. `weave_rhythm`, `grand_archmage`, `deadeye`, `arcane_convergence`, `twin_ultimate`, `overcharge` |

### 3.3 Client

`client/card_character_screen.gd:291` builds `client/skill_tree_tab.gd` (945 lines; layout hard-wired to 4+8+2+2 class,
2+2+2+2 race, combo on top, tier bands) with `client/skill_tree_node.gd` (circle icon, ring states locked / available /
no_points / taken / draft). 112 node icons in `art/ui/skill_tree/icons/`. Texts in `data/skill_tree/texts.json`.

---

## 4. Items

| Topic | Today | Source |
|---|---|---|
| Slots | weapon, shirt, pants, armband, shoes, necklace, earring x2, bracelet x2, ring x2, back, offhand (S&S only) = 14 | `data/items/rules.json` slots |
| Main stat per slot | weapon ATK, shirt/armband/offhand DEF, pants HP, shoes MOVESPD, necklace STAMINA, earring EFFECT_ACC, bracelet ATKSPD, ring EFFECT_RES, back CRIDMG; value by tier | `rules.json main_stat_by_tier`; armour class mults heavy/light/cloth in `equipment_tuning.json armor` |
| Tiers | normal/rare/epic/legendary = 1/2/3/4 substats | `rules.json tiers` |
| Substats | random rows from the same 13 base stats, range x tier mult | `rules.json substat`; `logic/item.gd:19` |
| Enhancement (legacy) | +0..10, 8% main stat per level, success/down/break table | `rules.json enhancement` |
| Refine (live) | +0..12, +1.3% per level, gold 250, falling success with failure floors | `equipment_tuning.json refine`, `logic/refine.gd` (weapon, armour, offhand) |
| Substat upgrade | disabled | `equipment_tuning.json upgrade.enabled false` |
| Tier-up | level-1 starter -> level-15 class/race piece, 2500 gold, main stat x1.5 (x1.8 lvl 20 boss accessories) | `data/items/tier_up.json`, `logic/tier_up.gd` |
| Durability | wear on damage / hits / death, stats fall to 50% at 0 | `rules.json durability`, `logic/wear.gd` |
| Catalog | 55 items: 19 weapons (5 blade, 5 greatsword, 4 longbow, 5 magic), 5 offhand, 16 armour (by class), 15 boss accessories | `data/items/catalog.json` |
| Boss accessory sets | 3 sets, steps 2/4/6 pieces = `stat_mod` % (ATK / HP) x tier_mul | `data/items/sets.json`, `logic/boss_loot.gd` |
| Race weapon set | ONE piece (race weapon) whose step is `cell_mod` on the race passive: scale +10% + a per-class tweak (icd, threshold, every_n, charges, `extra_effects skill_mod` radius/crit/cooldown) | `sets.json race_*`, `logic/race_sets.gd` |
| Boss procs | every boss piece: status on hit/skill_hit, 5-15%, ICD, own RNG | `data/items/boss_options.json`, `logic/boss_procs.gd` |
| Sockets | `Item.relic`: ONE socket per item, only boss Relics (stat_mod %: ATK, CRIRATE, CRIDMG, EFFECT_ACC), free socket/unsocket | `logic/item.gd:24`, `catalog.json relics`, `logic/boss_loot.gd` |

Items that already modify skills: only (a) race weapon set steps (`skill_mod` radius / crit / cooldown via `extra_effects`)
and (b) boss procs firing on `skill_hit`. No item grants a skill, changes a skill's behaviour, adds a support, or carries
affixes beyond base stats.

---

## 5. Stats and damage pipeline

### 5.1 Stat ids

| Stat | Read by | Notes |
|---|---|---|
| HP | `Fighter.max_hp` | |
| ATK | every damage path (6 reads) | all damage scales from ATK only |
| DEF | every damage path | `dmg x (1 - DEF/(DEF+100))`, `defense_constant` 100, min 1 |
| CRIRATE, CRIDMG | `combat.gd:484-487`, `engine.gd:546-550` | crit % and crit multiplier % (base 5 / 150) |
| ATKSPD | `Fighter.attack_speed_factor` | basic move frame rate only; does **not** speed class skill clips |
| MOVESPD | walk speed | x EQUIPMENT_MOVE_FACTOR (armour weight) |
| EFFECT_ACC / EFFECT_RES + CTRL_/DOT_/DEBUFF_ ACC/RES + CTRL_STUN_RES etc. | `effects.gd:36-48` | derived per-effect ids by name |
| HPREGEN, STAREGEN, ULTREGEN, STAMINA | `combat.gd:522-534`, `Fighter.max_energy` | stamina pays skills and dodges |
| Pseudo: HEALING, SKILL_DMG, RUNE_GAIN, CONTROL_IMMUNE | race / status / tree | not item stats |

Stat formula: `(base + sum add) x (1 + sum mul + low_hp_scaling)` (`fighter.gd:47`) -> "increased" (additive %) exists for
stats. Gear totals: `logic/stats.gd:10` (base + items + set + boss sets/relics), race `stat_mod` on top
(`race_passives.gd:87`).

### 5.2 Damage paths (four, not one)

| Path | Formula and hooks in order | File |
|---|---|---|
| A. Basic attack / monster move / projectile / area | ATK x move power x `attack_mul` -> DEF -> crit roll (CRIRATE + crit_bonus) -> Deadeye forced crit -> x mark 1.15 -> x `dealt_mul` (Pack Hunt) x `taken_mul` (Bulwark Guard) -> x cleave (passed in from `resolve_hits:131`) -> guard 45% -> `skill_hit_filter` -> `ClassSkills.incoming` (Veil x0.7, Iron Guard x0.5 + counter, Intercept link) -> shield absorb -> cheat death -> poise/stagger/knockback/launch -> move `effects` statuses -> `hit` event | `combat.gd:324-475`, `:479` |
| B. Class skill hit | ATK x frac x `bonus_status` x combo payoff x mark x `skill_damage_mul` (Pack Hunt, Called Target, Arcane Convergence) -> crit (CRIRATE + crit_add + crit_chance, or payoff forced) x CRIDMG -> DEF -> shield -> cheat death -> combo fire/consume -> `skill_hit` event -> statuses (`stun/slow/weaken/sunder/shock` stats + tree `statuses`). Race `skill_mod` already folded into `damage` at cast. Does NOT run guard, incoming, poise | `engine.gd:528-586` |
| C. Race burst / zone pulse | ATK x atk_mul (x fury) -> DEF ... own copy | `race_ultimates.gd:236` |
| D. DoT, reflect | DoT: snapshot dps x stacks, ignores DEF; reflect / link: flat | `effects.gd:102-142,197`, `engine.gd:712` |

Multipliers are all multiplicative products ("more") scattered across call sites; there is no single modifier list with
additive "increased" + multiplicative "more" buckets per damage type.

### 5.3 Where to hook new rules

- Per hit: `combat.gd:324` (A) and `engine.gd:528` (B) are the natural single points; C and D should be folded into one
  `DamagePacket` pipeline first (see 7.3).
- On-hit triggers: `race_passives.gd:193` `step()` reads the tick's events after hits (`hit`, `skill_hit`, `killed`,
  `blocked`, `skill_cast`, `dodge_started`) and fires triggers; boss procs read the same events (`boss_procs.gd`).
- Per cast: `engine.gd:92` `cast_stats` (base -> tree -> race), `:109` `cast`.

### 5.4 Determinism / online constraints

- One sim RNG seeded by the server (`game_sim.gd:80`), saved in checkpoints (`:698`, `:770`); boss procs use derived
  per-event streams; personal loot its own stream (`:559`). Rules code is otherwise RNG-free (ties by distance, then id).
- All runtime state is plain dictionaries on `Fighter` (`skill_state`, `race_state`, `combo_states`, `effects`,
  `boss_procs`) so checkpoints, rollback and wire carry them with no extra code.
- Server-authoritative: squad rooms run the pilot on the server (`server/rooms/room.gd:555-560`, memory seed
  `fid x 7919 + 1`); clients only send commands (tree_save, equip, card_*) between runs. Tree/gear validated server-side.
- Wire limits: `SimInput.skill_slot` is one byte field 0..3 (`logic/sim_input.gd:17,63,94`); class cast wire
  `logic/net/skill_net.gd` v1 (128 B budget per fighter, skill id string, one cast). **A card with more than 4 active
  skills, or two concurrent casts, needs an input + wire version bump.**
- Data loads are cached statics validated at startup (bad data = load error, tests fail).

---

## 6. Gaps vs a PoE2-like system

| Needed | Today | Gap size |
|---|---|---|
| Free choice of active skills (skill pool, any skill in any slot) | 4 fixed per class, `classes` map in `class_skills.json`; T1/T2 nodes are per-skill | large: data + attach + pilot + UI |
| Support gems / runes that modify a skill | `skill_upgrade` mods (add/mul/set on named stats) only via tree nodes for one named skill | medium: the mod mechanism exists; need item-like sockets per skill and generic (not skill-named) mods filtered by tags |
| Skill tags (projectile, area, melee, spell, duration, fire...) | none; only `kind` and `class` | large: tags drive support compatibility, "increased X damage", conversion |
| Damage types / elements, resistances, conversion, penetration | none (untyped damage, one DEF) | large |
| Increased vs more buckets | stat-level additive % exists; damage multipliers are ad-hoc products | medium: one modifier aggregator |
| Projectile skills: fork, chain, return, pierce, multiple projectiles | skill shots are hitscan; `pierce` and `projectile_count` on shots, `count` on orbs; real projectiles only for basics; chain only on ultimate burst kill | medium-large: route skill projectiles through `logic/projectiles.gd`, add fork/chain/return |
| Ground effects (persistent damage / buff areas) | race `zone`, delayed circle job | small-medium: generalize `zone` to skills |
| Triggers on crit, on dodge, on kill, on status applied, on stun, on block | hit, heavy_hit, kill, hurt, guard_block, dodge (node), lethal_hit, overheal, rune_discharge. Missing `crit`, `status_applied`, `ailment_tick`, `stagger`, `cast_end`, `low_mana`-style | small: add events; vocabulary is extensible |
| "Cast when X" meta skills (trigger a skill) | Grand Archmage copy, Twin Ultimate, Blink Caster free Nova are hard-coded mechanics | medium |
| Minions / summons | none (companions are full fighters with an authority input producer, `logic/companions/brain.gd`) | large |
| Auras / persistent reservation buffs | timed statuses, Bulwark pulse, zones; no reservation resource | medium |
| Charges (power/frenzy/endurance-like) | `charges` effect type (Runeborn runes) with discharge actions | small: reuse |
| Ailments with magnitude from hit (ignite % of hit, shock % more taken, chill, freeze buildup) | DoT = % source ATK, flat; shock = root; no chill/freeze | medium |
| Shared round passive tree (graph, adjacency, keystones, clusters, positions) | per-card 3-branch tier-gated lists, OR pairs, no graph edges or coordinates | large: new data model + validator + UI |
| Weapon-set / skill-per-weapon | skills tied to class; weapon item only stats | design question |
| Item affixes (local and global mods, skill levels) | base stats only; one relic socket | large |
| Skill levels / gem levels / quality | none (card level only gives tree points) | medium |
| Pilot that understands arbitrary skills | 24 hand-written use conditions; each skill has its own rule | medium-large: rules need to come from tags/shape (area, single target, buff, defensive) |
| More than 4 active slots online | input byte 0..3, skill_net v1 single cast | small but needs a wire version bump |

---

## 7. Verdict lists

### 7.1 Reusable as-is

- Deterministic sim, checkpointed plain-dict fighter state, server-authoritative commands with client drafts
  (`skill_tree.gd` draft/check/save/repair pattern).
- Strict load-time validation style (`skill_data.gd`, `skill_tree_data.gd`, `race_data.gd`): unknown words fail tests.
- Status system (`effects.json`, `effects.gd`): buff/debuff/dot/control, ACC/RES layers, control immunity.
- Clip-window timing (`motion` segs -> ticks, travel frames, i-frames, `cast_time` scaling) and the client VFX keying
  (`class_skill/<id>`).
- Trigger engine (events -> filters -> actions -> targets/centers), `charges`, `zone`, `burst` with chain/delayed/spread,
  `shield`/`heal` caps.
- Ultimate gauge formula, race cells, synergy, combo states and their UI badges (as long as the Boss keeps them).
- Card levels / XP / points (`card_progress.gd`, `card_levels.json`), reset pricing.
- Boss procs (status-on-hit with ICD and isolated RNG): a ready template for "X% chance on hit" support/rune mods.
- `Item.relic` socket + socket/unsocket commands: a ready one-socket path for runes.

### 7.2 Needs extension

- `skill_upgrade` mod language: add tag-filtered targets (`skills_with_tag: projectile`) instead of one named skill; keep
  add -> mul -> set order but split into increased / more buckets.
- `class_skills.json`: add `tags`, damage type, base projectile/area descriptors; replace `classes` 4-list with a pool +
  equip slots per card (save format on the card like `skill_tree`).
- Event vocabulary: `crit`, `status_applied`, `stun_applied`, `cast_end`, `projectile_hit`, `zone_tick`.
- Projectiles: let class skills spawn `logic/projectiles.gd` projectiles; add fork / chain / return / split fields there.
- `zone` action: usable from skills/supports, not only ultimates and nodes.
- Pilot `use` rules: generic conditions derived from skill shape (area radius, single target, ally buff, defensive) so new
  skills and supports do not each need hand-written rules; keep per-skill override.
- `SimInput.skill_slot` and `skill_net` wire: version bump for more slots.
- Item: affix rows beyond base stats; sockets count per item (today 1, relic-only).
- Skill tree UI node widget (`skill_tree_node.gd`) can stay; the tab layout cannot.

### 7.3 Must be rebuilt

- **Damage pipeline**: unify paths A-D into one hit function with typed damage, a modifier aggregator (flat, increased,
  more, per tag/type), conversion, crit, penetration/resistance, then the existing post-steps (guard, incoming, shield,
  poise, statuses, events). Today's four copies would make every new mod need four edits.
- **Skill behaviour as data**: the 14 `kind` branches in `engine.gd:_release` and the 33 id-coded tree mechanics should
  become composable components (delivery: melee arc / projectile / area / self / ally / dash; payload: damage, status,
  buff, pull; modifiers: count, chain, pierce, repeat, delay). Existing skills re-expressed in it.
- **Passive tree model**: shared round graph (nodes with position, edges, start points per class, keystones, notables,
  jewel/rune sockets?), new validator (connected path from a start), new respec rules, new UI (`skill_tree_tab.gd`
  layout is hard-wired). Current class/race node content can be re-homed as notables/keystones.
- **Per-card build save format** (`card["skill_tree"]` = class/race/combo lists): replaced by tree allocation + skill
  loadout + supports/runes, with a migration (pattern exists: `skill_tree.gd:305 migrate_old_builds`).

---

## 8. Open questions (for the Boss via PO)

1. **"Rune system" meaning.** PoE2 runes are socketables in gear. We already have (a) Runeborn race runes (a charge
   counter) and (b) one relic socket per item. Are new runes gear sockets, skill supports (PoE2 support gems), or both?
   Name clash with Runeborn runes needs a decision.
2. **Skill pool per card:** does a class card still own its class's skills only (more of them, freely branched), or can any
   card equip any skill whose weapon it holds (PoE2 style, skills from weapon)? This decides whether class = weapon.
3. **Active slot count:** stay at 4 (wire unchanged) or more? The pilot casts everything; more slots means more AI rules.
4. **Shared tree scope:** one tree shared by all 4 cards of a profile (one allocation), or the same graph but each card
   allocates its own points? Where do race nodes and the combo capstone go?
5. **Keep race ultimates, race passives and cross-class combo states** as they are on top of the new system?
6. **Damage types/elements:** introduce fire/cold/lightning/physical (+resists on monsters), or keep untyped damage and
   build depth from tags only? (Elements touch every monster and the item tables.)
7. **Player agency stays "pilot only"?** PoE2 depth assumes the player times skills. Should builds expose pilot settings
   (cast priority, conditions) as part of the build?
8. **Respec cost and migration:** what happens to points already spent in the current tree (refund all, convert to
   levels)?
9. **Online:** must the redesign ship online in the same release (requires input/wire bump), or solo first?
