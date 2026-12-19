extends Control
## One shared route for touch, mouse, keyboard and controller.
signal requested(command: String)
const ConsoleArt = preload("console_theme.gd")
const IDS := ["standalone","source","open","restore","backups"]
const CAPTIONS := ["New standalone","New from 3DS","Open project","Restore checkpoint","Asset backups"]
const PROMPTS := ["Create","Select","Open","Restore","Browse"]
const HELP := [
	"Start with a blank map and build a standalone .cia game.",
	"Choose an Omega Ruby Rev 2 image to create a .3ds project.",
	"Open a .mteproj file and recover missing assets from backups.",
	"Restore a .mtepack checkpoint into a new project folder.",
	"Browse your asset backups or restore an editable copy."
]
static var ART := [ConsoleArt.picture("standalone"),ConsoleArt.picture("source"),ConsoleArt.picture("open"),ConsoleArt.picture("restore"),ConsoleArt.picture("backups")]
var buttons: Array[Button] = []
var captions: Array[Label] = []
var choice := 2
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

func _ready() -> void:
	name = "ProjectMenu"
	size_flags_vertical = SIZE_EXPAND_FILL
	_picture(self,ConsoleArt.picture("coast"),Vector2.ZERO,Vector2(1280,307))
	_picture(self,ConsoleArt.picture("wordmark"),Vector2(243,36),Vector2(794,226))
	_picture(self,ConsoleArt.picture("deck"),Vector2(0,307),Vector2(1280,363))
	for i in IDS.size():
		var x := 640 + (i-2)*207
		var tile := _action(IDS[i],CAPTIONS[i],Vector2(x-99,337),Vector2(198,201),_activate.bind(i),true)
		_picture(tile,ART[i],Vector2(19,9),Vector2(160,160))
		captions.append(_label(tile,CAPTIONS[i],Vector2(0,169),Vector2(198,33),20))
		tile.focus_entered.connect(_pick.bind(i))
		tile.mouse_entered.connect(_focus.bind(i))
		buttons.append(tile)
	focus_frame = _picture(self,ConsoleArt.picture("cursor"),Vector2(551,335),Vector2(178,178))
	message = _label(self,"",Vector2(260,554),Vector2(760,42),18)
	help = _action("Guide","Playtest in Azahar",Vector2(19,616),Vector2(185,45),_guide)
	_label(help,"Playtest guide",Vector2(43,0),Vector2(134,45),18)
	var home := _action("Home","Return to Open project",Vector2(575,622),Vector2(130,34),_focus.bind(2))
	var left := _action("Previous","Previous action",Vector2(938,622),Vector2(32,34),_step.bind(-1))
	var right := _action("Next","Next action",Vector2(972,622),Vector2(32,34),_step.bind(1))
	_label(self,"Select",Vector2(1009,616),Vector2(72,45),18)
	accept = _action("Confirm","Enter or controller A",Vector2(1108,616),Vector2(151,45),_accept)
	confirm = _label(accept,"",Vector2(44,0),Vector2(98,45),18)
	for i in buttons.size():
		var b := buttons[i]
		b.focus_neighbor_left = b.get_path_to(buttons[posmod(i-1,buttons.size())])
		b.focus_neighbor_right = b.get_path_to(buttons[(i+1)%buttons.size()])
		b.focus_neighbor_bottom = b.get_path_to([help,help,home,left,accept][i])
	bottom = [help,home,left,right,accept]
	_pick(choice)
	_focus.call_deferred(choice)

func _focus(i: int) -> void:
	if is_visible_in_tree() and buttons[i].is_visible_in_tree():
		buttons[i].grab_focus()

func _step(offset: int) -> void:
	_focus(posmod(choice+offset,buttons.size()))

func _pick(i: int) -> void:
	choice = i
	if not is_instance_valid(focus_frame):
		return
	var dest := Vector2(551+(i-2)*207,335)
	if travel and travel.is_valid(): travel.kill()
	if dest != focus_frame.position:
		travel = create_tween()
		travel.tween_property(focus_frame,"position",dest,0.115).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	for j in captions.size():
		captions[j].add_theme_color_override("font_color",ConsoleArt.GREEN if i==j else ConsoleArt.INK)
	for b in bottom:
		b.focus_neighbor_top = b.get_path_to(buttons[choice])
	confirm.text = PROMPTS[i]
	if notice: notice.text = ""
	_describe()

func _describe() -> void:
	previous = notice.text if notice else ""
	message.text = HELP[choice] if previous.is_empty() else previous
	message.tooltip_text = message.text
	message.add_theme_color_override("font_color",Color("385976") if previous.is_empty() else Color("993b19"))
	message.mouse_filter = MOUSE_FILTER_IGNORE if previous.is_empty() else MOUSE_FILTER_STOP

func _process(_delta: float) -> void:
	if notice and previous != notice.text: _describe()

func _activate(i: int) -> void:
	_pick(i)
	requested.emit(IDS[i])

func _accept() -> void:
	_activate(choice)

func _guide() -> void:
	requested.emit("guide")
