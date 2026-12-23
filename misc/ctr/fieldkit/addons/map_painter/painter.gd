@tool
extends Control
const Zones = preload("res://mte/zone_data.gd")
const ZonePreview = preload("res://mte/zone_preview.gd")
var preview
const Context = preload("res://mte/context.gd")
## Visual map editor shared by the editor workspace and standalone scene.
const Art = preload("res://mte/independent_art.gd")
const Scenery = preload("scenery.gd")
const ObjectPalette = preload("object_palette.gd")
const Board = preload("board.gd")
const Brush = preload("brush.gd")
const Document = preload("document.gd")
const Placement = preload("placements.gd")
const Tiles = preload("tiles.gd")
const PearlTheme = preload("res://mte/shell/console_theme.gd")
const INK := Color("10544e")
const PANEL := Color("f7fbff")
const SLOT := Color("edf6fc")
const TEXT := Color("213f5d")
const SUB := Color("435f78")
const MINT := Color("00766a")
const AMBER := Color("965521")
const TERRAIN := {"g":"Lawn", "p":"Path", "s":"Sand", "c":"Stone", "w":"Water", "b":"Bridge",
	"t":"Tree", "r":"Rock", "f":"Fence", "x":"Flowers", "h":"Tall grass", "#":"Block",
	"|":"Rail N/S", "-":"Rail E/W", "^":"Slope N", "v":"Slope S", "<":"Slope W", ">":"Slope E"}
const EVENTS := {"select":"Edit / move", "spawn":"Spawn", "talk":"Sign / NPC", "trainer":"Trainer",
	"warp":"Warp", "pickup":"Item", "shop":"Shop", "heal":"Heal", "storage":"Storage"}
const TOOLS := {"brush":"Brush", "rect":"Rectangle", "fill":"Fill", "erase":"Eraser"}
const HINT := {"t":"Solid tree", "w":"Water blocks walking. Paint bridge tiles across it.",
	"h":"Tall grass uses this map's wild encounters.", "r":"Solid rock", "f":"Solid fence",
	"#":"An invisible wall in the game.", "select":"Click an event to edit or delete. Drag it to move.",
	"spawn":"Click a walkable tile to move the spawn.", "warp":"Choose a destination and optionally add a return warp."}

signal saved
var board := Board.new()
var doc := Document.new(Context.table_path("maps"))
var forms := Placement.new()
var picker := OptionButton.new()
var status := Label.new()
var coords := Label.new()
var title := Label.new()
var zoom_label := Label.new()
var save_button: Button
var undo_button: Button
var redo_button: Button
var check_button: Button
var terrain_tab: Button
var event_tab: Button
var object_tab: Button
var choose_button: Button
var object_mode := false
var object_models := {}
var displayed_palette := {}
var tile_grid := GridContainer.new()
var tool_buttons := {}
var size_picker := OptionButton.new()
var events_button: Button
var tiles := {}
var custom_brushes := {}
var imported := {}
var filter := LineEdit.new()
var auto_borders := CheckBox.new()
var info := Label.new()
var draft := Timer.new()
var creation: ConfirmationDialog
var ask := ConfirmationDialog.new()
var name_entry := LineEdit.new()
var w_entry := SpinBox.new()
var h_entry := SpinBox.new()
var layout_picker := OptionButton.new()
var spec_error := Label.new()
var file_hash := ""
var event_mode := false
var dirty_mark := Label.new()
var world_button: Button
const Evo = preload("res://mte/pokemon_rules.gd")
var climate: OptionButton
var landmark: OptionButton


