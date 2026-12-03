# zorx Game Studio

A local, read-only web page for looking at the game's data. Right now it covers the new build system: cards, the
round tree, skills, runes, hooks, engines, weapons, the damage model and Boss decisions. Items, monsters, maps/zones,
statuses, audio and VFX are planned sections. They appear as "coming soon" tiles that already show the raw rows from
the game data.

It is static HTML/JS/CSS: no build step, no dependencies, and it never writes game data. The only thing you edit is
your own build plans (kept in the browser, shared as codes/links); an optional local runner can simulate them.

## Use it

```sh
python -I tools/ui/studio_icons.py                       # (after new icons) copy review icons into img/icons
python tools/game_studio/extract.py                     # regenerate catalog.json (one command, re-run after any data/doc change)
python -m http.server 8793 --bind 127.0.0.1 --directory tools/game_studio
# open http://127.0.0.1:8793/
```

Optional check (screenshots of every section at desktop and phone-landscape size, and a check for JS errors):

```sh
python tools/game_studio/shots.py --channel chrome      # writes build/catalog_shots/ (gitignored)
```

It needs `pip install playwright`. `--channel chrome` uses the installed Chrome; run `playwright install chromium` to
use the bundled browser instead.

## Plan, share and simulate a build (Round tree tab)

The **Round tree** tab has a build-plan editor under the tree. The tree in plan mode (✎) is the plan's tree part; below it
you set the rest:

1. **Card + tree**: pick the card above the tree, press ✎ and click nodes (Insight = 73-point budget).
2. **Weapon kit** (8 kits; dashed tiles marked *Phase 2* are design-only weapons), **gear band** 1-4, card **level**
   1-50 (rune sockets 1/2/3 at L1/L10/L22, Tier II L12, Tier III L28, Ink `4 + floor(L x 0.4)`). It is the optional
   `level` field of the plan (right after `insight`), left out of the code at the default 50 so older codes stay valid.
   On a phone, "↓ ไปที่แผนบิลด์" in the tree toolbar jumps to the editor ("↑ กลับไปต้นไม้" goes back).
   **Edge** (เจาะ pierce / คริ keen / auto): each item is pierce (PEN/MPEN) or keen (crit), never both, so a hero has
   one edge. Auto leaves `edge` out of the code and the sim derives it (a crit-path node -> keen, else pierce; the page
   shows the derived edge). The attack axis is not chosen: focus kits = magic, a hybrid node = hybrid, else physical.
3. **4 skill slots**: the picker lists usable skills first; skills whose attribute requirement is not met are shown
   greyed with the reason (the practice-yard sim still runs them and reports it); skills the weapon cannot use are hidden
   behind "show unusable".
4. **Runes** per skill: the picker only offers runes that fit the skill's resolved tags, one per category, one Legend;
   tier I/II/III buttons show the attribute requirement (dashed = not met: the rune works at the highest tier you meet).
   The Ink meter shows used / cap (level cap + tree Ink nodes).
5. **Squad**: two partners (default = the Build Lab's 2 fixed partners; or a partner preset, a Build Lab build, or one
   of your saved plans).
6. **Checks**: a live list of errors / warnings / notes. It is a *preview* that mirrors
   `logic/build/sim/sim_content.gd` compile_hero(); **the sim is authoritative**.

**Share**: "Copy code" gives `zb1.<base64url(minified JSON)>` (format: `docs/design/skill_system/build_plan_format.md`,
GDScript codec `logic/build/build_plan.gd`, JS codec in `js/plan.js`). "Copy link" gives
`http://127.0.0.1:8793/#plan=zb1....`; opening it loads the plan as a new saved plan. "Paste code" accepts a code or a
link. Saved plans live in this browser's localStorage (rename, ⧉ duplicate, ✕ delete, or start from any Build Lab build).

**Simulate**: start the local runner once and leave it open:

```sh
python tools/game_studio/runner.py      # http://127.0.0.1:8794, stdlib only; GODOT_BIN=<path> to pick Godot
```

Then press "▶ Sim this build" (pick zone + boss/wave or all scenarios, seeds, and optionally a second saved plan to
compare side by side). The runner runs only
`godot --headless --path <repo> --script res://tools/balance/build_lab.gd -- --plan=<code> [--zone= --kind=] --seeds=N --out=build/build_lab/runner/job_*`,
one job at a time (busy = 409), with a timeout (`RUNNER_TIMEOUT_S`, default 600 s), after strict checks of the code
(`zb1.` + base64url, <= 12000 chars), zone, kind and seeds. It answers only the studio origin
(`http://127.0.0.1:8793` / `localhost:8793`) and binds to 127.0.0.1. Results show win rate, time to clear, damage
taken, DPS, damage pies by skill/rune/node and by layer, hooks fired, triggers, loop steps and the issues the sim
reports. Without the runner (or while `build_lab.gd` does not yet accept `--plan=`), the button shows the command to
copy and a file picker to open the resulting `results.json`. The static server on 8793 works without the runner.

`plan_data.json` (skill tags/requirements, rune needs, kit tags, weapon requirements, Ink/rule nodes, partner presets,
Build Lab builds, scenarios) is generated by `python tools/game_studio/plan_data.py`; re-run it after any
`data/build/*.json` change. Browser check: `python tools/game_studio/shots_plan.py` (build a plan, copy code + link,
reload via link in a fresh browser, paste, sim or fallback; also renders results from a faked runner using
`build/build_lab/results.json`) writes `build/catalog_shots/plan_*.png` and fails on JS errors.

