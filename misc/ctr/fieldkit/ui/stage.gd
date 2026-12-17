extends Node3D
const Context = preload("res://mte/context.gd")
## The same clearing is used for the partner choice and every battle.
## The camera, sun and props live on this branch so the field can be hidden intact.

const Cast = preload("res://art/cast.gd")
const TILT := 17.0
const HEIGHT := 5.625 # 10 units across at 16:9
const PAD := 0.085
const ALLY := Vector3(-2.7, PAD, 3.05)
const FOE := Vector3(2.3, PAD, -0.8)
const PAIR := [Vector3(-1.7, PAD, 2.45), Vector3(1.7, PAD, 2.45)]
const SLOTS := [Vector3(-3.2, PAD, 2.45), Vector3(0, PAD, 2.45), Vector3(3.2, PAD, 2.45)]

var _camera := Camera3D.new()
var _members: Array[Node3D] = []
var _ids: Array = []
var _choice := -1
var _layout := ""
var _positions: Array = []
var _marker: Node3D
var _pads: Node3D
var _flash: Node3D
var _projectile: Node3D
var _sparkles: Node3D
var _motion: Tween
var _clock := 0.0
var _boat: Node3D

# Batch the hand-coloured scenery so each static group costs a single draw call.
var _points := PackedVector3Array()
var _colours := PackedColorArray()
var _paint := StandardMaterial3D.new()
var _rng := RandomNumberGenerator.new()


func _ready() -> void:
	name = "Headland"
	_paint.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_paint.vertex_color_use_as_albedo = true
	_paint.vertex_color_is_srgb = true
	_paint.cull_mode = BaseMaterial3D.CULL_DISABLED
	_camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	_camera.size = HEIGHT
	_camera.rotation_degrees.x = -TILT
	_camera.position = _camera.basis.z * 20.0
	var sky := Environment.new()
	sky.background_mode = Environment.BG_COLOR
	sky.background_color = Color("70cbe9")
	sky.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	sky.ambient_light_color = Color("e2efff")
	sky.ambient_light_energy = 0.61
	_camera.environment = sky
	add_child(_camera)
	var sun := DirectionalLight3D.new()
	sun.light_color = Color("fff0d6")
	sun.light_energy = 0.71
	sun.rotation_degrees = Vector3(-50, -34, 0)
	add_child(sun)
	_rng.seed = 629
	_headland()
	_meadow()
	_batch("Coast")
	_sailboat()
	_boat = _batch("Dinghy")
	_boat.position = Vector3(-2.63, -0.13, -5.3)
	_annulus(1.28, 1.37, 0.005, Color("fff8ba"))
	_annulus(1.37, 1.40, 0.005, Color("ffa64c"))
	for side in [-1.0, 1.0]:
		_star(Vector3(side * 1.13, 0.35, 0.46), 0.14, Color("fffac9"))
		_star(Vector3(side * 1.04, 0.56, 0.46), 0.055, Color.WHITE)
	_marker = _batch("Selection")
	for i in 8:
		var a := TAU * i / 8.0
		var ray := Vector3(cos(a), sin(a), 0)
		var across := Vector3(-ray.y, ray.x, 0) * 0.10
		var mid := ray * 0.55
		_tri(ray * 0.18, mid + across, mid - across, Color.WHITE)
		_tri(ray * (0.8 if i % 2 else 1.04), mid + across, mid - across, Color("ffde74"))
	_flash = _batch("Impact")
	_projectile = _make_projectile()
	_star(Vector3.UP * 0.28, 0.21, Color("fff6ae"))
	for side in [-1, 1]:
		_star(Vector3(side * 0.45, 0, 0), 0.16, Color("ffe15a"))
		_star(Vector3(side * 0.62, -0.22, 0), 0.09, Color.WHITE)
	_sparkles = _batch("Caught")
	_flash.visible = false
	_marker.visible = false
	set_enabled(false)


func set_enabled(on: bool) -> void:
	visible = on
	_camera.current = on
	process_mode = Node.PROCESS_MODE_INHERIT if on else Node.PROCESS_MODE_DISABLED
	if not on:
		_reset([], "", [])


func introduction(creature: String, portrait: bool) -> void:
	# Raise the subject above the dialogue panel and clear any previous selection.
	set_enabled(true)
	var ids := []
	var layout := "trainers"
	var location := Vector3(0, PAD, 0.1)
	if creature != "":
		ids.append(creature)
		layout = "starters"
		if portrait:
			location.x = 1.3
	elif not portrait:
		ids.append("guide_battle")
	_reset(ids, layout, [location])
	if not ids.is_empty():
		_place(0, -0.15, 1.18)


