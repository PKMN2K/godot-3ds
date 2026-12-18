extends RefCounted
## Asset sets use independent, size-limited ZIPs. The project and game image
## are read-only. Only publish the new folder after every part verifies.
const Store = preload("project_store.gd")
const Maps = preload("map_tools.gd")
const Catalog = preload("asset_catalog.gd")
const Part = preload("asset_zip.gd")
const Context = preload("context.gd")
const IO_BLOCK := 2 * 1024 * 1024
const GUIDE := """MTE-OR   /   Asset backup
Keep all numbered ZIP files together, with the original filenames.
To add missing files to a project, use Open project > Add backup ZIPs.
For a new copy, choose Asset backups > Restore from ZIP. Select any part,
then choose a new folder name. The editor checks and rejoins the files.
Project contains the editable data. Sources contains additional originals.
You can browse whole files in any standard ZIP reader. Use Studio to
restore full project paths, assignments and large files split across ZIPs.
Keep your original .3ds separately for cartridge projects. No ROM, engine,
build, emulator save or unsaved editor changes are included.
Keep these files private and restore backups you trust.
"""
var error := ""
var parts := 0
var files := 0
var skipped := 0
var total := 0
var packed_bytes := 0
var _omissions := ""
var _report: Callable
var _last := -1
var _mutex := Mutex.new()
var _cancelled := false
var _store := Store.new()
var _stage := ""
var _dest := ""

func cancel() -> void:
	_mutex.lock()
	_cancelled = true
	_mutex.unlock()

func _stop() -> bool:
	_mutex.lock()
	var value := _cancelled
	_mutex.unlock()
	if value:
		error = "Cancelled. No backup or project was replaced."
	return value

func _progress(value: int, message: String) -> void:
	if _report.is_valid() and value != _last:
		_last = value
		_report.call(value,message)

func _fail(message: String) -> bool:
	error = message
	return false

func _begin(dest: String, callback: Callable) -> bool:
	_report = callback
	_dest = ProjectSettings.globalize_path(dest).simplify_path().trim_suffix("/")
	if not _dest.is_absolute_path() or not Catalog.valid_component(_dest.get_file()):
		return _fail("Choose a new folder name in an existing location.")
	if DirAccess.dir_exists_absolute(_dest) or FileAccess.file_exists(_dest):
		return _fail("Choose a new name. The destination already exists.")
	_stage = _store._stage(_dest)
	if _stage.is_empty():
		return _fail(_store.error)
	return true

func _discard() -> bool:
	if not _stage.is_empty() and DirAccess.dir_exists_absolute(_stage):
		_store._clean(_stage)
	_stage = ""
	return false

func _plan(catalog: RefCounted, mb: int) -> Array:
	# Budget for DEFLATE expansion, directory entries, UTF-8 names, the JSON
	# index and end records. A final measured check also enforces the disk cap.
	var budget := mb * 990000 - 65536
	var result := []
	var batch := []
	var used := 0
	var dir_count := 0
	var index_bytes := 0
	for file in catalog.files:
		var length := int(file.bytes)
		var name_len: int = file.entry.to_utf8_buffer().size()
		var depth: int = file.entry.count("/")
		var row_bytes: int = 512 + 2 * (name_len + file.path.to_utf8_buffer().size())
		var overhead := row_bytes + (depth+1) * (192 + 2*name_len)
		var unit := budget - overhead
		# Only split files that cannot fit on their own. Start such a file
		# in this part's remaining space, then fill fresh parts.
		var first_size := mini(unit,length)
		if length > unit and unit-used >= 65536 and dir_count+depth+3 < Part.MAX_ENTRIES-4 and index_bytes+row_bytes <= Part.MAX_INDEX-4096:
			first_size = unit-used
		var count := 1 + ceili(float(length-first_size)/unit)
		if count > Part.MAX_PARTS:
			_fail("Source file is too large for this part size.")
			return []
		for n in count:
			var offset := 0 if n == 0 else first_size + (n-1)*unit
			var size := first_size if n == 0 else mini(unit,length-offset)
			var entry: String = file.entry
			if count > 1:
				entry = "Segments/%s/%04d-of-%04d.chunk" % [file.entry,n+1,count]
			if not Part.safe_entry(entry):
				_fail("Shorten this source name or path before exporting " + file.path)
				return []
			if used+overhead+size > budget or dir_count+depth+3 >= Part.MAX_ENTRIES-4 or index_bytes+row_bytes > Part.MAX_INDEX-4096:
				result.append(batch)
				batch = []
				used = 0
				dir_count = 0
				index_bytes = 0
			batch.append({"file":file, "item":{"path":file.path,"entry":entry,
				"bytes":length,"offset":offset,"size":size}})
			used += overhead + size
			index_bytes += row_bytes
			dir_count += depth + 3
	result.append(batch)
	if result.size() > Part.MAX_PARTS:
		_fail("Too many ZIPs. Choose a larger size or fewer files.")
		return []
	return result

