extends Window
## Static editor inspection of the current paint buffer. Uses the same local
## coordinates, scaled mesh vertices and brush texture data as the exporter.
const Scenery = preload("res://addons/map_painter/scenery.gd")
const Brush = preload("res://addons/map_painter/brush.gd")
const Context = preload("context.gd")
const Art = preload("independent_art.gd")
const COLORS := {"g":"83b968","p":"dcae73","s":"f2d9a0","w":"448ebd","b":"ae7750","c":"adb3ba",
	"trunk":"815936","leaves":"247451","crown":"439557","r":"8995a5","f":"976339","x":"ffcf57","h":"478a42",
	"mud":"9b5633","arrow":"ffdb86","beam":"b3d1de","spawn":"fff3ca","door":"5de1e6","actor":"ff8168","wall":"c15e69"}
const SIZE := {"t":2.53,"r":1.38,"f":2.78,"x":0.86,"h":0.61}
var camera := Camera3D.new()
var surface := SubViewport.new()
var groups := {}
var models := {}
var markers := Node3D.new()
var walls := Node3D.new()
var angle := 0.0
var pitch := 0.0
var focus := Vector3.ZERO
var extent := Vector2.ZERO
var tile_count := 0

var room_models := {}

func open(row: Dictionary, native_preview := false) -> void:
	title = row.name+"   ·   3D preview"
	exclusive = true
	transient = true
	close_requested.connect(queue_free)
	min_size = Vector2i(560,380)
	var card := ColorRect.new()
	card.color = Color("f7fbff")
	card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(card)
	card.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var layout := VBoxContainer.new()
	add_child(layout)
	layout.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var view := SubViewportContainer.new()
	view.size_flags_vertical = Control.SIZE_EXPAND_FILL
	view.stretch = true
	layout.add_child(view)
	view.add_child(surface)
	surface.own_world_3d = true
	view.gui_input.connect(_input_3d)
	surface.add_child(markers)
	surface.add_child(walls)
	walls.hide()
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color("dbeff8")
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color("e8f0ff")
	env.ambient_light_energy = 0.66
	camera.environment = env
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.far = 2400
	surface.add_child(camera)
	var light := DirectionalLight3D.new()
	light.rotation_degrees = Vector3(-50,-24,0)
	light.light_energy = 0.86
	surface.add_child(light)
	var bar := HBoxContainer.new()
	var strip := MarginContainer.new()
	for side in ["left","right","bottom"]:
		strip.add_theme_constant_override("margin_"+side,6)
	layout.add_child(strip)
	strip.add_child(bar)
	var guide := Label.new()
	guide.text = "  Drag to orbit   ·   Right drag to pan   ·   Scroll to zoom"
	guide.clip_text = true
	guide.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bar.add_child(guide)
	for node in [markers,walls]:
		var toggle := CheckBox.new()
		toggle.text = "Events" if node==markers else "Walls"
		toggle.button_pressed = node.visible
		toggle.toggled.connect(node.set_visible)
		bar.add_child(toggle)
	for key in ["Fit","Close"]:
		var button := Button.new()
		button.text = key
		button.pressed.connect(_fit if key=="Fit" else queue_free)
		bar.add_child(button)
	_build(row,native_preview)
	popup_centered_clamped(Vector2i(1040,622),0.91)
	_fit.call_deferred()

func _fit() -> void:
	angle = 0.28
	pitch = 0.92
	focus = Vector3(extent.x*0.5,0,extent.y*0.5)
	var aspect := maxf(0.1,float(surface.size.x)/maxi(1,surface.size.y))
	camera.size = 1.07*maxf((extent.x*cos(angle)+extent.y*sin(angle))/aspect,
		(extent.y*cos(angle)+extent.x*sin(angle))*sin(pitch)+2.5)
	_place()

func _place() -> void:
	camera.position = focus+Vector3(sin(angle)*cos(pitch),sin(pitch),cos(angle)*cos(pitch))*1000.0
	camera.look_at(focus)

func _unhandled_key_input(e: InputEvent) -> void:
	if e.is_pressed() and e.keycode in [KEY_ESCAPE,KEY_F3]:
		queue_free()

func _input_3d(e: InputEvent) -> void:
	if e is InputEventMouseButton and e.pressed:
		if e.button_index==MOUSE_BUTTON_WHEEL_UP: camera.size = maxf(3,camera.size/1.13)
		if e.button_index==MOUSE_BUTTON_WHEEL_DOWN: camera.size = minf(800,camera.size*1.13)
	if e is InputEventMouseMotion:
		if e.button_mask & MOUSE_BUTTON_MASK_LEFT:
			angle -= e.relative.x*0.009
			pitch = clampf(pitch+e.relative.y*0.009,0.12,1.56)
		elif e.button_mask & (MOUSE_BUTTON_MASK_RIGHT | MOUSE_BUTTON_MASK_MIDDLE):
			focus -= Vector3(e.relative.x,0,e.relative.y/sin(pitch)).rotated(Vector3.UP,angle)*camera.size/maxi(1,surface.size.y)
		_place()

