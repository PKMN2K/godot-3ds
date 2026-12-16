extends "res://art/forms.gd"
## Static actor factories. Replace either factory to instantiate your own
## character scenes with a +Z forward axis and an origin between the feet.

const Actor := preload("res://art/actor.gd")
const ImportedActor := preload("res://art/imported_actor.gd")
const INK := 0x242039
const WHITE := 0xfffefa
const CREAM := 0xfff2cb
const NAVY := 0x203458
const ORANGE := 0xff7530
const SUN := 0xffd44e
const ROSE := 0xff8876

# Jacket, hair, skin, accent
const OUTFITS := {
	"hero": [0x2079db, 0x342038, 0xffbf8d, ORANGE],
	"guide": [0x30ada0, 0x574355, 0xc17c55, 0xffbb4b],
	"rival": [0xe63f4b, 0x53263e, 0xffb27b, 0x57e0db],
	"nurse": [0xfff2ea, 0xb3385e, 0xffc79c, 0xff5072],
	"shop": [0x5b5aaf, 0x422436, 0x995438, 0xffd75b],
	"trainer": [0xffae19, 0x212441, 0xd98857, 0x0c9b98]
}

static var hero_id := "hero"
var rig := Actor.new()


static func human(id: String) -> Node3D:
	if id == "hero":
		id = hero_id
	elif id == "hero_battle":
		id = hero_id + "_battle"
	var imported := ImportedActor.from_id(id)
	if imported:
		return imported
	id = id.trim_suffix("_battle")
	if not OUTFITS.has(id):
		id = "hero"
	var model = new()
	model._human(id)
	model.finish()
	return model.rig


static func creature(id: String) -> Node3D:
	var imported := ImportedActor.from_id(id)
	if imported:
		return imported
	var model = new()
	model._creature(id)
	model.finish()
	return model.rig


