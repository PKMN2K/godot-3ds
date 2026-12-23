# SPDX-License-Identifier: GPL-3.0-only
"""Run with Blender in background mode, after opening the user's trusted scene."""

import hashlib
import math
import re
import struct
import sys
from array import array
from pathlib import Path

import bpy

# Order is part of the MTB1 interchange format. Heights use Blender Z.
KINDS = ("OBJECT", "GRASS", "PATH", "TALL_GRASS", "SAND", "WATER", "WALKWAY", "ROCK", "INDOOR", "CAVE")
WORDS = {
    "TALL_GRASS": ("tall grass", "tallgrass", "wild grass", "encounter"),
    "WATER": ("water", "river", "stream", "pond", "lake", "sea"),
    "WALKWAY": ("walkway", "boardwalk", "bridge", "plank"),
    "SAND": ("sand", "beach", "desert"),
    "PATH": ("path", "trail", "road", "brick", "pavers", "cobble", "stone path"),
    "CAVE": ("cave floor", "cavern", "tunnel floor"),
    "INDOOR": ("floor", "indoor", "carpet"),
    "ROCK": ("wall", "blocked", "cliff"),
    "GRASS": ("grass", "lawn", "turf", "meadow", "ground", "field", "moss"),
}
PROPS = (
    "prop",
    "object",
    "building",
    "tree",
    "bush",
    "house",
    "rock",
    "boulder",
    "stone",
    "sign",
    "lamp",
    "flower",
    "fence",
    "decor",
    "arch",
    "create",
    "statue",
    "bench",
)


def words(text):
    return " " + re.sub(r"[^a-z0-9]+", " ", re.sub(r"([a-z])([A-Z])", r"\1 \2", text).lower()) + " "


def matches(text, choices):
    return any(" " + term + " " in text for term in choices)


def classify(obj, ext, unit, max_side=16):
    role = str(obj.get("mte_role", "AUTO")).upper()
    if role not in ("AUTO", "TERRAIN", "OBJECT", "PROP"):
        raise ValueError(f"{obj.name} has an unknown mte_role")
    explicit = str(obj.get("mte_behavior", "")).upper().replace(" ", "_")
    if explicit and explicit not in KINDS:
        raise ValueError(f"{obj.name} has an unknown mte_behavior")
    name = words(obj.name)
    groups = words(" ".join(c.name for c in obj.users_collection))
    guessed = next((k for k, v in WORDS.items() if matches(name, v)), "")
    prefix = name.strip().partition(" ")[0]
    if role == "AUTO":
        if explicit:
            role = "OBJECT" if explicit == "OBJECT" else "TERRAIN"
        elif prefix in ("prop", "object"):
            role = "OBJECT"
        elif prefix in ("terrain", "tile"):
            role = "TERRAIN"
        elif matches(groups, ("props", "objects", "buildings", "scenery", "decorations")):
            role = "OBJECT"
        elif matches(groups, ("terrain", "tiles", "ground", "floors")):
            role = "TERRAIN"
        elif matches(name, PROPS) and not guessed:
            role = "OBJECT"
        else:
            role = "TERRAIN" if guessed or ext.z < 0.22 * min(ext.x, ext.y) else "OBJECT"
    is_tile = role == "TERRAIN"
    if explicit and ((explicit == "OBJECT") == is_tile):
        raise ValueError(f"{obj.name} has conflicting role and behavior")
    kind = (explicit or guessed or "GRASS") if is_tile else "OBJECT"
    width, depth = (
        (1, 1)
        if is_tile
        else tuple(
            int(obj.get(attr, max(1, math.ceil(size / unit - 0.001))))
            for attr, size in (("mte_width", ext.x), ("mte_depth", ext.y))
        )
    )
    if not (1 <= width <= max_side and 1 <= depth <= max_side):
        raise ValueError(
            f"{obj.name} needs a 1–{max_side} tile footprint. Set the scene's mte_tile_size in Blender units."
        )
    solid = not is_tile and bool(obj.get("mte_solid", not matches(name, ("flower", "decoration", "decal"))))
    return KINDS.index(kind), width, depth, solid


def material_source(mat):
    if mat is None:
        return (0.6, 0.6, 0.6, 1.0), None
    if mat.use_nodes:
        nodes = mat.node_tree.nodes
        output = next((n for n in nodes if n.type == "OUTPUT_MATERIAL" and n.is_active_output), None)
        if not output or not output.inputs["Surface"].is_linked:
            raise ValueError(f"{mat.name} needs a connected surface shader")
        shader = output.inputs["Surface"].links[0].from_node
        if shader.type not in ("BSDF_PRINCIPLED", "BSDF_DIFFUSE"):
            raise ValueError(f"Bake {mat.name} to a base color image before importing")
        base = shader.inputs["Base Color" if shader.type == "BSDF_PRINCIPLED" else "Color"]
        if base.is_linked:
            node = base.links[0].from_node
            if node.type != "TEX_IMAGE" or not node.image or node.projection != "FLAT":
                raise ValueError(f"Bake {mat.name} to a flat UV image before importing")
            if node.inputs["Vector"].is_linked and node.inputs["Vector"].links[0].from_node.type not in (
                "UVMAP",
                "TEX_COORD",
            ):
                raise ValueError(f"Apply the UV mapping of {mat.name} before importing")
            return None, node.image
        return tuple(base.default_value), None
    return tuple(mat.diffuse_color), None


