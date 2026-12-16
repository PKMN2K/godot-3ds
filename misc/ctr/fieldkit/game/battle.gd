extends RefCounted
## One synchronous singles battle. The supplied party, enemies and inventory
## are live references. The caller owns storage, trainer flags and map events.
## Only valid commands consume time. Set rng.seed after start() for replays.

const Rules = preload("res://game/rules.gd")
const FALLBACK := {
	"name": "Last Push", "category": "physical", "power": 50, "type": "",
	"accuracy": 100, "recoil": 0.25
}
const STAT_NAMES := {"atk": "Attack", "def": "Defense", "spa": "Sp. Atk", "spd": "Sp. Def", "spe": "Speed"}
const IMMUNITIES := {
	"poison": ["steel", "poison"], "burn": ["fire"],
	"freeze": ["ice"], "paralysis": ["electric"]
}
const PLAYER := 0
const FOE := 1

var active := 0
var enemy := 0
var forced := false
var outcome := ""
var rng := RandomNumberGenerator.new()
## Log line -> target is foe. The UI can time hit effects without reading text.
var hits: Dictionary = {}
var capture_line := -1
## Snapshots for sequential playback. The live party is already at turn end.
var frames: Dictionary = {}

var _rules: Rules
var _party: Array
var _enemies: Array
var _bag: Dictionary
var _trainer: bool
var _escapes := 0
var _stages: Array
var _participants: Array
var _levelled: Array
var _log: Array
var _enemy_entering := false


func start(r: Rules, party: Array, enemies: Array, bag: Dictionary, trainer: bool) -> void:
	_rules = r
	_party = party
	_enemies = enemies
	_bag = bag
	_trainer = trainer
	active = _first_fit(party)
	enemy = _first_fit(enemies)
	_escapes = 0
	_stages = [{}, {}]
	_participants = [active]
	_levelled = []
	hits = {}
	capture_line = -1
	frames = {}
	_log = []
	_enemy_entering = false
	forced = false
	outcome = ""
	if active < 0:
		outcome = "lose"
	elif enemy < 0:
		outcome = "win"
	else:
		_entry(PLAYER, false)
		_entry(FOE, false)


func _frame(index: int) -> void:
	if active >= 0 and enemy >= 0:
		frames[index] = {
			"ally": _mon(PLAYER).duplicate(true), "foe": _mon(FOE).duplicate(true)
		}


func _say(line: String) -> void:
	_log.append(line)
	_frame(_log.size() - 1)


func _entry(side: int, announce := true) -> void:
	var source := _mon(side)
	if source.ability == "Intimidate":
		var target := 1 - side
		var old := int(_stages[target].get("atk", 0))
		if old > -6:
			_stages[target].atk = old - 1
			if announce:
				_say("%s's Intimidate lowered %s's Attack!" % [
						_name_of(source), _name_of(_mon(target))])


func _first_fit(team: Array) -> int:
	for i in team.size():
		if team[i].hp > 0:
			return i
	return -1


func _mon(side: int) -> Dictionary:
	return _party[active] if side == PLAYER else _enemies[enemy]


func _name_of(mon: Dictionary) -> String:
	return _rules.species[mon.id].name


func _error(action: String, index: int) -> String:
	if not outcome.is_empty():
		return "This battle has ended."
	if forced and action != "switch":
		return "Send out a healthy partner first."
	match action:
		"move":
			var mon := _mon(PLAYER)
			if not _rules.has_pp(mon):
				return "" if index == -1 else "No PP left. Use Last Push."
			if index < 0 or index >= mon.moves.size():
				return "Choose a move."
			if mon.moves[index].pp <= 0:
				return "That move has no PP left."
		"switch", "tonic":
			if index < 0 or index >= _party.size():
				return "Choose a partner."
			if _party[index].hp <= 0:
				return "That partner fainted."
			if action == "switch" and index == active:
				return "Already on the field."
			if action == "tonic":
				if _bag.get("tonic", 0) <= 0:
					return "Out of %s." % _rules.items.tonic.name
				if _party[index].hp >= _party[index].max_hp:
					return "Already at full HP."
		"prism":
			if _trainer:
				return "You can't catch a trainer's partner."
			if _bag.get("prism", 0) <= 0:
				return "Out of %s." % _rules.items.prism.name
		"run":
			if _trainer:
				return "You can't leave a trainer battle."
		_:
			return "Choose a battle command."
	return ""


