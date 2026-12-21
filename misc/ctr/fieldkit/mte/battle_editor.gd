extends VBoxContainer
## Shared Studio forms for both build targets. Nothing is written until Save.
signal saved(updated: Dictionary)
const Battle = preload("battle_data.gd")
const RuleEditor = preload("ability_editor.gd")
const Chart = preload("type_chart.gd")
const Store = preload("project_store.gd")
const Context = preload("context.gd")
const ACCENT := Color("00796d")
const MUTED := Color("34526b")
const SINGLE := {"abilities":"ability","natures":"nature","types":"type"}
var page := "abilities"
var plan := {}
var card
var book := {}
var prior := {}
var defaults := {}
var key := ""
var adding := false
var duplicating := false
var row := {}
var form: VBoxContainer
var search: LineEdit
var menu: ItemList
var info := Label.new()
var controls := {}
var save: Button
var revert: Button
var add: Button
var copy: Button
var reset: Button
var chart: Chart
var advanced: RuleEditor
var ability_view := 0
var rule_index := 0

func _line(parent: Node) -> HBoxContainer:
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation",10)
	parent.add_child(h)
	return h

func _label(parent: Node, value: String, color := MUTED, size := 16) -> Label:
	var label := Label.new()
	label.text = value
	label.add_theme_font_size_override("font_size",size)
	label.add_theme_color_override("font_color",color)
	parent.add_child(label)
	return label

func _button(parent: Node, title: String, callback: Callable) -> Button:
	var b := Button.new()
	b.text = title
	b.custom_minimum_size.y = 34
	b.pressed.connect(callback)
	parent.add_child(b)
	return b

func _field(caption: String, input: Control) -> void:
	var line := _line(form)
	_label(line,caption).custom_minimum_size.x = 158
	input.size_flags_horizontal = SIZE_EXPAND_FILL
	line.add_child(input)
	controls[caption] = input

func _options(values: Dictionary, current, callback: Callable) -> OptionButton:
	var input := OptionButton.new()
	input.fit_to_longest_item = false
	input.size_flags_horizontal = SIZE_EXPAND_FILL
	for id in values:
		input.add_item(values[id])
		input.set_item_metadata(input.item_count-1,id)
		if id==current: input.select(input.item_count-1)
	input.item_selected.connect(func(i): callback.call(input.get_item_metadata(i)))
	return input

func _ready() -> void:
	if card:
		defaults = Battle.defaults({},card.tables)
		book = Battle.from_card(card.tables,plan)
	else:
		plan = Context.read_table("adventure")
		var species := Context.read_table("species")
		defaults = Battle.defaults(species)
		book = Battle.local(plan,species).duplicate(true)
	prior = book.duplicate(true)
	add_theme_constant_override("separation",10)
	var bar := _line(self)
	_label(bar,page.capitalize(),ACCENT,22).size_flags_horizontal = SIZE_EXPAND_FILL
	if page!="type_chart" and not card:
		add = _button(bar,"+ Add "+SINGLE[page],_new.bind(false))
		copy = _button(bar,"Duplicate",_new.bind(true))
	if page=="type_chart" or card or page=="natures":
		reset = _button(bar,"Reset chart" if page=="type_chart" else "Reset to original",_reset)
	revert = _button(bar,"Revert",_revert)
	save = _button(bar,"Save changes",_save)
	if page=="type_chart":
		_grid()
	else:
		form = VBoxContainer.new()
		search = LineEdit.new()
		menu = ItemList.new()
		var main := _line(self)
		main.size_flags_vertical = SIZE_EXPAND_FILL
		var rail := VBoxContainer.new()
		rail.custom_minimum_size.x = 260
		main.add_child(rail)
		search.placeholder_text = "Search name or ID"
		search.clear_button_enabled = true
		search.text_changed.connect(func(_s): _list())
		rail.add_child(search)
		menu.size_flags_vertical = SIZE_EXPAND_FILL
		menu.item_selected.connect(_choose)
		rail.add_child(menu)
		var pane := ScrollContainer.new()
		pane.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
		pane.size_flags_horizontal = SIZE_EXPAND_FILL
		main.add_child(pane)
		form.size_flags_horizontal = SIZE_EXPAND_FILL
		form.add_theme_constant_override("separation",14)
		pane.add_child(form)
		_load(book[page].keys()[0])
	info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	add_child(info)
	_changed()

func dirty() -> bool:
	if advanced and advanced.error: return true
	return book!=prior if page=="type_chart" else adding or row!=book[page][key]

func _changed() -> void:
	var pending := dirty()
	save.disabled = not pending
	revert.disabled = not pending
	if reset and not chart:
		reset.disabled = adding or not defaults[page].has(key) or row==defaults[page][key]
	if search: search.editable = not pending
	if add:
		add.disabled = pending or book[page].size()>=Battle.LIMITS[page]
		copy.disabled = add.disabled
	info.add_theme_color_override("font_color",Color("925015") if pending else MUTED)
	if pending:
		info.text = "Save or revert your changes before switching tools or entries."
	elif card:
		info.text = "Omega Ruby Rev 2 uses fixed slots. Add new entries in a standalone project."
	elif page=="type_chart":
		info.text = "Dual types multiply both matchups. A single immunity blocks damage from that type."
	else:
		info.text = "%d / %d %s   ·   Changes apply everywhere this entry is used." % [book[page].size(),Battle.LIMITS[page],page]

