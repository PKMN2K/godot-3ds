extends Node
## Single-screen flow. Field and stage share the main camera viewport.
const Controls = preload("res://game/controls.gd")
const Journey = preload("res://game/journey.gd")
const Field = preload("res://world/field.gd")
const Stage = preload("res://ui/stage.gd")
const Hud = preload("res://ui/hud.gd")
const Cast = preload("res://art/cast.gd")
const Battle = preload("res://game/battle.gd")
const Sound = preload("res://game/sound.gd")
const MENU := ["Party", "Bag", "Field guide", "Save", "Sound", "Return"]
const COMMANDS := ["Fight", "Bag", "Party", "Run"]
const BATTLE_ITEMS := ["tonic", "prism"]

var journey := Journey.new()
var rules := journey.rules
var config := journey.config
var stage := Stage.new()
var field := Field.new()
var hud := Hud.new()
var sound := Sound.new()
var sound_on := true
var mode := ""
var cursor := 0
var options: Array = []
var player_id := ""
var selected_mon := 0
var item_id := ""
var saved: Dictionary
var speaker := ""
var message := ""
var next_mode := ""
var next_cursor := 0
var trainer := ""
var enemies := []
var battle: Battle
var frames: Dictionary
var lines := []
var line_index := 0
var script_steps := []
var repeat_direction := ""
var repeat_clock := 0.0
var gamepad := false
var capture_delay := 0.0
var wait_for_release := false
var state: Dictionary:
	get: return journey.state


func _ready() -> void:
	Controls.install()
	add_child(stage)
	add_child(sound)
	hud.game = self
	add_child(hud)
	sound.theme("field")
	saved = journey.read_save()
	if not saved.is_empty():
		player_id = saved.player
		Cast.hero_id = player_id
		stage.duel(player_id + "_battle", "rival_battle")
		show_mode("resume")
	else:
		show_mode("hero")


func _process(delta: float) -> void:
	capture_delay = maxf(0.0, capture_delay - delta)
	for action in ["accept", "back", "menu"]:
		if Input.is_action_just_pressed(action):
			command(action)
			return
	if mode == "field":
		return
	if wait_for_release:
		for held in Controls.DIRECTIONS:
			if Input.is_action_pressed(held):
				return
		wait_for_release = false
		repeat_direction = ""
	for direction in Controls.DIRECTIONS:
		if Input.is_action_pressed(direction):
			if repeat_direction != direction:
				repeat_direction = direction
				repeat_clock = 0.39
				command(direction)
			else:
				repeat_clock -= delta
				if repeat_clock <= 0:
					repeat_clock = 0.13
					command(direction)
			return
	repeat_direction = ""


func _input(event: InputEvent) -> void:
	var previous := gamepad
	if event is InputEventKey or event is InputEventMouseButton:
		gamepad = false
	elif event is InputEventJoypadButton or (event is InputEventJoypadMotion and absf(event.axis_value) > 0.4):
		gamepad = true
	if previous != gamepad:
		hud.queue_redraw()
	if event is InputEventMouseButton and event.pressed:
		if event.button_index == MOUSE_BUTTON_RIGHT:
			command("back")
		elif event.button_index == MOUSE_BUTTON_LEFT:
			hud.choose(event.position)


func _list_for(page: String) -> Array:
	match page:
		"resume": return ["Continue", "New game"]
		"hero": return config.players.keys()
		"starter": return config.starters
		"menu": return MENU
		"party", "switch", "give", "medic", "deposit": return state.party
		"summary": return ["Make lead", "Take item", "Back"]
		"vault": return ["Deposit", "Withdraw"]
		"withdraw": return state.box
		"dex": return rules.species.keys()
		"bag", "shop": return journey.items.keys()
		"save": return ["Save game", "Cancel"]
		"rematch": return ["Battle again", "Later"]
		"combat": return COMMANDS
		"battle_bag": return BATTLE_ITEMS
		"technique":
			var lead: Dictionary = state.party[battle.active]
			return lead.moves if rules.has_pp(lead) else [{"id":"fallback"}]
	return []


func show_mode(page: String, index := 0) -> void:
	if mode == "field" and page != "field":
		wait_for_release = true
	mode = page
	options = _list_for(page)
	cursor = clampi(index, 0, maxi(0, options.size() - 1))
	if field.is_inside_tree():
		field.set_enabled(page == "field")
	if page == "field":
		stage.set_enabled(false)
		field.visible = true
	if page in ["hero", "starter"]:
		_pose()
	hud.queue_redraw()


func _pose() -> void:
	if mode == "hero":
		Cast.hero_id = "hero"
		var ids := []
		for key in options:
			ids.append(key + "_battle")
		stage.trainers(ids, cursor)
	elif mode == "starter":
		stage.starters(options, cursor)


func point(index: int) -> void:
	if index != cursor and index >= 0 and index < options.size():
		cursor = index
		sound.cue("move")
		_pose()
		hud.queue_redraw()


