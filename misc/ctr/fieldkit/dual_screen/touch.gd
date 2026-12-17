extends "res://ui/hud.gd"
## A 320 × 240 touch surface, drawn at 3x for desktop text antialiasing.
## Rectangles for input are created by the same code as the visible buttons.
const PAPER := Color("e3f4f3")
const SOFT := Color("bcd9df")
const BLUE := Color("296187")
const TINT := Color("1b806f")
const PAD := Vector2(76, 116)
const NO_POINTER := -999
const ROSTER := ["party", "switch", "medic", "deposit", "withdraw", "give"]
const HEAD := {"hero":"Choose your trainer", "starter":"Choose your partner", "resume":"Your adventure",
	"combat":"Battle commands", "technique":"Choose a move", "battle_bag":"Battle items"}
const ACCENTS := [CORAL, GOLD, TEAL, Color("80c7ff")]

var _shown := ""
var _pad_owner := NO_POINTER
var _stick := Vector2.ZERO
var _actions := {}
var _run := false


func _ready() -> void:
	super()
	size = Vector2(960, 720)


func press(point: Vector2, pointer: int) -> void:
	if game.mode != _shown or game.capture_delay > 0.0:
		return
	if game.mode == "field" and point.distance_to(PAD) <= 71:
		if _pad_owner == NO_POINTER:
			_pad_owner = pointer
			drag(point, pointer)
		return
	for pair in targets:
		if pair[0].has_point(point * 3.0):
			var action = pair[1]
			if action is int:
				var same: bool = action == game.cursor
				game.point(action)
				if game.mode != "dex" and (same or game.mode not in ["hero", "starter", "shop"]):
					game.command("accept")
			elif action == "speed":
				_run = not _run
				_set_action("run", float(_run and _pad_owner != NO_POINTER))
			elif action == "party" or action == "bag":
				release_pad()
				game.command("menu")
				game.point(0 if action == "party" else 1)
				game.command("accept")
			elif action in ["prev", "next"]:
				game.point(clampi(game.cursor + (6 if action == "next" else -6), 0, game.options.size() - 1))
			else:
				release_pad()
				game.command(action)
			queue_redraw()
			return


func _set_action(action: String, amount: float) -> void:
	if amount > 0.0:
		Input.action_press(action, amount)
		_actions[action] = true
	elif _actions.has(action):
		Input.action_release(action)
		_actions.erase(action)


func drag(point: Vector2, pointer: int) -> void:
	if pointer != _pad_owner:
		return
	var vector := (point - PAD) / 36.0
	_stick = vector.limit_length()
	if vector.length() < 0.22:
		_stick = Vector2.ZERO
	_set_action("left", -_stick.x)
	_set_action("right", _stick.x)
	_set_action("up", -_stick.y)
	_set_action("down", _stick.y)
	_set_action("run", float(_run))
	queue_redraw()


func release_pad(pointer := NO_POINTER) -> void:
	if pointer != NO_POINTER and pointer != _pad_owner:
		return
	for action in _actions:
		Input.action_release(action)
	_actions.clear()
	_pad_owner = NO_POINTER
	_stick = Vector2.ZERO
	queue_redraw()


func _exit_tree() -> void:
	release_pad()


func _draw() -> void:
	targets.clear()
	_shown = game.mode
	draw_rect(Rect2(Vector2.ZERO, size), PAPER)
	for i in range(-4, 8):
		var a := Vector2(155 * i, 0)
		draw_line(a, a + Vector2(720, 720), Color("d9eeee"), 48)
	if game.mode == "field":
		_explore()
		return
	if game.mode in ["opening", "title", "professor"]:
		var director = game.director
		if game.mode == "opening":
			_header("Opening", false)
			if director.data.skip:
				_key(Rect2(135, 265, 690, 180), "accept", "Skip intro")
		elif game.mode == "title":
			_header(game.config.title, false)
			_key(Rect2(100, 265, 760, 180), "accept", director.data.title.prompt, TINT)
		else:
			_header("Introduction", false)
			_key(Rect2(135, 240, 690, 180), "accept", "Next", TINT)
			if director.index > 0:
				_key(Rect2(270, 486, 420, 110), "back", "Previous")
		return
	if game.mode in ["duel", "say", "log"]:
		_continue()
		return
	var label: String = HEAD.get(game.mode, HEADINGS.get(game.mode, "Choose"))
	if game.mode == "dex":
		label = game.config.get("guide_label", label)
	if game.mode == "medic":
		label = "Use " + game.journey.items.tonic.name
	if game.mode == "combat":
		label = "What will %s do?" % game.rules.species[game.frames.ally.id].name
	_header(label)
	if game.mode in ["hero", "starter"] and game.options.size() <= 3:
		_selection()
	elif game.mode in ["combat", "technique"]:
		_commands()
	else:
		_rows()
	_footer()


