extends Node3D
## Batches static geometry into one unlit, vertex-painted mesh per map. Small
## dynamic props stay separate. Dimensions use the same world units as maps.json.

var _vertices := PackedVector3Array()
var _colors := PackedColorArray()
var _rng := RandomNumberGenerator.new()
var _glints: Node3D
var _boats: Node3D
var _canopies: Array[MeshInstance3D] = []
var _veil: StandardMaterial3D
var _clock := 0.0

const CREAM := 0xfff3d2
const WOOD := 0x8b5747
const SHADE := 0x549c6b


func _color(rgb: int) -> Color:
	return Color.hex((rgb << 8) | 255)


func _tri(a: Vector3, b: Vector3, c: Vector3, color: Color) -> void:
	_vertices.append(a)
	_vertices.append(b)
	_vertices.append(c)
	_colors.append(color)
	_colors.append(color)
	_colors.append(color)


func _quad(a: Vector3, b: Vector3, c: Vector3, d: Vector3, color: Color) -> void:
	_tri(a, b, c, color)
	_tri(a, c, d, color)


func _box(p: Vector3, size: Vector3, rgb: int, basis := Basis.IDENTITY) -> void:
	var x := basis.x * size.x * 0.5
	var y := basis.y * size.y * 0.5
	var z := basis.z * size.z * 0.5
	var color := _color(rgb)
	_quad(p-x+y-z, p+x+y-z, p+x+y+z, p-x+y+z, color)
	_quad(p-x-y-z, p+x-y-z, p+x-y+z, p-x-y+z, color.darkened(0.35))
	_quad(p-x+y+z, p+x+y+z, p+x-y+z, p-x-y+z, color.darkened(0.09))
	_quad(p-x+y-z, p+x+y-z, p+x-y-z, p-x-y-z, color.darkened(0.25))
	_quad(p-x+y-z, p-x+y+z, p-x-y+z, p-x-y-z, color.darkened(0.05))
	_quad(p+x+y-z, p+x+y+z, p+x-y+z, p+x-y-z, color.darkened(0.22))


# A tapered, faceted ring. Zero height gives a disk or concentric stripe.
func _ring(p: Vector3, r: float, end: float, height: float, rgb: int, sides := 10, depth := 1.0) -> void:
	var color := _color(rgb)
	for i in sides:
		var a := TAU * i / sides
		var b := TAU * (i + 1) / sides
		var u := Vector3(cos(a), 0, sin(a) * depth)
		var v := Vector3(cos(b), 0, sin(b) * depth)
		var q := p + Vector3.UP * height
		var paint := color if height == 0 else color.darkened(0.11 + 0.10 * cos(a + 0.65))
		_tri(p + u*r, p + v*r, q + u*end, paint)
		if end > 0:
			_tri(q + u*end, p + v*r, q + v*end, paint)


func _finish() -> MeshInstance3D:
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = _vertices
	arrays[Mesh.ARRAY_COLOR] = _colors
	var model := MeshInstance3D.new()
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	var material := StandardMaterial3D.new()
	material.vertex_color_use_as_albedo = true
	material.vertex_color_is_srgb = true
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	mesh.surface_set_material(0, material)
	model.mesh = mesh
	_vertices.clear()
	_colors.clear()
	return model


static func shadow(body: Node3D) -> void:
	var plate := CylinderMesh.new()
	plate.top_radius = 0.47
	plate.bottom_radius = 0.47
	plate.height = 0.004
	plate.radial_segments = 18
	var shade := StandardMaterial3D.new()
	shade.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	shade.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	shade.albedo_color = Color(0.09, 0.13, 0.21, 0.32)
	plate.material = shade
	var model := MeshInstance3D.new()
	model.mesh = plate
	model.position.y = 0.023
	body.add_child(model)


func _model(path: String, spec: Dictionary) -> Node3D:
	if not ResourceLoader.exists(path):
		push_warning("Missing field model " + path)
		return null
	var scene := load(path) as PackedScene
	if not scene:
		return null
	var inst := scene.instantiate()
	if not inst is Node3D:
		inst.free()
		return null
	inst.position.y += float(spec.get("y", 0.0))
	inst.rotation_degrees.y += float(spec.get("yaw", 0.0))
	inst.scale *= float(spec.get("scale", 1.0))
	return inst


