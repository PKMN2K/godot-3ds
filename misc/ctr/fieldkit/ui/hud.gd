extends Control
## Draw in a fixed 1280 x 720 canvas. The project letterboxes other aspect ratios.
## Only redraw on state changes. Hit boxes use the same canvas as the visuals.
const INK := Color("132b47")
const DEEP := Color("0d233c")
const MUTED := Color("a0c4d7")
const LIGHT := Color("f6fbff")
const TEAL := Color("5ce5c0")
const GOLD := Color("ffda68")
const CORAL := Color("fd826b")
const SLATE := Color("24435f")
const WHITE := Color.WHITE
const TYPES := {
	"normal":"bcc3d1", "fire":"ff9363", "grass":"9be37b", "water":"72cbff",
	"electric":"ffdd62", "ice":"86f6f3", "fairy":"ffabd3", "rock":"e1bf7e",
	"poison":"dba1f8", "flying":"b2ccff", "ground":"e5b779", "bug":"c8e959",
	"psychic":"ff8ea5", "steel":"afd4de", "fighting":"fe8f79", "dragon":"ab99ff",
	"ghost":"bfade2", "dark":"c2b2b1"
}
const HEADINGS := {
	"menu":"Trainer menu", "dex":"Field guide", "party":"Party", "summary":"Summary",
	"bag":"Bag", "shop":"Market", "give":"Choose a partner", "vault":"Storage",
	"deposit":"Deposit", "withdraw":"Withdraw", "switch":"Switch partner",
	"medic":"Use a tonic", "save":"Save progress?", "rematch":"Rematch?"
}
var game
var font: Font
var bold: FontVariation
var targets: Array = []


func _ready() -> void:
	size = Vector2(1280, 720)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	font = ThemeDB.fallback_font
	bold = FontVariation.new()
	bold.base_font = font
	bold.variation_embolden = 0.65


func choose(pos: Vector2) -> void:
	for item in targets:
		if item[0].has_point(pos):
			if item[1] is int:
				game.point(item[1])
				game.command("accept")
			else:
				game.command(item[1])
			return
	if game.mode in ["duel", "say", "log", "opening", "title", "professor"]:
		game.command("accept")


func _box(r: Rect2, color: Color, radius := 18, shadow := false) -> void:
	var style := StyleBoxFlat.new()
	style.bg_color = color
	style.set_corner_radius_all(radius)
	if shadow:
		style.shadow_size = 6
		style.shadow_color = Color("09233648")
		style.shadow_offset = Vector2(0, 4)
	draw_style_box(style, r)


func _text(t: String, x: float, y: float, sz := 24, c := WHITE, strong := true, w := -1.0, align := HORIZONTAL_ALIGNMENT_LEFT) -> void:
	var face: Font = bold if strong else font
	while w > 0 and sz > 14 and face.get_string_size(t, HORIZONTAL_ALIGNMENT_LEFT, -1, sz).x > w:
		sz -= 1
	draw_string(face, Vector2(x, y), t, align, w, sz, c)


func _center(t: String, x: float, y: float, w: float, sz: int, c := WHITE) -> void:
	_text(t, x, y, sz, c, true, w, HORIZONTAL_ALIGNMENT_CENTER)


func _wrap(t: String, x: float, y: float, w: float, sz := 23, color := WHITE, lines := 3) -> void:
	while sz > 15 and font.get_multiline_string_size(t, HORIZONTAL_ALIGNMENT_LEFT, w, sz).y > lines * (sz + 8):
		sz -= 1
	draw_multiline_string(font, Vector2(x, y), t, HORIZONTAL_ALIGNMENT_LEFT, w, sz, lines, color)


func _pill(t: String, x: float, y: float, w: float, fill := TEAL, sz := 17) -> void:
	_box(Rect2(x, y, w, 30), fill, 15)
	_center(t, x + 6, y + 21, w - 12, sz, INK)


