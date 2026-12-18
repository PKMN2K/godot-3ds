extends RefCounted
## Check ZIP structure and sizes before calling ZIPReader.read_file.
## Only the ordinary, single-volume ZIP dialect emitted by ZIPPacker is accepted.
const INDEX := "mte-assets.json"
const GUIDE := "RESTORE.txt"
const MAX_INDEX := 4 * 1024 * 1024
const MAX_MB := 200
const MIN_MB := 10
const MAX_PARTS := 9999
const MAX_ENTRIES := 24000
const FORMAT := "mte-asset-backup"
const Catalog = preload("asset_catalog.gd")

var reader := ZIPReader.new()
var sizes := {}
var meta := {}
var error := ""
var disk_size := 0

func _fail(message: String) -> bool:
	error = message
	return false

static func valid_int(n, low: int, high: int) -> bool:
	return (n is float or n is int) and n >= low and n <= high and floor(n) == n

static func part_name(info: Dictionary, part: int) -> String:
	return "%s-%03d-of-%03d.zip" % [info.stem,part,int(info.parts)]

static func safe_entry(entry: String) -> bool:
	if entry.to_utf8_buffer().size() > 950 or entry.is_absolute_path():
		return false
	for piece in entry.split("/"):
		if not Catalog.valid_component(piece):
			return false
	return true

func _directory(path: String) -> bool:
	var f := FileAccess.open(path,FileAccess.READ)
	if not f:
		return false
	disk_size = f.get_length()
	if disk_size < 22 or disk_size > MAX_MB * 1000000:
		return false
	var end := disk_size - 22
	f.seek(end)
	if f.get_32() != 0x06054b50 or f.get_16() != 0 or f.get_16() != 0:
		return false
	var count := f.get_16()
	if f.get_16() != count or count < 3 or count > MAX_ENTRIES:
		return false
	var length := f.get_32()
	var offset := f.get_32()
	if f.get_16() != 0 or offset + length != end:
		return false
	f.seek(offset)
	var unpacked := 0
	var seen := {}
	for i in count:
		var pos := f.get_position()
		if pos + 46 > end or f.get_32() != 0x02014b50:
			return false
		f.seek(pos + 8)
		if f.get_16() & 1 or f.get_16() not in [0,8]:
			return false
		f.seek(pos+20)
		var packed := f.get_32()
		var size := f.get_32()
		var name_len := f.get_16()
		var extra := f.get_16() + f.get_16()
		var after := pos + 46 + name_len + extra
		unpacked += size
		if after > end or name_len < 1 or name_len > 960 or unpacked > MAX_MB*1000000+MAX_INDEX+8192:
			return false
		f.seek(pos+42)
		var local := f.get_32()
		if local + 30 + name_len + packed > offset:
			return false
		var raw := f.get_buffer(name_len)
		var name := raw.get_string_from_utf8()
		var key := name.to_lower()
		if raw != name.to_utf8_buffer() or seen.has(key) or not safe_entry(name.trim_suffix("/")):
			return false
		seen[key] = true
		if name.ends_with("/"):
			if size != 0:
				return false
		else:
			sizes[name] = size
		f.seek(after)
	return f.get_position() == end and sizes.get(INDEX,MAX_INDEX+1) <= MAX_INDEX and sizes.get(GUIDE,8193) <= 8192

func open(path: String) -> bool:
	if not _directory(path) or reader.open(path) != OK:
		return _fail("Cannot read this ZIP or its directory.")
	var data := reader.read_file(INDEX,true)
	var value = JSON.parse_string(data.get_string_from_utf8())
	if not value is Dictionary or data.size() != sizes[INDEX] or value.get("format") != FORMAT or value.get("version") != 1:
		return _fail("Choose a ZIP made by Asset backups.")
	meta = value
	if not meta.get("set_id") is String or meta.set_id.length() != 32 or not meta.set_id.is_valid_hex_number(false):
		return _fail("Invalid backup identity.")
	if not meta.get("stem") is String or meta.stem.length() > 64 or not Catalog.valid_component(meta.stem):
		return _fail("Invalid backup name.")
	if not valid_int(meta.get("parts"),1,MAX_PARTS) or not valid_int(meta.get("part"),1,int(meta.parts)):
		return _fail("Invalid ZIP sequence.")
	if not valid_int(meta.get("limit_mb"),MIN_MB,MAX_MB) or disk_size > int(meta.limit_mb)*1000000:
		return _fail("Invalid ZIP size.")
	if not valid_int(meta.get("files"),1,Catalog.MAX_FILES) or not valid_int(meta.get("bytes"),1,MAX_PARTS*MAX_MB*1000000):
		return _fail("Invalid file totals.")
	if not meta.get("entries") is Array or meta.entries.is_empty() or meta.entries.size() != sizes.size()-2:
		return _fail("Incomplete asset list.")
	var used := {INDEX:true,GUIDE:true}
	var reported := 0
	for item in meta.entries:
		if not item is Dictionary or not item.get("path") is String or not Catalog.valid_path(item.path):
			return _fail("Unsafe project path.")
		if not item.get("entry") is String or used.has(item.entry) or not sizes.has(item.entry):
			return _fail("Missing or duplicate asset in ZIP.")
		used[item.entry] = true
		if not valid_int(item.get("bytes"),0,int(meta.bytes)) or not valid_int(item.get("offset"),0,int(item.bytes)):
			return _fail("Invalid asset size.")
		if not valid_int(item.get("size"),0,int(item.bytes)-int(item.offset)) or int(item.size) != sizes[item.entry] or (item.bytes > 0 and item.size == 0):
			return _fail("Incorrect length for " + item.path)
		if not item.get("sha256") is String or item.sha256.length() != 64 or not item.sha256.is_valid_hex_number(false):
			return _fail("Missing file checksum.")
		reported += int(item.size)
	return reported <= int(meta.limit_mb)*1000000 or _fail("Too much data in one part.")

func read_checked(entry: Dictionary) -> PackedByteArray:
	var bytes := reader.read_file(entry.entry,true)
	var hash := HashingContext.new()
	hash.start(HashingContext.HASH_SHA256)
	if not bytes.is_empty():
		hash.update(bytes)
	if bytes.size() != int(entry.size) or hash.finish().hex_encode() != entry.sha256:
		error = "Checksum failed for " + entry.path
		return PackedByteArray()
	return bytes

func close() -> void:
	reader.close()
