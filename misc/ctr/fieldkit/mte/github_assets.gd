extends RefCounted
## Project-side transactions. Only the local editor knows the network or ZIP credentials.
const Context = preload("context.gd")
const Source = preload("github_source.gd")
const Store = preload("project_store.gd")
const Project = preload("independent.gd")
const Art = preload("independent_art.gd")
const Rig = preload("trainer_rig.gd")
const Motion = preload("motion_data.gd")
const Registry = preload("character_registry.gd")
const Audio = preload("audio_bank.gd")
const Ui = preload("ui_art.gd")
const IMAGES := ["png","jpg","jpeg","webp"]
const SOUND := ["wav","ogg","mp3","bcwav","bcstm"]
const POLICIES := {"notify":"Notify me","auto":"Update on refresh","pin":"Lock version"}
const NEW := "+character"
const OBJECT := "+object"
const GROUND := "+ground"
const THEME := "+theme"
var error := ""
var message := ""

func _fail(reason: String) -> bool:
	error = reason
	return false

static func data() -> Dictionary:
	return Context.read_table("adventure").get("standalone",{})

static func connection() -> Dictionary:
	var saved = data().get("github")
	return saved if saved is Dictionary and Source.valid(saved) else Source.defaults()

static func link_of(ref: Dictionary) -> Dictionary:
	var link = ref.get("github")
	if not link is Dictionary or not Source.valid(link) or not Source.hash_id(link.get("blob")): return {}
	if link.get("path") is String and link.get("member") is String and link.get("policy") in POLICIES:
		return link
	return {}

static func links(client: Source) -> Dictionary:
	var result := {}
	var assets: Dictionary = data().get("assets",{})
	for key in assets:
		var link := link_of(assets[key])
		if not link.is_empty() and Source.identity(link)==Source.identity(client.source):
			result[key] = link
	return result

func _save(cfg: Dictionary, prior: Dictionary) -> bool:
	var store := Store.new()
	if not store.save_independent(cfg,prior): return _fail(store.error)
	error = ""
	return true

func save_source(source: Dictionary) -> bool:
	if not Source.valid(source): return _fail("Choose a valid GitHub source.")
	if data().get("github")==source: return true
	var prior := Context.read_table("adventure")
	var cfg := prior.duplicate(true)
	cfg.standalone.github = {"repo":source.repo,"branch":source.branch,"folder":source.folder}
	return _save(cfg,prior)

func character(id: String, label: String, remove := false) -> bool:
	var prior := Context.read_table("adventure")
	var cfg := prior.duplicate(true)
	var chars: Dictionary = cfg.standalone.get("characters",{})
	if not Registry.valid(id): return _fail("Choose a stable ID such as npc.oak.overworld.")
	if remove:
		if not chars.has(id): return _fail("Select a registered character.")
		if Registry.usage(id,Context.read_table("maps")): return _fail("Reassign this character’s map events first.")
		for path in Motion.files(Context.root):
			if Motion.parse_path(path).get("art")=="actor:"+id: return _fail("Clear this character’s custom animations first.")
		chars.erase(id)
		cfg.standalone.assets.erase("actor:"+id)
	else:
		chars[id] = label.strip_edges()
	cfg.standalone.characters = chars
	return _save(cfg,prior)

static func targets(ext: String) -> Dictionary:
	var result := {}
	if ext=="mtetiles": return {GROUND:"Terrain palette",OBJECT:"Map objects"}
	if ext=="mteui": return {THEME:"Merge UI theme"}
	if ext in SOUND:
		for kind in Audio.KINDS: result["audio:"+kind] = "Audio  /  "+kind
	elif ext=="glb" or ext in IMAGES:
		result[NEW] = "Register new character"
		if ext=="glb": result[OBJECT] = "Map object"
		var slots := Project.slots(Context.read_table("species"),data().get("characters",{}))
		for id in slots:
			if ext=="glb" and Project.image_only(id): continue
			result[id] = slots[id]
		if ext=="png":
			var profile := Ui.Slots.profile()
			for id in profile:
				var s: Dictionary = profile[id]
				result["ui:"+id] = "UI  /  %s  /  %s  •  %d × %d"%[s.group,s.label,s.size.x,s.size.y]
	return result

