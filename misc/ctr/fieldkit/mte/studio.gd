extends Control
## Desktop authoring only. Games run on the Nintendo 3DS target.
const ConsoleSkin = preload("shell/console_theme.gd")
const ProjectMenu = preload("shell/project_menu.gd")
const AudioEditor = preload("audio_editor.gd")
const ZoneManager = preload("zone_manager.gd")
const Navigation = preload("navigation.gd")
const NativeBuild = preload("independent_build.gd")
const Context = preload("context.gd")
const Store = preload("project_store.gd")
const Painter = preload("res://addons/map_painter/painter.gd")
const OpeningEditor = preload("opening_editor.gd")
const Battle = preload("battle_data.gd")
const BattleEditor = preload("battle_editor.gd")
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
var inset := MarginContainer.new()
var body := VBoxContainer.new()
var nav := Navigation.new()
var zones
var pending_world := ""
var workspace: Control
var dialog := FileDialog.new()
var action := ""
var restore_path := ""
const RomSession = preload("rom_session.gd")
var rom := RomSession.new()
var zip_path := ""
var active_page := ""
var last_build := ""
var large_job := Thread.new()
var large_progress: AcceptDialog
var progress_message: Label
var last_species := ""
var last_map := ""
var mode := ""

func _ready() -> void:
	get_tree().auto_accept_quit = false
	theme = ConsoleSkin.theme_for_studio()
	get_window().theme = theme
	get_tree().node_added.connect(_style_window)
	get_window().title = "Monster Tamer Essentials 3DS"
	var background := TextureRect.new()
	background.texture = ConsoleSkin.picture("paper")
	background.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	background.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	background.offset_top = 84
	background.mouse_filter = MOUSE_FILTER_IGNORE
	add_child(background)
	var shell := VBoxContainer.new()
	shell.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	shell.add_theme_constant_override("separation",0)
	add_child(shell)
	shell.add_child(nav)
	nav.requested.connect(_navigate)
	for side in ["left","right","top","bottom"]:
		inset.add_theme_constant_override("margin_"+side,10)
	inset.size_flags_vertical = SIZE_EXPAND_FILL
	shell.add_child(inset)
	inset.add_child(body)
	status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	status.add_theme_font_size_override("font_size",14)
	status.add_theme_color_override("font_color",ConsoleSkin.WARN)
	status.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	shell.add_child(status)
	add_child(dialog)
	dialog.access = FileDialog.ACCESS_FILESYSTEM
	dialog.file_selected.connect(_selected)
	dialog.dir_selected.connect(_selected)
	add_child(assets)
	assets.restored.connect(_restored_backup)
	add_child(open_project)
	open_project.opened.connect(_opened_project)
	get_window().files_dropped.connect(_dropped)
	Context.source_check = rom.check_project
	if not rom.valid() or Context.root.is_empty():
		_launcher()
	else:
		_opened_project("")

func _launcher() -> void:
	if not rom.path.is_empty() and not rom.valid():
		rom = RomSession.new()
		Context.source_check = rom.check_project
	Context.root = ""
	Context.project_id = ""
	_reset_session()
	_home()

func _require_rom() -> bool:
	if rom.valid(): return true
	status.text = RomSession.REQUIRED if rom.path.is_empty() else "The ROM changed or moved. Choose Change ROM and verify it again."
	return false

func _dropped(files: PackedStringArray) -> void:
	if not mode.is_empty() or large_job.is_started(): return
	for child in get_children():
		if child is Window and child.visible: return
	if files.size()!=1:
		status.text = "Drop one game ROM at a time."
		return
	action = "source"
	_selected(files[0])

func _verify(path: String, archive: String) -> void:
	if not _can_leave(): return
	var candidate := RomSession.new()
	var report := func(percent: int, message: String):
		_report_large.call_deferred("%s   ·   %d%%" % [message,percent])
	var initial := "Extracting the original game card…" if archive else "Reading the game ID and checking the image…"
	if not await _run_compiler(candidate.inspect.bind(path,archive,report),"Verify game ROM",initial):
		if candidate.error: status.text = candidate.error
		return
	# A cancelled or rejected selection must keep the previous project intact.
	rom = candidate
	Context.source_check = rom.check_project
	status.text = ""
	_launcher()

