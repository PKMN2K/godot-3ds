extends VBoxContainer
## One editor for gameplay data and a separate Pokédex, both backed by the same
## species keys. Authoring never writes to the selected game image.
signal saved(plan: Dictionary)
const Battle = preload("battle_data.gd")
const RegionalCard = preload("regional_card.gd")
const Forms = preload("regional_forms.gd")
const Rules = preload("pokemon_rules.gd")
const CardData = preload("pokemon_card.gd")
const Context = preload("context.gd")
const Store = preload("project_store.gd")
const Records = preload("res://addons/field_guide/records.gd")
const TEAL := Color("00796d")
const FAINT := Color("435e76")
const WARN := Color("96501a")
const PAGES := ["Stats & abilities","Growth & breeding","Level-up","TM / HM","Tutors","Egg moves","Evolutions","Cries","Regional Forms"]
var sound_image
var sound_path := ""
var card: CardData
var plan := {}
var dex := false
var store := Store.new()
var species := {}
var targets := {}
var map_data := {}
var locations := {}
var items := {}
var moves := {}
var source := ""
var adventure := {}
var battle := {}
var key := ""
var row := {}
var prior := {}
var adding := false
var section := 0
var menu := ItemList.new()
var search := LineEdit.new()
var header := Label.new()
var info := Label.new()
var save: Button
var revert: Button
var extra: Button
var tabs := HFlowContainer.new()
var pane := ScrollContainer.new()
var content := VBoxContainer.new()
var controls := {}
var total: Label
var chooser := ConfirmationDialog.new()
var query := LineEdit.new()
var choices := ItemList.new()
var pick_from := {}
var pick_action: Callable

func _label(parent: Control, value: String, tint := Color("163553"), size := 16) -> Label:
	var l := Label.new()
	l.text = value
	l.add_theme_font_size_override("font_size",size)
	l.add_theme_color_override("font_color",tint)
	parent.add_child(l)
	return l

func _note(parent: Control, value: String, tint := FAINT) -> Label:
	var l := _label(parent,value,tint,15)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.size_flags_horizontal = SIZE_EXPAND_FILL
	return l

func _line(parent: Control) -> HBoxContainer:
	var line := HBoxContainer.new()
	line.add_theme_constant_override("separation",8)
	parent.add_child(line)
	return line

func _panel(parent: Control) -> VBoxContainer:
	var p := PanelContainer.new()
	p.size_flags_horizontal = SIZE_EXPAND_FILL
	var style := preload("shell/console_theme.gd").panel()
	style.set_content_margin_all(12)
	p.add_theme_stylebox_override("panel",style)
	parent.add_child(p)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation",7)
	p.add_child(v)
	return v

func _button(parent: Control, title: String, fn: Callable) -> Button:
	var b := Button.new()
	b.text = title
	b.custom_minimum_size.y = 33
	b.pressed.connect(fn)
	parent.add_child(b)
	return b

func _field(parent: Control, caption: String, control: Control) -> void:
	var h := _line(parent)
	_label(h,caption,FAINT).custom_minimum_size.x = 142
	control.size_flags_horizontal = SIZE_EXPAND_FILL
	h.add_child(control)
	controls[caption] = control

func _number(value, low: int, high: int, fn: Callable) -> SpinBox:
	var b := SpinBox.new()
	b.min_value = low
	b.max_value = high
	b.value = value
	b.custom_minimum_size.x = 82
	b.update_on_text_changed = true
	b.value_changed.connect(func(n):
		fn.call(int(n))
		_changed()
	)
	return b

func _amount(parent: Control, label: String, field: String, low: int, high: int) -> void:
	_field(parent,label,_number(row[field],low,high,func(v): row[field]=v))

func _text_input(parent: Control, caption: String, field: String, limit: int) -> void:
	var edit := LineEdit.new()
	edit.max_length = limit
	edit.text = row[field]
	edit.text_changed.connect(func(v):
		row[field] = v
		_changed()
	)
	_field(parent,caption,edit)

func _enum(catalog: Dictionary, selected, fn: Callable) -> OptionButton:
	var select := OptionButton.new()
	select.fit_to_longest_item = false
	select.size_flags_horizontal = SIZE_EXPAND_FILL
	for opt in catalog:
		select.add_item(catalog[opt])
		var i := select.item_count-1
		select.set_item_metadata(i,opt)
		if opt==selected:
			select.select(i)
	select.item_selected.connect(func(i):
		fn.call(select.get_item_metadata(i))
		_changed()
	)
	return select

func _select(parent: Control, caption: String, field: String, catalog: Dictionary) -> void:
	_field(parent,caption,_enum(catalog,row[field],func(value): row[field]=value))

func _indices(data: Array, start := 0) -> Dictionary:
	var result := {}
	for i in range(start,data.size()):
		result[i] = data[i]
	return result

func _pick(title: String, catalog: Dictionary, current, fn: Callable) -> Button:
	var b := Button.new()
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	b.custom_minimum_size = Vector2(100,32)
	b.clip_text = true
	b.size_flags_horizontal = SIZE_EXPAND_FILL
	b.text = catalog.get(current,"Choose…")
	b.tooltip_text = "Search " + title.to_lower() + " by name or ID"
	b.pressed.connect(func():
		pick_from = catalog
		pick_action = func(id):
			b.text = catalog[id]
			fn.call(id)
			_changed()
		chooser.title = title
		query.clear()
		_filter_choices("")
		chooser.popup_centered(Vector2i(510,460))
		query.grab_focus()
	)
	return b

func _filter_choices(value: String) -> void:
	choices.clear()
	for id in pick_from:
		var title: String = pick_from[id]
		if value.is_empty() or title.containsn(value) or str(id)==value.trim_prefix("#"):
			var i := choices.add_item(title + ("  •  "+str(id) if card and id!="" else ""))
			choices.set_item_metadata(i,id)
	if choices.item_count:
		choices.select(0)
	chooser.get_ok_button().disabled = not choices.item_count

