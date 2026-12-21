@tool
extends RefCounted
## Session routing only. Unopened editor tests use built-in record templates.
const EDITION := "MTE-3DS"

static var root := ""
static var project_id := ""
# Installed by the desktop shell for every project activation, including recovery.
static var source_check := Callable()

static func data_dir() -> String:
	return root.path_join("data") if not root.is_empty() else "res://data"

static func table_path(id: String) -> String:
	return data_dir().path_join(id + ".json")

static func read_table(id: String) -> Dictionary:
	var value = JSON.parse_string(FileAccess.get_file_as_string(table_path(id)))
	# JSON parses numbers as floats. Cartridge slot membership, equality, and
	# conflict checks require the same integer IDs as the original game tables.
	if id == "cartridge" and value is Dictionary:
		return _card_integers(value)
	return value if value is Dictionary else {}

static func _card_integers(value):
	if value is float and is_finite(value) and absf(value)<2147483648.0 and floor(value)==value:
		return int(value)
	if value is Dictionary:
		for key in value:
			value[key] = _card_integers(value[key])
	elif value is Array:
		for i in value.size():
			value[i] = _card_integers(value[i])
	return value

static func scope() -> String:
	return "demo" if root.is_empty() else root.sha256_text().left(20)

static func model_instance(path: String) -> Node3D:
	if root.is_empty():
		if ResourceLoader.exists(path, "PackedScene"):
			var scene := load(path) as PackedScene
			if scene:
				var node := scene.instantiate()
				if node is Node3D:
					return node
				node.free()
		return null
	# Project assets are external, not imported into the editor's own res://.
	# Only self-contained GLB models are supported in v1.
	if not path.begins_with("res://models/"):
		return null
	var relative := path.trim_prefix("res://")
	if relative.contains("..") or relative.contains("\\") or not relative.ends_with(".glb"):
		return null
	var model := root.path_join(relative)
	if not FileAccess.file_exists(model):
		return null
	var document := GLTFDocument.new()
	var state := GLTFState.new()
	if document.append_from_file(model, state) != OK:
		return null
	var node := document.generate_scene(state)
	if node is Node3D:
		return node
	if node:
		node.free()
	return null