func command(action: String) -> void:
	if capture_delay > 0.0:
		return
	if mode == "field":
		if action == "accept":
			field.interact()
		elif action in ["back", "menu"]:
			sound.cue("ok")
			show_mode("menu")
		return
	if action in Controls.DIRECTIONS:
		if options.size() <= 1:
			return
		var step := 1 if action in ["right", "down"] else -1
		if mode in ["combat", "technique"] and options.size() > 2 and action in ["up", "down"]:
			step *= 2
		point(posmod(cursor + step, options.size()))
		return
	sound.cue("ok")
	if mode == "say":
		if next_mode == "script":
			_step()
		elif next_mode == "end":
			_end_encounter()
		else:
			show_mode(next_mode, next_cursor)
	elif mode == "duel":
		_prompt()
	elif mode == "log":
		_next_line()
	elif action in ["back", "menu"]:
		_cancel()
	elif not options.is_empty():
		_confirm()


func _cancel() -> void:
	match mode:
		"hero":
			if not saved.is_empty():
				stage.duel(saved.player + "_battle", "rival_battle")
				show_mode("resume")
		"starter": show_mode("hero", config.players.keys().find(player_id))
		"menu", "vault", "shop", "rematch": show_mode("field")
		"deposit", "withdraw": show_mode("vault", int(mode == "withdraw"))
		"party": show_mode("menu")
		"bag": show_mode("menu", 1)
		"dex": show_mode("menu", 2)
		"save": show_mode("menu", 3)
		"summary": show_mode("party", selected_mon)
		"give": show_mode("bag", journey.items.keys().find(item_id))
		"technique": show_mode("combat")
		"battle_bag": show_mode("combat", 1)
		"medic": show_mode("battle_bag")
		"switch":
			if not battle.forced:
				show_mode("combat", 2)


func _confirm() -> void:
	var value = options[cursor]
	match mode:
		"resume":
			if cursor == 0:
				journey.state = saved.duplicate(true)
				player_id = state.player
				_open_field()
			else:
				show_mode("hero")
		"hero":
			player_id = value
			show_mode("starter")
		"starter":
			journey.start(player_id, value)
			_open_field()
			say(config.title, config.intro)
		"menu":
			match value:
				"Sound":
					sound_on = sound.toggle()
					hud.queue_redraw()
				"Return": show_mode("field")
				"Field guide": show_mode("dex")
				_: show_mode(value.to_lower())
		"save":
			if cursor == 1:
				_cancel()
			else:
				var p := field.player.position
				var ok := journey.save(field.map_id, Vector2(p.x, p.z))
				say("Journal", "Progress saved." if ok else "Unable to save. Check the save folder and free space.", "menu", 3)
		"dex": _cancel()
		"party":
			selected_mon = cursor
			show_mode("summary")
		"summary":
			if cursor == 0:
				if state.party[selected_mon].hp <= 0:
					say("Party", "Heal this partner before making it your lead.", "summary")
				else:
					state.party.push_front(state.party.pop_at(selected_mon))
					show_mode("party")
			elif cursor == 1:
				var member: Dictionary = state.party[selected_mon]
				if member.held == "":
					say("Party", "This partner isn't holding anything.", "summary", 1)
				else:
					state.bag[member.held] += 1
					member.held = ""
					show_mode("summary", 1)
			else:
				_cancel()
		"bag":
			item_id = value
			if journey.items[value].effect == "catch":
				say("Bag", "Use this in a wild battle.", "bag", cursor)
			else:
				show_mode("give")
		"give":
			say("Bag", journey.use_item(item_id, cursor), "bag", journey.items.keys().find(item_id))
		"vault":
			if cursor == 1 and state.box.is_empty():
				say("Storage", "There are no partners in storage yet.", "vault", 1)
			else:
				show_mode("deposit" if cursor == 0 else "withdraw")
		"deposit", "withdraw":
			var issue := journey.transfer(cursor, mode == "deposit")
			if issue != "":
				say("Storage", issue, mode, cursor)
			else:
				show_mode("vault", int(mode == "withdraw"))
		"shop": say("Market", journey.buy(value), "shop", cursor)
		"rematch":
			if cursor == 0:
				_challenge("rival")
			else:
				_cancel()
		"combat":
			if cursor == 3:
				_turn("run")
			else:
				show_mode(["technique", "battle_bag", "switch"][cursor])
		"technique": _turn("move", -1 if value.id == "fallback" else cursor)
		"battle_bag":
			if value == "prism":
				_turn("prism")
			else:
				show_mode("medic")
		"medic": _turn("tonic", cursor)
		"switch": _turn("switch", cursor)


func _open_field() -> void:
	Cast.hero_id = player_id
	add_child(field)
	field.event.connect(on_event)
	field.setup(journey.maps, state.map, Vector2(state.at[0], state.at[1]), state.flags)
	show_mode("field")


func say(who: String, text: String, after := "field", index := 0) -> void:
	speaker = who
	message = text
	next_mode = after
	next_cursor = index
	show_mode("say")


