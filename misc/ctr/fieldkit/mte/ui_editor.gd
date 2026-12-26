extends Window
## Local PNG substitutions for both 3DS targets. Only Save changes the project.
const Context = preload("context.gd")
const Art = preload("ui_art.gd")
const Maps = preload("map_tools.gd")
const Preview = preload("ui_preview.gd")
const ACCENT := Color("00796d")
const SOFT := Color("3b576f")
const WARN := Color("a54027")
const EXAMPLE := [0,1,2,3,4,5,6,7,9]
var art := Art.new()
var shared := Art.Slots.profile()
var source := ""
var project := ""
var key := ""
var dirty := false
var file_action := ""
var job: Thread
var archive: ZIPReader
var cache := ""
var pending := ""
var panel := PanelContainer.new()
var search := LineEdit.new()
var groups := OptionButton.new()
var only := CheckBox.new()
var list := ItemList.new()
var summary := Label.new()
var heading := Label.new()
var detail := Label.new()
var note := Label.new()
var status := Label.new()
var thumbnail := TextureRect.new()
var preview := Preview.new()
var ink := OptionButton.new()
var bar := HBoxContainer.new()
var browse := FileDialog.new()
var confirm := ConfirmationDialog.new()
var discard := ConfirmationDialog.new()
var reset: Button
var save: Button
var template: Button
var load_png: Button
var read_ruby: Button
var export_theme: Button
var interaction := []
var ready_for_edits := false

static func launch(host: Node, path := ""):
	var window = load("res://mte/ui_editor.gd").new()
	window.source = path
	host.add_child(window)
	window.popup_centered()
	return window

func _label(parent: Control, widget: Label, value: String, font := 14, color := SOFT) -> void:
	parent.add_child(widget)
	widget.add_theme_font_size_override("font_size",font)
	widget.add_theme_color_override("font_color",color)
	widget.text=value
	widget.clip_text=true

func _button(parent: Control, value: String, action: Callable) -> Button:
	var b:=Button.new()
	b.text=value
	b.add_theme_font_size_override("font_size",14)
	b.pressed.connect(action)
	parent.add_child(b)
	interaction.append(b)
	return b

func _col(parent: Control, width: int) -> VBoxContainer:
	var col:=VBoxContainer.new()
	col.custom_minimum_size.x=width
	col.add_theme_constant_override("separation",8)
	parent.add_child(col)
	return col