# A Node between the painter and its event dialogs breaks theme inheritance.
# Give embedded windows their own connection to the same Studio theme.
func _style_window(child: Node) -> void:
	if not child is Window or not is_ancestor_of(child):
		return
	var w := child as Window
	w.theme = theme
	if w is Popup or w.borderless:
		return
	w.visibility_changed.connect(_fit_title.bind(w))

func _fit_title(w: Window) -> void:
	if not w.visible or w.borderless:
		return
	var text_width := ceili(ConsoleSkin.BOLD.get_string_size(w.title,HORIZONTAL_ALIGNMENT_LEFT,-1,15).x)
	var min_width := mini(1176,340+text_width)
	if w.size.x<min_width:
		var center_x := w.position.x+w.size.x/2
		w.size.x = min_width
		w.position.x = clampi(center_x-w.size.x/2,12,1268-w.size.x)

func _asset_backups() -> void:
	if _require_rom() and _can_leave():
		assets.open_panel()

func _restored_backup() -> void:
	_opened_project("Restored an editable copy and verified the original ROM." if store.is_card() else "Restored an editable copy. Extra originals are in CustomAssets.")

func _offer_open(path: String) -> void:
	if _require_rom() and _can_leave():
		status.text = open_project.present(path)

func _opened_project(message: String) -> void:
	if Context.root.is_empty() or not _require_rom(): return
	var issue := rom.check_project(store._manifest(Context.root).get("target","fieldkit"))
	if issue:
		status.text = issue
		return
	_clear()
	_reset_session()
	_show_page("card" if mode=="card" else ("standalone" if mode=="standalone" else "maps"),true)
	if not message.is_empty():
		status.text = message
	elif not store.is_card() and not store.is_independent():
		status.text = "Legacy Fieldkit project open for editing. Game builds require a 3DS source project."

func _chrome(home_screen: bool) -> void:
	for side in ["left","right","top","bottom"]:
		inset.add_theme_constant_override("margin_"+side,0 if home_screen else 10)
	status.visible = not home_screen
	nav.context_panel.visible = not home_screen

func _home() -> void:
	_clear()
	_chrome(true)
	var home := ProjectMenu.new()
	home.game = nav.game
	home.notice = status
	home.requested.connect(_navigate)
	body.add_child(home)
	nav.mark("")

func _clear() -> void:
	_chrome(false)
	_close_world()
	if active_page in ["pokemon","pokedex"] and is_instance_valid(workspace):
		last_species = workspace.key
	if active_page=="maps" and is_instance_valid(workspace):
		last_map = workspace.board.id
	if is_instance_valid(workspace):
		workspace.free()
		workspace = null
	for child in body.get_children():
		child.free()
	active_page = ""

func _opening(section: int) -> void:
	if active_page!="opening":
		if not _can_leave():
			return
		_show_page("opening")
	workspace._switch(section)
	nav.mark(["icon","cover","intro"][section])

func _can_leave() -> bool:
	if large_job.is_started():
		status.text = "Wait for the current operation to finish."
		return false
	if is_instance_valid(zones) and zones.dirty:
		status.text = "Save or revert your map changes first."
		return false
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
	if (active_page in ["database","pokemon","pokedex"] or active_page in Battle.PAGES) and workspace.dirty():
		status.text = "Save or revert the current record first."
		return false
	return true

func _reset_session() -> void:
	last_build = ""
	last_species = ""
	last_map = ""
	_refresh()

func _refresh() -> void:
	mode = "" if Context.root.is_empty() else ("card" if store.is_card() else ("standalone" if store.is_independent() else "legacy"))
	var card := active_page=="card" and is_instance_valid(workspace)
	nav.game = rom.title()
	nav.configure(mode,Context.root,card and not workspace.source_path.is_empty(),(card and workspace.busy()) or large_job.is_started(),not last_build.is_empty(),card and workspace.is_ultra(),workspace.extra_pages() if card else [])

func _card_view(command: String) -> void:
	_refresh()
	nav.mark(command)
	if pending_world and not workspace.busy():
		var view := pending_world
		pending_world = ""
		if workspace.maps.visible:
			if is_instance_valid(zones):
				zones.queue_free()
				zones = null
			_open_world.call_deferred(view)
		elif is_instance_valid(zones):
			# Keep coordinates and form values when a native validation fails.
			workspace.hide()
			zones.show()
			zones.info.text = workspace.status.text
			zones.dirty = true
			zones.reset.disabled = false
			nav.mark(zones.page)

