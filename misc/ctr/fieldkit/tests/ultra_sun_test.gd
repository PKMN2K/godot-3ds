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
		var editor = Studio.instantiate()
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
	print("MTE-3DS Ultra Sun tests ", "PASS" if failures==0 else "%d errors" % failures)
	quit(0 if failures==0 else 1)
