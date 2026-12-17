extends VBoxContainer
## Reusable sequence workspace. All three tabs share a single, reversible draft.
const Context = preload("context.gd")
const Sequence = preload("res://opening/sequence.gd")
const Screen = preload("res://opening/screen.gd")
const Dual = preload("res://dual_screen/dual.tscn")
const SECTIONS := ["Opening", "Title screen", "Professor intro"]
const PHASE_LABELS := ["Before trainer choice", "After trainer choice", "After partner choice"]
const MINT := Color("78e3c7")
const SUB := Color("b2ccdf")
const INK := Color("101e30")
const SURFACE := Color("1a3047")
const SLOT := Color("29455e")
const GOLD := Color("ffda83")
var data: Dictionary
var config: Dictionary
var species: Dictionary
var original: Dictionary
var source := ""
var tab := 0
var phase := 0
var selected := 0
var tabs: Array[Button] = []
var save_button: Button
var revert_button: Button
var rail := VBoxContainer.new()
var fields := VBoxContainer.new()
var monitor := Screen.new()
var notes := Label.new()
var status := Label.new()
var picker := FileDialog.new()
var list: ItemList
var slot := ""
var page := {}
var work := HBoxContainer.new()
var preview: SubViewportContainer
var bar := HBoxContainer.new()
var end_button: Button
var example_button: Button
var preview_slot := ""
var old_hero := ""
var scroll := ScrollContainer.new()

func _style(color: Color, padding: int, radius := 6) -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = color
	box.set_corner_radius_all(radius)
	for side in [SIDE_LEFT, SIDE_RIGHT, SIDE_TOP, SIDE_BOTTOM]:
		box.set_content_margin(side, padding)
	return box

func _panel(parent: Control, width: float, fill := false) -> PanelContainer:
	var box := PanelContainer.new()
	box.add_theme_stylebox_override("panel", _style(SURFACE, 12))
	box.custom_minimum_size.x = width
	if fill:
		box.size_flags_horizontal = SIZE_EXPAND_FILL
	parent.add_child(box)
	return box

func _button(parent: Control, label: String, callback: Callable, primary := false) -> Button:
	var b := Button.new()
	b.text = label
	b.custom_minimum_size.y = 34
	b.mouse_default_cursor_shape = CURSOR_POINTING_HAND
	b.add_theme_font_size_override("font_size", 14)
	for state in ["normal", "pressed", "hover", "disabled"]:
		var color := SLOT if state == "normal" else Color("39617a")
		if state == "disabled":
			color = Color("20374b")
		elif primary or state == "pressed":
			color = MINT if state != "hover" else Color("9bf0d9")
		b.add_theme_stylebox_override(state, _style(color, 8))
		b.add_theme_color_override("font_" + state + "_color" if state != "normal" else "font_color", INK if primary or state == "pressed" else Color.WHITE)
	b.add_theme_color_override("font_disabled_color", Color("819aae"))
	b.pressed.connect(callback)
	parent.add_child(b)
	return b

func _label(parent: Control, text: String, color := SUB, px := 14) -> Label:
	var label := Label.new()
	label.text = text
	label.add_theme_color_override("font_color", color)
	label.add_theme_font_size_override("font_size", px)
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	parent.add_child(label)
	return label

func _row(parent: Control) -> HBoxContainer:
	var line := HBoxContainer.new()
	parent.add_child(line)
	return line

func _gap(parent: Control) -> void:
	var gap := Control.new()
	gap.size_flags_horizontal = SIZE_EXPAND_FILL
	parent.add_child(gap)

