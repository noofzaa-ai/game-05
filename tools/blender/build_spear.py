"""Teal Spear (tier 1) and its level-15 look, built from Grok's concept images (Boss 2026-12-10; the 3D bot's hy3d run failed
twice on the long thin shape): art_source/weapons_concepts/spear/spear_{front,left,right}.png and
art_source/weapons_concepts/spear_lv15/spear_lv15_*.png.

  blender --background --factory-startup --python tools/blender/build_spear.py -- <tier: spear | spear_lv15> <out.glb>

Writes a SOURCE model in the hy3d frame the new-weapon pipeline expects (tools/items/build_new_weapon_families.py): glTF Y
up, the long axis +Y from the butt (y = 0), blade width on X (the swing plane), depth on Z, one mesh, one material with
normal + base colour + metallic-roughness maps (painted here as one 1024 atlas, UV per part). Units: concept pixels / 1000
(the concept spear is 976 px from butt to tip); the pipeline scales it to the game length.

Parts (concept front view rows, measured on the 1024 px image, y down):
  blade 24-294   leaf shape, widest 47 px at ~y 200, a centre ridge (the ring's ridge facets meet at 120 deg: a sharp
                 crease the shade-by-angle keeps), thickness 18 px from the side view
  socket 297-366 steel collar (lv15: brass, with a ring at its foot)
  wraps          rust-brown leather 369-417, teal 420-453 (lv15: 369-423 / 426-456)
  shaft 456-990  wood, 25 px (lv15 26 px)
  butt cap       990-1000 dark iron (lv15: 981-1000 brass, two steps)
"""
import math
import os
import sys

import bpy
import numpy as np

args = sys.argv[sys.argv.index("--") + 1:]
TIER, OUT = args[0], args[1]
LV15 = TIER.endswith("lv15")
PX = 1.0 / 1000.0
SIDES = 16
ATLAS = 1024


def z(y_px):
    """Concept image row -> source height above the butt."""
    return (1000.0 - y_px) * PX


# ------------------------------------------------------------------------------------------------ atlas regions (u0, v0, u1, v1)
R_WOOD = (0.00, 0.00, 0.25, 1.00)
R_BLADE = (0.25, 0.00, 0.50, 1.00)
R_SOCKET = (0.50, 0.00, 0.75, 0.25)
R_RUST = (0.50, 0.25, 0.75, 0.50)
R_TEAL = (0.50, 0.50, 0.75, 0.75)
R_CAP = (0.50, 0.75, 0.75, 1.00)
R_BRASS = (0.75, 0.00, 1.00, 0.25)


# ------------------------------------------------------------------------------------------------ geometry
class Mesh:
    def __init__(self):
        self.v = []
        self.f = []  # (vertex ids, uvs)

    def add(self, p):
        self.v.append(tuple(p))
        return len(self.v) - 1

    def quad_grid(self, rows, uv_rows, closed):
        """rows: list of vertex-id rings; uv_rows: matching list of uv lists (one extra uv for the seam when closed)."""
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


def lathe(mesh, profile, region, v_range=None, cap_bottom=False, cap_top=False):
    """profile: [(z, radius)] bottom -> top. UV: u around (0..1 over the region width), v along z within the region."""
    z0, z1 = profile[0][0], profile[-1][0]
    rows, uv_rows = [], []
    for zz, r in profile:
        ring = [mesh.add((r * math.cos(2 * math.pi * i / SIDES), r * math.sin(2 * math.pi * i / SIDES), zz)) for i in range(SIDES)]
        t = (zz - z0) / max(z1 - z0, 1e-9)
        if v_range is not None:
            t = lerp(v_range[0], v_range[1], t)
        rows.append(ring)
        uv_rows.append([region_uv(region, i / SIDES, t) for i in range(SIDES + 1)])
    mesh.quad_grid(rows, uv_rows, True)
    centre_uv = region_uv(region, 0.5, 0.5)
    if cap_bottom:
        c = mesh.add((0.0, 0.0, z0))
        ring = rows[0]
        for i in range(SIDES):
            j = (i + 1) % SIDES
            mesh.f.append(((c, ring[j], ring[i]), (centre_uv, region_uv(region, 0.5 + 0.4 * math.cos(2 * math.pi * j / SIDES), 0.5 + 0.4 * math.sin(2 * math.pi * j / SIDES)),
                                                   region_uv(region, 0.5 + 0.4 * math.cos(2 * math.pi * i / SIDES), 0.5 + 0.4 * math.sin(2 * math.pi * i / SIDES)))))
    if cap_top:
        c = mesh.add((0.0, 0.0, z1))
        ring = rows[-1]
        for i in range(SIDES):
            j = (i + 1) % SIDES
            mesh.f.append(((c, ring[i], ring[j]), (centre_uv, centre_uv, centre_uv)))


