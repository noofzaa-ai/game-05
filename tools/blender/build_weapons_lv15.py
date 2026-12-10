"""Level-15 (tier-2) looks of the Teal Twin Daggers and the Teal War Hammer, built from Grok's concept images (Boss 2026-12-10;
the 3D bot never delivered hy3d models for them): art_source/weapons_concepts/dagger_lv15/dagger_lv15_{front,left,right}.png
and art_source/weapons_concepts/hammer_lv15/hammer_lv15_*.png.

  blender --background --factory-startup --python tools/blender/build_weapons_lv15.py -- <dagger_lv15 | hammer_lv15> <out.glb>

Writes a SOURCE model in the hy3d frame the new-weapon pipeline expects (tools/items/build_new_weapon_families.py, the same
frame as tools/blender/build_spear.py): glTF Y up, the long axis +Y from the butt (y = 0), the blade width / the hammer head's
striking axis on X (the swing plane), depth on Z, one mesh, one material with normal + base colour + metallic-roughness maps
(painted here as one 1024 atlas, UV per part). Units: concept pixels / 1000 (front view, 1024 px image, rows y down); the
pipeline scales the piece to its game length. ONE dagger blade: the pipeline adds the mirrored left-hand copy (dual).

Dagger (concept front view rows; tip 56 .. pommel 945 = 889 px):
  blade 56-522    double edge, widest 87 px at the guard, fuller (a groove down the middle of each face) 200-515, thickness from
                  the side view (31 px at the guard)
  guard 515-557   brass bar 210 px across with the ends curled up toward the blade, a deeper collar in the middle (side view 78)
  grip 557-855    brown leather, spiral strap lines, 100 px across (75 deep), teal band 765-800
  ring 855-880    brass; pommel 880-945 brass ball 113 px with a teal gem on the front face
Hammer (front view; head top 73 .. butt 935 = 862 px). SIZE RULE (Boss 2026-12-10, 77fe04d6): the held hammer must not exceed
the tier-1 hammer (1.15 m, head ~0.26 m wide, ~0.11 m deep, shaft ~0.07 m), so the concept's 329 px wide head is built 196 px
wide (0.26 m at 1.15 m) and 82 px deep, the shaft / collars / cap at 0.75 of the concept width (the tier-1 "slim" numbers);
lengths along the shaft follow the concept:
  head 73-192     brass frame box, every face an inset steel panel with an engraved brass line (the concept's border)
  shaft 192-815   wood; brass collars 268-295 and 330-357 around a teal band 295-330
  butt cap 810-935 brass cylinder, rounded foot, a teal gem on the front face
"""
import math
import os
import sys

import bpy
import numpy as np

args = sys.argv[sys.argv.index("--") + 1:]
TIER, OUT = args[0], args[1]
DAGGER = TIER.startswith("dagger")
PX = 1.0 / 1000.0
SIDES = 16
ATLAS = 1024
CX = 511.0  # concept centre column
BUTT = 945.0 if DAGGER else 935.0  # concept row of the butt (source y = 0)


def z(y_px):
    """Concept image row -> source height above the butt."""
    return (BUTT - y_px) * PX


def x(x_px):
    return (x_px - CX) * PX


# ------------------------------------------------------------------------------------------------ atlas regions (u0, v0, u1, v1)
R_BLADE = (0.00, 0.00, 0.25, 1.00)
R_WOOD = (0.25, 0.00, 0.50, 1.00)
R_LEATHER = (0.50, 0.00, 0.75, 0.50)
R_TEAL = (0.50, 0.50, 0.75, 0.75)
R_GEM = (0.50, 0.75, 0.75, 1.00)
R_BRASS = (0.75, 0.00, 1.00, 0.50)
R_PANEL = (0.75, 0.50, 1.00, 0.75)
R_LINE = (0.75, 0.75, 1.00, 1.00)


# ------------------------------------------------------------------------------------------------ geometry
class Mesh:
    def __init__(self):
        self.v = []
        self.f = []  # (vertex ids, uvs)

    def add(self, p):
        self.v.append(tuple(float(c) for c in p))
        return len(self.v) - 1

    def quad_grid(self, rows, uv_rows, closed):
        for r in range(len(rows) - 1):
            a, b = rows[r], rows[r + 1]
            ua, ub = uv_rows[r], uv_rows[r + 1]
            n = len(a)
            for i in range(n if closed else n - 1):
                j = (i + 1) % n
                self.f.append(((a[i], a[j], b[j], b[i]), (ua[i], ua[i + 1], ub[i + 1], ub[i])))


