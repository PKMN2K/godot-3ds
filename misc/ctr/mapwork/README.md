# Monster Tamer Essentials OR | Maps & events

MTE-OR uses Porymap3D 0.5 for native map and event editing. The companion runs in its own desktop window. Studio selects the project and zone, syncs saved edits, creates portable checkpoints and builds a dual-screen game card.

## Start on Windows

1. Extract the entire MTE-OR folder to a writable location. Launch **Open-MTE-OR.cmd**. The first launch imports the Godot project. Keep the Windows x64 Java runtime, app and launcher together under MapWorkshop.
2. Choose **New from 3DS** and supply your own unencrypted, complete 2 GiB Omega Ruby Rev 2 image (CTR-P-ECRA). You can select a ZIP or the first .zip.001 part if the first file is a .3ds or .cci. Keep all parts together. Choose a new project folder outside the installation. Allow about 1 GiB for the working files, 2 GiB per build and another 2 GiB if extracting an image.
3. To resume, use **Open project** with project.mteproj or **Restore checkpoint** with a .mtepack and a new folder. Use **Select original .3ds** to attach the matching original. A rebuilt card has a different fingerprint.
4. Open **Maps & events**. Search for a location or an exact zone such as **#6**. Double-click the row or choose **Open map & events**. The first visit extracts a working copy from the verified source.
5. Start from a template with **New Map**. Choose blank or copied regions, set the name and dimensions and optionally connect both ends of a doorway. A 2 × 2 grid gives you 80 × 80 tiles. The first new zone is #536. The game needs a multiple of four zones, so #537–539 are editable spare slots. Use **Added maps** to find them.
6. Use **Terrain** for a local adjustment. Use **Design map** for a complete region or a rectangular map. Save the editable .p3l directly in the suggested layouts folder. **Preview game model** (F3) requires OpenGL 2. **Compile to zone** replaces geometry, movement, collision and props for the target. Check entrances, heights, event positions and material warnings. Choose **Skip** for door wiring if you want to keep existing connections.
7. Open **Events** to place a person, object, trigger or warp independently. For dialogue, select the NPC, choose **Commands**, add **Show text**, then **Compile & assign**. Check map properties and encounter tables separately. Use **Save**, close the Porymap3D window and wait for the sync result in Studio.
8. Choose **Save checkpoint** to preserve an editable copy. Use **Back to cartridge → Build .3ds** with a new filename. Start the resulting image in an isolated emulator profile with no conflicting mods or patches. The game retains its title ID and can see an existing save in the same profile.

To practice independently, open MapWorkshop/Porymap3D.exe. Launch through MTE-OR for automatic project sync. The standalone game setup wizard and the Bellshore demo use separate workflows. See MapWorkshop/QUICKSTART.md for the detailed Porymap3D controls.

## Cedar Run test map

If you have the separate MTE-OR-Cedar-Run.mtepack, restore it as above and search for **#536**. The editable design is layouts/Cedar.p3l. The example includes a river crossing, elevated ground, stairs, a house, scenery and a local greeting. It is a test area with a single return warp. The house and sign serve as landmarks.