func _load_art() -> void:
	Tiles.overrides.clear()
	if Context.root.is_empty():
		return
	var assets: Dictionary = Context.read_table("adventure").get("standalone",{}).get("assets",{})
	object_models = Scenery.catalog(assets)
	var art := Art.new()
	var libraries := {}
	for key in assets:
		var extra := Brush.Terrain.from_slot(key)
		if key != "hero" and not key.begins_with("tile:") and extra == "":
			continue
		var entry := art.resolve(assets[key],key)
		if not entry.is_empty():
			var code: String = "spawn" if key == "hero" else key.right(1)
			if extra != "":
				code = extra
				imported[code] = entry.name
				if Brush.Terrain.base(code) == "p":
					var file: String = assets[key].file
					if not libraries.has(file): libraries[file] = {}
					var name: String = entry.name.strip_edges().to_lower()
					libraries[file][name] = "" if libraries[file].has(name) else code
			if key != "hero" and entry.has("role"):
				custom_brushes[code] = entry.name
			Tiles.overrides[code] = ImageTexture.create_from_image(Art.thumbnail(entry,extra != "" or code in Tiles.GROUND))
	for file in libraries:
		board.borders.register(libraries[file])
		var path: Dictionary = assets.get("tile:p",{})
		if path.get("file") == file:
			var label: String = custom_brushes.get("p","").strip_edges().to_lower()
			var alias: String = libraries[file].get(label,"")
			if board.borders.families.has(alias):
				board.borders.families["p"] = board.borders.families[alias]

func _ready() -> void:
	_load_art()
	if Engine.is_editor_hint():
		theme = PearlTheme.theme_for_studio()
	custom_minimum_size = Vector2(450, 260)
	size_flags_vertical = SIZE_EXPAND_FILL
	size_flags_horizontal = SIZE_EXPAND_FILL
	add_child(forms)
	add_child(draft)
	draft.one_shot = true
	draft.wait_time = 0.65
	draft.timeout.connect(_draft)
	add_child(ask)
	board.doc = doc
	var shell := VBoxContainer.new()
	add_child(shell)
	shell.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	shell.add_theme_constant_override("separation", 4)
	_header(shell)
	var split := HBoxContainer.new()
	split.add_theme_constant_override("separation", 0)
	split.size_flags_vertical = SIZE_EXPAND_FILL
	shell.add_child(split)
	_sidebar(split)
	var body := VBoxContainer.new()
	body.size_flags_horizontal = SIZE_EXPAND_FILL
	split.add_child(body)
	body.add_theme_constant_override("separation", 0)
	_tools(body)
	body.add_child(board)
	_footer(shell)
	_new_dialog()
	board.changed.connect(_edited)
	board.hovered.connect(_hover)
	board.zoomed.connect(func(v): zoom_label.text = "%d px" % int(v))
	board.issue.connect(func(t): notify(t, true))
	board.place.connect(func(at, kind, index): forms.place(doc.maps, board.id, at, kind, index))
	board.sampled.connect(func(code): _set_tab(false,Scenery.valid_key(code)); _pick(code))
	forms.applied.connect(_apply)
	_reload()
	_set_tab(false)
	if doc.has_draft():
		var err := doc.restore_draft()
		if err.is_empty():
			_show_map(doc.maps.keys().back())
			notify("Recovered unsaved changes. Save to keep them or reload to discard.")
		else:
			notify(err, true)


func _exit_tree() -> void:
	if is_instance_valid(board):
		board.end_stroke()
	doc.save_draft()


func _draft() -> void:
	if board.anchor == Board.NONE:
		doc.save_draft()
	else:
		draft.start()


func _style(c: Color, radius := 6, pad := 9) -> StyleBoxFlat:
	var style := PearlTheme.panel(pad,5)
	style.bg_color = c
	style.set_corner_radius_all(maxi(radius,8))
	style.content_margin_left = pad
	style.content_margin_right = pad
	style.content_margin_top = 5
	style.content_margin_bottom = 5
	return style


func _label(parent: Node, text: String, size_px := 14, tint := TEXT) -> Label:
	var item := Label.new()
	_config_label(item, text, size_px, tint)
	parent.add_child(item)
	return item


func _config_label(item: Label, text: String, size_px: int, tint: Color) -> void:
	item.text = text
	item.add_theme_font_size_override("font_size", size_px)
	item.add_theme_color_override("font_color", tint)
	item.vertical_alignment = VERTICAL_ALIGNMENT_CENTER


func _row(parent: Node, color: Color, pad := 12) -> HBoxContainer:
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", _style(color, 0, pad))
	parent.add_child(panel)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	panel.add_child(row)
	return row


