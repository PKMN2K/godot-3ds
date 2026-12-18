extends VBoxContainer
## The menu belongs to Studio for the lifetime of the window. Pages supply
## context, never their own copies of the application menu.
signal requested(command: String)

const INK := Color("0e1b2c")
const SURFACE := Color("1b2e44")
const ACCENT := Color("75e3c3")
const TEXT := Color("eef5ff")
const MUTED := Color("b5cbdf")
const SECTIONS := {
	"Project": {
		"standalone":"New standalone…", "source":"New from 3DS…", "open":"Open project…",
		"-save":"", "save":"Save current tool", "pack":"Save checkpoint…", "restore":"Restore checkpoint…",
		"backups":"Asset backups…", "-close":"", "close":"Close project"
	},
	"World": {
		"zones":"Zone Manager", "new_map":"New map…", "maps":"Maps & terrain",
		"properties":"Map Properties", "encounters":"Wild encounters",
		"map_music":"Map music", "tiles":"Tilesets & objects", "connections":"Map Connections",
		"atlas":"World Map", "sync":"Sync map changes"
	},
	"Events": {
		"events":"Map events", "event_audio":"Audio commands", "talk":"NPCs & dialog", "warp":"Warps", "trainer":"Trainer battles",
		"pickup":"Item pickups", "shop":"Shops", "heal":"Healing points", "storage":"Storage", "spawn":"Player spawn"
	},
	"Database": {
		"pokemon":"Pokémon", "pokedex":"Pokédex", "-battle":"",
		"abilities":"Abilities", "natures":"Natures", "types":"Types", "type_chart":"Type chart", "-records":"",
		"moves":"Moves", "trainers":"Trainers", "trainer_audio":"Trainer themes", "items":"Items"
	},
	"Characters": {"hero":"Player", "rival":"Rival", "actors":"NPCs", "motion":"Trainer animations…"},
	"Assets": {"music":"Music & cries", "art":"Game artwork", "models":"Models & terrain"},
	"Presentation": {"ui_art":"UI Artwork…", "title":"Game title", "icon":"Launcher icon", "cover":"Title screen", "intro":"Introduction"},
	"Game Settings": {"settings":"General", "start":"Starting conditions", "bag":"Starting bag", "link":"Select original .3ds…"},
	"Playtest": {"validate":"Validate project", "check":"Check map", "guide":"Testing in Azahar…"},
	"Build": {"memory":"Memory Usage Monitor…","build":"Build game…", "large_cia":"Build large .cia…  (over 4 GiB)", "output":"Open build folder"}
}
const SHORTCUTS := {"open":KEY_MASK_CTRL | KEY_O, "save":KEY_MASK_CTRL | KEY_S}
const PROJECT_FREE := ["standalone","source","open","restore","backups","guide"]
const OFFLINE := ["validate","pack","close","settings","link","output"]
const LOCAL_EVENTS := ["trainer","pickup","shop","heal","storage","spawn"]
const STANDALONE := ["memory","large_cia","art","start","bag","hero","rival","icon"]

var groups := {}
var entries := {}
var active := ""
var mode := ""
var linked := false
var locked := false
var output_ready := false
var project := Label.new()
var current := Label.new()
var target := Label.new()

static func box(color: Color, radius := 0, pad := 0) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = color
	style.set_corner_radius_all(radius)
	style.content_margin_left = pad
	style.content_margin_right = pad
	return style

func _strip(bg: Color, height: int) -> HBoxContainer:
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel",box(bg,0,16))
	panel.custom_minimum_size.y = height
	add_child(panel)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation",4)
	panel.add_child(row)
	return row

func _ready() -> void:
	add_theme_constant_override("separation",0)
	var row := _strip(INK,48)
	var brand := Label.new()
	brand.text = "MTE-OR"
	brand.tooltip_text = "Monster Tamer Essentials OR"
	brand.add_theme_font_size_override("font_size",21)
	brand.add_theme_color_override("font_color",ACCENT)
	brand.custom_minimum_size.x = 108
	row.add_child(brand)
	for section in SECTIONS:
		var button := MenuButton.new()
		button.name = section
		button.text = section
		button.flat = false
		button.switch_on_hover = true
		button.focus_mode = FOCUS_ALL
		button.size_flags_horizontal = SIZE_EXPAND_FILL
		button.add_theme_font_size_override("font_size",16)
		for state in ["hover","pressed","hover_pressed"]:
			button.add_theme_stylebox_override(state,box(Color("2a4561"),5,9))
		button.add_theme_color_override("font_hover_color",Color.WHITE)
		button.add_theme_color_override("font_pressed_color",ACCENT)
		row.add_child(button)
		groups[section] = button
		var popup := button.get_popup()
		popup.add_theme_constant_override("v_separation",12)
		popup.add_theme_color_override("font_disabled_color",Color("8297ac"))
		popup.add_theme_color_override("font_hover_color",ACCENT)
		popup.add_theme_stylebox_override("panel",box(SURFACE,6,12))
		popup.add_theme_stylebox_override("hover",box(Color("29445e"),4))
		popup.min_size.x = 230
		popup.id_pressed.connect(_selected.bind(popup))
		for command in SECTIONS[section]:
			if command.begins_with("-"):
				popup.add_separator()
				continue
			var index := popup.item_count
			popup.add_item(SECTIONS[section][command],index,SHORTCUTS.get(command,0))
			popup.set_item_metadata(index,command)
			entries[command] = {"menu":popup,"index":index,"section":section}
	var context := _strip(SURFACE,36)
	context.add_theme_constant_override("separation",14)
	for label in [project,current,target]:
		context.add_child(label)
		label.add_theme_font_size_override("font_size",15)
		label.add_theme_color_override("font_color",MUTED if label!=current else TEXT)
	project.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	project.custom_minimum_size.x = 180
	project.size_flags_horizontal = SIZE_EXPAND_FILL
	current.size_flags_horizontal = SIZE_EXPAND_FILL
	current.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	target.size_flags_horizontal = SIZE_EXPAND_FILL
	target.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	configure("","",false,false,false)