func turn(action: String, index: int = 0) -> Array:
	hits = {}
	capture_line = -1
	frames = {}
	_log = []
	var error := _error(action, index)
	if not error.is_empty():
		_say(error)
		return _log
	if forced:
		_switch(index)
		return _log

	# Choose the opponent's move before resolving a voluntary switch.
	var reply := _choose_reply()
	match action:
		"switch":
			_switch(index)
		"tonic":
			_bag.tonic -= 1
			_restore(_party[index], 20, _rules.items.tonic.name)
		"prism":
			_try_capture()
		"run":
			_try_escape()
		"move":
			if _player_first(index, reply):
				_attack(PLAYER, index)
				_attack(FOE, reply)
			else:
				_attack(FOE, reply)
				_attack(PLAYER, index)
	if outcome.is_empty():
		if action != "move":
			_attack(FOE, reply)
		for side in [PLAYER, FOE]:
			_end_of_turn(_mon(side))
		_settle()
	if not outcome.is_empty():
		for slot in _levelled:
			var messages := []
			_rules.evolve(_party[slot], messages)
			for message in messages:
				_say(message)
	return _log


func _switch(index: int) -> void:
	active = index
	_stages[PLAYER] = {}
	forced = false
	if index not in _participants:
		_participants.append(index)
	_say("Go, %s!" % _name_of(_party[index]))
	_entry(PLAYER)
	if _enemy_entering:
		_enemy_entering = false
		_entry(FOE)


func _move(side: int, index: int) -> Dictionary:
	if index == -1:
		return FALLBACK
	return _rules.moves[_mon(side).moves[index].id]


func _choose_reply() -> int:
	var mon := _mon(FOE)
	var choices := []
	var best := -1
	var best_score := 0.0
	for i in mon.moves.size():
		if mon.moves[i].pp <= 0:
			continue
		choices.append(i)
		var choice := _move(FOE, i)
		var vs := _rules.effectiveness(choice.type, _rules.species[_mon(PLAYER).id].types)
		var score: float = choice.power * vs * choice.accuracy
		if choice.type in _rules.species[mon.id].types:
			score *= 1.5
		if score > best_score:
			best = i
			best_score = score
	if choices.is_empty():
		return -1
	if _trainer and best >= 0 and rng.randf() < 0.55:
		return best
	return choices[rng.randi_range(0, choices.size() - 1)]


func _player_first(index: int, reply: int) -> bool:
	var left := int(_move(PLAYER, index).get("priority", 0))
	var right := int(_move(FOE, reply).get("priority", 0))
	if left == right:
		left = _stat(PLAYER, "spe")
		right = _stat(FOE, "spe")
	if left == right:
		return rng.randi_range(0, 1) == 0
	return left > right


func _stat(side: int, key: String, ignore_bad := false, ignore_good := false) -> int:
	var mon := _mon(side)
	var stage := int(_stages[side].get(key, 0))
	if (ignore_bad and stage < 0) or (ignore_good and stage > 0):
		stage = 0
	var value: float = mon[key] * (2.0 + maxi(stage, 0)) / (2.0 + maxi(-stage, 0))
	if key == "spe":
		if mon.ability == "Hotfoot" and mon.status != "":
			value *= 1.5
		elif mon.status == "paralysis":
			value *= 0.25
	return maxi(1, floori(value))


