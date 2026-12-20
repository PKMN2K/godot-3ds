extends SceneTree
const Bank = preload("res://mte/audio_bank.gd")
const Store = preload("res://mte/project_store.gd")
const Context = preload("res://mte/context.gd")
const Backup = preload("res://mte/asset_backup.gd")
const Build = preload("res://mte/independent_build.gd")
var failures := 0

func check(ok: bool, reason: String) -> void:
	if not ok:
		failures += 1
		printerr("FAIL ",reason)

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	var menu := OptionButton.new()
	var catalog := {"a1640b":"Cry  /  1320.wav","a9999b":"Cry  /  1640.wav"}
	var editor := preload("res://mte/audio_editor.gd")
	editor._list(menu,catalog,"1640","a1640b",true)
	check(menu.item_count==1 and editor._value(menu)=="a9999b","Partial internal ID must not steal a name match")
	editor._list(menu,catalog,"a1640b","",true)
	check(menu.item_count==1 and editor._value(menu)=="a1640b","Search by complete track ID")
	menu.free()
	var args := OS.get_cmdline_user_args()
	var base := ProjectSettings.globalize_path("user://sound-"+Crypto.new().generate_random_bytes(8).hex_encode())
	DirAccess.make_dir_recursive_absolute(base)
	var store := Store.new()
	check(store.create_independent(base.path_join("sound"),"Sound test"),store.error)
	var maps := Context.read_table("maps")
	maps.start.events = [{"kind":"trainer","id":"scout","name":"Scout","at":[12.5,10.5]}]
	check(store._json(Context.table_path("maps"),maps),"Set up trainer")
	var bank := Bank.new()
	check(bank.open(Context.root),bank.error)
	var ids := []
	for name in ["540.wav","710.ogg","880.mp3","1320.wav","1640.wav"]:
		var pcm := PackedByteArray()
		pcm.resize(24000)
		for i in 12000:
			pcm.encode_s16(i*2,int(6000*sin(i*TAU*name.to_int()/24000)))
		var test := base.path_join("test.wav")
		check(Bank.Codec.wave(pcm).save_to_wav(test)==OK,"Make recording")
		var source: String = args[0].path_join(name) if args else test
		var id := bank.add(name,"Music" if ids.size()<3 else "Cry",FileAccess.get_file_as_bytes(source),source.get_extension())
		check(id!="",bank.error)
		if not id:
			quit(1)
			return
		ids.append(id)
		check(bank.samples(bank.tracks[id]).size()>=23900,bank.error)
	check(bank.assign("map","start","Default",ids[0]),bank.error)
	check(bank.assign("trainer","scout","Encounter",ids[1]),bank.error)
	check(bank.assign("trainer","scout","Battle",ids[2]),bank.error)
	check(bank.assign("cry","moss","",ids[3]),bank.error)
	check(bank.assign("cry","dew","",ids[4]),bank.error)
	check(bank.assign("event",Bank.events(maps).keys()[0],"Play fanfare",ids[4]),bank.error)
	# Open a pre-bank project. Existing recording and assignment IDs survive
	# migration, and a saved slot cannot be stolen by a new copy.
	var legacy := bank.tracks.duplicate(true)
	for row in legacy.values():
		row.erase("slot")
	var audio_path := Context.root.path_join(Bank.FILE)
	check(store._json(audio_path,{"version":1,"tracks":legacy,"links":bank.links}),"Create old library")
	var before := FileAccess.get_sha256(audio_path)
	var migrated := Bank.new()
	check(migrated.open(Context.root) and migrated.links==bank.links,migrated.error)
	check(FileAccess.get_sha256(audio_path)==before,"Opening should not rewrite the original")
	check(migrated.save() and bank.open(Context.root),"Save and reload migrated slots")
	check(bank.tracks[ids[0]].slot==1 and bank.tracks[ids[3]].slot==1,"First slot of each bank")
	var broken := bank.tracks.duplicate(true)
	broken[ids[1]].slot = broken[ids[0]].slot
	check(store._json(audio_path,{"version":2,"tracks":broken,"links":bank.links}),"Make duplicate")
	check(not Bank.new().open(Context.root),"Reject duplicate music slot")
	broken[ids[1]].slot = Bank.LIMITS.Music+1
	check(store._json(audio_path,{"version":2,"tracks":broken,"links":bank.links}),"Make invalid slot")
	check(not Bank.new().open(Context.root),"Reject invalid slot")
	check(store._json(audio_path,{"version":2,"tracks":bank.tracks,"links":bank.links}) and bank.open(Context.root),"Restore valid slots")
	var source := base.path_join("test.wav")
	var invalid := base.path_join("broken.wav")
	check(store._write(invalid,PackedByteArray([0,1,2,3])),"Invalid fixture")
	check(bank.import_files(PackedStringArray([source,invalid]),"Effect").is_empty() and bank.tracks.size()==5,"Roll back failed batch")
	var batch := bank.import_files(PackedStringArray([source,source]),"Effect")
	check(batch.size()==2 and bank.tracks[batch[0]].slot==1 and bank.tracks[batch[1]].slot==2,"Automatic batch allocation")
	for id in batch:
		check(bank.remove_unused(id),bank.error)
	var temp: Dictionary = bank.tracks[ids[0]].duplicate()
	temp.pitch = 2
	temp.speed = 1.25
	check(bank.samples(temp).size()==roundi(temp.seconds*24000/1.25)*2,"Edit speed")
	check(not Bank.valid_file("audio/../file.wav"),"Path escape")
	var pack := base.path_join("music.mtepack")
	check(store.pack(pack),store.error)
	check(store.restore(pack,base.path_join("copy")),store.error)
	var copy := Bank.new()
	check(copy.open(Context.root) and copy.links==bank.links and copy.tracks.size()==5,copy.error)
	var panel = preload("res://mte/audio_editor.gd").launch(root,"cry","dew")
	await process_frame
	await process_frame
	check(panel.area=="cry" and panel.assigned==ids[4],"Open selected cry")
	panel.search.text = "1320"
	panel._library()
	check(panel.track==ids[3],"Searchable recordings")
	panel._preview()
	check(panel.player.stream!=null,"Preview")
	panel._duplicate()
	var copied: String = panel.track
	check(copied!=ids[3] and panel.bank.tracks[copied].slot==3,"Copy uses next free cry slot")
	panel.kind.select(Bank.KINDS.find("Effect"))
	check(panel._save() and panel.bank.tracks[copied].slot==1,"Category change takes free effect slot")
	panel.kind.select(Bank.KINDS.find("Cry"))
	check(panel._save() and panel.bank.tracks[copied].slot==3,"Category change releases previous slot")
	panel._remove(copied)
	check(not panel.bank.tracks.has(copied) and panel.bank.tracks[ids[4]].slot==2,"Removal leaves other slots stable")
	panel.search.text = "1320"
	panel._library()
	panel._duplicate()
	check(panel.bank.tracks[panel.track].slot==3,"Reuse freed slot")
	panel._remove(panel.track)
	panel.search.text = "1320"
	panel._library()
	check(not panel.bank.remove_unused(ids[4]),"Assigned sound protected from deletion")
	panel._assign(false)
	check(panel.assigned==ids[3],"Copy a cry")
	panel._assign(true)
	check(panel.assigned=="","Restore cry")
	panel.search.text = "1640"
	panel._library()
	panel._assign(false)
	check(panel.assigned==ids[4],"Reassign after restore")
	panel.page.select(panel.pages.find("event"))
	panel._page()
	check(panel.action.text=="Play fanfare","Load event audio")
	var ui_width: float = panel.page.get_parent().get_parent().get_parent().get_combined_minimum_size().x
	check(ui_width<=1000,"Audio controls too wide")
	panel._close()
	await create_timer(0.15).timeout
	var backup := Backup.new()
	var dest := base.path_join("full")
	check(backup.export_set(dest),backup.error)
	if DirAccess.dir_exists_absolute(dest):
		var restored := Backup.new()
		check(restored.unpack(dest.path_join(DirAccess.get_files_at(dest)[0]),base.path_join("full-copy")) and restored.finish_restore(),restored.error)
		var reopened := Bank.new()
		check(reopened.open(Context.root) and reopened.tracks.size()==5 and reopened.links==bank.links,"Asset backup lost recordings or assignments")
	var builder := Build.new()
	check(builder.compile_world(),builder.error)
	if args:
		check(builder.build(args[0].path_join("sound.cia")),builder.error)
	Context.root = ""
	Context.project_id = ""
	store._clean(base)
	print("Audio tests ",failures," failures")
	quit(int(failures>0))
