# Sky Island landmarks: raw Tripo in, game-ready out

One command rebuilds every hub landmark from the raw Tripo downloads:

```
python tools/maps/hub_sky/rebuild_hub_landmarks.py --tripo C:\Users\wanwi\Downloads\zorx-sky-island [--capture]
```

The current set (ink v2, 2026-12-15) is the Boss's hand-painted Tripo models, baked without the paint-over. The
notice board is missing from that set, so it comes from the old downloads with its round-2 paint:

```
python tools/maps/hub_sky/rebuild_hub_landmarks.py --tripo C:\Users\wanwi\Downloads\zorx-sky-island-ink-v2 ^
  --fallback C:\Users\wanwi\Downloads\zorx-sky-island --paint 0 --fallback-paint 1 --limits Townhouse:6500 --capture
```

Options:

- `--fallback DIR`: a second Tripo folder for any landmark missing from `--tripo`.
- `--paint S` / `--fallback-paint S`: paint-over strength per source set. 0 means the Tripo paint exactly as baked.
  The paint-over now runs per landmark tile, before the atlas is packed.
- `--limits Name:tris`: a triangle budget override. The faceted ink v2 townhouse stalls edge collapse at about
  5.7k with streaky bakes, so it gets 6500.
- `bake_hub_landmarks.py` also takes `--only=Name,...`, `--cage=`, `--ray=` and `--limits=` for test bakes into a
  scratch folder.
- `EXTRA_YAW` in `bake_hub_landmarks.py` turns one source model after placement. The ink v2 townhouse has its door
  on the side Tripo calls "back", so it is turned 180 degrees.

Run it from the repo root with a Python that has `numpy` and `opencv-python`. It also needs Blender 5.x and the
Godot 4.7 console build. If they are not in the default places, set `BLENDER` and `GODOT`.

## What it does

1. **Bake** (`bake_hub_landmarks.py`, Blender). For each landmark it welds the Tripo mesh and decimates it as one
   closed surface to its triangle budget. It gives the mesh fresh UVs, bakes the original Tripo paint onto it as
   emission (no lighting), packs the bakes into the `HubPaint0-6` atlases (plus `CardHallWalls`), and writes the
   coarse shadow copies.
2. **Paint-over** (`paint_over.py`). This step is hooked into the bake and runs on every atlas. It lifts baked shadow,
   flattens the paint into regions and pulls each region's colour toward the hub palette. It keeps the original
   lightness and puts back the roof-tile, plank and stone-course detail. It adds a little colour, while a soft knee
   tames hot spots. Pass `--no-paint` to skip it.
3. **Ink hulls** (`build_hub_ink_hulls.py`, Blender). This builds the closed copies the brush ink outline is drawn from.
4. **Import**. The three GLBs and the baked atlases are copied to `art/maps/hub_sky/`. The atlases are written by the
   driver because Godot re-extracts embedded images only some of the time. Their `.import` files are kept, so uids
   and VRAM compression stay the same. Then `godot --headless --import` runs. Blender exits 0 even when its script
   fails, so the driver also checks every Blender log for a traceback.
   The project sets `rendering/textures/vram_compression/compress_with_gpu=false` (2026-12-16). With the default
   (true), an editor or windowed import compresses S3TC on the GPU ("Betsy") and a headless import on the CPU, so
   the same atlas gave different texels depending on who imported last (roof_close ink gate 0.3% vs 4.9% light
   hull pixels). Keep it off. Every atlas `.import` uses `detect_3d/compress_to=0` (the editor rewrites 1 to 0).
5. **Checks**:
   - Each installed atlas must equal the atlas the bake wrote.
   - `mood_audit.gd` writes `STAGING/mood_audit.md`. It checks saturation and brightness per asset class against
     the concept. It reads the source atlas files, not the VRAM-compressed import, so the numbers are the same
     on every machine and import.
   - With `--capture`, the review cameras are rendered with ink masks to `art_source/hub_sky/<staging>/views/`.
     Run `tools/maps/hub_sky/ink_check.gd -- --dir=...` on that folder.

The work folder is `art_source/hub_sky/rebuild/` by default (`--staging`). It holds the logs, the raw and painted
atlas PNGs and the staged GLBs. `--skip-bake` reuses the staged GLBs.

## Adding or replacing a building

- Put the Tripo download at `<tripo>/NN_name/name_tripo.glb`.
- Add a row to `LIBRARY` in `bake_hub_landmarks.py`: name, folder, stem, height in metres, triangle budget and
  atlas group.
- Add the name to `TARGETS` in `build_hub_ink_hulls.py` (hull triangles, about 40% of the budget).
- Place the building in `client/hub_sky/hub_landmarks.gd` (`SITE_MODELS`) or in the map data.
- Run the command, then `tests/test_hub_sky.gd`. The test fails on any new palette drift. If the drift is accepted,
  record it in `KNOWN_DRIFT` in `mood_audit.gd`.

## Budgets

These are the budgets the tests and `docs/tech/performance_budget.md` check:

- Landmark atlases: 1024 px colour.
- Whole island: at most 120k drawn triangles, ink hulls included.
- Shadow copies: at most 18k triangles.
