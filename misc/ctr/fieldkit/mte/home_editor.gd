extends ScrollContainer
## Shares the settings draft and its save/reload lifecycle. Paint layers
## are sparse so replacing a background never changes the source file.
const Home = preload("home_menu.gd")
const Art = preload("home_art.gd")
const Project = preload("independent.gd")
const Context = preload("context.gd")
const Nav = preload("navigation.gd")
const Audio = preload("audio_bank.gd")
const ICONS := ["icon","icon_small"]
var cfg: Dictionary
var status: Label
var home := Home.new()
var bank := Audio.new()
var player := AudioStreamPlayer.new()
var dialog := FileDialog.new()
var action := ""
var current := "icon"
var canvas: TextureRect
var banner: TextureRect
var actual := {}
var framing := {}
var picker := ColorPickerButton.new()
var grid := CheckBox.new()
var eraser := CheckBox.new()
var note: Label
var sound := OptionButton.new()
var cover: Button
var undo_button: Button
var redo_button: Button
var undo := []
var redo := []
var last := Vector2i(-1,-1)
var drawing := false
var loading := false
var waiting := false
var size_menu := OptionButton.new()

func _row(parent: Node) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation",8)
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	parent.add_child(row)
	return row

func _label(parent: Node, value: String, heading := false) -> Label:
	var text := Label.new()
	text.text = value
	text.add_theme_font_size_override("font_size",19 if heading else 14)
	text.add_theme_color_override("font_color",Nav.ACCENT if heading else Nav.MUTED)
	text.size_flags_vertical = SIZE_SHRINK_CENTER
	if heading: text.size_flags_horizontal = SIZE_EXPAND_FILL
	parent.add_child(text)
	return text

func _button(parent: Node, caption: String, callback: Callable) -> Button:
	var b := Button.new()
	b.text = caption
	b.custom_minimum_size.y = 32
	b.add_theme_font_size_override("font_size",15)
	b.pressed.connect(callback)
	parent.add_child(b)
	return b

func _image(parent: Node, dimensions: Vector2i) -> TextureRect:
	var img := TextureRect.new()
	img.custom_minimum_size = dimensions
	img.size_flags_vertical = SIZE_SHRINK_CENTER
	img.size_flags_horizontal = SIZE_SHRINK_CENTER
	img.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	img.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	img.stretch_mode = TextureRect.STRETCH_SCALE
	parent.add_child(img)
	return img

func _column(parent: Control) -> VBoxContainer:
	var panel := PanelContainer.new()
	panel.size_flags_horizontal = SIZE_EXPAND_FILL
	var style := Nav.ConsoleArt.panel(16,12)
	style.content_margin_top = 12
	style.content_margin_bottom = 12
	panel.add_theme_stylebox_override("panel",style)
	parent.add_child(panel)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation",8)
	panel.add_child(v)
	return v

