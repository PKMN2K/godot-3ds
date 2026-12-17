extends Control
## Shared 400:240 composition for the editor monitor and the game's upper LCD.
const Sequence = preload("sequence.gd")
const Context = preload("res://mte/context.gd")
const FRAME := Vector2(1200, 720)
signal finished
var kind := ""
var row := {}
var values := {}
var textures := {}
var elapsed := 0.0
var timed := false
var video: VideoStreamPlayer
var movie := false
var has_stage := false

func _ready() -> void:
	mouse_filter = MOUSE_FILTER_IGNORE
	clip_contents = true
	resized.connect(_layout_movie)
	set_process(false)

func reset() -> void:
	set_process(false)
	if is_instance_valid(video):
		video.stop()
		video.free()
		video = null
	movie = false
	textures.clear()
	kind = ""
	hide()

func present(page: String, spec: Dictionary, tokens: Dictionary, play: bool, stage_visible := false) -> void:
	var previous := textures.duplicate()
	reset()
	kind = page
	row = spec
	values = tokens
	elapsed = 0.0
	has_stage = stage_visible
	timed = play and kind == "opening"
	for slot in Sequence.SLOTS:
		var path: String = row.get(slot, "")
		if path == "":
			continue
		if path.ends_with(".ogv"):
			movie = true
			if play:
				_movie(path)
		elif previous.has(path):
			textures[path] = previous[path]
		else:
			var img := Sequence.image(path)
			if img:
				textures[path] = ImageTexture.create_from_image(img)
	show()
	set_process(timed)
	queue_redraw()

func _movie(path: String) -> void:
	if not Sequence.supports_video() or not Sequence.valid_path(path, true):
		return
	var stream = ClassDB.instantiate("VideoStreamTheora")
	stream.file = Context.root.path_join(path)
	video = VideoStreamPlayer.new()
	video.expand = true
	video.mouse_filter = MOUSE_FILTER_IGNORE
	add_child(video)
	video.stream = stream
	video.finished.connect(_movie_finished.bind(video.get_instance_id()), CONNECT_DEFERRED | CONNECT_ONE_SHOT)
	video.play()
	_layout_movie()

func _movie_finished(id: int) -> void:
	if is_instance_valid(video) and video.get_instance_id() == id:
		_done()

func _layout_movie() -> void:
	if not is_instance_valid(video):
		return
	var frame := video.get_video_texture()
	if not frame or frame.get_width() == 0 or frame.get_height() == 0:
		video.size = size
		return
	var area := _fit(frame.get_size(), size, row.fit, 1.0, Vector2(0.5, 0.5))
	video.position = area.position
	video.size = area.size

func _done() -> void:
	if timed:
		timed = false
		set_process(false)
		finished.emit()

func _process(delta: float) -> void:
	elapsed += delta
	if movie and is_instance_valid(video):
		_layout_movie()
		if video.is_playing() or elapsed < 0.5:
			return
		_done()
	elif elapsed >= row.seconds:
		_done()
	else:
		queue_redraw()

static func _fit(src: Vector2, dest: Vector2, fit: String, zoom: float, at: Vector2) -> Rect2:
	var ratios := dest / src
	var extent := src * (maxf(ratios.x, ratios.y) if fit == "cover" else minf(ratios.x, ratios.y)) * zoom
	return Rect2((dest - extent) * at, extent)

func _expand(text: String) -> String:
	for key in values:
		text = text.replace("{" + key + "}", str(values[key]))
	return text

func _center(text: String, y: float, px: int, ink: Color, width := 1090.0) -> void:
	var face := ThemeDB.fallback_font
	while px > 16 and face.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x > width:
		px -= 1
	var at := Vector2((FRAME.x - width) / 2, y + px * 0.33)
	draw_string_outline(face, at, text, HORIZONTAL_ALIGNMENT_CENTER, width, px, 8, Color("08162896"))
	draw_string(face, at, text, HORIZONTAL_ALIGNMENT_CENTER, width, px, ink)

