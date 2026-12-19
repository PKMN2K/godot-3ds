@tool
extends RefCounted
## A cell is identified by the integer world coordinates of its NW corner.
## Only added strokes belong to paint. Erasing '.' exposes the original map.
const Terrain = preload("terrain.gd")
const GROUND := Terrain.BASES
# Arrows point uphill. The packed tags describe the downhill direction.
const TRAVEL := {"^":0x6c, "v":0x6b, "<":0x69, ">":0x6a, "|":0x6d, "-":0x6e}
const DOWNHILL := {"^":Vector2i.DOWN, "v":Vector2i.UP, "<":Vector2i.RIGHT, ">":Vector2i.LEFT}
const DETAIL := "trfxh^v<>|-"
const LAYERS := ["ground", "detail", "block"]


static func layer(code: String) -> String:
	if code in GROUND or Terrain.extra(code):
		return "ground"
	return "detail" if code in DETAIL else "block"


static func bounds(map: Dictionary) -> Rect2i:
	var b: Array = map.bounds
	return Rect2i(int(b[0]), int(b[1]), int(b[2] - b[0]), int(b[3] - b[1]))


static func read(map: Dictionary, key: String, p: Vector2i) -> String:
	var rows: Array = map.get("paint", {}).get(key, [])
	var pos := p - Vector2i(int(map.bounds[0]), int(map.bounds[1]))
	if pos.y < 0 or pos.x < 0 or pos.y >= rows.size() or pos.x >= rows[pos.y].length():
		return "."
	return rows[pos.y][pos.x]


static func _write(map: Dictionary, key: String, p: Vector2i, code: String) -> void:
	var box := bounds(map)
	if not box.has_point(p) or read(map, key, p) == code:
		return
	if not map.has("paint"):
		map.paint = {}
	if not map.paint.has(key):
		var init := []
		init.resize(box.size.y)
		init.fill(".".repeat(box.size.x))
		map.paint[key] = init
	var rows: Array = map.paint[key]
	var q := p - box.position
	var row: String = rows[q.y]
	rows[q.y] = row.left(q.x) + code + row.substr(q.x + 1)


static func line(map: Dictionary, key: String, a: Vector2i, b: Vector2i, code: String, width: int, borders = null) -> void:
	# Interpolate when a fast mouse crosses several cells between input events.
	var steps := maxi(absi(a.x - b.x), absi(a.y - b.y))
	var extent := Vector2i.ONE * (width >> 1)
	for i in steps + 1:
		var point := Vector2i(Vector2(a).lerp(Vector2(b), float(i) / maxi(1, steps)).round())
		rectangle(map, key, point - extent, point - extent + Vector2i.ONE * (width - 1), code, borders)


static func rectangle(map: Dictionary, key: String, a: Vector2i, b: Vector2i, code: String, borders = null) -> void:
	var area := Rect2i(a, Vector2i.ZERO).expand(b)
	area.size += Vector2i.ONE
	area = area.intersection(bounds(map))
	for y in range(area.position.y, area.end.y):
		for x in range(area.position.x, area.end.x):
			var at := Vector2i(x, y)
			_write(map, key, at, code)
			if borders:
				borders.touch(at)


static func flood(map: Dictionary, key: String, at: Vector2i, code: String, borders = null) -> void:
	var box := bounds(map)
	var old := read(map, key, at)
	if old == code or not box.has_point(at) or (borders and borders.same(old,code)):
		return
	var frontier := [at]
	while not frontier.is_empty():
		var p: Vector2i = frontier.pop_back()
		if not box.has_point(p):
			continue
		var current := read(map,key,p)
		if current != old and not (borders and borders.same(old,current)):
			continue
		_write(map, key, p, code)
		if borders:
			borders.touch(p)
		for vec in [Vector2i.UP, Vector2i.DOWN, Vector2i.LEFT, Vector2i.RIGHT]:
			frontier.append(p + vec)


static func cleanup(map: Dictionary) -> void:
	if map.has("paint"):
		for key in LAYERS:
			if map.paint.has(key) and "".join(map.paint[key]).replace(".", "").is_empty():
				map.paint.erase(key)
		if map.paint.is_empty():
			map.erase("paint")


static func make_map(title: String, w: int, h: int, preset: int, encounters: Array) -> Dictionary:
	var mid := Vector2i(w >> 1, h >> 1)
	var map := {"name": title, "bounds": [0, 0, w, h], "events": [],
		"spawn": [mid.x + 0.5, mid.y + 0.5], "encounters": encounters.duplicate(true)}
	if preset == 0:
		return map
	rectangle(map, "ground", Vector2i(0, mid.y - 1), Vector2i(w - 1, mid.y), "p")
	rectangle(map, "ground", Vector2i(mid.x, 0), Vector2i(mid.x + 1, h - 1), "p")
	if preset == 2:
		var river := maxi(1, mid.x >> 1)
		rectangle(map, "ground", Vector2i(river - 1, 0), Vector2i(river + 2, h - 1), "s")
		rectangle(map, "ground", Vector2i(river, 0), Vector2i(river + 1, h - 1), "w")
		rectangle(map, "ground", Vector2i(river, mid.y - 1), Vector2i(river + 1, mid.y), "b")
	if not encounters.is_empty():
		rectangle(map, "detail", mid + Vector2i(2, 2), Vector2i(w - 2, h - 2), "h")
	for x in range(1, w - 1, 2):
		if absi(x - mid.x) > 1:
			for z in [0, h - 1]:
				if read(map, "ground", Vector2i(x, z)) == ".":
					_write(map, "detail", Vector2i(x, z), "t")
	for z in range(1, mid.y - 1):
		_write(map, "detail", Vector2i(w - 2, z), "x" if z % 3 != 0 else "r")
	return map