func _ready() -> void:
	size_flags_vertical = SIZE_EXPAND_FILL
	var columns := HBoxContainer.new()
	columns.size_flags_horizontal = SIZE_EXPAND_FILL
	columns.add_theme_constant_override("separation",12)
	add_child(columns)
	var left := _column(columns)
	var bar := _row(left)
	_label(bar,"HOME icon",true)
	size_menu.add_item("48 × 48")
	size_menu.add_item("24 × 24")
	size_menu.item_selected.connect(_select_size)
	bar.add_child(size_menu)
	_button(bar,"Import…",func(): _choose(current))
	_button(bar,"Reset",func(): _replace(current,{}))
	var main := _row(left)
	main.add_theme_constant_override("separation",18)
	canvas = _image(main,Vector2i(288,288))
	canvas.mouse_filter = MOUSE_FILTER_STOP
	canvas.mouse_default_cursor_shape = CURSOR_CROSS
	canvas.gui_input.connect(_input_canvas)
	canvas.draw.connect(_draw_grid)
	var tools := VBoxContainer.new()
	tools.size_flags_vertical = SIZE_SHRINK_CENTER
	tools.add_theme_constant_override("separation",8)
	main.add_child(tools)
	var samples := _row(tools)
	for key in ICONS:
		actual[key] = _image(samples,Art.SIZES[key])
		_label(samples,str(Art.SIZES[key].x)+" px")
	var color := _row(tools)
	_label(color,"Brush")
	picker.edit_alpha = false
	picker.color = Color("ffcb69")
	picker.custom_minimum_size = Vector2(96,32)
	picker.color_changed.connect(func(_c): eraser.button_pressed = false)
	color.add_child(picker)
	var switches := _row(tools)
	eraser.text = "Erase"
	eraser.tooltip_text = "Reveal the source below your painted pixels."
	grid.text = "Grid"
	grid.toggled.connect(func(_on): canvas.queue_redraw())
	switches.add_child(eraser)
	switches.add_child(grid)
	var tools_bar := _row(tools)
	undo_button = _button(tools_bar,"Undo",_history.bind(false))
	redo_button = _button(tools_bar,"Redo",_history.bind(true))
	_button(tools_bar,"Clear",_clear_paint).tooltip_text = "Clear paint on this icon size."
	_label(tools,"Drag to paint. Right-click to sample.")
	note = _label(tools,"")
	note.custom_minimum_size.x = 232
	note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_frame_controls(left,"icon")
	var right := _column(columns)
	var head := _row(right)
	_label(head,"Banner   ·   256 × 128",true)
	_button(head,"Import…",_choose.bind("banner"))
	cover = _button(head,"Use title art",func(): _replace("banner",cfg.standalone.assets.cover.duplicate(true)))
	_button(head,"Generate",_replace.bind("banner",{})).tooltip_text = "Use the game title and the 48 px icon."
	var preview := _row(right)
	preview.custom_minimum_size.y = 256
	banner = _image(preview,Vector2i(512,256))
	_frame_controls(right,"banner")
	var sound_bar := _row(right)
	_label(sound_bar,"Sound")
	sound.size_flags_horizontal = SIZE_EXPAND_FILL
	sound.fit_to_longest_item = false
	sound.tooltip_text = "Import recordings in Assets → Music & cries. The banner plays up to 2.5 seconds."
	sound.item_selected.connect(_set_sound)
	sound_bar.add_child(sound)
	_button(sound_bar,"Play",_play)
	_button(sound_bar,"Export ZIP…",_choose.bind("zip")).tooltip_text = "Export the current draft as PNGs, WAV, SMDH and BNR."
	_label(right,"Add clips in Assets → Music & cries. The banner plays up to 2.5 seconds.")
	add_child(player)
	dialog.access = FileDialog.ACCESS_FILESYSTEM
	dialog.file_selected.connect(_selected)
	add_child(dialog)

func _frame_controls(parent: Node, group: String) -> void:
	var bar := _row(parent)
	var controls := {}
	framing[group] = controls
	var mode := OptionButton.new()
	mode.add_item("Fill frame")
	mode.add_item("Fit inside")
	mode.item_selected.connect(func(index): _edit(group,"fill",index==0))
	bar.add_child(mode)
	controls.mode = mode
	controls.caption = _label(bar,"Background")
	var matte := ColorPickerButton.new()
	matte.edit_alpha = false
	matte.custom_minimum_size = Vector2(64,30)
	matte.color_changed.connect(func(c): _edit(group,"matte",c.to_html(false)))
	bar.add_child(matte)
	controls.matte = matte
	if group=="banner":
		var alpha := CheckBox.new()
		alpha.text = "Transparent"
		alpha.toggled.connect(func(on):
			matte.disabled = on
			_edit(group,"transparent",on))
		bar.add_child(alpha)
		controls.alpha = alpha
		controls.description = _label(bar,"Uses the game title and 48 px icon")
	controls.center = _button(bar,"Center",_center.bind(group))
	var sliders := _row(parent)
	controls.sliders = sliders
	for field in ["zoom","x","y"]:
		_label(sliders,field.capitalize())
		var slider := HSlider.new()
		slider.custom_minimum_size = Vector2(64,26)
		slider.size_flags_horizontal = SIZE_EXPAND_FILL
		slider.min_value = 100 if field=="zoom" else 0
		slider.max_value = 400 if field=="zoom" else 100
		slider.step = 1
		slider.tooltip_text = {"zoom":"Magnification","x":"Horizontal position","y":"Vertical position"}[field]
		sliders.add_child(slider)
		var display := _label(sliders,"100%")
		display.custom_minimum_size.x = 44
		slider.value_changed.connect(func(v):
			display.text = "%d%%" % v
			_edit(group,field,v))
		controls[field] = slider
		controls[field+"_label"] = display

