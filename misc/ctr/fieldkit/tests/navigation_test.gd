extends SceneTree
## Exercise Studio's actual menu signals, including disabled and draft states.
## Optional arguments: original image, map checkpoint, empty output directory.
const Studio = preload("res://tests/studio_fixture.gd")
const Store = preload("res://mte/project_store.gd")
const Card = preload("res://mte/ctr_image.gd")
const Context = preload("res://mte/context.gd")
const HEADINGS := ["Project","World","Events","Database","Characters","Assets","Presentation","Game Settings","Playtest","Build"]
var studio
var nav
var store := Store.new()
var base := ""
var failed := 0
var checks := 0

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool, description: String) -> void:
	checks += 1
	if not ok:
		printerr("FAIL ",description,"   ",studio.status.text)
		failed += 1

func choose(command: String) -> void:
	var item: Dictionary = nav.entries[command]
	var menu: PopupMenu = item.menu
	check(not menu.is_item_disabled(item.index),"Enabled "+command)
	menu.id_pressed.emit(menu.get_item_id(item.index))

func blocked(command: String) -> void:
	var item: Dictionary = nav.entries[command]
	check(item.menu.is_item_disabled(item.index) and item.menu.get_item_tooltip(item.index)!="","Disabled "+command)
	var prior = studio.workspace
	item.menu.id_pressed.emit(item.index)
	check(studio.workspace==prior,"Blocked "+command)

func shortcut(key: Key) -> void:
	var event := InputEventKey.new()
	event.keycode = key
	event.ctrl_pressed = true
	event.pressed = true
	root.push_input(event)
	await process_frame
	event.pressed = false
	root.push_input(event)
	await process_frame

func layout(tool: String) -> void:
	await process_frame
	await process_frame
	check(studio.nav==nav and nav.is_visible_in_tree() and nav.groups.keys()==HEADINGS,"Fixed menu on "+tool)
	check(nav.active==tool,"Active tool "+tool+" got "+nav.active)
	check(nav.get_combined_minimum_size().x<=1280 and nav.groups.Build.get_global_rect().end.x<=1280,"Width on "+tool)
	check(studio.body.get_combined_minimum_size().x<=1260 and nav.get_parent().size.y<=720,"Workspace bounds "+tool)

func menu_input() -> void:
	for section in HEADINGS:
		var button: MenuButton = nav.groups[section]
		for down in [true,false]:
			var click := InputEventMouseButton.new()
			click.position = button.get_global_rect().get_center()
			click.global_position = click.position
			click.button_index = MOUSE_BUTTON_LEFT
			click.pressed = down
			root.push_input(click,true)
			await process_frame
		var popup := button.get_popup()
		check(popup.visible,"Mouse opens "+section)
		var end := popup.position+popup.size
		check(end.x<=1280 and end.y<=720,"Popup fits "+section)
		if section=="Project":
			popup.set_focused_item(nav.entries.open.index)
			var enter := InputEventKey.new()
			enter.keycode = KEY_ENTER
			enter.pressed = true
			root.push_input(enter)
			await process_frame
			check(studio.dialog.visible and studio.action=="open","Keyboard picks Open")
			studio.dialog.hide()
		popup.hide()
		await process_frame

