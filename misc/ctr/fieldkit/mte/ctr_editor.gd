extends VBoxContainer
## The edit plan is portable. The selected source path only lives in memory.
signal project_created
signal import_failed(message: String)

const Context = preload("context.gd")
const Store = preload("project_store.gd")
const Maps = preload("map_tools.gd")
const MapPanel = preload("map_panel.gd")
const Card = preload("ctr_image.gd")
const PokemonEditor = preload("pokemon_editor.gd")
const CardData = preload("pokemon_card.gd")
var catalog: CardData
var editor: PokemonEditor
var show_dex := false
var last_mon := "1"
var store := Store.new()
var plan := {}
var original := {}
var source_path := ""
var card := Card.new()
var builder := Card.new()
var thread := Thread.new()
var task := ""
var pending := ""
var destination := ""
var dialog := FileDialog.new()
var intro := VBoxContainer.new()
var source_row := HBoxContainer.new()
var info := Label.new()
var options := VBoxContainer.new()
var maps := MapPanel.new()
var english := LineEdit.new()
var edits := Label.new()
var progress := ProgressBar.new()
var status := Label.new()

func _text(parent: Node, value: String, size := 16) -> Label:
	var label := Label.new()
	label.text = value
	label.add_theme_font_size_override("font_size", size)
	parent.add_child(label)
	return label

func _button(parent: Node, value: String, handler: Callable) -> Button:
	var button := Button.new()
	button.text = value
	button.custom_minimum_size.y = 38
	button.pressed.connect(handler)
	parent.add_child(button)
	return button

func _ready() -> void:
	add_theme_constant_override("separation", 12)
	add_child(intro)
	_text(intro, "Nintendo 3DS  •  Dual screen", 22)
	_text(intro, "Omega Ruby  •  CTR-P-ECRA  •  Rev 2     |     Adding zones expands the game executable in the build. The original image stays unchanged.")
	add_child(source_row)
	_button(source_row, "Select original .3ds", _select.bind(false))
	source_row.add_child(info)
	info.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	info.size_flags_horizontal = SIZE_EXPAND_FILL
	add_child(options)
	options.add_theme_constant_override("separation", 10)
	options.hide()
	var title_row := HBoxContainer.new()
	options.add_child(title_row)
	_text(title_row, "English app label   ")
	title_row.add_child(english)
	english.size_flags_horizontal = SIZE_EXPAND_FILL
	english.max_length = 63
	english.text_changed.connect(func(value): plan.english_title = value.strip_edges(); _summary())
	options.add_child(HSeparator.new())
	var data := HBoxContainer.new()
	options.add_child(data)
	_button(data,"Pokémon",open_entries.bind(false))
	_button(data,"Pokédex",open_entries.bind(true))
	data.add_child(edits)
	_text(options,"Pokémon    •    Edit stats, abilities, growth, moves and evolutions.")
	_text(options,"Pokédex     •    Edit English entries, classification, measurements and color.")
	options.add_child(HSeparator.new())
	var actions := HBoxContainer.new()
	options.add_child(actions)
	_button(actions, "Save settings", _save)
	_button(actions, "Revert", _revert)
	_button(actions, "Maps & events", _map_job.bind("prepare", []))
	_button(actions, "Build .3ds", _select.bind(true))
	add_child(maps)
	maps.hide()
	maps.action.connect(_map_job)
	maps.back.connect(func(): maps.hide(); options.show(); source_row.show(); status.text = "")
	_text(options, "Playtest the built .3ds in Azahar with both screens visible. Use a separate profile because the title ID stays the same.")
	add_child(progress)
	progress.hide()
	add_child(status)
	status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	status.mouse_filter = Control.MOUSE_FILTER_PASS
	add_child(dialog)
	dialog.access = FileDialog.ACCESS_FILESYSTEM
	dialog.file_selected.connect(_chosen)
	if store.is_card():
		original = Context.read_table("cartridge")
		plan = original.duplicate(true)
		info.text = "Select the original uncompressed image. Expected SHA-256 starts with " + str(plan.source_sha256).left(16)
	set_process(false)

func busy() -> bool:
	return thread.is_started()

func dirty() -> bool:
	return plan != original or (is_instance_valid(editor) and editor.dirty())

func open_entries(dex: bool) -> void:
	if busy() or is_instance_valid(editor) or (dirty() and not _save()):
		return
	show_dex = dex
	if catalog == null:
		catalog = CardData.new()
		_start("records",catalog.read.bind(source_path,card._records))
		status.text = "Loading Pokémon, moves and Pokédex entries…"
		progress.hide()
	else:
		_show_entries()

func _show_entries() -> void:
	intro.hide()
	status.hide()
	options.hide()
	source_row.hide()
	status.text = ""
	editor = PokemonEditor.new()
	editor.card = catalog
	editor.plan = plan.duplicate(true)
	editor.dex = show_dex
	editor.size_flags_vertical = SIZE_EXPAND_FILL
	editor.saved.connect(func(updated):
		plan = updated.duplicate(true)
		original = plan.duplicate(true)
		_summary()
	)
	editor.closed.connect(_leave_entries)
	add_child(editor)
	editor._load(catalog.forms.get(last_mon,last_mon) if show_dex else last_mon)
	editor._refresh_menu()

func _leave_entries() -> void:
	if editor.dirty():
		return
	last_mon = editor.key
	editor.hide()
	editor.queue_free()
	editor = null
	intro.show()
	status.show()
	options.show()
	source_row.show()
	_summary()

