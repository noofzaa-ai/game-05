"""Summoner v3 outfits (Boss 2026-12-14, concept sheet summoner_outfits_4.png), on the Studio card-hero rig.

Each outfit = two files in art/characters/studio05/split/summoner/:
  outfit_<id>_studio.glb  recut + recoloured Studio gear pieces (mesh/skin bytes unchanged; only triangles dropped where
                          a piece is shortened, and the base-colour atlas recoloured)
  outfit_<id>_new.glb     new pieces modelled here, skinned by weight transfer from the donor Base_Body
Run: py -3.11 -I tools/characters/summoner_v3/build_outfits.py [id ...]
"""
import math
import os
import sys

import numpy as np

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import glb_rig  # noqa: E402
import outfit_kit as ok  # noqa: E402
from outfit_kit import smooth  # noqa: E402

OUT = glb_rig.OUT
PREVIEW = os.path.join(glb_rig.ROOT, "art_source", "summoner", "v3", "_frames")

SPINE = ["Hips", "Spine", "Spine1", "Spine2", "Neck", "LeftShoulder", "RightShoulder"]
UPPER = ["Spine1", "Spine2", "Neck", "LeftShoulder", "RightShoulder"]


def green(rgb, h, s, v, deg):
    return smooth(s, 0.06, 0.16) * smooth(deg, 55, 70) * (1 - smooth(deg, 185, 200))


def purple(rgb, h, s, v, deg):
    return smooth(s, 0.06, 0.16) * smooth(deg, 215, 235) * (1 - smooth(deg, 352, 360))


def dark_cloth(rgb, h, s, v, deg):
    """Low-saturation dark cloth (the trousers' near-black)."""
    return (1 - smooth(s, 0.30, 0.45)) * (1 - smooth(v, 0.42, 0.6))


def any_cloth(*fns):
    def f(rgb, h, s, v, deg):
        out = np.zeros_like(v)
        for fn in fns:
            out = np.maximum(out, fn(rgb, h, s, v, deg))
        return out
    return f


def new_file(path, pieces):
    return glb_rig.write_pieces(path, pieces)


# ------------------------------------------------------------------------------------------ shared new pieces

def body_shell(body, name, material, y_lo, y_hi, offset, bones=None, x_side=None):
    def sel(c, doms):
        if not (y_lo <= c[1] <= y_hi):
            return False
        if bones is not None and not any(d.replace("mixamorig:", "") in bones for d in doms):
            return False
        if x_side is not None and np.sign(c[0]) != x_side:
            return False
        return True
    pos, idx, J, W = body.shell(sel, offset)
    return (material, pos, idx, J, W)


def cape(body, top_y, bottom_y, top_w, bottom_w, back_z, colour, name="cape", hem=0.0, folds=4, fold_depth=0.004,
         wrap=0.026, collar=0.0, rows=7, cols=18):
    """A short cape over the shoulders: the top edge follows the shoulder line and wraps a little onto the front
    (`wrap` metres forward at the ends), soft vertical folds, a curved hem; skinned by transfer from the spine and
    shoulders (not the arms). back_z = (z at the top, z at the hem) behind the spine."""
    def at(u, v):
        s = 2 * u - 1
        w = top_w + (bottom_w - top_w) * v
        x = s * w
        # top edge over the shoulders (higher at the neck), hem lower at the back centre
        y = top_y - 0.010 * s * s * (1 - v) - (top_y - bottom_y) * v - hem * (1 - s * s) * v
        z_back = back_z[0] + (back_z[1] - back_z[0]) * v
        fold = fold_depth * math.sin(s * math.pi * folds) * v
        front = wrap * (abs(s) ** 3) * (1 - v * 0.6)
        z = z_back - 0.008 * (1 - s * s) + front + fold
        return np.array([x, y, z])
    pos, idx = ok.grid(rows, cols, at)
    pos, idx = ok.thicken(pos, idx, 0.0016)
    J, W = body.transfer(pos, bones=SPINE)
    return (ok.mat("Summoner " + name, colour), pos, idx, J, W)


def ring_band(body, centre_y, radius, x, colour, name, bone, height=0.008, z=0.0, sides=10, flare=0.0):
    """A short open cylinder (a hem cuff) around a limb at height centre_y, rigid on `bone`... skinned by transfer."""
    pts, idx = [], []
    for r, y in ((radius, centre_y + height / 2), (radius + flare, centre_y - height / 2)):
        for s in range(sides):
            a = 2 * math.pi * s / sides
            pts.append([x + math.sin(a) * r, y, z + math.cos(a) * r * 0.95])
    for s in range(sides):
        a, b = s, (s + 1) % sides
        idx += [[a, b, b + sides], [a, b + sides, a + sides]]
    pos, idx = ok.thicken(np.array(pts, float), np.array(idx), 0.0012)
    J, W = body.transfer(pos, bones=[bone])
    return (ok.mat("Summoner " + name, colour), pos, idx, J, W)


