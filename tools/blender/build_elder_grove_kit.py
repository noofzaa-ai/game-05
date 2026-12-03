"""Elder Grove map kit (Boss 2026-12-03, prompts docs/art/elder_grove_prompts.md section 1) -> game meshes.

Source: the Boss's generated FBX (elder_grove_props.fbx, 134 MB, 18 meshes, 1.70 M tris, one material with
4 x 4096 PBR maps, auto-UV atlas, the whole sheet < 1 m, every object origin at the sheet origin). The source is NOT in
the repo; pass its path. Output (small, committed):

    art/maps/elder_grove/kit/elder_kit.glb          12 named bottom-centred pieces at the origin (a library, not a scene),
                                                    facing +Z (Godot) like the orc / mummy kits; UV + COLOR_0
    art/maps/elder_grove/kit/elder_kit_albedo.png   shared basecolor 1024 (external uri, assets_spec.md); no normal /
                                                    metallic / roughness: flat cel look, metallic 0 / roughness 1
    art/maps/elder_grove/kit/elder_kit.json         per-piece triangles, game size, source parts, fit scale

COLOR_0 is the albedo sampled on the full-detail source and carried through the collapse, so a stage builder can merge
the pieces into its vertex-coloured, untextured Kit surface (tools/maps/build_elder_grove.gd: no extra draw call) or use
the UV + shared albedo. Pieces made of several source meshes (the shrine stone on its dais, the two mushroom clusters
whose caps / stems / bases are separate meshes) are joined.

Run (Windows):  blender.exe -b --factory-startup -P tools/blender/build_elder_grove_kit.py -- <fbx> [--preview <dir>]
"""
import bpy, bmesh, sys, os, json, math, struct
import numpy as np
from mathutils import Vector, Matrix