func run() -> void:
	base = ProjectSettings.globalize_path("user://navigation-"+Crypto.new().generate_random_bytes(10).hex_encode())
	DirAccess.make_dir_recursive_absolute(base)
	studio = Studio.instantiate()
	root.add_child(studio)
	nav = studio.nav
	await layout("")
	print("Navigation dimensions ",nav.size," minimum ",nav.get_combined_minimum_size())
	await menu_input()
	blocked("save")
	blocked("pokemon")
	blocked("build")
	blocked("large_cia")
	blocked("memory")
	await shortcut(KEY_O)
	check(studio.dialog.visible and studio.action=="open","Open shortcut")
	studio.dialog.hide()
	choose("standalone")
	check(studio.dialog.visible and studio.action=="standalone","Choose new project")
	studio.dialog.hide()
	studio._selected(base.path_join("Headland.mteproj"))
	await layout("settings")
	blocked("link")
	blocked("sync")
	var settings = studio.workspace
	for command in ["hero","rival","cover","icon","models","tiles","art","start","title","intro","bag"]:
		choose(command)
		await process_frame
		check(nav.active==command and studio.workspace==settings,command+" shares the settings form")
		if command=="rival":
			check(settings._key()=="actor:rival","Rival artwork")
	settings.cfg.funds = 14
	choose("maps")
	choose("close")
	choose("build")
	choose("large_cia")
	choose("memory")
	check(not studio.large_job.is_started() and studio.workspace==settings and settings.dirty() and not studio.dialog.visible,"Dirty settings guard")
	await shortcut(KEY_S)
	check(not settings.dirty() and Context.read_table("adventure").funds==14,"Global save shortcut")
	if settings.dirty():
		settings._load_form()
	choose("maps")
	await layout("maps")
	var painter = studio.workspace
	painter._climate("weather",1)
	for command in ["events","talk","trainer","shop","heal","storage","pickup","warp","spawn","actors"]:
		choose(command)
		check(studio.workspace==painter and painter.event_mode and painter.doc.dirty(),"Keep map draft "+command)
		check(painter.board.code=={"events":"select","actors":"talk"}.get(command,command),"Event palette "+command)
	choose("maps")
	check(not painter.event_mode and painter.doc.dirty(),"Keep terrain draft")
	choose("pokemon")
	check(studio.workspace==painter,"Unsaved map guard")
	choose("save")
	check(not painter.doc.dirty(),"Map saved")
	choose("pokemon")
	await layout("pokemon")
	var pokemon = studio.workspace
	pokemon._load("moss")
	pokemon.controls.HP.value = 76
	choose("pokedex")
	choose("close")
	check(studio.workspace==pokemon and pokemon.dirty(),"Unsaved Pokémon guard")
	choose("save")
	choose("pokedex")
	await layout("pokedex")
	check(studio.workspace.key=="moss" and studio.workspace.dex,"Follow selected Pokémon")
	choose("pokemon")
	check(studio.workspace.row.base.hp==76,"Saved HP on return")
	for table in ["moves","items","trainers"]:
		choose(table)
		check(studio.workspace.tables[studio.workspace.table.selected]==table,"Selected "+table)
		await layout(table)
	choose("validate")
	check(studio.status.text.contains("validated"),"Validate via menu")
	choose("memory")
	check(nav.locked and not studio._can_leave(),"Measuring protects project")
	while studio.large_job.is_started(): await process_frame
	var monitor = studio.get_node_or_null("MemoryMonitor")
	check(not nav.locked and monitor!=null,"Monitor opens without a build")
	if monitor:
		await process_frame
		var report: Dictionary = monitor.report
		var total := 0
		for bytes in report.resident.values(): total += bytes
		check(total==report.bytes and total>0 and report.limit==20<<20,"Resident breakdown")
		check(report.pages+report.scenery+report.actors+report.motion+report.partners+report.title==report.data,"Stream breakdown")
		check(monitor.tabs.get_tab_count()==3 and monitor.maps.get_root().get_child_count()==Context.read_table("maps").size(),"Map breakdown")
		check(studio.last_build.is_empty() and not nav.available("output"),"Measuring never publishes a build")
		monitor.queue_free()
		await process_frame
	choose("large_cia")
	check(studio.dialog.visible and studio.dialog.current_file.ends_with("-large.cia"),"Large standalone target")
	studio.dialog.hide()
	if OS.has_environment("MTE_CTR_HOME"):
		var big := base.path_join("Headland-large.cia")
		studio._selected(big)
		check(nav.locked and not studio._can_leave(),"Large build guards project")
		while studio.large_job.is_started(): await process_frame
		check(not nav.locked and studio.last_build==big and FileAccess.file_exists(big),"Large CIA through menu")
	choose("build")
	check(studio.dialog.visible and studio.dialog.current_file.ends_with(".cia"),"CIA target")
	studio.dialog.hide()
	var args := OS.get_cmdline_user_args()
	check(args.size() in [0,3],"Expected optional image, checkpoint and output directory")
	if args.size()==3 or OS.has_environment("MTE_CTR_HOME"):
		var image: String = (args[2] if args.size()==3 else base).path_join("Headland.cia")
		studio._selected(image)
		while studio.large_job.is_started(): await process_frame
		check(FileAccess.file_exists(image) and nav.available("output"),"Build CIA through menu")
	choose("close")
	await layout("")
	check(Context.root.is_empty() and studio.last_build.is_empty(),"Close session")
	var draft := {"version":1,"product":Card.PRODUCT,"source_sha256":"a".repeat(64),"english_title":"","species":{}}
	check(store.create_card(base.path_join("Cove"),draft),"Create cartridge project")
	studio._opened_project("")
	await layout("settings")
	for command in ["pokemon","pokedex","maps","motion","build","large_cia","memory","output"]:
		blocked(command)
	choose("link")
	check(studio.workspace.dialog.visible,"Select source")
	studio.workspace.dialog.hide()
	studio.workspace.attach(base.path_join("missing.3ds"))
	check(nav.locked,"Lock during link")
	blocked("close")
	while studio.workspace.busy(): await process_frame
	check(not nav.locked and not nav.linked and nav.available("link"),"Failed link unlocks data-safe actions")
	if args.size()==3:
		await cartridge(args)
	choose("close")
	check(store.create(base.path_join("Legacy"),"Legacy"),"Legacy project")
	studio._opened_project("")
	choose("icon")
	choose("intro")
	check(studio.workspace.tab==2,"Legacy presentation")
	blocked("build")
	blocked("large_cia")
	blocked("memory")
	choose("close")
	studio.free()
	store._clean(base)
	print("Permanent navigation • ",checks," checks • failures = ",failed)
	quit(int(failed>0))