func _selected(index: int, menu: PopupMenu) -> void:
	var command: String = menu.get_item_metadata(index)
	if available(command):
		requested.emit(command)

func available(command: String) -> bool:
	return entries.has(command) and reason(command).is_empty()

func reason(command: String) -> String:
	if locked:
		return "Wait for the current operation to finish."
	if command in PROJECT_FREE:
		return ""
	if mode.is_empty():
		return "Open or create a project first."
	if command=="output" and not output_ready:
		return "Build a game in this session first."
	if command in ["link","sync"] and mode!="card":
		return "Available in New from 3DS projects."
	if mode=="legacy" and command in ["ui_art","motion","abilities","natures","types","type_chart","zones","properties","connections","atlas","music","map_music","event_audio","trainer_audio","pokedex","build","output","settings","tiles","title"]:
		return "This tool needs a standalone or cartridge project."
	if mode!="standalone" and command in STANDALONE and not (mode=="legacy" and command=="icon"):
		return "Available in standalone projects."
	if mode=="card":
		if command in ["moves","trainers","items","cover","intro","check"] or command in LOCAL_EVENTS:
			return "Available in standalone projects."
		if not linked and command not in OFFLINE:
			return "Choose Game Settings → Select original .3ds first."
	return ""

func configure(kind: String, path: String, attached: bool, busy: bool, built: bool) -> void:
	mode = kind
	linked = attached
	locked = busy
	output_ready = built
	project.text = path.get_file() if path else "Monster Tamer Essentials OR"
	project.tooltip_text = path.path_join("project.mteproj") if path else ""
	target.text = {"":"Dual-screen 3DS","card":"Dual-screen 3DS   ·   .3ds" if linked else "New from 3DS   ·   Select original image",
		"standalone":"Dual-screen 3DS   ·   .cia","legacy":"Fieldkit   ·   Editing only"}[mode]
	if busy:
		target.text = "Working…"
	for command in entries:
		var item: Dictionary = entries[command]
		var menu: PopupMenu = item.menu
		var name_text: String = SECTIONS[item.section][command]
		if command=="build" and mode in ["standalone","card"]:
			name_text = "Build .cia…" if mode=="standalone" else "Build .3ds…"
		elif mode=="card" and command in ["event_audio","trainer_audio"]:
			name_text = "Shared event music" if command=="event_audio" else "Shared trainer themes"
		elif mode=="standalone" and command=="icon":
			name_text = "HOME Menu banner & icon"
		elif mode=="card" and command=="title":
			name_text = "English app label"
		elif mode=="legacy":
			name_text = {"pokemon":"Species","models":"Import GLB…","icon":"Opening sequence","intro":"Professor intro"}.get(command,name_text)
		menu.set_item_text(item.index,name_text)
		menu.set_item_disabled(item.index,not available(command))
		var tip := reason(command)
		if command=="memory" and tip.is_empty():
			tip = "Measure resident data, map caches, graphics and both build sizes for the saved project."
		elif command=="large_cia" and tip.is_empty():
			tip = "Stream maps, artwork, actions and PCM audio. Install the entire CIA in Azahar. Use NTFS or exFAT for large files."
		menu.set_item_tooltip(item.index,tip)
	mark(active)

func mark(command: String) -> void:
	active = command
	var group := "Project"
	current.text = "Welcome"
	if entries.has(active):
		var entry: Dictionary = entries[active]
		group = entry.section
		var title: String = entry.menu.get_item_text(entry.index).trim_suffix("…")
		current.text = group if title.nocasecmp_to(group)==0 else group+"   /   "+title
	for section in groups:
		var button: MenuButton = groups[section]
		var style := box(Color("173544") if section==group else Color.TRANSPARENT,0,9)
		if section==group:
			style.border_width_bottom = 3
			style.border_color = ACCENT
		button.add_theme_stylebox_override("normal",style)
		button.add_theme_color_override("font_color",ACCENT if section==group else TEXT)
