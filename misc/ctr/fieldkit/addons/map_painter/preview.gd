extends Node
## Map Painter runs this scene in either a SubViewport or a separate game
## process. Both use the normal field, events, battles, menus and controls.

signal closed

const Game = preload("res://game/main.gd")
const DRAFT := "user://map-painter-preview.json"

var embedded := false
var payload: Dictionary = {}
var game: Game
var _preview_path := ""
var _previous_hero := ""
var _closing := false


func _ready() -> void:
	$Overlay/Close.pressed.connect(_close)
	var draft := payload.duplicate(true)
	if draft.is_empty() and FileAccess.file_exists(DRAFT):
		var reader := JSON.new()
		if reader.parse(FileAccess.get_file_as_string(DRAFT)) == OK and reader.data is Dictionary:
			draft = reader.data
	if not _has_map(draft):
		$Overlay/Error.show()
		return

	# Assign a separate slot before entering the tree. Game._ready reads the
	# slot immediately, including its backup, to decide whether to resume.
	_preview_path = "user://map-test-%d-%d-%d.dat" % [
		OS.get_process_id(), Time.get_ticks_usec(), get_instance_id()]
	_previous_hero = Game.Cast.hero_id
	game = Game.new()
	game.skip_startup = true
	game.journey.path = _preview_path
	game.journey.maps = draft.maps
	if not draft.maps.has(game.config.home):
		game.config.home = draft.id
	add_child(game)

	var players: Array = game.config.players.keys()
	var starters: Array = game.config.starters
	game.player_id = draft.player if draft.get("player") in players else players[0]
	var partner: String = draft.starter if draft.get("starter") in starters else starters[0]
	game.journey.start(game.player_id, partner)
	game.state.map = draft.id
	game.state.at = draft.maps[draft.id].spawn.duplicate()
	game._open_field()


func _has_map(draft: Dictionary) -> bool:
	if not draft.get("maps") is Dictionary or not draft.get("id") is String:
		return false
	var entry = draft.maps.get(draft.id)
	return entry is Dictionary and entry.get("name") is String \
			and entry.get("spawn") is Array and entry.spawn.size() == 2 \
			and entry.get("bounds") is Array and entry.bounds.size() == 4 \
			and entry.get("events") is Array


func _input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_F8:
		get_viewport().set_input_as_handled()
		_close()


func _close() -> void:
	if _closing:
		return
	_closing = true
	if embedded:
		closed.emit()
	else:
		get_tree().quit()


func _exit_tree() -> void:
	if _preview_path.is_empty():
		return
	Game.Cast.hero_id = _previous_hero
	for suffix in ["", ".bak", ".tmp"]:
		var slot: String = _preview_path + suffix
		if FileAccess.file_exists(slot):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(slot))
