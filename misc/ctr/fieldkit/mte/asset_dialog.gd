extends Window
## Keep the current workspace (including a linked cartridge) alive during export.
signal restored
const Context = preload("context.gd")
const Backup = preload("asset_backup.gd")
const Catalog = preload("asset_catalog.gd")
const Part = preload("asset_zip.gd")
var tabs := TabContainer.new()
var selection := ItemList.new()
var limit := SpinBox.new()
var note := Label.new()
var meter := ProgressBar.new()
var show_folder: Button
var dismiss: Button
var picker := FileDialog.new()
var empty := Label.new()
var subtitle: Label
var remove: Button
var create: Button
var controls: Array[Button] = []
var action := ""
var first_part := ""
var last_project := ""
var destination := ""
var job: RefCounted
var thread := Thread.new()
var restoring := false

func _button(row: Control, caption: String, callback: Callable, primary := false) -> Button:
	var b := Button.new()
	b.text = caption
	b.custom_minimum_size.y = 36
	b.pressed.connect(callback)
	if primary:
		b.add_theme_color_override("font_color",Color("00796d"))
		b.custom_minimum_size.x = 172
	row.add_child(b)
	controls.append(b)
	return b

func _label(box: Control, caption: String, title_label := false) -> Label:
	var l := Label.new()
	l.text = caption
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	if title_label:
		l.add_theme_font_size_override("font_size",20)
		l.add_theme_color_override("font_color",Color("00796d"))
	box.add_child(l)
	return l

func _box(parent: Node, padding: int) -> VBoxContainer:
	var inset := MarginContainer.new()
	for side in ["left","right","top","bottom"]:
		inset.add_theme_constant_override("margin_"+side,padding)
	parent.add_child(inset)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation",10)
	inset.add_child(box)
	return box

func _spacer(row: Control, vertical := false) -> void:
	var gap := Control.new()
	if vertical:
		gap.size_flags_vertical = Control.SIZE_EXPAND_FILL
	else:
		gap.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(gap)