func _human(id: String) -> void:
	var outfit: Array = OUTFITS.get(id, OUTFITS.hero)
	var coat: int = outfit[0]
	var hair: int = outfit[1]
	var skin: int = outfit[2]
	var trim: int = outfit[3]
	var cap := id in ["hero", "trainer"]
	var pack := id in ["hero", "rival", "trainer"]
	rig.person = true
	rig.body = joint(rig, "Body", 0, 0.44, 0)
	form(NAVY, 0, 0.035, 0, 0.198, 0.116, 0.148, 0, 0, 0, PAD)
	form(coat, 0, 0.244, 0, 0.205, 0.222, 0.165, 0, 0, 0, PAD)
	form(NAVY, 0, 0.058, 0, 0.204, 0.04, 0.167, 0, 0, 0, PAD)
	form(WHITE, 0, 0.24, 0.157, 0.014, 0.18, 0.01, 0, 0, 0, PAD, 6)
	form(trim, 0, 0.427, 0, 0.201, 0.067, 0.189, 0, 0, 0, PAD)
	if pack:
		form(INK, 0, 0.216, -0.208, 0.195, 0.206, 0.118, 0, 0, 0, PAD)
		form(trim, 0, 0.226, -0.231, 0.18, 0.19, 0.111, 0, 0, 0, PAD)
		form(NAVY, 0, 0.137, -0.32, 0.153, 0.075, 0.054, 0, 0, 0, PAD)
		form(CREAM, 0, 0.282, -0.343, 0.053, 0.055, 0.011, 0, 0, 0, KITE, 4)
		for s in [-1, 1]:
			form(NAVY, s * 0.139, 0.269, 0.103, 0.04, 0.173, 0.04, -s * 7, 0, 0, PAD, 6)
			form(trim, s * 0.142, 0.22, 0.142, 0.028, 0.014, 0.01, 0, 0, 0, PAD, 6)
	else:
		form(trim, -0.09, 0.28, 0.145, 0.055, 0.033, 0.016, 0, 0, 0, PAD, 6)
		if id == "shop":
			form(trim, 0, 0.18, 0.142, 0.145, 0.198, 0.052, 0, 0, 0, PAD)
			form(coat, 0, 0.125, 0.192, 0.08, 0.054, 0.01, 0, 0, 0, PAD)
	for s in [-1, 1]:
		rig.legs.append(joint(rig.body, "Leg%d" % s, s * 0.099, -0.01, 0))
		form(NAVY, 0, -0.153, 0, 0.085, 0.184, 0.093, 0, 0, 0, PAD)
		form(WHITE, 0, -0.28, 0, 0.087, 0.034, 0.095, 0, 0, 0, PAD)
		form(trim, 0, -0.338, 0.027, 0.096, 0.079, 0.145, 0, 0, -s * 6, PEAR)
		form(WHITE, 0, -0.405, 0.027, 0.101, 0.025, 0.15, 0, 0, -s * 6, PAD)
		rig.arms.append(joint(rig.body, "Arm%d" % s, s * 0.206, 0.356, 0))
		form(coat, s * 0.023, -0.08, 0, 0.087, 0.163, 0.094, s * 8, 0, 0, PAD)
		form(trim, s * 0.04, -0.188, 0, 0.087, 0.038, 0.101, s * 8, 0, 0, PAD)
		form(skin, s * 0.057, -0.27, 0.013, 0.073, 0.091, 0.082)
	rig.head = joint(rig.body, "Head", 0, 0.74, 0.01)
	form(skin, 0, 0, 0, 0.321, 0.323, 0.31, 0, 0, 0, PEAR, 16)
	form(hair, 0, 0.04, -0.087, 0.351, 0.34, 0.301, 0, 0, 0, OVAL, 14)
	for s in [-1, 1]:
		form(skin, s * 0.313, -0.076, -0.007, 0.055, 0.073, 0.039)
		form(ROSE, s * 0.191, -0.127, 0.243, 0.047, 0.017, 0.011, 0, 0, s * 34)
		form(hair, s * 0.278, 0.056, 0.129, 0.061, 0.173, 0.097, -s * 9, 0, 0, PEAR)
		form(hair, s * 0.13, 0.059, 0.268, 0.072, 0.014, 0.013, s * 8, 0, s * 28)
		form(hair, s * 0.18, 0.14, 0.199, 0.106, 0.10, 0.067, -s * 21, 0, s * 22, PEAR)
		form(INK, s * 0.021, -0.155, 0.299, 0.027, 0.007, 0.009, s * 14)
	form(hair, -0.022, 0.168, 0.242, 0.137, 0.13, 0.064, -27, 0, 0, PEAR)
	if cap:
		form(trim, 0, 0.165, -0.02, 0.375, 0.046, 0.372, 0, 0, 0, PAD, 16)
		form(CREAM, 0, 0.217, -0.034, 0.387, 0.224, 0.387, 0, 0, 0, PEAR, 16)
		form(trim, 0, 0.436, -0.037, 0.055, 0.029, 0.055)
		form(trim, 0, 0.174, 0.315, 0.327, 0.033, 0.155, 0, 1, 0, OVAL, 16)
		form(coat, 0, 0.28, 0.316, 0.102, 0.092, 0.026, 0, -22, 0, KITE, 4)
		form(WHITE, 0, 0.284, 0.337, 0.051, 0.048, 0.014, 0, -22, 0, KITE, 4)
	elif id == "nurse":
		form(hair, 0, 0.116, -0.328, 0.186, 0.184, 0.182)
		form(WHITE, 0, 0.313, 0.113, 0.257, 0.119, 0.173, 0, 0, 0, PAD)
		form(trim, 0, 0.339, 0.285, 0.059, 0.062, 0.012, 0, 0, 0, KITE, 4)
	elif id == "guide":
		form(trim, 0, 0.18, -0.048, 0.478, 0.048, 0.46, 0, 0, 0, OVAL, 16)
		form(CREAM, 0, 0.278, -0.048, 0.345, 0.148, 0.333, 0, 0, 0, PAD, 16)
		form(coat, 0, 0.239, -0.048, 0.354, 0.04, 0.348, 0, 0, 0, PAD, 16)
	else:
		for s in [-1, 0, 1]:
			form(hair, s * 0.15, 0.254, 0.025, 0.18, 0.215, 0.185, 45 - s * 6, 0, 0, TUFT)
	rig.eyes = joint(rig.head, "Eyes", 0, -0.046, 0.282)
	for s in [-1, 1]:
		form(WHITE, s * 0.124, 0, 0, 0.064, 0.079, 0.021, 0, 0, s * 24)
		form(INK, s * 0.12, 0, 0.014, 0.043, 0.073, 0.019, 0, 0, s * 24)
		form(0x208bc5, s * 0.12, -0.04, 0.032, 0.027, 0.018, 0.006, 0, 0, s * 24)
		form(WHITE, s * 0.12 - 0.012, 0.027, 0.033, 0.016, 0.017, 0.008)


