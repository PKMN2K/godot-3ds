@tool
extends RefCounted
## One transaction may touch several maps, for instance the two ends of a gate.
## History snapshots never share editable arrays with the working copy.

const Records = preload("../field_guide/records.gd")
const Scenery = preload("scenery.gd")
const Brush = preload("brush.gd")
const Rooms = preload("room_plan.gd")
const LAYERS := {"ground": ".gpscwb", "detail": "." + Brush.DETAIL, "block": ".#"}
const RADIUS := 0.32
const HISTORY_LIMIT := 48

var maps := {}
var backup_path: String
var draft_path: String
var _path: String
var _source := ""
var _baseline := {}
var _pending := {}
var _undo := []
var _redo := []
var _draft_hash := ""


func _init(path := "res://data/maps.json") -> void:
	_path = path
	var key := ProjectSettings.globalize_path(path).sha256_text().left(16)
	backup_path = "user://map-painter-%s.bak" % key
	draft_path = "user://map-painter-%s.draft" % key


func load_maps(validate_only := false) -> String:
	var source := FileAccess.get_file_as_string(_path)
	var table = JSON.parse_string(source)
	if not table is Dictionary or table.is_empty() or Records.index(source).size() != table.size():
		return "Check %s for missing data, invalid JSON or repeated keys." % _path
	if validate_only:
		# Checkpoints and builds have no editing session or undo baseline.
		maps = table
		source = ""
		return validate()
	var issue := _structure(table)
	if not issue.is_empty():
		return issue
	_source = source
	_baseline = table
	maps.assign(_baseline.duplicate(true))
	_draft_hash = ""
	_undo.clear()
	_redo.clear()
	_pending.clear()
	return ""


func dirty() -> bool:
	return maps != _baseline


# Brush strokes, gate pairs and additions declare which rows they change.
# Other callers may still request a whole-table transaction.
func _snapshot(id: String, affected: Array) -> Dictionary:
	if affected.is_empty():
		return {"id":id, "maps":maps.duplicate(true)}
	var rows := {}
	for key in affected:
		rows[key] = maps[key].duplicate(true) if maps.has(key) else null
	return {"id":id, "rows":rows}


func begin(id: String, affected: Array = []) -> void:
	if _pending.is_empty():
		_pending = _snapshot(id, affected)


func finish() -> bool:
	var previous := _pending
	_pending = {}
	if previous.is_empty():
		return false
	if previous.has("rows"):
		var changed := false
		for key in previous.rows:
			if previous.rows[key] != maps.get(key):
				changed = true
				break
		if not changed: return false
	elif previous.maps == maps:
		return false
	_undo.push_back(previous)
	if _undo.size() > HISTORY_LIMIT:
		_undo.pop_front()
	_redo.clear()
	return true


func can_undo() -> bool:
	return not _undo.is_empty()


func can_redo() -> bool:
	return not _redo.is_empty()


func _step(back: Array, forward: Array) -> String:
	finish()
	if back.is_empty():
		return ""
	var state: Dictionary = back.pop_back()
	var focus: String = state.id
	if state.has("rows"):
		var reverse := _snapshot(focus, state.rows.keys())
		for key in state.rows:
			if state.rows[key] == null:
				reverse.id = key
				maps.erase(key)
			else:
				maps[key] = state.rows[key]
		forward.push_back(reverse)
	else:
		for key in maps:
			if not state.maps.has(key):
				focus = key
				break
		forward.push_back(_snapshot(focus, []))
		maps.assign(state.maps)
	if maps.is_empty():
		return ""
	return state.id if maps.has(state.id) else maps.keys()[0]


func undo() -> String:
	return _step(_undo, _redo)


func redo() -> String:
	return _step(_redo, _undo)


static func _box(a: Array) -> Rect2:
	return Rect2(a[0], a[1], a[2] - a[0], a[3] - a[1])


static func _touches(point: Vector2, box: Rect2) -> bool:
	return point.distance_squared_to(point.clamp(box.position, box.end)) < RADIUS * RADIUS