func _box(area: Rect2, ink: Color, radius: int) -> void:
	var style := StyleBoxFlat.new()
	style.bg_color = ink
	style.set_corner_radius_all(radius)
	draw_style_box(style, area)

func _draw() -> void:
	if kind == "" or size.x <= 0 or size.y <= 0:
		return
	var bounds := _fit(FRAME, size, "contain", 1.0, Vector2(0.5, 0.5))
	draw_set_transform(bounds.position, 0, bounds.size / FRAME)
	if kind == "professor":
		_dialogue()
		return
	draw_rect(Rect2(Vector2.ZERO, FRAME), Color(row.color))
	var progress := clampf(elapsed / float(row.get("seconds", 1)), 0, 1)
	if movie:
		if not video:
			_center("Theora video", 327, 56, Color.WHITE)
			_center("Play the sequence to view this clip", 409, 34, Color("a5d7e6"))
		return
	var art: Texture2D = textures.get(row.art)
	if art:
		var focus := Vector2(row.get("x", 50), row.get("y", 50)) / 100.0
		var zoom: float = row.get("zoom", 1.0)
		if row.get("effect") == "zoom":
			zoom += 0.12 * progress
		draw_texture_rect(art, _fit(art.get_size(), FRAME, row.fit, zoom, focus), false)
	if kind == "title":
		var logo: Texture2D = textures.get(row.logo)
		if logo:
			var w: float = row.logo_width * 12.0
			var box := _fit(logo.get_size(), Vector2(w, 496), "contain", 1, Vector2(0.5, 0.5))
			box.position += Vector2((1200 - w) / 2, row.logo_y * 7.2 - 248.0)
			draw_texture_rect(logo, box, false)
		_center(_expand(row.text), row.text_y * 7.2, 94, Color(row.ink))
		_box(Rect2(292, 586, 616, 84), Color("09182bcc"), 42)
		_center(row.prompt, 627, 40, Color.WHITE, 556)
	else:
		_center(_expand(row.text), 574 if art else 360, 58, Color.WHITE)
		if timed and row.effect == "fade":
			var opacity := 1.0 - clampf(minf(progress, 1.0 - progress) * 5.0, 0, 1)
			draw_rect(Rect2(Vector2.ZERO, FRAME), Color(0, 0, 0, opacity))

func _dialogue() -> void:
	if not has_stage:
		draw_rect(Rect2(Vector2.ZERO, FRAME), Color("15344a"))
		draw_circle(Vector2(600, 225), 196, Color("20475c"))
		if row.creature != "":
			_center(values.get("creature", row.creature), 217, 56, Color.WHITE)
	var portrait: Texture2D = textures.get(row.portrait)
	if portrait:
		var frame := _fit(portrait.get_size(), Vector2(450, 454), "contain", 1.0, Vector2(0.5, 1))
		frame.position.x += 32 if row.creature != "" else 375
		draw_texture_rect(portrait, frame, false)
	elif not has_stage and row.creature == "":
		_center(_expand(row.speaker), 223, 68, Color("b8efe1"))
	_box(Rect2(40, 444, 1120, 250), Color("0c2039f5"), 28)
	var face := ThemeDB.fallback_font
	var speaker := _expand(row.speaker)
	var name_size := 35
	while name_size > 14 and face.get_string_size(speaker, HORIZONTAL_ALIGNMENT_LEFT, -1, name_size).x > 1032:
		name_size -= 1
	var text := _expand(row.text)
	var px := 34
	var flags := TextServer.BREAK_MANDATORY | TextServer.BREAK_WORD_BOUND | TextServer.BREAK_ADAPTIVE
	while px > 14 and face.get_multiline_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, 1032, px, -1, flags).y > 158:
		px -= 1
	draw_string(face, Vector2(84, 503), speaker, HORIZONTAL_ALIGNMENT_LEFT, 1032, name_size, Color("74e8cb"))
	draw_multiline_string(face, Vector2(84, 548), text, HORIZONTAL_ALIGNMENT_LEFT, 1032, px, -1, Color.WHITE, flags)
