# ADR 0002: New build system module (`logic/build/`) beside the old skill engine

Status: accepted (Boss, 2026-11-30, decision D1 of `docs/design/skill_system/design_v3.md`). Phase 0 implemented.
Number: 0002 was free (existing ADRs: 0001, 0003, 0019) and is the number the design documents already cite.

## Context
The current build layer is class x race: 16 hard-coded class skill `kind`s (`logic/class_skills/`), 16 race passives and
16 race ultimates with a gauge (`logic/race_*`), a per-card 25-node tree with 33 mechanics hard-coded by id
(`logic/skill_tree*`), four separate damage paths and no damage types or tags (`current_state.md`).
The Boss decided (2026-11-30): no classes, no races, **no ultimates at all** (no slot, pool or gauge), 4 hero cards
locked to the 4 axis starts of one round tree (~543 nodes, level cap 50), weapons free, squad = 3 equal cards, Insight
points kept (0 until quests exist). Old skills and ultimate effects need not be preserved; new skills are designed
fresh. The new system must be built **alongside** the old one and proven in the practice yard while the live game keeps
working.

## Decision

### 1. Module boundary
`logic/build/` is a new pure-rules module (ADR 0001 rules: no nodes, client, input or `GameState`; checked by
`tests/test_build_data.gd`, which also walks this sub-folder). It **never imports** the modules it will replace
(`logic/race_*`, `logic/class_skills/`, `logic/skill_tree*`, any ultimate code), also test-checked, so they can be
deleted without touching it.

| File | Owns |
|---|---|
| `vocab.gd` | the closed vocabulary code implements: damage types, deliveries, requirement words, rune categories and stage order, modifier stats/kinds, rune ops, ailments, trigger events, node kinds, axes |
| `modifiers.gd` | the modifier language: `{stat, kind, value, tags, not_tags, against, type, from, to}`; tag matching; increased (sum) / more (product) / add buckets |
| `damage.gd` | the one typed damage pipeline for every hit (below) |
| `skill_build.gd` | composes a skill from data + runes (fixed rune order), tag resolution, strike planning with caps, trigger rules |
| `tree.gd` | round tree: allocation validity, path cost, mods of an allocation |
| `loadout.gd` | one hero's build (card + weapon family + up to 4 skills + tree) -> compiled skills + mods; resolves a cast |
| `build_data.gd` | loader + strict validator for `data/build/` |

Reused later from the existing engine (not duplicated): `Fighter` stats/statuses, `logic/effects.gd`, projectiles,
the sim RNG and checkpoints, `SimInput.skill_slot` (4 slots, wire unchanged).

### 2. Data layout (`data/build/`)
| File | Content |
|---|---|
| `rules.json` | damage constants (crit, defense constant, resist cap/floor, damage-taken cap, min damage) and skill rules (runes per skill, cooldown floors, chain falloff, triggered penalty, trigger interval, caps) |
| `tags.json` | the closed tag list; anything else is a load error |
| `kits.json` | weapon family (catalog `weapon_type`) -> kit tags (`melee`, `two_hand`, `shield`, `bow`, `focus`) |
| `cards.json` | the 4 hero cards: tree start, default weapon family, default outfit (follows the card). Names provisional |
| `skills.json` | skill = delivery (`melee_arc`, `projectile`, `area`, `ground_zone`, `self_buff`, `ally_buff`) + payload (power x ATK, type split, ailments) or buff + authored tags + `requires` + cooldown |
| `runes.json` | rune = category + ink + needs (any/all/none tags) + structural `ops` + `mods` |
| `tree.json` | nodes (kind, axis, mods) + undirected edges |
Later files (Phase 1+): squad/points budgets, power costs, Disciplines, face styles. Strict validation (unknown key,
word, tag, stat, op, kind, id, wrong type, backward conversion, disconnected tree, card on a non-start, a start with
stats) = load error, as `logic/class_skills/skill_data.gd` does. Keys beginning with `_` are comments.

