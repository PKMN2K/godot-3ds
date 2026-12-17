extends Node
## Startup ordering and input are shared by single- and dual-screen games.
const Screen = preload("screen.gd")
const Sequence = preload("sequence.gd")
var game
var data: Dictionary
var screen: Control
var phase := ""
var index := 0
var partner := ""

func begin(host, skip_startup := false) -> void:
	game = host
	data = game.config.get("opening", Sequence.defaults())
	if skip_startup:
		return
	screen = Screen.new()
	game.hud.add_child(screen)
	screen.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	screen.finished.connect(_next_clip)
	if data.clips.is_empty():
		_title()
	else:
		_clip()

func _clip() -> void:
	game.show_mode("opening")
	game.sound.theme("off" if data.clips[index].art.ends_with(".ogv") else "field")
	screen.present("opening", data.clips[index], tokens(), true)

func _next_clip() -> void:
	if game.mode != "opening":
		return
	index += 1
	if index < data.clips.size():
		_clip()
	else:
		_title()

func _title() -> void:
	game.sound.theme("field")
	if data.title.enabled:
		game.show_mode("title")
		screen.present("title", data.title, tokens(), false)
	else:
		_start_menu()

func _start_menu() -> void:
	screen.reset()
	if game.saved.is_empty():
		new_game()
	else:
		game.player_id = game.saved.player
		game.Cast.hero_id = game.player_id
		game.stage.duel(game.player_id + "_battle", "rival_battle")
		game.show_mode("resume")

func new_game() -> void:
	game.player_id = ""
	partner = ""
	section("welcome")

func section(key: String) -> void:
	phase = key
	index = 0
	_page()

func _page() -> void:
	var professor: Dictionary = data.professor
	if professor.enabled and index < professor[phase].size():
		var row: Dictionary = professor[phase][index]
		game.show_mode("professor")
		game.stage.introduction(row.creature, row.portrait != "")
		screen.present("professor", row, tokens(row.creature), false, true)
		return
	screen.reset()
	match phase:
		"welcome": game.show_mode("hero")
		"trainer": game.show_mode("starter")
		"partner":
			game.journey.start(game.player_id, partner)
			game._open_field()
			if not professor.enabled or professor.field_note:
				game.say(game.config.title, game.config.intro)

func tokens(creature := "") -> Dictionary:
	return {"title":game.config.title, "player":game.config.players.get(game.player_id, ""),
		"partner":game.rules.species.get(partner, {}).get("name", ""),
		"creature":game.rules.species.get(creature, {}).get("name", "")}

func handle(action: String) -> bool:
	match game.mode:
		"opening":
			if data.skip and action in ["accept", "back", "menu"]:
				_title()
		"title":
			if action in ["accept", "menu"]:
				_start_menu()
		"professor":
			if action == "accept":
				index += 1
				_page()
			elif action == "back" and index > 0:
				index -= 1
				_page()
		_: return false
	return true
