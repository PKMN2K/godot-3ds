extends RefCounted
## Both targets consume the same module list. Never put temporary palette IDs
## back in the user's adventure data or mutate a saved terrain layer.
const Plan = preload("room_plan.gd")
const Modules = preload("room_mesh.gd")
const Brush = preload("brush.gd")
const Scenery = preload("scenery.gd")
var mesh := Modules.new()
var slots := {}
var models := {}
var error := ""

static func illumination(plan: Dictionary) -> Dictionary:
	var light := {}
	for key in plan.items:
		var item: Array = plan.items[key]
		var sun: bool = item[0]=="Window"
		if not sun and item[0] not in ["Lamp","Torch","Crystal"]: continue
		var strength := int(plan.sun if sun else plan.lamps)
		if not strength: continue
		var p := Plan.point(plan,key)
		var face: Vector2i = [Vector2i.DOWN,Vector2i.LEFT,Vector2i.UP,Vector2i.RIGHT][int(item[1])]
		for y in range(-strength,strength+1):
			for x in range(-strength,strength+1):
				var step := Vector2i(x,y)
				var at := p+step
				if not Plan.inside(plan,at) or step.length()>strength: continue
				if sun and Vector2(step).dot(Vector2(face))<0: continue
				var lit := mini(3,int(plan.ambient)+strength-floori(step.length()*.75))
				light[at] = maxi(light.get(at,0),lit)
	return light

func cells(plan: Dictionary, native: bool) -> Array:
	var dims := Plan.dimensions(plan)
	var output := []
	var light := illumination(plan)
	for y in dims.y:
		for x in dims.x:
			var p := Vector2i(x,y)
			var ch := Plan.surface(plan,p)
			if ch in [".","-"]: continue
			var b := int(light.get(p,plan.ambient))
			var item: Array = plan.items.get(Plan.index(plan,p),[])
			var base := ch if ch in Plan.FLOORS and ch not in ["u","v","g"] else ("c" if plan.mode==2 else "o")
			var floor_key := mesh.module(base,true,b)
			var prop := ""
			if ch in Plan.FINISH:
				var mask := 0
				if Plan.wall(plan,p+Vector2i.UP) or Plan.wall(plan,p+Vector2i.DOWN):
					if Plan.wall(plan,p+Vector2i.LEFT): mask |= 1
					if Plan.wall(plan,p+Vector2i.RIGHT): mask |= 2
					if mask==3: mask = 0
				var cut: bool = native and plan.cut and Plan.tile(plan,p+Vector2i.UP) in Plan.FLOORS
				prop = mesh.module(ch,false,b,item,cut,mask)
			elif ch in ["u","v","g","l"]:
				prop = mesh.module(ch,false,b)
			elif item:
				prop = mesh.module("*",false,b,item)
			output.append([p,floor_key,prop])
	return output

func _assign(key: String, assets: Dictionary) -> String:
	if slots.has(key): return slots[key]
	var entry: Dictionary = mesh.entries[key]
	var role: int = entry.role
	var base: String = {5:"w",6:"b"}.get(role,"c")
	var code := ""
	var slot := ""
	for i in (Scenery.MAX_MODELS if role==0 else Brush.Terrain.PER_BASE):
		code = String.chr(Brush.Terrain.FIRST+Brush.GROUND.find(base)*Brush.Terrain.PER_BASE+i) if role else Scenery.key(i)
		slot = Brush.Terrain.slot(code) if role else code
		if not assets.has(slot):
			assets[slot] = {"label":key,"file":""}
			models[slot] = entry
			slots[key] = code
			return code
	error = "No free project slots for "+key
	return ""

func expand(row: Dictionary, assets: Dictionary, native_preview := false) -> String:
	if not row.has("rooms"): return ""
	var issue := Plan.check_row(row)
	if issue: return issue
	var origin := Brush.bounds(row).position
	for cell in cells(row.rooms,native_preview):
		var at: Vector2i = cell[0]+origin
		var code := _assign(cell[1],assets)
		if error: return error
		Brush._write(row,"ground",at,code)
		if not cell[2]: continue
		var slot := _assign(cell[2],assets)
		if error: return error
		if not row.has("scenery_palette"): row.scenery_palette = {}
		if not row.has("scenery"): row.scenery = []
		row.scenery_palette[slot] = [1,1,models[slot].solid]
		row.scenery.append([at.x,at.y,int(slot.right(4))])
	return Scenery.validate(row,assets)

