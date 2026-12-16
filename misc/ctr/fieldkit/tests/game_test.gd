extends SceneTree
## Run after importing the project. Exercise the same controller, UI, scene,
## battle, content and save path code as an interactive session.
## godot --headless --path . --script res://tests/game_test.gd

const Main = preload("res://game/main.gd")
const Journey = preload("res://game/journey.gd")
const ImportedActor = preload("res://art/imported_actor.gd")

var game: Main
var failures := 0
var path := ""


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, reason: String) -> bool:
	if not ok:
		push_error(reason)
		failures += 1
	return ok


func _open() -> void:
	game = Main.new()
	# Avoid queuing sounds as this test can resolve an entire battle in one tick.
	game.sound.enabled = false
	game.journey.path = path
	root.add_child(game)


func _mode(expected: String) -> bool:
	return _check(game.mode == expected, "Expected %s, got %s" % [expected, game.mode])


func _choose(page: String, index := 0) -> void:
	if _mode(page) and _check(index >= 0 and index < game.options.size(), "Invalid choice on " + page):
		game.point(index)
		game.command("accept")


func _event(id: String) -> void:
	for event in game.journey.maps[game.field.map_id].events:
		if event.id == id:
			game.field.event.emit(event)
			return
	_check(false, "Missing event " + id)


func _read_log() -> void:
	for i in 48:
		if game.mode != "log":
			return
		_check(not game.message.is_empty(), "Empty battle line")
		game.command("accept")
	_check(false, "Battle log did not finish")


func _capture(id: String) -> void:
	# Use one of the partners and a level from the route encounter table.
	var before: int = game.state.bag.prism
	game.field.event.emit({"kind":"wild", "id":id, "level":5})
	if not _mode("combat"):
		return
	await process_frame
	_check(game.state.seen.has(id), "Missing sighting")
	_check(not game.field.visible and game.stage.visible, "Battle should replace the field")
	game.battle.rng.seed = 392
	_choose("combat", 1)
	_choose("battle_bag", game.options.find("prism"))
	await process_frame
	_check(game.capture_delay > 0.0, "Capture animation should start on a valid throw")
	game._process(1.1)
	_read_log()
	if _mode("say"):
		game.command("accept")
	_check(game.state.bag.prism == before - 1, "Capture should use one capsule")
	_check(game.state.owned.has(id), "New partner absent from guide")
	_check(game.state.party.size() == 2 and game.state.party[1].id == id, "Capture failed")
	_mode("field")


func _storage() -> void:
	_event("vault")
	_choose("vault")
	_choose("deposit", 1)
	_check(game.state.party.size() == 1 and game.state.box.size() == 1, "Deposit failed")
	_choose("vault")
	_choose("deposit")
	_mode("say")
	_check(game.state.party.size() == 1, "Deposited the last party member")
	game.command("accept")
	game.command("back")
	_choose("vault", 1)
	_choose("withdraw")
	_check(game.state.party.size() == 2 and game.state.box.is_empty(), "Withdraw failed")
	game.command("back")
	_mode("field")


func _best_move() -> int:
	var best := 0
	var rating := -1.0
	var defender: Array = game.rules.species[game.frames.foe.id].types
	for i in game.options.size():
		var slot: Dictionary = game.options[i]
		if slot.get("pp", 0) <= 0:
			continue
		var move: Dictionary = game.rules.moves[slot.id]
		var score: float = move.power * game.rules.effectiveness(move.type, defender)
		if score > rating:
			best = i
			rating = score
	return best


func _challenge(id: String) -> void:
	var before: int = game.state.money
	var capsules: int = game.state.bag.prism
	_event(id)
	if not _mode("duel"):
		return
	await process_frame
	game.command("accept")
	game.battle.rng.seed = 172
	_choose("combat", 1)
	_choose("battle_bag", game.options.find("prism"))
	_read_log()
	_check(game.state.bag.prism == capsules, "Trainer capture used a capsule")
	for i in 18:
		if game.mode == "switch":
			_check(game.battle.forced, "Unexpected switch")
			game.command("back")
			_mode("switch")
			for j in game.state.party.size():
				if game.state.party[j].hp > 0:
					_choose("switch", j)
					_read_log()
					break
		if game.mode != "combat":
			break
		_choose("combat")
		_choose("technique", _best_move())
		await process_frame
		_read_log()
	if not _mode("say"):
		return
	_check(game.state.flags.has(id), "Missing victory flag for " + id)
	_check(game.state.money == before + int(game.journey.trainers[id].reward), "Incorrect reward")
	game.command("accept")
	_mode("field")


