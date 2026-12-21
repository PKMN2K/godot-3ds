extends ScrollContainer
## Form changes update the database editor's pending record. Its existing
## validator and conflict checks still handle saves.
const Context = preload("context.gd")
const Profiles = preload("move_profiles.gd")
const FieldRules = preload("res://mte/field_rules.gd")
const Records = preload("res://addons/field_guide/records.gd")
signal changed(content: String)
var row := {}
var table := ""
var grid := GridContainer.new()
var inputs := {}

func _ready() -> void:
	add_child(grid)
	grid.columns = 2
	grid.size_flags_horizontal = SIZE_EXPAND_FILL
	grid.add_theme_constant_override("h_separation",18)
	grid.add_theme_constant_override("v_separation",8)

func _changed() -> void:
	changed.emit(JSON.stringify(row,"  ",false))

func _add(caption: String, control: Control) -> void:
	var label := Label.new()
	label.text = caption
	label.custom_minimum_size.x = 172
	grid.add_child(label)
	control.size_flags_horizontal = SIZE_EXPAND_FILL
	grid.add_child(control)
	inputs[caption] = control

func _text(caption: String, key: String) -> void:
	var input := LineEdit.new()
	input.text = row[key]
	input.text_changed.connect(func(value):
		row[key] = value
		_changed()
	)
	_add(caption,input)

func _number(target, key, low: int, high: int, fallback := 0) -> SpinBox:
	var input := SpinBox.new()
	input.min_value = low
	input.max_value = high
	input.value = target.get(key,fallback) if target is Dictionary else target[key]
	input.update_on_text_changed = true
	input.value_changed.connect(func(value):
		target[key] = int(value)
		_changed()
	)
	return input

func _pick(options: Dictionary, current: String, update: Callable) -> OptionButton:
	var input := OptionButton.new()
	input.fit_to_longest_item = false
	input.size_flags_horizontal = SIZE_EXPAND_FILL
	for key in options:
		input.add_item(options[key])
		input.set_item_metadata(input.item_count-1,key)
		if key == current:
			input.select(input.item_count-1)
	input.item_selected.connect(func(i):
		update.call(input.get_item_metadata(i))
		_changed()
	)
	return input

func _enum(caption: String, key: String, values: Array) -> void:
	var choices := {}
	for value in values:
		choices[value] = value.capitalize()
	_add(caption,_pick(choices,row[key],func(value): row[key] = value))

func _types() -> void:
	var single := {}
	for type in Records.TYPES:
		single[type] = type.capitalize()
	_add("Primary type",_pick(single,row.types[0],func(value): row.types[0] = value))
	var extra := {"":"None"}
	extra.merge(single)
	_add("Secondary type",_pick(extra,row.types[1] if row.types.size()>1 else "",func(value):
		row.types.resize(1)
		if value:
			row.types.append(value)
	))

func _list(party: bool) -> void:
	var choices := {}
	var records := Context.read_table("species" if party else "moves")
	for key in records:
		choices[key] = records[key].name+"  /  "+key
	if party:
		choices["counter"] = "Next species after starter"
	var rows: Array = row.party if party else row.learn
	for i in rows.size():
		var line := HBoxContainer.new()
		var member = rows[i]
		var key = "id" if party else 1
		line.add_child(_pick(choices,member[key],func(value): member[key] = value))
		var level := Label.new()
		level.text = " Level "
		line.add_child(level)
		line.add_child(_number(member,"level" if party else 0,1,100))
		var remove := Button.new()
		remove.text = "Remove"
		remove.disabled = rows.size() <= 1
		line.add_child(remove)
		remove.pressed.connect(_remove.bind(rows,i))
		_add(("Party member " if party else "Move ")+str(i+1),line)
		if party and Context.read_table("adventure").has("standalone"):
			var held:={"":"None"}
			var catalog:=Context.read_table("items")
			for id in catalog: held[id]=catalog[id].name
			_add("Held item",_pick(held,member.get("held",""),func(v): member.held=v))
	var add := Button.new()
	add.text = "Add party member" if party else "Add learned move"
	add.disabled = rows.size() >= (6 if party else 64)
	add.pressed.connect(_append.bind(rows,party,records.keys()[0]))
	_add("Team" if party else "Level-up moves",add)

func _remove(rows: Array, i: int) -> void:
	rows.remove_at(i)
	_changed()
	_draw_fields.call_deferred()

func _append(rows: Array, party: bool, first: String) -> void:
	if party:
		rows.append({"id":first,"level":5})
	else:
		rows.append([rows.back()[0],first])
	_changed()
	_draw_fields.call_deferred()

