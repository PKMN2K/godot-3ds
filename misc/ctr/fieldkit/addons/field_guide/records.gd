@tool
extends RefCounted
const Profiles = preload("res://mte/move_profiles.gd")
const FieldRules = preload("res://mte/field_rules.gd")
const Context = preload("res://mte/context.gd")

const Battle = preload("res://mte/battle_data.gd")
const TYPES = Battle.TYPES
const CHART = Battle.CHART


# Work with slices of the original file so other entries retain their exact formatting.
# Godot accepts duplicate keys in JSON. Reject those before an edit can remove a value.
static func index(source: String) -> Dictionary:
	var tokens := RegEx.new()
	tokens.compile(r'"(?:\\.|[^"\\])*"\s*:?|[{}]')
	var stack := []
	var spans := {}
	var key := ""
	var start := 0
	# Do not retain one match object per painted row in a large world.
	var hit := tokens.search(source)
	while hit:
		var token := hit.get_string()
		if token == "{":
			if stack.size() == 1:
				start = hit.get_start()
			stack.append({})
		elif token == "}":
			stack.pop_back()
			if stack.size() == 1:
				spans[key] = Vector2i(start, hit.get_end())
		elif token.ends_with(":"):
			var field = JSON.parse_string(token.trim_suffix(":"))
			if stack.back().has(field):
				return {}
			stack.back()[field] = true
			if stack.size() == 1:
				key = field
		hit = tokens.search(source, hit.get_end())
	return spans


static func save(table: String, key: String, text: String, source: String, adding: bool) -> String:
	var path := Context.table_path(table)
	var parser := JSON.new()
	if parser.parse(text) != OK:
		return "Line %d • %s" % [parser.get_error_line() + 1, parser.get_error_message()]
	if not parser.data is Dictionary:
		return "An entry must be a JSON object."
	var error := validate(table, parser.data)
	if not error.is_empty():
		return error
	if FileAccess.get_file_as_string(path) != source:
		return "Data changed externally. Copy your edits, reload and try again."
	var spans := index(source)
	if adding == spans.has(key):
		return "ID conflict. Check the ID or reload the table."
	var value := text.strip_edges().replace("\n", "\n  ")
	var result: String
	if adding:
		var last: int = spans.values().back().y
		result = source.left(last) + ",\n  " + JSON.stringify(key) + ": " + value + source.substr(last)
	else:
		var span: Vector2i = spans[key]
		result = source.left(span.x) + value + source.substr(span.y)
	var check = JSON.parse_string(result)
	if not check is Dictionary or not index(result).has(key) or check.get(key) != parser.data:
		return "Invalid output or repeated JSON key. Check for duplicate fields."
	if not _write_verified("user://field-guide-%s-%s.bak" % [Context.scope(), table], source):
		return "Unable to back up the original file. Nothing changed."
	var temp := Context.data_dir().path_join(".%s.tmp" % table)
	if not _write_verified(temp, result) or DirAccess.rename_absolute(temp, path) != OK:
		return "Could not replace %s. Check write permissions." % path
	return ""


static func _write_verified(path: String, text: String) -> bool:
	var file := FileAccess.open(path, FileAccess.WRITE)
	if not file:
		return false
	file.store_string(text)
	file.close()
	return FileAccess.get_file_as_string(path) == text


static func _number(x) -> bool:
	return (x is float or x is int) and is_finite(x)


static func _integer(x, low := 1, high := 100) -> bool:
	return _number(x) and x == floor(x) and low <= x and x <= high


static func _point(x, count := 2) -> bool:
	return x is Array and x.size() == count and x.all(_number)


static func _has(table: String, key) -> bool:
	var ref = JSON.parse_string(FileAccess.get_file_as_string(Context.table_path(table)))
	return ref is Dictionary and ref.has(key)


static func _label(value) -> bool:
	return value is String and not value.strip_edges().is_empty()


