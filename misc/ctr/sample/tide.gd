extends MeshInstance3D

var phase: float = 0.0

func _process(delta: float) -> void:
	phase += delta
	position.x = -1.68 + 0.62 * cos(phase * 1.8)
