@tool
extends RefCounted
## Project-local definitions. Names can change without rewriting references in other files.
const Context = preload("context.gd")
const CARD_TYPES := ["normal","fighting","flying","poison","ground","rock","bug","ghost","steel","fire","water","grass","electric","psychic","ice","dragon","dark","fairy"]
const TYPES = ["normal", "fire", "water", "electric", "grass", "ice", "fighting", "poison",
	"ground", "flying", "psychic", "bug", "rock", "ghost", "dragon", "dark", "steel", "fairy"]


const CHART := {
	"normal": {"rock": 0.5, "steel": 0.5, "ghost": 0},
	"fire": {"fire": 0.5, "water": 0.5, "grass": 2, "ice": 2, "bug": 2, "rock": 0.5, "dragon": 0.5, "steel": 2},
	"water": {"fire": 2, "water": 0.5, "grass": 0.5, "ground": 2, "rock": 2, "dragon": 0.5},
	"electric": {"water": 2, "electric": 0.5, "grass": 0.5, "ground": 0, "flying": 2, "dragon": 0.5},
	"grass": {"fire": 0.5, "water": 2, "grass": 0.5, "poison": 0.5, "ground": 2, "flying": 0.5, "bug": 0.5, "rock": 2, "dragon": 0.5, "steel": 0.5},
	"ice": {"fire": 0.5, "water": 0.5, "grass": 2, "ice": 0.5, "ground": 2, "flying": 2, "dragon": 2, "steel": 0.5},
	"fighting": {"normal": 2, "ice": 2, "poison": 0.5, "flying": 0.5, "psychic": 0.5, "bug": 0.5, "rock": 2, "ghost": 0, "dark": 2, "steel": 2, "fairy": 0.5},
	"poison": {"grass": 2, "poison": 0.5, "ground": 0.5, "rock": 0.5, "ghost": 0.5, "steel": 0, "fairy": 2},
	"ground": {"fire": 2, "electric": 2, "grass": 0.5, "poison": 2, "flying": 0, "bug": 0.5, "rock": 2, "steel": 2},
	"flying": {"electric": 0.5, "grass": 2, "fighting": 2, "bug": 2, "rock": 0.5, "steel": 0.5},
	"psychic": {"fighting": 2, "poison": 2, "psychic": 0.5, "dark": 0, "steel": 0.5},
	"bug": {"fire": 0.5, "grass": 2, "fighting": 0.5, "poison": 0.5, "flying": 0.5, "psychic": 2, "ghost": 0.5, "dark": 2, "steel": 0.5, "fairy": 0.5},
	"rock": {"fire": 2, "ice": 2, "fighting": 0.5, "ground": 0.5, "flying": 2, "bug": 2, "steel": 0.5},
	"ghost": {"normal": 0, "psychic": 2, "ghost": 2, "dark": 0.5},
	"dragon": {"dragon": 2, "steel": 0.5, "fairy": 0},
	"dark": {"fighting": 0.5, "psychic": 2, "ghost": 2, "dark": 0.5, "fairy": 0.5},
	"steel": {"fire": 0.5, "water": 0.5, "electric": 0.5, "ice": 2, "rock": 2, "steel": 0.5, "fairy": 2},
	"fairy": {"fire": 0.5, "fighting": 2, "poison": 0.5, "dragon": 2, "dark": 2, "steel": 0.5},
}

const PAGES := ["abilities","natures","types","type_chart"]
const LIMITS := {"types":64,"abilities":2048,"natures":256}
const SLOTS := ["ability","ability2","hidden"]
const NATURES := ["Hardy","Lonely","Brave","Adamant","Naughty",
	"Bold","Docile","Relaxed","Impish","Lax",
	"Timid","Hasty","Serious","Jolly","Naive",
	"Modest","Mild","Quiet","Bashful","Rash",
	"Calm","Gentle","Sassy","Careful","Quirky"]
