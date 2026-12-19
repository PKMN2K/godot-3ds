extends VBoxContainer
## Standalone rule builder. All changes stay in BattleEditor's reversible draft.
const Rules = preload("ability_rules.gd")
const ACCENT := Color("00796d")
const WARNING := Color("925015")
var ui
var rules: Array
var index := 0
var controls := {}
var editor: CodeEdit
var error := ""
var status: Label
var template := ""
var blank: Dictionary = {}
var view := 0

func open(owner_ui, active: int, position: int) -> void:
	ui = owner_ui
	rules = ui.row.get("rules",[])
	index = clampi(position,0,maxi(0,rules.size()-1))
	view = active
	add_theme_constant_override("separation",10)
	refresh()

func _row() -> HBoxContainer:
	return ui._line(self)

func _note(value: String) -> Label:
	var label: Label = ui._label(self,value)
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	return label

func _button(parent: Node, title: String, callback: Callable, disabled := false) -> Button:
	var button: Button = ui._button(parent,title,callback)
	button.disabled = disabled
	return button

func _pick(parent: Node, values: Dictionary, current, callback: Callable, key: String) -> OptionButton:
	var item: OptionButton = ui._options(values,current,callback)
	parent.add_child(item)
	controls[key] = item
	return item

func _number(parent: Node, value, bounds: Array, callback: Callable, key: String) -> void:
	var spin := SpinBox.new()
	spin.min_value = bounds[0]
	spin.max_value = bounds[1]
	spin.value = value
	spin.update_on_text_changed = true
	spin.value_changed.connect(func(x): callback.call(int(x)); _changed())
	parent.add_child(spin)
	controls[key] = spin

func _changed() -> void:
	if view==1:
		error = Rules.validate(rules,ui.book.types)
		if status:
			status.text = error
			status.visible = not error.is_empty()
	if rules.is_empty(): ui.row.erase("rules")
	else: ui.row.rules = rules
	ui._changed()

func _redraw() -> void:
	_changed()
	refresh()

func refresh() -> void:
	controls.clear()
	editor = null
	status = null
	for child in get_children():
		remove_child(child)
		child.queue_free()
	if view==2:
		_script_view()
		return
	var tools := _row()
	var templates := {"":"Blank rule"}
	for label in Rules.PRESETS: templates[label] = label
	_pick(tools,templates,template,func(v): template=v,"preset")
	controls.add = _button(tools,"+ Add rule",_add,rules.size()>=Rules.MAX_RULES)
	ui._label(tools,"%d / %d rules" % [rules.size(),Rules.MAX_RULES],ACCENT)
	if rules.is_empty():
		_note("Choose a preset or start with a blank rule. Each rule rolls once, then runs its effects in order. The passive effect stays active.")
		_note("Try Intimidate to lower the opponent’s Attack on entry, or Quiet Steps to halve wild encounters.")
		return
	var line := _row()
	var items := {}
	for i in rules.size():
		items[i] = "%d   ·   %s" % [i+1,Rules.EVENTS[rules[i].event]]
	_pick(line,items,index,func(i): index=i; refresh(),"rule")
	controls.up = _button(line,"↑",_move.bind(rules,index,-1),index==0)
	controls.down = _button(line,"↓",_move.bind(rules,index,1),index==rules.size()-1)
	controls.copy = _button(line,"Copy rule",_copy,rules.size()>=Rules.MAX_RULES)
	controls.remove = _button(line,"Remove rule",_remove)
	var r: Dictionary = rules[index]
	var trigger := _row()
	ui._label(trigger,"When",ACCENT)
	_pick(trigger,Rules.EVENTS,r.event,_trigger,"event")
	if r.event=="threshold":
		_number(trigger,r.threshold,[1,99],func(v): r.threshold=v,"threshold")
		ui._label(trigger,"%")
	var chance := _row()
	ui._label(chance,"Chance %")
	_number(chance,r.chance,[1,100],func(v): r.chance=v,"chance")
	if r.event not in Rules.FIELD:
		_pick(chance,Rules.LIMITS,r.limit,func(v): r.limit=v; _changed(),"limit")
	else:
		ui._label(chance,"Active party leader only")
	for group in ["conditions","effects"]:
		var test: bool = group=="conditions"
		var bar := _row()
		ui._label(bar,group.capitalize(),ACCENT,18)
		if test:
			_pick(bar,{"all":"All must match","any":"Any may match"},r.match,func(v): r.match=v; _changed(),"match")
		else:
			ui._label(bar,"Run in order").size_flags_horizontal = SIZE_EXPAND_FILL
		controls["add_"+group] = _button(bar,"+ Condition" if test else "+ Effect",_append.bind(group),r[group].size()>=Rules.MAX_LINES)
		if test and r.conditions.is_empty(): _note("No conditions. The chance applies every time this event occurs.")
		for i in r[group].size(): _instruction(r,group,i)
	if r.event in ["before","outgoing","incoming","hit","hurt","ko"]:
		_note("Set Makes contact in Database → Moves. A move’s physical or special category is independent of contact.")
	if r.event=="wild":
		_note("The lead rolls once for the whole group. DexNav keeps the selected species. Level boosts skip hordes.")
	if r.event=="fishing":
		_note("Applies to the lead partner at the end of the wait. 200% doubles the bite chance, up to 100%.")
	if r.event=="encounter":
		_note("100% keeps the original encounter rate. 0% prevents encounters, and 200% doubles the rate.")
	status = _note(error)
	status.add_theme_color_override("font_color",WARNING)
	status.visible = not error.is_empty()

