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
var _paint: Dictionary = {}
var _origin := Vector2.ZERO
var _extent := Vector2i.ZERO
var _solid := {}
var _batches := {}
var _ripples: Array[MultiMeshInstance3D] = []

# Painted ground sits just above the plaza mosaic, below actors' shadows.
const PAINT_Y := 0.019
const PALETTE := {"g":0x9ddc71, "p":0xffd699, "s":0xffebbd, "c":0x8a929b, "w":0x36b8c9, "b":0x885533}
const SIDES := [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]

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
	var model := MeshInstance3D.new()
	model.mesh = _take_mesh()
	return model


func _take_mesh() -> ArrayMesh:
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = _vertices
	arrays[Mesh.ARRAY_COLOR] = _colors
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	var material := StandardMaterial3D.new()
	material.vertex_color_use_as_albedo = true
	material.vertex_color_is_srgb = true
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	mesh.surface_set_material(0, material)
	_vertices.clear()
	_colors.clear()
	return mesh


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
				if not _paint.is_empty():
					# Retain the map's random sequence, but clear blades overlapping new terrain.
					if _covered(root) or _covered(tip) or _covered(base - Vector3.RIGHT*0.15) or _covered(base + Vector3.RIGHT*0.15):
						continue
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
	_paint = data.get("paint", {})
	_origin = Vector2(data.bounds[0], data.bounds[1])
	_extent = Vector2i(int(data.bounds[2] - _origin.x), int(data.bounds[3] - _origin.y))
	_backdrop(data, id)
	if not _paint.is_empty():
		_build_paint(hash(id))


func _backdrop(data: Dictionary, id: String) -> void:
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
	var island := id not in ["bellshore", "trail"] and not _paint.is_empty()
	for i in 460:
		var p := Vector3(_rng.randf_range(-24,24),-1.62,_rng.randf_range(-25,25))
		if island:
			p.x = center.x + p.x * (width + 28) / 48.0
			p.z = center.z + p.z * (length + 28) / 50.0
		_ring(p, _rng.randf_range(0.14,0.93), 0, 0, 0xabf5f2 if i%3 else 0x64d5da, 6, 0.12)
	_glints = _finish()
	add_child(_glints)
	if id == "trail":
		_boat(Vector3(3.7,-1.54,-16), 1.15, 0xf75e42)
		_boat(Vector3(14,-1.54,1), 0.88, 0xffc044)
		_boat(Vector3(-3,-1.54,-20), 0.65, 0xffbd42)
	elif island:
		_boat(Vector3(b[0] - 5.2, -1.54, center.z), 0.94, 0xff6653)
		_boat(Vector3(center.x + width * 0.23, -1.54, b[1] - 5.5), 1.07, 0xffbb33)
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
	_clock += delta
	for i in _ripples.size():
		_ripples[i].position.x = 0.067 * sin(1.55 * _clock + i * 2.0)
	if _glints:
		_boats.position = Vector3(0.48*sin(_clock*0.4), 0.038*cos(1.7*_clock), 0)
		_glints.position = Vector3(0.45*sin(_clock), 0, 0.18*cos(_clock))


# A cell is anchored at its top left. Subtract the map origin before flooring,
# including on maps extending west or north of the world origin.
func _tile(layer: String, cell: Vector2i) -> String:
	var rows: Array = _paint.get(layer, [])
	if cell.x < 0 or cell.y < 0 or cell.x >= _extent.x or cell.y >= _extent.y or cell.y >= rows.size():
		return "."
	var row: String = rows[cell.y]
	return row[cell.x] if cell.x < row.length() else "."


func paint_at(layer: String, point: Vector2) -> String:
	return _tile(layer, Vector2i((point - _origin).floor()))


func _covered(p: Vector3) -> bool:
	var cell := Vector2i((Vector2(p.x, p.z) - _origin).floor())
	return _tile("ground", cell) != "." or _tile("detail", cell) == "h"


func paint_blocks(p: Vector2, radius: float) -> bool:
	if _solid.is_empty():
		return false
	# Check only cells overlapping the player's circular footprint.
	var local := p - _origin
	var first := Vector2i((local - Vector2.ONE * radius).floor())
	var last := Vector2i((local + Vector2.ONE * radius).floor())
	for z in range(first.y, last.y + 1):
		for x in range(first.x, last.x + 1):
			if _solid.has(Vector2i(x, z)):
				var corner := Vector2(x, z)
				if local.distance_squared_to(local.clamp(corner, corner + Vector2.ONE)) < radius * radius:
					return true
	return false


func _flat(p: Vector3, width: float, length: float, rgb: int) -> void:
	var dx := Vector3.RIGHT * width * 0.5
	var dz := Vector3.BACK * length * 0.5
	_quad(p-dx-dz, p+dx-dz, p+dx+dz, p-dx+dz, _color(rgb))