const ORDER := ["atk","def","spe","spa","spd"]
const STATS := {"atk":"Attack","def":"Defense","spa":"Sp. Attack","spd":"Sp. Defense","spe":"Speed"}
const STATUS := {"sleep":"Sleep","paralysis":"Paralysis","freeze":"Freeze","burn":"Burn","poison":"Poison"}
# Numeric order matches the standalone loader.
const EFFECTS := {"none":"No effect","boost":"Boost damage of a type","pinch":"Boost a type at ⅓ HP or less",
	"immune":"Ignore damage of a type","resist":"Reduce damage from a type","stat":"Raise a stat",
	"status":"Prevent a condition","armor":"Prevent critical hits","sun":"Gen 7 ability"}
const MULTIPLIERS := [0.0,0.5,1.0,2.0]

static func names(rows: Dictionary) -> Dictionary:
	var out := {}
	for id in rows:
		out[id] = rows[id].name
	return out

# Keep the behavior ID stable when the designer changes a display name.
static func sun_effects() -> Dictionary:
	var labels: Array = preload("ultra_labels.gd").LOOKUP.abilities
	var results := {}
	for id in range(192,234):
		results[str(id)] = labels[id]
	return results

static func options(effect: String, types: Dictionary) -> Dictionary:
	match effect:
		"sun": return sun_effects()
		"stat": return STATS
		"status": return STATUS
		"boost","pinch","immune","resist": return names(types)
	return {}

static func ability(label: String) -> Dictionary:
	return {"name":label,"description":"","effect":"none","argument":"","amount":50}

static func defaults(species: Dictionary, tables := {}) -> Dictionary:
	var book := {"types":{},"natures":{},"abilities":{},"chart":CHART.duplicate(true)}
	var native := not tables.is_empty()
	for type in (CARD_TYPES if native else TYPES):
		book.types[type] = {"name":tables.types[str(CARD_TYPES.find(type))] if native else type.capitalize()}
	for i in NATURES.size():
		var up: String = ORDER[i/5]
		var down: String = ORDER[i%5]
		book.natures[str(i)] = {"name":tables.natures[str(i)] if native else NATURES[i],
			"up":up if up!=down else "","down":down if up!=down else ""}
	if native:
		for id in tables.abilities:
			book.abilities[id] = {"name":tables.abilities[id],"description":tables.ability_text[id]}
	else:
		# Old standalone species have free-text ability fields. Adopt the original
		# strings as keys, including spaces, without altering any species records.
		for mon in species.values():
			if not mon is Dictionary: continue
			for field in SLOTS:
				var id = mon.get(field,"")
				if id is String and id!="":
					book.abilities[id] = ability(id)
	return book

# Named projects are ROM-bound. The generation and terrain tags also
# identify older standalone projects created before the product was stored.
static func is_sun(settings: Dictionary) -> bool:
	var gen = settings.get("battle_generation")
	return str(settings.get("base_product",""))=="CTR-P-A2AA" or ((gen is float or gen is int) and gen==7) or is_same(settings.get("ultra_terrain"),true)

static func local(cfg: Dictionary, species: Dictionary) -> Dictionary:
	var book: Dictionary = cfg.standalone.battle if cfg.standalone.has("battle") else defaults(species)
	if not is_sun(cfg.standalone): return book
	# Older projects gain assignable presets without changing their ability
	# slots. Never overwrite custom records or duplicate an existing label.
	book = book.duplicate(true)
	var used := {}
	for row in book.abilities.values():
		used[str(row.name).strip_edges().to_lower()] = true
	var presets := sun_effects()
	for id in presets:
		var key := "sun_"+str(id)
		if book.abilities.size()>=LIMITS.abilities: break
		# Free-text projects have no behavior table. Adopt an existing name
		# or preset ID in place so species references continue to resolve.
		if not cfg.standalone.has("battle"):
			for current in book.abilities:
				if current.to_lower()==presets[id].to_lower() or current==key:
					var original: Dictionary = book.abilities[current]
					original.effect = "sun"
					original.argument = id
					if current==key and not used.has(presets[id].to_lower()): original.name = presets[id]
		if book.abilities.has(key) or used.has(presets[id].to_lower()): continue
		var row := ability(presets[id])
		row.effect = "sun"
		row.argument = id
		book.abilities[key] = row
	return book