func starters(ids: Array, selected: int) -> void:
	_show_choices(ids, selected, "starters")


func trainers(ids: Array, selected: int) -> void:
	_show_choices(ids, selected, "trainers")


func _show_choices(ids: Array, selected: int, layout: String) -> void:
	if selected < 0 or selected >= ids.size():
		return
	if ids.size() > 3:
		# Larger rosters can cycle through individual previews.
		_show_choices([ids[selected]], 0, layout)
		return
	set_enabled(true)
	if _ids != ids or layout != _layout:
		_reset(ids, layout, [[SLOTS[1]], PAIR, SLOTS][ids.size() - 1])
		for i in ids.size():
			_platform(_positions[i], 1.22)
			_place(i, -_positions[i].x * 0.1, 1.05)
		_pads = _batch("Choices")
	if _choice == selected:
		return
	_cancel_motion()
	_choice = selected
	_marker.visible = true
	_marker.position = _positions[selected]
	var lead := _members[selected]
	_motion = create_tween()
	_motion.tween_property(lead, "position:y", PAD + 0.2, 0.15).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	_motion.tween_property(lead, "position:y", PAD, 0.18).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN)


func duel(hero_id: String, rival_id: String) -> void:
	set_enabled(true)
	var ids := [hero_id, rival_id]
	if ids == _ids and _layout == "duel":
		return
	_reset(ids, "duel", PAIR)
	for i in 2:
		_platform(PAIR[i], 1.32)
		_place(i, 0.44 if i == 0 else -0.44, 1.31)
	_pads = _batch("Duel")


func combat(ally_id: String, foe_id: String) -> void:
	set_enabled(true)
	var ids := [ally_id, foe_id]
	if ids == _ids and _layout == "combat":
		return
	_reset(ids, "combat", [ALLY, FOE])
	_platform(ALLY, 1.58)
	_platform(FOE, 1.34)
	_pads = _batch("Battle")
	_place(0, PI - 0.84, 1.14)
	_place(1, -0.64, 1.0)


func emote(index: int, animation: String) -> bool:
	if index < 0 or index >= _members.size():
		return false
	var actor := _members[index].get_child(0)
	if actor.has_method("play"):
		return actor.call("play", animation) == true
	return false


func hit(foe: bool) -> void:
	if _layout != "combat":
		return
	_cancel_motion()
	var target := _members[int(foe)]
	var attacker := _members[int(not foe)]
	var windup := 0.29 if emote(int(not foe), "move") else 0.08
	var start := attacker.position
	var end := target.position
	var direction := (end - start).normalized()
	_flash.position = end + Vector3(0, 0.92, 0.88)
	_flash.scale = Vector3.ONE * 0.4
	_motion = create_tween()
	_motion.tween_property(attacker, "position", start - direction * 0.18, windup)
	_motion.tween_property(attacker, "position", start + direction * 0.86 + Vector3.UP * 0.12, 0.11)
	_motion.tween_callback(_flash.show)
	_motion.tween_callback(emote.bind(int(foe), "damage"))
	_motion.tween_property(target, "position", end + direction * 0.25 + Vector3.UP * 0.12, 0.10)
	_motion.parallel().tween_property(_flash, "scale", Vector3.ONE, 0.10)
	_motion.parallel().tween_property(attacker, "position", start, 0.20)
	_motion.parallel().tween_callback(_flash.hide).set_delay(0.12)
	_motion.parallel().tween_property(target, "position", end, 0.16).set_delay(0.10)


# The optional field pickup is authored with its origin at the ground. Center
# it for rotation and suppress its baked shadow while it is airborne.
func _make_projectile() -> Node3D:
	var path := "res://models/terrain/pickup.glb"
	var model := Context.model_instance(path)
	if model:
		var pivot := Node3D.new()
		pivot.name = "Capsule"
		add_child(pivot)
		pivot.add_child(model)
		model.position.y = -0.226
		for mesh in model.find_children("*", "MeshInstance3D", true, false):
			for i in mesh.get_surface_override_material_count():
				var material: Material = mesh.get_active_material(i)
				if material and material.resource_name == "Ground shadow":
					var clear := StandardMaterial3D.new()
					clear.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
					clear.albedo_color = Color.TRANSPARENT
					mesh.set_surface_override_material(i, clear)
		return pivot
	# The portable version uses a cut crystal with a gold band.
	for i in 6:
		var a := _radial(TAU * i / 6) * 0.22
		var b := _radial(TAU * (i + 1) / 6) * 0.22
		var rim := Vector3.UP * 0.036
		_tri(a + rim, b + rim, Vector3.UP * 0.28, Color("5debf2") if i % 2 else Color("daffff"))
		_tri(a - rim, b - rim, Vector3.DOWN * 0.25, Color("3b82db") if i % 2 else Color("7342bf"))
		_strip(a + rim, b + rim, a - rim, b - rim, Color("fffbbc"), Color("ffa138"))
	return _batch("Prism")


