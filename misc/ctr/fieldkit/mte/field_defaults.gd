extends RefCounted
## Optional data following MFA1. Bit positions match standalone/field_defaults.h.
const FLAGS := ["protect_hms","switch","blackout","repel_prompt","scent_fallback","spontaneous","mobile","surface_rescue"]
const BADGES := ["stone_badge","knuckle_badge","dynamo_badge","heat_badge","balance_badge","feather_badge","mind_badge","rain_badge"]
const Context = preload("context.gd")
# Project IDs in draw order. A missing item occupies its original slot.
const ROCK_IDS := ["star_piece","heart_scale","soft_sand","hard_stone","ether","revive","max_ether","pearl","max_revive","big_pearl","normal_gem","old_amber","dome_fossil","armor_fossil","plume_fossil"]
const REGULAR := [18,37,41,75,80,100,101,106,130]
const FOSSILS := [189,201,204,465,466,508,509,512,514]
var rewards := PackedInt32Array()
var mask := 0
var gates := PackedInt32Array()
var zones := {}
var encoded := {}
var visited := {}
var underwater := {}

func gate(key, items: Dictionary) -> int:
	if key=="allow": return -1
	if key=="deny": return 0
	if key is String and key.begins_with("won/"):
		var trainer := Context.read_table("trainers").keys().find(key.substr(4))
		if trainer>=0: return 256+trainer
	return items.keys().find(key)+1 if items.has(key) else -2

func setup(script: Dictionary, items: Dictionary, maps: Dictionary, submerged: Dictionary) -> String:
	var defaults: Dictionary = script.get("defaults",{})
	zones = script.get("zones",{})
	mask = 0
	rewards.clear()
	for id in ROCK_IDS: rewards.append(items.keys().find(id))
	gates.clear()
	encoded.clear()
	visited.clear()
	underwater = submerged
	for k in defaults:
		if k in FLAGS:
			if not defaults[k] is bool: return "Expected a boolean for "+k
			if not defaults[k]: mask |= 1<<FLAGS.find(k)
		elif k not in ["exp_share","detector","mobile_gate","badges"]: return "Unknown field default "+str(k)
	var badges = defaults.get("badges",BADGES)
	if not badges is Array or badges.size()>8: return "Use at most eight badge conditions."
	var keys: Array = [defaults.get("exp_share","exp_share" if items.has("exp_share") else "deny"),defaults.get("detector","dexnav" if items.has("dexnav") else "allow"),defaults.get("mobile_gate","balance_badge" if items.has("balance_badge") else "allow")]
	for i in 8:
		keys.append(badges[i] if i<badges.size() and (defaults.has("badges") or items.has(badges[i])) else "deny")
	for key in keys:
		var value := gate(key,items)
		if value < -1: return "Unknown field condition "+str(key)
		gates.append(value)
	for key in zones:
		var z = zones[key]
		if not maps.has(key) or not z is Dictionary: return "Check field zone "+str(key)
		for k in z:
			match k:
				"dark","scripted_exit","set","no_blackout":
					if not z[k] is bool: return "Expected a boolean for "+k
				"rock_chance","item_chance","hidden_chance":
					if typeof(z[k]) not in [TYPE_INT,TYPE_FLOAT] or z[k]!=int(z[k]) or z[k]<0 or z[k]>100: return "Check percent for "+k
				"rock_table","rock_zone":
					var limit := 2 if k=="rock_table" else 535
					if typeof(z[k]) not in [TYPE_INT,TYPE_FLOAT] or z[k]!=int(z[k]) or z[k]<0 or z[k]>limit: return "Check "+k
				"seaweed","sand","rock_items":
					if not z[k] is Array: return "Expected an array for "+k
				_: return "Unknown field zone option "+str(k)
		var drops: Array = z.get("rock_items",[])
		if drops.size()>128: return "Use up to 128 Rock Smash item entries."
		var bits := int(z.get("dark",false)) | (int(z.get("set",false))<<1) | (int(z.get("no_blackout",false))<<2)
		if z.has("rock_table") and z.has("rock_zone"): return "Choose either rock_table or rock_zone."
		var table := int(z.get("rock_table",1))
		if z.has("rock_zone"):
			var source := int(z.rock_zone)
			table = 2 if source in FOSSILS else int(source in REGULAR)
		if z.has("rock_chance") or z.has("item_chance"): bits |= 8
		if z.has("hidden_chance"): bits |= 16
		if table==2: bits |= 32
		if table==0: bits |= 64
		if z.has("rock_items"): bits |= 128
		var words := PackedInt32Array([bits,z.get("rock_chance",30),z.get("item_chance",20),z.get("hidden_chance",50),drops.size()])
		for id in drops:
			if not items.has(id): return "Unknown Rock Smash item "+str(id)
			words.append(items.keys().find(id))
		encoded[key]=words
	for key in submerged:
		if not maps[key].get("world",{}).get("surf",true): return "Enable Surf on underwater map "+key
	return ""

