# Standalone Nintendo 3DS runtime

Build the ARM11 program from the repository root with Arm GNU Embedded 13.2, newlib, the matching C++ headers, GNU Make, Git, Python 3, a host C++14 compiler, curl, sha256sum and tar installed.

```sh
make -j2 -C misc/ctr/standalone
export MTE_CTR_HOME="$PWD/misc/ctr/standalone/build"
```

The ARM toolchain needs its C++ front end. The standalone game compiles `game.cpp` and its included headers as GNU C++20 without exceptions, RTTI or thread-safe local static initialization. The `play` entry keeps the C interface to the launcher. Startup, libctru and citro3d retain their SDK languages. Both packages run the same game executable. The editor and project compiler run on the host.

The first build stages the libctru revision pinned in `dual_runtime/setup.py`. The build downloads and verifies the pinned citro3d and picasso sources, assembles `field.v.pica` on the host and links the shader and renderer into the 3DS program. See [the citro3d license](citro3d.txt). Set `CROSS` to an absolute tool prefix if arm-none-eabi-gcc is outside PATH. The Makefile reuses dual_runtime's startup code and build directory. Avoid concurrent builds of those two targets. Put a trusted Project_CTR makerom 0.19 executable named `makerom` (Windows uses `makerom.exe`) beside `mte.elf`. Put the matching host executable from [Epicpkmn11/bannertool v1.2.2](https://github.com/Epicpkmn11/bannertool/releases/tag/v1.2.2) there too. Name it `bannertool` on Linux or `bannertool.exe` on Windows. The Windows editor includes all three files in its ctr directory. The same directory is used for builds with a diagnostic mte.elf. See [HOME Menu artwork](../mapwork/README.md#home-menu-banner-and-icons).

```sh
godot --headless --path misc/ctr/fieldkit --import
godot --headless --path misc/ctr/fieldkit --script res://mte/ctr_cli.gd -- new /tmp/cove "Lantern Cove"
godot --headless --path misc/ctr/fieldkit --script res://mte/ctr_cli.gd -- cia /tmp/cove/project.mteproj /tmp/cove.cia
```

### Ultra Sun standalone copy

Start from a standalone project with custom characters and interface art. The optional mappings use the template's species keys and National numbers. Choose a new output folder outside the template. Keep all private images, game data, captures and exports outside the repository.

```sh
godot --headless --path misc/ctr/fieldkit --script res://mte/ctr_cli.gd -- sun-copy \
  "$TEMPLATE/project.mteproj" "$ULTRA_SUN" "$NEW_PROJECT" dew=25
godot --headless --path misc/ctr/fieldkit --script res://mte/ctr_cli.gd -- gameplay-check \
  "$NEW_PROJECT/project.mteproj" "$PRIVATE_OUTPUT"
```

The copy receives new project and installation IDs. It keeps custom species keys, events and map geometry. When converting an Omega Ruby template, the staged copy drops assigned artwork, UI overrides, HOME Menu settings, movement clips, audio and field rules. Use a template without references to extra scenery or terrain brushes. Assign Ultra Sun artwork before running the gameplay check. The source project stays intact. A conflicting canonical move ID stops the copy. The command adds the Ultra Sun move profiles, selected species data and all eleven verified terrain assignments. Use the editor to review level-zero starting moves and abilities. Both Ultra Sun outputs require Gen 7. The compiler emits `MTS7` after any `MT40` tag, selects the advanced battle format and includes a Z-Power word per move. Ruby image settings are ignored during an Ultra Sun gameplay check.

The private terrain importer reads field packs 1 and 298 from `a/0/8/2` and the palm from object pack 46 in `a/0/8/6`. It verifies the compressed members before decoding the materials. The boulder and palm keep their indexed model geometry. Fence, flowers and grass use field textures on simple panels. Ocean lighting and foam share a single texture. The compiler and gameplay check validate the finished brushes before packaging. Tag 4 selects the shared field and battle renderer in both modes. No commercial game executable is imported.

### Ultra Sun runtime

The optional signature section is followed by the `MTG7` marker on new Ultra Sun exports. The ability effect is followed by its Gen 7 ID (0 or 192–233). Species store a call rate, an SOS mode and one-based references for the regular and alternate allies, the Ultra Burst form and the ability form. A zero reference leaves the slot empty. The compiler and ARM runtime must be updated together. No raw structures or battle-only fields are added to save data.

Run `make -C misc/ctr/standalone sun-checks` for the separate ARM11 battle test. Use the same private gameplay procedure below with `build/sun-checks`. Provide a small Ultra Sun project with all 728 moves, all 42 ability presets, a fused holder linked to its Ultra form with signature 923, a separate wild species with a nonzero call rate, Ultranecrozium Z, a typed Memory and an Adrenaline Orb. Use a neutral test opponent vulnerable to Normal moves with no automatic form or immunity effects. The driver checks turn sequencing, switches, fainting, SOS bonuses, scripted allies, ability interactions and the Z-Move presentation state. It temporarily assigns abilities and moves in memory. Check camera framing and touch input separately on both screens. Rebuild the production runtime before packaging Studio.

### Gen 7 Ride Pager checks