def srgb(v):
    v = max(0.0, min(1.0, v))
    return round(255 * (12.92 * v if v <= 0.0031308 else 1.055 * v ** (1 / 2.4) - 0.055))


def encoded_byte(v):
    return round(255 * v)


def pixels(mat):
    # 60x60 interior and a duplicated two-pixel border to prevent sampling adjacent swatches.
    color, image = material_source(mat)
    if color is not None:
        if color[3] < 0.999:
            raise ValueError("Only opaque tiles are supported. Make the base color opaque.")
        return bytes([*(srgb(c) for c in color[:3]), 255]) * 4096, False
    w, h = image.size
    if w * h == 0 or w * h > 16777216 or len(image.pixels) != 4 * w * h:
        raise ValueError(f"Missing or oversized image {image.name}. Pack it in the scene, up to 16 megapixels.")
    buf = array("f", [0.0]) * (w * h * 4)
    image.pixels.foreach_get(buf)
    # Blender exposes byte-backed sRGB images as normalized, already encoded
    # samples. Float buffers and linear materials still need the transfer curve.
    encode = encoded_byte if not image.is_float and image.colorspace_settings.name == "sRGB" else srgb
    block = bytearray()
    for y in range(64):
        for x in range(64):
            u, v = (min(59, max(0, n - 2)) for n in (x, y))
            i = (int((v + 0.5) * h / 60) * w + int((u + 0.5) * w / 60)) * 4
            if buf[i + 3] < 0.99:
                raise ValueError(f"Bake the transparency of {image.name} onto an opaque background")
            block.extend([encode(buf[i]), encode(buf[i + 1]), encode(buf[i + 2]), 255])
    return bytes(block), True


def meshes(scene):
    groups = {}
    for obj in sorted(scene.objects, key=lambda o: o.name):
        if obj.type not in ("MESH", "CURVE", "FONT", "SURFACE") or obj.hide_render:
            continue
        root = obj
        parent = obj.parent
        while parent and parent.type in ("MESH", "EMPTY"):
            if parent.type == "MESH" or "mte_role" in parent or "mte_name" in parent:
                root = parent
            parent = parent.parent
        if obj.get("mte_ignore") or root.get("mte_ignore") or root.hide_render:
            continue
        groups.setdefault(root, []).append(obj)
    if not 1 <= len(groups) <= 128:
        raise ValueError("Use 1–128 visible mesh assets. Exclude helpers with mte_ignore.")
    return groups