func prop(entry: Dictionary) -> Node3D:
	if entry.get("embedded", false):
		# Artwork already exists in the scenery. Preserve the interaction point.
		return Node3D.new()
	if entry.has("model"):
		var custom := _model(entry.model, entry)
		if custom:
			var pivot := Node3D.new()
			pivot.add_child(custom)
			return pivot
	var kind: String = entry.kind
	if kind == "talk":
		_box(Vector3(0, 0.68, 0), Vector3(0.14, 1.36, 0.14), WOOD)
		_box(Vector3(0, 1.08, 0), Vector3(1.38, 0.71, 0.19), WOOD)
		_box(Vector3(0, 1.08, 0.097), Vector3(1.28, 0.61, 0.03), CREAM)
		_box(Vector3(-0.12, 1.08, 0.12), Vector3(0.64, 0.18, 0.03), 0x28877e)
		_tri(Vector3(0.15, 1.31, 0.13), Vector3(0.52, 1.08, 0.13), Vector3(0.15, 0.85, 0.13), _color(0x28877e))
	elif kind == "storage":
		_box(Vector3(0, 0.52, 0), Vector3(0.8, 1.0, 0.6), 0x475572)
		_box(Vector3(0, 0.99, 0), Vector3(1.01, 0.82, 0.67), CREAM)
		_box(Vector3(0, 1.02, 0.345), Vector3(0.86, 0.6, 0.08), 0x184960)
		_box(Vector3(0, 1.02, 0.4), Vector3(0.71, 0.45, 0.05), 0x55d8d7)
		for i in 3:
			_box(Vector3((i - 1) * 0.21, 1, 0.43), Vector3(0.14, 0.18, 0.03), CREAM)
		_box(Vector3(0, 0.65, 0.36), Vector3(1.01, 0.12, 0.43), 0x345984)
		_box(Vector3(0, 0.73, 0.45), Vector3(0.6, 0.05, 0.17), 0xc1ecfa)
	else:
		_ring(Vector3(0, 0.08, 0), 0, 0.35, 0.39, 0x9448c8, 6)
		_ring(Vector3(0, 0.47, 0), 0.35, 0, 0.45, 0xff87df, 6)
		_ring(Vector3(0, 0.43, 0), 0.37, 0.37, 0.09, 0xffe393, 6)
	var result := _finish()
	shadow(result)
	return result


func _tree(p: Vector3, size: float) -> void:
	var s := size
	_ring(p + Vector3(0.25, 0.013, 0.1), s * 1.42, 0, 0, SHADE, 11, 0.76)
	_ring(p, 0.53*s, 0.23*s, 1.95*s, WOOD, 8)
	var leaf: int = [0x4cca83, 0x7ccd5d, 0x5ccb66, 0x5abb83][_rng.randi_range(0, 3)]
	for layer in 3:
		var y := s * (0.77 + layer * 0.78)
		var r := (1.48 - layer * 0.29) * s
		var base := p + Vector3.UP * y
		_ring(base, r * 0.51, r, 0.4*s, 0x298767, 9)
		var cover := _color(leaf).darkened(0.09 * (2 - layer)).to_rgba32() >> 8
		_ring(base + Vector3.UP * 0.4*s, r, r*0.73, 0.6*s, cover, 9)
		for j in 9:
			var angle := TAU * (j + 0.5) / 9
			var axis := Vector3(cos(angle), 0, sin(angle))
			var across := Vector3(-axis.z, 0, axis.x) * 0.335*r
			var b := base + Vector3.UP * 0.4*s + axis * 0.94*r
			var tip := b + axis * 0.09*r + Vector3.DOWN*(0.17+0.1*cos(j))*s
			var paint := _color(cover).darkened(0.09+0.095*cos(angle+0.5))
			_tri(b-across, b+across, tip, paint)
			_tri(b-across, b+across, b + Vector3.UP * 0.48*s - axis * 0.15*r, paint.lightened(0.06))
		_ring(base + Vector3.UP * s, r*0.73, 0, 0.64*s, 0x9edc5e if layer == 2 else cover, 9)


func _fence(p: Vector3, q: Vector3) -> void:
	var count := maxi(1, roundi(p.distance_to(q) / 1.8))
	for i in count + 1:
		var center := p.lerp(q, float(i) / count)
		_box(center + Vector3.UP*0.47, Vector3(0.21, 0.94, 0.21), 0xdca670)
		_box(center + Vector3.UP*0.92, Vector3(0.27, 0.11, 0.27), CREAM)
	for y in [0.34, 0.71]:
		_box((p+q)*0.5 + Vector3.UP*y, (p-q).abs() + Vector3(0.12, 0.18, 0.12), 0xffdb9d)


