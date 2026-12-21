extends SceneTree
## Normal CI uses invalid files and local projects. Optional private test:
## -- RUBY_REV_2.3ds ULTRA_SUN.3ds [build]
const Studio = preload("res://mte/studio.tscn")
const Context = preload("res://mte/context.gd")
const Store = preload("res://mte/project_store.gd")
const Backup = preload("res://mte/asset_backup.gd")
const Card = preload("res://mte/ctr_image.gd")
var store := Store.new()
var studio
var base := ""
var bad := ""
var failed := 0
var checks := 0

func _initialize():
	run.call_deferred()

func check(ok: bool, why: String) -> bool:
	checks += 1
	if not ok:
		printerr("FAIL ",why,"  ",studio.status.text if is_instance_valid(studio) else store.error)
		failed += 1
	return ok

func choose(path: String) -> void:
	studio.action = "source"
	await studio._selected(path)
	await process_frame
	await process_frame

func run():
	base = ProjectSettings.globalize_path("user://rom-"+Crypto.new().generate_random_bytes(10).hex_encode())
	DirAccess.make_dir_recursive_absolute(base)
	bad = base.path_join("Ultra Sun.3ds")
	store._write(bad,"This is not a ROM.".to_utf8_buffer())
	var existing := base.path_join("Legacy")
	check(store.create_independent(existing,"Legacy"),"old project")
	studio = Studio.instantiate()
	root.add_child(studio)
	await process_frame
	check(Context.root.is_empty() and studio.workspace==null,"stale context cannot skip the launcher")
	check(not store.activate(existing.path_join(Store.MANIFEST)) and Context.root.is_empty(),"no activation before verification")
	var key := InputEventKey.new()
	key.ctrl_pressed = true
	key.keycode = KEY_O
	key.pressed = true
	root.push_input(key)
	await process_frame
	check(not studio.dialog.visible,"block Ctrl+O before verification")
	for action in ["standalone","card_folder","open","restore","destination"]:
		studio.action = action
		studio._selected(base.path_join("Unverified.mteproj"))
		check(not studio.workspace and not studio.dialog.visible and not DirAccess.dir_exists_absolute(base.path_join("Unverified")),"block "+action)
	await choose(bad)
	check(not studio.rom.valid() and studio.status.text.contains("complete"),"misleading filename fails")
	check(not studio.nav.groups.Project.visible and not studio.workspace,"failed image keeps gate closed")
	var args := OS.get_cmdline_user_args()
	if args.size()>=2:
		await exercise(args[0],false,args.size()>2)
		if not failed: await exercise(args[1],true,args.size()>2)
	studio.free()
	Context.root = ""
	Context.project_id = ""
	store._clean(base)
	print("ROM launcher • ",checks," checks • failures = ",failed)
	quit(int(failed>0))

