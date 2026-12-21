# Monster Tamer Essentials 3DS (MTE-3DS)

Choose your game ROM before opening Studio. The ROM sets the base game for new projects and determines which saved projects Studio can open. Your choice of **Standalone** or **ROM hack** determines what Studio builds.

## Windows quick start

Extract the entire Windows x64 archive to a writable folder. Open **Open-MTE-3DS.cmd**. The first launch imports the editor resources. The previous **Open-MTE-OR.cmd** shortcut also works.

The GitHub Actions package includes the Windows editor, standalone compiler, makerom and bannertool. Ultra Sun editing runs inside Studio. To keep Omega Ruby map, event, database, trainer animation, UI and audio editing in the Actions package, copy the **MapWorkshop** folder from your current MTE-OR installation next to **fieldkit**, or set **MTE_MAP_HOME** to that folder. Leave your original installation intact. Full packages built with the pinned Porymap3D distribution include this companion.

## Choose the base game and output

1. Choose **Browse files…** or drop one complete, readable `.3ds` or `.cci` image onto the launcher. Extract split archives first. Studio checks the contents and fingerprints the image. Renaming a file cannot select another game.
2. Check the game and generation displayed above the project buttons. **Standalone** starts a new game with MTE’s own engine. **ROM hack** creates a separate project for changes to the original game. Enter a new project folder name for either choice.
3. To resume work, choose **Open project**, **Restore checkpoint** or **Asset backups** after verification. For a ROM hack, use the exact original image. Studio checks its SHA-256 and reconnects it automatically. Standalone projects need the matching game. Older projects use the saved generation and default to Omega Ruby when no generation was saved.
4. **Close project** returns to the choices for the current ROM. To switch games, save or revert your work and choose **Project → Change ROM…**. A cancelled or rejected selection keeps your current project. Studio asks for a ROM again on the next launch.

| Verified game | Standalone · .cia | ROM hack · .3ds |
| --- | --- | --- |
| Omega Ruby Rev 2 · 2 GiB | Gen 6 rules and 621 imported moves | Edit the original game. MapWorkshop supplies the additional Omega Ruby editing tools. |
| Ultra Sun · 4 GiB | Gen 7 rules, 728 imported moves and 11 field and battle brushes | Edit supported records in the original game. Ultra Sun map editing is unavailable. |

The editor shows the base game and output type throughout the project. A new standalone project keeps the two editable sample moves alongside the imported records. The ROM path stays in memory. Keep imported assets, projects and builds private. A standalone CIA runs without the source ROM. The headless build commands still support automated builds of saved standalone projects.

## Ultra Sun standalone projects

1. Verify Ultra Sun and choose **Standalone**. **Game Settings → General** shows the base game and generation. Both CIA sizes require Gen 7. Opening, saving and exporting reject missing or conflicting Ultra Sun generation settings. The move and species importers require Ultra Sun when this project is active.
2. New projects already have all 11 shared brushes. To restore them in a Gen 7 project, choose **Import Ultra Sun terrain…** and select the image. Review the draft before saving. This preserves maps, collision rules, events, characters and interface.
3. New projects include 18 type crystals, 17 signature crystals and an Adrenaline Orb item definition. For an older project, choose **Database → Moves → Import moves…** and select Ultra Sun to fill missing status bonuses. Then choose **Items → Add Z-Crystals**. The editor keeps existing item IDs, starting inventory and edited move values. At the 128-item limit, edit a single held item instead.
4. Under **Pokémon**, use **Copy 3DS stats…** to import a species and its signature crystal. Tick the optional box to replace level-up, egg and TM lists. To keep your stats and learnset, set **Signature Z** manually. The selector shows the required move. For example, Pikanium Z needs Volt Tackle.
5. Give the crystal to a party member. A type crystal uses the move's type and either its **Z-Power** or its **Z bonus** for a status move. A signature crystal also checks the species and required move. Put the ordinary move in the learnset. Its powered result belongs in the move database.
6. Save and build either CIA size. In **Fight**, press **Y** or touch **Z-Power** to see compatible moves. The preview shows a status bonus or the powered attack. Confirming a move uses one PP from its original slot when the user acts. Each side gets one Z-Move per battle.

Both builds run MTE's C++ game without the source ROM. The importer reads 728 move profiles and can copy data from National numbers 1–807 into a roster of up to 512 species. The project supplies forms, artwork, encounters, layouts and story scripts.

### Ultra Sun Ride Pager

Open **Game Settings → Ride Pager** to unlock each action with a trainer victory, an item in the Bag, or **Available from start**. New rides start locked. Use permanent key items for unlocks that should last. Assign each ride its own GLB in **Game artwork → Ride Pager**. The player can call a ride without owning that species or teaching a field move.

To load a private kit, extract it first. In **Game Settings → Import ride gear**, choose `ride-kit.json`. The importer checks all nine GLBs before changing assignments. It replaces seven mounts and two outfits and keeps the on-foot player, map rules and existing unlocks. Check **Ride Pager** and choose **Save settings**. To change the on-foot model separately, assign its GLB under **Game artwork → Player**.

The two **Ride Wear** slots take complete clothed rider GLBs, including any helmet and accessories. Land covers Tauros, Stoutland, Mudsdale, Machamp and Charizard. Water covers Lapras and Sharpedo. An empty slot uses the player. Dismounting restores the on-foot model.

For **Charizard Glide**, embed `Glide` in the mount GLB and `Charizard Glide` in the land Ride Wear GLB or player. Enable animations for both and leave **Paired** off. Export both actions in place with the same orientation, timeline and scale relative to the saddle. The camera follows the flight across the departure map. The wing and rider clips play once together, even when taking off from water. A mount with its own rider should use **Paired**. A static mount still works without either clip.

Use **Map Properties → Travel** to allow land rides, water rides, takeoff and landing. In **Field objects and crossings**, add rows to the map's list under `maps`. Coordinates count from zero at the upper left of the map. Place each object on a separate tile.

| Ride | Map setup | In the field |
| --- | --- | --- |
| Tauros Charge | `["charge_rock",15,9]` on clear ground | Hold B and move into a breakable rock. |
| Stoutland Search | `["hidden_item",12,8]` on a pickup event | Hold B to search within ten steps. Press A facing the item or standing on it. |
| Lapras Paddle | Open water and optional `["fishing_spot",11,1]` | Face water and board. Face ripples and press A to fish from shore or Lapras. |
| Charizard Glide | Mark a landing site and visit it first. | Choose an eligible destination on the lower screen. Press A or tap to land early. |
| Mudsdale Gallop | `["rough",16,9]` on clear ground | Cross rough tiles and dismount on ordinary ground. |
| Sharpedo Jet | `["jet_rock",13,1]` on open water | Hold B to dash through a water rock. Switch to Lapras for fishing. |
| Machamp Shove | `["shove_boulder",12,12]` on clear ground | Hold B and walk straight into a boulder. The next tile must be clear. |

Use a `fish` encounter row and a `fishing_rod` item for fishing. The `rules` section accepts `fishing_rod` and `escape_rope`. To test fishing without the item, set `"fishing_rod": "allow"` in that section.

Press **Y** or tap **Rides**, select a ride, then press **A**. Select the active ride again to dismount. **X** opens shortcut assignment. Press a direction or tap its name. Assigning the same direction again clears it. Use the Circle Pad to move when the D-pad is assigned. The save retains the active ride, four directions and changes to the current map's obstacles.

Use **Seat** for the rider's vertical offset and **Size** for the model's longest dimension, both in tile units. Adjust **Forward** along the mount’s heading and **Lift** vertically. Negative values move the mount back or down. Start with a seat of zero for player clips that already include the height of the mount. **Paired** hides the separate player when the GLB includes a rider. The mount accepts embedded `Idle`, `Walk`, `Run` and `Action` clips. For Elio or Selene, name the player clips after the ride, such as `Tauros Idle`, `Tauros Move` and `Tauros Charge`. The player's artwork tooltip lists the recognized names.

A private kit uses the format `mte-ride-gear-1`. Its JSON object contains `format` and `rides`. Each of `tauros`, `stoutland`, `lapras`, `charizard`, `mudsdale`, `sharpedo` and `machamp` needs four numbers under `rides`. Use `seat` from 0 to 4, `size` from 0.1 to 6 and `forward` and `lift` from −4 to 4. Give each mount’s GLB the corresponding lowercase name and place it next to the JSON with `land.glb` and `water.glb`. Keep extracted artwork in your local project.

Ultra Sun uses standard lighting by default. Enable **Watercolor and ink** per model if desired. Supply the player, trainer, battle and ride GLBs separately. The terrain import only supplies field and battle scenery. The Omega Ruby field guide below applies to that game's projects.

### Ultra Sun battle setup