func _bar(x: float, y: float, w: float, ratio: float, h := 10, xp := false) -> void:
	var tint := Color("78cfff") if xp else (TEAL if ratio > 0.5 else (GOLD if ratio > 0.2 else CORAL))
	_box(Rect2(x, y, w, h), Color("071b32"), 5)
	if ratio > 0:
		_box(Rect2(x, y, maxf(2, w * minf(ratio, 1.0)), h), tint, 5)


func _compass(at: Vector2) -> void:
	draw_circle(at, 18, TEAL)
	draw_circle(at, 14, INK)
	for i in 4:
		var d := Vector2.UP.rotated(i * PI / 2.0 + 0.35)
		var side := d.orthogonal() * 5.0
		draw_colored_polygon(PackedVector2Array([at + d * 15, at + side, at - side]), GOLD if i == 0 else LIGHT)
	draw_circle(at, 3, INK)


func _location(name_text: String) -> void:
	var w := bold.get_string_size(name_text, HORIZONTAL_ALIGNMENT_LEFT, -1, 24).x + 92
	_box(Rect2(30, 26, w, 62), INK, 31, true)
	_compass(Vector2(64, 57))
	_text(name_text, 95, 65, 24)


func _hints(back := true, confirm := "Confirm") -> void:
	var ok := "A" if game.gamepad else "Z"
	var cancel := "B" if game.gamepad else "X"
	_pill(ok, 1044, 648, 34, GOLD)
	_text(confirm, 1088, 671, 19, WHITE, true, 135)
	targets.append([Rect2(1034, 635, 194, 50), "accept"])
	if back:
		_pill(cancel, 910, 648, 34, LIGHT)
		_text("Back", 953, 671, 19)
		targets.append([Rect2(904, 635, 122, 50), "back"])


func _draw() -> void:
	targets.clear()
	match game.mode:
		"hero", "starter", "resume": _choice()
		"field": _field()
		"say", "duel": _dialogue()
		"combat", "technique", "battle_bag", "log": _battle()
		_:
			if HEADINGS.has(game.mode):
				_panel()


func _choice() -> void:
	var player: bool = game.mode == "hero"
	var resume: bool = game.mode == "resume"
	_location(game.config.title)
	var n: int = game.options.size()
	var title := "Choose your trainer" if player else "Choose your partner"
	if resume:
		title = "Welcome back, %s" % game.config.players[game.saved.player]
	var width := 596.0
	_box(Rect2(342, 476, width, 58), INK, 29, true)
	_center(title, 360, 515, width - 36, 30)
	for i in n:
		var x: float = ([422, 858] if n == 2 else [230, 640, 1050])[i]
		var id: String = game.options[i]
		var selected: bool = i == game.cursor
		var card := Rect2(x - 168, 548, 336, 86)
		_box(card, GOLD if selected else INK, 22, true)
		if selected:
			var a := Vector2(x - 140, 591)
			draw_colored_polygon(PackedVector2Array([a + Vector2(-5,-10), a + Vector2(8,0), a + Vector2(-5,10)]), INK)
		var label := id
		var sub := ""
		if player:
			label = game.config.players[id]
		elif resume:
			sub = game.journey.maps[game.saved.map].name if i == 0 else "Choose a new team"
		else:
			var row: Dictionary = game.rules.species[id]
			label = row.name
			sub = " / ".join(row.types).capitalize() + "     Lv. 5"
		_center(label, x - 116, 601 if sub == "" else 587, 232, 30, INK if selected else WHITE)
		if sub != "":
			_center(sub, x - 125, 615, 250, 18, SLATE if selected else MUTED)
		targets.append([Rect2(x - 168, 190, 336, 444), i])
	_box(Rect2(420, 651, 440, 47), Color("102941ea"), 24)
	var guide := "D-pad   Move      A   Confirm" if game.gamepad else "Left / Right   Choose      Z / Enter   Confirm"
	if not player and not resume:
		guide += "      B   Back" if game.gamepad else "      X   Back"
	_center(guide, 437, 682, 406, 18)


