# Request sheet: Grove Warden (Elder Grove BOSS)

From: character-artist (2026-12-03). For: the model team, through the PO.

## 1. Source and role
- Source: the Boss's FBX `20261203214911_9f8b25fa.fbx` (166 MB, 14 loose parts, 2.31 M triangles, no rig, no animation, one 4096 PBR set; the prompt is `docs/art/elder_grove_prompts.md` section 4). It holds ONE giant ent: a trunk body made of twisted roots with a glowing gold moss heart in the chest, a calm bearded face (moss beard, leaf brows, small antler branches), a canopy crown of five mossy cloud-puffs with six stone lanterns hanging on strings, root arms ending in big knot fists, short root legs with splayed root feet, moss tufts everywhere. T-pose, arms straight out. Nothing unexpected inside: no weapon (the fists are the weapon). Kept out of git: `C:\Users\wanwi\tmp\grove_monsters_src\`.
- Role: the zone BOSS (enemy id `grove_warden`, family `grove`). **Not yet in combat data or any journey** (the Elder Grove journey is "coming soon"). Size: `model_height` 3.6 m (the prompt says ~4 m; the Orc Warlock is 3.2 m and the Mummy High Wizard 3.4 m: 3.6 m keeps it the biggest boss and on screen at phone size; the canopy alone is the top ~30% of the height, so the trunk reads about the warlock's size).

## 2. Clips (all from the player's Greatsword set, `body_greatsword.glb`: the two-handed body, both fists together)
| game clip | suggested move | source clip | what it shows |
|---|---|---|---|
| `idle` | - | `gs_idle` at 0.8x | upright, chin up, the root arms hanging out from the body, wide stance |
| `run` | walk | `gs_run_2` at 0.65x | the pharaoh's REGAL STRIDE slowed: trunk upright, a long stride (thighs x1.3), arm swing damped, a slow 4 deg roll over each heavy step, every step planted |
| `attack_1` | root hammer (light) | `gs_slash` from 0.2 s at 0.8x | both fists raised and hammered down, a keyed trunk lunge |
| `stomp` | quake stomp (skill) | `gs_jump_attack` in place | crouch, leap, slam (the pharaoh's nova) at 1.17 s |
| `sweep` | root sweep (skill) | `gs_high_spin_attack` at 0.8x | the arms swung round in a full turn (hand peak 1.07 s source) |
| `rally` | grove's call (skill/summon/buff) | `gs_power_up` | the roar / power flex (hand peak 0.33 s) |
| `hit` | - | `gs_impact_2` at 1.2x | recoil |
| `death` | - | `gs_death_2` | knees buckle, topples face down |
Library: `art/animations/monster_clips_grove_warden.glb/.json` (248 KB, 8 clips), built by `tools/monsters/build_clip_library.gd -- grove_warden --tol=1.0`. Run `foot_speed` 0.767 (the value for combat.json `run_clip_speed`; check the 0.6-1.4x clamp at its MOVESPD when it is wired).
The move names are suggestions for the combat-designer; which skills the Warden really has is still open.

## 3. Rig
- The shared 102-joint studio05 rig (no donor joint removed or merged) + the shared monster rig's 4 `bandage_*` joints (unweighted) = 106 joints.
- Landmark rig `tools/monsters/rig_grove_fbx.py warden`: smooth distance weights on the trunk (hips to head), the face/beard (chest to head), each root arm (chest + arm chain), the shoulder moss ring and each root leg; rigid: the whole canopy crown + lanterns on the head, the knot fists on the hands. Max 4 influences, normalised.

## 4. Art rules (same as the Orc Warlock)
- At most 5,000 triangles for the whole model; one flat painted albedo <= 1024 px lossy (no PBR, normal, roughness or metallic maps, no baked ink: the game draws the outline); closed meshes.
- Model (without textures) and each texture <= 450 KB; imported with no tangents, LODs or shadow meshes, the jpg lossy (compress/mode=1, detect_3d off).
- Naming `Monster_GroveWarden_<Part>`, +Z forward, feet at the origin, T/A-pose.

## 5. Delivered (2026-12-03)
| file | triangles | size |
|---|---|---|
| `art/monsters/grove_warden/grove_warden.glb` | 3,534 (body only) | 413 KB without the texture |
| embedded albedo | 1024 jpg | 234 KB |
| `art/animations/monster_clips_grove_warden.glb` | - | 248 KB |
Rebuild (Blender 5.2, absolute paths: a relative out dir makes Blender write the albedo under C:\build):
`squeeze_fbx.py <fbx> <repo>/build/grove_warden 3500 render` -> `rig_grove_fbx.py warden build/grove_warden/squeezed.glb build/grove_warden/rigged.glb [markers.png]` -> `build_clip_library.gd -- grove_warden --tol=1.0` -> `build_mummy_family.gd -- grove_warden` -> `--import` (then the model .import must keep no tangents/LODs/shadow meshes and the jpg lossy).

## 6. Acceptance (checked)
- `tests/test_monster_rig.gd` FAMILY entry: 102 donor joints + 4 bandage joints, clips and marks, run loops in place, budgets, weights normalised, sheet model_height 3.6, lossy import.
- Windowed shots `tools/monsters/grove_shots.gd <out> --strips` (beside the Bramble Knight and the player's hero): `build/grove_monsters/ingame_*.png`, `strip_grove_warden_*.png`.
- Not yet: the wiring probe and the boss-class checks (boss_types, CTRL_RES, ai.skills, run clamp at MOVESPD): they need the combat.json entry.

## 7. Known weaknesses
- The canopy is rigid on the head: on the spin and the leap it swings as one block, and from the steep top camera it hides most of the body (the face and heart read only from the front).
- The decimated trunk is faceted; the beard and the heart lose detail at 3.5k triangles.
- The root arms are long T-pose arms on a greatsword body: on `attack_1`/`stomp` the fists pass close to the canopy lanterns (no clipping seen in the strips, but it is tight).
- Clip choice is a first pass by the character artist; the animator may want a heavier, slower hammer (a keyed layer like the warlock's).
