extends RefCounted
## Ultra Sun's unencrypted game card. Project files carry field values only.
## Offsets and archive membership are resolved from the selected card every time.
const Tables = preload("ultra_tables.gd")
var tables := Tables.new()
const Rules = preload("pokemon_rules.gd")
const PRODUCT := "CTR-P-A2AA"
const SIZE := 4294967296
const TITLE_ID := 0x00040000001b5000
const SPECIES := 807
const ROWS := 976 # includes the unused index zero and alternate forms
const STRIDE := 84
const PERSONAL := "a/0/1/7"
const LEARN := "a/0/1/3"
const EVOLUTION := "a/0/1/4"
const EGG := "a/0/1/2"
const FIELDS := {
	"HP":[0,1,255], "Attack":[1,1,255], "Defense":[2,1,255],
	"Speed":[3,1,255], "Sp. Attack":[4,1,255], "Sp. Defense":[5,1,255],
	"Primary type":[6,0,17], "Secondary type":[7,0,17], "Catch rate":[8,1,255],
	"Gender ratio":[18,0,255], "Hatch cycles":[19,0,255], "Friendship":[20,0,255],
	"Growth":[21,0,5], "Egg group 1":[22,0,15], "Egg group 2":[23,0,15],
	"Ability 1":[24,0,233], "Ability 2":[25,0,233], "Hidden ability":[26,0,233],
	"Call rate":[27,0,255],
	"Common item":[12,0,959,2], "Rare item":[14,0,959,2], "Very rare item":[16,0,959,2],
	"Base EXP":[34,0,65535,2], "Height (dm)":[36,0,65535,2], "Weight (hg)":[38,0,65535,2],
	"Z-Crystal":[76,0,959,2], "Base move":[78,0,728,2], "Z-Move":[80,0,728,2],
}
const STATS := ["HP","Attack","Defense","Speed","Sp. Attack","Sp. Defense"]
const ARCHIVES := {PERSONAL:183580, LEARN:87704, EVOLUTION:82056, EGG:34060}
var archives := {}
var slots := {}
var starts := {}
var forms := {}
var records := PackedByteArray()

# The supported data archives each have one member per FATO entry, with no
# aliases. Validate every file span before returning a writable row index.
static func index_garc(buf: PackedByteArray) -> Array:
	if buf.size() < 72 or buf.slice(0,4).get_string_from_ascii() != "CRAG" or buf.decode_u32(4) != 36:
		return []
	if buf.decode_u16(8) != 0xfeff or buf.decode_u16(10) != 0x600 or buf.decode_u32(12) != 4 or buf.decode_u32(20) != buf.size():
		return []
	var n := buf.decode_u16(44)
	var fat := 48 + n * 4
	var image := fat + 12 + 16 * n
	var payload := image + 12
	if n < 1 or payload > buf.size() or buf.decode_u32(16) != payload:
		return []
	if buf.slice(36,40).get_string_from_ascii() != "OTAF" or buf.decode_u32(40) != fat - 36:
		return []
	if buf.slice(fat,fat+4).get_string_from_ascii() != "BTAF" or buf.decode_u32(fat+4) != image - fat or buf.decode_u32(fat+8) != n:
		return []
	if buf.slice(image,image+4).get_string_from_ascii() != "BMIF" or buf.decode_u32(image+4) != 12 or buf.decode_u32(image+8) != buf.size()-payload:
		return []
	var result := []
	var previous := 0
	for i in n:
		var at := fat + 12 + 16 * i
		if buf.decode_u32(48 + 4 * i) != i * 16 or buf.decode_u32(at) != 1:
			return []
		var first := buf.decode_u32(at + 4)
		var end := buf.decode_u32(at + 8)
		var length := buf.decode_u32(at + 12)
		if first < previous or end < first + length or end > buf.size() - payload:
			return []
		result.append([payload + first, length])
		previous = end
	return result

