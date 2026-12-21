extends VBoxContainer
## Studio's public GitHub catalog, project bindings and shared NPC library.
const Assets = preload("github_assets.gd")
const Archive = preload("github_archive.gd")
const Source = preload("github_source.gd")
const Settings = preload("github_settings.gd")
const Registry = preload("character_registry.gd")
const Context = preload("context.gd")
const ConsoleSkin = preload("shell/console_theme.gd")
var client := Source.new()
var service := Assets.new()
var repo := LineEdit.new()
var branch := LineEdit.new()
var folder := LineEdit.new()
var password := LineEdit.new()
var remember := CheckBox.new()
var on_open := CheckBox.new()
var cancel_button := Button.new()
var notice := Label.new()
var pages := TabContainer.new()
var filter := LineEdit.new()
var category := OptionButton.new()
var listing := Tree.new()
var member := OptionButton.new()
var destination := OptionButton.new()
var policy := OptionButton.new()
var preview := TextureRect.new()
var info := Label.new()
var new_fields := HBoxContainer.new()
var actor_id := LineEdit.new()
var actor_name := LineEdit.new()
var install_button := Button.new()
var save_button := Button.new()
var confirm := ConfirmationDialog.new()
var chooser := FileDialog.new()
var linked := Tree.new()
var update_policy := OptionButton.new()
var roster := Tree.new()
var key := LineEdit.new()
var label := LineEdit.new()
var selected := ""
var local_file := ""
var archive: Archive
var busy := false
var ask := Callable()
var controls: Array[Button] = []
var selected_member := ""
var file_links := {}

static func check_on_open() -> bool:
	var config = Assets.data().get("github")
	return config is Dictionary and Source.valid(config) and Settings.options(config).get("on_open",false)==true

func dirty() -> bool:
	return false # Every change is an explicit transaction.

func _row(parent: Node, node := HBoxContainer.new()) -> HBoxContainer:
	parent.add_child(node)
	node.add_theme_constant_override("separation",8)
	return node

func _add(parent: Node, control: Control, stretch := false) -> void:
	parent.add_child(control)
	if stretch: control.size_flags_horizontal = SIZE_EXPAND_FILL
	if control is OptionButton:
		control.fit_to_longest_item = false
		control.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	if control is BaseButton: controls.append(control)

func _title(parent: Node, title: String) -> void:
	var caption := Label.new()
	caption.text = title
	caption.add_theme_color_override("font_color",ConsoleSkin.GREEN)
	_add(parent,caption)

func _button(parent: Node, title: String, action: Callable, button := Button.new()) -> void:
	button.text = title
	button.pressed.connect(action)
	_add(parent,button)

func _field(parent: Node, field: LineEdit, hint: String, width := 100) -> void:
	field.placeholder_text = hint
	field.tooltip_text = hint
	field.custom_minimum_size.x = width
	field.max_length = 256
	_add(parent,field,true)

func _tab(title: String) -> VBoxContainer:
	var panel := PanelContainer.new()
	panel.name = title
	panel.add_theme_stylebox_override("panel",ConsoleSkin.panel(12,10))
	pages.add_child(panel)
	var box := VBoxContainer.new()
	panel.add_child(box)
	return box

func _table(parent: Node, table: Tree, titles: Array, widths: Array) -> void:
	table.hide_root = true
	table.columns = titles.size()
	table.set_column_titles_visible(true)
	table.select_mode = Tree.SELECT_ROW
	table.size_flags_vertical = SIZE_EXPAND_FILL
	for i in titles.size():
		table.set_column_title(i,titles[i])
		table.set_column_expand_ratio(i,widths[i])
	_add(parent,table,true)

func _line(table: Tree, values: Array, id: String) -> void:
	var row := table.create_item(table.get_root())
	row.set_metadata(0,id)
	for i in values.size():
		row.set_text(i,str(values[i]))
		row.set_tooltip_text(i,str(values[i]))