# Folder hints only select a destination. The project record stays authoritative.
static func suggest_target(path: String, member: String, choices: Dictionary) -> String:
	var route := "/"+path.to_lower()
	var stem := member.get_file().get_basename().to_lower()
	var preferred := ""
	if "/ui/" in route: preferred = "ui:"+stem
	elif "/npcs/" in route: preferred = "actor:"+Registry.suggest(member)
	elif "/objects/" in route: preferred = OBJECT
	elif "/trainers/players/" in route: preferred = "hero"
	elif "/cries/" in route: preferred = "audio:Cry"
	elif "/fanfares/" in route: preferred = "audio:Fanfare"
	elif "/effects/" in route or "/sfx/" in route or "/soundeffects/" in route or "/ambience/" in route: preferred = "audio:Effect"
	elif "/battlers/" in route or "/mounts/" in route:
		var species := Context.read_table("species")
		for key in species:
			var matches := false
			for token in [key.to_lower(),species[key].name.to_lower()]:
				if ("/"+token+"/") in route or stem==token or stem.begins_with(token+"-"): matches = true
			if matches:
				if preferred: return ""
				preferred = ("mount:" if "/mounts/" in route else "species:")+key
	elif "/overworld/" in route: preferred = OBJECT
	return preferred if choices.has(preferred) else ""

func _check(binding: Dictionary, slot: String, first_import := false) -> bool:
	var art := Art.new()
	var entry := art.resolve(binding,slot)
	if entry.is_empty(): return _fail(art.error)
	var field := slot=="hero" or slot.begins_with("actor:")
	var defaults := Motion.player_defaults(Context.root,binding,entry,slot) if field else {}
	var files := []
	for file in Motion.files(Context.root):
		if Motion.parse_path(file).get("art")==slot: files.append(file)
	if first_import and slot.begins_with("species:") and entry.get("actions",{}).has(1):
		binding.animated = true
	var animated: bool = binding.get("animated",false)
	if not files.is_empty() or not defaults.is_empty() or animated:
		var rig := Rig.new()
		rig.player_defaults = defaults
		var model := rig.load_model(binding,"",animated)
		if model.is_empty() or not rig.write(StreamPeerBuffer.new(),model,1,files): return _fail(rig.error)
	return true

func _ui(slot: String, bytes: PackedByteArray, temp: String) -> bool:
	var ui := Ui.new()
	if not ui.open_project(Context.root,false): return _fail(ui.error)
	if slot==THEME:
		if not ui.read_theme(temp,true): return _fail(ui.error)
	elif not ui.assign(slot.trim_prefix("ui:"),bytes): return _fail(ui.error)
	if not ui.write_theme(Context.root.path_join(Ui.FILE),true): return _fail(ui.error)
	message = "Saved in Presentation → UI Artwork."
	return true

