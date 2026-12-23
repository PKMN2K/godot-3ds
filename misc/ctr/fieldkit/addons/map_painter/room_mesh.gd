extends RefCounted
## Original one-cell modules. Geometry is in the MTB1 convention, Y up and
## north at Z=0. Identical modules share one model and one texture binding.
const Plan = preload("room_plan.gd")
const EDGE := 128
const INK := ["423742","65483d","8d6049","be8659","e0b480","f9e4b9","fff6de","38475d",
	"536985","97adbd","d0dadc","f2f7ee","477572","6cb89c","87dbce","b3ebf5",
	"954455","cf6663","f39462","ffdf7c","715b83","a3a0d1","738554","9eb968"]
var atlas := Image.create(EDGE,EDGE,false,Image.FORMAT_RGBA8)
var faces := PackedFloat32Array()
var turn := 0
var shift := Vector3.ZERO
var height := 0.0
var gain := 1.0
var entries := {}
var patterns := {}

func _init() -> void:
	atlas.fill(Color("ffffff"))
	for i in INK.size():
		atlas.fill_rect(Rect2i(i%16*8,i/16*8,8,8),Color(INK[i]))
	for ch in Plan.FLOORS.keys()+Plan.FINISH.keys():
		var id := patterns.size()
		var corner := Vector2i(id%8*16,16+id/8*16)
		patterns[ch] = corner
		for z in 16:
			for x in 16:
				var color := Color(Plan.COLORS[ch])
				var level := 0.0
				match ch:
					"o","h","b":
						var column := z if ch=="h" else x
						var row := x if ch=="h" else z
						level = -.2 if row%4==0 or (column+8*(row/4))%16==0 else (.09 if row%4==1 else -.04*(row/4%2))
					"s","m":
						level = -.22 if z%8==0 or (x+8*(z/8))%16==0 else (.09 if z%8==1 else 0.0)
					"r": level = .06 if (x+z)%4==0 else -.04
					"t": level = -.12 if x==0 or z==0 else (.08 if x+z<14 else 0.0)
					"a": level = .12 if x%4<2 else -.06
					"p": level = .06 if z>12 else 0.0
					"c","d","k":
						var seed_value := (x*17+z*53+(x/3)*(z/4)*91)%29
						level = -.15 if seed_value<3 else (.13 if seed_value==26 else .03*((x/4+z/3)%3))
					"w": level = .35 if (z==5 and x>4 and x<12) or (z==13 and x<5) else .05*(z/6)
				atlas.set_pixelv(corner+Vector2i(x,z),color.lightened(level) if level>0 else color.darkened(-level))

func _quad(a: Vector3,b: Vector3,c: Vector3,d: Vector3,pigment,shade := 1.0) -> void:
	var uv: Vector2
	var span := Vector2.ZERO
	if pigment is int:
		uv = Vector2(pigment%16*8+4,pigment/16*8+4)/EDGE
	else:
		uv = (Vector2(patterns[pigment])+Vector2.ONE*.55)/EDGE
		span = Vector2.ONE*14.9/EDGE
	var coords := [uv,uv+Vector2(0,span.y),uv+span,uv+Vector2(span.x,0)]
	var vertices := [a,b,c,d]
	for j in 4:
		var v: Vector3 = vertices[j]
		for i in turn: v = Vector3(1-v.z,v.y,v.x)
		vertices[j] = v+shift
		height = maxf(height,v.y)
	for i in [0,1,2,2,3,0]:
		var p: Vector3 = vertices[i]
		var t: Vector2 = coords[i]
		faces.append_array(PackedFloat32Array([p.x,p.y,p.z,t.x,t.y]))
		if faces.size()%16==15: faces.append(minf(1,shade*gain))

func _box(x: float,y: float,z: float,w: float,h: float,d: float,color,top = null) -> void:
	var a := Vector3(x,y,z)
	var b := a+Vector3.BACK*d
	var c := b+Vector3.RIGHT*w
	var e := a+Vector3.RIGHT*w
	var u := Vector3.UP*h
	_quad(a+u,b+u,c+u,e+u,top if top!=null else color)
	_quad(b,c,c+u,b+u,color,.87)
	_quad(e,a,a+u,e+u,color,.8)
	_quad(a,b,b+u,a+u,color,.7)
	_quad(c,e,e+u,c+u,color,.75)

func _stone(x: float,z: float,w: float,h: float,color: int,tip := .49) -> void:
	var base := []
	var cap := []
	for i in 6:
		var a := i*TAU/6
		var v := Vector3(cos(a),0,sin(a))*w
		base.append(Vector3(x,0,z)+v)
		cap.append(Vector3(x,h*(1-.08*(i%3)),z)+v*tip)
	for i in 6:
		var j := (i+1)%6
		_quad(base[i],cap[i],cap[j],base[j],color,.69+.1*(i%4))
	_quad(cap[3],cap[2],cap[1],cap[0],color)
	_quad(cap[0],cap[5],cap[4],cap[3],color)