func _ready() -> void:
	add_theme_constant_override("separation", 9)
	add_child(bar)
	for i in SECTIONS.size():
		var button := _button(bar, SECTIONS[i], _switch.bind(i))
		button.toggle_mode = true
		tabs.append(button)
	_gap(bar)
	example_button = _button(bar, "Try example", _example)
	end_button = _button(bar, "Stop preview", stop_preview, true)
	end_button.hide()
	_button(bar, "Preview sequence", start_preview)
	revert_button = _button(bar, "Revert", reload_data)
	save_button = _button(bar, "Save opening", save, true)
	add_child(work)
	work.add_theme_constant_override("separation", 10)
	work.size_flags_vertical = SIZE_EXPAND_FILL
	_panel(work, 260).add_child(rail)
	rail.add_theme_constant_override("separation", 8)
	var center := VBoxContainer.new()
	_panel(work, 280, true).add_child(center)
	center.add_theme_constant_override("separation", 10)
	_label(center, "Upper screen", MINT, 17)
	var ratio := AspectRatioContainer.new()
	ratio.ratio = 400.0 / 240
	ratio.size_flags_vertical = SIZE_EXPAND_FILL
	center.add_child(ratio)
	ratio.add_child(monitor)
	notes.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	notes.add_theme_color_override("font_color", SUB)
	notes.add_theme_font_size_override("font_size", 14)
	center.add_child(notes)
	_panel(work, 374).add_child(scroll)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	fields.size_flags_horizontal = SIZE_EXPAND_FILL
	fields.add_theme_constant_override("separation", 7)
	scroll.add_child(fields)
	status.clip_text = true
	status.add_theme_font_size_override("font_size", 14)
	add_child(status)
	add_child(picker)
	picker.access = FileDialog.ACCESS_FILESYSTEM
	picker.file_mode = FileDialog.FILE_MODE_OPEN_FILE
	picker.file_selected.connect(_import)
	reload_data()

func dirty() -> bool:
	return data != original or is_instance_valid(preview)

func reload_data() -> void:
	var current := FileAccess.get_file_as_string(Context.table_path("adventure"))
	var parsed = JSON.parse_string(current)
	if not parsed is Dictionary:
		_message("Cannot reload adventure settings.", true)
		return
	species = Context.read_table("species")
	var candidate = parsed.get("opening", Sequence.defaults())
	var issue := Sequence.validate(candidate, species)
	if issue != "":
		_message(issue, true)
		return
	source = current
	config = parsed
	data = candidate.duplicate(true)
	original = data.duplicate(true)
	_switch(tab)
	_message("Edit the opening here. Preview uses your current draft.")

func save() -> void:
	var issue := Sequence.save(data, source)
	if issue != "":
		_message(issue, true)
		return
	source = FileAccess.get_file_as_string(Context.table_path("adventure"))
	original = data.duplicate(true)
	_refresh()
	_message("Saved. Dual-screen playtest will use this opening.")

func _message(text: String, warning := false) -> void:
	status.text = text
	status.tooltip_text = text
	status.add_theme_color_override("font_color", GOLD if warning else MINT)

func _switch(index: int) -> void:
	tab = index
	selected = 0
	for i in tabs.size():
		tabs[i].set_pressed_no_signal(tab == i)
	_build()

func _rows() -> Array:
	return data.clips if tab == 0 else data.professor[Sequence.PHASES[phase]]

func _toggle(parent: Control, label: String, target: Dictionary, key: String) -> void:
	var check := CheckBox.new()
	check.text = label
	check.button_pressed = target[key]
	check.add_theme_font_size_override("font_size", 14)
	check.toggled.connect(func(on): _change(target, key, on))
	parent.add_child(check)

func _pick(parent: Control, labels: Array, index: int, callback: Callable) -> OptionButton:
	var button := OptionButton.new()
	button.fit_to_longest_item = false
	button.custom_minimum_size.y = 34
	button.size_flags_horizontal = SIZE_EXPAND_FILL
	for label in labels:
		button.add_item(label)
	button.select(index)
	button.item_selected.connect(callback)
	parent.add_child(button)
	return button

func _change(target: Dictionary, key: String, value) -> void:
	target[key] = value
	_refresh()
	_message("Unsaved changes" if dirty() else "Up to date")