# blade: front half-width (px) by row, from the concept front view; half thickness from the side view
BLADE_W = [(24, 0.6), (33, 3.5), (42, 5.5), (54, 7.5), (69, 10.5), (87, 13.5), (108, 16.5), (129, 19.5), (159, 22.5),
           (185, 23.5), (215, 23.5), (234, 21.5), (252, 19.0), (267, 16.0), (285, 12.5), (296, 11.0)]
BLADE_T = [(24, 0.4), (33, 1.3), (54, 2.3), (81, 3.0), (99, 3.5), (117, 3.8), (159, 4.5), (296, 4.8)]
if LV15:  # the level-15 blade is a touch broader (48 px) with the same leaf line
    BLADE_W = [(y, w * (1.03 if 120 < y < 260 else 1.0)) for y, w in BLADE_W]


def interp(table, y):
    ys = [a for a, _ in table]
    vs = [b for _, b in table]
    return float(np.interp(y, ys, vs))


def blade(mesh):
    """A leaf blade: 8-point rings (edge, shoulder, ridge, shoulder, edge, ... back). The ridge facets meet at ~120 deg."""
    rows_y = [24, 28, 33, 42, 54, 69, 87, 108, 129, 159, 185, 215, 234, 252, 267, 285, 296]
    w_max = max(w for _, w in BLADE_W) * PX
    rows, uv_rows = [], []
    for y in reversed(rows_y):  # bottom -> top
        w = interp(BLADE_W, y) * PX
        t = interp(BLADE_T, y) * PX
        s = 0.32  # shoulder at 32% of the half width
        pts = [(w, 0.0), (s * w, 0.0, 0.55), (0.0, 1.0), (-s * w, 0.0, 0.55), (-w, 0.0), (-s * w, 0.0, -0.55), (0.0, -1.0), (s * w, 0.0, -0.55)]
        ring_xyz = []
        for p in pts:
            if len(p) == 3:
                ring_xyz.append((p[0], p[2] * t, z(y)))
            elif p == (0.0, 1.0) or p == (0.0, -1.0):
                ring_xyz.append((0.0, p[1] * t, z(y)))
            else:
                ring_xyz.append((p[0], 0.0, z(y)))
        ring = [mesh.add(q) for q in ring_xyz]
        v = (z(y) - z(296)) / (z(24) - z(296))
        uvs = [region_uv(R_BLADE, 0.5 + 0.5 * q[0] / w_max, v) for q in ring_xyz]
        uvs.append(uvs[0])
        rows.append(ring)
        uv_rows.append(uvs)
    mesh.quad_grid(rows, uv_rows, True)
    # the tip: one point
    tip = mesh.add((0.0, 0.0, z(21)))
    top = rows[-1]
    for i in range(8):
        j = (i + 1) % 8
        mesh.f.append(((top[i], top[j], tip), (uv_rows[-1][i], uv_rows[-1][i + 1], region_uv(R_BLADE, 0.5, 1.0))))
    # the base: closed (it sits in the socket's mouth)
    base = mesh.add((0.0, 0.0, z(296)))
    bot = rows[0]
    for i in range(8):
        j = (i + 1) % 8
        mesh.f.append(((bot[j], bot[i], base), (uv_rows[0][i + 1], uv_rows[0][i], region_uv(R_BLADE, 0.5, 0.0))))


