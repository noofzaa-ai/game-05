"""Elder Grove map kit (Boss 2026-12-03; prompts docs/art/elder_grove_prompts.md section 1) -> reusable game pieces.

Same process as the earlier bought / generated kits (assets_spec.md sections 1, 4, 7 and the Mummy / Goblin Base notes):
  * source kept outside the game export, unchanged: art_source/props/elder_grove/elder_grove_props.fbx (gitignored,
    like art_source/props/orc_camp/orc_source.glb); its sha256 / bytes are in the manifest.
  * the generator's single sheet (18 meshes, every origin at the sheet origin, the whole sheet < 1 m) is split into
    named semantic pieces (pieces built from several source meshes are joined, as prepare_mummy_kit.py keeps a torch's
    flame with its torch), each bottom-centred at y = 0, facing +Z (Godot), fitted to an intentional game height.
  * geometry: the source is generator-dense (60k-280k tris per piece); like tools/art/optimize_goblin_scenery.py and
    prepare_goblin_relic_runtime.py (oversize sources) it is reduced with meshoptimizer's UV / normal-aware
    simplifyWithAttributes (same weights and permissive flag), to a per-piece cap chosen from game-camera captures
    (--preview renders the source next to the derivative at the game camera's angle and pixel density).
  * textures: one shared set for every piece and map: colour 1024 (sRGB), normal 512, metallic-roughness 512
    (R 255, G roughness, B metallic: the goblin kit's relic_mr layout). Real images are resized, not just import limits.
  * mood / colour (assets_spec.md section 1, Boss 2026-10-29): adjusted in the DERIVATIVE only, rebuildably: the corner
    tree's cream / pink canopy -> grove moss greens, the glow caps' bright cream -> pale sage (#C9D6A4 family), and
    metallic -> 0 (moss, bark and stone: no metal shine). Masks come from each piece's own UV islands.
  * COLOR_0: a light contact darkening near the ground (the orc kit's CONTACT_DARK idea), linear.

Outputs
    art_source/props/elder_grove/kit_parts/<piece>.glb   authoring meshes (untextured; tools/maps/build_elder_grove.gd
                                                          turns them into art/props/elder_grove/meshes/<piece>.res)
    art/props/elder_grove/shared/elder_colour.png        1024
    art/props/elder_grove/shared/elder_normal.png        512
    art/props/elder_grove/shared/elder_mr.png            512
    art/props/elder_grove/manifest.json                  source identity, per-piece tris / size / scale / light anchors

Run (Windows):
    "C:/Program Files/Blender Foundation/Blender 5.2/blender.exe" -b --factory-startup -P tools/blender/build_elder_grove_kit.py
        [-- --preview <dir>]
then: tools/maps/build_elder_grove.gd (Godot, headless) for the runtime .res meshes and the three maps.
"""
import bpy, bmesh, sys, os, json, ctypes, hashlib
import numpy as np
from mathutils import Vector, Matrix

