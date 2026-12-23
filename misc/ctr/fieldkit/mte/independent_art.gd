extends RefCounted
## The editor and the native packer read only project-local data.
const Battler = preload("battler_materials.gd")
const Motion = preload("motion_data.gd")
const Context = preload("context.gd")
const Project = preload("independent.gd")
const Sequence = preload("res://opening/sequence.gd")
var error := ""
var kits := {}
var cache := {}

func _fail(reason: String) -> Dictionary:
	error = reason
	return {}

func convert(path: String, blender: String) -> Dictionary:
	var converter := ProjectSettings.globalize_path("res://../MapWorkshop/source/mapwork/blender/mte_tiles.py").simplify_path()
	if not FileAccess.file_exists(converter):
		converter = ProjectSettings.globalize_path("res://../mapwork/blender/mte_tiles.py").simplify_path()
	if not FileAccess.file_exists(converter) or not blender.is_absolute_path() or not FileAccess.file_exists(blender):
		return _fail("Select your installed Blender and check the included MapWorkshop converter.")
	var temp := ProjectSettings.globalize_path("user://tiles-" + Crypto.new().generate_random_bytes(16).hex_encode() + ".mtetiles")
	var args := PackedStringArray(["--background","--factory-startup","--disable-autoexec","--threads","2","-noaudio"])
	var obj := path.get_extension().to_lower() == "obj"
	if not obj:
		args.append(path)
	args.append_array(["--python-exit-code","1","--python",converter,"--",temp,"--standalone"])
	if obj:
		args.append(path)
	var output := []
	var code := OS.execute(blender,args,output,true)
	var result := {}
	if code == 0:
		result = Project.add_asset(temp)
	DirAccess.remove_absolute(temp)
	if not result.has("path"):
		for line in "\n".join(output).split("\n"):
			if line.begins_with("MTE ERROR "):
				return _fail(line.trim_prefix("MTE ERROR "))
		return _fail("Blender conversion failed. Check the object names and their materials.")
	return result

func kit(relative: String) -> Dictionary:
	if kits.has(relative):
		return kits[relative]
	if not Project.media_path(relative) or not relative.ends_with(".mtetiles"):
		return _fail("Invalid brush library path.")
	var raw := FileAccess.get_file_as_bytes(Context.root.path_join(relative))
	if raw.size() < 40 or raw.size() > 4194304 or raw.slice(0,4).get_string_from_ascii() != "MTB1":
		return _fail("This is not a supported MTE brush library.")
	var sha := HashingContext.new()
	sha.start(HashingContext.HASH_SHA256)
	sha.update(raw.slice(0,-32))
	if sha.finish() != raw.slice(-32):
		return _fail("Damaged brush library.")
	var src := StreamPeerBuffer.new()
	src.big_endian = true
	src.data_array = raw
	src.seek(4)
	var edge := src.get_u16()
	var count := src.get_u16()
	if edge not in [64,128,256,512] or count < 1 or count > 128 or src.get_available_bytes() < edge*edge*4+32:
		return _fail("Invalid brush atlas size.")
	var atlas := Image.create_from_data(edge,edge,false,Image.FORMAT_RGBA8,src.get_data(edge*edge*4)[1])
	var brushes := []
	var total := 0
	for i in count:
		if src.get_available_bytes() < 41:
			return _fail("Missing brush.")
		var length := src.get_u16()
		if length < 1 or length > 120 or src.get_available_bytes() < length + 38:
			return _fail("Invalid brush name.")
		var name: String = src.get_data(length)[1].get_string_from_utf8()
		var role := src.get_u8()
		var w := src.get_u8()
		var d := src.get_u8()
		var solid := src.get_u8()
		var n := src.get_u16()
		total += n
		if n < 1 or n > 4096 or total > 32768 or src.get_available_bytes() < n*64+32 or mini(w,d) < 1 or maxi(w,d) > (Project.Scenery.MAX_SIDE if role in [0,7] else 16) or role > 9 or solid > 1:
			return _fail("Invalid brush geometry.")
		var points := PackedFloat32Array()
		var height := 0.0
		for face in n:
			for j in 16:
				var value := src.get_float()
				var limit: float = 1 if j == 15 else [w,24,d,1,1][j%5]
				if not is_finite(value) or value < -0.001 or value > limit+0.001:
					return _fail("Invalid brush coordinates.")
				points.append(clampf(value,0,limit))
				if j % 5 == 1:
					height = maxf(height,value)
		brushes.append({"name":name,"role":role,"solid":bool(solid),"size":Vector3(w,height,d),"tex":atlas,"faces":points})
	if src.get_available_bytes() != 32:
		return _fail("Unexpected data after brush library.")
	kits[relative] = {"all":brushes}
	return kits[relative]