func _accept_choice() -> void:
	if not choices.get_selected_items().is_empty():
		chooser.hide()
		pick_action.call(choices.get_item_metadata(choices.get_selected_items()[0]))

func _ready() -> void:
	_build_panel()
	if card:
		_card_names()
		moves = card.tables.moves
		items = card.tables.items
	else:
		_load_local()
	key = str(species.keys()[0])
	_refresh_menu()
	_load(key)

func _card_names() -> void:
	battle = Battle.from_card(card.tables,plan)
	targets = card.tables.names.duplicate()
	for id in plan.get("pokemon",{}):
		if plan.pokemon[id].has("name"):
			targets[id] = plan.pokemon[id].name
	species = {}
	for id in card.species:
		if not card.forms.has(id):
			species[id] = targets[id]
		elif not dex:
			var form: Dictionary = plan.get("pokemon",{}).get(id,{}).get("regional",{})
			species[id] = targets[card.family(id,plan)]+"  ·  "+(str(form.origin) if form else card.species[id].get_slice("  ·  ",1))

func _build_panel() -> void:
	var main := _line(self)
	main.size_flags_vertical = SIZE_EXPAND_FILL
	var rail := _panel(main)
	rail.get_parent().custom_minimum_size.x = 252
	rail.get_parent().size_flags_horizontal = SIZE_FILL
	_label(rail,"Pokédex" if dex else "Pokémon",TEAL,21)
	search.placeholder_text = "Search name or number" if card else "Search name or ID"
	search.clear_button_enabled = true
	rail.add_child(search)
	search.text_changed.connect(func(_s): _refresh_menu())
	menu.size_flags_vertical = SIZE_EXPAND_FILL
	menu.allow_reselect = true
	rail.add_child(menu)
	menu.item_selected.connect(_choose)
	var body := VBoxContainer.new()
	body.size_flags_horizontal = SIZE_EXPAND_FILL
	main.add_child(body)
	var top := _line(body)
	header.size_flags_horizontal = SIZE_EXPAND_FILL
	header.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	header.add_theme_font_size_override("font_size",21)
	top.add_child(header)
	if card:
		extra = _button(top,"Reset to original",_reset)
	elif not dex:
		extra = _button(top,"Duplicate…",_duplicate)
	revert = _button(top,"Revert",func(): _load(key))
	save = _button(top,"Save entry" if dex else "Save Pokémon",_save)
	save.add_theme_color_override("font_color",TEAL)
	body.add_child(tabs)
	tabs.visible = not dex
	for i in PAGES.size():
		var b := _button(tabs,PAGES[i],_show_tab.bind(i))
		b.toggle_mode = true
	body.add_child(pane)
	pane.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	pane.size_flags_vertical = SIZE_EXPAND_FILL
	content.size_flags_horizontal = SIZE_EXPAND_FILL
	content.add_theme_constant_override("separation",8)
	pane.add_child(content)
	info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	info.add_theme_color_override("font_color",WARN)
	body.add_child(info)
	add_child(chooser)
	var holder := VBoxContainer.new()
	chooser.add_child(holder)
	query.placeholder_text = "Filter by name or ID"
	query.clear_button_enabled = true
	holder.add_child(query)
	choices.size_flags_vertical = SIZE_EXPAND_FILL
	holder.add_child(choices)
	query.text_changed.connect(_filter_choices)
	query.text_submitted.connect(func(_v): _accept_choice())
	choices.item_activated.connect(func(_i): _accept_choice())
	chooser.confirmed.connect(_accept_choice)
	chooser.ok_button_text = "Choose"

func _names(table: String) -> Dictionary:
	var result := {}
	var rows := Context.read_table(table)
	for id in rows:
		result[id] = rows[id].name
	return result

func _load_local() -> void:
	source = FileAccess.get_file_as_string(Context.table_path("species"))
	species = _names("species")
	targets = species
	map_data = Context.read_table("maps")
	locations = _names("maps")
	items = _names("items")
	moves = _names("moves")
	adventure = Context.read_table("adventure")
	battle = Battle.local(adventure,Context.read_table("species"))

func dirty() -> bool:
	return adding or row!=prior

func _changed() -> void:
	var changed := dirty()
	revert.disabled = not changed
	save.disabled = not changed
	if extra:
		extra.disabled = changed
	search.editable = not changed
	info.text = "Save or revert before choosing another Pokémon." if changed else ""
	if adding:
		info.text = "Enter a new name in Stats & abilities. A unique project ID will be made for you."
	if card and not dex and section==6:
		var problem := Rules.check_evolutions(key,row.evolutions,true,{},{},{})
		info.text = problem if problem else "Cartridge slots used   %d / 8" % Rules.native_paths(row.evolutions).size()
		if changed and not problem:
			info.text += "    •    Save or revert before switching."
	if not changed and not card:
		if dex:
			info.text = "Open the field guide with Y on the Party screen. Catch a species to unlock its entry."
		elif section==6:
			info.text = "The first matching path wins. Check the trigger before saving."
		elif section in [1,3,4,5]:
			info.text = "Growth and EV yield apply in battle. Breeding uses scripted events. Machines and tutors are saved for editing only."
		else:
			info.text = "Choose a nature and active ability for new partners. Edit their effects in Database."

func _refresh_menu() -> void:
	menu.clear()
	var q := search.text.strip_edges()
	for id in species:
		var num: String = card.family(id,plan) if card else id
		var prefix := "#%03d   " % int(num) if card else ""
		var name: String = species[id]
		var hint := q.trim_prefix("#")
		if card and hint.is_valid_int():
			hint = str(int(hint))
		if q and not name.containsn(q):
			if card and num!=hint:
				continue
			if not card and not num.containsn(hint):
				continue
		var i := menu.add_item(prefix+name)
		menu.set_item_metadata(i,id)
		menu.set_item_tooltip(i,name+"  /  "+str(id))
		if card and (plan.get("pokedex" if dex else "pokemon",{}).has(id) or (not dex and plan.species.has(id))):
			menu.set_item_custom_fg_color(i,TEAL)
		if id==key:
			menu.select(i)
	if menu.item_count:
		menu.ensure_current_is_visible()

