extends SceneTree
## Fast plan, profile and project checks. No commercial game data.
const Card = preload("res://mte/ctr_image.gd")
const Sun = preload("res://mte/ultra_sun.gd")
const Store = preload("res://mte/project_store.gd")
const Context = preload("res://mte/context.gd")
const Studio = preload("res://mte/studio.tscn")
const Reference = preload("res://mte/pokemon_editor.gd")
var failures := 0
var store := Store.new()
var base := "user://ultra-test-%d-%d" % [OS.get_process_id(),Time.get_ticks_usec()]

func check(ok: bool, title: String) -> bool:
	if not ok:
		printerr("FAIL ",title," ",store.error)
		failures += 1
	return ok

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	DirAccess.make_dir_absolute(base)
	var draft := {"version":1,"product":Sun.PRODUCT,"source_sha256":"a".repeat(64),"english_title":"","species":{}}
	check(Card.validate(draft) == "","blank Ultra Sun profile")
	var valid := {"807":{"HP":94,"Ability 1":233,"Base move":728,"Learn":[[0,2],[1,3]]},"975":{"Color":1}}
	for invalid in [{"808":{"HP":-1}},{"976":{"HP":1}},{"0":{"HP":1}},{"1":{"HP":256}},{"807":{"Ability 1":234}},{"1":{"TM":[1]}},{"1":{"Learn":[[3,1],[2,2]]}},{"1":{"Egg":[729]}},{"1":{"offset":1}}]:
		draft.ultra = invalid
		check(Card.validate(draft) != "","reject "+str(invalid))
	draft.ultra = valid
	draft.tables = {"moves":{"2":{"Accuracy":101,"Critical stage":6}}}
	check(Card.validate(draft) == "","accept Ultra Sun accuracy and critical values")
	for bad_table in [
		{"moves":{"2":{"Accuracy":102}}},{"moves":{"2":{"Critical stage":7}}},
		{"moves":{"729":{"Power":10}}},{"items":{"0":{"Fling power":10}}},
		{"trainers":{"1.7":{"Species":1}}},{"trainers":{"1.1":{"Level":101}}},
		{"moves":{"1":{"offset":42}}},
	]:
		draft.tables = bad_table
		check(Card.validate(draft)!="","reject invalid data table")
	draft.erase("tables")
	draft.product = Card.PRODUCT
	check(Card.validate(draft) != "","reject Sun rows in Omega Ruby")
	draft.product = Sun.PRODUCT
	draft.species = {"1":[1,1,1,1,1,1,1]}
	check(Card.validate(draft) != "","reject Ruby rows in Sun")
	draft.species.clear()
	check(Card.validate(draft) == "","valid Gen 7 rows including final form")
	var dir := base.path_join("sun")
	var pack := base.path_join("copy.mtepack")
	if check(store.create_card(dir,draft),"create Sun project"):
		check(store.pack(pack) and store.restore(pack,base.path_join("restored")),"save and restore")
		check(Context.read_table("cartridge") == draft,"restore all changes")
		var wrong := draft.duplicate(true)
		wrong.erase("ultra")
		wrong.product = Card.PRODUCT
		check(not store.save_card(wrong),"reject profile swap")
		var editor = preload("res://tests/studio_fixture.gd").instantiate()
		root.add_child(editor)
		editor.nav.configure("card",dir,true,false,false,true)
		for action in ["maps","zones","music","sync","ui_art","motion","type_chart","abilities"]:
			check(not editor.nav.available(action),"disabled in Ultra Sun "+action)
		for action in ["pokemon","pokedex","build","title","save","pack"]:
			check(editor.nav.available(action),"enabled in Ultra Sun "+action)
		editor.nav.configure("card",dir,true,false,false,false)
		check(editor.nav.available("maps") and editor.nav.available("ui_art"),"Ruby controls restored")
		editor.free()
	Context.root = ""
	Context.project_id = ""
	store._clean(base)
	var args := OS.get_cmdline_user_args()
	if args.size() == 1:
		await _fixture(args[0])
	print("MTE-3DS Ultra Sun tests ", "PASS" if failures==0 else "%d errors" % failures)
	quit(0 if failures==0 else 1)