func _build() -> void:
	for child in rail.get_children():
		rail.remove_child(child)
		child.queue_free()
	list = null
	if tab == 1:
		_label(rail, "Title screen", MINT, 19)
		_toggle(rail, "Show title screen", data.title, "enabled")
		_label(rail, "Background", Color.WHITE, 16)
		_asset(rail, "art", "Choose image")
		_label(rail, "Logo", Color.WHITE, 16)
		_asset(rail, "logo", "Choose logo")
		_label(rail, "Use a transparent logo, or leave the text blank when your image already includes the title.")
	else:
		if tab == 0:
			_label(rail, "Opening sequence", MINT, 18)
			_toggle(rail, "Allow skipping", data, "skip")
		else:
			_toggle(rail, "Professor introduction", data.professor, "enabled")
			_pick(rail, PHASE_LABELS, phase, _phase)
			_toggle(rail, "Show field note at end", data.professor, "field_note")
		list = ItemList.new()
		list.size_flags_vertical = SIZE_EXPAND_FILL
		list.add_theme_font_size_override("font_size", 14)
		list.add_theme_constant_override("v_separation", 9)
		list.add_theme_stylebox_override("panel", _style(INK, 8))
		rail.add_child(list)
		for i in _rows().size():
			list.add_item(_summary(i))
			list.set_item_tooltip(i, _rows()[i].text)
		selected = clampi(selected, 0, maxi(0, _rows().size() - 1))
		if list.item_count:
			list.select(selected)
			list.ensure_current_is_visible()
		list.item_selected.connect(_select)
		var add := _row(rail)
		var full := _rows().size() >= Sequence.MAX_ROWS
		_button(add, "+ Clip" if tab == 0 else "+ Page", _add.bind(false), true).disabled = full
		_button(add, "Copy", _add.bind(true)).disabled = full or not list.item_count
		_button(add, "Delete", _remove).disabled = not list.item_count
		var order := _row(rail)
		_button(order, "Move up", _move.bind(-1)).disabled = selected == 0
		_button(order, "Move down", _move.bind(1)).disabled = selected + 1 >= list.item_count
	_form()

func _summary(i: int) -> String:
	var row: Dictionary = _rows()[i]
	var text: String = row.text.replace("\n", " ").strip_edges()
	if row.get("art", "").ends_with(".ogv"):
		text = "Video"
	elif text == "":
		text = "Still frame"
	return "%02d    %s" % [i + 1, text.left(23)]

func _example() -> void:
	if data != Sequence.defaults():
		return
	var first := Sequence.clip()
	first.text = "Where the tide meets the trail…"
	first.color = "17495e"
	var second := Sequence.clip()
	second.text = "A new friendship begins."
	second.color = "17635e"
	second.seconds = 2.5
	data.clips = [first, second]
	data.title.enabled = true
	data.title.color = "123553"
	data.title.ink = "ffda83"
	var show := Sequence.line()
	show.creature = config.starters[0]
	show.text = "This is {creature}. Every partner has a story. Who will you travel with?"
	data.professor.enabled = true
	data.professor.welcome = [Sequence.line(), show]
	var hello := Sequence.line()
	hello.text = "Good to meet you, {player}. Take a look at the partners here."
	data.professor.trainer = [hello]
	var farewell := Sequence.line()
	farewell.text = "You and {partner} are ready, {player}. I'll see you on the trail!"
	data.professor.partner = [farewell]
	_switch(0)
	_message("Example loaded into your draft. Preview the sequence, edit it, or revert.")

func _phase(i: int) -> void:
	phase = i
	_switch(2)

func _select(i: int) -> void:
	selected = i
	_build.call_deferred()

func _add(copy: bool) -> void:
	var rows := _rows()
	if rows.size() >= Sequence.MAX_ROWS:
		return
	var item := Sequence.clip() if tab == 0 else Sequence.line()
	if copy:
		item = rows[selected].duplicate(true)
	elif tab == 2:
		if not rows.is_empty():
			item.speaker = rows[selected].speaker
			item.portrait = rows[selected].portrait
		item.text = ["Welcome to {title}!", "Good to meet you, {player}. Choose a partner.", "Take care of {partner}, {player}!"][phase]
	elif tab == 0:
		item.text = "{title}"
	selected = mini(selected + 1, rows.size())
	rows.insert(selected, item)
	if tab == 2:
		data.professor.enabled = true
	_build()

