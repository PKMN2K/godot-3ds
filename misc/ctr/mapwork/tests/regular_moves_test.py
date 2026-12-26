# SPDX-License-Identifier: MIT
"""Public tests contain no extracted rows, sequences, modules or images."""

import struct
import unittest
from pathlib import Path
from tempfile import TemporaryDirectory

from mapwork import regular_moves as moves


class RegularMovesTest(unittest.TestCase):
    def setUp(self):
        self.entry = struct.pack("<6H", 1, 1, 2, 5, 65535, 65535)
        header = b"CRAG" + b"\0" * 24
        self.archive = moves.rebuild(header, [self.entry] * 826)

    def test_all_regular_ids(self):
        self.assertEqual(len(moves.IDS), 54)
        self.assertTrue(set(moves.EVENTS) <= set(moves.IDS))
        for number in range(622, 729):
            option = [f"252:5:{number}"]
            if number not in moves.IDS:
                with self.assertRaises(ValueError):
                    moves.learnset(self.archive, option)
                continue
            changed = moves.members(moves.learnset(self.archive, option))
            new = self.entry[:-4] + struct.pack("<HH", number, 5) + self.entry[-4:]
            self.assertEqual(changed.pop(252), new)
            self.assertEqual(changed, [self.entry] * 825)

    def test_reject_conflicts_and_bad_inputs(self):
        for bad in ("0:1:659", "826:5:710", "1:0:663", "1:101:663", "1:5:719", "1:1:669", "1:1"):
            with self.assertRaises(ValueError):
                moves.learnset(self.archive, ["1:5:669", bad])
        with self.assertRaises(ValueError):
            moves.members(self.archive[:-4])
        with self.assertRaises(ValueError):
            moves.battle_module(bytes(1024), {})
        with TemporaryDirectory() as temp:
            root = Path(temp)
            with self.assertRaises(ValueError):
                moves.build(root / "missing", root, root, [])

    def test_particle_channels(self):
        packet = bytearray(158)
        for offset, opcode in ((16, 43), (42, 47), (80, 52)):
            struct.pack_into("<IIHHH", packet, offset, 55, 60, 10, 0, opcode)
        struct.pack_into("<IIHHH", packet, 106, 55, 59, 10, 0, 52)
        struct.pack_into("<IIHHH", packet, 132, 55, 60, 2, 0, 52)
        fixed = moves.reuse_channels(packet, (16,))
        self.assertEqual([i for i in range(len(packet)) if fixed[i] != packet[i]], [24, 50, 88, 114])
        self.assertEqual([fixed[i] for i in (24, 50, 88, 114)], [0, 0, 0, 0])
        with self.assertRaises(ValueError):
            moves.reuse_channels(fixed, (16,))

    def test_patch_scope(self):
        patch = moves.code_patch()
        self.assertEqual(patch[:5], b"PATCH")
        self.assertEqual(patch[-3:], b"EOF")
        self.assertEqual(len(patch), 53)
        offsets = set()
        for pos in range(5, 50, 9):
            offsets.add(int.from_bytes(patch[pos : pos + 3], "big"))
            self.assertEqual(patch[pos + 3 : pos + 9], b"\0\4" + struct.pack("<I", 723))
        self.assertEqual(len(offsets), 5)
        self.assertTrue(all(x % 4 == 0 and 0 <= x < 0x479604 for x in offsets))