func capture(caught: bool) -> void:
	if _layout != "combat":
		return
	_cancel_motion()
	_motion = create_tween()
	_motion.tween_method(_capture_pose.bind(caught), 0.0, 1.05, 1.05)


# Derive every pose from elapsed time so a slow frame can skip a bounce
# without skipping the result. Effects are shared across every encounter.
func _capture_pose(t: float, caught: bool) -> void:
	var target := _members[1]
	var contact := FOE + Vector3(0, 1.10, 0.45)
	var floor_point := FOE + Vector3.UP * 0.25
	var flight := clampf(t / 0.34, 0, 1)
	var shrink := clampf((t - 0.34) / 0.12, 0, 1)
	var drop := clampf((t - 0.46) / 0.14, 0, 1)
	var bounce := clampf((t - 0.60) / 0.18, 0, 1)
	var wobble := clampf((t - 0.78) / 0.10, 0, 1)
	var reveal := clampf((t - 0.88) / 0.17, 0, 1)
	_projectile.position = Vector3(-4.8, 1.0, 3.4).lerp(contact, flight)
	_projectile.position.y += 4.4 * flight * (1.0 - flight)
	_projectile.position = _projectile.position.lerp(floor_point, drop * drop)
	_projectile.position.y += 1.14 * bounce * (1.0 - bounce)
	_projectile.rotation.z = -TAU * flight + 0.4 * sin(TAU * wobble)
	_projectile.visible = caught or reveal <= 0
	var size := 1.0 - shrink + (0.0 if caught else reveal)
	target.visible = size > 0.001
	target.scale = Vector3.ONE * maxf(0.001, size)
	target.position = FOE.lerp(_projectile.position, 1.0 - size)
	var burst := sin(PI * shrink) + (0.0 if caught else sin(PI * reveal))
	_flash.visible = burst > 0.001
	_flash.position = contact + Vector3.BACK * 0.46
	_flash.scale = Vector3.ONE * maxf(0.001, burst)
	_sparkles.visible = caught and reveal > 0
	_sparkles.position = floor_point + Vector3.UP * (0.22 + reveal * 0.39)
	_sparkles.scale = Vector3.ONE * (0.6 + reveal * 0.4)


func _cancel_motion() -> void:
	if _motion and _motion.is_valid():
		_motion.kill()
	_flash.visible = false
	_projectile.visible = false
	_sparkles.visible = false
	if _layout == "combat":
		_members[1].scale = Vector3.ONE
		_members[1].show()
	for i in _members.size():
		_members[i].position = _positions[i]


func _reset(ids: Array, layout: String, positions: Array) -> void:
	_cancel_motion()
	for member in _members:
		member.hide()
		member.queue_free()
	if _pads:
		_pads.hide()
		_pads.queue_free()
		_pads = null
	_members.clear()
	_choice = -1
	_marker.visible = false
	_ids = ids.duplicate()
	_layout = layout
	_positions = positions


func _place(index: int, yaw: float, size: float) -> void:
	var pivot := Node3D.new()
	pivot.position = _positions[index]
	pivot.rotation.y = yaw
	pivot.scale = Vector3.ONE * size
	if _layout in ["trainers", "duel"]:
		pivot.add_child(Cast.human(_ids[index]))
	else:
		pivot.add_child(Cast.creature(_ids[index]))
	add_child(pivot)
	_members.append(pivot)


func _process(delta: float) -> void:
	_clock += delta
	_boat.position.y = -0.13 + 0.023 * sin(1.6 * _clock)
	_boat.position.x = -2.63 + 0.23 * sin(0.31 * _clock)
	_boat.rotation.z = 0.055 * sin(1.6 * _clock)
	if _choice >= 0:
		_marker.scale = Vector3.ONE * (1.0 + 0.025 * sin(4.0 * _clock))
		for i in _members.size():
			var size := 1.18 if i == _choice else 1.02
			if _layout == "trainers":
				size *= 1.13
			var actor := _members[i]
			actor.scale = actor.scale.lerp(Vector3.ONE * size, 1.0 - exp(-15.0 * delta))