def strap(body, path, width, colour, name, bones=SPINE):
    pos, idx = ok.tube(np.array(path), width, sides=4)
    J, W = body.transfer(pos, bones=bones)
    return (ok.mat("Summoner " + name, colour), pos, idx, J, W)


def satchel(body, centre, size, colour, flap_colour, card_colour, bone="Hips"):
    cx, cy, cz = centre
    sx, sy, sz = size
    parts = []
    pos, idx = ok.box(centre, size)
    J, W = body.rigid(len(pos), bone)
    parts.append((ok.mat("Summoner satchel leather", colour), pos, idx, J, W))
    # flap over the top front
    fp, fi = ok.box((cx, cy + sy * 0.22, cz + sz * 0.52), (sx * 1.04, sy * 0.62, sz * 0.12))
    J, W = body.rigid(len(fp), bone)
    parts.append((ok.mat("Summoner satchel flap", flap_colour), fp, fi, J, W))
    # buckle
    bp, bi = ok.box((cx, cy - sy * 0.02, cz + sz * 0.6), (sx * 0.18, sy * 0.16, sz * 0.08))
    J, W = body.rigid(len(bp), bone)
    parts.append((ok.mat("Summoner brass", "#c8a24a"), bp, bi, J, W))
    # cards peeking out of the top
    cards = []
    for k, (dx, tilt) in enumerate(((-0.25, -0.12), (0.0, 0.05), (0.22, 0.15))):
        ax = np.array([[math.cos(tilt), math.sin(tilt), 0.0], [-math.sin(tilt), math.cos(tilt), 0.0], [0.0, 0.0, 1.0]])
        cp, ci = ok.box((cx + dx * sx, cy + sy * 0.55, cz - sz * 0.05 + k * 0.0012), (sx * 0.30, sy * 0.45, 0.0008), ax)
        cards.append((cp, ci))
    P = np.vstack([c[0] for c in cards])
    I = np.vstack([c[1] + 8 * k for k, c in enumerate(cards)])
    J, W = body.rigid(len(P), bone)
    parts.append((ok.mat("Summoner cards", card_colour), P, I, J, W))
    return parts


def badge(body, centre, size, colour, rim_colour, name="crest", bone=None):
    """A small shield-shaped crest plate (flat, slightly proud of the chest)."""
    cx, cy, cz = centre
    w, h = size
    outline = [(-0.5, 0.5), (0.5, 0.5), (0.5, -0.05), (0.0, -0.5), (-0.5, -0.05)]
    pts = [np.array([cx + x * w, cy + y * h, cz]) for x, y in outline]
    centre_pt = np.array([cx, cy, cz + 0.0006])
    pos = np.array(pts + [centre_pt])
    idx = np.array([[5, k, (k + 1) % 5] for k in range(5)])
    pos, idx = ok.thicken(pos, idx[:, ::-1], 0.0008)
    if bone:
        J, W = body.rigid(len(pos), bone)
    else:
        J, W = body.transfer(pos, bones=UPPER)
    parts = [(ok.mat("Summoner " + name, colour), pos, idx, J, W)]
    # inner emblem: a small rhombus (a card / book sign, no religious symbol)
    em = np.array([[cx, cy + h * 0.25, cz + 0.0011], [cx + w * 0.18, cy + h * 0.02, cz + 0.0011],
                   [cx, cy - h * 0.2, cz + 0.0011], [cx - w * 0.18, cy + h * 0.02, cz + 0.0011]])
    ei = np.array([[0, 3, 2], [0, 2, 1]])
    J2, W2 = (body.rigid(4, bone) if bone else body.transfer(em, bones=UPPER))
    parts.append((ok.mat("Summoner " + name + " sign", rim_colour), em, ei, J2, W2))
    return parts


def bow(body, centre, size, colour):
    cx, cy, cz = centre
    s = size
    pos = np.array([[cx, cy, cz + 0.002], [cx - s, cy + s * 0.55, cz], [cx - s, cy - s * 0.55, cz],
                    [cx + s, cy + s * 0.55, cz], [cx + s, cy - s * 0.55, cz],
                    [cx - s * 0.35, cy - s * 1.6, cz], [cx - s * 0.05, cy - s * 1.5, cz],
                    [cx + s * 0.35, cy - s * 1.6, cz], [cx + s * 0.05, cy - s * 1.5, cz]])
    idx = np.array([[0, 1, 2], [0, 4, 3], [0, 6, 5], [0, 7, 8]])
    pos, idx = ok.thicken(pos, idx, 0.0012)
    J, W = body.transfer(pos, bones=UPPER)
    return [(ok.mat("Summoner bow", colour), pos, idx, J, W)]