The optional `RID7` section comes before `MFA1` and contains seven fixed records in Ride Pager order. Each stores the item or trainer gate, art ID, seat, size, paired-model flag, forward offset and lift as seven 32-bit words. Dimensions and signed offsets use thousandths of a tile. The optional `MEQ7` marker immediately before the player art ID introduces land and water rider IDs. A zero uses the player. Both optional sections require Gen 7. Mobility checks use the Gen 7 profile even when loading an older world without this section. The controller uses the existing land and water permissions. See the [authoring guide](../fieldkit/mte/README.md#ultra-sun-ride-pager).

The two CIA layouts share the same ARM11 controller. The save uses flag bit 15 to distinguish the pager, bits 0–8 for the current ride and two directions and bits 16–21 for the other two directions. Old saves retain progress. An older water save requires an unlocked water ride. The runtime validates the gates against the incoming inventory and trainer records before changing the player state.

Build the separate diagnostic with `make -C misc/ctr/standalone ride-checks`. Copy makerom and bannertool beside `build/ride-checks/mte.elf`. Use that directory for `MTE_CTR_HOME` with the private gameplay check. Use two fresh Azahar profiles. Keep the diagnostic out of the Windows package.

For the fixture, enable all rides, assign all seven mount GLBs, enable fishing and add a fish encounter. Include both Ride Wear GLBs with Tauros Idle and Lapras Idle on their respective rigs. Put a Glide action on Charizard and a matching Charizard Glide action on the land rider. Leave the paired flag off. The compiler uses mount action 4 for Glide and reserves slot 26 on the Gen 7 land rider and player. A single clock maps elapsed time to each clip, using the mount duration at 30 Hz. Use two maps with land and water travel, takeoff and landing enabled, at least one trainer and one item. Start on the first map. Leave the second map unvisited. Keep a clear lane at (14,9) facing east, at (12,11) facing south and at (12,9) facing north. Place the six rows from the authoring guide plus another rough tile at (17,9). Provide an uncovered pickup at (12,8), clear ground at (12,13) and an open shoreline at y=2 facing water at y=1. Keep scripted events out of the test lanes.

The checks exercise gating, touch controls, damage-free obstacle removal, blocked dismounts, item collection, fishing, saved state and visited destinations. The speed values are tuned for MTE's tile grid. Search uses a ten-step indicator. Ride speeds, camera timing and animation alignment have not been matched frame by frame to the cartridge.

### Gen 7 battle checks

Projects with signature crystals or status bonuses add an optional `MTZ1` tag immediately after `MTS7`. Each move stores a bonus code plus one. Zero disables status Z-Power and one enables a status move without an extra boost. Species store the crystal ID and, for a signature, its base serial and one-based result slot. Held items store their crystal ID after their type. Rebuild the compiler and runtime together. Older Gen 7 worlds use the existing damaging move path.

Run `make -C misc/ctr/standalone ultra-checks` for a private diagnostic runtime. Put makerom and bannertool next to its `build/ultra-checks/mte.elf` and point `MTE_CTR_HOME` at that directory for a separate gameplay check. Use the complete Ultra Sun move table, one species with the Pikanium Z signature and a Pikanium Z item. Run each CIA in Azahar. The diagnostic checks the imported profile counts and temporarily assigns moves and crystals to that holder to exercise the battle code. A failure reports the first and last failing source lines.

For a normal test, restore the production tools directory, rebuild both CIA modes and start a trainer battle. Check the touch menu and PP with a type attack, Normalium Z with Splash, and Pikanium Z with Volt Tackle. Check that the second ally cannot reserve a second Z-Move. Keep diagnostic binaries and private data out of the editor.

### Optional 40 FPS target

The compiler writes the optional four-byte `MT40` tag immediately before the UI or world tags, after the 36-byte MTEZ header for either CIA mode. The default omits the tag. Use the matching ARM runtime when enabling this option. Save data and storage modes are unchanged.

Citro3D counts two out of every three VBlanks at 40 FPS. The game samples that counter after input and audio. If it has not advanced, `PLAY_HOLD` keeps both front buffers visible and waits for the next VBlank without drawing or swapping. A late frame draws once with the latest state. The launcher still waits once per loop.

For a private comparison, save each rate in **Game Settings → General** and run the gameplay check below into separate directories. Compare the two CIA modes at full emulation speed. Check walking time, button presses, touch input and audio in the field and battle. Count actual buffer swaps over 600 refreshes in a light scene. Expect about 400 at the cap and up to 600 at the default.

### Imported ground

Each map cell still uses four bytes. The first byte selects the artwork. IDs 1–6 are the original ground types and IDs 7–11 remain details. Additional ground meshes use material tags 6–11 to record their underlying type in the order lawn, path, sand, stone, water and bridge. The loader records that type separately for movement, shoreline checks, battle rules and minimap colors. The compiler includes only painted variants and tracks their resident textures per map. See [Paint a terrain library](../fieldkit/mte/README.md#paint-a-terrain-library).

### Private UI gameplay checks

Gen 6 gameplay tests use actual Omega Ruby Rev 2 field materials and props by default. Gen 7 tests require the verified Ultra Sun set. Use a private project with Ultra Sun models and the built-in text controls. A theme explicitly assigned to the project is checked and preserved. The test never loads UI from a Ruby image for Ultra Sun. This applies to the field, trainer introductions and battle stages. An ordinary project build and a new empty project keep the author’s settings.

Use a private copy of your standalone trainer battle project with your own custom or Omega Ruby artwork. Assign images or models to the hero, trainers and their parties, and starters. Use a new output directory outside the project. Set `MTE_CTR_HOME` to the rebuilt tools above and `MTE_MAP_HOME` to MapWorkshop when reading a game image.

```sh
godot --headless --path misc/ctr/fieldkit --script res://mte/ctr_cli.gd -- gameplay-check \
  "$PROJECT/project.mteproj" "$OUTPUT" "$RUBY_IMAGE"
```

Supply an unmodified, readable 2 GiB Omega Ruby Rev 2 image or set `MTE_OR_RUBY_IMAGE`. The test restores the checkpoint into `$OUTPUT/test` before changing anything. It fills missing UI base slots from the image, preserves prior edits, rejects unmodified editor guides, and saves the terrain to the copied project. For future runs pass the copied project with a fresh output directory and omit the image. The copy must have all eleven verified brushes and the required UI. The compatibility script `res://tests/ui_gameplay_test.gd` runs the same code. Keep the output directory private, including both CIAs.

MapWorkshop reads the AD texture packs and GR field models from AREA_DATA and FIELD_DATA. The importer uses the original lawn, soil, sand, paving, water and bridge textures over the painted ground. It keeps the native tree crown and trunk together, and selects rock, fence, flower and tall grass geometry from the field meshes. These are field assets on the project's own grid and battle stage. The test preserves event positions, collision rules, encounters and battle cameras. Special bike tracks, overlays and lighting still use the standalone renderer.

The test and both compilers check each slot against the imported MTB1 file digest. The native reader accepts terrain tag 4 only on the complete set of eleven slots. It uses the existing RGB565 mesh layout. The memory monitor and both streaming modes keep the full set available when a battle uses scenery absent from the active page.

For a private regression check, run again without a source image using the saved test copy, then swap the lawn and path bindings on a disposable copy. Both builds must reject the swap. Check for green grass, textured rock tops, flowers above their leaves and tree trunks below their crowns. Check the ground and scenery during the trainer introduction, camera orbit and attacks.

Boot each output in a separate Azahar profile. Check Party, its gauges and trainer card, the Pokédex title, Bag, dialog, then a trainer battle. Check command taps, move PP, the HP change after a hit and both displays. Save lossless native 400 × 480 captures of the idle single battle with Fight selected, the 320 × 240 screen centered below and no screen gap. For the original Ruby battle PNGs, run the following comparison.

```sh
godot --headless --path misc/ctr/fieldkit --script res://tests/ui_capture_test.gd -- \
  "$OUTPUT/test/data/ui.mteui" "$OUTPUT/standard.png" "$OUTPUT/large.png"
```

The comparison uses opaque pixels in the original command art and HP labels, allowing for framebuffer color precision. It checks both sides of Fight, including the lower edge where the weather line used to cross. It does not assess animation, dynamic text or the complete game layout. Review those in the emulator.

### Watercolor character checks

Build both CIA modes with the player, NPC and partner GLBs unmarked. **Watercolor and ink** should already be selected under **Assets → Game artwork**. Confirm the result matches explicit watercolor. On a private copy, uncheck one assignment, save, reopen and confirm only that model uses standard lighting. Compare the same mesh, camera and lighting with the option off and on. Check the portrait on the touch screen, smooth painted highlights, dark contour, transitions between body parts and the animated silhouette from both sides. Let the single battle command menu idle for at least 15 seconds to see the reverse angle and close-up. Keep the terrain, interface and other models unchanged for comparison.

The optional art tag 5 retains the face and influence counts. The paint atlas shares regions by material and prioritizes the most used surfaces within 512 × 512 pixels. Each UV word stores a nine-bit texel index and seven bits of an octahedral normal. The ARM renderer rotates the extrusion with the joint pose, draws the original texture without the old face darkening and draws a second pass of the expanded back faces. Width varies with surface direction and camera distance. This approximates ink at handheld resolution. It does not execute Blender materials or import custom line pressure. Build with the matching runtime and editor.

### Compiler inputs

The standard compiler reads the active project's six data tables and referenced art. It constructs an SMDH with the project title, publisher and icon, an application descriptor and a one-file RomFS. The ARM code parses the versioned world in memory. Lengths, strings and mesh buffers are four-byte aligned. Update the magic in both game.cpp and independent_build.gd when changing that layout. The 20 MiB limit covers the resident prefix. MTE6 prefixes each map with ten words for permissions, environment, pins, encounter rate, transition actions and return destination, followed by group, entry and exit text. Map conditions and each species’ evolution paths follow the map table. It stores texture pixels in RGB565 with zero reserved for transparency. Meshes keep their three coordinates, UVs and face lighting. Rebuild earlier standalone checkpoints with a matched compiler and runtime.

### Streaming and memory checks

Both CIA modes use the little-endian MTEZ header. Its 36 bytes contain the magic, eight-byte build ID, 64-bit stream and audio lengths, 32-bit resident length and 32-bit storage mode. Mode 0 appends the stream to world.bin in a single RomFS, up to 1.5 GiB including 1 GiB of IMA audio. Mode 1 uses secondary NCCHs and PCM. The runtime also recognizes earlier unpaged worlds and MTEL.

The resident prefix includes battle tables, map metadata, event kinds and references, evolution rules and indexes. The stream contains audio, partners, field art, map pages and trainer weights and poses, in order. The ARM reader checks the final offset and validates page contents when fetched. The three-page cache keeps the current map and the first two unique outgoing warp targets. The renderer keeps current terrain and actor meshes, reuses shared resources on transitions, and reads at most eight pose samples per window.

**Build → Memory Usage Monitor…** measures the same compiler output without rendering audio or packaging a CIA. The CLI prints the report as JSON on the last line. Page sizes exclude allocator overhead. Texture estimates include power-of-two rounding and exclude the engine's fixed buffers.

```sh
godot --headless --path misc/ctr/fieldkit --script res://mte/ctr_cli.gd -- memory /tmp/cove/project.mteproj
```

For an ARM diagnostic, run `make -C misc/ctr/standalone stream-checks`, put makerom and bannertool next to the resulting `build/stream-checks/mte.elf` and point `MTE_CTR_HOME` there for the test build only. Build either CIA with a project containing at least four linked maps and different scenery and trainers. Install in a separate Azahar profile. The diagnostic visits every map forward and backward, verifies page eviction, texture and weight residency and vertex counts, then displays the peak page bytes for comparison with the monitor.

### Standalone map capacity

Both MTEZ storage modes support 1–4,096 maps. A map can have 256 × 256 cells, 1,024 events and 128 encounters. The 20 MiB resident limit still applies to the directory and game data. Each resident event index uses one word for its kind and reference. Its full 48-byte ARM record lives beside the streamed page until eviction. The atlas groups 64 consecutive maps per page. UI numbers start at 1. Internal map indices start at 0.

An optional MTEO marker after the stream header enables 1,024-wide event references and a separate directory of up to 4,096 placed models. Each map page adds two counts, up to 256 eight-byte palette entries and one four-byte record per placement sorted by row. The footprint extends from the upper-left anchor by 1–64 tiles in each direction. Dimensions store the size minus one. Bits 12–15 and 16–19 retain the original low bits of width and depth. Bits 21–22 and 23–24 extend them to six bits. Bit 20 marks a solid rectangle and bit 25 marks a custom mask. The compiler writes blocked tiles into the existing collision grid and preserves the original ground rules on open tiles. The loader checks bounds, overlap and solid rectangles. Old placements require no conversion.

The camera searches back by the deepest footprint on the current map. Large or masked scenery stays visible when the anchor leaves the view. The depth buffer lets an arch or overhang hide the part of the player behind it. Open collision cells allow movement under the mesh. Keep the actual underside above the trainer’s head. Only the current map holds scenery meshes and textures in graphics memory. Models with identical textures share one sheet. The memory monitor counts each sheet once per map and each used mesh once regardless of placement count.

To check an overhang in Azahar, use a private player with separate Idle and Walk actions and a masked arch on a flat path. Place the anchor outside the initial camera view. Approach the open cells, pass under the span and continue north. Compare native captures of the approach, crossing and exit. The feet should alternate on the approach. As the span crosses the player on screen it should hide the head first, then the body. The head should emerge first on the far side. Check a solid pillar beside the opening. On a map with cycling enabled, mount from the atlas and dismount again. The bike and riding pose should appear and disappear together. Repeat the crossing in both CIA modes.

Run `make -C misc/ctr/standalone scenery-checks` for the full-capacity diagnostic. Supply a private project with 4,096 placed models distributed across 16 or more maps, including a map with 256 distinct models and a map with 1,024 events. Stage makerom and bannertool in `build/scenery-checks` and set `MTE_CTR_HOME` to that directory for the diagnostic only. Use a disposable Azahar profile because the diagnostic writes a save. Verify **Scenery passed** after both traversals for each CIA format. Use the ordinary runtime for releases.

Keep existing map and event order when extending a game. If no map exceeds 256 events, projects through 64 maps still write the 202,396-byte save. Larger projects read the earlier formats and write a 461,468-byte checksummed save with visited bits, pickup and story flags and upper bytes for partner met locations. A project with more than 256 events on any map writes the atlas save plus 192 bytes per map through the last expanded map and a second checksum. Existing saves load with missing high event flags clear. The project and installation IDs must match. Keep a backup for downgrades.

To test the boundary, use a new directory and a separate Azahar profile. The fixture includes a chain of real warp events and landing sites at both ends.

```sh
godot --headless --path misc/ctr/fieldkit --script res://tests/world_capacity_test.gd -- /tmp/linked
make -C misc/ctr/standalone capacity-checks
```

Place makerom and bannertool alongside `build/capacity-checks/mte.elf` and point `MTE_CTR_HOME` at that directory only for diagnostic builds. Build and install the linked world using each CIA option in turn. The diagnostic crosses all 4,095 forward doors, checks page eviction and visited bits, saves at map 4,096, reloads, then uses the atlas and Fly in both directions. Verify the pass message on the upper screen and the last map on the lower screen. Ship the ordinary `build/mte.elf`.

### Large standalone CIA

Use **Build → Build large .cia…** in Studio or run the following command with a new filename on a filesystem that supports large files.

```sh
godot --headless --path misc/ctr/fieldkit --script res://mte/ctr_cli.gd -- large-cia /tmp/cove/project.mteproj /tmp/cove-large.cia
```

Install the complete file in Azahar. This is an unsigned homebrew CIA with the same project and title IDs as the standard build. Use a separate profile when testing. A single file of 4 GiB or more will not fit on FAT32. No retail keys or source images are required.

The first NCCH contains the executable and resident world. Secondary NCCHs contain consecutive 128 MiB slices of 24 kHz mono 16-bit PCM and streamed game data, up to 128 slices (16 GiB). Each RomFS has a single stream.bin with an MTEP identifier, build ID, one-based index and payload length. The runtime checks the identity and length before using each archive. Only offsets inside a slice are narrowed to 32 bits. The editor stages one slice at a time with makerom, joins the contents with bounded memory and writes the CIA size, TMD content hashes and hash tree. The TMD signature is cleared after replacing placeholders. Content hashes check data integrity independently of signatures.

Run the first test for a 128 MiB boundary. The second puts a sprite across 4 GiB and can use up to 9 GiB of temporary disk space. Both tests use generated data, check the monitor against the packed header, verify the audio and split sprite against the inputs and check every content hash. The last command checks either kind of existing CIA.

```sh
python3 misc/ctr/standalone/tests/large_cia.py
python3 misc/ctr/standalone/tests/large_cia.py --over-4-gib
python3 misc/ctr/standalone/tests/large_cia.py --verify /tmp/cove-large.cia
```

### Rendering and battle tests

The upper display uses citro3d and a PICA200 vertex program for perspective, texture mapping and depth testing in the field and in battles. The runtime reuses imported meshes, batches small terrain tiles and generates the default characters and scenery in 3D. The editor thumbnail and lower LCD remain 2D. An assigned image is a flat surface. Use GLB or a converted mesh for volume. Hold L or R to orbit and tap the partner portrait for the next camera angle. L and R together reset north.

MTE6 stores a type count followed by each display name and a row of half-unit multipliers padded to four bytes. The first 18 type IDs keep their original roles. Moves, natures and abilities follow. Species refer to the three ability slots and specify the initial slot and nature. In the save, the two bytes that used to be padding now hold the individual nature and ability slot. Old zero-filled records select the first nature and primary slot. Keep the compiler, MapWorkshop and ARM runtime from the same release.

To build the battle test, run `godot --headless --path misc/ctr/fieldkit --script res://tests/battle_database_test.gd -- /tmp/battle.cia` from the repository root. In Azahar, press L to check the starter's Sound type, Driven nature, Resonance ability, the Attack boost and Defense penalty. Talk to the Scout and use Nudge. The opposing ability blocks the attack despite a 2× chart entry.

### Standalone field actions

See [field controls and project rules](../fieldkit/mte/README.md#field-actions-in-standalone-games) for badges, equipment IDs, scripts, travel surfaces and mount setup. The builder writes optional field metadata after trainer actions and before audio. It uses the existing map and event indices. A warp with range 257 packs its inclusive local tile bounds into its two unused sight words. The two upper path tags in the water byte select an east-west or north-south deck. Player slots 16–18 cover the Acro tricks and 19–25 cover rider variants. NPC slot 4 holds Walk.

Both CIA builders start from the standalone C++20 program linked with the ARM toolchain, libctru and citro3d. After packaging, the builder opens the final ExeFS, allows only the program, icon and banner, expands the compressed program and compares every byte with the page-aligned load segments of the local mte.elf. This checks the packaged program against the installed runtime. Build that runtime from trusted source. Imported graphics and sound remain separate project data.

To run the field regression harness, use `make parity-checks` and point MTE_CTR_HOME at build/parity-checks with makerom and bannertool available there. Use gameplay-check on a disposable private project and install each CIA into its own Azahar profile. It writes a test save and displays the failing source line or the number of checks passed. The production build excludes this harness.

The fixture uses the private Lantern Quay map order with home, garden, courtyard and a fourth deep water map. Keep the original art, terrain, props, events and UI. Bind each default equipment ID and badge with one in stock. The first two species learn the first move and then Surf at level 3. Give the second home encounter row the Old Rod method and the starter species. Enable flight, landing and escape to the garden from home. Enable landing in the garden. Widen the garden return zone to [11,12,14,13]. Bind a custom Surf model to the starter with seat height 0.53. Use these local field objects in the test copy.

~~~json
{
  "start": [
    ["bridge_ew",3,6,4], ["cut",14,4], ["rock_smash",15,4],
    ["strength",17,4], ["waterfall",2,15,11], ["dive",3,12,"deep",1,1]
  ],
  "deep": [["surface",1,1,"start",3,12]]
}
~~~

### Standalone defaults regression

Build `make defaults-checks` here. Use the same private gameplay procedure with `MTE_CTR_HOME` pointing to `build/defaults-checks` and a new save profile for each output. The harness writes and reloads saves, simulates field and battle inputs, and displays its totals and first failing line on the lower screen. Never ship this diagnostic ELF.

Start from the Lantern Quay fixture above. Keep the map and event order. Give the first trainer two partners. Use Nudge, Surf, Dive, Sweet Scent, Rock Smash, Dig, Teleport and Flash in move table order, with Dive in the third learned slot. Supply two 100-step Repels, an unowned `exp_share` and seven badges. Use the home map with escape to the garden, a normal grass table, an ordinary Surf table and a Rock Smash table. Enable darkness and set all three zone chances to 100 with one available item drop. Mark tiles (2,1) to (5,1) on the deep map as seaweed and provide that encounter table. See [the authoring options](../fieldkit/mte/README.md#standalone-field-and-battle-defaults).

The optional MFA3 block follows the MFA1 field records. It carries project overrides, eleven progression conditions, fifteen item slots (−1 for missing items) and sparse per-map settings. Explicit chance and drop-list flags distinguish scripted zeros from omitted keys. The runtime also reads MFA2 records as explicit overrides. Rebuilding the source project lets omitted settings inherit the new defaults. The loader keeps the defaults when no policy block is present. The lower ten bits of an event's range keep the old range and proximity data. Two bits select its layer and bit 12 opts a healer out of checkpoint updates. Existing save sizes stay fixed. The extended field version and Repel counter hold the new state, with zero reserved for legacy values.

The checks also exhaust all three Rock Smash outcomes through the field confirmation, test the puzzle bypass and missing rewards, enumerate 1,500 weighted item tickets and check all four fossils. They exercise manual search on steps 49 and 50, immediate recharge after a win, passive checks, animation expiry, both extremes of the movement delay and contact during a submerged interval.

### Field motion and battle framing

The standalone runtime implements the following behavior in C. The reference was an English Omega Ruby Rev 2 image (CTR-P-ECRA). Module offsets are relative to the unmodified RomFS file. Executable offsets are relative to the start of the decompressed ExeFS .code. Only public packaging and editor checks use sample data. Use the private gameplay procedure above for emulator runs.

| Behavior | Reference | Standalone implementation |
| --- | --- | --- |
| Walking and running | `DllField.cro` movement routines around `0x77a24` and `0x77b20`. Float values at `0x77ca0`, `0x77cac` and `0x77c98` give 18 units per tile, 18/7 per walking tick and 4.5 per running tick. | `field_motion.h` advances the player at 30 Hz. A full D-pad step takes seven ticks on foot or four when running. A short directional tap can turn the player in place. |
| Circle Pad and tracking | Southern Island movement traces in Azahar. After a partial stick movement the player can stop between cells. D-pad input brings the player back to center. The camera closes 15% of the initial tracking gap per tick. | The stick moves in a continuous direction, with a slow band at low pressure. Raw pad calibration and later camera acceleration are fitted to the traces. Collision, tile entry, saves and encounter checks use standalone map cells. |
| Field projection | Area archive `a/0/1/4`, members 8 and 17, camera records in the fourth area section. A Route 110 trace confirmed a 30° vertical field of view and 40.74° downward pitch. | Four selectable endpoints, a view-plane offset and 15- or 30-tick transitions. Standard uses distance 254.45 and offset 15.85, both divided by 18. The editor retains manual orbit and preset selection. |
| Command framing | `DllBattle.cro` around `0x3ce60` and `0x5cbc4` selects the largest active class on each side. The branches at `0x3cf44`, `0x3d1e4` and `0x3d75c` select singles, doubles and hordes. | `battle_camera.h` selects eye and aim positions for nine singles and nine doubles combinations at 30°. One standalone stage unit equals 100 battle units. Hordes use two views based on opponent size. Their positions and model caps fit the five target labels. |
| Battle entrances and idle shots | Wild and trainer view matrices in Azahar. The wild reveal uses a 39.89° lens, the banked send-out uses 35.23° and the first idle sweep uses 24.70°. | The renderer adapts the sampled angles to the model and message duration. Idle singles cycle from the command view through an orbit and a close-up. Input restores command framing. Custom trainer clips, throws and registration keep their own staging. |

For imported creature meshes the standalone camera can pull back along the view direction. The singles command shot, wild reveal and idle shots use the mesh height and horizontal radius to keep the silhouette inside the screen. This adjustment preserves the sampled angles and lens. The camera retains the size of a defeated combatant through the impact and faint animation. The fit is a standalone adaptation. Check for overlap with the HP panels separately.

To compare an independent trace, count one simulation tick per two 60 Hz video callbacks. For a view matrix with rotation R and translation t, recover the eye as −Rᵀt. In the Brawly single battle the small/medium command camera was at (155, 79, 386), aimed at (−47, 42, 0). In the Mossdeep double battle the large/medium camera was at (276, 420, 729), aimed at (−70, 55, 0). The field and multi ARM diagnostics below check the corresponding angles. Passing the local image to the multi test also checks selected module literals before building the diagnostic. The regular build needs no reference image.

### Steering, bikes and Surf

The following results come from isolated ARM routines on level ground. The standalone runtime implements the measured rules in C at 30 Hz with 18 field units per tile. For example, turning right from forward on the Mach Bike changes the visible direction by 27° and the velocity direction by 72° in the first tick. The resulting velocity is (8.559508, 2.781155) in the horizontal plane.

| Action | Rev 2 offsets | Measured rule |
| --- | --- | --- |
| Circle Pad | .code 0x3e31a4, 0x3e2a94, 0x3ddcd8 | Sneaking ranges from 18/112 to 18/14 units per tick. Walking ranges from 1 to 18/7. Facing follows 30% of a turn, course follows 80%. On land a turn over 120° snaps to the target. |
| Mach and Acro | DllField.cro 0x46a7c and 0x4673c, .code 0x3e0cdc and 0x3e0b60 | The bikes travel at 9 and 6.6 units per tick. Lean is capped at 10°. Mach release at 0x3e21f0 keeps 75% of the previous speed until the cutoff near 0.7875. |
| Acro tricks | DllField.cro 0x4ac74, 0x4b00c, 0x49648, 0x49244 | An eight-tick in-place or forward hop, a 14-tick side step with ten ticks of travel, and a 14-tick turn. Cubic fits to the distance and angle samples keep the error below 0.001 field units and 0.001 degrees. |
| Surf | .code 0x3e0e94, 0x3df65c, 0x3e0460 | Acceleration adds up to 1.5 units per tick. Releasing removes 1 per tick. States 4, 7, 8 and 10 cap speed at 5, states 11/12/14 at 3.5, state 13 at 5.4 and state 9 at 9. |
| Surf species | DllField.cro 0x2d2b0, command table 0x141fe4, handlers 0xa2810, 0xa612c, 0xa6b0c and 0x750fc | Default, Kyogre, Sharpedo and Wailmer select commands 4, 13, 14 and 15. Their motion states are 7, 8, 9 and 10. Only Sharpedo reaches 9. |
| Rail steering | .code 0x303560, 0x303574, 0x3e0b80, 0x3e0cfc and DllField.cro 0x64c28, 0x64cc4 | Attribute 0x6d constrains X and 0x6e constrains Z. Both bike routines align facing and course immediately. Acro side steps check the landing axis at 0x49594 and 0x495d0. |
| Muddy slopes | .code 0x303860 and 0x2f15e4, DllField.cro 0x2219c, 0x481cc, 0x4a1e8, 0x4a514 and 0x4aa54 | Attributes 0x69–0x6c produce direction IDs 3, 2, 0 and 1. Mode 1 and action 2 bypass the slip when the heading differs from downhill by more than two octants. Slip step durations are four ticks on foot and two while cycling, in either facing. |
| Slow Surf | .code 0x3e2b24 | Target speed ranges from 18/112 to 1.9 with processed pressure. A difference over 0.4 closes by 20% each tick. |

For a local reference check with Python and Unicorn 2 installed, run the following from the repository root. The script verifies the input digests before running the routines and never writes the inputs. The application, CI and Windows tools do not use this script.

~~~sh
python3 misc/ctr/standalone/tests/travel_reference.py /path/to/decompressed.code /path/to/DllField.cro
~~~

The probe supplies a species number in place of the party getter, resolves the four CRO handlers and measures the resulting motion caps. For slopes it supplies the facing ID and executes the angle comparison and branch. It also checks the bike response to both rail tags. The original collision system, model setup and complete event scripts are outside the probe.

Standalone stores these six tags in the existing cell detail byte, separate from art IDs 7–11. The painter uses uphill arrows. From eastward slip to southward slip, the tags in ascending order correspond to left, right, down and up arrows. The two rail tags follow in north–south and east–west order. The painter rejects blocked landings and conflicting placements. Ground art remains independent.

The Acro-only entry rule, centering, one-cell hop targets, climb input, 9-unit speed check and art are standalone adaptations. Slopes use a flat underlying map with a marked surface. The slip sequence follows the direction until clear ground, preserving a backwards slide when facing uphill. The original event also distinguishes forward and backward travel in DllFieldEventSlopeSlip.cro at 0x674. The controls, pad thresholds, hop height and 12-tick shoreline crossing remain approximations. Each new tile triggers one arrival. In-place hops, turns and blocked attempts leave the step count unchanged.

MTEC and MTEB are optional prefixes before the world version, in that order. The compiler omits each prefix when all species use its default. For each active prefix a word follows the species name in the same order. MTEC encodes Standard, Slow, Swift or Fast as 0 through 3. MTEB encodes Small, Medium or Large as 0 through 2. Old worlds use Standard and Small. The player animation slots 5 through 8 are Mach Bike, Acro Bike, Surf and Acro hop. Existing slots and NPCs retain their indices.

The saved cell and rider select the occupied surface. The high half of the version word stores the registered item mask. A checksummed puzzle tail records removed obstacles, pushed boulders and Strength for the current area. Older saves remain readable. Field save version 1 covers walking and Surf. Versions 2 and 3 record Mach and Acro bikes in the same checksummed layout. Version 4 plus the zero-based species index identifies a non-lead Surf user or a rider under a bridge. Loading validates party membership and the terrain, resets fractional offsets and speed, and honors current map permissions. A rail requires a valid Acro Bike save.

The runtime does not execute retail map scripts, replicate every horde camera condition or reproduce every battle animation. Encounter, battle and capture calculations are independent implementations.

### Wild encounter pacing

The standalone runtime measures distance in completed eligible tile entries. New maps start with step-based encounters. Each habitat has a selectable curve in [Map Properties](../fieldkit/mte/README.md#tune-wild-encounters-in-standalone). Old maps keep their fixed percentage and three protected steps. Neither the counter nor the current habitat is part of a save.

| Omega Ruby USA Rev 2 reference | Measured behavior |
| --- | --- |
| DllField.cro 0x7dfe8, 0xf308c | Attributes and zone header indices select the gain, period, cap and protected step count. Five distinct curves cover the observed land and Surf entries. |
| .code 0x302770, 0x302834, 0x30298c and 0x3e4778 | A fresh surface starts at 1. Progress on step n is n minus 1. After battle, suppress steps through the grace count, then use n minus that count. Add one gain per full period and clamp to the cap. |
| DllField.cro 0x9a86c and 0x7dcb4–0x7ddc8 | Lead abilities 35, 71 and 99 double the base. Abilities 1, 73 and 95 halve it. Held item 224 or 320 takes two thirds of the unmodified base. The command multiplier then truncates to an integer. Bike commands 1 and 2 use 80%, Surf commands 4, 13, 14 and 15 use 30% or 20% according to the movement query at 0x7c030. |
| DllField.cro 0x8b4a0–0x8b4f4 and archive a/0/1/3 | All 74 horde-enabled zone records have a horde rate of 10. A separate flag can add 10. The branch selects the horde pool on rolls strictly below the threshold. |
| DllField.cro 0x7dba4, 0x9aa88 and 0xf37f0 | Land weights are nine 10s, then 5, 4, 1. Water uses 50, 30, 15, 4, 1. Each rod and the horde table use 60, 35, 5. |

From the repository root, run the measurement with Python and Unicorn 2. The zone archive is optional. All inputs are local, read-only and digest checked. The probe executes the ARM branches with controlled tile, movement, lead, held item and random inputs.

~~~sh
python3 misc/ctr/standalone/tests/encounter_reference.py /path/to/decompressed.code /path/to/DllField.cro /path/to/a/0/1/3
~~~

Standalone maps use their painted habitat boundaries and map transitions in place of retail tile flags. The curve labels and default assignments are editor choices. Light Surf input selects the reduced command multiplier. Map authors control the horde rate directly, including any desired bonus. The runtime uses its existing generator and does not model every retail story, weather or external power modifier. DexNav, door and trainer triggers keep priority. Fishing bypasses the step counter.

The map word at the fixed-rate position keeps 0 through 100 for older maps. With bit 7 set, bits 0–6 encode the horde share and bits 8–10, 11–13 and 14–16 select grass, cave and Surf curves respectively. Reject invalid rates, unknown curve indices and reserved high bits. The current runtime reads both encodings. Use the updated runtime to build projects with the new settings.

Pass `--pacing` after both output paths to the production field test for Fernbank Trail. Go left into grass, north to Echo Cavern, or south to Surf. Dewling’s Ripple doubles encounter rates. Mosskit’s Canopy halves them. The Trail charm uses the held-item rule. To exercise the horde boundary, set the trail’s horde chance to 100 in a copy and compare with zero.

### Wild generation and DexNav

The standalone editor appends the wild event and six actions to the existing ability format. See [lead ability presets](../fieldkit/mte/README.md#choose-which-wild-pokémon-appear). No rule is inferred from a display name. The runtime resolves the lead once, chooses the habitat pool and row, rolls each member’s level and compares the strongest against the suppression thresholds. Only an accepted group enters battle. DexNav generates the pending member once. The catch path transfers the surviving member’s gender, item and nature into the existing save records.

Run the reference checks with Unicorn and your locally extracted USA Rev 2 files. Both inputs are hash checked. The probe executes the indicated ARM regions, supplying synthetic rows, type lookups and RNG results at call boundaries.

~~~sh
python3 misc/ctr/standalone/tests/generation_reference.py /path/to/decompressed.code /path/to/DllField.cro
~~~

| File-relative offsets | Observations used in standalone |
| --- | --- |
| DllField.cro 0x9a86c, 0x9aae4, 0x9ab98 | Lead ability flags, both type slots and one matching ticket per group member |
| DllField.cro 0x9ad4c, 0x9adb4, 0x9ae10, 0x9af4c, 0x9afb0, 0x9b000 | Level caps, horde hidden slot, gender preference and rejection thresholds |
| DllField.cro 0xe5b88, 0xe5bc0, 0xe5c70 | Nature override, item fallback, guaranteed and cumulative held-item branches |
| Decompressed .code 0x302590 and 0x302600 | Counter rollover, fifth encounter and 4% bonus for ordinary searches |
| DllField.cro 0x7d864, 0xe5680, 0xe5734, 0xe577c | Target levels, chain increments, hidden ability, independent perfect IV rolls from three to one, egg move and item overrides |
| DllField.cro 0xe5874 | Fractional shiny threshold per 10,000, four extra draws for a bonus and five or ten extra on encounters 50 or 100 |

#### DexNav clocks and Rock Smash

Run this optional comparison with Python, Unicorn 2, a host C++20 compiler and your unmodified local files. It checks input hashes, executes isolated ARM decisions, reads the shared event branches and measures effect tracks. The only code compiled by the host comparison is the standalone timing header and its small test driver.

~~~sh
python3 misc/ctr/standalone/tests/dexnav_reference.py /path/to/decompressed.code \
    "$ROMFS/DllField.cro" "$ROMFS/DllFieldEventContactEncount.cro" \
    "$ROMFS/a/0/1/3" "$ROMFS/a/0/2/9" "$ROMFS/a/2/6/7" "$ROMFS/a/2/6/8"
~~~

| File-relative measurement | Decision |
| --- | --- |
| .code 0x13470, 0x30230c, 0x3e4758 and 0x30251c | Walk 50 steps to recharge. Each 20 steps without a signal, a draw below 50 out of 100 passes the passive gate. A matching request spends the charge before placement. |
| DllFieldEventContactEncount.cro 0x504 and 0x5d4, .code 0x30253c | Encounter results 1 and 5 advance the chain and restore the charge. |
| DllField.cro 0x7bc40, 0x7c4d0, 0x7b648 and 0xf1028 | Stationary signals use 7, 6, 5, 4 or 3 cycles at chain lengths 0, 1, 2, 3 or 4 and above. The last animation request of the last cycle ends tracking. |
| DllField.cro 0x7b204 and 0x7b580, .code 0x3025c8 | Moving signals use 6, 5, 4, 3 or 2 cycles. Dwell lasts 91, 81, 71, 61 or 21 field updates. Entry and departure animations take additional time. The hidden interval lasts 31 through 60 updates. Both comparisons are strict. |
| a/2/6/7 and a/2/6/8 | The first match for each national number defines the timing. The C++ profiles group species by total cycle lengths, entry and final animation lengths, stops per route and ripple frequency. The comparison checks numbers 0 through 9999. |
| DllField.cro 0x5bb88 and 0x4cc40, a/0/2/9 member 46 | A single three-way choice leads to a battle, an item or neither. Regular rewards split at 60 and 90 out of 100. Version 27 selects the four Omega Ruby fossils. |
| a/0/1/3, encounter record byte 4 | Nine zones select regular rewards and nine select fossils. All others use no rewards when explicitly mapped. |

The game advances tracking on the existing 30 Hz field clock. The editor maps project Pokédex numbers to the measured timings. On custom terrain, movement uses the game's reachable cells and the closest matching effect timings for grass, soil, sand and water. The comparison covers the counters and effect lengths. Exact frame synchronization with the original renderer, matching movement coordinates and scripted story encounters are outside this check. See [Rock Smash rewards](../fieldkit/mte/README.md#rock-smash-rewards) for the item IDs and zone options.

Standalone keeps its own random generator, editable species defaults, map habitats, double formations and search controls. A DexNav target available only as a horde primary can still be searched in standalone. The project does not simulate every external field modifier, special search state or personality-generation step. The probes compare specific decisions and distributions. They do not reproduce an entire cartridge RNG stream.

Pass `--generation` after the two output paths to the production field test. In Willow Trail, step left and catch a Mosskit with an Ace orb. The demo’s custom Ripple always prefers Grass, raises levels and copies the lead’s nature. The two item slots both contain Trail fruit. Check for a level 9 Jolly Mosskit holding that fruit in the party before and after saving and loading. Existing projects keep their assigned ability rules.

### Fishing

The standalone build uses a separate weighted table per rod. Legacy `fish` rows select the Old Rod. The other keys are `good_rod` and `super_rod`. Bits 16–17 of the encounter word select the rod (0, 1 or 2) when the low two bits are 3. Bits 2–3 still encode formation and bits 4–15 encode the optional guest. Fishing remains a single habitat for battle and capture effects.

| Omega Ruby USA Rev 2 reference | Observation |
| --- | --- |
| DllFieldEventFishing.cro 0x1400, 0x15d4, 0x17e0 and 0x1688 | Wait for 30, 45, 60, 75, 90, 105 or 120 field ticks. A bite permits 10, 25, 40, 55 or 60 ticks to react. |
| DllFieldEventFishing.cro 0x17fc and DllField.cro 0x97e60–0x97eb4 | Rods use columns 5–7. All 68 fishing zones in a/0/1/3 store 50 for each rod. Subtract one, add bonuses and accept rolls strictly below the rate out of 100. |
| .code 0xe7ca8 and DllFieldEventFishing.cro 0xb0c–0xc54 | Add 20 points from 04:00 through 10:59 and 18:00 through 19:59. Each qualifying neighbor of the float adds 20, excluding the direction back to the angler. |
| DllField.cro 0x9a858 and 0x7dcb4 | Abilities 21 and 60 double the result for fishing. Cap at 100. Assign the Suction Cups / Sticky Hold preset to reproduce this in standalone. |
| DllField.cro 0x7df40, 0xe5b30 and DllFieldEventFishing.cro 0xe58, 0x1190 | Each prior hook adds two personality checks, capped at 20 links. Count the current hook after generating the encounter. A failed cast breaks the chain. |

Run the local measurement with Unicorn 2 and the same revision as the travel check. The fourth input is optional. The probe verifies file digests, supplies controlled rolls, hours, ability and terrain inputs, then executes the relevant ARM branches.

~~~sh
python3 misc/ctr/standalone/tests/fishing_reference.py /path/to/decompressed.code /path/to/DllField.cro /path/to/DllFieldEventFishing.cro /path/to/a/0/1/3
~~~

Standalone maps offer owned rods with matching encounter rows when the selected mount permits fishing. The float uses two open water tiles ahead or one in shallow water. Blocked or dry cardinal neighbors stand in for the original terrain queries. The 12-tick cast, lower-screen prompts, 3D prop placement and player action slots 9–11 are local choices. The timers use a 30 Hz field clock starting the response window at the visible cue. Extra shiny checks use the existing 1-in-4096 generator on the primary encounter. Changing rods and fleeing preserve the chain. Leaving the tile, starting a trainer battle, canceling, missing or reloading resets it. The chain is temporary.

For a playable fishing test pass `--fishing` after the two output paths to `field_battle_test.gd` with the production runtime. At Reedwater Pier, press A then X and pick a rod. The lead ability and the rock at the starting spot guarantee a bite. Hook a Good Rod encounter, catch it or run, then try a Super Rod from the same position. Check the chain counter, early and late inputs and fishing while surfing.

### Standalone field and battle checks

MTE9 adds move effects, item parameters, per-species training, wild items, regional numbers, Pokédex text and one habitat ID per encounter row. A presence word after evolution data indicates whether a motion block follows. The compiler still emits MTE6, MTE7 or MTE8 for projects that only need those features. Keep the wire indices in `field_rules.gd` and `field_data.h` synchronized.

The first six partners travel together. A checksummed save extension stores each partner’s IVs, EVs and four learned moves, where and how it was caught, the seen species, Repel steps and Exp. Share. Older party saves recover the level-based moves and use 15 IVs and zero EVs. The original single-partner format reconstructs the collection and starts with full PP. Keep a copy before updating. Older runtimes cannot load a newly written save. Keep move, item, species, event and map indices stable.

From the repository root, build the normal runtime first and place makerom and bannertool alongside it. Then run the following commands. The optional final argument to the editor test is your own Rev 2 image for a read-only profile check.

```sh
export MTE_CTR_HOME="$PWD/misc/ctr/standalone/build"
godot --headless --path misc/ctr/fieldkit --script res://tests/field_battle_test.gd -- /tmp/trail.mtepack /tmp/trail.cia
make -C misc/ctr/standalone field-checks
cp "$MTE_CTR_HOME/makerom" "$MTE_CTR_HOME/bannertool" "$MTE_CTR_HOME/field-checks/"
MTE_CTR_HOME="$MTE_CTR_HOME/field-checks" godot --headless --path misc/ctr/fieldkit --script res://tests/field_battle_test.gd -- /tmp/checks.mtepack /tmp/checks.cia
```

Use a fresh Azahar profile with both displays visible. The diagnostic image runs the ARM checks at boot and writes a test save to its emulated SD card. The production target excludes the checks. In the playable image step left, choose Bag and throw a Flash orb on turn one. Check the registration, level gain and move choice. Save and load. Face the water below the start and choose Surf or Fish, or face right to challenge the Scout. For a movement test without random encounters, pass `--travel` as the third user argument to the playable field test instead of an image. For the dedicated rail and slope course, pass `--terrain` to the playable build. Walk north for a slip, ride north on Mach for a climb or go west on Acro to reach the parallel rails. Fish for a Mosskit to try a faster Surf user. Use the usual encounter rate for the ARM diagnostic. The habitat and item controls are covered in the [Studio guide](../fieldkit/mte/README.md#standalone-encounters-and-battles).

The formulas are independent implementations. See the [Generation VI and VII capture reference](https://www.dragonflycave.com/mechanics/gen-vi-vii-capturing/) for shake and critical rolls. This runtime uses floating-point capture modifiers and a subset of the original game’s bonuses. It does not reproduce every rounding boundary or the original RNG.

### Standalone trainer decisions

The trainer form exposes seven profiles. The runtime adds bit 7 for doubles. The optional MTEA trainer word uses bit 0 for format, bits 1–9 for the profile and bit 16 to signal four following one-based item IDs. Zero means an empty slot. Original words 0 and 1 have no item list. A specific profile or nonempty bag selects MTEA even in a singles project. Classic singles use the shared scoring rules and retain their previous replacement sequence. Wild encounters keep their own selection logic.

The following read-only check needs Unicorn 2 and four unmodified local Omega Ruby USA Rev 2 files. Run it from the repository root. The script verifies the inputs by SHA-256. None of those files are required to build a game.

```sh
python3 misc/ctr/standalone/tests/trainer_reference.py "$CODE" "$ROMFS/DllBattle.cro" "$ROMFS/a/0/0/7" "$ROMFS/a/0/3/6"
```

| Evidence in this revision | Standalone behavior |
| --- | --- |
| Trainer archive, 949 records after the placeholder. Four 16-bit bag slots at offset 8 and a 32-bit rule mask at 16. | Author a profile and up to four HP or status remedies. The probe counts the 12 observed masks including doubles. |
| DllBattle offsets 0xa8d90, 0xa89b8 and 0xa911c. The native selector initializes 40 cells, dispatches by bit, excludes ally scores below 100 and draws among the highest eligible pairs. | `trainer_score.h` scores legal move and target pairs from 100. Predictions use the standalone damage functions without spending PP or activating battle events. |
| ExeFS offsets 0x405bb4, 0x406190 and 0x403308. The probe loads the local scripts and answers native queries with controlled HP, target, matchup, damage and random inputs. | Selected penalties and random thresholds for immunity, recovery, status, stage caps, knockout, priority, opening turns, ally support and lenient play. The probe also checks a separate script outside the selectable profiles. |
| DllBattle offsets 0x6ea8, 0x6f44, 0x7154 and 0xdb267. | Medicine comes before switches. The party gates are 6, 4, 2 and 1. A quarter of maximum HP is rounded down. Each slot can be committed to one active member. |
| DllBattle offsets 0x5df4, 0xa5fc, 0xa6d0, 0xcbe0 and 0xe130. | Reserve availability, final Perish Song turn, ineffective attacks, Encore and resistance to the previous hit. A reserve is generated once, retains its HP, status, PP and held item, and cannot occupy both lanes. |

The probe checks specific branches and script outputs. The game runs independent C rules and its own random generator. The remaining move and ability exceptions, special trainer scripts, exact damage prediction and non-medicine trainer items are outside this pass. The arena diagnostic covers selection, reservation and execution with the imported move records. Its two-case sweep of each move exercises execution and does not certify every scoring branch.

For a playable check, use the production runtime and makerom. Press A, face right, and speak to Scout. Choose Soft tap. The two opening attacks cannot hit your partner. Scout can switch before Soft tap lands. Choose Ripple to see Scout spend a Tonic. The switch and damage rolls can vary between runs.

```sh
godot --headless --path misc/ctr/fieldkit --script res://tests/field_battle_test.gd -- /tmp/scout.mtepack /tmp/scout.cia --trainer-ai
```

For a private art comparison, append paths to two self-contained GLBs, optionally followed by physical and special impact PNGs. The first model replaces the lead and the second replaces both opposing bodies. The test keeps the same names, type matchups and AI. Use separate outputs and keep the resulting checkpoint and game local. Inspect the entrance, impact, HP display and medicine message on both screens in Azahar. Both runs take fresh random draws.

Artwork tags 0 and 1 retain the original RGB565 format. Tags 2 and 3 are image-only RGBA4 impact textures for physical and special hits. Their sprites use the rendered mesh height and average vertex position with the current combatant rotation and translation. Each target gets a separate effect. The banked trainer entrance allows clearance for the imported mesh. This framing adjustment, particle timing, tint and motion are renderer choices. Importing a texture does not reproduce a retail effect sequence.

### Groups, DexNav and move profiles

MTEA extends the MTE9 layout for standalone projects with group battles, Mega forms, extra move properties, egg moves or specialized equipment. Each encounter word uses bits 0–1 for habitat, 2–3 for formation and 4–15 for a one-based last-slot species ID. The upper word extends the fishing tag to other rods, seaweed, breakable rocks and deep sand. Zero repeats the primary species. Keep the move field order in `move_profiles.gd` synchronized with `game.cpp`. Unmodified basic projects retain their earlier battle layouts. The save reader accepts the earlier checksums and initializes missing search counters to zero.

The production game uses `arena.h` for active positions and reserves, `turns.h` for planning and action order, and `move_effects.h` for effects and end-of-turn processing. Live field positions are separate from party order. A temporary form or copied moveset must never overwrite the underlying party record. See the [setup and controls](../fieldkit/mte/README.md#double-battles-hordes-and-search).

From the repository root, use the normal runtime and makerom for the playable sample. Build the diagnostic in a separate directory. Set `LOCAL_IMAGE` to your own unencrypted English Rev 2 image only for the private catalog test.

```sh
export MTE_CTR_HOME="$PWD/misc/ctr/standalone/build"
godot --headless --path misc/ctr/fieldkit --script res://tests/multi_battle_test.gd -- /tmp/reef.mtepack /tmp/reef.cia
make -C misc/ctr/standalone multi-checks
cp "$MTE_CTR_HOME/makerom" "$MTE_CTR_HOME/bannertool" "$MTE_CTR_HOME/multi-checks/"
MTE_CTR_HOME="$MTE_CTR_HOME/multi-checks" godot --headless --path misc/ctr/fieldkit --script res://tests/multi_battle_test.gd -- /tmp/private.mtepack /tmp/private.cia "$LOCAL_IMAGE"
```

Use a fresh Azahar profile and both displays for each test. In the playable sample, walk one tile left. Toggle Mega Evolution and use Echo wave to isolate the guest. Throw a Prism. Walk back to the right and talk to the Scout with your new teammate. Start a separate save to try Select and track a hidden encounter.

The private diagnostic writes a test save at boot. It runs targeted checks of scanner state, capture, trainer replacements, Mega eligibility and specific effect outcomes. It also exercises every imported move in a double and a horde, checking PP where applicable, selected damage and stage results, legal HP and stat bounds, and cleanup of transient state. A pass establishes execution coverage for 621 move records across 361 effect IDs. Cartridge-equivalent behavior in every matchup would require separate comparison tests. Keep the private checkpoint, game and source image out of releases.

### Standalone ability checks

Without MTEA or MTE9 features, a project with trainer or partner animations uses MTE8. Without them, advanced rules and contact moves use MTE7. Older projects keep the MTE6 layout. All three formats use the same save layout. MTE7 adds one contact word to each move and a rule count to each ability. Each rule uses an eight-byte header followed by four bytes per test and effect. The compiler and loader validate counts, enum values, event restrictions and arguments. See the [visual editor and rule language](../fieldkit/mte/README.md#advanced-abilities-in-standalone-projects).

From the repository root, build the normal ARM application and place makerom beside it as described above. Use fresh output paths for both tests. The diagnostic target writes a separate runtime under `build/checks`.

```sh
export MTE_CTR_HOME="$PWD/misc/ctr/standalone/build"
godot --headless --path misc/ctr/fieldkit --script res://tests/ability_rules_test.gd -- /tmp/Ability-Lab.cia /tmp/Ability-Lab.mtepack
make -C misc/ctr/standalone ability-checks
cp "$MTE_CTR_HOME/makerom" "$MTE_CTR_HOME/bannertool" "$MTE_CTR_HOME/checks/"
MTE_CTR_HOME="$MTE_CTR_HOME/checks" godot --headless --path misc/ctr/fieldkit --script res://tests/ability_rules_test.gd -- /tmp/Ability-Checks.cia
```

In Azahar use both displays. The diagnostic image reports the result of the ARM checks at startup. In the playable Ability Lab, start a new game and face the Scout below the player. Press A to battle. Storm Guard starts rain and Wild Signal sets Grassy terrain in response. Nudge triggers Storm Guard’s two contact effects, raising the holder’s Attack and paralyzing the attacker. Restart and try Ripple to see the same battle without contact. The fixture uses a guaranteed activation for testing. The Static Charge preset uses 30%.

### Evolution checks

The compiler writes typed conditions and validates map, move, item, species and event references. The 3DS reader checks them again before play. Gender, friendship, held items, move counts, wins and defeated opponents travel with each partner. Quest objectives use existing trainer and pickup state. Talking to an NPC or reading a sign records a story flag. Previous save formats are migrated on load. Back up a save before updating.

The [editor guide](../fieldkit/mte/README.md#custom-evolutions) documents conditions and controls. For ROM-free gameplay checks, set MTE_CTR_HOME to the new build and run the following with an empty output folder.

```sh
godot --headless --path misc/ctr/fieldkit --script res://tests/evolution_test.gd -- /path/to/output
```

The fixtures share a test identity. Use a fresh Azahar profile for each and display both screens. For the battle cases start a new game, press A beside the Scout and use Nudge. The All case checks eight conditions together. The blocked case must keep Dewling at level 6. For the Cord case open the Bag and use the Linking Cord, then save and restart to verify the evolved partner. For the flag case walk one tile right and interact with the sign.

The project ID and title ID persist through checkpoints. The runtime checks both before restoring progress. A game update should preserve record order, event order and map coordinates because the save uses numeric indexes. For story changes that would invalidate progress, give the test build a separate identity. Back up the emulator profile before testing changes.

Run `bash misc/ctr/mapwork/check_editor.sh` for authoring tests. Install the test CIA in Azahar to check gameplay on both displays. No original game file, system keys, desktop game export or save from another game is needed. Refer to the [editor guide](../fieldkit/mte/README.md#build-a-standalone-game) for controls, supported project data and limits.

## Comparing behavior on two screens

Use observed inputs and screen output for comparisons. Keep the standalone build independent of game files, executable code, game assets and reference saves. A matching sequence verifies only that behavior.

- In an earlier dual-screen trainer battle recording the command screen led to a three-move picker. Four readings of its three PP counters at frames 39,960, 40,320, 40,680 and 41,040 were (35, 40, 25), (34, 40, 25), (33, 40, 25) and (32, 40, 25).
- To repeat the check, make a separate project with three moves at level 1, in that order of PP. Give the first move power 8 and accuracy 100. Place a trainer beside the player with a low-power partner that can take three hits. In Azahar open Fight, read the counters, choose the first move, wait for both actions and reopen Fight. Repeat for three turns. Only the selected counter should decrease. In a separate test, set its PP to 1 and verify that trying to reuse it while other moves remain costs no turn.
- Set up a test strip of tall grass with a single encounter entry. Test a Normal physical attack against a Ghost / Grass target. The hit should cost PP and leave HP unchanged. Use a higher-priority damaging move that inflicts sleep with 100% chance. Check the condition label, capture a weakened opponent, open the party and switch leads. Save, restart and reload to check the captured partner's condition, level and remaining HP.
- Try a separate project with a sloped GLB floor and distinct objects. Orbit and change height to inspect the visible faces, the player's contact with the floor and foreground occlusion. A 2D paint swatch is insufficient to verify the installable game.

## Sound and dual-screen output

Both framebuffers are required. The runtime streams assigned music and mixes cries and effects from the project image at 24 kHz. A project with no audio needs no DSP firmware. For audio setup and assignments see [the sound guide](../fieldkit/mte/README.md#add-a-cry-or-music).

The MUA2 audio extension assigns one-based clip IDs by bank. Music uses 1–2,048, cries use 2,049–6,144, effects use 6,145–10,240 and fanfares use 10,241–11,264. Zero denotes an empty reference. The compiler stores each assigned clip's playback parameters and either a new stream or an earlier clip with the same rendered samples. MTEZ stores the byte count for both audio formats. Legacy standard builds use an MUA2 footer and legacy large builds use MTEL.

Each IMA ADPCM block has a signed little-endian initial sample, a step index, a zero byte and up to 508 bytes of low-nibble-first codes. Full blocks hold 1,017 samples. The final block omits padding. Each of four voices caches two decoded blocks for arbitrary loop points. The mixer feeds four 1,024-sample buffers to NDSP. Use the matching compiler and runtime together.

To exercise every slot with distinct synthetic files, run the following with a new output directory and the runtime set up as above.

```sh
godot --headless --path misc/ctr/fieldkit --script res://tests/sound_banks_test.gd -- /path/to/output
```

Run banks.cia in Azahar with both screens and your DSP firmware. Start a game. The 440 Hz intro should play once, followed by the 660 Hz loop. Press A at the bell, dismiss the message, face right and immediately challenge the Scout. The 1,200 Hz effect, 1,600 Hz fanfare and 2,000 Hz cry should overlap the music. Each sound uses the last slot of its bank.

## Trainer actions

Use [Characters → Trainer animations](../fieldkit/mte/README.md#edit-trainer-animations) with a rigged GLB. MTE8 adds one block between evolution paths and audio. Each animated art ID has a bone count, a clip count, four joint indices and four normalized byte weights per corner. Each clip records its slot, sample count and a 3×4 floating-point skin matrix per joint and sample. The compiler converts parent-local P3A samples using the skin’s inverse binds and the same normalization as the renderer. The ARM loader checks bounds, joint references, slot IDs, weight sums and finite transforms.

Standalone player slots 12–14 hold the Surf versions of cast, wait and bite. Slot 15 holds Sneak. For player slots 9–14 only, bit 8 of the slot word indicates an optional rod grip track. The matrices are followed by one normalized XYZ float triple per sample. Unflagged clips keep the original layout. Bike attachment offsets are baked into the skin matrices and require no separate track. Rebuild from the project with the matching compiler and ARM runtime.

### Standalone partner motion

Assign embedded clips from [Game artwork](../fieldkit/mte/README.md#test-battle-artwork). The compiler writes the same skin block for trainer P3A and partner GLB actions. Only an enabled `species:` binding sets the `animated` flag in the project. Art IDs are role-specific. A partner requires slot 1, accepts the listed battle slots and cannot contain a rod track. Older projects leave this flag unset. Rebuild with the matching runtime.

To repeat the reference measurements, install Unicorn 2 and point the following command at your own decompressed USA Rev 2 ExeFS code, battle module and model GARC. The script reads one compressed bank at a time.

```sh
python3 tests/creature_reference.py /path/to/code.bin /path/to/DllBattle.cro /path/to/a/0/0/8
```

| Observed in Omega Ruby | Standalone use |
| --- | --- |
| Member zero maps a species to its first model index. Member `8 + 8 * index` contains a PB directory after LZ11 decompression. Its first section has 29 entries for a populated bank. | The builder uses action numbers from the supplied GLB rigs. It leaves the rest record and unsupported auxiliary slots out. |
| `DllBattle.cro` at `0x2d2b4` dispatches a model action. ExeFS at `0x36fbfc` calls `0x37281c`. At `0x372858` the caller adds two to a zero-based action before the directory lookup at `0x2adb24`. A missing entry returns zero. | Partner slot 1 corresponds to action zero. The probe runs that ARM lookup 28,942 times across 998 populated banks, including a past-end request for each. Ten more records have empty directories. |
| The idle branch at `0x638d8` selects a speed by status. The healthy branch calls the HP classifier at ExeFS `0x255cc0`. The probe checks 6,216 combinations of HP and status. | Frozen partners pause. Other major conditions and HP at or below one fifth halve idle speed. Each lane keeps its fractional time when speed changes. Attacks, damage and faint actions keep their own timing. |

| GLB slot group | Populated banks per slot | End frames for species 25 | End frames for species 150 |
| --- | --- | --- | --- |
| 1, 2 | 998, 516 | 34, 32 | 90, 90 |
| 4, 5, 6, 7 | 676, 676, 676, 320 | 15, 12, 20, — | 15, 20, 25, — |
| 9, 10, 11 | 927, 122, 6 | 55, 60, — | 40, —, — |
| 13, 14, 15 | 977, 174, 47 | 54, 55, — | 60, 60, 50 |
| 17, 18 | 997, 947 | 20, 48 | 20, 50 |

The role labels come from the supplied rigs. Standalone picks available variants by turn and hit index, plays the second idle after three main cycles and fits other actions to the existing battle beats. These timing choices are adaptations. The probe does not reconstruct the retail move scripts, all camera cues, material animations or particle systems.

The renderer measures each single send-out from the skinned vertices and reuses that range for drawing. Scenery on the camera side of stage center is culled so a wider orbit cannot pass behind a rock or tree. Identical poses in the same frame share vertices across lanes. Each participant has an independent action and transform. The rest mesh remains available if the frame runs out of dynamic vertices.

For an asset test, assign a skinned player with hand joints, a different skinned trainer, two skinned species with different silhouettes and both hit textures. Use a separate save. Keep the source art local and capture both screens in Azahar.

| Replay | Inspect |
| --- | --- |
| Circle Pad below and above 56%, then B and the D-pad | Sneak, Walk, Run, return to center and camera follow |
| Mach slope and Acro rail hop | Slide on foot, climb at speed, hands on bars throughout the hop and landing |
| Shore and Surf fishing | Rod grip, seated wait, bite, missed window, successful hook and encounter |
| Trainer and wild battles | Both entrance actions, reveal, idle camera, impact placement and silhouettes |
| Partner motion | Landing headroom, both attack categories, a repeated hit, low HP, frozen idle and a full faint before withdrawal |
| Hordes and doubles | Identical idle poses, one immune target during a spread hit, replacement form, and separate hit reactions |
| DexNav and capture | Search marker, tracked encounter, registration, party details and reload |

Repeat with the optional slots empty to check older projects. These replays cover presentation. The ARM checks exercise the encounter and battle rules independently.

The runtime blends adjacent 30 fps samples and skins the visible trainer geometry into the per-frame vertex stream. Shared meshes retain their original rest vertices. Movement uses two steps per cycle. Entrance actions are skippable and battle commands remain paused during the introduction.

Run the headless motion test with no arguments for an automatically generated two-bone fixture. The optional sample mode expects a skinned GLB with actions named Stand, Stride, Sprint and Greeting, then two unused output names for a checkpoint and CIA. The test prints the rig workspace for the optional Java companion test.
