extends SceneTree
## Optional integration test. Supply the original Omega Ruby Rev 2 and a new .3ds destination.
const Studio = preload("res://tests/studio_fixture.gd")
const Context = preload("res://mte/context.gd")
const Card = preload("res://mte/ctr_image.gd")
const Pokemon = preload("res://mte/pokemon_card.gd")

func _initialize() -> void:
	run.call_deferred()

func run() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size()!=2:
		quit(2)
		return
	var base := ProjectSettings.globalize_path("user://battle-"+Crypto.new().generate_random_bytes(8).hex_encode())
	DirAccess.make_dir_recursive_absolute(base)
	var studio = Studio.instantiate()
	root.add_child(studio)
	studio._show_page("card",true)
	var ui = studio.workspace
	ui.attach(args[0],base.path_join("Test"))
	while ui.busy(): await process_frame
	if not ui.source_path:
		printerr("FAIL ",ui.status.text)
		quit(1)
		return
	for page in ["abilities","natures","types","type_chart"]:
		studio._navigate(page)
		while ui.busy(): await process_frame
		await process_frame
		await process_frame
		if not ui.editor:
			printerr("FAIL ",ui.status.text)
			quit(1)
			return
		var panel = ui.editor
		assert(panel.page==page and not panel.add)
		assert(studio.body.get_combined_minimum_size().x<=1260 and studio.nav.get_parent().size.y<=720)
		match page:
			"abilities":
				assert(panel.book.abilities.size()==191 and panel.book.abilities["1"].name=="Stench")
				panel._load("67")
				panel.row.name = "Torrent Test"
				panel.row.description = "Stronger water moves\nwhen HP is low."
			"natures":
				assert(panel.book.natures.size()==25 and panel.row.name=="Hardy")
				panel.row.name = "Resolute"
				panel.row.up = "atk"
				panel.row.down = "spe"
			"types":
				assert(panel.book.types.size()==18 and panel.row.name=="Normal")
				panel.row.name = "Plain"
			"type_chart":
				panel.chart.select("normal","normal")
				panel.chart.set_multiplier(0.0)
				panel.chart.select("fire","grass")
				panel.chart.set_multiplier(0.5)
		assert(panel.dirty() and not studio._can_leave())
		assert(panel._save(),panel.info.text)
		print("Saved ",page,"   ",studio.body.size)
	studio._navigate("pokemon")
	ui.editor._load("258")
	assert(ui.editor.controls.Primary.text=="Torrent Test")
	assert(ui.editor.controls["Primary type"].get_item_text(0)=="Plain")
	studio._navigate("settings")
	var store = studio.store
	assert(store.pack(base.path_join("backup.mtepack")),store.error)
	assert(store.restore(base.path_join("backup.mtepack"),base.path_join("restore")),store.error)
	var plan := Context.read_table("cartridge")
	assert(plan.battle.size()==4)
	studio.free()
	var out := Card.new()
	if not out.build(args[0],args[1],plan,Callable(),Context.root):
		printerr("FAIL ",out.error)
		quit(1)
		return
	var test := Pokemon.new()
	assert(test.read(args[1],out._records)=="")
	assert(test.tables.abilities["67"]=="Torrent Test" and test.tables.types["0"]=="Plain")
	assert(test.tables.ability_text["67"]=="Stronger water moves\nwhen HP is low.")
	assert(test.tables.natures["0"]=="Resolute")
	assert(FileAccess.get_sha256(args[0])==plan.source_sha256)
	store._clean(base)
	print("Battle edits built and English tables verified. Original unchanged.")
	quit()
