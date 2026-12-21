# MTE-OR asset folders

Use this directory as a template for a game's source assets. Copy `CustomAssets/` beside `project.mteproj` in the game project. Studio's **Project → Asset backups** scans supported files there and preserves their relative paths. Use the appropriate Studio editor to import and assign assets for the game.

## Where files belong

| Folder | Contents |
| --- | --- |
| [GFX](GFX/) | Character models, scenery, battle artwork, effects, UI and cinematics |
| [Audio](Audio/) | Music, cries, sound effects, ambience, fanfares and cinematic audio |
| [Maps](Maps/) | Editable layouts grouped by location type |
| [DataSources](DataSources/) | Source tables for species, moves, items, abilities, trainers and encounters |
| [Text](Text/) | Dialogue, story, descriptions, Pokédex entries and translations |
| [Fonts](Fonts/) | Typefaces for dialogue, menus, titles and numbers |
| [Catalog](Catalog/) | Asset index, credits, dependencies and import settings |

## Graphics

- Follow [Red's folder layout](GFX/Trainers/Players/Red/) for individual trainers. Keep Blender texture paths intact. Put game-ready exports in the character's `MTE/` folder.
- Give each species one folder under [Battlers/Species](GFX/Battlers/Species/). Use [Battlers](GFX/Battlers/) for forms, Mega Evolutions, partners, eggs and shared battler assets. Use [Battles](GFX/Battles/) for arenas and battle presentation.
- File ground brushes and borders under [Terrain](GFX/Terrain/), placeable scenery and mounts under [Overworld](GFX/Overworld/), and location layouts under [Maps](Maps/).
- Put move animations and projectiles under [Moves](GFX/Moves/), general effects under [Effects](GFX/Effects/) and resources used across categories under [Shared](GFX/Shared/).
- Use [NPCs](GFX/NPCs/), [Items](GFX/Items/), [UI](GFX/UI/) and [Branding](GFX/Branding/) for their respective artwork.
- Keep the [intro](GFX/Cinematics/Intro/) storyboard, scenes, character art, environments, textures, masters and MTE exports together. Other sequences have their own [Cinematics](GFX/Cinematics/) folders.

## Local files

This repository is public. Empty `.gitkeep` files preserve the layout in Git. The local `.gitignore` excludes new asset files from normal staging in this directory. It does not protect tracked files, forced additions or direct uploads. Keep project backups private.
