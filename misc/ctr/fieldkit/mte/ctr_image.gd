extends RefCounted
## Source-backed game card target. No key handling or signing.
const Sun = preload("ultra_sun.gd")
const Pokemon = preload("pokemon_card.gd")
const Rules = preload("pokemon_rules.gd")
const Motion = preload("motion_data.gd")
const Maps = preload("map_tools.gd")
## All offsets are derived again from the local source, never from a project.
const TARGET := "ctr-source"
const TABLE := "data/cartridge.json"
const PRODUCT := "CTR-P-ECRA"
const SIZE := 2147483648
const BLOCK := 4096
const CHUNK := 4194304
const HALFTABLE := 826 * 80
const FIELDS := [0, 1, 2, 3, 4, 5, 8]
const PERSONAL := "a/1/9/5"
const LABEL_OFFSET := 8 + 512 # English short title inside SMDH
var product := PRODUCT
var card_size := SIZE
var max_species := 721
var stride := 80
var root_size := 1024
var sun: Sun
var error := ""
var files := {}
var english_name := ""
var code_hash := ""
var digest := ""
var _app := 0
var _exe := 0
var _icon := 0
var _icon_index := 0
var _rom := 0
var _data := 0
var _length := 0
var _person := 0
var _records := PackedByteArray()
var _prefix := PackedByteArray()

static func validate(plan: Dictionary) -> String:
	if plan.get("version") != 1 or plan.get("product") not in [PRODUCT, Sun.PRODUCT]:
		return "Expected an Omega Ruby or Ultra Sun version 1 build plan."
	var ultra: bool = plan.product == Sun.PRODUCT
	var optional := int(plan.has("ultra")) + int(plan.has("tables")) if ultra else int(plan.has("pokemon")) + int(plan.has("pokedex")) + int(plan.has("battle"))
	if plan.size() != 5 + optional:
		return "Unexpected fields in the cartridge plan."
	var sha = plan.get("source_sha256")
	if not sha is String or sha.length() != 64 or not sha.is_valid_hex_number(false) or sha.begins_with("-") or sha.begins_with("+") or sha != sha.to_lower():
		return "Missing or invalid source fingerprint."
	var title = plan.get("english_title")
	if not title is String or title.strip_edges() != title or title.to_utf16_buffer().size() > 126:
		return "Use up to 63 UTF-16 units for the English title, or leave it blank."
	for ch in title:
		if ch.unicode_at(0) < 32:
			return "Use a single line of text for the English title."
	var changes = plan.get("species")
	if not changes is Dictionary or changes.size() > 721:
		return "Expected species overrides keyed by national number."
	if ultra:
		return Sun.validate(plan)
	for key in changes:
		var values = changes[key]
		if not key is String or not key.is_valid_int() or key != str(int(key)) or int(key) < 1 or int(key) > 721:
			return "Invalid species number."
		if not values is Array or values.size() != FIELDS.size():
			return "Each species needs six base stats and a catch rate."
		for value in values:
			if not (value is int or value is float) or value < 1 or value > 255 or int(value) != value:
				return "Each stat and catch rate must be a whole number from 1 to 255."
	var issue := preload("battle_data.gd").check_card(plan.get("battle",{}))
	return issue if issue else Rules.check_plan(plan)

func _fail(message: String) -> bool:
	error = message
	return false

static func _sha(bytes: PackedByteArray) -> PackedByteArray:
	var ctx := HashingContext.new()
	ctx.start(HashingContext.HASH_SHA256)
	ctx.update(bytes)
	return ctx.finish()

static func _align(size: int) -> int:
	return (size + BLOCK - 1) & ~(BLOCK - 1)

static func _put(buffer: PackedByteArray, offset: int, value: PackedByteArray) -> void:
	for i in value.size():
		buffer[offset + i] = value[i]

static func _progress(callback: Callable, percent: int, message: String) -> void:
	if callback.is_valid():
		callback.call(percent, message)

func stats(number: int) -> Array:
	var row := []
	if number >= 1 and number <= max_species and _records.size() == (Sun.ROWS * stride if sun else 2 * HALFTABLE):
		for field in FIELDS:
			row.append(_records[number * stride + field])
	return row

