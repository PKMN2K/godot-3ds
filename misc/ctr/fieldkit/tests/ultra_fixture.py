"""Independent, non-playable Ultra Sun format fixture. Contains only generated test values."""

import hashlib
import sys
from pathlib import Path
from struct import pack, pack_into, unpack_from

BLOCK = 4096
MIB = 1024 * 1024
SIZE = 4096 * MIB
APP = 0x4000
EXE = 0x5000
ROM = 0xA000
BASE = ROM + BLOCK
TITLE = 0x00040000001B5000
LENGTH = 0xDA0A5FD3
DATA = (LENGTH + BLOCK - 1) // BLOCK * BLOCK
N = 976
PERSONAL = 4 * MIB - (72 + 20 * (N + 1)) - 807 * 84 - 4
CARD = "fixture.3ds"


def sha(data):
    return hashlib.sha256(data).digest()


def align(value, size=BLOCK):
    return (value + size - 1) // size * size


def garc(rows):
    data = bytearray()
    entries = bytearray()
    count = len(rows)
    for row in rows:
        start = len(data)
        data += row + b"\xff" * (-len(row) % 4)
        entries += pack("<4I", 1, start, len(data), len(row))
    header = 72 + count * 20
    longest = max(map(len, rows))
    output = b"CRAG" + pack("<IHHIII", 36, 0xFEFF, 0x600, 4, header, header + len(data))
    output += pack("<III", align(longest, 4), longest, 4)
    output += b"OTAF" + pack("<IHH", 12 + count * 4, count, 65535)
    output += b"".join(pack("<I", 16 * i) for i in range(count))
    output += b"BTAF" + pack("<II", len(entries) + 12, count) + entries
    return output + b"BMIF" + pack("<II", 12, len(data)) + data


def archives():
    personal = []
    learn = []
    egg = []
    for i in range(N):
        row = bytearray(84)
        row[:9] = bytes([50, 51, 52, 53, 54, 55, 1, 2, 80])
        row[11] = 0xA0
        row[18:27] = bytes([127, 10, 70, 0, 1, 2, 1, 1, 1])
        row[32:35] = bytes([1, 0xC0, 50])
        row[52] = 0xB0
        if i == 807:
            pack_into("<H", row, 28, 975)
            row[32] = 2
        personal.append(row)
        learn.append(b"".join(pack("<HH", 10 + j, j) for j in range(16 + (i < 436))) + b"\xff" * 4)
        moves = [10, 11, 12, 13] + ([14, 15] if i < 689 else [])
        egg.append(pack("<HH", 975 if i == 807 else 0, len(moves)) + b"".join(pack("<H", m) for m in moves))
    personal.append(b"".join(personal))
    moves = b"WD" + pack("<H", 729) + b"".join(pack("<I", 2924 + i * 40) for i in range(730))
    default = bytes([1, 0, 1, 75, 95, 20]) + bytes(34)
    special = bytearray(default)
    special[4], special[14] = 101, 6
    moves += default * 2 + special + default * 726
    return {
        "a/0/1/1": (0x1000, garc([moves])),
        "a/0/1/2": (0x10000, garc(egg)),
        "a/0/1/3": (0x20000, garc(learn)),
        "a/0/1/4": (0x40000, garc([bytes(64)] * N)),
        "a/0/1/7": (PERSONAL, garc(personal)),
        "a/0/1/9": (0x80000, garc([bytes(36)] * 960)),
        "a/1/0/6": (0x60000, garc([bytes(20), bytes([1, 0, 0, 1]) + bytes(16)])),
        "a/1/0/7": (0x70000, garc([bytes(32), bytes(14) + bytes([20, 0, 1]) + bytes(15)])),
    }


def metadata(files):
    no = 0xFFFFFFFF
    dirs = bytearray()
    entries = bytearray()
    paths = ["", "a", "a/0", "a/0/1", "a/1", "a/1/0"]
    offsets = {key: (28 * i - 4 if i else 0) for i, key in enumerate(paths)}
    for key in paths:
        parent, _, name = key.rpartition("/")
        children = [s for s in paths if s and s.rpartition("/")[0] == key]
        siblings = [s for s in paths if s > key and s.rpartition("/")[0] == parent] if key else []
        items = [s for s in files if s.rpartition("/")[0] == key]
        child = offsets[children[0]] if children else no
        sibling = offsets[siblings[0]] if siblings else no
        first = len(entries) if items else no
        dirs += pack("<6I", offsets[parent], sibling, child, first, no, 2 if name else 0)
        if name:
            dirs += name.encode("utf-16-le") + bytes(2)
        for i, path in enumerate(items):
            pos, data = files[path]
            following = len(entries) + 36 if i + 1 < len(items) else no
            entries += pack("<IIQQII", offsets[key], following, pos - 0x800, len(data), no, 2)
            entries += path[-1].encode("utf-16-le") + bytes(2)
    header = pack("<10I", 40, 40, 4, 44, len(dirs), 44 + len(dirs), 4, 48 + len(dirs), len(entries), 0x800)
    return header + bytes(4) + dirs + bytes(4) + entries


