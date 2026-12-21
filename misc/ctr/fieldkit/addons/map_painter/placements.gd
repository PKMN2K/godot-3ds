@tool
extends Node
const Context = preload("res://mte/context.gd")
## Forms edit a temporary copy. The painter applies one undo step for the whole
## change, even when a two-way exit touches two maps.

signal applied(id: String, changes: Dictionary)

const Profiles = preload("res://mte/move_profiles.gd")
const FieldRules = preload("res://mte/field_rules.gd")
const Document = preload("document.gd")
const KINDS := {
	"talk": "Sign or character", "heal": "Healing station", "shop": "Shopkeeper",
	"pickup": "Item pickup", "storage": "Storage terminal", "trainer": "Trainer",
	"warp": "Map exit", "script": "Scripted event"
}
const ACTORS := {
	"guide": "Guide", "trainer": "Scout", "rival": "Rival", "nurse": "Nurse",
	"shop": "Merchant", "hero": "Player"
}
const SIGHT := {"South": [0, 1], "West": [-1, 0], "North": [0, -1], "East": [1, 0]}

var _maps: Dictionary
var _id: String
var _index: int
var _event: Dictionary
var _dialog: ConfirmationDialog
var _body: VBoxContainer
var _form: GridContainer
var _notice: Label
var _fields: Dictionary
var _rows: Array
var _scripted_encounters := false
var _catalog: Dictionary
var _scale := 1.0


func place(maps: Dictionary, id: String, at: Vector2i, kind: String, existing_index: int = -1) -> void:
	if not maps.has(id) or existing_index < -1 or existing_index >= maps[id].events.size():
		return
	_index = existing_index
	if _index >= 0:
		_event = maps[id].events[_index].duplicate(true)
		kind = _event.kind
	else:
		_event = {"kind": kind, "at": [at.x + 0.5, at.y + 0.5]}
		if kind == "warp":
			_event.zone = _cell(at)
	_begin(maps, id, KINDS.get(kind, "Event"))
	var edit := _index >= 0
	_dialog.ok_button_text = "Apply changes" if edit else "Place event"
	if edit:
		_dialog.add_button("Delete event…", true, "delete")
		_dialog.custom_action.connect(_ask_delete)
	_hint("%s   •   X %s   Z %s" % [maps[id].get("name", id), _event.at[0], _event.at[1]])
	_grid(2)
	match kind:
		"talk", "heal":
			_actor_picker("" if kind == "talk" else "nurse")
			var speaker := LineEdit.new()
			speaker.text = _event.get("name", "Sign" if kind == "talk" else "Nurse")
			_field("name", "Display name", speaker)
			if not edit:
				_fields.actor.item_selected.connect(_suggest_name)
			var dialog := TextEdit.new()
			dialog.custom_minimum_size.y = 112 * _scale
			dialog.wrap_mode = TextEdit.LINE_WRAPPING_BOUNDARY
			dialog.placeholder_text = "What should the player read?"
			dialog.text = _event.get("text", "" if kind == "talk" else "Your party is fully rested!")
			_field("text", "Dialog", dialog)
			if kind == "heal":
				_hint("Restores the whole party before showing the message.")
		"pickup":
			_catalog = _table("items")
			_field("item", "Item", _picker(_catalog, _event.get("item", "")))
			_field("count", "Quantity", _number(_event.get("count", 1), 1, 999999))
			_hint("Each pickup can be collected once per save.")
		"trainer":
			_trainer_fields()
		"warp":
			_warp_fields()
		"shop":
			_actor_picker("shop")
			_hint("Opens the shop. Change prices in the Items table in Field Guide.")
		"storage":
			_hint("Players can deposit and withdraw partners here.")
		_:
			_hint("This event has custom behavior. Use Field Guide to edit its script.")
			_dialog.get_ok_button().hide()
	if _table("adventure").has("standalone") and kind!="script":
		_field("layer","Event layer",_picker({"auto":"Follow tile","deck":"Ground or deck","water":"Water","both":"Both levels"},_event.get("layer","auto")))
		if kind=="heal":
			var checkpoint := CheckBox.new()
			checkpoint.text = "Return here after a loss"
			checkpoint.button_pressed = _event.get("checkpoint",true)
			_field("checkpoint","Recovery",checkpoint)
		_field("lua","Lua script",preload("res://mte/lua_editor.gd").button(_event,"events",func(): pass))
	_show(_save_event)


