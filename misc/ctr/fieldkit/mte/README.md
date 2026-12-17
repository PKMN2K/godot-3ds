# Monster Tamer Essentials — creator milestone 0.1

The Fieldkit prototype is now also a standalone Godot application. Open the parent project with Godot 4.4+ (Compatibility renderer), import resources and press F5, or run:

```sh
godot --path misc/ctr/fieldkit --editor --import
godot --path misc/ctr/fieldkit res://mte/studio.tscn
```

On Windows, after putting the fork's executable next to the Fieldkit folder, run `Open-Monster-Tamer-Essentials.cmd`.
To play the unchanged reference adventure directly:

```sh
godot --path misc/ctr/fieldkit res://dual_screen/dual.tscn
```

## Workflow

1. **New from demo**: choose a *new* project name in an existing writable parent directory. The creator creates a directory named after that name and a `project.mteproj` inside it. The starter content is the original procedural Bellshore demonstration.
2. **Maps & events**: paint terrain, place events, set encounters or add linked maps. Save maps explicitly.
3. **Database**: select species, move, trainer or item; edit a JSON record; duplicate it under a new ID. Save or revert before changing records.
4. **Import GLB**: copy a self-contained model into the current project's models folder. Use IDs (`sprig.glb`, e.g.) for creature or actor replacements, and the existing `res://models/...glb` logical paths for manually authored map props. Those paths resolve to the active project's external models directory.
5. **Dual-screen playtest**: open two virtual LCDs, using the current saved project data. Playtest saves have their own path keyed to the workspace. The existing painter's Test map is a separate temporary single-screen quick preview.
6. **Save checkpoint**: create a new .mtepack with the entire supported editable workspace. Open the checkpoint using **Restore checkpoint** and choose an unused destination folder. It must pass the project validators before becoming active. Existing project folders and checkpoint files are not replaced.

## Project format (v1)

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
  models/
    sprig.glb
    terrain/...
```

The manifest contains format `mte-project`, numeric version 1, a generated stable project ID and a display title. The schema of the six JSON tables is the Fieldkit schema. Assets are self-contained GLB files. The editable project does not need a Godot project file or compiled ROM.

A .mtepack is a standard ZIP with the manifest, the six tables and supported GLB files, preserving their relative paths. It does not package player saves, scratch drafts, code, external textures, .blend sources, retail ROMs or build products. Keep those authoring sources separately for now. Restore rejects unsafe paths, duplicate entries, unsupported versions and invalid data; ordinary ZIP (no comments, multipart or ZIP64) only. Limits: 64 MiB/file, 256 MiB total, at most 4096 entries. Only restore packages and load models from sources you trust. This is a development format, not yet a complete hardened external asset importer.

## Current scope and next milestone

- Existing Fieldkit gameplay is independent of the commercial game engine, with procedural original demonstration content. It covers a limited singles battle system and short adventure.
- This milestone connects project persistence, existing paint/event tools, data editing and the desktop dual-screen runtime. The UI is deliberately functional; the shell is separate from the project and runtime classes for later art/theming.
- Full custom tileset/3D asset placement tools, typed database forms, editable adventure settings, richer events, custom mechanics and mobile layout are future work.
- The existing native CTR exporter supports only a subset of Godot and the Twin Tides native dual-LCD example does not run Fieldkit GDScript. **The creator does not yet build arbitrary MTE projects to .3ds or .3dsx.** A shared game-data compiler + native runtime adapter is the next major milestone. Neither an Android APK nor a Windows executable has been built or validated in this pass.
- Keep original/authorized assets only in the public repository. User-imported files reside in external workspaces, not the application source tree.

## Regression test

From Fieldkit:

```sh
godot --headless --import
godot --headless --script res://tests/mte_project_test.gd
```

The test creates an isolated project, modifies map and species data, imports a generated GLB, checkpoints and restores it, checks that the bundled demo is unchanged, opens the restored project in the standalone editor and dual-screen game, and rejects corrupt or unsafe packages. Also run the seven existing battle, field, game, dual-screen and painter tests.
