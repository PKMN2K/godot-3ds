extends Control
## One shared route for touch, mouse, keyboard and controller.
signal requested(command: String)
const ConsoleArt = preload("console_theme.gd")
const IDS := ["standalone","card_folder","open","restore","backups"]
const CAPTIONS := ["Standalone  ·  .cia","ROM hack  ·  .3ds","Open project","Restore checkpoint","Asset backups"]
const PROMPTS := ["Create","Create","Open","Restore","Browse"]
const HELP := [
	"Start a new game with this ROM’s data and MTE’s own 3DS engine.",
	"Edit the original game and export a separate .3ds file.",
	"Open a .mteproj file and recover missing assets from backups.",
	"Restore a .mtepack checkpoint into a new project folder.",
	"Browse your asset backups or restore an editable copy."
]
static var ART := [ConsoleArt.picture("standalone"),ConsoleArt.picture("source"),ConsoleArt.picture("open"),ConsoleArt.picture("restore"),ConsoleArt.picture("backups")]
var buttons: Array[Button] = []
var captions: Array[Label] = []
var game := ""
var choice := 0
var change: Button
const ROM_HINT := "Drop a .3ds or .cci file here, or choose it from your computer."
const CENTERS := [176,406,680,890,1100]
var focus_frame: TextureRect
var message: Label
var confirm: Label
var notice: Label
var previous := ""
var travel: Tween
var help: Button
var accept: Button
var bottom: Array[Button] = []

func _picture(parent: Control, image: Texture2D, pos: Vector2, extent: Vector2) -> TextureRect:
	var item := TextureRect.new()
	item.name = image.resource_name.get_basename().capitalize()
	item.texture = image
	item.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	item.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	item.mouse_filter = MOUSE_FILTER_IGNORE
	item.position = pos
	item.size = extent
	parent.add_child(item)
	return item

func _label(parent: Control, caption: String, pos: Vector2, extent: Vector2, px: int) -> Label:
	var label := Label.new()
	label.text = caption
	label.position = pos
	label.size = extent
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.mouse_filter = MOUSE_FILTER_IGNORE
	label.add_theme_font_override("font",ConsoleArt.BOLD)
	label.add_theme_font_size_override("font_size",px)
	label.add_theme_color_override("font_color",ConsoleArt.INK)
	label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	parent.add_child(label)
	return label

func _action(id: String, hint: String, pos: Vector2, extent: Vector2, callback: Callable, tile := false) -> Button:
	var b := Button.new()
	b.name = id
	b.tooltip_text = hint
	b.position = pos
	b.size = extent
	b.mouse_default_cursor_shape = CURSOR_POINTING_HAND
	b.focus_mode = FOCUS_ALL
	for state in ["normal","hover","pressed","hover_pressed","focus","disabled"]:
		b.add_theme_stylebox_override(state,StyleBoxEmpty.new())
	if not tile:
		b.add_theme_stylebox_override("focus",ConsoleArt.ring(Color("008c7c"),10))
		b.add_theme_stylebox_override("hover",ConsoleArt.surface(Color("22b4bf18"),10,Color("208d953b")))
		b.add_theme_stylebox_override("pressed",ConsoleArt.surface(Color("22b4bf42"),10,Color("208d954f")))
	b.pressed.connect(callback)
	b.gui_input.connect(_pad_input.bind(b))
	add_child(b)
	return b

func _pad_input(event: InputEvent, button: Button) -> void:
	# Some desktop profiles only bind keyboard keys to ui_accept.
	if event is InputEventJoypadButton and event.button_index == JOY_BUTTON_A and not event.is_action("ui_accept"):
		button.accept_event()
		if event.pressed and button.has_focus():
			button.pressed.emit()

