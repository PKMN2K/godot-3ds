extends Control
## Standalone editor shell. Presentation is isolated from the project format
## and game runtime so an authored Grease Pencil theme can replace it later.
const Context = preload("context.gd")
const Store = preload("project_store.gd")
const Painter = preload("res://addons/map_painter/painter.gd")
const OpeningEditor = preload("opening_editor.gd")
const Database = preload("database.gd")
const CardEditor = preload("ctr_editor.gd")
const Dual = preload("res://dual_screen/dual.tscn")
var store := Store.new()
var status := Label.new()
var location := Label.new()
var body := VBoxContainer.new()
var nav := HBoxContainer.new()
var workspace: Control
var dialog := FileDialog.new()
var action := ""
var restore_path := ""
var card_path := ""
var zip_path := ""
var import_model: Button
var active_page := ""
var workspace_buttons: Array[Button] = []

func _ready() -> void:
	get_tree().auto_accept_quit = false
	var shell := VBoxContainer.new()
	shell.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	shell.add_theme_constant_override("separation", 8)
	add_child(shell)
	var margin := MarginContainer.new()
	for side in ["left", "right", "top"]:
		margin.add_theme_constant_override("margin_" + side, 12)
	shell.add_child(margin)
	var header := VBoxContainer.new()
	margin.add_child(header)
	var title := Label.new()
	title.text = ProjectSettings.get_setting("application/config/name")
	title.add_theme_font_size_override("font_size", 24)
	header.add_child(title)
	location.text = "No project open"
	location.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	header.add_child(location)
	var projects := HFlowContainer.new()
	header.add_child(projects)
	_button(projects, "New from demo", func(): _choose("new"))
	_button(projects, "New from 3DS", func(): _choose("source"))
	_button(projects, "Open project", func(): _choose("open"))
	_button(projects, "Restore checkpoint", func(): _choose("restore"))
	workspace_buttons.append(_button(projects, "Save checkpoint", func(): _choose("pack")))
	import_model = _button(projects, "Import GLB", func(): _choose("model"))
	workspace_buttons.append(import_model)
	header.add_child(nav)
	workspace_buttons.append(_button(nav, "Maps & events", func(): _show_page("maps")))
	workspace_buttons.append(_button(nav, "Database", func(): _show_page("database")))
	workspace_buttons.append(_button(nav, "Opening & title", func(): _opening(0)))
	workspace_buttons.append(_button(nav, "Professor intro", func(): _opening(2)))
	workspace_buttons.append(_button(nav, "Dual-screen playtest", func(): _show_page("play")))
	workspace_buttons.append(_button(nav, "Validate project", _validate))
	body.size_flags_vertical = SIZE_EXPAND_FILL
	shell.add_child(body)
	status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	shell.add_child(status)
	add_child(dialog)
	dialog.access = FileDialog.ACCESS_FILESYSTEM
	dialog.file_selected.connect(_selected)
	dialog.dir_selected.connect(_selected)
	_home()
	_refresh()

func _button(parent: Node, text: String, callback: Callable) -> Button:
	var button := Button.new()
	button.text = text
	button.custom_minimum_size.y = 38
	parent.add_child(button)
	button.pressed.connect(callback)
	return button

func _home() -> void:
	_clear()
	var welcome := Label.new()
	welcome.text = "Create a new adventure from the original Bellshore starter content, open an editable project, or restore a portable checkpoint."
	welcome.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	body.add_child(welcome)
	var hint := Label.new()
	hint.text = "%s opens an uncompressed Omega Ruby Rev 2 image with New from 3DS. Your edits stay in a separate project." % Context.EDITION
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	body.add_child(hint)

func _clear() -> void:
	if is_instance_valid(workspace):
		workspace.free()
		workspace = null
	for child in body.get_children():
		child.free()
	active_page = ""

func _opening(section: int) -> void:
	if active_page == "opening":
		if not is_instance_valid(workspace.preview):
			workspace._switch(section)
	elif _can_leave():
		_show_page("opening")
		workspace._switch(section)

func _can_leave() -> bool:
	if active_page == "card" and (workspace.busy() or workspace.dirty()):
		status.text = "Wait for the 3DS operation to finish." if workspace.busy() else "Save or revert 3DS settings first."
		return false
	if active_page == "opening" and workspace.dirty():
		status.text = "Stop the preview, then save or revert your opening changes first."
		return false
	if active_page == "maps" and (workspace.doc.dirty() or is_instance_valid(workspace.preview)):
		status.text = "Save or reload maps and finish the map preview first."
		return false
	if active_page == "database" and workspace.dirty():
		status.text = "Save or revert the current record first."
		return false
	return true

func _refresh() -> void:
	nav.visible = not store.is_card()
	import_model.visible = nav.visible
	for button in workspace_buttons:
		button.disabled = Context.root.is_empty()
	location.text = "No project open" if Context.root.is_empty() else Context.root.path_join(Store.MANIFEST)
	location.tooltip_text = location.text

