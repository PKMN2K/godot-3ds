extends SceneTree
## Run with an optional unused .cia path to build an emulator fixture.
const Studio = preload("res://tests/studio_fixture.gd")
const Context = preload("res://mte/context.gd")
const Store = preload("res://mte/project_store.gd")
const Battle = preload("res://mte/battle_data.gd")
const Pokemon = preload("res://mte/pokemon_card.gd")
const Build = preload("res://mte/independent_build.gd")
var failures := 0
var studio
var store := Store.new()

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool, label: String) -> void:
	if ok: return
	failures += 1
	printerr("FAIL ",label)

func choose(input: OptionButton, value) -> void:
	for i in input.item_count:
		if input.get_item_metadata(i)==value:
			input.select(i)
			input.item_selected.emit(i)
			return
	check(false,"Missing choice "+str(value))

func pick(page, field: String, key: String) -> void:
	page.controls[field].pressed.emit()
	page._filter_choices("#"+key)
	page._accept_choice()

func rename_entry(panel, label: String) -> void:
	panel.controls.Name.text = label
	panel.controls.Name.text_changed.emit(label)

func check_compiled_chart(book: Dictionary) -> void:
	var sample := Build.new()
	sample.battle = book
	sample.types = book.types.keys()
	sample._moves({})
	var wire := sample.buffer.data_array
	var offset := 0
	for id in sample.types:
		var end := wire.find(0,offset)
		check(end>=offset,"Terminated type name")
		if end<offset: return
		offset = (end+4)&~3
		if id=="sound": check(wire[offset+sample.types.find("grass")]==4,"2× attack in compiled chart")
		if id=="grass": check(wire[offset+sample.types.find("sound")]==0,"Immunity in compiled chart")
		if id=="normal": check(wire[offset+sample.types.find("ghost")]==2,"Neutral override in compiled chart")
		offset += (sample.types.size()+3)&~3
	check(offset+4==wire.size() and wire.decode_u32(offset)==0,"Padded chart followed by move count")

func page_for(command: String):
	var entry = studio.nav.entries[command]
	entry.menu.id_pressed.emit(entry.index)
	await process_frame
	await process_frame
	check(studio.nav.active==command,"Open "+command)
	check(studio.body.get_combined_minimum_size().x<=1260 and studio.nav.get_parent().size.y<=720,"Fits "+command)
	return studio.workspace

