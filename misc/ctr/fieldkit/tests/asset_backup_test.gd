extends SceneTree
## Test ordinary ZIPs, large originals, safe staging and both 3DS project types.
const Store = preload("res://mte/project_store.gd")
const Context = preload("res://mte/context.gd")
const Backup = preload("res://mte/asset_backup.gd")
const Catalog = preload("res://mte/asset_catalog.gd")
const Maps = preload("res://mte/map_tools.gd")
const Studio = preload("res://tests/studio_fixture.gd")
const PLAYER_SAVE := "old.sav"  # codespell:ignore sav
var failures := 0
var store := Store.new()
var base: String

func check(ok: bool, message: String) -> void:
	if not ok:
		failures += 1
		printerr("FAIL ",message)

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	base = ProjectSettings.globalize_path("user://asset-test-"+Crypto.new().generate_random_bytes(8).hex_encode())
	DirAccess.make_dir_recursive_absolute(base)
	for path in ["../bad.png","CustomAssets/../bad.png","CustomAssets/CON.obj","C:/tmp/file.obj",
			"models/Bad.gd","layouts/MapWork/art.png","data/foo.json","data/../foo.json",
			"CustomAssets/hi\\file.obj","CustomAssets/bad:stream.png","CustomAssets/bad.exe",
			"CustomAssets/test.3ds","CustomAssets/" + PLAYER_SAVE,"MapWork/image.png"]:
		check(not Catalog.valid_path(path),"accepted "+path)
	var studio = Studio.instantiate()
	root.add_child(studio)
	studio._asset_backups()
	check(studio.assets.visible and studio.assets.tabs.current_tab==1,"Restore on welcome screen")
	studio.assets._close()
	studio.action = "standalone"
	studio._selected(base.path_join("Quiet Bay.mteproj"))
	var uid = Context.read_table("adventure").standalone.uid
	studio.workspace.cfg.funds = 33
	studio._asset_backups()
	check(not studio.assets.visible,"Unsaved settings were ignored")
	check(studio.workspace._save(),"Save settings")
	studio._asset_backups()
	var ui = studio.assets
	check(ui.visible and ui.tabs.current_tab==0 and ui.limit.value==200,"Default ZIP cap and tab")
	var art := base.path_join("Art")
	var blend := art.path_join("Scene.blend")
	var bytes := PackedByteArray()
	bytes.resize(11300000)
	bytes.fill(0x71)
	check(store._write(blend,bytes),"Large source")
	check(store._write(art.path_join("Tex/a.png"),"texture".to_utf8_buffer()),"Texture fixture")
	check(store._write(art.path_join("Scene.obj"),"mtllib Scene.mtl".to_utf8_buffer()),"OBJ")
	check(store._write(art.path_join("Scene.mtl"),"map_Kd Tex/a.png".to_utf8_buffer()),"Material")
	for name in [PLAYER_SAVE,"build.cia","rom.3ds","plugin.gd","MapWork/foo.png"]:
		store._write(art.path_join(name),PackedByteArray([1]))
	var out := base.path_join("backup")
	ui._append_sources(PackedStringArray([art]))
	ui.limit.value = 10
	ui._start(out,false)
	while ui.busy():
		await process_frame
	check(ui.show_folder.visible,ui.note.text)
	var names := DirAccess.get_files_at(out)
	check(names.size()==2,"Expected two ordinary ZIPs")
	if names.size()==2:
		for leaf in names:
			var f := FileAccess.open(out.path_join(leaf),FileAccess.READ)
			check(f.get_length() <= 10000000,"Part too large")
			var zip := ZIPReader.new()
			check(zip.open(out.path_join(leaf))==OK and zip.get_files().has("mte-assets.json"),"Regular ZIP")
			zip.close()
		var first := out.path_join(names[0])
		var second := out.path_join(names[1])
		DirAccess.rename_absolute(first,first+".missing")
		var dest := base.path_join("restored")
		var broken := Backup.new()
		check(not broken.unpack(second,dest) and not DirAccess.dir_exists_absolute(dest),"Missing ZIP")
		DirAccess.rename_absolute(first+".missing",first)
		ui.first_part = second
		ui._start(dest,true)
		while ui.busy():
			await process_frame
		check(ui.show_folder.visible and Context.root == dest,"Restore from second ZIP")
		check(Context.read_table("adventure").standalone.uid == uid and Context.read_table("adventure").funds==33,"Settings and identity")
		var target := dest.path_join("CustomAssets/Art")
		for file in ["Scene.blend","Tex/a.png","Scene.obj","Scene.mtl"]:
			check(FileAccess.get_sha256(art.path_join(file))==FileAccess.get_sha256(target.path_join(file)),"Changed "+file)
		check(DirAccess.get_files_at(target).size()==3 and not DirAccess.dir_exists_absolute(target.path_join("MapWork")),"Excluded data")
		check(not Backup.new().unpack(second,dest),"Overwrote existing project")
		check(not Backup.new().export_set(out),"Overwrote existing set")
		var again := Backup.new()
		check(again.export_set(base.path_join("again"),10) and again.files==11,"Originals lost on next backup")
		var stopped := Backup.new()
		stopped.cancel()
		check(not stopped.export_set(base.path_join("cancelled")),"Cancelled job published")
		ui._close()
	studio.free()
	var plan := {"version":1, "product":"CTR-P-ECRA", "source_sha256":"a".repeat(64), "english_title":"", "species":{}}
	check(store.create_card(base.path_join("Test card"),plan),store.error)
	var pending := Context.root.path_join(Maps.PENDING)
	store._write(pending,PackedByteArray([1]))
	var card := base.path_join("card")
	check(not Backup.new().export_set(card),"Unsynced map accepted")
	DirAccess.remove_absolute(pending)
	store._write(Context.root.path_join("layouts/Field.p3l"),PackedByteArray([3]))
	store._write(Context.root.path_join("MapWork/Foo.png"),PackedByteArray([3]))
	var backup := Backup.new()
	check(backup.export_set(card) and backup.files==3,"Cartridge project data")
	if DirAccess.dir_exists_absolute(card):
		var restored := Backup.new()
		check(restored.unpack(card.path_join(DirAccess.get_files_at(card)[0]),base.path_join("card-copy")) and restored.finish_restore(),restored.error)
		check(store.is_card() and FileAccess.file_exists(Context.root.path_join("layouts/Field.p3l")) and not DirAccess.dir_exists_absolute(Context.root.path_join("MapWork")),"Cartridge files")
	store._clean(base)
	print("Asset ZIP backups and restores, failures = ",failures)
	quit(int(failures!=0))