# Keep a neutral cartridge on the first screen. The Ruby tile and the sun
# cartridge are game-specific, so neither appears before identification.
func _cartridge(sun: bool) -> Texture2D:
	var icon := Image.new()
	var glyph := """<g stroke="#fff" stroke-width="10" stroke-linecap="round">
		<path d="M160 112V192M129 161L160 192L191 161M119 214H201"/>
		</g>"""
	if sun:
		glyph = """<circle cx="160" cy="161" r="30" fill="#fffcda"/>
			<path d="M160 109V119M160 203V213M108 161H118M202 161H212M123 124L130 131M190 191L197 198M123 198L130 191M190 131L197 124" stroke="#fff9ce" stroke-width="9" stroke-linecap="round"/>"""
	var svg := """<svg width="320" height="320" viewBox="0 0 320 320" xmlns="http://www.w3.org/2000/svg">
		<defs><linearGradient id="body" x2="0" y2="1"><stop stop-color="#ffffff"/><stop offset="1" stop-color="%s"/></linearGradient>
		<linearGradient id="face" x2="0" y2="1"><stop stop-color="%s"/><stop offset="1" stop-color="%s"/></linearGradient></defs>
		<rect x="11" y="23" width="298" height="286" rx="62" fill="#183c5e" opacity=".25"/>
		<rect x="21" y="23" width="278" height="274" rx="55" fill="#9bb5cb"/>
		<rect x="22" y="19" width="276" height="265" rx="54" stroke="#d7e3ec" stroke-width="4" fill="url(#body)"/>
		<ellipse cx="165" cy="248" rx="86" ry="11" fill="#304665" opacity=".12"/>
		<g transform="rotate(-10 160 160)" stroke-linejoin="round">
		<path d="M89 60H242V93H227V249H79V70Z" fill="#b4c6db" stroke="#687e9a" stroke-width="5"/>
		<path d="M89 53H242V83H227V241H79V63Z" fill="#edf5fc" stroke="#9aafca" stroke-width="4"/>
		<rect x="91" y="67" width="124" height="153" rx="9" fill="url(#face)" stroke="#fff" stroke-width="4"/>
		<path d="M104 86H119M128 86H135M175 86H201" stroke="#fff" stroke-width="6" opacity=".7"/>
		<g transform="translate(-7 -6)">%s</g></g></svg>""" % [
			"#fff1ce" if sun else "#d7f6fa", "#ffc02e" if sun else "#26c4ba", "#f05817" if sun else "#1279ac",glyph]
	icon.load_svg_from_string(svg)
	var tex := ImageTexture.create_from_image(icon)
	tex.resource_name = "SunCard" if sun else "GameCard"
	return tex

func _rom_tile() -> void:
	var b := _action("ChooseROM","Browse for a game ROM",Vector2(330,355),Vector2(620,168),_activate.bind(0),true)
	var normal := ConsoleArt.surface(Color("fbfeff"),27,Color("b1cfdf"))
	normal.shadow_color = Color("244a6826")
	normal.shadow_size = 8
	normal.shadow_offset = Vector2(0,4)
	b.add_theme_stylebox_override("normal",normal)
	for state in ["hover","pressed"]:
		b.add_theme_stylebox_override(state,ConsoleArt.surface(Color("e2fbf6"),27,ConsoleArt.RING))
	b.add_theme_stylebox_override("focus",ConsoleArt.ring(ConsoleArt.RING,27))
	_picture(b,_cartridge(false),Vector2(16,10),Vector2(148,148))
	var heading := _label(b,"Choose your ROM",Vector2(181,17),Vector2(425,46),31)
	var games := _label(b,"Omega Ruby Rev 2   /   Ultra Sun",Vector2(182,64),Vector2(420,31),20)
	var browse := _label(b,"Browse files…",Vector2(182,105),Vector2(420,36),20)
	for line in [heading,games,browse]:
		line.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	games.add_theme_color_override("font_color",Color("466783"))
	browse.add_theme_color_override("font_color",ConsoleArt.GREEN)
	buttons.append(b)

func _game_strip() -> void:
	var sun := game=="Ultra Sun"
	var ribbon := Panel.new()
	ribbon.position = Vector2(414,201)
	ribbon.size = Vector2(452,56)
	var back := ConsoleArt.surface(Color("fbfeff"),28,Color("c9ddea"))
	back.shadow_color = Color("0c395936")
	back.shadow_size = 5
	back.shadow_offset = Vector2(0,3)
	ribbon.add_theme_stylebox_override("panel",back)
	add_child(ribbon)
	var badge := _label(ribbon,"Gen 7" if sun else "Gen 6",Vector2(12,10),Vector2(74,36),16)
	badge.add_theme_stylebox_override("normal",ConsoleArt.surface(Color("ffedc5") if sun else Color("ffe2e6"),18,Color.TRANSPARENT))
	badge.add_theme_color_override("font_color",Color("8f4304") if sun else Color("a82642"))
	_label(ribbon,game,Vector2(87,1),Vector2(215,54),21)
	change = _action("ChangeROM","Choose another game ROM",Vector2(714,209),Vector2(140,40),_switch_rom)
	change.add_theme_stylebox_override("normal",ConsoleArt.surface(Color("e1f6f3"),20,Color("abd9d4")))
	_label(change,"Change ROM",Vector2.ZERO,change.size,17).add_theme_color_override("font_color",ConsoleArt.GREEN)
	for i in IDS.size():
		var x: int = CENTERS[i]
		var tile := _action(IDS[i],CAPTIONS[i],Vector2(x-99,337),Vector2(198,201),_activate.bind(i),true)
		var icon: Texture2D = _cartridge(true) if i==1 and sun else ART[i]
		var width := 160 if i<2 else 126
		_picture(tile,icon,Vector2(99-width/2,89-width/2),Vector2(width,width))
		captions.append(_label(tile,CAPTIONS[i],Vector2(0,169),Vector2(198,33),20 if i<2 else 18))
		tile.focus_entered.connect(_pick.bind(i))
		tile.mouse_entered.connect(_focus.bind(i))
		tile.focus_neighbor_top = tile.get_path_to(change)
		buttons.append(tile)
	focus_frame = _picture(self,ConsoleArt.picture("cursor"),Vector2(CENTERS[0]-89,335),Vector2(178,178))