func _batch(label: String) -> MeshInstance3D:
	var data := []
	data.resize(Mesh.ARRAY_MAX)
	data[Mesh.ARRAY_VERTEX] = _points
	data[Mesh.ARRAY_COLOR] = _colours
	var surface := ArrayMesh.new()
	surface.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, data)
	var prop := MeshInstance3D.new()
	prop.name = label
	prop.mesh = surface
	prop.material_override = _paint
	add_child(prop)
	_points = PackedVector3Array()
	_colours = PackedColorArray()
	return prop


func _tri(a: Vector3, b: Vector3, c: Vector3, color: Color) -> void:
	_points.append_array(PackedVector3Array([a, b, c]))
	_colours.append_array(PackedColorArray([color, color, color]))


func _strip(a: Vector3, b: Vector3, c: Vector3, d: Vector3, top: Color, bottom: Color) -> void:
	_points.append_array(PackedVector3Array([a, b, c, c, b, d]))
	_colours.append_array(PackedColorArray([top, top, bottom, bottom, top, bottom]))


func _star(p: Vector3, size: float, color: Color) -> void:
	var left := p - Vector3.RIGHT * size * 0.55
	var right := p + Vector3.RIGHT * size * 0.55
	_tri(p + Vector3.UP * size, left, right, color)
	_tri(p - Vector3.UP * size, left, right, color)


func _radial(a: float) -> Vector3:
	return Vector3(cos(a), 0, sin(a))


func _annulus(inner: float, outer: float, height: float, color: Color, at := Vector3.ZERO) -> void:
	var center: Vector3 = at + Vector3.UP * height
	for i in 48:
		var a := _radial(TAU * i / 48)
		var b := _radial(TAU * (i + 1) / 48)
		_strip(center + a * inner, center + b * inner, center + a * outer, center + b * outer, color, color)


func _platform(at: Vector3, radius: float) -> void:
	for i in 48:
		var a := _radial(TAU * i / 48) * radius
		var b := _radial(TAU * (i + 1) / 48) * radius
		var left := at + a
		var right := at + b
		_strip(left, right, left - Vector3.UP * PAD, right - Vector3.UP * PAD, Color("79b85a"), Color("629f60"))
		_tri(at, left, right, Color("b9dd68"))
	_annulus(radius * 0.89, radius * 0.98, 0.003, Color("e3ee8a"), at)
	_annulus(0, 0.69, 0.005, Color("9acc60"), at)
	_annulus(0, 0.56, 0.007, Color("75b158"), at)
	_annulus(0, 0.39, 0.009, Color("629c51"), at)


# Polygon ribbons for the sky, the water and each depth layer of grass.
func _band(a: Vector3, b: Vector3, start: Color, end: Color) -> void:
	var x := Vector3.RIGHT * 5.2
	_strip(a - x, a + x, b - x, b + x, start, end)


func _headland() -> void:
	_band(Vector3(0, 0.29, -9), Vector3(0, -1.3, -9), Color("58c5ef"), Color("ffffdf"))
	for i in 9:
		var p := Vector3(_rng.randf_range(-5, 5), _rng.randf_range(-0.28, 0.23), -8.4)
		for j in 4:
			_oval(p + Vector3.RIGHT * 0.23 * j, 0.36, 0.14 if j == 1 else 0.071, Color("fffbec"))
	for i in 11:
		var p := Vector3(i - 5, -0.57, -7.6)
		var height := 0.28 + 0.14 * cos(i * 1.5)
		_oval(p, 0.9, height, Color("86c6d6"))
		_oval(p + Vector3(0.52, 0.03, 0.07), 0.61, height * 0.63, Color("6db6c9"))
	_band(Vector3(0, -0.18, -7), Vector3(0, -0.18, -2.2), Color("51b4d4"), Color("8aefe0"))
	for i in 76:
		var center := Vector3(_rng.randf_range(-5, 5), -0.176, _rng.randf_range(-7, -3.55))
		var span := Vector3.RIGHT * _rng.randf_range(0.04, 0.35)
		_tri(center - span, center + span, center + Vector3.BACK * 0.047, Color("c8fcf2"))
	# Striped lighthouse on a rocky islet.
	var base := Vector3(0.34, -0.17, -5.4)
	_frustum(base, 0.91, 0.46, 0.16, Color("559b9b"))
	_frustum(base + Vector3.UP * 0.16, 0.49, 0.34, 0.055, Color("9cd276"))
	for i in 3:
		var paint := Color("ed6653") if i == 1 else Color("fffbe4")
		_frustum(base + Vector3.UP * (0.215 + 0.23 * i), 0.22 - 0.025 * i, 0.195 - 0.025 * i, 0.23, paint)
	_oval(base + Vector3(0, 0.73, 0.18), 0.037, 0.052, Color("467395"))
	_oval(base + Vector3(0, 0.35, 0.22), 0.052, 0.089, Color("467395"))
	_frustum(base + Vector3.UP * 0.905, 0.20, 0.20, 0.05, Color("3a6e8b"))
	_frustum(base + Vector3.UP * 0.955, 0.13, 0.13, 0.15, Color("ffdf80"))
	_frustum(base + Vector3.UP * 1.105, 0.20, 0, 0.16, Color("e55950"))


