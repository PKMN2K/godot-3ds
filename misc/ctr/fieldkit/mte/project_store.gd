extends RefCounted
## Versioned editable workspace plus a portable ZIP checkpoint. No engine code,
## ROM image, build artifacts or player saves are part of the format.
const Independent = preload("independent.gd")
const Sequence = preload("res://opening/sequence.gd")
const UiArt = preload("ui_art.gd")
const Motion = preload("motion_data.gd")
const Maps = preload("map_tools.gd")
const Card = preload("ctr_image.gd")
const Context = preload("context.gd")
const Records = preload("res://addons/field_guide/records.gd")
const Document = preload("res://addons/map_painter/document.gd")
const TABLES := ["adventure", "maps", "species", "moves", "items", "trainers"]
const MANIFEST := "project.mteproj"
const VERSION := 1
const Audio = preload("audio_bank.gd")
const MAX_FILE := 64 * 1024 * 1024
const MAX_PACK := 256 * 1024 * 1024
# The map table may hold thousands of painted grids. Only standalone maps
# receive this exception. Keep individual media and other targets unchanged.
const MAP_TABLE := "data/maps.json"
const MAX_MAP_TABLE := 1024 * 1024 * 1024
const MAX_WORLD_PACK := 1536 * 1024 * 1024
const MAX_FILES := 4096
const STANDALONE_FILES := MAX_FILES + Audio.TOTAL + 4096 # Individual scenery GLBs.
# ZIPReader can include the parent folders of assigned slots as entries.
const MOTION_DIRS := ["animations/", Motion.FOLDER + "/"]
var error := ""

func _fail(message: String) -> bool:
	error = message
	return false

func _manifest(dir: String) -> Dictionary:
	var value = JSON.parse_string(FileAccess.get_file_as_string(dir.path_join(MANIFEST)))
	if not value is Dictionary or value.get("format") != "mte-project" or value.get("version") != VERSION:
		return {}
	if not value.get("id") is String or not value.id.is_valid_ascii_identifier() or not Records._label(value.get("title")):
		return {}
	if value.get("target", "fieldkit") not in ["fieldkit", Card.TARGET, Independent.TARGET]:
		return {}
	return value

func is_card() -> bool:
	return not Context.root.is_empty() and _manifest(Context.root).get("target") == Card.TARGET

func is_independent() -> bool:
	return not Context.root.is_empty() and _manifest(Context.root).get("target") == Independent.TARGET

func create_independent(dest: String, title: String, populate := Callable()) -> bool:
	dest = ProjectSettings.globalize_path(dest).simplify_path()
	title = title.strip_edges()
	if not Independent.label(title,63):
		return _fail("Enter a project title of 1–63 characters.")
	var stage := _stage(dest)
	if stage.is_empty():
		return false
	var meta := {"format":"mte-project","version":VERSION,"target":Independent.TARGET,
		"id":"mte_" + Crypto.new().generate_random_bytes(16).hex_encode(), "title":title}
	var tables := Independent.template(title)
	if not _json(stage.path_join(MANIFEST),meta) or DirAccess.make_dir_absolute(stage.path_join("models")) != OK:
		_clean(stage)
		return _fail("Could not create standalone project.")
	if populate.is_valid():
		# Import assets into the unpublished staging directory, never the current project.
		var previous := Context.root
		Context.root = stage
		error = populate.call(tables)
		Context.root = previous
		if not error.is_empty():
			_clean(stage)
			return false
	for table in TABLES:
		if not _json(stage.path_join("data/%s.json" % table), tables[table]):
			_clean(stage)
			return _fail("Could not create " + table)
	return _finish(stage,dest)

func save_independent(cfg: Dictionary, prior: Dictionary) -> bool:
	if not is_independent() or Context.read_table("adventure") != prior:
		return _fail("The project changed. Reload settings before saving.")
	var previous: Dictionary = prior.get("standalone",{})
	if cfg.get("standalone") is Dictionary and (Independent.Battle.is_sun(previous)!=Independent.Battle.is_sun(cfg.standalone) or not is_same(previous.get("base_product"),cfg.standalone.get("base_product"))):
		return _fail("The base game is fixed by the original ROM. Create a new project for another game.")
	error = Independent.validate(cfg, Context.read_table("maps"), Context.read_table("species"), Context.read_table("items"))
	if not error.is_empty():
		return false
	var dest := Context.table_path("adventure")
	var temp := dest + ".tmp-" + Crypto.new().generate_random_bytes(12).hex_encode()
	if not _json(temp,cfg) or DirAccess.rename_absolute(temp,dest) != OK:
		DirAccess.remove_absolute(temp)
		return _fail("Failed to save game settings.")
	return true