func _choose(index: int) -> void:
	if dirty():
		menu.deselect_all()
		for i in menu.item_count:
			if menu.get_item_metadata(i)==key:
				menu.select(i)
		_changed()
		return
	_load(menu.get_item_metadata(index))

func _load(id: String) -> void:
	key = id
	adding = false
	if card:
		row = card.record(id,dex,plan)
	elif dex:
		row = {"height":100,"weight":100,"category":"","entry":"","alternate":"","color":0,"number":0}
		row.merge(adventure.standalone.get("pokedex",{}).get(id,{}),true)
	else:
		row = JSON.parse_string(source)[id]
		var evo := []
		if row.has("evolution"):
			evo.append([4,row.evolution.level,row.evolution.id])
			row.erase("evolution")
		row.merge({"ability2":"","hidden":"","ev":{"hp":0,"atk":0,"def":0,"spa":0,"spd":0,"spe":0},
			"wild":["","",""],"gender":127,"hatch":20,"friendship":70,"growth":0,"group1":1,"group2":1,
			"tm":[],"hm":[],"tutor":[],"egg":[],"evolutions":evo})
	prior = row.duplicate(true)
	var num: String = card.family(key,plan) if card else key
	header.text = ("#%03d   " % int(num) if card else "") + species[key]
	_show_tab(section)

func _reset() -> void:
	if card and not dirty():
		row = card.original(key,dex)
		_show_tab(section)
		if dirty():
			info.text = "Original values loaded. Save to apply the reset, or revert to keep the saved version."

func _duplicate() -> void:
	if dirty() or card or dex:
		return
	adding = true
	row.erase("regional")
	row.erase("offspring")
	row.name = row.name+" Copy"
	header.text = "New Pokémon"
	_show_tab(0)
	controls.Name.grab_focus()
	controls.Name.select_all()

func _new_id() -> String:
	var stem := ""
	for c in row.name.strip_edges().to_lower():
		if c in "abcdefghijklmnopqrstuvwxyz0123456789_":
			stem += c
	if not stem.is_valid_ascii_identifier():
		stem = "species_"+stem
	var result := stem
	var suffix := 2
	while species.has(result):
		result = stem+"_"+str(suffix)
		suffix += 1
	return result

func _save() -> bool:
	var selected := _new_id() if adding else key
	var problem := Rules.check_dex(row,card!=null) if dex else Rules.check_species(selected,row,card!=null,targets,moves,items,map_data,battle)
	if problem:
		info.text = problem
		return false
	if card:
		if Context.read_table("cartridge")!=plan:
			info.text = "The project changed outside this window. Reopen it before saving."
			return false
		var updated := card.with_record(plan,key,dex,row)
		if not store.save_card(updated):
			info.text = store.error
			return false
		plan = updated
		_card_names()
		saved.emit(plan)
	else:
		if dex:
			var cfg := adventure.duplicate(true)
			if not cfg.standalone.has("pokedex"):
				cfg.standalone.pokedex = {}
			cfg.standalone.pokedex[key] = row.duplicate(true)
			if not store.save_independent(cfg,adventure):
				info.text = store.error
				return false
		else:
			if adding and species.size()>=Forms.MAX_SPECIES:
				info.text = "A standalone game supports up to 1,200 species and form records."
				return false
			if not row.name.strip_edges() or (adding and species.values().has(row.name)):
				info.text = "Enter a new Pokémon name."
				return false
			var proposed: Dictionary = JSON.parse_string(source)
			proposed[selected] = row
			problem = Forms.validate(proposed,adventure.standalone.get("pokedex",{}),items)
			if problem:
				info.text = problem
				return false
			problem = Records.save("species",selected,JSON.stringify(row,"  ",false),source,adding)
			if problem:
				info.text = problem
				return false
		_load_local()
		if adding:
			search.clear()
	_load(selected)
	_refresh_menu()
	info.text = ("Pokédex entry saved for " if dex else "Pokémon data saved for ")+species[selected]+"."
	return true

func _show_tab(i: int, keep_scroll := false) -> void:
	section = i
	var previous := pane.scroll_vertical if keep_scroll else 0
	controls.clear()
	for child in content.get_children():
		content.remove_child(child)
		child.queue_free()
	for j in tabs.get_child_count():
		tabs.get_child(j).set_pressed_no_signal(i==j)
	if dex:
		_dex()
	else:
		match i:
			0: _profile()
			1: _growth()
			2: _learn()
			3: _compatibility(["tm","hm"])
			4: _compatibility(["tutor"])
			5: _egg()
			6: _evolutions()
			8: _forms()
			7:
				_label(content,"Cry   /   "+species.get(key,"New Pokémon"),TEAL,20)
				if card and key=="743":
					_note(content,"This form shares its cry with the base form. Select Keldeo to edit it.")
				elif adding or dirty():
					_note(content,"Save this Pokémon before assigning audio.")
				else:
					_note(content,"Preview, copy or import a cry. Change pitch, speed and volume without altering the original recording.")
					_button(content,"Edit cry…",func(): preload("audio_editor.gd").launch(self,"cry",key,sound_image,sound_path))
	pane.set_deferred("scroll_vertical",previous)
	_changed()

# Read only the selected numeric profile. Names, art and all project IDs stay local.
# EventFieldSkillSwimOn uses the National species number, not the local Dex order.
static func reference_surf_pace(number: int) -> int:
	return 3 if number == 319 else 0

