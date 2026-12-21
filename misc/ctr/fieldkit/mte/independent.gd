extends RefCounted
## Identity and project data for native games with no cartridge dependency.
const Battle = preload("battle_data.gd")
const Context = preload("context.gd")
const Rules = preload("pokemon_rules.gd")
const Sequence = preload("res://opening/sequence.gd")
const HomeArt = preload("home_art.gd")
const TARGET := "standalone-3ds"
const Scenery = preload("res://addons/map_painter/scenery.gd")
const Terrain = preload("res://addons/map_painter/terrain.gd")
const TERRAIN := "gpscwbtrfxh"
const TILE_NAMES := ["Lawn", "Path", "Sand", "Stone", "Water", "Bridge", "Tree", "Rock", "Fence", "Flowers", "Tall grass"]
const ACTORS := ["guide", "trainer", "rival", "nurse", "shop", "hero"]
const MAX_ART := 16 * 1024 * 1024

static func new_id() -> String:
	return "E" + Crypto.new().generate_random_bytes(2).hex_encode().to_upper()

static func product(uid: String) -> String:
	var letters := "ABCDEFGHIJKLMNOPQRSTUVWXYZ"
	var value := uid.right(4).hex_to_int()
	var name := ""
	for i in 3:
		name = letters[value % 26] + name
		value /= 26
	return "CTR-P-" + "WXYZ"[value % 4] + name

static func title_id(uid: String) -> String:
	return "000400000" + uid + "00"

static func template(title: String) -> Dictionary:
	# A blank canvas, with enough editable records to boot and try every tool.
	var first := {"name":"Dewling", "types":["water"], "ability":"Ripple",
		"base":{"hp":48,"atk":52,"def":44,"spa":60,"spd":45,"spe":54},
		"catch_rate":140,"yield":52,"learn":[[1,"nudge"],[3,"splash"]]}
	var second := first.duplicate(true)
	second.name = "Mosskit"
	second.types = ["grass"]
	second.ability = "Canopy"
	second.base.def = 61
	var adventure := {"title":title,"home":"start","players":{"hero":"Alex"},
		"starters":["dew"],"counters":{"dew":"moss"},"inventory":{"tonic":3,"prism":4},
		"funds":500,"intro":"","standalone":{"uid":new_id(),"publisher":"Independent","assets":{}}}
	var partners := {"dew":first,"moss":second}
	adventure.standalone.battle = Battle.defaults(partners)
	return {
		"adventure":adventure,
		"maps":{"start":{"name":"First clearing","world":{"adaptive":true},"bounds":[0,0,24,18],"spawn":[12.5,9.5],"events":[],"encounters":[]}},
		"moves":{"nudge":{"name":"Nudge","type":"normal","category":"physical","contact":true,"power":40,"accuracy":100,"pp":30},
			"splash":{"name":"Ripple","type":"water","category":"special","power":55,"accuracy":95,"pp":20}},
		"species":partners,
		"items":{"tonic":{"name":"Tonic","effect":"heal","description":"Restores 20 HP.","price":80},
			"prism":{"name":"Prism","effect":"catch","description":"Catch a wild creature.","price":100},
			"cord":{"name":"Linking Cord","effect":"hold","description":"Use on a compatible partner to evolve it.","price":300}},
		"trainers":{"scout":{"name":"Scout","reward":100,"before":"Ready to practice?","after":"Good match!",
			"party":[{"id":"moss","level":3}]}}
	}

const IMPACTS := ["hit:physical","hit:special"]

static func image_only(slot: String) -> bool:
	return slot in HomeArt.SIZES or slot=="cover" or slot in IMPACTS

static func character_glb(slot: String, path: String) -> bool:
	return path.ends_with(".glb") and (slot=="hero" or slot.begins_with("actor:") or slot.begins_with("species:") or slot.begins_with("mount:") or slot.begins_with("ride:") or slot.begins_with("gear:"))