func exercise(path: String, sun: bool, build: bool):
	var name := "Sun" if sun else "Ruby"
	var product := Card.Sun.PRODUCT if sun else Card.PRODUCT
	await choose(path)
	if not check(studio.rom.valid() and studio.rom.plan.product==product and studio.workspace==null,"detected "+name): return
	check(studio.body.get_child(0).game==studio.rom.title(),"game strip matches source")
	if sun:
		var ruby := base.path_join("Ruby")
		check(not store.activate(ruby.path_join(Store.MANIFEST)) and Context.root.is_empty(),"reject other standalone")
		check(not store.activate(base.path_join("Legacy/project.mteproj")),"legacy MTE-OR uses Gen 6")
		check(not store.restore(ruby+".mtepack",base.path_join("Wrong")) and not DirAccess.dir_exists_absolute(base.path_join("Wrong")),"reject other checkpoint before publishing")
		var archive := base.path_join("Assets")
		var restore := Backup.new()
		check(restore.unpack(archive.path_join(DirAccess.get_files_at(archive)[0]),base.path_join("WrongAssets")),"stage other backup")
		check(not restore.finish_restore() and not DirAccess.dir_exists_absolute(base.path_join("WrongAssets")),"reject other backup")
		check(not store.activate(base.path_join("RubyHack/project.mteproj")) and Context.root.is_empty(),"reject other hack")
	else:
		check(store.activate(base.path_join("Legacy/project.mteproj")),"open old MTE-OR project")
		studio._opened_project("")
		check(studio.active_page=="standalone" and studio.nav.target.text.contains("Ruby"),"legacy project uses Ruby")
		studio._navigate("close")
	studio.action = "standalone"
	var dest := base.path_join(name)
	var start := Time.get_ticks_msec()
	studio._selected(dest+".mteproj")
	if not check(studio.active_page=="standalone","new standalone "+name): return
	var cfg := Context.read_table("adventure")
	var moves := Context.read_table("moves")
	print(name," standalone creation ",Time.get_ticks_msec()-start," ms, ",moves.size()," moves including samples")
	check(cfg.standalone.base_product==product and cfg.standalone.battle_generation==(7 if sun else 6),"game profile in settings")
	check(moves.size()==(730 if sun else 623) and moves.has("move_001"),"import ROM move archive")
	var items := Context.read_table("items")
	check(items.has("signature_794")==sun and items.has("crystal_normal")==sun,"Select crystals by game")
	if sun:
		check(moves.move_150.get("z_bonus")==3 and moves.move_182.get("z_bonus")==26,"Status bonuses from the card")
		check(not moves.move_702.has("z_bonus") and moves.move_702.routine==413,"Exclusive status move profile")
		var card := Card.new()
		check(card._scan(FileAccess.open(path,FileAccess.READ)),"Read the Sun reference")
		var ref := preload("res://mte/pokemon_editor.gd").reference_row(card,25,true)
		check(ref.get("z_signature")=="794","Read the species, crystal and move pair")
	if sun: check(cfg.standalone.get("ultra_terrain",false) and cfg.standalone.assets.size()==11,"Ultra Sun field and battle brushes")
	check(studio.workspace.fields.battle_generation is Label and studio.nav.target.text.contains(".cia"),"read-only base and CIA target")
	var invalid := cfg.duplicate(true)
	invalid.standalone.battle_generation = 6 if sun else 7
	check(not store.save_independent(invalid,cfg),"block incompatible rules")
	check(not FileAccess.get_file_as_string(Context.table_path("adventure")).contains(path),"no source path in project")
	check(store.pack(dest+".mtepack"),"standalone checkpoint")
	if not sun: check(Backup.new().export_set(base.path_join("Assets")),"asset backup")
	if build:
		for kind in ["build","large_cia"]:
			var out: String = dest+"-"+kind+".cia"
			studio.action = kind
			studio._selected(out)
			while studio.large_job.is_started(): await process_frame
			check(studio.last_build==out and FileAccess.file_exists(out),"build "+name+" "+kind)
	var first = studio.workspace
	studio.workspace.cfg.funds = 8
	studio._navigate("source")
	check(not studio.dialog.visible and studio.workspace==first,"dirty project blocks ROM change")
	studio.workspace._load_form()
	await choose(bad)
	check(studio.workspace==first and Context.root==dest and studio.rom.plan.product==product,"invalid replacement preserves project")
	if sun:
		studio._offer_open(base.path_join("Ruby/project.mteproj"))
		studio.open_project._plain()
		check(studio.open_project.visible and studio.open_project.note.text.contains("Omega Ruby") and studio.workspace==first and Context.root==dest,"wrong project retains active editor")
		studio.open_project.hide()
	studio._navigate("close")
	studio.action = "card_folder"
	studio._selected(dest+"Hack.mteproj")
	if not check(studio.active_page=="card" and studio.nav.linked,"new ROM hack "+name): return
	check(studio.workspace.source_path==path and studio.workspace.card==studio.rom.card and studio.nav.target.text.contains(".3ds"),"reuse verification and show .3ds")
	check(studio.nav.available("maps")!=sun,"game-specific map tools")
	var forged: Dictionary = studio.rom.plan.duplicate(true)
	forged.source_sha256 = "a".repeat(64)
	check(not store.create_card(dest+"Other",forged) and Context.root==dest+"Hack","reject different fingerprint")
	check(store.pack(dest+"Hack.mtepack"),"ROM hack checkpoint")
	studio._navigate("close")
	studio.restore_path = dest+"Hack.mtepack"
	studio.action = "destination"
	studio._selected(dest+"Copy.mteproj")
	check(studio.nav.linked and studio.workspace.card==studio.rom.card,"automatic relink on restore")
	studio._navigate("close")