ROOT = os.path.abspath(os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", ".."))
SRC = os.path.join(ROOT, "art_source", "props", "elder_grove", "elder_grove_props.fbx")
PARTS_DIR = os.path.join(ROOT, "art_source", "props", "elder_grove", "kit_parts")
OUT = os.path.join(ROOT, "art", "props", "elder_grove")
SHARED = os.path.join(OUT, "shared")
COLOUR_SIZE, DATA_SIZE = 1024, 512
CONTACT_DARK = 0.85

# piece -> (source meshes, fit axis, metres on that axis, triangle cap, recolour)
# Fit sizes against the 1.35 m character and the 16 x 9 m board (prompt: 2 m wall module, 3 m gate opening).
# Caps: chosen from --preview game-camera captures (source vs derivative side by side, game angle, ~2x the 1280x720
# game pixel density): the lowest round number at which the silhouette and the painted features named in the prompt
# (lantern window, shrine rune, log hollow, gate posts / vine twists, root tips) still read.
PIECES = {
    "standing_stone": (["part_0"], "z", 1.9, 600, None),
    "fallen_log":     (["part_1"], "x", 2.6, 1000, None),
    "stump":          (["part_2"], "z", 1.4, 3000, None),
    "corner_tree":    (["part_3"], "z", 4.6, 3000, "canopy"),
    "cliff_edge":     (["part_4"], "x", 4.0, 3000, None),
    "root_wall":      (["part_5"], "x", 2.0, 2000, None),
    "vine_gate":      (["part_6"], "x", 4.4, 3000, None),
    "stone_lantern":  (["part_7"], "z", 1.5, 1200, None),
    "moss_shrine":    (["part_12", "part_13"], "x", 2.6, 2500, None),
    "glowcap_a":      (["part_9", "part_15", "part_17"], "z", 1.5, 4000, "glowcap"),
    "glowcap_b":      (["part_10", "part_11", "part_14", "part_16"], "z", 1.5, 4000, "glowcap"),
}
# part_8 is a near-duplicate of part_7 (same lantern, re-rolled): not shipped (no unused download).
UNUSED = {"part_8": "near-duplicate of part_7 (stone lantern)"}

# meshoptimizer: the precedent's weights (normal 0.1 each, uv 0.25 each); options 0 (not the relic's permissive 32: see below).
MESHOPT_WEIGHTS = [0.1, 0.1, 0.1, 0.25, 0.25]
MESHOPT_ERROR = 0.1
MESHOPT_OPTIONS = 0  # seams kept: the permissive flag (32) smeared UV islands on the canopy / caps / gate in the game-camera captures


def log(*a):
    print("ELDER_KIT", *a, flush=True)


def meshopt():
    here = os.path.dirname(bpy.app.binary_path)
    path = (os.path.join(here, "blender.shared", "meshoptimizer.dll") if sys.platform == "win32"
            else os.path.join(here, "..", "Resources", "lib", "libmeshoptimizer.dylib"))
    f = ctypes.CDLL(path).meshopt_simplifyWithAttributes
    f.restype = ctypes.c_size_t
    f.argtypes = [ctypes.c_void_p, ctypes.c_void_p, ctypes.c_size_t, ctypes.c_void_p, ctypes.c_size_t, ctypes.c_size_t,
                  ctypes.c_void_p, ctypes.c_size_t, ctypes.c_void_p, ctypes.c_size_t, ctypes.c_void_p, ctypes.c_size_t,
                  ctypes.c_float, ctypes.c_uint, ctypes.c_void_p]
    return f


# ---- colour helpers (image.pixels of a byte sRGB image are the stored sRGB values) ---------------------------------

def to_lin(c):
    return np.where(c <= 0.04045, c / 12.92, ((c + 0.055) / 1.055) ** 2.4)


def to_srgb(c):
    c = np.clip(c, 0.0, 1.0)
    return np.where(c <= 0.0031308, c * 12.92, 1.055 * np.power(c, 1 / 2.4) - 0.055)


def hexrgb(h):
    return np.array([int(h[i:i + 2], 16) / 255.0 for i in (1, 3, 5)], dtype=np.float32)


def uv_mask(mes, w, h, grow=2):
    """Texels covered by these meshes' UV islands (loop uvs + triangle centroids and mid points, grown a few px)."""
    m = np.zeros((h, w), dtype=bool)
    for me in mes:
        uv = np.zeros(len(me.loops) * 2, dtype=np.float32)
        me.uv_layers.active.data.foreach_get("uv", uv)
        uv = uv.reshape(-1, 2)
        me.calc_loop_triangles()
        tl = np.zeros(len(me.loop_triangles) * 3, dtype=np.int64)
        me.loop_triangles.foreach_get("loops", tl)
        tri = uv[tl].reshape(-1, 3, 2)
        cen = tri.mean(1)
        for pts in (uv, cen, (tri[:, 0] + cen) / 2, (tri[:, 1] + cen) / 2, (tri[:, 2] + cen) / 2):
            xs = np.clip(((pts[:, 0] % 1.0) * w).astype(np.int64), 0, w - 1)
            ys = np.clip(((pts[:, 1] % 1.0) * h).astype(np.int64), 0, h - 1)
            m[ys, xs] = True
    for _ in range(grow):
        g = m.copy()
        g[1:] |= m[:-1]
        g[:-1] |= m[1:]
        g[:, 1:] |= m[:, :-1]
        g[:, :-1] |= m[:, 1:]
        m = g
    return m


# The grove's own palette (tools/maps/build_elder_grove.gd constants, sRGB): what the procedural trees, walls, moss and
# stones around the kit are painted with in the game.
GROVE_PALETTE = [(0.36, 0.58, 0.26), (0.22, 0.42, 0.20), (0.42, 0.64, 0.28), (0.30, 0.52, 0.22), (0.60, 0.78, 0.46),
                 (0.44, 0.60, 0.36), (0.46, 0.34, 0.24), (0.32, 0.23, 0.17), (0.52, 0.42, 0.30), (0.40, 0.29, 0.20),
                 (0.62, 0.64, 0.58), (0.46, 0.48, 0.44)]  # (LEAF_GOLD left out: an accent, it pulled pale moss bright)
GRADE_MIX = 0.6        # tools/blender/recolour_atlas_from_palette.py: 0.4 art + 0.6 swatch hue at the art's brightness
GRADE_SATURATION = 0.85


def grade(px):
    """The goblin kit's palette recolour (tools/blender/recolour_atlas_from_palette.py, tech-artist 2026-11-13): each
    texel takes the hue / saturation of its nearest grove swatch by chroma and keeps its own brightness, mixed 0.6,
    saturation x0.85; then the brightness is matched to the palette's (the generator painted lighter and yellower than
    the grove). Works in linear."""
    lw = np.array([0.2126, 0.7152, 0.0722], dtype=np.float32)
    # The grove builder writes its palette as LINEAR vertex colours, and the game's gl_compatibility renderer shows a
    # vertex colour at that raw value, while it shows a texture texel at its stored sRGB value (measured with
    # build/elder_kit/srgb_probe.gd: texel #dec294 -> screen #dec394; the same colour as a linear vertex colour ->
    # #ba894b). So the procedural greens are DISPLAYED as lin(palette); the kit's stored texels must match that.
    pal = to_lin(to_lin(np.array(GROVE_PALETTE, dtype=np.float32)))
    rgb = to_lin(px[..., :3])
    la = (rgb * lw).sum(-1, keepdims=True)
    ca = rgb / np.maximum(la, 1e-4)
    cp = pal / np.maximum((pal * lw).sum(-1, keepdims=True), 1e-4)
    idx = np.empty(rgb.shape[:2], dtype=np.int32)
    for y0 in range(0, rgb.shape[0], 256):
        d = ((ca[y0:y0 + 256, :, None, :] - cp[None, None, :, :]) ** 2).sum(-1)
        idx[y0:y0 + 256] = d.argmin(-1)
    out = rgb * (1 - GRADE_MIX) + cp[idx] * la * GRADE_MIX
    lo = (out * lw).sum(-1, keepdims=True)
    out = lo + (out - lo) * GRADE_SATURATION
    # brightness per swatch family: the family's median texel lands on its swatch's brightness, each texel keeps its
    # own light / dark ratio (the generator's moss and caps were much lighter than the grove's greens around them)
    pl = (pal * lw).sum(-1)
    scale = np.ones(len(pal), dtype=np.float32)
    for k in range(len(pal)):
        sel = idx == k
        if sel.sum() > 1000:
            scale[k] = np.clip(pl[k] / max(float(np.median(la[sel])), 1e-4), 0.45, 1.0)  # never brighter
    out *= scale[idx][..., None]
    px[..., :3] = to_srgb(out)
    return [round(float(s), 2) for s in scale]


def recolour(px, mask, kind, src):
    """In-place mood recolour of the masked texels (stored sRGB values), picked and shaded from the source colours
    `src`. Keeps each texel's own light / dark variation."""
    s = src[mask][:, :3]
    lum = (to_lin(s) * np.array([0.2126, 0.7152, 0.0722])).sum(-1)
    # the cream / pink / pale family the generator used for leaves and caps: bright, and not already green or brown
    pale = (s.min(-1) > 0.42) & ~((s[:, 1] > s[:, 0] + 0.04) & (s[:, 1] > s[:, 2] + 0.18))
    ref = float(np.median(lum[pale])) if pale.any() else 0.5
    if kind == "canopy":
        # the grove's own canopy greens as the game displays them (LEAF_GOLD-tipped LEAF over LEAF_DARK, see grade():
        # a stored texel is shown as-is, the builder's linear vertex greens are shown at lin(palette)): stored values
        light, dark = to_lin(np.array([0.42, 0.64, 0.28])), to_lin(np.array([0.22, 0.42, 0.20]))
        t = np.clip(lum / max(ref, 1e-3), 0.0, 1.4)
        new = dark[None] + (light - dark)[None] * (np.clip(t - 0.35, 0, 1) / 0.65)[:, None]
        new = new * np.clip(t, 0.8, 1.1)[:, None]
    else:  # glowcap: bright cream -> the prompt's pale sage (#C9D6A4), at the grove's displayed moss brightness
        sage = to_lin(hexrgb("#C9D6A4")) * 0.9
        t = np.clip(lum / max(ref, 1e-3), 0.6, 1.15)
        new = sage[None] * t[:, None]
    sub = px[mask]
    cur = sub[:, :3]
    cur[pale] = new[pale]
    sub[:, :3] = cur
    px[mask] = sub
    return int(pale.sum())


# ---- geometry ----------------------------------------------------------------------------------------------------

def arrays_of(me):
    """Indexed vertex buffer (position, normal, uv) of a Blender mesh, split where uv / normal differ."""
    me.calc_loop_triangles()
    nt = len(me.loop_triangles)
    tl = np.zeros(nt * 3, dtype=np.int64)
    me.loop_triangles.foreach_get("loops", tl)
    tv = np.zeros(nt * 3, dtype=np.int64)
    me.loop_triangles.foreach_get("vertices", tv)
    co = np.zeros(len(me.vertices) * 3, dtype=np.float32)
    me.vertices.foreach_get("co", co)
    co = co.reshape(-1, 3)
    uv = np.zeros(len(me.loops) * 2, dtype=np.float32)
    me.uv_layers.active.data.foreach_get("uv", uv)
    uv = uv.reshape(-1, 2)
    nrm = np.zeros(len(me.loops) * 3, dtype=np.float32)
    me.corner_normals.foreach_get("vector", nrm)
    nrm = nrm.reshape(-1, 3)
    key = np.hstack([tv[:, None].astype(np.float64), np.round(uv[tl], 5), np.round(nrm[tl], 3)])
    uniq, inv = np.unique(key, axis=0, return_inverse=True)
    inv = inv.reshape(-1)
    first = np.zeros(len(uniq), dtype=np.int64)
    first[inv] = np.arange(len(inv))
    return (np.ascontiguousarray(co[tv[first]], dtype="<f4"), np.ascontiguousarray(nrm[tl[first]], dtype="<f4"),
            np.ascontiguousarray(uv[tl[first]], dtype="<f4"), np.ascontiguousarray(inv, dtype="<u4"))


def simplify(simp, pos, nrm, uv, idx, cap):
    attrs = np.ascontiguousarray(np.hstack([nrm, uv]), dtype="<f4")
    weights = np.array(MESHOPT_WEIGHTS, dtype="<f4")
    dest = np.empty_like(idx)
    err = ctypes.c_float()
    target = min(len(idx), cap * 3)
    n = simp(dest.ctypes.data, idx.ctypes.data, len(idx), pos.ctypes.data, len(pos), 12, attrs.ctypes.data, 20,
             weights.ctypes.data, 5, None, target, MESHOPT_ERROR, MESHOPT_OPTIONS, ctypes.byref(err))
    assert n > 0 and n % 3 == 0 and n <= len(idx), n
    used, remap = np.unique(dest[:n], return_inverse=True)
    return pos[used], nrm[used], uv[used], remap.reshape(-1, 3), float(err.value)


def build_mesh(name, pos, nrm, uv, faces):
    # drop degenerate / duplicate triangles the permissive collapse can leave (Blender would mark the mesh invalid)
    faces = faces[(faces[:, 0] != faces[:, 1]) & (faces[:, 1] != faces[:, 2]) & (faces[:, 0] != faces[:, 2])]
    faces = faces[np.unique(np.sort(faces, axis=1), axis=0, return_index=True)[1]]
    me = bpy.data.meshes.new(name)
    me.from_pydata(pos.tolist(), [], faces.tolist())
    me.update()
    if me.validate(verbose=False):
        log(name, "validate() fixed the mesh")
    corner_vert = np.zeros(len(me.loops), dtype=np.int64)
    me.loops.foreach_get("vertex_index", corner_vert)
    lay = me.uv_layers.new(name="UVMap")
    lay.data.foreach_set("uv", uv[corner_vert].reshape(-1))
    me.normals_split_custom_set([tuple(v) for v in nrm[corner_vert]])
    # contact darkening near the ground (linear COLOR_0)
    top = max(float(pos[:, 2].max()), 1e-3)
    shade = CONTACT_DARK + (1.0 - CONTACT_DARK) * np.clip(pos[corner_vert, 2] / min(0.6, top), 0.0, 1.0)
    col = np.ones((len(corner_vert), 4), dtype=np.float32)
    col[:, :3] = shade[:, None]
    attr = me.color_attributes.new("Col", 'FLOAT_COLOR', 'CORNER')
    attr.data.foreach_set("color", col.reshape(-1))
    me.color_attributes.active_color_index = 0
    me.color_attributes.render_color_index = 0
    return me


def save_png(pixels, w, h, size, path, colorspace):
    img = bpy.data.images.new(os.path.basename(path), w, h, float_buffer=False)
    img.colorspace_settings.name = colorspace
    img.pixels.foreach_set(pixels.reshape(-1))
    img.scale(size, size)
    img.filepath_raw = path
    img.file_format = 'PNG'
    img.save()
    return img


def main():
    a = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    preview = a[a.index("--preview") + 1] if "--preview" in a else None
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.fbx(filepath=SRC)
    objs = {o.name: o for o in bpy.context.scene.objects if o.type == 'MESH'}
    for o in objs.values():
        o.data.transform(o.matrix_world)
        o.matrix_world = Matrix.Identity(4)
    mat = next(iter(objs.values())).data.materials[0]
    role = {}
    for n in mat.node_tree.nodes:  # material slots decide the role (assets_spec.md section 4 step 3)
        if n.type == 'TEX_IMAGE' and n.image and n.outputs["Color"].links:
            link = n.outputs["Color"].links[0]
            role["normal" if link.to_node.type == 'NORMAL_MAP' else link.to_socket.name.lower()] = n.image
    colour, normal, rough = role["base color"], role["normal"], role["roughness"]
    w, h = colour.size
    log("source", os.path.basename(SRC), len(objs), "meshes; maps", {k: list(v.size) for k, v in role.items()})

    # mood recolour (derivative only) on the full 4096 colour map, then the shared resized set
    px = np.array(colour.pixels[:], dtype=np.float32).reshape(h, w, 4)
    src_px = px.copy()
    recoloured = {}
    masks = {name: uv_mask([objs[p].data for p in parts], w, h)
             for name, (parts, _a, _m, _c, kind) in PIECES.items() if kind}
    pale_src = px.copy()  # (the canopy / cap pick reads the source colours: the grade would hide the pale family)
    brightness = grade(px)
    for name, mask in masks.items():
        recoloured[name] = recolour(px, mask, PIECES[name][4], pale_src)
    log("recoloured texels", recoloured, "graded to the grove palette, brightness x", brightness)
    os.makedirs(SHARED, exist_ok=True)
    game_colour = save_png(px, w, h, COLOUR_SIZE, os.path.join(SHARED, "elder_colour.png"), 'sRGB')
    save_png(np.array(normal.pixels[:], dtype=np.float32).reshape(h, w, 4), w, h, DATA_SIZE,
             os.path.join(SHARED, "elder_normal.png"), 'Non-Color')
    r_px = np.array(rough.pixels[:], dtype=np.float32).reshape(h, w, 4)
    mr = np.ones((h, w, 4), dtype=np.float32)
    mr[..., 1] = r_px[..., 0]  # G roughness (source)
    mr[..., 2] = 0.0           # B metallic 0 (mood rule; the source map was 0-0.28 noise on moss / bark / stone)
    save_png(mr, w, h, DATA_SIZE, os.path.join(SHARED, "elder_mr.png"), 'Non-Color')

    simp = meshopt()
    os.makedirs(PARTS_DIR, exist_ok=True)
    rows, pieces, sources = [], [], {}
    for name, (parts, axis, size, cap, kind) in PIECES.items():
        me = bpy.data.meshes.new(name + "_src")
        bm = bmesh.new()
        for p in parts:
            bm.from_mesh(objs[p].data)
        bm.to_mesh(me)
        bm.free()
        co = np.zeros(len(me.vertices) * 3)
        me.vertices.foreach_get("co", co)
        co = co.reshape(-1, 3)
        lo, hi = co.min(0), co.max(0)
        ai = "xyz".index(axis)
        fit = size / float(hi[ai] - lo[ai])
        pivot = Vector(((lo[0] + hi[0]) / 2, (lo[1] + hi[1]) / 2, lo[2]))
        me.transform(Matrix.Scale(fit, 4) @ Matrix.Translation(-pivot))
        me.update()
        me.calc_loop_triangles()
        src_tris = len(me.loop_triangles)
        pos, nrm, uv, idx = arrays_of(me)
        p2, n2, u2, faces, err = simplify(simp, pos, nrm, uv, idx, cap)
        out_me = build_mesh(name, p2, n2, u2, faces)
        faces = np.zeros((len(out_me.polygons), 3))  # (the count after cleaning)
        ob = bpy.data.objects.new(name, out_me)
        bpy.context.scene.collection.objects.link(ob)
        src_ob = bpy.data.objects.new(name + "_src", me)
        bpy.context.scene.collection.objects.link(src_ob)
        sources[name] = src_ob
        dims = p2.max(0) - p2.min(0)
        lights = []
        if name == "stone_lantern":  # light anchor: the lit window (warm-yellow texels), Godot (x, y, z)
            tex = src_px[np.clip((u2[:, 1] % 1) * h, 0, h - 1).astype(int), np.clip((u2[:, 0] % 1) * w, 0, w - 1).astype(int), :3]
            lit = (tex[:, 0] > 0.6) & (tex[:, 1] > 0.55) & (tex[:, 2] < 0.35)
            if lit.any():
                c = p2[lit].mean(0)
                lights = [[round(float(c[0]), 3), round(float(c[2]), 3), round(float(-c[1]), 3)]]
        rows.append({"id": name, "source_meshes": parts, "source_triangles": src_tris, "triangles": len(faces),
                     "keep": round(len(faces) / src_tris, 4), "simplification_error": round(err, 5),
                     "size_godot_whd": [round(float(dims[0]), 3), round(float(dims[2]), 3), round(float(dims[1]), 3)],
                     "fit_axis": axis, "fit_metres": size, "normalization_scale": round(fit, 4), "foot_y": 0.0,
                     "recolour": kind, "lights": lights,
                     "authoring_glb": "art_source/props/elder_grove/kit_parts/%s.glb" % name,
                     "runtime_path": "meshes/%s.res" % name})
        log(name, src_tris, "->", len(faces), "tris, error", round(err, 4), rows[-1]["size_godot_whd"], lights)
        pieces.append(ob)
    for o in list(objs.values()):
        bpy.data.objects.remove(o, do_unlink=True)

    if preview:  # the recoloured game colour on both source and derivative: the comparison is geometry only
        gm = bpy.data.materials.new("elder_kit")
        gm.use_nodes = True
        t = gm.node_tree.nodes.new("ShaderNodeTexImage")
        t.image = game_colour
        gm.node_tree.links.new(t.outputs["Color"], gm.node_tree.nodes["Principled BSDF"].inputs["Base Color"])
        for o in pieces + list(sources.values()):
            o.data.materials.clear()
            o.data.materials.append(gm)
        render_preview(pieces, sources, preview)

    for ob in pieces:  # authoring glbs: untextured (the map builder assigns the shared set), one piece each, at origin
        ob.data.materials.clear()
        bpy.ops.object.select_all(action='DESELECT')
        ob.select_set(True)
        bpy.context.view_layer.objects.active = ob
        bpy.ops.export_scene.gltf(filepath=os.path.join(PARTS_DIR, ob.name + ".glb"), export_format='GLB',
                                  use_selection=True, export_animations=False, export_lights=False, export_cameras=False,
                                  export_yup=True, export_vertex_color='ACTIVE', export_materials='NONE')
    manifest = {
        "id": "elder_grove_kit_01", "version": 2,
        "source": "art_source/props/elder_grove/elder_grove_props.fbx (Boss 2026-12-03, generated from docs/art/elder_grove_prompts.md)",
        "source_bytes": os.path.getsize(SRC), "source_sha256": hashlib.sha256(open(SRC, "rb").read()).hexdigest(),
        "source_maps": {k: list(v.size) for k, v in role.items()},
        "converter": "tools/blender/build_elder_grove_kit.py: split / join, bottom-centre, fit height; meshoptimizer "
                     "simplifyWithAttributes (normal 0.1, uv 0.25, permissive) to per-piece caps chosen by game-camera "
                     "captures; mood recolour in the derivative; then tools/maps/build_elder_grove.gd -> meshes/*.res",
        "texture_budget": {"colour": COLOUR_SIZE, "normal": DATA_SIZE, "metallic_roughness": DATA_SIZE},
        "textures": {"colour": "shared/elder_colour.png", "normal": "shared/elder_normal.png", "mr": "shared/elder_mr.png"},
        "mood": {"canopy": "corner_tree cream / pink canopy -> grove greens #8FAE5A..#4E7A34 (texel brightness kept)",
                 "glowcap": "glow caps bright cream -> pale sage #C9D6A4 x0.82", "metallic": "0 (no metal shine)",
                 "grade": "whole atlas: recolour_atlas_from_palette.py method toward the grove builder palette "
                          "(mix %.1f, saturation x%.2f), brightness x%s" % (GRADE_MIX, GRADE_SATURATION, brightness),
                 "recoloured_texels_4096": recoloured},
        "unused_source_meshes": UNUSED,
        "parts": rows,
        "source_triangles": sum(r["source_triangles"] for r in rows),
        "exported_triangles": sum(r["triangles"] for r in rows),
        "original_source_untouched": True,
    }
    with open(os.path.join(OUT, "manifest.json"), "w") as f:
        json.dump(manifest, f, indent=2)
        f.write("\n")
    log("DONE", json.dumps({"pieces": len(rows), "triangles": manifest["exported_triangles"],
                            "source_triangles": manifest["source_triangles"]}))


def render_preview(pieces, sources, folder):
    """Per piece: source (left) | derivative (right) next to a 1.35 m post, at the game overview camera's angle
    (tools/maps/elder_map_shots.gd: from (0, 16.5, 14), ~50 degrees down) at ~2x the 1280x720 game's pixels per metre,
    and a front view. Workbench, textured with the recoloured shared colour."""
    os.makedirs(folder, exist_ok=True)
    sc = bpy.context.scene
    sc.render.engine = 'BLENDER_WORKBENCH'
    sh = sc.display.shading
    sh.light = 'STUDIO'
    sh.color_type = 'TEXTURE'
    sh.show_object_outline = True
    sc.world = bpy.data.worlds.new("w")
    sc.world.color = (0.75, 0.75, 0.72)
    cd = bpy.data.cameras.new("c")
    cd.type = 'ORTHO'
    cd.clip_end = 200
    cam = bpy.data.objects.new("cam", cd)
    sc.collection.objects.link(cam)
    sc.camera = cam
    bpy.ops.mesh.primitive_cylinder_add(radius=0.12, depth=1.35, location=(0, 0, 0.675))
    ref = bpy.context.active_object
    px_per_m = 130  # the 1280x720 overview shows the 16 m board over ~1000 px (~65 px/m): about 2x for review
    allobj = pieces + list(sources.values())
    for i, ob in enumerate(pieces):
        src = sources[ob.name]
        d = ob.dimensions
        gap = d.x + 0.5
        src.location = (-gap / 2, 0, 0)
        ob.location = (gap / 2, 0, 0)
        ref.location = (gap / 2 + d.x / 2 + 0.45, 0, 0.675)
        for o in allobj:
            o.hide_render = o not in (ob, src)
        span_x = 2 * gap + 1.2
        tall = max(d.z, 1.35)
        for vn, dv in (("game", (0, -14.0, 17.0)), ("front", (0, -1.0, 0.06))):
            dvec = Vector(dv).normalized()
            vis_h = tall * abs(dvec.y) + max(d.y, 0.6) * abs(dvec.z) + 0.6
            sc.render.resolution_x = int(span_x * px_per_m)
            sc.render.resolution_y = int(vis_h * px_per_m)
            cd.ortho_scale = max(span_x, vis_h)
            cam.location = Vector((0.25, 0, tall / 2)) + dvec * 60
            cam.rotation_euler = (-dvec).to_track_quat('-Z', 'Y').to_euler()
            sc.render.filepath = os.path.join(folder, "%02d_%s_%s.png" % (i, ob.name, vn))
            bpy.ops.render.render(write_still=True)
        src.location = ob.location = (0, 0, 0)
    bpy.data.objects.remove(ref, do_unlink=True)


main()
