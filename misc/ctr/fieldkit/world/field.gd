extends Node3D
## A field is a set of walkable XZ rectangles. The same map describes the visuals,
## the collision shapes, scripted actors and weighted encounter rolls.

signal event(data: Dictionary)

const Cast = preload("res://art/cast.gd")
const Landscape = preload("res://world/landscape.gd")
const RADIUS := 0.32
const STEP := 1.05

var map_id: String
var player: Node3D
var _camera: Camera3D
var _scenery: Landscape
var _maps: Dictionary
var _flags: Dictionary
var _actors: Dictionary
var _enabled := false
var _bounds: Rect2
var _blocks: Array[Rect2]
var _facing := Vector2.DOWN
var _walked := 0.0
var _grass_steps := 0
var _rng := RandomNumberGenerator.new()


func setup(maps: Dictionary, first_map: String, position_xz: Vector2, flags: Dictionary) -> void:
	_maps = maps
	_flags = flags
	_rng.randomize()
	player = Cast.human("hero")
	add_child(player)
	Landscape.shadow(player)
	_camera = Camera3D.new()
	_camera.fov = 33.0
	_camera.near = 0.5
	_camera.far = 84.0
	add_child(_camera)
	_camera.current = true
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-48, -36, 0)
	sun.light_energy = 1.08
	sun.light_color = Color("fff4de")
	add_child(sun)
	var sky := Environment.new()
	sky.background_mode = Environment.BG_COLOR
	sky.background_color = Color("a2e4f3")
	sky.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	sky.ambient_light_color = Color("eff8ff")
	sky.ambient_light_energy = 0.65
	_camera.environment = sky
	enter(first_map, position_xz)


func enter(next_map: String, position_xz: Vector2) -> void:
	if _scenery:
		remove_child(_scenery)
		_scenery.queue_free()
	map_id = next_map
	var data: Dictionary = _maps[map_id]
	_bounds = _rect(data.bounds).grow(-RADIUS)
	_walked = 0.0
	_grass_steps = 0
	_actors.clear()
	_blocks.clear()
	for wall in data.get("barriers", []):
		_blocks.append(_rect(wall))
	for house in data.get("houses", []):
		_blocks.append(Rect2(_point(house.at) - Vector2(2.95, 2.0), Vector2(5.9, 4.35)))
	for tree in data.get("trees", []):
		_blocks.append(Rect2(_point(tree) - Vector2(0.58, 0.58), Vector2(1.16, 1.16)))
	_scenery = Landscape.new()
	add_child(_scenery)
	_scenery.build(data, map_id)
	for entry in data.events:
		if entry.kind == "warp" or (entry.kind == "pickup" and _flags.has(entry.id)):
			continue
		var body: Node3D
		if entry.has("actor"):
			body = Cast.human(entry.actor)
			Landscape.shadow(body)
		else:
			body = _scenery.prop(entry)
		_scenery.add_child(body)
		_actors[entry.id] = body
		body.position = Vector3(entry.at[0], 0, entry.at[1])
		var look := _point(entry.get("sight", [0, 1]))
		body.rotation.y = atan2(look.x, look.y)
	if not _free(position_xz):
		position_xz = _point(data.spawn)
	player.position = Vector3(position_xz.x, 0, position_xz.y)
	_scenery.reveal_player(player.position)
	_facing = Vector2.UP if map_id == "trail" else Vector2.DOWN
	player.rotation.y = atan2(_facing.x, _facing.y)
	_camera.position = player.position + Vector3(0, 10.85, 12.45)
	_camera.look_at(player.position + Vector3(0, 0.7, -0.65))
	_camera.current = true


func set_enabled(on: bool) -> void:
	_enabled = on
	if on:
		_camera.current = true
		# The caller may have committed a pickup while we were paused.
		for entry in _maps[map_id].events:
			if entry.kind == "pickup" and _flags.has(entry.id) and _actors.has(entry.id):
				_actors[entry.id].queue_free()
				_actors.erase(entry.id)
	else:
		player.set_walking(false)


func _point(pair: Array) -> Vector2:
	return Vector2(pair[0], pair[1])


