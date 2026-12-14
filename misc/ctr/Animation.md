# Rigged characters on Nintendo 3DS

Sunstone Cay uses a GLB fox with 21 bones. The character wears flight goggles and a mailbag. The four clips animate the limbs, ears and tail. To see the transitions, walk with the Circle Pad, hold B to run and press A to jump. SELECT returns the scene to its starting pose and clears the score.

## Replace the fox in the sample

1. In Blender, bind a triangle mesh to one armature and normalize the weights. Limit influences to four per vertex. Bake constraints and IK into position, rotation and scale tracks on bones. Keep the motion in place so the movement script controls travel.
2. Export a glTF binary (.glb) with skinning and animations enabled. Give the clips the names below. Include the mesh, armature and any supported materials. Remove unused control bones if you need to fit the limits.
3. Copy the GLB into the Godot project and let the editor import it. Check the skeleton and clips in Advanced Import Settings. Disable any camera, morph, visibility or other non-bone animation tracks.
4. In cay.tscn, replace the Courier child of Player with an instance of your imported character. Keep player.gd on Player. Keep Player at unit scale and zero rotation. Apply visual size, facing and height adjustments to the child. The sample faces positive Z at rest, and its origin is at its feet.
5. Use **Project → Export → Nintendo 3DS → Export Project**. Test the result in an emulator or through the Homebrew Launcher. Desktop Play previews script movement. The 3DS runtime selects the clips and handles collisions, camera following, shadows and pickups.

## Clip selection

| Clip | When it plays |
| --- | --- |
| Idle or Stand | The player is stationary, including when a wall stops movement. |
| Walk | The player moves in X or Z. |
| Run | The player moves while B is held. Falls back to Walk. |
| Jump or Hop | A is pressed in a scripted scene. Plays once, then returns to locomotion. |

Clip names are case-insensitive. The exporter ignores the RESET animation and the library prefix. Keep each movement name unique for a skeleton. If no idle clip matches, the exporter uses autoplay or the first named animation. A missing movement clip falls back to idle. Scenery characters loop autoplay, Idle or the first available clip. Unanimated skins use the rest pose.

Movement changes blend over 90 milliseconds. The sample raises the player for 0.38 seconds during a jump. Match the jump clip duration to the movement script to keep the landing synchronized. Collision uses the first player mesh's rest bounds in X/Z, even while jumping. The optional Player Shadow follows that footprint at a fixed ground height. Turn it off for uneven terrain.

## Limits

| Resource | Limit per exported scene |
| --- | --- |
| Skeleton and skin | Up to 96 bones and 96 binds per rig, with four joint slots per vertex |
| Animation | Up to 4 selected clips per player palette, 10 seconds per clip, sampled at approximately 24 Hz |
| Rigged geometry | 16 distinct skin palettes, 64 skinned surfaces and 36,000 triangle corners total |
| Memory | 2 MiB of pose samples within the overall 12 MiB expanded scene budget |

The 3DS evaluates weighted vertex positions on the ARM11. The GPU renders the result with baked lighting. Keep meshes small and test on your target device. Separate clips for facial bones work when their tracks are part of a selected body clip. Blend shapes, AnimationTree, runtime IK, root motion, events and arbitrary playback calls are unsupported. The separate BCH importer handles static meshes only.
