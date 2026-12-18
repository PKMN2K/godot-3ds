extends SceneTree
## Run in the editor build of Godot with an original, a map-only checkpoint and optionally a new output path.
const Card = preload("res://mte/ctr_image.gd")
const Pokemon = preload("res://mte/pokemon_card.gd")
const Studio = preload("res://mte/studio.tscn")
const Context = preload("res://mte/context.gd")
const Store = preload("res://mte/project_store.gd")
var store := Store.new()
var studio
var args = OS.get_cmdline_user_args()
func _initialize(): go.call_deferred()
func go():
	if args.size() < 2 or args.size() > 3:
		printerr("Usage -- original.3ds map-only.mtepack [new-output.3ds]")
		quit(2)
		return
	var source = args[0]
	var base = ProjectSettings.globalize_path("user://native-"+Crypto.new().generate_random_bytes(10).hex_encode())
	DirAccess.make_dir_recursive_absolute(base)
	if not store.restore(args[1],base.path_join("map")):
		print("FAIL ",store.error)
		quit(1)
		return
	studio = Studio.instantiate()
	root.add_child(studio)
	studio._show_page("card")
	var ui = studio.workspace
	ui.attach(source)
	while ui.busy(): await process_frame
	if not ui.options.visible:
		print("FAIL ", ui.status.text)
		quit(1)
		return
	ui.open_entries(false)
	while ui.busy(): await process_frame
	if not ui.editor:
		print("FAIL ", ui.status.text)
		quit(1)
		return
	var page = ui.editor
	var data = ui.catalog
	page.search.text = "#133"
	page.search.text_changed.emit("#133")
	assert(page.menu.item_count==1 and page.menu.get_item_metadata(0)=="133")
	page.search.text = "Eev"
	page.search.text_changed.emit("Eev")
	assert(page.menu.item_count==1)
	page._choose(0)
	assert(page.key=="133" and page.row.evolutions.size()==8)
	for i in 7:
		page._show_tab(i)
		await process_frame
		await process_frame
		print("Native tab ",i," full min ",studio.body.get_combined_minimum_size()," content ",page.content.get_combined_minimum_size()," space ",page.pane.size)
		assert(studio.body.get_combined_minimum_size().x<=1280 and page.content.get_combined_minimum_size().x<=page.pane.size.x)
	page._load("258")
	page._show_tab(6)
	page._change_method(page.row.evolutions[0],48)
	page.row.evolutions[0][1] = [0,"",1,[[49,0],[50,0]]]
	page.row.evolutions[0][2] = "260" # Bypass the middle stage so the new path is unmistakable in-game.
	assert(page._save(),page.info.text)
	page._load("383")
	page.row.evolutions = [[47,"109","384"]]
	assert(page._save(),page.info.text)
	page._load("815")
	page._show_tab(5)
	await process_frame
	page._load("1")
	page._show_tab(0)
	page.controls.HP.value = 66
	page.controls.Primary.pressed.emit()
	page.query.text_changed.emit("Stench")
	page._accept_choice()
	assert(page.row.ability=="1")
	page.row.name="Sprout"
	page.row.types=["fire","steel"]
	page.row.ability2="2"
	page.row.hidden="3"
	page.row.wild[0]="100"
	page.row.learn.append([99,"1"])
	page.row.egg.append("2")
	page.row.ev.spa=3
	page.row.evolutions[0][1]=19
	page.row.evolutions.append([8,"83","3"])
	page.row.tm=[1,3,99]
	page.row.hm=[6]
	page.row.tutor=[0,8,37,56,70]
	assert(page.dirty() and not studio._can_leave())
	assert(page._save(),page.info.text)
	page._close()
	await process_frame
	ui.open_entries(true)
	page = ui.editor
	await process_frame
	await process_frame
	print("Pokédex ",page.pane.size," ",page.content.get_combined_minimum_size())
	page.row.entry="Test entry.\nTwo lines."
	page.row.category="Sprout Pokémon"
	page.controls["Height (cm)"].value=83
	page.controls["Weight (kg)"].value=12.3
	assert(page.row.weight==123)
	page.row.color=4
	assert(page._save(),page.info.text)
	page._close()
	await process_frame
	ui.open_entries(false)
	page = ui.editor
	assert(page.row.base.hp==66 and page.row.ability=="1" and page.row.name=="Sprout")
	page._show_tab(3)
	assert(page.controls["TM02   Dragon Claw"].button_pressed)
	page._show_tab(0)
	page.controls.HP.value=67
	assert(page._save(),page.info.text)
	page._close()
	assert(store.pack(base.path_join("test.mtepack")),store.error)
	assert(store.restore(base.path_join("test.mtepack"),base.path_join("recovery")),store.error)
	var plan = Context.read_table("cartridge")
	assert(plan.pokemon["1"].base.hp==67 and plan.pokedex["1"].height==83)
	print("Saved, closed and reopened successfully.")
	studio.free()
	if args.size()==3:
		var dest = args[2]
		var build=Card.new()
		if not build.build(source,dest,plan,Callable(),Context.root):
			print("FAIL ",build.error)
			quit(1)
			return
		var test=Card.new()
		var updated = Pokemon.new()
		assert(not test.inspect(dest).is_empty(),test.error)
		var issue = updated.read(dest,test._records)
		assert(issue=="",issue)
		for id in data.species:
			var expected = data.record(id,false,plan)
			expected.evolutions = Pokemon.Rules.native_paths(expected.evolutions)
			assert(expected==updated.original(id,false),"Species "+id)
			if int(id)<=721:
				assert(data.record(id,true,plan)==updated.original(id,true),"Pokédex "+id)
		print("Checked all Pokémon records after combined map and Pokémon rebuild.")
	store._clean(base)
	quit(0)
