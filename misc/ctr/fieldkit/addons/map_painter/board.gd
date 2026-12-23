@tool
extends Control
## Zoomable XZ editing canvas. One drag is a single document transaction.
const Scenery = preload("scenery.gd")
const Brush = preload("brush.gd")
const Tiles = preload("tiles.gd")
const Document = preload("document.gd")
const NONE := Vector2i(-9999, -9999)
const MINT := Color("64efca")
const INK := Color("102439")
const AMBER := Color("ffcd5c")

signal changed
signal hovered(at: Vector2i)
signal zoomed(factor: float)
signal place(at: Vector2i, kind: String, index: int)
signal sampled(code: String)
signal issue(text: String)

var doc
var id := ""
var code := "p"
var tool := "brush"
var width := 1
var events := true
var blocks := false
var grid := true
var cell := 30.0
var offset := Vector2.ZERO
var hover := NONE
var anchor := NONE
var last := NONE
var moving := -1
var drag_code := ""
var borders := preload("borders.gd").new()
var automatic := true
var active_borders
var panning := false
var backdrop: Texture2D
var auto_fit := true
var area: Rect2i
var map: Dictionary:
	get: return doc.maps[id] if doc and doc.maps.has(id) else {}


func _ready() -> void:
	clip_contents = true
	focus_mode = FOCUS_CLICK
	mouse_default_cursor_shape = CURSOR_CROSS
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	custom_minimum_size = Vector2(240, 170)
	size_flags_horizontal = SIZE_EXPAND_FILL
	size_flags_vertical = SIZE_EXPAND_FILL
	resized.connect(func():
		if auto_fit: fit()
		else: _limit_pan())
	mouse_exited.connect(func():
		hover = NONE
		hovered.emit(hover)
		queue_redraw())
	visibility_changed.connect(func():
		if not is_visible_in_tree(): end_stroke())


func display(key: String, reset := true) -> void:
	end_stroke()
	id = key
	if not map.is_empty():
		area = Brush.bounds(map)
		var path := "res://addons/map_painter/underlays/%s.webp" % id
		backdrop = null
		# The portable editor loads its two sample backdrops without an import cache.
		if id.is_valid_filename():
			if FileAccess.file_exists(path):
				var image := Image.new()
				if image.load_webp_from_buffer(FileAccess.get_file_as_bytes(path))==OK:
					backdrop = ImageTexture.create_from_image(image)
			elif ResourceLoader.exists(path):
				backdrop = load(path)
	if reset:
		fit()
	queue_redraw()


func fit() -> void:
	if area.size.x < 1 or area.size.y < 1:
		return
	auto_fit = true
	var room := (size - Vector2(38, 38)) / Vector2(area.size)
	cell = clampf(floorf(minf(room.x, room.y)), 2, 96)
	offset = ((size - Vector2(area.size) * cell) * 0.5).floor()
	zoomed.emit(cell)
	queue_redraw()


func zoom(factor: float, pivot := Vector2(-1, -1)) -> void:
	if pivot.x < 0:
		pivot = size * 0.5
	auto_fit = false
	var next := clampf(roundf(cell * factor), 2, 128)
	if next == cell:
		next = clampf(cell + signf(factor - 1), 2, 128)
	offset = (pivot - (pivot - offset) * next / cell).round()
	cell = next
	_limit_pan()
	zoomed.emit(cell)


func _limit_pan() -> void:
	var full := Vector2(area.size) * cell
	var margin := Vector2(minf(full.x, 90.0), minf(full.y, 90.0))
	offset = offset.clamp(margin - full, size - margin).round()
	queue_redraw()


func _cell_at(pos: Vector2) -> Vector2i:
	return Vector2i(((pos - offset) / cell).floor()) + area.position


func _screen(p: Vector2) -> Vector2:
	return offset + (p - Vector2(area.position)) * cell


func _rect(pos: Vector2i) -> Rect2:
	return Rect2(_screen(Vector2(pos)), Vector2.ONE * cell)


func event_at(p: Vector2i) -> int:
	var best := -1
	var dist := 0.86
	var center := Vector2(p) + Vector2(0.5, 0.5)
	for i in map.events.size():
		var e: Dictionary = map.events[i]
		if e.kind == "warp" and _zone(e.zone).has_point(center):
			return i
		var delta := _pt(e.at).distance_to(center)
		if delta < dist:
			dist = delta
			best = i
	return best


