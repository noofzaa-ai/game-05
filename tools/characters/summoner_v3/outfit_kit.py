"""Summoner v3 outfit kit (Boss 2026-12-14): recut + recolour Studio pieces, and new pieces skinned to the Studio rig.

Recut pieces: whole Studio gear meshes copied byte for byte (positions, normals, UVs, joints, weights, the 102-joint skin)
with tools/characters/build_summoner_outfit.py cut(); only the base-colour atlas is recoloured, per piece (its UV area),
so one file can hold pieces of different colours. The rig of every output is checked against the class bodies.

New pieces (capes, epaulettes, sash, socks, satchel, ...): modelled here in the Studio mesh (bind) space (metres x 0.5 of
GLB units: +x = the character's left, +y up, +z front) and skinned by WEIGHT TRANSFER from the donor Base_Body: each vertex
takes the barycentric blend of the weights at the closest point of the body surface, optionally restricted to body
triangles whose vertices are all driven by allowed bones (a cape does not pick up arm or leg weights). Body shells copy
Base_Body triangles and their weights exactly (knee skin, socks, shoes: they deform exactly like the body).
"""
import io
import math
import os
import sys

import numpy as np
from PIL import Image

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
sys.path.insert(0, os.path.dirname(HERE))
import glb_rig  # noqa: E402
from build_summoner_outfit import cut, base_image, jpeg, hsv_arrays, hsv_to_rgb, smooth, uv_mask, meshed  # noqa: E402
from split_studio05_hair import read_glb, write_glb, rig_hash  # noqa: E402

GEAR = os.path.join(glb_rig.ROOT, "art", "characters", "studio05", "v1111", "outfits")


class Body:
    def __init__(self):
        js, b = read_glb(glb_rig.BODY)
        self.names = glb_rig.joint_names(js)
        a = glb_rig.mesh_arrays(js, b, "Base_Body")
        self.pos = a["POSITION"].astype(np.float64)
        self.idx = a["indices"].reshape(-1, 3)
        n = len(self.pos)
        W = np.zeros((n, len(self.names)))
        for k in range(4):
            np.add.at(W, (np.arange(n), a["JOINTS_0"][:, k]), a["WEIGHTS_0"][:, k])
        self.W = W  # dense vertex x joint weights
        self.dom = W.argmax(1)
        fn = np.cross(self.pos[self.idx[:, 1]] - self.pos[self.idx[:, 0]], self.pos[self.idx[:, 2]] - self.pos[self.idx[:, 0]])
        vn = np.zeros_like(self.pos)
        for k in range(3):
            np.add.at(vn, self.idx[:, k], fn)
        self.vn = vn / np.maximum(np.linalg.norm(vn, axis=1, keepdims=True), 1e-12)
        self.binds = glb_rig.bind_positions(js, b)

    def jid(self, name):
        return self.names.index(name if name.startswith("mixamorig:") or name.startswith("hair_") else "mixamorig:" + name)

    def tri_mask(self, bones):
        if bones is None:
            return np.ones(len(self.idx), bool)
        allowed = {self.jid(b) for b in bones}
        ok = np.array([d in allowed for d in self.dom])
        return ok[self.idx].all(1)

    def transfer(self, pts, bones=None, max_influences=4):
        """Weights for points (N x 3) from the closest body surface point (triangles of `bones` only)."""
        tri = self.idx[self.tri_mask(bones)]
        A, B, Cc = self.pos[tri[:, 0]], self.pos[tri[:, 1]], self.pos[tri[:, 2]]
        out_j = np.zeros((len(pts), 4), np.int64)
        out_w = np.zeros((len(pts), 4))
        for i, p in enumerate(np.asarray(pts, np.float64)):
            q, bc = _closest(p, A, B, Cc)
            k = np.argmin(((q - p) ** 2).sum(1))
            w = bc[k] @ self.W[tri[k]]
            top = np.argsort(-w)[:max_influences]
            ww = w[top]
            ww = ww / ww.sum()
            out_j[i, :len(top)] = top
            out_w[i, :len(top)] = ww
        return out_j, out_w

    def rigid(self, n, bone):
        J = np.full((n, 4), self.jid(bone))
        W = np.zeros((n, 4))
        W[:, 0] = 1.0
        return J, W

    def shell(self, select, offset=0.0, smooth_normals=True):
        """Base_Body triangles where select(centroid, dominant bone name of each corner) is True, pushed out along the
        vertex normals by `offset` metres; weights copied exactly. Returns pos, idx, J, W."""
        keep = []
        for t, tri in enumerate(self.idx):
            cen = self.pos[tri].mean(0)
            if select(cen, [self.names[self.dom[v]] for v in tri]):
                keep.append(t)
        tris = self.idx[keep]
        used = np.unique(tris)
        remap = -np.ones(len(self.pos), np.int64)
        remap[used] = np.arange(len(used))
        pos = self.pos[used] + self.vn[used] * offset
        W = self.W[used]
        J = np.argsort(-W, axis=1)[:, :4]
        Wt = np.take_along_axis(W, J, 1)
        Wt /= Wt.sum(1, keepdims=True)
        return pos, remap[tris], J, Wt