func _same(file: Dictionary) -> bool:
	var f := FileAccess.open(file.source,FileAccess.READ)
	if not f or f.get_length() != file.bytes or FileAccess.get_modified_time(file.source) != file.modified:
		return _fail("Source missing or changed during backup. Save and retry " + file.path)
	return true

func _put(zip: ZIPPacker, name: String, data: PackedByteArray) -> bool:
	return zip.start_file(name) == OK and zip.write_file(data) == OK and zip.close_file() == OK

func _write_record(zip: ZIPPacker, row: Dictionary, done: int, title: String) -> bool:
	var entry: Dictionary = row.item
	if not _same(row.file):
		return false
	var f := FileAccess.open(row.file.source,FileAccess.READ)
	if not f or zip.start_file(entry.entry) != OK:
		return _fail("Cannot open " + entry.path)
	f.seek(entry.offset)
	var hash := HashingContext.new()
	hash.start(HashingContext.HASH_SHA256)
	var remaining: int = entry.size
	while remaining:
		if _stop():
			zip.close_file()
			return false
		var n := mini(IO_BLOCK,remaining)
		var block := f.get_buffer(n)
		if block.size() != n or hash.update(block) != OK or zip.write_file(block) != OK:
			zip.close_file()
			return _fail("Read or write failed for " + entry.path)
		remaining -= n
		done += n
		_progress(2 + int(70.0 * done / total),title)
	entry.sha256 = hash.finish().hex_encode()
	if zip.close_file() != OK:
		return _fail("Could not finish " + entry.path)
	return true

func _write_set(plan: Array, info: Dictionary) -> bool:
	var done := 0
	for index in plan.size():
		var meta := info.duplicate()
		meta.part = index+1
		meta.entries = []
		var leaf := Part.part_name(meta,index+1)
		var path := _stage.path_join(leaf)
		var title := "Writing ZIP %d of %d" % [index+1,parts]
		var zip := ZIPPacker.new()
		if zip.open(path) != OK:
			return _fail("Cannot write " + leaf)
		var ok := true
		for row in plan[index]:
			if _stop() or not _write_record(zip,row,done,title):
				ok = false
				break
			meta.entries.append(row.item)
			done += int(row.item.size)
		if ok:
			var data := (JSON.stringify(meta,"",false,true)+"\n").to_utf8_buffer()
			ok = data.size() <= Part.MAX_INDEX and _put(zip,Part.INDEX,data) and _put(zip,Part.GUIDE,(GUIDE+_omissions).to_utf8_buffer())
		var closed := zip.close()
		if not ok or closed != OK:
			return _fail(error if not error.is_empty() else "Unable to write " + leaf + ". Check free disk space.")
	return true

func export_set(dest: String, mb := 200, sources := PackedStringArray(), callback := Callable()) -> bool:
	if Context.root.is_empty() or not _store.validate_active():
		return _fail(_store.error if not _store.error.is_empty() else "Open a saved project first.")
	if mb < Part.MIN_MB or mb > Part.MAX_MB:
		return _fail("Choose a ZIP limit from 10 through 200 MB.")
	var root := Context.root
	var output := ProjectSettings.globalize_path(dest).simplify_path().trim_suffix("/")
	if (output.to_lower()+"/").begins_with(root.to_lower()+"/"):
		return _fail("Save the backup outside the working project.")
	_report = callback
	_progress(0,"Checking saved project files and sources…")
	var catalog := Catalog.new()
	if not catalog.collect(root,sources,_stop):
		return _fail(catalog.error)
	var plan := _plan(catalog,mb)
	if plan.is_empty() or _stop():
		return false
	parts = plan.size()
	total = catalog.total
	files = catalog.files.size()
	skipped = catalog.skipped
	_omissions = catalog.omission_report()
	var stem := root.get_file().validate_filename().left(40).strip_edges() + "-Assets"
	if not Catalog.valid_component(stem):
		stem = "MTE-Assets"
	var info := {"format":Part.FORMAT,"version":1,"stem":stem,
		"set_id":Crypto.new().generate_random_bytes(16).hex_encode(),"parts":parts,
		"limit_mb":mb,"files":files,"bytes":total}
	if not _begin(dest,callback):
		return false
	if not _write_set(plan,info) or not _check_set(_stage.path_join(Part.part_name(info,1)),false):
		return _discard()
	for file in catalog.files:
		if _stop() or not _same(file):
			return _discard()
	if FileAccess.file_exists(root.path_join(Maps.PENDING)):
		_fail(Maps.FINISH)
		return _discard()
	if DirAccess.dir_exists_absolute(_dest) or FileAccess.file_exists(_dest) or DirAccess.rename_absolute(_stage,_dest) != OK:
		_fail("Could not publish the backup. Choose an unused folder.")
		return _discard()
	_stage = ""
	_progress(100,"Backup verified.")
	return true

