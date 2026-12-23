@tool
extends RefCounted
## Editable architecture lives above regular terrain. Only the compiler expands
## it to ground and scenery IDs. All coordinates here are local to the plan.
const Scenery = preload("scenery.gd")
const MODES := ["Outdoor", "Indoor", "Cave / Dungeon"]
const FLOORS := {"o":"Oak boards", "t":"Ceramic", "r":"Carpet", "s":"Flagstone", "c":"Cave floor", "d":"Tunnel", "w":"Water", "b":"Bridge", "u":"Stairs up", "v":"Stairs down", "g":"Doorway"}
const FINISH := {"p":"Plaster", "a":"Striped paper", "h":"Wood panels", "m":"Masonry", "k":"Rock"}
const COLLECTIONS := {
	"Residential":["Bed","Chair","Table","Sofa","Stove","Fridge","Bookcase","Lamp","Clock","Picture","Window","Shelf"],
	"Laboratory":["Workstation","Specimen tank","Cabinet","Lamp","Window"],
	"Pokémon Center":["Healing station","Counter","Terminal","Bench","Clock"],
	"Poké Mart":["Shop rack","Register","Counter","Shelf"],
	"Gym":["Barrier","Switch","Podium","Bench","Banner"],
	"Commercial":["Desk","Chair","Table","Terminal","Cabinet","Window"],
	"Industrial":["Wooden box","Generator","Pipe","Barrier","Lamp"],
	"Institutional":["Desk","Chair","Bookcase","Board","Picture","Clock"],
	"Underground":["Wooden box","Barrel","Pipe","Torch","Grate"],
	"Cavern":["Boulder","Stalagmite","Crystal","Torch","Barrel","Grate"]
}
const MOUNTS := ["Window","Clock","Picture","Shelf","Banner","Board","Torch","Grate"]
const OPEN := ["Switch"]
const BRUSHES := ".-#l" # Untouched, force open, partition, ledge.
const LIGHTS := ["Dark","Low","Soft","Bright"]
const COLORS := {".":"314150", "-":"607489", "o":"deb580", "t":"d6e2e0","r":"bc6169","s":"a4afbd","c":"97887a","d":"bda582","w":"438fc9","b":"b88150","u":"79cb9a","v":"93b7ec","g":"f2cb75","l":"755846","p":"f7e8cc","a":"87c0b2","h":"996142","m":"687586","k":"564f5c"}

static func make(dims: Vector2i, mode: int) -> Dictionary:
	var lines := []
	lines.resize(dims.y)
	lines.fill(".".repeat(dims.x))
	return {"version":1,"mode":mode,"tiles":lines,"finish":lines.duplicate(),"items":{},
		"auto":true,"cut":true,"ambient":1 if mode==2 else 2,"lamps":2,"sun":2}

static func dimensions(plan: Dictionary) -> Vector2i:
	return Vector2i(plan.tiles[0].length(),plan.tiles.size())

static func inside(plan: Dictionary, p: Vector2i) -> bool:
	return p.y>=0 and p.x>=0 and p.y<plan.tiles.size() and p.x<plan.tiles[0].length()

static func index(plan: Dictionary, p: Vector2i) -> String:
	return str(p.y*plan.tiles[0].length()+p.x)

static func point(plan: Dictionary, key: String) -> Vector2i:
	var w: int = plan.tiles[0].length()
	return Vector2i(int(key)%w,int(key)/w)

static func tile(plan: Dictionary, p: Vector2i) -> String:
	return plan.tiles[p.y][p.x] if inside(plan,p) else "."

static func wall(plan: Dictionary, p: Vector2i) -> bool:
	if not inside(plan,p): return false
	var ch: String = plan.tiles[p.y][p.x]
	if ch=="#": return true
	if ch!="." or not plan.auto: return false
	for y in range(maxi(0,p.y-1),mini(plan.tiles.size(),p.y+2)):
		for x in range(maxi(0,p.x-1),mini(plan.tiles[y].length(),p.x+2)):
			if FLOORS.has(plan.tiles[y][x]): return true
	return false

static func surface(plan: Dictionary, p: Vector2i) -> String:
	if not wall(plan,p): return tile(plan,p)
	var f: String = plan.finish[p.y][p.x]
	return f if f!="." else ("k" if plan.mode==2 else "p")

