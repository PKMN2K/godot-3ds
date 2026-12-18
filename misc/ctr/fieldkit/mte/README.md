# Monster Tamer Essentials OR (MTE-OR)

MTE-OR is the Omega Ruby edition of Monster Tamer Essentials. This edition integrates the Porymap3D 0.5 map window for source-backed projects. Existing `.mteproj` projects and `.mtepack` checkpoints open without conversion. The editor keeps the original Bellshore Fieldkit data directory so existing saves and map drafts stay accessible.

Open the parent project in Godot 4.4+ with the Compatibility renderer. Import the resources and press F5. You can also launch MTE-OR from the repository root.

```sh
godot --path misc/ctr/fieldkit --editor --import
godot --path misc/ctr/fieldkit res://mte/studio.tscn
```

On Windows, after putting the fork's executable next to the Fieldkit folder, run `Open-MTE-OR.cmd`. The previous launcher forwards existing shortcuts to the new one.

Windows hosts Studio and MapWorkshop. The game target is a dual-screen Nintendo 3DS image. Use **Build .cia…** for a standalone project and **Build .3ds** for a cartridge project. In Azahar select a layout that displays both screens and keep test saves in a separate profile. A map model preview is an authoring aid. Verify movement, events and touch input in the rebuilt game.

## Asset backups

Use **Asset backups…** to move work between computers or resume later. **Save checkpoint** still makes a compact `.mtepack`. A numbered ZIP set contains the editable project itself, so you can restore it even if you no longer have that checkpoint.

### Open a project with its backups

Select **Open project** and choose `project.mteproj`. Studio offers two ways to continue.

- **Open project only** uses the files already in the project folder. If an assigned asset is missing, the dialog stays open so you can select a backup.
- **Add backup ZIPs…** lets you select any numbered part of a matching backup. Keep its other parts in the same folder. Add other sets if you need them, then select **Open with backups**. Studio verifies the sets and copies missing assets into the project. Existing files, settings, records, map edits and layouts take priority. When multiple sets contain a missing path, the first set listed supplies it.

Studio checks the project ID and type and, for cartridge projects with saved settings, the original image fingerprint. It verifies each ZIP and rejoins split assets before opening the project. Keep the project closed in other editors until recovery finishes. If validation fails, Studio rolls back the files it added.

If only `project.mteproj` remains and there is no project data, use **Recover and open** with one matching set to recover the saved data and assets. For incomplete data tables, damaged existing files, or a full return to an older snapshot, use **Asset backups… → Restore from ZIP** and choose a new folder. You can then inspect that copy without changing your current project.

### Create a set

1. Save changes in each editor. For ROM hacks, save editable layouts under `layouts`, compile your map when ready, then save and close Porymap3D. Wait for synchronization to finish. Use **Maps & events → Sync changes** if a session was interrupted.
2. Open **Asset backups… → Back up project**. Use **Add folder…** to include an external asset collection and its subfolders. Use **Add files…** for individual files. Select a common parent to keep an OBJ, MTL and textures together. Pack external Blender resources or use relative references inside that tree. The editor does not search other drives or rewrite external links.
3. Leave the maximum at **200 MB** or select a value from 10 to 200 MB. Click **Create ZIPs…**. The picker starts in Downloads when available. Enter a new folder name outside the working project. Keep the files unchanged while the editor writes and verifies the set.
4. Choose **Open folder** and copy all numbered ZIPs together. The success message reports how many entries were skipped. See `RESTORE.txt` inside the ZIP for those file types. The editor creates local files and never uploads them. Keep an independent copy before removing your old workspace.

### Contents

| ZIP folder | What it contains |
| --- | --- |
| Project | The project identity and saved data. Cartridge projects include their settings, original image fingerprint and saved map changes. Standalone projects include the six game tables and artwork assignments. |
| Maps and Tilesets | Layouts, palettes and converted brush libraries. |
| Models, Artwork, Animation, Audio and other media | Recognized project media, including unused local assets in the scanned folders. |
| Sources | Original files under `CustomAssets` plus any files or folders you chose for this backup. The relative folder structure is preserved. |
| Segments | Pieces of individual files too large for a single ZIP. Studio joins them during restore. |

Studio scans `models`, `layouts`, `opening`, `assets`, `audio`, `textures`, `animations`, `sprites`, `music`, `sounds`, `tilesets`, `art` and `CustomAssets` under the project. External selections apply to the current session. Keep your own originals inside `CustomAssets` to include them automatically next time. Recovered external sources are placed there too.

Common supported formats include BLEND, OBJ, MTL, GLB, FBX, SMD, PNG, WEBP, PSD, WAV, OGG, MP3, MIDI, MP4, P3L, P3T and MTETILES. The extension list is in `mte/asset_catalog.gd`. Backup support does not change game import formats or rendering limits. Pack glTF buffers into a GLB before export. Loose BIN files, executables, scripts, nested ZIPs, dotfiles, original ROMs, extracted MapWork trees, game builds and player saves are outside the backup. Use dedicated source folders and check the skipped types. Map edits can include game-derived information. Keep your sets private.

