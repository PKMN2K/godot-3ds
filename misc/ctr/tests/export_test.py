"""Exercise the compiled editor and its two real packaging tools, including failure paths."""

import math
import shutil
import struct
import subprocess
import sys
import tempfile
from pathlib import Path

from inspect_cci import inspect

editor = Path(sys.argv[1]).resolve(strict=True)
source = Path(__file__).resolve().parents[1] / "sample"
preset = "Nintendo 3DS"
marker = b"GodotCTR-ARMv3!!"
magic = b"GCTR\x03\x00\x00\x00"


def run(project, *args, success=True):
    cmd = [str(editor), "--headless", "--path", str(project), *map(str, args)]
    result = subprocess.run(cmd, capture_output=True, text=True, timeout=180)
    log = result.stdout + result.stderr
    print(log, flush=True)
    assert (result.returncode == 0) == success, (cmd, result.returncode)
    return log


def scene(data, offset, actor_count, rig=True):
    start = data.index(magic if rig else b"GCTR\x02\x00\x00\x00", offset)
    (n,) = struct.unpack_from("<I", data, start + 8)
    actors, follow = struct.unpack_from("<II", data, start + 88)
    assert actors == actor_count and follow == 3 and 1 <= n <= 384
    pos = start + 96
    types, triangles, ids = [], 0, set()
    counts = []
    for _ in range(n):
        role, vertices, *_, w, h, actor = struct.unpack_from("<II6fIII", data, pos)
        types.append(role)
        counts.append(vertices)
        ids.add(actor)
        assert 0 <= role <= 3 and 0 < vertices <= 180000 and vertices % 3 == 0
        assert 8 <= w <= 512 and 8 <= h <= 512
        if role == 2:
            assert vertices == 72, "BCH instance has the wrong triangle count"
        pos += 44 + 36 * vertices + 4 * w * h
        triangles += vertices // 3
    pos += actors * 180
    assert pos <= len(data) and types.count(2) == 5 and 1 in types and 3 in types
    assert ids == set(range(actors + 1))
    if rig:
        tag, palettes, surfaces, bones, player, clips = struct.unpack_from("<4s5I", data, pos)
        assert (tag, palettes, surfaces, bones, player, clips) == (b"RIG3", 1, 1, 21, 1, 4)
        pos += 24
        for index, duration in enumerate([2.0, 0.76, 0.50, 0.38]):
            mode, frames, length = struct.unpack_from("<2If", data, pos)
            assert mode == index and math.isclose(length, duration, abs_tol=0.0001)
            assert frames == math.ceil(duration * 24) + 1
            pos += 12
            matrices = struct.unpack_from(f"<{frames * bones * 12}f", data, pos)
            assert all(math.isfinite(x) for x in matrices)
            assert matrices[: bones * 12] != matrices[bones * 12 : bones * 24]
            pos += frames * bones * 48
        part, palette, unique = struct.unpack_from("<III", data, pos)
        assert types[part] == 1 and palette == 0 and 0 < unique <= counts[part]
        pos += 12
        multi = 0
        for _ in range(unique):
            joint = data[pos : pos + 4]
            weights = data[pos + 4 : pos + 8]
            assert max(joint) < bones and sum(weights) == 255
            multi += sum(x > 0 for x in weights) > 1
            pos += 8
        assert multi > 0
        remap = struct.unpack_from(f"<{counts[part]}H", data, pos)
        assert set(remap) == set(range(unique))
        pos += 2 * counts[part]
        print(f"{clips} clips, {bones} bones, {unique} unique skin vertices including {multi} blended vertices.")
    print(f"{n} surfaces, {triangles} triangles, 5 BCH pickups, {actors} scripted actors.")
    return data[start:pos]


def launcher(path):
    data = path.read_bytes()
    assert data[:4] == b"3DSX"
    icon, size, fs = struct.unpack_from("<III", data, 32)
    assert data[icon : icon + 4] == b"SMDH" and size == 0x36C0 and fs >= icon + size
    assert data[icon + 8 : icon + 32].decode("utf-16le") == "Sunstone Cay"
    code = data.index(marker) + len(marker)
    assert data[code + 65536 : code + 65536 + 16] == b"GodotCTR-EndV3!!"
    assert code + 65536 < icon and data[code : code + 4] == bytes.fromhex("70402de9")
    return data[code : code + 65536], scene(data, fs, 2)


with tempfile.TemporaryDirectory(prefix="Godot CTR ") as work:
    project = Path(work) / "Sunstone Cay"
    shutil.copytree(source, project, ignore=shutil.ignore_patterns(".godot", "*.import"))
    run(project, "--import")
    assert "PackedScene" in (project / "sunstone.bch.import").read_text()
    assert "PackedScene" in (project / "courier.glb.import").read_text()
    out = Path(work) / "Test Build.3ds"
    run(project, "--export-release", preset, out)
    offset, _ = inspect(out, full=True)
    keep = out.read_bytes()
    reference = scene(keep, offset, 2)
    hb = out.with_suffix(".3dsx")
    run(project, "--export-release", preset, hb)
    code, payload = launcher(hb)
    assert payload == reference
    if len(sys.argv) > 2:
        saved = Path(sys.argv[2])
        shutil.copyfile(out, saved)
        shutil.copyfile(hb, saved.with_suffix(".3dsx"))

    player = project / "player.gd"
    script = player.read_text()
    player.write_text(script.replace("speed = 5.0", "speed = 7.0"))
    changed = Path(work) / "Faster.3dsx"
    run(project, "--export-release", preset, changed)
    code2, payload2 = launcher(changed)
    assert code2 != code and payload2 == payload, "speed edit should change native code alone"
    print("Changing sprint speed changed ARM instructions while scene bytes stayed identical.")

    player.write_text(script + "\n\tprint(speed)\n")
    log = run(project, "--export-release", preset, out, success=False)
    assert "Unsupported statement" in log and out.read_bytes() == keep
    print("Unsupported call rejected. Existing cartridge unchanged.")
    player.write_text(script)
    main = project / "cay.tscn"
    original = main.read_text()
    # A valid Godot value track on a node cannot be converted to a joint transform.
    extra = """[sub_resource type="Animation" id="bad"]
resource_name = "Reveal"
tracks/0/type = "value"
tracks/0/path = NodePath("Player:visible")
tracks/0/keys = {"times": PackedFloat32Array(0), "transitions": PackedFloat32Array(1), "update": 1, "values": [true]}

[sub_resource type="AnimationLibrary" id="badlib"]
_data = {&"Reveal": SubResource("bad")}

"""
    broken = original.replace('[node name="SunstoneCay"', extra + '[node name="SunstoneCay"')
    broken += """
[node name="Unsupported" type="AnimationPlayer" parent="."]
libraries = {&"": SubResource("badlib")}
"""
    main.write_text(broken)
    log = run(project, "--export-release", preset, out, success=False)
    assert "Disable non-bone tracks" in log and out.read_bytes() == keep
    print("Unsupported animation track rejected. Existing cartridge unchanged.")
    simple = original.replace(
        '[node name="Courier" parent="Player" instance=ExtResource("4_courier")]',
        '[node name="Body" type="MeshInstance3D" parent="Player"]\nmesh = SubResource("Geo_26")',
    )
    main.write_text("\n".join(line for line in simple.splitlines() if not line.startswith("script = ")) + "\n")
    static = out.with_suffix(".cci")
    run(project, "--export-release", preset, static)
    fs, _ = inspect(static, full=True)
    scene(static.read_bytes(), fs, 0, rig=False)
    print("Script-free CCI fallback passed.")
