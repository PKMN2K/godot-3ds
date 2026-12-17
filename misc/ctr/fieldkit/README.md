# Monster Tamer Essentials OR (MTE-OR)

Open the [Omega Ruby edition of Monster Tamer Essentials](mte/README.md) with F5 or run `Open-MTE-OR.cmd` on Windows. Run `dual_screen/dual.tscn` directly to open the original Bellshore dual-screen 3D RPG. The upper view shows travel, dialogue and battles. Use the lower view for choices, party management, menus and battle commands. Click it with a mouse or use a touchscreen. The two SubViewports share one game state. Their layouts preserve the 400 × 240 and 320 × 240 aspect ratios.

Press **F6** in the running game or use the layout button to alternate between stacked and side-by-side views. Run `main.tscn` separately to use the previous single-screen layout. Both modes read the same game data and save.

For native 3DS development, the [Twin Tides example](../dual_runtime/README.md) builds an independent application with two LCD framebuffers and stylus input. Its C runtime does not interpret the desktop project's GDScript. The existing Sunstone Cay exporter is also available.

## Rebuild a game card

Select **New from 3DS** to create a [3DS source project](mte/README.md#build-a-3ds-source-project) for a local Omega Ruby Rev 2 image. Open **Maps & events** to browse zones, turn .blend or .obj assets into terrain and object brushes, paint maps, add events and compile them using the [Porymap3D companion](../mapwork/README.md). Build a full `.3ds` with these edits, the English app label and any base stats or catch rates you change. Save a checkpoint to carry your settings, map changes and layouts to another machine.

## Edit how a game starts

In MTE-OR, open **Opening & title** and choose **Try example** on a fresh project. Use the [opening editor guide](mte/README.md#opening-title-and-professor-tools) to import movies and stills, design a title screen and write the professor's new-game dialogue.

## Play

Import the `project.godot` in this folder into Godot, let imports finish and run `dual_screen/dual.tscn` (F6 with that scene selected). F5 opens MTE-OR. On Windows, you can also copy this folder beside `Godot-CTR.exe` and run `Open-Bellshore.cmd`. Choose a trainer and a partner. Walk up the center path to Sailwind Trail. Weaken and catch a wild partner in tall grass, pass the scout, then head north to the lookout. Talk to your rival after winning for a rematch.

Back in Bellshore, the nurse under the red roof heals your party. The terminal beside her handles storage. Buy supplies by the blue roof. Open Party to inspect moves and stats, take held items or put a healthy partner in front. Use Bag to give a berry before a battle. Save at any time in the field. The next launch offers Continue or New game. A new game leaves the previous save untouched until you save again.

| Action | Keyboard | Gamepad |
| --- | --- | --- |
| Move or select | Arrows / WASD | Left stick or D-pad |
| Confirm, talk or collect | Z / Enter / Space | A |
| Back | X / Esc / Backspace | B |
| Open menu | Tab / M | Y / Start |
| Run | Hold Shift | Hold X or left shoulder |

Menu choices also accept left clicks. Right-click goes back. Progress lives in `user://journey.dat` with the previous valid save at `user://journey.dat.bak`. The editor’s **Project → Open User Data Folder** opens that directory. Each project name has its own save folder.

## Paint maps

Open **Map Painter** at the top of Godot. Choose **+ New**, pick the river template, drag a path and try **Test map**. Press **F8** to return, then **Save maps** to keep your work. The [painter guide](addons/map_painter/README.md) covers controls, events, linking routes and recovery.

## Build a game

Use the [Field Guide](addons/field_guide/README.md) bottom panel to pick a data table, select an entry and edit its JSON. **Duplicate** makes a new entry with its own ID. Save and restart the game to apply an edit. Use source control when changing IDs or replacing maps. Renaming an ID can invalidate saves that contain it.

| File | What to change |
| --- | --- |
| `data/adventure.json` | Title, home map, two or three player IDs and names, two or three starters, their rival counters, money, starting inventory, introduction and optional guide_label |
| `data/species.json` | Name, types, base stats, ability, catch rate, XP yield, ordered learnset starting at level 1 and optional evolution |
| `data/moves.json` | Type, category, power, accuracy, PP, priority, status, stage changes, effect chance, drain or recoil |
| `data/trainers.json` | Dialogue, reward, party of one to six. The ID `counter` resolves from the original starter. The event and trainer share an ID. |
| `data/items.json` | Names, descriptions and prices. The keys `tonic`, `prism` and `berry` are the heal, catch and held-item implementations. Additional effects require code. |
| `data/maps.json` | Geometry, obstacles, NPCs, trainer sightlines, encounter tables, pickups and warps |

For a first change, duplicate a species. Keep the starter moves or add your own, then put its ID in the trail encounter table. Each encounter uses a positive relative weight and inclusive level bounds. The battle engine resolves singles with the 18-type chart, physical and special stats, accuracy, priority, PP, major conditions, switches, a small set of abilities, XP sharing and level evolution. Combat balances around fixed initial IVs. Capture is a single probability roll. A fifth move automatically replaces the oldest. The starter maps demonstrate part of an RPG, with no full campaign, doubles, breeding, online play or complete ability catalogue.

### World and events

Coordinates are [x, z] on a flat plane. Right increases x and down increases z. Rectangles use [min_x, min_z, max_x, max_z]. A map needs name, spawn, bounds and events. Add barriers for solids, grass rectangles and encounters for wild battles. Houses, trees and actors have built-in footprints. A warp uses a source zone, destination map and a safe target outside the return zone. Trainer sight uses a direction and range. Give trainer and pickup flags unique IDs across maps.

The following example is one element of a map’s events list. The dialogue changes after the first interaction. Script steps run in order. They can use if_flag or unless_flag. A trainer or warp step ends the script.

```json
{
  "kind": "script", "id": "pier_gift", "at": [3, 1], "actor": "guide",
  "steps": [
    {"kind":"talk","name":"Marin","text":"Good luck up there!","if_flag":"got_gift"},
    {"kind":"talk","name":"Marin","text":"Take this berry for the climb.","unless_flag":"got_gift"},
    {"kind":"give","item":"berry","count":1,"unless_flag":"got_gift"},
    {"kind":"flag","id":"got_gift"}
  ]
}
```

### Bring your own art

Put GLBs under `res://models/`. The adapter looks for a file named after the species, player or actor ID. Supply separate player and rival battle models with the suffix `_battle.glb`. Use feet at the origin, forward +Z in Godot, approximately 1.6 units tall for humans and 1.5 for creatures. The first AnimationPlayer can provide idle, walk, run, entrance, victory, defeat, move, damage and faint. See `art/imported_actor.gd` and `art/cast.gd`. Missing IDs fall back to procedural art. The models directory is ignored by Git.

A map can replace generated scenery with a `scene` path or an array such as `"models": [{"file":"res://models/coast.glb","at":[0,0],"yaw":0,"scale":1}]`. Keep the same event and collision data. Events can specify a prop with `model` or use `embedded: true` when the scenery already shows that prop. The optional `models/terrain/pickup.glb` replaces the default capture crystal. Raw meshes have no automatic walkability, lighting or event conversion.

## Run tests and export

Run these commands in the folder containing this file with your Godot executable on PATH. The save tests use isolated temporary files.

```sh
godot --headless --import
godot --headless --script res://tests/battle_test.gd
godot --headless --script res://tests/field_test.gd
godot --headless --script res://tests/game_test.gd
godot --headless --script res://tests/dual_screen_test.gd
godot --headless --script res://tests/mte_project_test.gd
godot --headless --script res://tests/opening_test.gd
```

Windows and Linux presets include the JSON data. The **MTE-OR Windows** and **MTE-OR Linux** presets export the creator as `MTE-OR.exe` and `MTE-OR.x86_64`. The original game presets use the separate `bellshore_demo` feature override. Reverify these presets against the matching export templates before release. For a standalone executable, install matching desktop export templates and create the build directory or choose an existing output folder. The editor can play the project without export templates.