# ------------------------------------------------------------------------------------------ (a) academy

NAVY = "#1d2846"


def academy(body):
    navy_fn = ok.hue_to(NAVY, val=1.0, select=green)
    tris_a, img_a = ok.recut_trimmed(
        "armor_longbow.glb",
        ["L 05 | Archer coat", "L 06 | Left glove", "L 09 | Right glove"],
        {"L 05 | Archer coat": lambda c: c[:, 1].min() > 0.140},  # a short jacket: cut at the hip
        [(["L 05 | Archer coat"], navy_fn),
         (["L 06 | Left glove", "L 09 | Right glove"], ok.hue_to("#2a2420", select=lambda *a: np.ones_like(a[3])))],
        os.path.join(OUT, "outfit_academy_jacket.glb"), "Summoner academy jacket")
    tris_b, img_b = ok.recut_trimmed(
        "armor_magic.glb",
        ["M 05 | Left boot", "M 07 | Right boot", "Neck - Armor fitting"],
        {"M 05 | Left boot": lambda c: c[:, 1].max() < 0.037,  # loafers: the boot cut below the ankle
         "M 07 | Right boot": lambda c: c[:, 1].max() < 0.037},
        [(["M 05 | Left boot", "M 07 | Right boot"], ok.hue_to("#4a2a18", val=1.0, select=lambda *a: np.ones_like(a[3])))],
        os.path.join(OUT, "outfit_academy_lower.glb"), "Summoner academy lower")
    # new pieces
    # Legs (Boss 2026-12-14: the first legs read as thin sticks). The summoner hides Base_Body, so the legs below the shorts
    # are lofted sleeves sized like the other outfits' trousers (about 21 x 24 mm, the Studio body leg is 16 x 13 mm):
    # a knee sock from inside the loafer to below the knee, bare card skin (material "... skin": the card skin colour)
    # from there up inside the shorts. Skinned by weight transfer from the body leg of that side.
    shorts_p = ok.studio_positions("armor_magic.glb", ["M 09 | Mage trousers"])
    boot_src = ok.studio_weighted("armor_magic.glb", ["M 05 | Left boot", "M 07 | Right boot"])
    shorts_src = ok.studio_weighted("armor_magic.glb", ["M 09 | Mage trousers"])
    jacket_src = ok.studio_weighted("armor_longbow.glb", ["L 05 | Archer coat"])
    sock_parts, skin_parts, cuff_parts, rim_parts = [], [], [], []
    for side in (1, -1):
        leg = ["LeftUpLeg", "LeftLeg", "LeftFoot"] if side > 0 else ["RightUpLeg", "RightLeg", "RightFoot"]
        # the shorts leg opening (just above its hem) and the loafer opening, measured on the Studio meshes
        hem = shorts_p[(np.abs(shorts_p[:, 1] - 0.110) < 0.004) & (shorts_p[:, 0] * side > 0.004)]
        hx, hz = (hem[:, 0].min() + hem[:, 0].max()) / 2, (hem[:, 2].min() + hem[:, 2].max()) / 2
        hrx, hrz = (hem[:, 0].max() - hem[:, 0].min()) / 2, (hem[:, 2].max() - hem[:, 2].min()) / 2
        shoe = boot_src[0][(np.abs(boot_src[0][:, 1] - 0.034) < 0.003) & (boot_src[0][:, 0] * side > 0)]
        sx, sz = (shoe[:, 0].min() + shoe[:, 0].max()) / 2, (shoe[:, 2].min() + shoe[:, 2].max()) / 2
        srx, srz = (shoe[:, 0].max() - shoe[:, 0].min()) / 2, (shoe[:, 2].max() - shoe[:, 2].min()) / 2
        bx = side * 0.0235
        sock = [(0.028, sx, sz + 0.004, srx * 0.86, srz * 0.62),
                (0.040, 0.5 * (sx + bx), 0.0, 0.0098, 0.0112),
                (0.056, bx, 0.0018, 0.0108, 0.0122),
                (0.072, bx, 0.0016, 0.0102, 0.0114),
                (0.084, bx, 0.0016, 0.0102, 0.0112)]
        top = [(0.084, bx + side * 0.0002, 0.0016, 0.0110, 0.0120), (0.090, bx + side * 0.0003, 0.0016, 0.0110, 0.0120)]
        skin = [(0.089, bx, 0.0016, 0.0099, 0.0108),
                (0.100, 0.5 * (bx + hx), 0.0012, 0.0103, 0.0110),
                (0.114, hx, hz, min(0.0108, hrx * 0.92), min(0.0118, hrz * 0.85))]
        for rings, dest in ((sock, sock_parts), (top, sock_parts), (skin, skin_parts)):
            pos, idx = ok.loft(rings, sides=12)
            J, W = body.transfer(pos, bones=leg)
            dest.append((pos, idx, J, W))
        # clean cuffs over the ragged cuts: the shorts hem, and the loafer top rim
        c_xz, c_r = ok.fit_ellipse(shorts_src[0], 0.100, 0.116, select=lambda P, s=side: P[:, 0] * s > 0.004)
        cp, ci = ok.ellipse_band(c_xz, c_r, 0.101, 0.111, sides=16)
        cuff_parts.append((cp, ci, *ok.transfer_from(cp, shorts_src)))
        r_xz, r_r = ok.fit_ellipse(boot_src[0], 0.031, 0.037, select=lambda P, s=side: P[:, 0] * s > 0, pad=0.0006)
        rp, ri = ok.ellipse_band(r_xz, r_r, 0.0315, 0.0365, sides=16, flare=0.0)
        rim_parts.append((rp, ri, *ok.transfer_from(rp, boot_src)))
    # the jacket's cut hem (it was cut at the hip): a clean navy hem band hugging the jacket's lower edge
    j_xz, j_r = ok.fit_ellipse(jacket_src[0], 0.139, 0.152, select=lambda P: np.abs(P[:, 0]) < 0.034, pad=0.0014)
    jp, ji = ok.ellipse_band(j_xz, (max(j_r[0], 0.034), j_r[1]), 0.138, 0.148, sides=28, flare=0.0012)
    jacket_hem = [(jp, ji, *ok.transfer_from(jp, jacket_src))]

    def merge(name, colour, parts):
        P = np.vstack([q[0] for q in parts])
        offs = np.cumsum([0] + [len(q[0]) for q in parts[:-1]])
        I = np.vstack([q[1] + o for q, o in zip(parts, offs)])
        J = np.vstack([q[2] for q in parts])
        W = np.vstack([q[3] for q in parts])
        return (ok.mat(name, colour), P, I, J, W)
    # shorts: lofted (the Studio trousers trimmed at the knee left a spiky edge), weights from the Studio trousers so
    # they bend with the hips and thighs exactly as the trousers do; the hem lines up with the cuff band
    short_parts = []
    pp, pi = ok.loft([(0.158, 0.0, -0.002, 0.034, 0.025), (0.140, 0.0, -0.002, 0.035, 0.025),
                      (0.126, 0.0, -0.001, 0.033, 0.023)], sides=20)
    short_parts.append((pp, pi, *ok.transfer_from(pp, shorts_src)))
    for side in (1, -1):
        c_xz, c_r = ok.fit_ellipse(shorts_src[0], 0.100, 0.116, select=lambda P, s=side: P[:, 0] * s > 0.004, pad=0.0)
        lp, li = ok.loft([(0.140, side * 0.016, -0.002, 0.018, 0.022), (0.124, side * 0.020, -0.001, 0.016, 0.020),
                          (0.102, c_xz[0], c_xz[1] - 0.0010, c_r[0] + 0.0016, c_r[1] + 0.0026)], sides=14)
        short_parts.append((lp, li, *ok.transfer_from(lp, shorts_src)))
    legs = [merge("Summoner knee socks", "#ddd2b8", sock_parts), merge("Summoner knee skin", "#d9b8a6", skin_parts),
            merge("Summoner academy shorts", NAVY, short_parts)]
    hems = [merge("Summoner academy cuffs", NAVY, cuff_parts + jacket_hem), merge("Summoner loafer rims", "#3a2214", rim_parts)]
    capes = [cape(body, 0.272, 0.172, 0.050, 0.062, (-0.020, -0.034), "#5a1824", name="academy cape", hem=0.010)]
    strap_path = [(-0.040, 0.262, 0.004), (-0.030, 0.258, 0.026), (-0.004, 0.230, 0.043), (0.026, 0.192, 0.046),
                  (0.046, 0.160, 0.034), (0.050, 0.148, 0.020)]
    back_path = [(-0.040, 0.262, 0.004), (-0.030, 0.252, -0.022), (0.004, 0.222, -0.030), (0.034, 0.185, -0.032),
                 (0.050, 0.155, -0.012), (0.050, 0.148, 0.010)]
    straps = [strap(body, strap_path, 0.0026, "#5a3a22", "satchel strap"),
              strap(body, back_path, 0.0026, "#5a3a22", "satchel strap back")]
    bag = satchel(body, (0.058, 0.134, 0.010), (0.020, 0.032, 0.036), "#7a4a28", "#6a3e22", "#efe6cf")
    crest = badge(body, (0.021, 0.222, 0.0405), (0.013, 0.015), "#c8a24a", "#1d2846")
    tie = bow(body, (0.0, 0.262, 0.0275), 0.0055, "#7a2230")
    tris_c = new_file(os.path.join(OUT, "outfit_academy_new.glb"), [
        ok.piece("S Academy legs", legs), ok.piece("S Academy hems", hems),
        ok.piece("S Academy cape", capes), ok.piece("S Academy satchel", straps + bag),
        ok.piece("S Academy crest", crest + tie)])
    return {"outfit_academy_jacket.glb": tris_a, "outfit_academy_lower.glb": tris_b, "outfit_academy_new.glb": tris_c}, \
        {"jacket": img_a, "lower": img_b}


