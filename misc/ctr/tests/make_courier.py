"""Build the original Sunstone Cay courier as a self-contained, skinned glTF 2.0 file."""

import json
import math
import struct
from math import cos, pi, sin
from pathlib import Path
from typing import Any, Dict, List

# All coordinates are in meters, Y up, facing +Z.
nodes: List[Dict[str, Any]] = []
joints, origins = {}, {}
positions, normals, colors, bones, weights, triangles = [], [], [], [], [], []


def sub(a, b):
    return tuple(i - j for i, j in zip(a, b))


def joint(name, xyz, parent=None):
    idx = len(nodes)
    joints[name] = idx
    origins[name] = xyz
    if parent:
        nodes[joints[parent]].setdefault("children", []).append(idx)
        xyz = sub(xyz, origins[parent])
    nodes.append(dict(name=name, translation=xyz))


joint("Hips", (0, 0.54, 0))
joint("Spine", (0, 0.63, 0), "Hips")
joint("Head", (0, 1.01, 0.015), "Spine")
joint("Eyes", (0, 1.305, 0.285), "Head")
joint("Tail", (0, 0.59, -0.135), "Hips")
joint("Tuft", (0, 0.675, -0.505), "Tail")
joint("Ribbon", (0, 0.94, -0.19), "Spine")
for sign, side in [(-1, "R"), (1, "L")]:
    joint("Ear" + side, (sign * 0.238, 1.48, 0), "Head")
    joint("Arm" + side, (sign * 0.223, 0.885, 0), "Spine")
    joint("Elbow" + side, (sign * 0.296, 0.693, 0.01), "Arm" + side)
    joint("Thigh" + side, (sign * 0.122, 0.55, 0), "Hips")
    joint("Knee" + side, (sign * 0.122, 0.335, 0.02), "Thigh" + side)
    joint("Foot" + side, (sign * 0.122, 0.105, 0), "Knee" + side)
    joint("Sash" + side, (sign * 0.108, 0.954, -0.16), "Spine")


def color(code):
    # The display shader expects a display-space tint per vertex.
    return tuple(int(code[i : i + 2], 16) / 255 for i in (0, 2, 4)) + (1.0,)


def rotate(v, axis, angle):
    a = list(v)
    i, j = (axis + 1) % 3, (axis + 2) % 3
    a[i], a[j] = a[i] * cos(angle) - a[j] * sin(angle), a[i] * sin(angle) + a[j] * cos(angle)
    return tuple(a)


def vertex(p, n, c, b):
    positions.append(p)
    normals.append(n)
    colors.append(color(c))
    mix = [(b, 1.0)] if isinstance(b, str) else b
    bones.append(tuple([joints[k] for k, w in mix] + [0] * (4 - len(mix))))
    weights.append(tuple([w for k, w in mix] + [0.0] * (4 - len(mix))))


# Cross sections allow flexible weighted elbows, legs and the tail.
def lathe(center, rows, col, joint, seg=10, turn=(), phase=0):
    start = len(positions)
    for k, row in enumerate(rows):
        y, rx, rz, *other = row
        cx, cz = other[:2] if len(other) >= 2 else (0.0, 0.0)
        c = other[2] if len(other) > 2 else col
        b = other[3] if len(other) > 3 else joint
        hi, lo = rows[min(len(rows) - 1, k + 1)], rows[max(k - 1, 0)]
        slope = (hi[1] - lo[1]) / max(hi[0] - lo[0], 1e-5)
        for j in range(seg):
            a = 2 * pi * j / seg + phase
            xyz = (cx + rx * sin(a), y, cz + rz * cos(a))
            n = (sin(a), -slope, cos(a) * max(0.4, min(2.0, rx / max(rz, 0.001))))
            for axis, deg in turn:
                xyz = rotate(xyz, axis, math.radians(deg))
                n = rotate(n, axis, math.radians(deg))
            size = math.sqrt(sum(t * t for t in n))
            vertex(tuple(t + o for t, o in zip(xyz, center)), tuple(t / size for t in n), c, b)
            if k:
                ia = start + (k - 1) * seg + j
                ib = start + (k - 1) * seg + (j + 1) % seg
                triangles.extend([ia, ib, ia + seg, ib, ib + seg, ia + seg])