func _header(label: String, show_count := true) -> void:
	_box(Rect2(0, -32, 960, 143), INK, 28)
	draw_circle(Vector2(64, 55), 32, TEAL)
	_compass(Vector2(64, 55))
	var many: bool = show_count and game.options.size() > 6
	_text(label, 125, 72, 46, WHITE, true, 635 if many else 790)
	if many:
		_center("%d / %d" % [game.cursor + 1, game.options.size()], 764, 70, 163, 38, TEAL)


func _key(box: Rect2, action, label: String, color := INK, text_color := WHITE, sz := 40) -> void:
	_box(box, color, 25, true)
	_center(label, box.position.x + 17, box.get_center().y + sz * 0.34, box.size.x - 34, sz, text_color)
	targets.append([box, action])


func _arrow(center: Vector2, angle: float, tint: Color, radius := 18.0) -> void:
	var d := Vector2.RIGHT.rotated(angle) * radius
	var edge := d.orthogonal() * 0.87
	draw_colored_polygon(PackedVector2Array([center + d, center - d * 0.55 + edge, center - d * 0.55 - edge]), tint)


func _checkmark(point: Vector2, color: Color) -> void:
	draw_circle(point, 22, color)
	draw_polyline(PackedVector2Array([point + Vector2(-10, 0), point + Vector2(-3, 7), point + Vector2(11, -8)]), WHITE, 5, true)


func _explore() -> void:
	var state: Dictionary = game.state
	_header(game.config.players[state.player], false)
	for i in 6:
		var tint := SLATE
		if i < state.party.size():
			tint = TEAL if state.party[i].hp > 0 else CORAL
		draw_circle(Vector2(424 + i * 33, 56), 11, tint)
	_text("%d coins" % state.money, 645, 70, 37, GOLD, true, 275, HORIZONTAL_ALIGNMENT_RIGHT)
	var center := PAD * 3
	draw_circle(center + Vector2(0, 9), 195, SOFT)
	draw_circle(center, 193, INK)
	draw_circle(center, 183, SLATE)
	for i in 4:
		var a := i * PI / 2
		_arrow(center + Vector2.RIGHT.rotated(a) * 148, a, WHITE, 27)
	draw_circle(center, 106, DEEP)
	draw_circle(center + _stick * 87, 87, Color("168b86"))
	draw_circle(center + _stick * 87 - Vector2(0, 7), 85, TEAL)
	draw_arc(center + _stick * 87 - Vector2(0, 7), 55, 0, TAU, 48, Color("30bfa8"), 6, true)
	_key(Rect2(55, 572, 346, 108), "speed", "Run   ON" if _run else "Run   OFF", TEAL if _run else WHITE, INK, 35)
	_key(Rect2(456, 146, 465, 158), "accept", "Interact", GOLD, INK, 49)
	_key(Rect2(456, 327, 224, 158), "party", "Party", INK, WHITE)
	_key(Rect2(697, 327, 224, 158), "bag", "Bag", INK, WHITE)
	_key(Rect2(456, 508, 465, 172), "menu", "Menu", TEAL, INK, 45)


func _continue() -> void:
	var title := "Battle" if game.mode in ["log", "duel"] else "Adventure"
	_header(title, false)
	var p := Vector2(480, 337)
	for i in 3:
		draw_arc(p, 155 + 37 * i, 0, TAU, 100, Color("c7e5e8"), 4, true)
	draw_circle(p + Vector2(0, 10), 133, TINT)
	draw_circle(p, 133, TEAL)
	draw_circle(p, 105, INK)
	_arrow(p - Vector2(10, 0), 0, GOLD, 70)
	_center("Continue", 70, 582, 820, 54, INK)
	_center("Tap this screen", 70, 643, 820, 34, BLUE)
	targets.append([Rect2(0, 0, 960, 720), "accept"])


