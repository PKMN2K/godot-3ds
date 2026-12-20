# SPDX-License-Identifier: GPL-3.0-only
"""Create Millbrook, an original, game-free test library in Blender and Wavefront formats."""

import math
import sys
from pathlib import Path

import bpy
from mathutils import Euler

out = Path(sys.argv[sys.argv.index("--") + 1]).resolve()
out.mkdir(parents=True, exist_ok=True)
bpy.ops.wm.read_factory_settings(use_empty=True)
scene = bpy.context.scene
scene["mte_tile_size"] = 1.0


def srgb(hexcode):
    return tuple(int(hexcode[i : i + 2], 16) / 255 for i in (0, 2, 4)) + (1.0,)


def linear(hexcode):
    return tuple(c**2.2 for c in srgb(hexcode))


def make_material(name, color):
    mat = bpy.data.materials.new(name)
    mat.use_nodes = True
    mat.diffuse_color = linear(color)
    mat.node_tree.nodes.get("Principled BSDF").inputs["Base Color"].default_value = linear(color)
    return mat


def painted(name, color_at):
    image = bpy.data.images.new(name, 60, 60)
    data = []
    for y in range(60):
        for x in range(60):
            data.extend(srgb(color_at(x, y)))
    image.pixels.foreach_set(data)
    image.filepath_raw = str(out / (name + ".png"))
    image.file_format = "PNG"
    image.save()
    image.pack()
    mat = make_material(name, "FFFFFF")
    node = mat.node_tree.nodes.new("ShaderNodeTexImage")
    node.image = image
    mat.node_tree.links.new(node.outputs["Color"], mat.node_tree.nodes.get("Principled BSDF").inputs["Base Color"])
    return mat


