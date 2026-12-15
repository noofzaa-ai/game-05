"""Blender -b --python bake_hub_landmarks.py -- TRIPO_DIR ART_DIR [--only Name,Name]

Rebuilds art/maps/hub_sky/landmarks.glb and card_hall_body.glb from the original Tripo downloads
(tech-artist 2026-12-15, Boss: "the buildings look torn").

Why: Tripo meshes come split along ~700 UV charts (one disconnected piece per chart). The first bank decimated
those split meshes straight to 2-4% of their triangles, so every chart shrank on its own: gaps opened between
the pieces (see-through holes, ragged roofs) and the surviving triangles stretched over unrelated parts of the
chart mosaic (patchy, mottled colour). Here the high mesh is welded first, decimated as one closed surface,
given fresh large UV charts, and the original 2048 px Tripo paint is baked onto it (emission bake, so the
colour is exactly the source albedo, no lighting baked in).

Placement transforms match the first bank (prepare_tripo_preview.py + build_hub_landmarks.py), so map code
and markers are unchanged. Output front is +Z in Godot.
"""
import math
import os
import subprocess
import sys
from pathlib import Path
from statistics import median

import bmesh
import bpy
import numpy as np
from mathutils import Matrix, Vector
from mathutils.bvhtree import BVHTree

# name, Tripo folder, stem, prepared height (None = Banner Press raw), triangle budget, texture group
LIBRARY = [
    ('Townhouse', '12_townhouse', 'townhouse', 8.0, 4000, 0),
    ('BannerPress', '01_banner_press', 'banner_press', None, 8000, 1),
    ('Forge', '05_smith', 'smith', 8.8, 5500, 2),
    ('Tailor', '06_tailor', 'tailor', 7.0, 5500, 3),
    ('ArmourHall', '07_armour_hall', 'armour_hall', 6.5, 5500, 4),
    ('Vault', '03_vault', 'vault', 6.0, 3500, 5),
    ('Watchtower', '04_watchtower', 'watchtower', 9.0, 3500, 5),
    ('NoticeBoard', '10_notice_board', 'notice_board', 2.4, 1500, 5),
    ('Campfire', '11_campfire', 'campfire', 5.6, 1800, 5),
    ('Airship', '08_airship', 'airship', 14.0, 5000, 6),
    ('Pier', '09_pier', 'pier', 9.0, 3000, 6),
]
# group: (atlas width, height, tile size). Big landmarks own a 1024 texture; small ones share.
GROUPS = {0: (1024, 1024, 1024), 1: (1024, 1024, 1024), 2: (1024, 1024, 1024), 3: (1024, 1024, 1024),
          4: (1024, 1024, 1024), 5: (1024, 1024, 512), 6: (1024, 512, 512)}
WELD = 0.002  # metres


def mesh_objects():
    return [o for o in bpy.context.scene.objects if o.type == 'MESH']


def import_high(path):
    before = set(bpy.context.scene.objects)
    bpy.ops.import_scene.gltf(filepath=str(path))
    new = [o for o in bpy.context.scene.objects if o not in before]
    obj, = [o for o in new if o.type == 'MESH']
    obj.data.transform(obj.matrix_world)
    obj.parent = None
    obj.matrix_world = Matrix.Identity(4)
    for o in new:
        if o is not obj:
            bpy.data.objects.remove(o)
    # Emission of the source albedo: the bake copies the paint, not a lit render.
    for mat in obj.data.materials:
        tree = mat.node_tree
        bsdf = next(n for n in tree.nodes if n.type == 'BSDF_PRINCIPLED')
        colour = bsdf.inputs['Base Color'].links[0].from_socket
        emit = tree.nodes.new('ShaderNodeEmission')
        out = next(n for n in tree.nodes if n.type == 'OUTPUT_MATERIAL')
        tree.links.new(colour, emit.inputs['Color'])
        tree.links.new(emit.outputs['Emission'], out.inputs['Surface'])
    return obj


def bounds(obj):
    v = obj.data.vertices
    return [Vector([f(a.co[i] for a in v) for i in range(3)]) for f in (min, max)]


def prepare(obj, name, height):
    """prepare_tripo_preview.py: metres, centred, ground (or pier deck) at z=0."""
    low, high = bounds(obj)
    center = (low + high) * 0.5
    center.z = low.z
    extent = high - low
    scale = height / (max(extent.x, extent.y) if name in {'Airship', 'Pier', 'Campfire'} else extent.z)
    if name == 'Pier':
        points = [v.co for v in obj.data.vertices]
        surface = BVHTree.FromPolygons(points, [p.vertices[:] for p in obj.data.polygons])
        levels = []
        for u in (-0.12, 0, 0.12):
            for v in (-0.12, 0, 0.12):
                hit = surface.ray_cast(Vector((center.x+u*extent.x, center.y+v*extent.y, high.z+1)), Vector((0, 0, -1)))[0]
                if hit is not None:
                    levels.append(hit.z)
        center.z = median(levels)
    obj.data.transform(Matrix.Scale(scale, 4) @ Matrix.Translation(-center))