func _creature(id: String) -> void:
	match id:
		"sprig", "grove":
			_hare(id == "grove")
		"coal", "flare":
			_finch(id == "flare")
		"tide", "surf":
			_seal(id == "surf")
		"wool":
			_bee()
		"shale":
			_turtle()
		_:
			_cat()


func _eyes(x: float, y: float, z: float, iris: int, size := 1.0) -> void:
	rig.eyes = joint(rig.head, "Eyes", 0, y, z)
	for s in [-1, 1]:
		var px: float = x * s
		form(INK, px, 0, 0, 0.072 * size, 0.105 * size, 0.042, 0, 0, s * 26, OVAL, 12)
		form(iris, px, -0.049 * size, 0.031, 0.047 * size, 0.036 * size, 0.014, 0, 0, s * 26)
		form(WHITE, px - 0.015, 0.039 * size, 0.037 + s * 0.007, 0.03, 0.031, 0.012)
		form(WHITE, px + 0.018, 0.006, 0.039 - s * 0.009, 0.012, 0.012, 0.008)


func _hare(grown: bool) -> void:
	var mint := 0x5de5a6 if not grown else 0x42cd88
	var forest := 0x0b8063
	var lime := 0xc4f353
	rig.body = joint(rig, "Body", 0, 0.36, 0)
	form(mint, 0, 0, -0.055, 0.326, 0.335, 0.302, 0, 0, 0, PEAR, 14)
	form(CREAM, 0, -0.036, 0.157, 0.212, 0.247, 0.122)
	for s in [-1, 1]:
		form(forest, s * 0.168, 0.201, 0.077, 0.126, 0.213, 0.147, -s * 73, 0, 0, LEAF)
		rig.legs.append(joint(rig.body, "Leg%d" % s, s * 0.19, -0.11, -0.065))
		form(mint, 0, -0.052, 0, 0.153, 0.176, 0.185)
		form(CREAM, s * 0.02, -0.151, 0.13, 0.137, 0.102, 0.224, 0, 0, s * 12)
		rig.arms.append(joint(rig.body, "Arm%d" % s, s * 0.234, 0.092, 0.10))
		form(mint, -s * 0.01, -0.083, 0.052, 0.096, 0.158, 0.11, -s * 13, -28)
		form(CREAM, -s * 0.04, -0.155, 0.10, 0.088, 0.086, 0.102)
	rig.tail = joint(rig.body, "Tail", 0, 0, -0.27)
	form(CREAM, 0, -0.023, -0.132, 0.17, 0.162, 0.17)
	for s in [-1, 1]:
		form(lime, s * 0.095, 0.118, -0.154, 0.069, 0.128, 0.046, -s * 49, -17, 0, LEAF)
	rig.head = joint(rig.body, "Head", 0, 0.468, 0.047)
	form(mint, 0, 0, 0, 0.435, 0.37, 0.362, 0, 0, 0, PEAR, 18)
	for s in [-1, 1]:
		form(CREAM, s * 0.084, -0.145, 0.3, 0.133, 0.106, 0.074)
		form(ROSE, s * 0.29, -0.112, 0.269, 0.073, 0.031, 0.017, s * 16, 0, s * 39)
		form(forest, s * 0.065, 0.186, 0.287, 0.045, 0.097, 0.024, -s * 37, -20, 0, LEAF)
	form(INK, 0, -0.102, 0.363, 0.049, 0.032, 0.027, 180, 0, 0, TUFT)
	if grown:
		for i in range(8):
			var t := TAU * i / 8
			form(0xff9348, sin(t) * 0.1, 0.298 + cos(t) * 0.092, 0.218, 0.06, 0.08, 0.04, -45 * i)
		form(SUN, 0, 0.298, 0.248, 0.091, 0.087, 0.049)
	for s in [-1, 1]:
		rig.ears.append(joint(rig.head, "Ear%d" % s, s * 0.18, 0.24, -0.058))
		form(forest, s * 0.12, 0.245, 0, 0.156, 0.374, 0.101, -s * 27, -8, 0, LEAF)
		form(lime, s * 0.113, 0.22, 0.059, 0.109, 0.282, 0.053, -s * 27, -9, 0, LEAF)
		form(mint, s * 0.113, 0.2, -0.086, 0.036, 0.26, 0.016, -s * 27, -7, 0, LEAF)
		if grown:
			form(mint, s * 0.225, 0.083, -0.06, 0.108, 0.299, 0.074, -s * 71, 0, 0, LEAF)
	_eyes(0.188, -0.024, 0.31, 0x52d99e)