func encounters(maps: Dictionary, id: String) -> void:
	if not maps.has(id):
		return
	_begin(maps, id, "Wild encounters")
	_dialog.ok_button_text = "Apply encounters"
	_catalog = _table("species")
	_hint("%s   •   Wild encounters" % maps[id].get("name", id))
	if _adaptive():
		_hint("Mixed land encounters reserve %d%% for hordes. Each rod has its own table." % _horde_rate())
	else:
		_hint("Each habitat and rod has its own weights. Add a row for each rod you want available here.")
	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(804, 240) * _scale
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_body.add_child(scroll)
	_scripted_encounters = _table("adventure").has("standalone")
	_grid(10, scroll)
	for heading in ["Species", "Habitat", "Format", "Last slot", "Min Lv", "Max Lv", "Weight", "Chance", "", ""]:
		_form.add_child(_label(heading))
	for row in maps[id].get("encounters", []):
		_add_row(row if row is Dictionary else {})
	var add := Button.new()
	add.text = "+ Add species"
	add.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	add.pressed.connect(_add_row)
	var tools := HBoxContainer.new()
	_body.add_child(tools)
	tools.add_child(add)
	var weights := Button.new()
	weights.text = "Apply Gen 6 weights"
	weights.tooltip_text = "Set weights in row order for complete tables only. Land uses 12 rows, Surf 5, rods and separate hordes 3."
	weights.pressed.connect(_apply_weights)
	tools.add_child(weights)
	_chances()
	_show(_save_rows)


func _begin(maps: Dictionary, id: String, title: String) -> void:
	if is_instance_valid(_dialog):
		_dialog.hide()
		_dialog.queue_free()
	_maps = maps
	_id = id
	_fields = {}
	_rows = []
	_scale = EditorInterface.get_editor_scale() if Engine.is_editor_hint() else 1.0
	_dialog = ConfirmationDialog.new()
	_dialog.title = title
	_dialog.dialog_hide_on_ok = false
	_dialog.exclusive = true
	_dialog.unresizable = false
	add_child(_dialog)
	_body = VBoxContainer.new()
	_body.custom_minimum_size.x = 454 * _scale
	_body.add_theme_constant_override("separation", roundi(10 * _scale))
	_dialog.add_child(_body)


func _show(callback: Callable) -> void:
	_notice = _hint("")
	_notice.add_theme_color_override("font_color", Color("a53624") if not Engine.is_editor_hint() else Color("ff996e"))
	_notice.custom_minimum_size.y = _notice.get_line_height()
	_dialog.confirmed.connect(callback)
	_dialog.popup_centered()


func _grid(columns: int, parent: Control = null) -> void:
	_form = GridContainer.new()
	_form.columns = columns
	_form.add_theme_constant_override("h_separation", roundi(10 * _scale))
	_form.add_theme_constant_override("v_separation", roundi(7 * _scale))
	_form.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	(parent if parent else _body).add_child(_form)


func _label(text: String) -> Label:
	var label := Label.new()
	label.text = text
	return label


func _hint(text: String) -> Label:
	var label := _label(text)
	# Avoid computing a popup's minimum height at an initial width of zero.
	label.custom_minimum_size.x = _body.custom_minimum_size.x
	label.size.x = label.custom_minimum_size.x
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_body.add_child(label)
	return label


func _field(key: String, caption: String, input: Control) -> void:
	_fields[key] = input
	_form.add_child(_label(caption))
	input.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_form.add_child(input)


func _table(name_id: String) -> Dictionary:
	var data = Context.read_table(name_id)
	return data if data is Dictionary else {}


