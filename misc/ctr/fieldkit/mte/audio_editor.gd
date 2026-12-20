extends Window
## One project library, opened in context from the permanent menu or a species.
const Context = preload("context.gd")
const Bank = preload("audio_bank.gd")
const Cart = preload("audio_card.gd")
const ACCENT := Color("00796d")
const FAINT := Color("3b5772")
const AREAS := {"cry":"Pokémon cries","map":"Map properties","event":"Event audio","trainer":"Trainer themes","card":"Music & fanfare slots","zone":"Map music","shared_event":"Shared event music","shared_trainer":"Shared trainer themes"}
const LABELS := {"1":"Title","6":"Evolution","7":"Trade","8":"Cycling","9":"Surfing","13":"Hall of Fame",
	"19":"Littleroot Town","20":"Oldale Town","21":"Dewford Town","51":"Pokémon Center","55":"Gym","56":"Laboratory",
	"100":"Wild battle","101":"Trainer battle","102":"Gym Leader battle","103":"Rival battle","108":"Elite Four battle","109":"Champion battle",
	"110":"Legendary battle","211":"Healing fanfare","212":"Level up fanfare","213":"Item fanfare","214":"Key item fanfare","215":"Evolution fanfare"}
var bank := Bank.new()
var cart: Cart
var area := ""
var view := ""
var player := AudioStreamPlayer.new()
var dialog := FileDialog.new()
var sd: FileDialog
var page := OptionButton.new()
var target := OptionButton.new()
var filter := LineEdit.new()
var action := OptionButton.new()
var search := LineEdit.new()
var recording := OptionButton.new()
var kind := OptionButton.new()
var title_edit := LineEdit.new()
var fields := {}
var looping := CheckBox.new()
var line := Label.new()
var current := Label.new()
var details := Label.new()
var capacity := Label.new()
var note := Label.new()
var source_buttons := HBoxContainer.new()
var copy_from := OptionButton.new()
var copy_filter := LineEdit.new()
var original: Button
var use: Button
var track := ""
var assigned := ""
var targets := {}
var stock := {}
var pages := []
var songs := {}
var initial := ""
var preferred := ""
var loading := false

static func launch(host: Node, section: String, key := "", card = null, path := ""):
	var ui = load("res://mte/audio_editor.gd").new()
	ui.initial = section
	ui.preferred = key
	host.add_child(ui)
	ui.open_library(card,path)
	return ui

func _label(parent: Node, value: String, color := FAINT, size := 15) -> Label:
	var label := Label.new()
	label.text = value
	label.add_theme_color_override("font_color",color)
	label.add_theme_font_size_override("font_size",size)
	parent.add_child(label)
	return label

func _row(parent: Node) -> HBoxContainer:
	var box := HBoxContainer.new()
	box.add_theme_constant_override("separation",8)
	parent.add_child(box)
	return box

func _column(parent: Node) -> VBoxContainer:
	var col := VBoxContainer.new()
	col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	col.add_theme_constant_override("separation",8)
	parent.add_child(col)
	return col

func _button(parent: Node, caption: String, handler: Callable) -> Button:
	var button := Button.new()
	button.text = caption
	button.custom_minimum_size.y = 33
	button.pressed.connect(handler)
	parent.add_child(button)
	return button

func _option(parent: Node, menu: OptionButton, fn: Callable) -> void:
	menu.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	menu.fit_to_longest_item = false
	menu.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	menu.get_popup().max_size.y = 320
	menu.item_selected.connect(func(_i): fn.call())
	parent.add_child(menu)

func _search(parent: Node, field: LineEdit, caption: String, fn: Callable) -> void:
	parent.add_child(field)
	field.placeholder_text = caption
	field.clear_button_enabled = true
	field.text_changed.connect(func(_s): fn.call())

func _field(parent: Node, key: String, caption: String, low: float, high: float, step: float) -> void:
	var col := _column(parent)
	_label(col,caption)
	var spin := SpinBox.new()
	spin.min_value = low
	spin.max_value = high
	spin.step = step
	spin.value_changed.connect(func(_v): _duration())
	col.add_child(spin)
	fields[key] = spin

