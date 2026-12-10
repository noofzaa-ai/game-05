"""New weapon families for the build system (2026-12-09): the 3D bot's hy3d models (made from our concept images,
art_source/weapons_concepts/<name>/<name>_front.png) brought in as TIER-1 "Teal" weapons (the human art set's look:
steel grey, warm wood / leather, a teal wrap), like the existing tier-1 race weapons in art/weapons/race_human/.

  dagger  -> art/weapons/race_human/dagger.glb (+ icon-dagger.png)   held like the Sword & Shield sword (RightHand)
  hammer  -> art/weapons/race_human/hammer.glb (+ icon-hammer.png)   held like the Greatsword (RightHand, two hands)
  spear   -> art/weapons/race_human/spear.glb  (+ icon-spear.png)    held like the Greatsword; built when
             art_source/weapons_3d/spear/spear.glb exists (skipped with a note until then)

Steps per weapon (python -I tools/items/build_new_weapon_families.py [names...], from the repo root):
1. Blender headless (tools/items/prep_new_weapon_families.py): join the source parts, decimate to BUDGET triangles
   (the tier-1 race weapons are 1,600-3,500), keep the source UV -> build/new_weapons/prep/<name>.glb.
2. Textures (assets_spec.md table, the same set the race weapons ship: colour + normal + metallic/roughness on one
   "Original PBR" material): the source 4096 maps resized to colour 1024 JPEG / normal 512 PNG / MR 512 PNG in
   art/weapons/race_shared/<name>_weapons_{0,1,2}.*, with the mood rule (assets_spec 2026-10-29) applied to the colour:
   saturation x0.9 and a slight warm-grey pull so the hy3d paint sits with the Teal sword (no bright teal, no glossy steel).
3. Placement on the player's rig (the same way tools/items/build_boss_weapons.py write() places a boss weapon): the
   reference weapon's RightHand joint frame (art/weapons/race_human/<REF>.glb, 102-joint Studio rig, inverse bind
   matrices copied byte for byte, every vertex 100% on RightHand). The weapon's long axis goes on the reference blade
   axis, its width (the dagger blade / the hammer head's striking axis) in the reference blade plane (the swing plane),
   its handle centre line on the reference handle line, and its fist point (WEAPONS grip, source units from the butt) where
   the reference fist is: dagger = the middle of the wrapped handle (the guard then sits where the sword's guard is),
   hammer = just above the butt cap (the greatsword's fist). Length = WEAPONS length in game metres (the 1.35 m body).
4. Writes the GLB, prints triangles / bytes / length / grip, asserts rig and weights.
Icons: tools/shots/new_weapon_shots.gd (windowed Godot) renders iconraw-<name>.png, then
   python -I tools/items/build_new_weapon_families.py --icons   lays them out like the race weapon icons
   (tools/shots/race_outfit_sheet.py _icon: diagonal, dark rim + light halo, 96 x 96).
"""
import io
import os
import subprocess
import sys

import numpy as np
from PIL import Image, ImageEnhance

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import build_boss_weapons as B  # noqa: E402