func install(client: Source, path: String, member: String, bytes: PackedByteArray, slot: String, policy: String, id := "", label := "", replace := false) -> bool:
	error = ""
	message = ""
	var ext := member.get_extension().to_lower()
	if not client.entries.has(path) or bytes.is_empty() or not targets(ext).has(slot) or not policy in POLICIES:
		return _fail("Choose an available file and compatible destination.")
	var name := member.get_file().get_basename().left(120)
	if slot.begins_with("audio:"):
		var bank := Audio.new()
		if not bank.open(Context.root) or not bank.add(name,slot.trim_prefix("audio:"),bytes,ext): return _fail(bank.error)
		message = "Added to Music & cries."
		return true
	var prior := Context.read_table("adventure")
	var cfg := prior.duplicate(true)
	var assets: Dictionary = cfg.standalone.assets
	if slot==NEW:
		if not Registry.valid(id) or not Project.label(label,64): return _fail("Enter a name and an ID such as npc.oak.overworld.")
		var chars: Dictionary = cfg.standalone.get("characters",{})
		if chars.has(id): return _fail("That ID exists. Choose the registered NPC as the destination.")
		chars[id] = label.strip_edges()
		cfg.standalone.characters = chars
		slot = "actor:"+id
	var old: Dictionary = assets.get(slot,{})
	var last := link_of(old)
	var same: bool = not last.is_empty() and Source.identity(last)==Source.identity(client.source) and last.path==path and last.member==member
	if not old.is_empty() and not same and not replace: return _fail("Confirm replacement of the existing assignment.")
	if same and last.policy=="pin" and last.blob!=client.entries[path].sha and not replace: return _fail("This version is locked.")
	var temp := "user://github-assets/stage/"+Crypto.new().generate_random_bytes(16).hex_encode()+"."+ext
	if not Source._write(temp,bytes): return _fail("Cannot stage the selected asset.")
	if slot==THEME or slot.begins_with("ui:"):
		var ok := _ui(slot,bytes,temp)
		DirAccess.remove_absolute(temp)
		return ok
	var result := Project.add_asset(temp)
	DirAccess.remove_absolute(temp)
	if result.has("error"): return _fail(result.error)
	var file: String = result.path
	if slot in [GROUND,OBJECT]:
		var art := Art.new()
		var brushes := [{"name":name}]
		if ext=="mtetiles":
			var kit := art.kit(file)
			if kit.is_empty(): return _fail(art.error)
			brushes = kit.all
		elif art.resolve({"file":file}).is_empty(): return _fail(art.error)
		var before := assets.size()
		var answer := Project.Terrain.add_library(assets,file,brushes) if slot==GROUND else Project.Scenery.add(assets,file,brushes)
		if before==assets.size(): return _fail(answer)
		message = "Added %d brushes to Maps & terrain."%(assets.size()-before)
		return _save(cfg,prior)
	var link := client.source.duplicate()
	link.merge({"path":path,"member":member,"blob":client.entries[path].sha,"revision":client.revision,"policy":policy})
	var binding := {"file":file,"github":link}
	if ext=="glb" and old.get("file","").ends_with(".glb"):
		for flag in ["watercolor","field_clips","animated"]:
			if old.has(flag): binding[flag]=old[flag]
	if not old.is_empty() and (not same or last.blob!=link.blob):
		var previous := old.duplicate(true)
		if previous.get("github") is Dictionary: previous.github.erase("previous")
		link.previous = previous
	elif last.has("previous"): link.previous = last.previous
	if not _check(binding,slot,not same): return false
	assets[slot] = binding
	message = "Linked %s  •  %s"%[slot,link.blob.left(8)]
	return _save(cfg,prior)

func set_policy(slot: String, policy: String) -> bool:
	var prior := Context.read_table("adventure")
	var cfg := prior.duplicate(true)
	var link := link_of(cfg.standalone.assets.get(slot,{}))
	if link.is_empty() or not policy in POLICIES: return _fail("Select a linked assignment.")
	link.policy = policy
	return _save(cfg,prior)

func rollback(slot: String) -> bool:
	var prior := Context.read_table("adventure")
	var cfg := prior.duplicate(true)
	var current: Dictionary = cfg.standalone.assets.get(slot,{})
	var previous = link_of(current).get("previous")
	if not previous is Dictionary or not previous.get("file") is String or not Project.media_path(previous.file):
		return _fail("No earlier version available.")
	var dir := DirAccess.open(Context.root)
	if not dir or dir.is_link(previous.file.get_base_dir()) or dir.is_link(previous.file) or FileAccess.get_sha256(Context.root.path_join(previous.file))!=previous.file.get_file().get_basename():
		return _fail("The previous version is missing or changed.")
	if not _check(previous,slot): return false
	var link := link_of(previous)
	if not link.is_empty():
		current.github.erase("previous")
		link.previous = current
		link.policy = "pin"
	cfg.standalone.assets[slot] = previous
	return _save(cfg,prior)
