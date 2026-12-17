extends SceneTree
const Store = preload("res://mte/project_store.gd")
const Context = preload("res://mte/context.gd")
const Sequence = preload("res://opening/sequence.gd")
const Studio = preload("res://mte/studio.tscn")
const Dual = preload("res://dual_screen/dual.tscn")
var store := Store.new()
var base := "user://opening-test-%d-%d" % [OS.get_process_id(), Time.get_ticks_usec()]
var failures := 0
var checks := 0

func check(ok: bool, label: String) -> bool:
	checks += 1
	if not ok:
		failures += 1
		push_error(label + " " + store.error)
	return ok

func _click(control: Control) -> void:
	for pressed in [true, false]:
		var event := InputEventMouseButton.new()
		event.button_index = MOUSE_BUTTON_LEFT
		event.position = control.get_global_rect().get_center()
		event.pressed = pressed
		root.push_input(event, true)

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	DirAccess.make_dir_absolute(base)
	if not check(store.create(base.path_join("First"), "Windward"), "Create"):
		_finish()
		return
	var studio = Studio.instantiate()
	root.add_child(studio)
	studio._refresh()
	studio._opening(0)
	var edit = studio.workspace
	await process_frame
	check(not edit.dirty() and edit.tab == 0, "Initial opening editor")
	edit._example()
	check(Sequence.validate(edit.data, edit.species) == "" and edit.data.clips.size() == 2 and edit.data.title.enabled and edit.data.professor.enabled, "Ready-to-preview example")
	edit.reload_data()
	check(not edit.dirty() and edit.data.clips.is_empty(), "Revert example")
	var picture := base.path_join("sky.png")
	var img := Image.create(80, 48, false, Image.FORMAT_RGBA8)
	img.fill(Color("23708b"))
	img.save_png(picture)
	await process_frame
	for item in edit.rail.find_children("*", "Button", true, false):
		if item.text == "+ Clip":
			_click(item)
			break
	await process_frame
	if not check(edit.data.clips.size() == 1, "Click Add Clip"):
		studio.free()
		_finish()
		return
	edit.slot = "art"
	edit._import(picture)
	var art: String = edit.page.art
	check(Sequence.valid_path(art) and edit.monitor.textures.has(art), "Image import and display")
	edit._change(edit.page, "seconds", 0.5)
	edit._add(true)
	edit._change(edit.page, "text", "A second card")
	edit._move(-1)
	check(edit.data.clips[0].text == "A second card", "Reorder cards")
	edit._remove()
	check(edit.data.clips.size() == 1, "Remove clip")
	var args := OS.get_cmdline_user_args()
	if not args.is_empty():
		edit._add(false)
		edit.slot = "art"
		edit._import(args[0])
		check(edit.page.art.ends_with(".ogv"), "Import Theora clip")
	edit._switch(1)
	edit.slot = "art"
	edit._import(picture)
	edit.slot = "logo"
	edit._import(picture)
	edit._change(edit.page, "zoom", 1.5)
	edit._change(edit.page, "prompt", "Begin")
	await process_frame
	check(edit.data.title.enabled and edit.monitor.row.zoom == 1.5, "Title monitor")
	studio._opening(2)
	check(edit.tab == 2 and not studio._can_leave(), "Share unsaved draft and guard navigation")
	edit._add(false)
	edit._change(edit.page, "speaker", "Dr. Moss")
	edit.slot = "portrait"
	edit._import(picture)
	edit._add(true)
	edit._change(edit.page, "creature", "sprig")
	edit._change(edit.page, "text", "Meet {creature}!")
	edit._phase(1)
	edit._add(false)
	edit._phase(2)
	edit._add(false)
	edit.data.professor.field_note = false
	await process_frame
	check(edit.monitor.values.partner == edit.species.sprig.name, "Partner substitution")
	check(studio.size.x >= edit.work.get_combined_minimum_size().x, "Editor width")
	print("Studio ", studio.size, " workspace ", edit.size, " content minimum ", edit.work.get_combined_minimum_size())
	edit.start_preview()
	await process_frame
	check(is_instance_valid(edit.preview) and edit.preview.get_child(0).get_child(0).game.mode == "opening", "Draft preview")
	var draft_game = edit.preview.get_child(0).get_child(0).game
	draft_game.command("accept")
	await process_frame
	await process_frame
	var draft_dual = edit.preview.get_child(0).get_child(0)
	var tap: Vector2 = edit.preview.global_position + draft_dual.touch_rect.get_center()
	for pressed in [true, false]:
		var click := InputEventMouseButton.new()
		click.button_index = MOUSE_BUTTON_LEFT
		click.pressed = pressed
		click.position = tap
		root.push_input(click, true)
	await process_frame
	check(draft_game.mode == "professor", "Click through the embedded preview")
	edit.stop_preview()
	check(edit.dirty() and not Context.read_table("adventure").has("opening"), "Preview does not save")
	edit.save()
	check(not edit.dirty() and studio._can_leave(), "Save opening")
	edit._remove()
	edit.reload_data()
	check(edit.data.professor.partner.size() == 1, "Revert changes")
	var saved_text: String = edit.source
	edit._change(edit.page, "speaker", "Another name")
	store._write(Context.table_path("adventure"), (saved_text + "\n").to_utf8_buffer())
	edit.save()
	check(edit.dirty() and FileAccess.get_file_as_string(Context.table_path("adventure")) == saved_text + "\n", "Protect concurrent edits")
	edit.reload_data()
	var bad: Dictionary = edit.data.duplicate(true)
	bad.title.art = "../sky.png"
	check(Sequence.validate(bad, edit.species) != "" and not Store.allowed("opening/../sky.png"), "Reject unsafe asset paths")
	bad = edit.data.duplicate(true)
	bad.professor.welcome[0].text = "{partner}"
	check(Sequence.validate(bad, edit.species) != "", "Reject premature tokens")
	bad = edit.data.duplicate(true)
	bad.clips[0].seconds = -1
	check(Sequence.validate(bad, edit.species) != "", "Reject negative time")
	studio.free()
	var pack := base.path_join("Windward.mtepack")
	check(store.pack(pack), "Package opening")
	DirAccess.remove_absolute(picture)
	store._clean(base.path_join("First"))
	if not check(store.restore(pack, base.path_join("Restored")), "Restore independent checkpoint"):
		_finish()
		return
	check(FileAccess.get_sha256(Context.root.path_join(art)) == art.get_file().get_basename(), "Restore exact image")
	var shell = Dual.instantiate()
	var game = shell.game
	var slot := base.path_join("sample.dat")
	game.journey.path = slot
	root.add_child(shell)
	await process_frame
	await process_frame
	check(game.mode == "opening" and game.director.screen.textures.has(art), "New game sees artwork")
	game.director.screen._process(0.6)
	if not args.is_empty():
		check(game.mode == "opening" and game.director.screen.movie and is_instance_valid(game.director.screen.video) and game.director.screen.video.is_playing(), "Start actual video")
		for i in 40:
			if game.mode != "opening":
				break
			await create_timer(0.05).timeout
	check(game.mode == "title", "Opening finishes at title")
	await process_frame
	await process_frame
	check(shell.touch.targets.size() == 1, "Start prompt")
	shell.touch.press(shell.touch.targets[0][0].get_center() / 3, 0)
	check(game.mode == "professor" and game.director.screen.row.speaker == "Dr. Moss", "Tap title to enter professor intro")
	game.command("accept")
	check(game.stage._ids == ["sprig"], "Demonstrate selected creature")
	game.command("back")
	check(game.director.index == 0, "Previous dialogue")
	game.command("accept")
	game.command("accept")
	check(game.mode == "hero", "Trainer choice")
	game.point(1)
	game.command("accept")
	check(game.mode == "professor" and game.director.screen.values.player == game.config.players.values()[1], "Selected player name")
	game.command("accept")
	game.point(1)
	game.command("accept")
	check(game.mode == "professor" and game.director.screen.values.partner == game.rules.species[game.config.starters[1]].name, "Selected partner name")
	game.command("accept")
	check(game.mode == "field" and game.state.starter == game.config.starters[1], "Handoff to field")
	check(game.journey.save(game.state.map, Vector2(game.state.at[0], game.state.at[1])), "Save game")
	shell.free()
	for choice in [0, 1]:
		shell = Dual.instantiate()
		game = shell.game
		game.journey.path = slot
		root.add_child(shell)
		game.director.data.skip = false
		game.command("accept")
		check(game.mode == "opening", "Respect disabled skip")
		game.director.data.skip = true
		game.command("menu")
		check(game.mode == "title", "Skip goes to title")
		game.command("accept")
		check(game.mode == "resume", "Saved adventure menu")
		game.point(choice)
		game.command("accept")
		check(game.mode == ("field" if choice == 0 else "professor"), "Only new game replays professor")
		shell.free()
	DirAccess.remove_absolute(Context.root.path_join(art))
	check(not store.validate_active(), "Missing image caught")
	_finish()

func _finish() -> void:
	Context.root = ""
	Context.project_id = ""
	store._clean(base)
	print("Opening checks: %d, failures: %d" % [checks, failures])
	quit(1 if failures else 0)
