extends RefCounted
## Pure progression and combat data. No scene tree, input or UI dependence.
## Build live creatures via make_mon(). Species are templates, moves in a
## creature's four slots carry their own PP. All persistent values are JSON-safe.

const CHART := {
	"normal": {"rock": 0.5, "steel": 0.5, "ghost": 0},
	"fire": {"fire": 0.5, "water": 0.5, "grass": 2, "ice": 2, "bug": 2, "rock": 0.5, "dragon": 0.5, "steel": 2},
	"water": {"fire": 2, "water": 0.5, "grass": 0.5, "ground": 2, "rock": 2, "dragon": 0.5},
	"electric": {"water": 2, "electric": 0.5, "grass": 0.5, "ground": 0, "flying": 2, "dragon": 0.5},
	"grass": {"fire": 0.5, "water": 2, "grass": 0.5, "poison": 0.5, "ground": 2, "flying": 0.5, "bug": 0.5, "rock": 2, "dragon": 0.5, "steel": 0.5},
	"ice": {"fire": 0.5, "water": 0.5, "grass": 2, "ice": 0.5, "ground": 2, "flying": 2, "dragon": 2, "steel": 0.5},
	"fighting": {"normal": 2, "ice": 2, "poison": 0.5, "flying": 0.5, "psychic": 0.5, "bug": 0.5, "rock": 2, "ghost": 0, "dark": 2, "steel": 2, "fairy": 0.5},
	"poison": {"grass": 2, "poison": 0.5, "ground": 0.5, "rock": 0.5, "ghost": 0.5, "steel": 0, "fairy": 2},
	"ground": {"fire": 2, "electric": 2, "grass": 0.5, "poison": 2, "flying": 0, "bug": 0.5, "rock": 2, "steel": 2},
	"flying": {"electric": 0.5, "grass": 2, "fighting": 2, "bug": 2, "rock": 0.5, "steel": 0.5},
	"psychic": {"fighting": 2, "poison": 2, "psychic": 0.5, "dark": 0, "steel": 0.5},
	"bug": {"fire": 0.5, "grass": 2, "fighting": 0.5, "poison": 0.5, "flying": 0.5, "psychic": 2, "ghost": 0.5, "dark": 2, "steel": 0.5, "fairy": 0.5},
	"rock": {"fire": 2, "ice": 2, "fighting": 0.5, "ground": 0.5, "flying": 2, "bug": 2, "steel": 0.5},
	"ghost": {"normal": 0, "psychic": 2, "ghost": 2, "dark": 0.5},
	"dragon": {"dragon": 2, "steel": 0.5, "fairy": 0},
	"dark": {"fighting": 0.5, "psychic": 2, "ghost": 2, "dark": 0.5, "fairy": 0.5},
	"steel": {"fire": 0.5, "water": 0.5, "electric": 0.5, "ice": 2, "rock": 2, "steel": 0.5, "fairy": 2},
	"fairy": {"fire": 0.5, "fighting": 2, "poison": 0.5, "dragon": 2, "dark": 2, "steel": 0.5},
}

const MAX_LEVEL := 100
const STATS := ["hp", "atk", "def", "spa", "spd", "spe"]
const BOOST := {"Greenheart": "grass", "Kindling": "fire", "Undertow": "water"}

var species: Dictionary
var moves: Dictionary
var items: Dictionary


func _init() -> void:
	species = JSON.parse_string(FileAccess.get_file_as_string("res://data/species.json"))
	moves = JSON.parse_string(FileAccess.get_file_as_string("res://data/moves.json"))
	items = JSON.parse_string(FileAccess.get_file_as_string("res://data/items.json"))


func effectiveness(attack_type: String, target_types: Array) -> float:
	var result := 1.0
	for t in target_types:
		result *= CHART.get(attack_type, {}).get(t, 1.0)
	return result


func make_mon(id: String, level: int) -> Dictionary:
	var mon := {
		"id": id, "level": clampi(level, 1, MAX_LEVEL), "xp": 0,
		"ability": species[id].ability, "held": "", "status": "", "sleep": 0,
		"moves": [], "iv": {}, "ev": {}
	}
	for stat in STATS:
		# Fixed starting values keep authored encounters reproducible.
		mon.iv[stat] = 15
		mon.ev[stat] = 0
	recalculate(mon)
	mon.hp = mon.max_hp
	for entry in species[id].learn:
		if int(entry[0]) <= mon.level:
			_learn(mon, entry[1], [])
	return mon