func _gui_input(event: InputEvent) -> void:
	if map.is_empty():
		return
	if event is InputEventMouseMotion:
		if panning:
			auto_fit = false
			offset += event.relative
			_limit_pan()
			return
		var point := _cell_at(event.position)
		if point == hover:
			return
		hover = point
		hovered.emit(hover)
		if anchor != NONE and code.begins_with("prop:"):
			var clipped := point.clamp(area.position, area.end - Vector2i.ONE)
			var steps := maxi(absi(last.x-clipped.x), absi(last.y-clipped.y))
			for step in range(1,steps+1):
				_paint_object(Vector2i(Vector2(last).lerp(Vector2(clipped),float(step)/steps).round()),false)
			last = clipped
		elif anchor != NONE and moving < 0 and code.length() == 1 and tool in ["brush", "erase"]:
			var clipped := point.clamp(area.position, area.end - Vector2i.ONE)
			Brush.line(map, Brush.layer(code), last, clipped, drag_code, width, active_borders)
			if active_borders: active_borders.apply(map)
			last = clipped
		queue_redraw()
		return
	if not event is InputEventMouseButton:
		return
	var pos: Vector2 = event.position
	var button: int = event.button_index
	if button == MOUSE_BUTTON_MIDDLE or (event.pressed and button == MOUSE_BUTTON_LEFT and Input.is_key_pressed(KEY_SPACE)):
		panning = event.pressed
		accept_event()
		return
	if not event.pressed:
		if button == MOUSE_BUTTON_LEFT or button == MOUSE_BUTTON_RIGHT:
			panning = false
			end_stroke()
		return
	if button == MOUSE_BUTTON_WHEEL_UP or button == MOUSE_BUTTON_WHEEL_DOWN:
		zoom(1.2 if button == MOUSE_BUTTON_WHEEL_UP else 1.0 / 1.2, pos)
		accept_event()
		return
	if button not in [MOUSE_BUTTON_LEFT, MOUSE_BUTTON_RIGHT] or panning:
		return
	grab_focus()
	hover = _cell_at(pos)
	if not area.has_point(hover):
		return
	if event.alt_pressed:
		if code.begins_with("prop:"):
			var index := Scenery.hit(map,hover)
			if index >= 0:
				sampled.emit(Scenery.key(int(map.scenery[index][2])))
			else:
				issue.emit("Alt-click an object to sample it.")
			return
		for key in ["block", "detail", "ground"]:
			var picked := Brush.read(map, key, hover)
			if picked != ".":
				sampled.emit(picked)
				return
		issue.emit("No painted tile here. Alt-click samples your edits.")
		return
	start_stroke(hover, button == MOUSE_BUTTON_RIGHT)
	accept_event()


func _paint_object(at: Vector2i, report: bool) -> void:
	if drag_code == ".":
		var index := Scenery.hit(map,at)
		if index >= 0:
			map.scenery.remove_at(index)
			if map.scenery.is_empty(): map.erase("scenery")
	else:
		var problem := Scenery.stamp(map,drag_code,at)
		if report and problem: issue.emit(problem)


func start_stroke(at: Vector2i, erase: bool) -> void:
	if anchor != NONE or not area.has_point(at):
		return
	hover = at
	if code.begins_with("prop:"):
		anchor = at
		last = at
		drag_code = "." if erase or tool == "erase" else code
		doc.begin(id, [id])
		_paint_object(at,true)
		queue_redraw()
		return
	if code.length() > 1:
		var index := event_at(at)
		if erase or code == "select":
			if index == -1:
				issue.emit("Click a marker to edit its event. Drag it to move.")
				return
			if erase:
				place.emit(at, map.events[index].kind, index)
				return
			moving = index
			anchor = at
		elif code == "spawn":
			var point := Vector2(at) + Vector2(0.5, 0.5)
			if not Document.free_at(map, point) or _inside_gate(point):
				issue.emit("Choose open ground away from objects and warps.")
				return
			doc.begin(id, [id])
			map.spawn = [point.x, point.y]
			if doc.finish(): changed.emit()
		elif index >= 0:
			place.emit(at, map.events[index].kind, index)
		else:
			place.emit(at, code, -1)
		queue_redraw()
		return
	anchor = at
	last = at
	drag_code = "." if erase or tool == "erase" else code
	doc.begin(id, [id])
	var key := Brush.layer(code)
	active_borders = borders if automatic and key == "ground" and not borders.families.is_empty() else null
	if tool == "fill":
		Brush.flood(map, key, at, drag_code, active_borders)
		end_stroke()
	elif tool != "rect":
		Brush.line(map, key, at, at, drag_code, width, active_borders)
		if active_borders: active_borders.apply(map)
	queue_redraw()


