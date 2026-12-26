# SPDX-License-Identifier: MIT
"""Build an offline Azahar move overlay for a private English Rev 2 project.

This reads the original image and the extracted revision 2 asset directory.
No application code from the asset pack is imported or executed.
"""

import argparse
import hashlib
import json
import struct
import tempfile
from pathlib import Path

TITLE = "000400000011C400"
LEARN = "a/1/9/1"
MOVES = "a/1/8/9"
IDS = (*range(659, 695), *range(704, 719), 720, 721, 722)
# Member hashes cover the exact original and the complete rebuilt archives.
# Read the file offsets from RomFS so a compatible rebased layout also works.
FILES = {
    MOVES: (
        0x51F4,
        "426aaeb0d3fd228acfaf103c496bfdd8fe9c97e58daacdb3c8d8dd573dc446cf",
        "d17226886ee956c06bdcfac24a7a715e6e6caefff7673db1fdfb63af4805525d",
    ),
    "a/0/7/3": (
        0x41A4,
        "e1b2a19aba46696d400bd2adf2d5394415b6db89d90ff2ddf448b6975912cfc6",
        "773969d873fd2e0dfdccc2049e6e77b99682fa01a5bbd09e672c83d94d495eef",
    ),
    "a/0/3/1": (
        0x3BBC,
        "daf1f5d60a074c79e811a929bfeed965d1b79fbd1dd3ac4230791575bb3a0fe4",
        "f3cb90e420c339cd64d6839b04cb9ee7263abe5cc5efb683fe8107bb1084e6a5",
    ),
    "a/0/3/2": (
        0x3BE0,
        "11100673467283d5d5ea7a78a69cef8258306af6e804af1a2a22cf6f0092f5a5",
        "bef453cb17293088feb85fd64acb4ad94277a33f3ed3a23c50256d4970250d94",
    ),
    "a/0/3/4": (
        0x3C28,
        "98bfa9082086e9a7aea61d3b71e14b4c6a27ee3e7eee55e728900ab83ac317b2",
        "2ca48b2e40d2962555dc75b1cb07bc6570f01b77d4669d804aa783444f08da81",
    ),
}
MODULE = "DllBattle.cro"
CODE_DIGEST = "7046fdd23c28858856cea14b359b69caca68742fb21acaa49f737ca610fa9bd5"
BATTLE_DIGEST = "330170f6b71d9df5cad1245a30b95f9c0a9804811057960aab3ea62bfb638375"


def require(test, reason):
    if not test:
        raise ValueError(reason)


def verified(data, digest, name):
    require(hashlib.sha256(data).hexdigest() == digest, f"Unsupported or modified file {name}")
    return data


def word(d, off):
    return struct.unpack_from("<I", d, off)[0]


def read_image(filename, assignments):
    entries = {key: (offset, old) for key, (offset, old, _) in FILES.items()}
    entries[MODULE] = (0x1010, BATTLE_DIGEST)
    if assignments:
        entries[LEARN] = (0x523C, None)
    with filename.open("rb") as f:

        def get(pos, n):
            require(0 < n <= 64 * 1024 * 1024, "Invalid section length")
            f.seek(pos)
            data = f.read(n)
            require(len(data) == n, "Truncated game image")
            return data

        card = get(0, 0x4000)
        require(card[256:260] == b"NCSD", "Use a readable Rev 2 3DS or CCI image")
        start = 512 * word(card, 0x120)
        app = get(start, 512)
        require(
            app[0x150:0x15A] == b"CTR-P-ECRA"
            and app[0x112:0x114] == b"\x02\0"
            and app[0x118:0x120][::-1].hex().upper() == TITLE,
            "Expected Omega Ruby Rev 2",
        )
        exe = start + 512 * word(app, 0x1A0)
        head = get(exe, 16)
        require(head[:5] == b".code", "Unexpected ExeFS layout")
        verified(get(exe + 512 + word(head, 8), word(head, 12)), CODE_DIGEST, ".code")
        meta = start + 512 * word(app, 0x1B0) + 4096
        data = meta + word(get(meta, 40), 36)
        result = {}
        for key, (offset, digest) in entries.items():
            entry = get(meta + offset, 32)
            loc, size = struct.unpack_from("<QQ", entry, 8)
            contents = get(data + loc, size)
            result[key] = verified(contents, digest, key) if digest else contents
        return result


