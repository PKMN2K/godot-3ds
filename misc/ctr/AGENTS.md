# Monster Tamer Essentials OR

For MTE-OR, ship Windows authoring tools and build the game as a Nintendo 3DS image. All game builds must use both the upper display and lower touch screen. Keep desktop game exports and embedded gameplay sessions retired.

Check gameplay in a dual-screen 3DS environment using the compiled image. Show both screens in gameplay captures and identify the emulator or hardware used. Use the editor tests and static map previews for authoring checks only. The Bellshore runtime in the source tree is historical reference material.

For every standalone gameplay test, use real assets from the developer's own Pokémon Omega Ruby image or the developer's custom files. Verify the assigned art in the built game. Do not use sample characters, guide PNGs or placeholder buttons as gameplay evidence. Keep the image, extracted assets, private test projects and builds out of commits and editor releases. Public code, packaging and editor checks can run without private assets. They do not establish gameplay results.

Use the developer's own Pokémon Omega Ruby Rev 2 terrain by default in every standalone gameplay test, including battles. Use the private gameplay-check command in standalone/README.md to prepare the test copy and both CIA modes. Reuse a verified private copy when available. Stop when the terrain source is missing or incomplete. Never substitute the sample terrain. Use custom terrain only when the developer explicitly requests it. Preserve the original map layout and custom characters and UI. Check the ground and props on the upper display in both field and battle.

Use the standalone Watercolor and ink default for the developer’s custom character GLBs in both CIA modes. Test unmarked assignments without manually enabling the option. Respect saved per-model overrides. Keep original files intact. In Azahar compare the painted areas and contours at field distance, during a trainer introduction, in the close-up battle camera and during attacks. Keep both displays visible.

Make repairs in the versioned editor, compiler or runtime that owns the behavior. Add repeatable regression coverage, rebuild from those sources and verify the affected output modes. A change to a temporary test project, installed image or screenshot alone does not count as a fix. For UI changes see the private gameplay checks in standalone/README.md.
