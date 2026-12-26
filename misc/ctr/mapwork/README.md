# Monster Tamer Essentials OR | Windows editor

MTE-OR offers standalone games and edits to an existing Omega Ruby Rev 2 game. Source projects use Porymap3D 0.5 for native map and event editing. The companion runs in its own desktop window. Studio selects the project and zone, syncs saved edits, creates portable checkpoints and builds a dual-screen game card.

## Regular move expansion for Azahar

The standalone importer is described in [Studio’s move database guide](../fieldkit/mte/README.md). For a cartridge project, `regular_moves.py` builds a separate English Rev 2 overlay. The original image, saves and editor project stay untouched. Rebuild the overlay if the source image or level-up lists change. Only the original verified code and resource layouts are supported. Do not stack this with another mod that replaces any of the same files.

Extract all five protected Revision 2 parts together in a private folder. Run this command from the repository root with Python 3.9 or newer. Use your own readable English Omega Ruby Rev 2 image, the extracted directory containing `OmegaRuby/Staging` and a new private output directory.

```sh
python misc/ctr/mapwork/regular_moves.py "OmegaRuby.3ds" "KC-Moves-Ultra-Sun-ORAS" "private-output"
```

To assign moves, append `--learn 252:5:670 --learn 252:9:709` to the command. Each entry gives the species or form table index, level and move ID. This example adds Leafage and Accelerock to Treecko. Existing records keep their order within a level. No assignments are included by default. These assignments live in the generated overlay. The original editor’s native move picker remains limited to its source table.

With Azahar closed, use a separate profile and place the generated `000400000011C400` folder under `load/mods/`. It must contain `code.ips` and `romfs/` together. Use English. Keep this profile’s save separate, including when disabling the mod. Remove the overlay to return to an unmodified game. Do not publish the generated folder or use these saves in the stock game.

### What the native overlay covers

The loader registers IDs 659–694, 704–718 and 720–722, keeps all 621 original records and routes the added main timelines separately from system events. The overlay also installs English names, descriptions, particle sets, models and skeletal banks. The effect archive contains 70 timelines. Solar Blade uses separate charge and strike sequences. The builder also reuses expired particle channels in Sparkling Aria, Solar Blade, Gear Up and Photon Geyser. This keeps the commands, timing and assets intact. Other alternate cues remain available only for editing.

Native mechanics are experimental. The existing engine reads standard move fields directly. The additional event bindings cover First Impression’s opening-turn condition, Baneful Bunker’s shield, Spirit Shackle and Anchor Shot trapping, Darkest Lariat’s stat handling, Solar Blade’s charge, Gear Up’s Plus and Minus eligibility, Power Trip’s scaling, Psychic Fangs’ screen removal and Nature’s Madness damage. A binding alone does not establish complete behavior. Baneful Bunker lacks the poison response. Other later-generation effects including Psychic Terrain, Instruct, Aurora Veil and Shell Trap still require native handlers. Use standalone for the broader set of implemented special rules.

The expanded records, custom effects and development builds belong in private storage. Public tests use generated data. Run the following from `misc/ctr` to exercise the level-up writer and patch boundaries without an image.

```sh
python -B -m unittest mapwork.tests.regular_moves_test
```

## Global Scripts and Lua

Open **Game Settings → Global Scripts**. Name each section and use **Up** and **Down** to set the load order. **Enabled** lets you keep an unfinished section in the project. **Check syntax** checks the current section. **Save global scripts** checks enabled sections and saves them in the project. Use **Insert example** in any Lua window for a starting point. Closing the window with Cancel discards its changes.

### Standalone example

Put this in a global section named `Rewards`. Both standalone CIA modes run Lua 5.4 in the ARM11 C++ game. Each New Game or Continue creates a fresh Lua state, loads the enabled sections in order, then calls the matching handlers. Ordinary Lua globals last until the next game or load.

```lua
function reward_once(slot, coins)
    if mte.get(slot) == 0 then
        mte.add_money(coins)
        mte.set(slot, 1)
        mte.say("Received " .. coins .. " coins.")
    end
end

mte.on("new_game", function(ctx)
    mte.set(10, 0)
end)
```

Then open **World → Maps & terrain**, edit a talk event and choose **Add Lua script**. Enter the following, choose **Apply to draft**, confirm the event, then save the map. Slot 10 prevents repeated rewards, including after saving and continuing.

```lua
reward_once(10, 100)
```

A local script can also replace an action. On a warp, this example keeps the player on the current map until the reward has been collected.

```lua
if mte.get(10) == 0 then
    mte.say("Talk to the guide first.")
    return 0
end
```

Local scripts belong to their record. Apply the script, then save the parent tool. Clear the script and apply to remove it. Run **Playtest → Validate project** before building. Syntax checks compile text without running it. Test logic in the actual game.

### Standalone hooks

Use `mte.on("hook_name", function(ctx) ... end)` in global sections. Registered handlers run in registration order before local scripts. Local scripts can read `ctx` directly. An integer return replaces `ctx.value` for the next handler. Omit the return to leave it alone. Only the actions listed below use the final result.

| Tool | Hook names | When or how to use them |
| --- | --- | --- |
| Global Scripts | `new_game`, `continue_game` | Initialize or restore session state. |
| Map Properties | `map_enter`, `map_leave`, `step`, `field_move` | Use the current map ID and player tile. Field moves include the action in `ctx.kind`. |
| Map events | `event` | Runs before talk, heal, pickup, warp, trainer, shop or storage. Use `ctx.kind`, `ctx.index` and `ctx.message`. Return 0 to skip the action. |
| Wild encounters | `encounter` | Runs on the selected row. Return the first wild partner's level, clamped to 1–100. |
| Trainers | `trainer_start`, `trainer_win` | Runs on starting a battle or after awarding the victory. |
| Items | `item_pickup`, `item_buy`, `item_use` | Runs after a pickup, purchase or consumption. |
| Moves and Types | `move` | Move first, then type. Return a base power from 0–999 for this use. Moves with their own power formulas can recalculate it. |
| Pokémon | `caught`, `evolved` | Runs on the resulting species. |
| Pokémon, Abilities and Natures | `enter`, `leave`, `before_move`, `outgoing`, `incoming`, `hit`, `hurt`, `ko`, `threshold`, `status`, `turn_end`, `weather`, `terrain`, `field_enter`, `field_step`, `encounter_rate`, `fishing_rate`, `wild_traits` | These share the existing ability events. Local scripts run in species, ability, nature order. Return damage for outgoing or incoming, or a percentage for either rate. |

All hooks have `ctx.hook`, `ctx.map`, `ctx.x`, `ctx.y` and `ctx.value`. For named records, `ctx.id` identifies the local record or the first record in a global handler. Map event and encounter indices start at zero within the map. Depending on the hook, you can also read `ctx.species`, `ctx.level`, `ctx.hp`, `ctx.side` (0 player, 1 opponent), `ctx.critical`, `ctx.move`, `ctx.type`, `ctx.ability` and `ctx.nature`. Changes to the context table itself do not change the game.

| Function | Effect |
| --- | --- |
| `mte.get(slot)`, `mte.set(slot, n)` | Read or write one of 128 signed 32-bit integers. Number slots from 1. Older saves start with zeroes. Saves made with active scripts include a checksummed extension. |
| `mte.money()`, `mte.add_money(n)` | Read or change funds. The result must stay between 0 and 99,999,999. |
| `mte.count(id)`, `mte.give(id, n)` | Read or change an item count. Use a project ID such as `"tonic"`. A negative amount removes items. Stay within 0–9,999. |
| `mte.won(id)` | Check whether a trainer has been defeated. |
| `mte.say(text)` | Queue a short message for the next time the player is free in the field. Battle messages wait until play returns to the field. |

### New from 3DS example

In a cartridge project, Lua generates text for the native 3DS script compiler in Studio. Create a global section with this helper.

```lua
function welcome(place)
    return "Welcome to " .. place .. "!"
end
```

Open **World → Map Connections**. Select a doorway and its step tile, or choose **Interactive sign at custom tile** and enter a walkable tile. In **Add Lua template**, enter `return welcome(ctx.message)`, choose **Save template**, enter a place name in **Message or input**, then choose **Add message**. This creates a native event and story text. The sign adds an interaction point. Place visible scenery separately.

Templates can use `ctx.kind` (`"door"` or `"sign"`), numeric zone `ctx.map`, door index `ctx.index` (−1 for signs), tile `ctx.x` and `ctx.y`, and `ctx.message`. Return one line of up to 240 characters. Templates are saved per door or per map for signs. Editing the template affects future additions. Use **Events** to edit an existing compiled event. Build a new .3ds to play it. The cartridge runs its own native scripts. Live Lua callbacks and the C++ game API are exclusive to standalone.

### Limits and troubleshooting

The editor and game use the same pinned Lua sources. `mte.target` is `"standalone"` or `"cartridge"`. The restricted environment includes basic Lua, math and selected string functions. There is no filesystem, package loader, bytecode input, debug library or OS access. Use up to 64 uniquely named global sections, 256 callbacks, 16 KiB of UTF-8 per script and 1,024 active scripts. The script packet including ID tables must fit in 1 MiB. Lua has a 1 MiB heap and a 50,000 instruction budget per global section or hook dispatch. Keep step scripts short.

A runtime error cancels the pending Lua changes for that dispatch, disables Lua for the session and reports the error when the field is available. Earlier successful changes remain. Correct the script in Studio and rebuild. Reopen the game with the matching editor and runtime. Keep a backup before taking a save to an older build.

## UI Artwork

Open or create a project and choose **Presentation → UI Artwork**. The editor changes images in the game. For the launcher, use **HOME Menu banner & icon** separately.

