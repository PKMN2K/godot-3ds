extends RefCounted
## The optional adventure.opening block owns all startup content.
const Context = preload("res://mte/context.gd")
const Document = preload("res://addons/map_painter/document.gd")
const PHASES := ["welcome", "trainer", "partner"]
const LIMIT := 64 * 1024 * 1024
const IMAGES := ["png", "jpg", "jpeg", "webp"]
const MAX_ROWS := 64
const SLOTS := ["art", "logo", "portrait"]

static func clip() -> Dictionary:
	return {"art":"", "text":"", "seconds":3.0, "effect":"fade", "fit":"cover", "color":"123653"}

static func line() -> Dictionary:
	return {"speaker":"Professor Fern", "text":"Welcome to {title}!", "portrait":"", "creature":""}

static func defaults() -> Dictionary:
	return {
		"version":1, "clips":[], "skip":true,
		"title":{"enabled":false, "art":"", "logo":"", "text":"{title}", "prompt":"Press Start",
			"fit":"cover", "color":"123653", "ink":"ffffff", "zoom":1.0, "x":50.0, "y":50.0,
			"logo_width":65.0, "logo_y":40.0, "text_y":46.0},
		"professor":{"enabled":false, "welcome":[], "trainer":[], "partner":[], "field_note":true}
	}

static func valid_path(path: String, movie := false) -> bool:
	if path.get_base_dir() != "opening" or path != "opening/" + path.get_file():
		return false
	var key := path.get_file().get_basename()
	var ext := path.get_extension()
	return key.length() == 64 and key.is_valid_hex_number(false) and key == key.to_lower() and (ext in IMAGES or (movie and ext == "ogv"))

static func assets(data: Dictionary) -> Array[String]:
	var paths: Array[String] = []
	var rows: Array = data.clips.duplicate()
	rows.append(data.title)
	for phase in PHASES:
		rows.append_array(data.professor[phase])
	for row in rows:
		for slot in SLOTS:
			var path: String = row.get(slot, "")
			if path != "" and not paths.has(path):
				paths.append(path)
	return paths

static func image(path: String) -> Image:
	if not valid_path(path):
		return null
	var file := Context.root.path_join(path)
	if not FileAccess.file_exists(file):
		return null
	var img := Image.load_from_file(file)
	return img if img and not img.is_empty() else null

static func supports_video() -> bool:
	return ClassDB.can_instantiate("VideoStreamTheora")

static func _media_issue(path: String, ext: String) -> String:
	var file := FileAccess.open(path, FileAccess.READ)
	if not file or file.get_length() < 12 or file.get_length() > LIMIT:
		return "Missing, empty or oversized media (64 MiB limit)."
	if ext == "ogv":
		var header := file.get_buffer(mini(8192, file.get_length())).hex_encode()
		if not header.begins_with("4f676753") or not header.contains("807468656f7261"):
			return "Use an Ogg Theora video (.ogv)."
	else:
		var img := Image.load_from_file(path)
		if not img or img.is_empty() or maxi(img.get_width(), img.get_height()) > 4096:
			return "Choose a readable image up to 4096 pixels on each side."
	return ""

static func import_asset(path: String, movie: bool) -> Dictionary:
	var ext := path.get_extension().to_lower()
	if Context.root.is_empty() or not (ext in IMAGES or (movie and ext == "ogv")):
		return {"error":"Choose a supported file for this slot."}
	if ext == "ogv" and not supports_video():
		return {"error":"This build has no Theora decoder. Use still frames or a Godot build with Theora."}
	var issue := _media_issue(path, ext)
	if issue != "":
		return {"error":issue}
	var digest := FileAccess.get_sha256(path)
	var relative := "opening/" + digest + "." + ext
	var dest := Context.root.path_join(relative)
	var root := DirAccess.open(Context.root)
	if digest == "" or not root or root.is_link("opening") or DirAccess.make_dir_recursive_absolute(dest.get_base_dir()) != OK:
		return {"error":"Cannot create the project's opening folder."}
	if not FileAccess.file_exists(dest):
		if DirAccess.copy_absolute(ProjectSettings.globalize_path(path), dest) != OK:
			return {"error":"Cannot copy the selected file."}
	if FileAccess.get_sha256(dest) != digest:
		return {"error":"Could not verify the imported file."}
	return {"path":relative}