func run() -> void:
	var base := ProjectSettings.globalize_path("user://db-"+Crypto.new().generate_random_bytes(10).hex_encode())
	DirAccess.make_dir_recursive_absolute(base)
	studio = Studio.instantiate()
	root.add_child(studio)
	for section in Battle.PAGES: check(not studio.nav.available(section),"Disabled without a project")
	studio.action = "standalone"
	studio._selected(base.path_join("Battle Lab.mteproj"))
	var cfg := Context.read_table("adventure")
	cfg.standalone.erase("battle")
	check(store._json(Context.table_path("adventure"),cfg),"Legacy project")
	var legacy := Context.read_table("species")
	legacy.dew.hidden = "Old Trait"
	check(store._json(Context.table_path("species"),legacy) and store.validate_active(),store.error)
	var build := Build.new()
	check(build.compile_world(),build.error)
	var old := build.buffer.data_array
	var page = await page_for("abilities")
	check(page.book.abilities["Old Trait"].effect=="none","Legacy ability label")
	page._load("Ripple")
	rename_entry(page,"River Pulse")
	check(page.dirty() and not studio._can_leave(),"Guard unsaved changes")
	page.revert.pressed.emit()
	check(not page.dirty() and page.row.name=="Ripple","Revert")
	rename_entry(page,"River Pulse")
	studio._navigate("save")
	check(not page.dirty() and page.book.abilities.Ripple.name=="River Pulse","Save without changing references")
	check(Context.read_table("species")==legacy,"Species unchanged on rename")
	page = await page_for("types")
	page.add.pressed.emit()
	rename_entry(page,"Water")
	check(not page._save(),"Reject duplicate type")
	rename_entry(page,"Sound")
	check(page._save(),page.info.text)
	check(page.key=="sound" and page.book.chart.sound.is_empty(),"New type is neutral")
	page._load("fire")
	page.copy.pressed.emit()
	rename_entry(page,"Flame")
	check(page._save(),page.info.text)
	check(page.book.chart.flame.grass==2 and page.book.chart.water.flame==2 and page.book.chart.flame.flame==0.5,"Copy outgoing, incoming and self matchups")
	page = await page_for("type_chart")
	var chart = page.chart
	chart.select("sound","grass")
	page.controls[3].pressed.emit()
	chart.select("grass","sound")
	page.controls[0].pressed.emit()
	check(page.book.chart.sound.grass==2 and page.book.chart.grass.sound==0,"Asymmetric matchups")
	chart.select("normal","ghost")
	chart.set_multiplier(1.0)
	check(page._save(),page.info.text)
	chart.select("grass","sound")
	chart.set_multiplier(0.5)
	page.revert.pressed.emit()
	check(chart.multiplier(chart.cell)==0,"Chart reverts unsaved edits")
	page = await page_for("natures")
	page.copy.pressed.emit()
	rename_entry(page,"Driven")
	choose(page.controls["Raised  +10%"],"atk")
	choose(page.controls["Lowered  −10%"],"atk")
	check(not page._save(),"Reject conflicting modifiers")
	choose(page.controls["Lowered  −10%"],"def")
	check(page._save() and page.key=="25",page.info.text)
	check(page.reset.disabled,"No original value for a new nature")
	page = await page_for("abilities")
	page.add.pressed.emit()
	rename_entry(page,"Resonance")
	choose(page.controls.Effect,"stat")
	choose(page.controls.Stat,"atk")
	page.controls.Increase.value = 100
	check(page._save(),page.info.text)
	page.add.pressed.emit()
	rename_entry(page,"Mute")
	choose(page.controls.Effect,"immune")
	choose(page.controls.Type,"sound")
	check(page._save(),page.info.text)
	page = await page_for("pokemon")
	check(page.controls.Primary.text=="River Pulse","Renamed ability in species picker")
	pick(page,"Nature","25")
	pick(page,"Hidden","resonance")
	choose(page.controls["Active slot"],2)
	choose(page.controls["Primary type"],"sound")
	page.controls.Attack.value = 200
	page.controls.Defense.value = 150
	page.row.evolutions = [[38,"sound","moss"]]
	check(page._save(),page.info.text)
	page._load("moss")
	pick(page,"Primary","mute")
	check(page._save(),page.info.text)
	var mon := Context.read_table("species")
	check(mon.dew.hidden=="resonance" and mon.dew.nature=="25" and mon.dew.ability_slot==2 and mon.moss.ability=="mute","Saved trait assignments")
	page = await page_for("moves")
	choose(page.fields.inputs.Type,"sound")
	page._save()
	check(Context.read_table("moves").nudge.type=="sound","Move type picker")
	var maps := Context.read_table("maps")
	maps.start.events = [{"kind":"trainer","id":"scout","name":"Scout","at":[12.5,10.5]}]
	check(store._json(Context.table_path("maps"),maps),"Trainer")
	var book: Dictionary = Context.read_table("adventure").standalone.battle
	check_compiled_chart(book)
	var expanded := book.duplicate(true)
	while expanded.types.size()<Battle.LIMITS.types:
		var id := "type_"+str(expanded.types.size())
		expanded.types[id] = {"name":id}
		expanded.chart[id] = {}
	check(Battle.validate(expanded)=="","Maximum type count")
	expanded.types.extra = {"name":"Extra"}
	expanded.chart.extra = {}
	check(Battle.validate(expanded)!="","Reject type overflow")
	for corrupt in [{"types":{}},{"abilities":{"bad":{}}},{"chart":{"grass":{"nonsense":1}}},{"natures":{"0":{"up":"hp"}}}]:
		var bad := book.duplicate(true)
		bad.merge(corrupt,true)
		check(Battle.validate(bad)!="","Reject invalid "+str(corrupt))
	for invalid in [{"types":{"cosmic":{"name":"Cosmic"}}},{"abilities":{"192":{"name":"New"}}},
			{"natures":{"25":{"up":"def"}}},{"chart":{"water":{"fire":3}}},{"chart":{"dark":{"ghost":"0"}}},
			{"abilities":{"1":{"effect":"immune"}}},{"natures":{"1":{"down":"atk"}}}]:
		check(Battle.check_card(invalid)!="","Check native slots "+str(invalid))
	var patch := {"battle":{"types":{"normal":{"name":"Plain"}},"chart":{"normal":{"ghost":1,"rock":0}},"natures":{"0":{"up":"atk","down":"spe"}}}}
	var lines := Pokemon.build_rows(patch)
	check(lines.contains("types\t0\tUGxhaW4=") and lines.contains("nature_stats\t0\t01000000ff") and lines.contains("matchups\t0\t0404040404000404"),"Native indexes and multipliers")
	check(build.compile_world(),build.error)
	var payload := build.buffer.data_array
	check(payload!=old,"Compiled new rules")
	check(store.pack(base.path_join("test.mtepack")),store.error)
	studio.free()
	check(store.restore(base.path_join("test.mtepack"),base.path_join("restored")),store.error)
	check(Context.read_table("adventure").standalone.battle==book,"Battle data survives checkpoint restore")
	check(build.compile_world() and payload==build.buffer.data_array,"Identical compiled world after restore")
	var args := OS.get_cmdline_user_args()
	if args.size()==1: check(build.build(args[0]),build.error)
	store._clean(base)
	print("Battle database tests • failures = ",failures)
	quit(int(failures>0))
