extends VBoxContainer
## Only Studio can designate a local Blender executable. Projects contain data.
const Context = preload("context.gd")
const Store = preload("project_store.gd")
const Project = preload("independent.gd")
const Art = preload("independent_art.gd")
var fields := {}
var store := Store.new()
var art := Art.new()
var cfg := {}
var original := {}
var status := Label.new()
var identity := Label.new()
var slot: OptionButton
var kit: OptionButton
var brush: OptionButton
var apply: Button
var palette: Button
var importing_terrain := false
var importing_objects := false
var objects_button: Button
var preview: TextureRect
var assigned: Label
var animate: CheckBox
var watercolor: CheckBox
var dialog := FileDialog.new()
var action := ""
var pending := ""
var blender := OS.get_environment("MTE_BLENDER")
var pending_slot := ""
var pane := ScrollContainer.new()
var home := preload("home_editor.gd").new()

func _ready() -> void:
	var top := HBoxContainer.new()
	add_child(top)
	_button(top,"Save settings",_save)
	_button(top,"Reload",_load_form)
	identity.size_flags_horizontal = SIZE_EXPAND_FILL
	identity.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	identity.add_theme_color_override("font_color",Color("00796d"))
	top.add_child(identity)
	add_child(pane)
	home.hide()
	add_child(home)
	pane.size_flags_vertical = SIZE_EXPAND_FILL
	add_child(status)
	status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	add_child(dialog)
	dialog.access = FileDialog.ACCESS_FILESYSTEM
	dialog.file_selected.connect(_selected)
	_load_form()

func dirty() -> bool:
	return cfg != original

func _label(parent: Node, text: String, heading := false) -> Label:
	var l := Label.new()
	l.text = text
	if heading:
		l.add_theme_font_size_override("font_size",19)
		l.add_theme_color_override("font_color",Color("00796d"))
	parent.add_child(l)
	return l