func _move(step: int) -> void:
	var rows := _rows()
	if selected + step < 0 or selected + step >= rows.size():
		return
	var item = rows.pop_at(selected)
	selected += step
	rows.insert(selected, item)
	_build()

func _remove() -> void:
	_rows().remove_at(selected)
	_build()

func _asset(parent: Control, key: String, caption: String) -> void:
	var target: Dictionary = data.title if tab == 1 else page
	var box := _row(parent)
	_button(box, caption, _browse.bind(key))
	_button(box, "Clear", _clear_asset.bind(key)).disabled = target.get(key, "") == ""
	if target.get(key, "") != "":
		_label(parent, target[key].get_file().left(10) + "… ." + target[key].get_extension(), SUB, 13)

func _browse(key: String) -> void:
	slot = key
	picker.title = "Import opening media"
	picker.clear_filters()
	picker.add_filter("*.png,*.jpg,*.jpeg,*.webp,*.ogv" if tab == 0 else "*.png,*.jpg,*.jpeg,*.webp", "Supported media")
	picker.popup_centered_ratio(0.8)

func _import(path: String) -> void:
	var result := Sequence.import_asset(path, tab == 0)
	if result.has("error"):
		_message(result.error, true)
		return
	page[slot] = result.path
	if tab == 1:
		data.title.enabled = true
	_build()
	_message("Imported " + path.get_file() + ". Save to include it in the opening.")

func _clear_asset(key: String) -> void:
	page[key] = ""
	_build()

func _text(label: String, key: String, limit: int) -> void:
	_label(fields, label)
	var edit := LineEdit.new()
	edit.max_length = limit
	edit.text = page[key]
	edit.text_changed.connect(func(value): _change(page, key, value))
	fields.add_child(edit)

func _number(label: String, key: String, low: float, high: float, step := 1.0) -> void:
	var line := _row(fields)
	var tag := _label(line, label)
	tag.size_flags_horizontal = SIZE_EXPAND_FILL
	var input := SpinBox.new()
	input.custom_minimum_size.x = 120
	input.min_value = low
	input.max_value = high
	input.step = step
	input.value = page[key]
	input.value_changed.connect(func(v): _change(page, key, v))
	line.add_child(input)

func _color(label: String, key: String) -> void:
	var line := _row(fields)
	var tag := _label(line, label)
	tag.size_flags_horizontal = SIZE_EXPAND_FILL
	var pick := ColorPickerButton.new()
	pick.color = Color(page[key])
	pick.edit_alpha = false
	pick.custom_minimum_size = Vector2(120, 30)
	pick.color_changed.connect(func(v): _change(page, key, v.to_html(false)))
	line.add_child(pick)

func _fit() -> void:
	var key := ["cover", "contain"]
	_pick(fields, ["Fill screen and crop", "Fit entire image"], key.find(page.fit), func(i): _change(page, "fit", key[i]))

func _form() -> void:
	for child in fields.get_children():
		fields.remove_child(child)
		child.queue_free()
	scroll.scroll_vertical = 0
	page = {}
	if tab == 1:
		page = data.title
		_label(fields, "Title design", MINT, 18)
		_text("Title text", "text", 64)
		_text("Start prompt", "prompt", 36)
		_color("Title text color", "ink")
		_number("Text position Y (%)", "text_y", 0, 100)
		_color("Background color", "color")
		if page.art != "":
			_fit()
			_number("Image zoom", "zoom", 1, 3, 0.05)
			_number("Horizontal focus (%)", "x", 0, 100)
			_number("Vertical focus (%)", "y", 0, 100)
		if page.logo != "":
			_number("Logo width (%)", "logo_width", 10, 100)
			_number("Logo position Y (%)", "logo_y", 0, 100)
	elif _rows().is_empty():
		_label(fields, "Add a clip to begin." if tab == 0 else "Add a dialogue page to this section.", MINT, 17)
		_label(fields, "Empty sections are skipped when the game starts.")
	elif tab == 0:
		page = _rows()[selected]
		_label(fields, "Clip settings", MINT, 18)
		_asset(fields, "art", "Import image or video")
		_fit()
		if page.art.ends_with(".ogv"):
			_label(fields, "The video plays to its end, including its own audio.")
		else:
			_text("Caption", "text", 100)
			_number("Seconds", "seconds", 0.25, 120, 0.25)
			var effects := ["cut", "fade", "zoom"]
			_pick(fields, ["Cut", "Fade in and out", "Slow zoom"], effects.find(page.effect), func(i): _change(page, "effect", effects[i]))
			_color("Background color", "color")
	else:
		page = _rows()[selected]
		_text("Speaker", "speaker", 40)
		_label(fields, "Dialogue")
		var text := TextEdit.new()
		text.wrap_mode = TextEdit.LINE_WRAPPING_BOUNDARY
		text.custom_minimum_size.y = 104
		text.text = page.text
		fields.add_child(text)
		var count := _label(fields, "%d / 160" % page.text.length())
		text.text_changed.connect(func():
			count.text = "%d / 160" % text.text.length()
			_change(page, "text", text.text))
		_asset(fields, "portrait", "Import portrait")
		_label(fields, "Creature demonstration")
		var ids := [""]
		var names := ["None"]
		for id in species:
			ids.append(id)
			names.append(species[id].name)
		_pick(fields, names, ids.find(page.creature), func(i): _change(page, "creature", ids[i]))
	_refresh()