func open_library(card, path: String) -> void:
	title = "Music & cries"
	min_size = Vector2i(400,320)
	transient = true
	exclusive = true
	close_requested.connect(_close)
	var base := PanelContainer.new()
	add_child(base)
	base.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var style := StyleBoxFlat.new()
	style.bg_color = Color("eff7fc")
	style.set_content_margin_all(18)
	base.add_theme_stylebox_override("panel",style)
	var scroll := ScrollContainer.new()
	base.add_child(scroll)
	var panel := _column(scroll)
	var top := _row(panel)
	_label(top,"Music & cries",ACCENT,23).size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_button(top,"+ Add music",_choose.bind("Music"))
	_button(top,"+ Add cry",_choose.bind("Cry"))
	if not card:
		_button(top,"+ Add effect",_choose.bind("Effect"))
		_button(top,"+ Add fanfare",_choose.bind("Fanfare"))
	_button(top,"Stop",player.stop)
	if card:
		_button(top,"Set up SD audio…",_choose_sd).tooltip_text = "Copy the DSP firmware from your verified image for standalone games."
	_button(top,"Done",_close)
	add_child(player)
	panel.add_child(HSeparator.new())
	var columns := _row(panel)
	var left := _column(columns)
	left.custom_minimum_size.x = 375
	columns.add_child(VSeparator.new())
	var right := _column(columns)
	right.custom_minimum_size.x = 375
	var heading := _row(left)
	_label(heading,"Project library",ACCENT,18).size_flags_horizontal = Control.SIZE_EXPAND_FILL
	if not card:
		_button(heading,"Remove unused…",_confirm_remove)
		left.add_child(capacity)
		capacity.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		capacity.add_theme_color_override("font_color",FAINT)
		capacity.tooltip_text = "Slots are assigned automatically. Removing an unused entry frees its slot."
	_search(left,search,"Search by sound name or category",_library)
	var row := _row(left)
	_option(row,recording,_select)
	_button(row,"Preview",_preview)
	var name_row := _row(left)
	title_edit.placeholder_text = "Sound name"
	title_edit.max_length = 80
	title_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title_edit.size_flags_stretch_ratio = 2
	name_row.add_child(title_edit)
	_option(name_row,kind,_duration)
	for k in Bank.KINDS:
		kind.add_item(k)
	var settings := _row(left)
	_field(settings,"pitch","Pitch (st)",-12,12,1)
	_field(settings,"speed","Speed ×",0.5,2,0.05)
	_field(settings,"volume","Volume %",0,200,1)
	looping.text = "Loop music"
	left.add_child(looping)
	var timing := _row(left)
	_field(timing,"start","Start (s)",0,600,0.001)
	_field(timing,"end","End (s)",0,600,0.001)
	_field(timing,"fade","Fade (s)",0,10,0.1)
	left.add_child(details)
	details.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_label(left,"End at zero plays to the end. Pitch uses semitones.")
	var actions := _row(left)
	_button(actions,"Save edits",_save)
	_button(actions,"Save as copy",_duplicate)
	_button(actions,"Reset edits",_reset)
	_label(right,"Where it plays",ACCENT,18)
	_option(right,page,_page)
	_search(right,filter,"Find a Pokémon, map, event or sound slot",_targets)
	_option(right,target,_target)
	_option(right,action,_summary)
	right.add_child(current)
	current.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	current.custom_minimum_size.y = 44
	var saving := _row(right)
	use = _button(saving,"Assign selected",_assign.bind(false))
	_button(saving,"Restore original",_assign.bind(true))
	_button(saving,"Listen",_listen)
	right.add_child(source_buttons)
	var src := _column(source_buttons)
	_label(src,"Original sounds   /   Copy to project",ACCENT,16)
	_search(src,copy_filter,"Search the original game",_sources)
	_option(src,copy_from,func(): pass)
	var controls := _row(src)
	original = _button(controls,"Preview original",_stock.bind(false))
	_button(controls,"Make editable copy",_stock.bind(true))
	_button(controls,"Use on map",_use_original).name = "UseOnMap"
	right.add_child(note)
	note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	note.add_theme_color_override("font_color",FAINT)
	panel.add_child(HSeparator.new())
	panel.add_child(line)
	line.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	line.custom_minimum_size.y = 42
	add_child(dialog)
	dialog.access = FileDialog.ACCESS_FILESYSTEM
	dialog.file_mode = FileDialog.FILE_MODE_OPEN_FILE if card else FileDialog.FILE_MODE_OPEN_FILES
	dialog.filters = PackedStringArray(["*.wav, *.ogg, *.mp3, *.bcwav, *.bcstm ; Audio"])
	if card:
		dialog.file_selected.connect(func(path): _import(PackedStringArray([path])))
	else:
		dialog.files_selected.connect(_import)
	popup_centered_clamped(Vector2i(1010,655),0.96)
	if not bank.open(Context.root):
		_message(bank.error,true)
		return
	if card:
		cart = Cart.new()
		if not cart.catalog(card,path):
			_message(cart.error,true)
			return
		var extras := _extras()
		for id in cart.tracks:
			var filename: String = cart.tracks[id]
			if not filename.contains("silence"):
				var text := filename.get_file().get_slice(".",0).trim_prefix("bgm_").trim_prefix("sg_").trim_suffix("_sg").capitalize()
				if text.begins_with("Eye "):
					text = text.replace("Eye ","Trainer encounter ")
				if text.begins_with("E "):
					text = text.replace("E ","Event ")
				if text.begins_with("Win"):
					text = text.replace("Win","Victory ")
				songs[id] = LABELS.get(id,text)
				if int(id) in range(88,99) or int(id) in [105,107]:
					songs.erase(id)
			elif _extra(id):
				songs[id] = "New music slot "+str(extras.find(id)+1)
	pages = ["card","zone","cry","shared_trainer","shared_event"] if cart else ["map","event","trainer","cry"]
	for key in pages:
		page.add_item(AREAS[key])
	if cart and initial=="cry" and preferred and not cart.names.has(preferred):
		_message("This form shares its base cry. Open the base Pokémon to change it.",true)
		page.disabled = true
		return
	page.select(maxi(0,pages.find(initial)))
	_page()
	_library()
	_message("Add a recording, preview it and choose where it plays." if cart else "Choose a sound category to add a recording. The editor picks a free slot automatically.")