# Sloping banks and foam are drawn only at exposed water edges. The same
# technique trims paths without seams between adjacent brush strokes.
func _rim(p: Vector3, cell: Vector2i, side: Vector2i, code: String) -> void:
	var water := code == "w"
	var across := Vector2i(-side.y, side.x)
	var left := 0.0 if _tile("ground", cell - across) in [code, "b"] else 1.0
	var right := 0.0 if _tile("ground", cell + across) in [code, "b"] else 1.0
	var outward := Vector3(side.x, 0, side.y)
	var along := Vector3(-side.y, 0, side.x)
	var edge := p + outward * 0.5 + Vector3.UP * 0.0006
	var a := edge - along * 0.5
	var b := edge + along * 0.5
	var width := 0.16 if water else 0.075
	var inner := edge - outward * width
	var c := inner + along * (0.5 - width * right)
	var d := inner - along * (0.5 - width * left)
	_quad(a, b, c, d, _color(0x85e4db if water else 0xe6b777))
	if water:
		var mid := edge - outward * 0.054 + Vector3.UP * 0.00035
		_quad(a, b, mid + along*(0.5 - 0.054*right), mid - along*(0.5 - 0.054*left), _color(0xe2fff2))


func _build_paint(seed_value: int) -> void:
	for z in _extent.y:
		for x in _extent.x:
			var cell := Vector2i(x, z)
			var ground := _tile("ground", cell)
			var detail := _tile("detail", cell)
			if ground == "w" or detail in ["t", "r", "f"] or _tile("block", cell) == "#":
				_solid[cell] = true
			var p := Vector3(_origin.x + x + 0.5, PAINT_Y, _origin.y + z + 0.5)
			var variant := posmod(hash(cell) ^ seed_value, 3)
			if PALETTE.has(ground):
				_flat(p, 1.0, 1.0, PALETTE[ground])
				if ground in ["w", "p"]:
					for side in SIDES:
						var other := _tile("ground", cell + side)
						if other != ground and other != "b":
							_rim(p, cell, side, ground)
				var across := false
				if ground == "b":
					# Planks run across the crossing, perpendicular to travel.
					var h := 0
					var v := 0
					for side in SIDES:
						var other := _tile("ground", cell + side)
						var score := 1 if other == "b" else (-1 if other == "w" else 0)
						if side.x:
							h += score
						else:
							v += score
					across = h > v
				_stamp(ground, variant, cell, p, across)
			if detail == "f":
				var joined := false
				for side in SIDES:
					if _tile("detail", cell + side) == "f":
						joined = true
						if side.x > 0 or side.y > 0:
							_stamp("rails", 0, cell, p + Vector3(side.x, 0, side.y)*0.5, side.y != 0)
				_stamp("post", 0, cell, p)
				if not joined:
					_stamp("rails", 0, cell, p)
			elif detail in ["t", "r", "x", "h"]:
				_stamp(detail, variant, cell, p)
	if not _vertices.is_empty():
		var tiles := _finish()
		tiles.name = "PaintedGround"
		add_child(tiles)
	_flush_stamps()


# Props of one style share a mesh. Each block of 16x16 cells has its own
# instance list so off-camera forest or grass need not be drawn.
func _stamp(code: String, variant: int, cell: Vector2i, p: Vector3, across := false) -> void:
	var style := code + str(variant)
	var chunk := Vector2i(cell.x >> 4, cell.y >> 4)
	if not _batches.has(style):
		_batches[style] = {}
	if not _batches[style].has(chunk):
		_batches[style][chunk] = []
	var basis := Basis(Vector3.UP, PI * 0.5) if across else Basis.IDENTITY
	_batches[style][chunk].append(Transform3D(basis, p))


func _flush_stamps() -> void:
	for style in _batches:
		_rng.seed = hash(style)
		_stamp_mesh(style.left(-1), int(style.right(1)))
		var mesh := _take_mesh()
		for chunk in _batches[style]:
			var transforms: Array = _batches[style][chunk]
			var batch := MultiMesh.new()
			batch.transform_format = MultiMesh.TRANSFORM_3D
			batch.mesh = mesh
			batch.instance_count = transforms.size()
			for index in transforms.size():
				batch.set_instance_transform(index, transforms[index])
			var node := MultiMeshInstance3D.new()
			node.multimesh = batch
			add_child(node)
			if style.begins_with("w"):
				_ripples.append(node)
	_batches.clear()


