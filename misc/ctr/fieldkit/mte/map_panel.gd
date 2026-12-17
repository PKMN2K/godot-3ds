extends VBoxContainer
## Source-backed map browser. Editing, preview and compilation use the same
## Porymap3D window and project-local RomFS.
signal back
signal action(mode: String, args: Array)

var search := LineEdit.new()
var added := CheckBox.new()
var count := Label.new()
var list := Tree.new()
var edit := Button.new()
var zones := []
var selected := 6

func _ready() -> void:
	add_theme_constant_override("separation", 8)
	size_flags_vertical = SIZE_EXPAND_FILL
	var filters := HBoxContainer.new()
	add_child(filters)
	search.placeholder_text = "Search maps by location or #zone"
	search.clear_button_enabled = true
	search.size_flags_horizontal = SIZE_EXPAND_FILL
	search.text_changed.connect(func(_q): _filter())
	filters.add_child(search)
	added.text = "Added maps"
	added.toggled.connect(func(_value): _filter())
	filters.add_child(added)
	filters.add_child(count)
	add_child(list)
	list.columns = 4
	list.hide_root = true
	list.column_titles_visible = true
	list.select_mode = Tree.SELECT_ROW
	list.size_flags_vertical = SIZE_EXPAND_FILL
	list.custom_minimum_size.y = 168
	for i in 4:
		list.set_column_title(i, ["Zone", "Location", "Matrix", "Area"][i])
		list.set_column_expand_ratio(i, 5 if i == 1 else 1)
	list.item_activated.connect(_open)
	list.item_selected.connect(func(): selected = list.get_selected().get_metadata(0))
	var actions := HBoxContainer.new()
	add_child(actions)
	edit.text = "Open map & events"
	edit.pressed.connect(_open)
	edit.custom_minimum_size.y = 38
	actions.add_child(edit)
	var sync := Button.new()
	sync.text = "Sync changes"
	sync.pressed.connect(func(): action.emit("sync", []))
	actions.add_child(sync)
	var return_button := Button.new()
	return_button.text = "Back to cartridge"
	return_button.pressed.connect(func(): back.emit())
	actions.add_child(return_button)
	var help := Label.new()
	help.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	help.text = "Choose New Map to add a location. In Design map, use Blender / OBJ to import brushes. Paint, compile to the zone, then save and close to sync."
	add_child(help)

func refresh(path: String) -> void:
	zones.clear()
	if FileAccess.file_exists(path):
		var stream := FileAccess.open(path, FileAccess.READ)
		while stream and stream.get_position() < stream.get_length():
			var row := stream.get_line().split("\t")
			if row.size() == 4 and row[0].is_valid_int():
				zones.append(row)
	_filter()

func _open() -> void:
	if list.get_selected():
		action.emit("edit", [str(selected)])

func _filter() -> void:
	list.clear()
	var root := list.create_item()
	var query := search.text.strip_edges().to_lower()
	var pick: TreeItem
	var visible_count := 0
	for row in zones:
		var id := int(row[0])
		if added.button_pressed and id < 536:
			continue
		if query.begins_with("#"):
			if query != "#" + row[0]:
				continue
		elif not query.is_empty() and not (query in row[1].to_lower() or query in row[0]):
			continue
		var item := list.create_item(root)
		item.set_metadata(0, id)
		item.set_text(0, "#" + row[0])
		for i in range(1, 4):
			item.set_text(i, row[i])
		if id >= 536:
			item.set_custom_color(0, Color("72dfc0"))
		if not pick or id == selected:
			pick = item
		visible_count += 1
	count.text = "  %d of %d maps  " % [visible_count, zones.size()]
	edit.disabled = not pick
	if pick:
		selected = pick.get_metadata(0)
		pick.select(0)
		list.scroll_to_item(pick)