func _flowers(p: Vector3, count: int) -> void:
	var tint: int = [0xffe870, 0xff8881, 0xfffce8, 0xbb9bff][_rng.randi_range(0, 3)]
	for i in count:
		var center := p + Vector3(_rng.randf_range(-0.66, 0.66), _rng.randf_range(0.14, 0.31), _rng.randf_range(-0.48, 0.48))
		var root := Vector3(center.x, 0.007, center.z)
		_tri(root, root + Vector3(-0.23, 0.18, 0), center, _color(0x398c5a))
		_tri(root, root + Vector3(0.23, 0.2, 0), center, _color(0x419852))
		_ring(center, 0.14, 0, 0.055, tint, 6)
		_ring(center + Vector3.UP*0.05, 0.067, 0, 0.03, 0xffc345, 5)


func _house(p: Vector3, roof: int, clinic: bool) -> void:
	var trim := _color(roof).darkened(0.26).to_rgba32() >> 8
	_box(p + Vector3(0.18, 0, 0.3), Vector3(6.3, 0.032, 4.25), SHADE)
	_box(p + Vector3.UP*1.34, Vector3(5.7, 2.68, 3.7), CREAM)
	_box(p + Vector3.UP*0.23, Vector3(5.84, 0.46, 3.85), 0xc89b76)
	_box(p + Vector3.UP*2.53, Vector3(5.9, 0.37, 3.96), trim)
	_box(p + Vector3(1.96, 3.48, -0.53), Vector3(0.69, 1.9, 0.7), 0xcf7660)
	_box(p + Vector3(1.96, 4.43, -0.53), Vector3(0.83, 0.18, 0.85), CREAM)
	for sign_x in [-1, 1]:
		var x: float = 1.93 * sign_x
		_box(p + Vector3(x, 1.47, 1.94), Vector3(1.21, 1.41, 0.18), WOOD)
		_box(p + Vector3(x, 1.47, 2.05), Vector3(1.04, 1.24, 0.06), 0x76cce6)
		_box(p + Vector3(x, 1.47, 2.1), Vector3(0.09, 1.29, 0.08), CREAM)
		_box(p + Vector3(x, 1.51, 2.1), Vector3(1.1, 0.09, 0.08), CREAM)
		_box(p + Vector3(x, 0.8, 2.1), Vector3(1.46, 0.15, 0.28), CREAM)
		_box(p + Vector3(x, 0.62, 2.12), Vector3(1.32, 0.25, 0.24), 0xae6445)
		for pot in 5:
			var bud := p + Vector3(x+0.254*(pot-2),0.87,2.19)
			_ring(bud, 0.15, 0, 0.17, 0x4c9e5d, 6)
			_ring(bud + Vector3(0,0.08,0.02), 0.13, 0, 0.13, 0xffcc55 if pot%2 else 0xff7663, 6)
		# Reflected light on the upper window panes.
		var glass := p + Vector3(x,1.56,2.086)
		_tri(glass+Vector3(0.06,0,0),glass+Vector3(0.51,0.56,0),glass+Vector3(0.25,0.56,0),_color(0xb3ecf2))
		_box(p + Vector3(x,2.26,2.13), Vector3(1.38,0.13,0.26), 0xf7cb88)
		_box(p + Vector3(sign_x * 2.75, 1.4, 1.9), Vector3(0.16, 2.35, 0.2), WOOD)
		# Tile courses overlap at each ridge.
		for i in 5:
			var z: float = (i * 0.46 + 0.2) * sign_x
			var rot := Basis(Vector3.RIGHT, 0.57 * sign_x)
			_box(p + Vector3(0, 4.03 - absf(z)*0.64, z), Vector3(6.22, 0.27, 0.64), roof, rot)
			_box(p + Vector3(0, 3.95 - absf(z)*0.64, z + 0.22 * sign_x), Vector3(6.24, 0.2, 0.15), trim, rot)
			for joint in 8:
				var seam := Vector3(-2.83 + joint*0.75 + (i%2)*0.37, 0.139, 0)
				var origin := p + Vector3(0, 4.03 - absf(z)*0.64, z)
				_box(origin + rot * seam, Vector3(0.024,0.014,0.48), trim, rot)
		var gable := p + Vector3(2.88 * sign_x, 2.6, 0)
		_tri(gable + Vector3(0,0,-2.2), gable + Vector3(0,1.45,0), gable + Vector3(0,0,2.2), _color(CREAM))
	_box(p + Vector3(0,4.12,0), Vector3(6.42,0.29,0.36), trim)
	_box(p + Vector3(0,1.14,1.92), Vector3(1.63,2.28,0.22), WOOD)
	_box(p + Vector3(0,1.12,2.04), Vector3(1.32,2.03,0.07), trim)
	_box(p + Vector3(0,1.48,2.09), Vector3(1.02,0.82,0.09), 0xb1ecf2)
	_box(p + Vector3(0,1.48,2.15), Vector3(0.06,0.87,0.03), CREAM)
	_box(p + Vector3(0,1.48,2.15), Vector3(1.03,0.06,0.03), CREAM)
	_box(p + Vector3(0.42,0.88,2.1), Vector3(0.14,0.14,0.17), 0xffba41)
	_box(p + Vector3(0,0.08,2.16), Vector3(2,0.16,0.64), 0xf1c994)
	_box(p + Vector3(0,2.43,2.3), Vector3(2.29,0.22,1.24), CREAM, Basis(Vector3.RIGHT, 0.18))
	if clinic:
		_box(p + Vector3(0,3.1,2.33), Vector3(1.18,1.18,0.26), CREAM)
		_box(p + Vector3(0,3.1,2.5), Vector3(0.86,0.31,0.13), roof)
		_box(p + Vector3(0,3.1,2.5), Vector3(0.31,0.86,0.14), roof)
	else:
		for i in 9:
			_box(p + Vector3((i-4)*0.25,2.19,2.88), Vector3(0.25,0.35,0.12), roof if i%2 == 0 else CREAM)