func _inside_gate(point: Vector2) -> bool:
	for e in map.events:
		if e.kind == "warp" and _zone(e.zone).has_point(point):
			return true
	return false


func end_stroke() -> void:
	panning = false
	if anchor == NONE:
		return
	var first := anchor
	anchor = NONE
	if moving >= 0:
		var index := moving
		moving = -1
		if hover == first:
			place.emit(first, map.events[index].kind, index)
		elif area.has_point(hover):
			_move_event(index, hover)
		queue_redraw()
		return
	if code.begins_with("prop:"):
		if doc.finish(): changed.emit()
		queue_redraw()
		return
	if tool == "rect" and hover != NONE:
		Brush.rectangle(map, Brush.layer(code), first, hover, drag_code, active_borders)
	if active_borders:
		active_borders.apply(map)
		active_borders = null
	if drag_code == "h" and map.get("encounters", []).is_empty():
		for row in doc.maps.values():
			if not row.get("encounters", []).is_empty():
				map.encounters = row.encounters.duplicate(true)
				break
	Brush.cleanup(map)
	if doc.finish(): changed.emit()
	queue_redraw()


func _move_event(index: int, at: Vector2i) -> void:
	var copy := map.duplicate(true)
	var event: Dictionary = copy.events.pop_at(index)
	if event.get("embedded", false):
		issue.emit("This object's artwork is built into the 3D map.")
		return
	var point := Vector2(at) + Vector2(0.5, 0.5)
	if not Document.free_at(copy, point) or point.distance_to(_pt(map.spawn)) < 0.75 or _inside_gate(point):
		issue.emit("Move the event to an open tile away from the spawn.")
		return
	doc.begin(id, [id])
	event.at = [point.x, point.y]
	if event.kind == "warp":
		event.zone = [at.x, at.y, at.x + 1, at.y + 1]
	map.events[index] = event
	if doc.finish(): changed.emit()


func _pt(pair: Array) -> Vector2:
	return Vector2(pair[0], pair[1])


func _zone(z: Array) -> Rect2:
	return Rect2(z[0], z[1], z[2] - z[0], z[3] - z[1])


func _overlay(box: Rect2, color: Color) -> void:
	draw_rect(Rect2(_screen(box.position), box.size * cell), color)