func _ready() -> void:
	title="UI Artwork"
	project=Context.root
	size=Vector2i(1120,646)
	min_size=Vector2i(1080,642)
	transient=true
	exclusive=true
	close_requested.connect(_close)
	files_dropped.connect(_drop)
	if is_embedded(): get_tree().root.files_dropped.connect(_drop)
	panel.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var style:=StyleBoxFlat.new()
	style.bg_color=Color("eff7fc")
	style.set_content_margin_all(14)
	panel.add_theme_stylebox_override("panel",style)
	add_child(panel)
	var page:=_col(panel,0)
	page.add_child(bar)
	var title_label:=Label.new()
	_label(bar,title_label,"UI Artwork   /   "+("New from 3DS" if source else "Standalone"),21,ACCENT)
	title_label.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	if not source:
		read_ruby=_button(bar,"Read Ruby templates…",_ruby_action)
		_button(bar,"Try example",_ask.bind("example"))
	_button(bar,"Import theme…",_choose.bind("theme"))
	export_theme=_button(bar,"Export theme…",_choose.bind("export"))
	_button(bar,"All templates…",_choose.bind("all"))
	var body:=HBoxContainer.new()
	body.add_theme_constant_override("separation",16)
	body.size_flags_vertical=Control.SIZE_EXPAND_FILL
	page.add_child(body)
	var left:=_col(body,300)
	left.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	search.placeholder_text="Find a slot, file or texture ID"
	search.clear_button_enabled=true
	search.text_changed.connect(func(_s): _filter())
	left.add_child(search)
	var filters:=HBoxContainer.new()
	left.add_child(filters)
	filters.add_child(groups)
	groups.fit_to_longest_item=false
	groups.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	groups.item_selected.connect(func(_i): _filter())
	only.text="Edited"
	only.toggled.connect(func(_v): _filter())
	filters.add_child(only)
	left.add_child(list)
	list.size_flags_vertical=Control.SIZE_EXPAND_FILL
	list.add_theme_font_size_override("font_size",14)
	list.add_theme_constant_override("v_separation",6)
	list.item_selected.connect(func(i): _select(list.get_item_metadata(i)))
	list.item_activated.connect(func(_i): _choose("png"))
	_label(left,summary,"",13)
	var mid:=_col(body,300)
	mid.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	_label(mid,heading,"Choose artwork",18,Color("163553"))
	_label(mid,detail,"",15,ACCENT)
	var check:=TextureRect.new()
	var tile:=Image.create(16,16,false,Image.FORMAT_RGB8)
	tile.fill(Color("e0ebf4"))
	for pos in [Vector2i.ZERO,Vector2i(8,8)]:
		tile.fill_rect(Rect2i(pos,Vector2i(8,8)),Color("f8fcff"))
	check.texture=ImageTexture.create_from_image(tile)
	check.stretch_mode=TextureRect.STRETCH_TILE
	check.size_flags_vertical=Control.SIZE_EXPAND_FILL
	check.custom_minimum_size.y=130
	mid.add_child(check)
	check.add_child(thumbnail)
	thumbnail.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	thumbnail.expand_mode=TextureRect.EXPAND_IGNORE_SIZE
	thumbnail.stretch_mode=TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	thumbnail.texture_filter=CanvasItem.TEXTURE_FILTER_NEAREST
	_label(mid,note,"",13)
	note.custom_minimum_size.y=74
	note.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	note.max_lines_visible=4
	mid.add_child(ink)
	for label in ["Text • automatic","Text • white","Text • dark","Text • already in image"]:
		ink.add_item(label)
	ink.item_selected.connect(_lettering)
	load_png=_button(mid,"Import PNG…",_choose.bind("png"))
	load_png.custom_minimum_size.y=38
	load_png.add_theme_color_override("font_color",ACCENT)
	var tools:=HBoxContainer.new()
	mid.add_child(tools)
	template=_button(tools,"Export template…",_choose.bind("template"))
	template.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	reset=_button(tools,"Reset slot",_reset)
	_button(mid,"Reset all…",_ask.bind("reset"))
	var right:=_col(body,400)
	_label(right,Label.new(),"Layout guide     /     400 × 240  +  320 × 240",14,ACCENT)
	right.add_child(preview)
	preview.picked.connect(_jump)
	var foot:=HBoxContainer.new()
	page.add_child(foot)
	_label(foot,status,"",14)
	status.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	status.custom_minimum_size.y=38
	status.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	status.max_lines_visible=2
	save=_button(foot,"Save artwork",_save)
	save.custom_minimum_size.x=140
	save.add_theme_color_override("font_color",ACCENT)
	var close:=_button(foot,"Close",_close)
	interaction.erase(close)
	add_child(browse)
	browse.access=FileDialog.ACCESS_FILESYSTEM
	browse.file_selected.connect(_file)
	add_child(confirm)
	confirm.confirmed.connect(_confirmed)
	add_child(discard)
	discard.dialog_text="Discard all unsaved artwork changes?"
	discard.ok_button_text="Discard"
	discard.confirmed.connect(queue_free)
	_enable(false)
	if source: _scan(source)
	else: _open()

func _message(value: String, bad := false) -> void:
	status.text=value
	status.tooltip_text=value
	status.add_theme_color_override("font_color",WARN if bad else SOFT)

func _enable(enabled: bool) -> void:
	ready_for_edits=enabled
	for b in interaction: b.disabled=not enabled
	ink.disabled=not enabled
	search.editable=enabled
	groups.disabled=not enabled
	only.disabled=not enabled
	if not enabled: list.mouse_filter=Control.MOUSE_FILTER_IGNORE
	else: list.mouse_filter=Control.MOUSE_FILTER_STOP

