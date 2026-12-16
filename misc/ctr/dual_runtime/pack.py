"""Convert the linked ARM ELF to a relocatable 3DSX with scene.bin RomFS."""
import os
import struct
import sys
from pathlib import Path

END = 0xFFFFFFFF


def bucket(name: str) -> bytes:
    # RomFS name hash starts with root parent offset 0 XOR 123456789.
    h = 123456789
    for unit in name:
        h = ((h >> 5) | ((h & 31) << 27)) ^ ord(unit)
    slots = [END, END, END]
    slots[h % len(slots)] = 0  # the only record in either metadata table
    return struct.pack("<3I", *slots)


def romfs_header(size: int) -> bytes:
    """3dsxtool's headerless level-3 RomFS has path hashes, no IVFC tree."""
    name = "scene.bin"
    utf = name.encode("utf-16-le")
    root = struct.pack("<6I", 0, END, END, 0, END, 0)
    file_record = struct.pack("<IIQQII", 0, END, 0, size, END, len(utf)) + utf
    tables = [bucket(""), root, bucket(name), file_record.ljust((len(file_record) + 3) & ~3, b"\0")]
    header = [40]
    at = 40
    for table in tables:
        header.extend([at, len(table)])
        at += len(table)
    return struct.pack("<10I", *header, at) + b"".join(tables)


def smdh(title):
    """Generate a region-free launcher entry and two tiled RGB565 icons."""
    icon = bytearray(0x36C0)
    icon[:4] = b"SMDH"
    name = title.encode("utf-16-le")
    if not 0 < len(name) <= 126:
        raise ValueError("Use 1 to 63 UTF-16 code units for the title")
    for locale in range(16):
        offset = 8 + 512 * locale
        icon[offset:offset + 384] = name.ljust(128, b"\0") + name.ljust(256, b"\0")
    struct.pack_into("<I", icon, 0x2018, 0x7FFFFFFF)
    struct.pack_into("<I", icon, 0x2028, 1)
    for side, start in ((24, 0x2040), (48, 0x24C0)):
        for y in range(side):
            for x in range(side):
                u, v = 48 * x // side, 48 * y // side
                color = 0x163C if v < 30 else 0x1291
                if (u - 34) ** 2 + (v - 12) ** 2 < 36:
                    color = 0xFE26
                if 7 <= v <= 27 and 24 - (v - 7) * 3 // 4 <= u <= 24:
                    color = 0xFFFF
                if 14 <= v <= 27 and 27 <= u <= 27 + (v - 14) * 3 // 4:
                    color = 0xFF58
                if 30 <= v <= 35 and 5 + v - 30 <= u <= 42 - (v - 30):
                    color = 0xFAEA
                tile = (y // 8 * (side // 8) + x // 8) * 64
                index = sum(((x >> b & 1) + 2 * (y >> b & 1)) << (2 * b) for b in range(3))
                struct.pack_into("<H", icon, start + 2 * (tile + index), color)
    return icon


def read_sections(elf):
    if elf[:6] != b"\x7fELF\x01\x01" or struct.unpack_from("<H", elf, 18)[0] != 40:
        raise ValueError("Expected a little-endian 32-bit ARM ELF")
    table = struct.unpack_from("<I", elf, 32)[0]
    stride, count, index = struct.unpack_from("<HHH", elf, 46)
    records = [struct.unpack_from("<10I", elf, table + i * stride) for i in range(count)]
    start, size = records[index][4:6]
    strings = elf[start:start + size]
    return {strings[r[0]:].split(b"\0", 1)[0].decode(): r[3:6] for r in records}


def segment(elf, sections, name):
    address, offset, size = sections[name]
    data = bytearray(elf[offset:offset + size])
    base = sections[".text"][0]
    _, src, length = sections.get(".rel" + name, (0, 0, 0))
    relocations = bytearray()
    previous = 0
    for location, info in sorted(struct.iter_unpack("<II", elf[src:src + length])):
        # The three segments keep their ELF spacing. PC-relative branches are
        # invariant. R_ARM_ABS32 pointers need a loader relocation.
        kind = info & 255
        if kind in (0, 3, 28, 29, 40):
            continue
        if kind != 2:
            raise ValueError(f"Unsupported ARM relocation {kind} in {name}")
        pos = location - address
        value = struct.unpack_from("<I", data, pos)[0]
        if not value:
            continue
        if pos % 4 or value < base:
            raise ValueError(f"Invalid ARM relocation at {location:#x}")
        struct.pack_into("<I", data, pos, value - base)
        skip = pos // 4 - previous
        while skip > 65535:
            relocations += struct.pack("<HH", 65535, 0)
            skip -= 65535
        relocations += struct.pack("<HH", skip, 1)
        previous = pos // 4 + 1
    return data, relocations


def package(elf, scene, title):
    if not 0 < len(scene) < 64 << 20:
        raise ValueError("Scene must be nonempty and smaller than 64 MiB")
    sections = read_sections(elf)
    parts = [segment(elf, sections, name) for name in (".text", ".rodata", ".data")]
    segments, relocs = zip(*parts)
    text, ro, rw = map(len, segments)
    bss = sections[".bss"][0] + sections[".bss"][2] - sections[".data"][0] - rw
    counts = b"".join(struct.pack("<II", len(r) // 4, 0) for r in relocs)
    body = counts + b"".join(segments + relocs)
    icon = smdh(title)
    start = 44 + len(body)
    header = struct.pack("<4sHH9I", b"3DSX", 44, 8, 0, 0, text, ro, rw + bss, bss,
                         start, len(icon), start + len(icon))
    return header + body + icon + romfs_header(len(scene)) + scene


if __name__ == "__main__":
    src, scene, dest = map(Path, sys.argv[1:])
    dest.write_bytes(package(src.read_bytes(), scene.read_bytes(), os.environ.get("TITLE", "Twin Tides")))
