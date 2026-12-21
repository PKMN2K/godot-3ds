extends RefCounted
## Build a fresh CIA from a native ARM application, this project's artwork and
## its editable tables. No input game image, template game or title patching.
const Context = preload("context.gd")
const Rules = preload("pokemon_rules.gd")
const Project = preload("independent.gd")
const Store = preload("project_store.gd")
const Motion = preload("motion_data.gd")
const Large = preload("large_cia.gd")
const HomeMenu = preload("home_menu.gd")
var large: Large
const Rig = preload("trainer_rig.gd")
const Art = preload("independent_art.gd")
const Scenery = preload("res://addons/map_painter/scenery.gd")
const ULTRA_MAGIC := 0x3753544d # MTS7, after the optional frame rate and before the UI.
var ultra_rules := false
const ZMoves = preload("z_moves.gd")
const GEN7_MAGIC := 0x3747544d # MTG7, after the optional Z-Move profiles
const Z_MAGIC := 0x315a544d # MTZ1, optional after MTS7
var z_profiles := false
const FPS40_MAGIC := 0x3034544d # MT40, optional render cap before UI and world data.
const OBJECT_MAGIC := 0x4f45544d # MTEO, optional paged scenery and 10-bit event references.
var object_ids := {}
var object_sizes := {}
var object_format := false
const Brush = preload("res://addons/map_painter/brush.gd")
const Tiles = preload("res://addons/map_painter/tiles.gd")
const AbilityRules = preload("ability_rules.gd")
const Battle = preload("battle_data.gd")
const CONDITIONS := ["","sleep","paralysis","freeze","burn","poison"]
const FieldRules = preload("field_rules.gd")
const STAGES := FieldRules.STAGES
var field_rules := false
var field_actions := preload("field_actions.gd").new()
const Profiles=preload("move_profiles.gd")
var multi:=false
var item_keys:=[]
const KINDS := ["talk","heal","pickup","warp","trainer","shop","storage"]
const Zones = preload("zone_data.gd")
const EVENT_BYTES := 48 # Decoded Event on ARM11, additional to its on-disk page.
const LIMIT := 20 * 1024 * 1024
const AudioCodec = preload("audio_codec.gd")
var usage := {}
var field_cost := {}
var actor_cost := {}
var partner_triangles := 0
var partner_texture := 0
var destinations := {}
var map_indices := {}
var position := 0

# Read the very same stream the packer would write without creating a CIA.
func measure() -> bool:
	if not _validate(): return false
	var stream := Large.new()
	stream.counting = true
	return _compile_world(stream)

func _account(label: String) -> void:
	if not large: return
	usage.resident[label] = buffer.get_size()-position
	position = buffer.get_size()

func _texture_size(model: Dictionary) -> int:
	var tex: Image = model.tex
	var width := tex.get_width()
	var height := tex.get_height()
	if not model.has("faces"):
		var scale := minf(1,96.0/maxi(width,height))
		width = maxi(1,roundi(width*scale))
		height = maxi(1,roundi(height*scale))
	return maxi(8,nearest_po2(width))*maxi(8,nearest_po2(height))*2

const RSF := """BasicInfo:
  Title: MTE%s
  ProductCode: %s
TitleInfo:
  Category: Application
  UniqueId: 0x%s
Option:
  UseOnSD: true
  FreeProductCode: true
  MediaFootPadding: false
  EnableCrypt: false
  EnableCompress: true
RomFs:
  RootPath: '$(ASSETS)'
SystemControlInfo:
  StackSize: 0x40000
  SaveDataSize: 128K
  RemasterVersion: 0
"""
var error := ""
var digest := ""
var audio := preload("audio_bank.gd").new()
var art := Art.new()
var field_terrain := false
var buffer := StreamPeerBuffer.new()
var asset_ids := {}
var world_triangles := 0
var battle := Battle.defaults({})
var extended := false
var types := Battle.TYPES.duplicate()

func _fail(message: String) -> bool:
	error = message
	return false

func _word(n) -> void:
	buffer.put_u32(int(n))

func _text(s) -> void:
	var value := str(s).replace("’","'").replace("“",'"').replace("”",'"').replace("…","...").replace("é","e")
	var bytes := value.to_ascii_buffer()
	if bytes.size() > 2047 or bytes.has(0):
		error = "A text entry exceeds 2,047 bytes or contains a null character."
		return
	bytes.resize((bytes.size()+4)&~3)
	buffer.put_data(bytes)

static func rgb565(c: Color) -> int:
	return ((c.r8>>3)<<11) | ((c.g8>>2)<<5) | (c.b8>>3)