func _asset(entry: Dictionary, ground: bool, scale_factor: float) -> Mesh:
	var material := StandardMaterial3D.new()
	material.albedo_texture = ImageTexture.create_from_image(entry.tex)
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	material.vertex_color_use_as_albedo = entry.has("room")
	material.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
	if not entry.has("faces"):
		var plane := QuadMesh.new()
		plane.size = Vector2.ONE*scale_factor
		plane.orientation = PlaneMesh.FACE_Y if ground else PlaneMesh.FACE_Z
		if not ground:
			plane.center_offset.y = scale_factor*0.5
			material.billboard_mode = BaseMaterial3D.BILLBOARD_FIXED_Y
		plane.material = material
		return plane
	var dims: Vector3 = entry.size
	var scale_by := scale_factor/maxf(0.00001,maxf(dims.x,maxf(dims.z,0.0 if ground else dims.y)))
	var factors := Vector3(1.0/maxf(dims.x,0.00001),scale_by,1.0/maxf(dims.z,0.00001)) if ground else Vector3.ONE*scale_by
	var coords: PackedFloat32Array = entry.faces
	var mesh := SurfaceTool.new()
	mesh.begin(Mesh.PRIMITIVE_TRIANGLES)
	mesh.set_material(material)
	for i in range(0,coords.size(),16):
		for j in [i,i+5,i+10]:
			if entry.has("room"): mesh.set_color(Color.WHITE*coords[i+15])
			mesh.set_uv(Vector2(coords[j+3],coords[j+4]))
			mesh.add_vertex(Vector3(coords[j]-dims.x*0.5,coords[j+1],coords[j+2]-dims.z*0.5)*factors)
	mesh.generate_normals()
	return mesh.commit()

func _add(key: String, at: Vector3, dims := Vector3.ONE) -> void:
	if not groups.has(key): groups[key] = []
	groups[key].append(Transform3D(Basis.from_scale(dims),at))

func _mesh(key: String) -> Mesh:
	if models.has(key): return models[key]
	var shape: PrimitiveMesh = BoxMesh.new()
	if key in ["leaves","crown","r","x","actor","spawn"]:
		var sphere := SphereMesh.new()
		sphere.radial_segments = 8
		sphere.rings = 4
		shape = sphere
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(COLORS[key])
	shape.material = mat
	return shape

