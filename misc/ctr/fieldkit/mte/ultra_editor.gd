extends HBoxContainer
## Gen 7 has its own slot counts, evolution fields and form indexes.
signal saved(updated: Dictionary)
const Sun = preload("ultra_sun.gd")
const Tables = preload("ultra_tables.gd")
const Store = preload("project_store.gd")
const Context = preload("context.gd")
const Rules = preload("pokemon_rules.gd")
const SECTIONS := ["Stats","Details","Level up","Egg moves","TMs","Evolutions"]
const DEX := ["Height (dm)","Weight (hg)","Color"]
const TEAL := Color("007367")
# English editor labels, kept independent of the card's language and text banks.
static var labels: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://mte/ultra_labels.json"))
const METHODS := ["None","Friendship","Friendship, day","Friendship, night","Level","Trade","Trade with item",
	"Paired trade","Use item","Attack > Defense","Attack = Defense","Attack < Defense","Personality A","Personality B",
	"Main evolution","Extra evolution","Beauty","Use item, male","Use item, female","Hold item, day","Hold item, night",
	"Know move","Party species","Male, level","Female, level","Magnetic field","Moss rock","Ice rock","Invert system",
	"Affection and type","Dark type in party","Rain","Day","Night","Female to form 1","Reserved","Game version",
	"Version, day","Version, night","Summit","Dusk","Ultra Space","Use item in Ultra Space"]
var chooser := ConfirmationDialog.new()
var query_box := LineEdit.new()
var matches := ItemList.new()
var destination: SpinBox
var choices_key := ""
var book: Sun
var plan := {}
var key := "1"
var dex := false
var table := ""
var section := 0
var prior := {}
var row := {}
var controls := {}
var menu := ItemList.new()
var search := LineEdit.new()
var changed_only := CheckBox.new()
var header := Label.new()
var info := Label.new()
var tabs := TabBar.new()
var pane := ScrollContainer.new()
var content := VBoxContainer.new()
var apply_button: Button

func _text(parent: Control, message: String, size := 16) -> Label:
	var label := Label.new()
	label.text = message
	label.add_theme_font_size_override("font_size",size)
	parent.add_child(label)
	return label

func _button(parent: Control, caption: String, handler: Callable) -> Button:
	var button := Button.new()
	button.text = caption
	button.pressed.connect(handler)
	parent.add_child(button)
	return button

func _ready() -> void:
	add_theme_constant_override("separation",18)
	var rail := VBoxContainer.new()
	rail.custom_minimum_size.x = 254
	add_child(rail)
	_text(rail,"Ultra Sun   /   " + (table.capitalize() if table else ("Pokédex" if dex else "Pokémon")),19)
	search.placeholder_text = "Search by name or ID"
	search.clear_button_enabled = true
	rail.add_child(search)
	search.text_changed.connect(func(_value): _refresh_menu())
	changed_only.text = "Edited records only"
	rail.add_child(changed_only)
	changed_only.toggled.connect(func(_value): _refresh_menu())
	menu.size_flags_vertical = SIZE_EXPAND_FILL
	rail.add_child(menu)
	menu.item_selected.connect(_choose)
	var body := VBoxContainer.new()
	body.size_flags_horizontal = SIZE_EXPAND_FILL
	body.add_theme_constant_override("separation",10)
	add_child(body)
	var top := HBoxContainer.new()
	body.add_child(top)
	header.size_flags_horizontal = SIZE_EXPAND_FILL
	header.add_theme_font_size_override("font_size",20)
	header.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	top.add_child(header)
	_button(top,"Reset to original",_reset)
	_button(top,"Revert",func(): _load(key))
	apply_button = _button(top,"Save entry" if dex or table else "Save Pokémon",_save)
	apply_button.add_theme_color_override("font_color",TEAL)
	body.add_child(tabs)
	for caption in SECTIONS:
		tabs.add_tab(caption)
	tabs.visible = not dex and not table
	tabs.tab_changed.connect(_show_tab)
	pane.size_flags_vertical = SIZE_EXPAND_FILL
	body.add_child(pane)
	content.size_flags_horizontal = SIZE_EXPAND_FILL
	content.add_theme_constant_override("separation",10)
	pane.add_child(content)
	info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	body.add_child(info)
	add_child(chooser)
	chooser.title = "Select a record"
	chooser.ok_button_text = "Use selection"
	var list_box := VBoxContainer.new()
	chooser.add_child(list_box)
	query_box.placeholder_text = "Search by name or number"
	query_box.clear_button_enabled = true
	list_box.add_child(query_box)
	matches.size_flags_vertical = SIZE_EXPAND_FILL
	list_box.add_child(matches)
	query_box.text_changed.connect(_filter)
	query_box.text_submitted.connect(func(_input): _accept())
	matches.item_activated.connect(func(_index): _accept())
	chooser.confirmed.connect(_accept)
	_load(key)