ROOT = os.path.abspath(os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", ".."))
OUT = os.path.join(ROOT, "art", "maps", "elder_grove", "kit")
ALBEDO = "elder_kit_albedo.png"
ALBEDO_SIZE = 1024

# name -> (source meshes, fit axis, game metres on that axis, target triangles). Sizes judged against the 1.35 m
# character and the 16 x 9 m board: walls / cliff are 2 m / 4 m modules (prompt), the gate opening ~3 m.
PIECES = {
    "standing_stone": (["part_0"], "z", 1.9, 400),
    "fallen_log":     (["part_1"], "x", 2.6, 700),
    "stump":          (["part_2"], "z", 1.4, 1200),
    "corner_tree":    (["part_3"], "z", 4.6, 2600),
    "cliff_edge":     (["part_4"], "x", 4.0, 700),
    "root_wall":      (["part_5"], "x", 2.0, 600),
    "vine_gate":      (["part_6"], "x", 4.4, 2200),
    "stone_lantern":  (["part_7"], "z", 1.5, 900),
    "stone_lantern_b": (["part_8"], "z", 1.5, 900),
    "moss_shrine":    (["part_12", "part_13"], "x", 2.6, 1600),
    "glowcap_a":      (["part_9", "part_15", "part_17"], "z", 1.5, 1400),
    "glowcap_b":      (["part_10", "part_11", "part_14", "part_16"], "z", 1.5, 1400),
}


def log(*a):
    print("ELDER_KIT", *a, flush=True)


def args():
    a = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    if not a:
        raise SystemExit("usage: -- <elder_grove_props.fbx> [--preview <dir>]")
    prev = a[a.index("--preview") + 1] if "--preview" in a else None
    return a[0], prev


def albedo_pixels(img):
    w, h = img.size
    return np.array(img.pixels[:], dtype=np.float32).reshape(h, w, 4), w, h


def sample_colors(me, px, w, h):
    """COLOR_0 per loop = the source albedo at the loop's UV (nearest texel on the full 4096 map)."""
    uv = np.zeros(len(me.loops) * 2, dtype=np.float32)
    me.uv_layers.active.data.foreach_get("uv", uv)
    uv = uv.reshape(-1, 2)
    xs = np.clip((uv[:, 0] % 1.0) * w, 0, w - 1).astype(np.int32)
    ys = np.clip((uv[:, 1] % 1.0) * h, 0, h - 1).astype(np.int32)
    col = px[ys, xs].copy()
    # image.pixels of a byte sRGB image are the stored sRGB values; FLOAT_COLOR is linear (glTF COLOR_0 too)
    c = col[:, :3]
    col[:, :3] = np.where(c <= 0.04045, c / 12.92, ((c + 0.055) / 1.055) ** 2.4)
    col[:, 3] = 1.0
    attr = me.color_attributes.new("Col", 'FLOAT_COLOR', 'CORNER')
    attr.data.foreach_set("color", col.flatten())
    me.color_attributes.active_color_index = me.color_attributes.find("Col")
    me.color_attributes.render_color_index = me.color_attributes.find("Col")


def main():
    src, preview = args()
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.fbx(filepath=src)
    objs = {o.name: o for o in bpy.context.scene.objects if o.type == 'MESH'}
    mat = next(iter(objs.values())).data.materials[0]
    img = next(n.image for n in mat.node_tree.nodes if n.type == 'TEX_IMAGE' and n.image
               and not any(t in n.image.name for t in ("normal", "metallic", "roughness")))
    px, w, h = albedo_pixels(img)
    log("source", len(objs), "meshes", sum(len(o.data.polygons) for o in objs.values()), "polys; albedo", w, h)
    # the game material: one shared 1024 albedo, flat (no normal / metal / roughness maps)
    os.makedirs(OUT, exist_ok=True)
    small = img.copy()
    small.scale(ALBEDO_SIZE, ALBEDO_SIZE)
    small.name = "elder_kit_albedo"
    small.filepath_raw = os.path.join(OUT, ALBEDO)
    small.file_format = 'PNG'
    small.save()
    game_mat = bpy.data.materials.new("elder_kit")
    game_mat.use_nodes = True
    bsdf = game_mat.node_tree.nodes["Principled BSDF"]
    bsdf.inputs["Metallic"].default_value = 0.0
    bsdf.inputs["Roughness"].default_value = 1.0
    tex = game_mat.node_tree.nodes.new("ShaderNodeTexImage")
    tex.image = small
    game_mat.node_tree.links.new(tex.outputs["Color"], bsdf.inputs["Base Color"])

    report, pieces = {}, []
    for name, (parts, axis, size, target) in PIECES.items():
        for p in parts:
            o = objs[p]
            o.data.transform(o.matrix_world)
            o.matrix_world = Matrix.Identity(4)
            sample_colors(o.data, px, w, h)
        bpy.ops.object.select_all(action='DESELECT')
        for p in parts:
            objs[p].select_set(True)
        bpy.context.view_layer.objects.active = objs[parts[0]]
        if len(parts) > 1:
            bpy.ops.object.join()
        ob = objs[parts[0]]
        ob.name = name
        ob.data.name = name
        src_tris = sum(len(p.vertices) - 2 for p in ob.data.polygons)
        # bottom-centre pivot, game scale
        co = np.zeros(len(ob.data.vertices) * 3, dtype=np.float64)
        ob.data.vertices.foreach_get("co", co)
        co = co.reshape(-1, 3)
        lo, hi = co.min(0), co.max(0)
        ai = "xyz".index(axis)
        fit = size / (hi[ai] - lo[ai])
        pivot = Vector(((lo[0] + hi[0]) / 2, (lo[1] + hi[1]) / 2, lo[2]))
        ob.data.transform(Matrix.Scale(fit, 4) @ Matrix.Translation(-pivot))
        # weld the source's uv-seam splits only for the collapse (keeps the UV / colour seams as corner data)
        bm = bmesh.new()
        bm.from_mesh(ob.data)
        bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=0.0005 * size)
        bm.to_mesh(ob.data)
        bm.free()
        mod = ob.modifiers.new("dec", 'DECIMATE')
        mod.decimate_type = 'COLLAPSE'
        mod.ratio = min(1.0, target / max(1, src_tris))
        mod.use_collapse_triangulate = True
        bpy.ops.object.modifier_apply(modifier=mod.name)
        me = ob.data
        me.materials.clear()
        me.materials.append(game_mat)
        for poly in me.polygons:
            poly.use_smooth = True
        tris = sum(len(p.vertices) - 2 for p in me.polygons)
        co = np.zeros(len(me.vertices) * 3)
        me.vertices.foreach_get("co", co)
        co = co.reshape(-1, 3)
        dims = co.max(0) - co.min(0)
        report[name] = {"source_meshes": parts, "source_triangles": src_tris, "triangles": tris,
                        "size_godot_whd": [round(float(dims[0]), 3), round(float(dims[2]), 3), round(float(dims[1]), 3)],
                        "fit_axis": axis, "fit_metres": size, "fit_scale": round(fit, 3)}
        log(name, src_tris, "->", tris, "tris", report[name]["size_godot_whd"])
        pieces.append(ob)
    for o in list(bpy.context.scene.objects):
        if o.type == 'MESH' and o not in pieces:
            bpy.data.objects.remove(o, do_unlink=True)

    if preview:
        render_preview(pieces, preview)

    for o in pieces:
        o.location = (0, 0, 0)
    bpy.ops.object.select_all(action='DESELECT')
    for o in pieces:
        o.select_set(True)
    path = os.path.join(OUT, "elder_kit.glb")
    bpy.ops.export_scene.gltf(filepath=path, export_format='GLB', use_selection=True, export_animations=False,
                              export_lights=False, export_cameras=False, export_yup=True, export_extras=True,
                              export_vertex_color='ACTIVE', export_image_format='AUTO')
    sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
    from build_orc_kit import glb_external_image
    glb_external_image(path, ALBEDO)
    meta = {"id": "elder_grove_kit_01", "version": 1, "source_file": os.path.basename(src),
            "source_bytes": os.path.getsize(src), "source_triangles": sum(r["source_triangles"] for r in report.values()),
            "triangles": sum(r["triangles"] for r in report.values()), "glb_bytes": os.path.getsize(path),
            "albedo": [ALBEDO, ALBEDO_SIZE], "data_maps": "none (flat cel: metallic 0, roughness 1)", "pieces": report}
    with open(os.path.join(OUT, "elder_kit.json"), "w") as f:
        json.dump(meta, f, indent=2)
        f.write("\n")
    log("DONE", json.dumps({"pieces": len(pieces), "triangles": meta["triangles"], "glb_bytes": meta["glb_bytes"]}))