### Resume

From the welcome screen, open **Asset backups… → Restore from ZIP → Choose a ZIP…**. Select any part from one trusted set. Keep all the original ZIP names together in the same folder. Enter a fresh project folder name. The editor checks the set identity, segment order, paths, size and SHA-256 of each entry, then validates the project and opens it. The project ID stays the same. A ROM hack still needs the original matching .3ds for map editing and builds. A standalone game needs no ROM. Open the restored `project.mteproj` on subsequent visits.

If a part is missing or damaged, replace it from the same backup and retry. Keep differently dated sets in separate folders. Cancel stops the job and removes its staging folder. Normal ZIP tools can browse whole assets. Use Studio for a complete project restore because the ZIP folders organize assets by type and the manifest maps them back to the project.

Each ZIP has its own `mte-assets.json` index and recovery guide. The maximum is measured in decimal MB including ZIP overhead. Sizes may be smaller because of compression and available space. There is a limit of 100,000 files and 9,999 ZIPs per set. The original checkpoint limits and the game's input limits are unchanged.

### Command line for backups

From the Fieldkit directory, use absolute paths. The ZIP limit defaults to 200 MB when omitted. Provide it before any extra source paths.

```sh
godot --headless --script res://mte/ctr_cli.gd -- asset-backup /games/Bay/project.mteproj /backups/Bay-01 200 /art/Town /art/Theme.ogg
godot --headless --script res://mte/ctr_cli.gd -- asset-restore /backups/Bay-01/Bay-Assets-001-of-002.zip /games/Bay-Restored
```

## Build a standalone game

1. Start Studio, choose **New standalone**, then enter a name inside an existing parent folder. Studio creates a folder with project.mteproj, a blank map, a player and editable starter records. No cartridge data is required.
2. In **Game, assets & CIA**, set the title, publisher, player, partner, starting map, money and inventory. Assign the launcher icon and an optional title background. **Save settings** before changing pages.
3. In **Database**, select a species, move, trainer or item. Edit the form or use **Duplicate** to make a new record with a unique ID. **Advanced JSON** exposes the entire record. Save the record before switching. After creating a new species, return to the artwork page to assign its graphic.
4. In **Maps & events**, use **+ New** for more maps. Set a wild encounter table before painting tall grass. Paint terrain, collision and detail, and place the spawn and events on the Events tab. Choose **Check map** and **Save maps**. Return to the game page to choose which map to start on.
5. Choose **Build .cia…** and pick a new filename. Studio compiles the tables and artwork and packages the ARM game with your title, icon, publisher, product code and title ID. Install the CIA in an isolated Azahar profile. Open it in a dual-screen layout.
6. **Save checkpoint** includes the six tables, identity, assigned images and models, and referenced converted libraries. Use **Asset backups…** to include original Blender and OBJ sources. **Restore checkpoint** creates an editable copy with the same identity. Rebuilding a project preserves its identity. Use **Change installation ID…** before installing a separate fork alongside it.

### Art and terrain

Select the destination in **Assign to**, then choose **Import artwork…**. Launcher and title images accept PNG, JPEG and WebP. Use a square launcher icon and a 400 × 240 background. Player, NPC, species and terrain slots also accept embedded GLB 2.0 files and converted objects. Keep input files under 16 MiB and images at most 4096 pixels per side. GLB imports use the static pose with 1–16 triangle surfaces, base colors and embedded textures, UVs in the unit square, and up to 8,192 triangles.

To use a scene, choose a named .blend or .obj with its materials, then select your trusted Blender executable when prompted. You can also open a .mtetiles file directly. **Tile libraries** lists the converted objects. Select the object and choose **Assign selected object**. Repeat for each brush or character using the same library. The painter uses a shared project palette of six ground and five detail slots. A slot retains its collision and encounter behavior when its appearance changes. Studio makes a 2D thumbnail for painting. The standalone game keeps the terrain mesh, fits the XZ footprint to a cell and renders the relief, props and characters with a perspective camera and depth testing. For solid 3D characters, assign models. A plain image on a character slot remains a flat cutout facing the camera. The lower map, menus and portraits use 2D graphics. Objects occupy one grid cell. Add extra collision tiles for larger footprints.

### Controls and limits