func _build(row: Dictionary, native_preview := false) -> void:
	var assets: Dictionary = {} if native_preview else Context.read_table("adventure").get("standalone",{}).get("assets",{})
	var art := Art.new()
	if row.has("rooms"):
		row = row.duplicate(true)
		assets = assets.duplicate()
		var bake := preload("res://addons/map_painter/room_bake.gd").new()
		var issue := bake.expand(row,assets,native_preview)
		if issue:
			title = issue
			return
		room_models = bake.models
	for code in Brush.Terrain.used({"current":row}):
		var key := Brush.Terrain.slot(code)
		if not assets.has(key): continue
		var entry: Dictionary = room_models[key] if room_models.has(key) else art.resolve(assets[key],key)
		if not entry.is_empty(): models[code] = _asset(Art.ground_region(entry),true,1.0)
	for key in assets:
		if key!="hero" and not key.begins_with("actor:") and not key.begins_with("tile:"): continue
		var entry: Dictionary = room_models[key] if room_models.has(key) else art.resolve(assets[key],key)
		if entry.is_empty(): continue
		var slot: String = key.right(1) if key.begins_with("tile:") else key
		var floor_tile := slot in Brush.GROUND
		models[slot] = _asset(entry,floor_tile,1.0 if floor_tile else SIZE.get(slot,1.65))
	var bounds := Brush.bounds(row)
	extent = Vector2(bounds.size)
	var layers: Dictionary = row.get("paint",{})
	for y in bounds.size.y:
		for x in bounds.size.x:
			var g: String = layers.ground[y][x] if layers.has("ground") else "."
			var obj: String = layers.detail[y][x] if layers.has("detail") else "."
			if g==".": g = "g"
			var kind := Brush.Terrain.base(g)
			var p := Vector3(x+0.5,-0.33 if kind=="w" else (0.05 if kind=="b" else 0.0),y+0.5)
			tile_count += 1
			if models.has(g): _add(g,p)
			else: _add(kind,p-Vector3.UP*0.23,Vector3(1,0.46,1))
			if layers.has("block") and layers.block[y][x]=="#":
				_add("wall",p+Vector3.UP*0.24,Vector3(0.91,0.48,0.91))
			if obj==".": continue
			if obj in "|-":
				var axis := Vector3(0.32,0.14,1) if obj=="|" else Vector3(1,0.14,0.32)
				_add("trunk",p+Vector3.UP*0.1,Vector3(0.54,0.2,0.54))
				_add("beam",p+Vector3.UP*0.23,axis)
				continue
			if Brush.DOWNHILL.has(obj):
				var down: Vector2i = Brush.DOWNHILL[obj]
				var uphill := Vector3(-down.x,0,-down.y)
				_add("mud",p+Vector3.UP*0.025,Vector3(1,0.05,1))
				for i in range(-2,3):
					var offset := uphill*(0.2-0.16*absi(i)) + uphill.cross(Vector3.UP)*(0.16*i)
					_add("arrow",p+offset+Vector3.UP*0.06,Vector3(0.17,0.02,0.17))
				continue
			if models.has(obj):
				_add(obj,p)
				continue
			match obj:
				"t":
					_add("trunk",p+Vector3.UP*0.46,Vector3(0.36,0.92,0.36))
					_add("leaves",p+Vector3.UP*1.36,Vector3(1.55,1.48,1.55))
					_add("crown",p+Vector3.UP*1.91,Vector3(1.2,1.23,1.2))
				"f":
					_add("f",p+Vector3.UP*0.37,Vector3(0.18,0.74,0.18))
					_add("f",p+Vector3.UP*0.51,Vector3(1,0.2,0.12))
				"r": _add("r",p+Vector3.UP*0.34,Vector3(1.04,0.88,0.96))
				"h": _add("h",p+Vector3.UP*0.16,Vector3(0.96,0.32,0.96))
				"x":
					for delta in [-0.24,0.18]:
						_add("x",p+Vector3(delta,0.18,delta),Vector3.ONE*0.34)
	for key in Scenery.used(row):
		if not assets.has(key): continue
		var entry: Dictionary = room_models[key] if room_models.has(key) else art.resolve(assets[key],key)
		if not entry.is_empty():
			models[key] = _asset(entry,false,Scenery.scale_for(entry.size,row.scenery_palette[key]))
		art.cache.clear()
		if art.kits.size()>2: art.kits.clear()
	for item in row.get("scenery",[]):
		var slot := Scenery.key(int(item[2]))
		if not models.has(slot): continue
		var dim: Array = row.scenery_palette[slot]
		var x := int(item[0])-bounds.position.x
		var y := int(item[1])-bounds.position.y
		# The game samples the ground at the model center, including even widths.
		var center_tile := Vector2i(x+floori(dim[0]*0.5),y+floori(dim[1]*0.5))
		var kind := Brush.Terrain.base(layers.ground[center_tile.y][center_tile.x]) if layers.has("ground") else "g"
		var p := Vector3(x+dim[0]*0.5,-0.33 if kind=="w" else (0.05 if kind=="b" else 0.0),y+dim[1]*0.5)
		_add(slot,p)
		for wall in Scenery.walls(dim):
			var center := Vector2(wall.position)+0.5*Vector2(wall.size)
			_add("wall",Vector3(x+center.x,p.y+0.24,y+center.y),Vector3(wall.size.x-0.09,0.48,wall.size.y-0.09))
	for event in row.events:
		var pt := Vector3(event.at[0]-bounds.position.x,0,event.at[1]-bounds.position.y)
		var key := "actor:"+str(event.get("actor",""))
		if event.kind=="warp": _add("door",pt+Vector3.UP*0.09,Vector3(0.97,0.18,0.97))
		elif models.has(key): _add(key,pt)
		else: _add("actor",pt+Vector3.UP*0.6,Vector3(0.68,1.2,0.68))
	var start := Vector3(row.spawn[0]-bounds.position.x,0,row.spawn[1]-bounds.position.y)
	if models.has("hero"): _add("hero",start)
	elif not native_preview: _add("spawn",start+Vector3.UP*0.66,Vector3(0.76,1.32,0.76))
	for key in groups:
		var batch := MultiMeshInstance3D.new()
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = _mesh(key)
		mm.instance_count = groups[key].size()
		for i in mm.instance_count: mm.set_instance_transform(i,groups[key][i])
		batch.multimesh = mm
		if key=="wall": walls.add_child(batch)
		elif key in ["spawn","hero","door","actor"] or key.begins_with("actor:"): markers.add_child(batch)
		else: surface.add_child(batch)