1. Choose a group or search for a name such as **Fight**. The slot shows the exact PNG width and height. The checkerboard shows transparency. Click a part of the layout guide to jump to a mapped slot.
2. Choose **Export template** and edit that PNG in your drawing program. Keep its canvas size. **All templates** writes a ZIP with a slot index. Standalone provides original size guides without a game image. **Read Ruby templates** loads matching textures from your own compatible Omega Ruby Rev 2 image for this session. In standalone, the button then becomes **Fill from Ruby**. Confirm to fill only empty base slots. Existing images, lettering choices and optional selected states stay intact. You can still replace individual PNGs before saving.
3. Drop one PNG onto the open artwork window or choose **Import PNG**. A mismatched size, invalid file, fully transparent image or transparency in an opaque slot leaves the current selection intact. Each PNG can be up to 5 MiB. For a batch, keep the exported names and drop several edited PNGs together. The editor checks every slot before applying the batch.
4. In standalone, choose text color where available. Choose **Text • already in image** for buttons with baked-in text. HP, names, item counts and other dynamic values remain live. **Try example** applies a nine-image battle theme to the draft.
5. Choose **Save artwork**, then build a new CIA or .3ds. **Reset slot** and **Reset all** take effect on save. A project checkpoint includes the saved replacements. Keep projects, exports and builds containing original game art private. The editor does not need the source image to reopen a saved standalone theme.

### Project field pages

A standalone theme can include a 960 × 960 field atlas and a matching 3DS runtime. Import the theme using **Merge UI theme** in GitHub assets or **Import theme** in UI Artwork. Keep the project, exported themes and checkpoints private after import. **Reset all** removes the extension on save.

Studio accepts only the reviewed ARM program whose SHA-256 is pinned in the editor. It passes that program to makerom in the temporary build directory and checks the packaged program. It never executes it on the host or replaces the installed runtime. Projects with the extension continue to use that particular build until a reviewed update is imported. Cartridge imports use the compatible textures only.

| Shared texture | Exact PNG size | Standalone use |
| --- | --- | --- |
| Fight | 128 × 168 | Left half mirrored at the right edge |
| Fight lettering | 80 × 50 | Centered on the button |
| Bag and Party buttons | 128 × 64 each | Keep key details away from the outer 22 pixels |
| Run | 100 × 50 | Bottom center |
| Move panel | 190 × 60 | Fitted to the move grid |
| HP panel | 128 × 32 | Native size in single and double battles. Keep the Lv. and HP labels on the PNG |
| Party gauges | 80 × 10 HP and 100 × 10 EXP | Keep the labels and outlines. Live fills start at x 14 and x 18 |
| Type label | 50 × 20 | Move details |
| Party backgrounds | 400 × 240 and 320 × 240 | Upper and touch displays |
| Bag backgrounds | 400 × 240 and 320 × 210 | Upper display and lower panel below the header |

The battle HP fill is 48 × 4 pixels. It starts at (53, 13) on the player panel and (63, 18) on the opposing panel, measured from the top left. Leave room for live names and level numbers above it. Hordes keep the compact five-opponent layout. Draw the Pokédex title directly on its title PNG. The entry number appears separately.

Standalone has 93 slots. They use 87 distinct Omega Ruby textures and six extra selected states at the same dimensions. Unassigned selected states fall back to the regular replacement. In battle, press up for Fight, down for Run, left or right to move along the lower choices, then A. You can also tap a button. Open Party and press SELECT to view the trainer card. Its eight badge slots are decorative and have no unlock logic.

**Export theme** writes just your changes to a new `.mteui` file. **Import theme** merges compatible slots into your draft and reports how many it skipped. This lets you reuse the same PNGs across projects without touching unrelated slots. Standalone-only selection variants stay separate. Saved overrides live in `data/ui.mteui`. Keep the original game image and any source-derived templates private.

**New from 3DS** requires the original linked image. The window reads the supported layout archives. Choose **Shared slots** for the standalone matches, or search by texture name, layout name or slot ID. The ID includes the archive, entry, subfile and texture index. The same graphic can have multiple language variants. Entries marked **EN** are English variants of mapped layouts. Apply art to the specific variant you want. The game keeps its original layouts and input logic. During a build, MTE-OR re-encodes the PNG in the original texture format and verifies the rewritten archives in the new output. Luminance and alpha masks store only the indicated channels. Reduced-color and ETC textures can look different after encoding.

The guide shows approximate placement on the 400 × 240 and 320 × 240 displays with sample text. Source-only layouts have a single-texture inspection view. Standalone uses the same source PNG dimensions while fitting or tiling some images to its own controls. Check the built game in Azahar or on a 3DS to see the final result.

## HOME Menu banner and icons

1. Extract the complete Windows editor to a fresh folder. Run **Open-MTE-OR.cmd** and open or create a standalone project. Choose **Presentation → Game title** to set the title and publisher.
2. Choose **Presentation → HOME Menu banner & icon**. The editor starts with your existing launcher icon or the built-in flower tile. Both icon previews use the same 48 × 48 and 24 × 24 RGB565 layout as the Omega Ruby Rev 2 application icon.
3. Choose **48 × 48**, then **Import…** for PNG, JPEG or WebP artwork up to 4096 pixels per side and 16 MiB. **Fill frame** crops and **Fit inside** adds margins. Adjust zoom and X/Y position. The background color fills transparent icon pixels. Click or drag on the enlarged icon to paint. Right-click to sample a color. **Erase** reveals the image below your brush strokes. **Clear** removes the paint layer.
4. Check the **24 × 24** preview. It follows the larger icon automatically. Select it to paint corrections or import a separate picture. **Reset** discards the current size's import and edits, restoring the automatic image. Undo and redo apply to the current painting session. Switching sizes, importing or resetting starts a fresh undo history.
5. The banner generator uses your title and large icon on a pixel landscape. Change **Sky** to recolor it. **Import…** uses your own full banner. **Use title art** copies the current in-game title background assignment into the banner slot, where you can crop it separately. **Generate** returns to the automatic layout. Keep important details near the center. The preview shows the 256 × 128 artwork at twice its resolution. The 3DS HOME Menu controls final framing.
6. Sound defaults to silence. To use a jingle, add it under **Assets → Music & cries**, return to the HOME Menu editor and select it. **Play** previews the first 2.5 seconds or the entire clip if shorter. Longer clips fade out at the cutoff. The editor sends the mono project clip to both channels of a 24 kHz stereo banner sound. It checks the channel count, duration and samples before packaging.
7. Choose **Save settings** or press **Ctrl+S**. Both **Build → Build .cia…** and **Build → Build large .cia…** embed and verify the artwork. Rebuild the game after each edit. A checkpoint includes these settings and their source assets. Keep your installation ID to preserve access to existing saves.

**Export ZIP…** writes the current draft to a new archive with `banner.bnr`, `icon.smdh`, the three PNGs and `sound.wav`. Exporting a draft leaves the saved settings unchanged. Use this for review or handoff. Building a CIA takes care of packaging automatically.