func _wall(code: String, low: bool, mask: int) -> void:
	var h := .32 if low else 1.85
	if code=="k":
		_box(0,0,0,1,h*.72,1,"k",7)
		_stone(.5,.52,.49,h,8,.76)
		_stone(.21,.78,.21,h*.83,7,.57)
		return
	_box(.008,.13,.008,.984,h-.23,.984,code,4 if code!="m" else 9)
	_box(0,0,0,1,.13,1,2,3)
	_box(0,h-.1,0,1,.12,1,3 if code!="m" else 8,5 if code!="m" else 10)
	# An exposed end or a corner gets a pilaster on the inside edge.
	if mask!=0:
		var edge := 0.0 if mask&1 else .90
		_box(edge,.13,0,.10,h-.23,1,3 if code!="m" else 9)

func _mount(name: String) -> void:
	# Wall faces are inset by a few centimeters to leave room for fittings.
	match name:
		"Window":
			_box(.10,.66,.94,.80,.95,.04,3,5)
			_box(.16,.73,.98,.68,.80,.01,15)
			_box(.47,.73,.99,.06,.80,.01,6)
			_box(.16,1.10,.99,.68,.06,.01,6)
		"Clock":
			_box(.24,1.03,.94,.52,.52,.04,1)
			_box(.28,1.07,.98,.44,.44,.01,6)
			_box(.48,1.27,.99,.04,.17,.01,0)
			_box(.50,1.25,.99,.13,.04,.01,0)
		"Shelf":
			_box(.06,.94,.90,.88,.08,.1,2,4)
			for i in 5: _box(.14+i*.13,1.02,.95,.1,.28+.04*(i%2),.04,[12,16,3][i%3])
		"Torch":
			_box(.44,.62,.91,.12,.52,.08,2)
			_box(.37,1.14,.90,.26,.27,.10,18,19)
		"Grate":
			_box(.12,.4,.93,.76,.68,.04,0)
			for i in 5: _box(.19+i*.14,.4,.97,.04,.68,.03,9)
		_:
			_box(.08,.78,.94,.84,.74,.04,2)
			_box(.14,.84,.98,.72,.62,.01,{"Picture":15,"Banner":16,"Board":12}[name])
			_box(.25,1.03,.99,.5,.12,.01,22 if name=="Picture" else 5)

func _furniture(name: String) -> void:
	match name:
		"Bed":
			_box(.12,0,.1,.76,.32,.80,2)
			_box(.13,.32,.12,.74,.13,.76,6)
			_box(.18,.45,.14,.64,.11,.22,11)
			_box(.11,.45,.40,.78,.09,.5,12,13)
		"Chair","Bench","Sofa":
			var color := 16 if name=="Sofa" else 3
			for x in [.18,.7]: _box(x,0,.24,.12,.4,.5,2)
			_box(.11,.4,.17,.78,.15,.66,color,17 if name=="Sofa" else 4)
			if name!="Bench": _box(.11,.55,.17,.78,.53,.14,color)
			if name=="Sofa":
				for x in [.11,.75]: _box(x,.55,.31,.14,.22,.5,16)
		"Lamp":
			_box(.30,0,.30,.4,.1,.4,2)
			_box(.45,.1,.45,.1,.95,.1,3)
			_box(.21,1.05,.21,.58,.37,.58,19,6)
		"Bookcase","Cabinet","Shop rack","Fridge":
			var wood := 2 if name=="Bookcase" else 9
			_box(.10,0,.17,.8,1.42,.53,wood,10 if wood==9 else 4)
			if name in ["Bookcase","Shop rack"]:
				for j in 3:
					_box(.11,.1+j*.43,.7,.78,.07,.14,wood)
					for i in 5: _box(.16+i*.14,.17+j*.43,.72,.11,.23+.05*(i%2),.1,[12,17,4,8,5][(j+i)%5])
			else:
				_box(.13,.09,.7,.74,.87,.06,11 if name=="Fridge" else 8)
				_box(.13,1.0,.7,.74,.35,.06,11 if name=="Fridge" else 8)
				_box(.19,.57,.76,.07,.31,.07,7)
		"Workstation","Register","Terminal","Healing station","Generator","Specimen tank","Stove":
			_box(.11,0,.12,.78,.71,.76,8,10)
			_box(.19,.13,.88,.62,.42,.02,7)
			match name:
				"Specimen tank":
					_box(.22,.71,.22,.56,.8,.56,14)
					_box(.19,1.51,.19,.62,.13,.62,7,9)
				"Stove":
					for x in [.22,.56]:
						for z in [.22,.55]: _box(x,.71,z,.22,.04,.22,0)
				"Healing station":
					_box(.15,.71,.16,.7,.12,.68,16,17)
					for i in 3: _box(.22+i*.21,.83,.38,.13,.08,.20,11)
				"Generator":
					for i in 3: _box(.19+i*.22,.71,.24,.16,.25,.51,7,18)
				_:
					_box(.20,.71,.24,.60,.44,.23,7)
					_box(.25,.76,.47,.50,.32,.02,14)
					_box(.26,.71,.59,.48,.05,.23,9)
		"Boulder","Stalagmite","Crystal":
			var color := 14 if name=="Crystal" else 8
			_stone(.5,.46,.39,.70 if name=="Boulder" else 1.5,color,.56 if name=="Boulder" else .08)
			_stone(.31,.71,.17,.53,13 if name=="Crystal" else 7,.18)
		"Barrel","Pipe":
			_stone(.5,.5,.37,.84,3 if name=="Barrel" else 8,1)
			_box(.19,.18,.19,.62,.08,.62,7)
			_box(.19,.64,.19,.62,.08,.62,7)
		"Barrier":
			for x in [.11,.72]: _box(x,0,.39,.17,.8,.2,7)
			_box(.1,.37,.39,.8,.29,.2,18,19)
		"Switch","Podium":
			_box(.15,0,.15,.70,.09 if name=="Switch" else .63,.70,8,17)
		"Wooden box":
			_box(.14,0,.14,.72,.75,.72,3,4)
			for x in [.17,.74]: _box(x,0,.13,.09,.78,.74,2)
		"Desk","Table","Counter":
			if name=="Table":
				for x in [.18,.69]:
					for z in [.21,.66]: _box(x,0,z,.13,.65,.13,2)
			else: _box(.18,0,.22,.64,.65,.56,2 if name=="Desk" else 8)
			_box(.1,.65,.12,.8,.13,.76,3,10 if name=="Counter" else 4)

