extends "res://ui/hud.gd"
## The upper LCD is presentation only. Keep all selectable rows on the touch LCD.


func _ready() -> void:
	super()
	size = Vector2(1200, 720)


func _draw() -> void:
	targets.clear()
	match game.mode:
		"hero", "starter":
			var i: int = game.cursor
			var key: String = game.options[i]
			var label: String = game.config.players[key] if game.mode == "hero" else game.rules.species[key].name
			var x := 600.0
			if game.options.size() == 2:
				x = [382.0, 818.0][i]
			elif game.options.size() == 3:
				x = [190.0, 600.0, 1010.0][i]
			_box(Rect2(x - 131, 560, 262, 62), INK, 30, true)
			_center(label, x - 116, 602, 232, 32, GOLD)
		"resume":
			_caption("Welcome back, " + game.config.players[game.saved.player], game.journey.maps[game.saved.map].name)
		"field":
			_location(game.journey.maps[game.field.map_id].name)
		"duel", "say":
			_caption(game.speaker, game.message)
		"combat", "technique", "battle_bag", "log", "switch", "medic":
			_combat_hud()
		"party", "summary", "withdraw", "deposit", "give":
			_member()
		"dex":
			_guide()
		"bag", "shop":
			var item: Dictionary = game.journey.items[game.options[game.cursor]]
			_location("%d coins" % game.state.money)
			_caption(item.name, item.description)
		"menu", "save", "rematch", "vault":
			var label: String = game.config.players[game.state.player]
			_location(game.journey.maps[game.field.map_id].name)
			var note: String = game.config.intro
			if game.state.flags.has("rival"):
				note = "Visit the lookout to battle %s again." % game.journey.trainers.rival.name
			match game.mode:
				"save": note = "Save this journey on this device? This replaces your previous save."
				"rematch": note = "Battle %s again? Rematches do not pay out coins." % game.journey.trainers.rival.name
				"vault": note = "Move partners between your party and storage. Keep at least one healthy partner with you."
			_caption("%s    /    %d coins" % [label, game.state.money], note)


func _caption(title: String, body: String) -> void:
	_box(Rect2(38, 509, 1124, 177), INK, 28, true)
	if not title.is_empty():
		var w := clampf(bold.get_string_size(title, HORIZONTAL_ALIGNMENT_LEFT, -1, 29).x + 68, 165, 900)
		_box(Rect2(69, 476, w, 60), GOLD, 30)
		_center(title, 93, 516, w - 48, 29, INK)
	_wrap(body, 84, 578, 1036, 30, WHITE, 3)


func _combat_hud() -> void:
	_plate(game.frames.foe, false)
	draw_set_transform(Vector2(-80, 0))
	_plate(game.frames.ally, true)
	draw_set_transform(Vector2.ZERO)
	match game.mode:
		"log":
			_box(Rect2(38, 550, 1124, 135), INK, 27, true)
			_wrap(game.message, 80, 610, 1030, 32, WHITE, 2)
		"technique":
			var id: String = game.options[game.cursor].id
			var text := "Last Push   /   No PP left. Deals recoil damage."
			if id != "fallback":
				var m: Dictionary = game.rules.moves[id]
				text = "%s     /     %s       Power  %s       Accuracy  %d" % [m.name, m.category.capitalize(), str(int(m.power)) if m.power else "–", m.accuracy]
			_strip(text)
		"battle_bag": _strip(game.journey.items[game.options[game.cursor]].description)
		"switch", "medic":
			var mon: Dictionary = game.options[game.cursor]
			_strip("%s     /     Lv. %d       HP  %d / %d     %s" % [game.rules.species[mon.id].name, mon.level, mon.hp, mon.max_hp, mon.status.capitalize()])


func _strip(text: String) -> void:
	_box(Rect2(65, 596, 1070, 83), INK, 28, true)
	_center(text, 100, 649, 1000, 29)


func _member() -> void:
	var mon: Dictionary = game.state.party[game.selected_mon] if game.mode == "summary" else game.options[game.cursor]
	draw_rect(Rect2(Vector2.ZERO, size), Color("081b315a"))
	_box(Rect2(247, 33, 706, 654), INK, 30, true)
	draw_set_transform(Vector2(-585, -105), 0, Vector2(1.35, 1.35))
	_summary(mon)


func _guide() -> void:
	var id: String = game.options[game.cursor]
	var row: Dictionary = game.rules.species[id]
	var state: Dictionary = game.state
	_location("%d seen    /    %d caught" % [state.seen.size(), state.owned.size()])
	if not state.seen.has(id):
		_caption("Unknown", "Encounter this species to add it to your guide.")
	elif not state.owned.has(id):
		_caption(row.name, " / ".join(row.types).capitalize() + "     •     " + row.ability)
	else:
		_box(Rect2(115, 331, 970, 326), INK, 30, true)
		_center(row.name, 152, 417, 896, 42)
		_center(" / ".join(row.types).capitalize() + "     •     " + row.ability, 152, 474, 896, 29, TEAL)
		draw_set_transform(Vector2(-964, 0), 0, Vector2(1.8, 1.8))
		_stats(row.base, 307)
