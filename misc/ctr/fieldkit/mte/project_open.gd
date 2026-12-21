extends Window
## Show the recovery choice before validating models or opening artwork.
signal opened(message: String)
const Store = preload("project_store.gd")
const Recovery = preload("project_recovery.gd")
var store := Store.new()
var path := ""
var recovery: Recovery
var thread := Thread.new()
var picker := FileDialog.new()
var project_name := Label.new()
var location := Label.new()
var info := Label.new()
var note := Label.new()
var meter := ProgressBar.new()
var backups := ItemList.new()
var empty := Label.new()
var plain: Button
var browse: Button
var remove: Button
var recover: Button
var cancel_button: Button
var only_manifest := false

func _button(row: Control, caption: String, handler: Callable) -> Button:
	var b := Button.new()
	b.text = caption
	b.custom_minimum_size.y = 36
	b.pressed.connect(handler)
	row.add_child(b)
	return b

func _gap(row: HBoxContainer) -> void:
	var gap := Control.new()
	gap.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(gap)

func _ready() -> void:
	visible = false
	title = "Open project"
	min_size = Vector2i(735,464)
	transient = true
	exclusive = true
	close_requested.connect(_close)
	var panel := PanelContainer.new()
	add_child(panel)
	panel.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var pad := MarginContainer.new()
	panel.add_child(pad)
	for edge in ["top","bottom","left","right"]:
		pad.add_theme_constant_override("margin_"+edge,18)
	var main := VBoxContainer.new()
	main.add_theme_constant_override("separation",9)
	pad.add_child(main)
	project_name.add_theme_font_size_override("font_size",21)
	project_name.add_theme_color_override("font_color",Color("00796d"))
	for label in [project_name,location]:
		label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		main.add_child(label)
	location.add_theme_color_override("font_color",Color("516d84"))
	main.add_child(HSeparator.new())
	info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	main.add_child(info)
	var row := HBoxContainer.new()
	main.add_child(row)
	var heading := Label.new()
	heading.text = "Asset backups"
	row.add_child(heading)
	_gap(row)
	browse = _button(row,"Add backup ZIPs…",_pick)
	remove = _button(row,"Remove",_remove_selected)
	remove.tooltip_text = "Remove the selection from this list only"
	backups.size_flags_vertical = Control.SIZE_EXPAND_FILL
	backups.custom_minimum_size.y = 66
	backups.select_mode = ItemList.SELECT_MULTI
	backups.multi_selected.connect(func(_i,_v): _buttons())
	main.add_child(backups)
	backups.add_child(empty)
	empty.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	empty.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	empty.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	empty.add_theme_color_override("font_color",Color("516d84"))
	empty.mouse_filter = Control.MOUSE_FILTER_IGNORE
	empty.text = "Choose any numbered ZIP. Keep all parts of that set in the same folder."
	main.add_child(meter)
	meter.custom_minimum_size.y = 22
	note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	note.max_lines_visible = 3
	note.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	main.add_child(note)
	var actions := HBoxContainer.new()
	main.add_child(actions)
	cancel_button = _button(actions,"Cancel",_close)
	_gap(actions)
	plain = _button(actions,"Open project only",_plain)
	recover = _button(actions,"Open with backups",_recover)
	recover.add_theme_color_override("font_color",Color("00796d"))
	add_child(picker)
	picker.access = FileDialog.ACCESS_FILESYSTEM
	picker.file_mode = FileDialog.FILE_MODE_OPEN_FILES
	picker.title = "Choose a ZIP from each matching MTE-OR backup"
	picker.add_filter("*.zip","MTE-OR asset backups")
	picker.files_selected.connect(_add)
	set_process(false)

func busy() -> bool:
	return thread.is_started()

func _message(text: String, issue := false) -> void:
	note.text = text
	note.tooltip_text = text
	note.add_theme_color_override("font_color",Color("a23527") if issue else Color("375677"))

