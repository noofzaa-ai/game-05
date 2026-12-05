# Elder Grove kit v2 (2026-12-03)

Source `art_source/props/elder_grove/elder_grove_props.fbx` (Boss, generated from `docs/art/elder_grove_prompts.md` section 1; gitignored, unchanged; 133,980,268 bytes, sha256 in `manifest.json`): one sheet of 18 meshes (every origin at the sheet origin, sheet < 1 m), 1.75 M triangles, one material with 4 x 4096 maps (colour, normal, roughness, metallic).

Builder `tools/blender/build_elder_grove_kit.py` (Blender 5.2), then `tools/maps/build_elder_grove.gd` (Godot):

- 11 bottom-centred named pieces, +Z front, fitted to game size (1.35 m character, 2 m wall module, 3 m gate opening): standing_stone, fallen_log, stump, corner_tree, cliff_edge, root_wall, vine_gate, stone_lantern, moss_shrine (dais + rune stone joined), glowcap_a / glowcap_b (caps, stems and bases joined). part_8 (a near-duplicate lantern) is not shipped.
- Geometry: meshoptimizer `simplifyWithAttributes` (normal 0.1 / uv 0.25 weights, as `tools/art/optimize_goblin_scenery.py`), UV seams kept, per-piece caps picked from game-camera captures, source vs derivative side by side (`build/elder_kit/contact.png`). 1,646,295 -> 27,300 triangles over the 11 pieces.
- Textures: one shared set, colour 1024 / normal 512 / MR 512 (R 255, G roughness, B metallic 0), VRAM compressed + mipmaps (`tools/art/optimize_npc_textures.py art/props/elder_grove`).
- Mood (assets_spec.md section 1): in the derivative only. The whole atlas gets the `recolour_atlas_from_palette.py` method toward the grove builder's palette. The corner tree's cream / pink canopy becomes grove greens, the glow caps' cream becomes pale sage, and there is no metal. The gl_compatibility renderer shows texels at their stored value and the builder's linear vertex colours at lin(palette), so the targets are set to the displayed greens.
- Runtime: `meshes/<piece>.res` (one shared mesh + material per piece) referenced by the three `art/maps/elder_grove/*.tscn` under `KitPieces` (the Goblin Base pattern, not re-embedded). These are MeshInstance3D nodes, not MultiMesh, because `client/arena_props.gd hide_scene` hides an arena board's MultiMeshes.

Rebuild:

```sh
blender -b --factory-startup -P tools/blender/build_elder_grove_kit.py [-- --preview build/elder_kit/v2]
godot --headless --path . --import
python3 tools/art/optimize_npc_textures.py art/props/elder_grove
godot --headless --path . --import
godot --headless --path . --script res://tools/maps/build_elder_grove.gd
```

## Kit v3 (2026-12-05): ferns, root ring, elder tree

Sources (3d-model-creater bot, gitignored in `art_source/props/elder_grove/`, sha256 / bytes in `manifest.json` "flora"): `fern_small/medium/large.fbx`, `root_ring.fbx`, `elder_tree.fbx` (18 meshes joined), concept PNGs beside them. Same builder, `build_flora()` (`-- --flora-only` rebuilds only these):

| piece | source tris | game tris | size w x h x d (m) | notes |
| --- | ---: | ---: | --- | --- |
| fern_small | 224,432 | 293 | 0.54 x 0.39 x 0.59 | permissive collapse (UV islands), flora set |
| fern_medium | 257,022 | 493 | 0.98 x 0.68 x 0.94 | |
| fern_large | 295,246 | 799 | 1.74 x 1.07 x 1.66 | side / back margins only |
| root_ring | 120,804 | 2,497 | 3.60 x 0.06 x 3.59 | flattened floor inlay, normals up (relief in the normal map) |
| elder_tree | 2,089,966 | 32,998 | 7.94 x 6.34 x 6.82 | seams locked (permissive 10k / 20k streaked the UVs); maps scale it 7.2 m x layout scale, depth x0.55 |

- Two more shared sets, each colour 1024 / normal 512 / MR 512, graded to the grove palette like the kit: `elder_flora_*` (four quadrants: the ferns and the ring) and `elder_tree_*` (the tree alone). Flora material is two-sided.
- Glow caps 4,000 -> 1,700 tris each (unchanged at the game camera; pays for the tree).
- `ground_tile.fbx` is NOT shipped: a 0.14 x 0.25 bevelled slab with six baked mushroom discs and an outlined rim; cropped square it repeats those discs on a visible grid (`build/elder_kit/v3/ground_tile_repeat.png`) and its edges do not tile. The floor stays the seamless painted dirt / grass with vertex-colour moss patches.
- In the maps: the elder tree replaces the procedural one (Heart centre-north, Gate north-west, Shrine north-east, pushed back until nothing is over the board), the root ring is the Heart's centrepiece, kit ferns replace the verdant fern (merged into one `<map>_ferns.res` surface per map, small / medium on the open front).

Still procedural in the builder: cliff corner, wall end cap, flagstones, stepping stones, bush, hanging vines, sun dapple, canopy backdrop. cliff_edge and root_wall are converted but not placed yet.
