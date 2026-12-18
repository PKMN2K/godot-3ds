extends RefCounted
## One installable CIA, many small NCCH archives. Each archive holds a slice
## of a logical byte stream. Never ask makerom to buffer the whole game.
const BANK := 128 * 1024 * 1024
const MAX_BANKS := 128
const LIMIT := BANK * MAX_BANKS
const MAGIC := 0x5a45544d # MTEZ
const INLINE_LIMIT := 1536 * 1024 * 1024
var inline_data := false
var counting := false
const PART := 0x5045544d # MTEP
const BLOCK := 4 * 1024 * 1024
const INFO := 0x204
const CHUNKS := 0xb04
const RECORD := 48
const FULL := "Could not write the large CIA. Check free space and use a drive such as NTFS or exFAT for files over 4 GiB."
var error := ""
var folder: String
var maker: String
var report: Callable
var token := Crypto.new().generate_random_bytes(8)
var size := 0
var parts := PackedStringArray()
var file: FileAccess
var root: String
var fat := false

func _fail(reason: String) -> bool:
	error = reason
	return false

func _update(message: String) -> void:
	if report.is_valid():
		report.call(message)

func begin(dir: String, tool: String, progress: Callable) -> bool:
	folder = dir
	maker = tool
	report = progress
	var drive := DirAccess.open(folder)
	if not drive: return _fail("Cannot open the build folder.")
	# The Windows editor uses Godot 4.4, which lacks this query.
	# On those builds the checked writes below still catch volume limits.
	fat = drive.has_method("get_filesystem_type") and str(drive.call("get_filesystem_type")).to_upper() in ["FAT","FAT32","VFAT","MSDOS"]
	root = folder.path_join("stream")
	return DirAccess.make_dir_absolute(root)==OK or _fail("Cannot stage streaming data.")

func _archive(target: String) -> bool:
	var log := []
	var rc := OS.execute(maker,["-f","ncch","-target","t","-rsf",folder.path_join("title.rsf"),"-DASSETS="+root,"-o",target],log,true)
	if rc!=0 or not FileAccess.file_exists(target):
		return _fail("Could not create a data archive (%d). %s" % [rc,"\n".join(log).right(480)])
	return true

func _seal() -> bool:
	if not file: return true
	var used := size-parts.size()*BANK
	file.seek(16)
	if not file.store_32(used): return _fail(FULL)
	file.flush()
	if file.get_error()!=OK or file.get_length()!=20+used: return _fail(FULL)
	file.close()
	file = null
	var path := folder.path_join("part-%03d.cfa" % (parts.size()+1))
	_update("Packaging archive %d  •  %.1f MiB of game data" % [parts.size()+1,size/1048576.0])
	if not _archive(path): return false
	parts.append(path)
	return true

func check_size(bytes: int) -> bool:
	if counting: return true
	if inline_data and bytes>INLINE_LIMIT: return _fail("Use Build large .cia for more than 1.5 GiB of streamed data.")
	if bytes>LIMIT: return _fail("The large build supports up to 16 GiB of streamed assets.")
	if fat and bytes>=(1<<32): return _fail("A file this large exceeds the FAT32 limit. Choose NTFS or exFAT.")
	return true

func append(data: PackedByteArray) -> bool:
	if not check_size(size+data.size()): return false
	if counting:
		size += data.size()
		return true
	if inline_data:
		if not file: file = FileAccess.open(root.path_join("stream.bin"),FileAccess.WRITE)
		if not file or not file.store_buffer(data): return _fail(FULL)
		size += data.size()
		return true
	var pos := 0
	while pos<data.size():
		if not file:
			file = FileAccess.open(root.path_join("stream.bin"),FileAccess.WRITE)
			if not file or not file.store_32(PART) or not file.store_buffer(token) or not file.store_32(parts.size()+1) or not file.store_32(0):
				return _fail(FULL)
		var n := mini(data.size()-pos,BANK-size%BANK)
		if not file.store_buffer(data if n==data.size() else data.slice(pos,pos+n)):
			return _fail(FULL)
		size += n
		pos += n
		if size%BANK==0 and not _seal(): return false
	return true

# A standard CIA keeps its single RomFS. Only the prefix is read at boot.
func attach(path: String) -> bool:
	if not file: return _fail("Missing world data.")
	file.flush()
	if file.get_error()!=OK or file.get_length()!=size: return _fail(FULL)
	file.close()
	file = null
	var src := FileAccess.open(root.path_join("stream.bin"),FileAccess.READ)
	var dst := FileAccess.open(path,FileAccess.READ_WRITE)
	if not src or not dst: return _fail(FULL)
	dst.seek_end()
	var expected := dst.get_position()+size
	if _copy(src,dst,size).size()!=32: return _fail(FULL)
	dst.flush()
	if dst.get_error()!=OK or dst.get_length()!=expected: return _fail(FULL)
	dst.close()
	src.close()
	return true

func finish(args: Array) -> bool:
	if not _seal(): return false
	if parts.is_empty(): return true
	# Let makerom create the ticket, enabled indices, TMD and application
	# using a tiny placeholder per secondary content. Replace each entire
	# placeholder below, retaining the application and optional icon metadata.
	var stub := folder.path_join("entry.cfa")
	var f := FileAccess.open(root.path_join("stream.bin"),FileAccess.WRITE)
	if not f or not f.store_32(PART): return _fail(FULL)
	f.close()
	if not _archive(stub): return false
	for i in range(1,parts.size()+1):
		args.append_array(["-content",stub+":"+str(i)+":"+str(i)])
	return true

static func _aligned(n: int) -> int:
	return (n+63)&~63

static func _hash(data: PackedByteArray) -> PackedByteArray:
	var h := HashingContext.new()
	h.start(HashingContext.HASH_SHA256)
	h.update(data)
	return h.finish()