func _selection() -> void:
	var n: int = game.options.size()
	var width := (912.0 - (n - 1) * 20.0) / n
	for i in n:
		var id: String = game.options[i]
		var chosen: bool = game.cursor == i
		var card := Rect2(24 + i * (width + 20), 145, width, 397)
		var p := Vector2(card.get_center().x, 304)
		var trainer: bool = game.mode == "hero"
		var title: String = game.config.players[id] if trainer else game.rules.species[id].name
		var kind: String = "trainer" if trainer else game.rules.species[id].types[0]
		var accent: Color = [CORAL, TEAL, GOLD][i] if trainer else Color(TYPES[kind])
		_box(card, INK if chosen else WHITE, 30, true)
		draw_circle(p, 114, accent)
		_symbol(p, kind, i)
		if chosen:
			_checkmark(card.position + Vector2(card.size.x - 43, 43), TINT)
		_center(title, card.position.x + 16, 486 if trainer else 466, width - 32, 43, WHITE if chosen else INK)
		if not trainer:
			_center(kind.capitalize() + "   Lv. 5", card.position.x + 10, 513, width - 20, 29, accent if chosen else BLUE)
		targets.append([card, i])


func _symbol(p: Vector2, kind: String, index: int) -> void:
	# Distinct pictograms make the starter choices readable before the labels.
	match kind:
		"trainer":
			draw_circle(p + Vector2(0, -7), 66, INK)
			draw_circle(p + Vector2(0, -7), 54, WHITE if index == 0 else GOLD)
			_box(Rect2(p + Vector2(-86, -4), Vector2(172, 31)), INK, 15)
			_box(Rect2(p + Vector2(-69, 4), Vector2(138, 13)), CORAL if index == 0 else BLUE, 6)
			draw_circle(p - Vector2(0, 26), 15, TEAL if index == 0 else CORAL)
			for side in [-1, 1]:
				draw_circle(p + Vector2(28 * side, 57), 10, INK)
		"grass":
			draw_set_transform(p, 0.68, Vector2(0.71, 1))
			draw_circle(Vector2.ZERO, 70, INK)
			draw_line(Vector2(0, -39), Vector2(0, 87), Color(TYPES.grass), 13)
			draw_set_transform(Vector2.ZERO)
		"water", "fire":
			draw_circle(p + Vector2(0, 19), 56, INK)
			draw_colored_polygon(PackedVector2Array([p + Vector2(-53, 3), p + Vector2(0, -82), p + Vector2(53, 3)]), INK)
			if kind == "water":
				draw_arc(p + Vector2(0, 18), 34, 0.4, 1.7, 16, Color(TYPES.water), 13, true)
			else:
				draw_circle(p + Vector2(4, 40), 26, CORAL)
				draw_colored_polygon(PackedVector2Array([p + Vector2(-20, 31), p + Vector2(24, -5), p + Vector2(27, 37)]), CORAL)
		"electric":
			draw_colored_polygon(PackedVector2Array([p+Vector2(-8,-78),p+Vector2(55,-78),p+Vector2(6,-13),
				p+Vector2(57,-13),p+Vector2(-40,86),p+Vector2(-14,14),p+Vector2(-57,14)]), INK)
		_:
			draw_circle(p, 70, INK)
			_center(kind.left(1).to_upper(), p.x - 55, p.y + 33, 110, 98)


func _commands() -> void:
	var fight: bool = game.mode == "combat"
	var count: int = game.options.size()
	for i in count:
		var row := floori(i / 2.0)
		var h := 258 if fight else 190
		var rect := Rect2(27 + (i % 2) * 463, 144 + row * (h + 22), 443 if count > 1 else 906, h)
		var active: bool = game.cursor == i
		var color: Color = ACCENTS[i]
		var title := str(game.options[i])
		var sub := ""
		if not fight:
			var slot: Dictionary = game.options[i]
			if slot.id == "fallback":
				title = "Last Push"
				sub = "Recoil"
			else:
				var move: Dictionary = game.rules.moves[slot.id]
				title = move.name
				color = Color(TYPES[move.type])
				sub = "%s    %d/%d PP" % [move.type.capitalize(), slot.pp, move.pp]
		_box(rect, color if fight or active else WHITE, 27, true)
		if active:
			_checkmark(rect.position + Vector2(40, 40), INK)
		elif not fight:
			draw_circle(rect.position + Vector2(40, 40), 16, color)
		_center(title, rect.position.x + 19, rect.get_center().y + (19 if fight else 5), rect.size.x - 38, 57 if fight else 42, INK)
		if sub:
			_center(sub, rect.position.x + 19, rect.get_center().y + 57, rect.size.x - 38, 32, SLATE)
		targets.append([rect, i])