def lerp(a, b, t):
    return a + (b - a) * t


def region_uv(region, u, v):
    return (lerp(region[0], region[2], u), lerp(region[1], region[3], v))


def lathe(mesh, profile, region, depth=1.0, cap_bottom=False, cap_top=False, sides=SIDES):
    """profile: [(z, radius)] bottom -> top; `depth` squashes the ring on Y (an oval grip). UV: u around, v along z."""
    z0, z1 = profile[0][0], profile[-1][0]
    rows, uv_rows = [], []
    for zz, r in profile:
        ring = [mesh.add((r * math.cos(2 * math.pi * i / sides), depth * r * math.sin(2 * math.pi * i / sides), zz)) for i in range(sides)]
        t = (zz - z0) / max(z1 - z0, 1e-9)
        rows.append(ring)
        uv_rows.append([region_uv(region, i / sides, t) for i in range(sides + 1)])
    mesh.quad_grid(rows, uv_rows, True)
    centre = region_uv(region, 0.5, 0.5)
    for flag, ring, zz, flip in ((cap_bottom, rows[0], z0, True), (cap_top, rows[-1], z1, False)):
        if not flag:
            continue
        c = mesh.add((0.0, 0.0, zz))
        for i in range(sides):
            j = (i + 1) % sides
            tri = (c, ring[j], ring[i]) if flip else (c, ring[i], ring[j])
            mesh.f.append((tri, (centre, centre, centre)))


def sweep(mesh, path, half_h, half_d, region, sides=8):
    """A tube along `path` [(x, z)] in the X-Z plane (Blender), an oval cross-section: half_h across the path in that plane,
    half_d along Y. Both ends closed."""
    n = len(path)
    rows, uv_rows = [], []
    for k, (px_, pz) in enumerate(path):
        a = path[max(k - 1, 0)]
        b = path[min(k + 1, n - 1)]
        tx, tz = b[0] - a[0], b[1] - a[1]
        ln = math.hypot(tx, tz)
        tx, tz = tx / ln, tz / ln
        nx, nz = -tz, tx
        ring = []
        for i in range(sides):
            ang = 2 * math.pi * i / sides
            ring.append(mesh.add((px_ + nx * half_h[k] * math.cos(ang), half_d[k] * math.sin(ang), pz + nz * half_h[k] * math.cos(ang))))
        rows.append(ring)
        uv_rows.append([region_uv(region, i / sides, k / (n - 1)) for i in range(sides + 1)])
    mesh.quad_grid(rows, uv_rows, True)
    for ring, (px_, pz), flip in ((rows[0], path[0], True), (rows[-1], path[-1], False)):
        c = mesh.add((px_, 0.0, pz))
        uv = region_uv(region, 0.5, 0.5)
        for i in range(sides):
            j = (i + 1) % sides
            mesh.f.append((((c, ring[j], ring[i]) if flip else (c, ring[i], ring[j])), (uv, uv, uv)))


def gem(mesh, centre, radius, height, rings=3, sides=10):
    """A domed cabochon on the +Y face: base ring at `centre`, the dome rising along +Y."""
    cx_, cy_, cz_ = centre
    rows, uv_rows = [], []
    for k in range(rings):
        t = k / rings
        r = radius * math.cos(t * math.pi / 2)
        h = height * math.sin(t * math.pi / 2)
        rows.append([mesh.add((cx_ + r * math.cos(2 * math.pi * i / sides), cy_ + h, cz_ + r * math.sin(2 * math.pi * i / sides))) for i in range(sides)])
        uv_rows.append([region_uv(R_GEM, 0.5 + 0.45 * (r / radius) * math.cos(2 * math.pi * i / sides), 0.5 + 0.45 * (r / radius) * math.sin(2 * math.pi * i / sides)) for i in range(sides + 1)])
    # quad_grid wants a seam uv; reuse the first
    for uvs in uv_rows:
        uvs[-1] = uvs[0]
    for r in range(rings - 1):
        a, b = rows[r], rows[r + 1]
        for i in range(sides):
            j = (i + 1) % sides
            mesh.f.append(((a[j], a[i], b[i], b[j]), (uv_rows[r][j], uv_rows[r][i], uv_rows[r + 1][i], uv_rows[r + 1][j])))
    top = mesh.add((cx_, cy_ + height, cz_))
    a = rows[-1]
    for i in range(sides):
        j = (i + 1) % sides
        mesh.f.append(((a[j], a[i], top), (uv_rows[-1][j], uv_rows[-1][i], region_uv(R_GEM, 0.5, 0.5))))