func dirty() -> bool:
	return prior != row

func _label(id: String) -> String:
	if table=="trainers":
		var team: PackedByteArray = book.tables.rows.trainers[id][1]
		var mon: int = _edits().get(id,{}).get("Species",team.decode_u16(16))
		return Tables.label(table,id) + "  ·  " + labels.species[mon]
	if table:
		return Tables.label(table,id) + "   " + labels[table][int(id)]
	var n := int(id)
	var base_id: int = book.forms[n][0] if book.forms.has(n) else n
	return book.label(n) + ("   " + labels.species[base_id] if base_id<=Sun.SPECIES else "")

func _original() -> Dictionary:
	return book.tables.original(table,key) if table else book.original(int(key))

func _edits() -> Dictionary:
	return plan.get("tables",{}).get(table,{}) if table else plan.get("ultra",{})

func _refresh_menu() -> void:
	menu.clear()
	var query := search.text.strip_edges().trim_prefix("#")
	var edits := _edits()
	var keys: Array = book.tables.rows[table].keys() if table else range(1,Sun.ROWS)
	for i in keys:
		var id := str(i)
		if changed_only.button_pressed and not edits.has(id): continue
		var title := _label(id)
		if query and not title.containsn(query): continue
		var index := menu.add_item(title)
		menu.set_item_metadata(index,id)
		menu.set_item_tooltip(index,title)
		if edits.has(id):
			menu.set_item_custom_fg_color(index,TEAL)
		if id == key:
			menu.select(index)
	if menu.item_count: menu.ensure_current_is_visible()

func _choose(index: int) -> void:
	if dirty():
		_refresh_menu()
		info.text = "Save or revert this record before choosing another."
		return
	_load(menu.get_item_metadata(index))

func _load(id: String) -> void:
	key = id
	header.text = _label(id)
	row = _original()
	row.merge(_edits().get(id,{}).duplicate(true),true)
	prior = row.duplicate(true)
	_refresh_menu()
	_show_tab(section)

func _reset() -> void:
	var base := _original()
	for field in base:
		if (field in DEX) == dex:
			row[field] = base[field]
	_show_tab(section)

func _save() -> bool:
	if Context.read_table("cartridge") != plan:
		info.text = "Another window changed the project. Reopen it before saving."
		return false
	var base := _original()
	var updated := plan.duplicate(true)
	var edits := _edits().duplicate(true)
	var diff := {}
	for field in row:
		if row[field] != base[field]:
			diff[field] = row[field].duplicate(true) if row[field] is Array else row[field]
	if diff.is_empty():
		edits.erase(key)
	else:
		edits[key] = diff
	if table:
		var all_tables: Dictionary = updated.get("tables",{})
		if edits.is_empty(): all_tables.erase(table)
		else: all_tables[table] = edits
		if all_tables.is_empty(): updated.erase("tables")
		else: updated.tables = all_tables
	elif edits.is_empty():
		updated.erase("ultra")
	else:
		updated.ultra = edits
	var problem := Sun.validate(updated)
	if not problem:
		problem = book.tables.check_record(book,table,key,diff) if table else book.check_changes(int(key),diff)
	if problem:
		info.text = problem if table else problem + " Check move IDs, level order and evolution targets."
		return false
	var store := Store.new()
	if not store.save_card(updated):
		info.text = store.error
		return false
	plan = updated
	prior = row.duplicate(true)
	saved.emit(plan)
	_refresh_menu()
	_changed()
	info.text = "Saved " + _label(key) + " to this project."
	return true

