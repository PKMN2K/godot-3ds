@tool
extends EditorPlugin

const Painter = preload("res://addons/map_painter/painter.gd")
var screen


func _enter_tree() -> void:
	if DisplayServer.get_name() == "headless":
		return
	screen = Painter.new()
	EditorInterface.get_editor_main_screen().add_child(screen)
	screen.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	screen.saved.connect(func(): EditorInterface.get_resource_filesystem().update_file("res://data/maps.json"))
	_make_visible(false)


func _exit_tree() -> void:
	if is_instance_valid(screen):
		screen.free()


func _has_main_screen() -> bool:
	return DisplayServer.get_name() != "headless"


func _get_plugin_name() -> String:
	return "Map Painter"


func _get_plugin_icon() -> Texture2D:
	return EditorInterface.get_base_control().get_theme_icon("TileMap", "EditorIcons")


func _make_visible(on: bool) -> void:
	if is_instance_valid(screen):
		screen.visible = on
		if on:
			screen.refresh_disk()