def place(obj, name):
    """build_hub_landmarks.py transplant(): entrance toward -Y in Blender (+Z in Godot)."""
    obj.data.transform(Matrix.Rotation((-1 if name == 'BannerPress' else 1)*math.pi/2, 4, 'Z'))
    lo, hi = bounds(obj)
    span = hi - lo
    center = (lo + hi) / 2
    center.z = 0 if name == 'Pier' else lo.z
    obj.data.transform(Matrix.Translation(-center))
    if name == 'BannerPress':
        obj.data.transform(Matrix.Diagonal((9.0/span.x, 5.0/span.y, 5.25/span.z, 1)))
    if name in ('Airship', 'Pier') and span.x > span.y:
        obj.data.transform(Matrix.Rotation(math.pi/2, 4, 'Z'))


def make_low(high, name, limit):
    low = high.copy()
    low.data = high.data.copy()
    low.name = name
    low.data.name = name
    bpy.context.scene.collection.objects.link(low)
    me = low.data
    while me.uv_layers:
        me.uv_layers.remove(me.uv_layers[0])
    me.materials.clear()
    bm = bmesh.new()
    bm.from_mesh(me)
    bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=WELD)
    bm.to_mesh(me)
    bm.free()
    bpy.ops.object.select_all(action='DESELECT')
    bpy.context.view_layer.objects.active = low
    low.select_set(True)
    me.calc_loop_triangles()
    tris = len(me.loop_triangles)
    if tris > limit:
        mod = low.modifiers.new('budget', 'DECIMATE')
        mod.ratio = limit / tris
        mod.use_collapse_triangulate = True
        bpy.ops.object.modifier_apply(modifier=mod.name)
    bpy.ops.object.mode_set(mode='EDIT')
    bpy.ops.mesh.select_all(action='SELECT')
    bpy.ops.mesh.quads_convert_to_tris()
    bpy.ops.uv.smart_project(angle_limit=math.radians(72), island_margin=0.004, area_weight=0.0,
        correct_aspect=True, scale_to_bounds=False)
    bpy.ops.uv.pack_islands(rotate=True, margin=0.004)
    bpy.ops.object.mode_set(mode='OBJECT')
    me.set_sharp_from_angle(angle=math.radians(38))
    me.shade_smooth()
    me.calc_loop_triangles()
    return low


def shadow_proxy(low, name, limit):
    """A closed, coarse copy that only casts the sun shadow (drawn once in the shadow pass, merged)."""
    proxy = low.copy()
    proxy.data = low.data.copy()
    proxy.name = name + 'Shadow'
    proxy.data.name = proxy.name
    proxy.data.materials.clear()
    while proxy.data.uv_layers:
        proxy.data.uv_layers.remove(proxy.data.uv_layers[0])
    bpy.context.scene.collection.objects.link(proxy)
    bpy.ops.object.select_all(action='DESELECT')
    bpy.context.view_layer.objects.active = proxy
    proxy.select_set(True)
    proxy.data.calc_loop_triangles()
    mod = proxy.modifiers.new('shadow', 'DECIMATE')
    mod.ratio = min(1.0, limit / len(proxy.data.loop_triangles))
    mod.use_collapse_triangulate = True
    bpy.ops.object.modifier_apply(modifier=mod.name)
    proxy.data.calc_loop_triangles()
    return proxy


