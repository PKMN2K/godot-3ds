extends SceneTree
const Forms = preload("res://mte/regional_forms.gd")
const Studio = preload("res://mte/studio.tscn")
const Context = preload("res://mte/context.gd")
const Store = preload("res://mte/project_store.gd")
const Card = preload("res://mte/ctr_image.gd")
const Data = preload("res://mte/pokemon_card.gd")
const Build = preload("res://mte/independent_build.gd")
var failures := 0

func check(ok: bool, message: String) -> void:
	if not ok:
		failures+=1
		printerr("FAIL ",message)

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	var rows := {"a":{},"b":{"regional":{"base":"a","index":1,"origin":"North"}}}
	var dex := {"a":{"number":37,"entry":"Base"},"b":{"entry":"North"}}
	check(Forms.validate(rows,dex,{})=="","valid family")
	check(Forms.entry("b",rows,dex)=={"number":37,"entry":"North"},"independent entry")
	dex.b.number=37
	check(Forms.validate(rows,dex,{})!="","separate number on a form")
	dex.b.erase("number")
	rows.c=rows.b.duplicate(true)
	check(Forms.validate(rows,dex,{})!="","duplicate index")
	rows.c.regional.index=2
	for base in ["b","c","missing"]:
		rows.c.regional.base=base
		check(Forms.validate(rows,dex,{})!="","invalid base "+base)
	rows.erase("c")
	rows.a.mega="b"
	check(Forms.validate(rows,dex,{})!="","battle-only form")
	rows.a.erase("mega")
	rows.b.offspring={"child":"b","item":"stone"}
	check(Forms.validate(rows,dex,{})!="","unknown inheritance item")
	check(Forms.validate(rows,dex,{"stone":{}})=="","held item")
	var plan := {"version":1,"product":Card.PRODUCT,"source_sha256":"a".repeat(64),"english_title":"","species":{}}
	var f := {"base":"37","index":1,"origin":"Mountain","model":"","wild":[[23,1]],"trainer":[[1,1]]}
	plan.pokemon={"738":{"regional":f}}
	check(Card.validate(plan)=="",Card.validate(plan))
	var edits := Data.build_rows(plan)
	check(edits.contains("regional_cry\t738\t37"),"transfer cry ownership")
	check(edits.contains("wild_form\t1472\t2085") and edits.contains("trainer_form\t64\t2085"),"base + form encoding")
	for pair in [[23,1],[11,62],[-1,5],[23.5,2]]:
		f.wild.append(pair)
		check(Card.validate(plan)!="","invalid or duplicate wild slot")
		f.wild.pop_back()
	plan.pokemon["761"]=plan.pokemon["738"]
	check(Card.validate(plan)!="","Mega slot")
	plan.pokemon.erase("761")
	plan.pokemon["722"]=plan.pokemon["738"]
	check(Card.validate(plan)!="","non-terminal slot transfer")

	var store := Store.new()
	var base := ProjectSettings.globalize_path("user://regional-"+Crypto.new().generate_random_bytes(12).hex_encode())
	DirAccess.make_dir_recursive_absolute(base)
	var studio = Studio.instantiate()
	root.add_child(studio)
	studio.action="standalone"
	studio._selected(base.path_join("Forms.mteproj"))
	studio._show_page("pokedex")
	var page = studio.workspace
	page.controls["Regional no."].value=37
	check(page._save(),page.info.text)
	studio._show_page("pokemon")
	page=studio.workspace
	page._show_tab(8)
	await process_frame
	await process_frame
	check(page.content.get_combined_minimum_size().x<=page.pane.size.x,"form tab width")
	var create: Button
	for node in page.content.find_children("*","Button",true,false):
		if node.text=="Create regional form…": create=node
	check(create!=null,"create form button")
	create.pressed.emit()
	check(not page._save(),"empty region")
	page.controls.Origin.text_changed.emit("North")
	page.controls["Form name"].text_changed.emit("Snowcap")
	page._show_tab(0)
	page.controls.HP.value=95
	check(page._save(),page.info.text)
	check(page.key=="snowcap","new ID")
	studio._show_page("pokedex")
	page=studio.workspace
	check(not page.controls.has("Regional no."),"base owns the regional number")
	page.controls.Entry.text="Northern mountains."
	page.controls.Entry.text_changed.emit()
	check(page._save(),page.info.text)
	studio.free()
	var archive := base.path_join("forms.mtepack")
	check(store.pack(archive),store.error)
	check(store.restore(archive,base.path_join("restored")),store.error)
	rows=Context.read_table("species")
	check(rows.snowcap.regional.base=="dew" and rows.snowcap.base.hp==95 and rows.dew.base.hp==48,"form persistence")
	var build := Build.new()
	check(build.compile_world(),build.error)
	var bytes: PackedByteArray = build.buffer.data_array
	check(bytes.decode_u32(0)==Forms.MAGIC,"optional forms packet")
	# Put the last discovered form at the final supported record. Use
	# a sparse form index to verify the boundary independently of its ID.
	var last: Dictionary = rows.snowcap
	rows.erase("snowcap")
	while rows.size()<1199:
		var id := "capacity_"+str(rows.size())
		rows[id]=rows.dew.duplicate(true)
		rows[id].name="Record "+str(rows.size())
	rows.snowcap=last
	last.regional.index=31
	check(Forms.MAX_SPECIES==1200 and Forms.validate(rows,{},{}).is_empty(),"1,200 records")
	var file := FileAccess.open(Context.table_path("species"),FileAccess.WRITE)
	file.store_string(JSON.stringify(rows,"",false))
	file.close()
	check(build.compile_world(),"1,200-record compile "+build.error)
	rows.extra=rows.dew
	check(not Forms.validate(rows,{},{}).is_empty(),"reject record 1,201")
	store._clean(base)
	print("Regional forms • failures = ",failures)
	quit(int(failures>0))
