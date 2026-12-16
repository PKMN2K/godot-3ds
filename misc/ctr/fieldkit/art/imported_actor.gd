extends Node3D
## Load an optional, locally supplied actor in place of a procedural model.
## The wrapper leaves its skeleton, skin and any transforms on the imported
## scene intact. The game can freely position or rotate the outer Node3D.

var _player: AnimationPlayer
var _loops := ["idle", "walk", "run"]


static func from_id(id: String) -> Node3D:
	if not id.is_valid_filename():
		return null
	var path := "res://models/%s.glb" % id
	if not ResourceLoader.exists(path, "PackedScene"):
		return null
	var scene := load(path) as PackedScene
	if not scene:
		return null
	var wrapper = new()
	var model := scene.instantiate()
	wrapper.add_child(model)
	var players := model.find_children("*", "AnimationPlayer", true, false)
	if players.size():
		wrapper.bind_player(players[0])
	return wrapper


func bind_player(player: AnimationPlayer) -> void:
	_player = player
	for clip in _loops:
		if _player.has_animation(clip):
			_player.get_animation(clip).loop_mode = Animation.LOOP_LINEAR
	_player.animation_finished.connect(_finished)
	play("idle")


func _finished(clip: StringName) -> void:
	if clip not in ["faint", "defeat"]:
		play("idle")


func play(clip: String) -> bool:
	if not _player or not _player.has_animation(clip):
		return false
	if _player.current_animation != clip or clip not in _loops:
		_player.play(clip, 0.08 if _player.is_playing() else 0.0, 2.3 if clip == "move" else 1.0)
	return true


func set_walking(moving: bool, running: bool = false) -> void:
	if moving and running and play("run"):
		return
	if moving and play("walk"):
		return
	play("idle")