func _picker(options: Dictionary, selected: String) -> OptionButton:
	var button := OptionButton.new()
	button.fit_to_longest_item = false
	button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	button.custom_minimum_size.x = 148 * _scale
	for key in options:
		var entry = options[key]
		var text: String = entry.get("name", key) if entry is Dictionary else str(entry)
		button.add_item(text)
		var i := button.item_count - 1
		button.set_item_metadata(i, key)
		button.set_item_tooltip(i, key)
		if key == selected:
			button.select(i)
	if not selected.is_empty() and not options.has(selected):
		button.add_item("Unknown • " + selected)
		button.select(button.item_count - 1)
		button.set_item_metadata(button.selected, selected)
	return button


func _value(button: OptionButton) -> String:
	return button.get_item_metadata(button.selected) if button.selected >= 0 else ""


func _number(value: float, low: float, high: float, step := 1.0) -> SpinBox:
	var spin := SpinBox.new()
	spin.custom_minimum_size.x = 80 * _scale
	spin.min_value = low
	spin.max_value = high
	spin.step = step
	spin.value = value
	return spin


func _actor_picker(default_id: String) -> void:
	var choices := {}
	if _event.kind == "talk":
		choices[""] = "Sign"
	elif _index >= 0 and not _event.has("actor"):
		choices[""] = "Existing prop"
	choices.merge(ACTORS)
	if not Context.root.is_empty():
		var data: Dictionary = Context.read_table("adventure").get("standalone",{})
		for id in data.get("characters",{}):
			if data.assets.has("actor:"+id):
				choices[id] = data.characters[id]
	var actor: String = _event.get("actor", default_id if _index < 0 else "")
	if not choices.has(actor):
		choices[actor] = actor
	_field("actor", "Appearance", _picker(choices, actor))


func _suggest_name(index: int) -> void:
	if _fields.name.text == "Sign" or _fields.name.text in ACTORS.values() or _fields.name.text in Context.read_table("adventure").get("standalone",{}).get("characters",{}).values():
		_fields.name.text = _fields.actor.get_item_text(index)


func _trainer_fields() -> void:
	_catalog = _table("trainers")
	var selected: String = _event.get("id", "")
	if _index < 0:
		for key in _catalog:
			if not _has_id(_maps[_id], key):
				selected = key
				break
	_field("trainer", "Trainer", _picker(_catalog, selected))
	_actor_picker("rival" if selected == "rival" else "trainer")
	var directions := {"Talk only": "Talk only"}
	var facing := "Talk only"
	for direction in SIGHT:
		directions[direction] = direction
		if _point(_event.get("sight", [0, 1] if _index < 0 else [0, 0])) == _point(SIGHT[direction]):
			facing = direction
	if _event.has("sight") and facing == "Talk only":
		directions["Custom"] = "Keep custom direction"
		facing = "Custom"
	_field("direction", "Faces", _picker(directions, facing))
	var standalone := not Context.root.is_empty() and Context.read_table("adventure").has("standalone")
	_field("range", "Sight in tiles", _number(_event.get("range", 4), 1 if standalone else 0.1, 256 if standalone else 999, 1 if standalone else 0.1))
	_fields.direction.item_selected.connect(_direction_changed)
	_direction_changed(0)
	_hint("Reusing a trainer on another map shares the same victory flag. Create independent trainers in Field Guide.")


func _direction_changed(_i: int) -> void:
	_fields.range.editable = _value(_fields.direction) != "Talk only"


func _warp_fields() -> void:
	var destination: String = _event.get("map", "")
	if destination.is_empty():
		for key in _maps:
			if key != _id:
				destination = key
				break
	_field("map", "Destination", _picker(_maps, destination))
	var arrival := HBoxContainer.new()
	_field("arrival", "Arrival", arrival)
	for axis in ["x", "z"]:
		arrival.add_child(_label(axis.to_upper()))
		var coord := _number(0, -1000000, 1000000, 0.001)
		coord.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		arrival.add_child(coord)
		_fields[axis] = coord
	var reset := Button.new()
	reset.text = "Use spawn"
	reset.pressed.connect(_destination_changed.bind(-1))
	arrival.add_child(reset)
	_fields.map.item_selected.connect(_destination_changed)
	_destination_changed(-1)
	if _event.has("target"):
		_fields.x.value = _event.target[0]
		_fields.z.value = _event.target[1]
	var back := CheckBox.new()
	back.text = "Add a return exit beside the arrival point"
	_body.add_child(back)
	_fields.back = back
	_hint("The return exit leads to this map’s spawn. Each exit can be edited or removed separately.")


