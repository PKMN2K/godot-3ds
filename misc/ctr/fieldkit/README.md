# Monster Tamer Essentials OR (MTE-OR)

MTE-OR produces a dual-screen Nintendo 3DS game. Windows hosts the editor. Start it with `Open-MTE-OR.cmd`, or press F5 in the Godot project. The desktop game export presets and embedded gameplay sessions have been retired.

## Build a standalone game

Choose **New standalone** to work without a ROM. Use **Game Settings → General** for the launch identity and starting settings. Select **Assets** for artwork, **Database** for Pokémon, Pokédex and other records, and **World** and **Events** for maps. Save changes with **Ctrl+S**, then choose **Build → Build .cia…**. Check [what the standalone game uses](mte/README.md#edit-pokémon-and-pokédex-entries) before testing. Install the result in Azahar. See [the standalone guide](mte/README.md#build-a-standalone-game) for the native toolchain, game controls and limitations.

## Build and playtest from a 3DS source

1. Choose **New from 3DS** with an original unencrypted Omega Ruby Rev 2 image, or open a [3DS source project](mte/README.md#build-a-3ds-source-project).
2. Choose **Database → Pokémon** for stats, abilities, learnsets and evolution paths. Use **Pokédex** for entries and measurements. Save with **Ctrl+S**. Choose **World → Maps & terrain** to edit maps and place events. [Design map](../mapwork/README.md) imports .blend and .obj brushes. Save the layout, compile it to the zone, save the map and close MapWorkshop to sync.
3. Choose **Build → Build .3ds…** and select a new file. Open it in an isolated Azahar profile with both screens visible. Confirm the field on the top screen and the corresponding touch controls on the bottom screen. Check map transitions, collision and events on that build.
4. Save a checkpoint to carry your settings, layouts, converted tilesets and map changes to another machine. A checkpoint is an editable project backup.

## Earlier Fieldkit projects

Existing projects remain editable through **Open project** or **Restore checkpoint**. Their database, imported assets, maps and opening designs remain available. **Check map** validates a draft without running the game. These legacy tables use a different format from 3DS source projects. See the [editor guide](mte/README.md#legacy-fieldkit-projects) for details.

### Legacy data reference

Use the [Field Guide](addons/field_guide/README.md) bottom panel to edit JSON records. **Duplicate** creates a new ID. Renaming an ID can invalidate existing references.

| File | What to change |
| --- | --- |
| `data/adventure.json` | Title, home map, two or three player IDs and names, two or three starters, their rival counters, money, starting inventory, introduction and optional guide_label |
| `data/species.json` | Name, types, base stats, ability, catch rate, XP yield, ordered learnset starting at level 1 and optional evolution |
| `data/moves.json` | Type, category, power, accuracy, PP, priority, status, stage changes, effect chance, drain or recoil |
| `data/trainers.json` | Dialog, reward, party of one to six. The ID `counter` resolves from the original starter. The event and trainer share an ID. |
| `data/items.json` | Names, descriptions and prices. The keys `tonic`, `prism` and `berry` are the heal, catch and held-item implementations. Additional effects require code. |
| `data/maps.json` | Geometry, obstacles, NPCs, trainer sightlines, encounter tables, pickups and warps |

For a first change, duplicate a species. Keep the starter moves or add your own, then put its ID in the trail encounter table. Each encounter uses a positive relative weight and inclusive level bounds. The battle engine resolves singles with the 18-type chart, physical and special stats, accuracy, priority, PP, major conditions, switches, a small set of abilities, XP sharing and level evolution. Combat balances around fixed initial IVs. Capture is a single probability roll. A fifth move automatically replaces the oldest. The starter maps demonstrate part of an RPG, with no full campaign, doubles, breeding, online play or complete ability catalog.

### World and events

Coordinates are [x, z] on a flat plane. Right increases x and down increases z. Rectangles use [min_x, min_z, max_x, max_z]. A map needs name, spawn, bounds and events. Add barriers for solids, grass rectangles and encounters for wild battles. Houses, trees and actors have built-in footprints. A warp uses a source zone, destination map and a safe target outside the return zone. Trainer sight uses a direction and range. Give trainer and pickup flags unique IDs across maps.

The following example is one element of a map’s events list. The dialog changes after the first interaction. Script steps run in order. They can use if_flag or unless_flag. A trainer or warp step ends the script.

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

## Editor checks

The source checkout includes tests for authoring, checkpoints and 3DS output. Run `bash ../mapwork/check_editor.sh` with Godot on PATH. Gameplay observations require the rebuilt 3DS image on both screens. The old Bellshore runtime sources remain in the repository for reference and are excluded from the editor distribution.
