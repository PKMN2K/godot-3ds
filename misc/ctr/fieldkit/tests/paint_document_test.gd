extends SceneTree
## godot --headless --path . --script res://tests/paint_document_test.gd
## All edits use an isolated temporary table. No edits to the project's maps.

const Document = preload("res://addons/map_painter/document.gd")
var failures := 0
var path := "user://test-painter-%s.json" % Time.get_ticks_usec()


func check(ok: bool, label: String) -> void:
	if not ok:
		push_error(label)
		failures += 1


func write(data: String) -> void:
	var file := FileAccess.open(path, FileAccess.WRITE)
	file.store_string(data)
	file.close()


func new_map() -> Dictionary:
	return {
		"name": "Island", "bounds": [-2, -2, 3, 3], "spawn": [0.5, 0.5],
		"events": [], "paint": {"ground": [".....", ".....", "..p..", ".....", "....."]}
	}


func _initialize() -> void:
	var original := FileAccess.get_file_as_string("res://data/maps.json")
	write(original)
	var doc := Document.new(path)
	check(doc.load_maps() == "" and doc.validate() == "", "Load legacy maps")
	var shared := doc.maps
	doc.begin("bellshore")
	check(not doc.finish() and not doc.can_undo(), "Empty strokes stay out of history")
	doc.begin("bellshore")
	doc.maps.island = new_map()
	doc.maps.bellshore.events.append({"kind": "warp", "id": "island_gate", "at": [1.5, 1.5],
		"zone": [1, 1, 2, 2], "map": "island", "target": [0.5, 1.5]})
	doc.maps.island.events.append({"kind": "warp", "id": "home", "at": [2.5, 2.5],
		"zone": [2, 2, 3, 3], "map": "bellshore", "target": [0, 2]})
	doc.maps.island.models = [{"file": "res://models/custom.glb", "at": [0, 0]}]
	doc.maps.island.extension = {"unknown": ["Preserve \"quotes\" and }", true]}
	check(doc.finish() and doc.dirty() and doc.validate() == "", "Gates can link to new maps")
	check(doc.undo() == "bellshore" and not doc.dirty() and not shared.has("island"), "Undo both maps together")
	check(doc.redo() == "island" and shared.has("island"), "Redo restores the new map and shared table")
	doc.begin("island")
	doc.maps.island.paint.ground[2] = "..w.."
	doc.finish()
	check("island" in doc.validate(), "Reject a blocked spawn")
	doc.undo()
	doc.begin("island")
	doc.maps.island.paint.block = [".....", ".....", ".....", "..#..", "....."]
	doc.finish()
	check(not doc.can_redo() and "island" in doc.validate(), "Reject a blocked gate destination")
	check(doc.save() != "" and FileAccess.get_file_as_string(path) == original, "Invalid maps never reach disk")
	doc.undo()
	doc.save_draft()
	var recovery := Document.new(path)
	check(recovery.load_maps() == "" and recovery.has_draft(), "Local draft survives reload")
	check(recovery.restore_draft() == "" and recovery.dirty() and recovery.validate() == "", "Recover unsaved gates")
	check(recovery.save() == "" and not recovery.has_draft() and not recovery.dirty(), "Save clears recovery data")
	check(FileAccess.get_file_as_string(recovery.backup_path) == original, "Previous table preserved byte for byte")
	var saved := FileAccess.get_file_as_string(path)
	var result = JSON.parse_string(saved)
	check(result.trail == JSON.parse_string(original).trail, "Preserve unrelated maps")
	check(result.island.models == recovery.maps.island.models and result.island.extension == recovery.maps.island.extension,
		"Preserve imported models and unfamiliar fields")
	check(recovery.undo() == "bellshore" and recovery.dirty(), "Undo remains available after saving")
	recovery.save_draft()
	write(saved + "\n")
	check(recovery.save() != "" and FileAccess.get_file_as_string(path) == saved + "\n", "Reject external edits")
	check(recovery.load_maps() == "" and recovery.restore_draft() != "" and recovery.maps.has("island"), "Reject stale drafts")
	recovery.clear_draft()
	write('{"duplicate": {}, "duplicate": {}}')
	check(recovery.load_maps() != "" and recovery.maps.has("island"), "Bad source cannot replace working data")
	for location in [path, recovery.backup_path]:
		DirAccess.remove_absolute(location)
	test_layers()
	print("Map document tests finished with %d failure(s)" % failures)
	quit(1 if failures else 0)


func test_layers() -> void:
	var doc := Document.new()
	doc.maps.small = new_map()
	var row: Dictionary = doc.maps.small
	check(not Document.free_at(row, Vector2(-1.9, 1)), "Respect the edge of the map")
	for brush in ["t", "f", "r"]:
		row.paint.detail = [".....", ".....", "...%s." % brush, ".....", "....."]
		check(not Document.free_at(row, Vector2(0.7, 0.5)), "Solid brush checks player radius")
		check(Document.free_at(row, Vector2(0.7, -0.3)), "Round corners remain passable")
	for corrupt in [null, [], ["..."], [".....", ".....", ".....", ".....", "...?."], [".....", ".....", ".....", ".....", "...."]]:
		row.paint.detail = corrupt
		check("small" in doc.validate(), "Reject corrupt paint")
	row.paint.detail = [".....", ".....", "h....", ".....", "....."]
	check("small" in doc.validate(), "Tall grass needs a wild table")
	row.paint.erase("detail")
	row.events = [{"kind": "talk", "id": "speaker", "at": [0.5, 0.5]}]
	check(not Document.free_at(row, Vector2(0.5, 0.5)), "NPC blocks spawn")
	row.events = []
	row.trees = [[0.5, 0.5]]
	check(not Document.free_at(row, Vector2(0.5, 0.5)), "Legacy trees block spawn")
	row.trees = []
	row.houses = [{"at": [0.5, 0.5]}]
	check(not Document.free_at(row, Vector2(0.5, 0.5)), "Legacy house blocks spawn")
	row.houses = []
	row.barriers = [[0, 0, 1, 1]]
	check(not Document.free_at(row, Vector2(0.5, 0.5)), "Legacy barrier blocks spawn")