func _selected(table: Tree) -> String:
	return table.get_selected().get_metadata(0) if table.get_selected() else ""

func _fill(picker: OptionButton, choices: Dictionary, prefer := "") -> void:
	picker.clear()
	for id in choices:
		picker.add_item(choices[id])
		picker.set_item_metadata(picker.item_count-1,id)
		if id==prefer: picker.select(picker.item_count-1)

func _ready() -> void:
	add_child(client)
	var top := _row(self)
	_title(top,"GitHub")
	_field(top,repo,"Owner/repository",188)
	_field(top,branch,"Branch",175)
	_field(top,folder,"Asset folder",120)
	_button(top,"Connect & refresh",refresh)
	cancel_button.text = "Cancel"
	cancel_button.pressed.connect(client.cancel)
	top.add_child(cancel_button)
	var security := _row(self)
	_field(security,password,"ZIP password • local only",170)
	password.secret = true
	password.max_length = 1024
	password.context_menu_enabled = false
	remember.text = "Remember on Windows"
	remember.tooltip_text = "Protect with the current Windows account. Other systems use session memory."
	_add(security,remember)
	on_open.text = "Refresh on open"
	_add(security,on_open)
	_button(security,"Save preferences",_preferences)
	_button(security,"Forget",_forget)
	_add(self,pages)
	pages.size_flags_vertical = SIZE_EXPAND_FILL
	_catalog_page()
	var links := _tab("Linked artwork")
	_table(links,linked,["Destination","Source file","Revision","Update mode","Status"],[4,6,2,3,3])
	linked.item_selected.connect(_link_selected)
	var buttons := _row(links)
	_add(buttons,update_policy,true)
	_fill(update_policy,Assets.POLICIES)
	_button(buttons,"Apply mode",_change_policy)
	_button(buttons,"Update now",_update_one)
	_button(buttons,"Restore previous",_rollback)
	var registry := _tab("Character registry")
	_table(registry,roster,["Stable ID","Display name","Artwork","Map events"],[5,4,4,2])
	roster.item_selected.connect(_character_selected)
	var fields := _row(registry)
	_field(fields,key,"npc.character.overworld",190)
	_field(fields,label,"Display name",135)
	key.max_length = 64
	label.max_length = 64
	_button(fields,"New",_new_character)
	_button(fields,"Save character",_edit_character.bind(false))
	_button(fields,"Remove…",_remove_character)
	notice.clip_text = true
	notice.add_theme_font_size_override("font_size",16)
	_add(self,notice)
	add_child(confirm)
	confirm.confirmed.connect(func(): if ask.is_valid(): ask.call())
	add_child(chooser)
	chooser.file_mode = FileDialog.FILE_MODE_SAVE_FILE
	chooser.access = FileDialog.ACCESS_FILESYSTEM
	chooser.title = "Save original GitHub file"
	chooser.file_selected.connect(_save_original)
	client.select(Assets.connection())
	repo.text = client.source.repo
	branch.text = client.source.branch
	folder.text = client.source.folder
	_read_options()
	_show_index()
	_status("Connect to a public repository or open a cached file. Imported assets are stored locally." if not client.revision else "Cached catalog at "+client.revision.left(8)+"  •  Refresh to check for updates.")

