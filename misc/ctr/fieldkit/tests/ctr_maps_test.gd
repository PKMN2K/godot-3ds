extends SceneTree
## No image needed. With a prepared card project and source, also exercise the UI worker.
const Card = preload("res://mte/ctr_image.gd")
const Maps = preload("res://mte/map_tools.gd")
const Store = preload("res://mte/project_store.gd")
const PanelScript = preload("res://mte/map_panel.gd")
const Editor = preload("res://mte/ctr_editor.gd")
const Context = preload("res://mte/context.gd")
var failures := 0

func check(ok: bool, label: String) -> void:
	if not ok:
		failures += 1
		printerr("FAIL ", label)

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var base := "user://map-test-" + Crypto.new().generate_random_bytes(12).hex_encode()
	DirAccess.make_dir_absolute(base)
	var store := Store.new()
	var plan := {"version":1, "product":Card.PRODUCT, "source_sha256":"a".repeat(64), "english_title":"", "species":{}}
	check(store.create_card(base.path_join("original"), plan), "create")
	for path in ["layouts/../bad.p3l", "layouts/sub/file.p3t", "layouts/.hidden.p3l", "layouts/NUL.p3l", "MapWork/RomFS/foo", "layouts/zone.gd", "layouts/abc.p3l:bad", "layouts/foo.mtetiles", "layouts/blender-" + "g".repeat(64) + ".mtetiles", "layouts/input.blend", "layouts/input.obj"]:
		check(not Store.allowed(path), "reject " + path)
	var index := Context.root.path_join(Maps.INDEX)
	store._write(index, "6\tLittleroot Town\t1\t8\n536\tCedar Run\t431\t229\n537\tLittleroot Town\t432\t230\n".to_utf8_buffer())
	var panel := PanelScript.new()
	root.add_child(panel)
	panel.refresh(index)
	check(panel.selected == 6 and panel.list.get_root().get_child_count() == 3, "initial selection")
	panel.search.text = "#536"
	panel.search.text_changed.emit(panel.search.text)
	check(panel.selected == 536 and panel.list.get_root().get_child_count() == 1, "added map")
	panel.search.text = "littleroot"
	panel.search.text_changed.emit(panel.search.text)
	panel.added.button_pressed = true
	check(panel.selected == 537 and panel.list.get_root().get_child_count() == 1, "added filter")
	panel.search.text = "absent"
	panel.search.text_changed.emit(panel.search.text)
	check(panel.edit.disabled, "empty results")
	panel.free()
	var checkpoint := base.path_join("safe.mtepack")
	var pending := Context.root.path_join(Maps.PENDING)
	store._write(pending, PackedByteArray([1]))
	check(not store.pack(checkpoint), "refuse unsynced checkpoint")
	check(not Card.new().build("missing", "temp.3ds", plan, Callable(), Context.root), "refuse unsynced build")
	DirAccess.remove_absolute(pending)
	store._write(Context.root.path_join("layouts/River.p3l"), PackedByteArray([1, 2]))
	store._write(Context.root.path_join("layouts/zone-6.p3t"), "MTE-OR palette 1\nterrain PATH\n".to_utf8_buffer())
	var kit := "MTB1test".to_utf8_buffer()
	var hash := HashingContext.new()
	hash.start(HashingContext.HASH_SHA256)
	hash.update(kit)
	var digest := hash.finish()
	var library := "layouts/blender-" + digest.hex_encode() + ".mtetiles"
	kit.append_array(digest)
	store._write(Context.root.path_join(library), kit + PackedByteArray([1]))
	check(not store.pack(checkpoint), "reject mismatched kit")
	store._write(Context.root.path_join(library), kit)
	check(store.pack(checkpoint), "pack layouts")
	check(store.restore(checkpoint, base.path_join("restored")), "restore")
	check(FileAccess.file_exists(Context.root.path_join("layouts/River.p3l")) and FileAccess.file_exists(Context.root.path_join("layouts/zone-6.p3t")), "layouts restored")
	check(FileAccess.get_file_as_bytes(Context.root.path_join(library)) == kit, "kit restored")
	check(not FileAccess.file_exists(Context.root.path_join(Maps.INDEX)), "workspace excluded")
	store._write(Context.root.path_join(Maps.DELTA), PackedByteArray([1,2,3]))
	check(not store.validate_active(), "bad checksum")
	Context.root = ""
	Context.project_id = ""
	store._clean(base)
	var args := OS.get_cmdline_user_args()
	if args.size() == 2 and store.activate(args[0]):
		var page := Editor.new()
		root.add_child(page)
		page.attach(args[1])
		while page.busy():
			await process_frame
		check(page.options.visible, "verified source")
		page._map_job("prepare", [])
		while page.busy():
			await process_frame
		check(page.maps.visible and page.maps.zones.size() >= 536, "native zone list " + page.status.text)
		page.navigate("settings")
		check(page.options.visible and page.source_row.visible, "return to cartridge")
		page.free()
	elif not args.is_empty():
		check(false, "expected PROJECT SOURCE")
	print("MTE-OR maps ", "PASS" if failures == 0 else str(failures) + " errors")
	quit(0 if failures == 0 else 1)