func _gap(parent: Node) -> void:
	var gap := Control.new()
	gap.size_flags_horizontal = SIZE_EXPAND_FILL
	parent.add_child(gap)


func _button(parent: Node, label: String, callback: Callable, hint := "", accent := false) -> Button:
	var button := Button.new()
	parent.add_child(button)
	button.text = label
	button.tooltip_text = hint
	button.focus_mode = FOCUS_NONE
	button.custom_minimum_size.y = 32
	button.mouse_default_cursor_shape = CURSOR_POINTING_HAND
	button.add_theme_font_size_override("font_size", 14)
	if accent:
		button.add_theme_stylebox_override("normal",PearlTheme.cap(PearlTheme.MINT_CAP))
		button.add_theme_color_override("font_color",PearlTheme.GREEN)
	button.pressed.connect(callback)
	return button


func _toggle(parent: Node, label: String, active: bool, callback: Callable, hint := "") -> Button:
	var b := _button(parent, label, callback, hint)
	b.toggle_mode = true
	b.set_pressed_no_signal(active)
	return b


func _option(parent: Node, box: OptionButton, min_width: int) -> void:
	parent.add_child(box)
	box.custom_minimum_size = Vector2(min_width, 32)
	box.fit_to_longest_item = false
	box.focus_mode = FOCUS_NONE
	box.add_theme_font_size_override("font_size", 14)
	box.add_theme_color_override("font_color", TEXT)


func _header(shell: Node) -> void:
	var bar := _row(shell, Color("ffffff"))
	_label(bar, "Map Painter   ", 18, MINT)
	_option(bar, picker, 162)
	picker.item_selected.connect(func(i): _show_map(picker.get_item_metadata(i)))
	_button(bar, "+ New", _new_map, "Create a blank map, crossroads or riverside")
	_button(bar, "Reload", _reload_request, "Reload maps from disk")
	if not Context.root.is_empty() and Context.read_table("adventure").has("standalone"):
		climate = OptionButton.new()
		landmark = OptionButton.new()
		for pair in [[climate,"weather",Evo.WEATHER],[landmark,"landmark",Evo.LANDMARKS]]:
			var field: String = pair[1]
			var box: OptionButton = pair[0]
			_option(bar,box,112 if field=="weather" else 146)
			box.tooltip_text = "Evolution "+field+" for this map"
			for entry in pair[2]:
				box.add_item(entry)
			box.item_selected.connect(func(i): _climate(field,i))
	_gap(bar)
	dirty_mark.clip_text = true
	dirty_mark.size_flags_horizontal = SIZE_EXPAND_FILL
	dirty_mark.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_config_label(dirty_mark, "", 13, AMBER)
	bar.add_child(dirty_mark)
	undo_button = _button(bar, "Undo", _history.bind(false), "Undo a stroke  (Ctrl+Z)")
	redo_button = _button(bar, "Redo", _history.bind(true), "Redo  (Ctrl+Shift+Z)")
	save_button = _button(bar, "Save maps", _save, "Save all maps and keep one backup  (Ctrl+S)")
	check_button = _button(bar, "Check map", _check_map, "Check terrain, spawn points and event links without saving", true)


func _terrain_hint(key: String, fallback: String) -> String:
	if Brush.DOWNHILL.has(key):
		return "Arrow points uphill. Use a Mach Bike to climb. Keep the bottom clear."
	if Brush.TRAVEL.has(key):
		return "Ride along the beam on an Acro Bike. Hold B and a side direction to hop."
	return HINT.get(key, fallback)