func edit(id: String, record: Dictionary) -> void:
	table = id
	row = record
	scroll_vertical = 0
	_draw_fields()

func _effect(value: String) -> void:
	row.effect=value
	for key in ["amount","ball","held","cure","element","z_signature"]: row.erase(key)
	_draw_fields.call_deferred()

func _move_effect(value: String) -> void:
	row.skill=value
	if value!="normal":
		for k in ["serial","routine","hits","flinch","critical","ailment","flags","changes","sure","aim"]: row.erase(k)
	if value in ["guard","recover","rain","sun","sand","hail","toxic"]:
		row.category="status"
		row.power=0
		row.priority=4 if value=="guard" else 0
	elif value in ["crit","mercy","barrage"] and row.category=="status":
		row.category="physical"
		row.power=40
	if row.category!="status": row.erase("z_bonus")
	_draw_fields.call_deferred()

func _trainer_tactics() -> void:
	var options := {"":"Automatic"}
	options.merge(Profiles.TrainerAI)
	var current := str(int(row.ai)) if row.has("ai") else ""
	var style := _pick(options,current,func(value):
		if value=="": row.erase("ai")
		else: row.ai=int(value)
	)
	style.tooltip_text="Basic avoids wasted moves. Strong weighs damage and knockouts. Expert considers effects and HP. Doubles add partner targeting."
	_add("Trainer AI",style)
	var remedies := {"":"None"}
	var items := Context.read_table("items")
	for id in items:
		if items[id].effect in ["heal","cure"]: remedies[id]=items[id].name
	var bag: Array = row.get("bag",[])
	for i in 4:
		var button := _pick(remedies,bag[i] if i<bag.size() else "",func(id):
			while bag.size()<=i: bag.append("")
			bag[i]=id
			while not bag.is_empty() and bag.back()=="": bag.pop_back()
			if bag.is_empty(): row.erase("bag")
			else: row.bag=bag
		)
		button.tooltip_text="Available with %d or fewer partners left. Each slot is used once per battle. HP medicine activates at 25%% HP or below." % [6,4,2,1][i]
		_add("Bag slot %d"%[i+1],button)