static func reference_stats(path: String, number: int) -> Dictionary:
	if number<1 or number>721:
		return {"error":"Choose a National number from 1 to 721."}
	var source := FileAccess.open(path,FileAccess.READ)
	var image := preload("ctr_image.gd").new()
	if not source or not image._scan(source):
		return {"error":image.error if image.error else "Choose an accessible Omega Ruby Rev 2 image."}
	var raw: PackedByteArray = image._records
	var pos := number*80
	var stats := {"surf_pace":reference_surf_pace(number),"base":{},"ev":{},"types":[],"catch_rate":raw[pos+8],"yield":raw.decode_u16(pos+34),
		"friendship":raw[pos+20],"growth":raw[pos+21],"gender":raw[pos+18]}
	for i in 6:
		stats.base[Rules.STATS[i]]=raw[pos+i]
		stats.ev[Rules.STATS[i]]=(raw.decode_u16(pos+10)>>(2*i))&3
	for offset in [6,7]:
		var type := int(raw[pos+offset])
		if type>=Rules.TYPES.size(): return {"error":"Invalid species type."}
		if not stats.types.has(Rules.TYPES[type]): stats.types.append(Rules.TYPES[type])
	var problem := Rules.check_species(str(number),stats,false)
	return {"error":problem} if problem else stats

func _reference_dialog() -> void:
	var prompt := ConfirmationDialog.new()
	prompt.title="Copy battle stats from Omega Ruby"
	prompt.ok_button_text="Choose image…"
	var box := VBoxContainer.new()
	prompt.add_child(box)
	_label(box,"National number")
	var number := SpinBox.new()
	number.min_value=1
	number.max_value=721
	box.add_child(number)
	_label(box,"Replaces the six base stats, types, catch rate, growth, friendship,")
	_label(box,"gender ratio, EV yields, base experience and Surf pace in this draft.")
	_label(box,"Your name, moves, abilities, artwork and evolution paths stay in place.")
	prompt.confirmed.connect(func():
		number.apply()
		var index := int(number.value)
		var file := FileDialog.new()
		file.access=FileDialog.ACCESS_FILESYSTEM
		file.file_mode=FileDialog.FILE_MODE_OPEN_FILE
		file.add_filter("*.3ds,*.cci","Omega Ruby Rev 2")
		file.file_selected.connect(func(path):
			var stats := reference_stats(path,index)
			if stats.has("error"):
				info.text=stats.error
			else:
				row.merge(stats,true)
				_show_tab(0)
				info.text="Copied battle stats from #%03d. Review and save or revert."%index
			file.queue_free())
		file.canceled.connect(file.queue_free)
		add_child(file)
		file.popup_centered_ratio(0.75)
		prompt.queue_free())
	prompt.canceled.connect(prompt.queue_free)
	add_child(prompt)
	prompt.popup_centered()

func _profile() -> void:
	var h := _line(content)
	var stats := _panel(h)
	var summary := _line(stats)
	_label(summary,"Base stats",TEAL,18).size_flags_horizontal = SIZE_EXPAND_FILL
	total = _label(summary,"",Color("163553"),17)
	_total()
	if not card: _button(stats,"Copy Omega Ruby stats…",_reference_dialog)
	for i in [0,1,2,4,5,3]:
		var stat: String = Rules.STATS[i]
		_field(stats,Rules.LABELS[i],_number(row.base[stat],1,255,func(v):
			row.base[stat]=v
			_total()
		))
		var gauge := ProgressBar.new()
		gauge.max_value = 255
		gauge.value = row.base[stat]
		gauge.show_percentage = false
		gauge.custom_minimum_size.y = 5
		gauge.modulate = Color.WHITE
		stats.add_child(gauge)
		controls[Rules.LABELS[i]].value_changed.connect(func(n): gauge.value=n)
	var data := _panel(h)
	_label(data,"Identity",TEAL,18)
	if not card:
		data.add_child(preload("lua_editor.gd").button(row,"species",_changed))
	if row.has("name"):
		_text_input(data,"Name","name",12 if card else 48)
	var primary := Battle.names(battle.types)
	var secondary := {"":"None"}
	secondary.merge(primary)
	_field(data,"Primary type",_enum(primary,row.types[0],func(v): row.types[0]=v))
	_field(data,"Second type",_enum(secondary,row.types[1] if row.types.size()>1 else "",func(v):
		row.types.resize(1)
		if v!="":
			row.types.append(v)
	))
	_amount(data,"Catch rate","catch_rate",1,255)
	_amount(data,"Base experience","yield",1,9999)
	_label(data,"Abilities",TEAL,18)
	for field in ["ability","ability2","hidden"]:
		var title: String = {"ability":"Primary","ability2":"Secondary","hidden":"Hidden"}[field]
		var choices_for_slot := {} if card or field=="ability" else {"":"None"}
		choices_for_slot.merge(Battle.names(battle.abilities))
		_field(data,title,_pick(title+" ability",choices_for_slot,row[field],func(v): row[field]=v))
	if card:
		_note(data,"For a single regular ability, choose the same one in both regular slots.")
	else:
		_field(data,"Battle size",_enum(_indices(["Small","Medium","Large"]),int(row.get("battle_size",0)),func(v): row.battle_size=v))
		_note(data,"The largest active partner on each side determines camera framing. Set each form separately.")
		_field(data,"Surf pace",_enum(_indices(["Standard","Slow","Swift","Fast"]),int(row.get("surf_pace",0)),func(v): row.surf_pace=v))
		_note(data,"The lead partner sets your cruising speed on water. Push the Circle Pad gently to sneak.")
		_label(stats,"Mega Evolution",TEAL,18)
		for pair in [["mega","Battle form",targets],["stone","Held stone",items],["key_stone","Key item in Bag",items],["mega_move","Required move",moves]]:
			var prop: String=pair[0]
			var opts:={"":"None"}
			opts.merge(pair[2])
			if prop=="mega": opts.erase(key)
			_field(stats,pair[1],_pick(pair[1],opts,row.get(prop,""),func(v): row[prop]=v))
		_note(stats,"Choose a separate form and a held stone or required move. The key item is optional. Forms revert after battle.")
		var forms:={"":"None"}
		forms.merge(targets)
		forms.erase(key)
		_field(stats,"Relic Song form",_pick("Alternate form",forms,row.get("song_form",""),func(v): row.song_form=v))
		var slots := {0:"Primary",1:"Secondary",2:"Hidden",3:"Random regular"}
		_field(data,"Active slot",_enum(slots,int(row.get("ability_slot",0)),func(v): row.ability_slot=v))
		var natures := {"":"Random"}
		natures.merge(Battle.names(battle.natures))
		_field(data,"Nature",_pick("Nature",natures,row.get("nature","0"),func(v): row.nature=v))