def _closest(p, A, B, Cc):
    """Closest points of p on triangles (vectorised, Ericson), and their barycentric coordinates."""
    ab, ac, ap = B - A, Cc - A, p - A
    d1, d2 = (ab * ap).sum(1), (ac * ap).sum(1)
    bp = p - B
    d3, d4 = (ab * bp).sum(1), (ac * bp).sum(1)
    cp = p - Cc
    d5, d6 = (ab * cp).sum(1), (ac * cp).sum(1)
    va = d3 * d6 - d5 * d4
    vb = d5 * d2 - d1 * d6
    vc = d1 * d4 - d3 * d2
    denom = va + vb + vc
    denom = np.where(np.abs(denom) < 1e-18, 1e-18, denom)
    v = vb / denom
    w = vc / denom
    bc = np.stack([1 - v - w, v, w], 1)
    # region tests (vertex / edge regions)
    def setr(mask, b):
        bc[mask] = b[mask] if b.ndim == 2 else b
    m = (d1 <= 0) & (d2 <= 0)
    bc[m] = [1, 0, 0]
    m2 = (d3 >= 0) & (d4 <= d3) & ~m
    bc[m2] = [0, 1, 0]
    m3 = (d6 >= 0) & (d5 <= d6) & ~m & ~m2
    bc[m3] = [0, 0, 1]
    done = m | m2 | m3
    m4 = (vc <= 0) & (d1 >= 0) & (d3 <= 0) & ~done
    t = d1 / np.where(np.abs(d1 - d3) < 1e-18, 1e-18, d1 - d3)
    bc[m4] = np.stack([1 - t, t, np.zeros_like(t)], 1)[m4]
    done |= m4
    m5 = (vb <= 0) & (d2 >= 0) & (d6 <= 0) & ~done
    t = d2 / np.where(np.abs(d2 - d6) < 1e-18, 1e-18, d2 - d6)
    bc[m5] = np.stack([1 - t, np.zeros_like(t), t], 1)[m5]
    done |= m5
    m6 = (va <= 0) & ((d4 - d3) >= 0) & ((d5 - d6) >= 0) & ~done
    t = (d4 - d3) / np.where(np.abs((d4 - d3) + (d5 - d6)) < 1e-18, 1e-18, (d4 - d3) + (d5 - d6))
    bc[m6] = np.stack([np.zeros_like(t), 1 - t, t], 1)[m6]
    q = bc[:, :1] * A + bc[:, 1:2] * B + bc[:, 2:3] * Cc
    return q, bc


# ------------------------------------------------------------------------------------------ geometry builders

class Geo:
    """Indexed triangles + per-vertex colour (0..1 grey or rgb) collected per material."""

    def __init__(self):
        self.pos, self.idx = [], []
        self.n = 0

    def add(self, pos, idx):
        pos = np.asarray(pos, np.float64)
        self.pos.append(pos)
        self.idx.append(np.asarray(idx, np.int64).reshape(-1, 3) + self.n)
        self.n += len(pos)
        return self

    def arrays(self):
        pos = np.vstack(self.pos)
        idx = np.vstack(self.idx)
        return pos, idx