## Match field.gd, including the circular footprint and non-blocking warp zones.
static func free_at(map: Dictionary, point: Vector2) -> bool:
	if not _rect_valid(map.get("bounds")):
		return false
	var area := _box(map.bounds)
	if not area.grow(-RADIUS).has_point(point):
		return false
	for item in map.get("scenery",[]):
		var dim: Array = map.scenery_palette[Scenery.key(int(item[2]))]
		var footprint := Scenery.rect(item,dim)
		if not _touches(point,Rect2(footprint)): continue
		var relative := point-Vector2(footprint.position)
		for z in range(maxi(0,floori(relative.y-RADIUS)),mini(footprint.size.y,floori(relative.y+RADIUS)+1)):
			for x in range(maxi(0,floori(relative.x-RADIUS)),mini(footprint.size.x,floori(relative.x+RADIUS)+1)):
				if Scenery.blocked(dim,x,z) and _touches(relative,Rect2(x,z,1,1)): return false
	for wall in map.get("barriers", []):
		if _touches(point, _box(wall)):
			return false
	for house in map.get("houses", []):
		var corner := Vector2(house.at[0], house.at[1]) - Vector2(2.95, 2)
		if _touches(point, Rect2(corner, Vector2(5.9, 4.35))):
			return false
	for tree in map.get("trees", []):
		if _touches(point, Rect2(Vector2(tree[0], tree[1]) - Vector2(0.58, 0.58), Vector2(1.16, 1.16))):
			return false
	for event in map.get("events", []):
		if event.kind != "warp" and point.distance_to(Vector2(event.at[0], event.at[1])) < 0.75:
			return false
	var paint: Dictionary = map.get("paint", {})
	if paint.is_empty() and not map.has("rooms"):
		return true
	var local := point - area.position
	for z in range(floori(local.y - RADIUS), floori(local.y + RADIUS) + 1):
		for x in range(floori(local.x - RADIUS), floori(local.x + RADIUS) + 1):
			if x < 0 or z < 0 or x >= area.size.x or z >= area.size.y or not _touches(local, Rect2(x, z, 1, 1)):
				continue
			var covered := false
			if map.has("rooms"):
				var p := Vector2i(x,z)
				if Rooms.solid(map.rooms,p): return false
				covered = Rooms.tile(map.rooms,p) in Rooms.FLOORS
			for layer in LAYERS:
				if layer=="ground" and covered: continue
				if paint.has(layer) and Brush.Terrain.base(paint[layer][z][x]) in "wtrf#^v<>|-":
					return false
	return true


static func _rect_valid(a) -> bool:
	return Records._point(a, 4) and a[0] < a[2] and a[1] < a[3]


# Structural checks run before the UI reads a loaded map or recovered draft.
# Gameplay checks run on save, so a work-in-progress draft can still be fixed.
static func _structure(table: Dictionary) -> String:
	var imported := {}
	for id in table:
		var row = table[id]
		if not (id is String or id is StringName) or str(id).strip_edges().is_empty():
			return "Each map needs a non-empty ID."
		if not row is Dictionary or not _rect_valid(row.get("bounds")):
			return "%s needs valid map bounds." % str(id)
		if not Records._label(row.get("name")):
			return "%s needs a display name." % id
		if not Records._point(row.get("spawn")) or not row.get("events") is Array:
			return "%s needs a spawn point and events array." % id
		for layer in ["trees", "houses", "barriers", "grass", "encounters", "models"]:
			if not row.get(layer, []) is Array:
				return "%s needs an array for %s." % [id, layer]
		for point in row.get("trees", []):
			if not Records._point(point):
				return "%s has invalid tree coordinates." % id
		for rect in row.get("barriers", []) + row.get("grass", []):
			if not _rect_valid(rect):
				return "%s has an invalid grass or collision rectangle." % id
		for entry in row.events + row.get("houses", []) + row.get("models", []):
			if not entry is Dictionary or not Records._point(entry.get("at")):
				return "%s needs [x, z] coordinates for each object." % id
		for model in row.get("models", []):
			if not Records._label(model.get("file")):
				return "%s needs a file path for each imported model." % id
		for encounter in row.get("encounters", []):
			if not encounter is Dictionary or not Records._point(encounter.get("levels")) or not Records._number(encounter.get("weight")):
				return "%s needs a level range and weight for each encounter." % id
		for event in row.events:
			if not Records._label(event.get("kind")) or not Records._label(event.get("id")):
				return "%s has an event without a kind or ID." % id
			if event.kind == "warp" and (not _rect_valid(event.get("zone")) or not Records._point(event.get("target"))):
				return "%s has invalid warp geometry for %s." % [id, event.id]
		for record in [row]+row.events+row.get("encounters",[]):
			if record.has("lua"):
				var issue := preload("res://mte/lua_program.gd").source_error(record.lua)
				if issue: return str(id)+" • "+issue
		if row.has("rooms"):
			var problem := Rooms.validate(row.rooms,Brush.bounds(row).size)
			if problem: return "%s • %s" % [id,problem]
		if not row.has("paint"):
			continue
		if not row.paint is Dictionary:
			return "%s needs a paint object." % id
		for n in row.bounds:
			if n != floor(n):
				return "%s needs integer bounds for painting." % id
		for layer in LAYERS:
			if not row.paint.has(layer):
				continue
			var lines = row.paint[layer]
			if not lines is Array or lines.size() != row.bounds[3] - row.bounds[1]:
				return "%s has an incorrect %s layer height." % [id, layer]
			var previous := ""
			for line in lines:
				if not line is String or line.length() != row.bounds[2] - row.bounds[0]:
					return "%s has an incorrect %s row width." % [id, layer]
				if line == previous: continue
				previous = line
				for value in line:
					if layer == "ground" and Brush.Terrain.extra(value):
						imported[value] = true
						continue
					if value not in LAYERS[layer]:
						return "%s has an unknown %s brush '%s'." % [id, layer, value]
	var models
	for row in table.values():
		if not row.has("scenery") and not row.has("scenery_palette") and row.events.size()<=Scenery.MAX_EVENTS: continue
		if models==null: models = preload("res://mte/context.gd").read_table("adventure").get("standalone",{}).get("assets",{})
		var problem := Scenery.validate(row,models)
		if problem: return row.name+" • "+problem
	if not imported.is_empty():
		var assets: Dictionary = preload("res://mte/context.gd").read_table("adventure").get("standalone",{}).get("assets",{})
		for code in imported:
			if not assets.has(Brush.Terrain.slot(code)):
				return "Missing terrain brush %s. Restore the matching project palette." % Brush.Terrain.slot(code)
	return ""