func _fixture(dir: String) -> void:
	var path := dir.path_join("fixture.3ds")
	var draft := dir.path_join("First")
	var output := dir.path_join("edited.3ds")
	var clean := dir.path_join("clean.3ds")
	var studio = Studio.instantiate()
	root.add_child(studio)
	studio.action = "source"
	studio._selected(path)
	check(studio.large_job.is_started() and not studio._can_leave(),"verification locks navigation")
	while studio.large_job.is_started(): await process_frame
	check(studio.rom.valid() and studio.workspace==null,"verified ROM precedes project choice")
	studio.action = "card_folder"
	studio._selected(draft+".mteproj")
	var page = studio.workspace
	while is_instance_valid(page) and page.busy():
		await process_frame
	if not check(is_instance_valid(page) and store.is_card() and page.options.visible,"import full 4 GiB card"):
		printerr(studio.status.text)
		studio.free()
		return
	var plan := Context.read_table("cartridge")
	check(page.is_ultra() and page.card.root_size==2048 and page.card.files.size()>=4,"full Gen 7 card")
	check(page.card.stats(807)==[50,51,52,53,54,55,80] and page.card.stats(808).is_empty(),"last National ID")
	check(not studio.nav.available("maps") and studio.nav.available("pokemon"),"actual navigation profile")
	check(Reference.reference_stats(path,807).get("base",{}).get("hp")==50,"standalone Gen 7 reference import")
	var personal: PackedByteArray = page.card.sun.archives[Sun.PERSONAL].duplicate()
	check(Sun.index_garc(personal.slice(0,70)).is_empty(),"truncated archive")
	var fat := 48+4*personal.decode_u16(44)
	personal.encode_u32(fat+32,0)
	check(Sun.index_garc(personal).is_empty(),"overlapping member offsets")
	var builder := Card.new()
	check(builder.build(path,clean,plan) and builder.digest==plan.source_sha256,"byte-identical rebuild "+builder.error)
	if FileAccess.file_exists(clean):
		check(not builder.build(path,clean,plan),"refuse overwrite")
		DirAccess.remove_absolute(clean)
	studio._navigate("pokemon")
	var panel = page.editor
	if not check(is_instance_valid(panel),"open Ultra Sun Pokémon editor"):
		studio.free()
		return
	panel.search.text = "Zeraora"
	panel._refresh_menu()
	check(panel.menu.item_count>=1 and panel.menu.get_item_metadata(0)=="807","find final species by English name")
	panel.search.clear()
	panel._load("807")
	panel._show_tab(1)
	var ability: SpinBox = panel.controls["Ability 1"]
	panel._pick(ability,"abilities")
	panel._filter("Neuroforce")
	panel._accept()
	check(ability.value==233 and panel.row["Ability 1"]==233,"ability lookup targets the matching ID")
	panel._show_tab(0)
	panel.controls.HP.value = 101
	panel.controls["Sp. Attack"].value = 111
	check(panel.dirty() and not studio._can_leave(),"hold unsaved edits")
	for i in 6:
		panel._show_tab(i)
	panel._tm(true,99)
	panel.row.EV[3] = 3
	panel.row.Egg[0] = 728
	panel.row.Learn[0] = [0,728]
	panel.row.Evolution[0] = [4,25,2,-1,25]
	check(panel._save(),"save Gen 7 edits "+panel.info.text)
	studio._navigate("pokedex")
	check(page.editor.dex and page.editor.key=="807","switch to Pokédex")
	page.editor.controls["Height (dm)"].value = 255
	check(page.editor._save(),"save measurement without losing moves")
	for route in ["moves","items","trainers"]:
		if not check(studio.nav.available(route),"registered "+route):
			continue
		studio._navigate(route)
		var record = page.editor
		if route=="moves":
			record._load("2")
			check(record.controls.Accuracy.value==101 and record.controls["Critical stage"].value==6,"display special move values without clamping")
			record._load("728")
			check(record.header.text.contains("Clangorous Soulblaze"),"move label")
			record.controls.Power.value = 120
			record.controls.Priority.value = -3
			record.controls.Accuracy.value = 101
			record.controls["Critical stage"].value = 6
		elif route=="items":
			record._load("959")
			check(record.header.text.contains("Roto Catch"),"Gen 7 item index")
			record.controls["Price (×10)"].value = 340
		else:
			record.controls.Level.value = 50
			record.controls.Species.value = 807
			record.controls["Move 1"].value = 728
		check(record._save(),"save "+route)
	studio._navigate("settings")
	page.english.text_changed.emit("Sun test")
	check(page._save(),"save title")
	var edited := Context.read_table("cartridge")
	var wrong := edited.duplicate(true)
	wrong.ultra["807"].Learn.pop_back()
	check(not builder.build(path,output,wrong) and not FileAccess.file_exists(output),"reject changed slot count")
	check(store.pack(dir.path_join("edit.mtepack")),"save edited checkpoint")
	studio.free()
	check(store.restore(dir.path_join("edit.mtepack"),dir.path_join("copy")),"restore edits")
	check(edited == Context.read_table("cartridge"),"restored edit plan")
	if check(builder.build(path,output,edited,Callable(),Context.root),"build edited card "+builder.error):
		var reader := Card.new()
		var file := FileAccess.open(output,FileAccess.READ)
		if check(reader._scan(file),"check edited image"):
			check(reader.english_name=="Sun test" and reader.code_hash==builder.code_hash,"title and program")
			var row := reader.sun.original(807)
			check(row.HP==101 and row["Sp. Attack"]==111 and row.TM[99]==1 and row.EV[3]==3,"chunk boundary and flags")
			check(row.Egg[0]==728 and row.Learn[0]==[0,728] and row.Evolution[0]==[4,25,2,-1,25],"Gen 7 archives")
			check(reader.sun.original(975).HP==50,"form record unchanged")
			var tables := reader.sun.tables
			var move := tables.original("moves","728")
			check(move.Priority==-3,"signed move priority")
			check(move.Accuracy==101 and move["Critical stage"]==6,"save and rebuild special move values")
			check(tables.original("items","959")["Price (×10)"]==340,"item price")
			check(tables.original("trainers","1.1").Level==50,"party slot edit")
	check(FileAccess.get_sha256(path)==plan.source_sha256,"source unchanged")
	Context.root = ""
	Context.project_id = ""
