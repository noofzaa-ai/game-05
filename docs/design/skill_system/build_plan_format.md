# Build plan format v1 (share codes, "sim this build")

Status: v1, 2026-12-02; optional `edge` added 2026-12-03 (backward compatible: codes without it are unchanged). Owners: combat-designer (format, GDScript codec, sim) and ux-ui-designer (Game Studio editor).
Codecs that MUST stay byte-identical: `logic/build/build_plan.gd` (GDScript, authoritative) and
`tools/game_studio/js/plan.js` (`canon` / `encode` / `decode`). `tests/test_build_plan.gd` locks the fixtures below.

## 1. The plan object

| Key | Type | Required | Meaning |
|---|---|---|---|
| `v` | int | yes | format version, must be `1` |
| `card` | string | yes | `gravestroke` / `inkwright` / `vowkeeper` / `swiftquill` (tree start = the card's start) |
| `weapon_kit` | string | yes | weapon family: `blade`, `greatsword`, `longbow`, `magic`, `dagger`, `spear`, `hammer`, `tome` (the last 4 are Phase 2 design kits; the sim uses their kit tags) |
| `gear_band` | int 1-4 | yes | gear band (band 1 goblin, 2 pyramid, 3 orc, 4 grove); also the weapon requirement band |
| `edge` | string | no (default: derived) | the beat-defence edge of the hero's gear (Boss 2026-12-03: every item is pierce XOR keen, so a hero is one edge): `pierce` = PEN/MPEN gear, `keen` = crit gear. Omitted = derived (see below). Any other value is rejected |
| `insight` | bool | yes | Insight points: tree budget 73 instead of 57 |
| `level` | int 1-50 | no (default 50) | card level: rune sockets 1/2/3 at L1/L10/L22, rune Tier II at L12 and III at L28, Ink cap 4 + floor(L x 0.4) (+ tree Ink). Omitted at 50 |
| `nodes` | [string] | yes | allocated tree node ids (start excluded), must connect to the card start through allocated nodes |
| `skills` | [string] | yes | up to 4 skill ids (data/build/skills_full.json), slot order = pilot order on ties |
| `runes` | {skill_id: [{id, tier}]} | yes | runes per chosen skill in the player's socket order, `tier` 1-3 = the tier asked for |
| `squad` | [string] | no | up to 2 partners; each a partner preset id (`partner_wall`, `partner_blade`), a Build Lab build id (`e04_restless_storm`, `ref_inkwright_magic_pierce` ...) or a full `zb1.` code. Missing = the 2 fixed Build Lab partners |
| `scenario` | string | no | the scenario the plan is meant for (`orc_boss` ...); the result row of that scenario has `intended: true` |

Gear = the plan's EDGE (`build_plan.gd edge_of` / `gear_of`): `edge` when given, else derived: a crit-path tree node
(`CRIT_NODES`: Cold Eye, Fine Line, Still Breath, ...) -> `keen`, else `pierce`. The ATTACK axis is not a gear field:
the weapon kit sets it (focus `magic` / `tome` -> MATK + MPEN lines, physical kits -> ATK + PEN) and a hybrid node
(Tempered Ink, Edge Conduit, Twofold Edge) converts ATK/PEN for spell parts (`attack_of` reports
physical / magic / hybrid). Gear is epic mid rolls at `gear_band` (sim_rules.json gear profiles `pierce` / `keen`; the
weapon implicit follows the edge: PEN/MPEN or crit_rate).

## 2. Canonical form and share code

Canonical object (`canon`), in this exact key order:
`v, card, weapon_kit, gear_band, edge (only when "pierce" or "keen"), insight, level (only when != 50), nodes, skills,
runes, squad (only when non-empty), scenario (only when non-empty)`.

- `edge`: kept only when exactly `"pierce"` or `"keen"`; anything else is dropped by `canon` (and rejected by strict decode).
- `gear_band`, `level`, rune `tier` are integers, clamped (1-4, 1-50, 1-3); non-numbers fall back to 1 / 50 / 1.
- `nodes`: strings, de-duplicated, sorted (code-point order).
- `skills`: first 4 kept, order kept.
- `runes`: only keys of chosen skills, in skill order; each entry exactly `{"id", "tier"}`; empty lists dropped.
- `squad`: empty entries dropped, first 2 kept.

**Share code** = `"zb1." + base64url(UTF-8 of the minified canonical JSON)`, alphabet `A-Z a-z 0-9 - _`, **no `=`
padding**. Minified = no spaces (`JSON.stringify(o)` in JS; `JSON.stringify(o, "", false)` in GDScript with every number
an int). Decode accepts padding, a bare code, `#plan=<code>` or a full link (`http://127.0.0.1:8793/#plan=zb1...`).

Strict decode (both codecs): code <= 12000 characters, base64url charset, valid UTF-8 JSON object, `v == 1`, `card` and
`weapon_kit` strings, `gear_band` int 1-4, `edge` absent or `"pierce"` / `"keen"`, `insight` bool, `level` absent or int 1-50, `nodes` / `skills` string lists
(<= 4 skills), `runes` an object of lists of `{id: string, tier: int 1-3}`, `squad` absent or a string list, `scenario`
absent or a string. Anything else is rejected with a message; the result is the canonical object.

### Fixtures (byte-identical in JS and GDScript; tests/test_build_plan.gd)

Fixture A (every normalisation rule: unsorted + duplicate nodes, runes of an unchosen skill, level, squad, scenario):

```json
{"scenario":"orc_boss","squad":["partner_wall","e04_restless_storm"],"runes":{"clean_stroke":[{"id":"heavy_hand","tier":3}],"wide_reap":[{"id":"crowd_breaker","tier":2}],"ember_bolt":[{"id":"kindle","tier":1}]},"skills":["clean_stroke","wide_reap","rending_cut","crater_drop"],"nodes":["might_t2","might_t1","might_t3","might_t1","might_quake_m1"],"level":30,"insight":true,"gear_band":3,"weapon_kit":"greatsword","card":"gravestroke","v":1}
```

```
zb1.eyJ2IjoxLCJjYXJkIjoiZ3JhdmVzdHJva2UiLCJ3ZWFwb25fa2l0IjoiZ3JlYXRzd29yZCIsImdlYXJfYmFuZCI6MywiaW5zaWdodCI6dHJ1ZSwibGV2ZWwiOjMwLCJub2RlcyI6WyJtaWdodF9xdWFrZV9tMSIsIm1pZ2h0X3QxIiwibWlnaHRfdDIiLCJtaWdodF90MyJdLCJza2lsbHMiOlsiY2xlYW5fc3Ryb2tlIiwid2lkZV9yZWFwIiwicmVuZGluZ19jdXQiLCJjcmF0ZXJfZHJvcCJdLCJydW5lcyI6eyJjbGVhbl9zdHJva2UiOlt7ImlkIjoiaGVhdnlfaGFuZCIsInRpZXIiOjN9XSwid2lkZV9yZWFwIjpbeyJpZCI6ImNyb3dkX2JyZWFrZXIiLCJ0aWVyIjoyfV19LCJzcXVhZCI6WyJwYXJ0bmVyX3dhbGwiLCJlMDRfcmVzdGxlc3Nfc3Rvcm0iXSwic2NlbmFyaW8iOiJvcmNfYm9zcyJ9
```

Fixture B (default level 50 = no `level` key):

```json
{"v":1,"card":"gravestroke","weapon_kit":"greatsword","gear_band":1,"insight":false,"nodes":["might_t1"],"skills":["clean_stroke"],"runes":{"clean_stroke":[{"id":"keen_eye","tier":2}]}}
```

```
zb1.eyJ2IjoxLCJjYXJkIjoiZ3JhdmVzdHJva2UiLCJ3ZWFwb25fa2l0IjoiZ3JlYXRzd29yZCIsImdlYXJfYmFuZCI6MSwiaW5zaWdodCI6ZmFsc2UsIm5vZGVzIjpbIm1pZ2h0X3QxIl0sInNraWxscyI6WyJjbGVhbl9zdHJva2UiXSwicnVuZXMiOnsiY2xlYW5fc3Ryb2tlIjpbeyJpZCI6ImtlZW5fZXllIiwidGllciI6Mn1dfX0
```

Fixture C (UTF-8 and the url alphabet: the code contains `-`; codec-only, the scenario is not a real one):

```json
{"v":1,"card":"vowkeeper","weapon_kit":"tome","gear_band":4,"insight":false,"nodes":[],"skills":[],"runes":{},"scenario":"grove_boss??>~é"}
```

```
zb1.eyJ2IjoxLCJjYXJkIjoidm93a2VlcGVyIiwid2VhcG9uX2tpdCI6InRvbWUiLCJnZWFyX2JhbmQiOjQsImluc2lnaHQiOmZhbHNlLCJub2RlcyI6W10sInNraWxscyI6W10sInJ1bmVzIjp7fSwic2NlbmFyaW8iOiJncm92ZV9ib3NzPz8-fsOpIn0
```

## 3. Validation (`build_plan.gd validate`, also in every sim result as `issues`)

Each issue is `{sev, msg}` (result files: the string `"<sev>: <msg>"`). `error` = the sim refuses or drops that part;
`warn` = practice-yard rule, shown but the fight still runs as compiled; `info` = a note. Checks:

- card known; weapon kit known (Phase 2 kits -> info); every node id known;
- tree: every node connected to the card start through allocated nodes, cost <= 57 (73 with `insight`) (error);
- skills: no duplicates (error), <= 4 (or the Single Stroke limit) (error), the skill's weapon requirement met by the
  kit (`requires` vs kit tags; error, the skill is dropped), attribute requirement (warn);
- weapon attribute requirement at `gear_band` (warn);
- runes: known id (error), one per category (error), hard kit need (`needs_kit`, error, not socketed), tag fit
  (`needs_any` / `needs_all` / `needs_none`; error, not socketed, catalogue builds still apply it with a warn), at most 3
  (+1 extra-rune keystone) (error), sockets by `level` (runes past the count are not socketed, warn), tier above the
  `level` cap (capped, warn), tier above what the rune attribute allows (Tier II 15 / III 35 of its attribute, Deep Well
  -5; works at the lower tier, warn), Legend attributes 30 + 15 (warn);
- Ink: sum of rune Ink <= 4 + floor(level x 0.4) + tree Ink (warn);
- squad entries resolvable (warn, default partner used); scenario known (warn); the gear edge (chosen or derived) and
  the attack set (info).

## 4. Sim CLI (`tools/balance/build_lab.gd`)

```
godot --headless --path <repo> --script res://tools/balance/build_lab.gd -- --plan=<zb1 code | path to plan .json>
      [--partners=<id|code>,<id|code>] [--zone=<goblin|pyramid|orc|grove>] [--kind=<boss|wave>] [--seeds=3]
      [--out=<dir | file.json>]
```

- Default: every scenario (8), 3 seeds each; `--zone` / `--kind` filter; `--seeds` 1-50.
- `--partners` overrides the plan's `squad`.
- `--out`: a directory (writes `<dir>/results.json`) or a `.json` file path; relative paths are under the repo
  (`res://`), absolute paths are used as given. Default `build/build_lab/plan/results.json`.
- Prints `plan result: <absolute path> (...)` and exits 0. An invalid code / file exits 2 with `plan: <reason>` on
  stderr (no file written). Plan issues never fail the run; they go into `issues`.
- Deterministic: same plan + arguments -> identical rows (seeds 1000 + i x 7919).
- Speed: one plan x 8 scenarios x 3 seeds takes a few seconds (measured in the Build Lab report).

## 5. Result JSON

```
{
  "v": 1, "kind": "plan", "generated": "tools/balance/build_lab.gd --plan",
  "code": "zb1....",              // canonical share code of the plan that ran
  "plan": {...},                  // canonical plan object
  "issues": ["error: ...", "warn: ...", "info: ..."],
  "squad": ["partner_wall", "partner_blade"],   // the 2 partner sheets used ("squad0"/"squad1" = from a zb1 code)
  "engine": {"id": "E04", "name": "...", "loop": [{layer, id, in, out}]},   // catalogue engine the plan fully holds, or {"id": ""}
  "scenarios": ["goblin_boss", ...], "seeds": 3, "fights": 24, "runtime_ms": 3100, "command": "godot ...",
  "rows": [ {                     // one per scenario, same shape as a build_lab.gd results.json row
    "id": "plan", "kind": "plan", "name": "Plan", "scenario": "orc_boss", "band": 3, "intended": true,
    "card", "weapon", "gear" (= the edge: pierce / keen), "engine", "axes": [], "axis_kind": "", "ref": "",
    "seeds", "wins", "win_rate", "ttk" (median clear time of won fights, s; -1 = never won), "deaths" (fights the plan
    hero died in), "taken" (damage taken per fight), "damage", "squad_damage", "share", "dps",
    "by_source": {skill id | "rune:<id>" | "tree:<id>" | "dot:..." | "basic": damage per fight},
    "produced" / "consumed": {hook: per fight}, "triggers": {skill: fires per fight}, "casts": {skill: per fight},
    "links": {"layer:id:in>out": per fight}, "loop_steps": {"layer:id:in>out": per fight}, "loop_rate", "loop_closed",
    "trigger_rejected", "unmet": [strings]
  } ]
}
```

No `dps_ratio` (a single plan has no scenario median). The Game Studio runner (`tools/game_studio/runner.py`) calls the
CLI with `--plan=<code> [--zone= --kind=] --seeds=N --out=<tmp dir>` and returns this object as `result`.