func _destination_changed(_i: int) -> void:
	var dest := _value(_fields.map)
	if _maps.has(dest):
		_fields.x.value = _maps[dest].spawn[0]
		_fields.z.value = _maps[dest].spawn[1]


func _has_id(map: Dictionary, key: String) -> bool:
	for item in map.events:
		if item.get("id") == key:
			return true
	return false


func _unique(map_id: String, kind: String) -> String:
	var taken := {}
	for map in _maps.values():
		for event in map.events:
			taken[event.get("id", "")] = true
			for step in event.get("steps", []):
				if step.has("id"):
					taken[step.id] = true
	var i := 1
	while taken.has("%s_%s_%d" % [map_id, kind, i]):
		i += 1
	return "%s_%s_%d" % [map_id, kind, i]


func _ask_delete(_action: StringName) -> void:
	var confirm := ConfirmationDialog.new()
	confirm.title = "Delete event"
	confirm.dialog_text = "Remove this event from %s?" % _maps[_id].get("name", _id)
	confirm.ok_button_text = "Delete"
	_dialog.add_child(confirm)
	confirm.confirmed.connect(_delete)
	confirm.canceled.connect(confirm.queue_free)
	confirm.popup_centered()


func _delete() -> void:
	var map: Dictionary = _maps[_id].duplicate(true)
	map.events.remove_at(_index)
	_commit({_id: map})


func _commit(changes: Dictionary) -> void:
	_dialog.hide()
	applied.emit(_id, changes)


func _save_event() -> void:
	var map: Dictionary = _maps[_id].duplicate(true)
	var changes := {_id: map}
	var event := _event.duplicate(true)
	if _fields.has("layer"):
		var layer := _value(_fields.layer)
		if layer=="auto": event.erase("layer")
		else: event.layer=layer
	if _fields.has("checkpoint"):
		if _fields.checkpoint.button_pressed: event.erase("checkpoint")
		else: event.checkpoint=false
	if _index < 0:
		var error := _blocked(_id, map, event)
		if not error.is_empty():
			_notice.text = error
			return
		event.id = _unique(_id, event.kind)
	if _fields.has("actor"):
		var actor := _value(_fields.actor)
		if actor.is_empty():
			event.erase("actor")
		else:
			event.actor = actor
	match event.kind:
		"talk", "heal":
			event.name = _fields.name.text.strip_edges()
			event.text = _fields.text.text
			if event.name.is_empty() or event.text.strip_edges().is_empty():
				_notice.text = "Enter a display name and dialog."
				return
		"pickup":
			event.item = _value(_fields.item)
			if not _catalog.has(event.item):
				_notice.text = "Choose an item from the Items table."
				return
			if event.get("count") != _fields.count.value:
				event.count = int(_fields.count.value)
		"trainer":
			var trainer := _value(_fields.trainer)
			if not _catalog.has(trainer):
				_notice.text = "Choose a trainer from the Trainers table."
				return
			if trainer != event.id and _has_id(map, trainer):
				_notice.text = "This trainer is already on the map. Choose a different trainer."
				return
			if event.id != trainer:
				event.id = trainer
				event.name = _catalog[trainer].name
			var direction := _value(_fields.direction)
			if direction == "Talk only":
				event.erase("sight")
				event.erase("range")
			else:
				if direction != "Custom" and _point(event.get("sight", [0, 0])) != _point(SIGHT[direction]):
					event.sight = SIGHT[direction].duplicate()
				event.range = _fields.range.value
		"warp":
			var error := _link(changes, event)
			if not error.is_empty():
				_notice.text = error
				return
		"shop", "storage":
			pass
		_:
			return
	if _index >= 0:
		map.events[_index] = event
	else:
		if map.events.size()>=Document.Scenery.MAX_EVENTS:
			_notice.text = "This map already has 1,024 events."
			return
		map.events.append(event)
	_commit(changes)