def normals(pos, idx):
    nor = np.zeros_like(pos)
    fn = np.cross(pos[idx[:, 1]] - pos[idx[:, 0]], pos[idx[:, 2]] - pos[idx[:, 0]])
    for k in range(3):
        np.add.at(nor, idx[:, k], fn)
    return nor / np.maximum(np.linalg.norm(nor, axis=1, keepdims=True), 1e-12)


def grid(rows, cols, at, closed=False):
    """A quad grid surface: at(u, v) -> point, u in 0..1 over cols (closed = wraps), v in 0..1 over rows."""
    cu = cols if closed else cols + 1
    pts = [at((c / cols), r / rows) for r in range(rows + 1) for c in range(cu)]
    idx = []
    for r in range(rows):
        for c in range(cols):
            c2 = (c + 1) % cu if closed else c + 1
            a, b, d, e = r * cu + c, r * cu + c2, (r + 1) * cu + c, (r + 1) * cu + c2
            idx += [[a, d, e], [a, e, b]]
    return np.array(pts), np.array(idx)


def thicken(pos, idx, t):
    """A closed slab from an open surface: the surface, a copy offset by -t along the normals (flipped), and the rim."""
    nor = normals(pos, idx)
    back = pos - nor * t
    n = len(pos)
    P = np.vstack([pos, back])
    I = [idx, idx[:, ::-1] + n]
    # boundary edges
    edges = {}
    for tri in idx:
        for a, b in ((tri[0], tri[1]), (tri[1], tri[2]), (tri[2], tri[0])):
            key = (min(a, b), max(a, b))
            edges[key] = edges.get(key, 0) + 1
            edges.setdefault(("dir", key), (a, b))
    rim = []
    for key, cnt in list(edges.items()):
        if key[0] == "dir" or cnt != 1:
            continue
        a, b = edges[("dir", key)]
        rim += [[b, a, a + n], [b, a + n, b + n]]
    if rim:
        I.append(np.array(rim))
    return P, np.vstack(I)


def box(centre, size, axes=None):
    """A box (8 verts, 12 tris). axes = 3x3 rows (x, y, z directions)."""
    c = np.asarray(centre, np.float64)
    ax = np.eye(3) if axes is None else np.asarray(axes, np.float64)
    h = np.asarray(size, np.float64) / 2
    pts = []
    for sx in (-1, 1):
        for sy in (-1, 1):
            for sz in (-1, 1):
                pts.append(c + ax[0] * sx * h[0] + ax[1] * sy * h[1] + ax[2] * sz * h[2])
    idx = [[0, 1, 3], [0, 3, 2], [4, 6, 7], [4, 7, 5], [0, 4, 5], [0, 5, 1], [2, 3, 7], [2, 7, 6], [0, 2, 6], [0, 6, 4],
           [1, 5, 7], [1, 7, 3]]
    return np.array(pts), np.array(idx)


def tube(path, radius, sides=6, cap=True):
    """A tube along a polyline; radius may be a list per point."""
    path = np.asarray(path, np.float64)
    r = np.broadcast_to(np.asarray(radius, np.float64), (len(path),))
    tang = np.gradient(path, axis=0)
    tang /= np.linalg.norm(tang, axis=1, keepdims=True)
    ref = np.array([0.0, 0.0, 1.0]) if abs(tang[0][2]) < 0.9 else np.array([1.0, 0.0, 0.0])
    pts = []
    for i, p in enumerate(path):
        u = np.cross(tang[i], ref)
        u /= np.linalg.norm(u)
        v = np.cross(tang[i], u)
        for s in range(sides):
            a = 2 * math.pi * s / sides
            pts.append(p + (u * math.cos(a) + v * math.sin(a)) * r[i])
    idx = []
    for i in range(len(path) - 1):
        for s in range(sides):
            a, b = i * sides + s, i * sides + (s + 1) % sides
            idx += [[a, b, b + sides], [a, b + sides, a + sides]]
    if cap:
        n = len(pts)
        pts += [path[0], path[-1]]
        for s in range(sides):
            idx.append([n, (s + 1) % sides, s])
            e = (len(path) - 1) * sides
            idx.append([n + 1, e + s, e + (s + 1) % sides])
    return np.array(pts), np.array(idx)


