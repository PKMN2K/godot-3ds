# Writing games for Godot CTR 0.3

The editor compiles a small subset of GDScript to ARM11 instructions. The console runs a specialized single-scene player built with devkitPro. Start with [the sample](sample/player.gd) and [the quick start](START-HERE.txt).

## A movable mesh

Create a MeshInstance3D named `Player`, give it a mesh and attach this script. Place the camera outside the player node. Use the Circle Pad or D-pad and hold B to move faster.

```gdscript
extends MeshInstance3D

func _process(delta: float) -> void:
    var speed: float = 2.5
    if Input.is_action_pressed("ui_cancel"):
        speed = 4.5
    position.x += Input.get_axis("ui_left", "ui_right") * speed * delta
    position.z += Input.get_axis("ui_up", "ui_down") * speed * delta
```

Attaching a script to the Player root replaces its built-in movement. Wall checks and pickups still run after the script. The map updates as the player moves. Without a player, left and right orbit the model while up and down zoom.

## Supported syntax

| Feature | Rules |
| --- | --- |
| Script | Directly extend Node3D or MeshInstance3D. Define one instance method named `_process` with one delta argument. |
| Placement | Start visible with translation only and an identity parent transform, or enable top level. Attach to a scenery actor or the Player root. Keep scripted actors independent of other scripted actors, pickups, walls and cameras. |
| State | Initialized member variables persist between frames. Use numeric or boolean literal initializers. Locals can have supported expressions as initializers. Use unique identifiers per script. |
| Types | Use float and bool. All numbers, comparisons and booleans use single-precision slots. Integer arithmetic and division semantics differ from desktop GDScript. Use decimal literals for arithmetic. |
| Properties | Read or write `position.x`, `position.y`, `position.z`, `rotation.y` in radians and `visible`. Rotation pivots around the scripted node origin. Hiding a mesh only affects drawing. |
| Operators | Assignment, compound assignment with the four basic operations, unary signs, `not`, addition, subtraction, multiplication, division, comparisons and parentheses. |
| Control | `if`, `elif`, `else` and `pass`. Nest conditionals for combined tests. |
| Math | `sin`, `cos`, `absf`, `sqrt`, `PI`, `TAU`. Keep arithmetic finite. Invalid output transforms reset the scene. |
| Input | `Input.is_action_pressed`, `Input.is_action_just_pressed`, `Input.get_action_strength` and `Input.get_axis` with literal action names from the table below. |
| Limits | 32 actors, 42 scalar variables per actor including locals, 32 KiB of ASCII source per script, 64 KiB of compiled instructions per game. |

| Godot action | 3DS input |
| --- | --- |
| `ui_left`, `ui_right`, `ui_up`, `ui_down` | D-pad and Circle Pad |
| `ui_accept`, `ui_cancel` | A and B |
| `ctr_x`, `ctr_y` | X and Y. Define these actions for desktop testing. |

The handheld mapping is fixed. START closes the program. SELECT resets a scripted game. A resets a script-free game. Delta time is capped at 50 ms.

## Scene and graphics budget

- Use one saved main scene with Node, Node3D, MeshInstance3D, Marker3D, Skeleton3D, AnimationPlayer, up to one perspective Camera3D and optional DirectionalLight3D for desktop preview. Instances are flattened. Hidden branches are omitted.
- Use static or skinned triangle meshes and StandardMaterial3D. Albedo, vertex color and a fixed light are baked. Textures are resized to powers of two between 8 and 512 per dimension and tiled for PICA200. Alpha uses a cutout threshold.
- Stay within 384 surfaces, 60,000 triangles per surface and 12 MiB combined expanded geometry, textures and animation data. Instances repeat their data. Actual performance depends on scene complexity and hardware. Test on your target device.
- Standalone BCH import supports common static geometry, vertex colors, primary UVs and embedded textures. A material may need manual adjustment. For skeletal clips, use a [rigged GLB](Animation.md). The BCH reader does not import bones, animation banks or game archives.
- The scene player does not implement general engine services, 2D UI, audio, scene changes, autoloads, input remapping, custom shaders or animation graphs. The compiler rejects unsupported statements such as loops and arbitrary function calls. It cannot run an arbitrary existing Godot project.