func _open() -> void:
	if not art.open_project(project,not source.is_empty()):
		_message(art.error,true)
		return
	_enable(true)
	groups.clear()
	groups.add_item("All groups")
	if source: groups.add_item("Shared slots")
	var categories: Array=[]
	for info in art.slots.values():
		if info.group not in categories: categories.append(info.group)
	categories.sort()
	for category in categories: groups.add_item(category)
	key=Art.Slots.SLOTS[0][0]
	_filter()
	_message("Select a slot and drop a PNG here. The layout guide uses sample text and stats.")

func _filter() -> void:
	if not ready_for_edits: return
	list.clear()
	var query:=search.text.strip_edges().to_lower()
	var group:=groups.get_item_text(groups.selected) if groups.selected>0 else ""
	var selected:=-1
	for id in art.slots:
		var d: Dictionary=art.slots[id]
		var changed:=art.edits.has(id)
		if only.button_pressed and not changed: continue
		if group=="Shared slots":
			if not shared.has(id): continue
		elif group and d.group!=group: continue
		var tooltip: String=d.group+" / "+d.label+"   "+id+"\n"+d.get("details","")
		if query and not tooltip.to_lower().contains(query): continue
		var row:=list.add_item(("%s%s   %d×%d" % ["●  " if changed else "",d.label,d.size.x,d.size.y]))
		list.set_item_metadata(row,id)
		list.set_item_tooltip(row,tooltip)
		if changed: list.set_item_custom_fg_color(row,ACCENT)
		if id==key: selected=row
	if list.item_count:
		selected=maxi(0,selected)
		list.select(selected)
		list.ensure_current_is_visible()
		_select(list.get_item_metadata(selected))
	else:
		_select("")
	summary.text="%d of %d slots    /    %d edited" % [list.item_count,art.slots.size(),art.edits.size()]

func _jump(id: String) -> void:
	if not ready_for_edits or not art.slots.has(id): return
	key=id
	search.text=""
	only.set_pressed_no_signal(false)
	groups.select(0)
	_filter()

func _original(id: String) -> PackedByteArray:
	if archive:
		var file:=id.trim_suffix("_s")+".png"
		return archive.read_file(file,true)
	if source or not shared.has(id): return PackedByteArray()
	return Art.guide(shared[id]).save_png_to_buffer()

func _texture(id: int) -> Dictionary:
	var name_key: String=Art.Slots.SLOTS[id][0]
	if not art.slots.has(name_key): return {}
	if name_key.ends_with("_s") and not art.edits.has(name_key) and key!=name_key:
		name_key=name_key.trim_suffix("_s")
	var d: Dictionary=art.edits.get(name_key,{})
	if not source and d.is_empty(): return {}
	var image:=Art.image(_original(name_key) if d.is_empty() else d.png)
	if not image: return {}
	return {"texture":ImageTexture.create_from_image(image),"ink":Art.text_ink(image,Art.source_ink(id) if source else d.get("ink",0),id)}