func _can_act(mon: Dictionary) -> bool:
	var label := _name_of(mon)
	match mon.status:
		"sleep":
			if mon.get("sleep", 0) > 0:
				mon.sleep -= 1
				_say("%s is asleep." % label)
				return false
			mon.status = ""
			_say("%s woke up!" % label)
		"freeze":
			if rng.randf() >= 0.2:
				_say("%s is frozen." % label)
				return false
			mon.status = ""
			_say("%s thawed out!" % label)
		"paralysis":
			if rng.randf() < 0.25:
				_say("Paralysis stopped %s." % label)
				return false
	return true


func _attack(side: int, index: int) -> void:
	var source := _mon(side)
	var target := _mon(1 - side)
	if source.hp <= 0 or target.hp <= 0 or not _can_act(source):
		return
	var move := _move(side, index)
	if index >= 0:
		source.moves[index].pp -= 1
	_say("%s used %s!" % [_name_of(source), move.name])
	if rng.randi_range(1, 100) > move.accuracy:
		_say("It missed!")
		return
	if move.category != "status":
		var multiplier := _rules.effectiveness(move.type, _rules.species[target.id].types)
		if multiplier == 0:
			_say("It had no effect.")
			return
		var critical: bool = target.ability != "Hard Shell" and rng.randi_range(1, 16) == 1
		var physical: bool = move.category == "physical"
		var offense := _stat(side, "atk" if physical else "spa", critical)
		var defense := _stat(1 - side, "def" if physical else "spd", false, critical)
		var damage := _rules.damage(source, move, offense, defense, multiplier,
				critical, rng.randi_range(85, 100))
		var dealt := mini(target.hp, damage)
		hits[_log.size() - 1] = side == PLAYER
		target.hp -= dealt
		_frame(_log.size() - 1)
		if critical:
			_say("Critical hit!")
		if multiplier > 1:
			_say("Super effective!")
		elif multiplier < 1:
			_say("Not very effective...")
		if move.has("drain") and source.hp < source.max_hp:
			_restore(source, maxi(1, floori(dealt * move.drain)), move.name)
		if move.has("recoil"):
			source.hp = maxi(0, source.hp - maxi(1, roundi(source.max_hp * move.recoil)))
			_say("%s took recoil damage." % _name_of(source))
		if target.hp > 0 and target.status == "freeze" and move.type == "fire":
			target.status = ""
			_say("%s thawed out!" % _name_of(target))
		if target.ability == "Static" and move.get("contact", physical):
			if source.hp > 0 and source.status == "" and "electric" not in _rules.species[source.id].types:
				if rng.randf() < 0.3:
					source.status = "paralysis"
					_say("%s's Static paralyzed %s!" % [_name_of(target), _name_of(source)])
	if move.has("stage") or move.has("status"):
		var recipient := side if move.get("self", false) else 1 - side
		if _mon(recipient).hp > 0 and rng.randi_range(1, 100) <= move.get("chance", 100):
			_apply_effect(recipient, move)
	_held_item(source)
	_held_item(target)


func _apply_effect(side: int, move: Dictionary) -> void:
	var mon := _mon(side)
	var label := _name_of(mon)
	if move.has("stage"):
		var key: String = move.stage
		var previous := int(_stages[side].get(key, 0))
		var current := clampi(previous + int(move.change), -6, 6)
		if current == previous:
			_say("%s's %s can't change further." % [label, STAT_NAMES[key]])
		else:
			_stages[side][key] = current
			var change := "rose" if current > previous else "fell"
			_say("%s's %s %s!" % [label, STAT_NAMES[key], change])
	if move.has("status"):
		var types: Array = _rules.species[mon.id].types
		var blocked: bool = mon.status != "" or (move.status == "sleep" and mon.ability == "Wide Awake")
		for t in types:
			if t in IMMUNITIES.get(move.status, []):
				blocked = true
		if move.type == "electric" and "ground" in types:
			blocked = true
		if blocked:
			if move.category == "status":
				_say("It had no effect.")
			return
		mon.status = move.status
		if mon.status == "sleep":
			mon.sleep = rng.randi_range(1, 3)
		var status_text := {
			"paralysis": "is paralyzed", "burn": "was burned", "poison": "was poisoned",
			"sleep": "fell asleep", "freeze": "was frozen"
		}
		_say("%s %s!" % [label, status_text[mon.status]])


