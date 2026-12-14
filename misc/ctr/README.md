# Godot CTR 0.1

This branch adds a built-in BCH importer and an unencrypted 3DS cartridge exporter to Godot 4.4.1. The fork is experimental. See [the quick start](START-HERE.txt) for workflow, controls, limits and project requirements.

## How it works

- `editor/ctr/bch_reader.h` parses a bounded copy of the input, resolves BCH sections, decodes PICA register writes and reads interleaved vertices and indexed triangles. It accepts compatibility bytes 0x07 through 0x23, but the automated fixtures target 0x21. Other layouts can fail. Only the first texture name in 0x21+ materials is bound automatically. The reader handles the base mip of common 2D PICA formats including ETC1 and ETC1A4.
- `editor/ctr/import.cpp` creates ImporterMeshInstance3D nodes so the normal Godot scene importer produces a PackedScene. No SPICA installation or intermediate model conversion is needed.
- `editor/ctr/export.cpp` validates the visible main scene, flattens transforms and bakes meshes and materials. The binary scene is saved to a temporary RomFS. The editor invokes the bundled open-source makerom tool, verifies both the NCSD and application NCCH headers and copies the result to the selected destination.
- `runtime/main.c` and `runtime/vertex.v.pica` run on the 3DS ARM11 and PICA200. The runtime has a fixed set of behaviors. It contains no Godot scripting VM or Godot engine port. It renders one monoscopic 400 by 240 view and uses the lower screen for controls and status.

## Build from the repository root

Use Godot's standard dependencies and SCons with a C++17 compiler. The distributed Windows build uses LLVM-MinGW and the Compatibility renderer. A typical local editor build is

```sh
scons platform=linuxbsd target=editor -j4
```

On Windows use `platform=windows`. Set up the devkitPro 3DS development tools including devkitARM, libctru, citro3d, picasso, make and Python 3. In that development shell run

```sh
make -C misc/ctr/runtime
mkdir -p bin/ctr
cp misc/ctr/runtime/game.rsf misc/ctr/runtime/runtime.elf bin/ctr/
```

Place [makerom 0.19.0](https://github.com/3DSGuy/Project_CTR/releases/tag/makerom-v0.19.0) for the editor host in `bin/ctr/`. Name it `makerom.exe` on Windows or `makerom` on Linux. Give the Linux binary execute permission. The adjacent tool directory is resolved from the editor executable. The editor does not download or run project-specified build tools.

## Tests

```sh
misc/ctr/tests/check.sh
python3 misc/ctr/tests/export_test.py /absolute/path/to/built/editor
```

The first test checks positions, winding, UVs, colors, signed short scaling, 8-bit and 16-bit indices, offsets and three texture formats against independently serialized fixtures. It also walks all truncations and single-byte XOR mutations of the sample. To enable instrumentation set `CXXFLAGS="-fsanitize=address,undefined -no-pie"` on compatible Linux compilers.

The second test runs a fresh headless editor import, exports the sample from a temporary directory containing spaces, checks NCSD/NCCH, ExeFS and RomFS, verifies the five imported meshes and checks that a script prevents a second export from overwriting the first. Pass a second argument to keep a copy of the resulting cartridge. Emulator testing is separate.

The fixture generator is a .NET 8 console program referencing the SPICA project at revision `82acbd63695e4ef8b95a92ce884f25ec1044788f`. Give it an output BCH path. The optional second argument is `wide` for the offset and 16-bit index test or `0`, `12`, or `13` for the texture fixtures. No game assets are included.

## References and credits

- [Godot](https://github.com/godotengine/godot/tree/4.4.1-stable), MIT. The changes here use the same license. The third-party include fixes enable compilation with recent LLVM-MinGW headers.
- [SPICA by gdkchan and contributors](https://github.com/gdkchan/SPICA) for BCH, PICA and texture format research, test serialization and reference decoding.
- [devkitPro](https://github.com/devkitPro) for libctru, citro3d, the 3DS examples and build tools.
- [Project CTR](https://github.com/3DSGuy/Project_CTR) for makerom.