- **Ultra Burst**. In **Stats & abilities**, link each eligible fused species to its **Ultra Burst form**. Assign Ultranecrozium Z under **Signature Z** on the destination record. Give the fused party member that crystal. In **Fight**, tap **Ultra Burst** or press **Y**, then select a move. The change happens before attacks. It persists through switches. Fainting reverts the form and the side has spent its Burst. A member with Photon Geyser can use Light That Burns the Sky from the next turn if Z-Power is still available.
- **Abilities**. The 42 Gen 7 presets are available in the ability database. Choose a primary, secondary or hidden ability and set the active slot. Each behavior retains its ID if you rename it. For Schooling, Shields Down, Disguise, Battle Bond and Power Construct, link the appropriate **Ability form** and assign its art. RKS System uses a held Memory with a selected type. Copying reference stats preserves existing ability choices.
- **SOS**. Import a species’ call rate with **Copy 3DS stats…** or set it on the species. Wild mode uses a same-species ally by default. Choose a replacement or an optional 5% rare ally. Use an Adrenaline Orb from the battle Bag to allow repeated successful calls. The chain counter tracks answered calls and the bonuses affect EVs, IVs, hidden abilities and shiny rolls. Capture requires exactly one remaining wild opponent.
- **Scripted SOS**. Use separate encounter records for trial opponents. Totem mode calls each linked slot once and gives the second slot priority below two thirds HP. Repeat mode calls whenever the original opponent is alone. Neither trial mode permits capture. These options use project-defined allies and the caller’s level. They do not import the retail encounter tables or story events.
- **Z-Move presentation**. The upper screen uses a moving 3D camera, the assigned models, type colors and effects for attacks, signature moves and status boosts. The lower screen shows the move name and progress. Press **A**, **B** or tap to advance. These sequences are original to MTE and share choreography within each group.

## Ultra Sun game card editing

1. Choose a complete, unencrypted 4 GiB `.3ds` or `.cci` game card with product code `CTR-P-A2AA`. For a multipart 7-Zip archive, extract it locally first. A CIA, a single split volume, a trimmed image and a separate downloaded update cannot serve as this source.
2. Choose **ROM hack** and create a new project folder. Studio checks the game ID, filesystem boundaries and hashes, compares both personal tables, and fingerprints the source. Keep that file intact for relinking.
3. Choose **Database → Pokémon**. Search by name or National number. Entries 1–807 are the base species. Additional records use the form pointers in the card. Click a name beside a number to search for a different ability, move, species or item. Choose **Save Pokémon** to store edits in the project. **Revert** reloads saved values. **Reset to original** restores the source values on the current Pokémon or Pokédex page, ready to save.
4. Use **Build → Build .3ds** and choose a new file on NTFS or exFAT with at least 4 GiB free. The builder writes a temporary image, checks the original fingerprint and RomFS integrity tree, reopens the result and verifies changed records. It preserves the executable, other partitions and card size. A clean rebuild must be byte-identical.
5. Keep checkpoints and builds private. Test each rebuilt image with both screens visible in a separate Azahar profile. A successful build verifies the file structure. Gameplay must still be tested on a complete game image.

| Ultra Sun tool | Editable data |
| --- | --- |
| Pokémon | Base stats, EV yields, types, abilities, catch and call rates, growth, friendship, gender ratio, breeding, held items and signature Z-Move fields |
| Moves learned | Existing level-up and egg move slots, all 100 TM flags and eight evolution slots with method, argument, target, form and level |
| Pokédex | Height, weight and color |
| Moves | Type, category, power, accuracy, PP, priority, effect and flinch chances, critical stage and Z-Move settings |
| Items | Price, held argument, Fling and Natural Gift power |
| Trainers | Species, form, level, held item, four moves and EVs in existing party slots |
| Game title | English short label in the application icon |
| Standalone import | Copy the field assets, moves and selected species data as described above. Both CIA modes use the saved project. |

