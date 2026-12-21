extends SceneTree

const Store = preload("res://mte/project_store.gd")
const Context = preload("res://mte/context.gd")
const Records = preload("res://addons/field_guide/records.gd")
const Doc = preload("res://addons/map_painter/document.gd")
const Studio = preload("res://tests/studio_fixture.gd")
var store := Store.new()
var failures := 0
var base := "user://mte-test-%d-%d" % [OS.get_process_id(), Time.get_ticks_usec()]

func check(condition: bool, label: String) -> bool:
	if not condition:
		failures += 1
		printerr("FAIL: ", label, " / ", store.error)
	return condition

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	DirAccess.make_dir_absolute(base)
	var a := base.path_join("first project")
	var b := base.path_join("restored copy")
	var original := FileAccess.get_sha256("res://data/maps.json")
	var original_species := FileAccess.get_sha256("res://data/species.json")
	if not check(store.create(a, "MTE Test"), "Create original workspace"):
		_finish()
		return
	check(Context.read_table("adventure").title == "MTE Test", "Title stored in project")
	var doc := Doc.new(Context.table_path("maps"))
	check(doc.load_maps().is_empty(), "Open project's map document")
	doc.begin("bellshore")
	doc.maps.bellshore.name = "Harbor Test"
	doc.finish()
	check(doc.save().is_empty(), "Edit and save a project map")
	var source := FileAccess.get_file_as_string(Context.table_path("species"))
	var mon: Dictionary = Context.read_table("species").sprig
	mon.name = "Testling"
	check(Records.save("species", "sprig", JSON.stringify(mon), source, false).is_empty(), "Save project record")
	check(FileAccess.get_sha256("res://data/maps.json") == original and FileAccess.get_sha256("res://data/species.json") == original_species, "Bundled demo unchanged")
	var cube := MeshInstance3D.new()
	cube.mesh = BoxMesh.new()
	var gltf := GLTFDocument.new()
	var state := GLTFState.new()
	var model_source := base.path_join("test_cube.glb")
	check(gltf.append_from_scene(cube, state) == OK and gltf.write_to_filesystem(state, ProjectSettings.globalize_path(model_source)) == OK, "Generate original GLB fixture")
	cube.free()
	check(store.import_model(model_source), "Import original GLB")
	var asset_hash := FileAccess.get_sha256(a.path_join("models/test_cube.glb"))
	var snapshot := base.path_join("checkpoint.mtepack")
	check(store.pack(snapshot), "Write checkpoint")
	check(not store.pack(snapshot), "Refuse checkpoint overwrite")
	check(not store.create(a, "Overwrite"), "Refuse project overwrite")
	if not check(store.restore(snapshot, b), "Restore into separate folder"):
		_finish()
		return
	check(Context.read_table("maps").bellshore.name == "Harbor Test", "Map edit survived")
	check(Context.read_table("species").sprig.name == "Testling", "Database edit survived")
	check(not asset_hash.is_empty() and FileAccess.get_sha256(b.path_join("models/test_cube.glb")) == asset_hash, "Model bytes survived")
	var loaded := Context.model_instance("res://models/test_cube.glb")
	check(is_instance_valid(loaded), "Restored model loads through runtime adapter")
	if loaded:
		loaded.free()
	check(Context.read_table("adventure").title == "MTE Test", "Restored title")
	check(Context.read_table("species").sprig.name == "Testling", "Restored species")
	# Exercise actual studio page creation including the existing painter.
	var studio = Studio.instantiate()
	root.add_child(studio)
	check(ProjectSettings.get_setting("application/config/name") == "Monster Tamer Essentials 3DS", "Editor name")
	check(studio.get_window().title == "Monster Tamer Essentials 3DS", "Window title")
	check(Context.EDITION == "MTE-3DS", "Shared 3DS editor edition")
	check(OS.get_user_data_dir().get_file() == "Bellshore Fieldkit", "Legacy playtest data directory")
	studio._show_page("maps")
	await process_frame
	check(studio.workspace.doc.maps.bellshore.name == "Harbor Test", "Standalone painter uses restored data")
	studio.workspace.board.display("bellshore")
	check(studio.workspace.board.backdrop!=null, "Bundled map art loads without the editor import cache")
	studio._show_page("database")
	await process_frame
	check(studio.workspace.entry.item_count > 0, "Standalone database loaded")
	studio._show_page("play")
	await process_frame
	check(studio.active_page == "database", "Retired play route leaves the editor in place")
	studio.free()
	await process_frame
	check(not Store.allowed("../outside.glb") and not Store.allowed("models/../outside.glb") and not Store.allowed("game.3ds"), "Reject traversal and ROM files")
	var malformed := base.path_join("bad.mtepack")
	store._write(malformed, "not a zip".to_utf8_buffer())
	check(not store.restore(malformed, base.path_join("bad")), "Reject corrupt checkpoint")
	var bad_zip := base.path_join("traversal.mtepack")
	var zipper := ZIPPacker.new()
	zipper.open(bad_zip)
	for file in [Store.MANIFEST, "data/adventure.json", "data/maps.json", "data/species.json", "data/moves.json", "data/items.json", "data/trainers.json", "models/../outside.glb"]:
		zipper.start_file(file)
		zipper.write_file("test".to_utf8_buffer())
		zipper.close_file()
	zipper.close()
	check(not store.restore(bad_zip, base.path_join("unsafe")) and not DirAccess.dir_exists_absolute(base.path_join("unsafe")), "Reject actual unsafe archive before extraction")
	_finish()

func _finish() -> void:
	Context.root = ""
	Context.project_id = ""
	store._clean(base)
	print("MTE-3DS project test: ", "PASS" if failures == 0 else str(failures) + " errors")
	quit(0 if failures == 0 else 1)
