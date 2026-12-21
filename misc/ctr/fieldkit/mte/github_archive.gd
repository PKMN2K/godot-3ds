extends RefCounted
## Read one selected data file. No archive paths are ever written to disk.
## WinZip AES-256 AE-1/AE-2 (https://www.winzip.com/en/support/aes-encryption/).
const MAX_ARCHIVE := 100 * 1024 * 1024
const MAX_MEMBER := 64 * 1024 * 1024
const MAX_ENTRIES := 2048
const Catalog = preload("asset_catalog.gd")
var error := ""
var members := {}
var raw := PackedByteArray()
var file := ""

func _fail(reason: String) -> bool:
	error = reason
	return false

static func safe_path(path: String) -> bool:
	if path.is_empty() or path.is_absolute_path() or path.to_utf8_buffer().size()>700: return false
	var parts := path.split("/")
	if parts.size()>24: return false
	for part in parts:
		if not Catalog.valid_component(part): return false
	return true

func _method(extra: PackedByteArray) -> int:
	var at := 0
	while at+4<=extra.size():
		var n := extra.decode_u16(at+2)
		if at+4+n>extra.size(): return -1
		if extra.decode_u16(at)==0x9901:
			if n!=7 or extra.decode_u16(at+4) not in [1,2] or extra.decode_u16(at+6)!=0x4541 or extra[at+8]!=3:
				return -1
			return extra.decode_u16(at+9)
		at+=4+n
	return -1

func open(path: String) -> bool:
	members.clear()
	error = ""
	file = path
	var f := FileAccess.open(path,FileAccess.READ)
	if not f or f.get_length()<22 or f.get_length()>MAX_ARCHIVE:
		return _fail("Select a readable ZIP up to 100 MiB.")
	raw = f.get_buffer(f.get_length())
	var end := raw.size()-22
	while end>=maxi(0,raw.size()-65557):
		if raw.decode_u32(end)==0x06054b50 and end+22+raw.decode_u16(end+20)==raw.size(): break
		end-=1
	if end<maxi(0,raw.size()-65557) or raw.decode_u32(end+4)!=0:
		return _fail("Expected a complete, single-volume ZIP.")
	var count := raw.decode_u16(end+10)
	var start := raw.decode_u32(end+16)
	if count<1 or count>MAX_ENTRIES or count!=raw.decode_u16(end+8) or start+raw.decode_u32(end+12)!=end:
		return _fail("Invalid or oversized ZIP directory.")
	var seen := {}
	var at := start
	for index in count:
		if at+46>end or raw.decode_u32(at)!=0x02014b50: return _fail("Invalid ZIP directory entry.")
		var flags := raw.decode_u16(at+8)
		var method := raw.decode_u16(at+10)
		var packed := raw.decode_u32(at+20)
		var size := raw.decode_u32(at+24)
		var n := raw.decode_u16(at+28)
		var extra := raw.decode_u16(at+30)
		var next := at+46+n+extra+raw.decode_u16(at+32)
		var h := raw.decode_u32(at+42)
		if next>end or n<1 or n>700 or h+30>start or raw.decode_u32(h)!=0x04034b50 or raw.decode_u16(at+34)!=0:
			return _fail("Damaged ZIP record.")
		var name_bytes := raw.slice(at+46,at+46+n)
		var key := name_bytes.get_string_from_utf8()
		if key.to_utf8_buffer()!=name_bytes or not safe_path(key.trim_suffix("/")) or seen.has(key.to_lower()) or (raw.decode_u16(at+40)&0xf000)==0xa000:
			return _fail("Unsafe or duplicate ZIP member.")
		seen[key.to_lower()] = true
		var offset := h+30+n+raw.decode_u16(h+28)
		if raw.decode_u16(h+26)!=n or offset+packed>start or raw.slice(h+30,h+30+n)!=name_bytes or raw.decode_u16(h+6)!=flags or raw.decode_u16(h+8)!=method:
			return _fail("Inconsistent ZIP headers.")
		var encrypted := bool(flags&1)
		if encrypted:
			var compression := _method(raw.slice(at+46+n,at+46+n+extra))
			if method!=99 or packed<28 or compression not in [0,8] or compression!=_method(raw.slice(h+30+n,offset)):
				return _fail("Use a WinZip AES-256 ZIP with stored or deflated data.")
			method = compression
		elif method not in [0,8]:
			return _fail("Unsupported ZIP compression.")
		if method==0 and packed!=size+(28 if encrypted else 0):
			return _fail("Inconsistent stored file size.")
		if (flags&8)==0 and (raw.decode_u32(h+18)!=packed or raw.decode_u32(h+22)!=size):
			return _fail("Inconsistent ZIP file size.")
		if not key.ends_with("/") and size>0 and size<=MAX_MEMBER:
			members[key] = {"offset":offset,"packed":packed,"size":size,"method":method,"encrypted":encrypted}
		at = next
	if at!=end or members.is_empty(): return _fail("No usable file in the ZIP.")
	return true