func _field() -> void:
	_location(game.journey.maps[game.field.map_id].name)
	_box(Rect2(1090, 26, 160, 56), INK, 28, true)
	_pill("Y" if game.gamepad else "Tab", 1103, 39, 53, GOLD)
	_text("Menu", 1168, 62, 21)
	targets.append([Rect2(1090, 26, 160, 56), "menu"])
	_box(Rect2(30, 640, 310, 52), Color("132b47f2"), 26)
	_pill("A" if game.gamepad else "Z", 42, 651, 36, LIGHT)
	_text("Interact", 87, 673, 19)
	_pill("X" if game.gamepad else "Shift", 187, 651, 66, LIGHT)
	_text("Run", 265, 673, 19)
	targets.append([Rect2(30, 640, 150, 52), "accept"])


func _dialogue() -> void:
	_box(Rect2(58, 508, 1164, 179), INK, 28, true)
	if game.speaker != "":
		var w := maxf(152, bold.get_string_size(game.speaker, HORIZONTAL_ALIGNMENT_LEFT, -1, 22).x + 56)
		_box(Rect2(90, 482, w, 50), GOLD, 25)
		_center(game.speaker, 105, 515, w - 30, 22, INK)
	_wrap(game.message, 100, 580, 1060, 27, WHITE, 3)
	_hints(false, "Next")


func _plate(mon: Dictionary, ally: bool) -> void:
	var x := 829 if ally else 35
	var y := 342 if ally else 32
	var row: Dictionary = game.rules.species[mon.id]
	_box(Rect2(x, y, 416, 123 if ally else 105), INK, 23, true)
	_text(row.name, x + 23, y + 37, 26, WHITE, true, 224)
	_text("Lv. %d" % mon.level, x + 307, y + 36, 20, MUTED, true, 85, HORIZONTAL_ALIGNMENT_RIGHT)
	_text("HP", x + 23, y + 68, 17, GOLD)
	_bar(x + 62, y + 55, 330, float(mon.hp) / mon.max_hp, 13)
	var status: String = mon.status if mon.hp else "fainted"
	if status != "":
		_text(status.to_upper(), x + 23, y + 93, 16, CORAL)
	else:
		_text(" / ".join(row.types).to_upper(), x + 23, y + 93, 15, Color(TYPES[row.types[0]]))
	if ally:
		_text("%d / %d" % [mon.hp, mon.max_hp], x + 225, y + 94, 19, LIGHT, true, 166, HORIZONTAL_ALIGNMENT_RIGHT)
		_bar(x + 24, y + 105, 368, float(mon.xp) / game.rules.xp_needed(mon), 6, true)
	else:
		var label: String = game.journey.trainers[game.trainer].name if game.trainer else "Wild"
		_text(label, x + 214, y + 93, 16, MUTED, true, 178, HORIZONTAL_ALIGNMENT_RIGHT)


func _battle() -> void:
	_plate(game.frames.foe, false)
	_plate(game.frames.ally, true)
	_box(Rect2(34, 498, 1212, 194), INK, 30, true)
	if game.mode == "log":
		_wrap(game.message, 80, 569, 1105, 28)
		_hints(false, "Next")
		targets.append([Rect2(0, 0, 1280, 720), "accept"])
		return
	var move: bool = game.mode == "technique"
	var bag: bool = game.mode == "battle_bag"
	var title := "What will %s do?" % game.rules.species[game.frames.ally.id].name
	var detail := "Choose a command."
	if bag:
		title = "Battle items"
		detail = game.journey.items[game.options[game.cursor]].description
	elif move:
		var key: String = game.options[game.cursor].id
		title = "Last Push"
		detail = "Out of PP. Deals recoil damage."
		if key != "fallback":
			var m: Dictionary = game.rules.moves[key]
			title = m.name
			detail = "%s   /   %s\nPower %s     Accuracy %d" % [m.type.capitalize(), m.category.capitalize(), str(int(m.power)) if m.power else "-", m.accuracy]
	_text(title, 71, 555, 28, WHITE, true, 426)
	_wrap(detail, 72, 594, 413, 21, MUTED)
	_text(("B" if game.gamepad else "X") + "   Back" if move or bag else ("A" if game.gamepad else "Z") + "   Choose", 72, 661, 18, TEAL)
	if move or bag:
		targets.append([Rect2(64, 625, 145, 64), "back"])
	for i in game.options.size():
		var value = game.options[i]
		var tint: Color = [CORAL, GOLD, TEAL, Color("85c6ff")][i]
		var label := str(value)
		var extra := ""
		if bag:
			label = game.journey.items[value].name
			extra = "x%d" % game.state.bag[value]
		elif move:
			if value.id == "fallback":
				label = "Last Push"
			else:
				var data: Dictionary = game.rules.moves[value.id]
				tint = Color(TYPES[data.type])
				label = data.name
				extra = "%d/%d PP" % [value.pp, data.pp]
		var r := Rect2(525 + 350 * (i % 2), (560 if bag else 518) + 82 * floori(i / 2.0), 337, 71)
		_button(r, i, label, extra, tint)