func _finch(grown: bool) -> void:
	var flame := 0xff7024 if not grown else 0xff5123
	var ember := 0xbe1c3b
	var plum := 0x502344
	rig.body = joint(rig, "Body", 0, 0.471, 0)
	form(ember, 0, 0.012, -0.055, 0.385, 0.379, 0.373, 0, 0, 0, PEAR, 14)
	form(SUN, 0, 0.051, 0.182, 0.299, 0.341, 0.16, 0, 0, 0, PEAR, 12)
	form(CREAM, 0, -0.033, 0.208, 0.254, 0.234, 0.154)
	rig.tail = joint(rig.body, "Tail", 0, -0.05, -0.24)
	for i in [-1, 0, 1]:
		form(flame if i != 0 else SUN, i * 0.12, 0.135, -0.28, 0.098, 0.398, 0.079, 0, -62, -i * 21, LEAF)
	for s in [-1, 1]:
		rig.legs.append(joint(rig.body, "Leg%d" % s, s * 0.16, -0.18, 0))
		form(ORANGE, 0, -0.13, 0, 0.071, 0.105, 0.071, 0, 0, 0, PAD)
		for i in [-1, 0, 1]:
			form(SUN, i * 0.068, -0.225, 0.075, 0.065, 0.068, 0.156, 0, 0, i * 18)
		rig.wings.append(joint(rig.body, "Wing%d" % s, s * 0.283, 0.102, 0))
		for i in range(3):
			var length := (0.39 if grown else 0.249) - 0.024 * i
			var angle: float = s * (116 - i * 10 if grown else 153 - i * 9)
			form(plum, s * (1.12 * length - 0.084), -0.14, -0.21 + i * 0.118, 0.108, length, 0.105, -angle, 0, 0, LEAF)
		form(ember, s * 0.122, -0.039, -0.056, 0.143, 0.243, 0.2, s * 32, 18)
		form(SUN, s * 0.212, -0.002, 0, 0.066, 0.143, 0.074, s * 28, 0, 0, LEAF)
	rig.head = joint(rig.body, "Head", 0, 0.434, 0.075)
	form(flame, 0, 0, 0, 0.448, 0.384, 0.39, 0, 0, 0, OVAL, 18)
	for s in [-1, 1]:
		form(CREAM, s * 0.144, -0.062, 0.273, 0.202, 0.19, 0.109, -s * 32, 0, s * 26)
		form(ember, s * 0.212, 0.081, 0.321, 0.047, 0.156, 0.039, -s * 69, 0, s * 26, LEAF)
		form(ember, s * 0.30, -0.15, 0.23, 0.061, 0.144, 0.051, -s * 67, 0, s * 36, TUFT)
		form(ember, s * 0.104, 0.391, -0.092, 0.133, 0.258, 0.116, -s * 20, -37, 0, TUFT)
	form(SUN, 0, 0.415, 0.027, 0.122, 0.293 if grown else 0.218, 0.142, 5, -25, 0, TUFT)
	form(ORANGE, 0, -0.153, 0.396, 0.103, 0.128, 0.065, 0, 89, 0, TUFT)
	form(SUN, 0, -0.098, 0.407, 0.117, 0.142, 0.073, 0, 102, 0, TUFT)
	_eyes(0.174, -0.037, 0.373, ORANGE, 0.89)


