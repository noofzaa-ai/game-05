# Boss cards — pending verification

2026-12-08: implementation is **not complete or verified**. No push or deployment is authorized.

Five cards in `data/items/boss_cards.json`, all **placeholder +10 ATK** on physical weapons or **+10 MATK** on magic weapons. Independent 1% rolls in `BossLoot.grant`, after existing rewards, scaled by the same player loot factor. Pyramid rolls both cards independently and can award both. Cards use a profile counter bag, with discovery retained separately for the handbook while socketed. One socket per weapon; server commands `boss_card_socket` / `boss_card_unsocket`, camp only. Selling/discarding returns the socketed copy; destroyed saved weapons release on load repair. Existing enhancement commands remain disabled.

Fight path: `Stats.totals` adds `BOSS_CARD_ATK` / `BOSS_CARD_MATK`; `logic/build/stat_bridge.gd:hero_sheet` adds these directly to the corresponding attack channel, used by `LiveFight.add_hero` and `refresh_gear`. The legacy ATK total is not modified, avoiding accidental magic/physical cross-credit.

The handbook and reward/socket views reuse `CardDeckScreen.HubCard`, `CardPortrait`, and `CardHolo` with gold parameters. Backdrops are intended to be rendered from actual zone maps by `tools/shots/boss_cards_backdrops.gd`; final PNGs have **not** been generated or inspected. Their painted-style match remains open. No web first-load/total pack size before/after measurement exists yet.

## Blockers

The provided Godot executable is outside the accessible sandbox. Its launch failed; required escalation was rejected by automatic approval review with `approval request failed`. Git staging also failed writing the external worktree index (`C:/Users/wanwi/project/game05/.git/worktrees/game-05-build/index.lock`); required escalation was rejected with the same reason. No commits were possible. Do not work around either permission boundary.

## Required follow-up once permissions are enabled

Use the user-supplied Godot 4.7.2 console executable, from this worktree, with a timeout. `tools/shots/boss_cards_proof.ps1` prepares the backdrop/import pass and captures all ten views; inspect them afterwards. Static JSON/schema checks and scoped `git diff --check` passed; these do not establish GDScript compilation or runtime correctness.

Required checks:

1. Run `--path . --script res://tools/shots/boss_cards_backdrops.gd` in windowed mode to generate the zone images.
2. Run `--headless --path . --import` once. Leave pre-existing modified imports and untracked UIDs untouched; stage only newly created boss backdrop imports after checking lossy quality/no mipmaps/size limit.
3. Run `--headless --path . --script res://tests/run_some.gd -- test_boss_cards test_boss_loot test_ui_tokens test_ui_import_budget test_card_deck test_build_fight`.
4. Run `--headless --path . --script res://tests/run_all.gd`, comparing failure names against `build/build_ui/fails.txt`.
5. Run `--path . --script res://tools/shots/boss_cards_shots.gd` windowed, inspect every PNG under `build/boss_cards/`, and fix visual issues at both 1280x720 and 844x390. Required: all five cards with distinct zone backgrounds, tilt/flip, mixed collection, socket, and drop.
6. Measure web first-load and total pack size before/after; report MiB delta. No deployment.
7. Update the status in AI_SYNC/PROGRESS. Stage only owned explicit paths in small logical commits, each message ending `Co-Authored-By: Codex <noreply@openai.com>`. No branch switch, push, reset, or deployment.

Open balance decision: approve or revise +10 attack per card after playtesting. Technical verification and backdrop acceptance remain open.