# Reserve the larger cells for materials with the most geometry. Repeated
# limbs can use a single sheet without reordering triangles or bone weights.
static func _paint_cells(surfaces: Array) -> Dictionary:
	var cost := {}
	for surface in surfaces:
		var ids = surface.arrays[Mesh.ARRAY_INDEX]
		var count: int = ids.size() if ids != null else surface.arrays[Mesh.ARRAY_VERTEX].size()
		cost[surface.mat] = cost.get(surface.mat,0)+count
	var keys := cost.keys()
	keys.sort_custom(func(a,b): return cost[a]>cost[b])
	if keys.size()==1: return {keys[0]:Rect2i(0,0,512,512)}
	var cells := {}
	var large := mini(keys.size(),floori((16-keys.size())/3.0))
	for i in keys.size():
		var block := i if i<large else large+(i-large)/4
		var origin := Vector2i(block%2,block/2)*256
		var side := 256 if i<large else 128
		if i>=large:
			var sub := (i-large)%4
			origin+=Vector2i(sub%2,sub/2)*128
		cells[keys[i]]=Rect2i(origin,Vector2i(side,side))
	return cells

func _glb(relative: String, rig = null, preview := "", painted := false) -> Dictionary:
	return glb_bytes(FileAccess.get_file_as_bytes(Context.root.path_join(relative)),rig,preview,painted)