func _button(parent: Node, text: String, fn: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size.y = 36
	parent.add_child(b)
	b.pressed.connect(fn)
	return b

func _field(parent: Node, text: String, field: Control) -> void:
	var row := HBoxContainer.new()
	parent.add_child(row)
	var label := _label(row,text)
	label.custom_minimum_size.x = 128
	label.size_flags_vertical = SIZE_SHRINK_CENTER
	field.size_flags_horizontal = SIZE_EXPAND_FILL
	row.add_child(field)

func _text(parent: Node, caption: String, target: Dictionary, key: String, limit: int) -> void:
	var input := LineEdit.new()
	input.max_length = limit
	input.text = target[key]
	input.text_changed.connect(func(value): target[key] = value)
	_field(parent,caption,input)
	fields[key] = input

func _amount(parent: Node, caption: String, dict: Dictionary, key: String, limit: int) -> void:
	var amount := SpinBox.new()
	amount.max_value = limit
	amount.value = dict.get(key,0)
	amount.update_on_text_changed = true
	amount.value_changed.connect(func(value): dict[key] = int(value))
	_field(parent,caption,amount)

func _choice(parent: Node, caption: String, table: String, current: String, changed: Callable) -> void:
	var records := Context.read_table(table)
	var choices := OptionButton.new()
	choices.fit_to_longest_item = false
	for key in records:
		choices.add_item(records[key].name+"  /  "+key)
		choices.set_item_metadata(choices.item_count-1,key)
		if key == current:
			choices.select(choices.item_count-1)
	choices.item_selected.connect(func(i): changed.call(choices.get_item_metadata(i)))
	_field(parent,caption,choices)

func _column(parent: Node) -> VBoxContainer:
	var panel := PanelContainer.new()
	panel.size_flags_horizontal = SIZE_EXPAND_FILL
	parent.add_child(panel)
	var margin := MarginContainer.new()
	for side in ["left","right","top","bottom"]:
		margin.add_theme_constant_override("margin_"+side,14)
	panel.add_child(margin)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation",8)
	column.custom_minimum_size.x = 350
	margin.add_child(column)
	return column

func _identity() -> void:
	var uid: String = cfg.standalone.uid
	identity.text = Project.title_id(uid)+"   /   "+Project.product(uid)

func _load_form() -> void:
	cfg = Context.read_table("adventure")
	original = cfg.duplicate(true)
	art = Art.new()
	status.text = ""
	for child in pane.get_children():
		child.free()
	fields.clear()
	var columns := HBoxContainer.new()
	columns.size_flags_horizontal = SIZE_EXPAND_FILL
	pane.add_child(columns)
	var left := _column(columns)
	_label(left,"Game identity",true)
	_text(left,"Game title",cfg,"title",63)
	_text(left,"Publisher",cfg.standalone,"publisher",63)
	var rate := OptionButton.new()
	rate.add_item("Default (up to 60 FPS)",60)
	rate.add_item("40 FPS",40)
	rate.select(rate.get_item_index(int(cfg.standalone.get("render_fps",60))))
	rate.tooltip_text = "Both CIA builds use this target for both screens. Gameplay speed stays the same."
	rate.item_selected.connect(func(index):
		var fps := rate.get_item_id(index)
		if fps == 60 and not original.standalone.has("render_fps"):
			cfg.standalone.erase("render_fps")
		else:
			cfg.standalone.render_fps = float(fps)
	)
	_field(left,"Frame rate",rate)
	fields.render_fps = rate
	var generation := Label.new()
	generation.text = "Ultra Sun  ·  Gen 7" if Project.Battle.is_sun(cfg.standalone) else "Omega Ruby  ·  Gen 6"
	generation.tooltip_text = "The verified ROM sets the battle rules for both CIA sizes."
	_field(left,"Base game",generation)
	fields.battle_generation = generation
	_identity()
	var regen := _button(left,"Change installation ID…",_change_id)
	regen.tooltip_text = "Keep the same ID for updates. A new ID installs a separate copy with its own saves."
	_label(left,"New game",true)
	_text(left,"Player",cfg.players,"hero",24)
	_choice(left,"Start map","maps",cfg.home,func(key): cfg.home = key)
	_choice(left,"Partner","species",cfg.starters[0],func(key): cfg.starters[0] = key)
	_text(left,"Introduction",cfg,"intro",500)
	_amount(left,"Funds",cfg,"funds",9999999)
	if Project.Battle.is_sun(cfg.standalone):
		_button(left,"Ride Pager…",_ride_settings)
		_button(left,"Import ride gear…",_choose.bind("gear"))
		_button(left,"Field objects and crossings",_field_script)
	else:
		_button(left,"Field rules, mounts and crossings",_field_script)
	fields.bag = _label(left,"Starting bag",true)
	var items := Context.read_table("items")
	for key in items:
		_amount(left,items[key].name,cfg.inventory,key,9999)
	var right := _column(columns)
	_label(right,"Game artwork",true)
	slot = OptionButton.new()
	slot.fit_to_longest_item = false
	var slots := Project.slots(Context.read_table("species"),Project.Battle.is_sun(cfg.standalone))
	for key in slots:
		slot.add_item(slots[key])
		slot.set_item_metadata(slot.item_count-1,key)
	slot.item_selected.connect(func(_i): _preview())
	_field(right,"Assign to",slot)
	preview = TextureRect.new()
	preview.custom_minimum_size.y = 108
	preview.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	preview.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	right.add_child(preview)
	assigned = _label(right,"")
	assigned.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	assigned.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	var row := HBoxContainer.new()
	right.add_child(row)
	_button(row,"Import artwork…",_choose.bind("asset"))
	_button(row,"Use default",_reset_slot)
	animate = CheckBox.new()
	right.add_child(animate)
	animate.toggled.connect(func(on):
		var current: Dictionary = cfg.standalone.assets.get(_key(),{})
		if _key()=="hero" or _key().begins_with("actor:") or _key().begins_with("ride:") or _key().begins_with("gear:"):
			if on: current.erase("field_clips")
			else: current.field_clips = false
			_preview()
			status.text = "Save settings to keep the field animation change."
			return
		if on: current.animated = true
		else: current.erase("animated")
		status.text = "Save settings to keep the battle animation change.")
	watercolor = CheckBox.new()
	watercolor.text = "Watercolor and ink"
	watercolor.tooltip_text = "Use watercolor and ink on this model. Ultra Sun defaults to standard lighting."
	right.add_child(watercolor)
	watercolor.toggled.connect(func(on):
		var current: Dictionary = cfg.standalone.assets.get(_key(),{})
		current.watercolor = on
		_preview()
		status.text = "Save settings to keep the model style.")
	var library_header := HBoxContainer.new()
	right.add_child(library_header)
	_label(library_header,"Tile libraries",true).size_flags_horizontal = SIZE_EXPAND_FILL
	_button(library_header,"Import terrain…",_choose.bind("terrain"))
	kit = OptionButton.new()
	brush = OptionButton.new()
	kit.fit_to_longest_item = false
	brush.fit_to_longest_item = false
	_field(right,"Library",kit)
	_field(right,"Object",brush)
	kit.item_selected.connect(func(_i): _brushes())
	brush.item_selected.connect(func(_i): _brush_preview())
	apply = _button(right,"Assign selected object",_apply)
	palette = _button(right,"Add terrain to palette",_toggle_palette)
	palette.tooltip_text = "Add all single-cell ground brushes without replacing existing assignments."
	var object_row := HBoxContainer.new()
	right.add_child(object_row)
	_button(object_row,"Import objects…",_choose.bind("objects")).tooltip_text = "Import a GLB or all object brushes from a tile library."
	objects_button = _button(object_row,"Add selected object",_add_selected_object)
	objects_button.tooltip_text = "Add this brush to the independent scenery layer."
	_button(right,"Manage object library…",_manage_objects)
	if Project.Battle.is_sun(cfg.standalone):
		_button(right,"Import Ultra Sun terrain…",_choose.bind("ultra")).tooltip_text = "Replace the 11 shared field and battle brushes in this draft. Save settings to keep the change."
	var hint := _label(right,"Save settings, then open Maps & terrain → Objects to choose up to 256 models per map. Import terrain adds all ground brushes from a .blend, .obj or .mtetiles file. Save settings to use them in Maps & terrain. To change a single shared slot, use Assign selected object. Assigned images stay flat. Edit the launcher in Presentation → HOME Menu banner & icon. Use images for the title and battle impacts. A transparent square PNG works best for impacts.")
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	var models := Context.root.path_join("models")
	for path in DirAccess.get_files_at(models):
		if path.ends_with(".mtetiles") and Project.media_path("models/"+path):
			_register("models/"+path)
	_preview()
	if home.visible: home.open(cfg,status,home.size_menu.selected)

func focus_tool(command: String) -> void:
	if command=="icon":
		pane.hide()
		home.open(cfg,status)
		return
	if home.visible:
		home.player.stop()
		home.hide()
		pane.show()
		_preview()
	var slots := {"cover":"cover","hero":"hero","rival":"actor:rival","tiles":"tile:g","models":"tile:t"}
	var focus: Control = slot
	if slots.has(command):
		for i in slot.item_count:
			if slot.get_item_metadata(i)==slots[command]:
				slot.select(i)
				_preview()
				break
	elif command!="art":
		focus = fields[{"settings":"title","title":"title","start":"hero","intro":"intro","bag":"bag"}[command]]
	if command=="tiles" and not kit.disabled:
		focus = kit
	if focus.focus_mode!=FOCUS_NONE:
		focus.grab_focus()
	pane.ensure_control_visible.call_deferred(focus)

func _change_id() -> void:
	var ask := ConfirmationDialog.new()
	ask.title = "Create a separate installation?"
	ask.dialog_text = "A new ID creates a separate game and save file.\nKeep the current ID for updates to this game."
	ask.ok_button_text = "Generate new ID"
	add_child(ask)
	ask.confirmed.connect(func():
		var uid := Project.new_id()
		while uid == cfg.standalone.uid:
			uid = Project.new_id()
		cfg.standalone.uid = uid
		_identity()
		status.text = "New identity selected. Save settings to keep it."
	)
	ask.visibility_changed.connect(func():
		if not ask.visible:
			ask.queue_free()
	)
	ask.popup_centered()

func _key() -> String:
	return slot.get_selected_metadata()

func _register(relative: String) -> void:
	for i in kit.item_count:
		if kit.get_item_metadata(i) == relative:
			kit.select(i)
			return
	kit.add_item("Tiles  /  "+relative.get_file().left(12))
	kit.set_item_metadata(kit.item_count-1,relative)
	kit.select(kit.item_count-1)

func _brushes() -> void:
	brush.clear()
	var enabled := kit.item_count > 0
	kit.disabled = not enabled
	palette.disabled = true
	brush.disabled = not enabled
	objects_button.disabled = not enabled
	apply.disabled = true
	if not enabled:
		return
	var relative: String = kit.get_selected_metadata()
	var library := art.kit(relative)
	if library.is_empty():
		status.text = art.error
		return
	var selected := 0
	for i in library.all.size():
		var entry: Dictionary = library.all[i]
		brush.add_item(entry.name)
		if entry.role > 0 and "tile:"+".gphswbrc"[int(entry.role)] == _key():
			selected = i
	var current: Dictionary = cfg.standalone.assets.get(_key(),{})
	if current.get("file") == relative:
		selected = int(current.get("brush",0))
	brush.select(selected if selected < brush.item_count else 0)
	apply.disabled = Project.image_only(_key())
	palette.disabled = false
	palette.text = "Remove terrain from palette" if _palette_keys(relative) else "Add terrain to palette"

func _add_selected_object() -> void:
	if brush.selected<0: return
	var path: String = kit.get_selected_metadata()
	status.text = Project.Scenery.add(cfg.standalone.assets,path,art.kit(path).all,brush.selected)

func _manage_objects() -> void:
	var picker := preload("res://addons/map_painter/object_palette.gd").new()
	add_child(picker)
	picker.open_library(cfg.standalone.assets,Context.read_table("maps"))
	picker.applied.connect(func(_palette): status.text = "Library updated. Save settings to keep the changes.")

func _palette_keys(path: String) -> Array:
	var assets: Dictionary = cfg.standalone.assets
	return assets.keys().filter(func(k): return Project.Terrain.from_slot(k) != "" and assets[k].file == path)

func _toggle_palette(add_only := false) -> void:
	if palette.disabled: return
	var path: String = kit.get_selected_metadata()
	var keys := _palette_keys(path)
	var assets: Dictionary = cfg.standalone.assets
	if keys.is_empty() or add_only:
		status.text = Project.Terrain.add_library(assets,path,art.kit(path).all)
	else:
		var used := Project.Terrain.used(Context.read_table("maps"))
		for key in keys:
			if used.has(Project.Terrain.from_slot(key)):
				status.text = "This terrain is still painted on a map. Replace those cells before removing it."
				return
		for key in keys: assets.erase(key)
		status.text = "Removed terrain from the palette. The library and shared slots are unchanged. Save settings to keep this change."
	_brushes()

func _brush_preview() -> void:
	if brush.disabled:
		return
	var entry := art.resolve({"file":kit.get_selected_metadata(),"brush":brush.selected})
	if not entry.is_empty():
		_show_image(entry)
		assigned.text = "Preview only  /  "+brush.text

func _apply() -> void:
	if not apply.disabled:
		_bind({"file":kit.get_selected_metadata(),"brush":brush.selected})

func _show_image(entry: Dictionary) -> void:
	var ground := Project.Terrain.role(entry) != "." if entry.has("role") else (_key().begins_with("tile:") and _key().right(1) in "gpscwb")
	var img := Art.thumbnail(entry,ground,128) if entry.has("faces") else entry.tex as Image
	preview.show()
	preview.texture = ImageTexture.create_from_image(img)

func _preview() -> void:
	preview.texture = null
	preview.texture_filter = CanvasItem.TEXTURE_FILTER_PARENT_NODE
	animate.hide()
	watercolor.hide()
	assigned.text = "Built-in artwork"
	assigned.tooltip_text = ""
	var current: Dictionary = cfg.standalone.assets.get(_key(),{})
	if current.is_empty() and _key() in ["icon","icon_small","banner"]:
		var built_in := preload("home_menu.gd").new()
		if built_in.load_sources(cfg,art):
			built_in.compose(cfg)
			preview.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
			preview.texture = ImageTexture.create_from_image(built_in.images[_key()])
	if not current.is_empty():
		if Project.character_glb(_key(),current.file):
			if Project.Battle.is_sun(cfg.standalone) and not current.has("watercolor"):
				current = current.duplicate()
				current.watercolor = false
			watercolor.show()
			watercolor.set_pressed_no_signal(current.get("watercolor",not Project.Battle.is_sun(cfg.standalone)))
		var entry := art.resolve(current,_key())
		if not entry.is_empty():
			_show_image(entry)
			if _key().begins_with("species:") and entry.has("actions"):
				var clips: Dictionary = entry.actions
				var titles := PackedStringArray()
				for id in Art.Motion.BATTLE:
					if clips.has(id): titles.append(Art.Motion.BATTLE[id]+"  ·  "+clips[id])
				animate.show()
				animate.set_pressed_no_signal(current.get("animated",false))
				animate.disabled = not clips.has(1) and not animate.button_pressed
				animate.text = "Use battle animations (%d)" % clips.size() if clips.has(1) else "Requires a rig and 01 Idle action"
				animate.tooltip_text = "\n".join(titles)
			assigned.text = entry.get("name",current.file.get_file().left(12)+"."+current.file.get_extension())
			if _key().begins_with("ride:") and current.file.ends_with(".glb"):
				animate.show()
				animate.disabled = false
				var flying := _key()=="ride:charizard"
				var actions: Dictionary = entry.flight_clips if flying else entry.ride_clips
				animate.text = "Use ride animations (%d)" % actions.size()
				animate.tooltip_text = "Glide plays once with Charizard Glide on the land rider. Enable Paired only when the mount includes the rider." if flying else "GLB clips   /   Idle, Walk, Run, Action"
				animate.set_pressed_no_signal(current.get("field_clips",true))
			if (_key()=="hero" or _key().begins_with("gear:") or _key().begins_with("actor:")) and current.file.ends_with(".glb"):
				var hero := _key()=="hero" or _key().begins_with("gear:")
				var sun := Project.Battle.is_sun(cfg.standalone)
				var defaults := Art.Motion.player_defaults(Context.root,current,entry,_key(),sun)
				var titles: Array = Art.Motion.NPC if not hero else Art.Motion.SUN_PLAYER if sun else Art.Motion.PLAYER
				var conflicts: Dictionary = entry.npc_duplicates if not hero else entry.sun_duplicates if sun else entry.player_duplicates
				var list := PackedStringArray(["Trainer animations override embedded actions."])
				for i in titles.size():
					if i==25 and _key()=="gear:water": continue
					var path := Art.Motion.FOLDER+"/%s-%d.p3a"%[_key().replace(":","-"),i+1]
					var source: String = defaults.get(i+1,"No automatic match")
					if conflicts.has(i+1): source = "Multiple matches, assign one"
					if FileAccess.file_exists(Context.root.path_join(path)): source = "Project assignment"
					list.append(titles[i]+"  ·  "+source)
				if _key()=="hero": assigned.text = "GLB  ·  "+Art.Motion.player_walk_status(Context.root,defaults)
				assigned.tooltip_text = "\n".join(list)
				animate.show()
				animate.disabled = false
				animate.text = "Use GLB field actions"
				animate.set_pressed_no_signal(current.get("field_clips",true))
				animate.tooltip_text = assigned.tooltip_text
		else:
			assigned.text = art.error
		if current.file.ends_with(".mtetiles"):
			_register(current.file)
	preview.visible = preview.texture != null
	_brushes()

func _bind(binding: Dictionary) -> void:
	if Project.image_only(_key()) and binding.file.get_extension() not in Project.Sequence.IMAGES:
		status.text = "Use a PNG, JPG or WebP image here."
		return
	var prior: Dictionary = cfg.standalone.assets.get(_key(),{})
	if Project.character_glb(_key(),binding.file) and prior.has("watercolor") and not binding.has("watercolor"):
		binding.watercolor = prior.watercolor
	if (_key()=="hero" or _key().begins_with("actor:") or _key().begins_with("ride:") or _key().begins_with("gear:")) and binding.file.ends_with(".glb") and prior.has("field_clips") and not binding.has("field_clips"):
		binding.field_clips = prior.field_clips
	if Project.Battle.is_sun(cfg.standalone) and Project.character_glb(_key(),binding.file) and not binding.has("watercolor"):
		binding.watercolor = false
	var entry := art.resolve(binding,_key())
	if entry.is_empty():
		status.text = art.error
		return
	if _key().begins_with("species:") and entry.get("actions",{}).has(1):
		binding.animated = true
	if _key().begins_with("tile:") and prior!=binding: cfg.standalone.erase("ultra_terrain")
	cfg.standalone.assets[_key()] = binding
	cfg.standalone.get("home_menu",{}).erase(_key())
	_preview()
	status.text = "Assigned to "+slot.text+". Save settings to keep this change."

func _reset_slot() -> void:
	if _key().begins_with("tile:"): cfg.standalone.erase("ultra_terrain")
	cfg.standalone.assets.erase(_key())
	cfg.standalone.get("home_menu",{}).erase(_key())
	_preview()
	status.text = "Default restored. Save settings to keep this change."

func _ride_settings() -> ConfirmationDialog:
	const Field = preload("field_actions.gd")
	var popup := ConfirmationDialog.new()
	popup.title = "Ultra Sun   /   Ride Pager"
	popup.dialog_hide_on_ok = false
	var body := VBoxContainer.new()
	popup.add_child(body)
	_label(body,"Assign mounts in Game artwork. Select Paired only for a model that includes its rider.")
	_label(body,"For synchronized flight, use Glide on Charizard and Charizard Glide on the land rider or player.")
	var grid := GridContainer.new()
	grid.columns = 7
	body.add_child(grid)
	for title in ["Ride","Unlock","Seat","Size","Forward","Lift","Paired"]: _label(grid,title,true)
	var choices := {"deny":"Locked","allow":"Available from start"}
	var items := Context.read_table("items")
	for key in items: choices[key] = "Item   /   "+items[key].name
	var trainers := Context.read_table("trainers")
	for key in trainers: choices["won/"+key] = "Defeat   /   "+trainers[key].get("name",key)
	var rows := {}
	for id in Field.RIDES:
		var row: Dictionary = cfg.standalone.get("field",{}).get("rides",{}).get(id,{})
		_label(grid,Field.RIDES[id])
		var gate := OptionButton.new()
		gate.custom_minimum_size.x = 215
		gate.fit_to_longest_item = false
		for key in choices:
			gate.add_item(choices[key])
			gate.set_item_metadata(gate.item_count-1,key)
			if key==row.get("unlock","deny"): gate.select(gate.item_count-1)
		grid.add_child(gate)
		var controls := [gate]
		for prop in ["seat","size","forward","lift"]:
			var value := SpinBox.new()
			value.step = 0.001
			value.min_value = 0 if prop=="seat" else 0.1 if prop=="size" else -4
			value.max_value = 6 if prop=="size" else 4
			value.value = row.get(prop,0.55 if prop=="seat" else 1.5 if prop=="size" else 0.0)
			grid.add_child(value)
			controls.append(value)
		var paired := CheckBox.new()
		paired.button_pressed = row.get("paired",false)
		grid.add_child(paired)
		controls.append(paired)
		rows[id] = controls
	var issue := _label(body,"")
	popup.confirmed.connect(func():
		var copy: Dictionary = cfg.standalone.duplicate(true)
		if not copy.has("field"): copy.field = {}
		copy.field.rides = {}
		for id in rows:
			var inputs: Array = rows[id]
			copy.field.rides[id] = {"unlock":inputs[0].get_selected_metadata(),"seat":inputs[1].value,"size":inputs[2].value,"forward":inputs[3].value,"lift":inputs[4].value,"paired":inputs[5].button_pressed}
		issue.text = preload("field_actions.gd").new().setup(copy,Context.read_table("species"),items,Context.read_table("maps"))
		if issue.text.is_empty():
			cfg.standalone.field = copy.field
			status.text = "Ride Pager updated. Save settings to keep these changes."
			popup.hide()
	)
	add_child(popup)
	popup.visibility_changed.connect(func():
		if not popup.visible: popup.queue_free()
	)
	popup.popup_centered()
	return popup

func _field_script() -> void:
	var popup := ConfirmationDialog.new()
	popup.title = "Standalone field actions"
	var body := VBoxContainer.new()
	popup.add_child(body)
	var hint := Label.new()
	if Project.Battle.is_sun(cfg.standalone):
		hint.text = "Use local tile coordinates for charge_rock, shove_boulder, rough, jet_rock,\nfishing_spot or hidden_item. Hidden items also need a pickup at that tile."
	else:
		hint.text = "An empty section keeps the defaults. Rules accept an item ID, won/trainer_id, allow or deny.\nMaps use local tiles from the top left. See Field actions in the standalone guide."
	body.add_child(hint)
	var edit := CodeEdit.new()
	edit.custom_minimum_size = Vector2(560,310)
	edit.text = JSON.stringify(cfg.standalone.get("field",{"rules":{},"maps":{},"mounts":{}}),"  ")
	body.add_child(edit)
	var issue := Label.new()
	issue.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	body.add_child(issue)
	popup.dialog_hide_on_ok = false
	popup.confirmed.connect(func():
		var copy: Dictionary = cfg.standalone.duplicate()
		copy.field = JSON.parse_string(edit.text)
		issue.text = preload("field_actions.gd").new().setup(copy,Context.read_table("species"),Context.read_table("items"),Context.read_table("maps"))
		if issue.text.is_empty():
			cfg.standalone.field = copy.field
			status.text = "Field actions updated. Save settings to keep changes."
			popup.hide()
	)
	add_child(popup)
	popup.visibility_changed.connect(func():
		if not popup.visible: popup.queue_free()
	)
	popup.popup_centered()

func _save() -> bool:
	if not store.save_independent(cfg,original):
		status.text = store.error
		return false
	original = Context.read_table("adventure")
	cfg = _sync_numbers(cfg,original)
	status.text = "Game settings saved."
	return true

func _sync_numbers(settings: Dictionary, saved: Dictionary) -> Dictionary:
	# JSON numbers reload as floats. Keep form callbacks bound to the live dictionaries.
	settings.funds = saved.funds
	for key in settings.inventory:
		settings.inventory[key] = saved.inventory[key]
	for key in settings.standalone.assets:
		if settings.standalone.assets[key].has("footprint"):
			settings.standalone.assets[key].footprint = saved.standalone.assets[key].footprint.duplicate()
		if settings.standalone.assets[key].has("brush"):
			settings.standalone.assets[key].brush = saved.standalone.assets[key].brush
	return settings

func _choose(kind: String) -> void:
	action = kind
	if kind != "blender":
		importing_terrain = kind == "terrain"
		importing_objects = kind == "objects"
	dialog.clear_filters()
	dialog.current_file = ""
	dialog.file_mode = FileDialog.FILE_MODE_OPEN_FILE
	match kind:
		"gear":
			dialog.title = "Choose ride-kit.json beside the nine extracted GLB files"
			dialog.add_filter("*.json","Ride gear")
		"ultra":
			dialog.title = "Choose Ultra Sun for all 11 field and battle brushes"
			dialog.add_filter("*.3ds,*.cci","Ultra Sun")
		"objects":
			dialog.title = "Import scenery"
			dialog.add_filter("*.glb,*.mtetiles,*.blend,*.obj","Object models and libraries")
		"terrain":
			dialog.title = "Add a terrain library"
			dialog.add_filter("*.mtetiles,*.blend,*.obj","Terrain libraries")
		"asset":
			dialog.title = "Choose artwork for "+slot.text
			dialog.add_filter("*.png,*.jpg,*.jpeg,*.webp","Images")
			if not Project.image_only(_key()):
				dialog.add_filter("*.glb,*.mtetiles,*.blend,*.obj","Models and tile libraries")
		"blender":
			dialog.title = "Select your trusted Blender executable to convert this scene"
			if OS.has_feature("windows"):
				dialog.add_filter("blender.exe","Blender executable")
	dialog.popup_centered_ratio(0.8)

func _import_gear(path: String) -> String:
	const Field = preload("field_actions.gd")
	if not Project.Battle.is_sun(cfg.standalone): return "Ride gear requires an Ultra Sun project."
	var file := FileAccess.open(path,FileAccess.READ)
	if not file or file.get_length()>16384: return "Select a readable ride-kit.json."
	var manifest = JSON.parse_string(file.get_as_text())
	if not manifest is Dictionary or manifest.get("format")!="mte-ride-gear-1" or not manifest.get("rides") is Dictionary or manifest.rides.size()!=Field.RIDES.size():
		return "Choose an MTE ride kit with seven mount settings."
	var copy: Dictionary = cfg.standalone.duplicate(true)
	if not copy.has("field"): copy.field = {}
	var rides: Dictionary = copy.field.get("rides",{})
	var slots := {"land":"gear:land","water":"gear:water"}
	for id in Field.RIDES:
		var row = manifest.rides.get(id)
		if not row is Dictionary or row.size()!=4 or not row.has_all(["seat","size","forward","lift"]):
			return "Check the mount settings for "+id+"."
		row.unlock = rides.get(id,{}).get("unlock","deny")
		rides[id] = row
		slots[id] = "ride:"+id
	copy.field.rides = rides
	var issue := Field.new().setup(copy,Context.read_table("species"),Context.read_table("items"),Context.read_table("maps"))
	if issue: return issue
	var folder := DirAccess.open(path.get_base_dir())
	for key in slots:
		var name: String = key+".glb"
		if not folder or folder.is_link(name) or not folder.file_exists(name):
			return "Extract the complete kit. Missing or linked file  /  "+name
	var bindings := {}
	for key in slots:
		var result := Project.add_asset(path.get_base_dir().path_join(key+".glb"))
		if not result.has("path"): return result.error
		var binding := {"file":result.path,"watercolor":false}
		if art.resolve(binding,slots[key]).is_empty(): return key+".glb  /  "+art.error
		bindings[slots[key]] = binding
	# Keep the form and all existing assignments intact until every file has loaded.
	cfg.standalone.field = copy.field
	cfg.standalone.assets.merge(bindings,true)
	return ""

func _selected(path: String) -> void:
	if action=="gear":
		status.text = _import_gear(path)
		if status.text.is_empty():
			_preview()
			status.text = "Seven equipped mounts and both Ride Wear outfits assigned. Check Ride Pager unlocks and save settings."
		return
	if action=="ultra":
		var issue := preload("ultra_terrain.gd").assign(cfg.standalone,path)
		if issue:
			status.text=issue
			return
		for code in Project.TERRAIN: _register(cfg.standalone.assets["tile:"+code].file)
		focus_tool("tiles")
		status.text="Ultra Sun terrain assigned to all 11 field and battle slots. Save settings to keep these changes."
		return
	if action == "blender":
		if path.get_file().to_lower() not in ["blender","blender.exe"] or pending_slot != _key():
			status.text = "Select the Blender executable for the same slot."
			return
		blender = path
		path = pending
	var scene := path.get_extension().to_lower() in ["obj","blend"]
	if scene and (not blender.is_absolute_path() or not FileAccess.file_exists(blender)):
		pending = path
		pending_slot = _key()
		_choose.call_deferred("blender")
		return
	var result := art.convert(path,blender) if scene else Project.add_asset(path)
	if not result.has("path"):
		status.text = result.get("error",art.error)
		return
	if result.path.ends_with(".mtetiles"):
		_register(result.path)
		_brushes()
		if importing_objects:
			var library := art.kit(result.path)
			status.text = art.error if library.is_empty() else Project.Scenery.add(cfg.standalone.assets,result.path,library.all)
		elif importing_terrain:
			_toggle_palette(true)
			_brush_preview()
		elif not apply.disabled:
			_brush_preview()
			status.text = "Choose an object, then assign it to "+slot.text+"."
	elif importing_objects:
		var entry := art.resolve({"file":result.path})
		if not result.path.ends_with(".glb") or not entry.has("faces"):
			status.text = art.error if art.error else "Choose a static GLB or tile library."
			return
		status.text = Project.Scenery.add(cfg.standalone.assets,result.path,[{"name":path.get_file().get_basename().left(120)}])
	else:
		_bind({"file":result.path})