func _draw_fields() -> void:
	for child in grid.get_children():
		child.free()
	inputs.clear()
	_text("Name","name")
	match table:
		"species":
			_types()
			_text("Ability","ability")
			var names := {"hp":"HP","atk":"Attack","def":"Defense","spa":"Special attack","spd":"Special defense","spe":"Speed"}
			for key in names:
				_add(names[key],_number(row.base,key,1,255))
			_add("Catch rate",_number(row,"catch_rate",1,255))
			_add("Experience yield",_number(row,"yield",1,9999))
			_list(false)
		"moves":
			var battle := preload("battle_data.gd")
			var data := battle.local(Context.read_table("adventure"),Context.read_table("species"))
			_add("Type",_pick(battle.names(data.types),row.type,func(v): row.type=v))
			_add("Category",_pick({"physical":"Physical","special":"Special","status":"Status"},row.category,func(v):
				row.category=v
				if v!="status": row.erase("z_bonus")
				_draw_fields.call_deferred()
			))
			if Context.read_table("adventure").has("standalone"):
				var contact := CheckBox.new()
				contact.text = "Makes contact"
				contact.button_pressed = row.get("contact",false)
				contact.toggled.connect(func(enabled):
					if enabled: row.contact = true
					else: row.erase("contact")
					_changed()
				)
				_add("Contact",contact)
				_add("Move effect",_pick(FieldRules.SKILLS,row.get("skill","normal"),_move_effect))
				var routines:={}
				for num in Profiles.Defaults:
					routines[str(num)]=Profiles.Defaults[num]
				var current:=str(int(row.get("routine",0)))
				if not routines.has(current): routines[current]="Imported rule "+current
				_add("Special rule",_pick(routines,current,func(v):
					row.routine=int(v)
					row.skill="normal"
					row.erase("serial")
					_draw_fields.call_deferred()
				))
				var aims:={"auto":"Automatic"}
				aims.merge(Profiles.Targets)
				_add("Target",_pick(aims,row.get("aim","auto"),func(v):
					if v=="auto": row.erase("aim")
					else: row.aim=v
				))
				if row.category=="status":
					var options := {"-1":"No Z-Move"}
					var bonuses := preload("z_moves.gd").BONUS
					for index in bonuses: options[str(index)]=bonuses[index]
					_add("Z bonus",_pick(options,str(int(row.get("z_bonus",-1))),func(v):
						if v=="-1": row.erase("z_bonus")
						else: row.z_bonus=int(v)
					))
				else:
					_add("Z-Power",_number(row,"z_power",0,255))
				_add("Flinch (%)",_number(row,"flinch",0,100))
				var hits:={"0":"Once","34":"Twice","51":"Three hits","82":"Two to five","102":"Healthy party members"}
				_add("Strikes",_pick(hits,str(int(row.get("hits",0))),func(v): row.hits=int(v)))
				_add("Critical stage",_number(row,"critical",0,6))
				var sure:=CheckBox.new()
				sure.text="Skip accuracy check"
				sure.button_pressed=row.get("sure",false)
				sure.toggled.connect(func(enabled):
					row.sure=enabled
					_changed()
				)
				_add("Accuracy rule",sure)
				var stats := {"":"None","atk":"Attack","def":"Defense","spa":"Sp. Attack","spd":"Sp. Defense","spe":"Speed","accuracy":"Accuracy","evasion":"Evasion"}
				_add("Stat change",_pick(stats,row.get("stage",""),func(v):
					if v=="":
						row.erase("stage")
						row.erase("change")
					else:
						row.stage=v
						if not row.has("change"): row.change=-1
					_draw_fields.call_deferred()
				))
				if row.has("stage"): _add("Stages",_number(row,"change",-6,6,-1))
				_add("Stat / status target",_pick({"foe":"Opponent","user":"User"},"user" if row.get("self",false) else "foe",func(v): row.self=v=="user"))
				for key in ["drain","recoil"]:
					var amount := SpinBox.new()
					amount.max_value=100
					amount.value=roundf(100.0*row.get(key,0.0))
					amount.value_changed.connect(func(v):
						row[key]=v/100.0
						_changed()
					)
					_add(key.capitalize()+" (%)",amount)
			_add("Power",_number(row,"power",0,999))
			_add("Accuracy",_number(row,"accuracy",1,100))
			_add("PP",_number(row,"pp",1,100))
			_add("Priority",_number(row,"priority",-7,7))
			var effects := {"":"None","sleep":"Sleep","paralysis":"Paralysis","freeze":"Freeze","burn":"Burn","poison":"Poison"}
			_add("Condition",_pick(effects,row.get("status",""),func(value):
				if value == "":
					row.erase("status")
				else:
					row.status = value
			))
			_add("Effect chance (%)",_number(row,"chance",1,100,100))
		"trainers":
			if Context.read_table("adventure").has("standalone"):
				var pairs:=CheckBox.new()
				pairs.text="Double battle"
				pairs.button_pressed=row.get("double",false)
				pairs.toggled.connect(func(v):
					row.double=v
					_changed()
				)
				_add("Format",pairs)
				_trainer_tactics()
			_add("Reward",_number(row,"reward",0,999999))
			_text("Before battle","before")
			_text("After battle","after")
			_list(true)
		"items":
			_text("Description","description")
			if Context.read_table("adventure").has("standalone"):
				var kinds := FieldRules.ITEMS.duplicate()
				var held_kinds := FieldRules.HELD.duplicate()
				if not preload("battle_data.gd").is_sun(Context.read_table("adventure").standalone):
					kinds.erase("orb")
					held_kinds.erase("memory")
				_add("Effect",_pick(kinds,row.effect,_effect))
				match row.effect:
					"catch": _add("Capture rule",_pick(FieldRules.BALLS,row.get("ball","normal"),func(v): row.ball=v))
					"heal": _add("HP restored",_number(row,"amount",1,999,20))
					"revive": _add("HP restored (%)",_number(row,"amount",1,100,50))
					"repel": _add("Steps",_number(row,"amount",1,999,100))
					"cure": _add("Condition cured",_pick(FieldRules.CURES,row.get("cure","any"),func(v): row.cure=v))
					"hold":
						_add("Held effect",_pick(held_kinds,row.get("held","none"),func(v):
							row.held=v
							row.erase("z_signature")
							_draw_fields.call_deferred()
						))
						if row.get("held")=="z_crystal":
							var signatures := preload("z_moves.gd").choices("Use held type")
							_add("Signature Z",_pick(signatures,row.get("z_signature",""),func(v):
								row.z_signature=v
								if v!="": row.erase("element")
								_draw_fields.call_deferred()
							))
						var elements:={"":"None"}
						for element in preload("battle_data.gd").current_types(): elements[element]=element.capitalize()
						if row.get("z_signature","")=="": _add("Held type",_pick(elements,row.get("element",""),func(v): row.element=v))
			else:
				_enum("Effect","effect",["heal","catch","hold"])
			_add("Price",_number(row,"price",0,999999))