func _cell(at: Vector2i) -> Array:
	return [at.x, at.y, at.x + 1, at.y + 1]


func _point(pair: Array) -> Vector2:
	return Vector2(pair[0], pair[1])


func _zone(event: Dictionary) -> Rect2:
	var z: Array = event.zone
	return Rect2(z[0], z[1], z[2] - z[0], z[3] - z[1])


func _clear_arrival(map: Dictionary, point: Vector2) -> bool:
	if not Document.free_at(map, point):
		return false
	for existing in map.events:
		if existing.kind == "warp" and _zone(existing).has_point(point):
			return false
	return true


func _blocked(id: String, map: Dictionary, event: Dictionary) -> String:
	var center := _point(event.at)
	if not Document.free_at(map, center):
		return "Choose an open tile inside the map."
	var is_exit: bool = event.kind == "warp"
	for other in map.events:
		if other.kind == "warp":
			var area := _zone(other)
			if area.has_point(center) or (is_exit and area.intersects(_zone(event))):
				return "That tile overlaps an existing exit."
	var arrivals := [_point(map.spawn)]
	for source in _maps.values():
		for existing in source.events:
			if existing.kind == "warp" and existing.get("map") == id:
				arrivals.append(_point(existing.target))
	for p in arrivals:
		if (is_exit and _zone(event).has_point(p)) or (not is_exit and center.distance_to(p) < 0.75):
			return "Leave spawn points and exit destinations clear."
	return ""


func _link(changes: Dictionary, event: Dictionary) -> String:
	var to := _value(_fields.map)
	if not _maps.has(to):
		return "Choose a destination map."
	var target := Vector2(_fields.x.value, _fields.z.value)
	if not _clear_arrival(_maps[to], target) or (to == _id and _zone(event).has_point(target)):
		return "Choose an open arrival point outside all exits."
	event.map = to
	event.target = [_fields.x.value, _fields.z.value]
	if not _fields.back.button_pressed:
		return ""
	if to == _id:
		return "Choose a different map for a two-way exit."
	var spawn: Array = _maps[_id].spawn
	if not _clear_arrival(_maps[_id], _point(spawn)) or _zone(event).has_point(_point(spawn)):
		return "Clear this map’s spawn before adding a return exit."
	for delta in [Vector2i.DOWN, Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP]:
		var cell: Vector2i = Vector2i(target.floor()) + delta
		var back := {
			"kind": "warp", "map": _id, "target": spawn.duplicate(),
			"zone": _cell(cell), "at": [cell.x + 0.5, cell.y + 0.5]
		}
		if _zone(back).has_point(target) or not _blocked(to, _maps[to], back).is_empty():
			continue
		back.id = _unique(to, "warp")
		changes[to] = _maps[to].duplicate(true)
		if changes[to].events.size()>=Document.Scenery.MAX_EVENTS: return "The return map already has 1,024 events."
		changes[to].events.append(back)
		return ""
	return "No adjacent tile is free. Change the arrival point or turn off the return exit."


func _add_row(existing: Dictionary = {}) -> void:
	var selected: String = existing.get("id", "")
	if selected.is_empty():
		var used := {}
		for row in _rows:
			used[_value(row.species)] = true
		for id in _catalog:
			if not used.has(id):
				selected = id
				break
	var levels: Array = existing.levels if Document.Records._point(existing.get("levels")) else [2, 4]
	var weight := float(existing.weight) if Document.Records._number(existing.get("weight")) else 10.0
	var guests:={"":"Same species"}
	guests.merge(_catalog)
	var entry := {
		"formation":_picker(Profiles.PartySizes,existing.get("formation","single")),
		"guest":_picker(guests,existing.get("guest","")),
		"original": existing.duplicate(true), "species": _picker(_catalog, selected),
		"method": _picker(FieldRules.HABITATS,existing.get("method","grass")),
		"low": _number(levels[0], 1, 100), "high": _number(levels[1], 1, 100),
		"weight": _number(weight, 1, 9999),
		"chance": _label(""), "remove": Button.new()
	}
	entry.lua_button = preload("res://mte/lua_editor.gd").button(entry.original,"encounters",func(): pass,true) if _scripted_encounters else Control.new()
	_rows.append(entry)
	entry.chance.custom_minimum_size.x = 64 * _scale
	entry.remove.text = "Remove"
	entry.remove.pressed.connect(_remove_row.bind(entry.remove))
	entry.weight.value_changed.connect(_chances)
	entry.method.item_selected.connect(_chances)
	entry.formation.item_selected.connect(_chances)
	for key in ["species", "method", "formation", "guest", "low", "high", "weight", "chance", "lua_button", "remove"]:
		_form.add_child(entry[key])
	if existing.is_empty():
		_chances()
		entry.species.grab_focus()
		_form.get_parent().call_deferred("ensure_control_visible", entry.species)


