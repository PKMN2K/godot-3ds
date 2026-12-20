# SPDX-License-Identifier: GPL-3.0-only
"""Exercise Blender's byte and float pixel buffer conventions in the headless editor checks."""

import sys
import unittest
from array import array
from types import SimpleNamespace
from unittest.mock import patch

with patch.dict(sys.modules, bpy=SimpleNamespace()):
    from mapwork.blender import mte_tiles


class TileColorTest(unittest.TestCase):
    def texture(self, rgba, *, size=(1, 1), space="sRGB", floating=False):
        class Pixels(array):
            def foreach_get(self, target):
                target[:] = self

        image = SimpleNamespace(
            name="test",
            size=size,
            pixels=Pixels("f", rgba),
            is_float=floating,
            colorspace_settings=SimpleNamespace(name=space),
        )
        with patch.object(mte_tiles, "material_source", return_value=(None, image)):
            return mte_tiles.pixels(None)

    def test_srgb_bytes(self):
        # The 60 x 60 interior covers all 256 channel values. Check its two-pixel border too.
        colors = [bytes((n % 256, 255 - n % 256, 94, 255)) for n in range(60 * 60)]
        block, textured = self.texture([v / 255 for v in b"".join(colors)], size=(60, 60))
        self.assertTrue(textured)
        for y in range(64):
            for x in range(64):
                u, v = (min(59, max(0, p - 2)) for p in (x, y))
                i = (y * 64 + x) * 4
                self.assertEqual(block[i : i + 4], colors[v * 60 + u])

    def test_linear_sources(self):
        color = (0.5, 0.25, 1.0, 1.0)
        expected = bytes((188, 137, 255, 255)) * 4096
        self.assertEqual(self.texture(color, floating=True), (expected, True))
        self.assertEqual(self.texture(color, space="Non-Color"), (expected, True))
        material = SimpleNamespace(use_nodes=False, diffuse_color=color)
        self.assertEqual(mte_tiles.pixels(material), (expected, False))

    def test_transparency(self):
        with self.assertRaisesRegex(ValueError, "transparency"):
            self.texture((0.1, 0.2, 0.3, 0.5))