func _refresh() -> void:
	example_button.visible = data == Sequence.defaults()
	save_button.disabled = not dirty()
	revert_button.disabled = not dirty()
	if page.is_empty():
		monitor.reset()
		notes.text = "Use + Clip to add a still, a text card or an Ogg Theora video." if tab == 0 else "Trainer and partner choices happen between these sections."
		return
	if is_instance_valid(list) and selected < list.item_count:
		list.set_item_text(selected, _summary(selected))
		list.set_item_tooltip(selected, page.text)
	var tokens := {"title":config.title, "player":config.players.values()[0],
		"partner":species[config.starters[0]].name, "creature":species.get(page.get("creature", ""), {}).get("name", "")}
	monitor.present(["opening", "title", "professor"][tab], page, tokens, false)
	if tab == 0:
		notes.text = "Clips play in order before the title. Use {title} for the game name."
	elif tab == 1:
		notes.text = "The start prompt appears on both screens. {title} uses your project's name."
	else:
		notes.text = "Use {title}" + (", {player}" if phase >= 1 else "") + (", {partner}" if phase == 2 else "") + (", {creature}" if page.creature != "" else "") + ". Preview sequence shows the 3D scene and actual choices."

func start_preview() -> void:
	if is_instance_valid(preview):
		return
	var error := Sequence.validate(data, species)
	if error != "":
		_message(error, true)
		return
	work.hide()
	for button in bar.get_children():
		button.visible = button == end_button
	preview = SubViewportContainer.new()
	preview.stretch = true
	preview.size_flags_vertical = SIZE_EXPAND_FILL
	var viewport := SubViewport.new()
	viewport.own_world_3d = true
	viewport.size = Vector2i(1200, 650)
	preview.add_child(viewport)
	var dual = Dual.instantiate()
	old_hero = dual.game.Cast.hero_id
	preview_slot = "user://opening-preview-%d-%d.dat" % [OS.get_process_id(), Time.get_ticks_usec()]
	dual.game.journey.path = preview_slot
	dual.game.config.opening = data.duplicate(true)
	viewport.add_child(dual)
	add_child(preview)
	move_child(preview, status.get_index())
	_message("Previewing a new game with a temporary save. Stop preview to return to your draft.")

func stop_preview() -> void:
	if not is_instance_valid(preview):
		return
	preview.free()
	preview = null
	_cleanup()
	for button in bar.get_children():
		button.visible = button != end_button
	work.show()
	_refresh()
	_message("Preview closed. Your project and game saves are unchanged.")

func _cleanup() -> void:
	if preview_slot == "":
		return
	preload("res://art/cast.gd").hero_id = old_hero
	for suffix in ["", ".tmp", ".bak"]:
		if FileAccess.file_exists(preview_slot + suffix):
			DirAccess.remove_absolute(preview_slot + suffix)
	preview_slot = ""

func _exit_tree() -> void:
	_cleanup()