func _total() -> void:
	total.text = "Total   %d" % int(row.base.values().reduce(func(a,b): return a+b,0))

func _growth() -> void:
	var h := _line(content)
	var data := _panel(h)
	_label(data,"Growth & breeding",TEAL,18)
	_select(data,"Growth rate","growth",_indices(Rules.GROWTH))
	_amount(data,"Base friendship","friendship",0,255)
	_select(data,"Gender ratio","gender",Rules.GENDER)
	_select(data,"Egg group 1","group1",_indices(Rules.GROUPS,1))
	_select(data,"Egg group 2","group2",_indices(Rules.GROUPS,1))
	_amount(data,"Hatch cycles","hatch",1,255)
	_label(data,"Wild held items",TEAL,18)
	if not card:
		_note(data,"Ordinary encounters use 50% common and 5% rare. Compound Eyes raises these to 60% and 20%. Matching slots guarantee the item. Special is reserved.")
	var available := {"":"None"}
	available.merge(items)
	for i in 3:
		_field(data,["Common","Rare","Special"][i],_pick("Wild held item",available,row.wild[i],func(v): row.wild[i]=v))
	var evs := _panel(h)
	_label(evs,"EV yield",TEAL,18)
	_note(evs,"Effort values awarded for defeating this Pokémon. Each stat can award 0–3 points.")
	for i in [0,1,2,4,5,3]:
		var stat: String = Rules.STATS[i]
		_field(evs,Rules.LABELS[i],_number(row.ev[stat],0,3,func(v): row.ev[stat]=v))
	_note(evs,"Use the same egg group twice for a single group. Choose Undiscovered for Pokémon that cannot breed.")

func _remove(values: Array, index: int) -> void:
	values.remove_at(index)
	_show_tab(section,true)

func _shift(values: Array, index: int, amount: int) -> void:
	var entry = values.pop_at(index)
	values.insert(index+amount,entry)
	_show_tab(section,true)

func _order(parent: Control, values: Array, i: int) -> void:
	_button(parent,"↑",_shift.bind(values,i,-1)).disabled = i==0
	_button(parent,"↓",_shift.bind(values,i,1)).disabled = i==values.size()-1

func _add_row(list: Array, item) -> void:
	list.append(item)
	_show_tab(section)
	pane.set_deferred("scroll_vertical",99999)

func _learn() -> void:
	var v := _panel(content)
	var bar := _line(v)
	_label(bar,"Level-up moves  ·  %d / 64" % row.learn.size(),TEAL,18).size_flags_horizontal = SIZE_EXPAND_FILL
	_button(bar,"Sort by level",_sort_levels)
	_button(bar,"+ Add move",func(): _add_row(row.learn,[row.learn.back()[0],moves.keys()[0]])).disabled = row.learn.size()>=64
	_note(v,"Start at level 1. Use the arrows to order moves learned at the same level.")
	for i in row.learn.size():
		var pair: Array = row.learn[i]
		var h := _line(v)
		_label(h,"Level",FAINT)
		h.add_child(_number(pair[0],1,100,func(n): pair[0]=n))
		h.add_child(_pick("Move",moves,pair[1],func(id): pair[1]=id))
		_order(h,row.learn,i)
		_button(h,"Remove",_remove.bind(row.learn,i)).disabled = row.learn.size()==1

func _sort_levels() -> void:
	var ordered := []
	for level in range(1,101):
		for pair in row.learn:
			if pair[0]==level:
				ordered.append(pair)
	row.learn = ordered
	_show_tab(section,true)

func _compatibility(groups: Array) -> void:
	var v := _panel(content)
	var h := _line(v)
	var filter := LineEdit.new()
	filter.size_flags_horizontal = SIZE_EXPAND_FILL
	filter.placeholder_text = "Filter by move or machine"
	filter.clear_button_enabled = true
	h.add_child(filter)
	var only := CheckButton.new()
	only.text = "Compatible only"
	h.add_child(only)
	var grid := GridContainer.new()
	grid.columns = 3
	grid.add_theme_constant_override("h_separation",10)
	v.add_child(grid)
	var refresh := func():
		for cell in grid.get_children():
			cell.visible = (not only.button_pressed or cell.button_pressed) and cell.text.containsn(filter.text.strip_edges())
	filter.text_changed.connect(func(_v): refresh.call())
	only.toggled.connect(func(_on): refresh.call())
	for field in groups:
		var ids: Array = CardData.MOVES[field] if card else moves.keys()
		for i in ids.size():
			var id = i if card else ids[i]
			var label: String = moves[str(ids[i])]
			var prefix := ""
			if field!="tutor":
				prefix = ("%s%02d   " % [field.to_upper(),i+1]) if card else field.to_upper()+"   "
			var box := CheckBox.new()
			box.size_flags_horizontal = SIZE_EXPAND_FILL
			box.clip_text = true
			box.text = prefix+label
			box.tooltip_text = box.text
			box.button_pressed = row[field].has(id)
			grid.add_child(box)
			box.toggled.connect(func(on):
				var selected: Array = row[field]
				if on:
					selected.append(id)
				else:
					selected.erase(id)
				selected.sort()
				_changed()
				refresh.call()
			)
			controls[box.text] = box