def piece(name, parts):
    """parts = [(material dict, pos, idx, J, W)] -> write_pieces piece."""
    prims = []
    for mat, pos, idx, J, W in parts:
        prims.append({"material": mat, "pos": pos, "nor": normals(pos, idx), "joints": J, "weights": W, "indices": idx})
    return {"name": name, "primitives": prims}


def mat(name, colour):
    return {"name": name, "color": colour, "double": True}


# ------------------------------------------------------------------------------------------ recut + recolour

def recolour_pieces(img, js, binary, rules):
    """rules = [(mesh names, fn(rgb, h, s, v, deg) -> rgb)]: each fn applied inside those meshes' UV area."""
    rgb, h, s, v = hsv_arrays(img)
    deg = h * 360.0
    out = rgb.copy()
    for names, fn in rules:
        m = uv_mask(js, binary, names, img.size)[..., None]
        out = out * (1 - m) + np.clip(fn(rgb, h, s, v, deg), 0, 1) * m
    return Image.fromarray((np.clip(out, 0, 1) * 255 + 0.5).astype(np.uint8))


def hue_to(target_hex, sat=None, val=1.0, select=None, keep_warm=True, lift=0.0):
    """Recolour fn: cloth pixels (select(rgb,h,s,v,deg) -> 0..1, default: everything not warm leather/gold) take the
    target hue/saturation; value follows the source shading scaled to the target's value."""
    t = np.array([int(target_hex.lstrip("#")[i:i + 2], 16) / 255.0 for i in (0, 2, 4)])
    import colorsys
    th, ts, tv = colorsys.rgb_to_hsv(*t)

    def fn(rgb, h, s, v, deg):
        if select is not None:
            m = select(rgb, h, s, v, deg)
        elif keep_warm:
            warm = smooth(s, 0.22, 0.34) * smooth(deg, 12, 20) * (1 - smooth(deg, 62, 72))
            m = 1 - warm
        else:
            m = np.ones_like(v)
        ref = np.percentile(v, 75) + 1e-6
        nv = np.clip(v / ref * tv * val + lift, 0, 1)
        new = hsv_to_rgb(np.full_like(h, th), np.full_like(h, ts if sat is None else sat), nv)
        return rgb * (1 - m[..., None]) + new * m[..., None]
    return fn


def warm_to(target_hex, val=1.0):
    """Recolour fn for the warm leather / gold pixels only (hue 12-72, saturated)."""
    base = hue_to(target_hex, val=val, keep_warm=False)

    def fn(rgb, h, s, v, deg):
        warm = smooth(s, 0.22, 0.34) * smooth(deg, 12, 20) * (1 - smooth(deg, 62, 72))
        new = base(rgb, h, s, v, deg)
        return rgb * (1 - warm[..., None]) + new * warm[..., None]
    return fn


def chain(*fns):
    def fn(rgb, h, s, v, deg):
        out = rgb
        for f in fns:
            out = f(out, *hsv_arrays(Image.fromarray((np.clip(out, 0, 1) * 255).astype(np.uint8)))[1:], None) if False else f(out, h, s, v, deg)
        return out
    return fn


