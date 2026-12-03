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

Not in the kit (still procedural in the builder): elder tree, ground tile / edge, cliff corner, wall end cap, root inlay / ring, flagstones, stepping stones, ferns, bush, hanging vines, sun dapple, canopy backdrop. cliff_edge and root_wall are converted but not placed yet.
