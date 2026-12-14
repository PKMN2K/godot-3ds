# Godot CTR 0.3

This experimental Godot 4.4.1 branch adds a built-in **Nintendo 3DS** export platform for small, single-scene 3D games. The editor imports static BCH models and rigged GLB characters, compiles supported GDScript to ARM11, and builds a self-contained game. The target is a specialized libctru and citro3d player with a PICA200 vertex shader. It cannot run an arbitrary Godot project.

[Quick start](START-HERE.txt) · [Character animation](Animation.md) · [Supported scripts and nodes](Native-Scripting.md) · [Sample project](sample) · [Compiler](../../editor/ctr/arm_program.h)

| Export Project extension | Intended use |
| --- | --- |
| `.3ds` or `.cci` | Unencrypted CCI for a compatible emulator. The two extensions use the same format. |
| `.3dsx` | Homebrew Launcher executable with embedded SMDH metadata and RomFS. |

## Build

Start with the [Godot 4.4 source build prerequisites](https://docs.godotengine.org/en/4.4/contributing/development/compiling/index.html). Use [devkitPro](https://github.com/devkitPro) with the 3ds-dev package group, Python 3, make, and a host copy of [makerom 0.19.0](https://github.com/3DSGuy/Project_CTR/releases/tag/makerom-v0.19.0). Run from the repository root. Set DEVKITPRO to the installation directory. Keep GDScript, glTF and the 3D editor enabled.

```sh
scons platform=linuxbsd target=editor -j4
export MAKEROM=/absolute/path/to/makerom
misc/ctr/install-template.sh bin
EDITOR="$PWD/bin/godot.linuxbsd.editor.x86_64"
"$EDITOR" --headless --path misc/ctr/sample --import
"$EDITOR" --headless --path misc/ctr/sample --export-release "Nintendo 3DS" "$PWD/Sunstone-Cay.3ds"
"$EDITOR" --headless --path misc/ctr/sample --export-release "Nintendo 3DS" "$PWD/Sunstone-Cay.3dsx"
```

On Windows, build with `platform=windows` and use the devkitPro MSYS2 shell for the template step. The two host programs must match the desktop OS. For a cross-build, put the Windows versions of makerom.exe and 3dsxtool.exe with game.rsf and runtime.elf in the ctr folder beside the Windows editor. Export needs only those four files. Do not mix template versions. For a portable sample, place the two command files from [windows](windows) next to Godot-CTR.exe and Godot-CTR.console.exe. Copy the sample directory there as Sunstone-Cay. The packaged Windows editor uses the Compatibility renderer and the fallback text server. Some optional desktop modules and localized class documentation were omitted to reduce build size.

## What runs on the handheld

1. [The importer](../../editor/ctr/import.cpp) converts a supported standalone BCH into a regular Godot PackedScene. The reader decodes PICA register data, triangles, UVs, color, normals and common embedded texture formats. The BCH reader handles static models. Use the glTF importer for rigged characters.
2. [The exporter](../../editor/ctr/export.cpp) validates the visible scene and bakes geometry into a versioned RomFS file. It traverses instantiated meshes, tracks actors, and enforces a 12 MiB expanded scene limit, including geometry, textures and skin data.
3. The compiler uses Godot's GDScript parser. It emits ARMv6K hard-float instructions for the supported expressions, branches and assignments. The template contains a 64 KiB relocation-free function in its executable segment. The editor verifies both template markers, fills that function in a temporary ELF and leaves the source template unchanged. No writable executable memory or script interpreter is needed at runtime.
4. [The runtime](runtime/main.c) polls controls, executes compiled code, checks wall and collectible overlaps, draws a 400 by 240 view and updates a 320 by 240 map. The editor generates title metadata, calls makerom or 3dsxtool, and checks the output before copying it to the chosen destination.
5. [The animation exporter](../../editor/ctr/animation_export.h) samples the bone tracks through Godot’s position, rotation and scale interpolators. It evaluates each pose from parent to child and combines it with the skin bind matrices. Skinless projects retain the version 2 scene layout. A version 3 scene adds a RIG3 section after the actor state.
6. [The skinning code](runtime/motion.h) chooses a clip, interpolates matrices, blends movement changes and transforms each indexed vertex once before expanding to a second GPU vertex buffer. The PICA200 draws that mesh with its original vertex colors and UVs. The rigid actor transform still applies afterward.

## Verification

```sh
misc/ctr/tests/check.sh
python3 -B misc/ctr/tests/export_test.py "$EDITOR" "$PWD/Sunstone-Cay.3ds"
python3 misc/ctr/tests/inspect_cci.py "$PWD/Sunstone-Cay.3ds" --full-romfs
# Optional independent instruction-level check, with the Python unicorn package installed
python3 misc/ctr/tests/arm_test.py "$PWD/Sunstone-Cay.3dsx"
```

The host motion test checks two-joint blending, locomotion, jumping, reset and a corrupted index. The import tests cover geometry, 8-bit and 16-bit indices, textures, truncations and mutations. The end-to-end test imports a clean sample from a path containing spaces. It exports both formats, compares the scene payloads, edits a sprint-speed constant, checks that ARM code changes while the scene stays identical, verifies all four skeletal clips and normalized vertex weights, rejects an unsupported call and a non-bone track, preserves the previous output and checks a script-free CCI. The optional ARM test runs the game's compiled movement code with a controlled time step and math callbacks.

The read-only cartridge inspector checks decrypted 512-byte-unit NCSD/NCCH images with 4 KiB IVFC blocks. It reports partition layout, stack size and filesystem boundaries. It checks the extended header, ExeFS file hashes and filesystem superblocks. The optional full check covers the entire RomFS hash tree. These are structural and integrity checks. Boot tests and physical-device testing are separate.

The homebrew format uses a single application partition, its own title ID and the project's own geometry and code. Additional retail partitions and assets are unnecessary. No commercial game image, private key or proprietary SDK is a build input.

## Sample character

The original [courier GLB](sample/courier.glb) contains a skinned fox with four embedded animation clips. To regenerate it from the repository root, run `python3 misc/ctr/tests/make_courier.py`. Reimport after changing the model. The fixture uses no retail assets.

## Credits

- [Godot](https://github.com/godotengine/godot/tree/4.4.1-stable), MIT. This branch uses the same license for its additions. The small standard-header fixes in third-party sources support LLVM-MinGW.
- [devkitPro libctru](https://github.com/devkitPro/libctru), [citro3d](https://github.com/devkitPro/citro3d), [3dstools](https://github.com/devkitPro/3dstools) and [3ds-examples](https://github.com/devkitPro/3ds-examples).
- [Project CTR](https://github.com/3DSGuy/Project_CTR) for makerom.
- [SPICA](https://github.com/gdkchan/SPICA) for BCH research and reference decoding. The fixtures use the original sample geometry. GenerateFixture.cs targets .NET 8 with SPICA revision 82acbd63695e4ef8b95a92ce884f25ec1044788f.
