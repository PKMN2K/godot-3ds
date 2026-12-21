extends RefCounted
## Each populated slot is a portable Porymap3D action. Keep loose source
## files outside this reserved folder so checkpoints contain only assignments.
const FOLDER := "animations/mte"
const PLAYER := ["Idle","Walk","Run","Battle entrance","Mach Bike","Acro Bike","Surf","Acro hop","Fishing cast","Fishing wait","Fishing bite","Surf cast","Surf wait","Surf bite","Sneak","Acro Bike wheelie","Acro Bike moving wheelie","Acro Bike bunny hop","Kyogre surface","Sharpedo surface","Wailmer surface","Custom Surf","Kyogre underwater","Sharpedo underwater","Dive"]
# The first 25 slots retain their IDs. Slot 26 is an embedded Gen 7 flight action.
const SUN_PLAYER := ["Idle","Walk","Run","Battle entrance","Tauros Idle","Stoutland Idle","Lapras Idle","Mudsdale Idle",
	"Fishing cast","Fishing wait","Fishing bite","Lapras cast","Lapras wait","Lapras bite","Sharpedo Idle","Machamp Idle",
	"Tauros Move","Stoutland Move","Lapras Move","Mudsdale Move","Sharpedo Move","Machamp Move",
	"Tauros Charge","Stoutland Search","Sharpedo Jet","Charizard Glide"]
const NPC := ["Idle","Conversation","Battle entrance","Walk"]
const MAX_FRAMES := 301
const MAX_BONES := 96

# Numbered PB battle slots. Do not treat Amie, field or reference actions as
# combat clips just because they contain a number or the word "idle".
const BATTLE := {1:"Idle A",2:"Idle B",4:"Land A",5:"Land B",6:"Land C",7:"Entrance",
	9:"Physical A",10:"Physical B",11:"Physical C",13:"Special A",14:"Special B",15:"Special C",
	17:"Damage",18:"Faint"}

static func battle_slot(title: String) -> int:
	var label := title.strip_edges().to_lower().replace("_"," ").replace("-"," ").replace("/"," ")
	var parts := label.split(" ",false)
	if parts.is_empty(): return 0
	if parts[0] in ["battle","00"] and parts.size()>1: parts.remove_at(0)
	if parts[0].is_valid_int():
		var number := int(parts[0])
		return number if BATTLE.has(number) else 0
	var action := " ".join(parts)
	for id in BATTLE:
		if BATTLE[id].to_lower()==action: return id
	return {"idle":1,"land":4,"physical":9,"special":13,"hit":17}.get(action,0)

static func parse_path(path: String) -> Dictionary:
	var name := path.get_file()
	if path!=FOLDER+"/"+name or not name.ends_with(".p3a"):
		return {}
	var stem := name.get_basename()
	var key := stem.get_slice("-",0)
	var slot := stem.rsplit("-",true,1)[-1]
	if not slot.is_valid_int() or str(int(slot))!=slot or int(slot)<1 or int(slot)>4095:
		return {}
	var id := int(slot)
	var who := stem.trim_suffix("-"+slot)
	if key in ["battle","field"]:
		var entry := stem.get_slice("-",1)
		if stem.count("-")==2 and entry.is_valid_int() and entry==str(int(entry)) and int(entry)>=0 and int(entry)<65536:
			return {"card":true,"key":key,"entry":int(entry),"id":id,"label":key.capitalize()+"  /  Trainer "+entry+"  /  Slot "+slot}
	elif (who=="hero" and id<=PLAYER.size()) or (who.begins_with("actor-") and who.trim_prefix("actor-") in ["guide","trainer","rival","nurse","shop","hero"] and id<=NPC.size()):
		var title := "Player" if who=="hero" else "NPC "+who.trim_prefix("actor-").capitalize()
		return {"card":false,"key":who,"art":who.replace("-",":"),"id":id,"label":title+"  /  "+(PLAYER if who=="hero" else NPC)[id-1]}
	return {}

# Share the action index with other mounts. A dedicated Glide clip takes
# precedence over Action on Charizard regardless of GLB animation order.
static func mount_clips(titles: PackedStringArray, flying := false) -> Dictionary:
	var clips := {}
	for title in titles:
		var slot := ["idle","walk","run","action"].find(title.to_lower())
		if slot>=0: clips[slot+1] = title
	if flying:
		for title in titles:
			if title.to_lower()=="glide": clips[4] = title
	return clips

