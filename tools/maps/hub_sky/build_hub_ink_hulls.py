"""Blender -b --python build_hub_ink_hulls.py -- ART_DIR

Run after bake_hub_landmarks.py. Writes art/maps/hub_sky/landmark_ink.glb: one coarse, closed copy of every Tripo
landmark (<Name>Ink, card hall body = CardHallMasonryInk) for the brush-ink inverted hull (tech-artist 2026-12-15,
Boss: the hub buildings get the battle stages' ink outline).

Why a separate coarse copy: the hull is the stage method (InkStyle.outline_mesh + ink_outline_brush.gdshader) but
drawn from ~40% of the visible triangles. The visible mesh is split along its UV seams; the copy is welded first, so
it stays one closed surface (no gaps in the line) and its averaged normals have no spikes. Only silhouettes and
creases show the hull, so the coarser shape costs nothing visible. No materials, no UVs.
"""
import sys
from pathlib import Path

import bmesh
import bpy

# name: hull triangle target
TARGETS = {
    'Townhouse': 1600, 'BannerPress': 3200, 'Forge': 2200, 'Tailor': 2200, 'ArmourHall': 2200,
    'Vault': 1400, 'Watchtower': 1400, 'NoticeBoard': 600, 'Campfire': 700, 'Airship': 2000, 'Pier': 1200,
    'CardHallMasonry': 2800,
}
WELD = 0.002
MIN_PART = 0.03  # loose parts under 3% of the faces get no line


def coarse(obj, target):
    hull = obj.copy()
    hull.data = obj.data.copy()
    hull.name = obj.name + 'Ink'
    hull.data.name = hull.name
    hull.data.materials.clear()
    while hull.data.uv_layers:
        hull.data.uv_layers.remove(hull.data.uv_layers[0])
    bpy.context.scene.collection.objects.link(hull)
    bm = bmesh.new()
    bm.from_mesh(hull.data)
    bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=WELD)
    # Drop small loose bits (flowers, panes, pennants): their thin sheets give averaged normals that fling the hull
    # into long black spikes across the facade. The line is for the building's masses and silhouette.
    bm.faces.ensure_lookup_table()
    seen, parts = set(), []
    for face in bm.faces:
        if face.index in seen:
            continue
        part, stack = [], [face]
        seen.add(face.index)
        while stack:
            f = stack.pop()
            part.append(f)
            for edge in f.edges:
                for g in edge.link_faces:
                    if g.index not in seen:
                        seen.add(g.index)
                        stack.append(g)
        parts.append(part)
    keep = max(40, int(len(bm.faces) * MIN_PART))
    loose = [f for part in parts if len(part) < keep for f in part]
    bmesh.ops.delete(bm, geom=loose, context='FACES')
    print('PARTS', obj.name, len(parts), 'kept', sum(1 for p in parts if len(p) >= keep), flush=True)
    bm.to_mesh(hull.data)
    bm.free()
    bpy.ops.object.select_all(action='DESELECT')
    bpy.context.view_layer.objects.active = hull
    hull.select_set(True)
    hull.data.calc_loop_triangles()
    tris = len(hull.data.loop_triangles)
    if tris > target:
        mod = hull.modifiers.new('ink', 'DECIMATE')
        mod.ratio = target / tris
        mod.use_collapse_triangulate = True
        bpy.ops.object.modifier_apply(modifier=mod.name)
    bm = bmesh.new()
    bm.from_mesh(hull.data)
    bmesh.ops.dissolve_degenerate(bm, edges=bm.edges, dist=1e-5)
    bmesh.ops.triangulate(bm, faces=bm.faces)
    bm.to_mesh(hull.data)
    bm.free()
    hull.data.validate()
    hull.data.shade_smooth()
    hull.data.calc_loop_triangles()
    print('INK', hull.name, tris, '->', len(hull.data.loop_triangles), flush=True)
    return hull


art = Path(sys.argv[sys.argv.index('--') + 1])
bpy.ops.wm.read_factory_settings(use_empty=True)
for bank in ('landmarks.glb', 'card_hall_body.glb'):
    bpy.ops.import_scene.gltf(filepath=str(art / bank))
hulls = []
for obj in [o for o in bpy.context.scene.objects if o.type == 'MESH']:
    if obj.name in TARGETS:
        obj.data.transform(obj.matrix_world)
        obj.matrix_world.identity()
        hulls.append(coarse(obj, TARGETS[obj.name]))
assert len(hulls) == len(TARGETS), [h.name for h in hulls]
bpy.ops.object.select_all(action='DESELECT')
for hull in hulls:
    hull.select_set(True)
bpy.ops.export_scene.gltf(filepath=str(art / 'landmark_ink.glb'), export_format='GLB', use_selection=True,
    export_materials='NONE', export_texcoords=False)
