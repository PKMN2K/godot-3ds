extends SceneTree
## Standalone ability authoring, validation, persistence, compiler and Azahar fixture.
const Studio = preload("res://tests/studio_fixture.gd")
const Build = preload("res://mte/independent_build.gd")
const Context = preload("res://mte/context.gd")
const Store = preload("res://mte/project_store.gd")
const Battle = preload("res://mte/battle_data.gd")
const Rules = preload("res://mte/ability_rules.gd")
var errors := 0

func _initialize() -> void:
	run.call_deferred()

func check(valid: bool, message: String) -> void:
	if not valid:
		printerr("FAIL ",message)
		errors += 1

func choose(input: OptionButton, key) -> void:
	for i in input.item_count:
		if input.get_item_metadata(i)==key:
			input.select(i)
			input.item_selected.emit(i)
			return
	check(false,"Missing option "+str(key))

func test_language(book: Dictionary) -> void:
	var types: Dictionary = book.types.duplicate(true)
	types.sound = {"name":"Sound"}
	for label in Rules.PRESETS:
		var result := Rules.parse(Rules.PRESETS[label],types)
		check(result.has("rules") and Rules.source(result.rules)==Rules.PRESETS[label],"Preset "+label)
	for event in Rules.EVENTS:
		for test in [true,false]:
			for op in Rules.allowed(event,test):
				var r := Rules.new_rule(event)
				r["conditions" if test else "effects"] = [Rules.instruction(op,test,types,event)]
				var converted := Rules.parse(Rules.source([r]),types)
				check(converted.has("rules") and converted.rules==[r],"Round trip "+event+" "+op)
	var wild := Rules.parse("on wild 100 every all\ndo attract sound\ndo synchronize",types)
	var generation := StreamPeerBuffer.new()
	Rules.write(generation,wild.rules,types.keys())
	check(generation.data_array==PackedByteArray([1,0,0,0, 17,100,0,0,33,0,2,0, 12,18,0,0, 15,0,0,0]),"Custom wild type and nature")
	for bad in ["on wild 100 every all\ndo attract unknown","on wild 100 every all\ndo rate 50",
			"on wild 50 every all\ndo synchronize 1","on wild 100 entry all\ndo charm",
			"on enter 100 every all\ndo high_level","on encounter 100 every all\ndo items",
			"on fishing 100 every all\ndo pp 1","on fishing 100 every all\ndo rate 201","on enter 1 every all","on hurt 0 every all\ndo heal self 1",
			"on map 100 battle all\ndo heal self 1","on leave 30 entry any\nif contact yes\ndo cure self",
			"on threshold 100 turn all 101\ndo cure self","on hit 30 turn any\ndo lower foe hp 1",
			"on incoming 100 every all\nif move unknown\ndo reduce 101","on step 100 every all\ndo heal foe 5",
			"on encounter 100 every all\ndo boost 50","on enter 100 every all\ndo run arbitrary",
			"on end 100 turn all\ndo heal self 0","on hurt 30 entry any\ndo inflict foe healthy",
			"on enter 100 every all\ndo raise self spe 8","on before 100 turn all\nif critical yes\ndo cure self",
			"on ko 100 every all\ndo lower foe atk 1","on enter 100 every all\n"+"do cure self\n".repeat(7),
			"on map 100 every all\nif terrain electric\ndo pp 4", (Rules.PRESETS.Intimidate+"\n").repeat(9)]:
		check(Rules.parse(bad,types).has("error"),"Rejected "+bad)
	var wire := StreamPeerBuffer.new()
	var script := "on hurt 30 turn all\nif contact yes\nif move sound\ndo inflict foe paralysis\ndo raise self spe 1"
	var compiled := Rules.parse(script,types)
	Rules.write(wire,compiled.rules,types.keys())
	check(wire.data_array==PackedByteArray([1,0,0,0, 6,30,1,0,33,2,2,0, 13,1,0,0, 11,18,0,0, 2,1,2,0, 0,0,5,1]),"Rule layout and custom type")
	for bad in ["execute",null,{},[42],[{"event":"enter"}]]:
		check(Rules.validate(bad,types)!="","Reject malformed rules")
	var legacy := book.duplicate(true)
	legacy.abilities.Ripple.rules = [Rules.new_rule()]
	legacy.abilities.Ripple.rules[0].effects = [["heal","self",2.5]]
	check(Battle.validate(legacy)!="","Noninteger amount")
	check(Battle.check_card({"abilities":{"1":{"rules":compiled.rules}}})!="","Cartridge rules stay disabled")