func _catalog_page() -> void:
	var page := _tab("Asset browser")
	var split := _row(page)
	split.size_flags_vertical = SIZE_EXPAND_FILL
	var left := VBoxContainer.new()
	_add(split,left,true)
	var tools := _row(left)
	_add(tools,category,true)
	_field(tools,filter,"Search files and folders",140)
	filter.text_changed.connect(func(_q): _list())
	category.item_selected.connect(func(_i): _list())
	_table(left,listing,["File","Folder","Status"],[5,5,3])
	listing.item_selected.connect(_select_file)
	listing.item_activated.connect(load_selected)
	var buttons := _row(left)
	_button(buttons,"Open selected",load_selected)
	_button(buttons,"Save original…",_choose_original,save_button)
	var right := VBoxContainer.new()
	right.custom_minimum_size.x = 470
	_add(split,right)
	var visual := _row(right)
	visual.size_flags_vertical = SIZE_EXPAND_FILL
	preview.custom_minimum_size = Vector2(114,114)
	preview.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	preview.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_add(visual,preview)
	info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	info.max_lines_visible = 4
	info.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_add(visual,info,true)
	for pair in [["File",member],["Assign to",destination]]:
		var line := _row(right)
		_title(line,pair[0])
		_add(line,pair[1],true)
	member.item_selected.connect(func(_i): _member_selected())
	destination.item_selected.connect(func(_i): _target_changed())
	_row(right,new_fields)
	_field(new_fields,actor_id,"npc.character.overworld",185)
	_field(new_fields,actor_name,"Display name",105)
	actor_name.max_length = 64
	actor_id.max_length = 64
	var actions := _row(right)
	_add(actions,policy,true)
	_fill(policy,Assets.POLICIES)
	_button(actions,"Preview",_preview)
	_button(actions,"Import",_import_pressed,install_button)

func _status(note: String, problem := false) -> void:
	notice.text = note
	notice.tooltip_text = note
	notice.add_theme_color_override("font_color",ConsoleSkin.WARN if problem else ConsoleSkin.GREEN)

func _lock(value: bool) -> void:
	busy = value
	if value: client.cancelled = false
	for button in controls: button.disabled = value
	for field in [repo,branch,folder,password,filter,key,label,actor_id,actor_name]: field.editable = not value
	key.editable = not value and not _selected(roster)
	for tree in [listing,linked,roster]:
		tree.mouse_filter = MOUSE_FILTER_IGNORE if value else MOUSE_FILTER_STOP
		tree.focus_mode = FOCUS_NONE if value else FOCUS_ALL
	cancel_button.disabled = not value
	remember.disabled = value or OS.get_name()!="Windows"
	save_button.disabled = value or local_file.is_empty()
	install_button.disabled = value or destination.selected<0

func _read_options() -> void:
	var settings := Settings.options(client.source)
	password.text = Settings.password(client.source)
	remember.button_pressed = settings.has("protected")
	on_open.button_pressed = settings.get("on_open",false)==true

func _config() -> Dictionary:
	return {"repo":repo.text.strip_edges(),"branch":branch.text.strip_edges(),"folder":folder.text.strip_edges()}

func _preferences() -> void:
	if _config()!=client.source:
		_status("Connect to this repository before saving preferences.",true)
	elif Settings.configure(client.source,on_open.button_pressed,password.text,remember.button_pressed):
		_status("Preferences saved on this computer.")
	else: _status("Could not save protected preferences. Clear Remember to use session memory.",true)

func _forget() -> void:
	password.clear()
	remember.button_pressed = false
	if Settings.configure(client.source,on_open.button_pressed,"",false): _status("Local password cleared.")
	else: _status("Could not clear the saved preference.",true)
	preview.texture = null

func _show_index() -> void:
	var categories := {"":"All folders"}
	for path in client.entries:
		var parts: PackedStringArray = path.split("/")
		if parts.size()>1:
			var group := "/".join(parts.slice(0,mini(2,parts.size()-1)))
			categories[group] = group
	_fill(category,categories,str(category.get_selected_metadata()))
	_reload()
	_lock(false)

func _state(link: Dictionary) -> String:
	if not client.entries.has(link.path): return "Missing online"
	if link.policy=="pin": return "Locked"
	return "Current" if client.entries[link.path].sha==link.blob else "Update available"