func create_card(dest: String, plan: Dictionary) -> bool:
	dest = ProjectSettings.globalize_path(dest).simplify_path()
	var problem := Card.validate(plan)
	if not problem.is_empty():
		return _fail(problem)
	var stage := _stage(dest)
	if stage.is_empty():
		return false
	var meta := {"format":"mte-project", "version":VERSION, "target":Card.TARGET,
		"id":"mte_" + Crypto.new().generate_random_bytes(16).hex_encode(), "title":dest.get_file()}
	if not _json(stage.path_join(MANIFEST), meta) or not _json(stage.path_join(Card.TABLE), plan):
		_clean(stage)
		return _fail("Unable to save the cartridge project.")
	return _finish(stage, dest)

func save_card(plan: Dictionary) -> bool:
	error = Card.validate(plan)
	if not error.is_empty():
		return false
	var prior := Context.read_table("cartridge") if is_card() else {}
	if prior.get("product") != plan.product or prior.get("source_sha256") != plan.source_sha256:
		return _fail("The active project and source do not match.")
	var path := Context.table_path("cartridge")
	var tmp := path + ".tmp-" + Crypto.new().generate_random_bytes(12).hex_encode()
	if not _json(tmp, plan) or DirAccess.rename_absolute(tmp, path) != OK:
		DirAccess.remove_absolute(tmp)
		return _fail("Could not save cartridge settings.")
	return true

func activate(path: String) -> bool:
	error = ""
	if path.get_file() != MANIFEST:
		return _fail("Select project.mteproj inside a project folder.")
	var dir := ProjectSettings.globalize_path(path).get_base_dir()
	var meta := _manifest(dir)
	if meta.is_empty():
		return _fail("Unrecognized or unsupported project manifest.")
	var old_root := Context.root
	var old_id := Context.project_id
	Context.root = dir
	Context.project_id = meta.id
	var accepted := validate_active()
	if accepted and Context.source_check.is_valid():
		error = Context.source_check.call(meta.get("target","fieldkit"))
		accepted = error.is_empty()
	if not accepted:
		Context.root = old_root
		Context.project_id = old_id
		return false
	return true

