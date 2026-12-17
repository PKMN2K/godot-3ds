# Standalone Nintendo 3DS runtime

Build the ARM11 program from the repository root with Arm GNU Embedded 13.2, newlib, the matching C++ headers, GNU Make, Git and Python 3 installed.

```sh
make -j2 -C misc/ctr/standalone
export MTE_CTR_HOME="$PWD/misc/ctr/standalone/build"
```

The first build stages the libctru revision pinned in `dual_runtime/setup.py`. Set `CROSS` to an absolute tool prefix if arm-none-eabi-gcc is outside PATH. The Makefile reuses dual_runtime's startup code and build directory. Avoid concurrent builds of those two targets. Put a trusted Project_CTR makerom 0.19 executable named `makerom` (Windows uses `makerom.exe`) beside `mte.elf`. The Windows editor archive includes both tools in its own ctr directory.

```sh
godot --headless --path misc/ctr/fieldkit --import
godot --headless --path misc/ctr/fieldkit --script res://mte/ctr_cli.gd -- new /tmp/cove "Lantern Cove"
godot --headless --path misc/ctr/fieldkit --script res://mte/ctr_cli.gd -- cia /tmp/cove/project.mteproj /tmp/cove.cia
```

The compiler reads the active project's six data tables and referenced art. It constructs an SMDH with the project title, publisher and icon, an application descriptor and a one-file RomFS. The ARM code parses the versioned world in memory. Lengths, strings and mesh buffers are four-byte aligned. Update the magic in both game.c and independent_build.gd when changing that layout. The 12 MiB limit covers the compiled world. All graphics use RGB565, with zero reserved for a transparent pixel. Fixed camera poses use a bounded cache to keep repeated objects inexpensive.

The project ID and title ID persist through checkpoints. The runtime checks both before restoring progress. A game update should preserve record order, event order and map coordinates because the save uses numeric indexes. For story changes that would invalidate progress, give the test build a separate identity. Back up the emulator profile before testing changes.

Run `bash misc/ctr/mapwork/check_editor.sh` for authoring tests. Install the test CIA in Azahar to check gameplay on both displays. No original game file, system keys, desktop game export or save from another game is needed. Refer to the [editor guide](../fieldkit/mte/README.md#build-a-standalone-game) for controls, supported project data and limits.