### 3. Rules fixed in code (design contract)
- **Damage pipeline** (every hit): base per type (ATK x power x split) -> conversion (forward-only `from -> to` along
  physical, fire, frost, storm, blight; then "any -> to" for Element runes; at most 100% out of a type) -> gain-as-extra
  (from post-conversion, never re-converted, never chained) -> per portion `(1 + sum increased) x product(more)` over
  mods whose tags match the hit tags **plus every type the portion has been** -> crit (one roll, always drawn; chance
  capped; multiplier >= 1) -> mitigation (physical by DEF/(DEF+k); elements by resist capped at 75, minus penetration,
  floored at -50; immunity = 0, never pierced) -> target damage-taken mods (reduction capped at 75%) -> round, min 1.
- **Mods target tags, never skill ids** (the validator rejects a `skill` key). New skills are scaled by the tree as soon
  as they carry the tags.
- **Rune order**: Shape -> Element -> Power/Tempo -> Affliction -> Ward -> Trigger, whatever the socket order; tags are
  re-resolved after each rune, so later needs see earlier changes; one rune per category; max 3 per skill (rules).
- **Caps** (rules, not tuning): hits per cast 24, projectiles per cast 12, cooldown floor 1 s and x0.4 per rune,
  triggered casts 20% less, triggers never fire from an event raised by a triggered cast (no chains), min trigger
  interval 1 s.
- **Tree**: allocation only along edges from the card's own start; other starts are walls; nothing may add an edge.

### 4. Determinism and online
- No engine physics, no wall clock, no `randi()` globals: all randomness comes from a caller-owned
  `RandomNumberGenerator` (the sim RNG in fights). The draw count per hit is fixed (1 crit roll + 1 per ailment) and
  independent of build choices, so client prediction and server replay stay in step.
- Every loop over damage types uses the fixed order in `vocab.gd`; mod sums run in list order; tree mods are gathered
  in sorted node-id order; rune order is total (stage, category, id). Same data + same seed = identical results (tested).
- The server stays authoritative: the room validates a submitted build with the same `Loadout.assemble()` (Phase 3).
  The 4-slot input stays; a later `skill_net` v2 carries rune visual ids per cast.

### 5. Coexistence (feature flag)
- Phase 0: nothing in the live game calls `logic/build/`. No journey, room, save or wire change.
- Phase 1: the practice yard runs fights on the new module behind a dev-only flag that is **off by default**.
- Phase 2: each journey switches by a **journey data flag** (`"build_system": "v2"` in `data/journeys/*.json`); the old
  engine stays frozen as the fallback for journeys not yet switched. No new features go into the old engine.

### 6. Deleted later (Phase 3, after one release on the flag and real play acceptance)
`logic/race_data.gd`, `race_passives.gd`, `race_ultimates.gd`, `race_sets.gd`, `race_drops.gd`;
`logic/class_skills/` (engine, skill_data, use_rules, combos as written today); `logic/skill_tree_*` and their data;
`data/races/`, `data/class_skills/`, class/race trees in `data/classes/`, `data/combat/ultimates.json`; the ultimate gauge,
race picker/badge/ring client files and their tests (design v3 10.1 list, minus the ultimate pool, which no longer
exists). A no-reference test then proves the old modules are gone.

### 7. Migration plan (summary)
Phase 0 foundation (this) -> Phase 1 yard prototype (real skills designed fresh, generic pilot, more runes, tree slice,
path-cost lint, build lab) -> Phase 2 content + switch-over per journey + one-time idempotent save migration (class card
-> axis card, race -> free face style, all tree points refunded, levels/gear/look kept; no ultimate to migrate) ->
Phase 3 delete old modules, online build validation, wire bump.

## Consequences
- Two skill systems exist until Phase 3; the old one is frozen. Balance between them matters only at each journey's
  switch, checked with one smoke sim per journey.
- All content becomes data; adding a skill, rune or node needs no code unless it needs a new vocabulary word (then it is
  a reviewed code change in `vocab.gd` + its implementation + a test).
- Cost of changing later: the damage order and the modifier language are the expensive parts; they are locked by
  `tests/test_build_damage.gd`.