func validate_active() -> bool:
	if FileAccess.file_exists(Context.root.path_join(UiArt.FILE)):
		if not is_card() and not is_independent(): return _fail("UI artwork requires a 3DS project.")
		var theme_art := UiArt.new()
		if not theme_art.open_project(Context.root,is_card()): return _fail(theme_art.error)
	error = Motion.validate(Context.root,is_card())
	if not error.is_empty(): return false
	if is_card():
		if not FileAccess.file_exists(Context.table_path("cartridge")):
			return _fail("The cartridge plan is missing.")
		var plan := Context.read_table("cartridge")
		error = Card.validate(plan)
		if error.is_empty():
			error = Card.check_extras(plan,Context.root)
		if error.is_empty():
			var directory := DirAccess.open(Context.root)
			if not directory or directory.is_link("data") or directory.is_link("layouts") or directory.is_link(Maps.DELTA):
				return _fail("Linked project data is unsupported.")
			error = Maps.validate(Context.root, plan.source_sha256)
		return error.is_empty()
	if is_independent():
		var root := DirAccess.open(Context.root)
		if not root or root.is_link("data") or FileAccess.file_exists(Context.root.path_join(Card.TABLE)) or FileAccess.file_exists(Context.root.path_join(Maps.DELTA)):
			return _fail("Standalone projects cannot contain cartridge data.")
		for key in TABLES:
			if root.is_link("data/%s.json" % key):
				return _fail("Linked data tables are unsupported.")
	var types := preload("battle_data.gd").current_types()
	for table in TABLES:
		# Document loads and validates the entire map table below.
		if table == "maps": continue
		var source := FileAccess.get_file_as_string(Context.table_path(table))
		var data = JSON.parse_string(source)
		if not data is Dictionary or data.is_empty():
			return _fail("Missing or invalid table: " + table)
		if table == "adventure":
			continue
		if Records.index(source).size() != data.size():
			return _fail("Invalid or duplicate records: " + table)
		for key in data:
			if not key.is_valid_ascii_identifier() or not data[key] is Dictionary:
				return _fail("Invalid record ID or shape: %s/%s" % [table, key])
			var problem := Records.validate(table, data[key],types)
			if not problem.is_empty():
				return _fail("%s/%s: %s" % [table, key, problem])
	var doc := Document.new(Context.table_path("maps"))
	var issue := doc.load_maps(true)
	if not issue.is_empty():
		return _fail(issue)
	var cfg := Context.read_table("adventure")
	if is_independent():
		error = Independent.validate(cfg,doc.maps,Context.read_table("species"),Context.read_table("items"))
		return error.is_empty()
	if not Records._label(cfg.get("title")) or not doc.maps.has(cfg.get("home")):
		return _fail("Adventure needs a title and an existing home map.")
	if not cfg.get("players") is Dictionary or cfg.players.size() < 2 or cfg.players.size() > 3 or not cfg.players.values().all(Records._label):
		return _fail("Adventure needs two or three named players.")
	if not cfg.get("starters") is Array or cfg.starters.size() < 2 or cfg.starters.size() > 3 or not cfg.get("counters") is Dictionary:
		return _fail("Adventure needs two or three starter choices and counters.")
	var species := Context.read_table("species")
	if cfg.has("opening"):
		var issue_opening := Sequence.validate(cfg.opening, species)
		if issue_opening != "":
			return _fail(issue_opening)
	for id in cfg.starters:
		if not species.has(id) or not species.has(cfg.counters.get(id)):
			return _fail("Unknown starter or counter.")
	var items := Context.read_table("items")
	if not cfg.get("inventory") is Dictionary or not Records._integer(cfg.get("funds"), 0, 999999999) or not cfg.get("intro") is String:
		return _fail("Check starting inventory, funds and introduction.")
	for id in cfg.inventory:
		if not items.has(id) or not Records._integer(cfg.inventory[id], 0, 999999):
			return _fail("Invalid starting inventory item.")
	# These IDs are still required by Fieldkit's current gameplay implementation.
	for id in ["tonic", "prism", "berry"]:
		if not items.has(id) or not cfg.inventory.has(id):
			return _fail("The current runtime requires " + id + " in items and starting inventory.")
	return true

func _write(path: String, bytes: PackedByteArray) -> bool:
	if DirAccess.make_dir_recursive_absolute(path.get_base_dir()) != OK:
		return false
	var file := FileAccess.open(path, FileAccess.WRITE)
	if not file:
		return false
	file.store_buffer(bytes)
	file.close()
	return FileAccess.get_file_as_bytes(path) == bytes

func _json(path: String, data: Dictionary) -> bool:
	return _write(path, (JSON.stringify(data, "  ", false, true) + "\n").to_utf8_buffer())

func _stage(dest: String) -> String:
	error = ""
	if DirAccess.dir_exists_absolute(dest) or FileAccess.file_exists(dest):
		error = "Choose an unused project folder; existing content will not be replaced."
		return ""
	var dir := dest + ".mte-tmp-" + str(OS.get_process_id()) + "-" + str(Time.get_ticks_usec())
	if DirAccess.make_dir_absolute(dir) != OK:
		error = "Cannot create project folder. Check its parent and permissions."
		return ""
	return dir

func _clean(dir: String) -> void:
	var handle := DirAccess.open(dir)
	if not handle:
		return
	for name in handle.get_directories():
		# Only remove the staging directory we created, never follow symlinks.
		if not handle.is_link(name):
			_clean(dir.path_join(name))
	for name in handle.get_files():
		DirAccess.remove_absolute(dir.path_join(name))
	DirAccess.remove_absolute(dir)

func _finish(stage: String, dest: String) -> bool:
	var prior_root := Context.root
	var prior_id := Context.project_id
	if not activate(stage.path_join(MANIFEST)):
		_clean(stage)
		return false
	Context.root = prior_root
	Context.project_id = prior_id
	if DirAccess.dir_exists_absolute(dest) or FileAccess.file_exists(dest) or DirAccess.rename_absolute(stage, dest) != OK:
		_clean(stage)
		return _fail("Could not finalize project; no existing project was replaced.")
	return activate(dest.path_join(MANIFEST))