func _rect(edges: Array) -> Rect2:
	return Rect2(edges[0], edges[1], edges[2] - edges[0], edges[3] - edges[1])


func _free(p: Vector2) -> bool:
	if not _bounds.has_point(p) or _scenery.paint_blocks(p, RADIUS):
		return false
	for box in _blocks:
		if p.distance_squared_to(p.clamp(box.position, box.end)) < RADIUS * RADIUS:
			return false
	for body in _actors.values():
		if p.distance_squared_to(Vector2(body.position.x, body.position.z)) < 0.75 * 0.75:
			return false
	return true


func _physics_process(delta: float) -> void:
	if not _enabled:
		return
	var direction := Input.get_vector("left", "right", "up", "down")
	var run := Input.is_action_pressed("run")
	var p := Vector2(player.position.x, player.position.z)
	var previous := p
	if direction.length_squared() > 0.001:
		_facing = direction.normalized()
		player.rotation.y = lerp_angle(player.rotation.y, atan2(direction.x, direction.y), minf(1, delta * 21))
		var move := direction * (6.4 if run else 3.75) * minf(delta, 0.05)
		if _free(p + Vector2(move.x, 0)):
			p.x += move.x
		if _free(p + Vector2(0, move.y)):
			p.y += move.y
	player.position = Vector3(p.x, 0, p.y)
	player.set_walking(previous != p, run)
	_camera.position = _camera.position.lerp(player.position + Vector3(0, 10.85, 12.45), 1 - exp(-10 * delta))
	if previous != p:
		_scenery.reveal_player(player.position)
		_triggers(p, previous.distance_to(p))


func _triggers(p: Vector2, distance: float) -> void:
	var data: Dictionary = _maps[map_id]
	for entry in data.events:
		if entry.kind == "warp" and _rect(entry.zone).has_point(p):
			var warp: Dictionary = entry.duplicate()
			warp.at = entry.target
			event.emit(warp)
			return
		if entry.kind == "trainer" and entry.has("sight") and not _flags.has(entry.id):
			var offset := p - _point(entry.at)
			var look := _point(entry.sight).normalized()
			var ahead := offset.dot(look)
			if ahead > 0 and ahead <= entry.range and absf(offset.cross(look)) < 0.6:
				player.rotation.y = atan2(-offset.x, -offset.y)
				event.emit(entry)
				return
	_walked += distance
	if _walked < STEP:
		return
	_walked -= STEP
	if _in_grass(p, data):
		_grass_steps += 1
		if _grass_steps >= 8 or (_grass_steps >= 2 and _rng.randf() < 0.24):
			_grass_steps = 0
			_roll(data.get("encounters", []))


func _in_grass(p: Vector2, data: Dictionary) -> bool:
	if _scenery.paint_at("detail", p) == "h":
		return true
	if _scenery.paint_at("ground", p) != ".":
		return false
	for patch in data.get("grass", []):
		if _rect(patch).has_point(p):
			return true
	return false


func _roll(table: Array) -> void:
	var total := 0
	for row in table:
		total += int(row.weight)
	if total <= 0:
		return
	var roll := _rng.randi_range(1, total)
	for row in table:
		roll -= int(row.weight)
		if roll <= 0:
			event.emit({"kind":"wild", "id":row.id, "level":_rng.randi_range(row.levels[0], row.levels[1])})
			return


func interact() -> void:
	if not _enabled:
		return
	var p := Vector2(player.position.x, player.position.z)
	var best: Dictionary = {}
	var score := INF
	for entry in _maps[map_id].events:
		if not _actors.has(entry.id):
			continue
		var d := _point(entry.at) - p
		var rank := d.length() - 0.5 * d.normalized().dot(_facing)
		if d.length() <= 1.9 and rank < score:
			best = entry
			score = rank
	if not best.is_empty():
		var to := _point(best.at) - p
		player.rotation.y = atan2(to.x, to.y)
		if best.has("actor"):
			_actors[best.id].rotation.y = atan2(-to.x, -to.y)
		event.emit(best)