func _sidebar(parent: Node) -> void:
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", _style(PANEL, 0, 10))
	panel.custom_minimum_size.x = 228
	parent.add_child(panel)
	var stack := VBoxContainer.new()
	stack.add_theme_constant_override("separation", 8)
	panel.add_child(stack)
	var bar := HBoxContainer.new()
	stack.add_child(bar)
	var standalone := not Context.root.is_empty() and Context.read_table("adventure").has("standalone")
	terrain_tab = _toggle(bar, "Terrain", true, _set_tab.bind(false))
	if standalone:
		_button(stack,"Rooms & caves…",_rooms,"Draw a floor plan, furnish a room or carve a tunnel.")
		object_tab = _toggle(bar, "Objects", false, _set_tab.bind(false,true))
		object_tab.size_flags_horizontal = SIZE_EXPAND_FILL
		choose_button = _button(stack,"Choose objects…",_choose_objects,"Choose up to 256 objects and set footprints for this map.")
	event_tab = _toggle(bar, "Events", false, _set_tab.bind(true))
	terrain_tab.size_flags_horizontal = SIZE_EXPAND_FILL
	event_tab.size_flags_horizontal = SIZE_EXPAND_FILL
	filter.placeholder_text = "Find terrain"
	filter.clear_button_enabled = true
	filter.text_changed.connect(func(_text): _filter_tiles())
	stack.add_child(filter)
	auto_borders.text = "Auto borders"
	auto_borders.tooltip_text = "Connect roads from the same library in eight directions. Turn off to place exact variants."
	auto_borders.button_pressed = true
	auto_borders.toggled.connect(func(on):
		board.end_stroke()
		board.automatic = on
		_pick(board.code))
	stack.add_child(auto_borders)
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	stack.add_child(scroll)
	tile_grid.columns = 2
	tile_grid.size_flags_horizontal = SIZE_EXPAND_FILL
	tile_grid.add_theme_constant_override("v_separation", 5)
	tile_grid.add_theme_constant_override("h_separation", 5)
	scroll.add_child(tile_grid)
	for key in imported.merged(TERRAIN).merged(EVENTS):
		if Brush.TRAVEL.has(key) and not standalone:
			continue
		var label: String = TERRAIN.get(key, EVENTS.get(key, ""))
		var hint := _terrain_hint(key, label)
		if custom_brushes.has(key):
			label = custom_brushes[key]
			if imported.has(key):
				hint = TERRAIN[Brush.Terrain.base(key)]
				if board.borders.families.has(key): hint += "  /  Auto borders"
			hint = label + "  /  " + hint
			if label.length() > 10:
				label = label.left(9) + "…"
		var b := _toggle(tile_grid, "", false, _pick.bind(key), hint)
		b.size_flags_horizontal = SIZE_EXPAND_FILL
		b.custom_minimum_size = Vector2(85, 58)
		b.texture_filter = TEXTURE_FILTER_NEAREST
		b.draw.connect(_draw_swatch.bind(b, key, label))
		tiles[key] = b
	_config_label(info, "", 13, SUB)
	info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	info.custom_minimum_size = Vector2(185, 47)
	stack.add_child(info)
	world_button = _button(stack, "Wild encounters…", _encounters, "Set species, weights and level ranges")


func _draw_swatch(b: Button, key: String, label: String) -> void:
	var center := roundf(b.size.x * 0.5)
	var r := Rect2(center - 16, 5, 32, 32)
	if key == "select":
		var pts := PackedVector2Array([Vector2(2, 1), Vector2(8, 27), Vector2(14, 21), Vector2(22, 30), Vector2(26, 26), Vector2(18, 17), Vector2(28, 13)])
		for i in pts.size(): pts[i] += r.position
		b.draw_colored_polygon(pts, INK if b.button_pressed else TEXT)
	else:
		Tiles.paint(b, key, r)
	b.draw_string(PearlTheme.BOLD, Vector2(0, 52), label, HORIZONTAL_ALIGNMENT_CENTER, b.size.x, 14, INK if b.button_pressed else TEXT)