func create(dest: String, title: String) -> bool:
	dest = ProjectSettings.globalize_path(dest).simplify_path()
	if title.strip_edges().is_empty():
		return _fail("Enter a project name.")
	var stage := _stage(dest)
	if stage.is_empty():
		return false
	for table in TABLES:
		var bytes := FileAccess.get_file_as_bytes("res://data/%s.json" % table)
		if bytes.is_empty() or not _write(stage.path_join("data/%s.json" % table), bytes):
			_clean(stage)
			return _fail("Unable to copy starter data.")
	var cfg: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(stage.path_join("data/adventure.json")))
	cfg.title = title.strip_edges()
	var meta := {"format":"mte-project", "version":VERSION, "id":"mte_" + Crypto.new().generate_random_bytes(16).hex_encode(), "title":cfg.title}
	if not _json(stage.path_join(MANIFEST), meta) or not _json(stage.path_join("data/adventure.json"), cfg) or DirAccess.make_dir_absolute(stage.path_join("models")) != OK:
		_clean(stage)
		return _fail("Unable to write the project manifest.")
	return _finish(stage, dest)

static func _layout(path: String) -> bool:
	var file := path.get_file()
	if path != "layouts/" + file or file.begins_with(".") or not file.is_valid_filename() or file.get_extension().to_lower() not in ["p3l", "p3t", "mtetiles"]:
		return false
	if file.get_extension().to_lower() == "mtetiles":
		var digest := file.trim_prefix("blender-").trim_suffix(".mtetiles")
		return file == "blender-" + digest + ".mtetiles" and digest.length() == 64 and digest.to_lower() == digest and digest.is_valid_hex_number(false)
	var stem := file.get_slice(".", 0).strip_edges().to_upper()
	return not (stem in ["CON", "PRN", "AUX", "NUL"] or (stem.length() == 4 and stem.left(3) in ["COM", "LPT"] and stem.right(1).is_valid_int()))

# Keep a converted brush library with its layouts. Match both the embedded
# checksum and the immutable ID that the palette and design reference.
static func _kit_valid(name: String, data: PackedByteArray) -> bool:
	if not name.ends_with(".mtetiles"):
		return true
	if data.size() < 40 or data.size() > 4194304 or data.slice(0, 4).get_string_from_ascii() != "MTB1":
		return false
	var hash := HashingContext.new()
	hash.start(HashingContext.HASH_SHA256)
	hash.update(data.slice(0, data.size() - 32))
	var digest := hash.finish()
	if digest != data.slice(data.size() - 32):
		return false
	if name.begins_with("models/"):
		hash.start(HashingContext.HASH_SHA256)
		hash.update(data)
		return name == "models/" + hash.finish().hex_encode() + ".mtetiles"
	return name == "layouts/blender-" + digest.hex_encode() + ".mtetiles"

static func allowed(path: String) -> bool:
	if not Motion.parse_path(path).is_empty() or Audio.valid_file(path) or path in [MANIFEST, Card.TABLE, Maps.WORLD, Maps.DELTA, UiArt.FILE] or _layout(path) or Sequence.valid_path(path, true) or Independent.media_path(path):
		return true
	for table in TABLES:
		if path == "data/%s.json" % table:
			return true
	if not path.begins_with("models/") or not path.ends_with(".glb") or path.contains("\\") or path.contains(":"):
		return false
	for part in path.split("/"):
		if part in ["", ".", ".."] or not part.is_valid_filename() or part.begins_with("."):
			return false
	return true

func _collect_models(dir: String, relative: String, files: Array[String]) -> bool:
	var handle := DirAccess.open(dir.path_join(relative))
	if not handle:
		return true
	for name in handle.get_files():
		var path := relative.path_join(name)
		if allowed(path):
			if handle.is_link(name) or files.size() >= MAX_FILES:
				return _fail("Too many models or a linked file: " + path)
			files.append(path)
	for name in handle.get_directories():
		if handle.is_link(name):
			return _fail("Linked model folders are not supported.")
		if not _collect_models(dir, relative.path_join(name), files):
			return false
	return true

static func _file_limit(name: String, standalone: bool) -> int:
	return MAX_MAP_TABLE if standalone and name==MAP_TABLE else MAX_FILE

