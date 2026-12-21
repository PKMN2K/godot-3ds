extends SceneTree
const Studio = preload("res://tests/studio_fixture.gd")
const Context = preload("res://mte/context.gd")
const Store = preload("res://mte/project_store.gd")
const Rules = preload("res://mte/pokemon_rules.gd")
const Build = preload("res://mte/independent_build.gd")
const Card = preload("res://mte/ctr_image.gd")
const Pokemon = preload("res://mte/pokemon_card.gd")
var store := Store.new()
var failures := 0

func check(ok: bool, issue: String) -> bool:
	if not ok:
		failures += 1
		printerr("FAIL ",issue)
	return ok

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	var base := ProjectSettings.globalize_path("user://mon-"+Crypto.new().generate_random_bytes(10).hex_encode())
	DirAccess.make_dir_recursive_absolute(base)
	var baseline := {"version":1,"product":Card.PRODUCT,"source_sha256":"a".repeat(64),"english_title":"","species":{}}
	var plan := baseline.duplicate(true)
	for bad in [{"999":{"egg":[]}},{"1":{"ability":"192"}},{"2":{"tm":[100]}},{"4":{"hm":[7]}},{"722":{"egg":["1"]}},
			{"7":{"learn":[[1,"622"]]}},{"1":{"evolutions":[[4,0,"2"]]}},{"5":{"evolutions":[[8,"0","6"]]}},{"6":{"evolutions":[[4,5,"6"]]}}]:
		plan.pokemon = bad
		check(Card.validate(plan)!="","Invalid edit "+str(bad))
	plan.pokemon = {"1":{"ev":{"hp":2,"atk":0,"def":0,"spa":1,"spd":0,"spe":0},"tm":[0,99],"hm":[0,6],"tutor":[0,70],
		"evolutions":[[4,17,"2"],[8,"83","3"]],"egg":["10"],"learn":[[1,"10"],[9,"11"]]}}
	plan.pokedex = {"1":{"category":"Test","entry":"Two\nlines","height":30,"weight":32,"color":4}}
	check(Card.validate(plan)=="",Card.validate(plan))
	var raw := PackedByteArray()
	raw.resize(826*160)
	raw.fill(255)
	var changes := {}
	Pokemon.patch_personal(plan,raw,0,100,changes)
	for section in changes:
		for pair in changes[section]:
			raw[section+pair[0]]=pair[1]
	check(raw.slice(0,826*80)==raw.slice(826*80),"Personal archives differ")
	check(raw[80+40]==1 and raw[80+53]==252 and raw[80+33]==196 and raw[80+56]==1 and raw[80+36]==30,"Incorrect bits or unrelated flags changed")
	check(Pokemon.build_rows(plan).contains("learn\t1\t0a0001000b000900ffffffff"),"Learnset terminator")
	check(store.create_card(base.path_join("card"),plan),store.error)
	check(store.pack(base.path_join("card.mtepack")),store.error)
	check(store.restore(base.path_join("card.mtepack"),base.path_join("copy")),store.error)
	check(Context.read_table("cartridge")==plan,"Card edits lost in checkpoint")
	var studio = Studio.instantiate()
	root.add_child(studio)
	studio.action = "standalone"
	studio._selected(base.path_join("Test.mteproj"))
	check(studio.nav.available("pokemon") and studio.nav.available("pokedex"),"Separate navigation")
	studio._show_page("pokemon")
	var page = studio.workspace
	for i in 7:
		page._show_tab(i)
		await process_frame
		await process_frame
		check(studio.body.get_combined_minimum_size().x<=1280 and page.content.get_combined_minimum_size().x<=page.pane.size.x,"Tab width "+str(i))
	page._show_tab(0)
	page.controls["HP"].value = 70
	for slot in ["Secondary","Hidden"]:
		page.controls[slot].pressed.emit()
		page.query.text_changed.emit("Canopy" if slot=="Secondary" else "Ripple")
		page._accept_choice()
	page._show_tab(1)
	page.controls["Hatch cycles"].value = 12
	page.controls["Attack"].value = 2
	page._show_tab(2)
	page._add_row(page.row.learn,[12,"nudge"])
	page._show_tab(3)
	page.controls["TM   Nudge"].button_pressed = true
	page.controls["HM   Ripple"].button_pressed = true
	page._show_tab(4)
	page.controls["Nudge"].button_pressed = true
	page._show_tab(5)
	page._add_row(page.row.egg,"splash")
	page._show_tab(6)
	page._add_evolution()
	page.controls.Level.value = 18
	page._add_evolution()
	page._change_method(page.row.evolutions[1],8)
	check(page.dirty() and not studio._can_leave(),"Allowing unsaved changes")
	check(page._save(),page.info.text)
	var row: Dictionary = Context.read_table("species").dew
	check(row.base.hp==70 and row.ability2=="Canopy" and row.hidden=="Ripple" and row.hatch==12 and row.ev.atk==2,"Species profile")
	check(row.tm==["nudge"] and row.hm==["splash"] and row.egg==["splash"] and row.tutor==["nudge"],"Move compatibility")
	check(row.evolutions==[[4.0,18.0,"moss"],[8.0,"tonic","moss"]] and row.learn.back()==[12.0,"nudge"],"Evolution methods")
	page._duplicate()
	page.controls.Name.text_changed.emit("Newling")
	check(page._save() and Context.read_table("species").has("newling"),"Duplicate species "+page.info.text)
	studio._show_page("pokedex")
	page = studio.workspace
	check(page.key=="newling","Keep newly duplicated species selected in Pokédex")
	page._load("dew")
	page.controls.Classification.text_changed.emit("Cloud")
	page.controls.Entry.text = "Entry for the project"
	page.controls.Entry.text_changed.emit()
	page.controls["Regional no."].value=5
	page.controls["Weight (kg)"].value=5.6
	check(page._save(),page.info.text)
	check(Context.read_table("species").dew==row,"Pokédex changed gameplay data")
	page._load("moss")
	page.controls["Regional no."].value=5
	check(not page._save(),"Duplicate regional number")
	page._load("dew")
	check(page.row.entry=="Entry for the project" and page.row.category=="Cloud" and page.row.weight==56 and is_equal_approx(page.controls["Weight (kg)"].value,5.6),"Pokédex record restored")
	var pack := base.path_join("full.mtepack")
	check(store.pack(pack),store.error)
	studio.free()
	check(store.restore(pack,base.path_join("copy2")),store.error)
	check(Context.read_table("adventure").standalone.pokedex.dew.number==5 and Context.read_table("species").dew==row,"Standalone edits lost")
	var compiler := Build.new()
	check(compiler.compile_world(),compiler.error)
	var args := OS.get_cmdline_user_args()
	if args.size()==1:
		check(compiler.build(args[0]),compiler.error)
	store._clean(base)
	print("Pokémon and Pokédex tests • failures = ",failures)
	quit(int(failures>0))
