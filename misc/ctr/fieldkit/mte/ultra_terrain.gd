extends RefCounted
## Read only the three verified field members from the user's Ultra Sun image.
## Their archive-relative offsets come from the GARC index on this image.
const Context = preload("context.gd")
const Project = preload("independent.gd")
const FIELD := "a/0/8/2"
const OBJECTS := "a/0/8/6"
const AREA := "7fcfce9116c7901fbef4a3c649ce9b4a924a972d4191cc43ebea75a22b95e77b"
const TIMBER := "129e73096e8f50ac58432042cacdb14488d5318379765be06d7ed729c2fc4b1e"
const PALM := "71deedeaadfa003c9a75906ef4f9e3d134c968a59e403950da30e7637178ca71"
const ROLES := [1,2,4,2,5,6,0,0,0,0,0]
const DIGESTS := {
	"b": "196d920963679b830215f7d030163f37e371c6e6e427f2e887f2da55f0819210",
	"c": "bcd789ad6afa04d9f217062929ecda8f801e3f6c46afb045922878dbfbdfc464",
	"f": "684a3cf984d1f3071d2ff84c84589b31255200f39d96314239433e93f2dc2284",
	"g": "ebd2b07157f94884b0d1378f72853d43c71aeaa54524b6452177160657b1850a",
	"h": "a56dc5c78ceba9941f4f744e78f3646bd75a6ff1352b6c3755be7ea03a04b69c",
	"p": "e4744568fc8c001941b940994b0d6696d23d6a6e4c85f4145e43f8ec70dffe04",
	"r": "9e9eb48d918c75e5b6a188dc39f46b9f1f2d56883c2fa6714bcdb614c7381f65",
	"s": "1a881dc02bf2d14596a280e9e486c7f5d99da81587e51a87451d1923e0d04563",
	"t": "869df0b196971e50fe6dcbdc084e77ac294a27225f1bd0a0c32107c8db8efa29",
	"w": "54257b9c78303de8d005df48c6593141c4954c589444e5aa28662745b1b569b6",
	"x": "2d24f174d32ab761b5843bba118b15fe3254cf159e4d170fab3a507655cd4e04"
}

static func _digest(data: PackedByteArray) -> PackedByteArray:
	var hash := HashingContext.new()
	hash.start(HashingContext.HASH_SHA256)
	hash.update(data)
	return hash.finish()

# GARC 6.0 with one subfile per item. Only read the selected spans, never
# allocate the 483 MB field archive. Verify the LZ11 data before unpacking.
static func _member(file: FileAccess, card, key: String, index: int, digest: String) -> PackedByteArray:
	var entry: Array = card.files.get(key,[])
	if entry.size()!=2 or entry[1]<48: return []
	var start: int = card._data + entry[0]
	file.seek(start)
	var head := file.get_buffer(48)
	if head.size()!=48 or head.slice(0,4).get_string_from_ascii()!="CRAG" or head.decode_u16(10)!=0x600 or head.decode_u32(20)!=entry[1]: return []
	var count := head.decode_u16(44)
	var fat := 48+4*count
	var payload := head.decode_u32(16)
	if index<0 or index>=count or payload!=fat+24+16*count or payload>=entry[1]: return []
	file.seek(start+48+index*4)
	if file.get_32()!=index*16: return []
	file.seek(start+fat+12+index*16)
	if file.get_32()!=1: return []
	var offset := file.get_32()
	var end := file.get_32()
	var n := file.get_32()
	if n<4 or n>4194304 or end<offset+n or payload+end>entry[1]: return []
	file.seek(start+payload+offset)
	var data := file.get_buffer(n)
	if data.size()!=n or _digest(data).hex_encode()!=digest: return []
	return _unpack(data)

static func _unpack(data: PackedByteArray) -> PackedByteArray:
	if data.size()<4 or data[0]!=17: return []
	var size := data.decode_u32(0)>>8
	if size==0 or size>8388608: return []
	var out := PackedByteArray()
	out.resize(size)
	var p := 4
	var at := 0
	while at<size:
		if p>=data.size(): return []
		var flags := data[p]
		p+=1
		for bit in 8:
			if at==size: break
			if p>=data.size(): return []
			var b := data[p]
			p+=1
			if not flags & (128>>bit):
				out[at]=b
				at+=1
				continue
			var length := (b>>4)+1
			if length<=2:
				if p+length>=data.size(): return []
				if length==1:
					length=17+((b&15)<<4)+(data[p]>>4)
				else:
					length=273+((b&15)<<12)+(data[p]<<4)+(data[p+1]>>4)
					p+=1
				b=data[p]
				p+=1
			if p>=data.size(): return []
			var distance := 1+((b&15)<<8)+data[p]
			p+=1
			if distance>at or at+length>size: return []
			for i in length:
				out[at]=out[at-distance]
				at+=1
	return out

# Field BG packs nest their material and geometry directories.
static func _part(pack: PackedByteArray, index: int) -> PackedByteArray:
	if pack.size()<12+4*index or pack[0]!=66 or pack[1]!=71 or pack.decode_u16(2)<=index: return []
	var a:=pack.decode_u32(4+4*index)
	var b:=pack.decode_u32(8+4*index)
	if a>=b or b>pack.size(): return []
	return pack.slice(a,b)