func _seal(grown: bool) -> void:
	var blue := 0x40b6ff if not grown else 0x2786dc
	var ice := 0xd1ffff
	var navy := 0x194389
	var crest := 0x33f3dc
	rig.body = joint(rig, "Body", 0, 0.382, 0)
	form(blue, 0, 0.041, -0.146, 0.394, 0.418, 0.53, 0, 18, 0, PEAR, 14)
	form(ice, 0, 0, 0.033, 0.333, 0.375, 0.384, 0, -13, 0, PEAR, 14)
	for s in [-1, 1]:
		form(crest, s * 0.252, 0.184, -0.386, 0.083, 0.088, 0.107, -s * 25, 0, 0, KITE, 6)
		rig.arms.append(joint(rig.body, "Flipper%d" % s, s * 0.264, 0.059, 0.079))
		form(navy, s * 0.137, -0.168, 0.037, 0.126, 0.273, 0.169, -s * 137, 8, 0, LEAF)
		form(blue, s * 0.115, -0.097, 0.024, 0.135, 0.237, 0.175, -s * 138, 8, 0, LEAF)
	rig.tail = joint(rig.body, "Tail", 0, -0.067, -0.39)
	form(blue, 0, 0.115, -0.243, 0.155, 0.356, 0.151, 0, -35, 0, TUFT)
	for s in [-1, 1]:
		form(navy, s * 0.137, 0.374, -0.413, 0.127, 0.256, 0.074, -s * 52, -19, 0, LEAF)
		form(crest, s * 0.118, 0.356, -0.449, 0.078, 0.199, 0.053, -s * 52, -19, 0, LEAF)
	rig.head = joint(rig.body, "Head", 0, 0.498, 0.136)
	form(blue, 0, 0, 0, 0.475, 0.434, 0.413, 0, 0, 0, OVAL, 18)
	form(ice, 0, -0.169, 0.269, 0.38, 0.218, 0.136, 0, 0, 0, OVAL, 16)
	for s in [-1, 1]:
		form(WHITE, s * 0.095, -0.121, 0.384, 0.148, 0.106, 0.094)
		form(ice, s * 0.22, 0.139, 0.347, 0.063, 0.028, 0.025, -s * 17, -22, s * 26)
		form(navy, s * 0.42, 0.085, -0.012, 0.116, 0.245, 0.116, s * 33, 0, 0, LEAF)
		if grown:
			form(crest, s * 0.478, 0.159, -0.062, 0.104, 0.302, 0.088, -s * 40, -21, 0, LEAF)
		for i in [0, 1]:
			form(navy, s * (0.129 + i * 0.043), -0.115 - 0.036 * i, 0.464 - i * 0.012, 0.012, 0.014, 0.011)
	form(navy, 0, -0.064, 0.464, 0.078, 0.057, 0.049, 180, 0, 0, TUFT)
	form(WHITE, -0.02, -0.038, 0.504, 0.021, 0.01, 0.009)
	form(crest, 0, 0.387, -0.025, 0.127, 0.207, 0.22, -28, -10, 0, TUFT)
	form(ice, 0, 0.257, 0.299, 0.075, 0.095, 0.042, 0, -34, 0, KITE, 6)
	_eyes(0.216, 0.006, 0.368, 0x39ccff)


