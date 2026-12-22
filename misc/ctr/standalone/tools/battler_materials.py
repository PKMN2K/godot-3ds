#!/usr/bin/env python3
"""Attach the original material animation and texture banks to an MTE battler GLB.

Input is one extracted battler folder. Use --reader to point at the oras_bch
folder in Blender ORAS. The reader is imported without initializing Blender.
Requires Python 3, numpy and Pillow. No ROM, archive key or network required.
"""

import argparse
import copy
import hashlib
import io
import json
import struct
import sys
import types
from pathlib import Path

import numpy as np
from PIL import Image

EXT = "MTE_battler_materials"
VARIANT = "KHR_materials_variants"
BPP = (32, 24, 16, 16, 16, 16, 16, 8, 8, 8, 4, 4, 4, 8)


def load_reader(folder):
    package = types.ModuleType("oras_bch")
    package.__path__ = [str(folder)]
    sys.modules["oras_bch"] = package
    from oras_bch import material_anim, read_assets, read_pica

    return read_assets, read_pica, material_anim


def require(test, label):
    if not test:
        raise ValueError(label)


def words(*values):
    return struct.pack("<%dI" % len(values), *values)


def textures(source, reader):
    ra, rp, _ = reader
    result = {}
    for part in ra.parts(ra.decompress(source)):
        h = ra.H3D(part)
        for at in h.entries(3):
            name = h.name(at + 28)
            regs = dict(rp.commands(h.data, at))
            dim, pos, fmt = regs[0x82], regs[0x85], h.data[at + 24]
            w, height = (dim >> 16) & 2047, dim & 2047
            n = w * height * BPP[fmt] // 8
            raw = bytes(h.data[pos : pos + n])
            require(
                len(raw) == n and all(8 <= k <= 1024 and not (k & (k - 1)) for k in (w, height)), "Bad texture " + name
            )
            result[name] = (w, height, fmt, raw)
    return result


def states(source, reader):
    # The combined editing BCH resets stencil/blend state. Read those from
    # the original model, omitting the separate shadow model.
    ra, rp, _ = reader
    result = {}
    for part in ra.parts(ra.decompress(source)):
        h = ra.H3D(part)
        for mdl in h.entries(0):
            for at in h.array(mdl + 0x34, 44, 4096):
                mat = h.material(at)
                regs = dict(rp.commands(h.data, h.uint(at) + 0xC8))
                result.setdefault(mat.name, (mat, regs))
            if result:
                return result
    raise ValueError("Missing source model")


def coords(model, name, binary, doc, primitive):
    # Use triangle corners. A seam collapsed by a mirrored fallback UV can
    # have two distinct source coordinates on the same indexed GLB vertex.
    def array(i):
        a = doc["accessors"][i]
        view = doc["bufferViews"][a["bufferView"]]
        dim = {"SCALAR": 1, "VEC3": 3}[a["type"]]
        dt = {5121: "u1", 5123: "<u2", 5125: "<u4", 5126: "<f4"}[a["componentType"]]
        return np.ndarray(
            (a["count"], dim),
            dt,
            binary,
            view.get("byteOffset", 0) + a.get("byteOffset", 0),
            (view.get("byteStride", np.dtype(dt).itemsize * dim), np.dtype(dt).itemsize),
        )

    idx = array(primitive["indices"]).ravel()
    actual = array(primitive["attributes"]["POSITION"])[idx]
    positions, uv, colors = [], [], []
    for mesh in model.meshes:
        if model.materials[mesh.material].name != name:
            continue
        points = mesh.attributes[0]
        tex = mesh.attributes.get(4, np.zeros((len(points), 2)))
        color = mesh.attributes.get(3, np.ones((len(points), 4)))
        for triangles, _, _ in mesh.parts:
            colors.append(color[triangles.ravel(), :4])
            positions.append(points[triangles.ravel(), :3])
            uv.append(tex[triangles.ravel(), :2])
    require(
        np.allclose(np.vstack(positions), actual, atol=0.0001, rtol=0),
        "GLB topology or vertex order changed on " + name,
    )
    uv = np.vstack(uv).reshape(-1, 3, 2)
    require(np.isfinite(uv).all() and np.abs(uv).max() < 16, "Invalid UV on " + name)
    # GLTFDocument converts glTF winding to clockwise on import.
    rgba = np.vstack(colors).reshape(-1, 3, 4)
    require(np.isfinite(rgba).all(), "Invalid vertex color")
    rgb = np.rint(rgba[:, [0, 2, 1], :].clip(0, 1) * 255).astype("u1")
    st = np.rint(uv[:, [0, 2, 1], :] * 2048).astype("<i2")
    return np.concatenate([st.view("u1"), rgb], axis=-1).tobytes()