func open(settings: Dictionary, message: Label, size_index := 0) -> void:
	cfg = settings
	status = message
	status.text = ""
	show()
	scroll_vertical = 0
	player.stop()
	cover.disabled = not cfg.standalone.assets.has("cover")
	sound.clear()
	sound.add_item("Silence")
	sound.set_item_metadata(0,"")
	var id: String = _options().get("sound","")
	if bank.open(Context.root):
		for key in bank.tracks:
			var track: Dictionary = bank.tracks[key]
			sound.add_item(track.kind+"  /  "+track.name)
			sound.set_item_metadata(sound.item_count-1,key)
			if key==id: sound.select(sound.item_count-1)
	else:
		status.text = bank.error
	if id!="" and sound.selected==0:
		sound.add_item("Missing clip • choose another")
		sound.set_item_metadata(sound.item_count-1,id)
		sound.select(sound.item_count-1)
	_select_size(size_index)
	_reload_sources()

func _options() -> Dictionary:
	return cfg.standalone.get("home_menu",{})

func _key(group: String) -> String:
	return "banner" if group=="banner" else current

func _update_controls(group: String) -> void:
	loading = true
	var controls: Dictionary = framing[group]
	var key := _key(group)
	var row: Dictionary = _options().get(key,{})
	var custom: bool = cfg.standalone.assets.has(key)
	controls.mode.select(0 if row.get("fill",true) else 1)
	controls.matte.color = Color(row.get("matte",Art.SKY if key=="banner" else Art.MATTE))
	if key=="banner":
		controls.center.visible = custom
		controls.mode.visible = custom
		controls.sliders.visible = custom
		controls.alpha.visible = custom
		controls.alpha.set_pressed_no_signal(row.get("transparent",true))
		controls.matte.disabled = custom and controls.alpha.button_pressed
		controls.caption.text = "Background" if custom else "Sky"
		controls.description.visible = not custom
	else:
		controls.matte.disabled = key=="icon_small" and not custom
		note.text = "Imported image" if custom else ("From the 48 px icon" if key=="icon_small" else "Built-in flowers")
		note.text += "  ·  RGB565"
	for field in ["zoom","x","y"]:
		var value: float = row.get(field,100 if field=="zoom" else 50)
		controls[field].set_value_no_signal(value)
		controls[field+"_label"].text = "%d%%" % value
	loading = false

func _select_size(index: int) -> void:
	size_menu.select(index)
	current = ICONS[index]
	drawing = false
	undo.clear()
	redo.clear()
	_update_controls("icon")
	if home.images.has(current): _display_icons()

func _reload_sources() -> void:
	if not home.load_sources(cfg,Home.Images.new()):
		status.text = home.error
		return
	_update_controls("icon")
	_update_controls("banner")
	_refresh()

func _display_icons() -> void:
	for key in ICONS:
		actual[key].texture = ImageTexture.create_from_image(home.images[key])
	canvas.texture = actual[current].texture
	canvas.queue_redraw()
	undo_button.disabled = undo.is_empty()
	redo_button.disabled = redo.is_empty()

func _refresh() -> void:
	waiting = false
	if not is_visible_in_tree(): return
	home.compose(cfg)
	_display_icons()
	banner.texture = ImageTexture.create_from_image(home.images.banner)

func _schedule() -> void:
	if not waiting:
		waiting = true
		_refresh.call_deferred()

func _edited() -> void:
	status.text = "Save settings to include these changes in both CIA builds."

func _edit(group: String, field: String, value) -> void:
	if loading: return
	var key := _key(group)
	var options := _options()
	var row: Dictionary = options.get(key,{})
	if field=="pixels" and value.is_empty():
		row.erase(field)
	else:
		row[field] = value
	if row.is_empty(): options.erase(key)
	else: options[key] = row
	if options.is_empty(): cfg.standalone.erase("home_menu")
	else: cfg.standalone.home_menu = options
	_edited()
	_schedule()

func _center(group: String) -> void:
	for field in ["zoom","x","y"]:
		framing[group][field].value = 100 if field=="zoom" else 50

func _replace(key: String, ref: Dictionary) -> void:
	if ref.is_empty():
		cfg.standalone.assets.erase(key)
	else:
		cfg.standalone.assets[key] = ref
	_options().erase(key)
	if _options().is_empty(): cfg.standalone.erase("home_menu")
	if key==current:
		undo.clear()
		redo.clear()
	_edited()
	_reload_sources()

