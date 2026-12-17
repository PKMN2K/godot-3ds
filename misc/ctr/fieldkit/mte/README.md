# Monster Tamer Essentials OR (MTE-OR)

MTE-OR is the Omega Ruby edition of Monster Tamer Essentials. This edition integrates the Porymap3D 0.5 map window for source-backed projects. Existing `.mteproj` projects and `.mtepack` checkpoints open without conversion. The editor keeps the original Bellshore Fieldkit data directory so existing saves and map drafts stay accessible.

Open the parent project in Godot 4.4+ with the Compatibility renderer. Import the resources and press F5. You can also launch MTE-OR from the repository root.

```sh
godot --path misc/ctr/fieldkit --editor --import
godot --path misc/ctr/fieldkit res://mte/studio.tscn
```

On Windows, after putting the fork's executable next to the Fieldkit folder, run `Open-MTE-OR.cmd`. The previous launcher forwards existing shortcuts to the new one.

Run this command to play the Bellshore reference adventure directly.

```sh
godot --path misc/ctr/fieldkit res://dual_screen/dual.tscn
```

## Build a 3DS source project

Choose **New from 3DS** for a complete, unencrypted 2 GiB Omega Ruby image with product code `CTR-P-ECRA` and NCCH version 2. With the companion installed, select a ZIP or the first `.zip.001` part and choose a new `.3ds` filename for the extracted source. Keep all parts together. Give the project a new folder name outside the repository. The importer indexes the main RomFS, reads the executable and icon metadata, checks both copies of the personal data and fingerprints the entire source.

1. The English app label changes the short name in compatible launchers. Leave it blank to keep the source label. The in-game title artwork stays the same.
2. Choose a national number from 1 through 721 to edit six base stats and the catch rate. **Reset species** removes the current override. **Revert** discards unsaved edits across the project.
3. For maps, open **Maps & events**, select a zone, then **Open map & events**. Use **New Map** for a new location or **Design map** to paint the selected one. Inside **Design map**, choose **Blender / OBJ…** to convert a .blend scene or Wavefront .obj into terrain and object brushes, or load a converted .mtetiles library. Blender is needed only for conversion. Save the editable layout in the project’s `layouts` folder. **Compile to zone** replaces the chosen terrain. Save and close the map window, wait for sync, then use **Back to cartridge**. See the [map guide](../../mapwork/README.md).
4. Choose **Save settings**, then **Build .3ds**. Select a new filename on a volume with at least 2 GiB free. Builds stream data in chunks, regenerate the RomFS integrity tree, update affected header hashes and preserve secondary partitions. Modified archives can move. When new zones exceed the original 536, MTE-OR generates the matching executable changes for the expanded zone table and local event scripts. A clean build must equal the source byte for byte. The builder rejects mismatched sources, malformed archives, incorrect block hashes and existing output files.
5. Use **Save checkpoint** to keep a small editable copy. Use **Open project** or **Restore checkpoint** to resume, then **Select original .3ds** to reattach the exact original by SHA-256. Keep the original image even after making a test build.

These projects contain a `project.mteproj` manifest with target `ctr-source` and a `data/cartridge.json` plan. The plan stores the source fingerprint, profile, optional English label and sparse overrides keyed by number. It contains no ROM, game code, save data or filesystem paths. Map editing extracts local game files into `MapWork/`. Checkpoints omit that folder and include `data/field.mted` if present, plus layouts, palettes and converted tilesets saved directly under `layouts/`. Those changes can include game-derived data. Keep them private and use this version or later to restore them. Keep these projects, backups and exported images out of source control.

**Scope.** This target rebuilds a game card around the supplied program. It preserves the original title ID and save identity. Use a separate emulator profile to protect existing saves. Modified images are unsigned and intended for emulator testing. This target does not sign cartridges, compile the original game's source, translate Fieldkit maps or opening scenes, or produce a homebrew `.3dsx`. Choose **New from demo** for independent Fieldkit games.

### Command line

Run from the Fieldkit directory using absolute paths and fresh destinations. These examples set the English launcher label to `Pokémon Omega Ruby (MTE-OR)`. Omit the last import argument to preserve the source label.

```sh
godot --headless --script res://mte/ctr_cli.gd -- import /games/source.3ds /games/MTE-OR "Pokémon Omega Ruby (MTE-OR)"
godot --headless --script res://mte/ctr_cli.gd -- build /games/MTE-OR/project.mteproj /games/source.3ds /games/MTE-OR.3ds
godot --headless --script res://mte/ctr_cli.gd -- checkpoint /games/MTE-OR/project.mteproj /games/MTE-OR.mtepack
```

## Fieldkit workflow