func _close_world() -> void:
	if not is_instance_valid(zones): return
	if mode=="card":
		workspace.maps.selected = int(zones.current)
		workspace.maps.search.clear()
		workspace.maps.added.button_pressed = false
		workspace.maps._filter()
	else:
		last_map = zones.current
	workspace.show()
	zones.hide()
	zones.queue_free()
	zones = null

func _world_job(op: String, args: Array, key: String, view: String) -> void:
	if op=="edit":
		_close_world()
	else:
		zones.hide()
		workspace.show()
		workspace.maps.search.clear()
		workspace.maps.added.button_pressed = false
	workspace.maps.selected = int(key)
	pending_world = view
	workspace._map_job(op,args)

func _world_route(command: String, key: String) -> void:
	if command=="map_music":
		if mode=="card": AudioEditor.launch(self,"zone",key,workspace.card,workspace.source_path)
		else: AudioEditor.launch(self,"map",key)
	elif mode=="card":
		workspace.maps.focus_tool(command)
		_world_job("edit",[key],key,zones.page)
	else:
		_navigate(command)

func _open_world(command: String) -> void:
	if is_instance_valid(zones):
		zones.show_page(command)
		return
	if not _can_leave(): return
	var card := mode=="card"
	if card:
		if not workspace.maps.visible or not FileAccess.file_exists(Context.root.path_join("MapWork/world.tsv")):
			workspace._settings()
			pending_world = command
			workspace._map_job("prepare",[])
			return
	elif active_page!="standalone":
		_show_page("standalone")
	var panel := ZoneManager.new()
	body.add_child(panel)
	var error := panel.open(workspace.maps.zones if card else [],str(workspace.maps.selected) if card else last_map,command,card)
	if error:
		panel.queue_free()
		status.text = error
		return
	zones = panel
	panel.job.connect(_world_job)
	panel.route.connect(_world_route)
	panel.changed_view.connect(func(view,key):
		nav.mark(view)
		if mode=="standalone": last_map = key
		else: workspace.maps.selected = int(key))
	workspace.hide()
	if card: panel.info.text = workspace.status.text
	nav.mark(command)

func _built(path: String) -> void:
	last_build = path
	_refresh()

func _save_current() -> void:
	if is_instance_valid(zones):
		if zones.dirty: zones.save()
		return
	if active_page=="card" and workspace.maps.visible:
		workspace.navigate("sync")
		return
	var page = workspace.editor if active_page=="card" and is_instance_valid(workspace.editor) else workspace
	var changes: bool = page.doc.dirty() if active_page=="maps" else page.dirty()
	if not changes:
		status.text = "No unsaved changes."
		return
	if active_page=="opening":
		page.save()
	else:
		page._save()
	changes = page.doc.dirty() if active_page=="maps" else page.dirty()
	status.text = "Review the message in the current tool before saving." if changes else "Changes saved."

func _record_title() -> void:
	var table: String = workspace.tables[workspace.table.selected]
	nav.mark("pokemon" if table=="species" else table)

func _records(command: String) -> void:
	if (command in ["pokemon","pokedex"] or command in Battle.PAGES) and mode!="legacy":
		_show_page(command)
		return
	if not _can_leave():
		return
	_show_page("database")
	var index: int = workspace.tables.find("species" if command=="pokemon" else command)
	if index>=0 and workspace.table.selected!=index:
		workspace.table.select(index)
		workspace._load_table()
	_record_title()

func _map_tool(command: String) -> void:
	if active_page!="maps" and not _can_leave():
		return
	_show_page("maps")
	match command:
		"check": workspace._check_map()
		"new_map": workspace._new_map()
		"encounters": workspace._encounters()
		"maps":
			workspace._set_tab(false)
			nav.mark("maps")
		_:
			workspace._set_tab(true)
			if command!="events":
				workspace._pick("talk" if command=="actors" else command)
			nav.mark(command)