ROOT = B.ROOT
SRC = os.path.join(ROOT, "art_source", "weapons_3d")
PREP = os.path.join(ROOT, "build", "new_weapons", "prep")
SHOTS = os.path.join(ROOT, "build", "new_weapons", "shots")
OUT = os.path.join(ROOT, "art", "weapons", "race_human")
SHARED = os.path.join(ROOT, "art", "weapons", "race_shared")
BLENDER = os.environ.get("BLENDER", r"C:\Program Files\Blender Foundation\Blender 5.2\blender.exe")
# hand-frame units per game metre: the 1.35 m body is 0.467 mesh units tall and the inverse bind matrices scale x2
UNITS_PER_M = 2.0 * (0.4728 - 0.0060) / 1.35
WEAPONS = {
    # name: reference player weapon (its RightHand frame), triangle budget, length in game metres, the fist point along
    # the source long axis (source units from the butt; it lands where the reference weapon's fist is)
    # Boss 2026-12-10 (the held hammer looked far too big, both families share weapon_scale 1.6 of their clip set): the
    # hammer was 1.30 m with a 0.48 x 0.18 m head and a 0.10 m shaft next to the 1.22 m greatsword (0.13 m blade, 0.33 m
    # guard, 0.06 m grip). Now 1.15 m, the head narrowed to 0.26 m wide (under the greatsword guard's 0.33 m) and the shaft / butt to near the
    # greatsword grip ("slim": source y from which the head starts, head x/z factor, shaft x/z factor; scaled across the
    # long axis only, so the grip point and the swing plane stay). The dagger 0.35 -> 0.27 m (0.66x the 0.41 m sword).
    "dagger": {"ref": "art/weapons/race_human/sword_shield.glb", "budget": 1500, "length": 0.27, "grip": 0.33},
    "hammer": {"ref": "art/weapons/race_human/greatsword.glb", "budget": 2500, "length": 1.15, "grip": 0.25,
               "slim": {"head_from": 0.95, "head": (0.60, 0.68), "shaft": (0.75, 0.75)}},
    # Spear (Boss 2026-12-10): the hy3d run failed on the long thin shape, so the source is Blender-built from the concept
    # images (tools/blender/build_spear.py -> art_source/weapons_3d/spear[_lv15]/, ~1,000 triangles, under the budget: no
    # decimation). 1.38 m x the greatsword clip set's weapon_scale 1.6 = ~2.2 m in the hands (greatsword 1.22 -> 1.96 m,
    # hammer 1.15 -> 1.84 m). Fist on the bare shaft a quarter up from the butt (source 0.24 of 0.979), so the butt trails
    # ~0.33 m behind the hand like the greatsword's pommel and the blade reaches far ahead. smooth 0.45 rad keeps the blade
    # ridge crease (the 16-sided shaft stays round).
    "spear": {"ref": "art/weapons/race_human/greatsword.glb", "budget": 2500, "length": 1.38, "grip": 0.24, "smooth": 0.45},
    "spear_lv15": {"ref": "art/weapons/race_human/greatsword.glb", "budget": 2500, "length": 1.38, "grip": 0.24, "smooth": 0.45},
}
COLOUR_PX, DATA_PX = 1024, 512


def prep(name):
    src = os.path.join(SRC, name, name + ".glb")
    out = os.path.join(PREP, name + ".glb")
    os.makedirs(PREP, exist_ok=True)
    subprocess.run([BLENDER, "--background", "--factory-startup", "--python", os.path.join(ROOT, "tools", "items", "prep_new_weapon_families.py"),
                    "--", src, out, str(WEAPONS[name]["budget"]), str(WEAPONS[name].get("smooth", 0.6))], check=True, stdout=subprocess.DEVNULL)
    return out


def load(path):
    js, binary = B.glb.read_glb(path)
    prim = js["meshes"][0]["primitives"][0]
    at = prim["attributes"]
    pos = B.acc(js, binary, at["POSITION"]).astype(np.float64)
    nrm = B.acc(js, binary, at["NORMAL"]).astype(np.float64)
    uv = B.acc(js, binary, at["TEXCOORD_0"]).astype(np.float64)
    tris = B.acc(js, binary, prim["indices"]).reshape(-1, 3).astype(np.int64)
    return pos, nrm, uv, tris


def source_images(name):
    """The source's three maps by role (normal, base colour, metallic-roughness) as PIL images."""
    js, binary = B.glb.read_glb(os.path.join(SRC, name, name + ".glb"))
    mat = js["materials"][0]
    roles = {"normal": mat["normalTexture"]["index"], "colour": mat["pbrMetallicRoughness"]["baseColorTexture"]["index"],
             "mr": mat["pbrMetallicRoughness"]["metallicRoughnessTexture"]["index"]}
    out = {}
    for role, tex in roles.items():
        image = js["images"][js["textures"][tex]["source"]]
        out[role] = Image.open(io.BytesIO(_view(js, binary, image["bufferView"])))
    return out