func _ready() -> void:
	name = "ProjectMenu"
	size_flags_vertical = SIZE_EXPAND_FILL
	_picture(self,ConsoleArt.picture("coast"),Vector2.ZERO,Vector2(1280,307))
	_picture(self,ConsoleArt.picture("wordmark"),Vector2(243,36),Vector2(794,226))
	_picture(self,ConsoleArt.picture("deck"),Vector2(0,307),Vector2(1280,363))
	if game.is_empty(): _rom_tile()
	else: _game_strip()
	message = _label(self,"",Vector2(260,553),Vector2(760,43),18)
	help = _action("Guide","Supported game cards" if game.is_empty() else "Playtest in Azahar",Vector2(19,616),Vector2(185,45),_guide)
	_label(help,"ROM guide" if game.is_empty() else "Playtest guide",Vector2(43,0),Vector2(134,45),18)
	var home := _action("Home","Back to first action",Vector2(575,622),Vector2(130,34),_focus.bind(0))
	var left := _action("Previous","Previous action",Vector2(938,622),Vector2(32,34),_step.bind(-1))
	var right := _action("Next","Next action",Vector2(972,622),Vector2(32,34),_step.bind(1))
	_label(self,"Select",Vector2(1009,616),Vector2(72,45),18)
	accept = _action("Confirm","Enter or controller A",Vector2(1108,616),Vector2(151,45),_accept)
	confirm = _label(accept,"",Vector2(44,0),Vector2(98,45),18)
	for i in buttons.size():
		var b := buttons[i]
		b.focus_neighbor_left = b.get_path_to(help if game.is_empty() else buttons[posmod(i-1,buttons.size())])
		b.focus_neighbor_right = b.get_path_to(accept if game.is_empty() else buttons[(i+1)%buttons.size()])
		b.focus_neighbor_bottom = b.get_path_to(home if game.is_empty() else [help,help,home,left,accept][i])
	bottom = [help,home,left,right,accept]
	_pick(choice)
	_focus.call_deferred(choice)

func _switch_rom() -> void:
	requested.emit("source")

func _focus(i: int) -> void:
	if is_visible_in_tree() and buttons[i].is_visible_in_tree():
		buttons[i].grab_focus()

func _step(offset: int) -> void:
	if game.is_empty() and offset<0:
		help.grab_focus()
	else:
		_focus(posmod(choice+offset,buttons.size()))

func _pick(i: int) -> void:
	choice = i
	for b in bottom:
		b.focus_neighbor_top = b.get_path_to(buttons[choice])
	if game.is_empty():
		confirm.text = "Browse"
		_describe()
		return
	change.focus_neighbor_bottom = change.get_path_to(buttons[i])
	var extent := 178 if i<2 else 144
	var dest := Vector2(CENTERS[i]-extent/2,424-extent/2)
	if travel and travel.is_valid(): travel.kill()
	if dest != focus_frame.position:
		travel = create_tween()
		travel.set_parallel()
		travel.tween_property(focus_frame,"size",Vector2(extent,extent),0.115)
		travel.tween_property(focus_frame,"position",dest,0.115).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	for j in captions.size():
		captions[j].add_theme_color_override("font_color",ConsoleArt.GREEN if i==j else ConsoleArt.INK)
	confirm.text = PROMPTS[i]
	_describe()

func _describe() -> void:
	previous = notice.text if notice else ""
	message.text = (ROM_HINT if game.is_empty() else HELP[choice]) if previous.is_empty() else previous
	message.add_theme_font_size_override("font_size",15 if message.text.length()>78 else 18)
	message.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	message.tooltip_text = message.text
	message.add_theme_color_override("font_color",Color("385976") if previous.is_empty() else Color("993b19"))
	message.mouse_filter = MOUSE_FILTER_IGNORE if previous.is_empty() else MOUSE_FILTER_STOP

func _process(_delta: float) -> void:
	if notice and previous != notice.text: _describe()

func _activate(i: int) -> void:
	_pick(i)
	requested.emit("source" if game.is_empty() else IDS[i])

func _accept() -> void:
	_activate(choice)

func _guide() -> void:
	requested.emit("guide")