def panel_face(mesh, c, U, V, a, b, N, rings):
    """One face of the hammer head: centre c, in-plane axes U (half size a) and V (half b), outward normal N. `rings`:
    [(inset, depth, region of the band from this ring to the next)] from the box edge inward; the last region fills the
    centre. Insets are measured in from the edge on both axes, so a border is as wide on every side."""
    c, U, V, N = (np.array(q, dtype=float) for q in (c, U, V, N))
    loops = []
    for inset, depth, _ in rings:
        ha, hb = a - inset, b - inset
        pts = [c + U * sx * ha + V * sy * hb - N * depth for sx, sy in ((-1, -1), (1, -1), (1, 1), (-1, 1))]
        loops.append(([mesh.add(p) for p in pts], [(sx * ha, sy * hb) for sx, sy in ((-1, -1), (1, -1), (1, 1), (-1, 1))]))

    def uv(region, q):
        return region_uv(region, 0.5 + 0.5 * q[0] / a, 0.5 + 0.5 * q[1] / b)

    for k in range(len(loops) - 1):
        (oa, oq), (ia, iq) = loops[k], loops[k + 1]
        region = rings[k][2]
        for i in range(4):
            j = (i + 1) % 4
            mesh.f.append(((oa[i], oa[j], ia[j], ia[i]), (uv(region, oq[i]), uv(region, oq[j]), uv(region, iq[j]), uv(region, iq[i]))))
    ia, iq = loops[-1]
    mesh.f.append(((ia[0], ia[1], ia[2], ia[3]), tuple(uv(rings[-1][2], q) for q in iq)))


def panel_box(mesh, lo, hi, rings):
    """An axis-aligned box (lo, hi corners) whose six faces are panel_face()s (shared edges are hard: shade by angle)."""
    lo, hi = np.array(lo, dtype=float), np.array(hi, dtype=float)
    c = (lo + hi) * 0.5
    h = (hi - lo) * 0.5
    ex, ey, ez = np.eye(3)
    # (normal, U, V): U x V = N so the quad winding faces out
    for n, u, v in ((ex, ey, ez), (-ex, ez, ey), (ey, ez, ex), (-ey, ex, ez), (ez, ex, ey), (-ez, ey, ex)):
        axis = int(np.argmax(np.abs(n)))
        ua, va = int(np.argmax(np.abs(u))), int(np.argmax(np.abs(v)))
        panel_face(mesh, c + n * h[axis], u, v, h[ua], h[va], n, rings)


# ------------------------------------------------------------------------------------------------ dagger
# blade: full width (px) by row from the concept front view, thickness from the left view
BLADE_W = [(56, 0.0), (68, 9), (80, 15), (104, 26), (128, 36), (152, 44), (176, 52), (212, 62), (248, 69), (296, 76),
           (356, 81), (416, 84), (470, 86), (522, 87)]
BLADE_T = [(56, 0.0), (67, 4), (91, 8), (127, 14), (163, 20), (211, 24), (271, 28), (355, 30), (522, 31)]
FULLER = (205, 515)  # rows of the groove


def interp(table, y):
    return float(np.interp(y, [a for a, _ in table], [b for _, b in table]))