func _guide() -> void:
	var guide := AcceptDialog.new()
	if rom.title().is_empty():
		guide.title = "Choose a game ROM"
		guide.dialog_text = "Select a complete, readable game card in .3ds or .cci format.\n\nOmega Ruby Rev 2   ·   2 GiB   ·   Gen 6\nUltra Sun   ·   4 GiB   ·   Gen 7\n\nExtract split archives first. Studio checks the image before you can create, open or restore a project. Your original file stays unchanged."
		guide.dialog_autowrap = true
		add_child(guide)
		guide.visibility_changed.connect(func():
			if not guide.visible: guide.queue_free()
		)
		guide.popup_centered(Vector2i(560,285))
		return
	guide.title = "Playtest in Azahar"
	guide.dialog_text = "1. Save your changes and choose Playtest → Validate project.\n"
	if mode=="standalone":
		guide.dialog_text += "2. Choose Build → Build .cia or Build large .cia. Install the whole CIA in Azahar.\n"
		guide.dialog_text += "Both builds stream maps, artwork and actions. Check Build → Memory Usage Monitor. Save files over 4 GiB on NTFS or exFAT.\n"
	elif mode=="card":
		guide.dialog_text += "2. Choose Build → Build .3ds and open the new image in Azahar.\n"
	else:
		guide.dialog_text += "2. Use a standalone or cartridge project to build a Nintendo 3DS game.\n"
	guide.dialog_text += "3. Use a separate test profile and a layout that shows both screens.\n\nUse Build → Open build folder to find the latest successful build."
	add_child(guide)
	guide.visibility_changed.connect(func():
		if not guide.visible:
			guide.queue_free()
	)
	guide.popup_centered()

func _navigate(command: String) -> void:
	if not nav.available(command) or open_project.busy() or assets.busy():
		return
	# If the user removes a drive, it must still be possible to save and leave.
	if command not in ["source","guide","save","close"] and not _require_rom(): return
	status.text = ""
	if mode in ["card","standalone"] and command in ZoneManager.PAGES:
		_open_world(command)
		return
	if is_instance_valid(zones) and command!="save":
		if not _can_leave(): return
		_close_world()
	match command:
		"standalone","source","card_folder","open","pack","restore": _choose(command)
		"backups": _asset_backups()
		"close":
			if not _can_leave():
				return
			_launcher()
		"save": _save_current()
		"validate": _validate()
		"memory": _measure_world()
		"guide": _guide()
		"ui_art":
			if _can_leave():
				preload("ui_editor.gd").launch(self,workspace.source_path if mode=="card" else "")
		"motion":
			if _can_leave():
				preload("motion_editor.gd").launch(self,workspace.source_path if mode=="card" else "")
		"music","map_music","event_audio","trainer_audio":
			if not _can_leave():
				return
			var section: String = {"map_music":"map","event_audio":"event","trainer_audio":"trainer","music":"map"}[command]
			if mode=="card":
				var card_section: String = {"map_music":"zone","event_audio":"shared_event","trainer_audio":"shared_trainer","music":"card"}[command]
				AudioEditor.launch(self,card_section,str(workspace.maps.selected) if command=="map_music" else "",workspace.card,workspace.source_path)
			else:
				AudioEditor.launch(self,section,last_map if section=="map" else "")
		"output":
			if not FileAccess.file_exists(last_build) or OS.shell_show_in_file_manager(last_build)!=OK:
				status.text = "Could not open the build folder. Last build: "+last_build
		_:
			if mode=="card":
				if _can_leave():
					workspace.navigate(command)
			elif mode=="legacy" and command=="models":
				_choose("model")
			elif command in ["build","large_cia"]:
				_choose(command)
			elif nav.entries[command].section=="Database":
				_records(command)
			elif mode=="legacy" and command in ["icon","cover","intro"]:
				_opening(["icon","cover","intro"].find(command))
			elif command in ["actors","maps","new_map","encounters","check"] or nav.entries[command].section=="Events":
				_map_tool(command)
			elif mode=="standalone":
				if active_page!="standalone" and not _can_leave():
					return
				_show_page("standalone")
				workspace.focus_tool(command)
				nav.mark(command)

