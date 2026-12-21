@tool
extends ConfirmationDialog
## One editor for ordered global sections and optional record scripts.
const Program = preload("lua_program.gd")
const HINTS := {
	"maps":"map_enter, map_leave, step and field_move • ctx.map, ctx.x, ctx.y and ctx.kind",
	"events":"event • ctx.kind, ctx.message and ctx.index • Return 0 to skip the built-in action.",
	"encounters":"encounter • ctx.species and ctx.level • Return the first wild level (1–100).",
	"moves":"move • ctx.id, ctx.species and ctx.side • Return power (0–999).",
	"types":"move • Runs after the move script. Return power (0–999).",
	"items":"item_use, item_buy and item_pickup • ctx.id is the item ID.",
	"trainers":"trainer_start and trainer_win • ctx.id is the trainer ID.",
	"species":"Battle and field hooks, caught and evolved • ctx.id is the species ID.",
	"abilities":"Battle and field hooks • Return damage for outgoing or incoming, or a rate for fishing_rate or encounter_rate.",
	"natures":"Battle and field hooks • Runs after species and ability scripts.",
	"door":"Return text using ctx.message, ctx.map, ctx.index, ctx.x and ctx.y. ctx.kind is \"door\" or \"sign\".",
	"globals":"Loaded in order on New Game and Continue. Define shared functions or register handlers with mte.on.",
	"card":"Shared functions for native 3DS sign and doorway templates. Runs in Studio only when adding a scripted message."
}
const EXAMPLES := {
	"globals":'function award_once(slot, amount)\n    if mte.get(slot) == 0 then\n        mte.add_money(amount)\n        mte.set(slot, 1)\n    end\nend\n\nmte.on("new_game", function(ctx)\n    mte.say("Your journey begins!")\nend)',
	"card":'function greeting(place)\n    return "Welcome to " .. place .. "!"\nend',
	"door":'return "Welcome to " .. ctx.message .. "!"',
	"maps":'if ctx.hook == "map_enter" then\n    mte.say("Welcome!")\nend',
	"events":'if mte.get(1) == 0 then\n    mte.add_money(100)\n    mte.set(1, 1)\n    mte.say("Received 100 coins.")\nend',
	"encounters":"return ctx.level + 2",
	"moves":"if ctx.side == 0 then return ctx.value + 5 end",
	"types":"return ctx.value + 5",
	"trainers":'if ctx.hook == "trainer_win" then mte.add_money(100) end',
	"items":'if ctx.hook == "item_use" then mte.set(2, mte.get(2) + 1) end',
	"species":'if ctx.hook == "caught" then mte.say("A new companion!") end',
	"abilities":'if ctx.hook == "incoming" then return ctx.value // 2 end',
	"natures":'if ctx.hook == "outgoing" then return ctx.value + 1 end'
}

var sections: Array = []
var list := ItemList.new()
var title_edit := LineEdit.new()
var enabled := CheckBox.new()
var code := CodeEdit.new()
var status := Label.new()
var section := -1
var scope := ""
var commit: Callable
var switching := false
var multiple := false

static func button(row: Dictionary, kind: String, changed: Callable, compact := false) -> Button:
	var b := Button.new()
	var refresh := func():
		var used := not str(row.get("lua","")).is_empty()
		b.text = ("Lua •" if used else "Lua") if compact else ("Edit Lua script…  •" if used else "Add Lua script…")
		b.tooltip_text = HINTS[kind]
	refresh.call()
	b.pressed.connect(func():
		var popup := new()
		popup.open(b,kind,[{"code":row.get("lua",""),"enabled":true,"name":kind}],func(rows: Array) -> String:
			var value: String = rows[0].code
			if value.strip_edges(): row.lua = value
			else: row.erase("lua")
			refresh.call()
			changed.call()
			return ""
		)
	)
	return b

static func global_scripts(owner_ui, data: Dictionary, card: bool) -> void:
	var popup := new()
	popup.open(owner_ui,"card" if card else "globals",data.get("lua_globals",[]),func(rows: Array) -> String:
		var before = data.get("lua_globals")
		if rows: data.lua_globals = rows
		else: data.erase("lua_globals")
		if owner_ui._save(): return ""
		if before==null: data.erase("lua_globals")
		else: data.lua_globals = before
		return owner_ui.status.text
	)

func _button(parent: Node, caption: String, fn: Callable) -> void:
	var b := Button.new()
	b.text = caption
	b.pressed.connect(fn)
	parent.add_child(b)

func _hint(body: Node, text: String) -> void:
	var l := Label.new()
	l.text = text
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	body.add_child(l)