def dagger_blade(mesh):
    """12-point rings: edge, bevel shoulder, flat rim, fuller centre, rim, shoulder, edge on each face. In the fuller the
    centre point sinks to 45% of the thickness (a groove each face); outside it the centre sits on the flat."""
    rows_y = [60, 68, 80, 92, 104, 128, 152, 176, 200, 212, 248, 296, 356, 416, 470, 500, 515, 522]
    w_max = 87 * 0.5 * PX
    rows, uv_rows = [], []
    for y in reversed(rows_y):  # bottom -> top
        w = interp(BLADE_W, y) * 0.5 * PX
        t = interp(BLADE_T, y) * 0.5 * PX * 0.8  # the concept side view is a touch heavy for a blade: 80%
        # the groove eases in over 20 rows at each end
        f = 1.0
        if FULLER[0] <= y <= FULLER[1]:
            ease = min(y - FULLER[0], FULLER[1] - y, 20) / 20.0
            f = 1.0 - 0.55 * ease
        rim = 0.16
        pts = [(w, 0.0), (0.5 * w, 0.75 * t), (rim * w, t), (0.0, f * t), (-rim * w, t), (-0.5 * w, 0.75 * t),
               (-w, 0.0), (-0.5 * w, -0.75 * t), (-rim * w, -t), (0.0, -f * t), (rim * w, -t), (0.5 * w, -0.75 * t)]
        ring = [mesh.add((px_, py_, z(y))) for px_, py_ in pts]
        v = (z(y) - z(522)) / (z(56) - z(522))
        uvs = [region_uv(R_BLADE, 0.5 + 0.5 * px_ / w_max, v) for px_, _ in pts]
        uvs.append(uvs[0])
        rows.append(ring)
        uv_rows.append(uvs)
    mesh.quad_grid(rows, uv_rows, True)
    tip = mesh.add((0.0, 0.0, z(56)))
    top = rows[-1]
    for i in range(12):
        j = (i + 1) % 12
        mesh.f.append(((top[i], top[j], tip), (uv_rows[-1][i], uv_rows[-1][i + 1], region_uv(R_BLADE, 0.5, 1.0))))
    base = mesh.add((0.0, 0.0, z(522)))
    bot = rows[0]
    for i in range(12):
        j = (i + 1) % 12
        mesh.f.append(((bot[j], bot[i], base), (uv_rows[0][i + 1], uv_rows[0][i], region_uv(R_BLADE, 0.5, 0.0))))


def build_dagger():
    m = Mesh()
    dagger_blade(m)
    # guard: a brass bar, its ends curled up toward the blade (concept front 406-616, the bar 530-556, tips ~515)
    path_px = [(-101, 514), (-100, 524), (-95, 534), (-84, 541), (-62, 545), (-30, 546), (0, 546), (30, 546), (62, 545),
               (84, 541), (95, 534), (100, 524), (101, 514)]
    path = [(x(CX + px_), z(py_)) for px_, py_ in path_px]
    hh = [5.0, 6.5, 8.0, 9.5, 10.5, 11.0, 11.0, 11.0, 10.5, 9.5, 8.0, 6.5, 5.0]
    hd = [7.0, 8.5, 10.0, 12.0, 14.0, 15.0, 15.0, 15.0, 14.0, 12.0, 10.0, 8.5, 7.0]
    sweep(m, path, [h * PX for h in hh], [d * PX for d in hd], R_BRASS, sides=8)
    # the guard's middle: a brass collar round the blade root (side view 78 px deep)
    r = lambda px_: px_ * 0.5 * PX  # noqa: E731  concept width (px) -> radius
    lathe(m, [(z(558), r(70)), (z(554), r(84)), (z(536), r(84)), (z(528), r(66)), (z(524), r(46))], R_BRASS, depth=0.92, cap_top=True, sides=12)
    # grip: brown leather (a slight barrel), oval (100 wide, 75 deep), the teal band, the brass ring and the pommel ball
    grip = [(z(856), r(93)), (z(820), r(97)), (z(700), r(102)), (z(620), r(99)), (z(562), r(95)), (z(556), r(92))]
    lathe(m, grip, R_LEATHER, depth=0.76)
    lathe(m, [(z(802), r(98)), (z(799), r(104)), (z(766), r(104)), (z(763), r(98))], R_TEAL, depth=0.78)
    lathe(m, [(z(882), r(88)), (z(879), r(95)), (z(860), r(95)), (z(856), r(88))], R_BRASS, depth=0.85)
    lathe(m, [(z(945), r(16)), (z(941), r(44)), (z(932), r(80)), (z(918), r(106)), (z(902), r(113)), (z(890), r(111)), (z(881), r(100)), (z(879), r(86))],
          R_BRASS, depth=0.85, cap_bottom=True, cap_top=True)
    # the teal gem on the pommel's front face (concept front: centre row 913, 34 px)
    gem(m, (0.0, r(113) * 0.85 * 0.92, z(912)), 16 * PX, 8 * PX)
    return m