func _end_of_turn(mon: Dictionary) -> void:
	if mon.hp > 0 and mon.status in ["poison", "burn"]:
		mon.hp = maxi(0, mon.hp - maxi(1, floori(mon.max_hp / 8.0)))
		_say("%s took %s damage." % [_name_of(mon), mon.status])
		_held_item(mon)


func _held_item(mon: Dictionary) -> void:
	if mon.held == "berry" and mon.hp > 0 and mon.hp * 2 <= mon.max_hp:
		mon.held = ""
		_restore(mon, 10, _rules.items.berry.name)


func _restore(mon: Dictionary, amount: int, item: String) -> void:
	var restored := mini(mon.max_hp - mon.hp, amount)
	mon.hp += restored
	_say("%s restored %d HP to %s." % [item, restored, _name_of(mon)])


func _try_capture() -> void:
	var wild := _mon(FOE)
	_bag.prism -= 1
	capture_line = _log.size()
	_say("You threw a %s!" % _rules.items.prism.name)
	# Lower HP and a major condition make capture easier.
	var rate: float = _rules.species[wild.id].catch_rate
	var chance: float = rate / 255.0 * (1.0 - 2.0 * wild.hp / (3.0 * wild.max_hp))
	if wild.status in ["sleep", "freeze"]:
		chance *= 2.5
	elif wild.status != "":
		chance *= 1.5
	if chance >= 1.0 or rng.randf() < chance:
		outcome = "caught"
		_say("Caught %s!" % _name_of(wild))
		_reward()
	else:
		_say("%s slipped out of the %s!" % [_name_of(wild), _rules.items.prism.name])


func _try_escape() -> void:
	_escapes += 1
	var speed := _stat(PLAYER, "spe")
	var opponent := _stat(FOE, "spe")
	if speed >= opponent or rng.randi_range(0, 255) < 128.0 * speed / opponent + 30 * _escapes:
		outcome = "fled"
		_say("You got away safely.")
	else:
		_say("Couldn't escape!")


func _reward() -> void:
	var defeated := _mon(FOE)
	var base: float = _rules.species[defeated.id]["yield"] * defeated.level / 5.0
	if _trainer:
		base *= 1.5
	for i in _party.size():
		var member: Dictionary = _party[i]
		if member.hp <= 0:
			continue
		# Party-wide experience sharing. Participants get full experience.
		var amount := floori(base if i in _participants else base * 0.5)
		var before := int(member.level)
		var messages := []
		_rules.gain_xp(member, maxi(1, amount), messages)
		for message in messages:
			_say(message)
		if member.level > before and i not in _levelled:
			_levelled.append(i)


func _settle() -> void:
	var down: bool = _mon(PLAYER).hp <= 0
	var defeated: bool = _mon(FOE).hp <= 0
	if down:
		_say("%s fainted!" % _name_of(_mon(PLAYER)))
	if defeated:
		_say("%s fainted!" % _name_of(_mon(FOE)))
		_reward()
	if down and _first_fit(_party) < 0:
		outcome = "lose"
		_say("Your party is out of energy.")
		return
	if defeated:
		var next := _first_fit(_enemies)
		if next < 0:
			outcome = "win"
			_say("You won the battle!")
			return
		enemy = next
		_stages[FOE] = {}
		_participants = [] if down else [active]
		_say("The trainer sent out %s!" % _name_of(_mon(FOE)))
		# On simultaneous knockouts the new lead must exist before entry effects.
		_enemy_entering = down
		if not down:
			_entry(FOE)
	if down:
		forced = true
		_say("Choose your next partner.")
