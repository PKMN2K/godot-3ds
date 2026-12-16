extends Node3D
## The root stays under the caller's control. Everything below it is animated locally.

var body: Node3D
var head: Node3D
var eyes: Node3D
var legs: Array[Node3D] = []
var arms: Array[Node3D] = []
var wings: Array[Node3D] = []
var ears: Array[Node3D] = []
var tail: Node3D
var hover := false
var person := false

var _walk := false
var _run := false
var _stride := 0.0
var _weight := 0.0
var _clock := 0.0
var _base := 0.0


func _ready() -> void:
	_base = body.position.y
	# Offset the loops of nearby actors without changing the game's RNG.
	_clock = fmod(float(get_instance_id() % 997) * 0.013, 6.0)


func set_walking(moving: bool, running: bool = false) -> void:
	_walk = moving
	_run = moving and running


func _process(delta: float) -> void:
	if not is_visible_in_tree():
		return
	_clock += delta
	_stride = fmod(_stride + delta * (16.0 if _run else 11.5), TAU)
	_weight = move_toward(_weight, (1.0 if _run else 0.7) if _walk else 0.0, delta * 6.0)
	var sway := sin(_clock * 2.9)
	var step := sin(_stride) * _weight
	var bob := absf(step) * (0.055 if person else 0.085)
	body.position.y = _base + bob + (sway * 0.06 if hover else 0.0)
	body.rotation.x = 0.17 * _weight * _weight
	body.rotation.y = step * 0.10
	# Keep feet planted during the idle breathing loop.
	body.scale.y = 1.0 + 0.012 * sway * (1.0 - _weight)
	head.rotation.x = (-0.21 if person else -0.07) - 0.025 * sway - 0.14 * _weight
	head.rotation.y = 0.075 * sin(_clock * 1.6) - step * 0.10
	head.rotation.z = 0.025 * sin(_clock * 1.8)
	eyes.scale.y = clampf(absf(fmod(_clock, 3.8) - 3.5) * 12.0, 0.11, 1.0)
	for i in legs.size():
		legs[i].rotation.x = step * (0.74 if i % 2 else -0.74)
	for i in arms.size():
		arms[i].rotation.x = step * (-0.78 if i % 2 else 0.78) - 0.10
		arms[i].rotation.z = (1.0 if i % 2 else -1.0) * (0.07 + sway * 0.04)
	for i in wings.size():
		var flap := 0.5 * sin(_clock * 26.0) if hover else sway * 0.105
		wings[i].rotation.z = (1.0 if i % 2 else -1.0) * flap
	for i in ears.size():
		var twitch := pow(maxf(0.0, sin(_clock * 1.7 + i)), 18.0) * 0.15
		ears[i].rotation.z = (1.0 if i % 2 else -1.0) * (sway * 0.06 - twitch)
	if tail:
		tail.rotation.y = 0.24 * sin(_clock * 4.1)
		tail.rotation.x = 0.09 * sway
