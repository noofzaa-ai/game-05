# Request sheet: Elder Grove normal family (Sapling, Thorn Guard, Spore Archer, Moss Druid)

From: character-artist (2026-12-04). For: the model team, through the PO.
Prompt: `docs/art/elder_grove_prompts.md` section 2 ("one rigged body per family; types differ by weapon/tint/props", ~1.1 m).

## 1. Sources (Boss FBX 2026-12-04, kept out of git: `C:\Users\wanwi\tmp\grove_monsters_src\`)
| file in Downloads | type | content |
|---|---|---|
| `20261204010247_bdb90d13.fbx` (194 MB, 29 parts) | **Sapling** | the bare family body: bark body, leaf sprout, moss tufts, twig hands. NO club in the file |
| `20261204012826_f2679324.fbx` (171 MB, 25 parts) | **Thorn Guard** | the family body in bark plate armour (helmet, cuirass, pauldrons, greaves) with a thorn collar. NO spear or shield in the file |
| `monster_spore_archer.fbx` = `20261204020037_1d7b8721.fbx` (same MD5) | **Spore Archer** | mushroom cap hood, leaf strap, spore pouch. NO bow in the file |
| `monster_moss_druid.fbx` = `20261204022842_c1cdf8e1.fbx` (same MD5) | **Moss Druid** | leaf robe, moss hair, seed sprout, seed amulet. NO staff in the file |
Front previews: `build/grove_monsters/preview_*.png`.

## 2. Family body decision
The Boss supplied one model per type, but all four are the SAME base ent: the same face, head, limbs and proportions, built at the same
source scale (arms out at y 0.585, hands to |x| 0.53, hips 0.33, brow ~0.95). Each type's costume (cap, robe, armour) is modelled
INTO its file. The precedent is followed this way:
- **Orc family** (one supplied body, the types made from it by tint/gear/clips) is the rule when ONE body is supplied.
- **Mummy types** (each its own body, a shared rig and pipeline) is the precedent when a separate model per type is supplied.
Here the types come as separate supplied models, so each type keeps its own mesh, as the mummy types do (a cap or a robe cannot be
removed from a joined mesh to reuse one "bare" body). But they share ONE family landmark set (`tools/monsters/rig_grove_fbx.py`
`sapling` / `guard` / `archer` / `druid`: the same joint positions for all four), so they have the same skeleton layout and proportions on
the shared rig, and each type has its own weapon and its own clip library (the orc rule). No tint: each has its own painted albedo.

## 3. Sizes, gear, clips (matched to the other families' normals, Boss 2026-12-04)
| type | role | model_height | goblin / mummy / orc of the role | gear (100% on the holding joint) | library (clips) | run foot speed |
|---|---|---|---|---|---|---|
| `sapling` | melee | 1.60 m | 0.98 / 1.8 / 1.7 | wooden club (built here, the player's sword frame) | `monster_clips_grove_sapling`: idle, run, attack_1 club bonk, attack_2 lunging swing, hit, death (the orc grunt's sword-hand picks) | 1.909 |
| `thorn_guard` | knight | 1.75 m | 1.61 / 2.0 / - | thorn spear (sword hand, gripped mid-shaft) + round bark shield with thorns and a moss boss (the player's shield frame) | `monster_clips_grove_guard`: idle, run, attack_1 spear thrust (= slash), attack_2 shield bash (keyed), hit, death (the Bramble Knight's / mummy knight's picks) | 1.334 |
| `spore_archer` | archer | 1.55 m | 1.24 / 1.8 / 1.6 | the player's longbow + string + nocked `arrow` in bark brown (as the orc archer) | `monster_clips_grove_archer`: idle, run, shoot, volley, hit, death (the orc archer's picks) | 2.042 |
| `moss_druid` | mage | 1.60 m | 1.48 / 1.9 / 1.6 | the Boss's REAL seed staff from the Elder Grove weapon sheet (`tools/items/prep_moss_druid_staff_fbx.py` -> `build_moss_druid_staff.py`, the player's staff frame, x1.35 length) | `monster_clips_grove_druid`: idle, run, cast, cast_aoe, blink, hit, death (the orc mage's picks) | 1.894 |
Same clip roles per role as the orc / mummy families (melee and knight attack_1 / attack_2, archer shoot / volley with the nocked arrow,
mage cast / cast_aoe / blink; every type idle, run, hit, death). Every run is floor-planted. `tools/monsters/grove_family_probe.gd`
(the wiring probe's maths at the role's MOVESPD: sapling and archer -12, guard -36, druid -18, as their orc / mummy counterparts):
run rate 1.08-1.15 inside the 0.6-1.4x clamp and 0% foot slide for all four (the other families: 1.01-1.27, 0%).

### Corrections made in the family comparison (2026-12-04)
- Size: first built at the prompt's ~1.1 m (goblin class), the grove normals were the smallest monsters in the game, smaller than the
  hero (1.35 m) and far under the mummy / orc normals of the same role. Re-scaled to the orc / mummy role sizes above (knight the
  biggest, archer the smallest); the Bramble Knight mini-boss (2.0 m) still stands above them.
- Colour: the grove albedos were much more saturated (0.60-0.73 mean HSV saturation) than goblin 0.24-0.49 / mummy 0.19-0.32 /
  orc 0.45-0.57. `build_mummy_family.gd` spec `saturation` 0.75 brings them to 0.46-0.55 (brightness unchanged at 0.33-0.44, the
  goblin / orc range).
- Run: at 1.1 m the runs played above the 1.4x clamp (29-47% foot slide). Re-timed for the final size (sapling run 3.6x, guard 2.8x,
  archer 1.85x, druid 1.8x): 0% slide.
- Weapons: the club / spear / bow / staff follow the player's weapon frames like the orc / mummy gear, so they scale with the body.
- Triangles 3,612-4,131 and one 1024 albedo (168-207 KB) sit in the other families' range (goblins 4.5-4.9k, mummies 1.7-2.3k,
  orcs 3.5-4.1k; 1024 albedos 177-220 KB).
