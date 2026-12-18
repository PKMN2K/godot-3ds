extends RefCounted
## Choose authoring data explicitly. Never walk the project root or MapWork.
const Store = preload("project_store.gd")
const Maps = preload("map_tools.gd")
const Card = preload("ctr_image.gd")
const Game = preload("independent.gd")
const Sequence = preload("res://opening/sequence.gd")
const SOURCE_DIR := "CustomAssets"
const MAX_FILES := 100000
const MAX_DEPTH := 24
const MEDIA_DIRS := ["models", "layouts", "opening", "assets", "audio", "textures",
	"animations", "sprites", "music", "sounds", "tilesets", "art", SOURCE_DIR]
const SKIP_DIRS := ["mapwork","romfs","exefs","ctr","build","builds","node_modules",
	"mapworkshop","saves","savedata","backups","exports-cache","__macosx","__pycache__"]
const FORMATS := {
	"Models": "blend obj mtl glb gltf fbx dae ply stl smd qc bch bcres bcmdl mdx mdl m3 vrm usd usda usdc abc 3dm",
	"Artwork": "png apng jpg jpeg webp bmp gif tif tiff tga dds ktx ktx2 exr hdr psd psb kra xcf ora ase aseprite pxo palette pal gpl ico blp",
	"Animation": "p3a bvh anim anm bcanm bcskla bcmata bcvis bck vta psa",
	"Audio": "wav ogg opus mp3 flac aif aiff m4a mid midi sf2 it mod xm s3m bcstm bcwav brstm bfwav",
	"Video": "ogv mp4 mov webm avi",
	"Tilesets": "p3t mtetiles tsx tsj",
	"Maps": "p3l tmx tmj",
	"Fonts": "ttf otf woff woff2 fnt",
	"Notes": "txt md csv tsv json xml yaml yml"
}
var files: Array = []
var skipped := 0
var omissions := {}
var total := 0
var error := ""
var _seen := {}
var _archived := {}
var _slots := {}
var _cancel: Callable

static func group(path: String) -> String:
	var ext := path.get_extension().to_lower()
	for category in FORMATS:
		if ext in FORMATS[category].split(" "):
			return category
	return ""

static func valid_component(name: String) -> bool:
	if name.is_empty() or name.begins_with(".") or name.ends_with(".") or name != name.strip_edges() or not name.is_valid_filename():
		return false
	if name.to_utf8_buffer().size() > 255:
		return false
	for ch in name:
		if ch.unicode_at(0) < 32 or ch in "\\/:*?\"<>|":
			return false
	var stem := name.get_slice(".",0).strip_edges().to_upper()
	if stem in ["CON", "NUL", "AUX", "PRN", "CONIN$", "CONOUT$"]:
		return false
	return not (stem.length() == 4 and stem.left(3) in ["COM", "LPT"] and stem.right(1) in "0123456789¹²³")

static func valid_path(path: String) -> bool:
	if path.is_empty() or path.to_utf8_buffer().size() > 700 or path.is_absolute_path():
		return false
	var pieces := path.split("/")
	if pieces.size() > MAX_DEPTH:
		return false
	for piece in pieces:
		if not valid_component(piece) or piece.to_lower() in SKIP_DIRS:
			return false
	if path in [Store.MANIFEST, Card.TABLE, Maps.DELTA]:
		return true
	if pieces.size() < 2:
		return false
	if path == Store.Audio.FILE:
		return true
	if pieces[0] == "data":
		return pieces.size() == 2 and pieces[1].get_extension() == "json" and pieces[1].get_basename() in Store.TABLES
	return pieces[0] in MEDIA_DIRS and not group(path).is_empty()

static func _valid_source(path: String) -> bool:
	for name in path.replace("\\","/").to_lower().split("/"):
		if name in SKIP_DIRS or name in [".git",".godot"]:
			return false
	return true

static func _link(path: String) -> bool:
	var folder := DirAccess.open(path.get_base_dir())
	return not folder or folder.is_link(path.get_file())

func _fail(message: String) -> bool:
	error = message
	return false

func _skip(category: String) -> void:
	skipped += 1
	omissions[category] = int(omissions.get(category,0))+1

func omission_report() -> String:
	if not skipped:
		return ""
	var lines := PackedStringArray(["","Excluded entries by type"])
	var keys := omissions.keys()
	keys.sort()
	for key in keys:
		lines.append("%s   %d" % [key,omissions[key]])
	return "\n".join(lines)+"\n"