func inspect(path: String, callback := Callable()) -> Dictionary:
	error = ""
	digest = ""
	var source := FileAccess.open(path, FileAccess.READ)
	if not source or not _scan(source):
		if not source:
			error = "Select an accessible, uncompressed .3ds image."
		return {}
	var hasher := HashingContext.new()
	hasher.start(HashingContext.HASH_SHA256)
	source.seek(0)
	while source.get_position() < card_size:
		var bytes := source.get_buffer(CHUNK)
		if bytes.size() != CHUNK:
			error = "Short read while fingerprinting the source."
			return {}
		hasher.update(bytes)
		_progress(callback, int(source.get_position() * 100.0 / card_size), "Checking the source image")
	digest = hasher.finish().hex_encode()
	return {"version": 1, "product": product, "source_sha256": digest, "english_title": "", "species": {}}

func _scan(src: FileAccess) -> bool:
	files.clear()
	_records.clear()
	_person = 0
	sun = null
	error = ""
	english_name = ""
	code_hash = ""
	_prefix.clear()
	card_size = src.get_length()
	if card_size not in [SIZE, Sun.SIZE]:
		return _fail("Select a complete uncompressed Omega Ruby Rev 2 (2 GiB) or Ultra Sun (4 GiB) .3ds or .cci file.")
	src.seek(0)
	var head := src.get_buffer(0x4000)
	if head.size() != 0x4000 or head.slice(256, 260) != "NCSD".to_ascii_buffer() or head.decode_u32(260) * 512 != card_size:
		return _fail("Invalid or incomplete NCSD card.")
	_app = head.decode_u32(0x120) * 512
	var app_size := head.decode_u32(0x124) * 512
	if _app != 0x4000 or app_size < 0x4000 or app_size + _app > card_size:
		return _fail("Invalid application partition.")
	var end := _app + app_size
	for i in range(1, 8):
		var start := head.decode_u32(0x120 + i * 8) * 512
		var size := head.decode_u32(0x124 + i * 8) * 512
		if size > 0:
			if start < end or start + size > card_size:
				return _fail("Overlapping or truncated secondary partition.")
			end = start + size
	var h := src.get_buffer(512)
	if h.size() != 512 or h.slice(256, 260) != "NCCH".to_ascii_buffer() or h.decode_u32(260) * 512 != app_size:
		return _fail("Invalid application header.")
	product = h.slice(0x150, 0x160).get_string_from_ascii()
	if h.decode_u16(0x112) != 2:
		return _fail("Unsupported NCCH format version.")
	if product == Sun.PRODUCT and card_size == Sun.SIZE:
		if h.decode_u64(0x118) != Sun.TITLE_ID or head.decode_u64(0x108) != Sun.TITLE_ID:
			return _fail("Ultra Sun application and game card IDs must match.")
		sun = Sun.new()
		stride = Sun.STRIDE
		max_species = Sun.SPECIES
		root_size = 2048
	elif product == PRODUCT and card_size == SIZE:
		stride = 80
		max_species = 721
		root_size = 1024
	else:
		return _fail("Expected Omega Ruby CTR-P-ECRA (2 GiB) or Ultra Sun CTR-P-A2AA (4 GiB).")
	if not (h[0x18f] & 4):
		return _fail("This profile reads only unencrypted game data.")
	_exe = _app + h.decode_u32(0x1a0) * 512
	_rom = _app + h.decode_u32(0x1b0) * 512
	if h.decode_u32(0x180) != 1024 or _exe < _app + 0x600 or _rom > 16777216 or _rom + h.decode_u32(0x1b4) * 512 != _app + app_size or _rom < _exe + 512 or _exe + h.decode_u32(0x1a4) * 512 > _rom:
		return _fail("Invalid ExeFS or RomFS boundaries.")
	_data = _rom + BLOCK
	src.seek(0)
	_prefix = src.get_buffer(_data)
	if _prefix.size() != _data or h.decode_u32(0x1a8) != 1 or h.decode_u32(0x1b8) * 512 != root_size:
		return _fail("Unsupported filesystem layout.")
	if _sha(_prefix.slice(_app + 512, _app + 1536)) != h.slice(0x160, 0x180) or _sha(_prefix.slice(_exe, _exe + 512)) != h.slice(0x1c0, 0x1e0) or _sha(_prefix.slice(_rom, _rom + root_size)) != h.slice(0x1e0):
		return _fail("Application or filesystem header checksum failed.")
	if _prefix.slice(0x11c0, 0x1200) != h.slice(0x1c0, 0x200):
		return _fail("Card and application filesystem hashes disagree.")
	if not _read_exe():
		return false
	var iv := _prefix.slice(_rom, _data)
	if iv.slice(0, 4) != "IVFC".to_ascii_buffer() or iv.decode_u32(4) != 0x10000:
		return _fail("Invalid RomFS integrity descriptor.")
	_length = iv.decode_u64(68)
	if _length < BLOCK or _length > app_size:
		return _fail("Invalid RomFS length.")
	var current := _length
	for i in [2, 1, 0]:
		if iv.decode_u64(20 + i * 24) != current or iv.decode_u32(28 + i * 24) != 12:
			return _fail("Invalid RomFS hash level.")
		current = _align(current) >> 7
	if current != iv.decode_u32(8) or current + 96 > root_size or _data + _align(_length) + _align(iv.decode_u64(20)) + _align(iv.decode_u64(44)) != _app + app_size:
		return _fail("RomFS integrity levels do not fit the application.")
	return _index(src)

