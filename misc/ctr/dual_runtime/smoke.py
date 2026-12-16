"""Run the default demo under the Tanuki3DS testdual harness, using an isolated SD."""

import os
import struct
import subprocess
import sys
import tempfile
from pathlib import Path

CONTROLS = """20 30 0 85 169
32 36 1
39 42 400
45 55 10
60 63 800
75 79 0 34 225
"""


def run(emulator, rom):
    controls = Path("controls.txt")
    controls.write_text(CONTROLS)
    subprocess.run([emulator, rom, "90", "10", controls], check=True, timeout=40,
                   env=dict(os.environ, LIBGL_ALWAYS_SOFTWARE="1"))

    def frame(number):
        header, pixels = Path(f"frame{number:04d}.ppm").read_bytes().split(b"\n255\n", 1)
        assert header == b"P6\n400 480" and len(pixels) == 400 * 480 * 3
        return pixels

    def pixel(pixels, x, y):
        offset = (y * 400 + x) * 3
        return tuple(pixels[offset:offset + 3])

    # Both screens start at their native resolutions, bottom centered under top.
    first, touch, night, moved, loaded, light = map(frame, (10, 30, 40, 60, 70, 90))
    red = (255, 85, 74)
    assert pixel(first, 40 + 160, 240 + 122) == red
    assert pixel(touch, 40 + 85, 240 + 169) == red
    assert pixel(touch, 112, 201) == red
    assert pixel(night, 0, 0) != pixel(touch, 0, 0)
    assert pixel(moved, 40 + 85, 240 + 169) != red
    assert pixel(loaded, 40 + 85, 240 + 169) == red
    assert pixel(light, 0, 0) == pixel(first, 0, 0)
    save = Path("3ds/sdmc/twin-tides.sav").read_bytes()
    assert struct.unpack("<4H", save) == (85, 169, 1, 0x5454)
    print("PASS: dual RGB565 screens, stylus, buttons, SD save and load")


if __name__ == "__main__":
    harness = Path(sys.argv[1]).resolve()
    demo = (Path(__file__).parent / "build/dual.3dsx").resolve()
    with tempfile.TemporaryDirectory() as folder:
        os.chdir(folder)
        run(harness, demo)