def convert(scene, max_side=16):
    from mathutils import Vector

    unit = float(scene.get("mte_tile_size", 1.0))
    if not math.isfinite(unit) or unit <= 0:
        raise ValueError("Set a positive mte_tile_size")
    deps = bpy.context.evaluated_depsgraph_get()
    slots, colors, assets = {}, [], []
    names = set()
    sun = Vector((-0.42, -0.56, 0.80)).normalized()
    total = 0
    for root, parts in meshes(scene).items():
        name = str(root.get("mte_name", root.name)).replace("_", " ").strip()
        if not name or len(name.encode()) > 120 or not name.isprintable() or name.casefold() in names:
            raise ValueError(f"Give every brush a distinct printable name of at most 120 bytes ({name!r})")
        names.add(name.casefold())
        tris = []
        for obj in parts:
            current = obj.evaluated_get(deps)
            mesh = current.to_mesh()
            try:
                mesh.calc_loop_triangles()
                mat = current.matrix_world
                reverse = mat.to_3x3().determinant() < 0
                uv = mesh.uv_layers.active
                for tri in mesh.loop_triangles:
                    order = (0, 2, 1) if reverse else (0, 1, 2)
                    pos = [mat @ mesh.vertices[tri.vertices[j]].co for j in order]
                    normal = (pos[1] - pos[0]).cross(pos[2] - pos[0])
                    if normal.length < 1e-9 * unit * unit:
                        continue
                    material = (
                        current.material_slots[tri.material_index].material
                        if tri.material_index < len(current.material_slots)
                        else None
                    )
                    if material not in slots:
                        if len(colors) >= 64:
                            raise ValueError("Use at most 64 materials per tileset")
                        block, textured = pixels(material)
                        slots[material] = len(colors), textured
                        colors.append(block)
                    slot, textured = slots[material]
                    if textured and uv is None:
                        raise ValueError(f"{obj.name} needs a UV map for its image")
                    points = [tuple(uv.data[tri.loops[j]].uv) for j in order] if textured else [(0.5, 0.5)] * 3
                    if any(not (-0.0001 <= v <= 1.0001) for point in points for v in point):
                        raise ValueError(f"Pack {obj.name}'s UVs inside the 0–1 square")
                    shade = 0.66 + 0.34 * max(0.0, normal.normalized().dot(sun))
                    tris.append((pos, points, slot, shade))
                    total += 1
                    if len(tris) > 4096 or total > 32768:
                        raise ValueError(
                            "Reduce the mesh complexity. Maximum 4096 triangles per brush and 32768 per set."
                        )
            finally:
                current.to_mesh_clear()
        if not tris:
            raise ValueError(f"{name} has no usable triangles")
        low, high = [Vector(fn(p[i] for tri in tris for p in tri[0]) for i in range(3)) for fn in (min, max)]
        ext = high - low
        kind, w, d, solid = classify(root, ext, unit, max_side)
        if min(ext.x, ext.y) < unit * 1e-6 and kind:
            raise ValueError(f"{name} needs a horizontal surface")
        scale = min(1 / unit, w / max(ext.x, 1e-10), d / max(ext.y, 1e-10))
        if kind and ext.z > 0.35 * max(ext.x, ext.y):
            raise ValueError(f"{name} has a high relief. Mark it as an object or flatten the tile.")
        if not kind and ext.z * scale > 24:
            raise ValueError(f"Reduce {name}'s height or increase mte_tile_size")
        verts = []
        for pos, points, slot, shade in tris:
            row = []
            for p, (u, v) in zip(pos, points):
                x, z = p.x - low.x, high.y - p.y
                if kind:
                    px, py, pz = (
                        x / ext.x,
                        (p.z - low.z) * min(1 / max(ext.x, ext.y), 0.12 / max(ext.z, 1e-10)),
                        z / ext.y,
                    )
                else:
                    px, py, pz = (
                        (w - ext.x * scale) * 0.5 + x * scale,
                        (p.z - low.z) * scale,
                        (d - ext.y * scale) * 0.5 + z * scale,
                    )
                row.extend((px, py, pz, 2.5 + 59 * u, 2.5 + 59 * v))
            verts.append((slot, row, shade))
        assets.append((name, kind, w, d, solid, verts))
    side = next(n for n in (1, 2, 4, 8) if len(colors) <= n * n)
    edge = side * 64
    atlas = bytearray(edge * edge * 4)
    for i, block in enumerate(colors):
        for j in range(64):
            off = 4 * ((i // side * 64 + j) * edge + (i % side) * 64)
            atlas[off : off + 256] = block[j * 256 : j * 256 + 256]
    result = bytearray(struct.pack(">4sHH", b"MTB1", edge, len(assets))) + atlas
    for name, kind, w, d, solid, verts in assets:
        label = name.encode("utf-8")
        result.extend(struct.pack(">H", len(label)) + label)
        result.extend(struct.pack(">BBBBH", kind, w, d, solid, len(verts)))
        for slot, row, shade in verts:
            for i in range(3):
                row[i * 5 + 3] = ((slot % side) * 64 + row[i * 5 + 3]) / edge
                row[i * 5 + 4] = ((slot // side) * 64 + row[i * 5 + 4]) / edge
            result.extend(struct.pack(">16f", *row, shade))
        print("MTE brush", name, KINDS[kind], w, d, len(verts))
    return result + hashlib.sha256(result).digest()


if __name__ == "__main__":
    args = sys.argv[sys.argv.index("--") + 1 :]
    destination = Path(args[0])
    # The source-backed map workshop still uses its original footprint format.
    standalone = args[1:2] == ["--standalone"]
    if standalone:
        del args[1]
    try:
        if len(args) > 1:
            source = Path(args[1])
            if source.suffix.lower() != ".obj":
                raise ValueError("Expected a Wavefront OBJ file")
            bpy.ops.wm.read_factory_settings(use_empty=True)
            objects = 0
            with source.open("rb") as stream:
                for line in stream:
                    fields = line.strip().split(None, 1)
                    if len(fields) < 2:
                        continue
                    if fields[0] == b"o":
                        objects += 1
                    if fields[0] == b"mtllib":
                        path = fields[1].decode("utf-8", "replace").split("#", 1)[0].strip().strip('"')
                        path = path.replace("\\", "/")
                        if not (source.parent / path).is_file() and not all(
                            (source.parent / name).is_file() for name in path.split()
                        ):
                            raise ValueError(f"Missing {path}. Keep the OBJ, MTL and images together.")
            # Use named groups for exporters that put all assets inside a single object.
            bpy.ops.wm.obj_import(
                filepath=str(source), use_split_objects=True, use_split_groups=objects < 2, validate_meshes=True
            )
        data = convert(bpy.context.scene, 64 if standalone else 16)
        with destination.open("xb") as f:
            f.write(data)
    except Exception as exc:
        print("MTE ERROR", exc, flush=True)
        raise