def hashes(data):
    result = b"".join(sha(data[p : p + BLOCK]) for p in range(0, len(data), BLOCK))
    return result.ljust(align(len(result)), b"\0")


def tree(front):
    leaf_size = (DATA // BLOCK) * 32
    leaves = hashes(front)[: len(front) // BLOCK * 32]
    leaves += sha(bytes(BLOCK)) * ((DATA - len(front)) // BLOCK)
    leaves = leaves.ljust(align(leaf_size), b"\0")
    parents = hashes(leaves)
    master = hashes(parents)[: len(parents) // BLOCK * 32]
    iv = bytearray(BLOCK)
    pack_into("<4sII", iv, 0, b"IVFC", 0x10000, len(master))
    offset = 0
    for i, length in enumerate([len(leaves) // BLOCK * 32, leaf_size, LENGTH]):
        pack_into("<QQI", iv, 12 + 24 * i, offset, length, 12)
        offset += align(length)
    pack_into("<I", iv, 84, 92)
    iv[96 : 96 + len(master)] = master
    return iv, parents, leaves


def generate(path):
    files = archives()
    front = bytearray(5 * MIB)
    meta = metadata(files)
    front[: len(meta)] = meta
    for pos, data in files.values():
        front[pos : pos + len(data)] = data
    iv, parents, leaves = tree(front)
    end = BASE + DATA + len(parents) + len(leaves)
    head = bytearray(BASE)
    head[ROM:BASE] = iv
    pack_into("<4sIQ", head, 256, b"NCSD", SIZE // 512, TITLE)
    pack_into("<4I", head, 0x120, APP // 512, (end - APP) // 512, end // 512, 8)
    pack_into("<4sIQ", head, APP + 256, b"NCCH", (end - APP) // 512, TITLE)
    pack_into("<H", head, APP + 0x112, 2)
    pack_into("<Q", head, APP + 0x118, TITLE)
    head[APP + 0x150 : APP + 0x15A] = b"CTR-P-A2AA"
    pack_into("<I", head, APP + 0x180, 1024)
    head[APP + 0x18F] = 4
    pack_into("<III", head, APP + 0x1A0, (EXE - APP) // 512, (ROM - EXE) // 512, 1)
    pack_into("<III", head, APP + 0x1B0, (ROM - APP) // 512, (end - ROM) // 512, 4)
    for i, (name, pos, data) in enumerate([(b".code", 0, bytes(512)), (b"icon", 512, b"SMDH" + bytes(0x36BC))]):
        pack_into("<8sII", head, EXE + i * 16, name, pos, len(data))
        start = EXE + 512 + pos
        head[start : start + len(data)] = data
        h = EXE + 480 - 32 * i
        head[h : h + 32] = sha(data)
    head[APP + 0x160 : APP + 0x180] = sha(head[APP + 512 : APP + 1536])
    head[0x11C0:0x1200] = sha(head[EXE : EXE + 512]) + sha(iv[:2048])
    head[APP + 0x1C0 : APP + 0x200] = head[0x11C0:0x1200]
    with path.open("xb") as out:
        out.write(head)
        out.write(front)
        out.seek(BASE + DATA)
        out.write(parents)
        out.write(leaves)
        out.write(b"secondary partition")
        out.seek(SIZE - 1)
        out.write(b"\x89")


def verify(path):
    assert path.stat().st_size == SIZE
    with path.open("rb") as src:
        head = src.read(BASE)
        front = src.read(5 * MIB)
        for copy in range(2):
            row = PERSONAL + 72 + 20 * (N + 1) + 84 * (807 + copy * N)
            assert front[row : row + 6] == bytes([101, 51, 52, 53, 111, 55])
            assert front[row + 11] & 0xF0 == 0xA0 and front[row + 52] == 0xB8
            assert unpack_from("<H", front, row + 36)[0] == 255
        files = archives()
        for name, field, value in [
            ("a/0/1/1", 92 + 2924 + 40 * 728 + 3, 120),
            ("a/0/1/1", 92 + 2924 + 40 * 728 + 4, 101),
            ("a/0/1/1", 92 + 2924 + 40 * 728 + 6, 253),
            ("a/0/1/1", 92 + 2924 + 40 * 728 + 14, 6),
            ("a/1/0/7", 112 + 32 + 14, 50),
        ]:
            assert front[files[name][0] + field] == value
        item = files["a/0/1/9"][0] + 72 + 960 * 20 + 959 * 36
        assert unpack_from("<H", front, item)[0] == 340
        iv, parents, leaves = tree(front)
        assert head[ROM:BASE] == iv and head[0x11E0:0x1200] == sha(iv[:2048])
        assert head[APP + 0x1C0 : APP + 0x200] == head[0x11C0:0x1200]
        src.seek(BASE + DATA)
        assert src.read(len(parents)) == parents and src.read(len(leaves)) == leaves
        assert src.read(19) == b"secondary partition"
        src.seek(-1, 2)
        assert src.read() == b"\x89"
    print("Independent verification of 4 GiB card, personal copies, IVFC and secondary data passed.")


if __name__ == "__main__":
    folder = Path(sys.argv[2])
    if sys.argv[1] == "generate":
        generate(folder / CARD)
    else:
        verify(folder / "edited.3ds")