# The GPU stores four ETC1 blocks per 8x8 tile. Move the color blocks to ETC
# scan order, then expand the separate four-bit alpha plane for cutout props.
static func _texture(d: PackedByteArray) -> Image:
	if d.size()<128 or d.decode_u32(0)!=0x15041213:return null
	var w:=d.decode_u16(104)
	var h:=d.decode_u16(106)
	var fmt:=d.decode_u16(108)
	if fmt!=42 and fmt!=43:return null
	if w<8 or h<8 or w>512 or h>512 or w%8 or h%8 or d.size()<128+w*h/(2 if fmt==42 else 1):return null
	var raw:=PackedByteArray()
	raw.resize(w*h/2)
	var off:=128
	for y in range(0,h,8):
		for x in range(0,w,8):
			for tile in 4:
				if fmt==43:off+=8
				var pos:=((y/4+tile/2)*(w/4)+x/4+tile%2)*8
				for i in 8:
					raw[pos+i]=d[off+7-i]
				off+=8
	var im:=Image.create_from_data(w,h,false,Image.FORMAT_ETC,raw)
	if not im or im.decompress()!=OK:return null
	im.convert(Image.FORMAT_RGBA8)
	if fmt==43:
		raw=im.get_data()
		off=128
		for y in range(0,h,8):
			for x in range(0,w,8):
				for tile in 4:
					for i in 16:
						var pos:=((y+(tile/2)*4+i%4)*w+x+(tile%2)*4+i/4)*4
						raw[pos+3]=17*((d[off+i/2]>>(4*(i%2)))&15)
					off+=16
		im=Image.create_from_data(w,h,false,Image.FORMAT_RGBA8,raw)
	im.flip_y()
	return im

static func _mesh(model: PackedByteArray, label: String) -> PackedByteArray:
	if model.size()<16 or model.decode_u32(0)!=0x15122117: return []
	var p := 16
	for i in model.decode_u32(4):
		if p+16>model.size(): return []
		var size := model.decode_u32(p+8)
		if p+16+size>model.size(): return []
		if model.decode_u32(p)==0x6873656d and size>=68 and model.slice(p+20,p+84).get_string_from_ascii()==label:
			return model.slice(p+16,p+16+size)
		p+=16+((size+15)&~15)
	return []

# The UVs and indices here belong to the two verified GFModel streams above.
# Keep one complete boulder from the shoreline batch, including its underside.
static func _prop(mesh: PackedByteArray, palm: bool) -> Array:
	var vertices := 1720 if palm else 1296
	var indices := 3496 if palm else 10656
	var stride := 24 if palm else 40
	var count := 210 if palm else 864
	if mesh.size()<indices+2*count: return []
	var rows := []
	var low := Vector3.INF
	var high := -Vector3.INF
	for i in count:
		if not palm and not (i<96 or (i>=576 and i<624)): continue
		var pos := vertices+stride*mesh.decode_u16(indices+2*i)
		if pos+stride>indices: return []
		var xyz := Vector3(mesh.decode_float(pos),mesh.decode_float(pos+4),mesh.decode_float(pos+8))
		var uv := Vector2(mesh.decode_float(pos+12),mesh.decode_float(pos+16))
		if not palm: uv-=Vector2(113,-79)
		if not xyz.is_finite() or not uv.is_finite() or uv.x<0 or uv.x>1 or uv.y<0 or uv.y>1: return []
		low=low.min(xyz)
		high=high.max(xyz)
		rows.append([xyz,uv])
	var span := high-low
	var edge := maxf(span.x,span.z)
	if edge<=0: return []
	var result := []
	for row in rows:
		var p: Vector3 = (row[0]-low)/edge
		result.append([p.x+(1-span.x/edge)/2,p.y,p.z+(1-span.z/edge)/2,row[1].x,row[1].y])
	return result

static func _floor() -> Array:
	return [[0,0,0,0,1],[1,0,0,1,1],[1,0,1,1,0],[0,0,0,0,1],[1,0,1,1,0],[0,0,1,0,0]]

static func _panels(height: float, cross: bool) -> Array:
	var rows := []
	for angle in [-PI/4,PI/4] if cross else [0.0]:
		var x := 0.5*cos(angle)
		var z := 0.5*sin(angle)
		var a := [0.5-x,0,0.5-z,0,1]
		var b := [0.5+x,0,0.5+z,1,1]
		var c := [0.5+x,height,0.5+z,1,0]
		var d := [0.5-x,height,0.5-z,0,0]
		rows.append_array([a,b,c,a,c,d])
	return rows