def members(raw):
    require(raw[:4] == b"CRAG" and word(raw, 20) == len(raw) and raw[28:32] == b"OTAF", "Invalid GARC")
    n = struct.unpack_from("<H", raw, 36)[0]
    table = 28 + word(raw, 32)
    start = word(raw, 16)
    require(
        raw[table : table + 4] == b"BTAF" and word(raw, table + 8) == n and start == table + 24 + 16 * n,
        "Invalid GARC table",
    )
    blocks = []
    for i in range(n):
        mask, a, b, size = struct.unpack_from("<4I", raw, table + 12 + word(raw, 40 + 4 * i))
        require(mask == 1 and a + size <= b <= len(raw) - start, "Invalid GARC member")
        blocks.append(raw[start + a : start + a + size])
    return blocks


def rebuild(raw, blocks):
    n = len(blocks)
    header = bytearray(raw[:28])
    header += struct.pack("<4sIHH", b"OTAF", 12 + n * 4, n, 65535)
    header += b"".join(struct.pack("<I", i * 16) for i in range(n))
    header += struct.pack("<4sII", b"BTAF", 12 + n * 16, n)
    body = bytearray()
    for block in blocks:
        offset = len(body)
        body += block
        body += b"\xff" * (-len(body) % 4)
        header += struct.pack("<4I", 1, offset, len(body), len(block))
    header += struct.pack("<4sII", b"BMIF", 12, len(body))
    struct.pack_into("<3I", header, 16, len(header), len(header) + len(body), max(map(len, blocks)))
    raw = bytes(header + body)
    require(members(raw) == blocks, "GARC readback failed")
    return raw


def framed(raw):
    require(0 < len(raw) < 0x1000000, "Invalid effect file size")
    return struct.pack("<I", len(raw) * 256 + 17) + b"".join(b"\0" + raw[i : i + 8] for i in range(0, len(raw), 8))


# These four v2 timelines number particle groups past the ten local
# channels. Use an expired channel for each later group. These are offsets
# in the verified input, never offsets supplied on the command line.
PARTICLE_CHANNELS = {
    984: (1458, 1612, 1740),
    990: (1474, 1692, 1820, 2012),
    995: (1554, 1670, 1786, 1902),
    1045: (1510,),
}


def reuse_channels(effect, offsets):
    data = bytearray(effect)
    for channel, offset in enumerate(offsets):
        frame = word(data, offset)
        # Keep spawn, attachment and scale on the same channel. Resource
        # indices, position, texture, start/end frames and sound are unchanged.
        for pos, opcode in ((offset, 43), (offset + 26, 47), (offset + 64, 52)):
            group, flags, command = struct.unpack_from("<HHH", data, pos + 8)
            require(
                (group, flags, command) == (channel + 10, 0, opcode) and word(data, pos) == frame,
                "Unexpected particle group",
            )
            struct.pack_into("<H", data, pos + 8, channel)
        # A scale key may be followed by an animated scale on the same frame.
        # The latter must follow the emitter too, including when its end is later.
        pos = offset + 90
        while pos + 26 <= len(data):
            begin, end, group, flags, command = struct.unpack_from("<IIHHH", data, pos)
            if (begin, group, flags, command) != (frame, channel + 10, 0, 52):
                break
            require(begin <= end <= word(data, offset + 4), "Scale outlasts its particle")
            struct.pack_into("<H", data, pos + 8, channel)
            pos += 26
    return bytes(data)


def resources(source, folder):
    stage = folder / "OmegaRuby" / "Staging"

    def read(path):
        require(folder.resolve() in path.resolve().parents and path.stat().st_size < 0x1000000, "Invalid asset path")
        return path.read_bytes()

    def load(name):
        return json.loads(read(stage / (name + ".json")))

    particles = {v["slot"]: stage / "CGFX" / ("{}.bcres".format(v["slot"])) for v in load("particles").values()}
    models = {v["slot"]: folder / v["file"] for group in load("models").values() for v in group.values()}
    sequences = {v["slot"]: stage / "SESD" / ("{}.sesd".format(v["slot"])) for v in load("sequences").values()}
    additions = {"a/0/3/1": particles, "a/0/3/2": models, "a/0/3/4": sequences}
    for key, (_, _, digest) in FILES.items():
        blocks = members(source[key])
        if key == MOVES:
            data = read(stage / "a-1-8-9.expanded.garc")
        else:
            if key == "a/0/7/3":
                for i in (14, 15, 16):
                    blocks[i] = read(stage / f"a-0-7-3-member-{i}.expanded.msg")
            else:
                for idx, path in sorted(additions[key].items()):
                    require(idx == len(blocks), "Non-contiguous effect slots")
                    effect = read(path)
                    if key == "a/0/3/4" and idx in PARTICLE_CHANNELS:
                        effect = reuse_channels(effect, PARTICLE_CHANNELS[idx])
                    blocks.append(effect if key == "a/0/3/4" else framed(effect))
            data = rebuild(source[key], blocks)
        yield key, verified(data, digest, key + " (expanded)")