func _egg() -> void:
	var v := _panel(content)
	if card and card.forms.has(key):
		var base: String = row.get("regional",{}).get("base",card.forms[key])
		_label(v,"Shared with "+targets[base],TEAL,18)
		_note(v,"Select the base species to change these egg moves.")
		for id in card.record(base,false,plan).egg:
			_label(v,moves[id])
		return
	var bar := _line(v)
	_label(bar,"Egg moves  ·  %d" % row.egg.size(),TEAL,18).size_flags_horizontal = SIZE_EXPAND_FILL
	var available := moves.duplicate()
	for id in row.egg:
		available.erase(id)
	if not available.is_empty() and row.egg.size()<64:
		var add := _pick("Add egg move",available,null,func(id): _add_row(row.egg,id))
		add.text = "+ Add egg move"
		add.size_flags_horizontal = SIZE_SHRINK_END
		add.custom_minimum_size.x = 170
		bar.add_child(add)
	_note(v,"Moves inherited through breeding. Set egg moves on the species that hatches.")
	for i in row.egg.size():
		var h := _line(v)
		var options := available.duplicate()
		options[row.egg[i]] = moves[row.egg[i]]
		h.add_child(_pick("Egg move",options,row.egg[i],func(id):
			row.egg[i]=id
			_show_tab(section,true)
		))
		_order(h,row.egg,i)
		_button(h,"Remove",_remove.bind(row.egg,i))

func _methods(current := 0) -> Dictionary:
	var methods := {}
	for m in Rules.METHODS:
		if card and m>34 and m not in Rules.CART_EXTRA:
			continue
		if not card and m in Rules.CART_ONLY and m!=current:
			continue
		methods[m] = "Trade substitute (item)" if card and m==47 else Rules.METHODS[m][0]
	return methods

func _initial(method: int):
	match Rules.argument(method):
		"item": return "cord" if method==47 and items.has("cord") else items.keys()[0]
		"move": return moves.keys()[0]
		"species": return targets.keys()[0]
		"type": return 0
		"level": return 16
		"beauty": return 170
		"map": return locations.keys()[0]
		"weather","wins","reputation": return 1
		"uses": return [moves.keys()[0],5]
		"stat": return [1,50]
		"objective","flag":
			var ids := Rules.events(map_data,method==46).keys()
			return "" if ids.is_empty() else ids[0]
		"custom": return [0,"",0,[[4,16],[50,0]]]
	return 0

func _change_method(path: Array, method: int) -> void:
	var different := Rules.argument(method)!=Rules.argument(int(path[0]))
	path[0] = method
	if different or method==47:
		path[1] = _initial(method)
	_show_tab(section,true)

func _requirement(v: Control, path: Array) -> void:
	var method := int(path[0])
	var kind := Rules.argument(method)
	var set_arg := func(value): path[1]=value
	match kind:
		"item","move","species","map":
			var values: Dictionary = {"move":moves,"item":items,"species":targets,"map":locations}[kind]
			_field(v,"Required "+kind,_pick("Required "+kind,values,path[1],set_arg))
		"level","beauty","wins","reputation":
			var limit: int = {"level":100,"beauty":255,"wins":65535,"reputation":512}[kind]
			_field(v,kind.capitalize(),_number(path[1],1,limit,set_arg))
		"type":
			var types := {}
			for id in battle.types:
				var index := Rules.TYPES.find(id)
				types[index if index>=0 else id] = battle.types[id].name
			_field(v,"Party type" if method==39 else "Move type",_enum(types,path[1],set_arg))
		"weather":
			_field(v,"Weather",_enum(_indices(Rules.WEATHER),path[1],set_arg))
			_note(v,"Set each map’s weather in World → Maps & terrain. This is a map setting, without visual effects.")
		"stat":
			_field(v,"Stat",_enum(_indices(Rules.FIELD_NAMES),path[1][0],func(n): path[1][0]=n))
			_field(v,"At least",_number(path[1][1],1,999,func(n): path[1][1]=n))
		"uses":
			_field(v,"Move",_pick("Move",moves,path[1][0],func(n): path[1][0]=n))
			_field(v,"Times used",_number(path[1][1],1,65535,func(n): path[1][1]=n))
		"objective","flag":
			var choices_for_event := Rules.events(map_data,method==46)
			if choices_for_event.is_empty():
				_note(v,"Add a talk event from the Events menu first." if method==46 else "Add a trainer or pickup from the Events menu first.",WARN)
			else:
				_field(v,"Event",_pick("Event",choices_for_event,path[1],set_arg))
		"custom":
			_custom(v,path[1])
	match method:
		44: _note(v,"Earn one point for each different trainer defeated.")
		45: _note(v,"The objective completes when you beat the selected trainer or collect the selected pickup.")
		46: _note(v,"Speaking to the selected character or reading the sign sets this flag.")
		47: _note(v,"Choose an existing usable evolution item as the trade substitute. This does not add an item to Omega Ruby." if card else "Use the chosen item from the Bag on your lead partner. It is consumed on success.")
	if not card and method in Rules.CART_ONLY:
		_note(v,"This older method needs the cartridge game. Choose a standalone method before building.",WARN)

func _custom(v: Control, rule: Array) -> void:
	var triggers := {0:"Level up",2:"Use an item"} if card else _indices(Rules.TRIGGERS)
	_field(v,"Check when",_enum(triggers,rule[0],func(trigger):
		rule[0] = trigger
		rule[1] = items.keys()[0] if trigger==2 else ""
		if card:
			rule[3] = [[51,0]] if trigger==2 else [[4,16]]
		_show_tab(section,true)
	))
	if rule[0]==2:
		_field(v,"Use this item",_pick("Item",items,rule[1],func(i): rule[1]=i))
	_field(v,"Require",_enum({0:"All conditions",1:"Any condition"},rule[2],func(n): rule[2]=n))
	var opts := {}
	if card:
		for k in ([51,52] if rule[0]==2 else Rules.CART_CLAUSES):
			opts[k] = Rules.CLAUSES.get(k,Rules.METHODS.get(k,[""])[0])
		_note(v,"Each alternative takes a cartridge slot. All supports level + time, level + gender, friendship + time or held item + time.")
	else:
		opts = Rules.CLAUSES.duplicate()
	var list: Array = rule[3]
	for i in list.size():
		var clause: Array = list[i]
		var h := _line(v)
		_label(h,"Condition %d" % (i+1),TEAL)
		var selector := _enum(opts,clause[0],func(kind):
			clause[0] = kind
			clause[1] = _initial(kind)
			_show_tab(section,true)
		)
		h.add_child(selector)
		controls["Condition "+str(i+1)] = selector
		_button(h,"Remove",_remove.bind(list,i)).disabled = list.size()==1
		_requirement(v,clause)
	var next := 0
	for k in opts:
		if not list.any(func(c): return int(c[0])==k):
			next = k
			break
	var extra := _button(v,"+ Add condition",func(): _add_row(list,[next,_initial(next)]))
	extra.disabled = list.size()>=8 or not next