func _sprite(entry: Dictionary, ground: bool, cover: bool, custom: bool, impact := -1, field_brush := false, ground_kind := 0, omit_pixels := false) -> bool:
	var tex: Image = entry.tex
	var mesh := entry.has("faces")
	if not mesh:
		tex = tex.duplicate() as Image
		if cover:
			tex.resize(400,240,Image.INTERPOLATE_LANCZOS)
		else:
			var scale := minf(1,96.0/maxi(tex.get_width(),tex.get_height()))
			tex.resize(maxi(1,roundi(tex.get_width()*scale)),maxi(1,roundi(tex.get_height()*scale)),Image.INTERPOLATE_LANCZOS)
	var width := tex.get_width()
	var height := tex.get_height()
	var total := width*height
	var count: int = entry.faces.size()/16 if mesh else 0
	world_triangles += count
	if world_triangles > 100000:
		return _fail("Reduce this model to fit the active triangle budget." if large else "Reduce the combined models to 100,000 triangles or try Build large .cia for partner models.")
	if buffer.get_size()+total*2+count*32+16 > LIMIT:
		return _fail("Reduce the size of this individual graphic." if large else "Native art budget exceeded. Try Build large .cia for partner models or reduce field artwork.")
	_word(width)
	_word(height)
	_word(count)
	# Preserve partial opacity for particle textures. Tags 0 and 1 keep RGB565.
	# Tag 4 identifies a verified field and battle terrain set in the 11 reserved slots.
	var ink: PackedInt32Array = entry.get("ink",PackedInt32Array())
	if not ink.is_empty():
		if ink.size()!=count*3 or ground or cover or impact>=0 or field_brush: return _fail("Invalid painted model.")
		_word(5)
	elif ground_kind:
		# Tags 6–11 carry the underlying movement type of additional floors.
		if not ground or not mesh or ground_kind < 1 or ground_kind > 6:
			return _fail("Invalid imported ground.")
		_word(5 + ground_kind)
	else:
		_word(4 if field_brush else (2+impact if impact>=0 else int(custom)))
	if not omit_pixels:
		var pixels := PackedByteArray()
		pixels.resize((total*2+3)&~3)
		for y in height:
			for x in width:
				var c := tex.get_pixel(x,y)
				if impact>=0:
					pixels.encode_u16((y*width+x)*2, (c.r8>>4)<<12 | (c.g8>>4)<<8 | (c.b8>>4)<<4 | (c.a8>>4))
				else:
					pixels.encode_u16((y*width+x)*2,0 if c.a < 0.45 and not ground else maxi(1,rgb565(c)))
		buffer.put_data(pixels)
	if mesh:
		var size: Vector3 = entry.size
		var scale := 1024.0 / maxf(0.00001,maxf(size.x,maxf(size.y,size.z)))
		if ground:
			if minf(size.x,size.z) <= 0.00001 or size.y > 2.0*maxf(size.x,size.z):
				return _fail("Ground needs an XZ footprint and a height of two tiles or less.")
			scale = 1024.0/maxf(size.x,size.z)
		var sx := 1024.0/size.x if ground else scale
		var sz := 1024.0/size.z if ground else scale
		var p: PackedFloat32Array = entry.faces
		for i in range(0,p.size(),16):
			for j in [i,i+5,i+10]:
				buffer.put_16(roundi((p[j]-size.x*0.5)*sx))
				buffer.put_16(roundi(p[j+1]*scale))
				buffer.put_16(roundi((p[j+2]-size.z*0.5)*sz))
				var normal := 0 if ink.is_empty() else ink[(i/16)*3+(j-i)/5]
				buffer.put_u16(clampi(int(p[j+3]*width),0,width-1) | ((normal&127)<<9))
				buffer.put_u16(clampi(int(p[j+4]*height),0,height-1) | ((normal>>7)<<9))
			buffer.put_u16(roundi(p[i+15]*256))
	return true

func _partners(data: Dictionary, slots: Array) -> bool:
	# Keep only dimensions and clip descriptors resident. Process one model
	# at a time, including its baked poses, even for a full species library.
	_word(slots.size())
	var counts := []
	var textures := []
	var resident := world_triangles
	for slot in slots:
		var ref: Dictionary = data.assets[slot]
		var animated: bool = ref.get("animated",false)
		var rig := Rig.new()
		var source := Art.new()
		var model := rig.load_model(ref,"",true) if animated else source.resolve(ref,slot)
		if model.is_empty(): return _fail(slot+": "+(rig.error if animated else source.error))
		var world := buffer
		buffer = StreamPeerBuffer.new()
		world_triangles = 0
		var ok := _sprite(model,false,false,true)
		var sprite := buffer.data_array
		buffer = world
		counts.append(world_triangles)
		textures.append(_texture_size(model))
		world_triangles = resident
		if not ok: return false
		buffer.put_data(sprite.slice(0,16))
		if not large.append(sprite.slice(16)): return _fail(large.error)
		_word(int(animated))
		if animated and not rig.write(buffer,model,asset_ids[slot],[],large):
			return _fail(slot+": "+rig.error)
	counts.sort()
	textures.sort()
	for n in counts.slice(maxi(0,counts.size()-7)): partner_triangles += n
	for n in textures.slice(maxi(0,textures.size()-7)): partner_texture += n
	return true

func _art(data: Dictionary,species: Dictionary,maps: Dictionary) -> bool:
	var entries := []
	var partners := []
	for code in Project.TERRAIN:
		var slot := "tile:"+code
		asset_ids[slot] = entries.size()+1
		entries.append(slot)
	# Only painted variants consume field IDs. Keep the first eleven slots
	# fixed for older projects, props, travel and battle scenery.
	for code in Brush.Terrain.used(maps):
		var slot := Brush.Terrain.slot(code)
		if not data.assets.has(slot):
			return _fail("Missing terrain assignment " + slot)
		asset_ids[slot] = entries.size()+1
		entries.append(slot)
	for slot in Project.slots(species,field_actions.sun):
		if data.assets.has(slot) and not slot.begins_with("tile:") and not HomeMenu.Art.SIZES.has(slot):
			if large and slot.begins_with("species:"):
				partners.append(slot)
			else:
				asset_ids[slot] = entries.size()+1
				entries.append(slot)
	for i in partners.size():
		asset_ids[partners[i]] = entries.size()+1+i
	if entries.size() > 255:
		return _fail("Used %d of 255 graphics. Reduce painted terrain variants or field artwork. The first 11 brush slots are reserved." % entries.size())
	# Partner payloads immediately follow audio, preserving the 64-bit offsets
	# even when an image crosses a bank. Keep descriptors in slot order.
	var descriptors := PackedByteArray()
	if large:
		var saved := buffer
		buffer = StreamPeerBuffer.new()
		var before := large.size
		var ok := _partners(data,partners)
		descriptors = buffer.data_array
		buffer = saved
		if not ok: return false
		usage.partners = large.size-before
	_word(entries.size())
	for slot in entries:
		var entry: Dictionary
		if data.assets.has(slot):
			entry = art.resolve(data.assets[slot],slot)
			if entry.is_empty():
				return _fail(slot+": "+art.error)
		else:
			entry = {"tex":Tiles._build(slot.right(1),0).get_image()}
		var extra := Brush.Terrain.from_slot(slot)
		var kind := 0
		if extra != "":
			kind = Brush.GROUND.find(Brush.Terrain.base(extra))+1
			entry = Art.ground_region(entry)
		var ground: bool = kind > 0 or (slot.begins_with("tile:") and slot.right(1) in Brush.GROUND)
		var saved := buffer
		if large:
			buffer = StreamPeerBuffer.new()
			world_triangles = 0
		var ok := _sprite(entry,ground,slot=="cover",data.assets.has(slot),Project.IMPACTS.find(slot),field_terrain and slot.begins_with("tile:"),kind)
		if not ok:
			buffer = saved
			return false
		if large:
			var sprite := buffer.data_array
			buffer = saved
			buffer.put_data(sprite.slice(0,16))
			if not large.append(sprite.slice(16)): return _fail(large.error)
			var bytes := sprite.size()-16
			field_cost[asset_ids[slot]] = {"bytes":bytes,"tri":world_triangles,"tex":_texture_size(entry)}
			if slot=="cover": usage.title += bytes
			elif slot=="hero" or slot.begins_with("actor:"): usage.actors += bytes
			else: usage.scenery += bytes
	if large: buffer.put_data(descriptors)
	return true

