@tool
extends EditorPlugin

const Records = preload("records.gd")
const TABLES = ["species", "moves", "maps", "trainers", "items"]
const DRAFT = "user://field-guide-draft.json"

var panel := VBoxContainer.new()
var table := OptionButton.new()
var entry := OptionButton.new()
var new_id := LineEdit.new()
var duplicate_button := Button.new()
var save_button := Button.new()
var reset_button := Button.new()
var code := CodeEdit.new()
var status := Label.new()
var confirm := ConfirmationDialog.new()

var source := ""
var spans := {}
var original := ""


func _enter_tree() -> void:
	var bar := HBoxContainer.new()
	panel.add_child(bar)
	for widget in [table, entry, duplicate_button, new_id, reset_button, save_button]:
		bar.add_child(widget)
	for name_id in TABLES:
		table.add_item(name_id.capitalize())
	entry.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	entry.fit_to_longest_item = false
	new_id.placeholder_text = "New ID"
	new_id.custom_minimum_size.x = 160
	new_id.hide()
	duplicate_button.text = "Duplicate"
	reset_button.text = "Reload"
	save_button.text = "Save entry"
	code.custom_minimum_size.y = 190 * EditorInterface.get_editor_scale()
	code.size_flags_vertical = Control.SIZE_EXPAND_FILL
	code.gutters_draw_line_numbers = true
	code.wrap_mode = TextEdit.LINE_WRAPPING_BOUNDARY
	var colors := CodeHighlighter.new()
	var theme := EditorInterface.get_editor_settings()
	colors.number_color = theme.get_setting("text_editor/theme/highlighting/number_color")
	colors.symbol_color = theme.get_setting("text_editor/theme/highlighting/symbol_color")
	colors.add_color_region('"', '"', theme.get_setting("text_editor/theme/highlighting/string_color"))
	code.syntax_highlighter = colors
	panel.add_child(code)
	status.clip_text = true
	panel.add_child(status)
	confirm.dialog_text = "Discard your edits and reload from disk?"
	panel.add_child(confirm)
	table.item_selected.connect(func(_i): _load_table())
	entry.item_selected.connect(func(_i): _select_entry())
	code.text_changed.connect(_refresh)
	duplicate_button.pressed.connect(_duplicate_entry)
	save_button.pressed.connect(_save)
	reset_button.pressed.connect(_reset)
	confirm.confirmed.connect(_discard)
	add_control_to_bottom_panel(panel, "Field Guide")
	_load_table()
	_restore_draft()


func _exit_tree() -> void:
	if _dirty():
		var file := FileAccess.open(DRAFT, FileAccess.WRITE)
		if file:
			file.store_string(JSON.stringify([table.selected, _id(), source, new_id.visible, new_id.text, code.text]))
		else:
			push_error("Cannot write the Field Guide draft.")
	remove_control_from_bottom_panel(panel)
	panel.free()


func _id() -> String:
	return entry.get_item_text(entry.selected) if entry.selected >= 0 else ""


func _dirty() -> bool:
	return code.text != original or new_id.visible


func _refresh() -> void:
	table.disabled = _dirty()
	entry.disabled = _dirty() or spans.is_empty()
	duplicate_button.disabled = entry.disabled
	save_button.disabled = not _dirty()
	reset_button.text = "Revert" if _dirty() else "Reload"
	_message("Save or revert before switching entries." if _dirty() else "Editing " + _path())


func _message(value: String) -> void:
	status.text = value
	status.tooltip_text = value


func _path() -> String:
	return "res://data/%s.json" % TABLES[table.selected]


func _load_table(desired := "") -> void:
	source = FileAccess.get_file_as_string(_path())
	var parsed = JSON.parse_string(source)
	spans = Records.index(source) if parsed is Dictionary else {}
	entry.clear()
	if not parsed is Dictionary or spans.size() != parsed.size() or not parsed.values().all(func(v): return v is Dictionary):
		spans.clear()
	for key in spans:
		entry.add_item(key)
		if key == desired:
			entry.select(entry.item_count - 1)
	_select_entry()


func _select_entry() -> void:
	new_id.hide()
	new_id.clear()
	code.editable = not spans.is_empty()
	var span: Vector2i = spans.get(_id(), Vector2i.ZERO)
	original = source.substr(span.x, span.y - span.x).replace("\n  ", "\n")
	code.text = original
	code.clear_undo_history()
	_refresh()
	if spans.is_empty():
		_message("Check %s for missing data, invalid JSON or duplicate keys. Then reload." % _path())


func _duplicate_entry() -> void:
	new_id.show()
	new_id.text = _id() + "_copy"
	new_id.grab_focus()
	new_id.select_all()
	_refresh()
	_message("Enter a unique ID for the copy and save. The original will stay unchanged.")


func _reset() -> void:
	if _dirty():
		confirm.popup_centered()
	else:
		_load_table(_id())


func _discard() -> void:
	_clear_draft()
	_load_table(_id())


func _restore_draft() -> void:
	if not FileAccess.file_exists(DRAFT):
		return
	var draft = JSON.parse_string(FileAccess.get_file_as_string(DRAFT))
	if not draft is Array or draft.size() != 6 or not draft[0] is float or draft[0] < 0 or draft[0] >= TABLES.size():
		return
	if not draft[1] is String or not draft[2] is String or not draft[3] is bool or not draft[4] is String or not draft[5] is String:
		return
	table.select(int(draft[0]))
	_load_table(draft[1])
	# A stale draft still uses the old snapshot, so saving cannot replace external edits.
	source = draft[2]
	new_id.visible = draft[3]
	new_id.text = draft[4]
	code.text = draft[5]
	_refresh()
	_message("Recovered an unsaved draft. Copy your edits before reloading if the file changed.")


func _clear_draft() -> void:
	if FileAccess.file_exists(DRAFT):
		DirAccess.remove_absolute(DRAFT)


func _save() -> void:
	var key := new_id.text.strip_edges() if new_id.visible else _id()
	if new_id.visible and (not key.is_valid_ascii_identifier() or spans.has(key)):
		_message("Choose a new ID using letters, digits and underscores. Start with a letter or underscore.")
		return
	var error := Records.save(TABLES[table.selected], key, code.text, source, new_id.visible)
	if not error.is_empty():
		_message(error)
		return
	_clear_draft()
	EditorInterface.get_resource_filesystem().update_file(_path())
	_load_table(key)
	if table.selected == TABLES.find("items") and key not in ["tonic", "prism", "berry"]:
		_message("Saved %s. Add gameplay support for this new item ID before using it." % key)
	else:
		_message("Saved %s. Restart the running game to use the new data." % key)