func _select(id: String) -> void:
	key=id
	save.disabled=not dirty
	export_theme.disabled=art.edits.is_empty()
	reset.disabled=not art.edits.has(id)
	template.disabled=id.is_empty()
	load_png.disabled=id.is_empty()
	ink.visible=false
	title="UI Artwork"+("   •   Unsaved" if dirty else "")
	if not key:
		heading.text="No matching slots"
		detail.text=""
		note.text="Clear the search or change the group filter."
		thumbnail.texture=null
		preview.hide()
		return
	preview.show()
	var d: Dictionary=art.slots[key]
	var changed:=art.edits.has(key)
	var set_ink: int=art.edits[key].ink if changed else 0
	var idx: int=shared[key].id if shared.has(key) else -1
	var label: String=d.group+"   /   "+d.label
	heading.text=d.label
	heading.tooltip_text=label
	detail.text="%d × %d px   ·   %s   ·   %s" % [d.size.x,d.size.y,d.format,"Edited" if changed else "Original" if archive else "Guide"]
	var image:=Art.image(art.edits[key].png if changed else _original(key))
	thumbnail.texture=ImageTexture.create_from_image(image) if image else null
	var help: String=d.get("details",label)
	if not source and idx in [0,1]: help="Fight mirrors at the right edge. Add the lettering separately in the 80 × 50 slot."
	elif not source and idx in [2,3,4,5]: help="The outer 22 px on the "+("left" if idx<4 else "right")+" extend off screen. Keep labels inside the visible area."
	elif not source and idx in [10,11]: help="Keep the Lv. and HP lettering and gauge borders. The game adds the name, level number and live gauges."
	elif not source and idx==76: help="Include the title in the PNG. The entry number and registration text appear to its right."
	elif not source and idx in [67,68]: help="Party gauge. Keep the lettering and track in the source position. Only the fill changes."
	elif not source and key.ends_with("_s"): help+=". Without an edit, the normal image is used."
	elif not source and not archive: help+=". Export this size guide or read templates from your .3ds."
	if d.format in Art.OPAQUE: help+="  Opaque PNG required."
	if d.format in ["A4","A8"]: help+="  Only alpha is stored."
	if d.format in ["L4","L8","LA4","LA8"]: help+="  Ruby stores luminance."
	note.text=help
	note.tooltip_text=help+"\n"+key
	ink.visible=not source and idx in [0,1,2,3,4,5,6,7,10,11,16,17,18,19,20,21,22,52,65,66,71,72,91,92]
	ink.disabled=not changed
	ink.set_item_disabled(3,idx not in [0,1,2,3,4,5,6,7,20,21,22,91,92])
	ink.select(set_ink)
	preview.show_slot(shared.get(key,d),_texture)

func _lettering(i: int) -> void:
	if not ready_for_edits or not art.edits.has(key): return
	art.edits[key].ink=i
	dirty=true
	_select(key)

func _filename(id: String) -> String:
	var d: Dictionary=art.slots[id]
	var label: String=d.label.replace(" · "," - ").validate_filename().left(64).strip_edges()
	return "%s - %s - %dx%d.png" % [id,label,d.size.x,d.size.y]

func _choose(action: String) -> void:
	if not ready_for_edits: return
	file_action=action
	var ext: String={"png":"png","template":"png","theme":"mteui","export":"mteui","all":"zip","ruby":"3ds"}[action]
	browse.file_mode=FileDialog.FILE_MODE_SAVE_FILE if action in ["template","export","all"] else FileDialog.FILE_MODE_OPEN_FILE
	browse.filters=PackedStringArray(["*."+ext+" ; "+ext.to_upper()])
	browse.current_file={"template":_filename(key) if key else "","export":"My-artwork.mteui","all":"UI-templates.zip"}.get(action,"")
	browse.title={"png":"Import a replacement PNG","template":"Export original template","all":"Export all original templates","theme":"Merge a theme","export":"Export replacements","ruby":"Read templates from your Omega Ruby .3ds"}[action]
	browse.popup_centered_ratio(0.8)

func _drop(files: PackedStringArray) -> void:
	if not visible or not ready_for_edits or browse.visible or confirm.visible or discard.visible: return
	if files.size()>1:
		_batch(files)
		return
	if files.is_empty(): return
	var ext:=files[0].get_extension().to_lower()
	if ext not in ["mteui","png"]:
		_message("Drop a PNG or a .mteui theme.",true)
		return
	file_action="theme" if ext=="mteui" else "png"
	_file(files[0])