# ------------------------------------------------------------------------------------------------ hammer
HEAD_W = 196.0  # concept 329 px; 0.26 m at the 1.15 m game length (Boss size rule, see the header)
HEAD_D = 82.0   # concept 94 px; the tier-1 head's 0.11 m
SLIM = 0.75     # shaft / collars / cap: the tier-1 "slim" shaft factor


def build_hammer():
    m = Mesh()
    r = lambda px_: px_ * 0.5 * PX * SLIM  # noqa: E731
    # head: a brass frame box, each face an inset steel panel with an engraved line (the concept border)
    rings = [(0.0, 0.0, R_BRASS), (10 * PX, 0.0, R_BRASS), (10 * PX, 3.5 * PX, R_PANEL), (15 * PX, 3.5 * PX, R_LINE),
             (18 * PX, 3.5 * PX, R_PANEL)]
    panel_box(m, (-HEAD_W * 0.5 * PX, -HEAD_D * 0.5 * PX, z(192)), (HEAD_W * 0.5 * PX, HEAD_D * 0.5 * PX, z(73)), rings)
    # shaft: wood from inside the cap up into the head
    lathe(m, [(z(830), r(73)), (z(790), r(73)), (z(745), r(73)), (z(700), r(73)), (z(560), r(73)), (z(420), r(73)), (z(300), r(73)), (z(200), r(73)), (z(186), r(73))], R_WOOD)
    # brass collars (a rounded lip) around the teal band
    for top, bot in ((268, 295), (330, 357)):
        lathe(m, [(z(bot), r(74)), (z(bot - 3), r(81)), (z(top + 3), r(81)), (z(top), r(74))], R_BRASS)
    lathe(m, [(z(331), r(74)), (z(329), r(76.5)), (z(296), r(76.5)), (z(294), r(74))], R_TEAL)
    # butt cap: brass cylinder, a lip at the top, rounded foot
    cap = [(z(935), r(50)), (z(932), r(80)), (z(926), r(90)), (z(820), r(91)), (z(814), r(91)), (z(810), r(80)), (z(808), r(73))]
    lathe(m, cap, R_BRASS, cap_bottom=True)
    gem(m, (0.0, r(91) - 1.0 * PX, z(875)), 15 * PX * SLIM / 0.75 * 0.9, 7 * PX)
    return m


