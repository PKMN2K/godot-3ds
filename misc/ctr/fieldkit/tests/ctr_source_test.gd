extends SceneTree
## Fast tests need no game files. Optional arguments exercise the actual
## Studio importer and both full builds using a local image and a new folder.
const Card = preload("res://mte/ctr_image.gd")
const Store = preload("res://mte/project_store.gd")
const Context = preload("res://mte/context.gd")
const Studio = preload("res://mte/studio.tscn")
var store := Store.new()
var failures := 0
var base := "user://ctr-test-%d-%d" % [OS.get_process_id(), Time.get_ticks_usec()]

func check(value: bool, label: String) -> bool:
	if not value:
		printerr("FAIL ", label, " ", store.error)
		failures += 1
	return value

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	DirAccess.make_dir_absolute(base)
	var draft := {"version":1, "product":Card.PRODUCT, "source_sha256":"a".repeat(64), "english_title":"", "species":{}}
	check(Card.validate(draft).is_empty(), "default plan")
	for value in [{"0":[1,2,3,4,5,6,7]}, {"722":[1,2,3,4,5,6,7]}, {"1":[0,2,3,4,5,6,7]}, {"5":[1,2,3,4,5,6,256]}, {"2":[1,2.5,3,4,5,6,7]}, {"3":[1]}, {"02":[1,2,3,4,5,6,7]}]:
		draft.species = value
		check(not Card.validate(draft).is_empty(), "reject invalid stat changes")
	draft.species = {"1":[1,2,3,4,5,6,7], "721":[255,2,3,4,5,6,7]}
	draft.english_title = "x".repeat(64)
	check(not Card.validate(draft).is_empty(), "reject overlong title")
	draft.english_title = "Test"
	var folder := base.path_join("example")
	var snapshot := base.path_join("a.mtepack")
	check(store.create_card(folder, draft), "create source project")
	check(not store.create_card(folder, draft), "no overwrite on create")
	check(store.is_card(), "cartridge mode")
	check(store.pack(snapshot), "cartridge checkpoint")
	var zip := ZIPReader.new()
	zip.open(snapshot)
	check(Array(zip.get_files()).filter(func(s): return not s.ends_with("/")) == [Store.MANIFEST, Card.TABLE], "no media or source in checkpoint")
	zip.close()
	check(store.restore(snapshot, base.path_join("restored")), "restore")
	check(Context.read_table("cartridge").species["721"][0] == 255, "last species survived")
	draft.source_sha256 = "b".repeat(64)
	check(not store.save_card(draft), "reject different source binding")
	check(not Card.new().build(snapshot, snapshot, draft), "reject invalid destination")
	for suffix in ["exe", "x86_64", "pck", "3ds.exe"]:
		var desktop := base.path_join("game." + suffix)
		var builder := Card.new()
		check(not builder.build(snapshot, desktop, draft) and ".3ds" in builder.error and not FileAccess.file_exists(desktop), "Only a 3DS game image can be built")
	var output := base.path_join("truncated.3ds")
	check(not Card.new().build(snapshot, output, draft) and not FileAccess.file_exists(output), "short input leaves no output")
	check(store.create(base.path_join("standard"), "Standard") and not store.is_card(), "reopen standard project")
	var args := OS.get_cmdline_user_args()
	if args.size() == 2:
		if check(not DirAccess.dir_exists_absolute(args[1]) and DirAccess.make_dir_absolute(args[1]) == OK, "create new build folder"):
			await _real(args[0], args[1])
	elif not args.is_empty():
		check(false, "expected SOURCE.3ds NEW_FOLDER")
	Context.root = ""
	Context.project_id = ""
	store._clean(base)
	print("MTE-OR 3DS source test ", "PASS" if failures == 0 else str(failures) + " errors")
	quit(0 if failures == 0 else 1)

func _real(path: String, dir: String) -> void:
	var studio = Studio.instantiate()
	root.add_child(studio)
	studio.action = "source"
	studio._selected(path)
	check(studio.large_job.is_started() and not studio._can_leave(),"verification locks navigation")
	while studio.large_job.is_started(): await process_frame
	check(studio.rom.valid() and studio.workspace==null,"verified ROM precedes project choice")
	studio.action = "card_folder"
	studio._selected(dir.path_join("Studio.mteproj"))
	var page = studio.workspace
	check(page.card==studio.rom.card,"reuse verified image")
	while is_instance_valid(page) and page.busy():
		await process_frame
	if not check(is_instance_valid(page) and store.is_card() and page.options.visible and studio.nav.visible and studio.nav.available("pokemon"), "Studio import"):
		studio.free()
		return
	var plan := Context.read_table("cartridge")
	var count: int = page.card.files.size()
	var code: String = page.card.code_hash
	print("Imported ", count, " entries")
	check(count > 0 and page.card.stats(721).size() == 7, "last species readable")
	var clean := dir.path_join("roundtrip.3ds")
	page.dialog.file_mode = FileDialog.FILE_MODE_SAVE_FILE
	page._chosen(clean)
	while page.busy():
		await process_frame
	check(page.builder.digest == plan.source_sha256, "byte-identical clean rebuild")
	check(not Card.new().build(path, clean, plan), "refuse output overwrite")
	studio._navigate("pokemon")
	while page.busy():
		await process_frame
	if not check(is_instance_valid(page.editor),"Open Pokémon"):
		studio.free()
		return
	page.editor._load("252")
	var old_hp := int(page.editor.controls["HP"].value)
	var hp := 1 + old_hp % 255
	page.editor.controls["HP"].value = hp
	check(page.dirty() and not studio._can_leave(), "unsaved edits block navigation")
	page.editor._reset()
	check(not page.dirty() and int(page.editor.controls["HP"].value)==old_hp,"reset species")
	page.editor.controls["HP"].value = hp
	check(page.editor._save(), "save Pokémon")
	studio._navigate("settings")
	page.english.text = "3DS source test"
	page.english.text_changed.emit(page.english.text)
	check(page._save(), "save edits")
	var snapshot := dir.path_join("edited.mtepack")
	check(store.pack(snapshot), "save private checkpoint")
	studio.action = "destination"
	studio.restore_path = snapshot
	studio._selected(dir.path_join("Reopen.mteproj"))
	page = studio.workspace
	if not check(page.options.visible and page.source_path==path and page.card==studio.rom.card,"verified source reused on restore"):
		studio.free()
		return
	studio._navigate("pokemon")
	while page.busy():
		await process_frame
	page.editor._load("252")
	check(int(page.editor.controls["HP"].value)==hp and not page.dirty(),"loaded edited row")
	studio._navigate("settings")
	var changed := dir.path_join("edited.3ds")
	page.dialog.file_mode = FileDialog.FILE_MODE_SAVE_FILE
	page._chosen(changed)
	while page.busy():
		await process_frame
	var verify := Card.new()
	check(not verify.inspect(changed).is_empty(), "edited image is readable")
	check(verify.stats(252).size() == 7 and verify.stats(252)[0] == hp, "stat compiled to both members")
	check(verify.english_name == "3DS source test" and verify.code_hash == code and verify.files.size() == count, "title edit preserved program and index")
	check(FileAccess.get_sha256(path) == plan.source_sha256, "source unchanged")
	studio.free()