func _choose_sd() -> void:
	if not cart:
		return
	if not sd:
		sd = FileDialog.new()
		add_child(sd)
		sd.title = "Choose the SD card root for standalone audio"
		sd.access = FileDialog.ACCESS_FILESYSTEM
		sd.file_mode = FileDialog.FILE_MODE_OPEN_DIR
		sd.dir_selected.connect(_install_sd)
	sd.popup_centered_clamped(Vector2i(800,500))

func _install_sd(folder: String) -> void:
	var dest := folder.path_join("3ds/dspfirm.cdc")
	var image = cart.image
	if FileAccess.file_exists(dest):
		_message("DSP firmware already exists. No file was changed.")
		return
	var file := FileAccess.open(cart.path,FileAccess.READ)
	if not file or not image.files.has("sound/dspaudio.cdc") or not DirAccess.open(folder) or DirAccess.open(folder).is_link("3ds"):
		_message("Choose the SD card root and reattach the original image.",true)
		return
	var entry: Array = image.files["sound/dspaudio.cdc"]
	file.seek(image._data+entry[0])
	var bytes := file.get_buffer(entry[1])
	if bytes.size()!=217976 or image._sha(bytes).hex_encode()!="f296e2e5ec349f6a6cf3e1c70cdd65c20272b6e7ffe55792694e83ae24f168bf" or DirAccess.make_dir_recursive_absolute(dest.get_base_dir())!=OK:
		_message("Cannot prepare DSP firmware from this image.",true)
		return
	var output := FileAccess.open(dest,FileAccess.WRITE)
	if output:
		output.store_buffer(bytes)
		output.close()
	if not output or FileAccess.get_file_as_bytes(dest)!=bytes:
		_message("Cannot write the DSP firmware to this SD card.",true)
		return
	_message("Standalone audio is ready on this SD card. Keep the firmware with your own system.")

func _close() -> void:
	player.stop()
	hide()
	queue_free()

func _message(value: String, warn := false) -> void:
	line.text = value
	line.add_theme_color_override("font_color",Color("96501a") if warn else ACCENT)

func _choose(category: String) -> void:
	if not page.item_count:
		return
	dialog.title = "Add "+category.to_lower()
	dialog.set_meta("kind",category)
	dialog.popup_centered_clamped(Vector2i(860,560))

func _import(paths: PackedStringArray) -> void:
	var added := bank.import_files(paths,dialog.get_meta("kind","Music"))
	_added(added[0] if added else "")
	if added.size()>1:
		_message("Added %d recordings. Select one from the library to assign it." % added.size())