def _view(js, binary, index):
    view = js["bufferViews"][index]
    start = view.get("byteOffset", 0)
    return binary[start:start + view["byteLength"]]


def mood(img):
    """assets_spec mood rule: muted low-poly fantasy. Saturation x0.9 and a 6% pull toward warm grey (the Teal sword's steel)."""
    rgb = ImageEnhance.Color(img.convert("RGB")).enhance(0.9)
    arr = np.asarray(rgb, dtype=np.float64)
    grey = arr.mean(-1, keepdims=True) * np.array([1.02, 1.0, 0.96])
    return Image.fromarray((arr * 0.94 + grey * 0.06).clip(0, 255).astype(np.uint8))


def textures(name):
    maps = source_images(name)
    # JPEG for all three like the Sword & Shield set (ss_weapons_0/1/2.jpg); Godot import: lossy, size_limit as the table
    files = ["%s_weapons_0.jpg" % name, "%s_weapons_1.jpg" % name, "%s_weapons_2.jpg" % name]  # normal, colour, MR
    maps["normal"].convert("RGB").resize((DATA_PX, DATA_PX), Image.LANCZOS).save(os.path.join(SHARED, files[0]), quality=92, optimize=True)
    mood(maps["colour"]).resize((COLOUR_PX, COLOUR_PX), Image.LANCZOS).save(os.path.join(SHARED, files[1]), quality=86, optimize=True)
    maps["mr"].convert("RGB").resize((DATA_PX, DATA_PX), Image.LANCZOS).save(os.path.join(SHARED, files[2]), quality=92, optimize=True)
    return ["../race_shared/" + f for f in files]


def reference_frame(ref):
    """The reference weapon in its RightHand frame: columns (width = the swing plane, blade axis, depth), handle offset."""
    _, _, player = B.player_frame(ref)
    axis, _, _ = B.frame(player)
    width, offset = B.blade_plane(player, axis)
    return np.stack([width, axis, np.cross(width, axis)], 1), offset


def build(name):
    cfg = WEAPONS[name]
    if not os.path.exists(os.path.join(SRC, name, name + ".glb")):
        print("%s: no source yet (art_source/weapons_3d/%s/%s.glb), skipped" % (name, name, name))
        return None
    if cfg["grip"] is None:
        raise SystemExit("%s: set WEAPONS['%s']['grip'] (the hand point along the long axis) after looking at the model" % (name, name))
    pos, nrm, uv, tris = load(prep(name))
    basis, offset = reference_frame(cfg["ref"])
    length_src = float(pos[:, 1].max() - pos[:, 1].min())
    scale = cfg["length"] * UNITS_PER_M / length_src
    # canonical frame: the long axis is +Y from the butt (hy3d), width X, depth Z; the grip point -> the reference point
    centre = np.array([0.0, cfg["grip"], 0.0])
    near = pos[np.abs(pos[:, 1] - cfg["grip"]) < 0.03]
    centre[[0, 2]] = (near[:, [0, 2]].min(0) + near[:, [0, 2]].max(0)) * 0.5  # the handle's centre line at the grip
    if "slim" in cfg:
        pos, nrm = slim(pos, nrm, centre, cfg["slim"])
    placed = (pos - centre) @ basis.T * scale + offset
    normals = nrm @ basis.T
    uris = textures(name)
    material = {"name": "%s | Original PBR" % name.capitalize(), "doubleSided": True,
                "normalTexture": {"index": 0},
                "pbrMetallicRoughness": {"baseColorTexture": {"index": 1}, "metallicRoughnessTexture": {"index": 2}}}
    out = B.OUT
    B.OUT = OUT
    try:
        n = write(name, cfg["ref"], "Weapon_Human_%s | Sword" % name.capitalize(), placed, normals, uv, tris, material, uris, cfg["budget"])
    finally:
        B.OUT = out
    print("  %s: scale %.4f, fist at source y %.2f, game length %.2f m" % (name, scale, cfg["grip"], cfg["length"]))
    return n


