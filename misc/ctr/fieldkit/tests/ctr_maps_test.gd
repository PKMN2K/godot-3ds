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
	var screens := preload("res://mte/zone_manager.gd").new()
	root.add_child(screens)
	var lines := ""
	for zone in panel.zones:
		lines += "\t".join([zone[0],"revision","0","6","3","9","1","1","0","1","0","0","-1","1","1","","45","18","0","0","1","40","40","5,7,6,0","","0","0"])+"\n"
	store._write(Context.root.path_join("MapWork/world.tsv"),lines.to_utf8_buffer())
	check(not screens.open(panel.zones,"536","properties",true),"Native properties")
	check(screens.fields.fly.button_pressed and screens.fields.weather.selected==3,"Native flags and weather")
	var jobs := []
	screens.job.connect(func(op,values,focus,view): jobs.append([op,values,focus,view]))
	screens.fields.indoor.button_pressed = true
	screens.save()
	check(jobs[0][0]=="zone-set" and jobs[0][1].size()==19 and jobs[0][1][3]=="-" and jobs[0][1][6]=="1","Native property transaction")
	screens.show_page("connections")
	screens.save()
	check(jobs[1][0]=="zone-connect" and jobs[1][1].size()==9,"Native door pair")
	screens.fields.message.text = "Welcome"
	screens._trigger()
	check(jobs[2][0]=="zone-trigger" and jobs[2][1][4]=="9","Doorway message")
	screens.show_page("atlas")
	screens.fields.y.value = 54
	screens.save()
	check(jobs[3][1][5]=="54" and jobs[3][1][7]=="3","Pin without climate changes")
	const Bake = preload("res://addons/map_painter/room_bake.gd")
	const Rooms = preload("res://addons/map_painter/room_plan.gd")
	var dims := Vector2i(40,40)
	var cave := Rooms.make(dims,2)
	check(not Rooms.landing(cave,Vector2i(8,6),"u"),"Paint native landing")
	var issue := screens._apply_rooms(cave,true)
	check(not issue,"Prepare native room layout "+issue)
	check(jobs[4][0]=="rooms" and jobs[4][1]==["536","revision","-"],"Compile with current zone revision")
	screens.show_page("zones")
	screens._rooms()
	var room_editor := screens.get_child(-1)
	check(room_editor.native and room_editor.plan.mode==2,"Native room editor opens saved cave")
	room_editor.free()
	screens._add_floor()
	screens.save()
	check(jobs[5][0]=="new" and jobs[5][1].slice(4)==["8","6","8","6","2:v"],"Seed linked return staircase")
	store._write(Context.root.path_join("layouts/zone-538.mteroom"), JSON.stringify({"mode":2,"stair":"v","x":8,"y":6}).to_utf8_buffer())
	var seeded := Bake.read_plan(Context.root,"538",dims,1)
	check(Rooms.tile(seeded,Vector2i(8,6))=="v" and not Rooms.solid(seeded,Vector2i(8,7)),"Open linked floor")
	screens.free()
	panel.free()
	var notes := "536\tQ2VkYXI=\t45\t18\t0\t0\t1\t\t\n".to_utf8_buffer()
	store._write(Context.root.path_join(Maps.WORLD),notes)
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
	check(Bake.read_plan(Context.root,"536",dims,1)==JSON.parse_string(JSON.stringify(cave)),"Restore native room plan")
	check(not FileAccess.file_exists(Context.root.path_join(Maps.INDEX)), "workspace excluded")
	check(FileAccess.get_file_as_bytes(Context.root.path_join(Maps.WORLD))==notes,"Preserve world settings")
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