def recut(src, keep, rules, out_path, material_name):
    """Writes a recut + recoloured copy of a Studio gear file (bytes of every kept mesh unchanged; checked)."""
    js, binary = read_glb(os.path.join(GEAR, src))
    body_js, body_b = read_glb(glb_rig.BODY)
    assert rig_hash(js, binary) == rig_hash(body_js, body_b)
    img = recolour_pieces(base_image(js, binary).convert("RGB"), js, binary, rules)
    nj, nb = cut(js, binary, keep, jpeg(img), material_name)
    write_glb(out_path, nj, nb)
    rj, rb = read_glb(out_path)
    assert rig_hash(rj, rb) == rig_hash(body_js, body_b)
    from split_studio05_hair import accessor_bytes
    src_meshes = meshed(js)
    tris = {}
    for name, node in meshed(rj).items():
        for pa, pb in zip(rj["meshes"][node["mesh"]]["primitives"], js["meshes"][src_meshes[name]["mesh"]]["primitives"]):
            for k in pa["attributes"]:
                assert accessor_bytes(rj, rb, pa["attributes"][k]) == accessor_bytes(js, binary, pb["attributes"][k])
        tris[name] = sum(rj["accessors"][p["indices"]]["count"] // 3 for p in rj["meshes"][node["mesh"]]["primitives"])
    return tris, img


def trim(js, binary, mesh_name, keep_tri):
    """Recut inside one Studio mesh: drops the triangles for which keep_tri(corner positions 3x3, bind space) is False.
    Vertex data (positions, normals, UVs, joints, weights) is untouched; only a new index list is appended."""
    import json as _json
    from split_studio05_hair import accessor_bytes
    js = _json.loads(_json.dumps(js))
    node = meshed(js)[mesh_name]
    for prim in js["meshes"][node["mesh"]]["primitives"]:
        pos = np.frombuffer(accessor_bytes(js, binary, prim["attributes"]["POSITION"]), np.float32).reshape(-1, 3)
        acc = js["accessors"][prim["indices"]]
        idx = np.frombuffer(accessor_bytes(js, binary, prim["indices"]),
                            {5123: np.uint16, 5125: np.uint32}[acc["componentType"]]).reshape(-1, 3)
        keep = np.array([keep_tri(pos[t]) for t in idx])  # mesh space = bind space of the skin (same as Base_Body)
        new = np.ascontiguousarray(idx[keep]).astype(np.uint32)
        pad = -len(binary) % 4
        binary = binary + b"\0" * pad
        js["bufferViews"].append({"buffer": 0, "byteOffset": len(binary), "byteLength": new.nbytes, "target": 34963})
        binary = binary + new.tobytes()
        js["accessors"].append({"bufferView": len(js["bufferViews"]) - 1, "componentType": 5125, "count": int(new.size),
                                "type": "SCALAR"})
        prim["indices"] = len(js["accessors"]) - 1
    js["buffers"][0]["byteLength"] = len(binary)
    return js, binary


def recut_trimmed(src, keep, trims, rules, out_path, material_name):
    """recut() with triangle trims: trims = {mesh name: keep_tri(corners)}."""
    js, binary = read_glb(os.path.join(GEAR, src))
    body_js, body_b = read_glb(glb_rig.BODY)
    assert rig_hash(js, binary) == rig_hash(body_js, body_b)
    img = recolour_pieces(base_image(js, binary).convert("RGB"), js, binary, rules)
    tj, tb = js, binary
    for name, fn in trims.items():
        tj, tb = trim(tj, tb, name, fn)
    nj, nb = cut(tj, tb, keep, jpeg(img), material_name)
    write_glb(out_path, nj, nb)
    rj, rb = read_glb(out_path)
    assert rig_hash(rj, rb) == rig_hash(body_js, body_b)
    from split_studio05_hair import accessor_bytes
    src_meshes = meshed(js)
    tris = {}
    for name, node in meshed(rj).items():
        for pa, pb in zip(rj["meshes"][node["mesh"]]["primitives"], js["meshes"][src_meshes[name]["mesh"]]["primitives"]):
            for k in pa["attributes"]:
                assert accessor_bytes(rj, rb, pa["attributes"][k]) == accessor_bytes(js, binary, pb["attributes"][k]), (name, k)
        tris[name] = sum(rj["accessors"][p["indices"]]["count"] // 3 for p in rj["meshes"][node["mesh"]]["primitives"])
    return tris, img


def studio_positions(src, names):
    """Bind-space vertex positions of Studio gear meshes (for placing new pieces on their surface)."""
    js, binary = read_glb(os.path.join(GEAR, src))
    return np.vstack([glb_rig.mesh_arrays(js, binary, n)["POSITION"] for n in names]).astype(np.float64)


def surface(P, x, y, side=1.0, r=0.005):
    """The outermost z (side +1 = front, -1 = back) of points P near (x, y); falls back to a wider radius."""
    for rr in (r, r * 2, r * 4):
        m = (np.abs(P[:, 0] - x) < rr) & (np.abs(P[:, 1] - y) < rr)
        if m.any():
            return float(P[m, 2].max() if side > 0 else P[m, 2].min())
    return 0.0


def ribbon(path, width, out_dirs, thick=0.0012):
    """A flat band along `path` (N x 3), `width` wide, lying across out_dirs (N x 3, the surface normals): a slab."""
    path = np.asarray(path, np.float64)
    out = np.asarray(out_dirs, np.float64)
    tang = np.gradient(path, axis=0)
    tang /= np.linalg.norm(tang, axis=1, keepdims=True)
    side = np.cross(tang, out)
    side /= np.maximum(np.linalg.norm(side, axis=1, keepdims=True), 1e-9)
    w = np.broadcast_to(np.asarray(width, np.float64), (len(path),))
    pts = np.vstack([path - side * w[:, None] / 2, path + side * w[:, None] / 2])
    n = len(path)
    idx = []
    for i in range(n - 1):
        idx += [[i, i + 1, n + i + 1], [i, n + i + 1, n + i]]
    return thicken(pts, np.array(idx), thick)


def split_cloth(select, dark_hex, light_hex, split=0.5, soft=0.08, val=1.0):
    """Recolour fn: selected pixels take dark_hex below the value split, light_hex above it (shading kept)."""
    dark = hue_to(dark_hex, val=val, select=lambda *a: np.ones_like(a[3]))
    light = hue_to(light_hex, val=val, select=lambda *a: np.ones_like(a[3]))

    def fn(rgb, h, s, v, deg):
        m = select(rgb, h, s, v, deg)
        ref = np.percentile(v[m > 0.5], 60) if (m > 0.5).any() else 0.5
        t = smooth(v / max(ref, 1e-6), split - soft, split + soft)
        new = dark(rgb, h, s, v, deg) * (1 - t[..., None]) + light(rgb, h, s, v, deg) * t[..., None]
        return rgb * (1 - m[..., None]) + new * m[..., None]
    return fn


def mirror_piece(src, name, out_name):
    """A Studio piece mirrored to the other side (x -> -x, Left <-> Right joints, triangle winding flipped): for a
    one-sided piece (the Longbow left bracer -> a right bracer). Returns (pos, idx, J, W, uv) in bind space."""
    js, binary = read_glb(os.path.join(GEAR, src))
    a = glb_rig.mesh_arrays(js, binary, name)
    names = glb_rig.joint_names(js)
    swap = {}
    for i, n in enumerate(names):
        m = n.replace("Left", "@").replace("Right", "Left").replace("@", "Right")
        swap[i] = names.index(m) if m in names else i
    pos = a["POSITION"].astype(np.float64) * [-1, 1, 1]
    J = np.vectorize(swap.get)(a["JOINTS_0"])
    return pos, a["indices"].reshape(-1, 3)[:, ::-1], J, a["WEIGHTS_0"].astype(np.float64)


def studio_weighted(src, names):
    """Bind-space positions + joints/weights of Studio gear meshes (the same 102-joint list as the body)."""
    js, binary = read_glb(os.path.join(GEAR, src))
    P, J, W = [], [], []
    for n in names:
        a = glb_rig.mesh_arrays(js, binary, n)
        P.append(a["POSITION"].astype(np.float64))
        J.append(a["JOINTS_0"])
        W.append(a["WEIGHTS_0"].astype(np.float64))
    return np.vstack(P), np.vstack(J), np.vstack(W)


def transfer_from(pts, src, k=4):
    """Weights for pts from the k nearest vertices of a skinned source (P, J, W), inverse-distance blended: a band that
    covers a garment's edge moves exactly like that edge."""
    P, J, W = src
    n_j = int(J.max()) + 1
    out_j = np.zeros((len(pts), 4), np.int64)
    out_w = np.zeros((len(pts), 4))
    for i, p in enumerate(np.asarray(pts, np.float64)):
        d = np.linalg.norm(P - p, axis=1)
        near = np.argsort(d)[:k]
        f = 1.0 / np.maximum(d[near], 1e-5) ** 2
        f /= f.sum()
        dense = np.zeros(n_j)
        for v, fv in zip(near, f):
            np.add.at(dense, J[v], W[v] * fv)
        top = np.argsort(-dense)[:4]
        ww = dense[top] / dense[top].sum()
        out_j[i] = top
        out_w[i] = ww
    return out_j, out_w


def loft(rings, sides=12):
    """A tube through elliptical rings [(y, cx, cz, rx, rz)] (open ends), quads between consecutive rings."""
    pts = []
    for y, cx, cz, rx, rz in rings:
        for s in range(sides):
            a = 2 * math.pi * s / sides
            pts.append((cx + math.sin(a) * rx, y, cz + math.cos(a) * rz))
    idx = []
    for r in range(len(rings) - 1):
        for s in range(sides):
            a, b = r * sides + s, r * sides + (s + 1) % sides
            idx += [[a, b + sides, b], [a, a + sides, b + sides]]
    return np.array(pts, np.float64), np.array(idx)


def hem_band(P, centre_xz, y0, y1, select=None, sides=20, pad=0.0012, window=30.0, flare=0.0006, thick=0.0012):
    """A clean band (y0..y1) hugging the outside of the garment points P near that height: per-angle outermost radius
    (max over a +-window degree sector, smoothed) plus pad. Covers a ragged cut edge. Returns pos, idx."""
    cx, cz = centre_xz
    m = (P[:, 1] > y0 - 0.004) & (P[:, 1] < y1 + 0.004)
    if select is not None:
        m &= select(P)
    Q = P[m]
    ang = np.degrees(np.arctan2(Q[:, 0] - cx, Q[:, 2] - cz))
    rad = np.hypot(Q[:, 0] - cx, Q[:, 2] - cz)
    radii = []
    for s in range(sides):
        a = -180 + 360.0 * s / sides
        diff = np.abs((ang - a + 180) % 360 - 180)
        sel = diff < window
        radii.append(rad[sel].max() if sel.any() else (rad.max() if len(rad) else 0.01))
    radii = np.array(radii)
    radii = (np.roll(radii, 1) + 2 * radii + np.roll(radii, -1)) / 4.0
    pts = []
    for y, extra in ((y1, 0.0), (y0, flare)):
        for s in range(sides):
            a = math.radians(-180 + 360.0 * s / sides)
            r = radii[s] + pad + extra
            pts.append((cx + math.sin(a) * r, y, cz + math.cos(a) * r))
    pts = np.array(pts)
    idx = []
    for s in range(sides):
        a, b = s, (s + 1) % sides
        idx += [[a, b, b + sides], [a, b + sides, a + sides]]
    return thicken(pts, np.array(idx), thick)


def ellipse_band(centre_xz, radii, y0, y1, sides=18, flare=0.0006, thick=0.0012):
    """A clean elliptical band from y0 (bottom, flared by `flare`) to y1: a cuff / hem over a cut garment edge."""
    cx, cz = centre_xz
    rx, rz = radii
    pts = []
    for y, extra in ((y1, 0.0), (y0, flare)):
        for s in range(sides):
            a = 2 * math.pi * s / sides
            pts.append((cx + math.sin(a) * (rx + extra), y, cz + math.cos(a) * (rz + extra)))
    idx = []
    for s in range(sides):
        a, b = s, (s + 1) % sides
        idx += [[a, b, b + sides], [a, b + sides, a + sides]]
    return thicken(np.array(pts), np.array(idx), thick)


def fit_ellipse(P, y0, y1, select=None, lo=5, hi=95, pad=0.0012):
    """Centre and radii (x, z) of garment points between y0 and y1 (percentiles ignore stray verts), plus pad."""
    m = (P[:, 1] > y0) & (P[:, 1] < y1)
    if select is not None:
        m &= select(P)
    q = P[m]
    x0, x1 = np.percentile(q[:, 0], [lo, hi])
    z0, z1 = np.percentile(q[:, 2], [lo, hi])
    return ((x0 + x1) / 2, (z0 + z1) / 2), ((x1 - x0) / 2 + pad, (z1 - z0) / 2 + pad)