# ------------------------------------------------------------------------------------------------ atlas painting
def paint():
    """Colour, normal and metallic-roughness atlases (numpy, row 0 = v 0 as Blender images). Colours sampled from the
    concepts (the pipeline's mood rule then mutes them like the other Teal pieces)."""
    rng = np.random.default_rng(1510 if DAGGER else 1520)
    col = np.zeros((ATLAS, ATLAS, 3))
    height = np.zeros((ATLAS, ATLAS))
    rough = np.full((ATLAS, ATLAS), 0.8)
    metal = np.zeros((ATLAS, ATLAS))
    vv, uu = np.mgrid[0:ATLAS, 0:ATLAS] / float(ATLAS)

    def box(region):
        x0, y0, x1, y1 = (int(round(c * ATLAS)) for c in region)
        return slice(y0, y1), slice(x0, x1)

    def local(region):
        sy, sx = box(region)
        return (uu[sy, sx] - region[0]) / (region[2] - region[0]), (vv[sy, sx] - region[1]) / (region[3] - region[1])

    def noise(shape, scale):
        """Smooth value noise (bilinear upsampled random grid)."""
        g = rng.random((scale + 2, scale + 2))
        ys = np.linspace(0, scale, shape[0])
        xs = np.linspace(0, scale, shape[1])
        y0 = ys.astype(int)
        x0 = xs.astype(int)
        fy = (ys - y0)[:, None]
        fx = (xs - x0)[None, :]
        a = g[y0][:, x0]
        b = g[y0][:, x0 + 1]
        c = g[y0 + 1][:, x0]
        d = g[y0 + 1][:, x0 + 1]
        return (a * (1 - fx) + b * fx) * (1 - fy) + (c * (1 - fx) + d * fx) * fy

    # blade steel: honed edges lighter, the fuller (centre, rows 205-515 of the 56-522 blade) a darker groove
    sy, sx = box(R_BLADE)
    u, v = local(R_BLADE)
    steel = np.array([150.0, 148.0, 145.0])
    edge = np.clip((np.abs(u - 0.5) - 0.36) / 0.14, 0, 1)
    fuller_v = ((522 - 515) / (522 - 56), (522 - 205) / (522 - 56))
    in_fuller = np.clip((v - fuller_v[0]) / 0.04, 0, 1) * np.clip((fuller_v[1] - v) / 0.04, 0, 1)
    groove = np.exp(-((u - 0.5) / 0.05) ** 2) * in_fuller
    mottle = noise(u.shape, 24) * 0.06
    shade = 1.0 + 0.12 * edge - 0.22 * groove + mottle - 0.03
    col[sy, sx] = steel * shade[..., None]
    rough[sy, sx] = 0.42
    metal[sy, sx] = 0.55
    # wood: grain along the shaft (v)
    sy, sx = box(R_WOOD)
    u, v = local(R_WOOD)
    grain = np.zeros_like(u)
    for k in range(9):
        f = rng.uniform(6, 40)
        grain += np.sin(2 * math.pi * (u * f + 0.6 * np.sin(2 * math.pi * v * rng.uniform(0.5, 2.0) + k)) + rng.uniform(0, 6)) / (k + 1.5)
    grain /= np.abs(grain).max()
    col[sy, sx] = np.array([122.0, 86.0, 62.0]) + grain[..., None] * np.array([15.0, 11.0, 8.0])
    height[sy, sx] = grain * 0.15
    rough[sy, sx] = 0.78
    # leather grip: a spiral strap (the concept's diagonal lines), lighter on the strap's crown
    sy, sx = box(R_LEATHER)
    u, v = local(R_LEATHER)
    turns = 9.0
    phase = (v * turns + u) % 1.0
    crown = np.sin(math.pi * phase)
    seam = np.clip(1.0 - np.abs(phase - 0.0) / 0.06, 0, 1) + np.clip(1.0 - np.abs(phase - 1.0) / 0.06, 0, 1)
    leather = np.array([132.0, 92.0, 68.0])
    col[sy, sx] = leather * (0.86 + 0.16 * crown - 0.35 * seam + noise(u.shape, 30) * 0.08)[..., None]
    height[sy, sx] = crown ** 0.6 - seam * 0.5
    rough[sy, sx] = 0.85
    # teal band (dyed leather)
    sy, sx = box(R_TEAL)
    u, v = local(R_TEAL)
    teal = np.array([62.0, 98.0, 102.0]) if DAGGER else np.array([80.0, 114.0, 116.0])
    col[sy, sx] = teal * (0.94 + 0.1 * noise(u.shape, 12))[..., None]
    rough[sy, sx] = 0.8
    # gem: a teal cabochon, lighter towards the dome (u, v centred), a small highlight
    sy, sx = box(R_GEM)
    u, v = local(R_GEM)
    d = np.hypot(u - 0.5, v - 0.5) / 0.45
    hl = np.exp(-(((u - 0.42) / 0.07) ** 2 + ((v - 0.6) / 0.07) ** 2))
    col[sy, sx] = np.array([36.0, 112.0, 116.0]) * (1.25 - 0.55 * np.clip(d, 0, 1))[..., None] + hl[..., None] * np.array([110.0, 120.0, 115.0])
    rough[sy, sx] = 0.25
    metal[sy, sx] = 0.1
    # brass: warm, faint brushed lines and wear
    sy, sx = box(R_BRASS)
    u, v = local(R_BRASS)
    col[sy, sx] = np.array([166.0, 130.0, 78.0]) * (1.0 + 0.04 * np.sin(2 * math.pi * u * 19.0) + 0.08 * (noise(u.shape, 16) - 0.5))[..., None]
    rough[sy, sx] = 0.4
    metal[sy, sx] = 0.6
    # head panel steel: dark, hammered mottle
    sy, sx = box(R_PANEL)
    u, v = local(R_PANEL)
    col[sy, sx] = np.array([108.0, 104.0, 100.0]) * (0.92 + 0.16 * noise(u.shape, 40))[..., None]
    height[sy, sx] = noise(u.shape, 40) * 0.1
    rough[sy, sx] = 0.5
    metal[sy, sx] = 0.5
    # engraved line: a darker brass groove
    sy, sx = box(R_LINE)
    col[sy, sx] = np.array([150.0, 116.0, 66.0])
    rough[sy, sx] = 0.45
    metal[sy, sx] = 0.6

    col = np.clip(col, 0, 255) / 255.0
    gy, gx = np.gradient(height)
    strength = 6.0
    n = np.dstack([-gx * strength, -gy * strength, np.ones_like(height)])
    n /= np.linalg.norm(n, axis=2, keepdims=True)
    normal = n * 0.5 + 0.5
    mr = np.dstack([np.ones_like(rough), rough, metal])
    return col, normal, mr


