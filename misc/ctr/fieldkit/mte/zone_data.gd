extends RefCounted
## Logical places group physical maps. Never change table order or reuse an
## existing event index when adding doors (party saves refer to both).
const Rules = preload("pokemon_rules.gd")
const Document = preload("res://addons/map_painter/document.gd")
const Brush = preload("res://addons/map_painter/brush.gd")
const LIGHT := ["Daylight","Sunset","Moonlight","Cavern","Warm interior"]
const CAMERA := ["Standard","Close","High","Overhead"]
const BATTLE := ["Meadow","Beach","Cavern","Indoor","Snowfield"]
const ACTION := ["None","Show message","Heal party","Heal and show message"]
const DEFAULT := {"group":"","indoor":false,"light":0,"camera":0,"battle":0,"cycle":true,"surf":true,
	"run":true,"fly":false,"landing":false,"escape":false,"return_map":"","x":50,"y":50,
	"entry":0,"exit":0,"entry_text":"","exit_text":"","rate":20}
const LIMITS := {"x":100,"y":100,"entry":3,"exit":3,"rate":100,"light":4,"camera":3,"battle":4}
const FLAGS := ["indoor","cycle","surf","run","fly","landing","escape"]

static func properties(row: Dictionary, index: int) -> Dictionary:
	var settings := DEFAULT.duplicate()
	settings.x = 8+(index%8)*12
	settings.y = 8+(index/8)*12
	settings.merge(row.get("world",{}),true)
	return settings

static func validate(value, maps: Dictionary) -> String:
	if not value is Dictionary:
		return "Invalid map properties."
	for key in value:
		if not DEFAULT.has(key):
			return "Unknown map property "+key
		var v = value[key]
		if key in LIMITS:
			if not Rules.whole(v,0,LIMITS[key]):
				return "Check "+key+" in Map Properties."
		elif key in FLAGS:
			if not v is bool:
				return "Invalid permission "+key
		elif not v is String or v.length()>(240 if key.ends_with("_text") else 63):
			return "Check the text for "+key
	if value.get("return_map","") and not maps.has(value.return_map):
		return "Select an existing Escape Rope destination."
	for key in ["entry","exit"]:
		if int(value.get(key,0))%2 and value.get(key+"_text","").strip_edges().is_empty():
			return "Enter a message for the "+key+" event."
	return ""

static func write(out: StreamPeerBuffer, row: Dictionary, maps: Array, index: int, home: int, put_text: Callable) -> void:
	var p := properties(row,index)
	var flags := 0
	for i in FLAGS.size():
		if p[FLAGS[i]]:
			flags |= 1<<i
	for n in [flags,p.light,p.camera,p.battle,p.x,p.y,p.rate,p.entry,p.exit,maps.find(p.return_map) if p.return_map else home]:
		out.put_u32(int(n))
	for key in ["group","entry_text","exit_text"]:
		put_text.call(p[key])

static func create(maps: Dictionary, title: String, width: int, height: int, group: String, indoor: bool) -> String:
	if maps.size()>=64 or title.strip_edges().is_empty() or title.length()>63 or width<4 or height<4 or width>256 or height>256:
		return ""
	var n := 1
	while maps.has("zone_"+str(n)):
		n += 1
	var id := "zone_"+str(n)
	var row := Brush.make_map(title.strip_edges(),width,height,0,[])
	row.world = {"group":group,"indoor":indoor,"cycle":not indoor,"surf":not indoor,"light":4 if indoor else 0,"battle":3 if indoor else 0}
	if indoor:
		row.paint = {"ground":[]}
		for y in height:
			row.paint.ground.append("c".repeat(width))
	maps[id] = row
	return id

static func connect_pair(maps: Dictionary, a: String, ap: Vector2i, b: String, bp: Vector2i) -> String:
	if not maps.has(a) or not maps.has(b) or a==b:
		return "Choose two different maps."
	var doors := []
	for pair in [[a,ap],[b,bp]]:
		var row: Dictionary = maps[pair[0]]
		if row.events.size()>=256:
			return "No free events on "+row.name
		var tile := Vector2(pair[1])+Vector2(row.bounds[0],row.bounds[1])
		var at := tile+Vector2(0.5,0.5)
		if not Document.free_at(row,at) or not Document.free_at(row,at+Vector2.DOWN):
			return "Choose a clear tile with space below it on "+row.name
		var ids := {}
		for e in row.events:
			ids[e.id] = true
			if Vector2(e.at[0],e.at[1]).floor() in [tile,tile+Vector2.DOWN]:
				return "An event already uses that door or approach on "+row.name
		var n := 1
		while ids.has("door_"+str(n)):
			n += 1
		doors.append({"kind":"warp","id":"door_"+str(n),"at":[at.x,at.y],"zone":[tile.x,tile.y,tile.x+1,tile.y+1]})
	for i in 2:
		var dest: Array = doors[1-i].at
		doors[i].target = [dest[0],dest[1]+1]
		doors[i].map = b if i==0 else a
		doors[i].name = maps[doors[i].map].name
	maps[a].events.append(doors[0])
	maps[b].events.append(doors[1])
	return ""
