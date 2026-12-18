# Standalone Nintendo 3DS runtime

Build the ARM11 program from the repository root with Arm GNU Embedded 13.2, newlib, the matching C++ headers, GNU Make, Git, Python 3, a host C++14 compiler, curl, sha256sum and tar installed.

```sh
make -j2 -C misc/ctr/standalone
export MTE_CTR_HOME="$PWD/misc/ctr/standalone/build"
```

The first build stages the libctru revision pinned in `dual_runtime/setup.py`. The build downloads and verifies the pinned citro3d and picasso sources, assembles `field.v.pica` on the host and links the shader and renderer into the 3DS program. See [the citro3d license](citro3d.txt). Set `CROSS` to an absolute tool prefix if arm-none-eabi-gcc is outside PATH. The Makefile reuses dual_runtime's startup code and build directory. Avoid concurrent builds of those two targets. Put a trusted Project_CTR makerom 0.19 executable named `makerom` (Windows uses `makerom.exe`) beside `mte.elf`. The Windows editor archive includes both tools in its own ctr directory.

```sh
godot --headless --path misc/ctr/fieldkit --import
godot --headless --path misc/ctr/fieldkit --script res://mte/ctr_cli.gd -- new /tmp/cove "Lantern Cove"
godot --headless --path misc/ctr/fieldkit --script res://mte/ctr_cli.gd -- cia /tmp/cove/project.mteproj /tmp/cove.cia
```

The compiler reads the active project's six data tables and referenced art. It constructs an SMDH with the project title, publisher and icon, an application descriptor and a one-file RomFS. The ARM code parses the versioned world in memory. Lengths, strings and mesh buffers are four-byte aligned. Update the magic in both game.c and independent_build.gd when changing that layout. The 12 MiB limit covers the compiled world. MTE3 stores texture pixels in RGB565 with zero reserved for transparency. Meshes keep their three coordinates, UVs and face lighting. Rebuild earlier standalone checkpoints with a matched compiler and runtime.

The upper display uses citro3d and a PICA200 vertex program for perspective, texture mapping and depth testing in the field and in battles. The runtime reuses imported meshes, batches small terrain tiles and generates the default characters and scenery in 3D. The editor thumbnail and lower LCD remain 2D. An assigned image is a flat surface. Use GLB or a converted mesh for volume. Hold L or R to orbit and press Select for the next camera angle. L and R together reset north.

The game reads the element chart and move attributes from the compiled database. Combatant state includes each individual's HP, PP, experience and condition. The active six are the first six entries. The new save format accepts the older single-partner format, brings over species and levels, refills PP and starts partial XP at zero. Older builds cannot read a full party. Keep a copy of your original save before updating.

The project ID and title ID persist through checkpoints. The runtime checks both before restoring progress. A game update should preserve record order, event order and map coordinates because the save uses numeric indexes. For story changes that would invalidate progress, give the test build a separate identity. Back up the emulator profile before testing changes.

Run `bash misc/ctr/mapwork/check_editor.sh` for authoring tests. Install the test CIA in Azahar to check gameplay on both displays. No original game file, system keys, desktop game export or save from another game is needed. Refer to the [editor guide](../fieldkit/mte/README.md#build-a-standalone-game) for controls, supported project data and limits.

## Comparing behavior on two screens

Use observed inputs and screen output for comparisons. Keep the standalone build independent of game files, executable code, game assets and reference saves. A matching sequence verifies only that behavior.

- In an earlier dual-screen trainer battle recording the command screen led to a three-move picker. Four readings of its three PP counters at frames 39,960, 40,320, 40,680 and 41,040 were (35, 40, 25), (34, 40, 25), (33, 40, 25) and (32, 40, 25).
- To repeat the check, make a separate project with three moves at level 1, in that order of PP. Give the first move power 8 and accuracy 100. Place a trainer beside the player with a low-power partner that can take three hits. In Azahar open Fight, read the counters, choose the first move, wait for both actions and reopen Fight. Repeat for three turns. Only the selected counter should decrease. In a separate test, set its PP to 1 and verify that trying to reuse it while other moves remain costs no turn.
- Set up a test strip of tall grass with a single encounter entry. Test a Normal physical attack against a Ghost / Grass target. The hit should cost PP and leave HP unchanged. Use a higher-priority damaging move that inflicts sleep with 100% chance. Check the condition label, capture a weakened opponent, open the party and switch leads. Save, restart and reload to check the captured partner's condition, level and remaining HP.
- Try a separate project with a sloped GLB floor and distinct objects. Orbit and change height to inspect the visible faces, the player's contact with the floor and foreground occlusion. A 2D paint swatch is insufficient to verify the installable game.