- Use A to start, interact and advance dialog. Use the Circle Pad or D-pad to move in eight directions. Hold B to run. Walk onto an exit to travel. Tap L for the party or R for the bag. X saves and Y loads.
- Hold L or R to orbit the player, or drag on the lower map. Press L and R together to face north. Press Select or tap the partner portrait to cycle between walking, street-level and overhead views. Stereoscopic output is disabled.
- In battle use the D-pad and A or touch a command. Fight opens up to four moves. Select a move to use it. B returns to commands. Bag offers the first available healing and capture items. Capture and escape work only in wild battles. Party switches the lead. The first six partners travel with you. Extra catches go to storage. Select a healthy partner at a terminal to exchange it with your lead. Healing events restore the traveling party and PP.
- The native singles engine uses move priority, Speed, accuracy, physical and special stats, the 18-type chart, same-type bonuses, critical hits, PP and experience yield. The move form edits priority and condition chance. Advanced JSON supports stage changes, self targeting for secondary effects, drain and recoil. Conditions include sleep, paralysis, freeze, burn and poison.
- This is an original engine with its own test content. Current simplifications include fixed IVs of 15, neutral natures, no EV investment, one cubic growth curve, automatic use of the four most recently learned moves and XP for the active partner. Abilities are labels. Doubles, evolution, held effects, custom scripts, imported skeletal animation and audio remain outside this version. The in-game font is designed for English.
- Limits include 64 maps of up to 256 × 256 cells, 256 events and 128 encounter entries per map, 512 species, 1,024 moves, 128 items, 512 trainers, 512 total party and stored creatures, 255 native graphics, 100,000 total triangles across assigned models and 12 MiB of compiled data.
- Every new project generates a five-digit ID between E0000 and EFFFF. Check the displayed title ID before installing, since independently generated IDs can collide. Save files on the emulated SD card use the installation and project identifiers. Keep table and event order stable for compatible updates. The CIA uses a test signature. Hardware installation is unverified.

For a source build compile misc/ctr/standalone with GNU Make. Put the resulting mte.elf and makerom together in a trusted directory and set MTE_CTR_HOME to its absolute path. The packaged editor already includes these tools. From the Fieldkit folder, the equivalent command-line operations are

    godot --headless --script res://mte/ctr_cli.gd -- new /games/cove "Lantern Cove"
    godot --headless --script res://mte/ctr_cli.gd -- cia /games/cove/project.mteproj /games/cove.cia

## Build a 3DS source project

Choose **New from 3DS** for a complete, unencrypted 2 GiB Omega Ruby image with product code `CTR-P-ECRA` and NCCH version 2. With the companion installed, select a ZIP or the first `.zip.001` part and choose a new `.3ds` filename for the extracted source. Keep all parts together. Give the project a new folder name outside the repository. The importer indexes the main RomFS, reads the executable and icon metadata, checks both copies of the personal data and fingerprints the entire source.

1. The English app label changes the short name in compatible launchers. Leave it blank to keep the source label. The in-game title artwork stays the same.
2. Choose a national number from 1 through 721 to edit six base stats and the catch rate. **Reset species** removes the current override. **Revert** discards unsaved edits across the project.
3. For maps, open **Maps & events**, select a zone, then **Open map & events**. Use **New Map** for a new location or **Design map** to paint the selected one. Inside **Design map**, choose **Blender / OBJ…** to convert a .blend scene or Wavefront .obj into terrain and object brushes, or load a converted .mtetiles library. Blender is needed only for conversion. Save the editable layout in the project’s `layouts` folder. **Compile to zone** replaces the chosen terrain. Save and close the map window, wait for sync, then use **Back to cartridge**. See the [map guide](../../mapwork/README.md).
4. Choose **Save settings**, then **Build .3ds**. Select a new filename on a volume with at least 2 GiB free. Builds stream data in chunks, regenerate the RomFS integrity tree, update affected header hashes and preserve secondary partitions. Modified archives can move. When new zones exceed the original 536, MTE-OR generates the matching executable changes for the expanded zone table and local event scripts. A clean build must equal the source byte for byte. The builder rejects mismatched sources, malformed archives, incorrect block hashes and existing output files.
5. Use **Save checkpoint** to keep a small editable copy. Use **Open project** or **Restore checkpoint** to resume, then **Select original .3ds** to reattach the exact original by SHA-256. Keep the original image even after making a test build.

These projects contain a `project.mteproj` manifest with target `ctr-source` and a `data/cartridge.json` plan. The plan stores the source fingerprint, profile, optional English label and sparse overrides keyed by number. It contains no ROM, game code, save data or filesystem paths. Map editing extracts local game files into `MapWork/`. Checkpoints omit that folder and include `data/field.mted` if present, plus layouts, palettes and converted tilesets saved directly under `layouts/`. Those changes can include game-derived data. Keep them private and use this version or later to restore them. Keep these projects, backups and exported images out of source control.

**Scope.** This target rebuilds a game card around the supplied program. It preserves the original title ID and save identity. Use a separate emulator profile to protect existing saves. Modified images are unsigned and intended for emulator testing. This target does not sign cartridges, compile the original game's source, translate Fieldkit maps or opening scenes, or produce a homebrew `.3dsx`.