# Mesh coordinates are local to the middle of the painted cell.
func _stamp_mesh(code: String, variant: int) -> void:
	var dx := _rng.randf_range(-0.19, 0.19)
	var dz := _rng.randf_range(-0.19, 0.19)
	var spot := Vector3(dx, 0.0007, dz)
	match code:
		"g":
			_ring(spot, 0.10 + variant*0.043, 0, 0, 0xaee67d if variant else 0x90cf67, 6, 0.5)
			if variant == 1:
				_tri(spot, spot + Vector3(0.05,0,0), spot + Vector3(0.1,0.082,0), _color(0x68b364))
				_tri(spot, spot + Vector3(-0.06,0,0), spot + Vector3(-0.08,0.063,0), _color(0x77bd67))
		"p", "s":
			var pebble := 0xeac084 if code == "p" else 0xf2d5a1
			_ring(spot, 0.116, 0, 0, pebble, 6, 0.46)
			_ring(spot + Vector3(0.16, 0, -0.09), 0.04, 0, 0, pebble, 5, 0.65)
			if variant == 2:
				_ring(spot + Vector3(-0.13, 0, 0.12), 0.082, 0, 0, CREAM, 6, 0.54)
		"w":
			spot.x *= 0.77
			var light := 0x64d8d8 if variant else 0xaceeec
			_ring(spot, 0.116 + 0.05*variant, 0, 0, light, 6, 0.11)
			if variant == 0:
				_ring(spot + Vector3(-0.15,0,0.055), 0.076, 0, 0, 0xa3efec, 6, 0.16)
		"b":
			for i in 4:
				var mid := Vector3(0, 0.0006, (i - 1.5)*0.25)
				_flat(mid, 0.99, 0.224, [0xd59b63,0xe8b178,0xefc388][(i+variant)%3])
				_flat(mid + Vector3(0,0.0003,-0.078), 0.99, 0.029, 0xffd599)
				for side in [-1,1]:
					_flat(mid + Vector3(0.39*side, 0.0003, 0.025), 0.037, 0.045, 0x774c46)
		"c":
			for j in 2:
				for i in 2 + j:
					var half := j == 1 and i != 1
					var width := 0.214 if half else 0.464
					var x := (i-0.5)*0.5 if j == 0 else (i-1)*0.375
					var mid := Vector3(x, 0.0006, (j-0.5)*0.5)
					var shade: int = [0xaaaeb3,0xc6c2bb,0xc8ccd0,0xbdb7ae][(i+j+variant)%4]
					_flat(mid, width, 0.464, shade)
					_flat(mid + Vector3(0,0.00036,-0.197), width - 0.045, 0.032, 0xdcdcd1)
		"t":
			# Keep these trees shorter than the decorative forest so the player's
			# head remains visible when walking behind a dense row.
			_tree(Vector3.ZERO, 0.413 + 0.024*variant)
		"r":
			var h := 0.32 + variant*0.08
			_ring(Vector3(0.05,0.002,0.02), 0.46, 0, 0, 0x6e8472, 8, 0.88)
			_ring(Vector3.ZERO, 0.39, 0.42, h*0.5, 0x777c91, 7, 0.9)
			_ring(Vector3.UP*h*0.5, 0.42, 0.28, h*0.5, 0xacacb1, 7, 0.9)
			_ring(Vector3.UP*h, 0.28, 0, 0.078, 0xd2d1bf, 7, 0.9)
			var small := Vector3(-0.30,0,0.245)
			_ring(small, 0.18, 0.13, 0.15, 0x918c98, 6)
			_ring(small + Vector3.UP*0.15, 0.13, 0, 0.08, 0xbdc092, 6)
		"rails":
			for y in [0.28,0.56]:
				_box(Vector3(0,y,0), Vector3(0.99,0.095,0.06), 0xdcaa71)
			for side in [-1,1]:
				_box(Vector3(side*0.29,0.37,0.044), Vector3(0.13,0.67,0.053), CREAM)
				_ring(Vector3(side*0.29,0.705,0.044), 0.083, 0, 0.102, 0xffe6ba, 4, 0.6)
		"post":
			_box(Vector3(0,0.42,0), Vector3(0.19,0.84,0.18), 0xe7bb88)
			_box(Vector3(0,0.84,0), Vector3(0.236,0.09,0.226), CREAM)
		"x":
			for i in 5:
				var p := Vector3(cos(i*2.4),0,sin(i*2.4)) * 0.31 if i else Vector3.ZERO
				var bud := p + Vector3.UP*(0.17 + i*0.024)
				_tri(p, bud, p + Vector3(0.15,0.13,0), _color(0x40975e))
				_tri(p, p + Vector3(-0.15,0.1,0), bud, _color(0x347e53))
				_ring(bud, 0.124, 0, 0.048, [0xff7483,0xffebac,0xb0a8f4][(variant+(1 if i == 4 else 0))%3], 7)
				_ring(bud + Vector3.UP*0.04, 0.049, 0, 0.026, 0xffb031, 5)
		"h":
			_flat(Vector3.UP*0.0013, 1.0, 1.0, 0x4dad5b)
			for i in 3:
				for j in 3:
					var base := Vector3((i-1)*0.31, 0.0015, (j-1)*0.31 + _rng.randf_range(-0.028,0.028))
					for side in [-1,0,1]:
						var tip := base + Vector3(side*0.172, _rng.randf_range(0.38,0.61), -0.077)
						var edge := base + Vector3(0.046*side,0,0)
						var color := _color([0x257e58, 0x41ba5d, 0xa4e451][side+1])
						_tri(edge-Vector3.RIGHT*0.132, edge+Vector3.RIGHT*0.132, tip, color)
