"""Moss Druid monster staff, the Boss's REAL seed staff (Elder Grove weapon sheet 20261203221224_4d8b0430.fbx, 2026-12-03), put on
the player's 102-joint rig in the pose of the player's own level-15 staff (art/weapons/race_human/magic_lv15.glb, RightHand): the
staff's shaft on the player staff's axis (head toward the player's staff head), the fist on the player's grip point, length the
player's staff x LENGTH. Same writer as the Bramble Knight's real weapons (tools/items/build_bramble_knight_weapons.py): inverse bind
matrices copied byte for byte, every vertex 100% on RightHand.
Input: tools/items/prep_moss_druid_staff_fbx.py output in build/grove_weapons (kept out of git).
Writes build/grove_weapons/monster_staff.glb, read by tools/monsters/build_mummy_family.gd (gear grove_staff).
Run: python -I tools/items/build_moss_druid_staff.py            (from the repo root, after the prep step)
"""
import os
import sys

import numpy as np

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import build_boss_weapons as B  # noqa: E402
import build_orc_warlock_weapons as W  # noqa: E402

PREP = os.path.join(B.ROOT, "build", "grove_weapons")
LENGTH = 1.35  # x the player's staff (0.381 rig units): a druid's staff reaches over its head (checked in the windowed shots)


def load(name):
    js, binary = B.glb.read_glb(os.path.join(PREP, name + ".glb"))
    prim = js["meshes"][0]["primitives"][0]
    at = prim["attributes"]
    pos = B.acc(js, binary, at["POSITION"]).astype(np.float64)
    nrm = B.acc(js, binary, at["NORMAL"]).astype(np.float64)
    uv = B.acc(js, binary, at["TEXCOORD_0"]).astype(np.float64)
    tris = B.acc(js, binary, prim["indices"]).reshape(-1, 3).astype(np.int64)
    return pos, nrm, uv, tris


def main():
    _, _, player = B.player_frame(B.MAGIC)
    axis, p_len, _ = B.frame(player, wide_head=True)
    centre = player.mean(0)
    grip = centre + axis * float((np.zeros(3) - centre) @ axis)
    w, _ = B.blade_plane(player, axis)
    basis = np.stack([w, axis, np.cross(w, axis)], 1)
    pos, nrm, uv, tris = load("staff_lo")
    scale = p_len * LENGTH / float(pos[:, 1].max() - pos[:, 1].min())
    pos = pos @ basis.T * scale + grip
    nrm = nrm @ basis.T
    out = B.OUT
    B.OUT = PREP
    try:
        B.write("monster_staff", B.MAGIC, "Monster | Staff", [(pos, nrm, uv, tris, W.material("staff"), "staff_256.png")], "monster piece",
                budget=400, script="tools/items/build_moss_druid_staff.py")
        print("staff scale %.3f (%d tris)" % (scale, len(tris)))
    finally:
        B.OUT = out


if __name__ == "__main__":
    main()