def oval(xyz, r, col, b, n=10, turn=(), nr=6):
    rows = []
    for k in range(nr + 1):
        a = -pi * 0.5 + pi * k / nr
        rows.append((r[1] * sin(a), max(0, cos(a)) * r[0], max(0, cos(a)) * r[2]))
    lathe(xyz, rows, col, b, n, turn)


def pack(xyz, r, col, b, turn=()):
    x, y, z = r
    lathe(
        xyz,
        [
            (-y, 0, 0),
            (-y * 0.99, x * 0.86, z * 0.86),
            (-y * 0.7, x, z),
            (y * 0.7, x, z),
            (y * 0.99, x * 0.86, z * 0.86),
            (y, 0, 0),
        ],
        col,
        b,
        8,
        turn,
        pi / 8,
    )


fur = "fa822c"
flame = "e95422"
gold = "ffbd46"
cream = "ffedc7"
white = "fffff1"
ink = "1b1930"
auburn = "562636"
blue = "144460"
teal = "089da3"
mint = "4aefca"
red = "cb382e"
tan = "c87339"
# Pilot jacket, shorts, belt and collar.
oval((0, 0.57, 0), (0.225, 0.125, 0.166), ink, "Hips", 12)
lathe(
    (0, 0, 0),
    [
        (0.535, 0, 0),
        (0.55, 0.214, 0.167, 0, 0, ink, "Hips"),
        (0.585, 0.237, 0.176, 0, 0, blue, "Hips"),
        (0.72, 0.214, 0.162, 0, 0, blue, [("Spine", 0.68), ("Hips", 0.32)]),
        (0.89, 0.24, 0.18),
        (0.97, 0.15, 0.135),
        (1.0, 0, 0),
    ],
    blue,
    "Spine",
    14,
)
pack((0, 0.771, 0.164), (0.019, 0.168, 0.014), gold, "Spine")
pack((0, 0.603, 0.177), (0.062, 0.035, 0.018), gold, "Hips")
oval((0, 0.978, 0), (0.302, 0.094, 0.244), teal, "Spine", 14)
oval((0, 1.006, 0.026), (0.285, 0.068, 0.246), mint, "Spine", 14)
oval((0.018, 0.934, 0.208), (0.125, 0.107, 0.05), teal, "Spine", 8, ((2, 26),))
oval((0.016, 0.972, 0.231), (0.062, 0.047, 0.029), gold, "Spine", 8)
# Warm leather postal pack with dark piping and folded envelope.
pack((0, 0.755, -0.178), (0.219, 0.202, 0.112), auburn, "Spine")
pack((0, 0.765, -0.235), (0.194, 0.153, 0.093), tan, "Spine")
pack((0, 0.819, -0.31), (0.19, 0.072, 0.03), gold, "Spine")
pack((0, 0.754, -0.337), (0.051, 0.064, 0.017), auburn, "Spine")
oval((0, 0.75, -0.356), (0.027, 0.027, 0.013), gold, "Spine", 7)
# Two flexible locks of scarf behind the shoulders.
for sign, side in [(-1, "R"), (1, "L")]:
    pack((0.163 * sign, 0.807, 0.124), (0.028, 0.155, 0.034), tan, "Spine", ((2, -9 * sign),))
    pack((0.16 * sign, 0.865, 0.151), (0.038, 0.027, 0.014), gold, "Spine")
    lathe(
        (0.108 * sign, 0.954, -0.16),
        [(-0.42, 0, 0), (-0.32, 0.071, 0.018), (-0.11, 0.062, 0.019), (0, 0.034, 0.014)],
        teal if sign < 0 else mint,
        "Sash" + side,
        6,
        ((0, 45), (2, 34 * sign)),
    )
