extends SceneTree
## Run headless from the Fieldkit project root with
## godot --headless --script res://tests/battle_test.gd

const Rules = preload("res://game/rules.gd")
const Battle = preload("res://game/battle.gd")
var rules := Rules.new()
var battle := Battle.new()
var checks := 0
var failed := 0


func _init() -> void:
	_test_rules()
	_test_commands()
	_test_effects()
	_test_abilities()
	_test_playback()
	_test_outcomes()
	_test_rosters()
	print("Battle checks: %d, failures: %d" % [checks, failed])
	quit(1 if failed > 0 else 0)


func _check(condition: bool, note: String) -> void:
	checks += 1
	if not condition:
		push_error(note)
		failed += 1


func _start(party: Array, enemies: Array, bag := {}, trainer := false) -> void:
	battle.start(rules, party, enemies, bag, trainer)
	battle.rng.seed = 3984


func _sleeping(id: String) -> Dictionary:
	var target := rules.make_mon(id, 5)
	target.status = "sleep"
	target.sleep = 3
	return target


func _test_rules() -> void:
	_check(rules.CHART.size() == 18, "all standard types")
	_check(rules.effectiveness("grass", ["rock", "ground"]) == 4, "combined weakness")
	_check(rules.effectiveness("electric", ["ground", "flying"]) == 0, "immunity")
	_check(rules.effectiveness("dark", ["steel"]) == 1, "steel resistance update")
	_check(rules.effectiveness("dragon", ["fairy"]) == 0, "fairy immunity")
	_check(rules.effectiveness("grass", ["fire", "flying"]) == 0.25, "dual resistance")
	var mon := rules.make_mon("sprig", 5)
	_check(mon.hp == 20 and mon.spa == 11, "stat calculation")
	_check(rules.xp_needed(mon) == 91, "XP interval")
	var base := rules.damage(mon, rules.moves.bud_burst, 10, 10, 1.0, false, 100)
	_check(base == 7, "same-type bonus")
	mon.hp = 1
	_check(rules.damage(mon, rules.moves.bud_burst, 10, 10, 1.0, false, 100) > base, "low-HP ability")
	mon.status = "burn"
	mon.moves[0].pp = 0
	rules.heal(mon)
	_check(mon.status == "" and mon.hp == mon.max_hp and mon.moves[0].pp == 35, "restore")
	rules.gain_xp(mon, 5000000, [])
	_check(mon.level == 100 and mon.xp == 0 and mon.moves.size() == 4, "level and moves cap")


func _test_commands() -> void:
	var hero := rules.make_mon("coal", 5)
	var spare := rules.make_mon("sprig", 5)
	var target := _sleeping("shale")
	hero.moves[0].pp = 0
	var bag := {"tonic": 1, "prism": 1}
	_start([hero, spare], [target], bag, true)
	var state := [hero, spare, target, bag]
	var snapshot := state.duplicate(true)
	var seed_state := battle.rng.state
	for cmd in [["prism", 0], ["run", 0], ["move", -1], ["move", 0], ["move", 4],
			["switch", 0], ["switch", -1], ["tonic", 2], ["tonic", 1], ["what", 0]]:
		_check(battle.turn(cmd[0], cmd[1]).size() == 1, "reject %s" % [cmd])
	_check(state == snapshot and battle.rng.state == seed_state, "no mutation or RNG on errors")
	spare.hp = 1
	battle.turn("tonic", 1)
	_check(spare.hp == spare.max_hp and bag.tonic == 0 and target.sleep == 2, "targeted tonic")
	battle.turn("switch", 1)
	_check(battle.active == 1 and target.sleep == 1, "voluntary switch takes one turn")
	spare.status = "poison"
	spare.hp = 1
	battle.turn("move", 1)
	_check(spare.hp == 0 and battle.forced and battle.outcome == "", "forced switch after faint")
	battle.turn("move", 1)
	_check(battle.forced, "block moves until replaced")
	var saved_target := target.duplicate(true)
	battle.turn("switch", 0)
	_check(not battle.forced and battle.active == 0 and target == saved_target, "free replacement")
	_start([spare, hero], [target])
	_check(battle.active == 1, "skip fainted lead")
	for slot in hero.moves:
		slot.pp = 0
	target.sleep = 1
	battle.turn("move", -1)
	_check(hero.hp < hero.max_hp and target.hp < target.max_hp, "Last Push and recoil")


func _test_effects() -> void:
	var hero := rules.make_mon("spark", 7)
	var target := rules.make_mon("shale", 5)
	hero.moves = [{"id": "static_fur", "pp": 2}]
	target.moves = [{"id": "brace", "pp": 5}]
	_start([hero], [target])
	battle.turn("move")
	_check(target.status == "paralysis" and hero.moves[0].pp == 1, "status and PP")
	var other := _sleeping("sprig")
	hero.moves = [{"id": "scowl", "pp": 8}]
	_start([hero], [other])
	battle.turn("move")
	_check(battle._stages[1].def == -1, "stage drop")
	other.status = ""
	other.held = "berry"
	other.hp = 8
	other.moves = [{"id": "brace", "pp": 5}]
	battle.turn("move")
	_check(other.hp == 18 and other.held == "", "single-use berry")
	hero.moves = [{"id": "skip", "pp": 5}]
	other.moves = [{"id": "bump", "pp": 5}]
	hero.spe = 1
	other.hp = 1
	battle.turn("move")
	_check(battle.outcome == "win" and other.moves[0].pp == 5, "priority and cancel KO response")