# Match field names, never raw battle numbers or arbitrary substrings. An
# unqualified pedal cycle can serve both bikes unless a specific one exists.
static func player_clips(titles: PackedStringArray, npc := false, conflicts := {}, sun := false) -> Dictionary:
	var found := {}
	var ambiguous := {}
	var aliases := {"stand":1,"walking":2,"running":3,"mach bike pedal":5,"acro bike pedal":6,
		"acro bike hop":8,"fish on land cast":9,"fish on land wait":10,"fish on land tug":11,
		"fish on surf cast":12,"fish on surf wait":13,"fish on surf tug":14,
		"sharpedo surface a":20,"sharpedo underwater a":24,
		"bike":0,"biking":0,"bicycle":0,"cycle":0,"ride bike":0,"bike pedal":0,"pedal":0}
	for i in PLAYER.size(): aliases[PLAYER[i].to_lower()] = i+1
	if sun:
		aliases = {"stand":1,"walking":2,"running":3}
		for i in SUN_PLAYER.size(): aliases[SUN_PLAYER[i].to_lower()] = i+1
	if npc:
		aliases = {"stand":1,"talk":2,"talking":2,"walking":4}
		for i in NPC.size(): aliases[NPC[i].to_lower()] = i+1
	for title in titles:
		var words := title.to_lower().replace("_"," ").replace("-"," ").split(" ",false)
		if words.size()>1 and words[0].length()==4 and words[0][0]=="a" and words[0].substr(1).is_valid_int():
			words.remove_at(0)
		var label := " ".join(words)
		if not aliases.has(label): continue
		var id: int = aliases[label]
		if found.has(id): ambiguous[id] = true
		found[id] = title
	if found.has(0) and not ambiguous.has(0):
		for id in [5,6]:
			if not found.has(id): found[id] = found[0]
	found.erase(0)
	for id in ambiguous:
		if id: conflicts[id] = true
		else:
			for bike in [5,6]:
				if not found.has(bike): conflicts[bike] = true
		found.erase(id)
	return found

# Explicit project clips take priority one slot at a time. Never create or
# overwrite assignment files while previewing or compiling the project.
static func player_defaults(root: String, ref: Dictionary, entry: Dictionary, role := "hero", sun := false) -> Dictionary:
	if not ref.get("field_clips",true): return {}
	var result: Dictionary = entry.get("npc_clips" if role!="hero" and not role.begins_with("gear:") else "sun_clips" if sun else "player_clips",{}).duplicate()
	if role=="gear:water": result.erase(26)
	for id in result.keys():
		if FileAccess.file_exists(root.path_join(FOLDER).path_join("%s-%d.p3a"%[role.replace(":","-"),id])):
			result.erase(id)
	return result

static func player_walk_status(root: String, defaults := {}) -> String:
	var folder := root.path_join(FOLDER)
	var idle := defaults.has(1) or FileAccess.file_exists(folder.path_join("hero-1.p3a"))
	var walk := defaults.has(2) or FileAccess.file_exists(folder.path_join("hero-2.p3a"))
	if walk: return "Idle and Walk ready" if idle else "Walk ready, no Idle"
	return "No Walk, uses Idle" if idle else "Static pose, no Idle or Walk"

static func files(root: String) -> PackedStringArray:
	var out := PackedStringArray()
	if root.is_empty(): return out
	var folder := DirAccess.open(root.path_join(FOLDER))
	if folder:
		for name in folder.get_files():
			if not name.begins_with("."): out.append(FOLDER+"/"+name)
	return out

static func header(file: FileAccess, card: bool) -> Dictionary:
	if not file or file.get_length()>64*1024*1024 or file.get_length()<16:
		return {}
	var row := file.get_line().split("\t")
	if row.size()!=5 or row[0]!="P3A" or row[1]!="1" or not row[2].is_valid_int() or not row[3].is_valid_float() or float(row[3])!=30.0:
		return {}
	var frames := int(row[2])
	if frames<2 or frames>(4096 if card else MAX_FRAMES) or row[4].strip_edges().is_empty() or row[4].length()>255:
		return {}
	return {"frames":frames,"name":row[4]}

static func validate(root: String, card: bool) -> String:
	if root.is_empty(): return ""
	var directory := DirAccess.open(root)
	if not directory or directory.is_link("animations") or directory.is_link(FOLDER):
		return "Linked animation folders are unsupported."
	var list := files(root)
	if list.size()>4096:
		return "Too many assigned animations."
	for path in list:
		var slot := parse_path(path)
		if slot.is_empty() or slot.card!=card or directory.is_link(path):
			return "Invalid or linked trainer animation "+path
		var input := FileAccess.open(root.path_join(path),FileAccess.READ)
		if header(input,card).is_empty():
			return "Invalid animation header or sample count in "+path
	return ""

# P3A v1 has one row per joint and sample in scale, Euler XYZ, position order.
# Rz * Ry * Rx matches the trainer viewport and Blender's XYZ rotation mode.
static func read_clip(path: String, names: PackedStringArray) -> Array:
	var input := FileAccess.open(path,FileAccess.READ)
	var meta := header(input,false)
	if meta.is_empty() or names.is_empty() or names.size()>MAX_BONES:
		return []
	var rows := []
	rows.resize(meta.frames*names.size())
	var lookup := {}
	for i in names.size(): lookup[names[i]]=i
	for i in rows.size():
		var line := input.get_line().split("\t")
		if line.size()!=11 or not lookup.has(line[0]) or not line[1].is_valid_int():
			return []
		var frame := int(line[1])
		if frame<0 or frame>=meta.frames: return []
		var index: int = frame*names.size()+lookup[line[0]]
		if rows[index]!=null: return []
		var v := PackedFloat32Array()
		for c in range(2,11):
			if not line[c].is_valid_float() or not is_finite(float(line[c])) or absf(float(line[c]))>100000:
				return []
			v.append(float(line[c]))
		var b := Basis.from_euler(Vector3(v[3],v[4],v[5]),EULER_ORDER_ZYX)
		rows[index] = Transform3D(Basis(b.x*v[0],b.y*v[1],b.z*v[2]),Vector3(v[6],v[7],v[8]))
	if input.get_position()!=input.get_length(): return []
	return rows
