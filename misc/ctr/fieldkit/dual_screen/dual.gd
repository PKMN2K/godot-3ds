extends Control
## Desktop two-screen presentation. Coordinates in the displays stay proportional
## to 400 x 240 and 320 x 240. Only the lower display dispatches pointer actions.

const Game = preload("res://game/main.gd")
const Upper = preload("upper.gd")
const Touch = preload("touch.gd")
const TOP := Vector2(400, 240)
const BOTTOM := Vector2(320, 240)
const SUPERSAMPLE := 3
const MINT := Color("65ebc9")
const LABEL := Color("b6cee0")

var game := Game.new()
var touch := Touch.new()
var upper := SubViewport.new()
var lower := SubViewport.new()
var top_rect := Rect2()
var touch_rect := Rect2()
var layout_button := Rect2()
var stacked := false
var manual_layout := false
var _previous := []
var _bold := FontVariation.new()


func _ready() -> void:
	# Let the host resize freely. Single-screen scenes use the project's regular stretch.
	if get_viewport() == get_window():
		get_window().content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	_bold.base_font = ThemeDB.fallback_font
	_bold.variation_embolden = 0.68
	_screen(upper, TOP, false)
	_screen(lower, BOTTOM, true)
	# Use the existing controller, battle logic, input map, saves and content.
	game.hud.free()
	game.hud = Upper.new()
	upper.add_child(game)
	touch.game = game
	lower.add_child(touch)
	resized.connect(_layout)
	get_window().focus_exited.connect(touch.release_pad)
	_layout()


func _screen(screen: SubViewport, logical: Vector2, flat: bool) -> void:
	screen.size = Vector2i(logical * SUPERSAMPLE)
	screen.disable_3d = flat
	screen.own_world_3d = not flat
	screen.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	screen.audio_listener_enable_2d = not flat
	screen.audio_listener_enable_3d = not flat
	add_child(screen)


func _layout() -> void:
	touch.release_pad()
	if not manual_layout:
		stacked = size.x < size.y * 1.22
	var gap := clampf(roundf(minf(size.x, size.y) * 0.028), 8, 28)
	var pad := gap * 1.4
	var chrome := minf(108, size.y * 0.18)
	var logical := Vector2(400, 480) if stacked else Vector2(720, 240)
	var space := size - Vector2(2 * pad, chrome) - (Vector2.DOWN if stacked else Vector2.RIGHT) * gap
	var factor := maxf(0.1, minf(space.x / logical.x, space.y / logical.y))
	var top := (TOP * factor).round()
	var bottom := (BOTTOM * factor).round()
	var origin_y := roundf((size.y - (top.y * 2 + gap if stacked else top.y)) / 2.0)
	var origin_x := roundf((size.x - (top.x if stacked else top.x + bottom.x + gap)) / 2.0)
	top_rect = Rect2(Vector2(origin_x, origin_y), top)
	var at := Vector2(roundf((size.x - bottom.x) / 2), top_rect.end.y + gap) if stacked else Vector2(top_rect.end.x + gap, origin_y)
	touch_rect = Rect2(at, bottom)
	var right := maxf(top_rect.end.x, touch_rect.end.x)
	layout_button = Rect2(right - 142, origin_y - 40, 142, 29)
	queue_redraw()


func toggle_layout() -> void:
	manual_layout = true
	stacked = not stacked
	_layout()


func _process(_delta: float) -> void:
	var current := [game.mode, game.cursor, game.gamepad, game.sound_on, game.message, game.field.map_id, game.director.phase, game.director.index]
	if _previous != current:
		_previous = current
		if game.mode != "field":
			touch.release_pad()
		touch.queue_redraw()
		queue_redraw()


func _point(pos: Vector2) -> Vector2:
	return (pos - touch_rect.position) / touch_rect.size * BOTTOM


func _press(pos: Vector2, pointer: int) -> void:
	if layout_button.has_point(pos):
		toggle_layout()
	elif touch_rect.has_point(pos):
		touch.press(_point(pos), pointer)


