extends RefCounted
## Logical places group physical maps. Never change table order or reuse an
## existing event index when adding doors (party saves refer to both).
const Rules = preload("pokemon_rules.gd")
const Document = preload("res://addons/map_painter/document.gd")
const Brush = preload("res://addons/map_painter/brush.gd")
const Rooms = preload("res://addons/map_painter/room_plan.gd")
const MAX_MAPS := 4096
const PAGE_SIZE := 64
const LIGHT := ["Daylight","Sunset","Moonlight","Cavern","Warm interior"]
const CAMERA := ["Standard","Close","High","Overhead"]
const BATTLE := ["Meadow","Beach","Cavern","Indoor","Snowfield"]
const ACTION := ["None","Show message","Heal party","Heal and show message"]
# Wire order matches curves[] in standalone/encounters.h.
const CURVES := [
	"Grass  ·  +3 every step, max 13%, 2 safe steps",
	"Deep grass  ·  +3 every step, max 13%, 1 safe step",
	"Cave  ·  +2 every 18 steps, max 7%, 8 safe steps",
	"Trail  ·  +2 every 10 steps, max 11%, 4 safe steps",
	"Surf  ·  +1 every 12 steps, max 7%, 3 safe steps"
]
const DEFAULT := {"group":"","indoor":false,"light":0,"camera":0,"battle":0,"cycle":true,"surf":true,
	"run":true,"fly":false,"landing":false,"escape":false,"return_map":"","x":50,"y":50,
	"entry":0,"exit":0,"entry_text":"","exit_text":"","rate":20,
	"adaptive":false,"grass_curve":0,"cave_curve":2,"surf_curve":4,"horde_rate":10}
const LIMITS := {"x":100,"y":100,"entry":3,"exit":3,"rate":100,"horde_rate":100,
	"grass_curve":4,"cave_curve":4,"surf_curve":4,"light":4,"camera":3,"battle":4}
const FLAGS := ["indoor","cycle","surf","run","fly","landing","escape"]

static func properties(row: Dictionary, index: int) -> Dictionary:
	var settings := DEFAULT.duplicate()
	settings.x = 8+(index%8)*12
	settings.y = 8+((index%PAGE_SIZE)/8)*12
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
		elif key in FLAGS or key=="adaptive":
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

# The fixed-rate encoding remains 0..100. Adaptive maps set bit 7, use
# the low seven bits for mixed land hordes and three bits per curve.
static func encounter_word(p: Dictionary) -> int:
	if not p.adaptive: return int(p.rate)
	return 128 | int(p.horde_rate) | (int(p.grass_curve)<<8) | (int(p.cave_curve)<<11) | (int(p.surf_curve)<<14)

static func write(out: StreamPeerBuffer, row: Dictionary, indices: Dictionary, index: int, home: int, put_text: Callable) -> void:
	var p := properties(row,index)
	var flags := 0
	for i in FLAGS.size():
		if p[FLAGS[i]]:
			flags |= 1<<i
	for n in [flags,p.light,p.camera,p.battle,p.x,p.y,encounter_word(p),p.entry,p.exit,indices[p.return_map] if p.return_map else home]:
		out.put_u32(int(n))
	for key in ["group","entry_text","exit_text"]:
		put_text.call(p[key])

static func set_environment(row: Dictionary, mode: int) -> void:
	if mode==0: return
	var cave := mode==2
	row.world.merge({"indoor":true,"cycle":false,"surf":cave,"light":3 if cave else 4,
		"escape":cave,"battle":2 if cave else 3},true)
	var dims := Brush.bounds(row).size
	row.rooms = Rooms.make(dims,mode)
	row.paint = {"ground":[]}
	for y in dims.y: row.paint.ground.append("c".repeat(dims.x))

static func create(maps: Dictionary, title: String, width: int, height: int, group: String, indoor: bool, environment := 0) -> String:
	if maps.size()>=MAX_MAPS or title.strip_edges().is_empty() or title.length()>63 or width<4 or height<4 or width>256 or height>256:
		return ""
	var n := 1
	while maps.has("zone_"+str(n)):
		n += 1
	var id := "zone_"+str(n)
	var row := Brush.make_map(title.strip_edges(),width,height,0,[])
	row.world = {"adaptive":true,"group":group,"indoor":indoor,"cycle":not indoor,"surf":not indoor,"light":4 if indoor else 0,"battle":3 if indoor else 0}
	set_environment(row,environment if environment else int(indoor))
	maps[id] = row
	return id

static func connect_pair(maps: Dictionary, a: String, ap: Vector2i, b: String, bp: Vector2i) -> String:
	if not maps.has(a) or not maps.has(b) or a==b:
		return "Choose two different maps."
	var doors := []
	for pair in [[a,ap],[b,bp]]:
		var row: Dictionary = maps[pair[0]]
		if row.events.size()>=Document.Scenery.MAX_EVENTS:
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
