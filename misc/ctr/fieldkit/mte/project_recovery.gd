extends "asset_backup.gd"
## Recover missing files for an existing project. Never install over a file.
## Read the whole ZIP set into a private staging area before touching the project.
const Card = preload("ctr_image.gd")
var added := 0
var kept := 0
var sets := 0
var project := ""
var manifest_only := false
var _root := ""
var _meta := {}
var _scratch := ""
var _payload := PackedStringArray()
var _pending := {}
var _installed := PackedStringArray()
var _made := PackedStringArray()
var _verified := false
var _callback: Callable
var _ordinal := 0
var _count := 0

static func no_data(folder: String) -> bool:
	var data := folder.path_join("data")
	if not DirAccess.dir_exists_absolute(data):
		return not FileAccess.file_exists(data)
	var handle := DirAccess.open(data)
	if not handle:
		return false
	handle.include_hidden = true
	return handle.get_files().is_empty() and handle.get_directories().is_empty()

func _append_piece(entry: Dictionary, data: PackedByteArray) -> bool:
	if int(entry.offset) == 0:
		_payload.append(entry.path)
	return super._append_piece(entry,data)

func _matches() -> bool:
	var saved := _store._manifest(_stage)
	if saved.is_empty() or saved.id != _meta.id or saved.get("target","fieldkit") != _meta.get("target","fieldkit"):
		return _fail("This backup belongs to a different project. Choose a ZIP from the selected project.")
	if _meta.get("target") == Card.TARGET:
		var plan = JSON.parse_string(FileAccess.get_file_as_string(_stage.path_join(Card.TABLE)))
		if not plan is Dictionary or not Card.validate(plan).is_empty():
			return _fail("This backup has no valid cartridge settings.")
		if not manifest_only:
			var current = JSON.parse_string(FileAccess.get_file_as_string(_root.path_join(Card.TABLE)))
			if not current is Dictionary or current.get("source_sha256") != plan.source_sha256:
				return _fail("The backup uses a different original cartridge.")
	elif _payload.has(Card.TABLE) or _payload.has(Maps.DELTA):
		return _fail("Unexpected cartridge data in this backup.")
	return true

func _set_progress(value: int, message: String) -> void:
	if _callback.is_valid():
		_callback.call(int(90.0 * (_ordinal + value / 100.0) / _count),
			"Backup %d of %d   •   %s" % [_ordinal+1,_count,message])

func _prepare_sets(paths: PackedStringArray) -> bool:
	var seen := {}
	var unique := PackedStringArray()
	for path in paths:
		var part := Part.new()
		if not part.open(path):
			return _fail(part.error + "  " + path.get_file())
		var id: String = part.meta.set_id
		part.close()
		if not seen.has(id):
			unique.append(path)
			seen[id] = true
	if unique.is_empty():
		return _fail("Choose a backup ZIP first.")
	if manifest_only and unique.size() != 1:
		return _fail("Choose one backup to recover the project data. You can add more assets on the next open.")
	_count = unique.size()
	for i in _count:
		if _stop():
			return false
		_ordinal = i
		_last = -1
		_stage = _scratch.path_join(str(i))
		_payload.clear()
		if not _check_set(unique[i],true) or not _matches():
			error = unique[i].get_file() + "  •  " + error
			return false
		for rel in _payload:
			if rel == Store.MANIFEST or (rel.begins_with("data/") and not manifest_only):
				continue
			var key := rel.to_lower()
			# First selected set has priority among backups. Local files always win.
			if not _pending.has(key):
				_pending[key] = {"path":rel,"source":_stage.path_join(rel)}
		sets += 1
	return true

func _unchanged() -> bool:
	if _store._manifest(_root) != _meta or FileAccess.file_exists(_root.path_join(Maps.PENDING)):
		return _fail("The project changed or has unsynced maps. Close the map window, sync changes and try again.")
	var dir := DirAccess.open(_root)
	if not dir or dir.is_link(Store.MANIFEST) or dir.is_link("data") or dir.is_link(Card.TABLE):
		return _fail("Choose a regular project folder without linked settings.")
	return true

func prepare(path: String, paths: PackedStringArray, allow_data: bool, callback := Callable()) -> bool:
	project = ProjectSettings.globalize_path(path).simplify_path()
	_root = project.get_base_dir()
	_meta = _store._manifest(_root)
	if project.get_file() != Store.MANIFEST or _meta.is_empty() or Catalog._link(_root):
		return _fail("Select project.mteproj inside the original project folder.")
	if not _unchanged():
		return false
	manifest_only = no_data(_root)
	if allow_data != manifest_only:
		return _fail("Project data changed. Select the project again.")
	if not manifest_only:
		var tables := [Card.TABLE] if _meta.get("target") == Card.TARGET else Store.TABLES.map(func(n): return "data/%s.json" % n)
		for rel in tables:
			if not FileAccess.file_exists(_root.path_join(rel)):
				return _fail("Project data is incomplete. Use Asset backups → Restore from ZIP to recover a separate copy.")
	_callback = callback
	_report = _set_progress
	_scratch = _store._stage(_root.path_join("recovery-" + Crypto.new().generate_random_bytes(6).hex_encode()))
	if _scratch.is_empty():
		return _fail(_store.error)
	if not _prepare_sets(paths) or _stop():
		return _clear_stage(false)
	_verified = true
	return true

func _ensure_folder(relative: String) -> bool:
	var parent := _root
	for name in relative.split("/"):
		var current := DirAccess.open(parent)
		if not current or current.is_link(name):
			return _fail("Cannot restore through a linked or inaccessible folder. Check " + relative)
		parent = parent.path_join(name)
		if not DirAccess.dir_exists_absolute(parent):
			if DirAccess.make_dir_absolute(parent) != OK:
				return _fail("Cannot create folder " + relative)
			_made.append(parent)
	return true

func _install() -> bool:
	if not _unchanged() or no_data(_root) != manifest_only:
		return _fail("The project changed during recovery. Choose the project again.")
	for record in _pending.values():
		var rel: String = record.path
		if not _ensure_folder(rel.get_base_dir()):
			return false
		var dest := _root.path_join(rel)
		if Catalog._link(dest) or DirAccess.dir_exists_absolute(dest):
			return _fail("A link or directory is blocking " + rel)
		if FileAccess.file_exists(dest):
			kept += 1
			continue
		if DirAccess.rename_absolute(record.source,dest) != OK:
			return _fail("Could not recover " + rel)
		_installed.append(dest)
		added += 1
	if _meta.get("target") != Card.TARGET and not _ensure_folder("models"):
		return false
	if not _store.activate(project):
		return _fail(_store.error)
	return true

func _clear_stage(success: bool) -> bool:
	if not success:
		# Only reverse files this operation just introduced. Existing files were skipped.
		for path in _installed:
			if DirAccess.remove_absolute(path) != OK:
				error += "  Could not remove " + path
		_made.reverse()
		for folder in _made:
			DirAccess.remove_absolute(folder)
		added = 0
	_installed.clear()
	_made.clear()
	_verified = false
	_stage = _scratch
	_discard()
	_scratch = ""
	return success

func finish_open() -> bool:
	# Context and editor state change only on the main thread, after verification.
	if not _verified:
		return false
	return _clear_stage(not _stop() and _install())