func read(src: FileAccess, files: Dictionary, base: int) -> String:
	archives.clear()
	slots.clear()
	starts.clear()
	forms.clear()
	records.clear()
	for path in ARCHIVES:
		if not files.has(path) or files[path][1] != ARCHIVES[path]:
			return "Missing or unsupported Ultra Sun archive " + path
		starts[path] = files[path][0]
		src.seek(base + starts[path])
		var buf := src.get_buffer(files[path][1])
		var entries := index_garc(buf)
		if buf.size() != ARCHIVES[path] or entries.size() < SPECIES+1:
			return "Invalid Ultra Sun GARC index in " + path
		archives[path] = buf
		slots[path] = entries
	if slots[PERSONAL].size() != ROWS+1 or slots[LEARN].size() != ROWS or slots[EVOLUTION].size() != ROWS:
		return "Unsupported Ultra Sun species or form count."
	records = _member(PERSONAL,ROWS)
	if records.size() != STRIDE*ROWS:
		return "Invalid Ultra Sun combined species table."
	for i in ROWS:
		if _member(PERSONAL,i) != records.slice(i*STRIDE,(i+1)*STRIDE):
			return "The Ultra Sun personal tables disagree at record %d." % i
		if slots[EVOLUTION][i][1] != 64:
			return "Unexpected evolution record size."
	for i in range(1,SPECIES+1):
		var first := records.decode_u16(i*STRIDE + 28)
		if not first:
			continue
		for variant in range(1,records[i*STRIDE+32]):
			var id := first+variant-1
			if id > SPECIES and id < ROWS:
				forms[id] = [i,variant]
	tables.read(self,src,files,base)
	return ""

func _member(path: String, id: int) -> PackedByteArray:
	var loc: Array = slots[path][id]
	return archives[path].slice(loc[0],loc[0]+loc[1])

func label(id: int) -> String:
	if id <= SPECIES:
		return "#%03d" % id
	if forms.has(id):
		return "#%03d  ·  Form %d  ·  %d" % [forms[id][0],forms[id][1],id]
	return "Form record %d" % id

func _egg_index(id: int) -> int:
	if id <= SPECIES:
		return id
	if not forms.has(id):
		return -1
	var block := _member(EGG,forms[id][0])
	if block.size() < 4:
		return -1
	var alt: int = block.decode_u16(0) + forms[id][1] - 1
	return alt if alt > SPECIES and alt < slots[EGG].size() else -1

func original(id: int) -> Dictionary:
	var row := {}
	var p := id * STRIDE
	for field in FIELDS:
		var spec: Array = FIELDS[field]
		var at: int = p + spec[0]
		row[field] = records.decode_u16(at) if spec.size() == 4 else records[at]
	row["EV"] = []
	for i in 6:
		row.EV.append((records.decode_u16(p+10) >> (2*i)) & 3)
	row["TM"] = []
	for i in 100:
		row.TM.append((records[p+40+(i>>3)] >> (i&7)) & 1)
	row["Color"] = records[p+33] & 63
	row["Learn"] = []
	var learn := _member(LEARN,id)
	if learn.size() >= 4 and learn.size()%4 == 0 and learn.decode_u32(learn.size()-4) == 0xffffffff:
		for i in range(0,learn.size()-4,4):
			row.Learn.append([learn.decode_u16(i+2),learn.decode_u16(i)])
	row["Egg"] = []
	var index := _egg_index(id)
	if index >= 0:
		var egg := _member(EGG,index)
		if egg.size() >= 4 and egg.decode_u16(2)*2+4 == egg.size():
			for i in range(4,egg.size(),2):
				row.Egg.append(egg.decode_u16(i))
	row["Evolution"] = []
	var evo := _member(EVOLUTION,id)
	for i in range(0,64,8):
		row.Evolution.append([evo.decode_u16(i),evo.decode_u16(i+2),evo.decode_u16(i+4),evo.decode_s8(i+6),evo[i+7]])
	return row

static func _array(values, count: int, low: int, high: int) -> bool:
	if not values is Array or values.size() != count:
		return false
	for value in values:
		if not Rules.whole(value,low,high):
			return false
	return true

static func valid_field(field: String, value) -> bool:
	if FIELDS.has(field):
		return Rules.whole(value,FIELDS[field][1],FIELDS[field][2])
	match field:
		"Color": return Rules.whole(value,0,9)
		"EV": return _array(value,6,0,3)
		"TM": return _array(value,100,0,1)
		"Egg": return value is Array and value.size() <= 256 and _array(value,value.size(),1,728)
		"Learn":
			if not value is Array or value.size() > 256:
				return false
			var last := 0
			for pair in value:
				if not pair is Array or pair.size()!=2 or not Rules.whole(pair[0],last,100) or not Rules.whole(pair[1],1,728):
					return false
				last = int(pair[0])
			return true
		"Evolution":
			if not value is Array or value.size() != 8:
				return false
			for slot in value:
				if not slot is Array or slot.size() != 5 or not Rules.whole(slot[0],0,42) or not Rules.whole(slot[1],0,65535):
					return false
				if not Rules.whole(slot[2],0,SPECIES) or not Rules.whole(slot[3],-1,127) or not Rules.whole(slot[4],0,100):
					return false
				if (slot[0] == 0) != (slot[2] == 0):
					return false
			return true
	return false

