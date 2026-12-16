extends SceneTree
## godot --headless --path . --script res://tests/field_test.gd

const Field = preload("res://world/field.gd")

var field := Field.new()
var flags := {}
var last := {}
var failures := 0


func _initialize() -> void:
	run.call_deferred()


func check(ok: bool, label: String) -> void:
	if not ok:
		push_error(label)
		failures += 1


func on_event(entry: Dictionary) -> void:
	last = entry
	field.set_enabled(false)


func walk(action: String, ticks: int) -> void:
	Input.action_press(action)
	for i in ticks:
		field._physics_process(1.0 / 60)
	Input.action_release(action)


func run() -> void:
	for action in ["left", "right", "up", "down", "run"]:
		if not InputMap.has_action(action):
			InputMap.add_action(action)
	var maps: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/maps.json"))
	root.add_child(field)
	field.setup(maps, "bellshore", Vector2(0, 2), flags)
	field.event.connect(on_event)
	walk("up", 16)
	check(field.player.position == Vector3(0, 0, 2), "Modal UI must freeze movement")
	field.set_enabled(true)
	for row in maps.bellshore.events:
		if row.kind == "warp":
			continue
		var near := Vector2(row.at[0], row.at[1] + 1.0)
		check(field._free(near), "No room to approach " + row.id)
		check(not field._free(Vector2(row.at[0], row.at[1])), "Missing collision at " + row.id)
		field.player.position = Vector3(near.x, 0, near.y)
		last = {}
		field.interact()
		check(last.get("id") == row.id, "Interaction failed for " + row.id)
		if row.kind == "pickup":
			flags[row.id] = true
		field.set_enabled(true)
		if row.kind == "pickup":
			check(field._free(Vector2(row.at[0], row.at[1])), "Collected item still blocks movement")
	check(not field._free(Vector2(-5, -4)), "Building collision")
	check(not field._free(Vector2(0, 7)), "Coastline boundary")
	field.player.position = Vector3(0, 0, 2)
	last = {}
	walk("up", 180)
	check(last.get("map") == "trail", "Walk north to the trail")
	check(last.get("at") == maps.trail.spawn, "Destination coordinates")
	field.enter("trail", Vector2(0, 8))
	field.set_enabled(true)
	last = {}
	walk("up", 150)
	check(last.get("id") == "trainer1", "Trainer line of sight")
	flags.trainer1 = true
	field.set_enabled(true)
	last = {}
	walk("up", 135)
	check(last.get("id") == "rival", "Pass defeated trainer and meet rival")
	field.set_enabled(true)
	field._rng.seed = 71
	field.player.position = Vector3(-2, 0, 4)
	last = {}
	for i in 3:
		walk("down", 38)
		walk("up", 38)
	check(last.get("kind") == "wild", "A wild encounter should trigger in grass")
	var allowed := false
	for e in maps.trail.encounters:
		if last.get("id") == e.id:
			allowed = int(last.level) >= e.levels[0] and int(last.level) <= e.levels[1]
	check(allowed, "An encounter must belong to the local table")
	field.player.position = Vector3(0, 0, 8)
	field.set_enabled(true)
	last = {}
	walk("down", 55)
	check(last.get("map") == "bellshore", "Walk south to Bellshore")
	if last.get("map") == "bellshore":
		field.enter(last.map, Vector2(last.at[0], last.at[1]))
		field.set_enabled(true)
		check(field._free(Vector2(-6, 4.6)), "Pickup should be absent after map changes")
	field.free()
	print("Field tests finished with %d failure(s)" % failures)
	quit(1 if failures else 0)