### Command line

Run from the Fieldkit directory using absolute paths and fresh destinations. These examples set the English launcher label to `Pokémon Omega Ruby (MTE-OR)`. Omit the last import argument to preserve the source label.

```sh
godot --headless --script res://mte/ctr_cli.gd -- import /games/source.3ds /games/MTE-OR "Pokémon Omega Ruby (MTE-OR)"
godot --headless --script res://mte/ctr_cli.gd -- build /games/MTE-OR/project.mteproj /games/source.3ds /games/MTE-OR.3ds
godot --headless --script res://mte/ctr_cli.gd -- checkpoint /games/MTE-OR/project.mteproj /games/MTE-OR.mtepack
```

## Legacy Fieldkit projects

Use **Open project** or **Restore checkpoint** to keep editing earlier work. Legacy projects support maps and events, database records, GLB imports and opening designs. Check a draft with **Check map** and save each editor before creating a checkpoint. This data remains separate from the Nintendo 3DS source project. No gameplay session starts from these tools.

## Opening, title and professor tools

Open **Opening & title** or **Professor intro**. Three tabs share one draft. On an untouched project, **Try example** fills in a short opening, a title screen and a professor who introduces one of the project's creatures. The design view shows the selected page. **Revert** reloads the last saved opening. **Save opening** saves all three tabs together.

- **Opening** plays ordered clips before the title. Add, copy, reorder and delete clips. A still or a text card lasts 0.25–120 seconds and can cut, fade or slowly zoom. Supply a pre-rendered movie as Ogg Theora video (`.ogv`) in a Godot build with Theora. A movie uses its own duration and audio. To convert an existing movie with FFmpeg, use `ffmpeg -i input.mp4 -c:v libtheora -q:v 7 -c:a libvorbis intro.ogv`. **Allow skipping** lets players skip the entire reel.
- **Title screen** has its own enable switch. Choose a background, crop or fit it, adjust focus and zoom, layer a transparent logo and set its size and vertical position. Edit the title, text color, vertical position and start prompt. Leave title text blank for artwork with embedded lettering. The upper screen is 400 × 240 in logical units.
- **Professor intro** plays on New Game. Choose a section before trainer selection, after trainer selection or after partner selection. Add pages with a speaker, dialog, an optional portrait and an optional 3D creature from the species table. The default guide appears when both are unset. Each page supports up to 160 characters and four explicit lines. **Show field note at end** controls the original adventure hint.
- Use `{title}` in captions and title text. Professor pages can also use `{player}` after trainer choice, `{partner}` after partner choice and `{creature}` for the demonstration species. Empty sections are skipped. Continue goes directly to the saved adventure after the title.

Use PNG, JPG, JPEG or WebP images up to 4096 pixels per side. Selected files are copied immediately under `opening/` with content-based names, so removing a clip or reverting edits may leave unused local files. Checkpoints include only referenced opening media. Keep the originals separately. The optional `opening` block in `data/adventure.json` has its own version number. Existing projects with no block retain the previous startup behavior. Use this revision or later to restore checkpoints with media. These legacy designs stay in the project and its checkpoint.

## Fieldkit project format (v1)

```
My Adventure/
  project.mteproj
  data/
    adventure.json
    maps.json
    species.json
    moves.json
    items.json
    trainers.json
  opening/  (optional images and videos)
  models/
    sprig.glb
    terrain/...
```

The manifest contains format `mte-project`, numeric version 1, a generated stable project ID and a display title. The schema of the six JSON tables is the Fieldkit schema. Models are self-contained GLB files. Opening media are stored separately. The editable project does not need a Godot project file or compiled ROM.

A .mtepack is a standard ZIP with the manifest, the six tables, referenced opening media and supported GLB files, preserving their relative paths. It does not package player saves, scratch drafts, code, external textures, .blend sources, retail ROMs or build products. Use **Asset backups…** to include authoring sources. Restore rejects unsafe paths, duplicate entries, unsupported versions and invalid data; ordinary ZIP (no comments, multipart or ZIP64) only. Limits: 64 MiB/file, 256 MiB total, at most 4096 entries. Only restore packages and load models from sources you trust. This is a development format, not yet a complete hardened external asset importer.

## Regression checks

Run `bash ../mapwork/check_editor.sh` from the Fieldkit source folder to check the editor, checkpoint and cartridge interfaces. For a private clean rebuild test, run the following with a new folder and 4 GiB of space.

```sh
godot --headless --script res://tests/ctr_source_test.gd -- /games/source.3ds /games/new-test-folder
```

Keep all game data, backups, test saves and built images out of source control. Gameplay evidence comes from a dual-screen 3DS session with the compiled image.
