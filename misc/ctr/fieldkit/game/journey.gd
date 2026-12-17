extends RefCounted
const Context = preload("res://mte/context.gd")
## Durable game state. No nodes or runtime objects go into a save.
const Rules = preload("res://game/rules.gd")
const VERSION := 1
const LIMIT := 6
var rules := Rules.new()
var config := _table("adventure")
var maps := _table("maps")
var trainers := _table("trainers")
var items := rules.items
var state: Dictionary
var path := "user://journey.dat" if Context.root.is_empty() else "user://journey-%s.dat" % Context.scope()


func _table(id: String) -> Dictionary:
	return Context.read_table(id)


func start(player: String, starter: String) -> void:
	state = {
		"version": VERSION, "player": player, "starter": starter,
		"map": config.home, "at": maps[config.home].spawn.duplicate(),
		"party": [], "box": [], "flags": {}, "seen": {}, "owned": {},
		"money": int(config.funds), "bag": {}
	}
	for id in config.inventory:
		state.bag[id] = int(config.inventory[id])
	recruit(rules.make_mon(starter, 5))


func record(mon: Dictionary, owned := false) -> void:
	state.seen[mon.id] = true
	if owned:
		state.owned[mon.id] = true


func recruit(mon: Dictionary) -> String:
	record(mon, true)
	if state.party.size() < LIMIT:
		state.party.append(mon)
		return "joined your party."
	state.box.append(mon)
	return "went to storage."


func transfer(index: int, deposit: bool) -> String:
	var party: Array = state.party
	var box: Array = state.box
	if deposit:
		if party.size() == 1:
			return "Keep at least one partner with you."
		var healthy := false
		for i in party.size():
			if i != index and party[i].hp > 0:
				healthy = true
		if not healthy:
			return "Keep a conscious partner with you."
		box.append(party.pop_at(index))
	elif party.size() < LIMIT:
		party.append(box.pop_at(index))
	else:
		return "Your party is full. Deposit a partner first."
	return ""


func heal() -> void:
	for mon in state.party:
		rules.heal(mon)


func use_item(item: String, target: int) -> String:
	if state.bag.get(item, 0) <= 0:
		return "You have none left."
	var mon: Dictionary = state.party[target]
	match items[item].effect:
		"heal":
			if mon.hp == 0 or mon.hp == mon.max_hp:
				return "It would have no effect."
			mon.hp = mini(mon.max_hp, mon.hp + 20)
		"hold":
			if mon.held != "":
				return "Already holding an item. Take it back in Party first."
			mon.held = item
		_:
			return "Use this in a wild battle."
	state.bag[item] -= 1
	return "%s received a %s." % [rules.species[mon.id].name, items[item].name]


func buy(id: String) -> String:
	var price := int(items[id].price)
	if state.money < price:
		return "You don't have enough money."
	state.money -= price
	state.bag[id] = state.bag.get(id, 0) + 1
	return "Bought one %s." % items[id].name


func opponents(id: String) -> Array:
	var team := []
	for member in trainers[id].party:
		var species: String = config.counters[state.starter] if member.id == "counter" else member.id
		team.append(rules.make_mon(species, int(member.level)))
	return team


func _valid_mon(mon: Variant) -> bool:
	if not mon is Dictionary or not rules.species.has(mon.get("id")):
		return false
	for key in ["hp", "level", "max_hp", "xp", "sleep", "atk", "def", "spa", "spd", "spe"]:
		if not mon.get(key) is int:
			return false
	if mon.level < 1 or mon.level > 100 or mon.hp < 0 or mon.hp > mon.max_hp:
		return false
	for key in ["held", "status", "ability"]:
		if not mon.get(key) is String:
			return false
	if mon.held != "" and not items.has(mon.held):
		return false
	for key in ["iv", "ev"]:
		if not mon.get(key) is Dictionary:
			return false
		for stat in Rules.STATS:
			if not mon[key].get(stat) is int:
				return false
	if not mon.get("moves") is Array or mon.moves.is_empty() or mon.moves.size() > 4:
		return false
	for slot in mon.moves:
		if not slot is Dictionary or not rules.moves.has(slot.get("id")) or not slot.get("pp") is int:
			return false
	return true


func _read(file_name: String) -> Dictionary:
	if not FileAccess.file_exists(file_name):
		return {}
	var file := FileAccess.open(file_name, FileAccess.READ)
	if not file or file.get_length() > 16777216 or file.get_length() < 8:
		return {}
	var data = file.get_var(false)
	if not data is Dictionary or data.get("version") != VERSION:
		return {}
	if not config.players.has(data.get("player")) or not data.get("starter") in config.starters:
		return {}
	if not maps.has(data.get("map")) or not data.get("at") is Array or data.at.size() != 2:
		return {}
	for v in data.at:
		if typeof(v) not in [TYPE_INT, TYPE_FLOAT] or not is_finite(v):
			return {}
	for key in ["seen", "owned", "flags", "bag"]:
		if not data.get(key) is Dictionary:
			return {}
	if not data.get("money") is int or not data.get("party") is Array or not data.get("box") is Array:
		return {}
	for id in config.inventory:
		if not data.bag.get(id) is int or data.bag[id] < 0:
			return {}
	if data.party.is_empty() or data.party.size() > LIMIT:
		return {}
	var ready := false
	for mon in data.party + data.box:
		if not _valid_mon(mon):
			return {}
	for mon in data.party:
		ready = ready or mon.hp > 0
	return data if ready else {}


func read_save() -> Dictionary:
	var saved := _read(path)
	return _read(path + ".bak") if saved.is_empty() else saved


func save(map_id: String, at: Vector2) -> bool:
	state.map = map_id
	state.at = [at.x, at.y]
	var tmp := path + ".tmp"
	var output := FileAccess.open(tmp, FileAccess.WRITE)
	if not output:
		return false
	output.store_var(state, false)
	output.close()
	if _read(tmp) != state:
		return false
	var dir := DirAccess.open("user://")
	if not _read(path).is_empty() and dir.rename(path, path + ".bak") != OK:
		return false
	return dir.rename(tmp, path) == OK