## Files

| File | What it is |
|---|---|
| `extract.py` | Reads `data/**/*.json` first and the design docs only for content not yet in data. Writes `catalog.json`. Prints count checks and extraction notes. |
| `catalog.json` | Generated. Do not hand-edit. |
| `sections.json` | **The section registry.** Each entry is one tab or tile: `id`, Thai/English title, `status` (`live` / `soon`), `renderer`, `dataset` (a dotted path into catalog.json), `columns`, `filters`, `detail`, `sources`. |
| `index.html`, `css/studio.css` | The page shell. Ink-on-paper look; axis colours are Might red, Arcana blue-violet, Spirit green, Grace gold. |
| `js/app.js` | Loads the registry and catalog, handles tabs/routing (`#section/arg`), and draws the generic filterable table. |
| `js/views.js` | Custom views: overview, round tree, hooks graph, damage and stats, decisions. |
| `js/damage.js` | JS mirror of `logic/build/damage.gd`, used by the calculator. **If damage.gd changes, update this file.** The Damage tab re-checks the mirror against the numbers in the docs and shows a check mark or a cross for each. |
| `shots.py` | Screenshot and JS-error check. |
| `js/icons.js` | Icons gallery (dark/paper, 48/128, rune tier I/II/III). |
| `img/icons/` | **Review copies** of the build-system icons (8-bit PNG, 48 + 128 px, tier overlays, `manifest.json`), made by `python -I tools/ui/studio_icons.py` from `art_source/codex_review/build_icons/final/`. Not approved for the game; not in `art/`. `img/.gdignore` keeps Godot from importing them. |
| `js/build_lab.js`, `build_lab.json` | **Build Lab** tab: latest headless fight-sim results (engine loops closed, the 3x2 grid attack (physical/magic/hybrid) x edge (pierce/keen) per scenario + under-capped keen, cross-axis vs pure, outliers, per-build drill-down with damage pies and hook flow). `build_lab.json` is a committed snapshot written by `python tools/game_studio/extract.py` (or `--lab` for only this) from `build/build_lab/results.json` of `godot --headless --path . --script res://tools/balance/build_lab.gd` (~4.5 min). The page never runs Godot; it shows the command to copy. |
| `js/plan.js`, `plan_data.py`, `plan_data.json` | **Build plan** editor under the round tree: plan codec (`zb1.`), live checks (preview of the sim's rules), saved plans, share code/link, sim panel. `plan_data.json` is generated by `plan_data.py` from `data/build/*.json`. |
| `runner.py` | Optional local sim runner on 127.0.0.1:8794 (stdlib only) for "Sim this build"; runs only `build_lab.gd --plan=`. |
| `shots_plan.py` | Plan editor checks + screenshots `build/catalog_shots/plan_*.png` (desktop + phone landscape), fails on JS errors. |
| `shots_icons.py` | Screenshots of Skills / Runes / Icons to `build/catalog_shots/icons_*.png` + JS-error check. |

## Data priority

1. Real game data (`data/build/*.json`, and `data/items`, `data/combat`, `data/world`, `data/audio`, `data/maps` for
   the planned sections).
2. Design docs (`docs/design/skill_system/phase1_*.md`, `stats_items_monsters.md`, `design_v3.md`) for content that is
   not in data yet.

Rows that exist only in a doc carry the badge **แบบ** ("design only / ยังไม่อยู่ในเกม"). Rows found in data carry
**ในเกม**. Today only the Phase 0 test content is in data: 7 skills (Ember Bolt matches the design), 10 runes (9
match), a 20-node test tree, 4 weapon kits, the damage rules, the item tables and the monster defence tables.

## Add a section

1. If it needs new data, add a dataset in `extract.py` (see `future_datasets()`) that returns a list of row dicts.
2. Add an entry to `sections.json`. Use `"renderer": "table"` with `columns`/`filters`, or `"auto_columns": true` for a
   quick view.
3. To promote a planned section, change its `status` from `soon` to `live` and give it real columns.
4. Only a section that needs a special picture (a graph, a calculator) needs a new function in `js/views.js`,
   registered as `S.views.<renderer>`.

Column types: `text id tags hooks status axis axes axisattr axiscell attr card chain costs num bool json`. Filter types:
`select` (for an array field, a row matches if any value matches) and `search`.

## Known limits

- The round tree tab draws all 543 nodes and 625 edges of `data/build/tree.json` (generated by
  `tools/build_tree/gen_tree.py`, `js/tree_full.js`): zoom/pan, click a node for details, shortest path from the chosen
  card (BFS, other starts are walls), colour by axis or type. Path costs are measured on that graph.
- Keystones have no consumes/produces columns in the docs. Their hooks are read from each keystone's "New loop" text
  (`a -> b`), and some keystones have none (shown as "ดูข้อความ", see the text).
- Skill `set` and `delivery_family` are derived from free-text doc columns, for filtering only.
- Producer/consumer counts on the Hooks tab come from the pieces' own columns, so they can differ slightly from the
  hand count in grammar §7.