func _add() -> void:
	if rules.size()>=Rules.MAX_RULES: return
	var r := Rules.new_rule()
	if template:
		var result := Rules.parse(Rules.PRESETS[template],ui.book.types)
		if result.has("error"):
			ui.info.text = result.error
			return
		r = result.rules[0]
	if template.is_empty(): blank = r
	index = rules.size()
	rules.append(r)
	template = ""
	_redraw()

func _copy() -> void:
	if rules.size()>=Rules.MAX_RULES: return
	rules.insert(index+1,rules[index].duplicate(true))
	index += 1
	_redraw()

func _remove() -> void:
	rules.remove_at(index)
	index = maxi(0,mini(index,rules.size()-1))
	_redraw()

func _move(items: Array, i: int, delta: int) -> void:
	var item = items.pop_at(i)
	items.insert(i+delta,item)
	if is_same(items,rules): index = i+delta
	_redraw()

func _trigger(event: String) -> void:
	var r: Dictionary = rules[index]
	# Adapt the untouched default effect. Keep user-authored instructions
	# visible for correction if they cannot run on the new trigger.
	if is_same(r,blank) and r.effects==Rules.new_rule(r.event).effects:
		r.effects = Rules.new_rule(event).effects
	r.event = event
	if event in Rules.FIELD: r.limit = "every"
	if event!="threshold": r.threshold = 33
	_redraw()

func _append(group: String) -> void:
	var r: Dictionary = rules[index]
	var test: bool = group=="conditions"
	var op: String = Rules.allowed(r.event,test).keys()[0]
	r[group].append(Rules.instruction(op,test,ui.book.types,r.event))
	_redraw()

func _replace(group: String, i: int, op: String) -> void:
	var r: Dictionary = rules[index]
	r[group][i] = Rules.instruction(op,group=="conditions",ui.book.types,r.event)
	_redraw()

func _instruction(r: Dictionary, group: String, i: int) -> void:
	var test: bool = group=="conditions"
	var rows: Array = r[group]
	var tokens: Array = rows[i]
	var spec: Array = (Rules.TESTS if test else Rules.ACTIONS)[tokens[0]]
	var line := _row()
	line.add_theme_constant_override("separation",5)
	var key := group+str(i)
	var choices := Rules.allowed(r.event,test)
	if not choices.has(tokens[0]): choices[tokens[0]] = "⚠ "+spec[0]
	var op := _pick(line,choices,tokens[0],func(v): _replace(group,i,v),key)
	op.size_flags_stretch_ratio = 1.45
	for j in range(1,tokens.size()):
		var kind: String = spec[j]
		var field := key+"_"+str(j)
		if kind in Rules.NUMBERS:
			_number(line,tokens[j],Rules.NUMBERS[kind],func(v): tokens[j]=v,field)
		else:
			var values := Rules.options(kind,ui.book.types,r.event).duplicate()
			if not values.has(tokens[j]): values[tokens[j]] = "⚠ "+str(tokens[j])
			_pick(line,values,tokens[j],func(v): tokens[j]=v; _changed(),field)
	if not test and rows.size()>1:
		controls[key+"_up"] = _button(line,"↑",_move.bind(rows,i,-1),i==0)
		controls[key+"_down"] = _button(line,"↓",_move.bind(rows,i,1),i==rows.size()-1)
	controls[key+"_remove"] = _button(line,"×",func(): rows.remove_at(i); _redraw(),not test and rows.size()==1)
	controls[key+"_remove"].tooltip_text = "Remove this "+("condition" if test else "effect")

func _script_view() -> void:
	_note("One rule starts with on <event> <chance %> <limit> <all|any>. Add an HP percentage for threshold. Put if lines before do lines.")
	editor = CodeEdit.new()
	editor.gutters_draw_line_numbers = true
	editor.custom_minimum_size.y = 215
	editor.text = Rules.source(rules)
	editor.placeholder_text = Rules.PRESETS["Static Charge"]
	editor.wrap_mode = TextEdit.LINE_WRAPPING_BOUNDARY
	add_child(editor)
	status = _note("")
	editor.text_changed.connect(sync)
	_status()
	var help := _button(self,"Show command reference",_toggle_reference)
	controls.help = help
	var guide := _note(_reference())
	guide.visible = false
	controls.guide = guide

func _toggle_reference() -> void:
	controls.guide.visible = not controls.guide.visible
	controls.help.text = "Hide command reference" if controls.guide.visible else "Show command reference"

func _reference() -> String:
	var lines := PackedStringArray(["Triggers   "+"   ".join(Rules.EVENTS.keys()),"Limits   "+"   ".join(Rules.LIMITS.keys())])
	for group in ["if","do"]:
		var ops: Dictionary = Rules.TESTS if group=="if" else Rules.ACTIONS
		for op in ops: lines.append(group+" "+op+" "+" ".join(ops[op].slice(1))+"   ·   "+ops[op][0])
	for key in Rules.VALUES:
		lines.append(key+"   "+"   ".join(Rules.VALUES[key].keys()))
	lines.append("status   All health values except healthy")
	lines.append("type   "+"   ".join(ui.book.types.keys()))
	return "\n".join(lines)

func _status() -> void:
	status.text = error if error else "%d / %d rules   ·   Script valid. Save changes to keep these rules." % [rules.size(),Rules.MAX_RULES]
	status.add_theme_color_override("font_color",WARNING if error else ACCENT)

func sync() -> bool:
	if not editor: return error.is_empty()
	var result := Rules.parse(editor.text,ui.book.types)
	error = result.get("error","")
	if error.is_empty():
		rules = result.rules
		index = clampi(index,0,maxi(0,rules.size()-1))
		_changed()
	else:
		ui._changed()
	_status()
	return error.is_empty()