# Tail extends behind the body. The curved white tip has its own joint.
lathe(
    (0, 0.59, -0.135),
    [
        (0, 0, 0),
        (0.11, 0.077, 0.075),
        (0.24, 0.126, 0.13, 0.01, 0.025, flame),
        (0.34, 0.145, 0.15, 0.02, 0.065, fur, [("Tail", 0.58), ("Tuft", 0.42)]),
        (0.42, 0.155, 0.15, 0.025, 0.102, fur, [("Tail", 0.24), ("Tuft", 0.76)]),
        (0.45, 0.155, 0.145, 0.03, 0.128, cream, "Tuft"),
        (0.56, 0.111, 0.1, 0.06, 0.194, white, "Tuft"),
        (0.655, 0, 0, 0.1, 0.29, white, "Tuft"),
    ],
    flame,
    "Tail",
    10,
    ((0, -90),),
)
# Face, cheek tufts and inset ears.
lathe(
    (0, 1.355, 0.025),
    [
        (-0.337, 0, 0),
        (-0.295, 0.265, 0.206, 0, 0, cream),
        (-0.195, 0.382, 0.316, 0, 0, cream),
        (-0.086, 0.441, 0.357, 0, 0, fur),
        (0.062, 0.417, 0.344),
        (0.187, 0.346, 0.28),
        (0.281, 0.22, 0.185),
        (0.313, 0, 0),
    ],
    fur,
    "Head",
    16,
)
for s, side in [(-1, "R"), (1, "L")]:
    ear = "Ear" + side
    tilt = ((2, -s * 20),)
    lathe(
        (0.226 * s, 1.458, 0),
        [
            (-0.05, 0, 0),
            (0, 0.157, 0.115),
            (0.13, 0.146, 0.095),
            (0.241, 0.101, 0.061, 0, 0, flame),
            (0.26, 0.09, 0.055, 0, 0, auburn),
            (0.395, 0.02, 0.017, 0, 0, ink),
            (0.402, 0, 0, 0, 0, ink),
        ],
        fur,
        ear,
        9,
        tilt,
    )
    lathe(
        (0.226 * s, 1.463, 0.091),
        [
            (0.022, 0, 0),
            (0.082, 0.107, 0.027),
            (0.285, 0.016, 0.009, 0, -0.034, "f69475"),
            (0.306, 0, 0, 0, -0.041, "f69475"),
        ],
        "a93540",
        ear,
        7,
        tilt,
    )
    oval((0.242 * s, 1.203, 0.226), (0.176, 0.12, 0.115), cream, "Head", 10, ((2, s * 21),))
    lathe(
        (0.345 * s, 1.211, 0.12), [(-0.122, 0, 0), (0, 0.112, 0.109), (0.165, 0, 0)], cream, "Head", 7, ((2, -s * 67),)
    )
    oval((0.182 * s, 1.328, 0.35), (0.062, 0.091, 0.039), ink, "Eyes", 10, ((1, s * 19),))
    oval((0.177 * s - 0.013, 1.364, 0.389), (0.018, 0.022, 0.012), white, "Eyes", 7)
    oval((0.20 * s, 1.45, 0.307), (0.063, 0.024, 0.022), auburn, "Head", 8, ((1, 18 * s), (2, -14 * s)))
    oval((0.091 * s, 1.197, 0.343), (0.135, 0.089, 0.088), white, "Head", 9)
    oval((0.292 * s, 1.214, 0.328), (0.041, 0.024, 0.013), "fd9561", "Head", 7)
oval((0, 1.243, 0.423), (0.079, 0.059, 0.052), ink, "Head", 10)
oval((-0.016, 1.26, 0.467), (0.021, 0.012, 0.009), "a3b5c1", "Head", 6)
oval((0, 1.135, 0.385), (0.044, 0.022, 0.021), auburn, "Head", 8)
# Teal flight goggles, brass rims, sky reflections.
oval((0, 1.506, 0.006), (0.399, 0.051, 0.323), ink, "Head", 16, ((0, 9),))
for s in [-1, 1]:
    lens_tilt = ((1, 17 * s), (0, -22))
    for off, r, c in [(0, 0.143, ink), (0.025, 0.125, gold), (0.047, 0.095, blue), (0.058, 0.081, teal)]:
        oval((0.147 * s, 1.555 + off * 0.35, 0.29 + off), (r, r, 0.047), c, "Head", 12, lens_tilt)
    oval((0.147 * s - 0.024, 1.615, 0.382), (0.049, 0.015, 0.012), white, "Head", 8, ((2, -33),))