# Store the used library separately from the byte-sized terrain table.
# Neither unpainted brushes nor repeated instances duplicate a mesh in the ROM.
func _object_library(assets: Dictionary) -> bool:
	_word(object_ids.size())
	var source := Art.new()
	var materials := {}
	for slot in object_ids:
		if not assets.has(slot): return _fail("Missing object "+slot)
		var binding: Dictionary = assets[slot]
		var entry := source.resolve(binding,slot)
		if not entry.has("faces"): return _fail(binding.label+" • "+source.error)
		if entry.has("role"): entry = Art.ground_region(entry)
		var saved := buffer
		buffer = StreamPeerBuffer.new()
		world_triangles = 0
		# The same atlas rectangle can supply hundreds of different meshes.
		var tex: Image = entry.tex
		var digest := HashingContext.new()
		digest.start(HashingContext.HASH_SHA256)
		digest.update(tex.get_data())
		var key := str(tex.get_size())+digest.finish().hex_encode()
		var shared := materials.has(key)
		if not shared: materials[key] = object_ids[slot]
		var ok := _sprite(entry,false,false,true,-1,false,0,shared)
		var sprite := buffer.data_array
		buffer = saved
		if not ok: return false
		buffer.put_data(sprite.slice(0,12))
		_word(materials[key])
		if not large.append(sprite.slice(16)): return _fail(large.error)
		var bytes := sprite.size()-16
		usage.scenery += bytes
		field_cost[slot] = {"bytes":bytes,"tri":world_triangles,"tex":_texture_size(entry),"material":materials[key],"shared":shared}
		object_sizes[slot] = entry.size
		# Bound the editor cache even for thousands of distinct GLBs.
		source.cache.clear()
		if source.kits.size()>4: source.kits.clear()
	return true

func _objects(row: Dictionary, cells: PackedByteArray, w: int) -> PackedByteArray:
	var used := Scenery.used(row)
	var records := StreamPeerBuffer.new()
	records.put_u32(used.size())
	records.put_u32(row.get("scenery",[]).size())
	for slot in used:
		var dim: Array = row.scenery_palette[slot]
		# Keep the original low nibbles and solid bit. Bits 21–24 extend each
		# dimension to six bits. Custom collision is baked into the cell grid.
		var dx := int(dim[0])-1
		var dz := int(dim[1])-1
		var flags := (1<<25) if dim.size()==4 else (int(dim[2])<<20)
		records.put_u32(object_ids[slot] | ((dx&15)<<12) | ((dz&15)<<16) | flags | ((dx>>4)<<21) | ((dz>>4)<<23))
		records.put_float(Scenery.scale_for(object_sizes[slot],dim))
	var order := PackedInt32Array()
	for item in row.get("scenery",[]):
		var slot := Scenery.key(int(item[2]))
		var dim: Array = row.scenery_palette[slot]
		var left := int(item[0]-row.bounds[0])
		var top := int(item[1]-row.bounds[1])
		# Row order lets the renderer skip off-camera bands without reading their instances.
		order.append((top<<16) | (left<<8) | int(used[slot]))
		for wall in Scenery.walls(dim):
			for y in range(top+wall.position.y,top+wall.end.y):
				for x in range(left+wall.position.x,left+wall.end.x):
					var at := 4*(y*w+x)
					cells[at+2] = 1
					cells[at+3] = 0
	order.sort()
	for value in order: records.put_u32(value)
	return records.data_array

# Limit simultaneous draws, not the sum of artwork across unrelated areas.
func _map_cost(row: Dictionary, cells: PackedByteArray, bytes: int) -> void:
	var selected := {5:true} # Water supplies the off-map surface.
	if field_terrain:
		# Battle scenery can use brushes absent from the current field page.
		for id in range(1,1+Project.TERRAIN.length()): selected[id]=true
	for key in field_actions.rides:
		if asset_ids.has("ride:"+key): selected[asset_ids["ride:"+key]]=true
	for key in field_actions.mounts:
		if asset_ids.has("mount:"+key): selected[asset_ids["mount:"+key]]=true
	for slot in ["hero","gear:land","gear:water","hit:physical","hit:special"]:
		if asset_ids.has(slot): selected[asset_ids[slot]]=true
	for event in row.events:
		var actor := "actor:"+str(event.get("actor",""))
		if asset_ids.has(actor): selected[asset_ids[actor]]=true
	for at in range(0,cells.size(),4):
		selected[cells[at]]=true
		if cells[at+1]>=7 and cells[at+1]<=11: selected[cells[at+1]]=true
	for slot in Scenery.used(row): selected[slot] = true
	var geometry := 0
	var textures := 0
	var triangles := 0
	var materials := {}
	for id in selected:
		var cost: Dictionary = field_cost[id]
		geometry += cost.bytes
		if cost.has("material"):
			if not cost.shared: geometry -= cost.tex
			if not materials.has(cost.material):
				materials[cost.material] = true
				textures += cost.tex
				geometry += cost.tex
		else:
			textures += cost.tex
		triangles += cost.tri
	usage.pages += bytes
	usage.maps.append({"name":row.name,"page":bytes,"events":row.events.size()*EVENT_BYTES,"art":geometry,"tex":textures,"tri":triangles,"ids":selected.keys()})

func _party(trainer: Dictionary, ids: Array, alternative: int) -> void:
	_text(trainer.name)
	_text(trainer.before)
	_text(trainer.after)
	_word(trainer.reward)
	_word(trainer.party.size())
	if multi:
		var layout := int(trainer.get("double",false))
		var bag: Array = trainer.get("bag",[])
		if trainer.has("ai") or not bag.is_empty():
			# Old MTEA files store just 0 or 1 here. Keep their layout intact.
			_word(0x10000 | (int(trainer.get("ai",7)) << 1) | layout)
			for i in 4: _word(item_keys.find(bag[i])+1 if i<bag.size() else 0)
		else:
			_word(layout)
	for member in trainer.party:
		_word(alternative if member.id == "counter" else ids.find(member.id))
		_word(member.level)
		if multi: _word(item_keys.find(member.get("held",""))+1)

