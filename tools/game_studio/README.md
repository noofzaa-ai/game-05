# zorx Game Studio

A local, read-only web page for looking at the game's data. Right now it covers the new build system: cards, the
round tree, skills, runes, hooks, engines, weapons, the damage model and Boss decisions. Items, monsters, maps/zones,
statuses, audio and VFX are planned sections. They appear as "coming soon" tiles that already show the raw rows from
the game data.

It is static HTML/JS/CSS: no build step, no dependencies, no editing.

## Use it

```sh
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

- The round tree is drawn as regions and clusters, not all 543 nodes. The path costs are the design estimates from
  design_v3 §2.3, not shortest paths on a real graph (the real tree is not in data yet).
- Keystones have no consumes/produces columns in the docs. Their hooks are read from each keystone's "New loop" text
  (`a -> b`), and some keystones have none (shown as "ดูข้อความ", see the text).
- Skill `set` and `delivery_family` are derived from free-text doc columns, for filtering only.
- Producer/consumer counts on the Hooks tab come from the pieces' own columns, so they can differ slightly from the
  hand count in grammar §7.
