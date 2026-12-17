# SPDX-License-Identifier: GPL-3.0-only
"""Create Millbrook, an original, game-free test library in Blender and Wavefront formats."""
import bpy
import math
import sys
from pathlib import Path
from mathutils import Vector, Euler

out = Path(sys.argv[sys.argv.index("--")+1]).resolve()
out.mkdir(parents=True,exist_ok=True)
bpy.ops.wm.read_factory_settings(use_empty=True)
scene = bpy.context.scene
scene["mte_tile_size"] = 1.0


def linear(hexcode):
    return tuple((int(hexcode[i:i+2],16)/255)**2.2 for i in (0,2,4)) + (1.0,)


def make_material(name, color):
    mat=bpy.data.materials.new(name)
    mat.use_nodes=True
    mat.diffuse_color=linear(color)
    mat.node_tree.nodes.get("Principled BSDF").inputs["Base Color"].default_value=linear(color)
    return mat


def painted(name, color_at):
    image=bpy.data.images.new(name,60,60)
    data=[]
    for y in range(60):
        for x in range(60):
            data.extend(linear(color_at(x,y)))
    image.pixels.foreach_set(data)
    image.filepath_raw=str(out/(name+".png"))
    image.file_format="PNG"
    image.save()
    image.pack()
    mat=make_material(name,"FFFFFF")
    node=mat.node_tree.nodes.new("ShaderNodeTexImage")
    node.image=image
    mat.node_tree.links.new(node.outputs["Color"],mat.node_tree.nodes.get("Principled BSDF").inputs["Base Color"])
    return mat