func _choose(kind: String) -> void:
	if kind not in ["source","unpack"] and not _require_rom(): return
	if not _can_leave():
		return
	action = kind
	dialog.clear_filters()
	dialog.current_file = ""
	match kind:
		"build", "large_cia":
			dialog.title = "Build large standalone CIA  •  Over 4 GiB requires NTFS or exFAT on Windows" if kind=="large_cia" else "Build a new standalone Nintendo 3DS CIA"
			dialog.file_mode = FileDialog.FILE_MODE_SAVE_FILE
			dialog.add_filter("*.cia","Nintendo 3DS installation")
			dialog.current_file = Context.read_table("adventure").title.validate_filename()+("-large.cia" if kind=="large_cia" else ".cia")
		"source":
			dialog.title = "Choose ROM  ·  Omega Ruby Rev 2 or Ultra Sun"
			dialog.file_mode = FileDialog.FILE_MODE_OPEN_FILE
			dialog.add_filter("*.3ds,*.cci,*.zip,*.001", "3DS / CCI game card or Omega Ruby ZIP")
		"unpack":
			dialog.title = "Extract the original card to a new file outside the project"
			dialog.file_mode = FileDialog.FILE_MODE_SAVE_FILE
			dialog.add_filter("*.3ds", "3DS game")
			dialog.current_file = "Original.3ds"
		"destination", "card_folder", "standalone":
			dialog.title = "Choose a new project folder name (in an existing parent folder)"
			dialog.file_mode = FileDialog.FILE_MODE_SAVE_FILE
			dialog.add_filter("*.mteproj", "Project name")
			if kind!="destination":
				dialog.title = nav.game+"  ·  "+("New ROM hack" if kind=="card_folder" else "New standalone game")+"  ·  Name your project folder"
			dialog.current_file = nav.game+" Edit.mteproj" if kind == "card_folder" else "My Adventure.mteproj"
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

func _report_large(message: String) -> void:
	if is_instance_valid(large_progress):
		progress_message.text = message

func _run_compiler(job: Callable, caption: String, initial := "Compiling maps and preparing streamed assets…") -> bool:
	if large_job.start(job)!=OK:
		status.text = "Could not start the background operation."
		return false
	_refresh()
	large_progress = AcceptDialog.new()
	large_progress.title = caption
	# A running build cannot be dismissed. Keep the brand inside the panel.
	var card := VBoxContainer.new()
	card.add_theme_constant_override("separation",10)
	var top := HBoxContainer.new()
	var logo := TextureRect.new()
	logo.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	logo.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	logo.custom_minimum_size = Vector2(194,32)
	logo.texture = ConsoleSkin.picture("brand")
	top.add_child(logo)
	var title_label := Label.new()
	title_label.size_flags_horizontal = SIZE_EXPAND_FILL
	title_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	title_label.add_theme_font_override("font",ConsoleSkin.BOLD)
	title_label.add_theme_color_override("font_color",ConsoleSkin.GREEN)
	title_label.text = caption
	top.add_child(title_label)
	card.add_child(top)
	card.add_child(HSeparator.new())
	progress_message = Label.new()
	progress_message.custom_minimum_size = Vector2(516,40)
	progress_message.size.x = 516
	progress_message.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	progress_message.text = initial
	progress_message.size_flags_vertical = SIZE_EXPAND_FILL
	card.add_child(progress_message)
	var meter := ProgressBar.new()
	meter.show_percentage = false
	meter.indeterminate = true
	meter.custom_minimum_size.y = 7
	card.add_child(meter)
	large_progress.add_child(card)
	large_progress.get_ok_button().hide()
	large_progress.dialog_close_on_escape = false
	large_progress.unresizable = true
	large_progress.exclusive = true
	large_progress.borderless = true
	add_child(large_progress)
	large_progress.popup_centered(Vector2i(554,130))
	while large_job.is_alive(): await get_tree().process_frame
	var result = large_job.wait_to_finish()
	large_progress.hide()
	large_progress.queue_free()
	large_progress = null
	progress_message = null
	_refresh()
	return result == true

func _measure_world() -> void:
	if mode!="standalone" or not _can_leave(): return
	var native := NativeBuild.new()
	if await _run_compiler(native.measure,"Measuring the saved project"):
		preload("memory_monitor.gd").new().present(self,native.usage)
		status.text = "Measured %s of 20 MiB resident." % String.humanize_size(native.usage.bytes)
	else:
		status.text = native.error if native.error else "Could not measure this project."

