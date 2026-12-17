extends SceneTree
## godot --headless --path . --script res://tests/dual_screen_test.gd
## Dispatch presses at the actual rendered button positions in both layouts.
const Shell = preload("res://dual_screen/dual.gd")
var shell := Shell.new()
var game := shell.game
var failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, label: String) -> void:
	if not ok:
		failures += 1
		push_error(label)


func _point(logical: Vector2) -> Vector2:
	return shell.touch_rect.position + shell.touch_rect.size * logical / Shell.BOTTOM


func _pointer(pos: Vector2, down: bool, mouse := false) -> void:
	if mouse:
		var click := InputEventMouseButton.new()
		click.position = pos
		click.pressed = down
		click.button_index = MOUSE_BUTTON_LEFT
		root.push_input(click, true)
	else:
		var tap := InputEventScreenTouch.new()
		tap.position = pos
		tap.pressed = down
		root.push_input(tap, true)


func _tap(action, expected: String) -> void:
	await process_frame
	await process_frame
	for pair in shell.touch.targets:
		if typeof(pair[1]) == typeof(action) and pair[1] == action:
			var point := _point(pair[0].get_center() / Shell.SUPERSAMPLE)
			var mouse := not shell.stacked
			_pointer(point, true, mouse)
			_pointer(point, false, mouse)
			_check(game.mode == expected, "After %s expected %s, got %s" % [action, expected, game.mode])
			return
	_check(false, "Missing %s button in %s" % [action, game.mode])


func _run() -> void:
	game.sound.enabled = false
	game.journey.path = "user://dual-test-%d-%d.dat" % [OS.get_process_id(), Time.get_ticks_usec()]
	root.add_child(shell)
	shell.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	await process_frame
	_check(shell.upper.size == Vector2i(1200, 720) and shell.lower.size == Vector2i(960, 720), "Screen sizes")
	_check(not shell.top_rect.intersects(shell.touch_rect), "Overlapping displays")
	_pointer(shell.top_rect.get_center(), true, true)
	_pointer(shell.top_rect.get_center(), false, true)
	_check(game.mode == "hero", "Upper display accepted a tap")
	await _tap(1, "hero")
	_check(game.cursor == 1, "Trainer preview")
	await _tap("accept", "starter")
	var was_stacked := shell.stacked
	var button := shell.layout_button.get_center()
	_pointer(button, true, true)
	_pointer(button, false, true)
	_check(shell.stacked != was_stacked and not shell.top_rect.intersects(shell.touch_rect), "Layout button")
	await _tap(0, "say")
	await _tap("accept", "field")
	if game.mode != "field":
		_finish()
		return
	await _tap("speed", "field")
	var x := game.field.player.position.x
	var right := _point(shell.touch.PAD + Vector2(40, 0))
	_pointer(right, true)
	game.field._physics_process(0.05)
	_check(game.field.player.position.x > x and Input.is_action_pressed("run"), "Virtual stick movement")
	_pointer(right, false)
	_check(not Input.is_action_pressed("right") and not Input.is_action_pressed("run"), "Released stick")
	await _tap("party", "party")
	await _tap(0, "summary")
	await _tap("back", "party")
	await _tap("back", "menu")
	await _tap(2, "dex")
	if game.options.size() > 6:
		await _tap("next", "dex")
		_check(game.cursor == 6, "Guide pagination")
	await _tap("accept", "menu")
	await _tap("back", "field")
	shell.toggle_layout()
	await _tap("bag", "bag")
	await _tap("back", "menu")
	await _tap("back", "field")
	await _tap("menu", "menu")
	await _tap(5, "field")
	game.journey.recruit(game.rules.make_mon(game.config.starters[1], 10))
	game.on_event({"kind":"wild", "id":game.config.starters[0], "level":2})
	game.battle.rng.seed = 426
	await _tap(1, "battle_bag")
	await _tap(0, "medic")
	await _tap("back", "battle_bag")
	await _tap("back", "combat")
	await _tap(2, "switch")
	await _tap(1, "log")
	for i in 20:
		if game.mode != "log":
			break
		await _tap("accept", "log" if game.line_index + 1 < game.lines.size() else "combat")
	_check(game.battle.active == 1, "Switched partner")
	await _tap(0, "technique")
	await _tap(0, "log")
	_finish()


func _finish() -> void:
	shell.free()
	print("Dual-screen tests finished with %d failure(s)" % failures)
	quit(1 if failures else 0)