func glb_bytes(data: PackedByteArray, rig = null, preview := "", painted := false) -> Dictionary:
	if data.size() < 24 or data.decode_u32(0) != 0x46546c67 or data.decode_u32(4) != 2 or data.decode_u32(8) != data.size() or data.decode_u32(16) != 0x4e4f534a or data.decode_u32(12) > data.size()-20:
		return _fail("Choose a self-contained GLB 2.0 file.")
	var info = JSON.parse_string(data.slice(20,20+data.decode_u32(12)).get_string_from_utf8())
	if not info is Dictionary or not info.get("buffers") is Array or not info.get("images",[]) is Array:
		return _fail("Invalid GLB structure.")
	for part in info.buffers + info.get("images",[]):
		if not part is Dictionary or part.has("uri"):
			return _fail("Embed all buffers and images inside the GLB.")
	var doc := GLTFDocument.new()
	var state := GLTFState.new()
	if doc.append_from_buffer(data,"",state) != OK:
		return _fail("Godot could not read this GLB.")
	var node := doc.generate_scene(state)
	if not node is Node3D:
		if node:
			node.free()
		return _fail("GLB contains no 3D scene.")
	var surfaces := []
	_collect(node,Transform3D.IDENTITY,surfaces)
	if rig!=null and not rig.capture(node,surfaces,preview):
		node.free()
		return _fail(rig.error)
	var actions := {}
	var titles := PackedStringArray()
	if node is Skeleton3D or not node.find_children("*","Skeleton3D",true,false).is_empty():
		for player in node.find_children("*","AnimationPlayer",true,false):
			for title in player.get_animation_list():
				titles.append(title)
				var slot := Motion.battle_slot(title)
				if slot: actions[slot] = title
	var materials := Battler.extract(data,info,surfaces)
	node.free()
	if materials.has("error"):
		return _fail(materials.error)
	if surfaces.is_empty() or surfaces.size() > 16:
		return _fail("Use 1 to 16 triangle surfaces per GLB.")
	var side := 1 if surfaces.size() == 1 else (2 if surfaces.size() <= 4 else 4)
	if painted: side=4
	var cells := _paint_cells(surfaces) if painted else {}
	var alternate := {} if materials.is_empty() else Battler.portrait_images(info,state,surfaces.size())
	var filled := {}
	var ink := PackedInt32Array()
	var tex := Image.create(side*128,side*128,false,Image.FORMAT_RGBA8)
	var shiny := Image.create(side*128,side*128,false,Image.FORMAT_RGBA8) if not alternate.is_empty() else null
	var low := Vector3(INF,INF,INF)
	var high := -low
	var points := PackedFloat32Array()
	for index in surfaces.size():
		var surface: Dictionary = surfaces[index]
		var mat = surface.mat
		var offset := Vector2i(index % side,index / side)*128
		var cell: Rect2i = cells[mat] if painted else Rect2i(offset,Vector2i(128,128))
		if not filled.has(cell):
			filled[cell]=true
			var color := Color.WHITE
			var image: Image
			if mat is BaseMaterial3D:
				color = mat.albedo_color
				if mat.albedo_texture:
					image = mat.albedo_texture.get_image()
			if not materials.is_empty() and Battler.portrait_mask(materials.data,index):
				tex.fill_rect(cell,Color.TRANSPARENT)
			elif image and not image.is_empty():
				if image.is_compressed() and image.decompress() != OK:
					return _fail("Use an uncompressed base-color texture.")
				image.convert(Image.FORMAT_RGBA8)
				image.resize(cell.size.x,cell.size.y,Image.INTERPOLATE_LANCZOS if painted else Image.INTERPOLATE_BILINEAR)
				tex.blit_rect(image,Rect2i(Vector2i.ZERO,cell.size),cell.position)
			else:
				tex.fill_rect(cell,color)
			if shiny:
				if alternate.has(index):
					var image2: Image = alternate[index].duplicate()
					image2.convert(Image.FORMAT_RGBA8)
					image2.resize(cell.size.x,cell.size.y,Image.INTERPOLATE_LANCZOS if painted else Image.INTERPOLATE_BILINEAR)
					shiny.blit_rect(image2,Rect2i(Vector2i.ZERO,cell.size),cell.position)
				else:
					shiny.blit_rect(tex,cell,cell.position)
		var normals = surface.arrays[Mesh.ARRAY_NORMAL]
		var normal_matrix := Basis.IDENTITY
		if painted and normals!=null:
			if absf(surface.transform.basis.determinant())<1e-20: return _fail("Check the scale of the painted mesh.")
			normal_matrix=surface.transform.basis.inverse().transposed()
		var verts = surface.arrays[Mesh.ARRAY_VERTEX]
		var ids = surface.arrays[Mesh.ARRAY_INDEX]
		var uv = surface.arrays[Mesh.ARRAY_TEX_UV]
		var count: int = ids.size() if ids != null else verts.size()
		if count % 3 or count / 3 + points.size() / 16 > Motion.MAX_TRIANGLES:
			return _fail("Reduce the model to %d triangles or fewer." % Motion.MAX_TRIANGLES)
		for face in range(0,count,3):
			var tri: Array[Vector3] = []
			for j in 3:
				var k: int = ids[face+j] if ids != null else face+j
				var pos: Vector3 = surface.transform * verts[k]
				var coord: Vector2 = uv[k] if uv != null else Vector2.ZERO
				if not pos.is_finite() or not coord.is_finite():
					return _fail("Invalid mesh coordinates.")
				coord = (Vector2(cell.position) + Vector2.ONE*0.5 + coord.clamp(Vector2.ZERO,Vector2.ONE)*(cell.size.x-1))/(side*128.0)
				low = low.min(pos)
				high = high.max(pos)
				tri.append(pos)
				points.append_array(PackedFloat32Array([pos.x,pos.y,pos.z,coord.x,coord.y]))
			var normal := (tri[2]-tri[0]).cross(tri[1]-tri[0]).normalized()
			if painted:
				# Preserve the hand-painted light. Pack smooth normals for the
				# second draw into the spare seven bits per UV component.
				points.append(1.0)
				for j in 3:
					var k: int = ids[face+j] if ids != null else face+j
					var n: Vector3 = (normal_matrix*normals[k]).normalized() if normals!=null else normal
					if not n.is_finite(): return _fail("Invalid painted mesh normal.")
					var oct := n.octahedron_encode() if not n.is_zero_approx() else Vector2(0.5,0.5)
					ink.append(roundi(oct.x*127) | (roundi(oct.y*127)<<7))
			else:
				points.append(0.69+0.31*maxf(0,normal.dot(Vector3(-0.4,0.8,0.45).normalized())))
	if points.is_empty() or (high-low).length() < 0.0001:
		return _fail("Empty model.")
	for i in range(0,points.size(),16):
		for j in [0,5,10]:
			for k in 3:
				points[i+j+k] -= low[k]
	var player_duplicates := {}
	var npc_duplicates := {}
	var hero := Motion.player_clips(titles,false,player_duplicates)
	var npc := Motion.player_clips(titles,true,npc_duplicates)
	if shiny: materials.portrait=shiny
	return {"name":"GLB","materials":materials,"ink":ink,"actions":actions,"player_clips":hero,"npc_clips":npc,"player_duplicates":player_duplicates,"npc_duplicates":npc_duplicates,"low":low,"size":high-low,"faces":points,"tex":tex}