# Only character GLBs use this setting. An omitted key also covers older
# assignments. A saved false is a deliberate choice of standard lighting.
static func character_watercolor(binding: Dictionary) -> bool:
	return binding.get("watercolor",true)

static func slots(species: Dictionary, sun := false) -> Dictionary:
	var result := {"icon":"Launcher icon","cover":"Title background","hero":"Player"}
	for i in TERRAIN.length():
		result["tile:" + TERRAIN[i]] = "Brush  /  " + TILE_NAMES[i]
	for actor in ACTORS:
		result["actor:" + actor] = "NPC  /  " + actor.capitalize()
	for key in species:
		if not sun: result["mount:" + key] = "Surf mount  /  " + species[key].name
		result["species:" + key] = "Partner  /  " + species[key].name
	if sun:
		const Field = preload("field_actions.gd")
		result["gear:land"] = "Ride Wear  /  Land rider"
		result["gear:water"] = "Ride Wear  /  Water rider"
		for key in Field.RIDES: result["ride:"+key] = "Ride Pager  /  "+Field.RIDES[key]
	result[IMPACTS[0]]="Battle impact  /  Physical"
	result[IMPACTS[1]]="Battle impact  /  Special"
	result["icon_small"]="HOME Menu  /  Small icon"
	result["banner"]="HOME Menu  /  Banner"
	return result

static func media_path(path: String) -> bool:
	if Sequence.valid_path(path):
		return true
	var key := path.get_file().get_basename()
	return path == "models/" + path.get_file() and path.get_extension() in ["glb","mtetiles"] and key.length() == 64 and key == key.to_lower() and key.is_valid_hex_number(false)

static func label(text, limit: int) -> bool:
	return text is String and not text.strip_edges().is_empty() and text.to_utf16_buffer().size() <= 2 * limit and not text.contains("\n") and not text.contains("\r")

# Only called on the staged copy. Source assets and settings remain untouched.
static func prepare_sun_copy(data: Dictionary, root: String) -> String:
	if Battle.is_sun(data): return ""
	const Audio = preload("audio_bank.gd")
	var obsolete := {}
	for ref in data.assets.values():
		if not media_path(ref.file): return "Invalid template artwork."
		obsolete[ref.file] = true
	var theme: String = preload("ui_art.gd").FILE
	if FileAccess.file_exists(root.path_join(theme)): obsolete[theme] = true
	if FileAccess.file_exists(root.path_join(Audio.FILE)):
		var audio := Audio.new()
		if not audio.open(root): return audio.error
		obsolete[Audio.FILE] = true
		for track in audio.tracks.values(): obsolete[track.file] = true
	for path in preload("motion_data.gd").files(root): obsolete[path] = true
	for path in obsolete:
		if DirAccess.remove_absolute(root.path_join(path))!=OK:
			return "Could not separate the template media."
	data.assets.clear()
	data.erase("home_menu")
	data.erase("field")
	data.erase("ruby_terrain")
	return ""

static func profile_issue(data: Dictionary) -> String:
	if not is_integer(data.get("battle_generation",6),7) or not data.get("base_product","") is String:
		return "Invalid ROM profile. Restore the original battle settings."
	if Battle.is_sun(data):
		if not data.has("battle_generation") or data.battle_generation!=7 or data.get("base_product","CTR-P-A2AA")!="CTR-P-A2AA":
			return "Ultra Sun requires Gen 7 battle rules. Restore the original Ultra Sun project settings."
		if data.get("ruby_terrain",false):
			return "Ultra Sun projects cannot use the Omega Ruby terrain profile."
	elif data.get("battle_generation",6)!=6 or data.get("base_product","CTR-P-ECRA")!="CTR-P-ECRA":
		return "Invalid Omega Ruby project settings."
	return ""