func run() -> void:
	var root_dir := ProjectSettings.globalize_path("user://rules-"+Crypto.new().generate_random_bytes(8).hex_encode())
	DirAccess.make_dir_recursive_absolute(root_dir)
	var studio = Studio.instantiate()
	root.add_child(studio)
	var store := Store.new()
	studio.action = "standalone"
	studio._selected(root_dir.path_join("Ability Lab.mteproj"))
	var build := Build.new()
	var moves := Context.read_table("moves")
	moves.nudge.erase("contact")
	check(store._json(Context.table_path("moves"),moves),"Older move")
	check(build.compile_world() and build.buffer.data_array.decode_u32(0)==0x3645544d,"Legacy MTE6 world")
	studio._navigate("moves")
	await process_frame
	var db = studio.workspace
	check(not db.fields.inputs.Contact.button_pressed,"Older moves default to no contact")
	db.fields.inputs.Contact.button_pressed = true
	db._save()
	check(Context.read_table("moves").nudge.contact,"Save contact flag")
	studio._navigate("abilities")
	await process_frame
	var page = studio.workspace
	test_language(page.book)
	page._load("Canopy")
	page.controls["Advanced rules"].pressed.emit()
	var panel = page.advanced
	panel.controls.add.pressed.emit()
	choose(panel.controls.event,"encounter")
	check(panel.rules[0].effects==[["rate",50]] and not panel.controls.has("limit"),"Field-only defaults")
	choose(panel.controls.event,"fishing")
	check(panel.rules[0].effects==[["rate",200]] and not panel.controls.has("limit"),"Fishing-only bite rate")
	choose(panel.controls.event,"threshold")
	panel.controls.threshold.value = 45
	choose(panel.controls.limit,"battle")
	check(panel.rules[0].threshold==45 and panel.rules[0].limit=="battle","Edit threshold and limit")
	panel.controls.remove.pressed.emit()
	check(not page.dirty(),"Adding then removing a blank rule is reversible")
	choose(panel.controls.preset,"Static Charge")
	panel.controls.add.pressed.emit()
	check(page.row.rules[0].chance==30 and panel.rules[0].effects.size()==2,"Contact template")
	check(page.dirty() and not studio._can_leave(),"Unsaved rule guard")
	await process_frame
	await process_frame
	check(studio.body.get_combined_minimum_size().x<=1260 and studio.nav.get_parent().size.y<=720,"Fit rule controls")
	check(panel.get_combined_minimum_size().x<=page.form.size.x,"All fields fit the scroll pane")
	check(panel.controls.effects1_3.get_global_rect().end.x<=page.form.get_global_rect().end.x,"Stage input visible")
	panel.controls.chance.value = 100
	panel.controls.add_conditions.pressed.emit()
	choose(panel.controls.conditions1,"weather")
	choose(panel.controls.conditions1_1,"rain")
	panel.controls.effects1_3.value = 2
	choose(panel.controls.effects1_2,"atk")
	panel.controls.effects1_up.pressed.emit()
	check(panel.rules[0].effects[0]==["raise","self","atk",2],"Edit and reorder effects")
	panel.controls.copy.pressed.emit()
	panel.controls.up.pressed.emit()
	panel.controls.remove.pressed.emit()
	check(panel.rules.size()==1 and panel.rules[0].conditions==[["contact","yes"],["weather","rain"]],"Reorder/remove rules")
	panel.controls.add_effects.pressed.emit()
	panel.controls.effects2_remove.pressed.emit()
	check(panel.rules[0].effects.size()==2,"Add/remove action")
	choose(panel.controls.preset,"Rain Caller")
	panel.controls.add.pressed.emit()
	panel.controls.up.pressed.emit()
	page.controls["Rule script"].pressed.emit()
	var editor = page.advanced.editor
	var original: String = editor.text
	check(original.begins_with("on enter") and "do raise self atk 2" in original,"Generate editable script")
	editor.text = "on step 100 every all\ndo lower foe def 2"
	editor.text_changed.emit()
	check(not page._save() and page.dirty() and not studio._can_leave(),"Invalid script blocks saving and navigation")
	page.controls["Advanced rules"].pressed.emit()
	check(page.ability_view==2 and page.advanced.editor.text==editor.text,"Preserve invalid script for correction")
	page.revert.pressed.emit()
	check(not page.dirty() and page.advanced.editor.text.is_empty(),"Discard invalid script")
	page.advanced.editor.text = original
	page.advanced.editor.text_changed.emit()
	page.controls["Advanced rules"].pressed.emit()
	check(page.row.rules.size()==2,"Return to visual rules")
	page.controls.Name.text = "Storm Guard"
	page.controls.Name.text_changed.emit("Storm Guard")
	check(page._save(),page.info.text)
	page.copy.pressed.emit()
	page.advanced.controls.remove.pressed.emit()
	check(page.book.abilities.Canopy.rules.size()==2,"Copy has independent rules")
	page.revert.pressed.emit()
	page._load("Ripple")
	page.controls["Rule script"].pressed.emit()
	page.advanced.editor.text = Rules.PRESETS.Intimidate+"\n\non weather 100 entry all\nif weather rain\ndo terrain grassy\n\non incoming 100 every all\nif terrain grassy\ndo reduce 50\n\non map 100 every all\ndo pp 2"
	page.advanced.editor.text_changed.emit()
	page.controls.Name.text = "Wild Signal"
	page.controls.Name.text_changed.emit("Wild Signal")
	check(page._save(),page.info.text)
	var maps := Context.read_table("maps")
	maps.start.events = [{"kind":"trainer","id":"scout","name":"Scout","at":[12.5,10.5]}]
	check(store._json(Context.table_path("maps"),maps),"Place Scout")
	var species := Context.read_table("species")
	species.moss.base.hp = 200
	species.moss.base.def = 140
	check(store._json(Context.table_path("species"),species),"Practice target")
	var trainers := Context.read_table("trainers")
	trainers.scout.party[0].level = 6
	check(store._json(Context.table_path("trainers"),trainers),"Practice level")
	var book: Dictionary = Context.read_table("adventure").standalone.battle
	check(book.abilities.Canopy.rules.size()==2 and book.abilities.Ripple.rules.size()==4,"Both ability scripts saved")
	check(build.compile_world(),build.error)
	var data := build.buffer.data_array
	check(data.decode_u32(0)==0x3745544d,"MTE7 header")
	var args := OS.get_cmdline_user_args()
	var pack := args[1] if args.size()>1 else root_dir.path_join("rules.mtepack")
	check(store.pack(pack),store.error)
	studio.free()
	check(store.restore(pack,root_dir.path_join("reopened")),store.error)
	check(Context.read_table("adventure").standalone.battle==book,"Checkpoint restored")
	check(build.compile_world() and build.buffer.data_array==data,"Recompile after restore")
	if not args.is_empty(): check(build.build(args[0]),build.error)
	store._clean(root_dir)
	print("Advanced ability tests • failures = ",errors)
	quit(int(errors>0))
