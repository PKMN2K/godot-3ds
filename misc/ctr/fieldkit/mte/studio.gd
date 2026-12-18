extends Control
## Desktop authoring only. Games run on the Nintendo 3DS target.
const Context = preload("context.gd")
const Store = preload("project_store.gd")
const Painter = preload("res://addons/map_painter/painter.gd")
const OpeningEditor = preload("opening_editor.gd")
const PokemonEditor = preload("pokemon_editor.gd")
const Database = preload("database.gd")
const IndependentEditor = preload("independent_editor.gd")
const CardEditor = preload("ctr_editor.gd")
const AssetDialog = preload("asset_dialog.gd")
const ProjectOpen = preload("project_open.gd")
var open_project := ProjectOpen.new()
var assets := AssetDialog.new()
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
var pokemon: Button
var pokedex: Button
var database: Button
var standalone: Button
var openings: Array[Button] = []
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
	_button(projects, "New standalone", func(): _choose("standalone"))
	_button(projects, "New from 3DS", func(): _choose("source"))
	_button(projects, "Open project", func(): _choose("open"))
	_button(projects, "Restore checkpoint", func(): _choose("restore"))
	workspace_buttons.append(_button(projects, "Save checkpoint", func(): _choose("pack")))
	_button(projects, "Asset backups…", _asset_backups)
	import_model = _button(projects, "Import GLB", func(): _choose("model"))
	workspace_buttons.append(import_model)
	header.add_child(nav)
	standalone = _button(nav, "Game, assets & CIA", func(): _show_page("standalone"))
	workspace_buttons.append(_button(nav, "Maps & events", func(): _show_page("maps")))
	pokemon = _button(nav, "Pokémon", func(): _show_page("pokemon"))
	pokedex = _button(nav, "Pokédex", func(): _show_page("pokedex"))
	database = _button(nav, "Database", func(): _show_page("database"))
	workspace_buttons.append_array([pokemon,pokedex,database])
	openings.append(_button(nav, "Opening & title", func(): _opening(0)))
	openings.append(_button(nav, "Professor intro", func(): _opening(2)))
	workspace_buttons.append_array(openings)
	workspace_buttons.append(_button(nav, "Validate project", _validate))
	body.size_flags_vertical = SIZE_EXPAND_FILL
	shell.add_child(body)
	status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	shell.add_child(status)
	add_child(dialog)
	dialog.access = FileDialog.ACCESS_FILESYSTEM
	dialog.file_selected.connect(_selected)
	dialog.dir_selected.connect(_selected)
	add_child(assets)
	assets.restored.connect(_restored_backup)
	add_child(open_project)
	open_project.opened.connect(_opened_project)
	_home()
	_refresh()

func _asset_backups() -> void:
	if _can_leave():
		assets.open_panel()

func _restored_backup() -> void:
	_refresh()
	_show_page("card" if store.is_card() else ("standalone" if store.is_independent() else "maps"),true)
	status.text = "Restored an editable copy. Select the original .3ds to resume map edits." if store.is_card() else "Restored an editable copy. Extra originals are in CustomAssets."

func _offer_open(path: String) -> void:
	if _can_leave():
		status.text = open_project.present(path)

func _opened_project(message: String) -> void:
	_refresh()
	_show_page("card" if store.is_card() else ("standalone" if store.is_independent() else "maps"),true)
	if not message.is_empty():
		status.text = message
	elif not store.is_card() and not store.is_independent():
		status.text = "Legacy Fieldkit project open for editing. Game builds require a 3DS source project."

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
	welcome.text = "Build a Nintendo 3DS game • Upper and lower screens"
	welcome.add_theme_font_size_override("font_size", 19)
	welcome.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	body.add_child(welcome)
	var hint := Label.new()
	hint.text = "New standalone   •   Start with a blank map and editable records. Add your own artwork and build an independent .cia. No game file required.\n\nNew from 3DS   •   Import your Omega Ruby Rev 2 image to edit the original game. Use a separate test profile to protect existing saves.\n\nChoose Open project to continue with local files or recover missing assets from backup ZIPs. Test both screens in Azahar."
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
		workspace._switch(section)
	elif _can_leave():
		_show_page("opening")
		workspace._switch(section)

func _can_leave() -> bool:
	if assets.busy() or open_project.busy():
		status.text = "Finish or cancel the asset backup first."
		return false
	if active_page == "standalone" and workspace.dirty():
		status.text = "Save or reload game settings first."
		return false
	if active_page == "card" and (workspace.busy() or workspace.dirty()):
		status.text = "Wait for the 3DS operation to finish." if workspace.busy() else "Save or revert your open record or 3DS settings first."
		return false
	if active_page == "opening" and workspace.dirty():
		status.text = "Save or revert your opening changes first."
		return false
	if active_page == "maps" and workspace.doc.dirty():
		status.text = "Save or reload maps first."
		return false
	if active_page in ["database","pokemon","pokedex"] and workspace.dirty():
		status.text = "Save or revert the current record first."
		return false
	return true

func _refresh() -> void:
	nav.visible = not Context.root.is_empty() and not store.is_card()
	standalone.visible = nav.visible and store.is_independent()
	pokemon.visible = standalone.visible
	pokedex.visible = standalone.visible
	database.text = "Moves, trainers & items" if standalone.visible else "Database"
	import_model.visible = nav.visible and not standalone.visible
	for button in openings:
		button.visible = import_model.visible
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
		"destination", "card_folder", "standalone":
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
		"standalone":
			var dest := path.get_base_dir().path_join(path.get_file().get_basename())
			ok = store.create_independent(dest,dest.get_file())
		"card_folder":
			var dest := path.get_base_dir().path_join(path.get_file().get_basename())
			_show_page("card", true)
			if zip_path.is_empty():
				workspace.attach(card_path, dest)
			else:
				workspace.unpack(zip_path, card_path, dest)
				zip_path = ""
			return
		"open":
			_offer_open.call_deferred(path)
			return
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
	_opened_project("")

func _import_failed(message: String) -> void:
	_refresh()
	if Context.root.is_empty():
		active_page = ""
		_home()
	else:
		_show_page("card" if store.is_card() else ("standalone" if store.is_independent() else "maps"), true)
	status.text = message

func _validate() -> void:
	if not _can_leave():
		return
	status.text = "Project data validated." if store.validate_active() else store.error

func _show_page(page: String, force := false) -> void:
	if not force and (page == active_page or not _can_leave()):
		return
	if page not in ["standalone", "card", "opening", "maps", "database", "pokemon", "pokedex"]:
		return
	_clear()
	active_page = page
	status.text = ""
	match page:
		"standalone":
			workspace = IndependentEditor.new()
		"card":
			workspace = CardEditor.new()
			workspace.project_created.connect(_refresh)
			workspace.import_failed.connect(_import_failed, CONNECT_DEFERRED)
		"opening":
			workspace = OpeningEditor.new()
		"maps":
			workspace = Painter.new()
		"pokemon","pokedex":
			workspace = PokemonEditor.new()
			workspace.dex = page=="pokedex"
		"database":
			workspace = Database.new()
	workspace.size_flags_vertical = SIZE_EXPAND_FILL
	workspace.size_flags_horizontal = SIZE_EXPAND_FILL
	body.add_child(workspace)

func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST and not _can_leave():
		# Map Painter recovers drafts; avoid an accidental close with unsaved data.
		return
	if what == NOTIFICATION_WM_CLOSE_REQUEST:
		get_tree().quit()
