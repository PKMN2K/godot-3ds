extends RefCounted
## Loft a profile around Y. Every shape attached to a joint shares one indexed
## mesh and a single material, including the painted details and eye highlights.

# Each pair is (fraction of height, fraction of radius). Shapes span -1 to 1.
const OVAL := [-1.0, 0.0, -0.84, 0.54, -0.47, 0.88, 0.0, 1.0, 0.47, 0.88, 0.84, 0.54, 1.0, 0.0]
const PAD := [-1.0, 0.0, -0.99, 0.81, -0.66, 1.0, 0.66, 1.0, 0.99, 0.81, 1.0, 0.0]
const PEAR := [-1.0, 0.0, -0.84, 0.72, -0.44, 0.99, 0.16, 0.95, 0.75, 0.69, 1.0, 0.0]
const LEAF := [-1.0, 0.0, -0.74, 0.70, -0.24, 1.0, 0.27, 0.89, 0.73, 0.5, 1.0, 0.0]
const TUFT := [-1.0, 0.0, -0.72, 0.97, -0.18, 0.92, 0.44, 0.6, 1.0, 0.0]
const KITE := [-1.0, 0.0, 0.0, 1.0, 1.0, 0.0]

var _joint: MeshInstance3D
var _points := PackedVector3Array()
var _normals := PackedVector3Array()
var _colors := PackedColorArray()
var _indices := PackedInt32Array()
var _material := StandardMaterial3D.new()


func _init() -> void:
	_material.vertex_color_use_as_albedo = true
	_material.vertex_color_is_srgb = true
	_material.roughness = 1.0
	_material.metallic_specular = 0.12


func joint(parent: Node3D, label: String, x: float, y: float, z: float) -> MeshInstance3D:
	finish()
	_joint = MeshInstance3D.new()
	_joint.name = label
	_joint.position = Vector3(x, y, z)
	parent.add_child(_joint)
	return _joint


func finish() -> void:
	if _points.is_empty():
		return
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = _points
	arrays[Mesh.ARRAY_NORMAL] = _normals
	arrays[Mesh.ARRAY_COLOR] = _colors
	arrays[Mesh.ARRAY_INDEX] = _indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	mesh.surface_set_material(0, _material)
	_joint.mesh = mesh
	_points.clear()
	_normals.clear()
	_colors.clear()
	_indices.clear()


# Dimensions are radii. Angles are in degrees. +Z faces the viewer.
func form(rgb: int, x: float, y: float, z: float, rx: float, ry: float, rz: float,
		roll := 0.0, pitch := 0.0, yaw := 0.0, shape := OVAL, sides := 10) -> void:
	var rot := Basis.from_euler(Vector3(pitch, yaw, roll) * PI / 180.0)
	var center := Vector3(x, y, z)
	var radii := Vector3(rx, ry, rz)
	var paint := Color.hex((rgb << 8) | 0xff)
	for j in range(0, shape.size(), 2):
		var h: float = shape[j]
		var r: float = shape[j + 1]
		var lo := maxi(0, j - 2)
		var hi := mini(shape.size() - 2, j + 2)
		var dh: float = shape[hi] - shape[lo] if r > 0 else 0.0
		var dr: float = shape[hi + 1] - shape[lo + 1]
		var ring := _points.size()
		var color := paint.darkened(0.085 * (1.0 - h))
		for i in sides:
			var a := TAU * i / sides
			var radial := Vector3(sin(a), 0, cos(a))
			_points.append(center + rot * ((radial * r + Vector3.UP * h) * radii))
			_normals.append(rot * ((radial * dh - Vector3.UP * dr) / radii).normalized())
			_colors.append(color)
			if j == 0:
				continue
			var b := ring + i
			var c := ring + ((i + 1) % sides)
			if r > 0.0:
				_indices.append(b - sides)
				_indices.append(b)
				_indices.append(c)
			if shape[j - 1] > 0.0:
				_indices.append(b - sides)
				_indices.append(c)
				_indices.append(c - sides)