func module(code: String, is_floor: bool, brightness: int, item: Array = [], low := false, mask := 0) -> String:
	var key := ("Floor " if is_floor else "Object ")+code+" %d"%brightness
	if not item.is_empty(): key += " %s %d %d %d" % item
	if low: key += " low"
	if mask: key += " corner%d"%mask
	if entries.has(key): return key
	faces = PackedFloat32Array()
	turn = 0
	shift = Vector3.ZERO
	height = 0
	gain = [.45,.63,.82,1.0][brightness]
	var role := 0
	var solid := true
	if is_floor:
		role = {"w":5,"b":6,"d":9,"c":9}.get(code,8)
		_quad(Vector3.ZERO,Vector3.BACK,Vector3.BACK+Vector3.RIGHT,Vector3.RIGHT,code)
		solid = false
	elif code in Plan.FINISH:
		_wall(code,low,mask)
		if not item.is_empty() and not low:
			# Keep the trim flush. Inset the face carrying the ornament.
			turn = int(item[1])
			for i in range(0,faces.size(),16):
				for j in [i,i+5,i+10]:
					var axis: int = j+(2 if turn%2==0 else 0)
					faces[axis] = faces[axis]*.86+(.14 if turn in [1,2] else 0.0)
			_mount(item[0])
	elif code=="l":
		_box(0,0,0,1,.49,1,"k",8)
		_box(0,.49,0,1,.11,1,9,"c")
	elif code in ["u","v"]:
		solid = false
		for i in 5:
			var step := i if code=="v" else 4-i
			_box(0,0,i*.2,1,.05+step*.105,.2,7,9 if code=="u" else 8)
	elif code=="g":
		solid = false
		for x in [0,.87]: _box(x,0,.31,.13,1.85,.38,2,4)
		_box(0,1.85,.31,1,.18,.38,3,5)
	else:
		turn = int(item[1])
		shift = Vector3(item[2],0,item[3])*.05
		solid = item[0] not in Plan.OPEN
		_furniture(item[0])
	entries[key] = {"room":true,"name":key,"role":role,"solid":solid,"size":Vector3(1,height,1),"tex":atlas,"faces":faces}
	return key

func encode(keys: Array) -> PackedByteArray:
	var out := StreamPeerBuffer.new()
	out.big_endian = true
	out.put_data("MTB1".to_ascii_buffer())
	out.put_u16(EDGE)
	out.put_u16(keys.size())
	out.put_data(atlas.get_data())
	for key in keys:
		var model: Dictionary = entries[key]
		var label: PackedByteArray = model.name.to_utf8_buffer()
		out.put_u16(label.size())
		out.put_data(label)
		for n in [model.role,1,1,int(model.solid)]: out.put_u8(n)
		out.put_u16(model.faces.size()/16)
		for v in model.faces: out.put_float(v)
	var raw := out.data_array
	var digest := HashingContext.new()
	digest.start(HashingContext.HASH_SHA256)
	digest.update(raw)
	raw.append_array(digest.finish())
	return raw