static func validate(table: String, row: Dictionary, available_types := []) -> String:
	if row.has("lua"):
		var problem := preload("res://mte/lua_program.gd").source_error(row.lua)
		if problem: return problem
	if available_types.is_empty() and table in ["species", "moves"]:
		available_types = Battle.current_types()
	if not _label(row.get("name")):
		return "Enter a name."
	match table:
		"species":
			if not row.get("types") is Array or not _integer(row.types.size(), 1, 2):
				return "Provide one or two types."
			for element in row.types:
				if element not in available_types:
					return "Unknown element type."
			if not row.get("base") is Dictionary or not _label(row.get("ability")):
				return "Provide base stats and an ability."
			for stat in ["hp", "atk", "def", "spa", "spd", "spe"]:
				if not _integer(row.base.get(stat), 1, 255):
					return "Base %s must be between 1 and 255." % stat
			if not _integer(row.get("yield"), 1, 9999) or not _integer(row.get("catch_rate"), 1, 255):
				return "Check yield and catch_rate."
			if not row.get("learn") is Array or row.learn.is_empty():
				return "Provide at least one starting move."
			var previous := 0
			for pair in row.learn:
				if not pair is Array or pair.size() != 2 or not _integer(pair[0]) or not _has("moves", pair[1]):
					return "Use [level, move_id] for each move. Check the level and move ID."
				if pair[0] < previous or (previous == 0 and pair[0] != 1):
					return "Order moves by level, starting at 1."
				previous = int(pair[0])
			if row.has("evolution"):
				var evo = row.evolution
				if not evo is Dictionary or not _integer(evo.get("level")) or not _has("species", evo.get("id")):
					return "Check the evolution level and species ID."
		"moves":
			if not Profiles.valid(row): return "Check the move target, behavior and secondary effects."
			var skill = row.get("skill","normal")
			if not FieldRules.SKILLS.has(skill):
				return "Choose a supported move effect."
			if skill in ["mercy","barrage","crit"] and (row.get("category")=="status" or row.get("power",0)==0):
				return "This effect needs a damaging move."
			if skill in ["guard","recover","toxic","rain","sun","sand","hail"] and row.get("category")!="status":
				return "Choose the Status category for this effect."
			if row.get("type") not in available_types or row.get("category") not in ["physical", "special", "status"]:
				return "Check the element and move category."
			if not _integer(row.get("power"), 0, 999) or not _integer(row.get("pp")) or not _integer(row.get("accuracy")):
				return "Check move power, accuracy and PP."
			if row.has("stage") and ((row.stage == "" or row.stage not in FieldRules.STAGES) or not _integer(row.get("change"), -6, 6)):
				return "Check the stage and change fields."
			if row.has("status") and row.status not in ["sleep", "paralysis", "freeze", "burn", "poison"]:
				return "Unknown status effect."
			if not row.get("contact", false) is bool:
				return "Contact must be true or false."
			if not row.get("self", false) is bool or not _integer(row.get("priority", 0), -7, 7) or not _integer(row.get("chance", 100)):
				return "Check self, priority and chance."
			for effect in ["drain", "recoil"]:
				if row.has(effect) and (not _number(row[effect]) or row[effect] < 0 or row[effect] > 1):
					return "%s must be a fraction from 0 to 1." % effect.capitalize()
		"maps":
			if not _point(row.get("spawn")) or not _point(row.get("bounds"), 4) or not row.get("events") is Array:
				return "A map needs a spawn point, four bounds and an events array."
			if not row.get("grass", []) is Array or not row.get("encounters", []) is Array:
				return "Use arrays for grass and encounters."
			if not row.get("grass", []).is_empty() and row.get("encounters", []).is_empty():
				return "Grass needs an encounter table."
			for encounter in row.get("encounters", []):
				if not encounter is Dictionary or not FieldRules.HABITATS.has(encounter.get("method","grass")) or not _has("species", encounter.get("id")) or not _integer(encounter.get("weight"), 1, 9999):
					return "Check encounter species and weights."
				if not Profiles.PartySizes.has(encounter.get("formation","single")): return "Choose a battle format."
				if encounter.get("guest","")!="" and (encounter.get("formation","single")=="single" or not _has("species",encounter.guest)): return "Choose a valid second species for the group."
				var levels = encounter.get("levels")
				if not _point(levels) or not _integer(levels[0]) or not _integer(levels[1]) or levels[0] > levels[1]:
					return "Encounter levels must be [minimum, maximum], from 1 to 100."
			var seen := {}
			for event in row.events:
				if not event is Dictionary or not _label(event.get("kind")) or not _label(event.get("id")) or not _point(event.get("at")):
					return "Each event needs kind, id and at [x, z]."
				if seen.has(event.id):
					return "Repeated event ID in this map."
				seen[event.id] = true
				if event.kind == "warp" and (not _point(event.get("zone"), 4) or not _point(event.get("target")) or not _has("maps", event.get("map"))):
					return "Check warp destination and target coordinates."
				if event.has("sight") and (not _point(event.sight) or not _number(event.get("range"))):
					return "Check sight and range."
				if event.kind == "trainer" and not _has("trainers", event.id):
					return "Unknown trainer ID."
		"trainers":
			if not _integer(row.get("reward"), 0, 999999) or not row.get("before") is String or not row.get("after") is String:
				return "Provide a reward and dialog before and after the battle."
			if not row.get("party") is Array or not _integer(row.party.size(), 1, 6):
				return "Trainer parties need one to six members."
			if not row.get("double",false) is bool or (row.get("double",false) and row.party.size()<2): return "Double battles need at least two trainer partners."
			if row.has("ai") and (not _integer(row.ai,0,257) or not Profiles.TrainerAI.has(str(int(row.ai)))):
				return "Choose a supported trainer AI."
			var bag = row.get("bag",[])
			if not bag is Array or bag.size()>4: return "Trainer bags hold up to four items."
			if not bag.is_empty():
				var catalog := Context.read_table("items")
				for id in bag:
					if not id is String or (id!="" and catalog.get(id,{}).get("effect") not in ["heal","cure"]):
						return "Choose HP or status medicine for the trainer bag."
			for member in row.party:
				if not member is Dictionary or not _integer(member.get("level")):
					return "Each party member needs a level between 1 and 100."
				if member.get("held","")!="" and not _has("items",member.held): return "Unknown held item."
				if member.get("id") != "counter" and not _has("species", member.get("id")):
					return "Unknown species ID."
		"items":
			if row.get("element","")!="" and row.element not in Battle.current_types(): return "Unknown held type."
			if not _integer(row.get("price"), 0, 999999) or not _label(row.get("description")) or not FieldRules.ITEMS.has(row.get("effect")):
				return "Check the price, description and item effect."
			if row.effect in ["heal","repel","revive"]:
				if row.has("amount") and not _integer(row.amount,1,100 if row.effect=="revive" else 999):
					return "Check the amount or duration."
			elif FieldRules.parameter(row)<0:
				return "Choose a valid capture, held item or status effect."
	return ""