static func _text(v, maximum: int) -> bool:
	return v is String and v.length() <= maximum

static func _range(v, low: float, high: float) -> bool:
	return (v is int or v is float) and is_finite(v) and v >= low and v <= high

static func _color(v) -> bool:
	return v is String and v.length() == 6 and Color.html_is_valid(v)

static func _art(v, movie := false) -> bool:
	return v is String and (v == "" or valid_path(v, movie))

static func validate(data, species: Dictionary) -> String:
	if not data is Dictionary or data.get("version") != 1 or not data.get("skip") is bool:
		return "Invalid opening version or skip setting."
	if not data.get("clips") is Array or data.clips.size() > MAX_ROWS:
		return "Use up to 64 opening clips."
	for row in data.clips:
		if not row is Dictionary or not _art(row.get("art"), true) or not _text(row.get("text"), 100) or not _range(row.get("seconds"), 0.25, 120):
			return "Check opening artwork, caption and duration."
		if row.get("effect") not in ["cut", "fade", "zoom"] or row.get("fit") not in ["cover", "contain"] or not _color(row.get("color")):
			return "Invalid opening transition, framing or color."
	var t = data.get("title")
	if not t is Dictionary or not t.get("enabled") is bool or not _art(t.get("art")) or not _art(t.get("logo")):
		return "Check title artwork and logo."
	if not _text(t.get("text"), 64) or not _text(t.get("prompt"), 36) or t.prompt.strip_edges() == "" or t.get("fit") not in ["cover", "contain"] or not _color(t.get("color")) or not _color(t.get("ink")):
		return "Check the title, prompt and colors."
	if not _range(t.get("zoom"), 1, 3) or not _range(t.get("logo_width"), 10, 100):
		return "Check title image size."
	for key in ["x", "y", "logo_y", "text_y"]:
		if not _range(t.get(key), 0, 100):
			return "Invalid title position."
	var p = data.get("professor")
	if not p is Dictionary or not p.get("enabled") is bool or not p.get("field_note") is bool:
		return "Invalid professor settings."
	for phase in PHASES:
		if not p.get(phase) is Array or p[phase].size() > MAX_ROWS:
			return "Use up to 64 pages per professor section."
		for row in p[phase]:
			if not row is Dictionary or not _art(row.get("portrait")) or not _text(row.get("speaker"), 40) or not _text(row.get("text"), 160) or row.text.strip_edges() == "":
				return "Check the speaker, portrait and dialogue in " + phase + "."
			if row.get("creature") != "" and not species.has(row.get("creature")):
				return "Choose an existing creature for the professor's demonstration."
			var all_text: String = row.speaker + row.text
			if all_text.count("\n") > 3 or "\n" in row.speaker:
				return "Use a single-line speaker and up to four dialogue lines per page."
			if "{creature}" in all_text and row.creature == "":
				return "Select a demonstration creature for {creature}."
			if (phase == "welcome" and "{player}" in all_text) or (phase != "partner" and "{partner}" in all_text):
				return "Use player and partner placeholders only after their selection."
	for relative in assets(data):
		var file := Context.root.path_join(relative)
		var problem := _media_issue(file, relative.get_extension())
		if problem != "":
			return relative.get_file().left(8) + "… " + problem
		if FileAccess.get_sha256(file) != relative.get_file().get_basename():
			return "Opening media changed. Import the replacement again."
	return ""

static func save(data: Dictionary, source: String) -> String:
	var issue := validate(data, Context.read_table("species"))
	if issue != "":
		return issue
	var file := Context.table_path("adventure")
	if Context.root.is_empty() or source == "" or FileAccess.get_file_as_string(file) != source:
		return "Adventure settings changed on disk. Revert to reload before saving."
	var cfg = JSON.parse_string(source)
	if not cfg is Dictionary:
		return "Cannot read adventure settings."
	cfg.opening = data
	var next := JSON.stringify(cfg, "  ", false, true) + "\n"
	if not Document._replace("user://opening-" + Context.scope() + ".bak", source) or not Document._replace(file, next, source):
		return "Could not save opening settings. Check write permissions."
	return ""