def build():
    m = Mesh()
    blade(m)
    metal = R_BRASS if LV15 else R_SOCKET
    r = lambda px: px * 0.5 * PX  # noqa: E731  concept width (px) -> radius
    # socket: a slight neck at the blade, a rim, then the collar
    sock = [(z(366), r(29.5)), (z(360), r(30.5)), (z(352), r(30.0)), (z(304), r(29.5)), (z(299), r(28.5)), (z(295.5), r(24.0)), (z(294.5), r(20.0))]
    if LV15:  # brass collar with a ring at its foot (357-366)
        sock = [(z(368), r(31.0)), (z(364), r(32.5)), (z(358), r(32.5)), (z(355), r(30.0)), (z(304), r(30.0)), (z(299), r(29.0)), (z(295.5), r(24.0)), (z(294.5), r(20.0))]
    lathe(m, sock, metal, cap_top=True)
    # leather wraps: a slight bulge per band
    rust_top, rust_bot = (369, 423) if LV15 else (369, 417)
    teal_top, teal_bot = (426, 456) if LV15 else (420, 453)
    lathe(m, [(z(rust_bot), r(28.0)), (z(rust_bot - 2), r(30.5)), (z(rust_top + 2), r(30.5)), (z(rust_top), r(28.0))], R_RUST)
    lathe(m, [(z(teal_bot), r(27.5)), (z(teal_bot - 2), r(30.0)), (z(teal_top + 2), r(30.0)), (z(teal_top), r(27.5))], R_TEAL)
    # the shaft, from under the cap up into the socket (the wraps and the collar cover it)
    shaft_w = 26.0 if LV15 else 25.0
    cap_top = 981 if LV15 else 990
    lathe(m, [(z(cap_top + 1), r(shaft_w)), (z(800), r(shaft_w)), (z(760), r(shaft_w)), (z(620), r(shaft_w)), (z(teal_bot - 1), r(shaft_w)), (z(rust_top + 1), r(shaft_w)), (z(330), r(shaft_w))], R_WOOD)  # runs up inside the socket: no gap under the collar
    # butt cap
    if LV15:
        cap = [(z(1000), r(26.0)), (z(998.5), r(31.5)), (z(993), r(33.0)), (z(989), r(30.5)), (z(986), r(31.5)), (z(982), r(30.0)), (z(980), r(shaft_w))]
        lathe(m, cap, R_BRASS, cap_bottom=True)
    else:
        cap = [(z(1000), r(21.0)), (z(998.5), r(26.0)), (z(995), r(27.5)), (z(990.5), r(27.0)), (z(989), r(shaft_w))]
        lathe(m, cap, R_CAP, cap_bottom=True)
    return m