static func read_plan(root: String, id: String, dims: Vector2i, mode: int) -> Dictionary:
	var path := root.path_join("layouts/zone-"+id+".mteroom")
	if not FileAccess.file_exists(path): return Plan.make(dims,mode)
	var folder := DirAccess.open(root)
	if not folder or folder.is_link("layouts") or folder.is_link("layouts/zone-"+id+".mteroom"): return {}
	var f := FileAccess.open(path,FileAccess.READ)
	if not f or f.get_length()>8388608: return {}
	var data = JSON.parse_string(f.get_as_text())
	if not data is Dictionary: return {}
	if not data.has("version") and Scenery.whole(data.get("mode"),1,2):
		var plan := Plan.make(dims,int(data.mode))
		if data.size()==1: return plan
		if data.size()!=4 or data.get("stair") not in ["u","v"]: return {}
		if not Scenery.whole(data.get("x"),0,dims.x-1) or not Scenery.whole(data.get("y"),0,dims.y-2): return {}
		if Plan.landing(plan,Vector2i(data.x,data.y),data.stair): return {}
		return plan
	if Plan.validate(data,dims): return {}
	return data

static func write_file(dir: String, name: String, data: PackedByteArray) -> String:
	var folder := DirAccess.open(dir)
	if not folder or not name.is_valid_filename() or folder.is_link(name): return "Invalid or linked output "+name
	var temp := ".room-"+Crypto.new().generate_random_bytes(12).hex_encode()
	var f := FileAccess.open(dir.path_join(temp),FileAccess.WRITE)
	if f and f.store_buffer(data):
		f.flush()
		var ok := f.get_error()==OK
		f.close()
		if ok and folder.rename(temp,name)==OK: return ""
	if f: f.close()
	folder.remove(temp)
	return "Could not save "+name

static func save_plan(root: String, id: String, plan: Dictionary) -> String:
	var folder := DirAccess.open(root)
	if not folder or folder.is_link("layouts") or not id.is_valid_int(): return "Invalid project directory."
	if not folder.dir_exists("layouts") and folder.make_dir("layouts")!=OK: return "Could not create the layouts folder."
	return write_file(root.path_join("layouts"),"zone-"+id+".mteroom",JSON.stringify(plan).to_utf8_buffer())

# Native staging contains only 1x1 content-addressed MTB1 references. Keep the
# reusable editable source separate from the derived Porymap3D layout.
func stage(root: String, id: String, plan: Dictionary, dims: Vector2i) -> String:
	var issue := Plan.validate(plan,dims)
	if issue: return issue
	var folder := DirAccess.open(root)
	if not folder or folder.is_link("layouts") or folder.is_link("MapWork") or not id.is_valid_int(): return "Invalid map folder."
	var placements := cells(plan,true)
	if placements.is_empty(): return "Paint a room or tunnel first."
	var refs := {"":"-"}
	var keys := mesh.entries.keys()
	keys.sort()
	for first in range(0,keys.size(),128):
		var group := keys.slice(first,first+128)
		var raw := mesh.encode(group)
		var digest := raw.slice(-32).hex_encode()
		var name := "blender-"+digest+".mtetiles"
		var dir := root.path_join("layouts")
		if not FileAccess.file_exists(dir.path_join(name)):
			issue = write_file(dir,name,raw)
			if issue: return issue
		for i in group.size(): refs[group[i]] = "mtb/"+digest+"/"+str(i)
	var lines := PackedStringArray(["MTER1\t%d\t%d\t%d"%[dims.x,dims.y,plan.mode]])
	for cell in placements:
		lines.append("%d\t%d\t%s\t%s"%[cell[0].x,cell[0].y,refs[cell[1]],refs[cell[2]]])
	return write_file(root.path_join("MapWork"),"rooms-"+id+".tsv","\n".join(lines).to_utf8_buffer())