func _grass(edge: Array) -> void:
	var x: float = edge[0]
	var z: float = edge[1]
	var width: float = edge[2] - x
	var length: float = edge[3] - z
	_box(Vector3(x + width*0.5, 0.006, z + length*0.5), Vector3(width, 0.008, length), 0x4dad5b)
	for i in int(width / 0.32):
		for j in int(length / 0.31):
			var root := Vector3(x + i*0.32 + _rng.randf_range(0.08,0.25), 0.01, z + j*0.31 + _rng.randf_range(0.09,0.25))
			for side in [-1, 0, 1]:
				var tip := root + Vector3(side*0.23 + _rng.randf_range(-0.06,0.06), _rng.randf_range(0.39,0.64), -0.07)
				var base: Vector3 = root + Vector3.RIGHT*0.08*side
				var blade := _color([0x257e58, 0x41ba5d, 0xa4e451][side+1])
				_tri(base - Vector3.RIGHT*0.15, base + Vector3.RIGHT*0.15, tip, blade)


func _compass(p: Vector3) -> void:
	_ring(p, 2.56, 0, 0, 0xcf9567, 24)
	_ring(p + Vector3.UP*0.002, 2.45, 0, 0, CREAM, 24)
	_ring(p + Vector3.UP*0.004, 2.17, 0, 0, 0x69b6b7, 24)
	_ring(p + Vector3.UP*0.006, 2.03, 0, 0, 0xffdfa3, 24)
	var center := p + Vector3.UP*0.008
	for i in 8:
		var axis := Vector3.RIGHT.rotated(Vector3.UP, TAU * i / 8)
		var side := axis.rotated(Vector3.UP, PI/2) * 0.31
		var point := center + axis * (1.95 if i%2 == 0 else 1.37)
		_tri(center + side + axis*0.76, point, center, _color(0x438a9e))
		_tri(center - side + axis*0.76, center, point, _color(0x77cbd0))
	_ring(center + Vector3.UP * 0.002, 0.8, 0, 0, CREAM, 12)