# ------------------------------------------------------------------------------------------ shared pieces (b-d)

def every(*a):
    return np.ones_like(a[3])


def gold(rgb, h, s, v, deg):
    return smooth(s, 0.25, 0.4) * smooth(deg, 25, 33) * (1 - smooth(deg, 58, 66))


def mantle(body, colour, trim, bottom_y=0.128, ragged=0.010):
    """A long travelling mantle behind the shoulders with a ragged hem (the ranger)."""
    def at(u, v):
        s = 2 * u - 1
        w = 0.052 + 0.024 * v
        x = s * w
        y = 0.274 - 0.010 * s * s * (1 - v) - (0.274 - bottom_y) * v - 0.010 * (1 - s * s) * v
        y -= ragged * abs(math.sin(u * math.pi * 7)) * v ** 6
        z = -0.020 - 0.022 * v - 0.008 * (1 - s * s) + 0.030 * abs(s) ** 3 * (1 - 0.6 * v) + 0.004 * math.sin(s * math.pi * 4) * v
        return np.array([x, y, z])
    pos, idx = ok.grid(9, 20, at)
    pos, idx = ok.thicken(pos, idx, 0.0016)
    J, W = body.transfer(pos, bones=SPINE)
    parts = [(ok.mat("Summoner mantle", colour), pos, idx, J, W)]
    # a darker band along the hem (the embroidered edge on the sheet)
    def at2(u, v):
        p = at(u, 0.9 + 0.1 * v)
        return p + np.array([0.0, 0.0, -0.0012])
    p2, i2 = ok.grid(2, 20, at2)
    J2, W2 = body.transfer(p2, bones=SPINE)
    parts.append((ok.mat("Summoner mantle hem", trim), p2, i2, J2, W2))
    return parts