def encode(glb, bch, pc, regular, shiny, reader):
    ra, rp, ma = reader
    json_size = struct.unpack_from("<I", glb, 12)[0]
    doc = json.loads(glb[20 : 20 + json_size])
    require(len(doc["meshes"]) == 1 and len(doc["buffers"]) == 1, "Expected one skinned mesh")
    binary = bytearray(glb[28 + json_size :])
    # Only remove the suffix appended by this exporter. Never silently discard
    # unknown extensions or materials from another program.
    if EXT in doc.get("extensions", {}):
        previous = doc["extensions"][EXT]
        require(
            previous["version"] == 1 and previous["bufferView"] == len(doc["bufferViews"]) - 1,
            "Use the unmodified fallback GLB",
        )
        for key in (EXT, VARIANT):
            if key in doc["extensions"]:
                del doc["extensions"][key]
                doc["extensionsUsed"].remove(key)
        for primitive in doc["meshes"][0]["primitives"]:
            if VARIANT in primitive.get("extensions", {}):
                del primitive["extensions"][VARIANT]
        for key, count in previous["originalCounts"].items():
            require(key in ("images", "textures", "materials", "bufferViews"), "Invalid saved sizes")
            del doc[key][count:]
        del binary[previous["originalBytes"] :]
    require(VARIANT not in doc.get("extensions", {}), "Input already defines material variants")
    sizes = {key: len(doc[key]) for key in ("images", "textures", "materials", "bufferViews")}
    original = len(binary)
    model_file = ra.H3D(bch)
    model = model_file.model(next(model_file.entries(0)))
    materials = states(pc, reader)
    banks = [textures(src, reader) for src in (regular, shiny)]
    clips = list(ma.clips(model_file))
    primitives = doc["meshes"][0]["primitives"]
    names = [doc["materials"][p["material"]]["name"] for p in primitives]
    require(0 < len(names) <= 16 and len(names) == len(set(names)), "Unexpected material layout")
    views, pixels, uv, surfaces = {}, bytearray(), bytearray(), bytearray()

    def register(name):
        if not name:
            return 0
        if name not in views:
            desc = []
            for bank in banks:
                w, h, fmt, raw = bank[name]
                if desc and bank[name] == banks[0][name]:
                    desc.extend(desc[:4])
                else:
                    desc.extend([w, h, fmt, len(pixels)])
                    pixels.extend(raw)
            views[name] = words(*desc)
        return list(views).index(name) + 1

    def add_view(raw):
        binary.extend(bytes(-len(binary) % 4))
        doc["bufferViews"].append({"buffer": 0, "byteOffset": len(binary), "byteLength": len(raw)})
        binary.extend(raw)
        return len(doc["bufferViews"]) - 1

    animated = {(t.material, (t.target - 21) // 3) for c in clips for t in c.tracks}
    cache = {}
    variant_count = 0
    for name, primitive in zip(names, primitives):
        mat, reg = materials[name]
        raw = coords(model, name, binary, doc, primitive)
        uv.extend(raw)
        effect = name.lower().startswith("fire") or "PokeFire" in mat.shader
        flags = int(effect) | (2 if reg.get(0x101, 0) == 0x76760000 else 0)
        flags |= 4 if reg.get(0x107, 0x1F51) & 4096 else 0
        flags |= 8 if "iris" in name.lower() else 0
        flags |= 16 if reg.get(0x40, 0) else 0
        surfaces.extend(words(len(raw) // 8, flags, reg.get(0x104, 0), reg.get(0x105, 0)))
        for i in range(3):
            mode, x, y, rot, s, t = mat.uv[6 * i : 6 * i + 6]
            require(not rot and not mode, "Unsupported UV rotation or mapping mode on " + name)
            u, v = mat.wrap[2 * i : 2 * i + 2]
            tex = mat.textures[i]
            # The watercolor shader uses the color map. Effects consume all
            # three native units, including their independently moving mask.
            active = i == 0 or effect or mat.cutout or (name, i) in animated
            surfaces.extend(struct.pack("<II4f", register(tex) if active else 0, u | v << 2, x, y, s, t))
        tev = mat.tev
        surfaces.extend(words(tev["update"], tev["buffer"]))
        for stage in tev["stages"]:
            surfaces.extend(words(*stage))
        # Standard KHR variants give other glTF viewers a regular/shiny choice.
        primary = mat.textures[0]
        if not primary or effect or banks[0][primary] == banks[1][primary]:
            continue
        if primary not in cache:
            w, h, fmt, raw = banks[1][primary]
            image = rp.decode(memoryview(raw), fmt, w, h)
            png = io.BytesIO()
            Image.fromarray(image).save(png, format="PNG", compress_level=3)
            doc["images"].append(
                {"name": primary + "_Shiny", "bufferView": add_view(png.getvalue()), "mimeType": "image/png"}
            )
            cache[primary] = len(doc["textures"])
            doc["textures"].append({"source": len(doc["images"]) - 1})
        variant = copy.deepcopy(doc["materials"][primitive["material"]])
        variant["name"] += "_Shiny"
        variant["pbrMetallicRoughness"]["baseColorTexture"] = {"index": cache[primary]}
        primitive.setdefault("extensions", {})[VARIANT] = {
            "mappings": [{"material": len(doc["materials"]), "variants": [0]}]
        }
        doc["materials"].append(variant)
        variant_count += 1

    # Fixed-rate offsets are sampled on the same endpoints as the pose.
    tracks, samples, dynamic = bytearray(), bytearray(), set()
    actions = {a["name"] for a in doc["animations"]}
    for clip in clips:
        require(clip.name in actions, "Material action has no pose " + clip.name)
        slot = int(clip.name.split("_", 1)[0])
        for track in clip.tracks:
            require(track.target in (21, 24, 27), "Unsupported track type")
            if track.material not in names:
                continue
            part = names.index(track.material)
            unit = (track.target - 21) // 3
            start = materials[track.material][0].uv[unit * 6 + 4 : unit * 6 + 6]
            pair = np.empty((clip.samples, 2), dtype="<f4")
            for i, axis in enumerate(track.axes):
                pair[:, i] = start[i] if axis is None else axis
            require(np.isfinite(pair).all() and np.abs(pair).max() < 4096, "Bad UV offsets")
            if (pair == pair[0]).all():
                if np.allclose(pair[0], start, rtol=0, atol=1e-7):
                    continue
                pair = pair[:1]
            else:
                dynamic.add(track.material)
            tracks.extend(words(slot, part * 3 + unit, len(pair), len(samples)))
            samples.extend(pair.tobytes())
    require(len(surfaces) == len(names) * 216, "Bad surface stride")
    meta = surfaces + b"".join(views.values()) + tracks + samples
    offset = 32 + len(meta)
    total = offset + len(uv) + len(pixels)
    header = words(0x31544D42, total, offset + len(uv), len(uv) // 8, len(names), len(views), len(tracks) // 16, offset)
    packet = header + meta + uv + pixels
    require(total <= 8 * 1024 * 1024 and len(views) <= 48 and len(tracks) // 16 <= 864, "Material packet too large")
    ext = {
        "version": 1,
        "bufferView": add_view(packet),
        "sha256": hashlib.sha256(packet).hexdigest(),
        "surfaces": names,
        "textures": list(views),
        "fps": 30,
        "originalCounts": sizes,
        "originalBytes": original,
    }
    doc.setdefault("extensions", {})[EXT] = ext
    doc.setdefault("extensionsUsed", []).append(EXT)
    if variant_count:
        doc["extensions"][VARIANT] = {"variants": [{"name": "Shiny"}]}
        doc["extensionsUsed"].append(VARIANT)
    doc["buffers"][0]["byteLength"] = len(binary)
    binary.extend(bytes(-len(binary) % 4))
    data = json.dumps(doc, separators=(",", ":"), allow_nan=False).encode()
    data += b" " * (-len(data) % 4)
    result = (
        words(0x46546C67, 2, 28 + len(data) + len(binary), len(data), 0x4E4F534A)
        + data
        + words(len(binary), 0x004E4942)
        + binary
    )
    report = dict(
        bytes=total,
        materials=len(names),
        textures=len(views),
        tracks=len(tracks) // 16,
        clips=len(clips),
        dynamic=sorted(dynamic),
        variants=variant_count,
        sha256=ext["sha256"],
    )
    return result, report


if __name__ == "__main__":
    args = argparse.ArgumentParser(description=__doc__)
    args.add_argument("pack", type=Path)
    args.add_argument("output", type=Path)
    args.add_argument("--reader", required=True, type=Path)
    options = args.parse_args()

    def one(pattern):
        matches = list(options.pack.glob(pattern))
        require(len(matches) == 1, "Expected one " + pattern)
        return matches[0].read_bytes()

    result, stats = encode(
        one("MTE/*.glb"),
        one("ORAS/*.bch"),
        one("ORAS/Source/*-Model.pc.lz"),
        one("ORAS/Source/*-Regular.pt.lz"),
        one("ORAS/Source/*-Shiny.pt.lz"),
        load_reader(options.reader),
    )
    with options.output.open("xb") as output:
        output.write(result)
    print(json.dumps(stats))
