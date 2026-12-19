extends RefCounted
## Compare the entire executable with the two loadable segments of our
## linked ARM11 ELF. The project supplies data and cannot replace ExeFS.
const MAX_CODE := 16*1024*1024

static func image(elf: PackedByteArray) -> PackedByteArray:
	var empty := PackedByteArray()
	if elf.size()<52 or elf.slice(0,6)!=PackedByteArray([127,69,76,70,1,1]) or elf.decode_u16(18)!=40: return empty
	var table := elf.decode_u32(28)
	var count := elf.decode_u16(44)
	if elf.decode_u16(42)!=32 or count==0 or table+count*32>elf.size(): return empty
	var result := PackedByteArray()
	var executable := false
	for i in count:
		var at := table+i*32
		if elf.decode_u32(at)!=1: continue
		var offset := elf.decode_u32(at+4)
		var size := elf.decode_u32(at+16)
		var address := elf.decode_u32(at+8)
		if address!=0x100000+result.size() or size>MAX_CODE-result.size() or offset+size>elf.size(): return empty
		if elf.decode_u32(at+24)&1:
			if executable or address!=0x100000: return empty
			executable = true
		result.append_array(elf.slice(offset,offset+size))
		var length := (result.size()+4095)&~4095
		# Explicit padding matters on platforms with uninitialized allocations.
		while result.size()<length: result.append(0)
	return result if executable else empty

# Backwards LZ used by makerom for the compressed .code entry.
static func expand(bytes: PackedByteArray, size: int) -> PackedByteArray:
	var empty := PackedByteArray()
	var end := bytes.size()
	if end<8 or size>MAX_CODE or size!=end+bytes.decode_u32(end-4): return empty
	var footer := bytes.decode_u32(end-8)
	var source := end-(footer>>24)
	var start := end-(footer&0xffffff)
	if source>end-8 or start<0 or start>=source: return empty
	bytes.resize(size)
	var dest := size
	while source>start and dest>start:
		source -= 1
		var flags := bytes[source]
		for bit in range(7,-1,-1):
			if source<=start or dest<=start: break
			if flags&(1<<bit):
				source -= 2
				if source<start: return empty
				var token := bytes.decode_u16(source)
				var distance := (token&4095)+3
				var count := (token>>12)+3
				if dest+distance>size or dest-count<start: return empty
				for j in count:
					dest -= 1
					bytes[dest] = bytes[dest+distance]
			else:
				source -= 1
				dest -= 1
				bytes[dest] = bytes[source]
	return bytes if dest==start and source==start else empty

static func verify(file: FileAccess, content: int, path: String) -> bool:
	var expected := image(FileAccess.get_file_as_bytes(path))
	if expected.is_empty(): return false
	file.seek(content+0x20d)
	var compressed := (file.get_8()&1)!=0
	file.seek(content+0x1a0)
	var base := content+file.get_32()*512
	var length := file.get_32()*512
	if length<512 or base+length>file.get_length(): return false
	var names := {}
	for i in 10:
		file.seek(base+16*i)
		var name := file.get_buffer(8).get_string_from_ascii()
		var offset := 512+file.get_32()
		var size := file.get_32()
		if name.is_empty() and size==0: continue
		if name not in [".code","icon","banner"] or names.has(name) or size==0 or offset+size>length: return false
		names[name] = true
		if name==".code":
			if size>expected.size(): return false
			file.seek(base+offset)
			var program := file.get_buffer(size)
			if compressed: program = expand(program,expected.size())
			if program!=expected: return false
	return names.size()==3