static func solid(plan: Dictionary, p: Vector2i) -> bool:
	if not inside(plan,p) or wall(plan,p) or tile(plan,p) in ["w","l"]: return true
	var item: Array = plan.items.get(index(plan,p),[])
	return not item.is_empty() and item[0] not in OPEN

static func set_char(lines: Array, p: Vector2i, code: String) -> void:
	var s: String = lines[p.y]
	if s[p.x]!=code: lines[p.y] = s.left(p.x)+code+s.substr(p.x+1)

static func stroke(plan: Dictionary, p: Vector2i, code: String, turn := 0, dx := 0, dz := 0) -> String:
	if not inside(plan,p): return "Keep the brush inside the map."
	var key := index(plan,p)
	if code=="erase":
		if plan.items.erase(key): return ""
		if plan.finish[p.y][p.x]!=".":
			set_char(plan.finish,p,".")
		else:
			set_char(plan.tiles,p,"-" if tile(plan,p)=="." and wall(plan,p) else ".")
	elif FINISH.has(code):
		if not wall(plan,p): return "Paint a wall before applying a finish."
		set_char(plan.finish,p,code)
	elif code in FLOORS or code in BRUSHES:
		if code!="#": set_char(plan.finish,p,".")
		set_char(plan.tiles,p,code)
		if plan.items.has(key) and not fits(plan,p,plan.items[key][0]): plan.items.erase(key)
	else:
		if not fits(plan,p,code):
			return "Select a wall for this fitting." if code in MOUNTS else "Place furniture on an open, dry floor."
		if code in MOUNTS:
			# Face the closest open side. Rotation breaks ties at a corner.
			for i in 4:
				var side := (turn+i)%4
				if tile(plan,p+[Vector2i.DOWN,Vector2i.LEFT,Vector2i.UP,Vector2i.RIGHT][side]) in FLOORS:
					turn = side
					break
			dx = 0
			dz = 0
		plan.items[key] = [code,turn,dx,dz]
	return ""

static func fits(plan: Dictionary, p: Vector2i, name: String) -> bool:
	if name in MOUNTS: return wall(plan,p)
	return tile(plan,p) in ["o","r","s","t","d","c","b"]

static func validate(value, dims: Vector2i) -> String:
	if not value is Dictionary or value.get("version")!=1 or not Scenery.whole(value.get("mode"),1,2):
		return "Unknown room plan version or environment."
	if dims.x<1 or dims.y<1 or dims.x>320 or dims.y>320: return "Invalid room size."
	var base = value.get("base","-")
	if not base is String or (base!="-" and (not base.is_valid_filename() or not base.ends_with(".p3l") or base.length()>255)):
		return "Invalid base layout."
	for k in ["auto","cut"]:
		if not value.get(k) is bool: return "Invalid wall setting."
	for k in ["ambient","lamps","sun"]:
		if not Scenery.whole(value.get(k),0,3): return "Invalid room lighting."
	for k in ["tiles","finish"]:
		var lines = value.get(k)
		if not lines is Array or lines.size()!=dims.y: return "Incorrect room height."
		var allowed := BRUSHES+"".join(FLOORS.keys()) if k=="tiles" else "."+"".join(FINISH.keys())
		for line in lines:
			if not line is String or line.length()!=dims.x: return "Incorrect room width."
			for ch in line:
				if not ch in allowed: return "Unknown room brush."
	if not value.get("items") is Dictionary or value.items.size()>dims.x*dims.y: return "Invalid fixtures."
	var known := {}
	for list in COLLECTIONS.values():
		for title in list: known[title] = true
	for key in value.items:
		var item = value.items[key]
		if not key is String or str(int(key))!=key or int(key)<0 or int(key)>=dims.x*dims.y or not item is Array or item.size()!=4 or not item[0] is String or not known.has(item[0]):
			return "Invalid room object."
		if not Scenery.whole(item[1],0,3) or not Scenery.whole(item[2],-2,2) or not Scenery.whole(item[3],-2,2):
			return "Invalid furniture transform."
		var p := point(value,key)
		if not fits(value,p,item[0]): return "Restore the floor or wall under %s at %s." % [item[0],p]
	return ""