static func _put(dst: PackedByteArray, at: int, data: PackedByteArray) -> void:
	for i in data.size():
		dst[at+i] = data[i]

static func _be16(data: PackedByteArray, at: int) -> int:
	return data[at]*256+data[at+1]

static func _copy(source: FileAccess, out: FileAccess, n: int) -> PackedByteArray:
	var h := HashingContext.new()
	h.start(HashingContext.HASH_SHA256)
	while n>0:
		var count := mini(n,BLOCK)
		var bytes := source.get_buffer(count)
		if bytes.size()!=count or not out.store_buffer(bytes) or h.update(bytes)!=OK:
			return PackedByteArray()
		n -= count
	return h.finish()

func _copy_part(out: FileAccess, prefix: PackedByteArray, at: int, index: int, tid: int) -> bool:
	var path := parts[index-1]
	var f := FileAccess.open(path,FileAccess.READ)
	var length := f.get_length() if f else 0
	var expected := mini(BANK,size-(index-1)*BANK)
	if length<expected+0x2000 or length>BANK+4*1024*1024:
		return _fail("Incomplete archive %d." % index)
	f.seek(0x100)
	if f.get_32()!=0x4843434e or f.get_32()*512!=length or f.get_64()!=tid:
		return _fail("Invalid archive identity or size for content %d." % index)
	f.seek(0x1b0)
	var rom := f.get_32()*512
	if rom<512 or rom+f.get_32()*512!=length: return _fail("Invalid RomFS boundaries.")
	var level := rom+4096
	f.seek(level+28)
	var record := f.get_32()
	f.get_32()
	var data := f.get_32()
	if record<40 or record+32>data or data>=4096 or level+data+20+expected>length:
		return _fail("Invalid stream record.")
	f.seek(level+record+8)
	if f.get_64()!=0 or f.get_64()!=20+expected: return _fail("Incomplete stream record.")
	f.seek(level+data)
	if f.get_32()!=PART or f.get_buffer(8)!=token or f.get_32()!=index or f.get_32()!=expected:
		return _fail("Data archive %d does not match this build." % index)
	f.seek(0)
	var digest := _copy(f,out,length)
	f.close()
	if digest.size()!=32: return _fail(FULL)
	# TMD fields are big endian. CIA header and NCCH fields are little endian.
	for j in 8:
		prefix[at+8+j] = (length >> (56-8*j))&255
	_put(prefix,at+16,digest)
	if DirAccess.remove_absolute(path)!=OK: return _fail("Could not release temporary data.")
	return true

func assemble(template: String, output: String, tid: int) -> bool:
	var src := FileAccess.open(template,FileAccess.READ)
	if not src or src.get_length()<0x4000 or src.get_32()!=0x2020:
		return _fail("Invalid CIA template.")
	src.seek(8)
	var tmd := 0x2040+_aligned(src.get_32())+_aligned(src.get_32())
	var tmd_size := src.get_32()
	var meta := src.get_32()
	var old_size := src.get_64()
	var offset := tmd+_aligned(tmd_size)
	var count := parts.size()+1
	if tmd_size!=CHUNKS+count*RECORD or offset>1048576 or offset+_aligned(old_size)+meta!=src.get_length():
		return _fail("Unexpected CIA layout. Use the bundled makerom.")
	src.seek(0)
	var prefix := src.get_buffer(offset)
	var first := tmd+CHUNKS
	if prefix.size()!=offset or _be16(prefix,tmd+0x1de)!=count or _be16(prefix,tmd+INFO)!=0 or _be16(prefix,tmd+INFO+2)!=count:
		return _fail("Unsupported title metadata.")
	for i in count:
		if _be16(prefix,first+i*RECORD+4)!=i or _be16(prefix,first+i*RECORD+6)!=0 or (prefix[32+i/8]&(128>>(i%8)))==0:
			return _fail("Unexpected content index in the CIA template.")
	var app_size := 0
	for j in 8:
		app_size = (app_size<<8)|prefix[first+8+j]
	if app_size<0x200 or app_size>old_size or app_size%512:
		return _fail("Invalid native application length.")
	if fat:
		var total := offset+app_size+meta
		for path in parts:
			var part := FileAccess.open(path,FileAccess.READ)
			if not part: return _fail("Missing an archive while measuring the CIA.")
			total += part.get_length()
			part.close()
		if not check_size(total): return false
	var out := FileAccess.open(output,FileAccess.WRITE_READ)
	if not out or not out.store_buffer(prefix): return _fail(FULL)
	if _copy(src,out,app_size)!=prefix.slice(first+16,first+48):
		return _fail("Could not verify the native application.")
	for i in range(1,count):
		_update("Joining data archive %d of %d" % [i,count-1])
		if not _copy_part(out,prefix,first+i*RECORD,i,tid): return false
	var content_size := out.get_position()-offset
	src.seek(offset+_aligned(old_size))
	if meta and _copy(src,out,meta).size()!=32: return _fail(FULL)
	src.close()
	prefix.encode_u64(24,content_size)
	_put(prefix,tmd+INFO+4,_hash(prefix.slice(first,first+count*RECORD)))
	_put(prefix,tmd+0x1e4,_hash(prefix.slice(tmd+INFO,first)))
	# The test-key TMD signature described the placeholder hashes. This is
	# an unsigned homebrew build. Do not preserve a stale signature.
	for j in range(tmd+4,tmd+0x104): prefix[j] = 0
	out.seek(0)
	if not out.store_buffer(prefix): return _fail(FULL)
	out.flush()
	if out.get_error()!=OK or out.get_length()!=offset+content_size+meta: return _fail(FULL)
	out.close()
	_update("Verifying the completed CIA")
	return true
