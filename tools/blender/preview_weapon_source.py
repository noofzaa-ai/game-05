"""Renders a weapon SOURCE glb (hy3d frame: long axis +Y glTF = +Z Blender, width X, depth Y) front / side / 3-4 views, for
comparison with its concept images (tools/blender/build_weapons_lv15.py, build_spear.py).
  blender --background --factory-startup --python tools/blender/preview_weapon_source.py -- <src.glb> <out_prefix>
Writes <out_prefix>_front.png, _side.png, _34.png (768 px, ortho, EEVEE, light grey background like the concepts).
"""
import math
import sys

import bpy
from mathutils import Vector

args = sys.argv[sys.argv.index("--") + 1:]
SRC, PREFIX = args[0], args[1]

bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.ops.import_scene.gltf(filepath=SRC)
objs = [o for o in bpy.data.objects if o.type == "MESH"]
pts = [o.matrix_world @ Vector(c) for o in objs for c in o.bound_box]
lo = Vector((min(p.x for p in pts), min(p.y for p in pts), min(p.z for p in pts)))
hi = Vector((max(p.x for p in pts), max(p.y for p in pts), max(p.z for p in pts)))
centre = (lo + hi) * 0.5
size = max(hi - lo) * 1.12

scene = bpy.context.scene
scene.render.engine = "BLENDER_EEVEE_NEXT" if "BLENDER_EEVEE_NEXT" in [e.identifier for e in bpy.types.RenderSettings.bl_rna.properties["engine"].enum_items] else "BLENDER_EEVEE"
scene.render.resolution_x = scene.render.resolution_y = 768
scene.render.film_transparent = False
world = bpy.data.worlds.new("w")
scene.world = world
world.use_nodes = True
world.node_tree.nodes["Background"].inputs[0].default_value = (0.68, 0.68, 0.68, 1.0)
world.node_tree.nodes["Background"].inputs[1].default_value = 0.9
scene.view_settings.view_transform = "Standard"
for rot, energy in (((math.radians(50), 0, math.radians(30)), 3.0), ((math.radians(60), 0, math.radians(-140)), 1.2)):
    ld = bpy.data.lights.new("sun", "SUN")
    ld.energy = energy
    lo_ = bpy.data.objects.new("sun", ld)
    lo_.rotation_euler = rot
    scene.collection.objects.link(lo_)
cd = bpy.data.cameras.new("cam")
cd.type = "ORTHO"
cd.ortho_scale = size
cam = bpy.data.objects.new("cam", cd)
scene.collection.objects.link(cam)
scene.camera = cam


def shoot(name, direction):
    d = Vector(direction).normalized()
    cam.location = centre + d * 5.0
    cam.rotation_euler = (-d).to_track_quat("-Z", "Y").to_euler()
    scene.render.filepath = "%s_%s.png" % (PREFIX, name)
    bpy.ops.render.render(write_still=True)


shoot("back", (0, -1, 0))
shoot("gemside", (0, 1, 0))
shoot("side", (1, 0, 0))
shoot("34", (0.6, 0.8, 0.25))
