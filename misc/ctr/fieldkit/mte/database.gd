extends VBoxContainer
## Runtime (not EditorPlugin) version of the data entry workflow.
const Context = preload("context.gd")
const Records = preload("res://addons/field_guide/records.gd")
const Fields = preload("record_fields.gd")
var tables := ["species", "moves", "trainers", "items"]
var import_moves: Button
var fields: Fields
var switch_view: Button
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
	if not Context.root.is_empty() and Context.read_table("adventure").has("standalone"):
		tables = ["moves", "trainers", "items"]
	var bar := HBoxContainer.new()
	add_child(bar)
	for widget in [table, entry, duplicate_button, copy_id, save_button]:
		bar.add_child(widget)
	for id in tables:
		table.add_item(id.capitalize())
	entry.size_flags_horizontal = SIZE_EXPAND_FILL
	copy_id.placeholder_text = "Unique record ID"
	copy_id.hide()
	duplicate_button.text = "Duplicate"
	save_button.text = "Save record"
	var revert := Button.new()
	revert.text = "Revert"
	bar.add_child(revert)
	if not Context.root.is_empty() and Context.read_table("adventure").has("standalone"):
		fields = Fields.new()
		fields.size_flags_vertical = SIZE_EXPAND_FILL
		add_child(fields)
		fields.changed.connect(func(content):
			code.text = content
			_refresh()
		)
		switch_view = Button.new()
		switch_view.text = "Advanced JSON"
		switch_view.pressed.connect(_switch_view)
		bar.add_child(switch_view)
		import_moves=Button.new()
		import_moves.text="Import moves…"
		import_moves.pressed.connect(_import_moves)
		bar.add_child(import_moves)
		code.hide()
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

func _switch_view() -> void:
	if fields.visible:
		fields.hide()
		code.show()
		switch_view.text = "Form fields"
		return
	var parser := JSON.new()
	if parser.parse(code.text) != OK or not parser.data is Dictionary or Records.index('{"row":'+code.text+'}').size() != 1:
		message.text = "Correct the JSON and any repeated keys first."
		return
	var id: String = tables[table.selected]
	var issue := Records.validate(id,parser.data)
	if not issue.is_empty():
		message.text = issue
		return
	fields.edit(id,parser.data)
	fields.show()
	code.hide()
	switch_view.text = "Advanced JSON"
	_refresh()

func dirty() -> bool:
	return adding or code.text != original

func _id() -> String:
	return entry.get_item_text(entry.selected) if entry.selected >= 0 else ""

func _load_table(desired := "") -> void:
	source = FileAccess.get_file_as_string(Context.table_path(tables[table.selected]))
	var parsed := Context.read_table(tables[table.selected])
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
	if fields and fields.visible:
		fields.edit(tables[table.selected],JSON.parse_string(original))
	updating = false
	_refresh()

func _refresh() -> void:
	if updating:
		return
	var changed := dirty()
	if import_moves:
		var crystals: bool = tables[table.selected]=="items" and Records.Battle.is_sun(Context.read_table("adventure").get("standalone",{}))
		import_moves.visible = crystals or tables[table.selected]=="moves"
		import_moves.text = "Add Z-Crystals" if crystals else "Import moves…"
		import_moves.disabled=changed
	table.disabled = changed
	entry.disabled = changed or entry.item_count == 0
	duplicate_button.disabled = entry.disabled
	save_button.disabled = not changed
	message.text = "Save or revert before switching." if changed else "Editing " + tables[table.selected] + " / " + _id()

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
	var issue := Records.save(tables[table.selected], key, code.text, source, adding)
	if not issue.is_empty():
		message.text = issue
		return
	_load_table(key)
	message.text = "Saved " + key + "."

func _import_moves() -> void:
	if tables[table.selected]=="items":
		var error := add_crystals()
		if error: message.text = error
		else:
			_load_table("crystal_normal")
			message.text = "Added missing Z-Crystals and the Adrenaline Orb. Existing items and starting inventory are unchanged."
		return
	var picker:=FileDialog.new()
	var sun := Records.Battle.is_sun(Context.read_table("adventure").get("standalone",{}))
	var game := "Ultra Sun" if sun else "Omega Ruby Rev 2 or Ultra Sun"
	picker.title="Select your "+game+" image"
	picker.file_mode=FileDialog.FILE_MODE_OPEN_FILE
	picker.access=FileDialog.ACCESS_FILESYSTEM
	picker.add_filter("*.3ds,*.cci",game)
	picker.canceled.connect(picker.queue_free)
	picker.file_selected.connect(func(path):
		picker.queue_free()
		var rows:=preload("move_profiles.gd").from_image(path,sun)
		if rows.has("error"):
			message.text=rows.error
			return
		var prompt:=ConfirmationDialog.new()
		prompt.title="Import standalone moves"
		prompt.dialog_text="Append missing records from move_001 through move_%03d? Existing edits stay unchanged. Missing Z bonuses on matching status moves will be filled in.\nThe new moves will be available in the level-up and egg move lists." % rows.size()
		prompt.confirmed.connect(func():
			prompt.queue_free()
			var issue:=append_moves(rows)
			if issue: message.text=issue
			else:
				_load_table("move_001")
				message.text="Imported missing move profiles. Existing records were preserved."
		)
		prompt.canceled.connect(prompt.queue_free)
		add_child(prompt)
		prompt.popup_centered()
	)
	add_child(picker)
	picker.popup_centered_ratio(0.8)

func append_moves(rows: Dictionary) -> String:
	var path:=Context.table_path("moves")
	if dirty() or tables[table.selected]!="moves" or not Context.read_table("adventure").has("standalone") or FileAccess.get_file_as_string(path)!=source:
		return "Reload the standalone move table first."
	var all:=Context.read_table("moves")
	var types:=Records.Battle.current_types()
	for key in rows:
		if all.has(key):
			var old: Dictionary = all[key]
			if rows[key].has("z_bonus") and old.get("category")=="status" and old.get("serial")==rows[key].get("serial") and not old.has("z_bonus"):
				old.z_bonus = rows[key].z_bonus
			continue
		var issue:=Records.validate("moves",rows[key],types)
		if issue: return key+" • "+issue
		all[key]=rows[key]
	if all.size()>1024: return "This import would exceed 1,024 moves."
	return _save_import("moves",path,all)

func add_crystals() -> String:
	var path := Context.table_path("items")
	if dirty() or tables[table.selected]!="items" or FileAccess.get_file_as_string(path)!=source or not Records.Battle.is_sun(Context.read_table("adventure").get("standalone",{})):
		return "Reload an Ultra Sun standalone item table first."
	var all := Context.read_table("items")
	all.merge(preload("z_moves.gd").battle_items())
	if all.size()>128: return "Adding all the crystals would exceed 128 items. Set the held effect on an individual item instead."
	return _save_import("items",path,all)

func _save_import(kind: String, path: String, all: Dictionary) -> String:
	var temp := Context.data_dir().path_join("."+kind+".tmp")
	if not Records._write_verified("user://field-guide-%s-%s.bak"%[Context.scope(),kind],source) or not Records._write_verified(temp,JSON.stringify(all,"  ",false)) or DirAccess.rename_absolute(temp,path)!=OK:
		return "Unable to save the "+kind+" table."
	return ""