func _added(id: String) -> void:
	if not id:
		_message(bank.error,true)
		return
	search.clear()
	track = id
	_library()
	_message("Added "+bank.tracks[id].name+". Choose Assign selected to use it.")

static func _value(menu: OptionButton) -> String:
	return str(menu.get_item_metadata(menu.selected)) if menu.selected>=0 else ""

static func _list(menu: OptionButton, rows: Dictionary, text: String, focus: String, exact_id := false) -> void:
	menu.clear()
	for id in rows:
		var caption: String = rows[id]
		var id_match := str(id)==text if exact_id else str(id).containsn(text)
		if not text.is_empty() and not caption.containsn(text) and not id_match:
			continue
		menu.add_item(caption)
		var i := menu.item_count-1
		menu.set_item_metadata(i,id)
		if id==focus:
			menu.select(i)

func _library() -> void:
	if not cart:
		var counts := PackedStringArray()
		for k in Bank.KINDS:
			counts.append("%s  %d/%d" % [k,bank.usage.get(k,0),Bank.LIMITS[k]])
		capacity.text = "    ·    ".join(counts)
	var rows := {}
	for id in bank.tracks:
		var r: Dictionary = bank.tracks[id]
		rows[id] = r.kind+"  /  "+r.name
	# Random track IDs can contain the digits in another recording's name.
	# Only accept complete IDs here. Numeric destination lists still support partial IDs.
	_list(recording,rows,search.text,track,true)
	_select()

func _select() -> void:
	player.stop()
	track = _value(recording)
	loading = true
	var row: Dictionary = bank.tracks.get(track,{})
	title_edit.text = row.get("name","")
	kind.select(Bank.KINDS.find(row.get("kind","Music")))
	looping.button_pressed = row.get("loop",false)
	for key in fields:
		fields[key].value = row.get(key,100 if key=="volume" else (1 if key=="speed" else 0))
	loading = false
	_duration()

func _duration() -> void:
	if loading or fields.size()<6:
		return
	if not track:
		details.text = "Add WAV, OGG, MP3, BCWAV or BCSTM audio."
		return
	var seconds: float = bank.tracks[track].seconds/fields.speed.value
	details.text = "%.3f seconds" % seconds
	if cart:
		details.text += "  ·  %d of 1,024 sounds" % bank.tracks.size()
	else:
		details.text += "  ·  %.1f KiB in game" % (Bank.Codec.compressed_size(roundi(seconds*24000))/1024.0)

func _edited() -> Dictionary:
	if not track:
		_message("Add or select a sound first.",true)
		return {}
	var row: Dictionary = bank.tracks[track].duplicate()
	row.name = title_edit.text.strip_edges()
	if row.kind!=Bank.KINDS[kind.selected]:
		row.erase("slot")
		row.kind = Bank.KINDS[kind.selected]
	row.loop = looping.button_pressed
	for key in fields:
		row[key] = fields[key].value
	if not row.loop:
		row.start = 0
		row.end = 0
	if not Bank.valid(row):
		_message("Check the name and loop points against the edited duration.",true)
		return {}
	return row

func _save() -> bool:
	var row := _edited()
	if row.is_empty():
		return false
	var old = bank.tracks[track]
	bank.tracks[track] = row
	if not bank.save():
		bank.tracks[track] = old
		_message(bank.error,true)
		return false
	search.clear()
	_library()
	_summary()
	_message("Saved "+row.name+" everywhere this sound is used.")
	return true

func _duplicate() -> void:
	var row := _edited()
	if row.is_empty():
		return
	row.erase("slot")
	row.name = row.name.left(73)+" (copy)"
	var id := "a"+Crypto.new().generate_random_bytes(8).hex_encode()
	bank.tracks[id] = row
	if not bank.save():
		bank.tracks.erase(id)
		_message(bank.error,true)
		return
	_added(id)

func _confirm_remove() -> void:
	if not track:
		_message("Select an unused recording to remove.",true)
		return
	var confirm := ConfirmationDialog.new()
	confirm.title = "Free this slot?"
	confirm.dialog_text = "Remove “%s” from the library? The recording stays in the project folder." % bank.tracks[track].name
	confirm.ok_button_text = "Remove"
	add_child(confirm)
	confirm.confirmed.connect(_remove.bind(track))
	confirm.visibility_changed.connect(func():
		if not confirm.visible:
			confirm.queue_free())
	confirm.popup_centered()

