"""Exercise the built-in importer, export target, ROM layout and error handling."""
from pathlib import Path
import shutil
import struct
import subprocess
import sys
import tempfile

editor = Path(sys.argv[1]).resolve(strict=True)
source = Path(__file__).resolve().parents[1] / "sample"
preset = "Nintendo 3DS"


def run(project, *args, success=True):
    cmd = [str(editor), "--headless", "--path", str(project), *map(str, args)]
    result = subprocess.run(cmd, capture_output=True, text=True, timeout=180)
    log = result.stdout + result.stderr
    print(log, flush=True)
    assert (result.returncode == 0) == success, (cmd, result.returncode)
    return log


def check_rom(path):
    rom = path.read_bytes()
    u32 = lambda p: struct.unpack_from("<I", rom, p)[0]
    assert rom[0x100:0x104] == b"NCSD"
    start = u32(0x120) * 512
    length = u32(0x124) * 512
    assert start >= 0x4000 and length > 0 and start + length <= len(rom)
    assert rom[start + 256:start + 260] == b"NCCH"
    exefs = start + u32(start + 0x1a0) * 512
    assert rom[exefs:exefs + 5] == b".code"
    fs = start + u32(start + 0x1b0) * 512
    assert rom[fs:fs+4] == b"IVFC"
    data = rom.index(b"GCTR\x01\x00\x00\x00", fs)
    count = u32(data + 8)
    assert 1 <= count <= 384
    types, triangles = [], 0
    pos = data + 88
    for _ in range(count):
        role, vertices, *_, w, h = struct.unpack_from("<II6fII", rom, pos)
        types.append(role)
        assert 0 <= role <= 3 and 0 < vertices <= 180000 and vertices % 3 == 0
        assert 8 <= w <= 512 and 8 <= h <= 512
        if role == 2:
            assert vertices == 72, "BCH instance has the wrong triangle count"
        pos += 40 + 36 * vertices + 4 * w * h
        triangles += vertices // 3
    assert pos <= len(rom) and types.count(2) == 5 and 1 in types and 3 in types
    print(f"NCSD, NCCH, ExeFS, RomFS, {count} surfaces, {triangles} triangles, 5 BCH pickups verified.")


with tempfile.TemporaryDirectory(prefix="Godot CTR ") as work:
    project = Path(work) / "Sunstone Cay"
    shutil.copytree(source, project, ignore=shutil.ignore_patterns(".godot", "*.import"))
    run(project, "--import")
    assert "PackedScene" in (project / "sunstone.bch.import").read_text()
    out = Path(work) / "Test Build.3ds"
    run(project, "--export-release", preset, out)
    check_rom(out)
    if len(sys.argv) > 2:
        shutil.copyfile(out, sys.argv[2])
    keep = out.read_bytes()
    main = project / "cay.tscn"
    original = main.read_text()
    (project / "test.gd").write_text("extends Node3D\n")
    main.write_text(original.replace('[ext_resource type="PackedScene"', '[ext_resource type="Script" path="res://test.gd" id="2_script"]\n\n[ext_resource type="PackedScene"',1).replace('[node name="SunstoneCay" type="Node3D"]','[node name="SunstoneCay" type="Node3D"]\nscript = ExtResource("2_script")',1))
    log = run(project, "--export-release", preset, out, success=False)
    assert "scripts cannot run" in log and out.read_bytes() == keep
    print("Unsupported script rejected. Existing ROM unchanged.")