func _oval(p: Vector3, w: float, h: float, tint: Color) -> void:
	var last := p + Vector3.RIGHT * w
	for i in range(1, 13):
		var angle := i * TAU / 12
		var next := p + Vector3(w * cos(angle), h * sin(angle), 0)
		_tri(p, last, next, tint)
		last = next


func _sailboat() -> void:
	_strip(Vector3(-0.33, 0.1, 0), Vector3(0.33, 0.1, 0), Vector3(-0.19, 0, 0), Vector3(0.22, 0, 0), Color("fa7861"), Color("ae5468"))
	_tri(Vector3(0, 0.13, 0), Vector3(0, 0.68, 0), Vector3(-0.29, 0.13, 0), Color("fffcef"))
	_tri(Vector3(0.025, 0.13, 0), Vector3(0.025, 0.58, 0), Vector3(0.29, 0.13, 0), Color("ffdf91"))


func _frustum(base: Vector3, bottom: float, top: float, h: float, tint: Color) -> void:
	var crown := base + Vector3.UP * h
	for i in 10:
		var a := _radial(TAU * i / 10)
		var b := _radial(TAU * (i + 1) / 10)
		var face := tint.darkened((a.x + 1) * 0.095)
		_strip(crown + a * top, crown + b * top, base + a * bottom, base + b * bottom, face, face.darkened(0.06))
		if top > 0:
			_tri(crown, crown + a * top, crown + b * top, tint.lightened(0.06))


func _meadow() -> void:
	_band(Vector3(0, 0, -3.6), Vector3(0, 0, 1), Color("9fd66a"), Color("89cb60"))
	_band(Vector3(0, 0, 1), Vector3(0, 0, 10), Color("89cb60"), Color("4aa374"))
	for side in [-1.0, 1.0]:
		for i in 3:
			var p := Vector3(side * (4.1 + 0.44 * i), 0, -3.3 + i * 0.49)
			var h := 1.08 + i * 0.40
			_frustum(p, 0.13, 0.07, h, Color("9b6353"))
			for j in 3:
				var leaf: Color = [Color("368c65"), Color("4fb565"), Color("8bd462")][j]
				_frustum(p + Vector3.UP * h * (0.24 + 0.22 * j), h * (0.39 - 0.048 * j), 0, h * 0.61, leaf)
	for i in 56:
		var p := Vector3(_rng.randf_range(-5, 5), 0, _rng.randf_range(-3.58, -3.39))
		var h := _rng.randf_range(0.12, 0.33)
		var leaf := Color("6bbb63") if i % 3 else Color("84d372")
		_frustum(p, h * 1.32, h * 0.70, h, leaf)
		_frustum(p + Vector3.UP * h, h * 0.70, 0.0, h * 0.22, leaf.lightened(0.12))
	for i in 410:
		var p := Vector3(_rng.randf_range(-5, 5), 0.004, _rng.randf_range(-3.48, 7))
		if p.distance_to(FOE) < 1.45 or p.distance_to(ALLY) < 1.65:
			continue
		var reserved := false
		for seat in SLOTS + PAIR:
			if p.distance_to(seat) < 1.47:
				reserved = true
				break
		if reserved:
			continue
		var h := _rng.randf_range(0.06, 0.17)
		var colour := Color("b0e276") if i % 2 else Color("6fba57")
		for j in [-1.0, 1.0]:
			_tri(p, p + Vector3(j * h * 0.85, h, 0), p + Vector3(j * h * 0.6, 0, 0), colour)
		if i % 5 == 0:
			var flower := p + Vector3.UP * h
			var tint: Color = [Color("fffce8"), Color("ffe56f"), Color("ff9a74")][i % 3]
			_oval(flower + Vector3.BACK * 0.003, 0.029, 0.029, Color("ffb246"))
			for j in 5:
				var a := TAU * j / 5
				var petal := Vector3(cos(a), sin(a), 0)
				var spread := Vector3(-petal.y, petal.x, 0) * 0.026
				_tri(flower, flower + petal * 0.06 + spread, flower + petal * 0.06 - spread, tint)