def bake(high, low, size, label):
    image = bpy.data.images.new(label, size, size, alpha=False)
    mat = bpy.data.materials.new(label + '_bake')
    mat.use_nodes = True
    node = mat.node_tree.nodes.new('ShaderNodeTexImage')
    node.image = image
    mat.node_tree.nodes.active = node
    low.data.materials.append(mat)
    scene = bpy.context.scene
    scene.render.engine = 'CYCLES'
    scene.cycles.device = 'CPU'
    scene.cycles.samples = 4
    bake = scene.render.bake
    bake.use_selected_to_active = True
    bake.cage_extrusion = 0.06
    bake.max_ray_distance = 0.35
    bake.margin = max(4, size // 64)
    bake.margin_type = 'EXTEND'
    bpy.ops.object.select_all(action='DESELECT')
    high.select_set(True)
    low.select_set(True)
    bpy.context.view_layer.objects.active = low
    bpy.ops.object.bake(type='EMIT')
    low.data.materials.clear()
    return image


def paint_material(tag, width, height, pixels, folder):
    image = bpy.data.images.new(tag, width, height, alpha=False)
    image.pixels.foreach_set(pixels)
    image.update()
    if PAINT:
        # Storybook paint-over (paint_over.py, system Python with OpenCV): raw bake PNG in, painted PNG back.
        raw = folder / f'{tag}_raw.png'
        painted = folder / f'{tag}_painted.png'
        image.filepath_raw = str(raw)
        image.file_format = 'PNG'
        image.save()
        subprocess.run([PAINT_PYTHON, str(Path(__file__).with_name('paint_over.py')), str(raw), str(painted)], check=True)
        done = bpy.data.images.load(str(painted))
        buffer = np.empty(width * height * 4, dtype=np.float32)
        done.pixels.foreach_get(buffer)
        image.pixels.foreach_set(buffer)
        image.update()
        bpy.data.images.remove(done)
    image.filepath_raw = str(folder / f'{tag}.jpg')
    image.file_format = 'JPEG'
    image.save()
    image.pack()
    mat = bpy.data.materials.new(tag)
    mat.use_nodes = True
    shader = mat.node_tree.nodes.get('Principled BSDF')
    shader.inputs['Roughness'].default_value = 0.9
    tex = mat.node_tree.nodes.new('ShaderNodeTexImage')
    tex.image = image
    mat.node_tree.links.new(tex.outputs['Color'], shader.inputs['Base Color'])
    return mat


def bank(tripo, art, work):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    lows = {}
    tiles = {}
    shadows = []
    for name, folder, stem, height, limit, group in LIBRARY:
        high = import_high(tripo/folder/f'{stem}_tripo.glb')
        if height is not None:
            prepare(high, name, height)
        place(high, name)
        low = make_low(high, name, limit)
        tile = GROUPS[group][2]
        tiles[name] = bake(high, low, tile, f'{name}_bake')
        bpy.data.objects.remove(high)
        lows[name] = low
        shadows.append(shadow_proxy(low, name, max(400, limit // 10)))
        lo, hi = bounds(low)
        print('BANK', name, len(low.data.loop_triangles), 'shadow', len(shadows[-1].data.loop_triangles),
            tuple(round(f, 3) for f in hi-lo), flush=True)
    import numpy as np
    for group, (w, h, tile) in GROUPS.items():
        members = [row for row in LIBRARY if row[5] == group]
        atlas = np.ones((h, w, 4), dtype=np.float32)
        for slot, row in enumerate(members):
            name = row[0]
            x = (slot % (w // tile)) * tile
            y = (slot // (w // tile)) * tile
            px = np.empty(tile*tile*4, dtype=np.float32)
            tiles[name].pixels.foreach_get(px)
            atlas[y:y+tile, x:x+tile] = px.reshape(tile, tile, 4)
            for uv in lows[name].data.uv_layers.active.uv:
                uv.vector.x = (x + uv.vector.x*tile) / w
                uv.vector.y = (y + uv.vector.y*tile) / h
        mat = paint_material(f'HubPaint{group}', w, h, atlas.ravel(), work)
        for row in members:
            lows[row[0]].data.materials.append(mat)
    for img in [i for i in bpy.data.images if i.name.endswith('_bake')]:
        bpy.data.images.remove(img)
    bpy.ops.object.select_all(action='DESELECT')
    for low in list(lows.values()) + shadows:
        low.select_set(True)
    bpy.ops.export_scene.gltf(filepath=str(art/'landmarks.glb'), export_format='GLB', use_selection=True,
        export_image_format='JPEG', export_jpeg_quality=90)


def card_hall(tripo, art, work):
    """build_card_hall.py: cut at the dome spring line (the dome is drawn in code), metres, front +Z."""
    bpy.ops.wm.read_factory_settings(use_empty=True)
    high = import_high(tripo/'02_card_hall'/'card_hall_tripo.glb')
    mesh = bmesh.new()
    mesh.from_mesh(high.data)
    bmesh.ops.bisect_plane(mesh, geom=list(mesh.verts)+list(mesh.edges)+list(mesh.faces),
        dist=1e-6, plane_co=(0, 0, 0.097), plane_no=(0, 0, 1), clear_outer=True)
    mesh.to_mesh(high.data)
    mesh.free()
    base = min(v.co.z for v in high.data.vertices)
    high.data.transform(Matrix.Scale(10.15, 4) @ Matrix.Rotation(math.pi/2, 4, 'Z')
        @ Matrix.Translation(Vector((-0.060, 0, -base))))
    low = make_low(high, 'CardHallMasonry', 7000)
    tile = bake(high, low, 1024, 'CardHall_bake')
    px = [0.0] * (1024*1024*4)
    tile.pixels.foreach_get(px)
    low.data.materials.append(paint_material('CardHallWalls', 1024, 1024, px, work))
    bpy.data.objects.remove(high)
    proxy = shadow_proxy(low, 'CardHallMasonry', 800)
    print('BANK CardHallMasonry', len(low.data.loop_triangles), 'shadow', len(proxy.data.loop_triangles), flush=True)
    bpy.ops.object.select_all(action='DESELECT')
    low.select_set(True)
    proxy.select_set(True)
    bpy.ops.export_scene.gltf(filepath=str(art/'card_hall_body.glb'), export_format='GLB', use_selection=True,
        export_image_format='JPEG', export_jpeg_quality=90)


args = [a for a in sys.argv[sys.argv.index('--')+1:] if not a.startswith('--')]
PAINT = '--no-paint' not in sys.argv
PAINT_PYTHON = os.environ.get('HUB_PAINT_PYTHON', 'python')
tripo, art = Path(args[0]), Path(args[1])
work = Path(args[2]) if len(args) > 2 else art
work.mkdir(parents=True, exist_ok=True)
bank(tripo, art, work)
card_hall(tripo, art, work)