func empty() -> bool:
	return mask==0 and rewards.count(-1)==rewards.size() and encoded.is_empty() and gates==PackedInt32Array([0,-1,-1,0,0,0,0,0,0,0,0])

func write(buffer: StreamPeerBuffer, maps: Array) -> void:
	if empty(): return
	buffer.put_u32(0x3341464d)
	buffer.put_u32(mask)
	for value in gates: buffer.put_32(value)
	for value in rewards: buffer.put_32(value)
	buffer.put_u32(encoded.size())
	for key in encoded:
		buffer.put_u32(maps.find(key))
		for value in encoded[key]: buffer.put_u32(value)

func paint(key: String,cells: PackedByteArray,w: int,h: int,submerged: bool) -> String:
	for kind in ["seaweed","sand"]:
		for point in zones.get(key,{}).get(kind,[]):
			if not point is Array or point.size()!=2: return "Use local tile coordinates for "+kind
			for i in 2:
				if typeof(point[i]) not in [TYPE_INT,TYPE_FLOAT] or point[i]!=int(point[i]) or point[i]<0 or point[i]>=[w,h][i]: return "Invalid "+kind+" location on "+key
			var at := 4*(int(point[1])*w+int(point[0]))
			var water: bool = kind=="seaweed"
			if cells[at+1] or (water and (not submerged or cells[at+3]!=1)) or (not water and (cells[at+2] or cells[at+3])): return "Check "+kind+" terrain on "+key
			cells[at+1] = 11 if water else 12
	return ""

# Follow the connected water component. A different authored exit is valid.
func return_path(key: String,cells: PackedByteArray,w: int,h: int,x: int,y: int,objects: Array,maps: Dictionary) -> bool:
	if zones.get(key,{}).get("scripted_exit",false): return true
	var start := y*w+x
	if visited.has(start) and visited.get("map")==key: return true
	if visited.get("map")!=key: visited={"map":key}
	var exits := {}
	var blocked := {}
	for obj in objects:
		if obj[0]==5 and not underwater.has(maps.keys()[obj[3]]): exits[obj[2]*w+obj[1]]=true
		if obj[0]==3:
			for j in range(obj[3]+1,obj[2]): blocked[j*w+obj[1]]=true
	var row: Dictionary = maps[key]
	for event in row.get("events",[]):
		var layer = event.get("layer","auto")
		var tile := floori(event.at[1]-row.bounds[1])*w+floori(event.at[0]-row.bounds[0])
		if tile<0 or tile>=w*h or layer=="deck" or (layer=="auto" and cells[4*tile+3]>1): continue
		if event.kind!="warp":
			blocked[tile]=true
		elif not underwater.has(event.map):
			if not event.has("zone"):
				exits[tile]=true
				continue
			# Warp rectangles use the same tile centers as the map compiler.
			var z: Array = event.zone
			for yy in range(maxi(0,ceili(z[1]-row.bounds[1]-0.5)),mini(h,ceili(z[3]-row.bounds[1]-0.5))):
				for xx in range(maxi(0,ceili(z[0]-row.bounds[0]-0.5)),mini(w,ceili(z[2]-row.bounds[0]-0.5))):
					exits[yy*w+xx]=true
	if blocked.has(start): return false
	var queue := PackedInt32Array([start])
	var n := 0
	visited[start]=true
	var reachable := false
	while n<queue.size():
		var i := queue[n]
		n+=1
		if exits.has(i): reachable=true
		for j in [i-1,i+1,i-w,i+w]:
			if j<0 or j>=w*h or visited.has(j) or blocked.has(j): continue
			if abs(j%w-i%w)+abs(floori(float(j)/w)-floori(float(i)/w))!=1: continue
			# Deck direction restricts walking on top. Underneath, water connects.
			if not cells[4*j+3]: continue
			queue.append(j)
			visited[j]=true
	if not reachable: visited.clear()
	return reachable
