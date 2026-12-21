@tool
extends RefCounted
## The map, artwork and motion editors share IDs. Display names may change.
const BUILTIN := ["guide","trainer","rival","nurse","shop","hero"]

static func valid(id: String) -> bool:
	if not id.begins_with("npc.") or id.length()>64 or id!=id.to_lower(): return false
	for part in id.split("."):
		if not part.is_valid_ascii_identifier(): return false
	return true

static func suggest(file: String) -> String:
	var label := file.get_file().get_basename().to_lower()
	var result := "npc"
	for word in label.replace("-",".").replace(" ",".").split(".",false):
		if word.is_valid_ascii_identifier(): result += "."+word
	return result if valid(result) else "npc.character"

static func choices(custom: Dictionary) -> Dictionary:
	var out := {}
	for id in BUILTIN: out[id] = id.capitalize()
	for id in custom: out[id] = custom[id]
	return out

static func usage(id: String, maps: Dictionary) -> int:
	var count := 0
	for row in maps.values():
		for event in row.events:
			if event.get("actor","")==id: count+=1
	return count

static func validate(data: Dictionary, maps: Dictionary) -> String:
	var custom = data.get("characters",{})
	if not custom is Dictionary: return "Invalid character registry."
	for id in custom:
		var label = custom[id]
		if not id is String or not valid(id) or not label is String or label.strip_edges().is_empty() or label.length()>64 or "\n" in label or "\r" in label:
			return "Use an NPC ID like npc.oak.overworld and a name up to 64 characters."
	for row in maps.values():
		for event in row.events:
			var id = event.get("actor","")
			if not id is String: return "Invalid event appearance."
			if id.begins_with("npc.") and (not custom.has(id) or not data.assets.has("actor:"+id)):
				return "Assign artwork for %s before using it in %s." % [id,row.name]
	return ""