func _build_native(path: String, big: bool) -> void:
	if mode!="standalone" or not _can_leave(): return
	var native := NativeBuild.new()
	var notify := func(message): _report_large.call_deferred(message)
	if await _run_compiler(native.build.bind(path,big,notify),"Building large CIA" if big else "Building CIA"):
		_built(path)
		var file := FileAccess.open(path,FileAccess.READ)
		var size := String.humanize_size(file.get_length()) if file else ""
		status.text = "Built %s   ·   %s   ·   Install the complete CIA in Azahar." % [path,size]
	else:
		status.text = native.error if native.error else "The CIA could not be built."

func _exit_tree() -> void:
	if Context.source_check == rom.check_project: Context.source_check = Callable()
	if large_job.is_started(): large_job.wait_to_finish()

func _selected(path: String) -> void:
	if large_job.is_started(): return
	if action not in ["source","unpack"] and not _require_rom(): return
	var ok := false
	match action:
		"build","large_cia":
			_build_native(path,action=="large_cia")
			return
		"source":
			zip_path = ""
			if path.to_lower().ends_with(".7z.001"):
				status.text = "Extract the complete 7-Zip archive first and select the resulting .3ds file."
				return
			if path.get_extension().to_lower() in ["zip", "001"]:
				zip_path = path
				_choose.call_deferred("unpack")
				return
			await _verify(path,"")
			return
		"unpack":
			var archive := zip_path
			zip_path = ""
			await _verify(path,archive)
			return
		"standalone","card_folder":
			if not _can_leave(): return
			var dest := path.get_base_dir().path_join(path.get_file().get_basename())
			if action=="standalone":
				ok = store.create_independent(dest,dest.get_file(),rom.populate)
			else:
				ok = store.create_card(dest,rom.plan)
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
		_home()
	else:
		_show_page("card" if store.is_card() else ("standalone" if store.is_independent() else "maps"), true)
	status.text = message

func _validate() -> void:
	if not _can_leave():
		return
	status.text = "Project data validated." if store.validate_active() else store.error

func _show_page(page: String, force := false) -> void:
	if Context.root.is_empty() or not _require_rom(): return
	if not force and (page == active_page or not _can_leave()):
		return
	if page not in Battle.PAGES and page not in ["standalone", "card", "opening", "maps", "database", "pokemon", "pokedex"]:
		return
	_clear()
	active_page = page
	status.text = ""
	match page:
		"standalone":
			workspace = IndependentEditor.new()
		"card":
			workspace = CardEditor.new()
			workspace.source_path = rom.path
			workspace.card = rom.card
			workspace.project_created.connect(_reset_session)
			workspace.view_changed.connect(_card_view)
			workspace.built.connect(_built)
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
		_:
			workspace = BattleEditor.new()
			workspace.page = page
	workspace.size_flags_vertical = SIZE_EXPAND_FILL
	workspace.size_flags_horizontal = SIZE_EXPAND_FILL
	body.add_child(workspace)
	if page in ["pokemon","pokedex"] and workspace.species.has(last_species):
		workspace._load(last_species)
		workspace._refresh_menu()
	if page=="maps":
		if not workspace.doc.dirty() and workspace.doc.maps.has(last_map):
			workspace._show_map(last_map)
		workspace.terrain_tab.pressed.connect(nav.mark.bind("maps"))
		if workspace.object_tab: workspace.object_tab.pressed.connect(nav.mark.bind("maps"))
		workspace.event_tab.pressed.connect(nav.mark.bind("events"))
	if page=="database":
		workspace.table.item_selected.connect(func(_index): _record_title())
		_record_title()
	elif page=="opening":
		for i in workspace.tabs.size():
			workspace.tabs[i].pressed.connect(nav.mark.bind(["icon","cover","intro"][i]))
	elif page in ["standalone","card"]:
		nav.mark("settings")
	else:
		nav.mark(page)
	_refresh()

func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST and not _can_leave():
		# Map Painter recovers drafts; avoid an accidental close with unsaved data.
		return
	if what == NOTIFICATION_WM_CLOSE_REQUEST:
		get_tree().quit()