func _tools(parent: Node) -> void:
	var tools := _row(parent, Color("deedf7"), 8)
	for key in TOOLS:
		tool_buttons[key] = _toggle(tools, TOOLS[key], key == "brush", _tool.bind(key),
			{"brush":"Paint a stroke  (B)", "rect":"Drag a filled rectangle  (R)", "fill":"Fill adjacent cells on one layer  (F)", "erase":"Restore this layer  (E)"}[key])
	_option(tools, size_picker, 78)
	for width in [1, 2, 3, 5]:
		size_picker.add_item("%d × %d" % [width, width], width)
	size_picker.item_selected.connect(func(i): board.width = size_picker.get_item_id(i); board.queue_redraw())
	_gap(tools)
	_toggle(tools, "Grid", true, func(): board.grid = not board.grid; board.queue_redraw())
	_toggle(tools, "Walls", false, func(): board.blocks = not board.blocks; board.queue_redraw(), "Tint all blocked areas")
	events_button = _toggle(tools, "Pins", true, func(): board.events = not board.events; board.queue_redraw(), "Show events, exits and spawn")
	var nav := _row(parent, PANEL, 10)
	_config_label(title, "", 14, SUB)
	title.clip_text = true
	title.size_flags_horizontal = SIZE_EXPAND_FILL
	nav.add_child(title)
	_button(nav, " − ", board.zoom.bind(0.8))
	_config_label(zoom_label, "32 px", 13, SUB)
	zoom_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	zoom_label.custom_minimum_size.x = 50
	nav.add_child(zoom_label)
	_button(nav, " + ", board.zoom.bind(1.25))
	if climate: _button(nav, "3D view   F3", _preview, "Inspect the current map including unsaved paint")
	_button(nav, "Fit", board.fit, "Fit the entire map  (Home)")


func _footer(shell: Node) -> void:
	var row := _row(shell, Color("ffffff"))
	_config_label(status, "", 14, SUB)
	status.size_flags_horizontal = SIZE_EXPAND_FILL
	status.clip_text = true
	row.add_child(status)
	_config_label(coords, "", 14, MINT)
	row.add_child(coords)


func notify(text: String, warning := false) -> void:
	status.text = text
	status.tooltip_text = text
	status.add_theme_color_override("font_color", AMBER if warning else SUB)


func _hover(point: Vector2i) -> void:
	coords.text = "X  %d     Z  %d" % [point.x, point.y] if board.area.has_point(point) else ""


func _choose_objects() -> void:
	board.end_stroke()
	if board.map.is_empty(): return
	if object_models.is_empty():
		notify("Import object models in Game artwork and save settings first.",true)
		return
	var dialog := ObjectPalette.new()
	add_child(dialog)
	dialog.applied.connect(_apply_palette)
	dialog.open_map(object_models,board.map)


func _apply_palette(palette: Dictionary) -> void:
	doc.begin(board.id,[board.id])
	if palette.is_empty(): board.map.erase("scenery_palette")
	else: board.map.scenery_palette = palette
	if doc.finish():
		_bind_objects()
		_edited()


func _bind_objects() -> void:
	if not object_tab: return
	var palette: Dictionary = board.map.get("scenery_palette",{})
	if palette == displayed_palette: return
	for key in displayed_palette:
		Tiles.overrides.erase(key)
		if tiles.has(key):
			tiles[key].hide()
			tiles[key].queue_free()
			tiles.erase(key)
	displayed_palette = palette.duplicate(true)
	var art := Art.new()
	for key in palette:
		if not object_models.has(key): continue
		var model: Dictionary = object_models[key]
		var dim: Array = palette[key]
		var entry := art.resolve(model,key)
		if not entry.is_empty():
			Tiles.overrides[key] = ImageTexture.create_from_image(Art.thumbnail(entry,false))
		art.cache.clear()
		if art.kits.size()>2: art.kits.clear()
		var label: String = model.label
		var hint := "%s  /  #%04d  /  %d × %d  /  %s" % [label,key.right(4).to_int(),dim[0],dim[1],"Custom collision" if dim.size()==4 else ("Solid" if dim[2] else "Walkable")]
		var b := _toggle(tile_grid,"",false,_pick.bind(key),hint)
		b.size_flags_horizontal = SIZE_EXPAND_FILL
		b.custom_minimum_size = Vector2(85,58)
		b.draw.connect(_draw_swatch.bind(b,key,label if label.length()<=10 else label.left(9)+"…"))
		tiles[key] = b
	_filter_tiles()
	if object_mode: _pick(_first_object())


func _first_object() -> String:
	if displayed_palette.has(board.code): return board.code
	return "prop:none" if displayed_palette.is_empty() else displayed_palette.keys()[0]