func pack(path: String) -> bool:
	if Context.root.is_empty():
		return _fail("Open a project first.")
	if not validate_active():
		return false
	if not path.ends_with(".mtepack") or FileAccess.file_exists(path):
		return _fail("Choose a new .mtepack filename.")
	var files: Array[String] = [MANIFEST]
	files.append_array(Motion.files(Context.root))
	if FileAccess.file_exists(Context.root.path_join(UiArt.FILE)): files.append(UiArt.FILE)
	if FileAccess.file_exists(Context.root.path_join(Audio.FILE)):
		var bank := Audio.new()
		if not bank.open(Context.root):
			return _fail(bank.error)
		files.append(Audio.FILE)
		var project_dir := DirAccess.open(Context.root)
		var recordings := {}
		for row in bank.tracks.values():
			if not recordings.has(row.file):
				if project_dir.is_link(row.file):
					return _fail("Linked recordings cannot be saved.")
				files.append(row.file)
				recordings[row.file] = true
	if is_card():
		if FileAccess.file_exists(Context.root.path_join(Maps.PENDING)):
			return _fail(Maps.FINISH)
		files.append(Card.TABLE)
		if FileAccess.file_exists(Context.root.path_join(Maps.WORLD)):
			if DirAccess.open(Context.root).is_link(Maps.WORLD):
				return _fail("Linked world settings are unsupported.")
			files.append(Maps.WORLD)
		if FileAccess.file_exists(Context.root.path_join(Maps.DELTA)):
			files.append(Maps.DELTA)
		var layouts := DirAccess.open(Context.root.path_join("layouts"))
		if layouts:
			var names := {}
			for name in layouts.get_files():
				if name.get_extension().to_lower() not in ["p3l", "p3t", "mtetiles"]:
					continue
				if layouts.is_link(name) or not _layout("layouts/" + name) or names.has(name.to_lower()) or files.size() >= MAX_FILES:
					return _fail("Invalid, linked or duplicate layout file " + name)
				names[name.to_lower()] = true
				files.append("layouts/" + name)
	else:
		for table in TABLES:
			files.append("data/%s.json" % table)
		var cfg := Context.read_table("adventure")
		if is_independent():
			for ref in cfg.standalone.assets.values():
				if not files.has(ref.file):
					files.append(ref.file)
		elif cfg.has("opening"):
			files.append_array(Sequence.assets(cfg.opening))
		if files.size() > (STANDALONE_FILES if is_independent() else MAX_FILES):
			return _fail("Too many project assets.")
		if not is_independent() and not _collect_models(Context.root, "models", files):
			return false
	if files.size()>(STANDALONE_FILES if is_independent() else MAX_FILES):
		return _fail("Too many project files for a checkpoint.")
	var temp := path + ".tmp-" + str(OS.get_process_id())
	var standalone := is_independent()
	var maximum := MAX_WORLD_PACK if standalone else MAX_PACK
	var zip := ZIPPacker.new()
	if zip.open(temp) != OK:
		return _fail("Cannot open checkpoint for writing.")
	var count := 0
	var ok := true
	for relative in files:
		var f := FileAccess.open(Context.root.path_join(relative), FileAccess.READ)
		if not f or f.get_length() > _file_limit(relative,standalone) or count + f.get_length() > maximum:
			ok = false
			break
		var bytes := f.get_buffer(f.get_length())
		count += bytes.size()
		if not _kit_valid(relative, bytes) or zip.start_file(relative) != OK or zip.write_file(bytes) != OK or zip.close_file() != OK:
			ok = false
			break
	if zip.close() != OK:
		ok = false
	if not ok or not _zip_limits(temp,standalone) or FileAccess.file_exists(path) or DirAccess.rename_absolute(temp, path) != OK:
		DirAccess.remove_absolute(temp)
		return _fail("Checkpoint could not be written or exceeded project limits.")
	return true

# Read standard ZIP central directory size metadata before asking ZIPReader
# to inflate any bytes. ZIP64, multipart, and oversized packages are rejected.
func _zip_limits(path: String, standalone := false) -> bool:
	var maximum := MAX_WORLD_PACK if standalone else MAX_PACK
	var file := FileAccess.open(path, FileAccess.READ)
	if not file or file.get_length() < 22 or file.get_length() > maximum:
		return false
	var end := file.get_length() - 22
	file.seek(end)
	if file.get_32() != 0x06054b50 or file.get_16() != 0 or file.get_16() != 0:
		return false
	var disk_count := file.get_16()
	var count := file.get_16()
	var directory_size := file.get_32()
	var offset := file.get_32()
	if file.get_16() != 0 or count != disk_count or count < 2 or count > STANDALONE_FILES or offset + directory_size != end:
		return false
	file.seek(offset)
	var total := 0
	for i in count:
		var start := file.get_position()
		if start + 46 > end or file.get_32() != 0x02014b50:
			return false
		file.seek(start + 24)
		var size := file.get_32()
		var name_len := file.get_16()
		var extra_len := file.get_16()
		var comment_len := file.get_16()
		total += size
		var next := start + 46 + name_len + extra_len + comment_len
		if total > maximum or next > end:
			return false
		if size>MAX_FILE:
			if not standalone or size>MAX_MAP_TABLE or name_len!=MAP_TABLE.length(): return false
			file.seek(start+46)
			if file.get_buffer(name_len)!=MAP_TABLE.to_utf8_buffer(): return false
		file.seek(next)
	return file.get_position() == end