func _marker(kind: String, point: Vector2) -> void:
	var center := _screen(point)
	var icon := clampf(cell * 0.84, 12, 36)
	var tint := MINT if kind == "spawn" else (AMBER if kind == "warp" else Color("fbfaf2"))
	draw_circle(center + Vector2(0, 2), icon * 0.70, Color("12284070"), true, -1, true)
	draw_circle(center, icon * 0.67, tint, true, -1, true)
	draw_circle(center, icon * 0.56, INK, true, -1, true)
	Tiles.paint(self, kind, Rect2((center - Vector2.ONE * icon * 0.5).round(), Vector2.ONE * icon))


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Color("e9f3fa"))
	for x in range(8,int(size.x),16):
		draw_line(Vector2(x,0),Vector2(x,size.y),Color("83b1d42b"))
	for y in range(8,int(size.y),16):
		draw_line(Vector2(0,y),Vector2(size.x,y),Color("83b1d42b"))
	if map.is_empty():
		return
	var frame := Rect2(offset, Vector2(area.size) * cell)
	draw_rect(frame.grow(6), Color("bed4e3"))
	draw_rect(frame.grow(5), Color.WHITE)
	draw_rect(frame.grow(1), Color("7394ad"), false, 1)
	var from := _cell_at(Vector2.ZERO).max(area.position)
	var until := (_cell_at(size) + Vector2i.ONE).min(area.end)
	if backdrop:
		draw_texture_rect(backdrop, frame, false)
	else:
		draw_rect(frame, Color("9edb78"))
	for y in range(from.y, until.y):
		for x in range(from.x, until.x):
			var p := Vector2i(x, y)
			var r := _rect(p)
			var ground := Brush.read(map, "ground", p)
			var detail := Brush.read(map, "detail", p)
			if ground != "." or not backdrop:
				Tiles.paint(self, "g" if ground == "." else ground, r, x * 159 + y)
			if map.has("rooms"):
				preload("room_plan.gd").draw_cell(self,map.rooms,p-area.position,r)
			if detail != ".":
				Tiles.paint(self, detail, r, x * 13 + y)
			if Brush.read(map, "block", p) == "#":
				Tiles.paint(self, "#", r)
			elif blocks and (Brush.Terrain.base(ground) == "w" or detail in "trf"):
				draw_rect(r, Color("ef486867"))
	var visible_cells := Rect2i(from,until-from)
	for item in map.get("scenery",[]):
		var slot := Scenery.key(int(item[2]))
		var dim: Array = map.scenery_palette[slot]
		var footprint := Scenery.rect(item,dim)
		if not visible_cells.intersects(footprint): continue
		var r := _rect(footprint.position)
		r.size *= Vector2(footprint.size)
		Tiles.paint(self,slot,r)
		if blocks:
			for wall in Scenery.walls(dim):
				draw_rect(Rect2(r.position+Vector2(wall.position)*cell,Vector2(wall.size)*cell),Color("ef486867"))
		if code.begins_with("prop:"): draw_rect(r, Color("10243980"),false,1)
	if blocks:
		for box in map.get("barriers", []):
			_overlay(_zone(box), Color("f44d6777"))
		for house in map.get("houses", []):
			_overlay(Rect2(_pt(house.at) - Vector2(2.95, 2.0), Vector2(5.9, 4.35)), Color("f44d6780"))
		for tree in map.get("trees", []):
			_overlay(Rect2(_pt(tree) - Vector2.ONE * 0.58, Vector2.ONE * 1.16), Color("f44d6799"))
		for e in map.events:
			if e.kind != "warp": draw_circle(_screen(_pt(e.at)), 0.75 * cell, Color("f44d6799"))
	if grid and cell >= 7:
		for x in range(from.x, until.x + 1):
			var u := _screen(Vector2(x, 0)).x
			draw_line(Vector2(u, frame.position.y), Vector2(u, frame.end.y), Color("14273842"))
		for y in range(from.y, until.y + 1):
			var v := _screen(Vector2(0, y)).y
			draw_line(Vector2(frame.position.x, v), Vector2(frame.end.x, v), Color("14273842"))
	if events:
		for e in map.events:
			if e.kind == "warp":
				var gate := _zone(e.zone)
				_overlay(gate, Color("ffc34263"))
				_marker("warp", gate.get_center().clamp(Vector2(area.position) + Vector2.ONE * 0.4, Vector2(area.end) - Vector2.ONE * 0.4))
			else:
				_marker(e.kind, _pt(e.at))
		_marker("spawn", _pt(map.spawn))
	if area.has_point(hover):
		var r := _rect(hover)
		if code.begins_with("prop:"):
			if tool == "erase" or (anchor != NONE and drag_code == "."):
				var index := Scenery.hit(map,hover)
				if index >= 0:
					var item: Array = map.scenery[index]
					var footprint := Scenery.rect(item,map.scenery_palette[Scenery.key(int(item[2]))])
					r = _rect(footprint.position)
					r.size *= Vector2(footprint.size)
			elif map.get("scenery_palette",{}).has(code):
				var dim: Array = map.scenery_palette[code]
				r.size *= Vector2(dim[0],dim[1])
		elif anchor != NONE and tool == "rect":
			r = r.merge(_rect(anchor))
		elif tool in ["brush", "erase"] and code.length() == 1:
			r = _rect(hover - Vector2i.ONE * (width >> 1))
			r.size *= width
		r = r.intersection(frame)
		draw_rect(r, Color("ffffff36"))
		draw_rect(r.grow(1), INK, false, 4)
		draw_rect(r, Color.WHITE, false, 2)