func _set_tab(on: bool, objects := false) -> void:
	board.end_stroke()
	event_mode = on
	object_mode = objects
	if object_tab:
		object_tab.set_pressed_no_signal(objects)
		choose_button.visible = objects
	terrain_tab.set_pressed_no_signal(not on and not objects)
	event_tab.set_pressed_no_signal(on)
	filter.placeholder_text = "Find objects" if objects else "Find terrain"
	filter.visible = objects or (not on and not imported.is_empty())
	auto_borders.visible = not objects and not on and not board.borders.families.is_empty()
	filter.clear()
	_filter_tiles()
	for key in tool_buttons:
		tool_buttons[key].disabled = on or (objects and key in ["fill","rect"])
	if objects:
		board.tool = "brush"
		_pick(_first_object())
		return
	if on:
		board.events = true
		events_button.set_pressed_no_signal(true)
	var default_ground := "p"
	if board.automatic and not board.borders.families.is_empty() and not board.borders.families.has("p"):
		default_ground = board.borders.families.values()[0].id
	_pick("select" if on else default_ground)


func _filter_tiles() -> void:
	var q := filter.text.strip_edges().to_lower()
	for key in tiles:
		tiles[key].visible = (key in EVENTS) == event_mode and key.begins_with("prop:") == object_mode and (event_mode or q.is_empty() or q in tiles[key].tooltip_text.to_lower())


func _pick(key: String) -> void:
	board.end_stroke()
	board.code = key
	for k in tiles:
		tiles[k].set_pressed_no_signal(k == key)
		tiles[k].queue_redraw()
	if (key.length() == 1 or object_mode) and board.tool == "erase":
		board.tool = "brush"
	_tool(board.tool)
	info.text = _terrain_hint(key, "Click a tile to place an event." if event_mode else "Right-click to erase this layer. Alt-click to sample.")
	if object_mode:
		info.text = tiles[key].tooltip_text if tiles.has(key) else "Import models in Game artwork, then choose objects for this map."
	elif board.automatic and board.borders.families.has(key):
		info.text = "Auto borders  /  Paint roads. Disable to place exact tiles."
	elif custom_brushes.has(key):
		info.text = custom_brushes[key] + "  /  " + info.text
	board.queue_redraw()


func _tool(key: String) -> void:
	if object_mode and key in ["fill","rect"]: return
	board.end_stroke()
	board.tool = key
	for k in tool_buttons:
		tool_buttons[k].set_pressed_no_signal(not event_mode and k == key)
	size_picker.disabled = event_mode or object_mode or key in ["fill", "rect"]
	if not board.map.is_empty():
		var size := board.area.size
		var label: String = EVENTS.get(board.code, imported.get(board.code, TERRAIN.get(board.code, "")))
		if object_mode:
			label = "Objects   /   %d placed" % board.map.get("scenery",[]).size()
		elif not event_mode:
			label = Brush.layer(board.code).capitalize() + "   /   " + label.left(30)
		title.text = "%d × %d    ·    %s" % [size.x, size.y, label]


func _climate(field: String, value: int) -> void:
	board.end_stroke()
	if doc.maps.has(board.id):
		doc.begin(board.id, [board.id])
		doc.maps[board.id][field] = value
		if doc.finish(): _edited()


func _show_map(key: String) -> void:
	if not doc.maps.has(key):
		return
	board.display(key, key != board.id)
	_bind_objects()
	if climate:
		climate.select(int(doc.maps[key].get("weather",0)))
		landmark.select(int(doc.maps[key].get("landmark",0)))
	picker.clear()
	var numbered := climate != null and doc.maps.size()>Zones.PAGE_SIZE
	for id in doc.maps:
		var prefix := "#%d  " % (picker.item_count+1) if numbered else ""
		picker.add_item(prefix+doc.maps[id].name)
		var i := picker.item_count - 1
		picker.set_item_metadata(i, id)
		picker.set_item_tooltip(i, id)
		if id == key: picker.select(i)
	_tool(board.tool)
	_refresh()
	notify("Drag to paint   ·   Right-click erases   ·   Scroll to zoom   ·   Space + drag to pan")