def timeline_map(folder):
    raw = (folder / "OmegaRuby" / "Staging" / "move-to-sequences.json").read_bytes()
    verified(raw, "d0fc1b0d50c467142d51e80a2d67aece983d3fe340d4e9162c1bff4da5b24aba", "move-to-sequences.json")
    mapping = {int(k): v for k, v in json.loads(raw).items()}
    require(
        tuple(sorted(mapping)) == IDS
        and sorted(i for slots in mapping.values() for i in slots) == list(range(976, 1046)),
        "Incorrect timeline mapping",
    )
    return mapping


def code_patch():
    # Five literal pools in the move profile, cache and English text readers.
    # The resident WD allocation already uses the archive's actual row count.
    data = bytearray(b"PATCH")
    for addr in (0x169214, 0x17608C, 0x3B59F8, 0x3B5C14, 0x450890):
        data += (addr - 0x100000).to_bytes(3, "big") + b"\x00\x04" + struct.pack("<I", 723)
    return bytes(data + b"EOF")


# Native event registrations are keyed by move, independently of the WD routine field.
# Route shared mechanisms via existing registrations, retaining the incoming move ID.
# Protect covers only the shield portion of 661. No poison callback is implied.
EVENTS = {660: 252, 661: 182, 662: 335, 663: 498, 669: 76, 674: 602, 677: 335, 681: 500, 706: 280, 717: 162}