func on_event(event: Dictionary) -> void:
	var id: String = event.get("id", "")
	match event.kind:
		"warp":
			var to: Array = event.get("target", event.get("at", journey.maps[event.map].spawn))
			field.enter(event.map, Vector2(to[0], to[1]))
			hud.queue_redraw()
		"wild":
			trainer = ""
			_begin([rules.make_mon(id, int(event.level))])
			_prompt()
		"trainer":
			if state.flags.has(id):
				say(journey.trainers[id].name, journey.trainers[id].after, "rematch" if id == "rival" else "field")
			else:
				_challenge(id)
		"shop": show_mode("shop")
		"storage": show_mode("vault")
		"heal":
			journey.heal()
			sound.cue("heal")
			say(event.name, event.text)
		"pickup":
			if not state.flags.has(id):
				state.flags[id] = true
				state.bag[event.item] = state.bag.get(event.item, 0) + int(event.count)
				say("Found", "%s  x%d" % [journey.items[event.item].name, event.count])
		"script":
			script_steps = event.steps.duplicate(true)
			_step()
		_: say(event.get("name", ""), event.get("text", ""))


func _step() -> void:
	# A script can branch on a badge, give an item once and chain dialogue.
	while not script_steps.is_empty():
		var step: Dictionary = script_steps.pop_front()
		if step.has("if_flag") and not state.flags.has(step.if_flag):
			continue
		if step.has("unless_flag") and state.flags.has(step.unless_flag):
			continue
		match step.kind:
			"talk":
				say(step.get("name", ""), step.text, "script")
				return
			"flag": state.flags[step.id] = true
			"give": state.bag[step.item] = state.bag.get(step.item, 0) + int(step.count)
			"heal": journey.heal()
			"trainer", "warp":
				on_event(step)
				if step.kind == "warp":
					show_mode("field")
				return
	show_mode("field")


func _challenge(id: String) -> void:
	trainer = id
	_begin(journey.opponents(id))
	stage.duel(player_id + "_battle", id + "_battle" if id == "rival" else "trainer_battle")
	stage.emote(0, "entrance")
	speaker = journey.trainers[id].name
	message = journey.trainers[id].before
	show_mode("duel")


func _begin(team: Array) -> void:
	field.set_enabled(false)
	field.visible = false
	enemies = team
	battle = Battle.new()
	battle.start(rules, state.party, enemies, state.bag, trainer != "")
	sound.theme("battle")


func _prompt() -> void:
	frames = {"ally": state.party[battle.active], "foe": enemies[battle.enemy]}
	stage.combat(frames.ally.id, frames.foe.id)
	journey.record(frames.foe)
	show_mode("switch" if battle.forced else "combat")


func _turn(action: String, index := 0) -> void:
	lines = battle.turn(action, index)
	line_index = -1
	_next_line()


func _next_line() -> void:
	line_index += 1
	if line_index < lines.size():
		var old_ally_hp: int = frames.ally.hp
		var old_foe_hp: int = frames.foe.hp
		frames = battle.frames[line_index]
		journey.record(frames.foe)
		stage.combat(frames.ally.id, frames.foe.id)
		if line_index == battle.capture_line:
			stage.capture(battle.outcome == "caught")
			capture_delay = 1.05
		elif battle.hits.has(line_index):
			stage.hit(battle.hits[line_index])
			sound.cue("hit")
		else:
			if frames.ally.hp == 0:
				stage.emote(0, "faint")
			elif old_ally_hp == 0:
				stage.emote(0, "idle")
			if frames.foe.hp == 0:
				stage.emote(1, "faint")
			elif old_foe_hp == 0:
				stage.emote(1, "idle")
		message = lines[line_index]
		show_mode("log")
		return
	for mon in state.party:
		journey.record(mon, true)
	match battle.outcome:
		"": _prompt()
		"caught":
			var captured: Dictionary = enemies[battle.enemy]
			sound.cue("catch")
			say("Caught", rules.species[captured.id].name + " " + journey.recruit(captured), "end")
		"win":
			if trainer == "":
				_end_encounter()
				return
			var npc: Dictionary = journey.trainers[trainer]
			var reward := 0 if state.flags.has(trainer) else int(npc.reward)
			state.money += reward
			state.flags[trainer] = true
			stage.duel(player_id + "_battle", "rival_battle" if trainer == "rival" else "trainer_battle")
			stage.emote(0, "victory")
			stage.emote(1, "defeat")
			sound.cue("win")
			say("Victory", "You defeated %s!  +%d coins" % [npc.name, reward] if reward else "You won the rematch!", "end")
		"lose":
			journey.heal()
			var home: Array = journey.maps[config.home].spawn
			field.enter(config.home, Vector2(home[0], home[1]))
			say("Back home", "Your party rested up in %s." % journey.maps[config.home].name, "end")
		_: _end_encounter()


func _end_encounter() -> void:
	battle = null
	trainer = ""
	frames.clear()
	sound.theme("field")
	show_mode("field")


func _exit_tree() -> void:
	if is_instance_valid(field) and not field.get_parent():
		field.free()