func _input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_F6:
		toggle_layout()
		get_viewport().set_input_as_handled()
		return
	if event is InputEventKey or event is InputEventJoypadButton or event is InputEventJoypadMotion:
		game._input(event)
		return
	# Handle native touches once even on devices emulating left clicks.
	if event.device == InputEvent.DEVICE_ID_EMULATION:
		return
	if event is InputEventScreenTouch:
		if event.pressed:
			_press(event.position, event.index)
		else:
			touch.release_pad(event.index)
	elif event is InputEventScreenDrag:
		touch.drag(_point(event.position), event.index)
	elif event is InputEventMouseButton:
		if event.button_index == MOUSE_BUTTON_LEFT:
			if event.pressed:
				_press(event.position, -1)
			else:
				touch.release_pad(-1)
		elif event.pressed and event.button_index == MOUSE_BUTTON_RIGHT:
			touch.release_pad()
			game.command("back")
		elif event.pressed and touch_rect.has_point(event.position):
			if event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
				game.command("down")
			elif event.button_index == MOUSE_BUTTON_WHEEL_UP:
				game.command("up")
	elif event is InputEventMouseMotion:
		touch.drag(_point(event.position), -1)
		var clickable := layout_button.has_point(event.position) or touch_rect.has_point(event.position)
		mouse_default_cursor_shape = CURSOR_POINTING_HAND if clickable else CURSOR_ARROW


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Color("09182b"))
	if top_rect.size.x == 0:
		return
	# Quiet contour lines and a thin rim keep the two images separate at any scale.
	for i in range(12):
		draw_arc(Vector2(size.x * 0.94, -size.y * 0.48), size.y * (0.65 + i * 0.036), 0, PI, 128, Color("112c42"), 1.4, true)
		draw_arc(Vector2(size.x * 0.09, size.y * 1.47), size.y * (0.63 + i * 0.04), PI, TAU, 128, Color("112c42"), 1.4, true)
	var rim := StyleBoxFlat.new()
	rim.bg_color = Color("365268")
	rim.set_corner_radius_all(5)
	for screen in [top_rect, touch_rect]:
		draw_style_box(rim, screen.grow(3))
	draw_texture_rect(upper.get_texture(), top_rect, false)
	draw_texture_rect(lower.get_texture(), touch_rect, false)
	var title := top_rect.position + Vector2(0, -20)
	draw_circle(title + Vector2(8, -6), 8, MINT)
	draw_circle(title + Vector2(8, -6), 4.5, Color("0a1c32"))
	draw_string(_bold, title + Vector2(26, 0), game.config.title, HORIZONTAL_ALIGNMENT_LEFT, top_rect.size.x - 175, 18, Color.WHITE)
	var box := StyleBoxFlat.new()
	box.bg_color = Color("1c354d")
	box.set_corner_radius_all(8)
	draw_style_box(box, layout_button)
	var icon := layout_button.position + Vector2(12, 7)
	for i in 2:
		var shape := Rect2(icon + (Vector2(10 * i, 3) if stacked else Vector2(0, 9 * i)), Vector2(8, 10) if stacked else Vector2(16, 7))
		draw_rect(shape, MINT if i == 0 else LABEL, false, 1.6)
	draw_string(_bold, layout_button.position + Vector2(39, 19), "Side by side" if stacked else "Stack screens", HORIZONTAL_ALIGNMENT_LEFT, 100, 14, Color.WHITE)
	var guide := "Arrows / WASD   Move       Z   Confirm       X   Back       Tab   Menu       Shift   Run"
	if game.gamepad:
		guide = "Stick   Move       A   Confirm       B   Back       Y   Menu       X   Run"
	if top_rect.size.x < 640 and stacked:
		guide = "A  Confirm     B  Back     Y  Menu     X  Run" if game.gamepad else "Z  Confirm     X  Back     Tab  Menu     Shift  Run"
	var width := maxf(top_rect.end.x, touch_rect.end.x) - top_rect.position.x
	draw_string(_bold, Vector2(top_rect.position.x, touch_rect.end.y + 31), guide, HORIZONTAL_ALIGNMENT_CENTER, width, 14, LABEL)