func _summary() -> void:
	edits.text = "    %d Pokémon  •  %d Pokédex entries edited" % [plan.species.size()+plan.get("pokemon",{}).size(),plan.get("pokedex",{}).size()]
	status.text = ""

func _revert() -> void:
	plan = original.duplicate(true)
	english.text = plan.english_title
	_summary()

func _save() -> bool:
	if Context.read_table("cartridge")!=original:
		status.text = "The project changed externally. Reopen the project before saving."
		return false
	if not store.save_card(plan):
		status.text = store.error
		return false
	original = plan.duplicate(true)
	_summary()
	status.text = "Settings saved. The original image is unchanged."
	return true

func _select(build: bool) -> void:
	if busy():
		return
	if build and dirty() and not _save():
		return
	if not build and dirty():
		status.text = "Save or revert the current edits before switching images."
		return
	dialog.clear_filters()
	dialog.add_filter("*.3ds" if build else "*.3ds,*.cci", "Nintendo 3DS card")
	dialog.title = "Build to a new .3ds file" if build else "Choose the original 2 GiB Rev 2 .3ds file"
	dialog.file_mode = FileDialog.FILE_MODE_SAVE_FILE if build else FileDialog.FILE_MODE_OPEN_FILE
	dialog.current_file = Context.EDITION + ".3ds" if build else ""
	dialog.popup_centered_ratio(0.8)

func _chosen(path: String) -> void:
	if dialog.file_mode == FileDialog.FILE_MODE_SAVE_FILE:
		destination = path
		# A failed rebuild must leave the linked source and its rows usable.
		_start("build", builder.build.bind(source_path, path, plan.duplicate(true), _post, Context.root))
	else:
		attach(path)

func unpack(archive: String, output: String, create_at: String) -> void:
	pending = output
	destination = create_at
	_start("unpack", Maps.run.bind("unpack", [archive, output]))
	if busy():
		progress.hide()
		status.text = "Extracting your 2 GiB source image…"

func attach(path: String, create_at := "") -> void:
	pending = path
	destination = create_at
	catalog = null
	last_mon = "1"
	card = Card.new()
	_start("create" if not create_at.is_empty() else "link", card.inspect.bind(path, _post))

func _map_job(mode: String, extra: Array) -> void:
	if busy() or (dirty() and not _save()):
		return
	var args := [Context.root, source_path, plan.source_sha256]
	args.append_array(extra)
	maps.hide()
	_start("maps", Maps.run.bind(mode, args))
	if busy():
		progress.hide()
		status.text = "Checking the original image and opening maps…"
		if mode == "edit":
			status.text = "Opening Porymap3D. Save and close its window to sync the project automatically."
		elif mode == "sync":
			status.text = "Packing changed map archives and verifying the project…"

func _start(kind: String, job: Callable) -> void:
	task = kind
	source_row.hide()
	options.hide()
	status.text = "Working…"
	progress.value = 0
	progress.show()
	if thread.start(job) != OK:
		_finish_error("Could not start the 3DS worker.")
		return
	set_process(true)

func _post(value: int, message: String) -> void:
	_progress.call_deferred(value, message)

func _progress(value: int, message: String) -> void:
	if busy():
		progress.value = value
		status.text = message

func _finish_error(message: String) -> void:
	source_row.show()
	options.visible = task in ["maps", "build", "records"]
	progress.hide()
	status.text = message
	if task in ["create", "unpack"]:
		import_failed.emit(message)

func _process(_delta: float) -> void:
	if thread.is_alive():
		return
	set_process(false)
	var result = thread.wait_to_finish()
	progress.hide()
	source_row.show()
	if task == "records":
		if result==null or result!="":
			catalog = null
			_finish_error(str(result) if result else "Could not open the Pokémon data.")
		else:
			_show_entries()
		return
	if task == "unpack":
		if result and result.ok:
			attach(pending, destination)
		else:
			_finish_error(result.message if result else "Could not extract this archive.")
		return
	if task == "maps":
		if not result or not result.ok:
			_finish_error(result.message if result else "The map tool did not return a result.")
			return
		source_row.hide()
		maps.show()
		maps.refresh(Context.root.path_join(Maps.INDEX))
		status.text = result.message
		if FileAccess.file_exists(Context.root.path_join(Maps.PENDING)):
			status.text = Maps.FINISH
		return
	var problem := builder.error if task == "build" else card.error
	if not problem.is_empty() or result == null:
		_finish_error(problem if not problem.is_empty() else "3DS operation failed.")
		return
	if task == "build":
		options.show()
		status.text = "Built %s\nOpen this .3ds in Azahar with both screens visible.\nSHA-256  %s" % [destination, builder.digest]
		return
	if task == "create":
		if not store.create_card(destination, result):
			_finish_error(store.error)
			return
		original = result
		project_created.emit()
	elif result.source_sha256 != original.source_sha256:
		_finish_error("This image differs from the original. Select the image used to create the project.")
		return
	source_path = pending
	info.text = "%s    •    %d RomFS files    •    Source verified" % [source_path.get_file(), card.files.size()]
	info.tooltip_text = source_path + "\nSHA-256  " + card.digest
	english.placeholder_text = card.english_name + "  (original)"
	options.show()
	_revert()
	status.text = "Choose Pokémon, Pokédex or Maps & events to start editing. Allow 2 GiB for each build."

func _exit_tree() -> void:
	if thread.is_started():
		thread.wait_to_finish()
