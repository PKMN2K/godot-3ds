@tool
extends ConfirmationDialog
## The browser loads just the selected preview. Only Apply edits a project or map.
const Scenery = preload("scenery.gd")
const CollisionMask = preload("collision_mask.gd")
const Art = preload("res://mte/independent_art.gd")
signal applied(palette: Dictionary)

var source := {}
var choices := {}
var picked := {}
var locked := {}
var selected := ""
var library := false
var search := LineEdit.new()
var list := ItemList.new()
var preview := TextureRect.new()
var label := Label.new()
var summary := Label.new()
var feedback := Label.new()
var width_field := SpinBox.new()
var depth_field := SpinBox.new()
var solid := CheckBox.new()
var edit_mask := Button.new()
var map_row := {}
var toggle := Button.new()
var current := CheckBox.new()
var syncing := false
var art := Art.new()

func open_library(assets: Dictionary, maps: Dictionary) -> void:
	library = true
	source = assets
	choices = Scenery.catalog(assets)
	picked = choices.duplicate(true)
	for row in maps.values():
		for slot in row.get("scenery_palette",{}): locked[slot] = true
	_open()

func open_map(models: Dictionary, row: Dictionary) -> void:
	map_row = row
	choices = models
	picked = row.get("scenery_palette",{}).duplicate(true)
	locked = Scenery.used(row)
	_open()

func _open() -> void:
	title = "Project object library" if library else "Choose map objects"
	ok_button_text = "Apply"
	var root := VBoxContainer.new()
	add_child(root)
	root.custom_minimum_size = Vector2(570,354)
	search.placeholder_text = "Find an object by name or number"
	search.clear_button_enabled = true
	root.add_child(search)
	var body := HBoxContainer.new()
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	root.add_child(body)
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body.add_child(list)
	var options := VBoxContainer.new()
	options.custom_minimum_size.x = 212
	body.add_child(options)
	preview.custom_minimum_size = Vector2(160,115)
	preview.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	preview.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	options.add_child(preview)
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	options.add_child(label)
	var sizes := HBoxContainer.new()
	options.add_child(sizes)
	for control in [width_field,depth_field]:
		control.min_value = 1
		control.max_value = Scenery.MAX_SIDE
		control.prefix = "W" if control==width_field else "D"
		control.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		sizes.add_child(control)
		control.value_changed.connect(func(_value): _record())
	solid.text = "Block full footprint"
	solid.toggled.connect(func(_v): _record(true))
	options.add_child(solid)
	edit_mask.pressed.connect(_edit_mask)
	options.add_child(edit_mask)
	toggle.pressed.connect(_toggle)
	options.add_child(toggle)
	current.text = "Show only this map’s palette"
	current.visible = not library
	current.toggled.connect(func(_v): _refresh())
	options.add_child(current)
	options.add_child(summary)
	feedback.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	feedback.custom_minimum_size.y = 40
	root.add_child(feedback)
	list.item_selected.connect(_select)
	list.item_activated.connect(func(i): _select(i); _toggle())
	search.text_changed.connect(func(_text): _refresh())
	confirmed.connect(_commit)
	canceled.connect(queue_free)
	close_requested.connect(queue_free)
	_refresh()
	popup_centered(Vector2i(680,470))
	search.grab_focus()

func _refresh() -> void:
	list.clear()
	var q := search.text.strip_edges().to_lower()
	var at := 0
	for slot in choices:
		var text := "%s   %s" % [slot.right(4),choices[slot].label]
		if (current.button_pressed and not picked.has(slot)) or (not q.is_empty() and q not in text.to_lower()): continue
		if selected==slot: at = list.item_count
		var index := list.add_item(("✓   " if picked.has(slot) else "     ")+text)
		list.set_item_metadata(index,slot)
	summary.text = "%d / %s models" % [picked.size(),"4,096" if library else "256"]
	if list.item_count:
		list.select(at)
		list.ensure_current_is_visible()
		_select(at)
	else:
		selected = ""
		preview.texture = null
		label.text = ""
		toggle.disabled = true
		width_field.editable = false
		depth_field.editable = false
		solid.disabled = true
		edit_mask.disabled = true
		feedback.text = "Import models in Game artwork and save settings first." if not choices else "No matching objects."

