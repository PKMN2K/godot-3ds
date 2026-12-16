# Native dual-screen example for Nintendo 3DS

**Twin Tides** is a small standalone homebrew program. Sail across the upper LCD and steer with the chart on the lower LCD. It uses libctru and a software framebuffer. This directory builds independently of the Godot editor. It accepts C game code and one binary asset file. It has no Godot scene loader or GDScript interpreter.

## Build

Use a POSIX shell, Git, Python 3.8+, GNU Make and the Arm GNU bare-metal toolchain with GCC, G++ and newlib. Tested with Arm GNU 13.2.Rel1. From this directory run

```sh
make -j4
```

The first build runs `setup.py` to fetch the pinned [devkitPro/libctru revision](https://github.com/devkitPro/libctru/tree/0347d0da689131a650edee476022ebc64c6cebba). It stages sources in `build/libctru` and adjusts two lock types there for Arm GNU newlib. To use an existing unmodified checkout at that revision, run `python3 setup.py --source /path/to/libctru` before the first build. To specify the compiler, pass `CROSS=/path/to/bin/arm-none-eabi-` to Make.

Open `build/dual.3dsx` in a compatible homebrew environment or emulator. The build generates its launcher icon and embeds `demo.txt` as the chart title. If the chart says **NO SCENE**, the runtime could not read the embedded file. The example was tested with Tanuki3DS, with physical hardware testing still outstanding.

| Control | Action |
| --- | --- |
| Stylus on chart | Set position |
| D-pad or Circle Pad | Sail |
| A | Switch daylight and moonlight |
| X | Save position and light setting to `sdmc:/twin-tides.sav` |
| Y | Load the last valid position and light setting |
| Start | Exit |

The four labeled buttons on the lower LCD also respond to touch.

## Supply your own game

Include `runtime.h` in your C file and implement `play`. For example, substitute your own paths in the command below.

```sh
make PLAY=game.c EXTRA='draw.c stats.c' SCENE=assets.bin TITLE='My Game' OUTPUT=build/my-game.3dsx
```

- Omit `EXTRA` for a single source file. Use `CPPFLAGS` for extra include paths. Run `make clean` when changing compiler settings. This retains the staged library.
- Redraw both RGB565 back buffers every frame. The upper screen is 400 × 240, the lower screen is 320 × 240. Use `lcd_index(x, y)` for a top-left origin. Return zero to continue and nonzero to quit.
- Input uses libctru held masks. Circle Pad directions also set the corresponding D-pad bits. Touch coordinates are relative to the lower LCD and become `(-1, -1)` on release.
- `asset_load(&length)` reads the single RomFS file into a caller-owned buffer. Free it with `free`. Failure returns NULL and sets length to zero. The file must fit in application memory along with game state. The packer rejects empty files and sizes of 64 MiB or more.
- Define `const char save_path[] = "/my-game.sav";` to select a unique file at the SD root. The default is `/dual-runtime.sav`. Use `save_data(&state, sizeof state, 1)` to write a fixed-size record and mode zero to read. Both return one on success. Validate saved values before using them.
- The runtime uses direct FSUSER calls. Standard file descriptors, signals and wall-clock functions are unavailable. The packer targets this project's ARM ELF layout and the single embedded file.

## Optional regression check

With the default demo built, run `python3 smoke.py /path/to/testdual` if you have a Tanuki3DS test harness accepting `ROM frames capture_interval controls_file` and producing 400 × 480 PPM captures. This harness is an optional external tool. The test runs with an isolated temporary SD directory and checks both screens, touch, D-pad movement, lighting, saving and reloading over 90 frames.

The dependency's [license and attribution](https://github.com/devkitPro/libctru/blob/0347d0da689131a650edee476022ebc64c6cebba/README.md#license) apply to the staged libctru source. Generated files remain under `build/` with the default settings.