func _button(r: Rect2, i: int, label: String, extra := "", tint := GOLD) -> void:
	var on: bool = i == game.cursor
	_box(r, tint if on else SLATE, 17)
	var mid := r.position.y + r.size.y / 2
	var x := r.position.x
	if on:
		var a := Vector2(x + 23, mid)
		draw_colored_polygon(PackedVector2Array([a + Vector2(-5,-8), a + Vector2(6,0), a + Vector2(-5,8)]), INK)
	else:
		draw_circle(Vector2(x + 22, mid), 5, tint)
	_text(label, x + 42, mid + 8, 23, INK if on else LIGHT, true, r.size.x - (164 if extra else 62))
	if extra:
		_text(extra, x + r.size.x - 141, mid + 7, 17, INK if on else MUTED, true, 121, HORIZONTAL_ALIGNMENT_RIGHT)
	targets.append([r, i])


func _panel() -> void:
	draw_rect(Rect2(0, 0, 1280, 720), Color("0a213e80"))
	var mode: String = game.mode
	var state: Dictionary = game.state
	var n: int = game.options.size()
	var cursor: int = game.cursor
	var list: bool = mode in ["party", "give", "medic", "switch", "deposit", "withdraw"]
	var chosen = game.options[cursor]
	var start := clampi(cursor - 2, 0, maxi(n - 6, 0))
	var left := Rect2(110, 69, 1060, 540)
	_box(left, INK, 32, true)
	_compass(Vector2(164, 128))
	var heading: String = HEADINGS[mode]
	if mode == "medic":
		heading = "Use " + game.journey.items.tonic.name
	elif mode == "dex":
		heading = game.config.get("guide_label", heading)
	_text(heading, 204, 139, 33, WHITE, true, 291)
	_text("%02d   /   %02d" % [cursor + 1, n], 485, 137, 18, MUTED, true, 96, HORIZONTAL_ALIGNMENT_RIGHT)
	for i in range(start, mini(start + 6, n)):
		var row = game.options[i]
		var title := str(row)
		var extra := ""
		if list:
			title = game.rules.species[row.id].name
			extra = "Lv. %d     %d/%d" % [row.level, row.hp, row.max_hp]
		elif mode in ["shop", "bag"]:
			title = game.journey.items[row].name
			extra = "%d coins" % game.journey.items[row].price if mode == "shop" else "x%d" % state.bag.get(row, 0)
		elif mode == "dex":
			title = game.rules.species[row].name if state.seen.has(row) else "?????"
			extra = "Caught" if state.owned.has(row) else ("Seen" if state.seen.has(row) else "")
		elif mode == "menu" and row == "Field guide":
			title = game.config.get("guide_label", title)
		elif mode == "menu" and row == "Sound":
			extra = "On" if game.sound_on else "Off"
		_button(Rect2(148, 172 + 67 * (i - start), 435, 58), i, title, extra)
	_box(Rect2(622, 103, 508, 466), DEEP, 22)
	if list or mode == "summary":
		_summary(chosen if list else state.party[game.selected_mon])
	elif mode in ["bag", "shop"]:
		var row: Dictionary = game.journey.items[chosen]
		_pill("%d COINS" % state.money, 655, 140, 158)
		_text(row.name, 656, 243, 36, WHITE, true, 436)
		_wrap(row.description, 657, 298, 422, 24, MUTED)
		_text("In bag     %d" % state.bag.get(chosen, 0), 656, 522, 24, GOLD)
	elif mode == "dex":
		_pill("%d SEEN      %d CAUGHT" % [state.seen.size(), state.owned.size()], 656, 139, 242)
		if state.seen.has(chosen):
			var mon: Dictionary = game.rules.species[chosen]
			_text(mon.name, 656, 237, 36)
			_text(" / ".join(mon.types).capitalize(), 657, 276, 23, Color(TYPES[mon.types[0]]))
			_text("Ability", 657, 337, 18, MUTED)
			_text(mon.ability, 657, 374, 25)
			if state.owned.has(chosen):
				_stats(mon.base, 435)
		else:
			_text("Uncharted", 657, 237, 30)
			_wrap("Encounter this species to add it to your guide.", 657, 296, 416, 22, MUTED)
	else:
		_pill(game.config.players[state.player].to_upper(), 656, 137, 150)
		_text(game.journey.maps[game.field.map_id].name, 656, 227, 32, WHITE, true, 438)
		_text("%d coins" % state.money, 658, 270, 23, GOLD)
		_text("Party    %d / 6        Storage    %d" % [state.party.size(), state.box.size()], 658, 327, 22)
		var note: String = game.config.intro
		if state.flags.has("rival"):
			note = "You reached the lookout. Speak to %s there to battle again." % game.journey.trainers.rival.name
		if mode == "save":
			note = "Write your progress to this device? This replaces your current save."
		elif mode == "vault":
			note = "Deposit a party member or withdraw one from storage."
		elif mode == "rematch":
			note = "Face %s again. Rematches do not pay out coins." % game.journey.trainers.rival.name
		_wrap(note, 657, 409, 428, 22, MUTED, 5)
	_box(Rect2(865, 632, 367, 63), INK, 30)
	_hints(not (mode == "switch" and game.battle.forced), "Close" if mode == "dex" else "Confirm")