func _ready() -> void:
	title = "Asset backups"
	visible = false
	transient = true
	exclusive = true
	min_size = Vector2i(760,510)
	close_requested.connect(_close)
	var panel := PanelContainer.new()
	add_child(panel)
	panel.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var main := _box(panel,16)
	tabs.size_flags_vertical = Control.SIZE_EXPAND_FILL
	main.add_child(tabs)
	var export_page := _box(tabs,16)
	tabs.set_tab_title(0,"Back up project")
	subtitle = _label(export_page,"",true)
	subtitle.autowrap_mode = TextServer.AUTOWRAP_OFF
	subtitle.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_label(export_page,"Includes your saved project, maps, artwork, models, tilesets and CustomAssets folder. Keep the original ROM and player saves separately.")
	var source_row := HBoxContainer.new()
	export_page.add_child(source_row)
	var label := Label.new()
	label.text = "Additional originals"
	source_row.add_child(label)
	_spacer(source_row)
	_button(source_row,"Add folder…",_choose.bind("folder"))
	_button(source_row,"Add files…",_choose.bind("files"))
	remove = _button(source_row,"Remove",_remove_selected)
	remove.tooltip_text = "Remove from this backup list only"
	selection.select_mode = ItemList.SELECT_MULTI
	selection.size_flags_vertical = Control.SIZE_EXPAND_FILL
	selection.custom_minimum_size.y = 72
	selection.allow_reselect = true
	selection.auto_height = false
	selection.multi_selected.connect(func(_i,_b): _refresh_selection())
	export_page.add_child(selection)
	selection.add_child(empty)
	empty.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	empty.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	empty.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	empty.mouse_filter = Control.MOUSE_FILTER_IGNORE
	empty.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	empty.text = "Optional • Add a source folder to keep Blender or OBJ files with their textures."
	empty.add_theme_color_override("font_color",Color("516d84"))
	var row := HBoxContainer.new()
	export_page.add_child(row)
	var cap := Label.new()
	cap.text = "Maximum per ZIP"
	row.add_child(cap)
	limit.min_value = Part.MIN_MB
	limit.max_value = Part.MAX_MB
	limit.value = Part.MAX_MB
	limit.suffix = "MB"
	limit.custom_minimum_size.x = 130
	limit.update_on_text_changed = true
	row.add_child(limit)
	_spacer(row)
	create = _button(row,"Create ZIPs…",_choose.bind("output"),true)
	_label(export_page,"Large files split automatically. Choose a new folder outside the project for the numbered ZIPs.")
	var restore_page := _box(tabs,18)
	tabs.set_tab_title(1,"Restore from ZIP")
	_label(restore_page,"Continue from a saved backup",true)
	_label(restore_page,"1.   Keep all numbered ZIPs together in one folder. Leave them zipped.")
	_label(restore_page,"2.   Select any ZIP in the set, then name a new project folder.")
	_label(restore_page,"3.   Studio verifies the files, rejoins large assets and opens your editable copy.")
	restore_page.add_child(HSeparator.new())
	_label(restore_page,"Extra originals are restored under CustomAssets. For a ROM hack, select the same original .3ds when you resume map editing or build.")
	_label(restore_page,"Only restore backups you trust. Use Restore checkpoint for .mtepack files.")
	_spacer(restore_page,true)
	var restore_row := HBoxContainer.new()
	restore_page.add_child(restore_row)
	_spacer(restore_row)
	_button(restore_row,"Choose a ZIP…",_choose.bind("zip"),true)
	main.add_child(meter)
	meter.custom_minimum_size.y = 20
	meter.visible = false
	var bottom := HBoxContainer.new()
	main.add_child(bottom)
	note.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	note.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	note.max_lines_visible = 3
	bottom.add_child(note)
	show_folder = _button(bottom,"Open folder",func(): OS.shell_open(destination))
	show_folder.visible = false
	dismiss = _button(bottom,"Close",_close)
	controls.erase(dismiss)
	add_child(picker)
	picker.access = FileDialog.ACCESS_FILESYSTEM
	picker.dir_selected.connect(_selected)
	picker.file_selected.connect(_selected)
	picker.files_selected.connect(_append_sources)
	set_process(false)

func _message(text: String, failed := false) -> void:
	note.text = text
	note.tooltip_text = text
	note.add_theme_color_override("font_color",Color("a23527") if failed else Color("375677"))

func open_panel() -> void:
	if Context.root != last_project:
		selection.clear()
	last_project = Context.root
	var active := not Context.root.is_empty()
	subtitle.text = Context.root.get_file()
	subtitle.tooltip_text = Context.root
	tabs.set_tab_disabled(0,not active)
	tabs.current_tab = 0 if active else 1
	show_folder.visible = false
	_message("Open a project to create a backup." if not active else "Only saved changes are included.")
	_refresh_selection()
	popup_centered(Vector2i(836,542))

func _refresh_selection() -> void:
	empty.visible = selection.item_count == 0
	remove.disabled = busy() or selection.get_selected_items().is_empty()

func _remove_selected() -> void:
	var selected := selection.get_selected_items()
	selected.reverse()
	for i in selected:
		selection.remove_item(i)
	_refresh_selection()

func _sources() -> PackedStringArray:
	var paths := PackedStringArray()
	for i in selection.item_count:
		paths.append(selection.get_item_metadata(i))
	return paths

func _append_sources(paths: PackedStringArray) -> void:
	var prior := _sources()
	for path in paths:
		if not prior.has(path):
			var i := selection.add_item(path)
			selection.set_item_metadata(i,path)
			selection.set_item_tooltip(i,path)
			prior.append(path)
	_refresh_selection()