func _town(east_gate: bool) -> void:
	_box(Vector3(0, -0.014, -10.2), Vector3(4.06, 0.032, 32), 0xebbe87)
	_box(Vector3(0, -0.011, -10.2), Vector3(3.72, 0.03, 32), 0xffdca0)
	_box(Vector3(0, -0.01, 0), Vector3(16, 0.03, 4.8), 0xffdca0)
	for i in 40:
		var x := _rng.randf_range(-7.75, 7.75)
		var z := _rng.randf_range(-1.99, 2.01)
		_ring(Vector3(x,0.0065,z),_rng.randf_range(0.1,0.3),0,0,0xf5cb8e,6,0.6)
	_compass(Vector3(0, 0.008, 1.5))
	_fence(Vector3(-10,0,6.1), Vector3(10,0,6.1))
	for s in [-1, 1]:
		if s == 1 and east_gate:
			_fence(Vector3(10,0,6.1), Vector3(10,0,2))
			_fence(Vector3(10,0,-1), Vector3(10,0,-3))
			_box(Vector3(15, -0.015, 0.5), Vector3(14.04, 0.039, 3.03), 0xffdca0)
			_box(Vector3(16, -0.66, 0.5), Vector3(12, 1.31, 3.24), 0xd09672)
			for edge in [-1, 2]:
				_box(Vector3(10,1.2,edge), Vector3(0.14,2.4,0.14),WOOD)
				_box(Vector3(10,2.4,edge), Vector3(0.23,0.23,0.23),0xffc63f)
				var flag := Vector3(10, 2.34, edge)
				_tri(flag,flag + Vector3.DOWN*0.8,flag + Vector3(1.01,-0.37,0),_color(0xff6e59))
		else:
			_fence(Vector3(s*10,0,6.1), Vector3(s*10,0,-3))
		_fence(Vector3(s*2.5,0,-6), Vector3(s*2.5,0,-12))
		_flowers(Vector3(s*3.1,0,5.2),10)
		_flowers(Vector3(s*7.6,0,3),8)
		_flowers(Vector3(s*8.91,0,-1.26),7)
		_flowers(Vector3(s*2.3,0,-2.34),8)
		for i in 5:
			_tree(Vector3(s*(3.6 + 2.22*i), 0, -10.5), _rng.randf_range(1.05,1.54))
			_tree(Vector3(s*(3.3 + 2.03*i), 0, -13.4), _rng.randf_range(1.22,1.72))
		# Paired pennants frame the open route.
		_box(Vector3(s*2.18,1.47,-5.28),Vector3(0.13,2.94,0.13),WOOD)
		_box(Vector3(s*2.18,2.9,-5.28),Vector3(0.21,0.21,0.21),0xffc63f)
		var tip := Vector3(s*2.18, 2.74, -5.28)
		_tri(tip,tip + Vector3.DOWN*0.8,tip + Vector3(-s*1.01,-0.37,0),_color(0xff6e59))
	for i in 7:
		var p := Vector3(0, 0.006, -4.7-i*1.78)
		_box(p, Vector3(1.1,0.003,0.41), 0xedc182)


func _trail() -> void:
	_box(Vector3(0, -0.01, 3.3), Vector3(3.26,0.027,31.5), 0xfbd599)
	for j in 13:
		_tree(Vector3(-9.6 + _rng.randf_range(-0.48,0.44),0,j*2.02-11.34), _rng.randf_range(1.0,1.42))
	_fence(Vector3(8,0,11),Vector3(8,0,-12))
	_fence(Vector3(-8,0,-12),Vector3(8,0,-12))
	for s in [-1,1]:
		_fence(Vector3(s*2,0,11), Vector3(s*8,0,11))
	for i in 24:
		var p := Vector3(_rng.randf_range(-1.28,1.28),0.006,i-12)
		_ring(p, _rng.randf_range(0.23,0.57), 0, 0, 0xffe5ba, 6, 0.6)
	for z in [-10, -6, 1.6, 9]:
		_flowers(Vector3(-5,0,z),10)
		_flowers(Vector3(7.31,0,z),10)


func _boat(p: Vector3, s: float, tint: int) -> void:
	_ring(p, 0.99*s, 1.47*s, 0.44*s, WOOD, 8, 0.36)
	_ring(p + Vector3.UP*0.44*s, 1.51*s, 0, 0, 0xe7b16b, 8, 0.36)
	_box(p + Vector3(0,1.77,0)*s, Vector3(0.085,2.7,0.085)*s, WOOD)
	_tri(p + Vector3(0.08,3.01,0)*s,p + Vector3(0.08,0.84,0)*s,p + Vector3(1.43,0.84,0)*s, _color(CREAM))
	_tri(p + Vector3(-0.09,2.74,0)*s,p + Vector3(-0.09,0.9,0)*s,p + Vector3(-1.12,0.9,0)*s, _color(tint))
	_tri(p + Vector3(0,3.13,0)*s,p + Vector3(0,2.76,0)*s,p + Vector3(0.82,2.95,0)*s,_color(tint))
	_ring(p, 1.85*s, 1.77*s, 0, 0xaffff6, 12, 0.47)


