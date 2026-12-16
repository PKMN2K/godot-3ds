extends SceneTree
## Run with godot --headless --path . --script res://tests/paint_world_test.gd

const Field = preload("res://world/field.gd")

var field := Field.new()
var failures := 0
var last := {}


func _initialize() -> void:
	run.call_deferred()


func check(ok: bool, message: String) -> void:
	if not ok:
		failures += 1
		push_error(message)


func roll_at(p: Vector2) -> void:
	last = {}
	field._walked = 0
	field._grass_steps = 7
	field._triggers(p, Field.STEP)


func run() -> void:
	var test := {
		"name":"River", "spawn":[0.5,1.5], "bounds":[-4,-3,4,3], "events":[],
		"barriers":[[-3,1,-2,2]], "grass":[[-4,-3,4,-2]],
		"encounters":[{"id":"wool", "levels":[4,4], "weight":1}],
		"paint":{
			"ground":[".gpscbw.", "..s...w.", "wwwwbbww", "..c.....", "pppppppp", "........"],
			"detail":["........", "trffxh..", "........", "..h.....", ".......x", "........"],
			"block":["........", "........", "........", "#.......", "........", ".......#"]
		}
	}
	var maps := {"river":test}
	root.add_child(field)
	field.event.connect(func(data: Dictionary): last = data)
	field.setup(maps, "river", Vector2(0.5,1.5), {})
	check(field._free(Vector2(0.5,1.5)), "New paths are walkable")
	check(not field._free(Vector2(-2.5,1.5)), "A painted path must preserve authored walls")
	check(not field._free(Vector2(-3.5,0.5)), "Invisible block at left edge")
	check(not field._free(Vector2(3.5,2.5)), "Invisible block at lower right")
	for i in 4:
		check(not field._free(Vector2(i-3.5,-1.5)), "Painted tree, rock and fence collision")
	check(field._free(Vector2(0.5,-1.5)), "Flowers are walkable")
	check(field._free(Vector2(1.5,-1.5)), "Tall grass is walkable")
	check(not field._free(Vector2(-0.5,-0.5)), "Water blocks movement")
	check(not field._free(Vector2(0.29,-0.5)), "Respect the player radius near the river")
	check(field._free(Vector2(0.33,-0.5)), "Permit movement on the bridge")
	check(field._free(Vector2(1.5,-0.5)), "Bridge reaches the opposite bank")
	roll_at(Vector2(-3.5,-2.5))
	check(last.get("kind") == "wild", "Transparent cells preserve authored encounters")
	for i in range(1, 6):
		roll_at(Vector2(i-3.5,-2.5))
		check(last.is_empty(), "Painted ground must clear underlying grass")
	roll_at(Vector2(-1.5,0.5))
	check(last.get("id") == "wool" and last.get("level") == 4, "New grass uses this map's encounter table")
	roll_at(Vector2(1.5,-1.5))
	check(last.get("id") == "wool", "Tall grass works over transparent ground")

	# Unpainted grass remains in the backdrop. None of its blades should
	# intersect the adjacent painted path, even along the cell boundary.
	var surface: MeshInstance3D = field._scenery.get_child(0)
	var points = surface.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	var uncovered := 0
	var cleared := 0
	for vertex in points:
		if vertex.y > 0.35 and vertex.z >= -3 and vertex.z < -2:
			if vertex.x >= -4 and vertex.x < -3:
				uncovered += 1
			elif vertex.x >= -2 and vertex.x < -1:
				cleared += 1
	check(uncovered > 0 and cleared == 0, "Terrain brush clips existing grass geometry")

	# Re-enter after clearing edits. Neither collision nor encounter overrides persist.
	test.paint = {"ground":[], "detail":["."], "block":[]}
	field.enter("river", Vector2(0.5,1.5))
	check(field._free(Vector2(-0.5,-0.5)), "Cleared water restores movement")
	roll_at(Vector2(-2.5,-2.5))
	check(last.get("kind") == "wild", "Clearing paint restores prior grass")

	var row := "t".repeat(64)
	var trees := []
	for i in 64:
		trees.append("." + row.substr(1))
	maps.forest = {"name":"Wood", "bounds":[0,0,64,64], "events":[], "spawn":[0.5,0.5], "paint":{"detail":trees}}
	field.enter("forest", Vector2(0.5,0.5))
	check(field._free(Vector2(0.5,0.5)) and not field._free(Vector2(63.5,63.5)), "Full size map, detail only")
	var count := 0
	for child in field._scenery.get_children():
		if child is MultiMeshInstance3D:
			count += child.multimesh.instance_count
	check(count == 64 * 63 and field._scenery.get_child_count() < 80, "Dense forest is batched")
	maps.island = island()
	field.enter("island", Vector2(13.5,10.7))
	check(field._free(Vector2(13.5,10.7)), "New map spawn")
	check(not field._free(Vector2(10.5,7.5)), "New map lake")
	check(field._free(Vector2(13.5,7.5)), "New map bridge")
	field.free()
	print("Painted world tests finished with %d failure(s)" % failures)
	quit(1 if failures else 0)


func island() -> Dictionary:
	var paint := {"ground":[], "detail":[]}
	for z in 18:
		var floor_row := ""
		var detail := ""
		for x in 26:
			var g := "g"
			var d := "."
			if x in [12,13] or z in [10,11]:
				g = "p"
			if x >= 16 and z >= 10:
				g = "s"
			if x >= 16 and z >= 13:
				g = "c"
			if x >= 6 and x <= 9 and z >= 11:
				d = "h"
			if z == 14 and x >= 10 and x <= 15:
				d = "f"
			if z == 13 and x >= 10 and x <= 15:
				d = "x"
			if z <= 3 and x != 12 and x != 13:
				d = "t"
			if z == 5 and x >= 15:
				d = "r"
			if z == 9 and x != 13 and x != 12:
				d = "x"
			if z >= 6 and z <= 8:
				g = "b" if x in [12,13] else "w"
			floor_row += g
			detail += d
		paint.ground.append(floor_row)
		paint.detail.append(detail)
	return {"name":"Island", "bounds":[0,0,26,18], "spawn":[13.5,10.7], "events":[], "paint":paint,
		"encounters":[{"id":"spark","levels":[3,5],"weight":1}]}