static func current_types() -> Array:
	if not Context.root or not FileAccess.file_exists(Context.table_path("adventure")):
		return TYPES
	var data = Context.read_table("adventure").get("standalone")
	if data is Dictionary and data.get("battle") is Dictionary and data.battle.get("types") is Dictionary:
		return data.battle.types.keys()
	return TYPES

static func from_card(tables: Dictionary, plan: Dictionary) -> Dictionary:
	var book := defaults({},tables)
	var changes: Dictionary = plan.get("battle",{})
	for group in changes:
		for key in changes[group]:
			book[group][key].merge(changes[group][key],true)
	return book

static func card_plan(tables: Dictionary, plan: Dictionary, book: Dictionary) -> Dictionary:
	var base := defaults({},tables)
	var changes := {}
	for group in book:
		for key in book[group]:
			var patch := {}
			if group=="chart":
				for target in CARD_TYPES:
					var value = book.chart[key].get(target,1)
					if value!=base.chart[key].get(target,1):
						patch[target] = value
			else:
				for field in book[group][key]:
					if book[group][key][field]!=base[group][key][field]:
						patch[field] = book[group][key][field]
			if not patch.is_empty():
				if not changes.has(group): changes[group] = {}
				changes[group][key] = patch
	var out := plan.duplicate(true)
	if changes.is_empty():
		out.erase("battle")
	else:
		out.battle = changes
	return out

static func _plain(value, limit: int, native: bool, multiline := false) -> bool:
	if not value is String or value.to_utf16_buffer().size()>limit*2 or (not multiline and value.strip_edges().is_empty()):
		return false
	if native and ("[" in value or "\\" in value):
		return false
	for ch in value:
		if ch.unicode_at(0)<32 and not (multiline and ch=="\n"):
			return false
	return true

static func _valid_nature(row: Dictionary) -> bool:
	var up = row.get("up")
	var down = row.get("down")
	return (up=="" and down=="") or (STATS.has(up) and STATS.has(down) and up!=down)

static func _chart_error(row: Dictionary, ids: Array) -> String:
	for target in row:
		var value = row[target]
		if target not in ids or not (value is int or value is float) or float(value) not in MULTIPLIERS:
			return "Choose an existing defending type and 0×, ½×, 1× or 2× damage."
	return ""

static func validate(book) -> String:
	if not book is Dictionary or book.size()!=4 or not book.get("chart") is Dictionary:
		return "Invalid battle database."
	for group in LIMITS:
		var rows = book.get(group)
		if not rows is Dictionary or rows.is_empty() or rows.size()>LIMITS[group]:
			return "Use between 1 and %d %s." % [LIMITS[group],group]
		var used := {}
		for key in rows:
			var row = rows[key]
			if not key is String or key.is_empty() or key.length()>100 or not row is Dictionary:
				return "Invalid ID in "+group+"."
			if not _plain(row.get("name"),100 if group=="abilities" else 20,false):
				return "Enter a single-line name for "+group+" / "+key+"."
			var label: String = row.name.strip_edges().to_lower()
			if used.has(label):
				return "That name is already in use in "+group+"."
			used[label] = true
	for id in TYPES:
		if not book.types.has(id): return "Missing standard type "+id+"."
	if book.chart.size()!=book.types.size(): return "Every type needs a matchup row."
	for id in book.types:
		if not id.is_valid_ascii_identifier() or book.types[id].size()!=1 or not book.chart.get(id) is Dictionary:
			return "Invalid type or missing matchups for "+id+"."
		var issue := _chart_error(book.chart[id],book.types.keys())
		if issue: return issue
	for i in book.natures.size():
		var n = book.natures.get(str(i))
		if not n is Dictionary or n.size()!=3 or not _valid_nature(n):
			return "Choose two different stats or make the nature neutral."
	if book.natures.size()<25: return "The original 25 nature slots are required."
	for a in book.abilities.values():
		if a.size()!=5+int(a.has("rules")) or not _plain(a.get("description"),240,false,true) or not EFFECTS.has(a.get("effect")):
			return "Check the ability effect and description (up to 240 characters)."
		var issue := preload("ability_rules.gd").validate(a.get("rules",[]),book.types)
		if issue: return a.name+" • "+issue
		var choices := options(a.effect,book.types)
		if (choices.is_empty() and a.get("argument")!="") or (not choices.is_empty() and not choices.has(a.get("argument"))):
			return "Choose a valid type, stat or condition for "+a.name+"."
		var value = a.get("amount")
		if not (value is float or value is int) or not is_finite(value) or value<1 or value>100 or floor(value)!=value:
			return "Use a whole percentage from 1 to 100 for "+a.name+"."
	return ""