func _read_exe() -> bool:
	_icon = 0
	code_hash = ""
	var end := _exe + 512
	for i in 10:
		var pos := _exe + i * 16
		var name := _prefix.slice(pos, pos + 8).get_string_from_ascii()
		var start := _exe + 512 + _prefix.decode_u32(pos + 8)
		var size := _prefix.decode_u32(pos + 12)
		if size == 0:
			continue
		if start < end or start + size > _rom:
			return _fail("Invalid file boundaries in ExeFS.")
		end = start + size
		var hash_pos := _exe + 480 - i * 32
		var sha := _sha(_prefix.slice(start, end))
		if sha != _prefix.slice(hash_pos, hash_pos + 32):
			return _fail("ExeFS integrity check failed.")
		if name == ".code":
			code_hash = sha.hex_encode()
		if name == "icon" and size == 0x36c0 and _prefix.slice(start, start + 4) == "SMDH".to_ascii_buffer():
			_icon = start
			_icon_index = i
	if _icon == 0 or code_hash.is_empty() or end > _exe + _prefix.decode_u32(_app + 0x1a4) * 512:
		return _fail("Missing application icon or executable.")
	english_name = _prefix.slice(_icon + LABEL_OFFSET, _icon + LABEL_OFFSET + 128).get_string_from_utf16()
	return true

