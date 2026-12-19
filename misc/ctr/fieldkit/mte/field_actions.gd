extends RefCounted
## Stable order shared with standalone/field_access.h. A missing item stays
## locked, even if the map allows the action. "allow" is an explicit bypass.
const RULES := {"surf":"balance_badge","fly":"feather_badge","cut":"stone_badge","rock_smash":"dynamo_badge",
	"strength":"heat_badge","waterfall":"rain_badge","dive":"mind_badge","mach_bike":"mach_bike",
	"acro_bike":"acro_bike","old_rod":"old_rod","good_rod":"good_rod","super_rod":"super_rod","escape_rope":"escape_rope"}
const OBJECTS := ["cut","rock_smash","strength","waterfall","dive","surface","bridge_ew","bridge_ns"]
const MAGIC := 0x3141464d
const Context = preload("context.gd")
var rules := PackedInt32Array()
var mounts := {}
var pages := {}
var submerged := {}
var options := preload("field_defaults.gd").new()

func setup(data: Dictionary, species: Dictionary, items: Dictionary, maps: Dictionary) -> String:
	rules.clear()
	pages.clear()
	mounts.clear()
	submerged.clear()
	var script = data.get("field",{})
	if not script is Dictionary: return "Field settings must be an object."
	for section in script:
		if not section in ["rules","mounts","maps","defaults","zones"] or not script[section] is Dictionary: return "Unknown or invalid field section "+str(section)
	var custom: Dictionary = script.get("rules",{})
	for name in custom:
		if not RULES.has(name): return "Unknown field rule "+str(name)
	for name in RULES:
		var key = custom.get(name,RULES[name])
		var code := items.keys().find(key)+1
		if custom.has(name):
			if key=="allow": code = -1
			elif key=="deny": code = 0
			elif key is String and key.begins_with("won/"):
				var winner := Context.read_table("trainers").keys().find(key.substr(4))
				if winner<0 or name=="escape_rope": return "Check the trainer unlock for "+name
				code = 256+winner
			elif not code: return "Unknown item for "+name
		rules.append(code)
	var seats: Dictionary = script.get("mounts",{})
	for key in seats:
		if not species.has(key) or not seats[key] is Dictionary: return "Check Surf mount "+str(key)
	for key in species:
		var slot := "mount:"+str(key)
		var number := int(data.get("pokedex",{}).get(key,{}).get("number",0))
		var kind := [0,382,319,320].find(number)
		# Canonical project keys are independent of a regional dex order.
		kind = {"kyogre":1,"sharpedo":2,"wailmer":3}.get(key,maxi(0,kind))
		if not seats.has(key) and not data.assets.has(slot) and not kind: continue
		var seat: Dictionary = seats.get(key,{})
		var style := ["generic","kyogre","sharpedo","wailmer","custom"].find(seat.get("pose","custom" if not kind and data.assets.has(slot) else ["generic","kyogre","sharpedo","wailmer"][kind]))
		var fish = seat.get("fish",kind!=2)
		var height = seat.get("seat",[0.16,0.47,0.49,0.60,0.50][maxi(0,style)])
		var size = seat.get("size",[1.0,2.8,1.55,1.65,1.6][maxi(0,style)])
		if style<0 or not fish is bool or typeof(height) not in [TYPE_INT,TYPE_FLOAT] or height<0 or height>4 or typeof(size) not in [TYPE_INT,TYPE_FLOAT] or size<0.1 or size>6:
			return "Check pose, fish, seat and size for "+key
		mounts[key] = [style,int(fish),roundi(height*1000),roundi(size*1000)]
	for key in script.get("maps",{}):
		var rows = script.maps[key]
		if not maps.has(key) or not rows is Array or rows.size()>128: return "Check field actions for map "+str(key)
		pages[key] = []
		for row in rows:
			if not row is Array or row.size()<3: return "Incomplete field object on "+key
			var kind := OBJECTS.find(row[0])
			var puzzle: bool = kind==1 and row.size()==4 and row[3]=="puzzle"
			if puzzle: row = row.slice(0,3)
			if kind<0 or row.size() != [3,3,3,4,6,6,4,4][kind]: return "Check field object "+str(row)
			for i in range(1,row.size()):
				if i==3 and kind in [4,5]:
					if not maps.has(row[i]): return "Unknown Dive destination on "+key
					continue
				if typeof(row[i]) not in [TYPE_INT,TYPE_FLOAT] or row[i]!=int(row[i]) or row[i]<0 or row[i]>255: return "Use local tile coordinates on "+key
			var entry := [kind,int(row[1]),int(row[2]),int(puzzle),0,0]
			if kind in [4,5]:
				entry[3] = maps.keys().find(row[3])
				entry[4] = int(row[4])
				entry[5] = int(row[5])
				if kind==4: submerged[row[3]] = true
				else: submerged[key] = true
			elif row.size()==4:
				entry[3] = int(row[3])
			pages[key].append(entry)
	return options.setup(script,items,maps,submerged)

func paint(key: String, cells: PackedByteArray, w: int, h: int, maps: Dictionary) -> String:
	var used := {}
	for row in pages.get(key,[]):
		var kind: int = row[0]
		var length: int = row[3] if kind>=6 else (row[2]-row[3]+1 if kind==3 else 1)
		if length<1 or (kind==3 and length<2): return "Check bridge length or waterfall top on "+key
		for i in length:
			var x: int = row[1]+(i if kind==6 else 0)
			var y: int = row[2]+(i if kind==7 else -i if kind==3 else 0)
			var at := (y*w+x)*4
			if x>=w or y>=h or used.has(at) or cells[at+1]>=12: return "Field object overlaps or leaves "+key
			used[at] = true
			if kind>=3 and cells[at+3]!=1: return "Paint open water below "+str(OBJECTS[kind])+" on "+key
			if kind<3 and cells[at+2]: return "Use clear ground below "+str(OBJECTS[kind])+" on "+key
			if kind>=6:
				cells[at+3] = kind-4
				cells[at+2] = 0
	for source in pages:
		for row in pages[source]:
			if row[0] in [4,5] and maps.keys()[row[3]]==key:
				if row[4]>=w or row[5]>=h or cells[(row[5]*w+row[4])*4+3]!=1: return "Dive needs a water landing on "+key
				if row[0]==4 and not options.return_path(key,cells,w,h,row[4],row[5],pages.get(key,[]),maps):
					return "No reachable surface or exit from Dive landing on "+key
	return options.paint(key,cells,w,h,submerged.has(key))

func write(buffer: StreamPeerBuffer, ids: Dictionary, species: Array, maps: Array) -> void:
	if pages.is_empty() and mounts.is_empty() and rules.count(0)==rules.size() and options.empty(): return
	buffer.put_u32(MAGIC)
	for value in rules: buffer.put_32(value)
	buffer.put_u32(mounts.size())
	for key in mounts:
		buffer.put_u32(species.find(key))
		buffer.put_u32(ids.get("mount:"+key,0))
		for value in mounts[key]: buffer.put_u32(value)
	var regions := pages.keys()
	for key in submerged:
		if key not in regions: regions.append(key)
	buffer.put_u32(regions.size())
	for key in regions:
		buffer.put_u32(maps.find(key))
		buffer.put_u32(int(submerged.has(key)))
		var objects: Array = pages.get(key,[]).filter(func(row): return row[0]<6)
		buffer.put_u32(objects.size())
		for row in objects:
			for value in row: buffer.put_u32(value)
	options.write(buffer,maps)