func _changed() -> void:
	apply_button.disabled = not dirty()
	info.text = "Unsaved changes" if dirty() else ""

func _grid(count: int) -> GridContainer:
	var grid := GridContainer.new()
	grid.columns = count
	grid.add_theme_constant_override("h_separation",14)
	grid.add_theme_constant_override("v_separation",8)
	content.add_child(grid)
	return grid

func _spin(parent: Control, values, field, low: int, high: int) -> SpinBox:
	var box := SpinBox.new()
	box.min_value = low
	box.max_value = high
	box.value = values[field]
	box.custom_minimum_size.x = 100
	box.size_flags_horizontal = SIZE_EXPAND_FILL
	parent.add_child(box)
	box.value_changed.connect(func(value):
		values[field] = int(value)
		_changed()
	)
	return box

func _filter(query: String) -> void:
	matches.clear()
	var names: Array = labels[choices_key]
	for i in range(int(destination.min_value),names.size()):
		var caption := "%03d    %s" % [i,names[i] if names[i] else ("None" if i==0 else "Unlisted")]
		if query and not caption.containsn(query): continue
		var index := matches.add_item(caption)
		matches.set_item_metadata(index,i)
		if i==int(destination.value): matches.select(index)
	if matches.item_count:
		if matches.get_selected_items().is_empty(): matches.select(0)
		matches.ensure_current_is_visible()
	chooser.get_ok_button().disabled = matches.item_count==0

func _pick(box: SpinBox, group: String) -> void:
	destination = box
	choices_key = group
	query_box.clear()
	_filter("")
	chooser.popup_centered(Vector2i(470,490))
	query_box.grab_focus()

func _accept() -> void:
	var selected := matches.get_selected_items()
	if is_instance_valid(destination) and not selected.is_empty():
		destination.value = matches.get_item_metadata(selected[0])
		chooser.hide()

func _link(parent: Control, values, field, minimum: int, group: String) -> SpinBox:
	var line := HBoxContainer.new()
	line.size_flags_horizontal = SIZE_EXPAND_FILL
	parent.add_child(line)
	var box := _spin(line,values,field,minimum,labels[group].size()-1)
	box.size_flags_horizontal = SIZE_FILL
	box.custom_minimum_size.x = 85
	var button := _button(line,"",_pick.bind(box,group))
	button.size_flags_horizontal = SIZE_EXPAND_FILL
	button.custom_minimum_size.x = 106
	button.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	var refresh := func(value):
		var title: String = labels[group][int(value)]
		button.text = title if title else ("None" if value==0 else "Unlisted")
		button.tooltip_text = button.text + "  ·  Search by name or ID"
	box.value_changed.connect(refresh)
	refresh.call(box.value)
	return box

func _field(parent: Control, field: String) -> void:
	_text(parent,field)
	var choices := []
	match field:
		"Primary type","Secondary type","Type": choices = Rules.TYPES
		"Category": choices = ["Status","Physical","Special"]
		"Growth": choices = Rules.GROWTH
		"Egg group 1","Egg group 2": choices = Rules.GROUPS
		"Color": choices = Rules.COLORS
	if choices.is_empty():
		var spec: Array = Tables.FIELDS[table][field] if table else Sun.FIELDS[field]
		var group: String = {233:"abilities",728:"moves",807:"species",959:"items"}.get(spec[2],"")
		controls[field] = _link(parent,row,field,spec[1],group) if group else _spin(parent,row,field,spec[1],spec[2])
		return
	var picker := OptionButton.new()
	for title in choices:
		picker.add_item(str(title).capitalize() if title else "None")
	picker.select(int(row[field]) if int(row[field]) < choices.size() else -1)
	picker.item_selected.connect(func(index):
		row[field] = index
		_changed()
	)
	picker.size_flags_horizontal = SIZE_EXPAND_FILL
	parent.add_child(picker)
	controls[field] = picker