func _refresh() -> void:
	if choose_button:
		choose_button.disabled = board.map.is_empty()
		choose_button.text = "Choose objects…  %d/256" % displayed_palette.size()
	if object_mode and board.anchor == board.NONE: _tool(board.tool)
	save_button.disabled = not doc.dirty()
	undo_button.disabled = not doc.can_undo()
	redo_button.disabled = not doc.can_redo()
	check_button.disabled = doc.maps.is_empty()
	world_button.disabled = doc.maps.is_empty()
	dirty_mark.text = "Unsaved    " if doc.dirty() else ""
	board.queue_redraw()


func _edited() -> void:
	_refresh()
	draft.start()
	notify("Edited %s. Use Check map before saving." % board.map.name)


func _apply(id: String, changes: Dictionary) -> void:
	doc.begin(id, changes.keys())
	for key in changes:
		doc.maps[key] = changes[key]
	if doc.finish(): _edited()


func _history(forward: bool) -> void:
	board.end_stroke()
	var id := doc.redo() if forward else doc.undo()
	if id != "":
		_show_map(id)
		draft.start()
		notify("Redid last change." if forward else "Undid last change.")


func _encounters() -> void:
	board.end_stroke()
	forms.encounters(doc.maps, board.id)


func _reload_request() -> void:
	board.end_stroke()
	if doc.dirty() or doc.has_draft():
		ask.title = "Reload maps?"
		ask.dialog_text = "Discard unsaved changes and load maps from disk?"
		ask.ok_button_text = "Discard and reload"
		if not ask.confirmed.is_connected(_discard):
			ask.confirmed.connect(_discard)
		ask.popup_centered()
	else:
		_reload()


func _discard() -> void:
	if _reload(): doc.clear_draft()


func _reload() -> bool:
	var err := doc.load_maps()
	if not err.is_empty():
		_refresh()
		notify(err, true)
		return false
	file_hash = FileAccess.get_sha256(Context.table_path("maps"))
	_show_map(board.id if doc.maps.has(board.id) else doc.maps.keys()[0])
	return true


func refresh_disk() -> void:
	# The plugin can open before the initial import of the map images completes.
	if board.backdrop == null and not board.map.is_empty():
		board.display(board.id, false)
	if FileAccess.get_sha256(Context.table_path("maps")) == file_hash:
		return
	if doc.dirty():
		notify("Maps changed on disk. Reload before saving, or copy the recovery draft first.", true)
	else:
		_reload()


func _save() -> void:
	board.end_stroke()
	var err := doc.save()
	if not err.is_empty():
		notify(err, true)
		return
	file_hash = FileAccess.get_sha256(Context.table_path("maps"))
	_refresh()
	notify("Maps saved. The previous version is backed up in your user data folder.")
	saved.emit()


func _new_dialog() -> void:
	creation = ConfirmationDialog.new()
	creation.title = "Create a map"
	creation.ok_button_text = "Create map"
	creation.dialog_hide_on_ok = false
	add_child(creation)
	var list := VBoxContainer.new()
	list.add_theme_constant_override("separation", 9)
	creation.add_child(list)
	_label(list, "Map name")
	name_entry.placeholder_text = "Brookside"
	name_entry.max_length = 40
	list.add_child(name_entry)
	_label(list, "Starting terrain")
	layout_picker.add_item("Blank meadow")
	layout_picker.add_item("Crossroads")
	layout_picker.add_item("River and bridge")
	if climate:
		layout_picker.add_item("Indoor")
		layout_picker.add_item("Cave / Dungeon")
	list.add_child(layout_picker)
	var line := HBoxContainer.new()
	line.add_theme_constant_override("separation", 10)
	list.add_child(line)
	for picker_box in [w_entry, h_entry]:
		_label(line, "Width" if picker_box == w_entry else "Height")
		picker_box.min_value = 8
		picker_box.max_value = 256 if climate else 64
		picker_box.value = 26 if picker_box == w_entry else 18
		picker_box.custom_minimum_size.x = 92
		line.add_child(picker_box)
	_label(list, "Connect this map later with Events / Warp.", 14, SUB)
	_config_label(spec_error, "", 13, AMBER)
	list.add_child(spec_error)
	creation.confirmed.connect(_create)