# Batch names begin with a stable slot ID. Validate the whole selection
# before merging so a single wrong canvas cannot leave a half-applied theme.
func _batch(paths: PackedStringArray) -> void:
	var draft:=Art.new()
	draft.card=art.card
	draft.slots=art.slots
	var total:=0
	for path in paths:
		var id:=path.get_file().get_basename().get_slice(" - ",0)
		if path.get_extension().to_lower()!="png" or not art.slots.has(id) or draft.edits.has(id):
			_message("Use distinct PNG filenames from All templates. Check "+path.get_file(),true)
			return
		var file:=FileAccess.open(path,FileAccess.READ)
		if not file or file.get_length()>Art.MAX_PNG or total+file.get_length()>Art.MAX:
			_message("Unreadable or oversized selection at "+path.get_file(),true)
			return
		total+=file.get_length()
		var lettering: int=art.edits.get(id,{}).get("ink",0)
		if not draft.assign(id,file.get_buffer(file.get_length()),lettering):
			_message("No changes applied. "+draft.error,true)
			return
	art.edits.merge(draft.edits,true)
	_jump(draft.edits.keys()[0])
	_changed("Imported %d replacement PNGs. Save artwork to update the project." % paths.size())

func _file(path: String) -> void:
	if not ready_for_edits: return
	match file_action:
		"ruby": _scan(path)
		"png":
			if not key: return
			var f:=FileAccess.open(path,FileAccess.READ)
			if not f or f.get_length()>Art.MAX_PNG:
				_message("Choose a readable PNG up to 5 MiB.",true)
				return
			if not art.assign(key,f.get_buffer(f.get_length()),ink.selected if ink.visible else 0):
				_message(art.error,true)
				return
			_changed("Imported "+path.get_file()+". Save artwork to update the project.")
		"theme":
			if not art.read_theme(path,true):
				_message(art.error,true)
				return
			_changed("Theme merged. %d incompatible slots skipped. Save artwork to keep the changes." % art.skipped)
		"export":
			if path.get_extension().to_lower()!="mteui": path+=".mteui"
			if art.write_theme(path): _message("Exported "+path.get_file())
			else: _message(art.error,true)
		"template","all":
			var ext:="png" if file_action=="template" else "zip"
			if path.get_extension().to_lower()!=ext: path+="."+ext
			if FileAccess.file_exists(path):
				_message("Choose a new filename for the template.",true)
				return
			var ok:=_single(path) if file_action=="template" else _all(path)
			if ok: _message("Exported "+path.get_file())
			else: _message("Could not write the templates. Check the destination.",true)

func _single(path: String) -> bool:
	var bytes:=_original(key)
	if bytes.is_empty(): return false
	var out:=FileAccess.open(path,FileAccess.WRITE)
	if not out: return false
	out.store_buffer(bytes)
	out.flush()
	var ok:=out.get_error()==OK and out.get_length()==bytes.size()
	out.close()
	if not ok: DirAccess.remove_absolute(path)
	return ok

func _all(path: String) -> bool:
	if source and archive: return DirAccess.copy_absolute(cache,path)==OK
	var tmp:=path+".tmp-"+Crypto.new().generate_random_bytes(6).hex_encode()
	var z:=ZIPPacker.new()
	if z.open(tmp)!=OK: return false
	var rows:="Slot\tGroup\tName\tWidth\tHeight\tRuby format\tFile\n"
	var ok:=true
	for id in art.slots:
		var info: Dictionary=art.slots[id]
		var file: String=info.group+"/"+_filename(id)
		rows+="%s\t%s\t%s\t%d\t%d\t%s\t%s\n" % [id,info.group,info.label,info.size.x,info.size.y,info.format,file]
		var bytes:=_original(id)
		if bytes.is_empty() or not Art.add_file(z,file,bytes):
			ok=false
			break
	ok=ok and Art.add_file(z,"index.tsv",rows.to_utf8_buffer())
	ok=z.close()==OK and ok
	if not ok or FileAccess.file_exists(path) or DirAccess.rename_absolute(tmp,path)!=OK:
		DirAccess.remove_absolute(tmp)
		return false
	return true

func _changed(message: String) -> void:
	dirty=true
	_filter()
	_message(message)

