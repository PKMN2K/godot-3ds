extends VBoxContainer
## The edit plan is portable. The selected source path only lives in memory.
signal project_created
signal import_failed(message: String)

const Context = preload("context.gd")
const Store = preload("project_store.gd")
const Maps = preload("map_tools.gd")
const MapPanel = preload("map_panel.gd")
const Card = preload("ctr_image.gd")
const LABELS := ["HP", "Attack", "Defense", "Speed", "Sp. Atk", "Sp. Def", "Catch rate"]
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
var source_row := HBoxContainer.new()
var info := Label.new()
var options := VBoxContainer.new()
var maps := MapPanel.new()
var english := LineEdit.new()
var species := SpinBox.new()
var inputs: Array[SpinBox] = []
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
	_text(self, "Nintendo 3DS  •  Dual screen", 22)
	_text(self, "Omega Ruby  •  CTR-P-ECRA  •  Rev 2     |     Adding zones expands the game executable in the build. The original image stays unchanged.")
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
	var selector := HBoxContainer.new()
	options.add_child(selector)
	_text(selector, "National number    ")
	species.min_value = 1
	species.max_value = 721
	species.custom_minimum_size.x = 110
	selector.add_child(species)
	species.value_changed.connect(func(_number): _load_row())
	_button(selector, "Reset species", _reset_row)
	selector.add_child(edits)
	var grid := GridContainer.new()
	grid.columns = LABELS.size()
	grid.add_theme_constant_override("h_separation", 10)
	options.add_child(grid)
	for label in LABELS:
		_text(grid, label)
	for column in LABELS.size():
		var box := SpinBox.new()
		box.min_value = 1
		box.max_value = 255
		box.size_flags_horizontal = SIZE_EXPAND_FILL
		box.value_changed.connect(func(_number): _edit_row())
		grid.add_child(box)
		inputs.append(box)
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
	return plan != original

func _load_row() -> void:
	var id := int(species.value)
	var row: Array = plan.species.get(str(id), card.stats(id))
	for i in inputs.size():
		inputs[i].set_value_no_signal(row[i])
	_summary()

func _edit_row() -> void:
	var id := int(species.value)
	var row := inputs.map(func(box): return int(box.value))
	if row == card.stats(id):
		plan.species.erase(str(id))
	else:
		plan.species[str(id)] = row
	_summary()

func _reset_row() -> void:
	plan.species.erase(str(int(species.value)))
	_load_row()

func _summary() -> void:
	edits.text = "   %d edited   %s" % [plan.species.size(), "•   Unsaved changes" if dirty() else ""]
	status.text = ""

func _revert() -> void:
	plan = original.duplicate(true)
	english.text = plan.english_title
	_load_row()

func _save() -> bool:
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
	options.visible = task in ["maps", "build"]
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
	status.text = "Open Maps & events for terrain, NPCs and warps. Allow 2 GiB for each build."

func _exit_tree() -> void:
	if thread.is_started():
		thread.wait_to_finish()