# The cartridge stores only changed fields. Validate without requiring the image
# so unattached projects can still be opened, backed up and restored.
static func check_card(changes) -> String:
	if not changes is Dictionary:
		return "Invalid cartridge battle edits."
	for group in changes:
		if group not in ["types","natures","abilities","chart"] or not changes[group] is Dictionary:
			return "Unknown cartridge battle table."
		for id in changes[group]:
			var row = changes[group][id]
			if not row is Dictionary or row.is_empty() or not id is String:
				return "Invalid cartridge battle edit."
			if group in ["types","chart"]:
				if id not in CARD_TYPES: return "Unknown cartridge type."
			else:
				var first := 1 if group=="abilities" else 0
				var last := 191 if group=="abilities" else 24
				if not id.is_valid_int() or str(int(id))!=id or int(id)<first or int(id)>last:
					return "Invalid cartridge "+group+" slot."
			if group=="chart":
				var issue := _chart_error(row,CARD_TYPES)
				if issue: return issue
				continue
			for field in row:
				if field=="name":
					if not _plain(row.name,16,true): return "Use a plain English name of up to 16 characters."
				elif field=="description" and group=="abilities":
					if not _plain(row.description,160,true,true): return "Use up to 160 characters without message codes."
				elif group!="natures" or field not in ["up","down"]:
					return "Unsupported cartridge battle field."
			if group=="natures":
				var nature: Dictionary = defaults({}).natures[id]
				nature.merge(row,true)
				if not _valid_nature(nature):
					return "Choose different stats or set both to neutral."
	return ""

static func card_rows(changes: Dictionary) -> PackedStringArray:
	var lines := PackedStringArray()
	var base := defaults({})
	for group in changes:
		for key in changes[group]:
			var id: String = str(CARD_TYPES.find(key)) if group in ["chart","types"] else key
			var row: Dictionary = changes[group][key]
			if row.has("name"):
				lines.append(group+"\t"+id+"\t"+Marshalls.utf8_to_base64(row.name))
			if row.has("description"):
				lines.append("ability_text\t"+id+"\t"+Marshalls.utf8_to_base64(row.description))
			if group=="chart":
				var values := PackedByteArray()
				for target in CARD_TYPES:
					values.append(roundi(4*row.get(target,base.chart[key].get(target,1))))
				lines.append("matchups\t"+id+"\t"+values.hex_encode())
			elif group=="natures" and (row.has("up") or row.has("down")):
				var nature: Dictionary = base.natures[key]
				nature.merge(row,true)
				var values := PackedByteArray()
				for stat in STATS:
					values.append(1 if nature.up==stat else (255 if nature.down==stat else 0))
				lines.append("nature_stats\t"+id+"\t"+values.hex_encode())
	return lines
