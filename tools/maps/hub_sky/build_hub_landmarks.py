"""Blender: -b --python build_hub_landmarks.py -- DOWNLOADS_DIR PREVIEW_DIR OUTPUT.glb."""
import math
import sys
from pathlib import Path

import bpy
import numpy as np
from mathutils import Matrix, Vector

# Cameras matched to the four Tripo delivery previews: the entrance faces -X.
# After rotation the models face -Y in Blender and +Z in Godot.
LIBRARY = [
    ('BannerPress','banner_press',0,3400), ('Vault','vault',0,None),
    ('Forge','smith',0,None), ('Tailor','tailor',0,None),
    ('ArmourHall','armour_hall',1,None), ('Watchtower','watchtower',1,None),
    ('Townhouse','townhouse',1,1700), ('NoticeBoard','notice_board',1,None),
    ('Airship','airship',2,None), ('Pier','pier',2,None), ('Campfire','campfire',2,None),
]


def matched_mesh(before):
    meshes = [o for o in bpy.context.scene.objects if o.type=='MESH' and o not in before]
    (obj,) = meshes
    obj.data.transform(obj.matrix_world)
    obj.parent = None
    obj.matrix_world = Matrix.Identity(4)
    return obj


def thin(obj, limit):
    obj.data.calc_loop_triangles()
    if not limit or len(obj.data.loop_triangles) <= limit:
        return
    bpy.context.view_layer.objects.active = obj
    layer = obj.modifiers.new('Triangle budget', 'DECIMATE')
    layer.ratio = limit / len(obj.data.loop_triangles)
    bpy.ops.object.modifier_apply(modifier=layer.name)


def limits(obj):
    v = list(obj.data.vertices)
    return [Vector([f(a.co[i] for a in v) for i in range(3)]) for f in (min,max)]


def transplant(name, source, limit):
    before = set(bpy.context.scene.objects)
    bpy.ops.import_scene.gltf(filepath=str(source))
    obj = matched_mesh(before)
    obj.name = name
    obj.data.name = name
    obj.data.transform(Matrix.Rotation((-1 if name=='BannerPress' else 1)*math.pi/2,4,'Z'))
    lo, hi = limits(obj)
    span = hi - lo
    center = (lo + hi) / 2
    # The pier preview already puts the central tread at z=0.
    center.z = 0 if name=='Pier' else lo.z
    obj.data.transform(Matrix.Translation(-center))
    if name=='BannerPress':
        obj.data.transform(Matrix.Diagonal((9.0/span.x,5.0/span.y,5.25/span.z,1)))
    if name in ('Airship','Pier') and span.x > span.y:
        obj.data.transform(Matrix.Rotation(math.pi/2,4,'Z'))
    thin(obj,limit)
    assert len(obj.data.materials)==1
    tree = obj.data.materials[0].node_tree
    bsdf = next(n for n in tree.nodes if n.type=='BSDF_PRINCIPLED')
    image = bsdf.inputs['Base Color'].links[0].from_node.image
    return obj,image


def prepare_atlas(rows, index, target):
    atlas = np.ones((1024,1024,4), dtype=np.float32)
    tag = f'HubPaint{index}'
    image = bpy.data.images.new(tag,1024,1024,alpha=False)
    mat = bpy.data.materials.new(tag)
    mat.use_nodes = True
    shader = mat.node_tree.nodes.get('Principled BSDF')
    shader.inputs['Roughness'].default_value=.9
    tex=mat.node_tree.nodes.new('ShaderNodeTexImage')
    tex.image=image
    mat.node_tree.links.new(tex.outputs['Color'],shader.inputs['Base Color'])
    for i,(obj,source) in enumerate(rows):
        x = (i%2)*512
        y = (i//2)*512
        # Duplicate tile edges into the gutter so mip filtering never samples a neighbour.
        source.scale(496,496)
        rgba = np.empty(496*496*4,dtype=np.float32)
        source.pixels.foreach_get(rgba)
        atlas[y:y+512,x:x+512] = np.pad(rgba.reshape(496,496,4),((8,8),(8,8),(0,0)),mode='edge')
        for uv in obj.data.uv_layers.active.uv:
            uv.vector.x=(x+8.5+495*min(1,max(0,uv.vector.x)))/1024
            uv.vector.y=(y+8.5+495*min(1,max(0,uv.vector.y)))/1024
        obj.data.materials[0]=mat
        obj.data.calc_loop_triangles()
        lo,hi=limits(obj)
        print('BANK',obj.name,len(obj.data.loop_triangles),tuple(round(f,3) for f in hi-lo),flush=True)
    image.pixels.foreach_set(atlas.ravel())
    image.update()
    jpeg = target.parent / f'{tag}.jpg'
    image.filepath_raw=str(jpeg)
    image.file_format='JPEG'
    image.save()
    image.pack()


downloads,previews,dest=map(Path,sys.argv[sys.argv.index('--')+1:])
bpy.ops.wm.read_factory_settings(use_empty=True)
groups=[[],[],[]]
for name,stem,index,limit in LIBRARY:
    src=downloads/'01_banner_press'/'banner_press_tripo.glb' if stem=='banner_press' else previews/(stem+'_preview.glb')
    groups[index].append(transplant(name,src,limit))
for i,rows in enumerate(groups):
    prepare_atlas(rows,i,previews)
bpy.ops.export_scene.gltf(filepath=str(dest),export_format='GLB',export_image_format='JPEG',export_jpeg_quality=92)