1. **New from demo**: choose a *new* project name in an existing writable parent directory. The creator creates a directory named after that name and a `project.mteproj` inside it. The starter content is the original procedural Bellshore demonstration.
2. **Maps & events**: paint terrain, place events, set encounters or add linked maps. Save maps explicitly.
3. **Database**: select species, move, trainer or item; edit a JSON record; duplicate it under a new ID. Save or revert before changing records.
4. **Import GLB**: copy a self-contained model into the current project's models folder. Use IDs (`sprig.glb`, e.g.) for creature or actor replacements, and the existing `res://models/...glb` logical paths for manually authored map props. Those paths resolve to the active project's external models directory.
5. **Dual-screen playtest**: open two virtual LCDs, using the current saved project data. Playtest saves have their own path keyed to the workspace. The existing painter's Test map is a separate temporary single-screen quick preview.
6. **Save checkpoint**: create a new .mtepack with the entire supported editable workspace. Open the checkpoint using **Restore checkpoint** and choose an unused destination folder. It must pass the project validators before becoming active. Existing project folders and checkpoint files are not replaced.

## Opening, title and professor tools

Open **Opening & title** or **Professor intro**. Three tabs share one draft. On an untouched project, **Try example** fills in a short opening, a title screen and a professor who introduces one of the project's creatures. **Preview sequence** plays the draft from the start with a temporary save. **Stop preview** returns to editing. **Revert** reloads the last saved opening. **Save opening** saves all three tabs together.

- **Opening** plays ordered clips before the title. Add, copy, reorder and delete clips. A still or a text card lasts 0.25–120 seconds and can cut, fade or slowly zoom. Supply a pre-rendered movie as Ogg Theora video (`.ogv`) in a Godot build with Theora. A movie uses its own duration and audio. To convert an existing movie with FFmpeg, use `ffmpeg -i input.mp4 -c:v libtheora -q:v 7 -c:a libvorbis intro.ogv`. **Allow skipping** lets players skip the entire reel.
- **Title screen** has its own enable switch. Choose a background, crop or fit it, adjust focus and zoom, layer a transparent logo and set its size and vertical position. Edit the title, text color, vertical position and start prompt. Leave title text blank for artwork with embedded lettering. The upper screen is 400 × 240 in logical units. A 1200 × 720 background matches the desktop preview resolution.
- **Professor intro** plays on New Game. Choose a section before trainer selection, after trainer selection or after partner selection. Add pages with a speaker, dialogue, an optional portrait and an optional 3D creature from the species table. The default guide appears when both are unset. The full preview uses the game's 3D stage. Each page supports up to 160 characters and four explicit lines. **Show field note at end** controls the original adventure hint.
- Use `{title}` in captions and title text. Professor pages can also use `{player}` after trainer choice, `{partner}` after partner choice and `{creature}` for the demonstration species. Empty sections are skipped. Continue goes directly to the saved adventure after the title. Test map always jumps to the map.

Use PNG, JPG, JPEG or WebP images up to 4096 pixels per side. Selected files are copied immediately under `opening/` with content-based names, so removing a clip or reverting edits may leave unused local files. Checkpoints include only referenced opening media. Keep the originals separately. The optional `opening` block in `data/adventure.json` has its own version number. Existing projects with no block retain the previous startup behavior. Use this revision or later to restore checkpoints with media. These tools target Godot playtesting. Native 3DS playback and export remain separate work.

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

A .mtepack is a standard ZIP with the manifest, the six tables, referenced opening media and supported GLB files, preserving their relative paths. It does not package player saves, scratch drafts, code, external textures, .blend sources, retail ROMs or build products. Keep those authoring sources separately for now. Restore rejects unsafe paths, duplicate entries, unsupported versions and invalid data; ordinary ZIP (no comments, multipart or ZIP64) only. Limits: 64 MiB/file, 256 MiB total, at most 4096 entries. Only restore packages and load models from sources you trust. This is a development format, not yet a complete hardened external asset importer.

## Current scope and next milestone

- Existing Fieldkit gameplay is independent of the commercial game engine, with procedural original demonstration content. It covers a limited singles battle system and short adventure.
- This milestone connects project persistence, existing paint/event tools, data editing and the desktop dual-screen runtime. The UI is deliberately functional; the shell is separate from the project and runtime classes for later art/theming.
- Full custom tileset/3D asset placement tools, typed database forms, editable adventure settings, richer events, custom mechanics and mobile layout are future work.
- The native CTR exporter supports a subset of Godot. The cartridge builder above targets the Rev 2 game. Arbitrary Bellshore projects still need a native runtime adapter for `.3ds` or `.3dsx` export.
- Keep original/authorized assets only in the public repository. User-imported files reside in external workspaces, not the application source tree.

## Regression test

From Fieldkit:

```sh
godot --headless --import
godot --headless --script res://tests/mte_project_test.gd
godot --headless --script res://tests/ctr_source_test.gd
# Optional local integration check. Reserve 4 GiB for two outputs.
godot --headless --script res://tests/ctr_source_test.gd -- /games/source.3ds /games/new-test-folder
godot --headless --script res://tests/opening_test.gd
# Optional Theora test with a one-second fixture
ffmpeg -f lavfi -i testsrc2=size=160x96:rate=15 -t 1 -c:v libtheora -y /tmp/mte-film.ogv
godot --headless --script res://tests/opening_test.gd -- /tmp/mte-film.ogv
```

The test creates an isolated project, modifies map and species data, imports a generated GLB, checkpoints and restores it, checks that the bundled demo is unchanged, opens the restored project in the standalone editor and dual-screen game, and rejects corrupt or unsafe packages. Also run the seven existing battle, field, game, dual-screen and painter tests.
