extends VBoxContainer
## Source-backed map browser. Editing, preview and compilation use the same
## Porymap3D window and project-local RomFS.
signal action(mode: String, args: Array)
signal rooms_requested

const GUIDES := {
	"maps":"Open a map. Choose Terrain to adjust tiles or Design map to paint a layout. Press F3 to preview the game model before compiling.",
	"new_map":"Open a starting location, then choose New Map in Porymap3D to create a blank map or copy a region.",
	"events":"Open a map, then choose Events to edit NPCs, objects, warps and triggers.",
	"talk":"Open a map and choose Events. Select an NPC, then Commands → Show text → Compile & assign.",
	"actors":"Open a map and choose Events to place or edit an NPC.",
	"warp":"Open a map, choose Events and edit the warp and its destination.",
	"encounters":"Open a map, then edit its encounter tables in Porymap3D.",
	"tiles":"Open a map, then choose Design map → Tileset to edit the palette or Objects to place scenery.",
	"models":"Open a map and choose Design map → Blender / OBJ to import your models."
}
var command := "maps"
var help := Label.new()
var search := LineEdit.new()
var added := CheckBox.new()
var count := Label.new()
var list := Tree.new()
var edit := Button.new()
var rooms := Button.new()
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
	rooms.text = "Rooms & caves…"
	rooms.pressed.connect(func(): rooms_requested.emit())
	actions.add_child(rooms)
	var sync := Button.new()
	sync.text = "Sync changes"
	sync.pressed.connect(func(): action.emit("sync", []))
	actions.add_child(sync)
	help.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	add_child(help)
	focus_tool("maps")

func focus_tool(tool: String) -> void:
	command = tool
	help.text = GUIDES[tool]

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
			item.set_custom_color(0, Color("00796d"))
		if not pick or id == selected:
			pick = item
		visible_count += 1
	count.text = "  %d of %d maps  " % [visible_count, zones.size()]
	edit.disabled = not pick
	rooms.disabled = not pick
	if pick:
		selected = pick.get_metadata(0)
		pick.select(0)
		list.scroll_to_item(pick)
