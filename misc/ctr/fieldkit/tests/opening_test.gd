extends SceneTree
const Store = preload("res://mte/project_store.gd")
const Context = preload("res://mte/context.gd")
const Sequence = preload("res://opening/sequence.gd")
const Studio = preload("res://tests/studio_fixture.gd")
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
	check(not edit.has_method("start_preview"), "Authoring page has no desktop game launcher")
	check(edit.dirty() and not Context.read_table("adventure").has("opening"), "Draft does not save itself")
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
	check(Sequence.validate(Context.read_table("adventure").opening, Context.read_table("species")).is_empty(), "Restored opening")
	DirAccess.remove_absolute(Context.root.path_join(art))
	check(not store.validate_active(), "Missing image caught")
	_finish()

func _finish() -> void:
	Context.root = ""
	Context.project_id = ""
	store._clean(base)
	print("Opening checks: %d, failures: %d" % [checks, failures])
	quit(1 if failures else 0)