func _collect(node: Node, parent: Transform3D, list: Array) -> void:
	if node is Node3D:
		parent = parent * node.transform
	if node is MeshInstance3D and node.mesh and node.visible:
		for i in node.mesh.get_surface_count():
			if node.mesh.surface_get_primitive_type(i) == Mesh.PRIMITIVE_TRIANGLES:
				list.append({"instance":node,"transform":parent,"mat":node.get_active_material(i),"arrays":node.mesh.surface_get_arrays(i)})
	for child in node.get_children():
		_collect(child,parent,list)

func resolve(binding: Dictionary, slot := "") -> Dictionary:
	var path: String = binding.file
	var painted := Project.character_glb(slot,path) and Project.character_watercolor(binding)
	var key := path + "/" + str(int(binding.get("brush",0))) + ("/ink" if painted else "")
	if cache.has(key):
		return cache[key]
	if not Project.media_path(path):
		return _fail("Unexpected project art path.")
	var entry := {}
	if path.ends_with(".mtetiles"):
		var set_data := kit(path)
		var i := int(binding.get("brush",0))
		if set_data.is_empty():
			return {}
		if i < 0 or i >= set_data.all.size():
			return _fail("Unknown brush.")
		entry = set_data.all[i]
	elif path.ends_with(".glb"):
		entry = _glb(path,null,"",painted)
	else:
		var image := Sequence.image(path)
		if not image or maxi(image.get_width(),image.get_height()) > 4096:
			return _fail("Choose an image up to 4096 × 4096.")
		entry = {"tex":image}
	if entry.is_empty():
		return {}
	cache[key] = entry
	return entry