func _reload() -> void:
	file_links.clear()
	linked.clear()
	linked.create_item()
	var links := Assets.links(client)
	for slot in links:
		var link: Dictionary = links[slot]
		_line(linked,[slot,link.path,link.blob.left(8),Assets.POLICIES[link.policy],_state(link)],slot)
		file_links[link.path] = link
	roster.clear()
	roster.create_item()
	var data := Assets.data()
	var maps := Context.read_table("maps")
	var chars: Dictionary = data.get("characters",{})
	for id in chars:
		var binding: Dictionary = data.assets.get("actor:"+id,{})
		var link := Assets.link_of(binding)
		var origin: String = "Unassigned" if binding.is_empty() else ("Local" if link.is_empty() else link.path.get_file())
		_line(roster,[id,chars[id],origin,Registry.usage(id,maps)],id)
	_new_character()
	_list()

func _list() -> void:
	listing.clear()
	listing.create_item()
	_clear_file()
	var group: String = category.get_selected_metadata() if category.selected>=0 else ""
	var paths := client.entries.keys()
	paths.sort()
	for path in paths:
		if group and not path.begins_with(group+"/"): continue
		if not filter.text.strip_edges().is_empty() and path.findn(filter.text.strip_edges())<0: continue
		var cached := FileAccess.file_exists(client.cache_path(client.entries[path].sha))
		var state := "Cached" if cached else "Online"
		if file_links.has(path): state = _state(file_links[path])
		_line(listing,[path.get_file(),path.get_base_dir(),state],path)

func _clear_file() -> void:
	local_file = ""
	selected = ""
	selected_member = ""
	member.clear()
	destination.clear()
	archive = null
	preview.texture = null
	info.text = "Open a file to choose its contents and project destination."
	new_fields.hide()
	save_button.disabled = true
	install_button.disabled = true

func _select_file() -> void:
	_clear_file()
	selected = _selected(listing)
	if selected:
		var item: Dictionary = client.entries[selected]
		info.text = "%s\n%s  •  %s"%[selected.get_file(),String.humanize_size(int(item.size)),item.sha.left(8)]

func load_selected() -> void:
	if busy or selected.is_empty(): return
	_lock(true)
	_status("Opening "+selected.get_file()+"…")
	local_file = await client.download(selected)
	member.clear()
	destination.clear()
	preview.texture = null
	archive = null
	var choices := {}
	var prefer := ""
	if local_file:
		if selected.get_extension().to_lower()=="zip":
			archive = Archive.new()
			if archive.open(local_file):
				for path in archive.members:
					choices[path] = path
					if path.to_lower().ends_with(".glb") and (not prefer or "/mte/" in ("/"+path.to_lower())):
						prefer = path
			else: client.error = archive.error
		else: choices[selected] = selected
	_fill(member,choices,prefer)
	if member.selected>=0:
		_member_selected()
		_status("File verified  •  "+client.entries[selected].sha.left(8))
	else: _status(client.error,true)
	_lock(false)

func _member_selected() -> void:
	preview.texture = null
	selected_member = member.get_selected_metadata()
	var ext := selected_member.get_extension().to_lower()
	var choices := Assets.targets(ext)
	var preferred := Assets.suggest_target(selected,selected_member,choices)
	var link: Dictionary = file_links.get(selected,{})
	if link.get("member")==selected_member:
		var links := Assets.links(client)
		for slot in links:
			if links[slot]==link:
				preferred = slot
				break
	_fill(destination,choices,preferred)
	_fill(policy,Assets.POLICIES,link.get("policy","notify"))
	actor_id.text = Registry.suggest(selected_member)
	actor_name.text = selected_member.get_file().get_basename().trim_suffix("-Overworld").capitalize()
	var note := "Encrypted  •  Import saves an unlocked copy locally.\n" if archive and archive.members[selected_member].encrypted else ""
	info.text = note+selected_member.get_file() if choices else "Source file. Save the original for use outside Studio."
	_target_changed()

func _target_changed() -> void:
	var slot: String = destination.get_selected_metadata() if destination.selected>=0 else ""
	new_fields.visible = slot==Assets.NEW
	policy.visible = slot!="" and slot not in [Assets.GROUND,Assets.OBJECT,Assets.THEME] and not slot.begins_with("audio:") and not slot.begins_with("ui:")
	install_button.disabled = busy or not slot