func _remove_row(button: Button) -> void:
	for row in _rows:
		if row.remove != button:
			continue
		for key in ["species", "method", "formation", "guest", "low", "high", "weight", "chance", "lua_button", "remove"]:
			_form.remove_child(row[key])
			row[key].queue_free()
		_rows.erase(row)
		break
	_chances()


func _adaptive() -> bool:
	return _maps[_id].get("world",{}).get("adaptive",false)


func _horde_rate() -> int:
	return int(_maps[_id].get("world",{}).get("horde_rate",10))


func _pool(row: Dictionary) -> String:
	var method := _value(row.method)
	if _adaptive() and method in ["grass","cave"] and _value(row.formation)=="horde":
		return method+"_horde"
	return method


func _apply_weights() -> void:
	var groups := {}
	for row in _rows:
		var key := _pool(row)
		if not groups.has(key): groups[key] = []
		groups[key].append(row)
	var count := 0
	for key in groups:
		var weights := FieldRules.slot_weights(key)
		if weights.size()!=groups[key].size(): continue
		for i in weights.size():
			groups[key][i].weight.set_value_no_signal(weights[i])
		count+=1
	_chances()
	_notice.text = ("Updated %d complete tables in row order. Other weights are unchanged." % count) if count else "Use 12 land rows, 5 Surf rows, or 3 rows per rod or separate horde table."


func _chances(_v := 0.0) -> void:
	var total := {}
	for row in _rows:
		var key := _pool(row)
		total[key] = total.get(key,0.0) + row.weight.value
	for row in _rows:
		var method := _value(row.method)
		var key := _pool(row)
		var share := 100
		if total.has(method) and total.has(method+"_horde"):
			share = _horde_rate() if key!=method else 100-_horde_rate()
		var percent: float = share * row.weight.value / total[key]
		row.chance.text = "<0.1%" if percent>0 and percent<0.1 else "%.1f%%" % percent


func _save_rows() -> void:
	var map: Dictionary = _maps[_id].duplicate(true)
	map.encounters = []
	for row in _rows:
		var entry: Dictionary = row.original.duplicate(true)
		entry.id = _value(row.species)
		var formation:=_value(row.formation)
		entry.erase("guest")
		entry.erase("formation")
		if formation!="single":
			entry.formation=formation
			if _value(row.guest)!="": entry.guest=_value(row.guest)
		var method := _value(row.method)
		if method!="grass": entry.method=method
		else: entry.erase("method")
		if not _catalog.has(entry.id):
			_notice.text = "Choose a species from the Species table for each row."
			return
		if row.high.value < row.low.value:
			_notice.text = "The maximum level must be at least the minimum for %s." % _catalog[entry.id].name
			return
		if not Document.Records._point(entry.get("levels")) or _point(entry.levels) != Vector2(row.low.value, row.high.value):
			entry.levels = [int(row.low.value), int(row.high.value)]
		if entry.get("weight") != row.weight.value:
			entry.weight = int(row.weight.value)
		map.encounters.append(entry)
	if not map.encounters.any(func(e): return e.get("method","grass")=="grass"):
		var grass: bool = not map.get("grass", []).is_empty()
		for line in map.get("paint", {}).get("detail", []):
			grass = grass or "h" in line
		if grass:
			_notice.text = "Keep a tall grass entry while this map has tall grass."
			return
	_commit({_id: map})