static func validate(plan: Dictionary) -> String:
	if not plan.species.is_empty() or plan.has("pokemon") or plan.has("battle") or plan.has("pokedex"):
		return "Omega Ruby changes cannot be applied to Ultra Sun."
	var edits = plan.get("ultra",{})
	if not edits is Dictionary or edits.size() >= ROWS:
		return "Invalid Ultra Sun edit list."
	for key in edits:
		if not Rules.number_id(key,ROWS-1) or not edits[key] is Dictionary or edits[key].is_empty():
			return "Invalid Ultra Sun species or form record."
		for field in edits[key]:
			if not field is String or not valid_field(field,edits[key][field]):
				return "Check %s on Ultra Sun record %s." % [field,key]
	return Tables.validate(plan.get("tables",{}))

func check_changes(id: int, diff: Dictionary) -> String:
	var source := original(id)
	for field in ["Learn","Egg"]:
		if diff.has(field) and diff[field].size() != source[field].size():
			return "Keep the original number of %s move slots for %s." % [field,label(id)]
	if diff.has("Evolution"):
		for entry in diff.Evolution:
			if entry[2] and entry[3] > 0 and entry[3] >= records[int(entry[2])*STRIDE+32]:
				return "The selected evolution form does not exist."
	return ""

static func _patch(result: Dictionary, chunk_size: int, offset: int, before: PackedByteArray, after: PackedByteArray) -> void:
	for i in before.size():
		if before[i] == after[i]:
			continue
		var pos := offset + i
		var chunk := pos - pos % chunk_size
		if not result.has(chunk):
			result[chunk] = []
		result[chunk].append([pos%chunk_size,after[i]])

func patches(edits: Dictionary, chunk_size: int, result: Dictionary) -> String:
	for key in edits:
		var id := int(key)
		var diff: Dictionary = edits[key]
		var issue := check_changes(id,diff)
		if issue:
			return issue
		var before := _member(PERSONAL,id)
		var row := before.duplicate()
		for field in diff:
			var value = diff[field]
			if FIELDS.has(field):
				var spec: Array = FIELDS[field]
				if spec.size() == 4:
					row.encode_u16(spec[0],value)
				else:
					row[spec[0]] = value
			elif field == "EV":
				var ev := row.decode_u16(10) & 0xf000
				for i in 6:
					ev |= int(value[i]) << (2*i)
				row.encode_u16(10,ev)
			elif field == "Color":
				row[33] = (row[33]&0xc0) | int(value)
			elif field == "TM":
				for i in 100:
					var bit := 1 << (i&7)
					var pos := 40+(i>>3)
					row[pos] = (row[pos] & ~bit) | (bit if value[i] else 0)
			else:
				var path: String = {"Learn":LEARN,"Egg":EGG,"Evolution":EVOLUTION}[field]
				var index := _egg_index(id) if field=="Egg" else id
				if index < 0 or value.is_empty():
					return "There are no editable %s slots for %s." % [field,label(id)]
				var old := _member(path,index)
				var updated := old.duplicate()
				for i in value.size():
					if field == "Learn":
						updated.encode_u16(i*4,value[i][1])
						updated.encode_u16(i*4+2,value[i][0])
					elif field == "Egg":
						updated.encode_u16(i*2+4,value[i])
					else:
						for j in 3:
							updated.encode_u16(i*8+j*2,value[i][j])
						updated.encode_s8(i*8+6,value[i][3])
						updated[i*8+7] = value[i][4]
				_patch(result,chunk_size,starts[path]+slots[path][index][0],old,updated)
		_patch(result,chunk_size,starts[PERSONAL]+slots[PERSONAL][id][0],before,row)
		_patch(result,chunk_size,starts[PERSONAL]+slots[PERSONAL][ROWS][0]+id*STRIDE,before,row)
	return ""
