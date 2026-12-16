extends SceneTree
## godot --headless --path . --script res://tests/paint_tools_test.gd
## Exercise the standalone painter's buttons, pointer handling and playtest scene.
## Inject a temporary document before the painter reads or writes anything.

const Painter = preload("res://addons/map_painter/painter.gd")
const Brush = preload("res://addons/map_painter/brush.gd")
const Document = preload("res://addons/map_painter/document.gd")
var path := "user://tools-test-%d-%d.json" % [OS.get_process_id(), Time.get_ticks_usec()]
var painter := Painter.new()
var board := painter.board
var failures := 0


func _initialize() -> void:
	run.call_deferred()


func check(ok: bool, message: String) -> void:
	if not ok:
		push_error(message)
		failures += 1


func stroke(code: String, tool: String, start: Vector2i, end: Vector2i, right := false) -> void:
	painter.tiles[code].pressed.emit()
	painter.tool_buttons[tool].pressed.emit()
	var click := InputEventMouseButton.new()
	click.button_index = MOUSE_BUTTON_RIGHT if right else MOUSE_BUTTON_LEFT
	click.pressed = true
	click.position = board._rect(start).get_center()
	board._gui_input(click)
	var motion := InputEventMouseMotion.new()
	motion.position = board._rect(end).get_center()
	board._gui_input(motion)
	click.position = motion.position
	click.pressed = false
	board._gui_input(click)


func run() -> void:
	var fixture := {"workshop": {"name": "Workshop", "spawn": [2.5, 2.5],
		"bounds": [-4, -3, 4, 4], "events": []}}
	var original := JSON.stringify(fixture)
	var file := FileAccess.open(path, FileAccess.WRITE)
	file.store_string(original)
	file.close()
	painter.doc = Document.new(path)
	root.add_child(painter)
	painter.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	await process_frame
	await process_frame
	check(board.id == "workshop" and painter.save_button.disabled, "Start with a clean temporary document")

	# One fast drag across eight tiles must interpolate every cell in one undo step.
	stroke("p", "brush", Vector2i(-4, -1), Vector2i(3, -1))
	check(board.map.paint.ground[2] == "pppppppp" and not painter.undo_button.disabled, "Interpolate line")
	painter.undo_button.pressed.emit()
	check(not board.map.has("paint") and painter.undo_button.disabled and not painter.redo_button.disabled, "Undo a complete drag")
	painter.redo_button.pressed.emit()
	check(board.map.paint.ground[2] == "pppppppp", "Redo a complete drag")
	stroke("w", "fill", Vector2i(-4, -3), Vector2i(-4, -3))
	check(board.map.paint.ground == ["wwwwwwww", "wwwwwwww", "pppppppp", "........",
		"........", "........", "........"], "Fill stops at a path")
	stroke("b", "rect", Vector2i(-1, -2), Vector2i(-2, -3))
	check(board.map.paint.ground.slice(0, 2) == ["wwbbwwww", "wwbbwwww"], "Reverse rectangle includes all four corners")

	var tile := Vector2i(-2, -2)
	stroke("x", "brush", tile, tile)
	stroke("#", "brush", tile, tile)
	stroke("x", "erase", tile, tile)
	check(not board.map.paint.has("detail") and Brush.read(board.map, "block", tile) == "#", "Erase only the detail layer")
	stroke("#", "brush", tile, tile, true)
	check(not board.map.paint.has("block") and Brush.read(board.map, "ground", tile) == "b", "Right erase exposes bridge")
	painter.size_picker.item_selected.emit(2)
	stroke("x", "brush", Vector2i(3, 3), Vector2i(3, 3))
	check(board.map.paint.detail.slice(5) == ["......xx", "......xx"], "Wide brush clips to map bounds")
	painter.size_picker.item_selected.emit(0)
	stroke("r", "brush", Vector2i(2, 2), Vector2i(2, 2))
	painter.test_button.pressed.emit()
	check(not painter.preview and "spawn" in painter.status.text, "Reject a blocked test spawn")
	painter.undo_button.pressed.emit()
	painter.test_button.pressed.emit()
	check(is_instance_valid(painter.preview), "Open test map with unsaved paint")
	if is_instance_valid(painter.preview):
		var session = painter.preview.get_child(0).get_child(0)
		var game = session.game
		check(game.mode == "field" and game.field.map_id == "workshop", "Enter the unsaved map")
		check(not game.field._free(Vector2(-3.5, -1.5)) and game.field._free(Vector2(-1.5, -1.5)),
			"Preview uses painted water and walkable bridge")
		var slot: String = game.journey.path
		check(slot.begins_with("user://map-test-") and game.journey.save("workshop", Vector2(2.5, 2.5)),
			"Test game uses a disposable save")
		session.get_node("Overlay/Close").pressed.emit()
		await process_frame
		check(not painter.preview and not FileAccess.file_exists(slot), "Close test and delete disposable save")
	check(painter.doc.dirty() and FileAccess.get_file_as_string(path) == original, "Preview leaves unsaved work intact")
	painter.save_button.pressed.emit()
	check(not painter.doc.dirty() and JSON.parse_string(FileAccess.get_file_as_string(path)).workshop.has("paint"),
		"Save button writes the temporary document")
	var doc := painter.doc
	painter.free()
	doc.clear_draft()
	for location in [path, doc.backup_path]:
		if FileAccess.file_exists(location):
			DirAccess.remove_absolute(location)
	print("Painter tool tests finished with %d failure(s)" % failures)
	quit(1 if failures else 0)