func _rows() -> void:
	var n: int = game.options.size()
	var columns := 2 if n > 3 else 1
	var first := floori(game.cursor / 6.0) * 6
	var count := mini(6, n - first)
	var rows := ceili(count / float(columns))
	var height := minf(195, (410.0 - 16 * (rows - 1)) / maxf(1, rows))
	for i in range(first, first + count):
		var row := i - first
		var y := 141 + floori(row / float(columns)) * (height + 16)
		var card := Rect2(27 + (row % columns) * 463, y, 443 if columns == 2 else 906, height)
		var active: bool = i == game.cursor
		var value = game.options[i]
		var title := str(value)
		var extra := ""
		var member: bool = game.mode in ROSTER
		if member:
			title = game.rules.species[value.id].name
			extra = "Lv. %d     %d/%d HP" % [value.level, value.hp, value.max_hp]
		elif game.mode in ["bag", "battle_bag", "shop"]:
			title = game.journey.items[value].name
			extra = "%d coins" % game.journey.items[value].price if game.mode == "shop" else "× %d" % game.state.bag.get(value, 0)
		elif game.mode == "dex":
			title = game.rules.species[value].name if game.state.seen.has(value) else "?????"
			extra = "Caught" if game.state.owned.has(value) else ("Seen" if game.state.seen.has(value) else "")
		elif game.mode == "menu":
			if value == "Field guide":
				title = game.config.get("guide_label", title)
			elif value == "Sound":
				title += "   " + ("On" if game.sound_on else "Off")
		_box(card, INK if active else WHITE, 24, true)
		if active:
			_arrow(Vector2(card.position.x + 40, card.get_center().y), 0, GOLD, 17)
		else:
			draw_circle(Vector2(card.position.x + 40, card.get_center().y), 9, SOFT)
		var split: bool = extra != "" and columns == 2
		var w := card.size.x - 92 if split or extra == "" else card.size.x - 350
		_text(title, card.position.x + 76, card.get_center().y + (-5 if split else 14), 39, WHITE if active else INK, true, w)
		if extra != "":
			if split:
				_text(extra, card.position.x + 76, card.get_center().y + 36, 30, TEAL if active else BLUE, true, w)
			else:
				_text(extra, card.end.x - 315, card.get_center().y + 12, 33, TEAL if active else BLUE, true, 282, HORIZONTAL_ALIGNMENT_RIGHT)
		targets.append([card, i])


func _footer() -> void:
	if game.mode == "combat":
		return
	var back: bool = game.mode != "resume" and not (game.mode == "hero" and game.saved.is_empty()) and not (game.mode == "switch" and game.battle.forced)
	var left := 27
	if back:
		_key(Rect2(27, 583, 250, 107), "back", "Back", SLATE)
		left = 298
	if game.options.size() > 6:
		_key(Rect2(left, 583, 162, 107), "prev", "Prev", BLUE, WHITE, 34)
		_key(Rect2(left + 179, 583, 162, 107), "next", "Next", BLUE, WHITE, 34)
		left += 362
	var label := "Confirm"
	match game.mode:
		"hero", "starter": label = "Choose " + (str(game.config.players[game.options[game.cursor]]) if game.mode == "hero" else str(game.rules.species[game.options[game.cursor]].name))
		"dex": label = "Close"
		"shop": label = "Buy"
		"switch": label = "Switch"
		"party": label = "Summary"
		"technique": label = "Use move"
		"bag", "battle_bag", "give", "medic": label = "Use item"
	_key(Rect2(left, 583, 933 - left, 107), "accept", label, GOLD, INK)
