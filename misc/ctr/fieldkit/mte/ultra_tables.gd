extends RefCounted
## Fixed-size Ultra Sun tables. Directory offsets are never accepted from a project.
const Rules = preload("pokemon_rules.gd")
const MOVES := "a/0/1/1"
const ITEMS := "a/0/1/9"
const TRAINERS := "a/1/0/6"
const PARTY := "a/1/0/7"
const PAGES := ["moves","items","trainers"]
# Byte offset, lower bound, upper bound, optional width. -1 is a signed byte.
const FIELDS := {
	"moves":{
		"Type":[0,0,17],"Category":[2,0,2],"Power":[3,0,255],
		"Accuracy":[4,0,101],"PP":[5,1,255],"Priority":[6,-7,7,-1],
		"Effect chance":[10,0,100],"Critical stage":[14,0,6],"Flinch chance":[15,0,100],
		"Z-Move":[30,0,728,2],"Z-Power":[32,0,255],
	},
	"items":{
		"Price (×10)":[0,0,65535,2],"Held argument":[3,0,255],
		"Fling power":[6,0,255],"Natural Gift power":[7,0,255],
	},
	"trainers":{
		"Species":[16,1,807,2],"Form":[18,0,255],"Level":[14,1,100],"Held item":[20,0,959,2],
		"Move 1":[24,0,728,2],"Move 2":[26,0,728,2],"Move 3":[28,0,728,2],"Move 4":[30,0,728,2],
		"HP EV":[2,0,255],"Attack EV":[3,0,255],"Defense EV":[4,0,255],
		"Sp. Attack EV":[5,0,255],"Sp. Defense EV":[6,0,255],"Speed EV":[7,0,255],
	}
}
const HINTS := {
	"moves":"Accuracy 101 skips the accuracy check. Critical stage 6 is used by Storm Throw and Frost Breath.",
	"items":"The shop price is ten times the stored value. Item IDs and usage routines stay in place.",
	"trainers":"Choose a trainer and party slot. Move ID 0 leaves a slot blank. Party size and AI stay unchanged."
}
const LABELS := {"moves":"Move","items":"Item","trainers":"Trainer"}
var rows := {"moves":{},"items":{},"trainers":{}}
var available := []

func read(book, src: FileAccess, files: Dictionary, base: int) -> void:
	available.clear()
	for page in PAGES:
		rows[page].clear()
	for path in [MOVES, ITEMS, TRAINERS, PARTY]:
		if not files.has(path) or files[path][1] < 72 or files[path][1] > 2097152:
			continue
		var start: int = files[path][0]
		src.seek(base+start)
		var data := src.get_buffer(files[path][1])
		var index: Array = book.index_garc(data)
		if index.is_empty() or data.size() != files[path][1]:
			continue
		book.slots[path] = index
		book.starts[path] = start
		book.archives[path] = data
	if book.slots.has(MOVES) and book.slots[MOVES].size()==1:
		_moves(book._member(MOVES,0),book.starts[MOVES]+book.slots[MOVES][0][0])
	if book.slots.has(ITEMS) and book.slots[ITEMS].size()==960:
		for i in range(1,960):
			var item: PackedByteArray = book._member(ITEMS,i)
			if item.size()==36:
				rows.items[str(i)] = [book.starts[ITEMS]+book.slots[ITEMS][i][0],item]
	if book.slots.has(TRAINERS) and book.slots.has(PARTY) and book.slots[TRAINERS].size()==book.slots[PARTY].size():
		for id in range(1,book.slots[TRAINERS].size()):
			var info: PackedByteArray = book._member(TRAINERS,id)
			var team: PackedByteArray = book._member(PARTY,id)
			if info.size()!=20 or info[3]>6 or team.size()!=info[3]*32:
				continue
			for i in info[3]:
				var pos: int = book.starts[PARTY]+book.slots[PARTY][id][0]+32*i
				var member := team.slice(32*i,32*(i+1))
				if member.decode_u16(16)>0 and member.decode_u16(16)<=807:
					rows.trainers["%d.%d" % [id,i+1]] = [pos,member]
	for page in PAGES:
		if not rows[page].is_empty(): available.append(page)

