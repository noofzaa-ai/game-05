"""Bramble Knight monster weapons, the Boss's REAL models (Elder Grove weapon sheet 20261203221224_4d8b0430.fbx, 2026-12-03):
the thorn-vine WHIP (a vine crook with a thorny lash hanging from its head) in the right hand, the kite BARK SHIELD on the left
forearm. Same placement rule as the Orc Warlock's real weapons (docs/art/monster_requests/orc_warlock.md 6c,
tools/items/build_orc_warlock_weapons.py): the whip on the player's level-15 Sword & Shield sword axis and blade plane (RightHand),
the fist round its grip just above the round pommel, overall length about the player's sword x1.05; the shield on LeftForeArm like
the race shields (face toward +x of the bone, the kite point toward the hand) at about the player's shield x1.15.
Input: tools/items/prep_bramble_knight_weapons_fbx.py output in build/grove_weapons (kept out of git): whip_lo / shield_lo in
canonical frames (whip: grip at the origin, shaft +Y, width X; shield: board centre at the origin, top +Y, face +Z) and the base
colour re-baked per weapon (256 px shipped). Writes build/grove_weapons/monster_whip.glb / monster_shield.glb on the player's
102-joint rig (inverse bind matrices copied byte for byte, every vertex 100% on one joint), read by
tools/monsters/build_mummy_family.gd (gear grove_whip / grove_shield). No player items are made (the knight is a mini-boss).
Run: python -I tools/items/build_bramble_knight_weapons.py            (from the repo root, after the prep step)
"""
import os
import sys

import numpy as np

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import build_boss_weapons as B  # noqa: E402
import build_orc_warlock_weapons as W  # noqa: E402

PREP = os.path.join(B.ROOT, "build", "grove_weapons")
PLAYER_SWORD = 0.29   # the player's sword length in the RightHand frame (build_orc_warlock_weapons.py)
PLAYER_SHIELD = 0.28  # the player's shield length along the forearm
MONSTER = {"whip": 1.05, "shield": 1.15}  # the request sheet's rule (the warlock's sword x1.05, shield x1.15)


def load(name):
    js, binary = B.glb.read_glb(os.path.join(PREP, name + ".glb"))
    prim = js["meshes"][0]["primitives"][0]
    at = prim["attributes"]
    pos = B.acc(js, binary, at["POSITION"]).astype(np.float64)
    nrm = B.acc(js, binary, at["NORMAL"]).astype(np.float64)
    uv = B.acc(js, binary, at["TEXCOORD_0"]).astype(np.float64)
    tris = B.acc(js, binary, prim["indices"]).reshape(-1, 3).astype(np.int64)
    return pos, nrm, uv, tris


def place(name, basis, length, offset):
    pos, nrm, uv, tris = load(name)
    scale = length / float(pos[:, 1].max() - pos[:, 1].min())
    return pos @ basis.T * scale + offset, nrm @ basis.T, uv, tris, scale


def main():
    script = "tools/items/build_bramble_knight_weapons.py"
    sb, soff = W.sword_basis()
    hb = W.shield_basis()
    out = B.OUT
    B.OUT = PREP
    try:
        *whip, ws = place("whip_lo", sb, PLAYER_SWORD * MONSTER["whip"], soff)
        *shield, hs = place("shield_lo", hb, PLAYER_SHIELD * MONSTER["shield"], W.SHIELD_CENTRE + np.array([0.004, 0.0, 0.0]))
        B.write("monster_whip", W.SWORD_REF, "Monster | Whip", [(*whip, W.material("whip"), "whip_256.png")], "monster piece", budget=400, script=script)
        B.write("monster_shield", W.SHIELD_REF, "Monster | Shield", [(*shield, W.material("shield"), "shield_256.png")], "monster piece",
                hand="LeftForeArm", budget=700, script=script)
        print("whip scale %.3f (%d tris), shield scale %.3f (%d tris)" % (ws, len(whip[3]), hs, len(shield[3])))
    finally:
        B.OUT = out


if __name__ == "__main__":
    main()