func _choose(kind: String) -> void:
	if not _can_leave():
		return
	action = kind
	dialog.clear_filters()
	dialog.current_file = ""
	match kind:
		"source":
			dialog.title = "Select Omega Ruby Rev 2 or the first ZIP part"
			dialog.file_mode = FileDialog.FILE_MODE_OPEN_FILE
			dialog.add_filter("*.3ds,*.cci,*.zip,*.001", "3DS game or ZIP archive")
		"unpack":
			dialog.title = "Extract the original card to a new file outside the project"
			dialog.file_mode = FileDialog.FILE_MODE_SAVE_FILE
			dialog.add_filter("*.3ds", "3DS game")
			dialog.current_file = "Original.3ds"
		"new", "destination", "card_folder":
			dialog.title = "Choose a new project folder name (in an existing parent folder)"
			dialog.file_mode = FileDialog.FILE_MODE_SAVE_FILE
			dialog.add_filter("*.mteproj", "Project name")
			dialog.current_file = Context.EDITION + ".mteproj" if kind == "card_folder" else "My Adventure.mteproj"
		"open":
			dialog.title = "Open editable project"
			dialog.file_mode = FileDialog.FILE_MODE_OPEN_FILE
			dialog.add_filter("*.mteproj", Context.EDITION + " project")
		"restore":
			dialog.title = "Open checkpoint"
			dialog.file_mode = FileDialog.FILE_MODE_OPEN_FILE
			dialog.add_filter("*.mtepack", Context.EDITION + " checkpoint")
		"pack":
			dialog.title = "Save portable checkpoint (new filename)"
			dialog.file_mode = FileDialog.FILE_MODE_SAVE_FILE
			dialog.add_filter("*.mtepack", Context.EDITION + " checkpoint")
			dialog.current_file = Context.root.get_file() + ".mtepack"
		"model":
			dialog.title = "Import a self-contained GLB model"
			dialog.file_mode = FileDialog.FILE_MODE_OPEN_FILE
			dialog.add_filter("*.glb", "GLB model")
	dialog.popup_centered_ratio(0.8)

func _selected(path: String) -> void:
	var ok := false
	match action:
		"source":
			zip_path = ""
			if path.get_extension().to_lower() in ["zip", "001"]:
				zip_path = path
				_choose.call_deferred("unpack")
				return
			card_path = path
			_choose.call_deferred("card_folder")
			return
		"unpack":
			card_path = path
			_choose.call_deferred("card_folder")
			return
		"card_folder":
			var dest := path.get_base_dir().path_join(path.get_file().get_basename())
			_show_page("card", true)
			if zip_path.is_empty():
				workspace.attach(card_path, dest)
			else:
				workspace.unpack(zip_path, card_path, dest)
				zip_path = ""
			return
		"new":
			var dest := path.get_base_dir().path_join(path.get_file().get_basename())
			ok = store.create(dest, dest.get_file())
		"open":
			ok = store.activate(path)
		"restore":
			restore_path = path
			_choose.call_deferred("destination")
			return
		"destination":
			var dest := path.get_base_dir().path_join(path.get_file().get_basename())
			ok = store.restore(restore_path, dest)
		"pack":
			ok = store.pack(path)
			status.text = "Checkpoint saved: " + path if ok else store.error
			return
		"model":
			ok = store.import_model(path)
			status.text = "Model imported into models/: " + path.get_file() if ok else store.error
			return
	if not ok:
		status.text = store.error
		return
	_refresh()
	_show_page("card" if store.is_card() else "maps", true)
	if not store.is_card():
		status.text = "Project ready. Save changes inside each editor before making a checkpoint."

func _import_failed(message: String) -> void:
	_refresh()
	if Context.root.is_empty():
		active_page = ""
		_home()
	else:
		_show_page("card" if store.is_card() else "maps", true)
	status.text = message

func _validate() -> void:
	if not _can_leave():
		return
	status.text = "Project data validated." if store.validate_active() else store.error

func _show_page(page: String, force := false) -> void:
	if not force and (page == active_page or not _can_leave()):
		return
	if page == "play" and not store.validate_active():
		status.text = store.error
		return
	_clear()
	active_page = page
	status.text = ""
	match page:
		"card":
			workspace = CardEditor.new()
			workspace.project_created.connect(_refresh)
			workspace.import_failed.connect(_import_failed, CONNECT_DEFERRED)
		"opening":
			workspace = OpeningEditor.new()
		"maps":
			workspace = Painter.new()
		"database":
			workspace = Database.new()
		"play":
			var view := SubViewportContainer.new()
			view.stretch = true
			var sub := SubViewport.new()
			sub.size = Vector2i(1200, 650)
			sub.own_world_3d = true
			view.add_child(sub)
			var dual = Dual.instantiate()
			# Isolate editor playtest saves from a distributed game's player saves.
			dual.game.journey.path = "user://mte-playtest-%s.dat" % Context.scope()
			sub.add_child(dual)
			workspace = view
	workspace.size_flags_vertical = SIZE_EXPAND_FILL
	workspace.size_flags_horizontal = SIZE_EXPAND_FILL
	body.add_child(workspace)

func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST and not _can_leave():
		# Map Painter recovers drafts; avoid an accidental close with unsaved data.
		return
	if what == NOTIFICATION_WM_CLOSE_REQUEST:
		get_tree().quit()