def bandolier(body, ref, colour, card, pocket):
    """A strap over the character's left shoulder to the right hip, on the jerkin (ref = its surface points),
    with card pockets along the front; and the back half."""
    front, back, outs, outs_b = [], [], [], []
    for t in np.linspace(0.0, 1.0, 9):
        x = 0.036 - 0.072 * t
        y = 0.262 - 0.105 * t
        z = ok.surface(ref, x, y, 1) + 0.0035
        front.append((x, y, z))
        outs.append((0.0, 0.25, 1.0))
        zb = ok.surface(ref, x, y, -1) - 0.0035
        back.append((x, y, zb))
        outs_b.append((0.0, 0.25, -1.0))
    pf, if_ = ok.ribbon(front, 0.0075, outs)
    pb, ib = ok.ribbon(back, 0.0075, outs_b)
    P = np.vstack([pf, pb])
    I = np.vstack([if_, ib + len(pf)])
    J, W = body.transfer(P, bones=SPINE)
    parts = [(ok.mat("Summoner bandolier", colour), P, I, J, W)]
    boxes_p, boxes_i, n = [], [], 0
    cards_p, cards_i, m = [], [], 0
    for t in (0.25, 0.42, 0.59, 0.76):
        x = 0.036 - 0.072 * t
        y = 0.262 - 0.105 * t
        z = ok.surface(ref, x, y, 1) + 0.0055
        ang = math.atan2(0.105, 0.072)
        ax = np.array([[math.cos(ang), -math.sin(ang), 0], [math.sin(ang), math.cos(ang), 0], [0, 0, 1]])
        bp, bi = ok.box((x, y, z), (0.010, 0.012, 0.005), ax)
        boxes_p.append(bp)
        boxes_i.append(bi + n)
        n += len(bp)
        cp, ci = ok.box((x, y, z) + ax[1] * 0.007, (0.007, 0.006, 0.0012), ax)
        cards_p.append(cp)
        cards_i.append(ci + m)
        m += len(cp)
    P = np.vstack(boxes_p)
    J, W = body.transfer(P, bones=SPINE)
    parts.append((ok.mat("Summoner card pockets", pocket), P, np.vstack(boxes_i), J, W))
    P = np.vstack(cards_p)
    J, W = body.transfer(P, bones=SPINE)
    parts.append((ok.mat("Summoner cards", card), P, np.vstack(cards_i), J, W))
    return parts


