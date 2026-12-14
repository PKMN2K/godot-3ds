"""Read-only checks for decrypted, 512-byte-unit CCI application partitions.

Only structural metadata is printed. No game files are extracted or executed.
Use --full-romfs to additionally read and verify every IVFC data block.
"""
import argparse
import hashlib
import struct
from pathlib import Path


def check(condition, message):
    if not condition:
        raise ValueError(message)


def inspect(path, full=False):
    with Path(path).open("rb") as f:
        size = f.seek(0, 2)

        def read(at, n):
            check(0 <= at <= at + n <= size, "range outside file")
            f.seek(at)
            data = f.read(n)
            check(len(data) == n, "short read")
            return data

        def sha(at, n):
            h = hashlib.sha256()
            while n:
                chunk = read(at, min(n, 1 << 20))
                h.update(chunk)
                at += len(chunk)
                n -= len(chunk)
            return h.digest()

        ncsd = read(0, 512)
        check(ncsd[256:260] == b"NCSD", "missing NCSD header")
        check(ncsd[0x18E] == 0, "nonstandard NCSD media unit")
        offsets = [struct.unpack_from("<II", ncsd, 0x120 + i * 8) for i in range(8)]
        start, length = (v * 512 for v in offsets[0])
        check(start >= 0x4000 and start + length <= size, "invalid application extent")
        h = read(start, 512)
        check(h[256:260] == b"NCCH" and h[0x18E] == 0, "expected 512-byte NCCH")
        check(h[0x18F] & 4, "requires decrypted content")
        check(struct.unpack_from("<I", h, 0x104)[0] * 512 == length, "NCCH size mismatch")
        ex = struct.unpack_from("<I", h, 0x180)[0]
        check(ex == 0x400 and sha(start + 512, ex) == h[0x160:0x180], "extended header hash")
        stack = struct.unpack("<I", read(start + 0x21C, 4))[0]

        def section(offset, digest):
            a, n, hashed = (v * 512 for v in struct.unpack_from("<III", h, offset))
            check(0 < hashed <= n and 0 < a < a + n <= length, "invalid section bounds")
            check(sha(start + a, hashed) == h[digest:digest + 32], "superblock hash mismatch")
            return start + a, n

        exe, exelen = section(0x1A0, 0x1C0)
        rom, romlen = section(0x1B0, 0x1E0)
        check(exe + exelen <= rom, "overlapping application filesystems")
        table = read(exe, 512)
        names = []
        for i in range(10):
            name, off, count = struct.unpack_from("<8sII", table, i * 16)
            if not name[0]:
                continue
            check(512 + off + count <= exelen, "ExeFS file outside extent")
            check(sha(exe + 512 + off, count) == table[480 - i * 32:512 - i * 32], "ExeFS file hash")
            names.append(name.rstrip(b"\0").decode("ascii"))
        check(".code" in names, "no application executable")
        ivfc = read(rom, 0x60)
        check(ivfc[:4] == b"IVFC", "missing IVFC")
        levels = [struct.unpack_from("<QQI", ivfc, 12 + i * 24) for i in range(3)]
        check(all(level[2] == 12 for level in levels), "expected 4096-byte IVFC blocks")
        master = struct.unpack_from("<I", ivfc, 8)[0]
        align = lambda n: (n + 4095) & ~4095
        data = rom + align(0x60 + master)
        l1 = data + align(levels[2][1])
        l2 = l1 + levels[1][0]
        check(l2 + align(levels[1][1]) <= rom + romlen, "IVFC extends past RomFS")
        if full:
            for (addr, ref, ref_size), (_, count, _) in zip(
                [(l1, rom + 0x60, master), (l2, l1, levels[0][1]), (data, l2, levels[1][1])], levels
            ):
                check(align(count) // 4096 * 32 <= ref_size, "short IVFC hash table")
                for i in range(align(count) // 4096):
                    check(sha(addr + i * 4096, 4096) == read(ref + i * 32, 32), f"IVFC block {i} in level at {addr}")
        print(f"NCSD partitions {[i for i, (_, n) in enumerate(offsets) if n]}, NCCH at {start:#x}, stack {stack:#x}")
        print(f"ExeFS {exe:#x} ({exelen} bytes) {names}, RomFS {rom:#x} ({romlen} bytes)")
        print("Extended header, ExeFS files and both superblock hashes passed." + (" Full IVFC tree passed." if full else " RomFS payload unchecked."))
        return rom, romlen


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("image", type=Path)
    parser.add_argument("--full-romfs", action="store_true")
    args = parser.parse_args()
    inspect(args.image, args.full_romfs)