func _map(row: Dictionary, species: Array, items: Array, trainers: Array, key: String, all_maps: Dictionary) -> bool:
	var w := int(row.bounds[2]-row.bounds[0])
	var h := int(row.bounds[3]-row.bounds[1])
	if w < 1 or h < 1 or w > 256 or h > 256 or row.events.size() > Scenery.MAX_EVENTS or row.get("encounters",[]).size() > 128:
		return _fail(row.name + " exceeds 256 × 256 tiles, 1,024 events or 128 encounter entries.")
	var origin := Vector2(row.bounds[0],row.bounds[1])
	var spawn := Vector2i((Vector2(row.spawn[0],row.spawn[1])-origin).floor())
	_text(row.name)
	_word(w)
	_word(h)
	_word(spawn.x)
	_word(spawn.y)
	var paint: Dictionary = row.get("paint",{})
	if spawn.x < 0 or spawn.y < 0 or spawn.x >= w or spawn.y >= h:
		return _fail(row.name + " has a starting point outside its grid.")
	var cells := PackedByteArray()
	cells.resize(w*h*4)
	for y in h:
		for x in w:
			var code: String = paint.ground[y][x] if paint.has("ground") else "."
			var detail: String = paint.detail[y][x] if paint.has("detail") else "."
			var idx := (y*w+x)*4
			if Brush.Terrain.extra(code):
				cells[idx] = asset_ids[Brush.Terrain.slot(code)]
				code = Brush.Terrain.base(code)
			else:
				cells[idx] = maxi(1,Project.TERRAIN.find(code)+1)
			cells[idx+1] = Brush.TRAVEL.get(detail, Project.TERRAIN.find(detail)+1)
			cells[idx+3] = int(code=="w" and not detail in "trf" and (not paint.has("block") or paint.block[y][x]!="#"))
			cells[idx+2] = int(code == "w" or detail in "trf" or (paint.has("block") and paint.block[y][x]=="#"))
	# Older maps may describe the grass with rectangles rather than detail tiles.
	for rect in row.get("grass",[]):
		for y in range(maxi(0,floori(rect[1]-origin.y)),mini(h,ceili(rect[3]-origin.y))):
			for x in range(maxi(0,floori(rect[0]-origin.x)),mini(w,ceili(rect[2]-origin.x))):
				var at := (y*w+x)*4
				if not cells[at+1] and not cells[at+2]: cells[at+1]=11
	for rect in row.get("barriers",[]):
		for y in range(maxi(0,floori(rect[1]-origin.y)),mini(h,ceili(rect[3]-origin.y))):
			for x in range(maxi(0,floori(rect[0]-origin.x)),mini(w,ceili(rect[2]-origin.x))):
				cells[(y*w+x)*4+2] = 1
				cells[(y*w+x)*4+3] = 0
	var objects := PackedByteArray()
	if object_format:
		var problem := Scenery.validate(row)
		if problem: return _fail(row.name+" • "+problem)
		objects = _objects(row,cells,w)
	var field_issue := field_actions.paint(key,cells,w,h,all_maps)
	if field_issue: return _fail(field_issue)
	if cells[(spawn.y*w+spawn.x)*4+2]:
		return _fail(row.name + " needs a walkable starting tile.")
	if large:
		for pt in destinations.get(key,[]):
			if pt.x<0 or pt.y<0 or pt.x>=w or pt.y>=h: return _fail("Warp outside "+row.name)
			var at: int = (pt.y*w+pt.x)*4
			if cells[at+2] or cells[at+1]>12: return _fail("Blocked warp destination in "+row.name)
		_word(row.events.size())
		_word(row.get("encounters",[]).size())
	var directory := buffer
	if large:
		buffer = StreamPeerBuffer.new()
	buffer.put_data(cells)
	if object_format: buffer.put_data(objects)
	if not large: _word(row.events.size())
	for event in row.events:
		var kind := KINDS.find(event.kind)
		var pos := Vector2i((Vector2(event.at[0],event.at[1])-origin).floor())
		if kind < 0 or pos.x < 0 or pos.y < 0 or pos.x >= w or pos.y >= h:
			return _fail("Check the type and position of " + event.id)
		var ref := 0
		var dest := Vector2i.ZERO
		if event.kind == "warp":
			ref = map_indices[event.map]
			var target: Array = all_maps[event.map].bounds
			dest = Vector2i(floori(event.target[0]-target[0]),floori(event.target[1]-target[1]))
		if event.kind == "trainer":
			ref = trainers.find(event.id)
		if event.kind == "pickup":
			ref = items.find(event.item)
			dest.x = int(event.count)
		if large:
			if cells[(pos.y*w+pos.x)*4+1]>12: return _fail("Move the event off the track in "+row.name)
			directory.put_u32(kind | (ref<<8))
		var sight: Array = event.get("sight",[0,0])
		if not Project.is_integer(event.get("range",0),256) or not Project.is_integer(abs(sight[0]),1) or not Project.is_integer(abs(sight[1]),1) or abs(sight[0])+abs(sight[1])>1:
			return _fail("Use a cardinal sight direction and a range of 0 to 256 for " + event.id)
		var radius := int(event.get("range",0))
		# Reuse the unused sight words. Keep the directory and event ordinals stable.
		if event.kind=="warp" and event.has("zone"):
			var zone: Array = event.zone
			var low := Vector2i((Vector2(zone[0],zone[1])-origin-Vector2(.5,.5)).ceil())
			var high := Vector2i((Vector2(zone[2],zone[3])-origin-Vector2(.5,.5)).ceil())-Vector2i.ONE
			low = low.max(Vector2i.ZERO)
			high = high.min(Vector2i(w-1,h-1))
			if low.x>high.x or low.y>high.y: return _fail("Empty warp area for "+event.id)
			if low!=pos or high!=pos:
				sight = [low.x+256*high.x,low.y+256*high.y]
				radius = 257
		if event.get("proximity",false)==true and event.kind!="warp": radius |= 512
		var layer := ["auto","deck","water","both"].find(event.get("layer","auto"))
		if layer<0 or not event.get("checkpoint",true) is bool: return _fail("Check event layer or checkpoint for "+event.id)
		radius |= layer << 10
		if event.kind=="heal" and not event.get("checkpoint",true): radius |= 4096
		for value in [kind,pos.x,pos.y,ref,dest.x,dest.y,asset_ids.get("actor:"+str(event.get("actor","")),0),sight[0],sight[1],radius]:
			_word(value)
		_text(event.get("name",event.kind.capitalize()))
		_text(event.get("text",""))
	var wild: Array = row.get("encounters",[])
	if not large: _word(wild.size())
	for entry in wild:
		for value in [species.find(entry.id),entry.weight,entry.levels[0],entry.levels[1]]:
			_word(value)
	if field_rules:
		for entry in wild:
			var method:=FieldRules.habitat_code(entry.get("method","grass"))
			if multi:
				method+=4*Profiles.PartySizes.keys().find(entry.get("formation","single"))+16*(species.find(entry.get("guest",""))+1)
			_word(method)
	if large:
		var page := buffer.data_array
		buffer = directory
		_word(page.size())
		if not large.append(page): return _fail(large.error)
		_map_cost(row,cells,page.size())
	return true