func _add_evolution() -> void:
	for id in targets:
		if id!=key:
			_add_row(row.evolutions,[4,16,id])
			return

func _evolutions() -> void:
	var top := _line(content)
	_label(top,"Evolution paths  ·  %d / 8" % row.evolutions.size(),TEAL,18).size_flags_horizontal = SIZE_EXPAND_FILL
	_button(top,"+ Add evolution",_add_evolution).disabled = row.evolutions.size()>=8 or targets.size()<2
	var parents := []
	if card:
		for id in species:
			var edits: Dictionary = plan.get("pokemon",{}).get(id,{})
			if edits.has("evolutions"):
				for path in edits.evolutions:
					if path[2]==key and not parents.has(species[id]):
						parents.append(species[id])
			else:
				var raw: PackedByteArray = card.tables.evolutions[id]
				for p in range(0,48,6):
					if raw.decode_u16(p+4)==int(key) and not parents.has(species[id]):
						parents.append(species[id])
	else:
		var existing: Dictionary = JSON.parse_string(source)
		for id in existing:
			if existing[id].get("evolution",{}).get("id")==key:
				parents.append(species[id])
			for path in existing[id].get("evolutions",[]):
				if path[2]==key and not parents.has(species[id]):
					parents.append(species[id])
	if not parents.is_empty() and not adding:
		_note(content,"Evolves from   •   "+", ".join(parents),TEAL)
	_note(content,"Each row is a possible evolution. Choose the target and method, then set its requirement. The order matters when several conditions match.")
	if not row.evolutions.size():
		_note(_panel(content),"No evolution paths yet. Add a path to select a target." if targets.size()>1 else "Create another species before adding a path.")
	for i in row.evolutions.size():
		var path: Array = row.evolutions[i]
		var v := _panel(content)
		var h := _line(v)
		_label(h,str(i+1),TEAL)
		h.add_child(_pick("Evolves into",targets,path[2],func(id): path[2]=id))
		var method := _enum(_methods(int(path[0])),path[0],func(id): _change_method(path,id))
		controls["Method "+str(i+1)] = method
		method.custom_minimum_size.x = 233
		h.add_child(method)
		_order(h,row.evolutions,i)
		_button(h,"Remove",_remove.bind(row.evolutions,i))
		_requirement(v,path)
		if int(path[0]) in [1,2,3,16,19,20,21,22,25,26,27,29,35,36,37,38,39,43]:
			_note(v,"This evolution takes place on level-up when the condition is met.")
		if int(path[0]) in [40,41,42,44]:
			_note(v,"Checked after a victory. Only the winning lead evolves.")
		if int(path[0]) in [7,12,13,14,28,30,34]:
			_note(v,"This method uses special game rules. Test it in the target game.",WARN)

func _dex() -> void:
	var h := _line(content)
	var left := _panel(h)
	_label(left,"Pokédex details",TEAL,18)
	if not card:
		var base_id := Forms.family(key,JSON.parse_string(source))
		if base_id==key:
			_amount(left,"Regional no.","number",0,9999)
		else:
			var number: int = adventure.standalone.get("pokedex",{}).get(base_id,{}).get("number",0)
			_note(left,"Shares the Pokédex number of "+species[base_id]+(" (#%03d)" % number if number else ""))
	_text_input(left,"Classification","category",32)
	_select(left,"Color","color",_indices(Rules.COLORS))
	_amount(left,"Height (cm)","height",1,65535)
	var weight := SpinBox.new()
	weight.step = 0.1
	weight.min_value = 0.1
	weight.max_value = 6553.5
	weight.value = float(row.weight)/10.0
	weight.update_on_text_changed = true
	weight.value_changed.connect(func(n):
		row.weight = roundi(n*10.0)
		_changed()
	)
	_field(left,"Weight (kg)",weight)
	var metrics := _note(left,"")
	var measure := func(_n):
		var inches := roundi(float(row.height)/2.54)
		metrics.text = "%d ft %d in    •    %.1f lb" % [floori(inches/12.0),inches%12,float(row.weight)*0.220462262]
	measure.call(0)
	controls["Height (cm)"].value_changed.connect(measure)
	weight.value_changed.connect(measure)
	if card:
		_note(left,"Weight can affect battles. The two text fields update the English Pokédex. Check line breaks on the 3DS screen.")
	else:
		_note(left,"Edit a shared number on the base species. 0 leaves it outside the regional list.")
	var text := _panel(h)
	for field in ["entry","alternate"]:
		var label := "Entry" if field=="entry" else "Alternate entry"
		_label(text,label,TEAL,18)
		var edit := TextEdit.new()
		edit.wrap_mode = TextEdit.LINE_WRAPPING_BOUNDARY
		edit.custom_minimum_size.y = 132
		edit.text = row[field]
		text.add_child(edit)
		edit.text_changed.connect(func():
			row[field] = edit.text
			_changed()
		)
		controls[label] = edit