static func validate(cfg: Dictionary, maps: Dictionary, species: Dictionary, items: Dictionary) -> String:
	if maps.size()>preload("zone_data.gd").MAX_MAPS:
		return "Standalone projects support up to 4,096 maps."
	var data = cfg.get("standalone")
	if not data is Dictionary or not data.get("uid") is String or not data.get("assets") is Dictionary:
		return "Missing standalone game settings."
	if not data.get("ultra_terrain",false) is bool or (data.get("ultra_terrain",false) and data.get("ruby_terrain",false)):
		return "Select one field material set."
	var profile := profile_issue(data)
	if profile: return profile
	var fps = data.get("render_fps",60)
	if not is_integer(fps,60) or int(fps) not in [40,60]:
		return "Choose the default frame rate or 40 FPS."
	var home_issue := HomeArt.validate(data.get("home_menu",{}))
	if home_issue: return home_issue
	var uid: String = data.uid
	if uid.length() != 5 or not uid.begins_with("E") or uid != uid.to_upper() or not uid.is_valid_hex_number(false):
		return "Use a five-digit hexadecimal ID between E0000 and EFFFF."
	if not label(cfg.get("title"), 63) or not label(data.get("publisher"), 63) or not maps.has(cfg.get("home")):
		return "Choose a starting map and give the game a title and publisher (1–63 characters)."
	if not cfg.get("players") is Dictionary or not label(cfg.players.get("hero"), 24) or not cfg.get("intro") is String or cfg.intro.length() > 500:
		return "Enter a player name and up to 500 characters for the introduction."
	if not cfg.get("starters") is Array or cfg.starters.size() != 1 or not species.has(cfg.starters[0]):
		return "Choose an existing starting partner."
	if not cfg.get("inventory") is Dictionary or not is_integer(cfg.get("funds"), 9999999):
		return "Check starting inventory and funds."
	for key in cfg.inventory:
		if not items.has(key) or not is_integer(cfg.inventory[key], 9999):
			return "Check the starting count for " + key
	var dex = data.get("pokedex",{})
	if not dex is Dictionary:
		return "Check the Pokédex entries."
	var assigned := {}
	for id in dex:
		if not species.has(id):
			return "Missing species for Pokédex entry "+str(id)
		var problem := Rules.check_dex(dex[id],false)
		if problem:
			return problem
		var number := int(dex[id].get("number",0))
		if number>0:
			if assigned.has(number):
				return "Regional number %d is already assigned to another Pokémon." % number
			assigned[number] = id
	var battle = data.get("battle") if data.has("battle") else Battle.defaults(species)
	var problem_data := Battle.validate(battle)
	if problem_data: return problem_data
	var moves := Context.read_table("moves")
	for move in moves.values():
		if not move is Dictionary or not battle.types.has(move.get("type")):
			return "A move refers to a missing type."
	for id in species:
		var problem := Rules.check_species(id,species[id],false,species,moves,items,maps,battle)
		if problem:
			return species[id].name+" • "+problem
	for map in maps.values():
		var problem := preload("zone_data.gd").validate(map.get("world",{}),maps)
		if problem:
			return map.name+" • "+problem
		if not Rules.whole(map.get("weather",0),0,Rules.WEATHER.size()-1) or not Rules.whole(map.get("landmark",0),0,3):
			return "Check the map weather and evolution landmark."
	var field_issue := preload("field_actions.gd").new().setup(data,species,items,maps)
	if field_issue: return field_issue
	var choices := slots(species,Battle.is_sun(data))
	var dir := DirAccess.open(Context.root)
	if not dir or dir.is_link("models") or dir.is_link("opening") or dir.is_link("data"):
		return "Keep the data and assets inside the project."
	var verified := {}
	var library_slots := {}
	for slot in data.assets:
		var ref = data.assets[slot]
		var ground := Terrain.from_slot(slot)
		var prop := Scenery.valid_key(slot)
		if (not prop and not choices.has(slot) and ground == "") or not ref is Dictionary or not ref.get("file") is String or not media_path(ref.file) or not is_integer(ref.get("brush",0), 127):
			return "Invalid artwork for " + str(slot)
		var rel: String = ref.file
		if (slot.begins_with("ride:") or slot.begins_with("gear:")) and not rel.ends_with(".glb"): return "Use a GLB for "+slot
		if prop:
			if not label(ref.get("label"),120) or not Scenery.valid_size(ref.get("footprint")):
				return "Invalid scenery properties for "+slot
			if rel.ends_with(".mtetiles") and ref.has("brush"):
				if not library_slots.has(rel): library_slots[rel] = {}
				library_slots[rel]["p"+str(int(ref.brush))] = slot
			elif not rel.ends_with(".glb") or ref.has("brush"):
				return "Invalid scenery model for "+slot
		if ground != "":
			if not rel.ends_with(".mtetiles") or not ref.has("brush"):
				return "Invalid library assignment for " + slot
			if not library_slots.has(rel):
				library_slots[rel] = {}
			var index := int(ref.brush)
			if library_slots[rel].has(index):
				return "Duplicate terrain brush in " + slot
			library_slots[rel][index] = ground
		if ref.has("watercolor") and (not ref.watercolor is bool or not character_glb(slot,rel)):
			return "Watercolor and ink requires a character GLB."
		if ref.has("field_clips") and (not ref.field_clips is bool or (slot!="hero" and not slot.begins_with("actor:") and not slot.begins_with("ride:") and not slot.begins_with("gear:")) or not rel.ends_with(".glb")):
			return "Only player and NPC GLBs can use embedded field actions."
		if ref.has("animated") and (not ref.animated is bool or not slot.begins_with("species:") or not rel.ends_with(".glb")):
			return "Only partner GLBs support embedded battle animations."
		if image_only(slot) and not Sequence.valid_path(rel):
			return "Use a PNG, JPG or WebP for HOME Menu art, the title and battle impacts."
		if verified.has(rel):
			continue
		var file := FileAccess.open(Context.root.path_join(rel), FileAccess.READ)
		if dir.is_link(rel) or not file or file.get_length() > MAX_ART or FileAccess.get_sha256(Context.root.path_join(rel)) != rel.get_file().get_basename():
			return "Missing, linked, changed or oversized asset for " + slot
		verified[rel] = true
	for path in library_slots:
		var art = load("res://mte/independent_art.gd").new()
		var library: Dictionary = art.kit(path)
		if library.is_empty(): return art.error
		for index in library_slots[path]:
			var code: String = library_slots[path][index]
			if index is String:
				if index.substr(1).to_int()>=library.all.size(): return "Missing object brush for "+code
				continue
			if index >= library.all.size() or Terrain.role(library.all[index]) != Terrain.base(code):
				return "Wrong terrain type or missing brush for " + Terrain.slot(code)
	for row in maps.values():
		var issue := Scenery.validate(row,data.assets)
		if issue: return row.name+" • "+issue
	for code in Terrain.used(maps):
		if not data.assets.has(Terrain.slot(code)):
			return "Missing terrain brush " + Terrain.slot(code)
	return ""

static func is_integer(v, limit: int) -> bool:
	return (v is int or v is float) and is_finite(v) and floor(v) == v and v >= 0 and v <= limit

static func add_asset(path: String) -> Dictionary:
	var file := FileAccess.open(path, FileAccess.READ)
	if not file or not file.get_length() or file.get_length() > MAX_ART:
		return {"error":"Select a readable asset up to 16 MiB."}
	var ext := path.get_extension().to_lower()
	if ext in Sequence.IMAGES:
		return Sequence.import_asset(path,false)
	if ext not in ["glb","mtetiles"]:
		return {"error":"Select a supported asset."}
	var root := DirAccess.open(Context.root)
	var digest := FileAccess.get_sha256(path)
	var rel := "models/" + digest + "." + ext
	var dest := Context.root.path_join(rel)
	if not root or root.is_link("models") or root.is_link(rel) or not media_path(rel):
		return {"error":"Invalid asset location."}
	if not FileAccess.file_exists(dest) and DirAccess.copy_absolute(ProjectSettings.globalize_path(path),dest) != OK:
		return {"error":"Could not copy asset."}
	if FileAccess.get_sha256(dest) != digest:
		return {"error":"The asset copy failed its checksum."}
	return {"path":rel}