func _read(path: String, inside: String, file: String, zip: Archive) -> PackedByteArray:
	if path.get_extension().to_lower()!="zip":
		if path==inside and client.entries[path].size<=Archive.MAX_MEMBER:
			var bytes := FileAccess.get_file_as_bytes(file)
			if Source.blob_id(bytes)==client.entries[path].sha: return bytes
		_status("Missing or oversized data file.",true)
		return PackedByteArray()
	var worker := Thread.new()
	if worker.start(zip.read.bind(inside,password.text))!=OK:
		_status("Could not start ZIP reader.",true)
		return PackedByteArray()
	while worker.is_alive(): await get_tree().process_frame
	var bytes: PackedByteArray = worker.wait_to_finish()
	if client.cancelled:
		_status("Cancelled.")
		return PackedByteArray()
	if bytes.is_empty(): _status(zip.error,true)
	elif zip.members[inside].encrypted:
		Settings.session[Settings.scope(client.source)] = password.text
	return bytes

func _preview() -> void:
	if busy or not selected_member: return
	var ext := selected_member.get_extension().to_lower()
	if ext!="glb" and ext not in Assets.IMAGES:
		_status("Preview supports GLB, PNG, JPEG and WebP.")
		return
	_lock(true)
	_status("Reading preview…")
	var decoded := await _read(selected,selected_member,local_file,archive)
	if not decoded.is_empty():
		var image := Image.new()
		if decoded.size()>Assets.Project.MAX_ART:
			_status("Preview supports files up to 16 MiB.",true)
		elif ext=="glb":
			var art := Assets.Art.new()
			var entry := art.glb_bytes(decoded,null,"",true)
			if entry.is_empty(): _status(art.error,true)
			else:
				image = Assets.Art.thumbnail(entry,false,160)
				info.text = "%s\n%d triangles  •  %d NPC actions"%[selected_member.get_file(),entry.faces.size()/16,entry.npc_clips.size()]
		elif ext=="png": image.load_png_from_buffer(decoded)
		elif ext=="webp": image.load_webp_from_buffer(decoded)
		else: image.load_jpg_from_buffer(decoded)
		if not image.is_empty():
			preview.texture = ImageTexture.create_from_image(image)
			_status("Preview ready. Import to save this assignment.")
		elif notice.text=="Reading preview…": _status("Cannot preview this image.",true)
	_lock(false)

func _ask(text: String, action: Callable) -> void:
	ask = action
	confirm.dialog_text = text
	confirm.popup_centered()

func _import_pressed() -> void:
	if busy or destination.selected<0: return
	var slot: String = destination.get_selected_metadata()
	if Assets.data().assets.has(slot) or slot==Assets.THEME or slot.begins_with("ui:"):
		_ask("Apply "+selected_member.get_file()+" to "+destination.text+"? Existing artwork there may be replaced.",_install.bind(true))
	else: _install(false)

func _install(replace: bool) -> void:
	_lock(true)
	_status("Verifying and importing…")
	var bytes := await _read(selected,selected_member,local_file,archive)
	if not bytes.is_empty() and not client.cancelled:
		var ok := service.install(client,selected,selected_member,bytes,destination.get_selected_metadata(),policy.get_selected_metadata(),actor_id.text.strip_edges(),actor_name.text.strip_edges(),replace)
		_status(service.message if ok else service.error,not ok)
		if ok: _reload()
	elif client.cancelled: _status("Cancelled.")
	_lock(false)

func _choose_original() -> void:
	chooser.current_file = selected.get_file()
	chooser.popup_centered_ratio(0.7)

func _save_original(path: String) -> void:
	var parent := DirAccess.open(path.get_base_dir())
	if not local_file or not parent or FileAccess.file_exists(path) or parent.is_link(path.get_file()) or path.get_extension().to_lower()!=selected.get_extension().to_lower():
		_status("Choose a new file with the original extension.",true)
	elif Source.blob_id(FileAccess.get_file_as_bytes(local_file))!=client.entries[selected].sha:
		_status("Cached file changed. Open the file again.",true)
	elif DirAccess.copy_absolute(ProjectSettings.globalize_path(local_file),path)==OK: _status("Saved the original GitHub file.")
	else: _status("Cannot save this file.",true)