func _index(src: FileAccess) -> bool:
	src.seek(_data)
	var head := src.get_buffer(40)
	if head.size() != 40 or head.decode_u32(0) != 40:
		return _fail("Invalid RomFS header.")
	var first := head.decode_u32(36)
	var dirs := head.decode_u32(12)
	var entries := head.decode_u32(28)
	if first < 40 or first > mini(1048576, _length) or dirs < 40 or dirs + head.decode_u32(16) > entries or entries + head.decode_u32(32) > first:
		return _fail("Invalid RomFS metadata boundaries.")
	src.seek(_data)
	var meta := src.get_buffer(first)
	if meta.size() != first:
		return _fail("Incomplete RomFS metadata.")
	var pending := [[0, ""]]
	var seen := {}
	var ranges := []
	while pending.size() > 0:
		var pair: Array = pending.pop_back()
		var d: int = dirs + pair[0]
		if d + 24 > dirs + head.decode_u32(16) or seen.has(d):
			return _fail("Invalid or cyclic RomFS directory.")
		seen[d] = true
		var count := meta.decode_u32(d + 20)
		if count % 2 or count > 510 or d + 24 + count > dirs + head.decode_u32(16):
			return _fail("Invalid directory name.")
		var name := meta.slice(d + 24, d + 24 + count).get_string_from_utf16()
		var path: String = pair[1] + (name + "/" if count else "")
		if path.length() > 1024:
			return _fail("Directory path too long.")
		if meta.decode_u32(d + 4) != 0xffffffff:
			pending.append([meta.decode_u32(d + 4), pair[1]])
		if meta.decode_u32(d + 8) != 0xffffffff:
			pending.append([meta.decode_u32(d + 8), path])
		var next := meta.decode_u32(d + 12)
		while next != 0xffffffff:
			var p := entries + next
			if p + 32 > entries + head.decode_u32(32) or seen.has(p):
				return _fail("Invalid or cyclic RomFS file list.")
			seen[p] = true
			var length := meta.decode_u32(p + 28)
			var offset := meta.decode_u64(p + 8)
			var size := meta.decode_u64(p + 16)
			if not length or length % 2 or length > 510 or p + 32 + length > entries + head.decode_u32(32) or offset < 0 or size < 0 or size > _length or offset > _length - first - size:
				return _fail("Invalid RomFS file bounds.")
			var key := path + meta.slice(p + 32, p + 32 + length).get_string_from_utf16()
			if files.has(key):
				return _fail("Duplicate RomFS path.")
			files[key] = [first + offset, size]
			ranges.append([first + offset, size])
			next = meta.decode_u32(p + 4)
	ranges.sort_custom(func(a, b): return a[0] < b[0])
	var last := first
	for extent in ranges:
		if extent[0] < last and extent[1] > 0:
			return _fail("Overlapping RomFS files.")
		last = maxi(last, extent[0] + extent[1])
	if sun:
		var issue := sun.read(src, files, _data)
		if not issue.is_empty():
			return _fail(issue)
		_records = sun.records
		return true
	if not files.has(PERSONAL) or files[PERSONAL][1] != 148764:
		return _fail("Missing the expected personal data archive.")
	src.seek(_data + files[PERSONAL][0])
	var garc := src.get_buffer(files[PERSONAL][1])
	if garc.size() != 148764 or garc.slice(0, 4) != "CRAG".to_ascii_buffer() or garc.decode_u32(16) + 2 * HALFTABLE != garc.size() or garc.decode_u32(20) != garc.size() or garc.decode_u16(36) != 827:
		return _fail("Unsupported personal archive layout.")
	_person = files[PERSONAL][0] + garc.decode_u32(16)
	_records = garc.slice(garc.decode_u32(16))
	if _records.slice(0, HALFTABLE) != _records.slice(HALFTABLE):
		return _fail("The two species tables disagree. Supply the unmodified base.")
	return true

static func _hash_blocks(buffer: PackedByteArray) -> PackedByteArray:
	var result := PackedByteArray()
	for offset in range(0, buffer.size(), BLOCK):
		result.append_array(_sha(buffer.slice(offset, offset + BLOCK)))
	return result

static func _pad(bytes: PackedByteArray) -> void:
	bytes.resize(_align(bytes.size()))

func _title(value: String) -> void:
	if value.is_empty() or value == english_name:
		return
	var bytes := value.to_utf16_buffer()
	bytes.resize(128)
	_put(_prefix, _icon + LABEL_OFFSET, bytes)
	_put(_prefix, _exe + 480 - 32 * _icon_index, _sha(_prefix.slice(_icon, _icon + 0x36c0)))
	var exe_hash := _sha(_prefix.slice(_exe, _exe + 512))
	_put(_prefix, _app + 0x1c0, exe_hash)
	_put(_prefix, 0x11c0, exe_hash) # Secondary card information header

func _patches(changes: Dictionary) -> Dictionary:
	# Offsets are relative to the RomFS data area. Both members of the
	# personal archive must be updated, including edits crossing a chunk.
	var result := {}
	for key in changes:
		var row: Array = changes[key]
		for base in [_person, _person + HALFTABLE]:
			for index in FIELDS.size():
				var offset: int = base + 80 * int(key) + FIELDS[index]
				var chunk := offset - offset % CHUNK
				if not result.has(chunk):
					result[chunk] = []
				result[chunk].append([offset % CHUNK, int(row[index])])
	return result