In Littleroot Town (#6), approach tile (98, 173) from (98, 174) by walking north. The test entrance is an unmarked tile on the grass between the two houses, just above the lab. In Cedar Run, walk north from the arrival tile (41, 41) to return. Walk left a step and speak to the person beside the path to test the local dialogue. Use a separate save. A save inside a new zone needs a build containing that zone.

## What changed

| Workflow | Previously in the Omega Ruby target | MTE-OR with MapWorkshop |
| --- | --- | --- |
| Find a map | Cartridge label and species controls only | Search original and added zones by ID or name, with area and matrix IDs |
| Design terrain | The painter was available in the Bellshore demo | Native movement brushes, layers, undo, redo, sample, rectangle, fill, terrain, height, slopes and stairs |
| Edit scenery | No native object layer | Searchable catalog, footprint checks, per-map palette, independent event placement and model preview |
| Add locations | Fixed retail table | Blank or cloned maps, private resources, paired entrances and expanded zone and script support |
| Edit events | No native event authoring in Studio | NPCs, warps, triggers, objects, command sequences, scripts, map properties and encounters |
| Save and build | Plan and fingerprint | Layouts and palettes, verified changes, native card rebuild and the separate Porymap3D mod export option |

**Design map → Tileset…** selects terrain brushes and catalog objects for the current zone. Use **Copy from…** to reuse another zone’s .p3t selection. Changing a palette leaves placed content intact. This is an MTE-OR palette format. Custom Blender geometry still needs explicit model, collision and placement work. Opening an arbitrary scene does not automatically classify meshes as working brushes or events.

Designs can span up to 8 × 8 regions. An object must fit inside one region. Whole-map compilation requires a matching rectangular matrix. A layout file alone does not change a game. Compiling the design and syncing the workspace does. The game has finite area IDs, memory, location names and script space. Check the editor’s review before allocating new maps.

## Storage and recovery

- MapWork holds local game files, the executable, pristine snapshots and the workspace. Keep the project private. Do not move or edit its files with the window open.
- A checkpoint includes the plan, manifest, optional data/field.mted and .p3l and .p3t files saved directly under layouts. It omits the original image, extracted game tree, executable, save and machine paths. Map changes can contain game-derived data. Keep these checkpoints private. The limits are 64 MiB per file, 256 MiB total and 4,096 entries.
- If the editor closes unexpectedly, open **Maps & events → Sync changes**. Pending changes block builds and checkpoints until sync completes. If an extraction is damaged, back up the whole project first. Restore a checked checkpoint into a fresh directory and reattach the original.
- For an expanded map table the builder regenerates the matching executable changes from the original code and new table. It repacks archives in a temporary copy, updates file locations and integrity tables and preserves secondary partitions. Do not layer the same changes over the rebuilt image. Modified cards are unsigned and intended for emulator testing.
- The separate animation editor exports its own mod. Those standalone exports are outside the map checkpoint.

## Build from source

From misc/ctr, use Python 3.10+ and a full JDK 17 or 21 with java on PATH. Supply the original Porymap3D-0.5-Windows-x64.zip and Godot-CTR-0.3-Windows-x64.zip packages. The script checks the SHA-256 values pinned in build.py. It patches the bundled Java sources, compiles the companion for Java 17 and retains the original sources, licenses and notices. No game files are required for packaging.

```sh
python3 mapwork/build.py Porymap3D-0.5-Windows-x64.zip --godot Godot-CTR-0.3-Windows-x64.zip --windows MTE-OR-Maps-Windows-x64.zip
```

For a development install, use --jar MapWorkshop/app/Porymap3D.jar with the same Porymap3D ZIP. On Linux supply Java 17+, the original app/lib jars and the matching JOGL and GlueGen natives from the bundled source archive. Set MTE_MAP_HOME to the absolute companion directory if it is outside misc/ctr. On Windows use the packaged launcher configuration. The Java companion and build script are GPL-3.0-only. The Godot editor invokes the companion as a separate program.

## Headless checks

Run the following from fieldkit. Use absolute paths, a disposable project and a clean original. The optional four coordinates create a two-way entrance. The headless compile command targets an entire matching zone and leaves existing warp wiring in place. The desktop window offers the additional interactive door and sign choices.

```sh
godot --headless --script res://tests/ctr_maps_test.gd
godot --headless --script res://mte/ctr_cli.gd -- import /games/source.3ds /games/test
godot --headless --script res://mte/ctr_cli.gd -- maps prepare /games/test/project.mteproj /games/source.3ds
godot --headless --script res://mte/ctr_cli.gd -- maps new /games/test/project.mteproj /games/source.3ds 6 "Cedar Run" 2 2 98 173 41 40
godot --headless --script res://mte/ctr_cli.gd -- maps compile /games/test/project.mteproj /games/source.3ds 536 /games/test/layouts/Cedar.p3l
godot --headless --script res://mte/ctr_cli.gd -- checkpoint /games/test/project.mteproj /games/test.mtepack
godot --headless --script res://mte/ctr_cli.gd -- restore /games/test.mtepack /games/roundtrip
godot --headless --script res://mte/ctr_cli.gd -- build /games/roundtrip/project.mteproj /games/source.3ds /games/Cedar.3ds
```

Supply or create the layout before the compile step. For the reproducible fixture, compile mapwork/tests/*.java against the integrated JAR and app/lib/*. Run ctrmap.setup.FieldFixture with /games/test/MapWork and create after maps new, then run it with check after maps compile. After restoring, run maps prepare to rebuild the local workspace before another check. Run ctrmap.humaninterface.TilesetTest for a game-free palette check.