func _list() -> void:
	menu.clear()
	var term := search.text.strip_edges()
	for id in book[page]:
		var label: String = book[page][id].name
		if term and not label.containsn(term) and not id.containsn(term.trim_prefix("#")): continue
		var i := menu.add_item(("#"+id+"    " if id.is_valid_int() else "")+label)
		menu.set_item_metadata(i,id)
		menu.set_item_tooltip(i,label+"  /  "+id)
		if id==key: menu.select(i)
	if menu.item_count: menu.ensure_current_is_visible()

func _choose(index: int) -> void:
	if dirty():
		_list()
		return
	_load(menu.get_item_metadata(index))

func _load(id: String) -> void:
	if id!=key: rule_index = 0
	key = id
	adding = false
	duplicating = false
	row = book[page][key].duplicate(true)
	_list()
	_form()

func _new(duplicate_row: bool) -> void:
	if card or dirty() or book[page].size()>=Battle.LIMITS[page]: return
	adding = true
	duplicating = duplicate_row
	if duplicate_row:
		row.name += " Copy"
	else:
		match page:
			"abilities": row = Battle.ability("")
			"natures": row = {"name":"","up":"","down":""}
			"types": row = {"name":""}
	menu.deselect_all()
	_form()
	controls.Name.grab_focus()
	controls.Name.select_all()

func _form() -> void:
	advanced = null
	controls.clear()
	for child in form.get_children():
		form.remove_child(child)
		child.queue_free()
	var heading: String = "New "+SINGLE[page] if adding else "ID   "+key
	_label(form,heading,ACCENT,18).text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	var name_edit := LineEdit.new()
	name_edit.max_length = 16 if card else (100 if page=="abilities" else 20)
	name_edit.text = row.name
	name_edit.text_changed.connect(func(value): row.name=value; _changed())
	_field("Name",name_edit)
	match page:
		"abilities": _ability()
		"natures":
			var choices := {"":"Neutral"}
			choices.merge(Battle.STATS)
			for stat in ["up","down"]:
				_field("Raised  +10%" if stat=="up" else "Lowered  −10%",_options(choices,row[stat],func(value):
					row[stat] = value
					if value=="":
						row.up = ""
						row.down = ""
						_form()
					_changed()
				))
			_note("Choose two different stats. Selecting Neutral clears both modifiers. HP stays unchanged.")
			if card: _note("The stat changes apply when the game calculates stats. The original slot still determines flavor preferences.")
		"types":
			_note("Edit damage in Database → Type chart. Rows attack and columns defend.")
			if duplicating:
				_note("Copies all attacking and defending matchups from "+book.types[key].name+". You can edit them independently after saving.")
			elif adding:
				_note("New types start at 1× against every type, in both directions.")
			else:
				for value in [2.0,0.5,0.0]:
					var targets := PackedStringArray()
					for id in book.types:
						if book.chart[key].get(id,1)==value: targets.append(book.types[id].name)
					_note("Deals %s    %s" % [Chart.MARKS[Battle.MULTIPLIERS.find(value)],", ".join(targets) if targets else "—"])
			_note("Renaming keeps the original type ID and any built-in special rules. Type icons are separate artwork.")
	_changed()

func _note(value: String) -> void:
	var hint := _label(form,value)
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART

func _set_ability_view(selected: int) -> void:
	if advanced:
		if not advanced.sync():
			for tab in controls.values():
				if tab is Button and tab.toggle_mode: tab.set_pressed_no_signal(tab==controls["Advanced rules" if ability_view==1 else "Rule script"])
			info.text = advanced.error
			return
		rule_index = advanced.index
	ability_view = selected
	_form()