func cartridge(args: PackedStringArray) -> void:
	check(store.restore(args[1],base.path_join("Cartridge")),"Restore real checkpoint")
	studio._opened_project("")
	var card = studio.workspace
	choose("link")
	card.dialog.hide()
	card._chosen(args[0])
	while card.busy(): await process_frame
	check(nav.linked and not nav.locked,"Linked")
	check(nav.available("motion"),"Animations enabled with a linked image")
	if not nav.linked:
		return
	for command in ["moves","trainers","items","hero","check"]:
		blocked(command)
	choose("pokemon")
	while card.busy(): await process_frame
	await layout("pokemon")
	card.editor._load("133")
	card.editor.controls.HP.value = 64
	choose("pokedex")
	check(not card.editor.dex and card.dirty(),"Unsaved card guard")
	choose("save")
	choose("pokedex")
	await layout("pokedex")
	check(card.editor.dex and card.editor.key=="133","Cartridge Pokédex selection")
	choose("maps")
	while card.busy(): await process_frame
	await layout("maps")
	check(card.maps.visible and card.maps.zones.size()>=536,"Real map browser")
	for command in ["talk","actors","models","warp","encounters","events","tiles"]:
		choose(command)
		check(card.maps.command==command and card.maps.visible,"Map route "+command)
	choose("pokemon")
	await layout("pokemon")
	check(card.editor.key=="133" and card.editor.row.base.hp==64,"Keep linked cartridge and edits")
	choose("build")
	check(card.dialog.visible and card.dialog.current_file.ends_with(".3ds"),"Cartridge target")
	card.dialog.hide()
	var dest := args[2].path_join("Headland.3ds")
	card._chosen(dest)
	check(nav.locked,"Build protects source")
	while card.busy(): await process_frame
	check(not nav.locked and nav.available("output") and studio.last_build==dest,"Build 3DS through menu")
	var verify := Card.new()
	check(not verify.inspect(dest).is_empty() and verify.stats(133)[0]==64,"Built HP edit")