func _remove(id: String) -> void:
	if not bank.remove_unused(id):
		_message(bank.error,true)
		return
	_library()
	_message("Removed the unused entry. Its slot is available again.")

func _reset() -> void:
	_select()
	if track:
		for key in fields:
			fields[key].value = 100 if key=="volume" else (1 if key=="speed" else 0)
		looping.button_pressed = kind.selected==0
		_message("Original speed, pitch and volume restored for preview. Save edits to keep them.")

func _play(data: PackedByteArray, row := {}) -> void:
	if data.is_empty():
		_message(bank.error if bank.error else bank.codec.error,true)
		return
	if row.get("fade",0)>0 and row.get("kind","")=="Music":
		var fade := int(row.fade*24000)
		for i in mini(data.size()/2,fade):
			data.encode_s16(i*2,data.decode_s16(i*2)*i/fade)
	var w := Bank.Codec.wave(data)
	if row.get("loop",false):
		w.loop_begin = int(row.start*24000)
		w.loop_end = int(row.end*24000) if row.end else data.size()/2
		w.loop_mode = AudioStreamWAV.LOOP_FORWARD
	player.stop()
	player.stream = w
	player.play()
	_message("Playing "+row.get("name","original sound"))

func _preview() -> void:
	var row := _edited()
	if row:
		_play(bank.samples(row),row)

func _extras() -> Array:
	var result := []
	for key in cart.tracks:
		if _extra(key):
			result.append(key)
	result.sort_custom(func(a,b): return (int(a)+18)%211 < (int(b)+18)%211)
	return result

func _extra(id: String) -> bool:
	return cart and cart.tracks.get(id,"").contains("silence") and id not in ["0","2","45","192"]

func _page() -> void:
	view = pages[page.selected]
	area = "card" if view.begins_with("shared_") else view
	filter.clear()
	copy_filter.clear()
	action.clear()
	targets = {}
	stock = {}
	match area:
		"map","trainer","cry":
			if cart:
				targets = cart.names
				stock = cart.names
			else:
				var table := Context.read_table({"map":"maps","trainer":"trainers","cry":"species"}[area])
				for key in table:
					targets[key] = table[key].name
			if area!="cry":
				for key in (Bank.MAP if area=="map" else Bank.TRAINER):
					action.add_item(key)
		"event":
			var all := Bank.events(Context.read_table("maps"))
			for key in all:
				targets[key] = all[key][2]
			for key in Bank.COMMAND:
				action.add_item(key)
		"card":
			if view=="card":
				for id in _extras():
					targets[id] = _caption(id)
			for id in songs:
				if view=="shared_event" and (int(id)<130 or (int(id)>175 and int(id)<211)):
					continue
				if view=="shared_trainer" and not (int(id)>=71 and int(id)<=129):
					continue
				targets[id] = _caption(id)
			stock = targets.duplicate()
		"zone":
			targets = cart.places
			for id in songs:
				if int(id)<=210:
					stock[id] = _caption(id)
	action.visible = action.item_count>0
	source_buttons.visible = cart!=null
	original.get_parent().get_node("UseOnMap").visible = area=="zone"
	if cart:
		note.text = "Build adds a new wave for each assigned cry. Maximum 2.83 seconds." if area=="cry" else "27 new slots use silent IDs. A named theme changes everywhere it plays."
		if view.begins_with("shared_"):
			note.text = "This changes an existing theme everywhere the cartridge uses it. Individual trainer and event commands are available in standalone projects."
	else:
		note.text = "The 3DS player needs your own DSP firmware on the SD card at /3ds/dspfirm.cdc. Music loops and cries play once."
	_targets()
	preferred = ""

func _targets() -> void:
	_list(target,targets,filter.text,preferred if preferred else _value(target))
	_target()

func _target() -> void:
	var id := _value(target)
	if area=="event":
		var rule: Dictionary = bank.links.get(Bank.address(area,id,""),{})
		action.select(Bank.COMMAND.find(rule.get("slot","None")))
	_sources()
	_summary()

func _caption(id: String) -> String:
	var key := Bank.address("card",id,"")
	return songs[id]+"  ·  "+bank.tracks[bank.links[key].track].name if bank.links.has(key) else songs[id]