Moves, items and trainer slots appear when their archives pass layout checks. Unlisted item IDs stay numeric. The names are English lookup labels from [PokéAPI](https://github.com/PokeAPI/pokeapi). Source revision and redistribution terms are in `mte/ultra_labels.gd`. Edits leave the game's localized text intact.

The game card editor keeps the original archive sizes, move slot counts, trainer party sizes, ability logic and battle scripts. Map painting, events, encounters, motion replacement, sound replacement, UI texture changes, and text editing are unavailable in this card editor. The existing Omega Ruby workflows described below are specific to Omega Ruby. Studio prevents their changes from entering an Ultra Sun build.

For a read-only diagnostic, run `godot --headless --path misc/ctr/fieldkit --script res://mte/ctr_cli.gd -- inspect /absolute/path/game.3ds`. The summary contains the profile, size, file count and available record counts. The existing import, build, checkpoint and restore commands work with both profiles. On a development machine, `MTE_TEST_FULL_CARD=1 bash misc/ctr/mapwork/check_editor.sh` exercises a generated non-playable 4 GiB image and needs about 5 GiB of free scratch space.

## Launch from source

Open the parent project in Godot 4.4+ with the Compatibility renderer. Import the resources and press F5. You can also launch MTE-3DS from the repository root.

```sh
godot --path misc/ctr/fieldkit --editor --import
godot --path misc/ctr/fieldkit res://mte/studio.tscn
```

On Windows, after putting the fork's executable next to the Fieldkit folder, run `Open-MTE-OR.cmd`. The previous launcher forwards existing shortcuts to the new one.

Windows hosts Studio and MapWorkshop. The game target is a dual-screen Nintendo 3DS image. Use **Build → Build .cia…** for a standalone project and **Build → Build .3ds…** for a cartridge project. In Azahar select a layout that displays both screens and keep test saves in a separate profile. A map model preview is an authoring aid. Verify movement, events and touch input in the rebuilt game.

## Standalone frame rate

Choose **Game Settings → General → Frame rate**. Select **40 FPS**, click **Save settings**, then rebuild with **Build .cia** or **Build large .cia**. The setting applies to both screens, including battles. Choose **Default (up to 60 FPS)** to restore the original behavior. New and existing projects start with the default.

The 40 FPS target alternates one and two display refreshes per frame. It can reduce rendering work when a scene runs above 40 FPS. Heavy scenes may run below the target. Input, game logic and audio continue on the usual update loop.

## UI Artwork

Open or create a project and choose **Presentation → UI Artwork**. The editor changes images in the game. For the launcher, use **HOME Menu banner & icon** separately.

1. Choose a group or search for a name such as **Fight**. The slot shows the exact PNG width and height. The checkerboard shows transparency. Click a part of the layout guide to jump to a mapped slot.
2. Choose **Export template** and edit that PNG in your drawing program. Keep its canvas size. **All templates** writes a ZIP with a slot index. Standalone provides original size guides without a game image. **Read Ruby templates** loads matching textures from your own compatible Omega Ruby Rev 2 image for this session. In standalone, the button then becomes **Fill from Ruby**. Confirm to fill only empty base slots. Existing images, lettering choices and optional selected states stay intact. You can still replace individual PNGs before saving.
3. Drop one PNG onto the open artwork window or choose **Import PNG**. A mismatched size, invalid file, fully transparent image or transparency in an opaque slot leaves the current selection intact. Each PNG can be up to 5 MiB. For a batch, keep the exported names and drop several edited PNGs together. The editor checks every slot before applying the batch.
4. In standalone, choose text color where available. Choose **Text • already in image** for buttons with baked-in text. HP, names, item counts and other dynamic values remain live. **Try example** applies a nine-image battle theme to the draft.
5. Choose **Save artwork**, then build a new CIA or .3ds. **Reset slot** and **Reset all** take effect on save. A project checkpoint includes the saved replacements. Keep projects, exports and builds containing original game art private. The editor does not need the source image to reopen a saved standalone theme.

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

**ROM hack** requires the original linked image. The window reads the supported layout archives. Choose **Shared slots** for the standalone matches, or search by texture name, layout name or slot ID. The ID includes the archive, entry, subfile and texture index. The same graphic can have multiple language variants. Entries marked **EN** are English variants of mapped layouts. Apply art to the specific variant you want. The game keeps its original layouts and input logic. During a build, MTE-OR re-encodes the PNG in the original texture format and verifies the rewritten archives in the new output. Luminance and alpha masks store only the indicated channels. Reduced-color and ETC textures can look different after encoding.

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

The bundled [bannertool](https://github.com/Epicpkmn11/bannertool/releases/tag/v1.2.2) creates a static textured banner. The template uses the game's uppercase bitmap alphabet. Import your own lettering as artwork for other scripts, custom logos or exact typography. MTE-OR writes the original Unicode title and publisher into the icon metadata and encodes the two independently editable icon sizes. The in-game title screen and the **ROM hack** workflow are separate.

## Using the menu

After verification the editor menu becomes available. The highlighted heading and the row underneath identify the current tool, base game and output. Hover over a disabled command to check what it needs.

**Ctrl+O** opens an existing project. **Ctrl+S** saves the current record, settings or map. Choose **Project → Save checkpoint** to create a portable project copy. Save or revert outstanding edits before leaving a tool. In the standalone painter, **World → Maps & terrain** and **Events** share a draft. For cartridge maps, save and close the separate map window and wait for sync.

**Playtest → Validate project** checks the saved data. **Playtest → Testing in Azahar** explains how to check a built game. **Build → Open build folder** locates the most recent successful build of this project in the current session.

## Edit trainer animations

Open **Characters → Trainer animations** in an MTE-OR project. Select a character and choose **Open Animation Studio**. The separate window uses Porymap3D’s timeline, joint picker and skeletal preview. Actions marked with a dot already have project assignments.

1. Select a slot. Press **Play** or drag the timeline. Pick a joint in the preview or choose it from the joint list.
2. Edit the current action or choose **New from this pose**. Add rotation or position offsets and press **Set key**. Key the endpoints to control the loop. Undo and redo apply to the current editing session.
3. To start from a file, choose **Import action** for a sampled Porymap3D .p3a or a matching .blend. Select your installed Blender 4.3 or later when prompted. Use trusted files and bake any drivers first. Blender runs in the background with script auto-execution disabled.
4. **Retime action** resamples to 30 fps. A 31-sample action spans one second, including both endpoints. **Match slot** uses the original duration on a cartridge. **Export .p3a** saves a portable copy of the resulting samples.
5. Choose **Assign to project** and confirm the destination slot. This saves the action immediately under animations/mte. You can assign several actions before closing the window. **Clear slot** restores the default. Reopening a saved slot starts a new edit from the baked samples. The undo history and key handles last until you switch actions.
6. Close Animation Studio, save a checkpoint, then rebuild the game. In Azahar, use both screens and a separate test save. The preview shows joint motion. Check the actual mesh, accessories, foot placement and timing in the game.

### ROM hack

Start with a verified Omega Ruby Rev 2 ROM hack project. Choose **Overworld** or **Battle** and the trainer entry. For the male player try overworld entry 172, slot 3 for walking, or battle entry 27, slot 7 for the first partner send-out on Route 101. The same trainer can use different actions across scenes.

Only existing populated GF1 slots are assignable. Use a matching rig for the selected entry, including the same bone names, rest axes, units and hierarchy. The importer uses the target’s foot settings. Use 2–4,096 samples. Keep short actions close to the original length so camera, sound, equipment and event cues still line up. Replacing motion leaves those cues, facial tracks and the model unchanged.

Build a fresh .3ds. The builder combines assignments from both trainer archives with the other project edits. It checks the decoded poses, the changed containers, their compression and the untouched records. The original image stays read-only. Checkpoints can contain game-derived animation samples and should stay private. Opening Animation Studio from the separate Porymap3D map window still uses its independent mod workflow.

### Standalone

In **Assets → Game artwork**, assign a self-contained skinned GLB to the player or an NPC role and save. For an NPC, choose the same actor on the map event. In **Characters → Trainer animations**, select that role and open the studio. You can create a motion directly from the bind pose, select **GLB clips** for actions embedded in the model, or import another file. **GLB clips** appears when the model has eligible actions.

Both standalone builders use matching skeletal clips in player and NPC GLBs by default. Export the rig and its actions. A static export keeps the pose selected in Blender, even if it was a pedal cycle. In **Game artwork**, the player label shows whether Idle and Walk are ready. Hover over **Use GLB field actions** to see the matches or turn it off to use only project assignments.

Use the player slot names below. For example, name clips `Idle`, `Walk`, `Run`, `Mach Bike`, `Acro Bike` and `Acro hop`. A single `Bike` or `Bicycle` clip fills both riding slots unless a bike has a more specific clip. `Stand`, `Walking`, `Running` and `A003 Walk` are recognized too. The matcher accepts numbered Acro Bike hop, wheelie and bunny hop actions, plus Fish on land and Fish on Surf cast, wait and tug names. Tug uses the bite window. The tooltip flags multiple matches and leaves the affected slots open. Use **Characters → Trainer animations** to override one slot without changing the others. Clearing that slot restores its embedded default. Movement determines which clip plays and when the bicycle appears. A clip name alone never mounts a bicycle.

| Character | Slots and playback |
| --- | --- |
| Player | Idle loops while still. Walk and Run span two steps per cycle. Hold B on a map that allows running. Light Circle Pad pressure uses Sneak. Both Sneak and Run fall back to Walk, then Idle. |
| Player on a bike | Mach Bike and Acro Bike each play one pedal cycle per two tiles. Acro hop spans one trick. It falls back to Acro Bike. |
| Player on water | Surf loops at 30 samples per second, including when stopped. |
| Player fishing | Fishing cast plays once in 12 ticks. Fishing wait loops and Fishing bite spans the response window. The runtime supplies the rod and float. |
| Fishing on water | Assign Surf cast, Surf wait and Surf bite for a seated rider. A missing phase uses Surf wait, then the corresponding land action, then Fishing wait. |
| NPC | Idle loops on the map. Walk plays as a trainer approaches after the alert. Conversation plays while the actor faces the player. Characters using the same role share its assignments. |
| Player and opposing trainer | Battle entrance plays once before commands. The longer action determines the duration. Press A, B or tap the lower screen to skip. |

For riding actions, animate the character in place. The runtime supplies the bike and board, banks the bike and lifts it during a hop. The imported model origin is 0.245 tiles above the ground on a bike and at deck level on the board. Unassigned riding slots use Idle or the base mesh. The built-in player has its own riding poses.

For a rig with hand attachment joints, keep the same names in the GLB and the actions.

* With both `BikeGripL` and `BikeGripR`, the compiler lines up their midpoint with the handlebars on each frame. This keeps a jump baked into a rider clip from lifting the rider twice. When both names are absent, it looks for the pair `LHandEX` and `RHandEX`.
* Use `FishingGrip` at the hand that holds the rod. The game follows that joint through casts, waiting and bites. Without it, the compiler uses `LHandEX` if available. Rigs with neither joint keep the original fixed grip.

Check the landing and the return to Surf in a fresh 3DS build. The animation preview shows the trainer alone.

Use one armature with 1–96 bones, up to four weights per vertex, and up to 8,192 triangles. Skin every visible mesh to the same armature. Export an upright model facing positive Z, with the feet at ground level. Apply object transforms before rigging. Keep movement in place. Use matching local bone transforms, scale and joint names for .blend and .p3a actions. The editor does not automatically retarget different rigs or solve external IK constraints.

A standalone action allows up to 301 samples at 30 fps (10 seconds). The clip picker reads up to 64 embedded bone animations of at most 10 seconds. Other actions can be shortened in Blender or Animation Studio. Both builds stream the weights and poses. Each bone adds 48 bytes per sample to the stored action. A clear slot falls back to the default model or another available movement clip. Rebuild as .cia to play the result.

Checkpoints include the assigned .p3a files and standalone GLBs. Keep source .blend projects under CustomAssets and use **Project → Asset backups** to preserve them.

## Build a connected world

A location is a folder for related maps. For example, put a town, the inside of its Pokémon Center and the upstairs room in the same location group. Each playable map has its own zone entry. Changing a group leaves the map IDs and travel links intact.

1. Choose **World → Zone Manager**. Select a map in the location tree. Search by a name or an exact ID such as **#6**. Select a connected map to follow its door.
2. Choose **New map**. Enter a name and size. Standalone uses tiles. ROM hack uses 40 × 40 tile regions and takes the current map as a template. The workshop assigns new IDs and prepares the native resources. Omega Ruby allocates slots in blocks of four, so spare entries can appear after a new map.
3. To link the new map immediately, check **Add a two-way door**. For two existing maps use **Map Connections**. Pick the destination. Click a door position on each plan. Green marks open terrain, cyan shows existing doors and gold marks your selection. Leave one free tile directly below both doors. The plans show ground collision. Save checks the final coordinates, other events and shared resources. Use the numeric fields for exact tiles or a raised doorway. Save both ends together.
4. Choose **Map Properties**. Set the name, location group, indoor setting, weather, lighting, camera, battle scene and travel permissions. Save before following the buttons for music, wild encounters, events, tilesets or terrain.
5. Choose **World Map**, select a map in the tree and click where its pin should go. Lines show that map’s exits. Save the pin. Use **Ctrl+S** to save the current form and **Revert** to discard an unsaved change.

### View a painted map in 3D

- In standalone, choose **World → Maps & terrain** and press **F3** or click **3D view**. Drag to orbit, right-drag to pan, use the wheel to zoom and choose **Fit** to start over. Toggle event markers and painted walls. The view includes unsaved strokes and assigned brush meshes. Basic scenery and unassigned actors use simple shapes. Close the preview to resume painting.
- In ROM hack, open a zone in the workshop. Use **Design map → Preview game model** or **F3**. Save the layout and compile it to the zone before closing the workshop. Use **World → Sync map changes** if a session was interrupted.

These are editing previews. Build a game and use both 3DS displays to check the final camera, lighting, events and collisions.

### What runs in the game

| Setting | Standalone | ROM hack |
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
| Acro Bike | **Start → R**. Release to stop. Tap **B** to lift the front wheel. Hold to start hopping. Press sideways or back with **B** for a side hop or turn. Hops respect walls, water and occupied cells. |
| Surf | Face an adjacent open water tile on a map that permits Surf. Choose **A → Surf** or **Start → L**. Tilt the Circle Pad lightly for slow travel. Steer onto passable dry land to dismount. |
| Fish | Face open water with a fishing table. Press **A**, then **X** if offered a choice at the shore. While surfing, press **A**. Choose a rod when more than one is available. |

At the shore, press **A** and use **Left / Right** or tap the arrows to choose a partner. Confirm **Surf** with **A**. The menu lists party members who know Surf (move 57). You also need the Balance Badge unless the project changes the rule. **Start → L** and event commands take the first eligible partner. Switching your battle lead leaves the current rider in place.

In the standalone Pokémon editor, **Copy Omega Ruby stats…** also sets **Surf pace** from the National number. Sharpedo (319) uses Fast. Wailmer (320), Kyogre (382) and other species use Standard. You can override the choice with Standard, Slow, Swift or Fast. Existing projects keep their settings until you copy or edit a record.

### Field actions in standalone games

The standard and large CIA builders read the same rules. Add equipment and badges under **Database → Items** with the listed IDs. Use the held or key item effect with no battle bonus. Award them through a pickup or the starting bag. A missing binding leaves the action locked. Teach the move with the corresponding serial to one of the first six party members.

| Action | Move serial | Default item ID |
| --- | --- | --- |
| Cut | 15 | `stone_badge` |
| Rock Smash | 249 | `dynamo_badge` |
| Strength | 70 | `heat_badge` |
| Surf | 57 | `balance_badge` |
| Fly | 19 | `feather_badge` |
| Dive | 291 | `mind_badge` |
| Waterfall | 127 | `rain_badge` |
| Bikes | None | `mach_bike`, `acro_bike` |
| Rods | None | `old_rod`, `good_rod`, `super_rod` |
| Escape Rope | None | `escape_rope` |

For custom behavior open **Field rules, mounts and crossings** under standalone settings. Apply the JSON and save settings. Replace the example IDs with your own. Use local tile coordinates starting at zero in the top left.

~~~json
{
  "rules": {
    "surf": "won/pier_leader",
    "fly": "flight_pass",
    "mach_bike": "allow",
    "acro_bike": "deny"
  },
  "mounts": {
    "ferry": {"pose":"custom", "size":1.8, "seat":0.61, "fish":true}
  },
  "maps": {
    "harbor": [
      ["cut",8,9],
      ["rock_smash",12,9],
      ["strength",15,9],
      ["bridge_ew",4,6,5],
      ["waterfall",2,15,11],
      ["dive",3,12,"channel",4,5]
    ],
    "channel": [["surface",4,5,"harbor",3,12]]
  }
}
~~~

- Omit any section to keep its defaults. The move keys are `surf`, `fly`, `cut`, `rock_smash`, `strength`, `waterfall` and `dive`. Equipment keys match the default item IDs. An item ID or `won/` followed by a trainer ID replaces the unlock and keeps the move check. Use `allow` to waive the prerequisites or `deny` to disable an action. Map permissions and terrain still apply. Escape Rope requires an item binding or an explicit exception. A successful escape spends one rope when bound.
- Place trees, rocks and boulders on clear ground. Face one and press A to confirm. After using Strength, walk into the boulder to push it. Obstacles keep their state through battles and saves. Leaving the map resets them.
- Use `bridge_ew` or `bridge_ns` followed by x, y and length over painted water. Keep a clear bank tile at each end for the ramps. Ride across the top or Surf below it. Place solid supports outside the open channel.
- A waterfall uses x, bottom y and top y on an open water column. Face up at the base and press A to climb. Face down at the top and press A to descend. Dive and surface links specify the source x and y followed by the destination map, x and y. Use open water on both maps, permit Surf and provide a return link. Press A at the marker or B over the return marker underwater.
- Assign a **Surf mount** under **Game artwork**. The seat height and model size use tile units. Choose a rider pose from `generic`, `kyogre`, `sharpedo`, `wailmer` or `custom`. Custom uses the player's Custom Surf slot and falls back to Surf. With no assigned mesh, the three special mounts use built-in water silhouettes and other species use the board. Sharpedo disables fishing by default.
- Warp rectangles trigger when a tile center lies inside the painted zone. Other events normally respond on the facing tile. A map event may explicitly set `"proximity": true` to also respond from neighboring tiles. Trainers with a sight direction and range require a clear path.

### Standalone field and battle defaults

Both CIA sizes read the same settings. Use **Field rules, mounts and crossings** to edit the field object in `adventure.standalone.field`. Omit a key to use the default. This example uses a custom trainer victory to grant Exp. Share, an illuminated area after Flash and a patch of seaweed underwater. Replace the map, trainer and item IDs with your own.

~~~json
{
  "defaults": { "exp_share": "won/scout" },
  "zones": {
    "cavern": { "dark": true, "rock_items": ["tonic"] },
    "islet": { "rock_table": 2 },
    "channel": { "seaweed": [[2, 1], [3, 1]] }
  }
}
~~~

- In Party, select a partner to lead or use one of its known field moves. Map permissions, location and unlocks still apply. Dig uses the Escape Rope destination without consuming an item. Teleport returns from outdoors to the recovery point. Flash lights a dark map until departure. Sweet Scent tries a horde first and then uses the ordinary local table.
- Use canonical move IDs or set their serials. Dig, Teleport, Flash and Sweet Scent use 91, 100, 148 and 230. An explicit serial takes precedence, including zero. Level-up learning protects all seven HM moves. Decline learning or choose another move.
- Stand on the Dive or surface marker. A save missing its last Dive user can still surface there. Map validation requires a route through connected water to a return marker or an accessible exit. Set `scripted_exit` to true on a submerged zone only if your project provides another way out. This setting skips the check and supplies no exit itself.
- A bridge event defaults to its deck. Use the event layer selector to assign `water`, `deck`, `both` or `auto`. The anchor determines the default for an entire warp rectangle.
- Healing events set the recovery map by default. Clear the checkpoint option for a one-time healer. Defeat returns the team to the last recovery map’s spawn, initially home. The loss depends on the highest party level and badge count and cannot exceed the available money. Set `no_blackout` on a zone to return home without a charge.
- Eligible trainer singles offer a free switch before the next opponent. Use `set` on a zone to skip this prompt. Forced replacements and doubles skip it automatically.
- Exp. Share turns on when the player obtains `exp_share`. Use the Bag or press X in Party to toggle it. If the project lacks that item, supply a different condition to grant it. When Repel expires the game offers to reuse the same kind if any remain. Saving preserves the direction, checkpoint, active Repel, light and Exp. Share preference.
- Choose **Underwater seaweed**, **Deep sand** or **Rock Smash** in the encounter table. Use `seaweed` for submerged water and `sand` for clear land, each with local tile coordinates. Unmarked underwater tiles have no Surf encounters.
- A normal rock draws one of three equally likely outcomes. A battle uses the map’s Rock Smash encounters, an item uses the selected drop table, and an empty result leaves the path clear. Missing encounters, unassigned items and a full stack give no reward. The game never rolls a second outcome. Use `["rock_smash",15,4,"puzzle"]` for a rock that always clears quietly.
- Hidden targets get a 50% appearance check every 20 eligible steps without a signal. A valid manual request uses a charge before looking for an accessible tile. Walking 50 steps restores it, including steps while tracking. Winning or catching the hidden target restores the charge immediately. Losing the signal keeps the steps already earned. Search is ready on a fresh standalone launch.
- To override the passive check, set `hidden_chance` to a per-step percentage from 0 through 100. Setting either `rock_chance` or `item_chance` selects the older scripted sequence. The battle roll comes first when encounters exist. The item percentage applies only when no battle starts. Omitted scripted percentages use 30 for battles and 20 for items.

#### Rock Smash rewards

Use `rock_table` 1 for regular rewards (default), 2 for fossils, or 0 for no rewards. To follow an original Omega Ruby zone, set `rock_zone` to its number from 0 to 535 instead. Standalone map order is independent of the original zone numbers. The two keys are mutually exclusive.

| Table | Share of item results | Project IDs, equally weighted within the row |
| --- | ---: | --- |
| Regular | 60% | `star_piece`, `heart_scale`, `soft_sand`, `hard_stone`, `ether` |
| Regular | 30% | `revive`, `max_ether`, `pearl` |
| Regular | 10% | `max_revive`, `big_pearl`, `normal_gem` |
| Fossil | 100% | `old_amber`, `dome_fossil`, `armor_fossil`, `plume_fossil` |

An item must exist under its project ID to be awarded. Each fossil has a 1 in 12 chance per eligible break. Set `rock_items` to a custom list for a uniform draw from those entries, or to `[]` to disable item grants. Both choices keep the battle probability intact.

#### Field overrides

To override project behavior, set any of `protect_hms`, `switch`, `blackout`, `repel_prompt`, `scent_fallback`, `spontaneous`, `mobile` and `surface_rescue` to false in `defaults`. The `exp_share`, `detector` and `mobile_gate` conditions accept an item ID, `won/trainer_id`, `allow` or `deny`. Spontaneous appearances check `dexnav` and mobile habitats also check `balance_badge` when those items exist. A custom `badges` array supplies up to eight conditions for calculating the loss.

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

For animated partners, export a GLB with a single armature, embedded textures and separate skeletal actions. Use up to 96 bones, four weights per vertex, 16 surfaces, 8,192 triangles and 10 seconds per action. Keep the GLB under 16 MiB. Bake constraints into joint tracks. Check that the first and last keys export at the intended times. The builder samples both endpoints at 30 Hz.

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

These are library capacities. The species database still allows 512 entries. Use extra cries in event commands or keep variations in the library. Music, a cry, a fanfare and an effect can play together. A new sound on the same channel replaces the current one.

Use **Remove unused…** to free the selected slot. Replace or restore its assignments first. The recording stays in the project folder. Other entries keep their slots. Older standalone libraries get slots when opened. The first audio save writes the updated format, so keep a checkpoint if you need to return to a previous editor.

The standard dual-screen CIA stores up to 1 GiB of assigned compressed audio separately from the 20 MiB resident world. Standard builds convert the project WAVs to 24 kHz mono IMA ADPCM, about one quarter of the PCM size for music. The game streams small blocks as needed. Copies with identical audio edits share the same stream even with different loop points or fades. Project WAVs remain available for editing.

For standalone playback put your own DSP firmware at `/3ds/dspfirm.cdc` on the system or Azahar SD card. With a verified Rev 2 image attached in a cartridge project, **Assets → Music & cries → Set up SD audio** can copy it to the SD card root you select. Existing firmware stays intact. No firmware ships in the editor. The game shows a warning and continues silently when audio initialization fails.

### ROM hack

- The cartridge library still holds 1,024 entries. Attach the original unencrypted Omega Ruby Rev 2 image. Use **Preview original** or **Make editable copy** to bring an existing sound into the library. To copy a cry, leave the destination selected and search the original sounds for the donor.
- **World → Map music** assigns an imported song to a map using a free slot. Assigning that same song to another map reuses the slot. **Use on map** also lets you pick a built-in track. To free a slot, restore any maps that use it and then restore the slot.
- There are 27 additional streams backed by previously silent music IDs. The editor reserves silence used by startup and stock maps. Custom scripts calling another formerly silent ID may now play music. A named slot changes a shared theme throughout the game. **Shared event music** and **Shared trainer themes** change existing themes. Per-event playback commands, per-trainer rules and time-based map overrides are standalone features.
- Each assigned cry appends a separate wave and updates the selected cry record. There are 824 addressable Pokémon and form records. Keldeo's alternate form shares its base cry. Keep each cry at or below 2.83 seconds. The game still applies its native performance effects.
- Cartridge builds accept up to 160 MiB of assigned PCM, subject to available card space. The original image is read-only. Build to a new filename and check the specific scene in Azahar with both screens visible.

## Asset backups

Use **Asset backups…** to move work between computers or resume later. **Save checkpoint** still makes a compact `.mtepack`. A numbered ZIP set contains the editable project itself, so you can restore it even if you no longer have that checkpoint.

### Open a project with its backups

Select **Open project** and choose `project.mteproj`. Studio offers two ways to continue.

- **Open project only** uses the files already in the project folder. If an assigned asset is missing, the dialog stays open so you can select a backup.
- **Add backup ZIPs…** lets you select any numbered part of a matching backup. Keep its other parts in the same folder. Add other sets if you need them, then select **Open with backups**. Studio verifies the sets and copies missing assets into the project. Existing files, settings, records, map edits and layouts take priority. When multiple sets contain a missing path, the first set listed supplies it.

Studio checks the project ID and type and, for cartridge projects with saved settings, the original image fingerprint. It verifies each ZIP and rejoins split assets before opening the project. Keep the project closed in other editors until recovery finishes. If validation fails, Studio rolls back the files it added.

If only `project.mteproj` remains and there is no project data, use **Recover and open** with one matching set to recover the saved data and assets. For incomplete data tables, damaged existing files, or a full return to an older snapshot, use **Asset backups… → Restore from ZIP** and choose a new folder. You can then inspect that copy without changing your current project.

### Create a set

1. Save changes in each editor. For ROM hacks, save editable layouts under `layouts`, compile your map when ready, then save and close Porymap3D. Wait for synchronization to finish. Use **World → Sync map changes** if a session was interrupted.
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

Common supported formats include BLEND, OBJ, MTL, GLB, FBX, SMD, PNG, WEBP, PSD, WAV, OGG, MP3, MIDI, MP4, P3L, P3T, P3A and MTETILES. The extension list is in `mte/asset_catalog.gd`. Backup support does not change game import formats or rendering limits. Pack glTF buffers into a GLB before export. Loose BIN files, executables, scripts, nested ZIPs, dotfiles, original ROMs, extracted MapWork trees, game builds and player saves are outside the backup. Use dedicated source folders and check the skipped types. Map edits can include game-derived information. Keep your sets private.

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

## Edit battle rules

Choose **Database → Abilities**, **Natures**, **Types** or **Type chart**. Press **Ctrl+S** to save the current entry or all pending chart cells. **Revert** discards unsaved edits. Renaming an entry keeps its ID and updates the names shown in the other editors.

| Editor | Standalone | ROM hack (Omega Ruby Rev 2) |
| --- | --- | --- |
| Abilities | Add or duplicate up to 2,048 entries. Combine a passive effect with up to eight triggered rules. The description is an editor note. | Edit the English name and description of any of the 191 ability IDs. Each ID keeps its original effect. |
| Natures | Start with 25 natures and expand to 256. Choose a raised stat and a different lowered stat, or select Neutral. | Edit the English names and stat modifiers of the 25 original slots. Flavor preferences stay tied to the original slots. |
| Types | Expand from 18 to 64. New types start neutral in both directions. Select them in Pokémon, Moves and evolution conditions. | Rename the 18 English type labels. Existing type icons and special rules stay attached to their IDs. |
| Type chart | Edit every attacking and defending pair, including new types. | Edit all 324 matchups in the original battle table. |

**Try a new type in standalone.** Add Sound in **Types** and save it. In **Type chart**, set Attack to Sound and Defense to Water, choose **2×** and save. Assign Sound to a move under **Moves**. To make a particular Pokémon immune, add an ability with **Ignore damage of a type** and select Sound. Assign it under **Pokémon → Stats & abilities** and select that slot as active.

- The chart reads across each attacking row. Choose a cell and a damage multiplier, or double-click to cycle through 0×, ½×, 1× and 2×. Arrow keys move the selection and Space cycles the multiplier. The reverse matchup is independent. A dual-type target multiplies both values. **Reset chart** restores the standard matchups and makes custom types neutral. Save to keep the reset.
- Natures raise one stat by 10% and lower another by 10%, rounding down. HP is unchanged. Standalone partners default to the first nature (Hardy in a new project) and their primary ability. Choose a fixed nature or **Random**, and choose a fixed ability slot or **Random regular** for each species. The game remembers each partner’s nature and slot. If an evolution has no matching slot it uses its primary ability.
- Standalone abilities can boost damage of a type, boost it at one-third HP or less, reduce or prevent damage of a type, raise a stat, prevent a condition or block critical hits. Earlier standalone projects keep their ability names and start with **No effect**. Choose the desired behavior in **Abilities**.
- Use **Playtest → Validate project**, then build with the matching editor and runtime. Open the standalone party screen with **L** to see names and stats. Cartridge projects require the original image and matching MapWorkshop. Test modified images in a separate Azahar profile.

### Advanced abilities in standalone projects

Choose **Database → Abilities**, select an ability or add one, and open **Advanced rules**. Choose **Static Charge** from the preset list and click **+ Add rule**. It has a 30% chance to paralyze a contact attacker and raise the holder’s Speed one stage, at most once per turn. Both effects share one roll. Choose **Save changes** and assign the ability to the active slot in **Database → Pokémon**.

**Database → Moves → Makes contact** is independent of move category. New projects mark Nudge as a contact move. Existing moves without a contact flag start unchecked. Try one contact and one non-contact move in a rebuilt game.

The **Passive effect** stays active alongside the rules. Leave it at **No effect** for a purely triggered ability. Choose **Blank rule** for a new trigger. The limit is eight ordered rules per ability, with up to six conditions and six effects per rule. Select **All** or **Any** to combine conditions. An empty list always matches. Change the chance from 1 to 100%. Use the arrows to reorder rules or actions. **Copy rule** duplicates just the selected rule. **Duplicate** copies the entire saved ability.

| Trigger | When it runs |
|---|---|
| Enter battle, switch out | Each incoming partner triggers entry. A voluntary switch runs the outgoing holder’s rule first. A new opposing partner leaves the current lead’s entry count intact. |
| Before using a move | After the user can act and spends PP, before accuracy. |
| Calculate damage dealt or taken | For a damaging hit after base damage and passive modifiers. Outgoing rules run before incoming ones. A 100% reduction blocks the hit. |
| After dealing or taking damage, knock out a foe | After an actual damaging move. Only a conscious holder can activate. Knockout requires a direct move KO. |
| HP falls to or below | Fires on crossing the chosen threshold from above. Includes recoil, chip and end-of-turn damage. |
| Gain a status condition, end of turn | Status guards and type immunities apply first. End-of-turn rules follow burn and poison damage in a continuing round. |
| Weather or terrain changes | The battle starts with map weather and the player’s tile. **Set weather** and **Set terrain** change battle conditions until replaced or the battle ends. Define their effects with rules. They leave map settings intact. |
| Generate a wild encounter | Select a preferred type, raise levels, deter weaker foes, copy the lead’s nature, boost item odds or prefer the opposite gender. See [wild generation](#choose-which-wild-pokémon-appear). |
| Enter a map, complete a field step, roll a wild encounter | Only the active leader participates. Heal, cure or restore PP on arrival or a step. Multiply the tall-grass encounter chance by 0–200% on an encounter roll. |

The first successful roll uses a turn, entry or battle allowance, even when the target resists an effect. Switching resets the entry allowance. A battle allowance follows each partner through switches and the opposing trainer’s whole team. Each rule can fire once per chain of reactions to prevent loops. HP effects use maximum HP. Chip leaves at least 1 HP. Stat changes use 1–6 stages and stay within −6 to +6. Day runs from 06:00 until 18:00 on the 3DS clock.

#### Rule script

**Rule script** and **Advanced rules** edit the same list. Use **Show command reference** for commands, argument names and the project’s type IDs. Each block begins with `on event chance limit all|any`. For a threshold event append the HP percentage. Place conditions before effects. For example, this ability can retaliate on contact and recover once when HP falls to 33% or less.

```text
on hurt 30 turn all
if contact yes
do inflict foe paralysis
do raise self spe 1

on threshold 100 battle all 33
do heal self 25
do cure self
```

Use **Save changes** or **Ctrl+S** to store the draft. Errors keep the text available for correction. **Revert** restores the saved ability. The compiler accepts the documented commands only. It packs them into the 3DS game and the project stores the rules in its regular checkpoints. No external script files are needed. Rebuild with the matching runtime. These controls are exclusive to standalone projects.

## Edit Pokémon and Pokédex entries

Choose **Database → Pokémon** and search for a species. In a cartridge project, you can also type its National number. Select a form in the list if it has its own stats. The same selection stays open as you switch between these tabs.

| Tab | What to edit |
| --- | --- |
| Stats & abilities | Name, types, six stats with a running total, catch rate, base experience and three ability slots |
| Growth & breeding | Growth rate, starting friendship, gender ratio, egg groups, hatch cycles, wild held items and effort values awarded |
| Level-up | Pick moves by name, set the levels and sort the list. Arrows set the order for moves learned together. |
| TM / HM | Search for a machine or move. Tick a box to allow this Pokémon to learn it. |
| Tutors | Choose the moves this Pokémon can learn from a tutor. |
| Egg moves | Select the moves a newly hatched Pokémon can inherit. Forms share this list with the base species. |
| Evolutions | Pick a target and a method for each of up to eight paths. The form asks for the requirement that applies. |

To add a stone evolution, choose **Evolutions → + Add evolution**. Select the Pokémon it becomes, set the method to **Use item**, then choose the stone under **Required item**. Keep any other paths you want. Use the arrows to set priority when conditions overlap. Choose **Save Pokémon**. Select the target to see which species evolve into it. Special game rules such as paired trades still depend on the game. Mega Evolution and Primal Reversion have separate battle rules outside this editor.

Open **Database → Pokédex** separately. The selected species follows you between these two tools. Choose the species, fill in the classification, color, height in centimeters and weight in kilograms, and edit the two entry texts. Choose **Save entry**. In a cartridge project, the game uses the same weight for some battle calculations. Review longer text on the bottom and top screens in Azahar to check line breaks.

**ROM hack** reads 721 species and 104 additional form records from the original Omega Ruby Rev 2 image. Form numbers identify separate records. This editor keeps the original species numbering, machine list and ability effects. Name and entry edits affect English text. When a map text edit and a saved Pokémon or Pokédex edit address the same line, the saved Pokémon or Pokédex field takes priority. Use **Revert** to discard unsaved changes. To remove a saved override, choose **Reset to original** in that editor and save. Choose **Game Settings → General** to return to the cartridge settings.

**Standalone** also lets you duplicate a Pokémon and assign regional Pokédex numbers. The game uses species data, EV yields, experience curves, wild held items, level-up moves, abilities, natures, friendship, gender, evolution rules and the primary Pokédex entry. Breeding, machine and tutor compatibility and egg moves remain editor data.

To start with a reference profile, pick a standalone species in **Database → Pokémon**. In **Stats & abilities**, choose **Copy Omega Ruby stats…**, enter a National number from 1 to 721 and select your own supported Omega Ruby Rev 2 image. Review the six stats, types, catch rate, base experience, EV yield, growth, gender ratio and friendship. Save or revert the draft. Moves, names, abilities, art and evolution paths stay yours. The game and the checkpoint need no original image.

### Custom evolutions

In **Pokémon → Evolutions**, choose **+ Add evolution**. Select a target and **Custom evolution**. Choose the trigger, then set **All conditions** or **Any condition**. Save before changing Pokémon. Up to eight conditions fit in one standalone path. The first matching path wins.

For example, choose **Level up** with **All conditions**, then set **Minimum level** to 35, **Nighttime**, **Holding item** to the desired item and **On a map** to your cave. Create the item and the map first. Standalone games use the 3DS clock. Day runs from 06:00 until 18:00.

| Standalone trigger | When a rule is checked |
| --- | --- |
| Level up | At battle end, including after a catch, for each party member that gained a level. Choose a map, weather, landmark, held item, move or party type, stat or another requirement. |
| Win a battle | After defeating a wild opponent or a trainer’s last partner. Choose wins, a defeated species, a move use count or reputation. |
| Use an item | Open the Bag with R and press A on the selected item. The Linking Cord is a trade substitute. New projects include it in Items. Add it to your inventory, shop or a pickup. In an existing project choose an existing item or create one with the Hold effect. |
| Complete an event | Choose a pickup or trainer victory as a quest objective, or a conversation or sign as a story flag. A matching objective or flag stays complete after a save. These are event milestones, without a separate quest log. |

In **World → Maps & terrain**, choose the weather and landmark for each map in the top bar. Both apply to the whole map. Weather also affects lighting or adds field effects. The **Party has type** condition looks at the other members of the active six. Move checks use the four current moves. A move use counts when it spends PP. Reputation increases by one for each different trainer defeated. Friendship starts at the authored value and rises by five with each level. High friendship requires 220.

Use **X** in the Bag to give the lead a held item or take it back. A matching held-item requirement consumes it on evolution. An item used from the Bag is spent on successful evolution. Evolution keeps level, experience, status and the HP difference up to the new maximum. Known moves and their remaining PP carry over. Future levels use the new species’ learnset. Wins, defeated species and move counts are individual to each partner and reset on evolution. Save with **X** in the field. Use **Y** to continue.

A legacy standalone record that relies on actual trading, Beauty, affection, console inversion, Nincada’s special method or the alternate female form needs a supported substitute before building. Existing projects and checksummed saves can be opened. Back up a save before updating, since earlier releases cannot read the extended progress data.

**ROM hack** retains all 33 existing Omega Ruby methods. **Hold item anytime** uses the day and night slots together. **Trade substitute (item)** uses an existing evolution item. It cannot create a new item in Omega Ruby. **Custom evolution** can combine level with time or gender, friendship with time, held item with time, or an item use with gender. **Any condition** expands alternatives to separate native paths. The editor shows the actual cost against eight slots and rejects combinations the game cannot run. Standalone-only conditions such as battle counters and event flags stay out of the cartridge menu.

## Build a standalone game

1. Start Studio, select your ROM and choose **Standalone**. Enter a name inside an existing parent folder. Studio creates a folder with project.mteproj, a blank map, a player, imported moves and editable starter records.
2. In **Game Settings → General**, set the title, publisher, player, partner, starting map, money and inventory. Assign the launcher icon and an optional title background. **Save settings** before changing pages.
3. In **Pokémon**, edit a species or choose **Duplicate…** and give the copy a name. Save and return to the artwork page to assign its graphic. Use **Pokédex** for entries and **Database** for battle rules, moves, trainers and items. Save each record before switching.
4. In **World → Maps & terrain**, use **+ New** for more maps. Set a wild encounter table before painting tall grass. Paint terrain, collision and detail, and place the spawn and events on the Events tab. Choose **Check map** and **Save maps**. Return to the game page to choose which map to start on.
5. Choose **Build → Build .cia…** and pick a new filename. Studio compiles the tables and artwork and packages the ARM game with your title, HOME Menu banner, icons, publisher, product code and title ID. Install the CIA in an isolated Azahar profile. Open it in a dual-screen layout.
6. **Save checkpoint** includes the six tables, identity, assigned images and models, and referenced converted libraries. Use **Asset backups…** to include original Blender and OBJ sources. **Restore checkpoint** creates an editable copy with the same identity. Rebuilding a project preserves its identity. Use **Change installation ID…** before installing a separate fork alongside it.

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

Use **Build → Build .cia…** for the standard compressed build. **ROM hack** keeps its existing cartridge limits. Large CIAs are unsigned homebrew for Azahar. Hardware installation is unverified.

### Art and terrain

Select the destination in **Assign to**, then choose **Import artwork…**. Launcher and title images accept PNG, JPEG and WebP. Use a square launcher icon and a 400 × 240 background. Player, NPC, species and terrain slots also accept embedded GLB 2.0 files and converted objects. Keep input files under 16 MiB and images at most 4096 pixels per side. The artwork preview shows the rest pose. Partner GLBs can also play embedded [battle actions](#test-battle-artwork). Use 1–16 triangle surfaces, base colors and embedded textures, UVs in the unit square, and up to 8,192 triangles.

For .blend or .obj files, select your trusted Blender executable when prompted. A converted .mtetiles file opens directly. Studio makes a 2D thumbnail for painting. The standalone game keeps the terrain mesh, fits the XZ footprint to a cell and renders the relief, props and characters with a perspective camera and depth testing. For solid 3D characters, assign models. A plain image on a character slot remains a flat cutout facing the camera. The lower map, menus and portraits use 2D graphics. Terrain details occupy one grid cell. For larger models or custom collision, use [standalone scenery objects](#standalone-scenery-objects).

### Paint a terrain library

1. In a standalone project, open **Assets → Game artwork → Import terrain…**. Choose a .mtetiles file, a named Blender scene or an OBJ with its materials. For a library you already imported, select it under **Tile libraries** and choose **Add terrain to palette**.
2. Choose **Save settings**, then open **World → Maps & terrain**. Use **Find terrain** to search by name or ground type. Each walkable single-cell ground brush gets its own swatch. Water gets a swatch with its usual Surf rules. The six shared ground slots and five detail slots keep their assignments. Use **Assign selected object** for a shared slot, including trees, rocks and tall grass.
3. For a complete road set such as Kanto Roads, turn on **Auto borders** and select **01 Dirt Road**. Drag for a lane, paint a rectangle for a broad road, or use Fill on a connected area. Paint **00 Spring Grass** over a road to cut it back. The eraser restores the underlying ground. Undo reverses a stroke and all the border changes it made.
4. Turn off **Auto borders** for exact placement. A later automatic stroke can reconnect nearby pieces. To remove a library from the palette, repaint its remaining cells on every map first.

Roads connect to other road brushes in the same library. The editor recognizes the complete set of 47 named PATH brushes listed in `addons/map_painter/road_masks.txt` in the editor files. Brush order and file name do not matter. Missing or duplicate names leave the set available for manual painting. The editor checks all eight neighbors. Diagonals affect inside corners only when both adjacent sides connect.

Standalone supports up to 256 extra swatches per ground type. Only painted variants count toward the build's limit of 255 field and title graphics, which includes the eleven shared slots. Check **Build → Memory Usage Monitor…** before building a large map.

### Standalone scenery objects

Both **Build .cia** and **Build large .cia** support a library of 4,096 scenery models per project, a palette of 256 models per map and 1,024 interactive events per map. Place the same model as many times as there is room for its footprint. A 256 × 256 map has room for 65,536 single-tile placements before allowing for play space.

1. Open **Assets → Game artwork → Import objects…**. Choose a static GLB or import the scenery brushes from a .mtetiles, .blend or .obj library. Use **Add selected object** to add one library brush. Set defaults in **Manage object library…**, then choose **Save settings**.
2. Open **World → Maps & terrain → Objects → Choose objects…**. Add a model to this map. Set its width and depth independently from **1 to 64 tiles**. Use **Block full footprint** for solid scenery. Each map keeps its settings when you change library defaults.
3. For an arch or courtyard, choose **Edit collision…**. Start with **Open all** and drag to paint red walls. Right-drag to open a doorway. Green cells keep the travel rules of the ground underneath, including water. Choose **Use mask**, then apply the palette. Editing collision affects every copy of that model on this map. You can also set a default mask in the library.
4. Click or drag to place from the upper-left tile. Alt-click samples a model. Right-click any part of a footprint to erase it. Undo reverses one drag. Use **F3** for the 3D view. Terrain, existing details and events remain independent. Changing the underlying ground still changes travel rules.
5. Keep the full rectangle inside the map and clear of other scenery footprints. Keep blocked cells off spawns, events, warp landings and bike tracks. A door event can sit on an open cell within the footprint. Erase all copies on a map before resizing a model or removing it from the palette. Remove the model from all palettes before deleting it from the library.
5. Choose **Check map**, save, then open **Build → Memory Usage Monitor…**. Only placed models are packed. The active map reuses matching textures. Scenery uses its own model slots, separate from the 255 field and title graphics. Maps with scenery allow 16 MiB of active textures including battle partners. The 100,000-triangle and 20 MiB resident budgets still apply.

### Standalone encounters and battles

In **Wild encounters** choose a habitat for each row. Weights are relative within each pool. A grass row with weight 3 next to another with weight 1 gets 75% of that pool. The map rate applies to movement. Repel suppresses lower-level encounters on eligible steps. Trainers and doors take precedence. The map’s encounter curve sets the number of protected steps after battle.

| Habitat | Where to test |
| --- | --- |
| Tall grass | Paint the tall grass detail or use an existing grass rectangle. Older rows default to grass. |
| Cave floor | Walk on passable land outside tall grass. Add these rows only where you want encounters across the floor. |
| Surfing | Unlock Surf, bring a user, face open water and press **Start** then **L** to board. |
| Fishing | Face open water and press **A**. Choose **X** if the shore menu opens. Choose a rod if prompted. Press **A** again or tap as soon as the float dips. Press **B** to cancel. |

Use **Database → Moves** to set priority, accuracy, stat changes including accuracy and evasion, conditions, recoil and drain. Select a move effect for protection, recovery, a nonlethal attack, bad poison, a higher critical rate, multiple hits, a guaranteed hit or a five-turn weather change. Protection gets priority +4 when selected. You can override priority.

In **Database → Items**, choose healing, status cure, revive, Repel, held or capture. Choose a **Capture rule** for the item. Try Quick on the first turn, Net against Water or Bug, Dive while surfing or fishing, Dusk in caves or at night, Repeat against an owned species or Timer in a long battle. Nest favors low levels. Standard, Great, Ultra, Heal and guaranteed catches are also available. HP and major conditions affect the roll. Critical captures require more than 30 different species owned. A failed throw costs the item and gives the opponent an action. Trainer battles and full storage block the throw before spending anything.

Use **Growth & breeding** for the species’ experience curve, EV yields and possible wild held items. Newly generated partners roll each IV from 0 to 31. Effort is capped at 252 per stat and 510 overall. Healthy participants receive full experience after a knockout or catch. Exp. Share starts on and gives other healthy members of the traveling six half experience. A new catch cannot earn its own reward. When a fifth move becomes available, select one to forget or press **B** to keep the current moves.

### Double battles, hordes and search

| Set up in a standalone project | Play on 3DS |
| --- | --- |
| In **Database → Trainers**, enable **Double battle**, add at least two partners and give them held items as needed. | Choose a command for each healthy active partner. Pick the highlighted target for a single-target move. Press B at the second command to reconsider the first. A player with one usable partner fights alone. |
| In **Wild encounters**, choose a habitat and **Single**, **Double** or **Horde** on each weighted row. The optional second species fills the last position. | A double sends up to two partners per side. A horde sends one partner against five wild targets. Use a move aimed at all opponents, or pick one target at a time. A throw becomes available when one wild target remains. |
| Give a map an encounter table and paint reachable habitat. Define egg moves, hidden abilities and wild held items in the species records. | Stand still and press Select or tap **DexNav**. Pick a previously owned species with A. Lightly tilt the Circle Pad to sneak up to the marker. On water, avoid making a wake. Fight or catch the target to increase the chain. A party member with Sweet Scent unlocks X on this screen to lure a local horde. |
| In **Database → Pokémon**, choose a separate **Battle form** under **Mega Evolution**. Set a held stone, a required move or both. A key item in the Bag is optional. Assign a model and the form's stats, types and primary ability to the new record. | Give the lead its stone with X in the Bag. In **Fight**, toggle Mega Evolution with Y or the touch button, then choose a move. Each side can transform once per battle. The form survives a switch and reverts when battle ends. Opposing trainers use their first eligible partner automatically. |

Search levels are saved per species. The duration depends on the species’ Pokédex number, search bonus, habitat and chain. An unlisted number uses the generic timing profile. Water, cave and deep sand signals move in cycles. Wait while the signal is moving, then approach the new marker. Menus pause the field clock. Search from Surf for a previously owned fishing species with its rod unlocked. A quiet approach within four tiles reveals the level, then the first move at search level 2, ability or held item at 3 and potential at 5. An ordinary step inside the circle scares the target away. You may enter an axial boundary tile four spaces away, then sneak to continue. A search isolates one creature even on a group row.

### Move effects

In **Database → Moves**, choose a target and a special rule. Set type, category, power, accuracy, PP, contact, strikes, priority and secondary effects separately. **Everyone except user** can hit your ally. **All opponents** spares allies. For a move that boosts its user while doing damage, choose the user for **Stat / status target**. **Advanced JSON** also accepts up to three stat changes as arrays of stat index, signed stage change and percentage chance. Indices 1 through 7 select Attack, Defense, Special Attack, Special Defense, Speed, accuracy and evasion. Index 8 changes the first five stats together.

To start from a complete local move table, save pending edits and choose **Import moves…**. Select your own unencrypted English Omega Ruby Rev 2 image. The import appends missing IDs from `move_001` to `move_621`. Existing IDs keep their current values. The total limit is 1,024. Review the records and assign moves in the level-up or egg move lists. Import copies data into your project and checkpoints. Keep any imported data private. The shipped runtime and sample work without an image.

Special rules use the project's content. Set **Plate / drive type** on a held item for type-changing attacks. Set **Relic Song form** to a separate species for a temporary alternate form. Ability-specific interactions use project ability names. Moves that call a particular move require its imported serial in the project. The engine implements independent battle behavior. Exact random rolls, detailed AI choices, species-specific exceptions, held item variations and some combinations of effects can differ from Omega Ruby.

### Standalone camera

Choose **Database → Pokémon → Stats & abilities → Battle size** for each species and alternate form. Small is the default. Medium and Large also change the size of the on-screen model. Singles and doubles frame the largest active partner on each side. A switch, faint or Mega Evolution can change the shot. Hordes use a separate wide view and limit model size to keep all five opponents visible.

To preview a shot, build the game and leave the command menu open for six seconds in a single battle. The camera moves around the field and then shows a close-up. Move the selection to restore the command view. See [field motion and battle framing](../../standalone/README.md#field-motion-and-battle-framing) for the reference measurements and the limits of the reconstruction.

### Controls and limits

- Use A to start, interact with the tile you face and advance dialog. On foot, tap a D-pad direction to turn or hold it to walk one tile at a time. Use the Circle Pad for free movement, including diagonals. A light tilt moves slowly. Switching back to the D-pad on foot centers the player on the current tile. Both inputs allow continuous steering while riding. Hold B to run where permitted. Walk onto an exit to travel. Tap L for the party or R for the bag. X opens the menu. Choose Save game or Load save and confirm with A. B cancels. Y uses a registered item or lets you choose among several. In the Bag press Y to register or remove an item. You can register four.
- Hold L or R to orbit the player, or drag on the lower map. Press L and R together to face north. Tap the partner portrait to cycle through Standard, Close, High and Overhead views. Stereoscopic output is disabled.
- Use the D-pad and A or tap a battle command. Fight opens up to four moves. B goes back. Bag shows six usable items per page with L and R for paging. Choose a target for medicine. Wild battles allow capture and escape. A voluntary switch costs a turn. A replacement after fainting or between opposing trainer partners is free. A, B or a tap advances timed messages.
- The first six partners travel with you. Extra catches go to storage. Select a healthy partner at a terminal to exchange it with your lead. Healing events restore the traveling party and PP. In Party, R shows known moves, PP, effort and capture details. After obtaining Exp. Share, X toggles it. Y opens the field guide. Left and Right browse seen species. Catch a species to reveal its entry. A pages through long entries.
- Battles use priority, Speed, accuracy, physical and special stats, the type chart, same-type bonuses, critical hits, status, PP and experience yield. Held effects include passive healing, single-use HP or status recovery, a full-HP survival effect and physical or special power bonuses.
- General-purpose game scripts and direct imports of retail animation containers remain outside this version. The in-game font is designed for English.
- Limits include 4,096 maps of up to 256 × 256 cells, 1,024 events and 128 encounter entries per map, 4,096 scenery models per project and 256 per map, 512 species, 1,024 moves, 128 items, 512 trainers, 512 total party and stored creatures, 255 field and title graphics and 20 MiB of resident data. See [standalone memory](#check-standalone-memory) for the active map, partner and triangle budgets.
- Every new project generates a five-digit ID between E0000 and EFFFF. Check the displayed title ID before installing, since independently generated IDs can collide. Save files on the emulated SD card use the installation and project identifiers. Keep table and event order stable for compatible updates. The standard CIA uses a test signature. Hardware installation is unverified.

For a source build compile misc/ctr/standalone with GNU Make. Put the resulting mte.elf, makerom and the host executable from the [bannertool v1.2.2 ZIP](https://github.com/Epicpkmn11/bannertool/releases/tag/v1.2.2) together in a trusted directory and set MTE_CTR_HOME to its absolute path. The packaged editor already includes these tools. From the Fieldkit folder, the equivalent command-line operations are

    godot --headless --script res://mte/ctr_cli.gd -- new /games/cove "Lantern Cove"
    godot --headless --script res://mte/ctr_cli.gd -- cia /games/cove/project.mteproj /games/cove.cia

## Build an Omega Ruby source project

Select a complete, unencrypted 2 GiB Omega Ruby image with product code `CTR-P-ECRA` and NCCH version 2. With the companion installed, select a ZIP or the first `.zip.001` part and choose a new `.3ds` filename for the extracted source. Keep all parts together. Choose **ROM hack** and give the project a new folder name outside the repository. The importer indexes the main RomFS, reads the executable and icon metadata, checks both copies of the personal data and fingerprints the entire source.

1. The English app label changes the short name in compatible launchers. Leave it blank to keep the source label. The in-game title artwork stays the same.
2. Open **Database** to [edit battle rules](#edit-battle-rules), **Pokémon** or **Pokédex**. [Edit and save each record](#edit-pokémon-and-pokédex-entries).
3. For maps, open **World → Maps & terrain**, select a zone, then **Open map & events**. Use **New Map** for a new location or **Design map** to paint the selected one. Inside **Design map**, choose **Blender / OBJ…** to convert a .blend scene or Wavefront .obj into terrain and object brushes, or load a converted .mtetiles library. Blender is needed only for conversion. Save the editable layout in the project’s `layouts` folder. **Compile to zone** replaces the chosen terrain. Save and close the map window, then wait for sync. See the [map guide](../../mapwork/README.md).
4. Save your changes and choose **Build → Build .3ds…**. Select a new filename on a volume with at least 2 GiB free. Builds stream data in chunks, regenerate the RomFS integrity tree, update affected header hashes and preserve secondary partitions. Modified archives can move. When new zones exceed the original 536, MTE-OR generates the matching executable changes for the expanded zone table and local event scripts. A clean build must equal the source byte for byte. The builder rejects mismatched sources, malformed archives, incorrect block hashes and existing output files.
5. Use **Save checkpoint** to keep a small editable copy. Select the same original ROM, then choose **Open project** or **Restore checkpoint**. Keep the original image even after making a test build.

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

For a legacy project, open **Presentation → Opening sequence**, **Title screen** or **Professor intro**. Three tabs share one draft. On an untouched project, **Try example** fills in a short opening, a title screen and a professor who introduces one of the project's creatures. The design view shows the selected page. **Revert** reloads the last saved opening. **Save opening** saves all three tabs together.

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

A .mtepack is a standard ZIP with the manifest, the six tables, referenced opening media and supported GLB files, preserving their relative paths. It does not package player saves, scratch drafts, code, external textures, .blend sources, retail ROMs or build products. Use **Asset backups…** to include authoring sources. Restore rejects unsafe paths, duplicate entries, unsupported versions and invalid data; ordinary ZIP (no comments, multipart or ZIP64) only. Standalone checkpoints allow 1 GiB for data/maps.json, 64 MiB per other file, 1.5 GiB total and 15,360 entries. Other checkpoints allow 64 MiB per file, 256 MiB total and 4,096 entries. The limits apply to uncompressed data and the package must also fit the total limit. Only restore packages and load models from sources you trust. This is a development format, not yet a complete hardened external asset importer.

## Regression checks

Run `bash ../mapwork/check_editor.sh` from the Fieldkit source folder to check the editor, checkpoint and cartridge interfaces. For a private clean rebuild test, run the following with a new folder and 4 GiB of space.

```sh
godot --headless --script res://tests/ctr_source_test.gd -- /games/source.3ds /games/new-test-folder
godot --headless --script res://tests/battle_card_test.gd -- /games/source.3ds /games/battle-test.3ds
```

Keep all game data, backups, test saves and built images out of source control. Gameplay evidence comes from a dual-screen 3DS session with the compiled image.
