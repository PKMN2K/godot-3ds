"""Build a fresh standalone project and check a partner split between two NCCHs.

Uses the same Godot and MTE_CTR_HOME as the editor. The default needs about
300 MiB. --over-4-gib exercises a 64-bit stream position and needs 9 GiB free.
--verify checks an already built standalone CIA without modifying the file.
"""

import argparse
import hashlib
import json
import math
import os
import struct
import subprocess
import tempfile
import zlib
from pathlib import Path

BANK = 128 << 20
FIELDKIT = Path(__file__).resolve().parents[2] / "fieldkit"


def aligned(n):
    return (n + 63) & ~63


def check_file(f, expected=None, usage=None):
    # Parse the header and hash tree independently of the GDScript writer.
    header = f.read(0x2020)
    hsize, _, _, cert, ticket, tmd_size, meta, total = struct.unpack_from("<IHHIIIIQ", header)
    assert hsize == len(header)
    tmd_at = sum(map(aligned, (hsize, cert, ticket)))
    f.seek(tmd_at)
    tmd = f.read(tmd_size)
    count = int.from_bytes(tmd[0x1DE:0x1E0], "big")
    assert 1 <= count <= 129 and len(tmd) == 0xB04 + count * 48
    assert struct.unpack_from(">HH", tmd, 0x204) == (0, count)
    assert hashlib.sha256(tmd[0x204:0xB04]).digest() == tmd[0x1E4:0x204]
    assert hashlib.sha256(tmd[0xB04:]).digest() == tmd[0x208:0x228]
    start = pos = tmd_at + aligned(tmd_size)
    assert start + total + meta == f.seek(0, 2)
    stream = hashlib.sha256()
    hashed = 0
    for index in range(count):
        _, slot, flags, length, digest = struct.unpack_from(">IHHQ32s", tmd, 0xB04 + 48 * index)
        assert (slot, flags) == (index, 0) and header[32 + index // 8] & (128 >> (index % 8))
        f.seek(pos + 0x100)
        assert f.read(4) == b"NCCH" and int.from_bytes(f.read(4), "little") * 512 == length
        f.seek(pos + 0x1B0)
        level = pos + int.from_bytes(f.read(4), "little") * 512 + 4096
        f.seek(level + 36)
        data_at = level + int.from_bytes(f.read(4), "little")
        f.seek(data_at)
        if index == 0:
            magic, key, size, audio = struct.unpack("<4s8sQQ", f.read(28))
            assert magic in {b"MTEL", b"MTEZ"} and audio <= size
            if magic == b"MTEZ":
                resident, external = struct.unpack("<II", f.read(8))
                assert 36 <= resident <= 20 << 20 and external == int(count > 1)
                assert data_at + resident + (0 if external else size) <= pos + length
                if usage:
                    assert usage["bytes"] == resident == sum(usage["resident"].values())
                    assert usage["pcm" if external else "ima"] == audio and usage["data"] + audio == size
            else:
                assert not usage and count > 1
            if count > 1:
                assert (size + BANK - 1) // BANK == count - 1
        else:
            n = min(BANK, size - (index - 1) * BANK)
            assert struct.unpack("<4s8sII", f.read(20)) == (b"MTEP", key, index, n)
            assert f.tell() + n <= pos + length
        f.seek(pos)
        content = hashlib.sha256()
        while f.tell() < pos + length:
            at = f.tell()
            block = f.read(min(4 << 20, pos + length - at))
            assert block
            content.update(block)
            if index and expected and hashed < expected[1]:
                # The partner follows the audio and crosses the boundary.
                # Maps and scenery follow it and are covered by the full TMD hashes.
                a = max(0, data_at + 20 - at)
                b = min(len(block), data_at + 20 + n - at, a + expected[1] - hashed)
                if b > a:
                    stream.update(memoryview(block)[a:b])
                    hashed += b - a
        assert content.digest() == digest, f"Content {index} failed verification"
        pos += length
    assert pos == start + total
    if expected:
        assert (audio, hashed, stream.digest()) == expected
    print(
        f"Verified {count} contents, {audio} sound bytes, {size - audio} other streamed bytes, {pos + meta} bytes total"
    )


def fixture(project, sound_bytes):
    # Each assigned track is unique. Keep long runs of silence sparse on disk.
    maps = json.loads((project / "data/maps.json").read_text())
    events = []
    maps["studio"] = dict(name="Studio", bounds=[0, 0, 20, 20], spawn=[18.5, 18.5], events=events, encounters=[])
    audio = dict(version=2, tracks={}, links={})
    (project / "audio").mkdir(exist_ok=True)
    stream = hashlib.sha256()
    for i, pos in enumerate(range(0, sound_bytes, 600 * 48000)):
        key = f"a{i:016x}"
        n = min(sound_bytes - pos, 600 * 48000)
        tone = struct.pack(
            "<24000h", *(int(4500 * math.sin(t * math.tau * (220 + 3 * i) / 24000)) for t in range(24000))
        )
        pcm = tone + bytes(n - len(tone))
        stream.update(pcm)
        file = "audio/" + hashlib.sha256(pcm).hexdigest() + ".wav"
        with (project / file).open("wb") as out:
            out.write(
                struct.pack(
                    "<4sI4s4sIHHIIHH4sI", b"RIFF", 36 + n, b"WAVE", b"fmt ", 16, 1, 1, 24000, 48000, 2, 16, b"data", n
                )
            )
            out.write(tone)
            out.truncate(44 + n)
        audio["tracks"][key] = dict(
            slot=i + 1,
            kind="Music",
            name=key,
            file=file,
            pitch=0,
            speed=1,
            volume=100,
            start=0,
            end=1,
            fade=0,
            loop=True,
            seconds=n / 48000,
        )
        eid = f"test{i}"
        events.append(dict(kind="talk", name="Listen", id=eid, at=[i % 15 + 0.5, i // 15 + 0.5]))
        sub = json.dumps(["studio", eid, 1], separators=(",", ":"))
        link = json.dumps(["event", sub, ""], separators=(",", ":"))
        audio["links"][link] = dict(area="event", id=sub, slot="Play music", track=key)
    (project / "data/audio.json").write_text(json.dumps(audio))
    (project / "data/maps.json").write_text(json.dumps(maps))

    def chunk(kind, data):
        return struct.pack(">I", len(data)) + kind + data + struct.pack(">I", zlib.crc32(kind + data))

    # A solid green 32x32 partner sprite straddles the selected boundary.
    image = b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", struct.pack(">IIBBBBB", 32, 32, 8, 2, 0, 0, 0))
    image += chunk(b"IDAT", zlib.compress((b"\0" + b"\x00\xff\x00" * 32) * 32)) + chunk(b"IEND", b"")
    rel = "opening/" + hashlib.sha256(image).hexdigest() + ".png"
    (project / rel).parent.mkdir(exist_ok=True)
    (project / rel).write_bytes(image)
    config = project / "data/adventure.json"
    cfg = json.loads(config.read_text())
    cfg["standalone"]["assets"]["species:" + cfg["starters"][0]] = {"file": rel}
    config.write_text(json.dumps(cfg))
    stream.update(struct.pack("<H", 0x07E0) * 1024)
    return sound_bytes, sound_bytes + 2048, stream.digest()


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    mode = parser.add_mutually_exclusive_group()
    mode.add_argument("--over-4-gib", action="store_true")
    mode.add_argument("--verify", type=Path)
    args = parser.parse_args()
    if args.verify:
        with args.verify.open("rb") as f:
            check_file(f)
        return
    cli = [os.environ.get("GODOT", "godot"), "--headless", "--path", FIELDKIT, "--script", "res://mte/ctr_cli.gd", "--"]
    with tempfile.TemporaryDirectory(prefix="MTE test ") as tmp:
        project = Path(tmp).resolve() / "Studio"
        subprocess.run([*cli, "new", project, "Studio"], check=True)
        expected = fixture(project, (4 << 30 if args.over_4_gib else BANK) - 1024)
        result = subprocess.check_output([*cli, "memory", project / "project.mteproj"])
        usage = json.loads(result.splitlines()[-1])
        assert usage["limit"] == 20 << 20 and usage["pages"] == sum(m["page"] for m in usage["maps"])
        assert usage["data"] == sum(usage[k] for k in ("pages", "scenery", "actors", "motion", "partners", "title"))
        if not args.over_4_gib:
            standard = project.parent / "Standard.cia"
            subprocess.run([*cli, "cia", project / "project.mteproj", standard], check=True)
            with standard.open("rb") as f:
                check_file(f, usage=usage)
        image = project.parent / "Stream test.cia"
        build = [*cli, "large-cia", project / "project.mteproj", image]
        subprocess.run(build, check=True)
        assert not list(image.parent.glob("*.build-*"))
        retry = subprocess.run(build, capture_output=True)
        assert retry.returncode != 0 and b"never replaced" in retry.stdout + retry.stderr
        with image.open("rb") as f:
            check_file(f, expected, usage)


if __name__ == "__main__":
    main()
