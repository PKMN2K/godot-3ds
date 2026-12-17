extends VBoxContainer
## Runtime (not EditorPlugin) version of the data entry workflow.
const Context = preload("context.gd")
const Records = preload("res://addons/field_guide/records.gd")
const TABLES := ["species", "moves", "trainers", "items"]
var table := OptionButton.new()
var entry := OptionButton.new()
var copy_id := LineEdit.new()
var code := CodeEdit.new()
var message := Label.new()
var save_button := Button.new()
var duplicate_button := Button.new()
var source := ""
var original := ""
var adding := false
var updating := false

func _ready() -> void:
	var bar := HBoxContainer.new()
	add_child(bar)
	for widget in [table, entry, duplicate_button, copy_id, save_button]:
		bar.add_child(widget)
	for id in TABLES:
		table.add_item(id.capitalize())
	entry.size_flags_horizontal = SIZE_EXPAND_FILL
	copy_id.placeholder_text = "Unique record ID"
	copy_id.hide()
	duplicate_button.text = "Duplicate"
	save_button.text = "Save record"
	var revert := Button.new()
	revert.text = "Revert"
	bar.add_child(revert)
	code.size_flags_vertical = SIZE_EXPAND_FILL
	code.gutters_draw_line_numbers = true
	code.wrap_mode = TextEdit.LINE_WRAPPING_BOUNDARY
	add_child(code)
	message.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	add_child(message)
	table.item_selected.connect(func(_i): _load_table())
	entry.item_selected.connect(func(_i): _select())
	duplicate_button.pressed.connect(_duplicate)
	save_button.pressed.connect(_save)
	revert.pressed.connect(func(): _load_table(_id()))
	code.text_changed.connect(_refresh)
	_load_table()

func dirty() -> bool:
	return adding or code.text != original

func _id() -> String:
	return entry.get_item_text(entry.selected) if entry.selected >= 0 else ""

func _load_table(desired := "") -> void:
	source = FileAccess.get_file_as_string(Context.table_path(TABLES[table.selected]))
	var parsed := Context.read_table(TABLES[table.selected])
	entry.clear()
	for key in parsed:
		entry.add_item(key)
		if key == desired:
			entry.select(entry.item_count - 1)
	_select()

func _select() -> void:
	adding = false
	copy_id.hide()
	var spans := Records.index(source)
	var span: Vector2i = spans.get(_id(), Vector2i.ZERO)
	original = source.substr(span.x, span.y - span.x)
	updating = true
	code.text = original
	code.clear_undo_history()
	updating = false
	_refresh()

func _refresh() -> void:
	if updating:
		return
	var changed := dirty()
	table.disabled = changed
	entry.disabled = changed or entry.item_count == 0
	duplicate_button.disabled = entry.disabled
	save_button.disabled = not changed
	message.text = "Save or revert before switching." if changed else "Editing " + TABLES[table.selected] + " / " + _id()

func _duplicate() -> void:
	adding = true
	copy_id.text = _id() + "_copy"
	copy_id.show()
	copy_id.grab_focus()
	_refresh()

func _save() -> void:
	var key := copy_id.text.strip_edges() if adding else _id()
	if not key.is_valid_ascii_identifier():
		message.text = "Use an identifier with letters, digits and underscores."
		return
	var issue := Records.save(TABLES[table.selected], key, code.text, source, adding)
	if not issue.is_empty():
		message.text = issue
		return
	_load_table(key)
	message.text = "Saved " + key + "."