func open(parent: Node, kind: String, rows: Array, save: Callable) -> void:
	scope = kind
	commit = save
	sections = rows.duplicate(true)
	multiple = kind in ["globals","card"]
	title = "Global Scripts   /   Lua 5.4" if multiple else (("Native message" if kind=="door" else kind.capitalize())+"   /   Lua script")
	ok_button_text = "Save global scripts" if multiple else ("Save template" if kind=="door" else "Apply to draft")
	dialog_hide_on_ok = false
	unresizable = false
	exclusive = true
	parent.add_child(self)
	var body := VBoxContainer.new()
	add_child(body)
	var split := HBoxContainer.new()
	split.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_child(split)
	if multiple:
		var side := VBoxContainer.new()
		side.custom_minimum_size.x = 202
		split.add_child(side)
		_button(side,"+  Add script",_add)
		list.size_flags_vertical = Control.SIZE_EXPAND_FILL
		list.item_selected.connect(_select)
		side.add_child(list)
		var actions := HBoxContainer.new()
		side.add_child(actions)
		_button(actions,"Up",_move.bind(-1))
		_button(actions,"Down",_move.bind(1))
		_button(actions,"Remove",_remove)
	else:
		for control in [list,title_edit,enabled]:
			control.hide()
			body.add_child(control)
	var main := VBoxContainer.new()
	main.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	split.add_child(main)
	if multiple:
		var header := HBoxContainer.new()
		main.add_child(header)
		title_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		title_edit.max_length = 64
		header.add_child(title_edit)
		enabled.text = "Enabled"
		header.add_child(enabled)
		title_edit.text_changed.connect(_update)
		enabled.toggled.connect(_update)
	_hint(main,HINTS[kind])
	code.gutters_draw_line_numbers = true
	code.size_flags_vertical = Control.SIZE_EXPAND_FILL
	code.indent_automatic = true
	code.placeholder_text = "Write Lua here or insert an example."
	code.add_theme_color_override("font_color",Color("19364f"))
	code.add_theme_color_override("background_color",Color("f8fcff"))
	code.add_theme_color_override("caret_color",Color("073852"))
	code.add_theme_color_override("line_number_color",Color("496278"))
	var colors := CodeHighlighter.new()
	colors.number_color = Color("095996")
	colors.symbol_color = Color("345472")
	colors.function_color = Color("18457d")
	colors.member_variable_color = Color("006959")
	for keyword in "and break do else elseif end false for function goto if in local nil not or repeat return then true until while".split(" "):
		colors.add_keyword_color(keyword,Color("7238a6"))
	for token in ["ctx","mte","math","string"]:
		colors.add_keyword_color(token,Color("006959"))
	colors.add_color_region("--","",Color("527865"),true)
	for quote in ['"',"'"]: colors.add_color_region(quote,quote,Color("98461c"))
	code.syntax_highlighter = colors
	main.add_child(code)
	code.text_changed.connect(_update)
	var bar := HBoxContainer.new()
	main.add_child(bar)
	_button(bar,"Check syntax",_check)
	_button(bar,"Insert example",_example)
	if not multiple: _button(bar,"Clear",func(): code.clear(); _update())
	if kind in ["abilities","natures","species"]:
		_hint(main,"enter · leave · before_move · outgoing · incoming · hit · hurt · ko · threshold · status · turn_end · weather · terrain · field_enter · field_step · encounter_rate · fishing_rate · wild_traits")
	if kind=="globals":
		_hint(main,"mte.on events   /   new_game · continue_game · map_enter · map_leave · step · event · encounter · field_move · trainer_start · trainer_win · move · caught · evolved · item_use · item_buy · item_pickup · all ability hooks")
	if kind not in ["card","door"]:
		_hint(main,"ctx.hook · ctx.value · ctx.map    /    mte.get(slot) · set(slot, n) · money() · add_money(n) · count(id) · give(id, n) · won(id) · say(text)")
	status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	body.add_child(status)
	confirmed.connect(_apply)
	visibility_changed.connect(func():
		if not visible: queue_free()
	)
	if sections: _refresh(0)
	else: _add()
	popup_centered_clamped(Vector2i(940 if multiple else 760,570),0.92)

func _caption(i: int) -> String:
	return ("%02d  "%[i+1])+sections[i].name+("" if sections[i].enabled else "  (off)")

func _refresh(i: int) -> void:
	list.clear()
	for n in sections.size(): list.add_item(_caption(n))
	_select(i)

func _select(i: int) -> void:
	switching = true
	section = i
	if i>=0: list.select(i)
	code.editable = i>=0
	title_edit.editable = i>=0
	enabled.disabled = i<0
	code.text = sections[i].code if i>=0 else ""
	code.clear_undo_history()
	title_edit.text = sections[i].name if i>=0 else ""
	enabled.button_pressed = i>=0 and sections[i].enabled
	status.text = "Save the parent tool after applying this script." if not multiple else "Enabled scripts run from top to bottom."
	if scope=="door": status.text = "Save the template, then choose Add message to generate the native script."
	switching = false

func _update(_v = null) -> void:
	if switching or section<0: return
	var row: Dictionary = sections[section]
	row.name = title_edit.text
	row.enabled = enabled.button_pressed
	row.code = code.text
	list.set_item_text(section,_caption(section))
	status.text = "%d / 16,384 UTF-8 bytes"%code.text.to_utf8_buffer().size()

func _add() -> void:
	if sections.size()>=64:
		status.text = "Up to 64 scripts per project."
		return
	var n := sections.size()+1
	while sections.any(func(r): return r.name=="Script "+str(n)): n+=1
	sections.append({"name":"Script "+str(n),"enabled":true,"code":""})
	_refresh(sections.size()-1)

func _move(delta: int) -> void:
	if section<0 or section+delta<0 or section+delta>=sections.size(): return
	sections.insert(section+delta,sections.pop_at(section))
	_refresh(section+delta)

func _remove() -> void:
	if section<0: return
	sections.remove_at(section)
	_refresh(mini(section,sections.size()-1))

func _example() -> void:
	if section<0: return
	code.insert_text_at_caret(EXAMPLES[scope]+"\n")
	_update()
	code.grab_focus()

func _check() -> void:
	if section<0: return
	var issue := Program.check_code(code.text)
	status.text = issue if issue else "Lua syntax OK. Game functions are resolved when the script runs."

func _apply() -> void:
	_update()
	var program := Program.new()
	program.globals({"lua_globals":sections})
	program.encode()
	var issue := program.check()
	if not issue: issue = commit.call(sections)
	if issue:
		status.text = issue
		return
	hide()
