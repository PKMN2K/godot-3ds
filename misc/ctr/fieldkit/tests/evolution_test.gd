extends SceneTree
## No ROM needed. An optional output directory builds a set of playable 3DS test cases.
const Rules = preload("res://mte/pokemon_rules.gd")
const Card = preload("res://mte/ctr_image.gd")
const Data = preload("res://mte/pokemon_card.gd")
const Build = preload("res://mte/independent_build.gd")
const Context = preload("res://mte/context.gd")
const Store = preload("res://mte/project_store.gd")
const Studio = preload("res://tests/studio_fixture.gd")
var failures := 0
var store := Store.new()

func check(ok: bool, detail: String) -> void:
	if not ok:
		failures+=1
		printerr("FAIL ",detail)

func _initialize() -> void:
	run.call_deferred()

func select_value(box: OptionButton, value: int) -> void:
	for i in box.item_count:
		if box.get_item_metadata(i)==value:
			box.select(i)
			box.item_selected.emit(i)
			return
	check(false,"Missing list choice "+str(value))

func run() -> void:
	var base := ProjectSettings.globalize_path("user://evo-"+Crypto.new().generate_random_bytes(12).hex_encode())
	DirAccess.make_dir_recursive_absolute(base)
	var choices := [[37,"83","3"],[47,"80","4"],[48,[0,"",0,[[4,30],[50,0]]],"5"]]
	check(Rules.check_evolutions("1",choices,true,{},{},{})=="","Valid cartridge paths")
	check(Rules.native_paths(choices)==[[19,"83","3"],[20,"83","3"],[8,"80","4"],[33,30,"5"]],"Cartridge translation")
	var tests := [[1,0],[49,0]]
	check(Rules.native_paths([[48,[0,"",0,tests],"3"]])==[[2,0,"3"]],"Friendship by day")
	check(Rules.native_paths([[48,[0,"",1,tests],"3"]])==[[1,0,"3"],[32,1,"3"]],"Any translation")
	check(Rules.native_paths([[48,[2,"109",0,[[51,0]]],"5"]])==[[17,"109","5"]],"Male using item")
	for bad in [[37,"0","2"],[48,[0,"",0,[[50,0],[49,0]]],"2"],[48,[0,"",0,[[1,0],[4,16]]],"2"],
		[48,[0,"",1,[[35,"start"]]],"2"],[48,[0,"",1,[[48,1]]],"2"],[48,[],"2"],[46,"story","2"]]:
		check(Rules.check_evolutions("1",[bad],true,{},{},{})!="","Unsafe card path "+str(bad))
	var nine := [[4,20,"3"]]
	for i in 4:
		nine.append([37,str(i+1),"2"])
	check(Rules.check_evolutions("1",nine,true,{},{},{}).contains("slots"),"Cartridge slot overflow")
	var overlap := [[37,"83","2"],[19,"83","4"]]
	check(Rules.check_evolutions("1",overlap,true,{},{},{})!="","Hidden duplicate after lowering")
	var plan := {"version":1,"product":Card.PRODUCT,"source_sha256":"c".repeat(64),"english_title":"","species":{},"pokemon":{"1":{"evolutions":choices}}}
	check(Card.validate(plan)=="" and Data.build_rows(plan).contains("13005300030014005300030008005000040021001e000500"),"Card byte order")
	check(store.create_independent(base.path_join("play"),"Evolution Field Test"),store.error)
	var maps := Context.read_table("maps")
	var events := [{"kind":"trainer","id":"scout","name":"Scout","at":[12.5,10.5]},
		{"kind":"talk","id":"bell","name":"Bell","text":"The bell rings.","at":[14.5,9.5]},
		{"kind":"pickup","id":"parcel","item":"prism","count":1,"at":[10.5,9.5]}]
	maps.start.events = events
	check(store._json(Context.table_path("maps"),maps),"Prepare trainer")
	var species := Context.read_table("species")
	species.moss["yield"]=450
	species.dew.base.atk = 200
	species.dew.base.spe = 180
	var trainers := Context.read_table("trainers")
	trainers.scout.party[0].level=1
	var moves := Context.read_table("moves")
	moves.nudge.power=180
	var adventure := Context.read_table("adventure")
	adventure.inventory.cord=1
	for key in ["species","trainers","moves","adventure"]:
		check(store._json(Context.table_path(key),{"species":species,"trainers":trainers,"moves":moves,"adventure":adventure}[key]),"Test "+key)
	var studio = Studio.instantiate()
	root.add_child(studio)
	studio._show_page("maps",true)
	var painter = studio.workspace
	painter._climate("weather",1)
	painter._climate("landmark",1)
	painter._history(false)
	check(painter.doc.maps.start.get("landmark",0)==0,"Undo map setting")
	painter._history(true)
	painter._save()
	await process_frame
	check(Context.read_table("maps").start.get("weather",0)==1,"Weather saved")
	studio._show_page("pokemon")
	var page = studio.workspace
	page._show_tab(6)
	page._add_evolution()
	select_value(page.controls["Method 1"],48)
	select_value(page.controls["Check when"],1)
	select_value(page.controls.Require,1)
	select_value(page.controls["Condition 2"],40)
	page.controls.Wins.value = 3
	check(page.row.evolutions[0][1]==[1,"",1,[[4,16],[40,3]]],"Custom method controls")
	check(page._save(),page.info.text)
	page._load("dew")
	check(page.controls.Wins.value==3,"Custom method UI reload")
	var args := OS.get_cmdline_user_args()
	var cases := {
		"map":[35,"start"],"weather":[36,1],"hold":[37,"tonic"],"type":[38,0],"party":[39,11],
		"win":[40,1],"defeat":[41,"moss"],"use":[42,["nudge",1]],"stat":[43,[1,20]],"rep":[44,1],
		"quest":[45,"start/scout"],"flag":[46,"start/bell"],"cord":[47,"cord"],
		"all":[48,[0,"",0,[[4,6],[35,"start"],[36,1],[43,[1,20]],[21,"nudge"],[42,["nudge",1]],[41,"moss"],[44,1]]]],
		"any":[48,[1,"",1,[[4,100],[40,1]]]],"blocked":[48,[0,"",0,[[4,7],[35,"start"]]]],
		"level":[4,6],"stone":[8,"tonic"],"landmark":[25,0],"progress":[40,2],
		"consume":[48,[2,"cord",0,[[35,"start"],[4,5]]]],"wrong":[48,[2,"cord",0,[[4,90]]]]
	}
	for name in cases:
		var c: Array = cases[name]
		page._change_method(page.row.evolutions[0],c[0])
		page.row.evolutions[0][1]=c[1].duplicate(true) if c[1] is Array else c[1]
		page._show_tab(6)
		await process_frame
		await process_frame
		check(page.content.get_combined_minimum_size().x<=page.pane.size.x,name+" width")
		check(page._save(),name+" save "+page.info.text)
		check(Context.read_table("species").dew.evolutions[0][0]==c[0],name+" method")
		var converter := Build.new()
		check(converter.compile_world(),name+" compile "+converter.error)
		if args.size()==1:
			check(converter.build(args[0].path_join(name+".cia")),name+" build "+converter.error)
	check(Rules.check_evolutions("dew",[[8,"cord","moss"],[47,"cord","moss"]],false,species,moves,Context.read_table("items"),maps)!="","Duplicate item triggers")
	for bad in [[42,["bad",2]],[45,"start/bell"],[46,"start/not_found"],[43,[9,4]],[35,"lost"],[40,0],[48,[2,"",0,[[4,6]]]]]:
		page.row.evolutions[0]=[bad[0],bad[1],"moss"]
		check(not page._save(),"Malformed standalone "+str(bad))
	studio.free()
	var pack := base.path_join("copy.mtepack")
	check(store.pack(pack),store.error)
	check(store.restore(pack,base.path_join("restored")),store.error)
	check(Context.read_table("species").dew.evolutions[0][1][1]=="cord","Nested conditions restored")
	store._clean(base)
	print("Evolution tests • ",cases.size()," scenarios • failures = ",failures)
	quit(int(failures>0))