func _character_selected() -> void:
	key.text = _selected(roster)
	key.editable = false
	label.text = Assets.data().characters[key.text]

func _new_character() -> void:
	roster.deselect_all()
	key.clear()
	label.clear()
	key.editable = true

func _remove_character() -> void:
	if _selected(roster): _ask("Remove "+key.text+" and its artwork assignment?",_edit_character.bind(true))

func _edit_character(remove: bool) -> void:
	var id := key.text.strip_edges()
	if key.editable and Assets.data().get("characters",{}).has(id):
		_status("Select that character in the registry to rename it.",true)
		return
	if service.character(id,label.text,remove):
		_reload()
		_status("Removed "+id if remove else "Saved "+id+". Assign its appearance in Game artwork or Asset browser.")
	else: _status(service.error,true)

func _link_selected() -> void:
	var slot := _selected(linked)
	if slot: _fill(update_policy,Assets.POLICIES,Assets.links(client)[slot].policy)

func _change_policy() -> void:
	if service.set_policy(_selected(linked),update_policy.get_selected_metadata()):
		_reload()
		_status("Update mode saved.")
	else: _status(service.error,true)

func _rollback() -> void:
	var slot := _selected(linked)
	if service.rollback(slot):
		_reload()
		_status("Restored earlier artwork for "+slot+".")
	else: _status(service.error,true)

func _update(slot: String, link: Dictionary, manual: bool) -> bool:
	var file := await client.download(link.path)
	if not file:
		_status(client.error,true)
		return false
	var zip := Archive.new()
	if link.path.get_extension().to_lower()=="zip" and not zip.open(file):
		_status(zip.error,true)
		return false
	var bytes := await _read(link.path,link.member,file,zip)
	if bytes.is_empty() or client.cancelled: return false
	if Assets.links(client).get(slot)!=link:
		_status("The assignment changed. Refresh before updating.",true)
		return false
	if not service.install(client,link.path,link.member,bytes,slot,link.policy,"","",manual):
		_status(service.error,true)
		return false
	return true

func _update_one() -> void:
	var slot := _selected(linked)
	if not slot or busy: return
	var link: Dictionary = Assets.links(client)[slot]
	if link.policy=="pin":
		_status("Change the update mode to unlock this version.",true)
		return
	_lock(true)
	if await _update(slot,link,true): _status("Updated "+slot+".")
	_reload()
	_lock(false)

func refresh() -> void:
	if busy: return
	var config := _config()
	if not Source.valid(config):
		_status("Check the owner/repository, branch and asset folder.",true)
		return
	if config!=client.source:
		client.select(config)
		_read_options()
		_show_index()
	_lock(true)
	_status("Checking "+client.source.repo+"…")
	if not await client.refresh(): _status(client.error,true)
	elif not service.save_source(client.source): _status(service.error,true)
	else:
		var updates := 0
		var waiting := 0
		var missing := 0
		var failures := 0
		var failure := ""
		var links := Assets.links(client)
		for slot in links:
			var link: Dictionary = links[slot]
			if not client.entries.has(link.path): missing+=1
			elif _state(link)=="Update available":
				if link.policy=="auto":
					_status("Updating "+slot+"…")
					if await _update(slot,link,false): updates+=1
					else:
						failures+=1
						failure = notice.text
						if client.cancelled: break
				else: waiting+=1
		if client.cancelled: _status("Refresh cancelled.")
		elif failure: _status("%d updated  •  %d failed  •  %s"%[updates,failures,failure],true)
		else: _status("%s  •  %d files  •  %d updated  •  %d updates available  •  %d missing online"%[client.revision.left(8),client.entries.size(),updates,waiting,missing])
	_show_index()