func _stats(source: Dictionary, y: int) -> void:
	for i in 6:
		var key: String = ["hp", "atk", "def", "spa", "spd", "spe"][i]
		var x := 653 + 74 * i
		_center(["HP", "ATK", "DEF", "Sp.A", "Sp.D", "SPD"][i], x, y, 68, 16, MUTED)
		_center(str(int(source.get("max_hp" if key == "hp" and source.has("max_hp") else key))), x, y + 28, 68, 22)


func _summary(mon: Dictionary) -> void:
	var row: Dictionary = game.rules.species[mon.id]
	_text(row.name, 649, 149, 29, WHITE, true, 302)
	_text("Lv. %d" % mon.level, 981, 148, 22, MUTED)
	_bar(651, 168, 278, float(mon.hp) / mon.max_hp)
	_text("%d / %d" % [mon.hp, mon.max_hp], 948, 180, 18)
	var condition: String = mon.status if mon.hp else "Fainted"
	_text(condition.capitalize() if condition else " / ".join(row.types).capitalize(), 652, 211, 18, CORAL if condition else TEAL)
	_text("XP   %d / %d" % [mon.xp, game.rules.xp_needed(mon)], 881, 211, 17, MUTED)
	_stats(mon, 252)
	var held: String = game.journey.items[mon.held].name if mon.held else "No item"
	_text("%s     /     %s" % [mon.ability, held], 652, 323, 19, GOLD)
	for i in mon.moves.size():
		var slot: Dictionary = mon.moves[i]
		var move: Dictionary = game.rules.moves[slot.id]
		var y: int = 349 + i * 51
		_pill(move.type.capitalize(), 652, y, 107, Color(TYPES[move.type]), 15)
		_text(move.name, 772, y + 22, 20, WHITE, true, 197)
		_text("%d/%d PP" % [slot.pp, move.pp], 980, y + 22, 16, MUTED)
