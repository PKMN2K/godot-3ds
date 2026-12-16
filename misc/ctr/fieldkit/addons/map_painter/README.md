# Map Painter

Choose **Map Painter** on the top bar after importing this project in Godot. For a larger canvas, use distraction-free mode or open `addons/map_painter/painter.tscn` and press **F6**. On Windows you can place the project folder beside Godot-CTR.exe and run `Open-Map-Painter.cmd`. Use one editor at a time. The painter needs a writable project folder.

## Make a route

1. Choose **+ New**, type a name and choose a blank field, crossroads or river template. The map inherits the current encounters or the first available encounter list.
2. Choose **Terrain**. Drag a **Path** from the spawn marker. Paint **Water** across the path and add a **Bridge** where it crosses. Turn on **Walls** to see blocked cells. Trees, rocks, fences, water and invisible blocks stop movement.
3. Choose **Tall grass** and **Rectangle**. Drag over the area where you want encounters. Use **Wild encounters** to set species, weights and levels.
4. Choose **Events** to place a sign, trainer, item, shop, healing station or storage. Click with the selection tool to edit or delete an event. Drag a marker to move it. The spawn tool sets the testing and arrival point.
5. Click **Test map** to play immediately with the first player and partner. Use arrows or WASD to walk and Z to interact. Press **F8** to return. The test uses a separate temporary save, including if you save in the game's menu.
6. To connect your new route to the game, select a reachable map in the dropdown. Under **Events** place a warp on a clear cell, choose the new route and set an open landing point. Enable the return exit to link both directions. Check both ends in play mode.
7. Choose **Save maps**. Press **F5** to start the regular game after saving. Editing the maps won't move an existing saved character, so keep their location open.

## Shortcuts

| Action | Input |
| --- | --- |
| Brush, rectangle, fill, eraser | B, R, F, E |
| Erase from the selected layer | Right button |
| Sample your top painted tile | Alt + click |
| Zoom, pan, fit | Wheel, middle drag or Space + drag, Home |
| Undo, redo | Ctrl + Z, Ctrl + Shift + Z or Ctrl + Y |
| Save all maps | Ctrl + S |

## What gets saved

Ground, details and invisible blocks are independent layers. Painting a path under a tree leaves it standing. Select a detail like Tree and right-click to remove that detail. Blocks have their own eraser layer. Fill spreads through connected cells with the same value on the active layer. It can cover a whole blank layer. Undo treats one drag as one edit.

The starter maps use overhead pictures of the original scenes. Paint overlays these scenes. Erasing reveals the original terrain. Existing models, buildings and built-in barriers belong to the base scene. Use a blank map for complete control over the layout. Custom painted terrain appears in 3D when you test.

The game reads `data/maps.json`. The painter checks spawn points, exits and map records before saving. A recovery draft and the last backup live in the Godot user data folder. **Reload** discards working changes after confirmation. Save before changing maps in Field Guide or a text editor. If the file changes elsewhere, the painter will refuse to overwrite it. Copy your draft before reloading if you need to merge changes.

Run the tests after importing the project with `godot --headless --script res://tests/paint_tools_test.gd`, then repeat for `paint_document_test.gd` and `paint_world_test.gd`.