# Standard WinZip PBKDF2-HMAC-SHA1, 1000 rounds, 32 + 32 + 2 bytes.
static func _keys(crypto: Crypto, password: PackedByteArray, salt: PackedByteArray) -> PackedByteArray:
	var out := PackedByteArray()
	for block in range(1,5):
		var u := crypto.hmac_digest(HashingContext.HASH_SHA1,password,salt+PackedByteArray([0,0,0,block]))
		var acc := u.duplicate()
		for round_index in range(1,1000):
			u = crypto.hmac_digest(HashingContext.HASH_SHA1,password,u)
			for k in 20: acc[k] = acc[k]^u[k]
		out.append_array(acc)
	return out

static func _decrypt(data: PackedByteArray, password: PackedByteArray) -> PackedByteArray:
	var crypto := Crypto.new()
	var keys := _keys(crypto,password,data.slice(0,16))
	var body := data.slice(18,-10)
	var mac := crypto.hmac_digest(HashingContext.HASH_SHA1,keys.slice(32,64),body)
	if not crypto.constant_time_compare(mac.slice(0,10),data.slice(-10)) or not crypto.constant_time_compare(keys.slice(64,66),data.slice(16,18)):
		keys.fill(0)
		return PackedByteArray()
	# WinZip CTR starts at one, little endian. Encrypt the counter blocks in batches.
	var aes := AESContext.new()
	if aes.start(AESContext.MODE_ECB_ENCRYPT,keys.slice(0,32))!=OK: return PackedByteArray()
	keys.fill(0)
	for first in range(0,body.size(),65536):
		var length := mini(body.size()-first,65536)
		var counter := PackedByteArray()
		counter.resize(((length+15)>>4)<<4)
		for k in range(0,length,16): counter.encode_u32(k,1+((first+k)>>4))
		var mask := aes.update(counter)
		if mask.size()!=counter.size(): return PackedByteArray()
		for k in length: body[first+k] = body[first+k]^mask[k]
	aes.finish()
	return body

func read(key: String, password: String) -> PackedByteArray:
	error = ""
	var empty := PackedByteArray()
	if not members.has(key):
		error = "Select a file in the archive."
		return empty
	var info: Dictionary = members[key]
	var result := PackedByteArray()
	if not info.encrypted:
		var reader := ZIPReader.new()
		if reader.open(file)==OK:
			result = reader.read_file(key,true)
			reader.close()
	else:
		if password.is_empty():
			error = "Enter the archive password to unlock this asset."
			return empty
		var secret := password.to_utf8_buffer()
		var data := _decrypt(raw.slice(info.offset,info.offset+info.packed),secret)
		secret.fill(0)
		if data.is_empty():
			error = "Wrong password or damaged archive. The project has not changed."
			return empty
		if info.method==0:
			result = data
		else:
			# ZIP carries raw DEFLATE. Feed the authenticated stream with zlib framing.
			# ZIP supplies the exact output size. Bound the ring buffer and reject excess.
			var stream := StreamPeerGZIP.new()
			if stream.start_decompression(true,info.size+2048)==OK:
				var sent := stream.put_partial_data(PackedByteArray([0x78,0x9c])+data)
				if sent[0]==OK and sent[1]==data.size()+2 and stream.get_available_bytes()==info.size:
					result = stream.get_data(info.size)[1]
			stream.clear()
	if result.size()!=info.size:
		error = "Incomplete ZIP member."
		return empty
	return result