pack((0, 1.582, 0.341), (0.036, 0.021, 0.017), gold, "Head")
for s, side in [(-1, "R"), (1, "L")]:
    arm, elbow = "Arm" + side, "Elbow" + side
    lathe(
        (s * 0.223, 0.885, 0),
        [
            (-0.342, 0.057, 0.056, s * 0.106, 0.049, auburn, elbow),
            (-0.282, 0.082, 0.081, s * 0.096, 0.033, teal, elbow),
            (-0.218, 0.085, 0.087, s * 0.079, 0.015, blue, [(elbow, 0.8), (arm, 0.2)]),
            (-0.18, 0.089, 0.09, s * 0.068, 0.01, blue, [(elbow, 0.4), (arm, 0.6)]),
            (-0.08, 0.108, 0.103, s * 0.044, 0, blue),
            (0.026, 0.108, 0.1),
            (0.084, 0, 0),
        ],
        blue,
        arm,
        9,
    )
    oval((s * 0.33, 0.538, 0.072), (0.097, 0.105, 0.104), cream, elbow, 9)
    oval((s * 0.288, 0.56, 0.14), (0.043, 0.059, 0.046), cream, elbow, 7)
    oval((s * 0.32, 0.624, 0.036), (0.099, 0.046, 0.096), gold, elbow, 9)
    thigh, knee, foot = "Thigh" + side, "Knee" + side, "Foot" + side
    lathe(
        (s * 0.122, 0, 0),
        [
            (0.125, 0.074, 0.075, 0, 0, ink, knee),
            (0.272, 0.088, 0.092, 0, 0.012, fur, knee),
            (0.34, 0.095, 0.099, 0, 0.02, flame, [(knee, 0.5), (thigh, 0.5)]),
            (0.391, 0.109, 0.111, 0, 0.014, ink),
            (0.479, 0.12, 0.124),
            (0.575, 0.102, 0.101),
            (0.62, 0, 0),
        ],
        ink,
        thigh,
        9,
    )
    oval((s * 0.122, 0.107, 0.047), (0.116, 0.102, 0.165), auburn, foot, 10)
    oval((s * 0.122, 0.055, 0.054), (0.126, 0.055, 0.18), ink, foot, 10)
    oval((s * 0.122, 0.129, 0.114), (0.116, 0.073, 0.122), red, foot, 10)
    oval((s * 0.122, 0.19, 0.003), (0.108, 0.053, 0.11), gold, knee, 10)

blob = bytearray()
accessors, views = [], []


def pack_array(values, form, kind, limits=False):
    while len(blob) % 4:
        blob.append(0)
    start = len(blob)
    for v in values:
        blob.extend(struct.pack("<" + form, *v))
    views.append(dict(buffer=0, byteOffset=start, byteLength=len(blob) - start))
    entry = dict(
        bufferView=len(views) - 1,
        componentType={"B": 5121, "H": 5123, "f": 5126}[form[-1]],
        count=len(values),
        type=kind,
    )
    if limits:
        entry.update(min=[min(v) for v in zip(*values)], max=[max(v) for v in zip(*values)])
    accessors.append(entry)
    return len(accessors) - 1


attrs = dict(
    POSITION=pack_array(positions, "3f", "VEC3", True),
    NORMAL=pack_array(normals, "3f", "VEC3"),
    COLOR_0=pack_array(colors, "4f", "VEC4"),
    JOINTS_0=pack_array(bones, "4B", "VEC4"),
    WEIGHTS_0=pack_array(weights, "4f", "VEC4"),
)
prim = dict(attributes=attrs, indices=pack_array([(i,) for i in triangles], "H", "SCALAR"), mode=4, material=0)
binds = [(1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1, 0, -x, -y, -z, 1) for x, y, z in origins.values()]
skin = dict(
    inverseBindMatrices=pack_array(binds, "16f", "MAT4"), joints=list(joints.values()), skeleton=0, name="Courier"
)
nodes.append(dict(name="Fox", mesh=0, skin=0))


def q(x=0, y=0, z=0):
    x, y, z = [math.radians(v) * 0.5 for v in (x, y, z)]
    a, b, c, d, e, f = cos(x), sin(x), cos(y), sin(y), cos(z), sin(z)
    return (b * c * e - a * d * f, a * d * e + b * c * f, a * c * f - b * d * e, a * c * e + b * d * f)