func restore(path: String, dest: String) -> bool:
	error = ""
	dest = ProjectSettings.globalize_path(dest).simplify_path()
	var expanded := not _zip_limits(path)
	if expanded and not _zip_limits(path,true):
		return _fail("Invalid or oversized checkpoint package.")
	var zip := ZIPReader.new()
	if zip.open(path) != OK:
		return _fail("Cannot read checkpoint.")
	var names := zip.get_files()
	var seen := {}
	var total := 0
	for name in names:
		var lower := name.to_lower()
		if not (name in MOTION_DIRS or allowed(name) or (name.ends_with("/") and (name in ["data/", "opening/", "layouts/", "audio/"] or allowed(name + "model.glb")))) or seen.has(lower):
			zip.close()
			return _fail("Unsafe, unexpected or duplicate checkpoint path: " + name)
		seen[lower] = true
	if seen.has(Card.TABLE):
		if names.size() > MAX_FILES:
			zip.close()
			return _fail("Too many cartridge checkpoint entries.")
		for name in names:
			if name not in MOTION_DIRS and name not in [MANIFEST, Card.TABLE, Maps.WORLD, Maps.DELTA, UiArt.FILE, "data/", "layouts/", "audio/"] and not _layout(name) and not Audio.valid_file(name) and not Motion.parse_path(name).get("card",false):
				zip.close()
				return _fail("Unexpected cartridge checkpoint entry " + name)
	else:
		for name in names:
			if Motion.parse_path(name).get("card",false) or name in [Maps.DELTA, Maps.WORLD] or name.begins_with("layouts/"):
				zip.close()
				return _fail("Cartridge data requires a cartridge checkpoint.")
		for table in TABLES:
			if not seen.has("data/%s.json" % table):
				zip.close()
				return _fail("Missing data table: " + table)
	if not seen.has(MANIFEST):
		zip.close()
		return _fail("Missing project manifest.")
	if expanded:
		var meta = JSON.parse_string(zip.read_file(MANIFEST,true).get_string_from_utf8())
		if seen.has(Card.TABLE) or not meta is Dictionary or meta.get("target")!=Independent.TARGET:
			zip.close()
			return _fail("Only standalone projects support expanded checkpoints.")
	var maximum := MAX_WORLD_PACK if expanded else MAX_PACK
	var stage := _stage(dest)
	if stage.is_empty():
		zip.close()
		return false
	for name in names:
		if name.ends_with("/"):
			continue
		var bytes := zip.read_file(name, true)
		total += bytes.size()
		if bytes.is_empty() or bytes.size() > _file_limit(name,expanded) or total > maximum or not _kit_valid(name, bytes) or not _write(stage.path_join(name), bytes):
			zip.close()
			_clean(stage)
			return _fail("Checkpoint extraction failed: " + name)
	zip.close()
	if seen.has(Card.TABLE) != (_manifest(stage).get("target") == Card.TARGET):
		_clean(stage)
		return _fail("Checkpoint project type does not match its data.")
	if not seen.has(Card.TABLE) and not DirAccess.dir_exists_absolute(stage.path_join("models")):
		DirAccess.make_dir_absolute(stage.path_join("models"))
	return _finish(stage, dest)

func import_model(path: String) -> bool:
	if Context.root.is_empty() or not allowed("models/" + path.get_file()):
		return _fail("Select a self-contained .glb model.")
	var dest := Context.root.path_join("models").path_join(path.get_file())
	if FileAccess.file_exists(dest):
		return _fail("Model already exists. Rename the source to import a separate copy.")
	var f := FileAccess.open(path, FileAccess.READ)
	if not f or f.get_length() < 12 or f.get_length() > MAX_FILE or f.get_32() != 0x46546c67:
		return _fail("Invalid or oversized GLB file.")
	f.seek(0)
	if not _write(dest, f.get_buffer(f.get_length())):
		return _fail("Unable to copy model.")
	return true