func _moves(moves: Dictionary) -> void:
	# Half units keep the chart exact, including dual-type immunities.
	for attack in types:
		_text(battle.types[attack].name)
		for defense in types:
			buffer.put_u8(roundi(battle.chart[attack].get(defense,1.0)*2))
		for pad in ((-types.size())&3):
			buffer.put_u8(0)
	_word(moves.size())
	for move in moves.values():
		_text(move.name)
		if field_rules: _word(FieldRules.SKILLS.keys().find(move.get("skill","normal")))
		for value in [move.power,move.accuracy,move.pp,["physical","special","status"].find(move.category),
				types.find(move.type),move.get("priority",4 if move.get("skill")=="guard" else 0),CONDITIONS.find(move.get("status","")),
				move.get("chance",100),STAGES.find(move.get("stage","")),move.get("change",0),int(move.get("self",false)),
				roundi(move.get("recoil",0.0)*4096.0),roundi(move.get("drain",0.0)*4096.0)]:
			_word(value)
		if extended: _word(int(move.get("contact",false)))
		if multi: Profiles.write(move,_word)
		if ultra_rules: _word(move.get("z_power",0))
		if z_profiles: _word(int(move.get("z_bonus",-1))+1)

func _traits() -> void:
	_word(battle.natures.size())
	for i in battle.natures.size():
		var n: Dictionary = battle.natures[str(i)]
		_text(n.name)
		_word(STAGES.find(n.up))
		_word(STAGES.find(n.down))
	_word(battle.abilities.size())
	for a in battle.abilities.values():
		_text(a.name)
		_word(0 if a.effect=="sun" else Battle.EFFECTS.keys().find(a.effect))
		if ultra_rules: _word(int(a.argument) if a.effect=="sun" else 0)
		match a.effect:
			"stat": _word(STAGES.find(a.argument))
			"status": _word(CONDITIONS.find(a.argument))
			"boost","pinch","immune","resist": _word(types.find(a.argument))
			_: _word(0)
		_word(a.amount)
		if extended: AbilityRules.write(buffer,a.get("rules",[]),types)

# Append evolutions after the maps so every referenced index can be validated by the game.
func _evo_clause(method: int, val, refs: Dictionary) -> void:
	var a := 0
	var b := 0
	match Rules.argument(method):
		"item","move","species","map":
			a = refs[Rules.argument(method)].find(val)
		"type":
			# Card order and the standalone element chart use different indexes.
			a = types.find(val if val is String else Rules.TYPES[int(val)])
		"stat":
			a = int(val[0])
			b = int(val[1])
		"uses":
			a = refs.move.find(val[0])
			b = int(val[1])
		"flag","objective":
			a = refs.event.get(val,-1)
		_:
			a = int(val)
	if a<0:
		error = "Missing reference in an evolution condition."
	_word(method)
	_word(a)
	_word(b)

func _evolutions(species: Dictionary, moves: Dictionary, items: Dictionary, maps: Dictionary) -> bool:
	var refs := {"species":species.keys(),"move":moves.keys(),"item":items.keys(),"map":maps.keys(),"event":{}}
	for id in maps:
		var m: Dictionary = maps[id]
		_word(m.get("weather",0))
		_word(m.get("landmark",0))
		for i in m.events.size():
			var key := str(id)+"/"+str(m.events[i].id)
			refs.event[key] = map_indices[id]*(Scenery.MAX_EVENTS if object_format else 256)+i
	for id in species:
		var mon: Dictionary = species[id]
		var paths: Array = mon.get("evolutions",[])
		if mon.has("evolution") and not mon.has("evolutions"):
			paths = [[4,mon.evolution.level,mon.evolution.id]]
		var issue := Rules.check_evolutions(id,paths,false,species,moves,items,maps,types)
		if issue:
			return _fail(mon.name+" • "+issue)
		_word(mon.get("gender",127))
		_word(mon.get("friendship",70))
		_word(paths.size())
		for path in paths:
			var k := int(path[0])
			if k in Rules.CART_ONLY:
				return _fail(mon.name+" • "+Rules.METHODS[k][0]+" requires a cartridge. Choose an alternative such as Linking Cord in Evolutions.")
			var trigger := 0
			var item := -1
			var any_of := 0
			var tests := [[k,path[1]]]
			if k==48:
				var rule: Array = path[1]
				trigger = int(rule[0])
				if trigger==2: item = refs.item.find(rule[1])
				any_of = int(rule[2])
				tests = rule[3]
			elif k in [8,17,18,47]:
				trigger = 2
				item = refs.item.find(path[1])
			elif k in [40,41,42,44]:
				trigger = 1
			elif k in [45,46]:
				trigger = 3
			for n in [refs.species.find(path[2]),trigger,item,any_of,tests.size()]:
				_word(n)
			for c in tests:
				_evo_clause(int(c[0]),c[1],refs)
	return error.is_empty()

func _animations(data: Dictionary, files: PackedStringArray, defaults: Dictionary) -> bool:
	var groups := {}
	for role in defaults: groups[role] = []
	for path in files:
		var slot := Motion.parse_path(path)
		if not asset_ids.has(slot.art):
			return _fail("Assign a skinned GLB or clear the animation for "+slot.label+".")
		if not groups.has(slot.art): groups[slot.art]=[]
		groups[slot.art].append(path)
	for slot in data.assets:
		if not large and data.assets[slot].get("animated",false):
			if not asset_ids.has(slot): return _fail("Missing partner model for "+slot)
			groups[slot] = []
	_word(groups.size())
	for slot in groups:
		var rig := Rig.new()
		rig.player_defaults = defaults.get(slot,{})
		rig.sun_field = field_actions.sun
		var model := rig.load_model(data.assets[slot],"",slot.begins_with("species:"))
		if large: actor_cost[asset_ids[slot]]=rig.influences.size()
		if model.is_empty() or not rig.write(buffer,model,asset_ids[slot],groups[slot],large):
			return _fail(slot+" • "+rig.error)
	return true