func recalculate(mon: Dictionary) -> void:
	# Keep current damage through a level or species change. Never revive.
	var old_max := int(mon.get("max_hp", 0))
	for stat in STATS:
		var base_stat := int(species[mon.id].base[stat])
		var raw := 2 * base_stat + int(mon.iv[stat]) + floori(mon.ev[stat] / 4.0)
		var scaled := floori(raw * mon.level / 100.0)
		if stat == "hp":
			mon.max_hp = scaled + int(mon.level) + 10
		else:
			mon[stat] = scaled + 5
	if old_max > 0 and mon.hp > 0:
		mon.hp = clampi(mon.hp + mon.max_hp - old_max, 1, mon.max_hp)


func heal(mon: Dictionary) -> void:
	mon.hp = mon.max_hp
	mon.status = ""
	mon.sleep = 0
	for slot in mon.moves:
		slot.pp = int(moves[slot.id].pp)


func has_pp(mon: Dictionary) -> bool:
	for slot in mon.moves:
		if slot.pp > 0:
			return true
	return false


func xp_needed(mon: Dictionary) -> int:
	# Difference between successive cubes. Use 1 at the cap for UI ratios.
	var level := int(mon.level)
	return 3 * level * level + 3 * level + 1 if level < MAX_LEVEL else 1


func gain_xp(mon: Dictionary, amount: int, log_lines: Array) -> void:
	if mon.level >= MAX_LEVEL or amount <= 0:
		return
	var label: String = species[mon.id].name
	mon.xp += amount
	log_lines.append("%s gained %d XP." % [label, amount])
	while mon.level < MAX_LEVEL and mon.xp >= xp_needed(mon):
		mon.xp -= xp_needed(mon)
		mon.level += 1
		recalculate(mon)
		log_lines.append("%s reached level %d!" % [label, mon.level])
		for entry in species[mon.id].learn:
			if int(entry[0]) == mon.level:
				_learn(mon, entry[1], log_lines)
	if mon.level == MAX_LEVEL:
		mon.xp = 0


func evolve(mon: Dictionary, log_lines: Array) -> void:
	var template: Dictionary = species[mon.id]
	if not template.has("evolution") or mon.level < template.evolution.level:
		return
	mon.id = template.evolution.id
	mon.ability = species[mon.id].ability
	recalculate(mon)
	log_lines.append("%s evolved into %s!" % [template.name, species[mon.id].name])
	for entry in species[mon.id].learn:
		if int(entry[0]) == mon.level:
			_learn(mon, entry[1], log_lines)


func _learn(mon: Dictionary, move_id: String, log_lines: Array) -> void:
	for slot in mon.moves:
		if slot.id == move_id:
			return
	var message := "%s learned %s" % [species[mon.id].name, moves[move_id].name]
	if mon.moves.size() >= 4:
		var oldest: Dictionary = mon.moves.pop_front()
		message += " in place of %s" % moves[oldest.id].name
	mon.moves.append({"id": move_id, "pp": int(moves[move_id].pp)})
	log_lines.append(message + "!")


func damage(attacker: Dictionary, move: Dictionary, offense: int, defense: int,
		multiplier: float, critical: bool, roll: int) -> int:
	if multiplier == 0.0 or move.power == 0:
		return 0
	var level_factor := floori(attacker.level * 2.0 / 5.0) + 2
	var damage_base := floori(level_factor * move.power * offense / (50.0 * defense)) + 2
	var modifier := multiplier * roll / 100.0
	if critical:
		modifier *= 1.5
	if move.type in species[attacker.id].types:
		modifier *= 1.5
	if attacker.hp * 3 <= attacker.max_hp and BOOST.get(attacker.ability) == move.type:
		modifier *= 1.5
	if attacker.status == "burn" and move.category == "physical":
		modifier *= 0.5
	return maxi(1, floori(damage_base * modifier))