func _forms() -> void:
	var box := _panel(content)
	_label(box,"Permanent forms",TEAL,18)
	if card:
		_card_forms(box)
		return
	var rows: Dictionary = JSON.parse_string(source)
	if not row.has("regional"):
		_note(box,"Create a form with its own artwork, cry, types, stats and moves. Choose it by name for encounters, trainer teams or evolution targets.")
		var children := []
		for id in rows:
			if rows[id].get("regional",{}).get("base")==key:
				children.append(id)
				_label(box,"%02d   %s   •   %s" % [rows[id].regional.index,species[id],rows[id].regional.origin])
		if not adding and not dirty():
			_button(box,"Create regional form…",func():
				if dirty(): return
				var used := children.map(func(id): return int(rows[id].regional.index))
				var index := 1
				while index in used: index+=1
				if index>31:
					info.text = "All 31 form numbers are assigned."
					return
				adding = true
				row.name = row.name.left(32)+" Form "+str(index)
				row.regional = {"base":key,"index":index,"origin":""}
				for field in ["mega","stone","key_stone","mega_move","song_form","offspring"]:
					row.erase(field)
				row.evolutions = []
				header.text = "New regional form"
				_show_tab(8)
			)
		if children.is_empty():
			var bases := {}
			for id in rows:
				if id!=key and not rows[id].has("regional"): bases[id]=species[id]
			_field(box,"Link to base",_pick("Base species",bases,"",func(id):
				row.regional={"base":id,"index":1,"origin":""}
				_show_tab(8)))
	else:
		_label(box,"Base species   •   "+species.get(row.regional.base,"Missing"),FAINT)
		_text_input(box,"Form name","name",48)
		_field(box,"Form number",_number(row.regional.index,1,31,func(v): row.regional.index=v))
		_origin(box,row.regional)
		_note(box,"The base supplies the Pokédex number. Set this form’s own evolution paths and assign its model and cry after saving.")
		_button(box,"Unlink from base",func():
			row.erase("regional")
			_show_tab(8))
	var breeding := _panel(content)
	_label(breeding,"Form inheritance",TEAL,18)
	_note(breeding,"The hatchling defaults to this form. For an evolved parent choose the first stage. An optional held item keeps a regional hatchling in its form. Without the item it hatches as the base.")
	var offspring := {"":"Same as parent"}
	offspring.merge(species)
	_field(breeding,"Hatchling",_pick("Hatchling",offspring,row.get("offspring",{}).get("child",""),func(id):
		if id=="": row.erase("offspring")
		else: row.offspring={"child":id,"item":""}
		_show_tab(8)))
	if row.has("offspring") and rows.get(row.offspring.child,{}).has("regional"):
		var held := {"":"No item needed"}
		held.merge(items)
		_field(breeding,"Required item",_pick("Inheritance item",held,row.offspring.item,func(id): row.offspring.item=id))

func _origin(box: Control, form: Dictionary) -> void:
	var edit := LineEdit.new()
	edit.text = form.origin
	edit.max_length = 24
	edit.placeholder_text = "Region or local habitat"
	edit.text_changed.connect(func(value):
		form.origin = value
		_changed())
	_field(box,"Origin",edit)

func _card_forms(box: Control) -> void:
	var slot := int(key)
	var donor := RegionalCard.owner(slot)
	if not donor:
		_note(box,"Choose a permanent slot below. The source image has a fixed number of personal records. Mega and temporary forms are excluded.")
		for id in card.forms:
			if RegionalCard.owner(int(id)):
				_button(box,"#"+id+"    "+species[id],func():
					if not dirty():
						_load(id)
						_refresh_menu()).disabled=dirty()
		return
	var native := str(donor)
	var index := RegionalCard.variant(slot)
	_note(box,"Original slot %d   •   %s   •   Form %d" % [slot,targets[native],index])
	if not row.has("regional"):
		_button(box,"Use this slot as a permanent form",func():
			row.regional = {"base":native,"index":index,"origin":"","model":"","wild":[],"trainer":[]}
			_show_tab(8))
		return
	var form: Dictionary = row.regional
	if index==RegionalCard.GROUPS[donor][1]:
		var available := {native:targets[native]}
		for id in targets:
			if card.raw[int(id)*80+32]==1: available[id]=targets[id]
		_field(box,"Base species",_pick("Base species",available,form.base,func(id):
			form.base=id
			form.index=index if id==native else 1
			_show_tab(8)))
	else:
		_label(box,"Base species   •   "+targets[native])
	_origin(box,form)
	var models := {"":"Original slot model"}
	models.merge(targets)
	_field(box,"Battle model",_pick("Model and motions",models,form.model,func(id): form.model=id))
	if form.base!=native:
		_note(box,"This retires the original form in the build. Update existing encounters and teams that refer to it. Choose a base without gender variants. Use a fresh save.",WARN)
		_button(box,"Copy base profile and moves",func():
			row = card.record(form.base,false,plan)
			row.erase("egg")
			row.erase("name")
			row.regional = form
			_show_tab(8))
	_note(box,"The native species name, Pokédex, breeding and egg moves belong to the base. Origin labels are for the editor. Use the other tabs for this record’s stats, abilities, moves, evolutions and cry.")
	_button(box,"Remove regional link and placements",func():
		row.erase("regional")
		_show_tab(8))
	for field in ["wild","trainer"]:
		var wild: bool = field=="wild"
		var placements := _panel(content)
		var list: Array = form[field]
		var title := "Wild encounters" if wild else "Trainer teams"
		_label(placements,title,TEAL,18)
		if wild:
			_note(placements,"Choose an occupied slot. Grass 1–12, tall grass 13–24, swarm 25–27, Surf 28–32, Rock Smash 33–37, rods 38–46, hordes 47–61.")
		else:
			_note(placements,"Use an existing party position. Level, items and explicit moves stay unchanged.")
		for i in list.size():
			var pair: Array = list[i]
			var h := _line(placements)
			_label(h,"Zone" if wild else "Trainer")
			h.add_child(_number(pair[0],0 if wild else 1,1019 if wild else 949,func(v): pair[0]=v))
			_label(h,"Slot")
			h.add_child(_number(pair[1],1,61 if wild else 6,func(v): pair[1]=v))
			_button(h,"Remove",_remove.bind(list,i))
		_button(placements,"+ Add placement",_add_row.bind(list,[0 if wild else 1,1]))