def epaulettes(body, ref, plate, fringe):
    """Gold shoulder boards with a hanging fringe (the royal coat), on the coat's shoulder surface."""
    parts_p, parts_i, n = [], [], 0
    fr_p, fr_i, m = [], [], 0
    for side in (-1, 1):
        cx = side * 0.044
        top = max(ref[(np.abs(ref[:, 0] - cx) < 0.008) & (np.abs(ref[:, 2]) < 0.012), 1])
        def at(u, v, side=side, cx=cx, top=top):
            a = (u - 0.5) * math.pi * 0.9
            b = (v - 0.5) * math.pi * 0.9
            return np.array([cx + side * 0.004 + math.sin(a) * 0.016 * math.cos(b) * 1.0,
                             top + 0.0025 + 0.004 * math.cos(a) * math.cos(b) - 0.004 * abs(math.sin(a)),
                             math.sin(b) * 0.015])
        gp, gi = ok.grid(4, 6, at)
        gp, gi = ok.thicken(gp, gi, 0.002)
        parts_p.append(gp)
        parts_i.append(gi + n)
        n += len(gp)
        # fringe: short strands off the outer edge
        for k in range(7):
            b = (k / 6 - 0.5) * math.pi * 0.8
            root = np.array([cx + side * 0.019, top - 0.002, math.sin(b) * 0.014])
            tp, ti = ok.tube([root, root + [side * 0.003, -0.010, 0.0], root + [side * 0.004, -0.017, 0.0]], [0.0018, 0.0016, 0.0012], sides=4)
            fr_p.append(tp)
            fr_i.append(ti + m)
            m += len(tp)
    P = np.vstack(parts_p)
    J, W = body.transfer(P, bones=["LeftShoulder", "RightShoulder", "LeftArm", "RightArm", "Spine2"])
    out = [(ok.mat("Summoner epaulette", plate), P, np.vstack(parts_i), J, W)]
    P = np.vstack(fr_p)
    J, W = body.transfer(P, bones=["LeftArm", "RightArm"])
    out.append((ok.mat("Summoner epaulette fringe", fringe), P, np.vstack(fr_i), J, W))
    return out


def sash(body, ref, colour, tassel):
    """A wide sash from the character's right shoulder to the left hip over the coat front, a knot and a tassel."""
    path, outs = [], []
    for t in np.linspace(0.0, 1.0, 10):
        x = -0.040 + 0.074 * t
        y = 0.262 - 0.098 * t
        z = ok.surface(ref, x, y, 1) + 0.003
        path.append((x, y, z))
        outs.append((0.0, 0.2, 1.0))
    pf, if_ = ok.ribbon(path, 0.012, outs, thick=0.0015)
    back = []
    outs_b = []
    for t in np.linspace(0.0, 1.0, 8):
        x = -0.040 + 0.074 * t
        y = 0.262 - 0.098 * t
        back.append((x, y, ok.surface(ref, x, y, -1) - 0.003))
        outs_b.append((0.0, 0.2, -1.0))
    pb, ib = ok.ribbon(back, 0.012, outs_b, thick=0.0015)
    P = np.vstack([pf, pb])
    I = np.vstack([if_, ib + len(pf)])
    J, W = body.transfer(P, bones=SPINE)
    out = [(ok.mat("Summoner sash", colour), P, I, J, W)]
    knot = np.array(path[-1]) + [0.002, -0.004, 0.003]
    kp, ki = ok.box(knot, (0.012, 0.010, 0.006))
    tp, ti = ok.tube([knot + [0, -0.004, 0.002], knot + [0.001, -0.016, 0.003], knot + [0.002, -0.030, 0.003]],
                     [0.0025, 0.0035, 0.0045], sides=6)
    P = np.vstack([kp, tp])
    I = np.vstack([ki, ti + len(kp)])
    J, W = body.transfer(P, bones=["Hips", "Spine"])
    out.append((ok.mat("Summoner tassel", tassel), P, I, J, W))
    return out