func _new_map() -> void:
	board.end_stroke()
	if doc.maps.is_empty():
		notify("Reload your existing maps first.", true)
		return
	name_entry.text = ""
	spec_error.text = ""
	creation.popup_centered(Vector2i(380, 260))
	name_entry.grab_focus()


func _create() -> void:
	if doc.maps.size() >= Zones.MAX_MAPS and not Context.root.is_empty() and Context.read_table("adventure").has("standalone"):
		spec_error.text = "Standalone projects support up to 4,096 maps."
		return
	var title_text := name_entry.text.strip_edges()
	if title_text == "":
		spec_error.text = "Enter a name first."
		return
	for row in doc.maps.values():
		if row.name.to_lower() == title_text.to_lower():
			spec_error.text = "Choose a different name for this map."
			return
	var simple := RegEx.new()
	simple.compile("[^a-z0-9]+")
	var id := simple.sub(title_text.to_lower(), "_", true).trim_suffix("_")
	if not id.is_valid_ascii_identifier(): id = "map_" + id
	while doc.maps.has(id): id += "_2"
	var encounters: Array = board.map.get("encounters", [])
	if encounters.is_empty():
		for m in doc.maps.values():
			if not m.get("encounters", []).is_empty():
				encounters = m.encounters
				break
	doc.begin(board.id, [id])
	var environment := maxi(0,layout_picker.selected-2)
	doc.maps[id] = Brush.make_map(title_text, int(w_entry.value), int(h_entry.value), 0 if environment else layout_picker.selected, [] if environment else encounters)
	doc.maps[id].world = {"adaptive":true}
	Zones.set_environment(doc.maps[id],environment)
	doc.finish()
	creation.hide()
	_set_tab(false)
	_show_map(id)
	_edited()
	notify("New map ready. Add a warp from another map to reach it in the game.")
	if environment: _rooms()

func _rooms() -> void:
	board.end_stroke()
	if board.map.is_empty(): return
	var editor := preload("room_editor.gd").new()
	add_child(editor)
	var value: Dictionary = board.map.get("rooms",{})
	if not value: value = Zones.Rooms.make(Brush.bounds(board.map).size,1)
	editor.open(board.map,value,_apply_room)

func _apply_room(value: Dictionary, _compile: bool) -> String:
	var candidate := board.map.duplicate(true)
	candidate.rooms = value
	var assets: Dictionary = Context.read_table("adventure").standalone.assets.duplicate()
	var issue := preload("room_bake.gd").new().expand(candidate.duplicate(true),assets)
	if issue: return issue
	_apply(board.id,{board.id:candidate})
	return ""


func _check_map() -> void:
	board.end_stroke()
	var problem := doc.validate()
	notify("Map data checked. No changes saved." if problem.is_empty() else problem, not problem.is_empty())


func _preview() -> void:
	if not climate or board.map.is_empty() or is_instance_valid(preview): return
	preview = ZonePreview.new()
	add_child(preview)
	preview.open(board.map)


func _input(event: InputEvent) -> void:
	if not is_visible_in_tree() or not event is InputEventKey or not event.pressed or event.echo:
		return
	if get_viewport().gui_get_focus_owner() is LineEdit or get_viewport().gui_get_focus_owner() is TextEdit:
		return
	if event.ctrl_pressed or event.meta_pressed:
		match event.keycode:
			KEY_Z: _history(event.shift_pressed)
			KEY_Y: _history(true)
			KEY_S: _save()
			_: return
	elif event.alt_pressed or event.shift_pressed:
		return
	elif event.keycode == KEY_F3 and climate:
		_preview()
	elif event.keycode == KEY_HOME:
		board.fit()
	elif not event_mode:
		match event.keycode:
			KEY_B: _tool("brush")
			KEY_F: _tool("fill")
			KEY_R: _tool("rect")
			KEY_E: _tool("erase")
			_: return
	else:
		return
	get_viewport().set_input_as_handled()