def battle_module(original, timelines):
    d = bytearray(verified(original, BATTLE_DIGEST, MODULE))

    def put(pos, value):
        struct.pack_into("<I", d, pos, value)

    def jump(src, dst, op=0xEA000000):
        require((dst - src) % 4 == 0 and abs(dst - src) < 0x2000000, "Invalid ARM branch")
        put(src, op | (((dst - src - 8) // 4) & 0xFFFFFF))

    for at in (0x79C60, 0x7A31C):
        require(word(d, at) == 622, "Unknown battle move limit")
        put(at, 723)

    # ARMv6K, position-independent within the original module's aligned code page.
    start = 0xD7628
    require(not any(d[start:0xD8000]), "Battle extension would overlap existing code")
    jump(0x5C324, start, 0xAA000000)  # bge, leaving the original fast path alone
    put(start, 0xE3520000)  # cmp r2,0 (special-event mode)
    jump(start + 4, 0x5C350, 0x0A000000)
    put(start + 8, 0xE2412C02)  # sub r2,r1,512
    put(start + 12, 0xE2422093)  # sub r2,r2,147
    put(start + 16, 0xE352003F)  # cmp r2,63
    jump(start + 20, 0x5C350, 0x8A000000)
    put(start + 24, 0xE28F0014)  # adr r0,table
    put(start + 28, 0xE7902102)  # ldr r2,[r0,r2,lsl 2]
    put(start + 32, 0xE3520000)
    jump(start + 36, 0x5C350, 0x0A000000)  # unassigned ID
    variant = start + 0x280
    jump(start + 40, variant)
    # Solar Blade follows the same charge / attack cue as Solar Beam.
    require(timelines[669][1] == timelines[669][0] + 1, "Missing Solar Blade strike")
    put(variant, 0xE241CC02)  # sub ip,r1,512
    put(variant + 4, 0xE35C009D)  # cmp ip,157
    put(variant + 8, 0x05D4C749)  # ldrbeq ip,[r4,0x749]
    put(variant + 12, 0x035C0001)  # cmpeq ip,1
    put(variant + 16, 0x02822001)  # addeq r2,r2,1
    put(variant + 20, 0xE5944444)  # ldr r4,[r4,0x444]
    jump(variant + 24, 0x5C338)
    for move in IDS:
        put(start + 52 + 4 * (move - 659), timelines[move][0])

    # Select the existing handler index before the linear search. r5 stays
    # unchanged so duplicate checks, lookup of move data and PP keep the real ID.
    handlers = [word(d, 0xDDFA8 + 8 * i) for i in range(297)]
    slot = start + 0x140
    jump(0x6F78C, slot)
    put(slot, 0xE2454C02)  # sub r4,r5,512
    put(slot + 4, 0xE2444093)  # sub r4,r4,147
    put(slot + 8, 0xE354003F)
    jump(slot + 12, slot + 36, 0x8A000000)
    put(slot + 16, 0xE28FC014)  # adr ip,event_table
    put(slot + 20, 0xE79C4104)  # ldr r4,[ip,r4,lsl 2]
    put(slot + 24, 0xE3540000)
    jump(slot + 28, 0x6F7A0, 0x1A000000)
    jump(slot + 32, 0x6F84C)  # no event attached
    put(slot + 36, 0xE3A04000)  # original mov r4,0
    jump(slot + 40, 0x6F790)
    for move, donor in EVENTS.items():
        require(handlers.count(donor) == 1 and handlers.index(donor) > 0, "Unknown event registration")
        put(slot + 44 + 4 * (move - 659), handlers.index(donor))
    return bytes(d)


def learnset(raw, assignments):
    blocks = members(raw)
    require(len(blocks) == 826, "Unexpected level-up table")
    changes = {}
    for item in assignments:
        species, level, move = map(int, item.split(":"))
        require(
            1 <= species <= 825 and 1 <= level <= 100 and move in IDS, "Use SPECIES:LEVEL:MOVE with a regular addition"
        )
        changes.setdefault(species, []).append((move, level))
    for species, add in changes.items():
        pairs = list(struct.iter_unpack("<HH", blocks[species]))
        require(pairs and pairs.pop() == (65535, 65535) and pairs and pairs[0][1] == 1, "Unexpected species learnset")
        existing = {m for m, _ in pairs}
        for move, level in add:
            require(move not in existing, "Move already taught to this species")
            existing.add(move)
            pairs.append((move, level))
        # Stable sort leaves all original moves in order, including level ties.
        pairs.sort(key=lambda pair: pair[1])
        require(len(pairs) <= 64, "Choose a shorter level-up list (64 moves maximum)")
        blocks[species] = b"".join(struct.pack("<HH", *p) for p in pairs) + b"\xff" * 4
    return rebuild(raw, blocks)


def build(image, folder, destination, assignments):
    require(not destination.exists(), "Choose a new output folder")
    source = read_image(image, assignments)
    timelines = timeline_map(folder)
    with tempfile.TemporaryDirectory(dir=destination.parent) as tmp:
        out = Path(tmp) / TITLE
        rom = out / "romfs"
        for key, data in resources(source, folder):
            path = rom / key
            path.parent.mkdir(parents=True, exist_ok=True)
            path.write_bytes(data)
        (rom / MODULE).write_bytes(battle_module(source[MODULE], timelines))
        (out / "code.ips").write_bytes(code_patch())
        if assignments:
            path = rom / LEARN
            path.parent.mkdir(parents=True, exist_ok=True)
            path.write_bytes(learnset(source[LEARN], assignments))
        destination.mkdir()
        out.rename(destination / TITLE)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("image", type=Path, help="Readable Omega Ruby Rev 2 .3ds or .cci")
    parser.add_argument("pack", type=Path, help="Extracted KC-Moves-Ultra-Sun-ORAS folder")
    parser.add_argument("output", type=Path, help="New private staging directory")
    parser.add_argument(
        "--learn",
        action="append",
        default=[],
        metavar="SPECIES:LEVEL:MOVE",
        help="Append an optional level-up entry. Repeat for additional moves.",
    )
    args = parser.parse_args()
    try:
        build(args.image, args.pack, args.output, args.learn)
    except (ValueError, KeyError, OSError, TypeError, struct.error) as err:
        parser.error(str(err))
    print(f"Built {args.output / TITLE} with 54 new move IDs and {len(args.learn)} level-up assignments.")
    print("Experimental native battle effects. Use an isolated English Azahar profile. Keep generated files private.")


if __name__ == "__main__":
    main()