The bundled [bannertool](https://github.com/Epicpkmn11/bannertool/releases/tag/v1.2.2) creates a static textured banner. The template uses the game's uppercase bitmap alphabet. Import your own lettering as artwork for other scripts, custom logos or exact typography. MTE-OR writes the original Unicode title and publisher into the icon metadata and encodes the two independently editable icon sizes. The in-game title screen and the **New from 3DS** workflow are separate.

## Find a tool

The same ten menus stay at the top of Studio in both project types. The row below shows the open project, current tool and build format. Hover over a disabled command to see what it needs. Press **Ctrl+O** to open a project and **Ctrl+S** to save the current tool. Use **Project → Save checkpoint** for a portable copy.

| Menu | Common tasks |
| --- | --- |
| Project | Create, open, save, back up, restore or close a project |
| World | Group zones, create maps, edit properties, link doors, place pins, paint terrain or sync cartridge maps |
| Events | Edit map events, NPC dialog and warps |
| Database | Edit Pokémon, Pokédex entries, abilities, natures, types and matchups. Standalone projects also have moves, trainers and items |
| Characters | Edit trainer animations, place NPCs or assign standalone player and rival artwork |
| Assets | Import music and cries, assign artwork or open the map tools for models and scenery |
| Presentation | Edit the game label, HOME Menu banner and icons, title screen and introduction |
| Game Settings | Change startup settings or reattach the original .3ds |
| Playtest | Validate project data and find the dual-screen test instructions |
| Build | Check standalone memory, build a standard or large .cia, build a cartridge .3ds, or find the last build |

In a cartridge project, choose **Game Settings → Select original .3ds** to reconnect the source. Map tools open a zone list with instructions for the selected task. Choose a zone and open it in Porymap3D. Save and close that separate window to return to Studio. Changes must finish syncing before you build.

## Edit trainer animations

Open **Characters → Trainer animations** in an MTE-OR project. Select a character and choose **Open Animation Studio**. The separate window uses Porymap3D’s timeline, joint picker and skeletal preview. Actions marked with a dot already have project assignments.

1. Select a slot. Press **Play** or drag the timeline. Pick a joint in the preview or choose it from the joint list.
2. Edit the current action or choose **New from this pose**. Add rotation or position offsets and press **Set key**. Key the endpoints to control the loop. Undo and redo apply to the current editing session.
3. To start from a file, choose **Import action** for a sampled Porymap3D .p3a or a matching .blend. Select your installed Blender 4.3 or later when prompted. Use trusted files and bake any drivers first. Blender runs in the background with script auto-execution disabled.
4. **Retime action** resamples to 30 fps. A 31-sample action spans one second, including both endpoints. **Match slot** uses the original duration on a cartridge. **Export .p3a** saves a portable copy of the resulting samples.
5. Choose **Assign to project** and confirm the destination slot. This saves the action immediately under animations/mte. You can assign several actions before closing the window. **Clear slot** restores the default. Reopening a saved slot starts a new edit from the baked samples. The undo history and key handles last until you switch actions.
6. Close Animation Studio, save a checkpoint, then rebuild the game. In Azahar, use both screens and a separate test save. The preview shows joint motion. Check the actual mesh, accessories, foot placement and timing in the game.

### New from 3DS

Attach the original Omega Ruby Rev 2 image under **Game Settings → Select original .3ds**. Choose **Overworld** or **Battle** and the trainer entry. For the male player try overworld entry 172, slot 3 for walking, or battle entry 27, slot 7 for the first partner send-out on Route 101. The same trainer can use different actions across scenes.

Only existing populated GF1 slots are assignable. Use a matching rig for the selected entry, including the same bone names, rest axes, units and hierarchy. The importer uses the target’s foot settings. Use 2–4,096 samples. Keep short actions close to the original length so camera, sound, equipment and event cues still line up. Replacing motion leaves those cues, facial tracks and the model unchanged.

Build a fresh .3ds. The builder combines assignments from both trainer archives with the other project edits. It checks the decoded poses, the changed containers, their compression and the untouched records. The original image stays read-only. Checkpoints can contain game-derived animation samples and should stay private. Opening Animation Studio from the separate Porymap3D map window still uses its independent mod workflow.

### Standalone

In **Assets → Game artwork**, assign a self-contained skinned GLB to the player or an NPC role and save. For an NPC, choose the same actor on the map event. In **Characters → Trainer animations**, select that role and open the studio. You can create a motion directly from the bind pose, select **GLB clips** for actions embedded in the model, or import another file. **GLB clips** appears when the model has eligible actions.

| Character | Slots and playback |
| --- | --- |
| Player | Idle loops while still. Walk and Run span two steps per cycle. Hold B on a map that allows running. Light Circle Pad pressure uses Sneak. Both Sneak and Run fall back to Walk, then Idle. |
| Player on a bike | Mach Bike and Acro Bike each play one pedal cycle per two tiles. Acro hop spans one trick. It falls back to Acro Bike. |
| Player on water | Surf loops at 30 samples per second, including when stopped. |
| Player fishing | Fishing cast plays once in 12 ticks. Fishing wait loops and Fishing bite spans the response window. The runtime supplies the rod and float. |
| Fishing on water | Assign Surf cast, Surf wait and Surf bite for a seated rider. A missing phase uses Surf wait, then the corresponding land action, then Fishing wait. |
| NPC | Idle loops on the map. Conversation plays while speaking to that event. Characters using the same role share its assignments. |
| Player and opposing trainer | Battle entrance plays once before commands. The longer action determines the duration. Press A, B or tap the lower screen to skip. |

For riding actions, animate the character in place. The runtime supplies the bike and board, banks the bike and lifts it during a hop. The imported model origin is 0.245 tiles above the ground on a bike and at deck level on the board. Unassigned riding slots use Idle or the base mesh. The built-in player has its own riding poses.

For a rig with hand attachment joints, keep the same names in the GLB and the actions.

* With both `BikeGripL` and `BikeGripR`, the compiler lines up their midpoint with the handlebars on each frame. This keeps a jump baked into a rider clip from lifting the rider twice. When both names are absent, it looks for the pair `LHandEX` and `RHandEX`.
* Use `FishingGrip` at the hand that holds the rod. The game follows that joint through casts, waiting and bites. Without it, the compiler uses `LHandEX` if available. Rigs with neither joint keep the original fixed grip.

Check the landing and the return to Surf in a fresh 3DS build. The animation preview shows the trainer alone.

Use one armature with 1–256 bones, up to four weights per vertex, and up to 12,288 triangles. Skin every visible mesh to the same armature. Export an upright model facing positive Z, with the feet at ground level. Apply object transforms before rigging. Keep movement in place. Use matching local bone transforms, scale and joint names for .blend and .p3a actions. The editor does not automatically retarget different rigs or solve external IK constraints.

A standalone action allows up to 301 samples at 30 fps (10 seconds). The clip picker reads up to 64 embedded bone animations of at most 10 seconds. Other actions can be shortened in Blender or Animation Studio. Both builds stream the weights and poses. Each bone adds 48 bytes per sample to the stored action. A clear slot falls back to the default model or another available movement clip. Rebuild as .cia to play the result.

Checkpoints include the assigned .p3a files and standalone GLBs. Keep source .blend projects under CustomAssets and use **Project → Asset backups** to preserve them.

## Build a connected world

A location is a folder for related maps. For example, put a town, the inside of its Pokémon Center and the upstairs room in the same location group. Each playable map has its own zone entry. Changing a group leaves the map IDs and travel links intact.

1. Choose **World → Zone Manager**. Select a map in the location tree. Search by a name or an exact ID such as **#6**. Select a connected map to follow its door.
2. Choose **New map**. Enter a name and size. Standalone uses tiles. New from 3DS uses 40 × 40 tile regions and takes the current map as a template. The workshop assigns new IDs and prepares the native resources. Omega Ruby allocates slots in blocks of four, so spare entries can appear after a new map.
3. To link the new map immediately, check **Add a two-way door**. For two existing maps use **Map Connections**. Pick the destination. Click a door position on each plan. Green marks open terrain, cyan shows existing doors and gold marks your selection. Leave one free tile directly below both doors. The plans show ground collision. Save checks the final coordinates, other events and shared resources. Use the numeric fields for exact tiles or a raised doorway. Save both ends together.
4. Choose **Map Properties**. Set the name, location group, indoor setting, weather, lighting, camera, battle scene and travel permissions. Save before following the buttons for music, wild encounters, events, tilesets or terrain.
5. Choose **World Map**, select a map in the tree and click where its pin should go. Lines show that map’s exits. Save the pin. Use **Ctrl+S** to save the current form and **Revert** to discard an unsaved change.

### Paint rooms, caves and dungeons

1. In **World → Zone Manager**, choose **New map** and set **Environment** to **Indoor** or **Cave / Dungeon**. For an existing map, select it and choose **Rooms & caves**. The same window opens from Maps & terrain. Environment in the painter changes the default wall and ambient brightness. Use Map Properties to change gameplay settings on an existing map.
2. Paint oak, tile, carpet or stone with **Brush** or **Rectangle**. Leave a tile around the floor for automatic walls, corners and trim. Draw partitions or openings and apply individual wall finishes. In caves, extend a tunnel with the dry tunnel brush. Water uses water movement, bridges are walkable and ledges are solid barriers. Use events for scripted jumps.
3. Choose furniture or cave formations from the themed palettes. Press **R** to rotate and adjust **X** and **Z** before placing. Each model occupies one tile. Wall fittings snap to a wall and face into the room. Place switches, then assign their actions using Events. Ambient brightness, lamps, torches, crystals and windows shade the generated geometry at compile time.
4. Right-click to erase the top layer. Alt-click samples a brush. Middle-drag pans, the wheel zooms and **F3** previews the layout. Use **Ctrl+Z** and **Ctrl+Shift+Z** for undo and redo. Drag with **Select area** and choose **Save area** to make a reusable `.mteroom` template. Clear **Include furniture** to save the structure alone. Load a template and click its top-left destination to replace that area. Events and exits stay in their original map.
5. Place a stair and leave the tile south of it clear. Save the source floor. In Zone Manager, **Add linked floor** finds the first free staircase, opens New map and proposes a matching return landing. Check the name and locations before **Create map**. For two existing floors use **Map Connections → Match unlinked stairs → Connect both ways**. Check heights for elevated doors. On a cartridge project compile the plans on both floors to include the stair models.

**Standalone** saves the plan in the map. **Apply to map** in Maps & terrain updates the draft. Save the map before building either CIA format. Both builds use the same room meshes, terrain and object budgets. The game cuts away scenery that obstructs the player. Ordinary terrain, elevation, custom tilesets, objects and event editing remain available.

**New from 3DS** saves editable plans under `layouts/zone-ID.mteroom`. **Save plan** keeps an editable copy. **Compile to zone** replaces the zone's terrain and scenery after confirmation, keeping its events. Select a same-size project `.p3l` as the read-only base to preserve an existing layout. **Blank region** starts the entire zone fresh. Save any manual edits to `Rooms-ID.p3l` under another name before recompiling. F3 in the room painter shows the plan alone. Inspect the combined layout in Design map. **Lower foreground walls** bakes short walls along the south edge of walkable areas. Fittings on those walls are hidden. Wait for sync before building the .3ds image or saving a checkpoint.

### View a painted map in 3D

- In standalone, choose **World → Maps & terrain** and press **F3** or click **3D view**. Drag to orbit, right-drag to pan, use the wheel to zoom and choose **Fit** to start over. Toggle event markers and painted walls. The view includes unsaved strokes and assigned brush meshes. Basic scenery and unassigned actors use simple shapes. Close the preview to resume painting.
- In New from 3DS, open a zone in the workshop. Use **Design map → Preview game model** or **F3**. Save the layout and compile it to the zone before closing the workshop. Use **World → Sync map changes** if a session was interrupted.

These are editing previews. Build a game and use both 3DS displays to check the final camera, lighting, events and collisions.

### What runs in the game

| Setting | Standalone | New from 3DS |
|---|---|---|
| Environment | Choose a lighting and camera preset and a battle backdrop. Weather affects the field, battles and evolution conditions. | Choose an existing camera and lighting source. Lighting edits separate shared area data. Indoor controls the skybox. Battle scenes, transitions and weather use the game's own settings. |
| Encounters | Choose fixed or step-based odds and a horde share. In Wild encounters, set species, levels and weights. | Open the selected map’s native encounter tables in the workshop. |
| Arrival and departure | Show a message, heal the party or combine both on a map change. | In Map Connections, add a sign-style message on a walkable tile near a door. It runs when stepped on from either direction. The warp itself can skip the landing tile. For an entrance message choose a tile the player walks across after landing. |
| Travel | Set cycling, running, Surf, Fly departure and landing, and the Escape Rope destination. A Fly landing must have been visited. | Set native cycling, running, Fly departure and Escape Rope permissions. Existing story requirements still apply. Disabling Surf blocks supported water tiles in this zone. Re-enable to restore unchanged tiles. Reapply the setting after painting new water. |
| Pins and landmarks | Pins appear on the lower screen. Evolution landmarks are active whole-map conditions. | Town map groups affect the native map. Free pin positions and landmark tags are project notes. The built-in evolution sites stay in place. Use the shortcuts to connect a route to the original areas. |

Both standalone CIA formats support **4,096 maps** with up to **256 × 256 cells** per map. The World Map shows 64 pins per page in project order. Zone Manager searches the whole project by name, group, ID or number. Enter `#4096` to find the last map in a full project. Use the destination search to link maps on different pages. You can reuse pin positions on different pages.

Keep your project and installation IDs when upgrading. Append maps and events to preserve their existing order in player saves. Back up the original save before updating. The game reads older saves and writes an expanded save once your project exceeds 64 maps. Earlier releases cannot read the expanded save. A project checkpoint contains the editable world and excludes player saves.

In standalone, open the lower-screen World Map with **Start** or tap its header. In a world with multiple pages, press **Up/Down** or tap **Prev/Next** to change pages. Use **Left/Right** or tap a pin to select a map. **Select** toggles the list of visited Fly stops. Pick a visited landing site. Use **A** to Fly, **X** for Escape Rope or **B** to go back. The game saves visited sites and the current bike.

| Travel | Controls |
| --- | --- |
| Mach Bike | **Start → Y**. Keep room to coast when you release the controls. Select the same bike again to walk. |
| Acro Bike | **Start → R**. Release to stop. Hold **B** to hop. Add a direction to hop forward, hop sideways or turn around in place. Hops respect walls, water and occupied cells. |
| Surf | Face an adjacent open water tile on a map that permits Surf. Choose **A → Surf** or **Start → L**. Tilt the Circle Pad lightly for slow travel. Steer onto passable dry land to dismount. |
| Fish | Face open water with a fishing table. Press **A**, then **X** if offered a choice at the shore. While surfing, press **A**. Choose a rod when more than one is available. |

At the shore, press **A** and use **Left / Right** or tap the arrows to choose a partner. Confirm **Surf** with **A**. The menu lists party members who know Surf (move 57). Projects without that move in the party can use any partner on maps that allow Surf. **Start → L** and event commands take the first eligible partner. Switching your battle lead leaves the current rider in place.

In the standalone Pokémon editor, **Copy Omega Ruby stats…** also sets **Surf pace** from the National number. Sharpedo (319) uses Fast. Wailmer (320), Kyogre (382) and other species use Standard. You can override the choice with Standard, Slow, Swift or Fast. Existing projects keep their settings until you copy or edit a record.

### Paint a bike route

Enable **Bicycle** in **Map Properties**. In **World → Maps & terrain**, use the detail brushes on clear land or a bridge. Each stroke replaces the previous detail on that tile. Keep events, spawns and warp destinations clear. Check the course with **F3**.

| Brush | How to ride |
| --- | --- |
| Rail N/S or Rail E/W | Enter along the beam on an Acro Bike. With two parallel rails one tile apart, press **B** and a side direction to jump across. Landing on a perpendicular beam turns the bike to follow it. Ride off before changing bikes. |
| Slope N, S, W or E | The arrows point uphill. Keep the bottom clear. Ride a Mach Bike up the arrows and keep steering until you reach the top. Approaching on foot or on an Acro Bike sends you sliding down. |

Rails and slopes have no random wild encounters. A save on a rail resumes on the Acro Bike. The game completes a slide before accepting menu input.

### Tune wild encounters in standalone

In **Map Properties → Wild encounters**, new maps start with **Raise the encounter chance with each step** enabled. Choose a curve for tall grass, cave floor and open water. The base chance begins at 1% when entering a habitat. In grass, for example, the first five steps give 1%, 4%, 7%, 10% and 13%. A battle on that grass protects the next two steps. The third step has a 4% base chance.

| Curve | Increase in percentage points | Base maximum | Safe steps after battle |
| --- | --- | --- | --- |
| Grass | 3 every step | 13% | 2 |
| Deep grass | 3 every step | 13% | 1 |
| Cave | 2 every 18 steps | 7% | 8 |
| Trail | 2 every 10 steps | 11% | 4 |
| Surf | 1 every 12 steps | 7% | 3 |

Changing habitat, leaving encounter tiles, changing maps or loading a save resets the counter. Cycling scales the chance to 80%. Surf uses 30% with normal input or 20% with a light Circle Pad tilt. Each calculation rounds down, so the first few steps can have zero chance. Rods use their own bite rolls.

Existing maps keep their fixed chance and three safe steps. Clear the checkbox to use a fixed rate on any map. Set the fixed rate to zero to turn off random encounters while keeping fishing available.

**Wild encounters** shows each row’s chance before lead ability effects. With step-based odds, grass and cave tables containing both ordinary and horde rows start with a 10% horde share. Change **Horde chance** in Map Properties. Singles and doubles share the balance. A habitat with only one pool uses it for all encounters.

**Apply Gen 6 weights** fills complete tables in row order. It leaves partial tables unchanged. A full land table has 12 rows, Surf has five, and each rod or separate horde pool has three. With a 10% horde share, the first of three horde rows has a 60% share of hordes, or 6% of that habitat’s encounters. Edit individual weights to customize the distribution.

Use **Abilities → Advanced rules** to add the Illuminate, Arena Trap and No Guard preset to double encounter odds, or the Stench, White Smoke and Quick Feet preset to halve them. Select **Cleanse Tag / Pure Incense** as an item’s held effect to use two thirds of the base rate in place of the ability adjustment. These rules apply to the lead partner.

### Choose which wild Pokémon appear

In standalone, open **Abilities → Advanced rules** and add a preset to the lead partner’s ability. **Generate a wild encounter** runs after a successful encounter or bite roll. Each rule rolls once for the whole group. A name alone does not activate a rule. You can combine a field preset with an existing battle rule.

| Preset | Chance | Effect |
| --- | ---: | --- |
| Static or Magnet Pull | 50% | Prefer Electric or Steel. Pick another project type to customize the effect. Each matching member gets one chance, including a matching secondary type. If none match, use the usual row weights. |
| Pressure, Hustle or Vital Spirit | 50% | Add five to a rolled level, up to the row maximum. A fixed level uses the highest possible level for that species in the same ordinary habitat. Hordes skip this boost. |
| Intimidate or Keen Eye | 50% | Skip a walking encounter if the strongest wild Pokémon is at least five levels below the lead. Fishing and Sweet Scent bypass this check and Repel. |
| Synchronize | 50% | Give every opponent the lead’s nature. Otherwise each species keeps its **Nature** setting. Choose **Random** for varied natures. |
| Compound Eyes | 100% | Improve ordinary common and rare item chances from 50% and 5% to 60% and 20%. |
| Cute Charm | 67% | Give eligible opponents the gender opposite the lead. Genderless and single-gender species keep their usual restrictions. |

In **Pokémon**, give **Common** and **Rare** the same item to guarantee it. An empty slot awards nothing. **Special** stays in the project for compatibility and has zero weight here. Hordes roll each member’s level and item separately. A horde has a 20% chance to select one member for its hidden ability if that species has one.

**DexNav** keeps the chosen species. It selects a matching row’s minimum level, or the highest minimum with an active level boost. Every fifth encounter has a bonus, with a 4% chance on other searches. The bonus adds ten levels, one potential star up to three and an egg move if available. The chain wraps after encounter 100. Search level improves the odds of extra traits. The generated partner keeps its traits from the preview through capture.

### Set up a standalone trainer

Open **Database → Trainers**, choose a trainer, and set **Trainer AI**. Each choice affects move selection. In a double battle the opponent also checks its partner when choosing a target.

| Setting | What to expect |
| --- | --- |
| Automatic | Basic, Strong and Expert scoring. Keeps the original project layout when no advanced battle features are used. |
| Random moves | All legal attacks start tied. Doubles still discourage friendly fire. |
| Basic | Discourages wasted turns such as healing at full HP or attacking an immune target. |
| Strong | Favors stronger hits on the same target, likely knockouts and some priority attacks. Combine with Basic. |
| Expert | Considers selected move effects, current HP and the opening turn. Combine with Basic, optionally with Strong. |
| Lenient | Favors opening damage, then sometimes backs off against a weakened target. Available alone or with Basic. |

To enable tactical switching in a simple singles project, select a specific profile or give a trainer a bag item. Add at least one reserve beyond the active lineup. A trainer can switch out of an ineffective matchup or escape a final Perish Song turn. Trapping and move locks still apply. The trainer may stay in even when a switch would help.

Choose HP or status medicine in **Bag slot 1** through **Bag slot 4**. Slots become available with at most 6, 4, 2 and 1 healthy or injured team members left, respectively. Fainted members do not count. The trainer considers HP medicine when the active partner has a quarter of its HP or less. A status cure must match the condition. Each slot supplies one use per battle. The two active members in a double battle share those slots. Held items and your starting inventory are separate.

### Test standalone gameplay with Omega Ruby terrain

The private gameplay check builds both standalone CIAs in a new folder. It uses all eleven Omega Ruby terrain slots and brings the field materials into battle. It keeps your map, events, character models and existing UI assignments. It fills missing UI images from your own game. Your original project and image stay untouched.

Start with a standalone trainer battle project with artwork assigned for the hero, trainers, starters and teams. From the extracted MTE-OR folder in Command Prompt, run the following command with your full paths.

```bat
Godot-CTR.console.exe --headless --path fieldkit --script res://mte/ctr_cli.gd -- gameplay-check "D:\Game\project.mteproj" "D:\Private\Run1" "D:\Games\Ruby.3ds"
```

Use a readable 2 GiB Omega Ruby Rev 2 image. You can also set `MTE_OR_RUBY_IMAGE`. The new folder contains a private test project plus `standard.cia` and `large.cia`. Boot each CIA in a separate Azahar profile and check both displays. Keep all these files private. To reuse the verified art without the image, leave the variable unset and run the command with `D:\Private\Run1\test\project.mteproj` and a new output folder. A missing or changed terrain brush stops the test. Normal authoring builds keep your own choices.

### Watercolor and ink

**Watercolor and ink** is the standalone default for player, NPC and partner GLBs, including static models and animated rigs. Rebuild an existing project to apply it to models without a saved style. No reimport is needed. Both CIA modes use the same default. Terrain, flat images and HOME Menu artwork keep their own rendering.

To use standard lighting on one model, open **Assets → Game artwork**, choose its assignment, uncheck **Watercolor and ink**, choose **Save settings** and rebuild. Your choice stays with the assignment across checkpoints and replacement GLBs. Older releases saved no setting when the box was unchecked. To keep standard lighting on those models, uncheck the box once in the updated editor and save.

Use a GLB with the finished paint in the embedded base colour texture, smooth vertex normals and consistent outward faces. Blender’s procedural nodes, brush pressure groups and Solidify modifier do not travel in a basic GLB. Leave any separate outline shell out of the export. The game preserves the painted lighting, applies its time and weather tint and draws the contour around the moving mesh. Inspect the introduction, idle camera and attacks on both displays in Azahar. The small editor and touch screen previews use a simplified outline.

### Test battle artwork

Open **Assets → Game artwork**. Assign a self-contained textured GLB to a partner and set its **Battle size** under **Database → Pokémon → Stats & abilities**. Check its entrance and position in both singles and doubles. Long tails and raised ears can change the framing.

For animated partners, export a GLB with a single armature, embedded textures and separate skeletal actions. Use up to 256 bones, four weights per vertex, 16 surfaces, 12,288 triangles and 10 seconds per action. Keep the GLB under 16 MiB. Bake constraints into joint tracks. Check that the first and last keys export at the intended times. The builder samples both endpoints at 30 Hz.

Select **Partner** and import the GLB. **Use battle animations** turns on for a new assignment with a rig and a recognized idle. Hover over the count to check the detected names. For a previously assigned model, enable the box manually. Save settings, rebuild the image and test both screens in Azahar. The editor thumbnail and menu portraits stay static. Clear the box to keep just the mesh.

| Action | Numbered GLB names | Plain names |
| --- | --- | --- |
| Required idle and optional alternate | `01_Idle_A`, `02_Idle_B` | Idle, Idle A, Idle B |
| Entrance | `04_Land_A`, `05_Land_B`, `06_Land_C`, `07_Entrance` | Land, Land A, Land B, Land C, Entrance |
| Physical attack | `09_Pounce`, `10_Double_Swipe`, `11_Physical_C` | Physical, Physical A, Physical B, Physical C |
| Special attack | `13_Charge`, `14_Tail_Surge`, `15_Special_C` | Special, Special A, Special B, Special C |
| Hit and knockout | `17_Damage`, `18_Faint` | Hit, Damage, Faint |

The number takes priority. The builder also accepts prefixes such as `Battle_009` and `00__09`. Keep one action per slot. Unrecognized names are ignored. A missing physical or special set uses the other set when available. Other gaps use idle and the regular stage effects. Both standalone builds stream battle poses on demand. Each sample costs 48 bytes per joint. Trim unused clips or bones if the build runs out of space.

Choose **Battle impact / Physical** or **Battle impact / Special** to try a transparent image when a hit lands. Start with a square 64 × 64 PNG. The build limits the longest side to 96 pixels and keeps 16 alpha levels. The game tints each impact by move type and places it on each struck target. **Use default** restores the built-in sparks. The two slots affect all moves in their category. They do not import a particle script, animation timeline or camera track.

### Set up fishing in standalone

In **Wild encounters**, add rows for **Old Rod**, **Good Rod** or **Super Rod**. Each rod has its own species, level ranges and relative weights. For example, two Good Rod rows with weights 3 and 1 give the first species three chances in four. The other rods are unaffected. Existing Fishing rows become Old Rod rows. A map offers only rods with entries. A single rod casts automatically. No inventory item is required.

Face open water and choose Fish. Use **Up / Down** and **A**, or tap a rod. Wait for **A bite!**, then press **A** or tap before the bar empties. The wait varies from one to four seconds after the cast. The shortest response window is about a third of a second. Rocks or banks beside the float improve the chance of a bite, as do the hours from 04:00 to 10:59 and 18:00 to 19:59 on the console clock.

In the standalone ability editor, add the **Suction Cups / Sticky Hold** preset to the lead partner’s ability to double the bite rate. **Roll a fishing bite** affects fishing alone. A rate of 100% keeps the usual odds, 0% prevents bites and 200% doubles the odds up to a guaranteed bite.

Hook another encounter from the same spot to extend the chain. You can change rods or run from the battle. Each previous hook gives the next primary encounter two extra shiny checks, up to 40 extra checks. Moving to another tile, missing a bite, reeling too soon, canceling a cast or reloading clears the chain.

## Add a cry or music

Open **Assets → Music & cries**. Select **+ Add music** or **+ Add cry**, then choose a WAV, MP3, Ogg Vorbis, BCWAV or BCSTM recording. Nintendo files must use little-endian DSP ADPCM and one or two channels. Import converts to 24 kHz mono. Use a recording under 64 MiB and at most ten minutes long.

1. Choose **Preview** to hear the library sound. Adjust pitch in semitones, speed, volume, loop start and end in seconds, or the fade time. Zero for the loop end means the end of the clip.
2. **Save edits** affects every use of that entry. Use **Save as copy** before making a variation. Search by name or category to reuse any recording.
3. Under **Where it plays**, choose the target. **Assign selected** saves the sound settings and the assignment. **Listen** plays the current assignment. **Restore original** removes the assignment and keeps the imported sound available.
4. Choose **Database → Pokémon → Cries** to open directly on a saved Pokémon or form. The Pokédex remains separate.

The project keeps its own recordings. Include the audio folder and data/audio.json when moving a project manually. A checkpoint includes the audio. The uncompressed total can reach 1.5 GiB for standalone projects and 256 MiB for other projects. Use **Project → Asset backups** for larger projects. Project audio is private to the project and its backups.

### Standalone

- **World → Map music** sets the default theme, day (6 am to 6 pm), night, cycling, surfing and wild battle music. Time is checked when choosing the map theme. Set **Keep previous music** on a destination for seamless transitions.
- **Events → Audio commands** attaches one action to a saved map event. Play, stop, fade in, fade out, pause, resume or restore the map theme. A fanfare, effect or cry plays once over the music. Start cycling selects the Mach Bike. Start surfing requires open water ahead. Walk dismounts on land. Each change also selects the matching theme. A fade command uses one second if no fade is set.
- **Database → Trainer themes** has encounter, battle, victory and defeat music for each trainer. An assigned cry plays on entry to battle, partner changes and evolution.

Use **+ Add music**, **+ Add cry**, **+ Add effect** or **+ Add fanfare**. Select one or more files in the dialog. The library shows used and available slots in each category. The first free slot is assigned automatically for each import, copy or category change. Reusing an entry on several maps takes one slot.

| Standalone bank | Slots |
| --- | ---: |
| Music | 2,048 |
| Cries | 4,096 |
| Sound effects | 4,096 |
| Fanfares | 1,024 |

These are library capacities. The standalone species database supports 1,200 records including forms. Use extra cries in event commands or keep variations in the library. Music, a cry, a fanfare and an effect can play together. A new sound on the same channel replaces the current one.

Use **Remove unused…** to free the selected slot. Replace or restore its assignments first. The recording stays in the project folder. Other entries keep their slots. Older standalone libraries get slots when opened. The first audio save writes the updated format, so keep a checkpoint if you need to return to a previous editor.

The standard dual-screen CIA stores up to 1 GiB of assigned compressed audio separately from the 20 MiB resident world. Standard builds convert the project WAVs to 24 kHz mono IMA ADPCM, about one quarter of the PCM size for music. The game streams small blocks as needed. Copies with identical audio edits share the same stream even with different loop points or fades. Project WAVs remain available for editing.

For standalone playback put your own DSP firmware at `/3ds/dspfirm.cdc` on the system or Azahar SD card. With a verified Rev 2 image attached in a cartridge project, **Assets → Music & cries → Set up SD audio** can copy it to the SD card root you select. Existing firmware stays intact. No firmware ships in the editor. The game shows a warning and continues silently when audio initialization fails.

### New from 3DS

- The cartridge library still holds 1,024 entries. Attach the original unencrypted Omega Ruby Rev 2 image. Use **Preview original** or **Make editable copy** to bring an existing sound into the library. To copy a cry, leave the destination selected and search the original sounds for the donor.
- **World → Map music** assigns an imported song to a map using a free slot. Assigning that same song to another map reuses the slot. **Use on map** also lets you pick a built-in track. To free a slot, restore any maps that use it and then restore the slot.
- There are 27 additional streams backed by previously silent music IDs. The editor reserves silence used by startup and stock maps. Custom scripts calling another formerly silent ID may now play music. A named slot changes a shared theme throughout the game. **Shared event music** and **Shared trainer themes** change existing themes. Per-event playback commands, per-trainer rules and time-based map overrides are standalone features.
- Each assigned cry appends a separate wave and updates the selected cry record. There are 824 addressable Pokémon and form records. Keldeo's alternate form shares its base cry. Keep each cry at or below 2.83 seconds. The game still applies its native performance effects.
- Cartridge builds accept up to 160 MiB of assigned PCM, subject to available card space. The original image is read-only. Build to a new filename and check the specific scene in Azahar with both screens visible.

## Edit battle rules

Choose **Database → Abilities**, **Natures**, **Types** or **Type chart**. Press **Ctrl+S** to save the current entry or all pending chart cells. **Revert** discards unsaved edits. Renaming an entry keeps its ID and updates the names shown in the other editors.

| Editor | Standalone | New from 3DS (Omega Ruby Rev 2) |
| --- | --- | --- |
| Abilities | Add or duplicate up to 2,048 entries. Combine a passive effect with up to eight triggered rules. The description is an editor note. | Edit the English name and description of any of the 191 ability IDs. Each ID keeps its original effect. |
| Natures | Start with 25 natures and expand to 256. Choose a raised stat and a different lowered stat, or select Neutral. | Edit the English names and stat modifiers of the 25 original slots. Flavor preferences stay tied to the original slots. |
| Types | Expand from 18 to 64. New types start neutral in both directions. Select them in Pokémon, Moves and evolution conditions. | Rename the 18 English type labels. Existing type icons and special rules stay attached to their IDs. |
| Type chart | Edit every attacking and defending pair, including new types. | Edit all 324 matchups in the original battle table. |

[Build advanced abilities](../fieldkit/mte/README.md#advanced-abilities-in-standalone-projects) with the visual rule editor or the matching rule language.

**Try a new type in standalone.** Add Sound in **Types** and save it. In **Type chart**, set Attack to Sound and Defense to Water, choose **2×** and save. Assign Sound to a move under **Moves**. To make a particular Pokémon immune, add an ability with **Ignore damage of a type** and select Sound. Assign it under **Pokémon → Stats & abilities** and select that slot as active.

- The chart reads across each attacking row. Choose a cell and a damage multiplier, or double-click to cycle through 0×, ½×, 1× and 2×. Arrow keys move the selection and Space cycles the multiplier. The reverse matchup is independent. A dual-type target multiplies both values. **Reset chart** restores the standard matchups and makes custom types neutral. Save to keep the reset.
- Natures raise one stat by 10% and lower another by 10%, rounding down. HP is unchanged. Standalone partners default to the first nature (Hardy in a new project) and their primary ability. Choose a fixed nature or **Random**, and choose a fixed ability slot or **Random regular** for each species. The game remembers each partner’s nature and slot. If an evolution has no matching slot it uses its primary ability.
- Standalone abilities can boost damage of a type, boost it at one-third HP or less, reduce or prevent damage of a type, raise a stat, prevent a condition or block critical hits. Earlier standalone projects keep their ability names and start with **No effect**. Choose the desired behavior in **Abilities**.
- Use **Playtest → Validate project**, then build with the matching editor and runtime. Open the standalone party screen with **L** to see names and stats. Cartridge projects require the original image and matching MapWorkshop. Test modified images in a separate Azahar profile.

## Edit Pokémon

Open or create a project. For an existing project made with **New from 3DS**, attach the original image first. Choose **Pokémon** to edit stats, types, abilities, breeding, move lists and evolution paths. Choose **Pokédex** to edit entries, classification and measurements independently. Save one Pokémon before switching to another.

In **Evolutions**, choose **+ Add evolution**, then select the target, method and requirement. To add another way to evolve, use a second row. For a level-based evolution, choose **Level up** and set the level. Choose **Save Pokémon** when finished.

An Omega Ruby build includes your saved edits. Standalone games now execute evolution rules. Choose **Custom evolution** for multiple requirements. Use **X** in the Bag to give or take a held item, or **A** to use a Linking Cord. Breeding, machine and tutor teaching and the Pokédex screen remain unavailable in standalone games. See [the editor guide](fieldkit/mte/README.md#edit-pokémon-and-pokédex-entries) for all eight tabs and the limits of each project type.

## Open a saved project

Choose **Open project** and select `project.mteproj`. Select **Open project only** to use the local files. To fill in missing artwork, layouts or source files, use **Add backup ZIPs…** and select one part of each matching set. Keep the numbered parts together. Choose **Open with backups**. Local files stay in place and the first listed backup supplies each missing file.

If you have only the project file, choose one matching backup and **Recover and open**. To restore an entire snapshot in a new folder, use **Asset backups… → Restore from ZIP**.

## Take your project and custom assets with you

1. Save your settings, records and maps. Close Porymap3D and wait for map sync. In Studio, choose **Asset backups… → Back up project**.
2. Studio includes the editable project, saved map edits, project artwork and supported files under `CustomAssets`. Choose **Add folder…** for external Blender or OBJ originals, materials and textures. Use **Add files…** for individual assets.
3. Choose **Create ZIPs…** and name a new folder outside your working project. The default is 200 MB per ZIP. Wait for **Verified**, then choose **Open folder**. Copy every numbered ZIP to your backup location. Keep the set private.
4. To resume, choose **Asset backups… → Restore from ZIP → Choose a ZIP…** on the home screen. Keep the ZIPs together, select any one, and name a new project folder. Studio opens the restored copy. Extra originals are under `CustomAssets`. For a cartridge project, reattach the same original image with **Select original .3ds**.

This is a local export. Store the ZIPs somewhere safe before removing an old workspace. Save the editor, original ROM and player saves separately. The [backup guide](fieldkit/mte/README.md#asset-backups) lists supported files and recovery steps.

## Start a game without a ROM

Extract the editor into a fresh folder and run **Open-MTE-OR.cmd**. Choose **Project → New standalone** for a blank map and editable records. Open **Game Settings → General** to choose your title and **Assets → Game artwork** to assign artwork. Choose **Database** for Pokémon, Pokédex and other records. Paint terrain in **World → Maps & terrain** and place NPCs and exits through **Events**. Save your changes, then choose **Build → Build .cia…**. Install the test build in Azahar and show both screens.

To edit a sample, use **Restore checkpoint** with its .mtepack file. A restored project keeps its title ID. Choose **Change installation ID…** if you want a separate installation. The [Studio guide](fieldkit/mte/README.md#build-a-standalone-game) covers asset formats, controls and limits. The upper screen renders maps and battles in 3D. Assign models for solid characters and terrain. PNG and JPEG artwork stays flat. The lower screen shows the map, portraits and touch controls.

Hold L or R to rotate the view or drag across the map. Tap the portrait to cycle camera angles. On maps with encounters, press Select to open DexNav. Press L and R together to reset north. Short taps on L and R open the party and bag. Hold B while moving to run. In battle choose Fight, Bag, Party or Run. Use B to return from move selection. Page through items with L and R. In Party, press X to toggle Exp. Share or Y to browse the field guide. Back up your save before updating an installation.

### Check standalone memory

Save the project and open **Build → Memory Usage Monitor…**. It compiles a report without writing a CIA. Hover over a size for its exact byte count. Reopen the monitor after saving changes.

| View | What to look for |
| --- | --- |
| Overview | The **20 MiB** resident budget covers the project header, database, battle rules, evolution conditions, map settings, event references and asset and audio indexes. The bar turns amber at 85% and red above the limit. |
| Maps | The largest caches appear first. A page holds the tile grid, collision, event details, dialog and encounters. The cache includes the current page and up to two distinct destinations in warp order, plus 48 bytes per decoded event on those maps. Art shows stored bytes. Textures and skin weights show active field memory. |
| Build sizes | Compare compressed audio with PCM and see how much data each build streams. The estimates exclude the executable, HOME Menu artwork and sound, packaging and alignment. |

Both builds discard distant maps. Other doors, fast travel and loading a save fetch destinations on demand. Only the current area's scenery and actors need field graphics. The game reuses shared models, releases unused textures and weights, and reads animation poses in groups of up to eight frames. For a map over the triangle budget, simplify its heaviest models or the largest battle partners.

The report estimates the game's working data from the saved project. The engine also needs space for code, graphics buffers, audio playback and other runtime allocations. The monitor does not measure live emulator RAM.

### Build a standalone CIA over 4 GiB

1. Open a standalone project and save your edits. Choose **Build → Build large .cia… (over 4 GiB)**.
2. Pick a new filename on a drive with enough space for the game and temporary files. Use NTFS or exFAT on Windows. FAT32 cannot hold one file of 4 GiB or more.
3. Wait for packaging and verification to finish. Install the **entire .cia** in Azahar and use a dual-screen layout. Back up your save or test in a separate profile. Both build options use the same title ID.

The file grows with assigned content. Small projects stay small. The large option streams up to **16 GiB combined** of map pages, art, meshes, weights, poses and 24 kHz mono 16-bit PCM sound. PCM can take about four times the space of the standard compressed audio. The ROM includes the assigned game assets. Keep a separate backup of the editable project, especially above the 1.5 GiB standalone checkpoint limit.

The standard build supports up to **1.5 GiB** of streamed data, including up to 1 GiB of compressed audio. Both modes allow 255 field and title graphics plus the separate partner library. Each map’s active meshes and the seven largest partner meshes must fit within 100,000 triangles combined. Individual model and clip limits still apply.

Use **Build → Build .cia…** for the standard compressed build. **New from 3DS** keeps its existing cartridge limits. Large CIAs are unsigned homebrew for Azahar. Hardware installation is unverified.

### Standalone encounters

In **Wild encounters**, give each row a habitat. Tall grass, cave floor, surfing and each fishing rod use separate weights. Paint water and face it from the shore. Press A to choose Surf or Fish when both are available. After casting, press A or tap when the bite appears.

Use **Database → Moves** for move effects, accuracy and evasion stages, recoil and drain. **Database → Items** includes capture rules, medicine, held effects and Repel. Add items to the starting inventory, a pickup or the shop. **Database → Pokémon → Copy Omega Ruby stats…** can read one battle profile from a local Rev 2 image. Review the draft and save the species before rebuilding. The image is optional and stays outside the project.

Choose **Double battle** under **Trainers** or choose a group size per row in **Wild encounters**. A horde can contain four of one species and a different fifth member. Set a separate battle form in **Pokémon** and press Y in Fight for Mega Evolution. In **Moves**, choose **Import moves…** to add missing standalone move records from your own Rev 2 image. See [group encounters, move rules and controls](../fieldkit/mte/README.md#double-battles-hordes-and-search).

## Nintendo 3DS cartridge projects

The Windows package contains the editor and map authoring tools. Its only game output is a Nintendo 3DS image. Extract the new editor to a fresh folder to keep older desktop game files out of it. Open the previous source project or restore its checkpoint and reattach the original image. The game and your existing save data do not need conversion.

After building, open the resulting .3ds in Azahar in a separate profile. Show both the upper game screen and lower touch screen together. Use that session to check gameplay and capture screenshots or recordings. F3 checks the geometry in the editor. It does not run game logic.

## Start from a 3DS image on Windows

1. Extract the entire MTE-OR folder to a writable location. Launch **Open-MTE-OR.cmd**. The first launch imports the Godot project. Keep the Windows x64 Java runtime, app and launcher together under MapWorkshop.
2. Choose **New from 3DS** and supply your own unencrypted, complete 2 GiB Omega Ruby Rev 2 image (CTR-P-ECRA). You can select a ZIP or the first .zip.001 part if the first file is a .3ds or .cci. Keep all parts together. Choose a new project folder outside the installation. Allow about 1 GiB for the working files, 2 GiB per build and another 2 GiB if extracting an image.
3. To resume, use **Open project** with project.mteproj or **Restore checkpoint** with a .mtepack and a new folder. Use **Select original .3ds** to attach the matching original. A rebuilt card has a different fingerprint.
4. Open **World → Maps & terrain**. Search for a location or an exact zone such as **#6**. Double-click the row or choose **Open map & events**. The first visit extracts a working copy from the verified source.
5. Start from a template with **New Map**. Choose blank or copied regions, set the name and dimensions and optionally connect both ends of a doorway. A 2 × 2 grid gives you 80 × 80 tiles. The first new zone is #536. The game needs a multiple of four zones, so #537–539 are editable spare slots. Use **Added maps** to find them.
6. Use **Terrain** for a local adjustment. Use **Design map** for a complete region or a rectangular map. Save the editable .p3l directly in the suggested layouts folder. **Preview game model** (F3) requires OpenGL 2. **Compile to zone** replaces geometry, movement, collision and props for the target. Check entrances, heights, event positions and material warnings. Choose **Skip** for door wiring if you want to keep existing connections.
7. Open **Events** to place a person, object, trigger or warp independently. For dialog, select the NPC, choose **Commands**, add **Show text**, then **Compile & assign**. Check map properties and encounter tables separately. Use **Save**, close the Porymap3D window and wait for the sync result in Studio.
8. Choose **Save checkpoint** to preserve an editable copy. Use **Build → Build .3ds…** with a new filename. Start the resulting image in an isolated emulator profile with no conflicting mods or patches. The game retains its title ID and can see an existing save in the same profile.

To practice independently, open MapWorkshop/Porymap3D.exe. Launch through MTE-OR for automatic project sync. See MapWorkshop/QUICKSTART.md for the detailed Porymap3D controls.

### Paint a terrain library

1. In a standalone project, open **Assets → Game artwork → Import terrain…**. Choose a .mtetiles file, a named Blender scene or an OBJ with its materials. For a library you already imported, select it under **Tile libraries** and choose **Add terrain to palette**.
2. Choose **Save settings**, then open **World → Maps & terrain**. Use **Find terrain** to search by name or ground type. Each walkable single-cell ground brush gets its own swatch. Water gets a swatch with its usual Surf rules. The six shared ground slots and five detail slots keep their assignments. Use **Assign selected object** for a shared slot, including trees, rocks and tall grass.
3. For a complete road set such as Kanto Roads, turn on **Auto borders** and select **01 Dirt Road**. Drag for a lane, paint a rectangle for a broad road, or use Fill on a connected area. Paint **00 Spring Grass** over a road to cut it back. The eraser restores the underlying ground. Undo reverses a stroke and all the border changes it made.
4. Turn off **Auto borders** for exact placement. A later automatic stroke can reconnect nearby pieces. To remove a library from the palette, repaint its remaining cells on every map first.

Roads connect to other road brushes in the same library. The editor recognizes the complete set of 47 named PATH brushes listed in `addons/map_painter/road_masks.txt` in the editor files. Brush order and file name do not matter. Missing or duplicate names leave the set available for manual painting. The editor checks all eight neighbors. Diagonals affect inside corners only when both adjacent sides connect.

Standalone supports up to 256 extra swatches per ground type. Only painted variants count toward the build's limit of 255 field and title graphics, which includes the eleven shared slots. Check **Build → Memory Usage Monitor…** before building a large map.

In **New from 3DS**, open **Design map → Blender / OBJ…** and select your library. Use **Auto borders** in **Terrain** to paint the same roads across region boundaries. Right-click samples a tile in this editor. Paint grass to remove a road. Save the layout, then choose **Compile to zone**.

### Standalone scenery objects

Both **Build .cia** and **Build large .cia** support a library of 4,096 scenery models per project, a palette of 256 models per map and 1,024 interactive events per map. Place the same model as many times as there is room for its footprint. A 256 × 256 map has room for 65,536 single-tile placements before allowing for play space.

1. Open **Assets → Game artwork → Import objects…**. Choose a static GLB or import the scenery brushes from a .mtetiles, .blend or .obj library. Use **Add selected object** to add one library brush. Set defaults in **Manage object library…**, then choose **Save settings**.
2. Open **World → Maps & terrain → Objects → Choose objects…**. Add a model to this map. Set its width and depth independently from **1 to 64 tiles**. Use **Block full footprint** for solid scenery. Each map keeps its settings when you change library defaults.
3. For an arch or courtyard, choose **Edit collision…**. Start with **Open all** and drag to paint red walls. Right-drag to open a doorway. Green cells keep the travel rules of the ground underneath, including water. Choose **Use mask**, then apply the palette. Editing collision affects every copy of that model on this map. You can also set a default mask in the library.
4. Click or drag to place from the upper-left tile. Alt-click samples a model. Right-click any part of a footprint to erase it. Undo reverses one drag. Use **F3** for the 3D view. Terrain, existing details and events remain independent. Changing the underlying ground still changes travel rules.
5. Keep the full rectangle inside the map and clear of other scenery footprints. Keep blocked cells off spawns, events, warp landings and bike tracks. A door event can sit on an open cell within the footprint. Erase all copies on a map before resizing a model or removing it from the palette. Remove the model from all palettes before deleting it from the library.
5. Choose **Check map**, save, then open **Build → Memory Usage Monitor…**. Only placed models are packed. The active map reuses matching textures. Scenery uses its own model slots, separate from the 255 field and title graphics. Maps with scenery allow 16 MiB of active textures including battle partners. The 100,000-triangle and 20 MiB resident budgets still apply.

## Make a tileset from a Blender scene or OBJ

Open a source-backed project and choose **World → Maps & terrain → Open map & events → Design map → Blender / OBJ…**. Pick a trusted .blend, .obj or .mtetiles file. On Windows, point the first conversion at your installed blender.exe. Blender 4.3.2 was used for testing. The converter runs Blender in the background with automatic script execution disabled. For headless use, put Blender on PATH or set MTE_BLENDER to the full path of its executable. A converted .mtetiles file and a restored checkpoint work without Blender.

1. Make a library of separate static assets. Place one tile, tree or building in each named object. The importer normalizes the positions. An entire town joined into one mesh becomes one asset. In Blender, parent components to a mesh or to an Empty with mte_name or mte_role to combine them into one brush. Set mte_ignore on helpers. The importer skips cameras, lights and objects hidden from render.
2. For OBJ, use one named object per brush or separate named groups in a single object. Use the standard Blender OBJ axis settings (Y up, −Z forward). Keep the .mtl and images with the .obj. Export UVs and materials. Example names are Daisy_Meadow, Honeybrick_Path, Azure_Water, Cedar_Boardwalk, Citrus_Pine_Tree and Pink_Flower. Prefix ambiguous names with Tile_ or Prop_. OBJ loses Blender custom properties and collections.
3. Use a flat opaque base colour or a single opaque image connected to Base Color with UVs inside the 0–1 square. Pack the images or keep them accessible. Bake procedural materials first. Light, transparency, animation and shader graphs are outside the static brush format. Each material uses a 60 × 60 image with two pixels of padding per side. A set supports 64 materials, 128 brushes, up to 4,096 triangles per brush and 32,768 per set.
4. Review the names, thumbnails, movement and footprints in the import result. Use **Terrain** for ground and **Objects** for scenery. Right-click samples a tile. Use **Tileset…** to hide brushes or copy another palette in the same project. Save the layout inside layouts, use F3 to preview the native geometry, then **Compile to zone**. Place NPCs, triggers, warps and dialog separately in **Events**.

For painted PNG or JPEG textures, set **Color Space** on the Blender image to **sRGB**. Studio and Map Workshop preserve the encoded colors when converting Blender and OBJ brushes. Linear images and flat material colors still receive one sRGB conversion. To update a washed-out library, import the original scene or OBJ again and reassign the new brushes. Existing .mtetiles files retain their baked colors.

### How the importer decides

Blender properties take priority. Next come explicit name prefixes, collection names such as Terrain or Props, then ordinary names and the shape of the evaluated mesh. Unclassified low flat meshes default to grass. Taller meshes default to props. Flowers, decorations and decals allow passage. Other props block their full rectangular footprint. One Blender unit equals one game tile by default. Terrain fits one cell. Props keep their proportions and use the next whole number of tiles along each axis.

| Optional Blender property | Where to put it | Meaning |
| --- | --- | --- |
| mte_tile_size | Scene | Positive number of Blender units per tile |
| mte_role | Root object | AUTO, TERRAIN or OBJECT |
| mte_behavior | Root object | GRASS, PATH, TALL_GRASS, SAND, WATER, WALKWAY, ROCK, INDOOR or OBJECT |
| mte_solid | Root object | Boolean that blocks or allows passage through a prop |
| mte_width, mte_depth | Root object | Integer footprint dimensions from 1 to 64 cells for standalone scenery or 1 to 16 for New from 3DS |
| mte_name, mte_ignore | Object | Custom label or Boolean exclusion flag |

The native compiler batches the geometry into one mesh and material per used tileset per region, with a limit of 20,000 imported triangles from a set in each 40 × 40 region. It preserves the selected movement type and the underlying walkable surface. Small terrain relief is cosmetic. Use the height, stairs and event tools for functional changes. Place props on level ground entirely inside one region. Keep the doorway and its approach free. Use the original water brush if you want the game's animated texture.

### Try the Millbrook sample

In the separate sample ZIP, import any one of Millbrook.obj, Millbrook.blend or Millbrook.mtetiles. Each supplies four ground brushes and four props. Importing both source formats can add two sets of brushes. For a ready-painted example, restore MTE-OR-Millbrook.mtepack to a fresh directory, attach the original and open **#536 → Design map → Open → Millbrook.p3l**. This checkpoint uses the OBJ conversion in a copy of Cedar Run. The location name and its local greeting are unchanged. The original Cedar.p3l is included for comparison. The windmill is static scenery. The entrance below returns to Littleroot.

## Cedar Run test map

If you have the separate MTE-OR-Cedar-Run.mtepack, restore it as above and search for **#536**. The editable design is layouts/Cedar.p3l. The example includes a river crossing, elevated ground, stairs, a house, scenery and a local greeting. It is a test area with a single return warp. The house and sign serve as landmarks.

In Littleroot Town (#6), approach tile (98, 173) from (98, 174) by walking north. The test entrance is an unmarked tile on the grass between the two houses, just above the lab. In Cedar Run, walk north from the arrival tile (41, 41) to return. Walk left a step and speak to the person beside the path to test the local dialog. Use a separate save. A save inside a new zone needs a build containing that zone.

## What changed

| Workflow | Previously in the Omega Ruby target | MTE-OR with MapWorkshop |
| --- | --- | --- |
| Find a map | Cartridge label and species controls only | Search original and added zones by ID or name, with area and matrix IDs |
| Design terrain | The painter was available in the Bellshore demo | Native movement brushes, layers, undo, redo, sample, rectangle, fill, terrain, height, slopes and stairs |
| Edit scenery | No native object layer | Searchable catalog, footprint checks, per-map palette, independent event placement and model preview |
| Add locations | Fixed retail table | Blank or cloned maps, private resources, paired entrances and expanded zone and script support |
| Edit events | No native event authoring in Studio | NPCs, warps, triggers, objects, command sequences, scripts, map properties and encounters |
| Save and build | Plan and fingerprint | Layouts and palettes, verified changes, native card rebuild and the separate Porymap3D mod export option |

**Design map → Tileset…** selects terrain brushes and catalog objects for the current zone. Use **Copy from…** to reuse another zone’s .p3t selection. Changing a palette leaves placed content intact. The .p3t file lists native brushes and imported libraries. Conversions are stored as immutable, checksum-verified .mtetiles files. Importing a changed asset library leaves existing placements intact. Select the updated brushes and repaint where needed.

Designs can span up to 8 × 8 regions. An object must fit inside one region. Whole-map compilation requires a matching rectangular matrix. A layout file alone does not change a game. Compiling the design and syncing the workspace does. The game has finite area IDs, memory, location names and script space. Check the editor’s review before allocating new maps.

## Storage and recovery

- MapWork holds local game files, the executable, pristine snapshots and the workspace. Keep the project private. Do not move or edit its files with the window open.
- A checkpoint includes the plan, manifest, optional data/field.mted and .p3l, .p3t and .mtetiles files saved directly under layouts. It excludes source .blend and .obj files. Choose **Asset backups…** to include those originals alongside your editable project. It omits the original image, extracted game tree, executable, save and machine paths. Map changes can contain game-derived data. Keep these checkpoints private. The limits are 64 MiB per file, 256 MiB total and 4,096 entries.
- If the editor closes unexpectedly, open **World → Sync map changes**. Pending changes block builds, checkpoints and asset backups until sync completes. If an extraction is damaged, back up the whole project first. Restore a checked checkpoint into a fresh directory and reattach the original.
- For an expanded map table the builder regenerates the matching executable changes from the original code and new table. It repacks archives in a temporary copy, updates file locations and integrity tables and preserves secondary partitions. Do not layer the same changes over the rebuilt image. Modified cards are unsigned and intended for emulator testing.
- Trainer actions assigned through Characters are included in project checkpoints. Separate LayeredFS exports from the map window remain outside them.

## Build from source

For Windows packaging install MinGW-w64 for x86-64 on the build host. The build uses `x86_64-w64-mingw32-gcc` and `x86_64-w64-mingw32-g++` by default. Override `WIN_CC` and `WIN_CXX` for other MinGW toolchain locations. The editor ships the Lua checker beside its game runtime.

From misc/ctr, install Arm GNU Embedded with newlib and C++ headers, a host C compiler and C++17 compiler, Make, Git, curl, sha256sum and tar for the standalone game. Use Python 3.10+ and a full JDK 17 or 21 with java on PATH. Supply the original Porymap3D-0.5-Windows-x64.zip, Godot-CTR-0.3-Windows-x64.zip and [bannertool.zip](https://github.com/Epicpkmn11/bannertool/releases/download/v1.2.2/bannertool.zip) packages. The script checks the SHA-256 values pinned in build.py. It patches the bundled Java sources, compiles the companion for Java 17 and retains the original sources, licenses and notices. No game files are required for packaging.

```sh
make -j2 -C standalone all build/mte-lua.exe
python3 mapwork/build.py Porymap3D-0.5-Windows-x64.zip --godot Godot-CTR-0.3-Windows-x64.zip --bannertool bannertool.zip --windows-editor MTE-OR-3DS-Editor-Windows-x64.zip
```

For a development install, use --jar MapWorkshop/app/Porymap3D.jar with the same Porymap3D ZIP. On Linux supply Java 17+, the original app/lib jars and the matching JOGL and GlueGen natives from the bundled source archive. Set MTE_MAP_HOME to the absolute companion directory if it is outside misc/ctr. On Windows use the packaged launcher configuration. The Java companion and build script are GPL-3.0-only. The Godot editor invokes the companion as a separate program.

## Headless checks

From misc/ctr, run `bash mapwork/check_editor.sh` for checks requiring no ROM. They verify the editor distribution, source project, authoring tools and checkpoints. The desktop game and virtual LCD scenes are excluded from the distribution. Use a local compiled 3DS image for gameplay checks.

Run the following from fieldkit. Use absolute paths, a disposable project and a clean original. The optional four coordinates create a two-way entrance. The headless compile command targets an entire matching zone and leaves existing warp wiring in place. The desktop window offers the additional interactive door and sign choices.

```sh
godot --headless --script res://tests/ctr_maps_test.gd
godot --headless --script res://mte/ctr_cli.gd -- import /games/source.3ds /games/test
godot --headless --script res://mte/ctr_cli.gd -- maps prepare /games/test/project.mteproj /games/source.3ds
godot --headless --script res://mte/ctr_cli.gd -- maps new /games/test/project.mteproj /games/source.3ds 6 "Cedar Run" 2 2 98 173 41 40
godot --headless --script res://mte/ctr_cli.gd -- maps import-tiles /games/test/project.mteproj /games/source.3ds 536 /assets/Millbrook.obj
godot --headless --script res://mte/ctr_cli.gd -- maps compile /games/test/project.mteproj /games/source.3ds 536 /games/test/layouts/Cedar.p3l
godot --headless --script res://mte/ctr_cli.gd -- checkpoint /games/test/project.mteproj /games/test.mtepack
godot --headless --script res://mte/ctr_cli.gd -- restore /games/test.mtepack /games/roundtrip
godot --headless --script res://mte/ctr_cli.gd -- build /games/roundtrip/project.mteproj /games/source.3ds /games/Cedar.3ds
```

Supply or create the layout before the compile step. For the reproducible fixture, compile mapwork/tests/*.java against the integrated JAR and app/lib/*. Run ctrmap.setup.FieldFixture with /games/test/MapWork and create after maps new, then run it with check after maps compile. After restoring, run maps prepare to rebuild the local workspace before another check. Run ctrmap.humaninterface.TilesetTest and ctrmap.humaninterface.RoadTest for game-free palette and road checks. The standalone equivalent is fieldkit/tests/terrain_test.gd. Both road tests accept an optional private .mtetiles path and a text file of 256 comma-separated brush numbers ordered by neighbor mask, starting with north at bit zero and continuing clockwise.

To generate the game-free assets, run the following from misc/ctr. Use different empty test folders for OBJ and Blender inputs. For the optional private test, prepare the Cedar Run fixture in a disposable project, import one kit, run BlenderTest with sample, compile Millbrook.p3l and run BlenderTest with verify. Verification reads the packed native models, texture pixels, NPC, entrance and movement cells.

```sh
blender -b --factory-startup --disable-autoexec --python-exit-code 1 --python mapwork/blender/make_sample.py -- /assets/Millbrook
java -Djava.awt.headless=true -cp "$CP" ctrmap.humaninterface.BlenderTest /tmp/obj-kit import /assets/Millbrook/Millbrook.obj
java -Djava.awt.headless=true -cp "$CP" ctrmap.humaninterface.BlenderTest /tmp/blend-kit import /assets/Millbrook/Millbrook.blend
java -Djava.awt.headless=true -cp "$CP" ctrmap.humaninterface.BlenderTest /games/test sample /tmp/paint.png
java -Djava.awt.headless=true -cp "$CP" ctrmap.humaninterface.BlenderTest /games/test verify
```

CP must include the compiled test classes, the integrated JAR and its app/lib/* dependencies. Use the platform classpath separator.