static func _travel_error(row: Dictionary) -> String:
	var layers: Dictionary = row.get("paint", {})
	if not layers.has("detail"):
		return ""
	var origin := Brush.bounds(row).position
	for y in layers.detail.size():
		var line: String = layers.detail[y]
		for x in line.length():
			var code := line[x]
			if not Brush.TRAVEL.has(code):
				continue
			var at := origin + Vector2i(x, y)
			if not row.get("world", {}).get("cycle", true):
				return "Enable cycling in Map Properties to use rails or slopes."
			if Brush.Terrain.base(Brush.read(row, "ground", at)) == "w" or Brush.read(row, "block", at) == "#":
				return "Paint rails and slopes on clear ground or bridges at %s." % at
			for wall in row.get("barriers", []):
				if _box(wall).intersects(Rect2(Vector2(at), Vector2.ONE)):
					return "Remove the barrier on the rail or slope at %s." % at
			for event in row.events:
				if Vector2i(floori(event.at[0]), floori(event.at[1])) == at:
					return "Move the event off the rail or slope at %s." % at
			if Brush.DOWNHILL.has(code):
				var next: Vector2i = at + Brush.DOWNHILL[code]
				if Brush.read(row, "detail", next) != code and not free_at(row, Vector2(next) + Vector2(0.5, 0.5)):
					return "Leave a clear landing downhill of the slope at %s." % at
	return ""


func validate() -> String:
	if maps.is_empty():
		return "Load at least one map."
	var problem := _structure(maps)
	if not problem.is_empty():
		return problem
	for id in maps:
		var row: Dictionary = maps[id]
		problem = Rooms.check_row(row)
		if problem: return row.name+" • "+problem
		# Field Guide checks references against disk. Here gates can point to
		# another new map in this same transaction, so check them in memory.
		var copy := row.duplicate(true)
		for event in copy.events:
			if event.kind == "warp":
				if not maps.has(event.get("map")):
					return "%s has an unknown destination for %s." % [id, event.id]
				if not free_at(maps[event.map], Vector2(event.target[0], event.target[1])):
					return "%s gate %s arrives at a blocked point in %s." % [id, event.id, event.map]
				event.kind = "checked_gate"
			elif event.kind == "pickup" and (not Records._has("items", event.get("item")) or not Records._integer(event.get("count"), 1, 999999)):
				return "%s needs a valid item and count for %s." % [id, event.id]
		problem = Records.validate("maps", copy)
		if not problem.is_empty():
			return "%s • %s" % [id, problem]
		problem = _travel_error(row)
		if not problem.is_empty():
			return "%s • %s" % [id, problem]
		if not row.get("encounters", []).any(func(e): return e.get("method","grass")=="grass"):
			for line in row.get("paint", {}).get("detail", []):
				if "h" in line:
					return "%s needs wild encounters for tall grass." % id
		if not free_at(row, Vector2(row.spawn[0], row.spawn[1])):
			return "%s needs a clear spawn point inside the map." % id
	return ""