func _validate() -> bool:
	var store := Store.new()
	if not store.is_independent() or not store.validate_active():
		return _fail(store.error if store.error else "Open a standalone project first.")
	return true

func compile_world() -> bool:
	return _validate() and _compile_world(null)

func _compile_world(stream: Large) -> bool:
	large = stream
	usage = {"resident":{},"maps":[],"pages":0,"actors":0,"title":0,"scenery":0,"partners":0,"motion":0,"pcm":0,"ima":0}
	position = 0
	partner_triangles = 0
	partner_texture = 0
	field_cost.clear()
	actor_cost.clear()
	destinations.clear()
	error = ""
	asset_ids.clear()
	world_triangles = 0
	buffer = StreamPeerBuffer.new()
	art = Art.new()
	var cfg := Context.read_table("adventure")
	var data: Dictionary = cfg.standalone
	var profile := Project.profile_issue(data)
	if profile: return _fail(profile)
	var sun_field: bool = data.get("ultra_terrain",false)==true
	field_terrain = sun_field or data.get("ruby_terrain",false)==true
	if field_terrain:
		var issue:=preload("ultra_terrain.gd").verify(data) if sun_field else preload("ruby_terrain.gd").verify(data)
		if issue: return _fail(issue)
	var maps := Context.read_table("maps")
	object_ids.clear()
	object_sizes.clear()
	object_format = false
	for row in maps.values():
		if row.events.size()>256: object_format = true
		for slot in Scenery.used(row):
			if not object_ids.has(slot): object_ids[slot] = object_ids.size()
	object_format = object_format or not object_ids.is_empty()
	if object_format and not large: return _fail("Use either streamed CIA build for scenery or expanded events.")
	var species := Context.read_table("species")
	var moves := Context.read_table("moves")
	var items := Context.read_table("items")
	var trainers := Context.read_table("trainers")
	var field_issue := field_actions.setup(data,species,items,maps)
	if field_issue: return _fail(field_issue)
	if field_actions.sun:
		# Imported Ultra Sun assets use their original colors unless the author opts in.
		for slot in data.assets:
			var binding: Dictionary = data.assets[slot]
			if Project.character_glb(slot,binding.file) and not binding.has("watercolor"):
				binding.watercolor = false
	if species.size()>512 or moves.size()>1024 or items.size()>128 or trainers.size()>512:
		return _fail("Native limits are 512 species, 1,024 moves, 128 items and 512 trainers.")
	map_indices.clear()
	for key in maps: map_indices[key] = map_indices.size()
	battle = Battle.local(cfg,species)
	var clips := Motion.files(Context.root)
	var defaults := {}
	for role in data.assets:
		if role!="hero" and not role.begins_with("gear:") and not role.begins_with("actor:") and not role.begins_with("ride:"): continue
		var ref: Dictionary = data.assets[role]
		if not ref.file.ends_with(".glb") or not ref.get("field_clips",true): continue
		var entry := art.resolve(ref,role)
		if entry.is_empty(): return _fail(role+" • "+art.error)
		var actions: Dictionary
		if role.begins_with("ride:"):
			actions = entry.flight_clips if role=="ride:charizard" else entry.ride_clips
		else:
			actions = Motion.player_defaults(Context.root,ref,entry,role,field_actions.sun)
		if not actions.is_empty(): defaults[role] = actions
	var has_motion: bool = not defaults.is_empty() or not clips.is_empty() or (not large and data.assets.values().any(func(ref): return ref.get("animated",false)))
	audio = preload("audio_bank.gd").new()
	var sound_table := StreamPeerBuffer.new()
	if not audio.open(Context.root) or not audio.compile(sound_table,species,maps,trainers,large!=null and not large.inline_data):
		return _fail(audio.error)
	if large:
		if not large.check_size(audio.bytes): return _fail(large.error)
		_word(Large.MAGIC)
		buffer.put_data(large.token)
		buffer.put_u64(0) # Final length after compiling all streamed data.
		buffer.put_u64(audio.bytes)
		buffer.put_u32(0) # Resident length, finalized after the last index.
		_word(int(not large.inline_data))
		if large.counting:
			large.size = audio.bytes
			usage.pcm = audio.bytes
			for id in audio.order:
				var track: Dictionary = audio.tracks[id]
				usage.ima += AudioCodec.compressed_size(roundi(roundi(track.seconds*24000)/float(track.speed)))
		else:
			for id in audio.order:
				var pcm := audio.samples(audio.tracks[id])
				if pcm.is_empty(): return _fail(audio.error)
				var payload := AudioCodec.compress_ima(pcm) if large.inline_data else pcm
				if payload.is_empty() or not large.append(payload): return _fail(large.error)
		if large.size!=audio.bytes: return _fail("Unexpected audio stream length.")
	item_keys=items.keys()
	Profiles.field_bindings(moves)
	ultra_rules = Battle.is_sun(data)
	multi=ultra_rules or Profiles.advanced(maps,species,trainers,moves,items)
	var signatures := ZMoves.resolve(species,moves) if ultra_rules else {}
	if signatures.has("error"): return _fail(signatures.error)
	z_profiles = ultra_rules and (not signatures.is_empty() or moves.values().any(func(row): return row.has("z_bonus")))
	for a in battle.abilities.values():
		if a.effect=="sun" and not ultra_rules: return _fail("Gen 7 abilities require Ultra Sun battle rules.")
	for item in items.values():
		if not ultra_rules and (item.effect=="orb" or item.get("held")=="memory"):
			return _fail("Memories and Adrenaline Orbs require Ultra Sun battle rules.")
		var crystal_issue := ZMoves.item_issue(item)
		if crystal_issue: return _fail(crystal_issue)
		if item.get("held","")=="z_crystal":
			if not ultra_rules: return _fail("Z-Crystals require an Ultra Sun project.")
			if item.get("z_signature","")!="": z_profiles = true
	field_rules = multi or FieldRules.needs_rules(maps,species,items,moves,data)
	extended = field_rules or has_motion or AbilityRules.extended(battle.abilities,moves)
	if data.get("render_fps",60)==40: _word(FPS40_MAGIC)
	if ultra_rules: _word(ULTRA_MAGIC)
	if z_profiles: _word(Z_MAGIC)
	if ultra_rules: _word(GEN7_MAGIC)
	var ui := preload("ui_art.gd").new()
	if not ui.open_project(Context.root,false) or not ui.compile(buffer): return _fail(ui.error)
	if not ui.edits.is_empty(): _account("UI artwork")
	if object_format: _word(OBJECT_MAGIC)
	# Optional size metadata is independent of battle rules and animation format.
	var surf_paces := species.values().any(func(s): return s.get("surf_pace",0)!=0)
	if surf_paces: _word(0x4345544d)
	var camera_sizes := species.values().any(func(s): return s.get("battle_size",0)!=0)
	if camera_sizes: _word(0x4245544d)
	_word(0x4145544d if multi else 0x3945544d if field_rules else 0x3845544d if has_motion else (0x3745544d if extended else 0x3645544d))
	_word(data.uid.hex_to_int())
	_word(Context.project_id.sha256_text().left(8).hex_to_int())
	_text(cfg.title)
	_text(cfg.players.hero)
	_text(cfg.intro)
	_account("Project and header")
	if not _art(data,species,maps):
		return false
	_account("Artwork and partner index")
	if object_format:
		if not _object_library(data.assets): return false
		_account("Scenery index")
	var starter := species.keys().find(cfg.starters[0])
	if field_actions.sun and (asset_ids.has("gear:land") or asset_ids.has("gear:water")):
		_word(0x3751454d)
		_word(asset_ids.get("gear:land",0))
		_word(asset_ids.get("gear:water",0))
	for value in [asset_ids.get("hero",0),asset_ids.get("cover",0),cfg.funds,starter,map_indices[cfg.home]]:
		_word(value)
	# Keep built-in type numbers fixed for status immunities and evolution.
	types = Battle.TYPES.duplicate()
	for type in battle.types:
		if type not in types: types.append(type)
	_word(types.size())
	_moves(moves)
	_traits()
	var abilities: Array = battle.abilities.keys()
	_word(species.size())
	for id in species:
		var s: Dictionary = species[id]
		if s.learn.size() > 64:
			return _fail("Limit each partner to 64 learned moves.")
		_text(s.name)
		if surf_paces: _word(s.get("surf_pace",0))
		if camera_sizes: _word(s.get("battle_size",0))
		if multi:
			_word(species.keys().find(s.get("mega",""))+1)
			_word(species.keys().find(s.get("song_form",""))+1)
			for key in ["stone","key_stone"]: _word(items.keys().find(s.get(key,""))+1)
			_word(moves.keys().find(s.get("mega_move",""))+1)
			if z_profiles:
				var code: String = s.get("z_signature","")
				_word(int(code))
				if code!="":
					_word(ZMoves.SIGNATURE[code][0])
					_word(signatures[code])
			if ultra_rules:
				_word(s.get("call_rate",0))
				_word(s.get("sos_mode",0))
				for tag in ["sos_ally","sos_rare","ultra_form","ability_form"]:
					var linked: String = s.get(tag,"")
					if linked!="" and not species.has(linked): return _fail("Missing battle link on "+s.name)
					if linked==id and tag.ends_with("_form"): return _fail("Select a different battle form for "+s.name)
					_word(species.keys().find(linked)+1)
			_word(data.get("pokedex",{}).get(id,{}).get("weight",100))
			_word(s.get("egg",[]).size())
			for egg in s.get("egg",[]): _word(moves.keys().find(egg))
		if field_rules:
			_word(s.get("growth",0))
			for stat in ["hp","atk","def","spa","spd","spe"]: _word(s.get("ev",{}).get(stat,0))
			for held in s.get("wild",["","",""]): _word(items.keys().find(held)+1)
			var entry: Dictionary = data.get("pokedex",{}).get(id,{})
			_word(entry.get("number",0))
			_text(entry.get("category",""))
			_text(entry.get("entry",""))
		var labels := PackedStringArray()
		for type in s.types: labels.append(battle.types[type].name)
		_text(" / ".join(labels))
		var nature: String = s.get("nature","0")
		_word(int(nature) if nature else -1)
		_word(s.get("ability_slot",0))
		for field in Battle.SLOTS:
			_word(abilities.find(s.get(field,"")))
		for value in [asset_ids.get("species:"+id,0),s.base.hp,s.base.atk,s.base.def,s.base.spa,s.base.spd,s.base.spe,s.catch_rate,
				types.find(s.types[0]),types.find(s.types[1]) if s.types.size()>1 else -1,
				s["yield"],s.learn.size()]:
			_word(value)
		for move in s.learn:
			_word(move[0])
			_word(moves.keys().find(move[1]))
	_word(items.size())
	for id in items:
		var item: Dictionary = items[id]
		_text(item.name)
		_text(item.description)
		_word(FieldRules.ITEMS.keys().find(item.effect))
		if field_rules: _word(FieldRules.parameter(item))
		if multi: _word(types.find(item.get("element",""))+1)
		if z_profiles: _word(int(item.get("z_signature","")))
		_word(item.price)
		_word(cfg.inventory.get(id,0))
	_word(trainers.size())
	for trainer in trainers.values():
		_party(trainer,species.keys(),(starter+1)%species.size())
	_account("Database and battle rules")
	if large:
		for row in maps.values():
			for ev in row.events:
				if ev.kind!="warp": continue
				if not maps.has(ev.map): return _fail("Missing destination in "+row.name)
				if not destinations.has(ev.map): destinations[ev.map]=[]
				var bounds: Array = maps[ev.map].bounds
				destinations[ev.map].append(Vector2i(floori(ev.target[0]-bounds[0]),floori(ev.target[1]-bounds[1])))
	_word(maps.size())
	var ids := maps.keys()
	for key in ids:
		var row: Dictionary = maps[key]
		Zones.write(buffer,row,map_indices,map_indices[key],map_indices[cfg.home],_text)
		if not _map(row,species.keys(),items.keys(),trainers.keys(),key,maps):
			return false
	_account("Map and event index")
	if not _evolutions(species,moves,items,maps):
		return false
	_account("Evolutions and conditions")
	var before := large.size if large else 0
	if field_rules: _word(int(has_motion))
	if has_motion and not _animations(data,clips,defaults):
		return false
	_account("Trainer action index")
	field_actions.write(buffer,asset_ids,species.keys(),maps.keys())
	_account("Field actions")
	if sound_table.get_size(): buffer.put_data(sound_table.data_array)
	_account("Audio cues")
	if large:
		usage.motion = large.size-before
		usage.bytes = buffer.get_size()
		usage.limit = LIMIT
		usage.data = large.size-audio.bytes
		usage.triangles = partner_triangles
		usage.textures = partner_texture
		usage.peak = 0
		usage.warnings = []
		for i in ids.size():
			var page: Dictionary = usage.maps[i]
			page.number = i+1
			var group := [i]
			for ev in maps[ids[i]].events:
				if ev.kind=="warp" and group.size()<3 and not group.has(map_indices[ev.map]): group.append(map_indices[ev.map])
			page.cache = 0
			for map_id in group: page.cache += usage.maps[map_id].page+usage.maps[map_id].events
			page.weights = 0
			for id in page.ids: page.weights += actor_cost.get(id,0)
			usage.peak = maxi(usage.peak,page.cache)
			if not maps[ids[i]].get("scenery",[]).is_empty() and page.tex+partner_texture>16*1024*1024:
				usage.warnings.append(page.name+" and partners exceed 16 MiB in textures. Use smaller object textures.")
			if page.tri+partner_triangles>100000:
				usage.warnings.append(page.name+" and the seven largest partners exceed 100,000 triangles.")
		if usage.bytes>LIMIT: usage.warnings.append("The resident world exceeds 20 MiB. Shorten text or reduce database records.")
		if large.counting and large.size>Large.LIMIT: usage.warnings.append("The large CIA exceeds 16 GiB of streamed data. Reduce assets or assigned audio.")
		if not large.counting and not usage.warnings.is_empty(): return _fail(usage.warnings[0])
		buffer.seek(12)
		buffer.put_u64(large.size)
		buffer.seek(28)
		buffer.put_u32(usage.bytes)
		buffer.seek(usage.bytes)
		return error.is_empty()
	if buffer.get_size() > LIMIT:
		return _fail("The unpaged world exceeds 20 MiB. Use the standalone CIA builder to stream it.")
	return error.is_empty()