static func check_row(row: Dictionary) -> String:
	if not row.has("rooms"): return ""
	var origin := Vector2i(row.bounds[0],row.bounds[1])
	var dims := Vector2i(row.bounds[2],row.bounds[3])-origin
	var issue := validate(row.rooms,dims)
	if issue: return issue
	for p in Scenery.protected_cells(row):
		var local: Vector2i = p-origin
		if inside(row.rooms,local) and solid(row.rooms,local):
			return "Keep the spawn and events clear at %s." % p
	for event in row.events:
		if event.kind!="warp": continue
		var local := Vector2i(floori(event.at[0]),floori(event.at[1]))-origin
		if tile(row.rooms,local) in ["u","v","g"] and solid(row.rooms,local+Vector2i.DOWN):
			return "Keep the approach below the stairs or doorway clear."
	return ""

static func landing(plan: Dictionary, at: Vector2i, stair: String) -> String:
	if stair not in ["u","v"] or not inside(plan,at) or not inside(plan,at+Vector2i.DOWN):
		return "Leave space below the new stairs."
	for y in range(-2,3):
		for x in range(-2,3):
			var p := at+Vector2i(x,y)
			if inside(plan,p): stroke(plan,p,"c" if plan.mode==2 else "o")
	return stroke(plan,at,stair)

static func stairs(plan: Dictionary) -> Array:
	var result := []
	for y in plan.tiles.size():
		for x in plan.tiles[y].length():
			if plan.tiles[y][x] in ["u","v"]: result.append(Vector2i(x,y))
	return result

static func snapshot(plan: Dictionary, area: Rect2i, furnished: bool) -> Dictionary:
	var copy := make(area.size,int(plan.mode))
	for k in ["ambient","lamps","sun","auto","cut"]: copy[k] = plan[k]
	for k in ["tiles","finish"]:
		for y in area.size.y: copy[k][y] = plan[k][area.position.y+y].substr(area.position.x,area.size.x)
	if furnished:
		for key in plan.items:
			var p := point(plan,key)
			if area.has_point(p): copy.items[index(copy,p-area.position)] = plan.items[key].duplicate()
	return copy

static func stamp(plan: Dictionary, copy: Dictionary, at: Vector2i) -> String:
	var area := Rect2i(at,dimensions(copy))
	if not Rect2i(Vector2i.ZERO,dimensions(plan)).encloses(area): return "The template extends outside the map."
	for key in plan.items.keys():
		if area.has_point(point(plan,key)): plan.items.erase(key)
	for k in ["tiles","finish"]:
		for y in area.size.y:
			var row: String = plan[k][at.y+y]
			plan[k][at.y+y] = row.left(at.x)+copy[k][y]+row.substr(area.end.x)
	for key in copy.items: plan.items[index(plan,at+point(copy,key))] = copy.items[key].duplicate()
	return ""

static func draw_cell(canvas: Control, plan: Dictionary, p: Vector2i, box: Rect2) -> void:
	var ch := surface(plan,p)
	if ch==".": return
	var shade := Color(COLORS[ch])
	canvas.draw_rect(box,shade)
	var w := box.size.x
	if w<6: return
	if ch in FINISH or ch=="l":
		canvas.draw_rect(Rect2(box.position+Vector2(0,w*.72),Vector2(w,w*.28)),shade.darkened(.32))
		canvas.draw_rect(Rect2(box.position,Vector2(w,w*.12)),shade.lightened(.3))
	elif ch in ["u","v","b"]:
		for n in 4:
			var band := Rect2(box.position+Vector2(w*.1,w*(.14+n*.21)),Vector2(w*.8,w*.12))
			canvas.draw_rect(band,shade.darkened(.14+.14*(n if ch=="u" else 3-n)))
	elif ch=="g":
		canvas.draw_rect(box.grow(-w*.14),Color("544333"))
	elif ch=="w":
		canvas.draw_line(box.position+Vector2(.18,.27)*w,box.position+Vector2(.57,.27)*w,Color("b9e8fc"),w*.08)
	var item: Array = plan.items.get(index(plan,p),[])
	if item.is_empty(): return
	var center := box.get_center()+Vector2(item[2],item[3])*w*.05
	var arm: Vector2 = [Vector2.DOWN,Vector2.LEFT,Vector2.UP,Vector2.RIGHT][int(item[1])]
	canvas.draw_circle(center,w*.36,Color("23374b"))
	canvas.draw_line(center,center+arm*w*.46,Color("ffce69"),w*.11)
	if w>=16: canvas.draw_string(ThemeDB.fallback_font,center+Vector2(-w*.21,w*.15),str(item[0]).left(1),HORIZONTAL_ALIGNMENT_CENTER,w*.42,clampi(int(w*.46),8,18),Color.WHITE)