## 4. Rig and art rules
- The shared 102-joint studio05 rig (no donor joint removed or merged) + the 4 unweighted `bandage_*` joints = 106 joints.
- Smooth distance weights on the body / armour / robe (robe and hem blend into the thighs below the hips, up to 45%); small
  accessories (leaves, moss tufts, thorn collar pieces) rigid on their nearest bone; head pieces on the head; hands rigid. Max 4, normalised.
- At most 5,000 triangles; one flat albedo 1024 jpg lossy (no PBR maps); model without textures <= 450 KB; naming
  `Monster_<Name>_<Part>`, +Z forward, feet at the origin; imported without tangents/LODs/shadow meshes (set by hand after the first import).

## 5. Delivered (2026-12-04)
| model | triangles | model bytes (no textures) | albedo |
|---|---|---|---|
| `art/monsters/sapling/sapling.glb` | 3,830 (body 3,746 + club 84) | 378 KB | 1024 jpg 168 KB |
| `art/monsters/thorn_guard/thorn_guard.glb` | 3,612 (body 3,360 + spear 84 + shield 168) | 387 KB | 1024 jpg 207 KB |
| `art/monsters/spore_archer/spore_archer.glb` | 4,131 (body 3,619 + bow 450 + string 20 + arrow 42) | 379 KB | 1024 jpg 174 KB |
| `art/monsters/moss_druid/moss_druid.glb` | 3,823 (body 3,520 + staff 303) | 399 KB | 1024 jpg 190 KB + staff 256 jpg 23 KB |
Libraries: grove_sapling 157 KB, grove_guard 147 KB, grove_archer 173 KB, grove_druid 200 KB.
Rebuild (Blender 5.2, ABSOLUTE out dirs): `squeeze_fbx.py <fbx> <repo>/build/<id> 3400 render` (thorn_guard 2900) ->
`rig_grove_fbx.py <sapling|guard|archer|druid> build/<id>/squeezed.glb build/<id>/rigged.glb` -> (druid) `prep_moss_druid_staff_fbx.py
<weapon sheet fbx> <repo>/build/grove_weapons` + `python -I tools/items/build_moss_druid_staff.py` -> `build_clip_library.gd --
grove_sapling grove_guard grove_archer grove_druid --tol=1.0` -> `build_mummy_family.gd -- sapling thorn_guard spore_archer moss_druid`
-> `--import` (then fix the .import files: no tangents/LODs/shadow meshes, jpg compress/mode=1, detect_3d off).

## 6. Acceptance (checked)
- `tests/test_monster_rig.gd` FAMILY entries (joints, clips and marks, in-place run, budgets, gear meshes, weights, sheet height, lossy import).
- Family comparison: `tools/monsters/grove_family_probe.gd` (height, triangles, run rate and foot slide per role against goblin / mummy /
  orc) and `tools/monsters/family_lineup_shots.gd <out>` (`build/grove_monsters/lineup_<melee|knight|archer|mage>.png`: goblin / mummy /
  orc / grove of the role beside the hero under the Arena camera; `lineup_all.png`: the four families in rows).
- Windowed shots `tools/monsters/grove_shots.gd <out> --family --strips`: `build/grove_monsters/family_<idle|attack|special>_<front|top|close>.png`
  (Warden, hero, Knight, Sapling, Thorn Guard, Spore Archer, Moss Druid in one line) and `strip_<id>_<clip>.png`.
- Not yet: combat.json entries, journeys, the wiring probe.

## 7. Known weaknesses
- The four look alike at phone size from the top camera (same brown body, same sprout on three of them); the archer's cap and the
  guard's shield read best. A tint per type was not added (each has its own painted albedo; the orcs use a light tint per type). The
  whole family is one brown-olive mood, darker and warmer than the bright green goblins / pale mummies: on the green Elder Grove floor
  the contrast still has to be checked on the real map.
- The club, the spear and the thorn shield are tool-built placeholders in flat colours (the FBX had no weapons). The archer's bow is the
  player's longbow recoloured, not a branch bow. Real weapon models from the Boss would replace them like the druid's staff.
- The spear plays sword clips: attack_1 is a sweeping slash, not a thrust (no thrust clip in the player's sets).
- The druid's leaf robe is one shell blended into the thighs: on a wide stride it stretches (narrow stride chosen to limit it).
- The mushroom cap and the robe leaves are rigid/one shell: no secondary motion.