func _show_tab(index: int) -> void:
	section = index
	for child in content.get_children():
		content.remove_child(child)
		child.queue_free()
	controls.clear()
	pane.set_deferred("scroll_vertical",0)
	_changed()
	if table:
		var hint := _text(content,Tables.HINTS[table])
		hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		var fields := _grid(4)
		for field in Tables.FIELDS[table]:
			_field(fields,field)
		return
	if dex:
		_text(content,"Pokédex measurements and color",20)
		var grid := _grid(2)
		for field in DEX: _field(grid,field)
		_text(content,"Height uses decimeters. Weight uses hectograms. Localized text stays unchanged.")
		return
	match section:
		0:
			var grid := _grid(4)
			for field in Sun.STATS + ["Primary type","Secondary type","Catch rate","Base EXP","Friendship","Growth"]:
				_field(grid,field)
			_text(content,"EV yield",18)
			var evs := _grid(6)
			for stat in Sun.STATS: _text(evs,stat)
			for i in 6: _spin(evs,row.EV,i,0,3)
			_text(content,"For a single type, set both types to the same value.")
		1:
			_text(content,"Select a name to search for an ability, item or move. You can also enter its ID.")
			var grid := _grid(4)
			for field in ["Ability 1","Ability 2","Hidden ability","Call rate","Gender ratio","Hatch cycles","Egg group 1","Egg group 2","Common item","Rare item","Very rare item","Z-Crystal","Base move","Z-Move"]:
				_field(grid,field)
		2:
			_text(content,"Use ascending levels. Level 0 means on evolution. Replace moves in their existing slots.")
			var grid := _grid(3)
			for title in ["Slot","Level","Move ID"]: _text(grid,title)
			for i in row.Learn.size():
				_text(grid,str(i+1))
				_spin(grid,row.Learn[i],0,0,100)
				_link(grid,row.Learn[i],1,1,"moves")
			if row.Learn.is_empty(): _text(content,"This record has no editable level-up slots.")
		3:
			_text(content,"Replace existing egg moves by move ID. Form-specific slots use the egg archive's form index.")
			var grid := _grid(4)
			for i in row.Egg.size():
				_text(grid,"Move %d" % (i+1))
				_link(grid,row.Egg,i,1,"moves")
			if row.Egg.is_empty(): _text(content,"This record has no separate egg move slots.")
		4:
			_text(content,"Select the Technical Machines this Pokémon can learn.")
			var grid := _grid(3)
			for i in 100:
				var toggle := CheckBox.new()
				toggle.text = "TM%02d   %s" % [i+1,labels.moves[int(labels.machines[i])]]
				toggle.tooltip_text = toggle.text
				toggle.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
				toggle.size_flags_horizontal = SIZE_EXPAND_FILL
				toggle.button_pressed = row.TM[i] != 0
				toggle.toggled.connect(_tm.bind(i))
				grid.add_child(toggle)
		5:
			_text(content,"Use method 0 and target 0 to clear a slot. Form −1 keeps the current form.")
			var grid := _grid(6)
			for title in ["Slot","Method","Argument","Target #","Form","Level"]: _text(grid,title)
			for i in 8:
				_text(grid,str(i+1))
				var slot: Array = row.Evolution[i]
				var method := OptionButton.new()
				method.fit_to_longest_item = false
				method.custom_minimum_size.x = 165
				for j in METHODS.size(): method.add_item("%d  %s" % [j,METHODS[j]])
				method.select(slot[0] if slot[0]<METHODS.size() else -1)
				method.item_selected.connect(_method.bind(slot))
				grid.add_child(method)
				_spin(grid,slot,1,0,65535)
				_link(grid,slot,2,0,"species")
				_spin(grid,slot,3,-1,127)
				_spin(grid,slot,4,0,100)

func _method(value: int, slot: Array) -> void:
	slot[0] = value
	_changed()

func _tm(enabled: bool, index: int) -> void:
	row.TM[index] = int(enabled)
	_changed()