func build(data: Dictionary, id: String) -> void:
	# Imported maps can replace the procedural backdrop while reusing all field logic.
	if not data.get("models", []).is_empty():
		for spec in data.models:
			var inst := _model(spec.file, spec)
			if inst:
				inst.position += Vector3(spec.at[0], 0, spec.at[1])
				add_child(inst)
		if get_child_count() > 0:
			return
	if data.has("scene"):
		var custom := _model(data.scene, data)
		if custom:
			add_child(custom)
			return
	_rng.seed = hash(id)
	var b: Array = data.bounds
	var width: float = b[2] - b[0] + 1.5
	var length: float = b[3] - b[1] + 1.5
	var center := Vector3((b[2]+b[0])*0.5, 0, (b[3]+b[1])*0.5)
	_box(center + Vector3.DOWN*1.7, Vector3(width + 55, 0.1, length + 55), 0x43c7d0)
	_box(center + Vector3.DOWN*1.61, Vector3(width+3.45,0.06,length+3.52), 0x94ede2)
	_box(center + Vector3.DOWN*1.57, Vector3(width+1.87,0.06,length+1.87), 0xe6fffb)
	_box(center + Vector3.DOWN*0.91, Vector3(width-0.45,1.74,length-0.45), 0xbc8d6b)
	_box(center + Vector3.DOWN*0.18, Vector3(width, 0.36, length), 0x9ddc71)
	for i in 245:
		var p := Vector3(_rng.randf_range(b[0],b[2]), 0.001, _rng.randf_range(b[1],b[3]))
		_ring(p, _rng.randf_range(0.06,0.38), 0, 0, 0xafe372 if i%3 else 0x8bce61, 5, 0.49)
	if id == "bellshore":
		_box(Vector3(0,-0.46,-18), Vector3(23,0.91,20), 0x9ddc71)
		var east_gate := false
		for entry in data.events:
			if entry.id == "gate_east":
				east_gate = true
		_town(east_gate)
	elif id == "trail":
		_box(Vector3(0,-0.52,15),Vector3(6,1.03,8),0x9ddc71)
		_trail()
	for house in data.get("houses", []):
		_house(Vector3(house.at[0], 0, house.at[1]), String(house.roof).hex_to_int(), house.kind == "heal")
	for patch in data.get("grass", []):
		_grass(patch)
	add_child(_finish())
	# Only trees on the walkable field need individual occlusion handling.
	for coords in data.get("trees", []):
		_tree(Vector3.ZERO, _rng.randf_range(0.89, 1.16))
		var canopy := _finish()
		if not _veil:
			_veil = canopy.get_active_material(0).duplicate()
			_veil.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			_veil.albedo_color.a = 0.105
		canopy.position = Vector3(coords[0], 0, coords[1])
		_canopies.append(canopy)
		add_child(canopy)
	for i in 460:
		var p := Vector3(_rng.randf_range(-24,24),-1.62,_rng.randf_range(-25,25))
		_ring(p, _rng.randf_range(0.14,0.93), 0, 0, 0xabf5f2 if i%3 else 0x64d5da, 6, 0.12)
	_glints = _finish()
	add_child(_glints)
	if id == "trail":
		_boat(Vector3(3.7,-1.54,-16), 1.15, 0xf75e42)
		_boat(Vector3(14,-1.54,1), 0.88, 0xffc044)
		_boat(Vector3(-3,-1.54,-20), 0.65, 0xffbd42)
	else:
		_boat(Vector3(-15.2,-1.54,-2.4), 0.94, 0xff6653)
		_boat(Vector3(14.2,-1.54,-6.5), 1.07, 0xffbb33)
	_boats = _finish()
	add_child(_boats)


func reveal_player(p: Vector3) -> void:
	for tree in _canopies:
		var offset := tree.position - p
		var obscures := absf(offset.x) < 1.47 and offset.z > 0.18 and offset.z < 3.66
		tree.material_override = _veil if obscures else null


func _process(delta: float) -> void:
	if _glints:
		_clock += delta
		_boats.position = Vector3(0.48*sin(_clock*0.4), 0.038*cos(1.7*_clock), 0)
		_glints.position = Vector3(0.45*sin(_clock), 0, 0.18*cos(_clock))