func _test_abilities() -> void:
	var hero := rules.make_mon("tide", 5)
	var partner := rules.make_mon("sprig", 5)
	var target := _sleeping("shale")
	hero.ability = "Intimidate"
	partner.ability = "Intimidate"
	_start([hero, partner], [target])
	_check(battle._stages[1].atk == -1, "lead ability")
	battle.turn("switch", 1)
	_check(battle._stages[1].atk == -2, "switch-in ability")
	var triggered := 0
	var ranged := 0
	for i in 40:
		hero = rules.make_mon("tide", 5)
		target = _sleeping("shale")
		target.ability = "Static"
		_start([hero], [target])
		battle.rng.seed = i
		battle.turn("move", 2)
		ranged += int(hero.status == "paralysis")
		battle.turn("move", 0)
		triggered += int(hero.status == "paralysis")
	_check(ranged == 0, "Static skips ranged moves")
	_check(triggered > 0 and triggered < 40, "Static can paralyze on contact")


func _test_playback() -> void:
	var hero := rules.make_mon("sprig", 5)
	var target := rules.make_mon("sprig", 5)
	target.moves = [{"id": "bump", "pp": 12}]
	target.spe = 1
	_start([hero], [target])
	var log_lines := battle.turn("move")
	_check(battle.frames.size() == log_lines.size(), "one snapshot per message")
	_check(battle.hits.size() == 2 and battle.hits[0], "first impact on foe")
	_check(battle.frames[0].ally.hp == hero.max_hp and battle.frames[0].foe.hp == target.hp,
			"first strike before counterattack")
	var last: int = battle.hits.keys().back()
	_check(not battle.hits[last] and battle.frames[last].ally.hp == hero.hp, "counterattack")
	hero.moves[0].pp = 0
	_check(battle.frames[last].ally.moves[0].pp > 0, "nested snapshots safe from later edits")
	battle.turn("move")
	_check(battle.hits.is_empty() and battle.frames.size() == 1, "invalid command resets playback")


func _test_outcomes() -> void:
	var hero := rules.make_mon("tide", 7)
	var spare := rules.make_mon("wool", 3)
	var first := _sleeping("shale")
	var second := _sleeping("coal")
	first.hp = 1
	second.hp = 1
	hero.xp = rules.xp_needed(hero) - 1
	_start([hero, spare], [first, second], {}, true)
	battle.turn("move", 2)
	_check(battle.enemy == 1 and battle.outcome == "", "trainer replacement")
	_check(battle.frames[0].foe.id == first.id and battle.frames[0].foe.hp == 0,
			"knockout before replacement")
	_check(battle.frames[battle.frames.size() - 1].foe.id == second.id, "new opponent snapshot")
	_check(hero.level == 8 and hero.id == "tide" and hero.moves.size() == 4, "learn before evolution")
	_check(spare.xp > 0 or spare.level > 3, "shared XP")
	battle.turn("move", 1)
	_check(battle.outcome == "win" and hero.id == "surf", "win and evolve")
	var captured := _sleeping("spark")
	captured.hp = 1
	var bag := {"prism": 2}
	var party := [hero]
	_start(party, [captured], bag)
	battle.turn("prism")
	battle.turn("prism")
	_check(battle.outcome == "caught" and bag.prism == 1 and party.size() == 1, "capture only once")
	_start([hero], [rules.make_mon("shale", 3)])
	battle.turn("run")
	_check(battle.outcome == "fled", "faster escape")
	hero.hp = 1
	hero.status = "poison"
	_start([hero], [_sleeping("spark")])
	battle.turn("move", 0)
	_check(battle.outcome == "lose" and not battle.forced, "loss")


func _test_rosters() -> void:
	# Play every matchup with serialized creatures. JSON converts ints to
	# floats, which catches indexing and arithmetic bugs on loaded saves.
	for ally in rules.species:
		for foe in rules.species:
			var hero: Dictionary = JSON.parse_string(JSON.stringify(rules.make_mon(ally, 12)))
			var target := rules.make_mon(foe, 12)
			_start([hero], [target], {}, true)
			for n in 250:
				if battle.outcome != "":
					break
				var index := -1
				for i in hero.moves.size():
					if hero.moves[i].pp > 0:
						index = i
						break
				battle.turn("move", index)
			_check(battle.outcome in ["win", "lose"], "matchup %s vs %s resolves" % [ally, foe])
			_check(hero.hp >= 0 and target.hp >= 0, "HP bounds")