func _bee() -> void:
	rig.hover = true
	rig.body = joint(rig, "Body", 0, 0.716, -0.055)
	form(INK, 0, -0.097, -0.13, 0.387, 0.356, 0.46, 0, 0, 0, OVAL, 16)
	form(SUN, 0, -0.102, -0.167, 0.396, 0.367, 0.132, 0, 0, 0, PAD, 16)
	form(SUN, 0, -0.092, -0.406, 0.307, 0.265, 0.182, 0, 0, 0, OVAL, 14)
	form(INK, 0, -0.124, -0.62, 0.116, 0.162, 0.123, 0, -112, 0, TUFT)
	for i in range(10):
		var t := TAU * i / 10
		form(CREAM, 0.356 * sin(t), -0.029 + 0.343 * cos(t), 0.075, 0.176, 0.171, 0.135)
	for s in [-1, 1]:
		for i in range(3):
			form(INK, s * (0.247 + i * 0.056), -0.328 + i * 0.079, -0.325 + 0.222 * i, 0.078, 0.114, 0.078, -s * 20)
		rig.wings.append(joint(rig.body, "Wing%d" % s, s * 0.21, 0.157, -0.162))
		form(0xb9ecff, s * 0.274, 0.155, -0.193, 0.143, 0.38, 0.079, -s * 60, -28, 0, OVAL)
		form(0xf4ffff, s * 0.288, 0.289, 0, 0.193, 0.461, 0.071, -s * 47, 0, 0, OVAL, 14)
	rig.head = joint(rig.body, "Head", 0, 0.104, 0.271)
	form(SUN, 0, 0, 0, 0.445, 0.39, 0.364, 0, 0, 0, OVAL, 16)
	for s in [-1, 1]:
		form(INK, s * 0.194, 0.369, 0.007, 0.037, 0.235, 0.037, -s * 24)
		form(INK, s * 0.284, 0.556, 0.012, 0.077, 0.079, 0.078)
		form(ROSE, s * 0.282, -0.126, 0.261, 0.072, 0.046, 0.019, 0, 0, s * 39)
	form(INK, 0, -0.088, 0.347, 0.061, 0.062, 0.016)
	form(ROSE, 0, -0.112, 0.358, 0.043, 0.029, 0.011)
	_eyes(0.189, 0, 0.317, 0x7a4960, 1.17)


func _turtle() -> void:
	var rock := 0x6b5f78
	var dusk := 0x424263
	var amber := 0xf4ad55
	rig.body = joint(rig, "Body", 0, 0.448, -0.078)
	form(amber, 0, -0.054, 0, 0.558, 0.251, 0.592, 0, 0, 0, OVAL, 10)
	form(dusk, 0, 0.107, 0, 0.581, 0.481, 0.626, 0, 0, 0, PEAR, 10)
	form(CREAM, 0, -0.007, 0, 0.61, 0.069, 0.648, 0, 0, 0, PAD, 10)
	for i in range(7):
		var angle := TAU * i / 7
		form(rock, sin(angle) * 0.355, 0.281, cos(angle) * 0.35, 0.219, 0.229, 0.219, 0, 12, rad_to_deg(angle), PAD, 6)
	form(0xb398a3, 0, 0.528, 0, 0.284, 0.245, 0.267, 0, 0, 0, TUFT, 6)
	for s in [-1, 1]:
		for q in [-1, 1]:
			rig.legs.append(joint(rig.body, "Leg%d%d" % [s, q], s * 0.319, -0.128, q * 0.278))
			form(rock, s * 0.039, -0.137, 0, 0.157, 0.188, 0.155, 0, 0, 0, PEAR, 8)
			for j in [-1, 1]:
				form(CREAM, s * 0.04 + j * 0.046, -0.274, 0.109, 0.043, 0.079, 0.044, 0, 75, 0, TUFT)
	rig.head = joint(rig.body, "Head", 0, 0.192, 0.512)
	form(0x90859f, 0, 0, 0, 0.383, 0.332, 0.347, 0, 0, 0, PEAR, 14)
	form(amber, 0, -0.167, 0.232, 0.282, 0.131, 0.126, 0, 0, 0, OVAL, 12)
	form(dusk, 0, 0.238, -0.016, 0.401, 0.183, 0.363, 0, 0, 0, PEAR, 8)
	form(amber, 0, 0.215, 0.336, 0.072, 0.099, 0.028, 0, -19, 0, KITE, 4)
	for s in [-1, 1]:
		form(dusk, s * 0.084, -0.147, 0.35, 0.022, 0.017, 0.012)
	_eyes(0.173, -0.001, 0.286, SUN, 0.86)


