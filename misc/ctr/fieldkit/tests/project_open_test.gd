extends SceneTree
## Test opening a current project with older assets through the Studio UI.
const Store = preload("res://mte/project_store.gd")
const Backup = preload("res://mte/asset_backup.gd")
const Recovery = preload("res://mte/project_recovery.gd")
const Context = preload("res://mte/context.gd")
const Game = preload("res://mte/independent.gd")
const Studio = preload("res://tests/studio_fixture.gd")
var store := Store.new()
var base: String
var failures := 0

func _initialize() -> void:
	_run.call_deferred()

func check(value: bool, message: String) -> void:
	if not value:
		failures += 1
		printerr("FAIL ",message)

func _zip(name: String) -> PackedStringArray:
	var folder := base.path_join(name)
	var b := Backup.new()
	check(b.export_set(folder,10),b.error)
	var result := PackedStringArray()
	for leaf in DirAccess.get_files_at(folder):
		result.append(folder.path_join(leaf))
	return result

func _wait(dialog: Window) -> void:
	while dialog.busy():
		await process_frame
	await process_frame

func _select(studio: Control, file: String) -> void:
	studio.action = "open"
	studio._selected(file)
	await process_frame
	await process_frame

func _run() -> void:
	base = ProjectSettings.globalize_path("user://open-project-"+Crypto.new().generate_random_bytes(8).hex_encode()).simplify_path()
	DirAccess.make_dir_recursive_absolute(base)
	var project := base.path_join("Harbor")
	var selected := project.path_join(Store.MANIFEST)
	check(store.create_independent(project,"Harbor"),store.error)
	var image := Image.create(16,16,false,Image.FORMAT_RGBA8)
	image.fill(Color("42c9be"))
	var png := base.path_join("fixture.png")
	check(image.save_png(png)==OK,"image")
	var imported := Game.add_asset(png)
	var icon := project.path_join(imported.path)
	var before := Context.read_table("adventure")
	var cfg := before.duplicate(true)
	cfg.standalone.assets.icon = {"file":imported.path}
	cfg.funds = 23
	check(store.save_independent(cfg,before),store.error)
	var source := project.path_join("CustomAssets/Scene.blend")
	var local := project.path_join("CustomAssets/Town.obj")
	var original := PackedByteArray()
	original.resize(10300000)
	original.fill(17)
	check(store._write(source,original),"large original")
	check(store._write(local,"original".to_utf8_buffer()),"original model")
	var zips := _zip("first")
	check(zips.size()==2,"split set")
	var extra := project.path_join("CustomAssets/Song.ogg")
	DirAccess.remove_absolute(source)
	DirAccess.remove_absolute(icon)
	before = Context.read_table("adventure")
	cfg = before.duplicate(true)
	cfg.standalone.assets.clear()
	cfg.funds = 127
	check(store.save_independent(cfg,before),store.error)
	check(store._write(extra,"extra".to_utf8_buffer()),"extra original")
	var second := _zip("second")
	DirAccess.remove_absolute(extra)
	cfg.standalone.assets.icon = {"file":imported.path}
	cfg.funds = 801
	check(store._json(project.path_join("data/adventure.json"),cfg),"newer settings")
	var current_settings := FileAccess.get_sha256(project.path_join("data/adventure.json"))
	check(store._write(local,"edited".to_utf8_buffer()),"local edit")
	var other := base.path_join("Other")
	check(store.create_independent(other,"Harbor"),store.error)
	var wrong := _zip("wrong")
	var studio = Studio.instantiate()
	root.add_child(studio)
	await _select(studio,selected)
	var panel = studio.open_project
	check(panel.visible and not panel.plain.disabled and panel.recover.disabled,"open choices")
	panel.plain.pressed.emit()
	check(panel.visible and Context.root == other and panel.note.text.contains("asset"),"recovery option after missing art")
	panel._add(wrong)
	panel.recover.pressed.emit()
	await _wait(panel)
	check(panel.visible and panel.note.text.contains("different project") and Context.root == other,"mismatched backup")
	panel.backups.clear()
	var mixed := Recovery.new()
	check(not mixed.prepare(selected,PackedStringArray([zips[0],wrong[0]]),false) and not FileAccess.file_exists(icon),"reject mixed projects before installing files")
	var stopped := Recovery.new()
	check(stopped.prepare(selected,zips,false),stopped.error)
	stopped.cancel()
	check(not stopped.finish_open() and not FileAccess.file_exists(icon) and Context.root==other,"cancel after verification")
	panel._add(second)
	panel.recover.pressed.emit()
	await _wait(panel)
	check(panel.visible and not FileAccess.file_exists(extra) and Context.root==other,"roll back an incomplete recovery")
	panel.backups.clear()
	panel._add(PackedStringArray([zips[-1],zips[0],second[0]]))
	check(not panel.recover.disabled,"recovery enabled")
	panel.recover.pressed.emit()
	await _wait(panel)
	check(not panel.visible and Context.root == project and studio.active_page=="standalone",panel.note.text)
	check(panel.recovery.sets==2,"deduplicate numbered ZIP parts")
	check(FileAccess.get_sha256(icon)==FileAccess.get_sha256(png) and FileAccess.get_file_as_bytes(source)==original,"restore image and split file")
	check(FileAccess.get_file_as_string(local)=="edited" and FileAccess.get_file_as_string(extra)=="extra","preserve local file and add second set")
	check(FileAccess.get_sha256(project.path_join("data/adventure.json"))==current_settings and Context.read_table("adventure").funds==801,"newer data changed")
	await _select(studio,selected)
	panel.plain.pressed.emit()
	check(not panel.visible and Context.root==project and panel.backups.item_count==0,"ordinary open")
	var fresh := base.path_join("Only manifest")
	DirAccess.make_dir_absolute(fresh)
	var manifest := fresh.path_join(Store.MANIFEST)
	DirAccess.copy_absolute(selected,manifest)
	await _select(studio,manifest)
	check(panel.only_manifest and panel.plain.disabled,"no data prompt")
	panel._add(PackedStringArray([zips[-1]]))
	panel.recover.pressed.emit()
	await _wait(panel)
	check(not panel.visible and Context.root == fresh and Context.read_table("adventure").funds==23,"open from manifest and one set")
	check(FileAccess.get_file_as_bytes(fresh.path_join("CustomAssets/Scene.blend"))==original,"split original restored")
	studio.free()
	var plan := {"version":1,"product":"CTR-P-ECRA","source_sha256":"b".repeat(64),"english_title":"","species":{}}
	var card := base.path_join("Card")
	check(store.create_card(card,plan),store.error)
	var layout := card.path_join("layouts/Town.p3l")
	store._write(layout,"map".to_utf8_buffer())
	var saved := _zip("card-zips")
	DirAccess.remove_absolute(layout)
	plan.english_title = "Latest title"
	check(store.save_card(plan),store.error)
	var repair := Recovery.new()
	check(repair.prepare(card.path_join(Store.MANIFEST),saved,false) and repair.finish_open(),repair.error)
	check(FileAccess.get_file_as_string(layout)=="map" and Context.read_table("cartridge").english_title=="Latest title","cartridge layout and settings")
	DirAccess.remove_absolute(layout)
	plan.source_sha256 = "a".repeat(64)
	store._json(card.path_join("data/cartridge.json"),plan)
	check(not Recovery.new().prepare(card.path_join(Store.MANIFEST),saved,false),"mismatched image")
	check(not FileAccess.file_exists(layout),"failed restore modified card")
	for path in [project,other,card,fresh]:
		for folder in DirAccess.get_directories_at(path):
			check(not folder.begins_with("recovery-"),"leftover temporary folder")
	store._clean(base)
	print("Open project with asset backups, failures = ",failures)
	quit(int(failures!=0))
