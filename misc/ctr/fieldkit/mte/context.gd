@tool
extends RefCounted
## Session routing only. The legacy Fieldkit demo still works when no project is open.
const EDITION := "MTE-OR"

static var root := ""
static var project_id := ""

static func data_dir() -> String:
	return root.path_join("data") if not root.is_empty() else "res://data"

static func table_path(id: String) -> String:
	return data_dir().path_join(id + ".json")

static func read_table(id: String) -> Dictionary:
	var value = JSON.parse_string(FileAccess.get_file_as_string(table_path(id)))
	return value if value is Dictionary else {}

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