func _add(path: String, rel: String) -> bool:
	if not valid_path(rel) or _link(path):
		return _fail("Unsupported name, folder, file type or link in " + rel)
	if _seen.has(rel.to_lower()):
		return _fail("Two sources would restore to " + rel + ". Choose folders with distinct names.")
	if files.size() >= MAX_FILES:
		return _fail("Too many files. Select fewer source folders.")
	var handle := FileAccess.open(path, FileAccess.READ)
	if not handle:
		return _fail("Cannot read " + rel)
	var length := handle.get_length()
	handle.close()
	var archive := "Project/" + rel
	if rel.begins_with(SOURCE_DIR + "/"):
		# Never flatten a Blender or OBJ source tree. Its materials use relative paths.
		archive = "Sources/" + rel.trim_prefix(SOURCE_DIR + "/")
	elif rel != Store.MANIFEST and not rel.begins_with("data/"):
		var category := group(rel)
		var folder := rel.get_slice("/",0)
		var relative := rel.trim_prefix(folder+"/") if folder == category.to_lower() or folder in ["models","opening","layouts"] else rel
		archive = category + "/" + relative
		var label: String = _slots.get(rel,"")
		if not label.is_empty():
			archive = archive.get_base_dir().path_join(label + " - " + rel.get_file())
	if _archived.has(archive.to_lower()):
		# A converted file may share a name with a layout or imported model.
		archive = "Other/" + rel
	_archived[archive.to_lower()] = true
	files.append({"path":rel, "source":path, "entry":archive, "bytes":length,
		"modified":FileAccess.get_modified_time(path)})
	total += length
	_seen[rel.to_lower()] = true
	return true

func _tree(path: String, rel: String) -> bool:
	if _link(path) or not valid_component(rel.get_file()) or rel.count("/") >= MAX_DEPTH:
		return _fail("Unsupported or linked folder " + rel)
	var dir := DirAccess.open(path)
	if not dir:
		return _fail("Cannot read " + rel)
	dir.include_hidden = true
	for name in dir.get_files():
		if _cancel.is_valid() and _cancel.call():
			return _fail("Backup cancelled.")
		if name.begins_with(".") or group(name).is_empty():
			var ext := name.get_extension().to_lower()
			_skip("."+ext if not name.begins_with(".") and ext.length() <= 12 and ext.is_valid_ascii_identifier() and omissions.size() < 96 else "Hidden or unsupported files")
			continue
		if not _add(path.path_join(name), rel.path_join(name)):
			return false
	for name in dir.get_directories():
		if name.begins_with(".") or name.to_lower() in SKIP_DIRS:
			_skip("Hidden or excluded folders")
			continue
		if not _tree(path.path_join(name),rel.path_join(name)):
			return false
	return true

func collect(root: String, sources: PackedStringArray, cancel: Callable) -> bool:
	_cancel = cancel
	if FileAccess.file_exists(root.path_join(Maps.PENDING)):
		return _fail(Maps.FINISH)
	var dir := DirAccess.open(root)
	if not dir or dir.is_link("data") or not _add(root.path_join(Store.MANIFEST),Store.MANIFEST):
		return _fail("Cannot back up this project. Check its manifest and data folder.")
	var manifest: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(root.path_join(Store.MANIFEST)))
	var card: bool = manifest.get("target") == Card.TARGET
	if FileAccess.file_exists(root.path_join(Store.Audio.FILE)) and not _add(root.path_join(Store.Audio.FILE),Store.Audio.FILE):
		return false
	if card:
		if not _add(root.path_join(Card.TABLE),Card.TABLE):
			return false
		if FileAccess.file_exists(root.path_join(Maps.DELTA)) and not _add(root.path_join(Maps.DELTA),Maps.DELTA):
			return false
	else:
		for name in Store.TABLES:
			var table := "data/%s.json" % name
			if not _add(root.path_join(table),table):
				return false
		var cfg: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(root.path_join("data/adventure.json")))
		if manifest.get("target") == Game.TARGET:
			for slot in cfg.standalone.assets:
				var key: String = cfg.standalone.assets[slot].file
				if not _slots.has(key):
					var label: String = slot.replace(":","-").validate_filename().left(42)
					_slots[key] = "Brush library" if key.ends_with(".mtetiles") else label
		elif cfg.has("opening"):
			for key in Sequence.assets(cfg.opening):
				_slots[key] = "Opening"
	for folder in MEDIA_DIRS:
		if dir.dir_exists(folder) and not _tree(root.path_join(folder),folder):
			return false
	for key in _slots:
		if not _seen.has(key.to_lower()):
			return _fail("Missing assigned artwork " + key)
	for raw in sources:
		var path := ProjectSettings.globalize_path(raw).simplify_path().trim_suffix("/")
		var dest := SOURCE_DIR.path_join(path.get_file())
		if not _valid_source(path) or not path.is_absolute_path() or not valid_component(path.get_file()):
			return _fail("Select a custom asset file or folder outside the game and build folders.")
		if DirAccess.dir_exists_absolute(path):
			if (root.to_lower()+"/").begins_with(path.to_lower()+"/") or FileAccess.file_exists(path.path_join(Store.MANIFEST)):
				return _fail("Choose the specific art folder instead of a project or its parent.")
			var before := files.size()
			if not _tree(path,dest):
				return false
			if before == files.size():
				return _fail("No supported source files in " + path.get_file())
		elif not _add(path,dest):
			return false
	return true