def image(name, rgb, colour):
    """Saves the painted atlas next to the output GLB as a PNG, loads it back and packs it (a generated image packs black)."""
    img = bpy.data.images.new(name, ATLAS, ATLAS, alpha=False)
    rgba = np.dstack([rgb, np.ones(rgb.shape[:2])]).astype(np.float32)
    img.pixels.foreach_set(rgba.ravel())
    path = os.path.join(os.path.dirname(OUT), name + ".png")
    img.filepath_raw = path
    img.file_format = "PNG"
    img.save()
    bpy.data.images.remove(img)
    img = bpy.data.images.load(path)
    img.colorspace_settings.name = "sRGB" if colour else "Non-Color"
    img.pack()
    return img


def material(col, normal, mr):
    mat = bpy.data.materials.new(TIER)
    mat.use_nodes = True
    nt = mat.node_tree
    bsdf = nt.nodes["Principled BSDF"]
    tc = nt.nodes.new("ShaderNodeTexImage")
    tc.image = image(TIER + "_colour", col, True)
    nt.links.new(tc.outputs["Color"], bsdf.inputs["Base Color"])
    tm = nt.nodes.new("ShaderNodeTexImage")
    tm.image = image(TIER + "_mr", mr, False)
    sep = nt.nodes.new("ShaderNodeSeparateColor")
    nt.links.new(tm.outputs["Color"], sep.inputs["Color"])
    nt.links.new(sep.outputs["Green"], bsdf.inputs["Roughness"])
    nt.links.new(sep.outputs["Blue"], bsdf.inputs["Metallic"])
    tn = nt.nodes.new("ShaderNodeTexImage")
    tn.image = image(TIER + "_normal", normal, False)
    nm = nt.nodes.new("ShaderNodeNormalMap")
    nt.links.new(tn.outputs["Color"], nm.inputs["Color"])
    nt.links.new(nm.outputs["Normal"], bsdf.inputs["Normal"])
    return mat


def main():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    m = build_dagger() if DAGGER else build_hammer()
    me = bpy.data.meshes.new(TIER)
    me.from_pydata(m.v, [], [f[0] for f in m.f])
    uv = me.uv_layers.new(name="UVMap")
    for poly, (_, uvs) in zip(me.polygons, m.f):
        for k in range(poly.loop_total):
            uv.data[poly.loop_start + k].uv = uvs[k]
    me.validate()
    obj = bpy.data.objects.new(TIER, me)
    bpy.context.scene.collection.objects.link(obj)
    bpy.context.view_layer.objects.active = obj
    obj.select_set(True)
    # glTF Y up: Blender +Z (the long axis) -> glTF +Y; Blender X (width) -> glTF X; Blender Y (depth) -> glTF -Z
    bpy.ops.object.shade_smooth_by_angle(angle=0.5)  # round parts smooth; blade edges/fuller and the head's box edges hard
    col, normal, mr = paint()
    obj.data.materials.append(material(col, normal, mr))
    tris = sum(len(p.vertices) - 2 for p in me.polygons)
    bpy.ops.export_scene.gltf(filepath=OUT, export_format="GLB", use_selection=True, export_yup=True, export_image_format="AUTO")
    xs = [v[0] for v in m.v]
    print("WEAPON_LV15 %s: %d triangles, %d vertices, length %.3f, width %.3f source units -> %s" % (TIER, tris, len(me.vertices), max(v[2] for v in m.v), max(xs) - min(xs), OUT))


main()