func _choose(key: String) -> void:
	action = key
	dialog.clear_filters()
	dialog.current_file = ""
	if key=="zip":
		dialog.file_mode = FileDialog.FILE_MODE_SAVE_FILE
		dialog.title = "Export HOME Menu artwork to a new ZIP"
		dialog.add_filter("*.zip","HOME Menu assets")
		dialog.current_file = cfg.title.validate_filename()+"-HOME.zip"
	else:
		dialog.file_mode = FileDialog.FILE_MODE_OPEN_FILE
		dialog.title = "Choose a "+("banner" if key=="banner" else "%d px icon" % Art.SIZES[key].x)
		dialog.add_filter("*.png,*.jpg,*.jpeg,*.webp","PNG, JPEG or WebP")
	dialog.popup_centered_ratio(0.8)

func _selected(path: String) -> void:
	if action=="zip":
		status.text = "Exported HOME Menu files to "+path if home.export_zip(path,cfg) else home.error
		return
	if path.get_extension().to_lower() not in Project.Sequence.IMAGES:
		status.text = "Choose a PNG, JPEG or WebP image."
		return
	var result := Project.add_asset(path)
	if not result.has("path"):
		status.text = result.error
		return
	_replace(action,{"file":result.path})

func _set_sound(index: int) -> void:
	player.stop()
	var settings := _options()
	settings.sound = sound.get_item_metadata(index)
	cfg.standalone.home_menu = settings
	_edited()

func _play() -> void:
	player.stop()
	if not sound.selected:
		status.text = "Choose a sound in the list. Add clips under Assets → Music & cries."
		return
	var pcm := home.sound(bank,sound.get_selected_metadata())
	if pcm.is_empty():
		status.text = home.error
		return
	player.stream = Audio.Codec.wave(pcm)
	player.play()

func _draw_grid() -> void:
	if not grid.button_pressed: return
	var edge: int = Art.SIZES[current].x
	var step := canvas.size.x/edge
	for i in range(1,edge):
		var d := i*step
		canvas.draw_line(Vector2(d,0),Vector2(d,canvas.size.y),Color(0,0,0,0.28))
		canvas.draw_line(Vector2(0,d),Vector2(canvas.size.x,d),Color(0,0,0,0.28))

func _pixels() -> Dictionary:
	return _options().get(current,{}).get("pixels",{})

func _history(forward: bool) -> void:
	var src: Array = redo if forward else undo
	var dst: Array = undo if forward else redo
	if src.is_empty(): return
	dst.append(_pixels().duplicate())
	_edit("icon","pixels",src.pop_back())

func _remember() -> void:
	undo.append(_pixels().duplicate())
	if undo.size()>32: undo.pop_front()
	redo.clear()

func _clear_paint() -> void:
	if _pixels().is_empty(): return
	_remember()
	_edit("icon","pixels",{})

func _input_canvas(event: InputEvent) -> void:
	if not home.images.has(current): return
	if not (event is InputEventMouseButton or event is InputEventMouseMotion): return
	var edge: int = Art.SIZES[current].x
	var pos := Vector2i((event.position/canvas.size*edge).floor())
	if event is InputEventMouseButton and event.button_index==MOUSE_BUTTON_LEFT and not event.pressed:
		drawing = false
		return
	if not Rect2i(0,0,edge,edge).has_point(pos):
		last = Vector2i(-1,-1)
		return
	if event is InputEventMouseButton and event.pressed:
		if event.button_index==MOUSE_BUTTON_RIGHT:
			picker.color = home.images[current].get_pixelv(pos)
			eraser.button_pressed = false
			return
		if event.button_index!=MOUSE_BUTTON_LEFT: return
		drawing = true
		_remember()
		last = pos
	elif not drawing or not event is InputEventMouseMotion or not (event.button_mask&MOUSE_BUTTON_MASK_LEFT):
		return
	if last.x<0: last = pos
	var pixels := _pixels()
	var n := maxi(1,maxi(absi(pos.x-last.x),absi(pos.y-last.y)))
	for i in range(n+1):
		var point := Vector2i(Vector2(last).lerp(Vector2(pos),float(i)/n).round())
		var index := str(point.y*edge+point.x)
		if eraser.button_pressed: pixels.erase(index)
		else: pixels[index] = picker.color.to_html(false)
	last = pos
	_edit("icon","pixels",pixels)
