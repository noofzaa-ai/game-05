# Request sheet: Bramble Knight (Elder Grove MINI-BOSS)

From: character-artist (2026-12-03). For: the model team, through the PO.

## 1. Source and role
- Source: the Boss's FBX `20261203203120_14779ae0.fbx` (169 MB, 25 loose parts, 2.39 M triangles, no rig, no animation, one 4096 PBR set; the prompt is `docs/art/elder_grove_prompts.md` section 3). It holds ONE bark knight: a bark body with a skull-like bark face and glowing yellow eyes, a thorn-bramble crown with two leafy branches, bark plate armour (chest plate and pauldrons with leaf emblems, tassets, knee plates), a long moss cape, a cream leaf tabard in front and a dark one behind, open bark hands with green cuffs. T-pose. Empty hands (no whip, no shield in this file: they are in the weapon sheet, below). Kept out of git: `C:\Users\wanwi\tmp\grove_monsters_src\`.
- Weapons: the Boss's weapon FBX `20261203221224_4d8b0430.fbx` (132 MB, 10 parts, 1.66 M triangles) is a SHEET of five Elder Grove weapons, not one weapon: two vine-loop staves, a vine staff with a glowing orb and a hanging lantern, a **kite bark shield** (the same leaf emblem as the knight's chest plate) and a **vine crook with a thorny lash hanging from its head** (the "thorn-vine whip"). The knight carries the shield and the whip. The three staves are not used yet (candidates for the family's Moss Druid / the family caster).
- Role: the zone MINI-BOSS (enemy id `bramble_knight`, family `grove`). **Not yet in combat data or any journey.** Size: `model_height` 2.0 m (the prompt's ~2 m; the Mummy Knight is 2.0 m).

## 2. Clips (all from the player's Sword & Shield set, `body_sword_shield.glb`: the whip sits in the sword hand)
| game clip | suggested move | source clip | what it shows |
|---|---|---|---|
| `idle` | - | `idle_4` | shield up, steady, chin up, wide stance |
| `run` | walk | `run` at 1.6x | the knight's HEAVY STOMP, pelvis straightened 12 deg (an armoured knight, upright), stride x1.2, shield held in front, whip arm swinging low; every step planted |
| `attack_1` | whip lash (light) | `slash` from 0.8 s | drawn back over the shoulder, lashed 1.4-1.7 s, a keyed trunk lunge into the lash |
| `attack_2` | shield bash (skill) | `idle_4` + the mummy knight's keyed bash layer | twists the shield back, drives it forward at 0.68-0.8 s |
| `block` | bark wall (skill) | `block` 1.4x then `block_idle` | the warlock's bulwark without the hop: low wide stance, trunk into the shield, held ~3 s |
| `hit` | - | `impact` 1.4x | recoils behind the shield |
| `death` | - | `death` from 0.4 s at 1.6x | falls |
Library: `art/animations/monster_clips_bramble_knight.glb/.json` (168 KB, 7 clips), built by `tools/monsters/build_clip_library.gd -- bramble_knight --tol=1.0`. Run `foot_speed` 0.771.

## 3. Rig
- The shared 102-joint studio05 rig (no donor joint removed or merged) + the 4 `bandage_*` joints (unweighted) = 106 joints.
- Landmark rig `tools/monsters/rig_grove_fbx.py knight`: smooth weights on the bark body (incl. the right arm, which is part of the body mesh), the left arm pieces, pauldrons, shoulder moss, tassets, shins and feet; the moss cape and both tabards blend from the hips into the thigh on their side below the belt (up to 35%, the warlock's value); rigid: face, crown, crown branch on the head, chest plate and back moss on the chest, knee plates and ankle moss on the shins, the hands.

## 4. Art rules (same as the Orc Warlock, section 4 and 6c)
- At most 5,000 triangles for the whole model; one flat painted albedo <= 1024 px lossy, no PBR maps, no baked ink; model (without textures) and each texture <= 450 KB; naming `Monster_BrambleKnight_<Part>`, +Z forward, feet at the origin.
- Real weapons (`tools/items/prep_bramble_knight_weapons_fbx.py` -> `tools/items/build_bramble_knight_weapons.py`): decimated, the base colour re-baked into one compact UV each (256 px). The whip on the player's sword grip (`mixamorig_RightHand`, the level-15 Sword & Shield frame), the fist just above the round pommel, length the player's sword x1.05; the shield on `mixamorig_LeftForeArm` in the race shield's frame (face out, kite point toward the hand) at the player's shield x1.15. `build_mummy_family.gd` gear `grove_whip` / `grove_shield`.
- The lash is part of the rigid whip mesh (100% on the hand): it does not swing.

## 5. Delivered (2026-12-03)
| file | triangles | size |
|---|---|---|
| `art/monsters/bramble_knight/bramble_knight.glb` | 3,991 (body 3,235 + whip 258 + shield 498) | about 442 KB without textures (limit 460,800 bytes) |
| embedded albedos | body 1024 jpg (220 KB), whip and shield 256 jpg (~22 KB each) | |
| `art/animations/monster_clips_bramble_knight.glb` | - | 168 KB |
Rebuild (Blender 5.2, absolute out dirs): `squeeze_fbx.py <knight fbx> <repo>/build/bramble_knight 3100 render` -> `rig_grove_fbx.py knight build/bramble_knight/squeezed.glb build/bramble_knight/rigged.glb` -> `prep_bramble_knight_weapons_fbx.py <weapon fbx> <repo>/build/grove_weapons` -> `python -I tools/items/build_bramble_knight_weapons.py` -> `build_clip_library.gd -- bramble_knight --tol=1.0` -> `build_mummy_family.gd -- bramble_knight` -> `--import` (no tangents/LODs/shadow meshes, jpgs lossy).

## 6. Acceptance (checked)
- `tests/test_monster_rig.gd` FAMILY entry (joints, clips and marks, budgets, whip and shield meshes present, sheet model_height 2.0, lossy import).
- Windowed shots `tools/monsters/grove_shots.gd` (`build/grove_monsters/ingame_*.png`, `strip_bramble_knight_*.png`).
- Not yet: wiring probe and the mini-boss data checks (need the combat.json entry).

## 7. Known weaknesses
- The whip is a vine crook with a short rigid lash, not a long flexible whip: on the lash it reads as a club swing. A real whip needs a chain of joints, which the shared rig does not have (no new joints without the Boss).
- The shield came out at 498 triangles (the per-part floor kept the thorn frame); the model is ~18 KB under the byte limit, so no room for more gear.
- The cape is one shell: on the wide block stance it stretches between the legs (as the warlock's coat).
- The body mesh includes the right arm but the left arm is separate pieces: small seams at the left shoulder in raised poses.
- Bramble Knight and Grove Warden are separate supplied bodies; the family rule ("one rigged body per family") applies to the normal grove types (Sapling, Thorn Guard, Spore Archer, Moss Druid), which still need their own family body.