def frame(mode, t):
    a = t * 2 * pi
    stride = sin(a)
    twice = cos(2 * a)
    run = mode == "Run"
    idle = mode == "Idle"
    hop = mode == "Jump"
    reach = sin(pi * t) ** 2 if hop else 0
    power = 0 if idle or hop else (1 if run else 0.67)
    v = {}
    v["Hips", "translation"] = (
        0.016 * power * stride,
        0.54 + (0.011 * sin(a) if idle else (0.024 if run else 0.015) * twice * power),
        0,
    )
    v["Hips", "rotation"] = q(0, -9 * power * stride, -4 * power * stride)
    v["Spine", "rotation"] = q(
        14 * power + 5 * reach + (2 * sin(a) if idle else 0), 17 * power * stride, 3 * power * stride
    )
    v["Head", "rotation"] = q(
        -7 - 11 * power + 2.6 * (cos(a) if idle else twice) - 10 * reach,
        (12 * sin(a) if idle else -8 * power * stride),
        -3.5 * sin(a),
    )
    v["Eyes", "scale"] = (1, max(0.07, min(1, abs(t - 0.75) * 20)) if idle else 1, 1)
    v["Tail", "rotation"] = q(7 + 8 * sin(a) + 13 * power, 22 * cos(a), -5 * stride)
    v["Tuft", "rotation"] = q(6 + 12 * cos(a), 12 * sin(a), 0)
    v["Ribbon", "rotation"] = q()
    for s, side in [(-1, "R"), (1, "L")]:
        wave = s * stride
        bend = max(0, -s * cos(a))
        v["Ear" + side, "rotation"] = q(7 * sin(a) + 12 * power, 0, s * 4 * cos(a))
        v["Sash" + side, "rotation"] = q(9 * sin(a + s * 0.5) + 22 * power, 7 * s * cos(a), 0)
        v["Arm" + side, "rotation"] = q(47 * power * wave - 9 + 4 * sin(a), 0, s * (7 + 7 * power + 77 * reach))
        v["Elbow" + side, "rotation"] = q(-11 - 34 * power - 7 * power * wave - 7 * reach)
        v["Thigh" + side, "rotation"] = q(-53 * power * wave - 17 * power - 52 * reach * (1 + s * 0.45))
        v["Knee" + side, "rotation"] = q(power * (13 + 58 * bend) + 71 * reach)
        v["Foot" + side, "rotation"] = q(12 * power * wave - 14 * bend * power + 18 * reach)
    return v


animations = []
for mode, length, intervals in [("Idle", 2, 32), ("Walk", 0.76, 16), ("Run", 0.5, 16), ("Jump", 0.38, 12)]:
    times = pack_array([(length * i / intervals,) for i in range(intervals + 1)], "f", "SCALAR", True)
    values = [frame(mode, i / intervals) for i in range(intervals + 1)]
    channels = []
    samplers: List[Dict[str, Any]] = []
    for name, key in values[0]:
        data = [f[name, key] for f in values]
        out = pack_array(data, "4f" if key == "rotation" else "3f", "VEC4" if key == "rotation" else "VEC3")
        channels.append(dict(sampler=len(samplers), target=dict(node=joints[name], path=key)))
        samplers.append(dict(input=times, output=out, interpolation="LINEAR"))
    animations.append(dict(name=mode, samplers=samplers, channels=channels))

asset = dict(
    asset=dict(version="2.0", generator="Sunstone Cay"),
    scene=0,
    scenes=[dict(nodes=[0, len(nodes) - 1])],
    nodes=nodes,
    materials=[dict(name="Coast", pbrMetallicRoughness=dict(metallicFactor=0, roughnessFactor=1), doubleSided=True)],
    meshes=[dict(name="CourierBody", primitives=[prim])],
    skins=[skin],
    animations=animations,
    accessors=accessors,
    bufferViews=views,
    buffers=[dict(byteLength=len(blob))],
)
meta = json.dumps(asset, separators=(",", ":")).encode()
meta += b" " * ((-len(meta)) % 4)
blob += b"\0" * ((-len(blob)) % 4)
glb = (
    struct.pack("<4s4I", b"glTF", 2, len(meta) + len(blob) + 28, len(meta), 0x4E4F534A)
    + meta
    + struct.pack("<2I", len(blob), 0x004E4942)
    + blob
)
(Path(__file__).resolve().parents[1] / "sample" / "courier.glb").write_bytes(glb)
print(len(glb), "bytes", len(positions), "vertices", len(triangles) // 3, "triangles", len(joints), "bones")