func _assemble(source: FileAccess, output: FileAccess, plan: Dictionary, callback: Callable) -> bool:
	var original := HashingContext.new()
	original.start(HashingContext.HASH_SHA256)
	original.update(_prefix)
	_title(plan.english_title)
	output.store_buffer(_prefix)
	var patches := {}
	if sun:
		var issue := sun.patches(plan.get("ultra",{}),CHUNK,patches)
		if not issue:
			issue = sun.tables.patches(sun,plan.get("tables",{}),CHUNK,patches)
		if issue:
			return _fail(issue)
	else:
		patches = _patches(plan.species)
		Pokemon.patch_personal(plan,_records,_person,CHUNK,patches)
	var leaves := PackedByteArray()
	var base_leaves := PackedByteArray()
	source.seek(_data)
	var total := _align(_length)
	for offset in range(0, total, CHUNK):
		var size := mini(CHUNK, total - offset)
		var bytes := source.get_buffer(size)
		if bytes.size() != size:
			return _fail("The source was truncated during the build.")
		original.update(bytes)
		var hashes := _hash_blocks(bytes)
		base_leaves.append_array(hashes)
		if patches.has(offset):
			for patch in patches[offset]:
				bytes[patch[0]] = patch[1]
			hashes = _hash_blocks(bytes)
		leaves.append_array(hashes)
		output.store_buffer(bytes)
		if output.get_error() != OK:
			return _fail("Could not write the game data. Check free space.")
		_progress(callback, int(85.0 * output.get_position() / card_size), "Building RomFS and checking blocks")
	_pad(leaves)
	_pad(base_leaves)
	var parents := _hash_blocks(leaves)
	var base_parents := _hash_blocks(base_leaves)
	_pad(parents)
	_pad(base_parents)
	var master := _hash_blocks(parents)
	var base_master := _hash_blocks(base_parents)
	var stored_parents := source.get_buffer(base_parents.size())
	var stored_leaves := source.get_buffer(base_leaves.size())
	if base_master != _prefix.slice(_rom + 96, _rom + 96 + base_master.size()) or stored_parents != base_parents or stored_leaves != base_leaves:
		return _fail("RomFS block verification failed. No build was kept.")
	original.update(stored_parents)
	original.update(stored_leaves)
	output.store_buffer(parents)
	output.store_buffer(leaves)
	_put(_prefix, _rom + 96, master)
	var root := _sha(_prefix.slice(_rom, _rom + root_size))
	_put(_prefix, _app + 0x1e0, root)
	_put(_prefix, 0x11e0, root)
	while source.get_position() < card_size:
		var length := mini(CHUNK, card_size - source.get_position())
		var bytes := source.get_buffer(length)
		if bytes.size() != length:
			return _fail("A secondary partition or card padding is incomplete.")
		original.update(bytes)
		output.store_buffer(bytes)
		if output.get_error() != OK:
			return _fail("Could not finish writing the card image.")
		_progress(callback, int(85.0 * output.get_position() / card_size), "Preserving secondary partitions")
	if original.finish().hex_encode() != plan.source_sha256:
		return _fail("Source fingerprint mismatch. Select the exact image used to start this project.")
	if output.get_position() != card_size:
		return _fail("Unexpected final card length.")
	output.seek(0)
	output.store_buffer(_prefix)
	output.flush()
	if output.get_error() != OK or output.get_length() != card_size:
		return _fail("Could not finalize the output header.")
	return true

static func check_extras(plan: Dictionary, project_root: String) -> String:
	if plan.get("product") != Sun.PRODUCT or project_root.is_empty():
		return ""
	for path in [Maps.WORLD, Maps.DELTA, Maps.PENDING, preload("audio_bank.gd").FILE, preload("ui_art.gd").FILE]:
		if FileAccess.file_exists(project_root.path_join(path)):
			return "Incompatible Omega Ruby project data at " + path
	if not Motion.files(project_root).is_empty():
		return "Omega Ruby trainer animations cannot be applied to Ultra Sun."
	return ""

