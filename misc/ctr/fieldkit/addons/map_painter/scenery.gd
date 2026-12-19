@tool
extends RefCounted
## Stable project keys survive palette edits. A placed object is [world x, world z, project ID].
## Each map stores its footprint and collision so map-only tools can check doors offline.
const MAX_MODELS := 4096
const MAX_PALETTE := 256
const MAX_EVENTS := 1024
const MAX_SIDE := 16

static func key(id: int) -> String:
	return "prop:%04d" % id

static func valid_key(slot: String) -> bool:
	if slot.length()!=9 or not slot.begins_with("prop:"): return false
	var id := slot.right(4).to_int()
	return id>=0 and id<MAX_MODELS and slot==key(id)

static func whole(value, minimum: int, maximum: int) -> bool:
	return (value is int or value is float) and value>=minimum and value<=maximum and floor(value)==value

static func valid_size(dim) -> bool:
	return dim is Array and dim.size()==3 and whole(dim[0],1,MAX_SIDE) and whole(dim[1],1,MAX_SIDE) and dim[2] is bool

static func catalog(assets: Dictionary) -> Dictionary:
	var result := {}
	for slot in assets:
		if valid_key(slot): result[slot] = assets[slot]
	return result

# Assign a whole import atomically, reusing existing IDs on repeated imports.
static func add(assets: Dictionary, path: String, entries: Array, selected := -1) -> String:
	var seen := {}
	for slot in assets:
		if valid_key(slot) and assets[slot].file==path:
			seen[int(assets[slot].get("brush",0))] = true
	var staged := {}
	var next := 0
	for i in entries.size():
		var entry: Dictionary = entries[i]
		if selected>=0 and selected!=i: continue
		if selected<0 and entry.get("role",0) not in [0,7]: continue
		if seen.has(i): continue
		while next<MAX_MODELS and assets.has(key(next)): next += 1
		if next>=MAX_MODELS: return "This import exceeds 4,096 project objects. No models were added."
		var dims := [1,1,true]
		if entry.has("role"): dims = [int(entry.size.x),int(entry.size.z),entry.solid]
		var ref := {"file":path,"label":entry.name,"footprint":dims}
		if path.ends_with(".mtetiles"): ref.brush = i
		staged[key(next)] = ref
		next += 1
	if staged.is_empty():
		return "Already in the object library." if seen else "No object brushes found. Select a brush and add it individually."
	assets.merge(staged)
	return "Added %d objects. Save settings, then choose Objects in Maps & terrain." % staged.size()

static func rect(item: Array, dim: Array) -> Rect2i:
	return Rect2i(int(item[0]),int(item[1]),int(dim[0]),int(dim[1]))

static func hit(row: Dictionary, pos: Vector2i, solid_only := false) -> int:
	for i in row.get("scenery",[]).size():
		var item: Array = row.scenery[i]
		var dim: Array = row.scenery_palette[key(int(item[2]))]
		if (not solid_only or dim[2]) and rect(item,dim).has_point(pos): return i
	return -1

static func protected_cells(row: Dictionary) -> Dictionary:
	var result := {}
	for e in row.events:
		result[Vector2i(floori(e.at[0]),floori(e.at[1]))] = true
	result[Vector2i(floori(row.spawn[0]),floori(row.spawn[1]))] = true
	return result

static func check_area(row: Dictionary, box: Rect2i, solid: bool, occupied: Dictionary, avoid: Dictionary) -> String:
	if box.position.x<row.bounds[0] or box.position.y<row.bounds[1] or box.end.x>row.bounds[2] or box.end.y>row.bounds[3]:
		return "Keep the full object footprint inside the map."
	var detail: Array = row.get("paint",{}).get("detail",[])
	for y in range(box.position.y,box.end.y):
		for x in range(box.position.x,box.end.x):
			var p := Vector2i(x,y)
			if occupied.has(p): return "Object footprints overlap at %s." % p
			if solid and avoid.has(p): return "Keep solid objects clear of events and the spawn at %s." % p
			if solid and detail and detail[y-int(row.bounds[1])][x-int(row.bounds[0])] in "^v<>|-":
				return "Keep solid objects off bike tracks at %s." % p
			occupied[p] = true
	return ""

static func stamp(row: Dictionary, slot: String, pos: Vector2i) -> String:
	if not row.get("scenery_palette",{}).has(slot): return "Choose a model in the map palette."
	var dim: Array = row.scenery_palette[slot]
	var item := [pos.x,pos.y,slot.right(4).to_int()]
	var box := rect(item,dim)
	for other in row.get("scenery",[]):
		if box.intersects(rect(other,row.scenery_palette[key(int(other[2]))])):
			return "Erase the existing object before placing another here."
	var issue := check_area(row,box,dim[2],{},protected_cells(row))
	if issue: return issue
	if not row.has("scenery"): row.scenery = []
	row.scenery.append(item)
	return ""

static func validate(row: Dictionary, models = null) -> String:
	if row.events.size()>MAX_EVENTS: return "A map can have at most 1,024 events."
	var palette = row.get("scenery_palette",{})
	if not palette is Dictionary or palette.size()>MAX_PALETTE: return "Use up to 256 scenery models per map."
	for slot in palette:
		if not slot is String or not valid_key(slot) or not valid_size(palette[slot]): return "Invalid object palette entry."
		if models!=null and not models.has(slot): return "Missing project object "+slot
	var items = row.get("scenery",[])
	if not items is Array or items.size()>65536: return "Invalid object placements."
	if items.is_empty(): return ""
	var avoid := protected_cells(row)
	var occupied := {}
	for item in items:
		if not item is Array or item.size()!=3 or not whole(item[0],row.bounds[0],row.bounds[2]-1) or not whole(item[1],row.bounds[1],row.bounds[3]-1) or not whole(item[2],0,MAX_MODELS-1):
			return "Invalid object position or ID."
		var slot := key(int(item[2]))
		if not palette.has(slot): return "Object outside this map's palette: "+slot
		var dim: Array = palette[slot]
		var issue := check_area(row,rect(item,dim),dim[2],occupied,avoid)
		if issue: return issue
	return ""

static func used(row: Dictionary) -> Dictionary:
	var ids := {}
	for item in row.get("scenery",[]):
		var slot := key(int(item[2]))
		if not ids.has(slot): ids[slot] = ids.size()
	return ids

# The normal mesh writer fits the longest axis to one unit. Restore the
# model's aspect ratio within the map's chosen footprint at draw time.
static func scale_for(size: Vector3, dim: Array) -> float:
	var ratio := minf(dim[0]/maxf(size.x,0.00001),dim[1]/maxf(size.z,0.00001))
	return minf(24.0,maxf(size.x,maxf(size.y,size.z))*ratio)