def brick(x, y):
    row = y // 15
    u = (x + 15 * (row % 2)) % 30
    v = y % 15
    if u < 2 or v < 2:
        return "AB6A48"
    if u == 2 or v == 14:
        return "FFE7A4"
    if v == 2:
        return "C78357"
    return ["E6A563", "FFC47B", "E8A770", "E2975A"][(row + (x + 15 * (row % 2)) // 30) % 4]


def grass(x, y):
    for u, v in [(10, 19), (40, 28), (21, 51), (53, 9)]:
        if (x - u) ** 2 + (y - v) ** 2 < 9:
            return "FFD66B"
        if (x - u) ** 2 + (y - v) ** 2 < 30:
            return "FFF0C0"
    return ["64C36B", "69C670", "6EC76D"][(x // 4 + 5 * (y // 4)) % 3]


def tile(name, x, mat):
    bpy.ops.mesh.primitive_plane_add(size=1, location=(x, 0, 0))
    obj = bpy.context.object
    obj.name = name
    obj.data.materials.append(mat)


tile("Honeybrick Path", -2.25, painted("Honeybrick", brick))
tile("Daisy Meadow", -0.75, painted("Daisies", grass))
tile(
    "Azure Water",
    0.75,
    painted(
        "Ripple",
        lambda x, y: "94EBD9"
        if (y - round(2 * math.sin(x * math.pi / 15))) % 20 < 3 and (x + 5 * (y // 20)) % 30 < 16
        else "32AFC1",
    ),
)
tile(
    "Cedar Boardwalk",
    2.25,
    painted("Timber", lambda x, y: "754533" if x % 12 < 2 else "C28856" if y % 30 else "996046"),
)
mats = {
    name: make_material(name, c)
    for name, c in dict(
        Indigo="363C60",
        Oak="884E32",
        Gold="FFC04D",
        Mint="75E3D1",
        Pine="136964",
        Jade="29A879",
        Leaf="76C952",
        Clay="D45436",
        Poppy="FA7951",
        Milk="FFF0CA",
        Stone="A69986",
        Sky="64D4F5",
        Petal="F293B4",
    ).items()
}
groups = []


def piece(mat, x, y, z, w, d, h, shape=0, angle=0, cap=0.0):
    if shape:
        bpy.ops.mesh.primitive_cone_add(vertices=shape, radius1=0.5, radius2=cap * 0.5, depth=1)
    else:
        bpy.ops.mesh.primitive_cube_add(size=1)
    o = bpy.context.object
    o.location = (x, y, z)
    o.scale = (w, d, h)
    o.rotation_euler = Euler((0, angle, 0))
    o.data.materials.append(mats[mat])
    groups.append(o)


def group(name, x, y):
    bpy.ops.object.select_all(action="DESELECT")
    for ob in groups:
        ob.select_set(True)
    bpy.context.view_layer.objects.active = groups[0]
    bpy.ops.object.join()
    ob = bpy.context.object
    ob.name = name
    ob.location.x += x
    ob.location.y += y
    bpy.ops.object.transform_apply(location=False, rotation=True, scale=True)
    bpy.ops.object.origin_set(type="ORIGIN_GEOMETRY", center="BOUNDS")
    groups.clear()
    return ob


piece("Oak", 0, 0, 0.50, 0.34, 0.34, 1.0, 8, cap=0.8)
for i, (s, z, c) in enumerate([(1.83, 1.11, "Pine"), (1.6, 1.6, "Jade"), (1.24, 2.06, "Leaf")]):
    piece(c, 0, 0, z, s, s, 1.4, 9, cap=0.09)
    for j in range(4):
        a = (j * 2 + 1) * math.pi / 4 + 0.6 * i
        piece("Gold", math.sin(a) * s * 0.39, math.cos(a) * s * 0.39, z - 0.35, 0.136, 0.136, 0.19, 6, cap=0.5)
group("Citrus Pine Tree", -3.8, 3.5)
piece("Indigo", 0, 0, 0.1, 0.58, 0.58, 0.2, 8, cap=0.93)
piece("Oak", 0, 0, 0.72, 0.17, 0.17, 1.24, 8, cap=0.86)
piece("Gold", 0, 0, 1.32, 0.47, 0.47, 0.1, 8, cap=1)
piece("Milk", 0, 0, 1.6, 0.42, 0.42, 0.49, 6, cap=1)
piece("Indigo", 0, 0, 1.99, 0.76, 0.76, 0.37, 8, cap=0.1)
piece("Gold", 0, 0, 2.2, 0.13, 0.13, 0.15, 8, cap=0.2)
group("Lantern Post", 3, 2.2)
for x in [-0.25, 0.02, 0.21]:
    piece("Leaf", x, 0, 0.14, 0.39, 0.53, 0.30, 7, cap=0.4)
    piece("Petal", x, -0.02, 0.32, 0.32, 0.32, 0.14, 6, cap=0.55)
    piece("Gold", x, -0.02, 0.397, 0.13, 0.13, 0.06, 6, cap=0.96)
group("Pink Flower", 4.4, 2.2)
# Windmill, one mesh containing a tapered tower, windows and a four-blade rotor.
piece("Stone", 0, 0, 0.19, 2.40, 2.40, 0.38, 12, cap=0.98)
piece("Milk", 0, 0, 1.43, 2.31, 2.31, 2.35, 12, cap=0.79)
piece("Clay", 0, 0, 2.64, 2.18, 2.18, 0.23, 12, cap=1)
piece("Poppy", 0, 0, 3.20, 2.25, 2.25, 0.99, 12, cap=0.18)
piece("Gold", 0, 0, 3.76, 0.23, 0.23, 0.27, 8, cap=0.3)
piece("Oak", 0, -1.12, 0.65, 0.59, 0.19, 1.28)
piece("Gold", 0.17, -1.239, 0.59, 0.088, 0.066, 0.088)
for side in (-1, 1):
    piece("Indigo", side * 0.66, -0.812, 1.00, 0.42, 0.23, 0.68)
    piece("Sky", side * 0.66, -0.952, 1.00, 0.29, 0.065, 0.52)
    piece("Milk", side * 0.66, -0.996, 1.04, 0.33, 0.045, 0.06)
    piece("Clay", side * 0.66, -1, 0.65, 0.53, 0.12, 0.10)
for i in range(4):
    a = 0.68 + i * math.pi / 2
    for r, offset, w, h, c, y in [
        (0.88, 0, 0.11, 1.74, "Oak", -1.27),
        (1.11, 0.17, 0.34, 1.13, "Milk", -1.29),
        (1.63, 0.17, 0.38, 0.11, "Poppy", -1.32),
        (0.56, 0.17, 0.38, 0.08, "Clay", -1.32),
    ]:
        piece(
            c,
            math.sin(a) * r + math.cos(a) * offset,
            y,
            2.13 + math.cos(a) * r - math.sin(a) * offset,
            w,
            0.09,
            h,
            angle=a,
        )
piece("Gold", 0, -1.355, 2.13, 0.31, 0.22, 0.31, angle=0.7854)
group("Hilltop Windmill", 0, 3.4)
for area in bpy.context.screen.areas:
    if area.type == "VIEW_3D":
        area.spaces.active.shading.type = "MATERIAL"
        area.spaces.active.region_3d.view_location = (0, 2, 1)
        area.spaces.active.region_3d.view_distance = 11
bpy.ops.object.select_all(action="DESELECT")
bpy.ops.wm.save_as_mainfile(filepath=str(out / "Millbrook.blend"), relative_remap=True)
bpy.ops.wm.obj_export(
    filepath=str(out / "Millbrook.obj"), export_triangulated_mesh=True, path_mode="STRIP", export_materials=True
)