func _cat() -> void:
	var gold := 0xffc729
	var cacao := 0x613345
	rig.body = joint(rig, "Body", 0, 0.362, 0)
	form(gold, 0, 0.054, -0.062, 0.336, 0.345, 0.31, 0, 0, 0, PEAR)
	form(CREAM, 0, 0.116, 0.192, 0.229, 0.236, 0.131, 180, 0, 0, TUFT)
	rig.tail = joint(rig.body, "Tail", 0, -0.088, -0.18)
	form(cacao, 0.199, 0.154, -0.191, 0.082, 0.354, 0.078, -51, -34, 0, PAD, 6)
	form(cacao, 0.397, 0.383, -0.352, 0.087, 0.194, 0.076, 23, 0, 0, PAD, 6)
	form(gold, 0.536, 0.65, -0.36, 0.131, 0.329, 0.118, -47, 0, 0, TUFT, 6)
	for s in [-1, 1]:
		form(cacao, s * 0.241, 0.042, -0.189, 0.074, 0.067, 0.114, 0, 0, s * 35)
		rig.legs.append(joint(rig.body, "Leg%d" % s, s * 0.145, -0.113, 0.114))
		form(gold, 0, -0.033, 0, 0.099, 0.196, 0.128, 0, 0, 0, PAD)
		form(cacao, 0, -0.151, 0.035, 0.123, 0.099, 0.157)
	rig.head = joint(rig.body, "Head", 0, 0.454, 0.043)
	form(gold, 0, 0, 0, 0.453, 0.398, 0.381, 0, 0, 0, PEAR, 16)
	for s in [-1, 1]:
		form(CREAM, s * 0.087, -0.145, 0.327, 0.133, 0.104, 0.071)
		form(cacao, s * 0.383, 0.018, 0.164, 0.096, 0.099, 0.082, s * 48, 0, s * 63, KITE)
		form(cacao, s * 0.368, -0.131, 0.183, 0.09, 0.059, 0.096, s * 24, 0, s * 55, KITE)
	form(INK, 0, -0.112, 0.394, 0.054, 0.03, 0.023, 180, 0, 0, TUFT)
	form(CREAM, 0, 0.199, 0.303, 0.086, 0.135, 0.032, 0, -25, 0, KITE, 4)
	for s in [-1, 1]:
		rig.ears.append(joint(rig.head, "Ear%d" % s, s * 0.24, 0.191, 0))
		form(cacao, s * 0.062, 0.136, 0, 0.19, 0.306, 0.119, -s * 21, 0, 0, TUFT, 8)
		form(ORANGE, s * 0.063, 0.136, 0.071, 0.128, 0.24, 0.068, -s * 21, 0, 0, TUFT, 8)
	_eyes(0.188, -0.017, 0.326, 0x48b8de, 1.062)