func build(path: String, destination: String, plan: Dictionary, callback := Callable(), project_root := "") -> bool:
	error = validate(plan)
	digest = ""
	if not error.is_empty():
		return false
	error = check_extras(plan,project_root)
	if error: return false
	error = Motion.validate(project_root,true)
	if not error.is_empty(): return false
	var ui := preload("ui_art.gd").new()
	if not ui.open_project(project_root,true): return _fail(ui.error)
	var has_ui := not ui.edits.is_empty()
	var has_project_edits := not project_root.is_empty() and (FileAccess.file_exists(project_root.path_join(Maps.DELTA)) or not Motion.files(project_root).is_empty())
	if not project_root.is_empty() and FileAccess.file_exists(project_root.path_join(Maps.PENDING)):
		return _fail(Maps.FINISH)
	if has_project_edits:
		error = Maps.validate(project_root, plan.source_sha256)
		if not error.is_empty():
			return false
	if destination.get_extension().to_lower() != "3ds" or FileAccess.file_exists(destination) or DirAccess.dir_exists_absolute(destination):
		return _fail("Choose a new .3ds file. Existing files are never replaced.")
	var source := FileAccess.open(path, FileAccess.READ)
	if not source:
		return _fail("Cannot open the source image.")
	if not _scan(source):
		return false
	if product != plan.product:
		return _fail("The selected game does not match this project's cartridge profile.")
	var tmp := destination + ".partial-" + Crypto.new().generate_random_bytes(12).hex_encode()
	var output := FileAccess.open(tmp, FileAccess.WRITE_READ)
	if not output:
		return _fail("Cannot create the output file.")
	var ok := _assemble(source, output, plan, callback)
	output.close()
	source.close()
	var edits := "" if sun else Pokemon.build_rows(plan)
	var audio := preload("audio_card.gd").new()
	if ok and not sun and not audio.prepare(project_root):
		ok = _fail(audio.error)
	var has_audio := not audio.stage.is_empty()
	if ok and (has_project_edits or not edits.is_empty() or has_audio):
		_progress(callback, 86, "Repacking Pokémon, maps, events, animations and audio")
		var report := Pokemon.repack(ProjectSettings.globalize_path(tmp),plan,project_root,has_project_edits,edits,audio.stage)
		if not report.ok:
			ok = _fail(report.message)
		else:
			var rebuilt := FileAccess.open(tmp, FileAccess.READ)
			if not rebuilt:
				ok = _fail("Cannot verify the rebuilt card.")
			else:
				ok = _scan(rebuilt)
				rebuilt.close()
	audio.clear()
	if ok and has_ui:
		_progress(callback, 87, "Applying UI artwork and verifying layout archives")
		var updates := Maps.run("ui-build",[ProjectSettings.globalize_path(tmp),project_root.path_join(ui.FILE)])
		if not updates.ok:
			ok = _fail(updates.message)
		else:
			var checked := FileAccess.open(tmp,FileAccess.READ)
			if not checked: ok = _fail("Cannot verify UI output.")
			else:
				ok = _scan(checked)
				checked.close()
	if ok and sun:
		_progress(callback, 88, "Verifying Ultra Sun records")
		var checked := FileAccess.open(tmp,FileAccess.READ)
		var verify = get_script().new()
		if not checked or not verify._scan(checked):
			ok = _fail("Could not reopen the built Ultra Sun image. " + str(verify.error))
		elif verify.product != product or verify.code_hash != code_hash or verify.files != files or verify.english_name != (english_name if plan.english_title.is_empty() else plan.english_title):
			ok = _fail("The built Ultra Sun title, files or executable did not match.")
		elif not sun.tables.verify(verify.sun.tables,plan.get("tables",{})):
			ok = _fail("Could not verify the Ultra Sun database edits.")
		else:
			for key in plan.get("ultra",{}):
				var expected := sun.original(int(key))
				expected.merge(plan.ultra[key],true)
				if verify.sun.original(int(key)) != expected:
					ok = _fail("Could not verify Ultra Sun record " + key)
					break
		if checked: checked.close()
	if ok:
		_progress(callback, 90, "Checking the finished image")
		digest = FileAccess.get_sha256(tmp)
		if digest.is_empty() or (not has_ui and not has_audio and not has_project_edits and edits.is_empty() and plan.species.is_empty() and plan.get("ultra",{}).is_empty() and plan.get("tables",{}).is_empty() and plan.get("pokemon",{}).is_empty() and plan.get("pokedex",{}).is_empty() and plan.english_title.is_empty() and digest != plan.source_sha256):
			ok = _fail("Output checksum failed. No build was kept.")
	if ok and (FileAccess.file_exists(destination) or DirAccess.rename_absolute(tmp, destination) != OK):
		ok = _fail("The destination already exists or could not be finalized.")
	if not ok:
		DirAccess.remove_absolute(tmp)
		return false
	_progress(callback, 100, "Build complete")
	return true