def render_preview(pieces, folder):
    """Two views per piece (front, game-like steep 3/4), textured and vertex-coloured, on a 1.35 m reference post."""
    os.makedirs(folder, exist_ok=True)
    sc = bpy.context.scene
    sc.render.engine = 'BLENDER_WORKBENCH'
    sh = sc.display.shading
    sh.light = 'STUDIO'
    sh.show_object_outline = True
    sc.render.resolution_x = sc.render.resolution_y = 512
    sc.world = bpy.data.worlds.new("w")
    sc.world.color = (0.75, 0.75, 0.72)
    cd = bpy.data.cameras.new("c")
    cd.type = 'ORTHO'
    cam = bpy.data.objects.new("cam", cd)
    sc.collection.objects.link(cam)
    sc.camera = cam
    bpy.ops.mesh.primitive_cylinder_add(radius=0.12, depth=1.35, location=(0, 0, 0.675))
    ref = bpy.context.active_object
    ref.name = "ref_135"
    for i, ob in enumerate(pieces):
        for o in pieces:
            o.hide_render = o is not ob
        d = ob.dimensions
        ref.location = (d.x / 2 + 0.4, 0, 0.675)
        lo = Vector((-d.x / 2, -d.y / 2, 0))
        hi = Vector((d.x / 2 + 0.6, d.y / 2, max(d.z, 1.35)))
        c = (lo + hi) / 2
        span = max((hi - lo).length, 1.0)
        cd.ortho_scale = span * 1.05
        cd.clip_end = span * 20
        for mode in ("TEXTURE", "VERTEX"):
            sh.color_type = mode
            for vn, dv in (("front", (0, -1, 0.08)), ("game", (0, -0.6, 1.0))):
                dvec = Vector(dv).normalized()
                cam.location = c + dvec * span * 4
                cam.rotation_euler = (-dvec).to_track_quat('-Z', 'Y').to_euler()
                sc.render.filepath = os.path.join(folder, "%02d_%s_%s_%s.png" % (i, ob.name, mode.lower()[:3], vn))
                bpy.ops.render.render(write_still=True)
    bpy.data.objects.remove(ref, do_unlink=True)


main()
