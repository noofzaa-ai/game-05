"""Blender preview of Studio-rig GLBs (bind pose), Workbench, orthographic front / side / back strip.

blender -b --python tools/characters/summoner_v3/blender_preview.py -- out.png zoom file1.glb [file2.glb ...]
  zoom: "body" (whole figure) or "head" (bust). A file argument "file.glb:Name1,Name2" keeps only those mesh names.
Base_Body/Head_Anime from body_magic.glb are shown grey under the pieces when a file named body_magic.glb is listed.
"""
import math
import sys

import bpy

argv = sys.argv[sys.argv.index("--") + 1:]
out, zoom, files = argv[0], argv[1], argv[2:]

bpy.ops.wm.read_factory_settings(use_empty=True)
for spec in files:
    path, _, only = spec.partition(":")
    before = set(bpy.data.objects)
    bpy.ops.import_scene.gltf(filepath=path)
    keep = set(only.split(",")) if only else None
    for ob in set(bpy.data.objects) - before:
        if ob.type == "MESH" and ((keep is not None and ob.name.split(".")[0] not in keep) or not ob.users_collection):
            bpy.data.objects.remove(ob)
for ob in bpy.data.objects:
    if ob.type == "ARMATURE":
        ob.data.pose_position = "REST"
scene = bpy.context.scene
scene.render.engine = "BLENDER_WORKBENCH"
scene.display.shading.light = "STUDIO"
scene.display.shading.color_type = "TEXTURE"
scene.display.shading.show_object_outline = True
scene.display.shading.show_cavity = True
scene.render.resolution_x = 1500
scene.render.resolution_y = 700 if zoom == "body" else 520
scene.render.film_transparent = False
scene.world = bpy.data.worlds.new("w")
scene.world.color = (0.93, 0.9, 0.84)

# bounds of all meshes (world, evaluated at rest)
import mathutils
lo = mathutils.Vector((1e9, 1e9, 1e9))
hi = -lo
for ob in bpy.data.objects:
    if ob.type == "MESH" and ob.users_collection and any(m.type == "ARMATURE" for m in ob.modifiers):
        dg = bpy.context.evaluated_depsgraph_get()
        ev = ob.evaluated_get(dg)
        for v in ev.data.vertices:
            w = ev.matrix_world @ v.co
            lo = mathutils.Vector(map(min, lo, w))
            hi = mathutils.Vector(map(max, hi, w))
print("BOUNDS", lo, hi)
centre = (lo + hi) / 2
height = hi.z - lo.z
if zoom == "head":
    centre.z = hi.z - height * 0.27
    height = height * 0.55
cams = []
for i, (label, ang) in enumerate([("front", 0), ("side", 90), ("back", 180)]):
    cam_data = bpy.data.cameras.new(label)
    cam_data.type = "ORTHO"
    cam_data.ortho_scale = height * 1.08 * 3
    cam = bpy.data.objects.new(label, cam_data)
    scene.collection.objects.link(cam)
    cams.append((cam, ang))
# one camera, objects rendered three times by rotating a parent empty: simpler, render three images and stitch
root = bpy.data.objects.new("turn", None)
scene.collection.objects.link(root)
for ob in list(bpy.data.objects):
    if ob.parent is None and ob is not root and ob.type != "CAMERA":
        ob.parent = root
cam = cams[0][0]
cam.data.ortho_scale = height * 1.1
scene.camera = cam
scene.render.resolution_x = 500
images = []
import os
for label, ang in [("front", 0), ("side", 90), ("back", 180)]:
    root.rotation_euler = (0, 0, math.radians(ang))
    root.location = (0, 0, 0)
    cam.location = (centre.x, centre.y - 5.0, centre.z)
    cam.rotation_euler = (math.radians(90), 0, 0)
    p = out.replace(".png", "_%s.png" % label)
    scene.render.filepath = p
    bpy.ops.render.render(write_still=True)
    images.append(p)
# stitch
imgs = [bpy.data.images.load(p) for p in images]
w, h = imgs[0].size
strip = bpy.data.images.new("strip", w * 3, h)
import numpy as np
px = np.zeros((h, w * 3, 4), np.float32)
for i, im in enumerate(imgs):
    a = np.array(im.pixels[:], np.float32).reshape(h, w, 4)
    px[:, i * w:(i + 1) * w] = a
strip.pixels = px.ravel()
strip.filepath_raw = out
strip.file_format = "PNG"
strip.save()
for p in images:
    os.remove(p)
print("PREVIEW", out)