func _package(folder: String, target: String, big: bool, report: Callable) -> bool:
	var tools_dir := HomeMenu.tools_dir()
	var elf := tools_dir.path_join("mte.elf")
	var maker := tools_dir.path_join("makerom.exe" if OS.has_feature("windows") else "makerom")
	if not FileAccess.file_exists(elf) or not FileAccess.file_exists(maker):
		return _fail("Install the complete editor with ctr/mte.elf and makerom.")
	var cfg := Context.read_table("adventure")
	var data: Dictionary = cfg.standalone
	var store := Store.new()
	var home := HomeMenu.new()
	var library := preload("audio_bank.gd").new()
	if not library.open(Context.root): return _fail(library.error)
	if report.is_valid(): report.call("Preparing HOME Menu banner and icons")
	if not home.stage(folder,cfg,Art.new(),library): return _fail(home.error)
	var root := folder.path_join("content")
	var rsf := RSF % [data.uid,Project.product(data.uid),data.uid]
	if not store._write(folder.path_join("title.rsf"),rsf.to_utf8_buffer()):
		return _fail("Could not stage the application settings.")
	var stream := Large.new()
	stream.inline_data = not big
	if not stream.begin(folder,maker,report): return _fail(stream.error)
	if not _compile_world(stream): return false
	if not store._write(root.path_join("world.bin"),buffer.data_array):
		return _fail("Could not stage the native project.")
	if not big and not large.attach(root.path_join("world.bin")):
		return _fail(large.error)
	var result := folder.path_join("game.cia")
	var log := []
	var args := ["-f","cia","-target","t","-elf",elf,"-rsf",folder.path_join("title.rsf"),"-DASSETS="+root,"-icon",folder.path_join("icon.smdh"),"-banner",folder.path_join("banner.bnr"),"-desc","app:4","-o",result]
	if big and not large.finish(args): return _fail(large.error)
	var rc := OS.execute(maker,args,log,true)
	if rc != 0 or not FileAccess.file_exists(result):
		return _fail("makerom failed (%d). %s" % [rc,"\n".join(log).right(480)])
	if big and not large.parts.is_empty():
		var joined := folder.path_join("large.cia")
		if not large.assemble(result,joined,Project.title_id(data.uid).hex_to_int()): return _fail(large.error)
		result = joined
	var file := FileAccess.open(result,FileAccess.READ)
	if not file or file.get_length() < 0x4000 or file.get_32() != 0x2020:
		return _fail("Invalid CIA container.")
	file.seek(8)
	var cert := file.get_32()
	var ticket := file.get_32()
	var tmd := file.get_32()
	var content := 0x2040 + ((cert+63)&~63) + ((ticket+63)&~63) + ((tmd+63)&~63)
	if content+512 > file.get_length():
		return _fail("Incomplete CIA container.")
	file.seek(content+0x100)
	if file.get_buffer(4).get_string_from_ascii() != "NCCH":
		return _fail("No native application in the CIA.")
	file.seek(content+0x118)
	if file.get_64() != Project.title_id(data.uid).hex_to_int():
		return _fail("The packaged application ID differs from the project ID.")
	file.seek(content+0x150)
	if file.get_buffer(10).get_string_from_ascii() != Project.product(data.uid):
		return _fail("The packaged product code differs from the project.")
	if not home.verify(file,content,folder): return _fail(home.error)
	if not preload("native_program.gd").verify(file,content,elf):
		return _fail("The packaged program differs from the standalone ARM runtime. Reinstall the editor and rebuild.")
	file.close()
	digest = FileAccess.get_sha256(result)
	if digest.is_empty() or FileAccess.file_exists(target) or DirAccess.dir_exists_absolute(target) or DirAccess.rename_absolute(result,target) != OK:
		return _fail("Could not finalize output. Choose a new, writable destination.")
	return true

func build(path: String, big := false, report := Callable()) -> bool:
	digest = ""
	error = ""
	large = null
	var target := ProjectSettings.globalize_path(path).simplify_path()
	if not target.is_absolute_path() or target.get_extension().to_lower() != "cia" or FileAccess.file_exists(target) or DirAccess.dir_exists_absolute(target):
		return _fail("Choose a new .cia file. Existing files are never replaced.")
	if not _validate(): return false
	var folder := target + ".build-" + Crypto.new().generate_random_bytes(12).hex_encode()
	if DirAccess.make_dir_absolute(folder) != OK:
		return _fail("Cannot create the temporary build folder.")
	var ok := _package(folder,target,big,report)
	if large and large.file: large.file.close()
	Store.new()._clean(folder)
	return ok