func _choose(kind: String) -> void:
	if busy():
		return
	action = kind
	picker.clear_filters()
	picker.current_file = ""
	match kind:
		"folder":
			picker.title = "Add a source folder with its subfolders"
			picker.file_mode = FileDialog.FILE_MODE_OPEN_DIR
		"files":
			picker.title = "Choose custom source assets"
			picker.file_mode = FileDialog.FILE_MODE_OPEN_FILES
			for label in Catalog.FORMATS:
				picker.add_filter("*."+Catalog.FORMATS[label].replace(" ",",*."),label)
		"zip":
			picker.title = "Choose any numbered asset ZIP"
			picker.file_mode = FileDialog.FILE_MODE_OPEN_FILE
			picker.add_filter("*.zip","MTE-OR asset backup")
		"output","destination":
			var exporting := kind == "output"
			picker.title = "Name a new backup folder" if exporting else "Name a new project folder"
			picker.file_mode = FileDialog.FILE_MODE_SAVE_FILE
			var parent := OS.get_system_dir(OS.SYSTEM_DIR_DOWNLOADS) if exporting else first_part.get_base_dir().get_base_dir()
			if not parent.is_empty() and DirAccess.dir_exists_absolute(parent):
				picker.current_dir = parent
			var stamp := Time.get_datetime_string_from_system().replace(":","").replace("T","-")
			var base := Context.root.get_file() if exporting else first_part.get_file().get_slice("-Assets-",0).get_basename()
			picker.current_file = base.left(40) + ("-Backup-" if exporting else "-Restored-") + stamp
	picker.popup_centered_ratio(0.9)

func _selected(path: String) -> void:
	match action:
		"folder","files":
			_append_sources(PackedStringArray([path]))
		"zip":
			first_part = path
			_choose.call_deferred("destination")
		"output","destination":
			_start(path,action == "destination")


func busy() -> bool:
	return thread.is_started()

func _lock(running: bool) -> void:
	for button in controls:
		button.disabled = running
	tabs.set_tab_disabled(0,running or Context.root.is_empty())
	tabs.set_tab_disabled(1,running)
	limit.editable = not running
	meter.visible = running
	dismiss.text = "Cancel" if running else "Close"
	dismiss.disabled = false
	if not running:
		_refresh_selection()

func _start(path: String, restore: bool) -> void:
	if busy():
		return
	restoring = restore
	destination = path
	show_folder.visible = false
	var backup := Backup.new()
	job = backup
	var task := backup.unpack.bind(first_part,path,_report) if restoring else backup.export_set.bind(path,int(limit.value),_sources(),_report)
	meter.value = 0
	_message("Checking project files…")
	if thread.start(task) != OK:
		_message("Could not start the backup worker.",true)
		return
	_lock(true)
	set_process(true)

func _report(value: int, message: String) -> void:
	_update.call_deferred(value,message)

func _update(value: int, message: String) -> void:
	if busy() and not dismiss.disabled:
		meter.value = value
		_message(message)

func _process(_delta: float) -> void:
	if thread.is_alive():
		return
	set_process(false)
	var done = thread.wait_to_finish()
	if done and restoring:
		done = job.finish_restore()
	_lock(false)
	if not done:
		_message(job.error if not job.error.is_empty() else "Could not complete this operation.",true)
		return
	show_folder.visible = true
	show_folder.tooltip_text = destination
	_message(("Project restored  •  " if restoring else "Verified  •  ") + job.summary() + "\n" + destination)
	if restoring:
		selection.clear()
		_refresh_selection()
		last_project = Context.root
		subtitle.text = Context.root.get_file()
		subtitle.tooltip_text = Context.root
		restored.emit()

func _close() -> void:
	if busy():
		dismiss.disabled = true
		job.cancel()
		_message("Canceling and cleaning up…")
	else:
		hide()

func _exit_tree() -> void:
	if busy():
		job.cancel()
		var done = thread.wait_to_finish()
		if done and restoring:
			job.finish_restore()