func _reset() -> void:
	if key and art.edits.erase(key): _changed("Original restored for this slot. Save to apply.")

func _ruby_action() -> void:
	if archive: _ask("fill")
	else: _choose("ruby")

func _ask(request: String) -> void:
	pending=request
	confirm.dialog_text="Clear all replacements? Save artwork to apply." if request=="reset" else "Try the sample battle buttons? This replaces the four command buttons, selected states and header in this draft."
	confirm.ok_button_text="Reset all" if request=="reset" else "Try example"
	if request=="fill":
		confirm.dialog_text="Fill empty slots with the original Ruby images? Existing edits and selected states will stay intact. Saving will include these images in the project, builds and checkpoints. Keep them private."
		confirm.ok_button_text="Fill empty slots"
	confirm.popup_centered()

func _confirmed() -> void:
	if pending=="fill":
		var before:=art.edits.size()
		if not art.fill_from_ruby(archive):
			_message(art.error,true)
			return
		if before==art.edits.size(): _message("All shared slots already have artwork.")
		else: _changed("Filled %d empty slots. Your edits were kept. Save artwork to apply." % (art.edits.size()-before))
	elif pending=="example":
		for id in EXAMPLE:
			var slot: String=Art.Slots.SLOTS[id][0]
			if not art.assign(slot,Art.guide(shared[slot]).save_png_to_buffer(),2 if id in [3,5,7] else 1):
				_message(art.error,true)
				return
		_jump(Art.Slots.SLOTS[1][0])
		_changed("Example applied to this draft. Import your own PNGs or save to try it in a build.")
	else:
		art.edits.clear()
		art.field_pages = PackedByteArray()
		art.field_program = PackedByteArray()
		_changed("All slots restored. Save to clear the project's replacements.")

func _save() -> void:
	if not ready_for_edits or project!=Context.root or project.is_empty(): return
	if not art.write_theme(project.path_join(Art.FILE),true):
		_message(art.error,true)
		return
	dirty=false
	_select(key)
	_message("Artwork saved. Build a new "+(".3ds" if source else "CIA")+" to use the changes.")

func _scan(path: String) -> void:
	_enable(false)
	_message("Reading the original layouts and preparing local PNG templates…")
	cache=ProjectSettings.globalize_path("user://ui-"+Crypto.new().generate_random_bytes(12).hex_encode()+".zip")
	job=Thread.new()
	if job.start(Maps.run.bind("ui-index",[path,cache]))!=OK:
		job=null
		_scan_error("Could not start the template reader.")

func _scan_error(why: String) -> void:
	_clean()
	if not source:
		_enable(true)
		_filter()
	_message(why,true)

func _process(_delta: float) -> void:
	if not job or job.is_alive(): return
	var result: Dictionary=job.wait_to_finish()
	job=null
	if not result.ok:
		_scan_error(result.message)
		return
	archive=ZIPReader.new()
	if archive.open(cache)!=OK:
		archive=null
		_scan_error("Cannot read the layout archive.")
		return
	var scanned:=Art.new()
	if not scanned.catalog(archive.read_file("index.tsv").get_string_from_utf8()):
		_scan_error(scanned.error)
		return
	if source:
		art=scanned
		_open()
	else:
		for id in shared:
			if not scanned.slots.has(id.trim_suffix("_s")):
				_scan_error("A required Ruby layout is missing from the image.")
				return
		_enable(true)
		read_ruby.text="Fill from Ruby…"
		_filter()
		_message("Templates ready. Choose Fill from Ruby to add the missing originals, or import your own PNGs.")

func _clean() -> void:
	if archive:
		archive.close()
		archive=null
	if cache:
		DirAccess.remove_absolute(cache)
		cache=""

func _close() -> void:
	if job: _message("Finish reading the source before closing.")
	elif dirty: discard.popup_centered()
	else: queue_free()

func _exit_tree() -> void:
	if job: job.wait_to_finish()
	_clean()