func _append_piece(entry: Dictionary, data: PackedByteArray) -> bool:
	# All names were checked independently of the ZIP's own entry names.
	# The target is a new staging tree, never a restored executable or link.
	var path := _stage.path_join(entry.path)
	if DirAccess.make_dir_recursive_absolute(path.get_base_dir()) != OK:
		return _fail("Cannot create a folder for " + entry.path)
	var offset := int(entry.offset)
	if (offset == 0) == FileAccess.file_exists(path):
		return _fail("Duplicate file or missing segment in " + entry.path)
	var stream := FileAccess.open(path,FileAccess.WRITE if offset == 0 else FileAccess.READ_WRITE)
	if not stream or stream.get_length() != offset:
		return _fail("Cannot write " + entry.path)
	stream.seek(offset)
	stream.store_buffer(data)
	stream.flush()
	if stream.get_error() != OK or stream.get_length() != offset + data.size():
		return _fail("Check available space for " + entry.path)
	stream.close()
	return true

func _consume(part: RefCounted, write: bool, state: Dictionary) -> bool:
	var info: Dictionary = part.meta
	for entry in info.entries:
		if _stop():
			return false
		var key: String = entry.path.to_lower()
		if int(entry.offset) == 0:
			if state.seen.has(key) or not state.path.is_empty() or state.seen.size() >= files:
				return _fail("Duplicate file or interrupted sequence at " + entry.path)
			state.seen[key] = true
			state.path = entry.path
			state.offset = 0
			state.length = int(entry.bytes)
		if state.path != entry.path or state.offset != int(entry.offset) or state.length != int(entry.bytes):
			return _fail("Missing or misplaced segment of " + entry.path)
		var data: PackedByteArray = part.read_checked(entry)
		if not part.error.is_empty():
			return _fail(part.error)
		if write and not _append_piece(entry,data):
			return false
		state.offset += data.size()
		state.done += data.size()
		if state.offset == state.length:
			state.path = ""
		if state.done > total:
			return _fail("This set exceeds its recorded size.")
		var pct := float(state.done) / total
		_progress(int(1+96*pct) if write else int(72+26*pct),
			"%s ZIP %d of %d" % ["Restoring" if write else "Verifying",int(info.part),parts])
	return true

func _check_set(selected: String, write: bool) -> bool:
	var first := Part.new()
	if not first.open(selected):
		return _fail(first.error + "  " + selected.get_file())
	var info := first.meta
	first.close()
	files = int(info.files)
	parts = int(info.parts)
	total = int(info.bytes)
	var state := {"seen":{}, "path":"", "length":0,"offset":0,"done":0}
	# Check the entire list before extracting. A renamed single ZIP also works.
	var paths := PackedStringArray()
	for index in range(1,parts+1):
		var name := Part.part_name(info,index)
		var path := selected if index == int(info.part) else selected.get_base_dir().path_join(name)
		if not FileAccess.file_exists(path) or Catalog._link(path):
			return _fail("Missing or linked ZIP. Put all parts together and retry. Needed " + name)
		paths.append(path)
	for i in paths.size():
		if _stop():
			return false
		var piece := Part.new()
		if not piece.open(paths[i]):
			return _fail(piece.error + "  " + paths[i].get_file())
		for key in ["set_id","stem","parts","limit_mb","files","bytes"]:
			if piece.meta[key] != info[key] or int(piece.meta.part) != i+1:
				piece.close()
				return _fail("ZIPs are from different backups or out of order. Check " + paths[i].get_file())
		packed_bytes += piece.disk_size
		var ok := _consume(piece,write,state)
		piece.close()
		if not ok:
			return false
	if state.done != total or not state.path.is_empty() or state.seen.size() != files or not state.seen.has(Store.MANIFEST):
		return _fail("Incomplete project in this backup.")
	return true

func unpack(selected: String, dest: String, callback := Callable()) -> bool:
	# The worker extracts only. Complete activation on the Studio main thread.
	if not _begin(dest,callback):
		return false
	_progress(0,"Checking the ZIP set…")
	if not _check_set(ProjectSettings.globalize_path(selected),true) or _stop():
		return _discard()
	if not FileAccess.file_exists(_stage.path_join("data/cartridge.json")):
		if DirAccess.make_dir_recursive_absolute(_stage.path_join("models")) != OK:
			_fail("Cannot create the models folder.")
			return _discard()
	return true

func finish_restore() -> bool:
	if _stage.is_empty():
		return _fail("There is no verified project to open.")
	if _stop():
		return _discard()
	if not _store._finish(_stage,_dest):
		_stage = ""
		return _fail(_store.error)
	_stage = ""
	_progress(100,"Project restored.")
	return true

func summary() -> String:
	var text := "%d files  •  %d ZIP%s  •  %.2f MB" % [files,parts,"" if parts == 1 else "s",packed_bytes/1000000.0]
	if skipped:
		text += "  •  %d skipped (see RESTORE.txt)" % skipped
	return text
