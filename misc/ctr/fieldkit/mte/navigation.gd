extends VBoxContainer
## The menu belongs to Studio for the lifetime of the window. Pages supply
## context, never their own copies of the application menu.
signal requested(command: String)

const ConsoleArt = preload("shell/console_theme.gd")
static var HIGHLIGHT = ConsoleArt.picture("selected")
const INK := Color("f6fbff")
const SURFACE := Color("ffffff")
const ACCENT := Color("007367")
const TEXT := Color("183750")
const MUTED := Color("38556e")
const SECTIONS := {
	"Project": {
		"source":"Change ROM…", "standalone":"New standalone…", "card_folder":"New ROM hack…", "open":"Open project…",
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
const PROJECT_FREE := ["standalone","card_folder","source","open","restore","backups","guide"]
const OFFLINE := ["validate","pack","close","settings","link","output"]
const LOCAL_EVENTS := ["trainer","pickup","shop","heal","storage","spawn"]
const STANDALONE := ["memory","large_cia","art","start","bag","hero","rival","icon"]

var groups := {}
var entries := {}
var active := ""
var mode := ""
var linked := false
var ultra := false
var extra_pages := []
var locked := false
var output_ready := false
var context_panel: PanelContainer
var project := Label.new()
var current := Label.new()
var target := Label.new()
var game := ""
var steps := Label.new()

static func box(color: Color, radius := 0, pad := 0) -> StyleBoxFlat:
	var style := ConsoleArt.panel() if color==SURFACE and radius>0 else StyleBoxFlat.new()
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
	var row := _strip(INK,50)
	row.add_theme_constant_override("separation",0)
	var backing := ConsoleArt.artwork(ConsoleArt.picture("toolbar"))
	backing.content_margin_left = 15
	backing.content_margin_right = 8
	row.get_parent().add_theme_stylebox_override("panel",backing)
	var brand_slot := Control.new()
	brand_slot.custom_minimum_size.x = 257
	row.add_child(brand_slot)
	var brand := TextureRect.new()
	brand.texture = ConsoleArt.picture("brand")
	brand.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	brand.position = Vector2(0,5)
	brand.size = Vector2(242,40)
	brand.tooltip_text = "Monster Tamer Essentials 3DS"
	brand_slot.add_child(brand)
	steps.text = "1   Select ROM          /          2   Choose project          /          3   Edit & build      "
	steps.size_flags_horizontal = SIZE_EXPAND_FILL
	steps.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	steps.add_theme_font_override("font",ConsoleArt.BOLD)
	steps.add_theme_color_override("font_color",MUTED)
	steps.add_theme_font_size_override("font_size",16)
	row.add_child(steps)
	for section in SECTIONS:
		var button := MenuButton.new()
		button.name = section
		button.text = section
		button.flat = false
		button.switch_on_hover = true
		button.focus_mode = FOCUS_ALL
		button.size_flags_horizontal = SIZE_EXPAND_FILL
		button.add_theme_font_size_override("font_size",15)
		button.size_flags_stretch_ratio = ConsoleArt.BOLD.get_string_size(section,HORIZONTAL_ALIGNMENT_LEFT,-1,15).x + 24.0
		for state in ["hover","pressed","hover_pressed"]:
			button.add_theme_stylebox_override(state,ConsoleArt.artwork(HIGHLIGHT,6))
		button.add_theme_stylebox_override("focus",ConsoleArt.ring(Color("058f85"),4))
		button.add_theme_color_override("font_hover_color",ConsoleArt.GREEN)
		button.add_theme_color_override("font_focus_color",ConsoleArt.GREEN)
		button.add_theme_color_override("font_hover_pressed_color",ConsoleArt.GREEN)
		button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		button.add_theme_color_override("font_pressed_color",ConsoleArt.GREEN)
		row.add_child(button)
		groups[section] = button
		var popup := button.get_popup()
		popup.add_theme_constant_override("v_separation",12)
		popup.add_theme_color_override("font_disabled_color",Color("708597"))
		popup.add_theme_color_override("font_hover_color",ACCENT)
		popup.add_theme_stylebox_override("panel",ConsoleArt.popup())
		popup.add_theme_stylebox_override("hover",box(Color("b3f5e7"),4))
		popup.min_size.x = 230
		popup.id_pressed.connect(_selected.bind(popup))
		popup.visibility_changed.connect(_align_popup.bind(popup))
		for command in SECTIONS[section]:
			if command.begins_with("-"):
				popup.add_separator()
				continue
			var index := popup.item_count
			popup.add_item(SECTIONS[section][command],index,SHORTCUTS.get(command,0))
			popup.set_item_metadata(index,command)
			entries[command] = {"menu":popup,"index":index,"section":section}
	var context := _strip(SURFACE,34)
	var shore := ConsoleArt.artwork(ConsoleArt.picture("shore"),46)
	context.get_parent().add_theme_stylebox_override("panel",shore)
	context_panel = context.get_parent()
	current.add_theme_font_override("font",ConsoleArt.BOLD)
	context.add_theme_constant_override("separation",14)
	for label in [project,current,target]:
		context.add_child(label)
		label.add_theme_font_size_override("font_size",15 if label==current else 14)
		label.add_theme_font_override("font",ConsoleArt.BOLD)
		label.add_theme_color_override("font_color",MUTED if label!=current else ACCENT)
	project.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	project.custom_minimum_size.x = 0
	current.size_flags_stretch_ratio = 1.4
	current.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	target.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	project.size_flags_horizontal = SIZE_EXPAND_FILL
	current.size_flags_horizontal = SIZE_EXPAND_FILL
	current.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	target.size_flags_horizontal = SIZE_EXPAND_FILL
	target.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	configure("","",false,false,false)

func _align_popup(menu: PopupMenu) -> void:
	if menu.visible and menu.is_embedded():
		# Keep the shadow inside the desktop at the right edge.
		var right := floori(get_viewport_rect().end.x)-menu.size.x-4
		menu.position.x = clampi(menu.position.x,0,maxi(right,0))

func _selected(index: int, menu: PopupMenu) -> void:
	var command: String = menu.get_item_metadata(index)
	if available(command):
		requested.emit(command)

func available(command: String) -> bool:
	return entries.has(command) and reason(command).is_empty()

func reason(command: String) -> String:
	if locked:
		return "Wait for the current operation to finish."
	if game.is_empty() and command not in ["source","guide"]:
		return "Select your game ROM first."
	if command=="link" and linked:
		return "The original image is already verified. Use Project → Change ROM to switch games."
	if command in PROJECT_FREE:
		return ""
	if mode.is_empty():
		return "Open or create a project first."
	if command=="output" and not output_ready:
		return "Build a game in this session first."
	if command in ["link","sync"] and mode!="card":
		return "Available in ROM hacks."
	if mode=="legacy" and command in ["ui_art","motion","abilities","natures","types","type_chart","zones","properties","connections","atlas","music","map_music","event_audio","trainer_audio","pokedex","build","output","settings","tiles","title"]:
		return "This tool needs a standalone or cartridge project."
	if mode!="standalone" and command in STANDALONE and not (mode=="legacy" and command=="icon"):
		return "Available in standalone projects."
	if mode=="card":
		if ultra and linked and command in extra_pages:
			return ""
		if ultra and command not in OFFLINE and command not in ["pokemon","pokedex","save","build","title"]:
			return "This tool is unavailable for the linked Ultra Sun profile."
		if command in ["moves","trainers","items","cover","intro","check"] or command in LOCAL_EVENTS:
			return "Available in standalone projects."
		if not linked and command not in OFFLINE:
			return "Choose Game Settings → Select original .3ds first."
	return ""

func configure(kind: String, path: String, attached: bool, busy: bool, built: bool, ultra_sun := false, tables := []) -> void:
	extra_pages = tables
	ultra = ultra_sun and kind=="card"
	mode = kind
	linked = attached
	locked = busy
	output_ready = built
	project.text = path.get_file() if path else "Monster Tamer Essentials 3DS"
	project.tooltip_text = path.path_join("project.mteproj") if path else ""
	steps.visible = game.is_empty()
	for button in groups.values():
		button.visible = not game.is_empty()
	target.text = {"":"Dual-screen 3DS","card":game+"  ·  ROM hack  ·  .3ds",
		"standalone":game+"  ·  Standalone  ·  .cia","legacy":"Fieldkit  ·  Editing only"}[mode]
	target.tooltip_text = target.text
	if busy:
		target.text = "Working…"
	for command in entries:
		var item: Dictionary = entries[command]
		var menu: PopupMenu = item.menu
		var name_text: String = SECTIONS[item.section][command]
		if command=="build" and mode in ["standalone","card"]:
			name_text = "Build .cia…" if mode=="standalone" else "Build .3ds…"
		elif command=="link" and linked:
			name_text = "Original ROM verified"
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
		var style: StyleBox = ConsoleArt.artwork(HIGHLIGHT,6) if section==group else box(Color.TRANSPARENT,0,6)
		button.add_theme_stylebox_override("normal",style)
		button.add_theme_color_override("font_color",ConsoleArt.GREEN if section==group else ConsoleArt.INK)