# ------------------------------------------------------------------------------------------------ atlas painting
def paint():
    """Colour, normal and metallic-roughness atlases (numpy, row 0 = v 0 as Blender images)."""
    rng = np.random.default_rng(1210 if not LV15 else 1215)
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

    # wood: grain runs along the shaft (v); streaks vary across u, slow drift along v
    sy, sx = box(R_WOOD)
    u, v = local(R_WOOD)
    grain = np.zeros_like(u)
    for k in range(9):
        f = rng.uniform(6, 40)
        grain += np.sin(2 * math.pi * (u * f + 0.6 * np.sin(2 * math.pi * v * rng.uniform(0.5, 2.0) + k)) + rng.uniform(0, 6)) / (k + 1.5)
    grain /= np.abs(grain).max()
    wood = np.array([118.0, 86.0, 62.0]) if LV15 else np.array([132.0, 98.0, 70.0])
    col[sy, sx] = wood + grain[..., None] * np.array([14.0, 11.0, 8.0])
    height[sy, sx] = grain * 0.15
    rough[sy, sx] = 0.78
    # blade steel: honed edges a touch lighter, a bright line on the ridge (u = 0.5)
    sy, sx = box(R_BLADE)
    u, v = local(R_BLADE)
    steel = np.array([160.0, 160.0, 157.0]) if LV15 else np.array([152.0, 152.0, 149.0])
    ridge = np.exp(-((u - 0.5) / 0.025) ** 2)
    edge = np.clip((np.abs(u - 0.5) - 0.38) / 0.12, 0, 1)
    shade = 1.0 + 0.24 * ridge + 0.08 * edge - 0.04 * np.clip(1 - v * 4, 0, 1)
    col[sy, sx] = steel * shade[..., None]
    rough[sy, sx] = 0.45
    metal[sy, sx] = 0.55
    # steel socket: a lighter rim at the top, faint brushed lines
    sy, sx = box(R_SOCKET)
    u, v = local(R_SOCKET)
    brushed = 1.0 + 0.03 * np.sin(2 * math.pi * u * 23.0)
    rim = np.clip((v - 0.9) / 0.1, 0, 1) * 0.12 + np.clip((0.06 - v) / 0.06, 0, 1) * 0.08
    col[sy, sx] = np.array([130.0, 129.0, 127.0]) * (brushed + rim)[..., None]
    rough[sy, sx] = 0.45
    metal[sy, sx] = 0.55
    # brass (level 15 socket, ring and cap)
    sy, sx = box(R_BRASS)
    u, v = local(R_BRASS)
    col[sy, sx] = np.array([176.0, 142.0, 88.0]) * (1.0 + 0.04 * np.sin(2 * math.pi * u * 19.0))[..., None]
    rough[sy, sx] = 0.4
    metal[sy, sx] = 0.6

    # cord wraps: a spiral (one turn per region width) of N cords, dark grooves between them
    def wrap(region, base, dark, turns):
        sy, sx = box(region)
        u, v = local(region)
        phase = (v * turns + u) % 1.0
        cord = np.sin(math.pi * phase)  # 0 in the groove, 1 on top of the cord
        jitter = 1.0 + 0.05 * np.sin(2 * math.pi * (u * 3 + v * turns * 0.5))
        col[sy, sx] = (dark + (base - dark) * np.clip(cord * 1.4, 0, 1)[..., None]) * jitter[..., None]
        height[sy, sx] = cord ** 0.6
        rough[sy, sx] = 0.85

    wrap(R_RUST, np.array([128.0, 80.0, 56.0]), np.array([78.0, 44.0, 30.0]), 10 if LV15 else 9)
    wrap(R_TEAL, np.array([82.0, 124.0, 132.0]), np.array([40.0, 72.0, 80.0]), 7)
    # tier-1 butt cap: dark iron
    sy, sx = box(R_CAP)
    col[sy, sx] = np.array([92.0, 82.0, 72.0])
    rough[sy, sx] = 0.6
    metal[sy, sx] = 0.3

    col = np.clip(col, 0, 255) / 255.0
    # normals from the height map (tangent space: +x = +u, +y = +v; rows are v)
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
    mat = bpy.data.materials.new("spear")
    mat.use_nodes = True
    nt = mat.node_tree
    bsdf = nt.nodes["Principled BSDF"]
    tc = nt.nodes.new("ShaderNodeTexImage")
    tc.image = image("spear_colour", col, True)
    nt.links.new(tc.outputs["Color"], bsdf.inputs["Base Color"])
    tm = nt.nodes.new("ShaderNodeTexImage")
    tm.image = image("spear_mr", mr, False)
    sep = nt.nodes.new("ShaderNodeSeparateColor")
    nt.links.new(tm.outputs["Color"], sep.inputs["Color"])
    nt.links.new(sep.outputs["Green"], bsdf.inputs["Roughness"])
    nt.links.new(sep.outputs["Blue"], bsdf.inputs["Metallic"])
    tn = nt.nodes.new("ShaderNodeTexImage")
    tn.image = image("spear_normal", normal, False)
    nm = nt.nodes.new("ShaderNodeNormalMap")
    nt.links.new(tn.outputs["Color"], nm.inputs["Color"])
    nt.links.new(nm.outputs["Normal"], bsdf.inputs["Normal"])
    return mat


def main():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    m = build()
    me = bpy.data.meshes.new(TIER)
    me.from_pydata(m.v, [], [f[0] for f in m.f])
    uv = me.uv_layers.new(name="UVMap")
    li = 0
    for poly, (_, uvs) in zip(me.polygons, m.f):
        for k in range(poly.loop_total):
            uv.data[poly.loop_start + k].uv = uvs[k]
        li += poly.loop_total
    me.validate()
    obj = bpy.data.objects.new(TIER, me)
    bpy.context.scene.collection.objects.link(obj)
    bpy.context.view_layer.objects.active = obj
    obj.select_set(True)
    # glTF Y up: Blender +Z (the long axis) -> glTF +Y; Blender X (blade width) -> glTF X; Blender Y (depth) -> glTF -Z
    bpy.ops.object.shade_smooth_by_angle(angle=0.45)  # 16-sided rings stay smooth (22.5 deg), the blade ridge (~32 deg) stays a crease
    col, normal, mr = paint()
    obj.data.materials.append(material(col, normal, mr))
    tris = sum(len(p.vertices) - 2 for p in me.polygons)
    bpy.ops.export_scene.gltf(filepath=OUT, export_format="GLB", use_selection=True, export_yup=True, export_image_format="AUTO")
    print("SPEAR %s: %d triangles, %d vertices, length %.3f source units -> %s" % (TIER, tris, len(me.vertices), max(v[2] for v in m.v), OUT))


main()