def slim(pos, nrm, centre, cfg):
    """Scales the piece across its long axis (X width / Z depth, the long axis Y untouched): the head (y >= head_from)
    around its own centre line, the shaft and butt around the handle's centre line. Normals by the inverse scale."""
    pos = pos.copy()
    nrm = nrm.copy()
    head = pos[:, 1] >= cfg["head_from"]
    head_mid = (pos[head][:, [0, 2]].min(0) + pos[head][:, [0, 2]].max(0)) * 0.5
    for mask, mid, (kx, kz) in ((head, head_mid, cfg["head"]), (~head, centre[[0, 2]], cfg["shaft"])):
        pos[mask, 0] = mid[0] + (pos[mask, 0] - mid[0]) * kx
        pos[mask, 2] = mid[1] + (pos[mask, 2] - mid[1]) * kz
        nrm[mask, 0] /= kx
        nrm[mask, 2] /= kz
    nrm /= np.maximum(np.linalg.norm(nrm, axis=1, keepdims=True), 1e-9)
    return pos, nrm


def write(wid, ref, label, pos, nrm, uv, tris, material, uris, budget):
    """B.write() with a three-texture material (normal, colour, MR: the race weapons' layout)."""
    # B.write handles one baseColor image per surface; write it, then patch the material to the full PBR set.
    B.write(wid, ref, label, [(pos, nrm, uv, tris, {"name": material["name"], "pbrMetallicRoughness": {}}, uris[1])],
            "hy3d %s (art_source/weapons_3d/%s), decimated, source UV + maps resized" % (wid, wid), budget=budget,
            script="tools/items/build_new_weapon_families.py")
    path = os.path.join(OUT, wid + ".glb")
    js, binary = B.glb.read_glb(path)
    js["images"] = [{"name": os.path.splitext(os.path.basename(u))[0], "uri": u, "mimeType": "image/png" if u.endswith(".png") else "image/jpeg"} for u in uris]
    js["textures"] = [{"sampler": 0, "source": i} for i in range(3)]
    js["materials"] = [material]
    B.glb.write_glb(path, js, binary)
    return len(tris)


def icons():
    sys.path.insert(0, os.path.join(ROOT, "tools", "shots"))
    import race_outfit_sheet as S  # noqa: E402
    for name in WEAPONS:
        raw = os.path.join(SHOTS, "iconraw-%s.png" % name)
        if not os.path.exists(raw):
            continue
        icon = S._icon(raw, True)
        # the race weapon icons put the striking end top right: the hammer's head and the spear's leaf blade (wider than its
        # thin shaft) are their heavier ends, a dagger's tip its lighter end (the handle side is heavier)
        a = np.asarray(icon.getchannel("A"), dtype=np.float64)
        h, w = a.shape
        yy, xx = np.mgrid[0:h, 0:w]
        top_right_heavier = (a * ((xx - yy) > 0)).sum() > (a * ((xx - yy) < 0)).sum()
        if top_right_heavier != (name in ("hammer", "spear", "spear_lv15")):
            icon = icon.rotate(180)
        icon.save(os.path.join(OUT, "icon-%s.png" % name), optimize=True)
        print("icon-%s.png %d bytes" % (name, os.path.getsize(os.path.join(OUT, "icon-%s.png" % name))))


def main():
    args = sys.argv[1:]
    if args == ["--icons"]:
        icons()
        return
    for name in args or list(WEAPONS):
        build(name)


if __name__ == "__main__":
    main()