# Only reformat modified entries. Unchanged maps keep their original JSON.
func _encode() -> String:
	var spans := Records.index(_source)
	var lines := PackedStringArray()
	for id in maps:
		var text: String
		if spans.has(id) and _baseline[id] == maps[id]:
			var span: Vector2i = spans[id]
			text = _source.substr(span.x, span.y - span.x)
		else:
			text = JSON.stringify(maps[id], "  ", false, true).replace("\n", "\n  ")
		lines.push_back("  " + JSON.stringify(id) + ": " + text)
	return "{\n" + ",\n".join(lines) + "\n}\n"


static func _replace(path: String, data: String, expected := "") -> bool:
	var temp := path.get_base_dir().path_join(".%s.%d.tmp" % [path.get_file(), OS.get_process_id()])
	if not Records._write_verified(temp, data):
		return false
	if not expected.is_empty() and FileAccess.get_file_as_string(path) != expected:
		DirAccess.remove_absolute(temp)
		return false
	if DirAccess.rename_absolute(temp, path) != OK:
		DirAccess.remove_absolute(temp)
		return false
	return true


func save() -> String:
	finish()
	if _source.is_empty() or FileAccess.get_file_as_string(_path) != _source:
		return "Maps changed on disk. Save a copy of your draft before reloading."
	var issue := validate()
	if not issue.is_empty():
		return issue
	if not dirty():
		_clear_owned_draft()
		return ""
	var result := _encode()
	var check = JSON.parse_string(result)
	if not check is Dictionary or check.size() != maps.size() or Records.index(result).size() != maps.size():
		return "Map data could not be encoded."
	if not _replace(backup_path, _source):
		return "Could not back up the original maps."
	if not _replace(_path, result, _source):
		return "Could not replace maps. Check for a recent file change or write permissions."
	_source = result
	_baseline = maps.duplicate(true)
	_clear_owned_draft()
	return ""


func has_draft() -> bool:
	return FileAccess.file_exists(draft_path)


func save_draft() -> void:
	if not dirty():
		_clear_owned_draft()
		return
	if has_draft() and FileAccess.get_sha256(draft_path) != _draft_hash:
		push_warning("An existing map draft has not been restored. It was left untouched.")
		return
	var text := JSON.stringify({"base": _source.sha256_text(), "maps": maps}, "", false, true)
	if text.sha256_text() == _draft_hash and has_draft():
		return
	if not _replace(draft_path, text):
		push_warning("Map Painter could not write a recovery draft.")
		return
	_draft_hash = FileAccess.get_sha256(draft_path)


func restore_draft() -> String:
	if not has_draft():
		return "No map draft found."
	var draft = JSON.parse_string(FileAccess.get_file_as_string(draft_path))
	if not draft is Dictionary or not draft.get("maps") is Dictionary or draft.maps.is_empty():
		return "The map draft is damaged. Current maps are unchanged."
	if draft.get("base") != _source.sha256_text() or FileAccess.get_file_as_string(_path) != _source:
		return "Maps changed since this draft. The draft remains at %s." % draft_path
	var issue := _structure(draft.maps)
	if not issue.is_empty():
		return issue
	if maps.is_empty():
		return "Load maps before restoring a draft."
	begin(maps.keys()[0])
	maps.assign(draft.maps)
	finish()
	_draft_hash = FileAccess.get_sha256(draft_path)
	return ""


func _clear_owned_draft() -> void:
	if not _draft_hash.is_empty() and has_draft() and FileAccess.get_sha256(draft_path) == _draft_hash:
		clear_draft()


func clear_draft() -> void:
	if has_draft() and DirAccess.remove_absolute(draft_path) != OK:
		push_warning("Could not remove the Map Painter recovery draft.")
	_draft_hash = ""