func _select(index: int) -> void:
	syncing = true
	selected = list.get_item_metadata(index)
	var ref: Dictionary = choices[selected]
	var enabled := picked.has(selected)
	var dim: Array = ref.footprint
	if enabled: dim = picked[selected].footprint if library else picked[selected]
	width_field.value = dim[0]
	depth_field.value = dim[1]
	solid.button_pressed = dim.size()==3 and dim[2]
	var editable := enabled and (library or not locked.has(selected))
	width_field.editable = editable
	depth_field.editable = editable
	solid.disabled = not editable or dim.size()==4
	edit_mask.disabled = not enabled
	edit_mask.text = "Edit collision…  %d blocked" % dim[3].count("#") if dim.size()==4 else "Edit collision…"
	label.text = ref.label
	toggle.disabled = locked.has(selected) or (not library and not enabled and picked.size()>=Scenery.MAX_PALETTE)
	toggle.text = ("Remove from library" if enabled else "Keep in library") if library else ("Remove from map" if enabled else "Add to map")
	feedback.text = "Library defaults apply when adding an object to a map." if library else "Choose the footprint in tiles before placing this model."
	if locked.has(selected):
		feedback.text = "In a map palette. Existing footprints are preserved." if library else "Collision applies to every copy here. Erase placements before resizing or removing this model."
	elif toggle.disabled: feedback.text = "Remove an unused model to free a palette slot."
	art.cache.clear()
	art.kits.clear()
	var entry := art.resolve(ref,selected)
	preview.texture = null
	if not entry.is_empty(): preview.texture = ImageTexture.create_from_image(Art.thumbnail(entry,false,112))
	else: feedback.text = art.error
	syncing = false

func _dim() -> Array:
	return picked[selected].footprint if library else picked[selected]

func _store(dim: Array) -> void:
	if library: picked[selected].footprint = dim
	else: picked[selected] = dim

func _record(uniform := false) -> void:
	if syncing or selected=="" or not picked.has(selected): return
	var w := int(width_field.value)
	var d := int(depth_field.value)
	var dim := [w,d,solid.button_pressed] if uniform else Scenery.resized(_dim(),w,d)
	_store(dim)
	syncing = true
	solid.button_pressed = dim.size()==3 and dim[2]
	solid.disabled = dim.size()==4 or (not library and locked.has(selected))
	edit_mask.text = "Edit collision…  %d blocked" % dim[3].count("#") if dim.size()==4 else "Edit collision…"
	syncing = false

func _mask_issue(dim: Array) -> String:
	if library or not locked.has(selected): return ""
	var trial := map_row.duplicate()
	trial.scenery_palette = picked.duplicate()
	trial.scenery_palette[selected] = dim
	return Scenery.validate(trial,choices)

func _edit_mask() -> void:
	if edit_mask.disabled or not picked.has(selected): return
	var mask := CollisionMask.new()
	add_child(mask)
	mask.applied.connect(func(dim):
		_store(dim)
		_refresh())
	mask.open_mask(choices[selected].label,_dim(),art.resolve(choices[selected],selected),_mask_issue)

func _toggle() -> void:
	if selected=="" or toggle.disabled: return
	if picked.has(selected):
		picked.erase(selected)
	elif library:
		picked[selected] = choices[selected].duplicate(true)
	elif picked.size()<Scenery.MAX_PALETTE:
		picked[selected] = choices[selected].footprint.duplicate()
	_refresh()

func _commit() -> void:
	if library:
		for slot in choices:
			if picked.has(slot): source[slot] = picked[slot]
			else: source.erase(slot)
	applied.emit(picked)
	queue_free()