func _ability() -> void:
	if not card:
		var bar := _line(form)
		var tabs := ["Passive effect","Advanced rules","Rule script"]
		for i in tabs.size():
			var tab := _button(bar,tabs[i],_set_ability_view.bind(i))
			tab.size_flags_horizontal = SIZE_EXPAND_FILL
			tab.toggle_mode = true
			tab.button_pressed = i==ability_view
			tab.add_theme_color_override("font_pressed_color",ACCENT)
			controls[tabs[i]] = tab
		if ability_view:
			advanced = RuleEditor.new()
			form.add_child(advanced)
			advanced.open(self,ability_view,rule_index)
			return
	var edit := TextEdit.new()
	edit.text = row.description
	edit.wrap_mode = TextEdit.LINE_WRAPPING_BOUNDARY
	edit.custom_minimum_size.y = 100
	edit.text_changed.connect(func(): row.description=edit.text; _changed())
	_field("Description",edit)
	if card:
		_note("Edit the English name and description. The battle effect belongs to the original ability ID. Assign a different ID in Database → Pokémon to change a Pokémon’s ability.")
		return
	var effects := Battle.EFFECTS.duplicate()
	if not Battle.is_sun(plan.standalone): effects.erase("sun")
	_field("Effect",_options(effects,row.effect,func(effect):
		row.effect = effect
		var values := Battle.options(effect,book.types)
		row.argument = "" if values.is_empty() else values.keys()[0]
		_form()
	))
	var options := Battle.options(row.effect,book.types)
	if not options.is_empty():
		var caption: String = {"stat":"Stat","status":"Condition","sun":"Battle behavior"}.get(row.effect,"Type")
		_field(caption,_options(options,row.argument,func(value): row.argument=value; _changed()))
	if row.effect in ["boost","pinch","resist","stat"]:
		var amount := SpinBox.new()
		amount.min_value = 1
		amount.max_value = 100
		amount.update_on_text_changed = true
		amount.suffix = "%"
		amount.value = row.amount
		amount.value_changed.connect(func(value): row.amount=int(value); _changed())
		_field("Reduction" if row.effect=="resist" else "Increase",amount)
	_note("This passive works alongside %d advanced rules. Open Advanced rules to add triggers and effects. Assign the active slot in Database → Pokémon. The description is an editor note." % row.get("rules",[]).size())

func _grid() -> void:
	var bar := _line(self)
	var types := Battle.names(book.types)
	var first: String = types.keys()[0]
	chart = Chart.new()
	chart.book = book
	_label(bar,"Attack")
	var attack := _options(types,first,func(id): chart.select(id,chart.ids[chart.cell.x]))
	bar.add_child(attack)
	_label(bar,"Defense")
	var defense := _options(types,first,func(id): chart.select(chart.ids[chart.cell.y],id))
	bar.add_child(defense)
	for i in Battle.MULTIPLIERS.size():
		var b := _button(bar,Chart.MARKS[i],chart.set_multiplier.bind(Battle.MULTIPLIERS[i]))
		b.custom_minimum_size.x = 62
		b.toggle_mode = true
		b.pressed.connect(_mark_value)
		b.add_theme_color_override("font_pressed_color",ACCENT)
		controls[i] = b
	_label(self,"Select a cell and choose a multiplier above. Double-click or press Space to cycle. Arrow keys move the selection.")
	var pane := ScrollContainer.new()
	pane.size_flags_vertical = SIZE_EXPAND_FILL
	add_child(pane)
	pane.add_child(chart)
	chart.selected.connect(func(a,d):
		attack.select(chart.ids.find(a))
		defense.select(chart.ids.find(d))
		_mark_value()
	)
	chart.changed.connect(func(): _mark_value(); _changed())
	_mark_value()

func _mark_value() -> void:
	for i in Battle.MULTIPLIERS.size():
		controls[i].set_pressed_no_signal(Battle.MULTIPLIERS[i]==chart.multiplier(chart.cell))

func _revert() -> void:
	if chart:
		book = prior.duplicate(true)
		chart.book = book
		chart.queue_redraw()
		_mark_value()
		_changed()
	else:
		_load(key)

func _reset() -> void:
	if chart:
		for id in book.types:
			book.chart[id] = Battle.CHART.get(id,{}).duplicate(true)
		chart.queue_redraw()
		_mark_value()
		_changed()
	elif not adding and defaults[page].has(key):
		row = defaults[page][key].duplicate(true)
		_form()

func _new_id() -> String:
	if page=="natures": return str(book.natures.size())
	var stem := ""
	for ch in row.name.to_snake_case():
		if ch in "abcdefghijklmnopqrstuvwxyz0123456789_": stem += ch
	if not stem.is_valid_ascii_identifier(): stem = SINGLE[page]+"_"+stem
	stem = stem.left(100)
	var id := stem
	var index := 2
	while book[page].has(id):
		id = stem.left(92)+"_"+str(index)
		index += 1
	return id

func _save() -> bool:
	if advanced:
		if not advanced.sync():
			info.text = advanced.error
			return false
		rule_index = advanced.index
	var next := book.duplicate(true)
	var id := key
	if not chart:
		if adding:
			id = _new_id()
			if page=="types":
				next.chart[id] = {}
				if duplicating:
					next.chart[id] = next.chart[key].duplicate(true)
					for attacks in next.chart.values():
						if attacks.has(key): attacks[id] = attacks[key]
		next[page][id] = row.duplicate(true)
	var store := Store.new()
	var updated := plan.duplicate(true)
	if card:
		if Context.read_table("cartridge")!=plan:
			info.text = "The project changed externally. Reopen it before saving."
			return false
		updated = Battle.card_plan(card.tables,plan,next)
		if not store.save_card(updated):
			info.text = store.error
			return false
	else:
		updated.standalone.battle = next
		if not store.save_independent(updated,plan):
			info.text = store.error
			return false
	# Read back the same numeric representation used by the conflict check.
	plan = Context.read_table("cartridge" if card else "adventure")
	book = next
	prior = book.duplicate(true)
	if chart:
		chart.book = book
		_changed()
	else:
		search.clear()
		_load(id)
	if card: saved.emit(plan)
	info.text = "Saved changes to "+page.replace("_"," ")+"."
	return true