def vials(body, ref, glass, liquids, cork):
    """Three potion vials in a belt holder on the character's right hip (the alchemist)."""
    out = []
    holder_p, holder_i = ok.box((-0.040, 0.160, ok.surface(ref, -0.040, 0.160, 1) + 0.004), (0.030, 0.008, 0.007))
    J, W = body.transfer(holder_p, bones=["Hips", "Spine"])
    out.append((ok.mat("Summoner vial holder", "#5a3a22"), holder_p, holder_i, J, W))
    for k, liquid in enumerate(liquids):
        x = -0.050 + 0.010 * k
        z = ok.surface(ref, x, 0.160, 1) + 0.008
        base = np.array([x, 0.148, z])
        gp, gi = ok.tube([base, base + [0, 0.018, 0], base + [0, 0.022, 0]], [0.0038, 0.0038, 0.0022], sides=6)
        lp, li = ok.tube([base + [0, 0.001, 0], base + [0, 0.012, 0]], [0.0040, 0.0040], sides=6)
        cp, ci = ok.tube([base + [0, 0.022, 0], base + [0, 0.026, 0]], [0.0024, 0.0024], sides=6)
        for (pp, ii, name, col) in ((gp, gi, "vial glass", glass), (lp, li, "potion %d" % k, liquid), (cp, ci, "cork", cork)):
            J, W = body.transfer(pp, bones=["Hips"])
            out.append((ok.mat("Summoner " + name, col), pp, ii, J, W))
    return out


def pouch(body, ref, centre_xy, size, colour, flap, side=1):
    x, y = centre_xy
    z = ok.surface(ref, x, y, side) + side * (size[2] * 0.55 + 0.004)
    bp, bi = ok.box((x, y, z), size)
    fp, fi = ok.box((x, y + size[1] * 0.25, z + side * size[2] * 0.52), (size[0] * 1.06, size[1] * 0.55, size[2] * 0.12))
    P = np.vstack([bp, fp])
    J, W = body.transfer(P, bones=["Hips"])
    return [(ok.mat("Summoner pouch", colour), bp, bi, *body.transfer(bp, bones=["Hips"])),
            (ok.mat("Summoner pouch flap", flap), fp, fi, *body.transfer(fp, bones=["Hips"]))]


def right_bracer(body, colour_hex):
    """The Longbow's left bracer mirrored onto the right forearm (its mesh, weights mirrored Left <-> Right)."""
    pos, idx, J, W = ok.mirror_piece("armor_longbow.glb", "L 08 | Left bracer", "right bracer")
    return (ok.mat("Summoner right bracer", colour_hex), pos, idx, J, W)


# ------------------------------------------------------------------------------------------ (b) ranger

FOREST = "#2f4a2a"


def ranger(body):
    leather = ok.hue_to("#6a4428", val=1.0, select=green)
    tris_a, img_a = ok.recut_trimmed(
        "armor_longbow.glb",
        ["L 05 | Archer coat", "L 03 | Hood", "L 07 | Trousers and boots", "L 08 | Left bracer", "L 15 | Belt trim",
         "L 02 | Belt pouch", "L 06 | Left glove", "L 09 | Right glove", "Neck - Armor fitting"],
        {},
        [(["L 05 | Archer coat"], leather),
         (["L 03 | Hood"], ok.hue_to(FOREST, val=1.0, select=green)),
         (["L 07 | Trousers and boots"], ok.hue_to("#4a3a2a", val=1.05, select=any_cloth(green, dark_cloth)))],
        os.path.join(OUT, "outfit_ranger_studio.glb"), "Summoner ranger")
    ref = ok.studio_positions("armor_longbow.glb", ["L 05 | Archer coat"])
    cloak = mantle(body, FOREST, "#22351f")
    band = bandolier(body, ref, "#4a2e1a", "#efe6cf", "#6a4428")
    bracer = [right_bracer(body, "#5a3a22")]
    tris_b = new_file(os.path.join(OUT, "outfit_ranger_new.glb"), [
        ok.piece("S Ranger mantle", cloak), ok.piece("S Ranger bandolier", band), ok.piece("S Ranger right bracer", bracer)])
    return {"outfit_ranger_studio.glb": tris_a, "outfit_ranger_new.glb": tris_b}, {"studio": img_a}


# ------------------------------------------------------------------------------------------ (c) royal court

IVORY = "#ece4d2"