static func _brush(index: int, img: Image, rows: Array) -> PackedByteArray:
	var out := StreamPeerBuffer.new()
	out.big_endian=true
	out.put_data("MTB1".to_ascii_buffer())
	out.put_u16(img.get_width())
	out.put_u16(1)
	out.put_data(img.get_data())
	var label: PackedByteArray = ("Ultra Sun "+Project.TILE_NAMES[index]).to_ascii_buffer()
	out.put_u16(label.size())
	out.put_data(label)
	out.put_u8(ROLES[index])
	out.put_u8(1)
	out.put_u8(1)
	out.put_u8(int(index in [6,7,8]))
	out.put_u16(rows.size()/3)
	for i in rows.size():
		for value in rows[i]: out.put_float(value)
		if i%3==2: out.put_float(1)
	out.put_data(_digest(out.data_array))
	return out.data_array

static func brushes(source: FileAccess, card) -> Dictionary:
	var pack := _member(source,card,FIELD,1,AREA)
	var boards := _member(source,card,FIELD,298,TIMBER)
	var tree := _member(source,card,OBJECTS,46,PALM)
	if pack.is_empty() or boards.is_empty() or tree.is_empty(): return {"error":"Use the original Ultra Sun field and object archives."}
	var kit := _part(pack,0)
	var images := {}
	for id in [1,42,43,46,48,50,56,72,73,82,86]:
		var texture := _texture(_part(kit,id))
		if texture==null: return {"error":"Missing field material "+str(id)}
		images[id]=texture
	var wood := _texture(_part(_part(boards,0),24))
	if wood==null: return {"error":"Missing bridge material."}
	var bridge := wood.get_region(Rect2i(32,66,188,188))
	bridge.resize(128,128,Image.INTERPOLATE_NEAREST)
	var palm := _prop(_mesh(_part(tree,0),"Palm_06_4"),true)
	var stone := _prop(_mesh(_part(_part(pack,4),0),"rock2"),false)
	if palm.is_empty() or stone.is_empty(): return {"error":"Unsupported Ultra Sun field mesh."}
	# Bake the ocean lighting and foam layers into one 3DS surface. The field
	# grass uses a separate cutout mask. Both layers come from the same zone.
	var water: Image = images[48]
	water.resize(128,128,Image.INTERPOLATE_NEAREST)
	var grass: Image = images[42]
	var mask: Image = images[43]
	var foam: Image = images[82]
	for y in 128:
		for x in 128:
			var sea := water.get_pixel(x,y)
			var glint := foam.get_pixel(x,y).a8
			water.set_pixel(x,y,Color8(mini(255,sea.r8/2+glint/2),mini(255,sea.g8+98+glint/3),mini(255,sea.b8+76+glint/4)))
			var blade := grass.get_pixel(x,y)
			blade.a=mask.get_pixel(x,y).r
			grass.set_pixel(x,y,blade)
	var fence := images[46].get_region(Rect2i(64,0,64,30)) as Image
	fence.resize(64,64,Image.INTERPOLATE_NEAREST)
	var flower := images[1].get_region(Rect2i(337,324,64,64)) as Image
	var atlas := [images[50],images[56],images[72],images[73],water,bridge,images[1],images[86],fence,flower,grass]
	var objects := [palm,stone,_panels(0.54,false),_panels(0.46,true),_panels(0.6,true)]
	var result := {}
	for i in Project.TERRAIN.length():
		result[Project.TERRAIN[i]]=_brush(i,atlas[i],_floor() if i<6 else objects[i-6])
	return result

static func verify(data: Dictionary) -> String:
	if data.get("ruby_terrain",false): return "Select one field material set."
	for i in Project.TERRAIN.length():
		var code := Project.TERRAIN[i]
		var binding: Dictionary = data.assets.get("tile:"+code,{})
		var path := str(binding.get("file",""))
		if path!="models/"+DIGESTS[code]+".mtetiles" or binding.get("brush",0)!=0 or FileAccess.get_sha256(Context.root.path_join(path))!=DIGESTS[code]:
			return "Reimport Ultra Sun terrain. Missing or changed "+Project.TILE_NAMES[i]+"."
	return ""

static func assign(data: Dictionary, path: String) -> String:
	var card := preload("ctr_image.gd").new()
	var file := FileAccess.open(path,FileAccess.READ)
	if not file or not card._scan(file) or not card.sun: return "Select your readable Ultra Sun .3ds or .cci image."
	var result := brushes(file,card)
	if result.has("error"): return result.error
	var pending := data.duplicate(true)
	var temp := "user://field-"+Crypto.new().generate_random_bytes(12).hex_encode()+".mtetiles"
	for key in Project.TERRAIN:
		var part := FileAccess.open(temp,FileAccess.WRITE)
		if not part: return "Cannot stage Ultra Sun terrain."
		part.store_buffer(result[key])
		part.close()
		var item := Project.add_asset(temp)
		DirAccess.remove_absolute(ProjectSettings.globalize_path(temp))
		if item.has("error"): return item.error
		pending.assets["tile:"+key]={"file":item.path}
	pending.erase("ruby_terrain")
	pending.ultra_terrain=true
	var issue := verify(pending)
	if issue: return issue
	data.erase("ruby_terrain")
	data.ultra_terrain=true
	for key in Project.TERRAIN:
		data.assets["tile:"+key]=pending.assets["tile:"+key]
	return ""
