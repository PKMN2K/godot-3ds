extends RefCounted
## Optional, self-contained material payload for an MTE battler. The ordinary
## GLB mesh, rest atlas and animation channels remain usable independently.
const KEY := "MTE_battler_materials"
const MAGIC := 0x31544d42 # BMT1
const LIMIT := 8 * 1024 * 1024
const BPP := [32,24,16,16,16,16,16,8,8,8,4,4,4,8]
const SURFACE := 216
const HEADER := 32
const UNITS := 3

static func extract(data: PackedByteArray, doc: Dictionary, parts: Array) -> Dictionary:
	var extensions = doc.get("extensions",{})
	if not extensions is Dictionary: return {"error":"Invalid GLB extensions."}
	if not extensions.has(KEY): return {}
	var ext = extensions[KEY]
	var section := 20 + data.decode_u32(12)
	if not ext is Dictionary or ext.get("version") != 1 or ext.get("fps") != 30 or not ext.get("surfaces") is Array or not ext.get("textures") is Array:
		return {"error":"Unsupported battler material version."}
	var id := int(ext.get("bufferView",-1))
	if id < 0 or id >= doc.get("bufferViews",[]).size() or section+8 > data.size() or data.decode_u32(section+4) != 0x004e4942:
		return {"error":"Missing battler material data."}
	var view: Dictionary = doc.bufferViews[id]
	var start := int(view.get("byteOffset",0))
	var length := int(view.get("byteLength",0))
	if view.get("buffer") != 0 or start < 0 or start%4 or length < HEADER or length > LIMIT or length%4 or start > mini(data.decode_u32(section),data.size()-section-8)-length:
		return {"error":"Invalid battler material range."}
	var bytes := data.slice(section+8+start,section+8+start+length)
	var sha := HashingContext.new()
	sha.start(HashingContext.HASH_SHA256)
	sha.update(bytes)
	if sha.finish().hex_encode() != ext.get("sha256",""):
		return {"error":"Damaged battler material packet."}
	var counts := PackedInt32Array()
	for i in parts.size():
		var part: Dictionary = parts[i]
		if i >= ext.surfaces.size() or not part.mat or part.mat.resource_name != ext.surfaces[i]:
			return {"error":"Battler material order has changed. Export the model again."}
		var ids = part.arrays[Mesh.ARRAY_INDEX]
		counts.append(ids.size() if ids != null else part.arrays[Mesh.ARRAY_VERTEX].size())
	var budget := validate(bytes,counts)
	if budget < 0 or ext.surfaces.size()!=parts.size() or ext.textures.size()!=bytes.decode_u32(20):
		return {"error":"Invalid battler texture, geometry or animation table."}
	return {"data":bytes,"budget":budget}

static func valid_stages(b: PackedByteArray, at: int) -> bool:
	var effect := bool(b.decode_u32(at+4)&1)
	var alpha := bool(b.decode_u32(at+8)&1)
	if not effect and not alpha: return true
	for stage in range(at+96,at+SURFACE,20):
		for shift in [0,16]:
			if not effect and shift==0: continue
			if ((b.decode_u32(stage+8)>>shift)&15)>9 or ((b.decode_u32(stage+16)>>shift)&3)==3: return false
			for arg in [0,4,8]:
				var source: int = (b.decode_u32(stage)>>(shift+arg))&15
				if source>5 and source<13: return false
	return true