def brick(x,y):
    row=y//15
    u=(x+15*(row%2))%30
    v=y%15
    if u<2 or v<2:return "AB6A48"
    if u==2 or v==14:return "FFE7A4"
    if v==2:return "C78357"
    return ["E6A563","FFC47B","E8A770","E2975A"][(row+(x+15*(row%2))//30)%4]


def grass(x,y):
    for u,v in [(10,19),(40,28),(21,51),(53,9)]:
        if (x-u)**2+(y-v)**2 < 9:return "FFD66B"
        if (x-u)**2+(y-v)**2 < 30:return "FFF0C0"
    return ["64C36B","69C670","6EC76D"][(x//4+5*(y//4))%3]


def tile(name, x, mat):
    bpy.ops.mesh.primitive_plane_add(size=1,location=(x,0,0))
    obj=bpy.context.object
    obj.name=name
    obj.data.materials.append(mat)


tile("Honeybrick Path",-2.25,painted("Honeybrick",brick))
tile("Daisy Meadow",-.75,painted("Daisies",grass))
tile("Azure Water",.75,painted("Ripple",lambda x,y:"94EBD9" if (y-round(2*math.sin(x*math.pi/15)))%20<3 and (x+5*(y//20))%30<16 else "32AFC1"))
tile("Cedar Boardwalk",2.25,painted("Timber",lambda x,y:"754533" if x%12<2 else "C28856" if y%30 else "996046"))
mats={name:make_material(name,c) for name,c in dict(
    Indigo="363C60", Oak="884E32", Gold="FFC04D", Mint="75E3D1", Pine="136964",
    Jade="29A879", Leaf="76C952", Clay="D45436", Poppy="FA7951", Milk="FFF0CA",
    Stone="A69986", Sky="64D4F5", Petal="F293B4").items()}
groups=[]


def piece(mat,x,y,z,w,d,h,shape=0,angle=0,cap=.0):
    if shape:
        bpy.ops.mesh.primitive_cone_add(vertices=shape,radius1=.5,radius2=cap*.5,depth=1)
    else:
        bpy.ops.mesh.primitive_cube_add(size=1)
    o=bpy.context.object
    o.location=(x,y,z)
    o.scale=(w,d,h)
    o.rotation_euler=Euler((0,angle,0))
    o.data.materials.append(mats[mat])
    groups.append(o)


def group(name,x,y):
    bpy.ops.object.select_all(action="DESELECT")
    for ob in groups:ob.select_set(True)
    bpy.context.view_layer.objects.active=groups[0]
    bpy.ops.object.join()
    ob=bpy.context.object
    ob.name=name
    ob.location.x+=x
    ob.location.y+=y
    bpy.ops.object.transform_apply(location=False,rotation=True,scale=True)
    bpy.ops.object.origin_set(type="ORIGIN_GEOMETRY",center="BOUNDS")
    groups.clear()
    return ob


piece("Oak",0,0,.50,.34,.34,1.0,8,cap=.8)
for i,(s,z,c) in enumerate([(1.83,1.11,"Pine"),(1.6,1.6,"Jade"),(1.24,2.06,"Leaf")]):
    piece(c,0,0,z,s,s,1.4,9,cap=.09)
    for j in range(4):
        a=(j*2+1)*math.pi/4+.6*i
        piece("Gold",math.sin(a)*s*.39,math.cos(a)*s*.39,z-.35,.136,.136,.19,6,cap=.5)
group("Citrus Pine Tree",-3.8,3.5)
piece("Indigo",0,0,.1,.58,.58,.2,8,cap=.93)
piece("Oak",0,0,.72,.17,.17,1.24,8,cap=.86)
piece("Gold",0,0,1.32,.47,.47,.1,8,cap=1)
piece("Milk",0,0,1.6,.42,.42,.49,6,cap=1)
piece("Indigo",0,0,1.99,.76,.76,.37,8,cap=.1)
piece("Gold",0,0,2.2,.13,.13,.15,8,cap=.2)
group("Lantern Post",3,2.2)
for x in [-.25,.02,.21]:
    piece("Leaf",x,0,.14,.39,.53,.30,7,cap=.4)
    piece("Petal",x,-.02,.32,.32,.32,.14,6,cap=.55)
    piece("Gold",x,-.02,.397,.13,.13,.06,6,cap=.96)
group("Pink Flower",4.4,2.2)
# Windmill, one mesh containing a tapered tower, windows and a four-blade rotor.
piece("Stone",0,0,.19,2.40,2.40,.38,12,cap=.98)
piece("Milk",0,0,1.43,2.31,2.31,2.35,12,cap=.79)
piece("Clay",0,0,2.64,2.18,2.18,.23,12,cap=1)
piece("Poppy",0,0,3.20,2.25,2.25,.99,12,cap=.18)
piece("Gold",0,0,3.76,.23,.23,.27,8,cap=.3)
piece("Oak",0,-1.12,.65,.59,.19,1.28)
piece("Gold",.17,-1.239,.59,.088,.066,.088)
for side in (-1,1):
    piece("Indigo",side*.66,-.812,1.00,.42,.23,.68)
    piece("Sky",side*.66,-.952,1.00,.29,.065,.52)
    piece("Milk",side*.66,-.996,1.04,.33,.045,.06)
    piece("Clay",side*.66,-1,.65,.53,.12,.10)
for i in range(4):
    a=.68+i*math.pi/2
    for r,side,w,h,c,y in [(.88,0,.11,1.74,"Oak",-1.27),(1.11,.17,.34,1.13,"Milk",-1.29),
                            (1.63,.17,.38,.11,"Poppy",-1.32),(.56,.17,.38,.08,"Clay",-1.32)]:
        piece(c,math.sin(a)*r+math.cos(a)*side,y,2.13+math.cos(a)*r-math.sin(a)*side,w,.09,h,angle=a)
piece("Gold",0,-1.355,2.13,.31,.22,.31,angle=.7854)
group("Hilltop Windmill",0,3.4)
for area in bpy.context.screen.areas:
    if area.type=="VIEW_3D":
        area.spaces.active.shading.type="MATERIAL"
        area.spaces.active.region_3d.view_location=(0,2,1)
        area.spaces.active.region_3d.view_distance=11
bpy.ops.object.select_all(action="DESELECT")
bpy.ops.wm.save_as_mainfile(filepath=str(out/"Millbrook.blend"),relative_remap=True)
bpy.ops.wm.obj_export(filepath=str(out/"Millbrook.obj"), export_triangulated_mesh=True, path_mode="STRIP", export_materials=True)