func _play(profile: String, partner: String, wild: String) -> bool:
	_open()
	await process_frame
	_choose("hero", game.options.find(profile))
	game.command("back")
	_check(game.mode == "hero" and game.options[game.cursor] == profile, "Lost player selection")
	_choose("hero", game.cursor)
	await process_frame
	_choose("starter", game.options.find(partner))
	if not _mode("say"):
		return false
	game.command("accept")
	_mode("field")
	_check(game.state.player == profile and game.state.party[0].id == partner, "Incorrect start")
	if ResourceLoader.exists("res://models/%s.glb" % profile):
		var actor := game.field.player
		_check(actor is ImportedActor, "Player model fallback for " + profile)
		for action in ["idle", "walk", "run"]:
			_check(actor.has_method("play") and actor.call("play", action), "Missing " + action)
		actor.call("set_walking", false)
	_event("market")
	var coins: int = game.state.money
	_choose("shop", game.options.find("tonic"))
	_check(game.state.money == coins - int(game.journey.items.tonic.price), "Shop price")
	game.command("accept")
	game.command("back")
	_event("gate_north")
	await _capture(wild)
	if game.state.party.size() != 2:
		return false
	_event("gate_south")
	_storage()
	_event("clinic")
	game.command("accept")
	game.command("menu")
	_choose("menu", game.options.find("Party"))
	_choose("party", 1)
	await process_frame
	_choose("summary")
	_check(game.state.party[0].id == wild, "Lead did not change")
	game.command("back")
	game.command("back")
	_event("gate_north")
	await _challenge("trainer1")
	if not _mode("field"):
		return false
	_event("gate_south")
	_event("clinic")
	game.command("accept")
	_event("gate_north")
	game.command("menu")
	_choose("menu", game.options.find("Bag"))
	_choose("bag", game.options.find("berry"))
	_choose("give")
	_check(game.state.party[0].held == "berry", "Held item assignment")
	game.command("accept")
	game.command("back")
	game.command("back")
	await _challenge("rival")
	if not _mode("field"):
		return false
	_event("rival")
	game.command("accept")
	_choose("rematch", 1)
	game.command("menu")
	_choose("menu", game.options.find("Save"))
	_choose("save")
	if not _check(FileAccess.file_exists(path), "No test save was written"):
		return false
	var snapshot := game.state.duplicate(true)
	game.free()
	_open()
	await process_frame
	_choose("resume")
	_mode("field")
	_check(game.state == snapshot, "Restored data differs for " + profile)
	var at: Array = snapshot.at
	_check(game.field.map_id == snapshot.map, "Wrong map on resume")
	_check(game.field.player.position == Vector3(at[0], 0, at[1]), "Wrong spawn on resume")
	# Re-saving should keep the last valid snapshot even if the new file is damaged.
	game.state.money += 1
	_check(game.journey.save(snapshot.map, Vector2(at[0], at[1])), "Second save failed")
	var broken := FileAccess.open(path, FileAccess.WRITE)
	broken.store_8(0)
	broken.close()
	_check(game.journey.read_save() == snapshot, "Backup was not restored")
	print("Played %s with %s, caught %s" % [profile, partner, wild])
	return true


func _run() -> void:
	var config := Journey.new().config
	var profiles: Array = config.players.keys()
	var starters: Array = config.starters
	for i in profiles.size():
		path = "user://fieldkit-test-%d-%d-%d.dat" % [OS.get_process_id(), Time.get_ticks_usec(), i]
		var complete := await _play(profiles[i], starters[i % starters.size()], starters[(i + 1) % starters.size()])
		_check(complete, "Journey did not finish for " + profiles[i])
		game.free()
		for suffix in ["", ".bak", ".tmp"]:
			if FileAccess.file_exists(path + suffix):
				DirAccess.remove_absolute(ProjectSettings.globalize_path(path + suffix))
		await process_frame
	print("Game tests finished with %d failure(s)" % failures)
	quit(1 if failures else 0)