# Return the peak cost of one palette. Shared texture records count only once.
static func validate(b: PackedByteArray, counts: PackedInt32Array) -> int:
	if b.size()<HEADER or b.size()>LIMIT or b.decode_u32(0)!=MAGIC or b.decode_u32(4)!=b.size(): return -1
	var pixels := b.decode_u32(8)
	var vertices := b.decode_u32(12)
	var parts := b.decode_u32(16)
	var textures := b.decode_u32(20)
	var curves := b.decode_u32(24)
	var uv := b.decode_u32(28)
	if vertices<3 or vertices>3*12288 or parts<1 or parts>16 or parts!=counts.size() or textures<1 or textures>48 or curves>864: return -1
	var images := HEADER + parts*SURFACE
	var tracks := images + textures*32
	var samples := tracks + curves*16
	if uv<samples or (uv-samples)%8 or pixels!=uv+vertices*8 or pixels>b.size(): return -1
	var total := 0
	for i in parts:
		var p := HEADER + i*SURFACE
		if counts[i]<=0 or counts[i]%3 or b.decode_u32(p)!=counts[i] or b.decode_u32(p+4)>31 or not valid_stages(b,p): return -1
		total+=counts[i]
		for unit in UNITS:
			var j := p+16+24*unit
			if b.decode_u32(j)>textures or b.decode_u32(j+4)>15: return -1
			for k in range(j+8,j+24,4):
				if not absf(b.decode_float(k))<4096: return -1
	if total!=vertices: return -1
	var cost := [0,0]
	for i in textures:
		for palette in 2:
			var p := images + i*32 + palette*16
			var w := b.decode_u32(p)
			var h := b.decode_u32(p+4)
			var format := b.decode_u32(p+8)
			var offset := b.decode_u32(p+12)
			if mini(w,h)<8 or maxi(w,h)>1024 or w!=nearest_po2(w) or h!=nearest_po2(h) or format>=BPP.size(): return -1
			var size: int = (w*h*BPP[format])>>3
			if offset%4 or pixels+offset+size>b.size(): return -1
			cost[palette]+=size
	var next := 0
	var seen := {}
	for i in curves:
		var p := tracks + i*16
		var slot := b.decode_u32(p)
		var key := b.decode_u32(p+4)
		var n := b.decode_u32(p+8)
		if slot<1 or slot>18 or key>=parts*UNITS or n<1 or n>301 or b.decode_u32(p+12)!=next or seen.has(slot*48+key): return -1
		seen[slot*48+key]=true
		next+=n*8
	if samples+next!=uv: return -1
	for j in range(samples,uv,4):
		if not absf(b.decode_float(j))<4096: return -1
	return maxi(cost[0],cost[1])

static func timing(packet: PackedByteArray, actions: Dictionary) -> bool:
	if packet.is_empty(): return true
	var base := HEADER+packet.decode_u32(16)*SURFACE+packet.decode_u32(20)*32
	for i in packet.decode_u32(24):
		var id := packet.decode_u32(base+i*16)
		var frames := packet.decode_u32(base+i*16+8)
		if id==8: continue # Archived transformation, not a battle action.
		if not actions.has(id): return false
		if frames>1 and frames!=maxi(2,roundi(actions[id].animation.length*30)+1): return false
	return true

static func portrait_mask(packet: PackedByteArray, index: int) -> bool:
	if packet.is_empty(): return false
	var at := HEADER + index*SURFACE
	if packet.decode_u32(at+16)==0: return true
	if not (packet.decode_u32(at+4)&1): return false
	# Omit the stencil volumes and point emitters from CPU thumbnails.
	# A textured flame core is the only effect with its own silhouette.
	return packet.decode_u32(at+40)==0 or ((packet.decode_u32(at+12)>>4)&7)!=1

# The CPU portrait uses the same atlas cells as the base GLB. KHR variants
# refer to embedded PNGs. An unchanged surface inherits its regular image.
static func portrait_images(doc: Dictionary, state: GLTFState, count: int) -> Dictionary:
	var images := {}
	var content := state.get_images()
	if doc.meshes.size()!=1 or doc.meshes[0].primitives.size()!=count: return {}
	for i in count:
		var primitive: Dictionary = doc.meshes[0].primitives[i]
		var extension = primitive.get("extensions",{}).get("KHR_materials_variants",{})
		if not extension is Dictionary: return {}
		for mapping in extension.get("mappings",[]):
			if not mapping is Dictionary or (0.0 not in mapping.get("variants",[]) and 0 not in mapping.get("variants",[])): continue
			var m := int(mapping.get("material",-1))
			if m<0 or m>=doc.materials.size(): return {}
			var pbr: Dictionary = doc.materials[m].get("pbrMetallicRoughness",{})
			var t := int(pbr.get("baseColorTexture",{}).get("index",-1))
			if t<0 or t>=doc.textures.size(): return {}
			var img := int(doc.textures[t].get("source",-1))
			if img<0 or img>=content.size() or not content[img]: return {}
			var color: Image = content[img].get_image()
			if not color or color.is_empty() or (color.is_compressed() and color.decompress()!=OK): return {}
			images[i]=color
	return images