# One MTB1 file can hold dozens of materials in a 512x512 atlas. Pack only
# each brush's UV rectangle with two guard texels, without resampling it.
static func ground_region(entry: Dictionary) -> Dictionary:
	var atlas: Image = entry.tex
	var edge := atlas.get_width()
	var coords: PackedFloat32Array = entry.faces.duplicate()
	var lo := Vector2i(edge,edge)
	var hi := Vector2i.ZERO
	for i in range(0,coords.size(),16):
		for j in [i+3,i+8,i+13]:
			var pixel := Vector2i(Vector2(coords[j],coords[j+1])*edge).min(Vector2i.ONE*(edge-1))
			lo = lo.min(pixel)
			hi = hi.max(pixel)
	var dim := (hi-lo+Vector2i.ONE*5).min(Vector2i.ONE*edge)
	dim = Vector2i(maxi(8,nearest_po2(dim.x)),maxi(8,nearest_po2(dim.y)))
	lo = (lo - Vector2i.ONE*2).clamp(Vector2i.ZERO,Vector2i.ONE*edge-dim)
	if dim == Vector2i.ONE*edge: return entry
	for i in range(0,coords.size(),16):
		for j in [i+3,i+8,i+13]:
			coords[j] = (coords[j]*edge-lo.x)/dim.x
			coords[j+1] = (coords[j+1]*edge-lo.y)/dim.y
	var result := entry.duplicate()
	result.faces = coords
	result.tex = atlas.get_region(Rect2i(lo,dim))
	return result

# Orthographic swatches are editor previews. Native games receive the mesh, including the ground.
static func thumbnail(entry: Dictionary, ground: bool, edge := 48) -> Image:
	var tex: Image = entry.tex
	if not entry.has("faces"):
		var image := tex.duplicate() as Image
		image.resize(edge,edge,Image.INTERPOLATE_LANCZOS)
		return image
	var result := Image.create(edge,edge,false,Image.FORMAT_RGBA8)
	var size: Vector3 = entry.size
	var p: PackedFloat32Array = entry.faces
	var painted: bool = not entry.get("ink",PackedInt32Array()).is_empty()
	var z := PackedFloat32Array()
	z.resize(edge*edge)
	z.fill(-INF)
	var scale := edge / maxf(0.001,maxf(size.x,size.z*0.58+size.y*0.82))
	for start in range(0,p.size(),16):
		var pts: Array[Vector2] = []
		var uv: Array[Vector2] = []
		var depth := []
		for j in [start,start+5,start+10]:
			if ground:
				pts.append(Vector2(p[j]/maxf(size.x,0.001),p[j+2]/maxf(size.z,0.001))*edge)
			else:
				pts.append(Vector2(edge*0.5+(p[j]-size.x*0.5)*scale,edge-((size.z-p[j+2])*0.58+p[j+1]*0.82)*scale))
			depth.append(p[j+1] if ground else p[j+1]*0.58+p[j+2]*0.82)
			uv.append(Vector2(p[j+3],p[j+4]))
		var a := pts[1]-pts[0]
		var b := pts[2]-pts[0]
		var det := a.cross(b)
		if absf(det) < 0.00001:
			continue
		var low := Vector2i(pts[0].min(pts[1]).min(pts[2]).max(Vector2.ZERO))
		var high := Vector2i(pts[0].max(pts[1]).max(pts[2]).ceil().min(Vector2.ONE*edge))
		for y in range(low.y,high.y):
			for x in range(low.x,high.x):
				var local := Vector2(x+0.5,y+0.5)-pts[0]
				var u := local.cross(b)/det
				var v := a.cross(local)/det
				var w := 1.0-u-v
				var h: float = w*depth[0]+u*depth[1]+v*depth[2]
				if minf(w,minf(u,v)) < -0.0001 or z[y*edge+x] > h:
					continue
				var at := uv[0]*w+uv[1]*u+uv[2]*v
				var color := tex.get_pixel(clampi(int(at.x*tex.get_width()),0,tex.get_width()-1),clampi(int(at.y*tex.get_height()),0,tex.get_height()-1))
				if painted and color.a<0.45: continue
				color *= p[start+15]
				color.a = 1
				result.set_pixel(x,y,color)
				z[y*edge+x] = h
	if painted:
		for y in range(1,edge-1):
			for x in range(1,edge-1):
				var i:=y*edge+x
				if z[i]==-INF and (z[i+1]!=-INF or z[i-1]!=-INF or z[i+edge]!=-INF or z[i-edge]!=-INF):
					result.set_pixel(x,y,Color("141b1c"))
	return result
