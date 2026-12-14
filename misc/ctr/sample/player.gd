extends MeshInstance3D

# The same file runs in Godot and compiles to native ARM11 on export.
var hop_time: float = 0.0
var clock: float = 0.0

func _process(delta: float) -> void:
	var speed: float = 3.0
	if Input.is_action_pressed("ui_cancel"):
		speed = 5.0
	var east: float = Input.get_axis("ui_left", "ui_right")
	var south: float = Input.get_axis("ui_up", "ui_down")
	var distance: float = speed * delta
	position.x += east * distance
	position.z += south * distance
	if absf(east) > absf(south):
		if east > 0.0:
			rotation.y = PI * 0.5
		else:
			rotation.y = -PI * 0.5
	elif south < 0.0:
		rotation.y = PI
	elif south > 0.0:
		rotation.y = 0.0

	clock += delta * speed
	if Input.is_action_just_pressed("ui_accept"):
		hop_time = 0.38
	if hop_time > 0.0:
		position.y = 0.49 + 0.55 * sin(hop_time * PI / 0.38)
		hop_time -= delta
	else:
		position.y = 0.49 + 0.025 * sin(clock * 2.0)