func _moves(data: PackedByteArray, start: int) -> void:
	# One GARC member wraps the WD offset table. Validate all boundaries first.
	if data.size()!=32084 or data.slice(0,2).get_string_from_ascii()!="WD" or data.decode_u16(2)!=729:
		return
	for i in 730:
		if data.decode_u32(4+4*i) != 2924 + 40*i:
			return
	for i in range(1,729):
		var offset := data.decode_u32(4+4*i)
		rows.moves[str(i)] = [start+offset,data.slice(offset,offset+40)]

static func label(page: String, key: String) -> String:
	if page=="trainers":
		return "Trainer %03d  ·  Slot %s" % [int(key.get_slice(".",0)),key.get_slice(".",1)]
	return "%s %03d" % [LABELS[page],int(key)]

func original(page: String, key: String) -> Dictionary:
	var data: PackedByteArray = rows[page][key][1]
	var result := {}
	for field in FIELDS[page]:
		var spec: Array = FIELDS[page][field]
		if spec.size()==3: result[field] = data[spec[0]]
		elif spec[3]==-1: result[field] = data.decode_s8(spec[0])
		else: result[field] = data.decode_u16(spec[0])
	return result

static func validate(edits) -> String:
	if not edits is Dictionary:
		return "Expected Ultra Sun table edits."
	for page in edits:
		if page not in PAGES or not edits[page] is Dictionary or edits[page].is_empty() or edits[page].size()>12000:
			return "Invalid Ultra Sun database table."
		for key in edits[page]:
			if not key is String:
				return "Expected a numeric database ID."
			if page=="trainers":
				if key.count(".")!=1 or not Rules.number_id(key.get_slice(".",0),65535) or not Rules.number_id(key.get_slice(".",1),6):
					return "Invalid trainer or party slot."
			elif not Rules.number_id(key,728 if page=="moves" else 959):
				return "Invalid Ultra Sun move or item ID."
			var changes = edits[page][key]
			if not changes is Dictionary or changes.is_empty():
				return "Expected changes to a database record."
			for field in changes:
				if not FIELDS[page].has(field):
					return "Unsupported database field."
				var spec: Array = FIELDS[page][field]
				if not Rules.whole(changes[field],spec[1],spec[2]):
					return "Check %s in %s." % [field,label(page,key)]
	return ""

func check_record(book, page: String, key: String, changes: Dictionary) -> String:
	if not rows[page].has(key):
		return "This image has no matching record for " + label(page,key)
	if page=="trainers" and (changes.has("Species") or changes.has("Form")):
		var row := original(page,key)
		row.merge(changes,true)
		if row.Form>0 and row.Form>=book.records[int(row.Species)*84+32]:
			return "The selected species does not have this form."
	return ""

func patches(book, edits: Dictionary, chunk_size: int, result: Dictionary) -> String:
	for page in edits:
		for key in edits[page]:
			var changes: Dictionary = edits[page][key]
			var issue := check_record(book,page,key,changes)
			if issue: return issue
			var data: PackedByteArray = rows[page][key][1]
			var after := data.duplicate()
			for field in changes:
				var spec: Array = FIELDS[page][field]
				if spec.size()==3: after[spec[0]] = changes[field]
				elif spec[3]==-1: after.encode_s8(spec[0],changes[field])
				else: after.encode_u16(spec[0],changes[field])
			book._patch(result,chunk_size,rows[page][key][0],data,after)
	return ""

func verify(other, edits: Dictionary) -> bool:
	for page in edits:
		for key in edits[page]:
			if not other.rows[page].has(key): return false
			var expected := original(page,key)
			expected.merge(edits[page][key],true)
			if other.original(page,key)!=expected: return false
	return true
