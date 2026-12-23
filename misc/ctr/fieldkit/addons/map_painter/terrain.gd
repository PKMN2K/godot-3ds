@tool
extends RefCounted
## The map stays one character per cell. Private-use characters identify added
## ground. Their high byte records movement even without the artwork loaded.
const BASES := "gpscwb"
const FIRST := 0xe000
const PER_BASE := 256
const MTB_ROLES := ".gp.swb.cc" # Props, tall grass and rocks use the detail layer.


static func extra(code: String) -> bool:
	return code.length() == 1 and code.unicode_at(0) >= FIRST and code.unicode_at(0) < FIRST + PER_BASE * BASES.length()


static func base(code: String) -> String:
	return BASES[(code.unicode_at(0) - FIRST) / PER_BASE] if extra(code) else code


static func slot(code: String) -> String:
	if not extra(code):
		return "tile:" + code
	return "ground:%s%02x" % [base(code), code.unicode_at(0) % PER_BASE]


static func from_slot(key: String) -> String:
	if key.length() != 10 or not key.begins_with("ground:") or key[7] not in BASES:
		return ""
	var code := String.chr(FIRST + BASES.find(key[7]) * PER_BASE + key.right(2).hex_to_int())
	return code if extra(code) and slot(code) == key else ""


static func role(entry: Dictionary) -> String:
	if not entry.has("role") or entry.size.x != 1 or entry.size.z != 1 or entry.get("solid",false):
		return "."
	return MTB_ROLES[entry.role]


# Stage the entire library before modifying any assignment. Existing slots
# never shift, including when the same file is added a second time.
static func add_library(assets: Dictionary, path: String, entries: Array) -> String:
	var known := {}
	for key in assets:
		if from_slot(key) != "" and assets[key].file == path:
			known[int(assets[key].brush)] = true
	var added := {}
	for i in entries.size():
		var kind := role(entries[i])
		if kind == "." or known.has(i):
			continue
		var start := FIRST + BASES.find(kind) * PER_BASE
		var found := false
		for j in PER_BASE:
			var key := slot(String.chr(start + j))
			if not assets.has(key) and not added.has(key):
				added[key] = {"file":path, "brush":i}
				found = true
				break
		if not found:
			return "This library would exceed 256 variants of one ground type."
	if added.is_empty():
		return "Already in the terrain palette." if known else "No single-cell ground found. Assign props and details individually."
	assets.merge(added)
	return "Added %d ground brushes. Save settings, then open Maps & terrain." % added.size()


static func used(maps: Dictionary) -> Dictionary:
	var codes := {}
	var added := RegEx.create_from_string("[%s-%s]" % [String.chr(FIRST),String.chr(FIRST + PER_BASE * BASES.length() - 1)])
	var last := ""
	for row in maps.values():
		for line in row.get("paint",{}).get("ground",[]):
			if line == last:
				continue
			last = line
			if added.search(line):
				for ch in line:
					if extra(ch):
						codes[ch] = true
	return codes