func _sources() -> void:
	var key := _value(target)
	if area=="zone":
		key = bank.links.get(Bank.address("zone",key,""),{}).get("slot",cart.zones.get(key,""))
	_list(copy_from,stock,copy_filter.text,key)

func _summary() -> void:
	var id := _value(target)
	var key := Bank.address(area,id,action.text if action.item_count else "")
	var link: Dictionary = bank.links.get(key,{})
	assigned = link.get("track","")
	var caption := "Original" if cart else "No sound assigned"
	if area=="zone" and id:
		var slot: String = link.get("slot",cart.zones[id])
		caption = songs.get(slot,"Map editor default" if slot=="" else "Original silence")
		assigned = bank.links.get(Bank.address("card",slot,""),{}).get("track","")
	if assigned:
		caption = bank.tracks[assigned].name
	elif link and area=="event":
		caption = link.slot
	elif link and area=="map":
		caption = "Keep playing across maps"
	elif area=="cry" and not cart:
		caption = "No cry assigned"
	current.text = "Current   /   "+caption if id else "No matching entries. Add one in the editor first."
	use.disabled = not id
	use.text = "Apply command" if area=="event" else "Assign selected"

func _assign(restore: bool) -> void:
	var id := _value(target)
	if not id:
		return
	var slot := action.text if action.item_count else ""
	var no_track := (area=="map" and action.selected==6) or (area=="event" and action.selected not in Bank.NEED_TRACK)
	if area=="event" and action.selected==0:
		restore = true
	if not restore and not no_track and not _save():
		return
	var prior := bank.links.duplicate(true)
	if not restore and area=="zone":
		slot = ""
		var free := ""
		for index in _extras():
			var key := Bank.address("card",index,"")
			if not bank.links.has(key) and free.is_empty():
				free = index
			if bank.links.get(key,{}).get("track","")==track:
				slot = index
				break
		if not slot:
			if not free:
				_message("All new slots are used. Select a saved slot or free one first.",true)
				return
			slot = free
			bank.links[Bank.address("card",slot,"")] = {"area":"card","id":slot,"slot":"","track":track}
	if restore and area=="card" and _extra(id):
		for r in bank.links.values():
			if r.area=="zone" and r.slot==id:
				_message("Restore the music for "+cart.places[r.id]+" before freeing this slot.",true)
				return
	if cart and area=="cry" and not restore and bank.tracks[track].seconds/float(bank.tracks[track].speed)>68000.0/24000:
		_message("Shorten this cry to 2.83 seconds or increase its speed.",true)
		return
	if not bank.assign(area,id,slot,"" if no_track or area=="zone" else track,restore):
		bank.links = prior
		_message(bank.error,true)
		return
	if cart and area in ["card","zone"]:
		preferred = id
		_page()
	else:
		_target()
	_message(("Restored " if restore else "Saved for ")+targets[id])

func _listen() -> void:
	if assigned:
		var row: Dictionary = bank.tracks[assigned]
		_play(bank.samples(row),row)
	elif cart:
		var id := _value(target)
		if area=="zone" and id:
			id = bank.links.get(Bank.address(area,id,""),{}).get("slot",cart.zones[id])
		_original(id,false)
	else:
		_message("No recording assigned here.")

func _stock(copy: bool) -> void:
	_original(_value(copy_from),copy)

func _original(id: String, copy: bool) -> void:
	if not id:
		return
	if area!="cry" and _extra(id):
		var used: String = bank.links.get(Bank.address("card",id,""),{}).get("track","")
		if not used:
			_message("Choose a filled slot to preview or copy.",true)
			return
		track = used
		search.clear()
		_library()
		if copy:
			_duplicate()
		else:
			_preview()
		return
	var data := cart.original(area=="cry",id)
	var ext := "bcwav" if area=="cry" else "bcstm"
	if copy:
		_added(bank.add(stock.get(id,"Original"),"Cry" if area=="cry" else "Music",data,ext))
	else:
		_play(bank.codec.decode(data,ext))

func _use_original() -> void:
	var slot := _value(copy_from)
	var id := _value(target)
	if not slot or not id or int(slot)>210 or (_extra(slot) and not bank.links.has(Bank.address("card",slot,""))):
		_message("Choose a music track or a filled new slot.",true)
		return
	if bank.assign("zone",id,slot,""):
		_summary()
		_message("Map theme saved.")
	else:
		_message(bank.error,true)