func _buttons() -> void:
	var running := busy()
	browse.disabled = running
	remove.disabled = running or backups.get_selected_items().is_empty()
	plain.disabled = running or only_manifest
	recover.disabled = running or backups.item_count == 0
	meter.visible = running
	empty.visible = backups.item_count == 0
	cancel_button.text = "Stop" if running else "Cancel"
	cancel_button.disabled = false

func present(selected: String) -> String:
	if busy():
		return "Wait for recovery to finish."
	path = ProjectSettings.globalize_path(selected).simplify_path()
	if path.get_file() != Store.MANIFEST or not FileAccess.file_exists(path):
		return "Select project.mteproj in a project folder."
	var meta := store._manifest(path.get_base_dir())
	if meta.is_empty():
		return "Unrecognized or unsupported project manifest."
	only_manifest = Recovery.no_data(path.get_base_dir())
	project_name.text = meta.title
	location.text = path
	location.tooltip_text = path
	backups.clear()
	picker.current_dir = path.get_base_dir()
	picker.current_file = ""
	if only_manifest:
		info.text = "This folder has no project data. Choose one matching ZIP set to recover its saved data and assets here. Existing files stay in place."
		recover.text = "Recover and open"
		_message("The project file alone cannot open a game. Choose a backup you trust.")
	else:
		info.text = "Open your saved project as it is, or add backups to recover missing assets. Your current files, maps and settings take priority."
		recover.text = "Open with backups"
		_message("Choose trusted backups from this project. For missing files, the first backup listed takes priority.")
	_buttons()
	popup_centered(Vector2i(796,490))
	if only_manifest:
		browse.grab_focus()
	else:
		plain.grab_focus()
	return ""

func _pick() -> void:
	if not busy():
		picker.popup_centered_ratio(0.9)

func _paths() -> PackedStringArray:
	var result := PackedStringArray()
	for i in backups.item_count:
		result.append(backups.get_item_metadata(i))
	return result

func _add(paths: PackedStringArray) -> void:
	if busy():
		return
	var listed := _paths()
	for item in paths:
		if not listed.has(item):
			var i := backups.add_item(item.get_file() + "    •    " + item.get_base_dir())
			backups.set_item_metadata(i,item)
			backups.set_item_tooltip(i,item)
			listed.append(item)
	_buttons()
	_message("All numbered parts are found automatically. The backup must match this project.")
	recover.grab_focus()

func _remove_selected() -> void:
	var selected := backups.get_selected_items()
	selected.reverse()
	for i in selected:
		backups.remove_item(i)
	_buttons()

func _plain() -> void:
	if busy() or only_manifest:
		return
	if not store.activate(path):
		_message(store.error if "ROM" in store.error else store.error + "  Add matching backup ZIPs to recover missing assets.",true)
		return
	hide()
	opened.emit("")

func _recover() -> void:
	if busy() or backups.item_count == 0:
		return
	recovery = Recovery.new()
	meter.value = 0
	_message("Verifying project and backup files…")
	if thread.start(recovery.prepare.bind(path,_paths(),only_manifest,_report)) != OK:
		_message("Could not start the recovery worker.",true)
		return
	_buttons()
	set_process(true)

func _report(value: int, message: String) -> void:
	_update.call_deferred(value,message)

func _update(value: int, message: String) -> void:
	if busy() and not cancel_button.disabled:
		meter.value = value
		_message(message)

func _process(_delta: float) -> void:
	if thread.is_alive():
		return
	set_process(false)
	var ready_to_open = thread.wait_to_finish()
	_buttons()
	if not ready_to_open or not recovery.finish_open():
		_message(recovery.error if not recovery.error.is_empty() else "Recovery failed. Check the selected ZIPs.",true)
		return
	hide()
	opened.emit("Opened project  •  %d files recovered  •  %d existing files kept" % [recovery.added,recovery.kept])

func _close() -> void:
	if busy():
		cancel_button.disabled = true
		recovery.cancel()
		_message("Stopping recovery…")
	else:
		hide()

func _exit_tree() -> void:
	if busy():
		recovery.cancel()
		if thread.wait_to_finish():
			recovery.finish_open()