def royal(body):
    coat = ok.hue_to(IVORY, val=1.0, select=purple)
    tris_a, img_a = ok.recut_trimmed(
        "armor_magic.glb",
        ["M 02 | Mage coat", "M 04 | Left cuff", "M 09 | Mage trousers", "M 05 | Left boot", "M 07 | Right boot",
         "M 06 | Left glove", "M 08 | Right glove", "Neck - Armor fitting"],
        {},
        [(["M 02 | Mage coat", "M 04 | Left cuff"], coat),
         (["M 09 | Mage trousers"], ok.hue_to("#e2d8c0", val=1.0, select=every)),
         (["M 05 | Left boot", "M 07 | Right boot"], ok.hue_to("#2a2220", val=1.0, select=every)),
         (["M 06 | Left glove", "M 08 | Right glove"], ok.hue_to("#24283a", val=1.0, select=every))],
        os.path.join(OUT, "outfit_royal_studio.glb"), "Summoner royal")
    ref = ok.studio_positions("armor_magic.glb", ["M 02 | Mage coat"])
    boots = [body_shell(body, "tall boots", ok.mat("Summoner tall boots", "#2a2220"), 0.050, 0.098, 0.0030,
                        bones=["LeftLeg", "RightLeg"])]
    tris_b = new_file(os.path.join(OUT, "outfit_royal_new.glb"), [
        ok.piece("S Royal epaulettes", epaulettes(body, ref, "#c8a24a", "#d8b45a")),
        ok.piece("S Royal sash", sash(body, ref, "#23408a", "#d8b45a")),
        ok.piece("S Royal boots", boots)])
    return {"outfit_royal_studio.glb": tris_a, "outfit_royal_new.glb": tris_b}, {"studio": img_a}


# ------------------------------------------------------------------------------------------ (d) night alchemist

PLUM = "#3e2238"


def alchemist(body):
    coat = ok.hue_to(PLUM, val=1.0, select=purple)
    tris_a, img_a = ok.recut_trimmed(
        "armor_magic.glb",
        ["M 02 | Mage coat", "M 04 | Left cuff", "M 09 | Mage trousers", "M 06 | Left glove", "M 08 | Right glove",
         "Neck - Armor fitting"],
        {},
        [(["M 02 | Mage coat", "M 04 | Left cuff"], coat),
         (["M 09 | Mage trousers"], ok.hue_to("#2a2026", val=1.0, select=every)),
         (["M 06 | Left glove", "M 08 | Right glove"], ok.hue_to("#2a2026", val=1.0, select=every))],
        os.path.join(OUT, "outfit_alchemist_studio.glb"), "Summoner alchemist")
    tris_c, img_c = ok.recut_trimmed(
        "armor_longbow.glb",
        ["L 07 | Trousers and boots", "L 15 | Belt trim", "L 02 | Belt pouch"],
        {"L 07 | Trousers and boots": lambda c: c[:, 1].max() < 0.090},  # the boots only (the coat covers the thighs)
        [(["L 07 | Trousers and boots"], ok.hue_to("#4a3020", val=1.0, select=any_cloth(green, dark_cloth)))],
        os.path.join(OUT, "outfit_alchemist_boots.glb"), "Summoner alchemist boots")
    ref = ok.studio_positions("armor_magic.glb", ["M 02 | Mage coat"])
    kit = vials(body, ref, "#d9e4e0", ["#7a4fb0", "#3f8fb5", "#c7a43c"], "#8a6a46")
    bag = pouch(body, ref, (0.036, 0.146), (0.026, 0.028, 0.014), "#6a4428", "#4a2e1a")
    tris_b = new_file(os.path.join(OUT, "outfit_alchemist_new.glb"), [
        ok.piece("S Alchemist vials", kit), ok.piece("S Alchemist pouch", bag)])
    return {"outfit_alchemist_studio.glb": tris_a, "outfit_alchemist_boots.glb": tris_c, "outfit_alchemist_new.glb": tris_b}, \
        {"studio": img_a, "boots": img_c}


OUTFITS = {"academy": academy, "ranger": ranger, "royal": royal, "alchemist": alchemist}


def main(ids):
    os.makedirs(OUT, exist_ok=True)
    os.makedirs(PREVIEW, exist_ok=True)
    body = ok.Body()
    for oid in ids:
        files, imgs = OUTFITS[oid](body)
        total = 0
        for f, tris in files.items():
            for name, n in tris.items():
                print("  %-28s %-28s %5d tris" % (f, name, n))
                total += n
        print("%s: %d triangles" % (oid, total))
        for k, im in imgs.items():
            im.resize((512, 512)).save(os.path.join(PREVIEW, "atlas_%s_%s.png" % (oid, k)))


if __name__ == "__main__":
    main(sys.argv[1:] or list(OUTFITS))
