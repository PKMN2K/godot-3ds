extends SceneTree
## Run with an optional empty output directory to build a two-map test game.
const Studio = preload("res://tests/studio_fixture.gd")
const Context = preload("res://mte/context.gd")
const Build = preload("res://mte/independent_build.gd")
const Z = preload("res://mte/zone_data.gd")
const Brush = preload("res://addons/map_painter/brush.gd")
var failures := 0

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool, description: String) -> void:
	if not ok:
		printerr("FAIL ",description)
		failures += 1

func verify_pools(zone: Dictionary) -> void:
	var dialog = preload("res://addons/map_painter/placements.gd").new()
	root.add_child(dialog)
	var rows := []
	for index in 12:
		rows.append({"id":"dew","weight":7,"levels":[3,5]})
	for index in 3:
		rows.append({"id":"moss","weight":7,"levels":[2,3],"formation":"horde"})
	for index in 5:
		rows.append({"method":"surf","id":"dew","weight":7,"levels":[4,6]})
	for index in 3:
		rows.append({"method":"fish","id":"moss","weight":7,"levels":[1,3]})
	rows.append({"method":"super_rod","id":"dew","weight":7,"levels":[5,7]})
	var sample := zone.duplicate(true)
	sample.encounters=rows
	sample.world={"adaptive":true,"horde_rate":10}
	dialog.encounters({"pool":sample},"pool")
	dialog._apply_weights()
	var ui: Array=dialog._rows
	check(ui[0].chance.text=="9.0%" and ui[11].chance.text=="0.9%","Land slot weights after horde split")
	check(ui[12].chance.text=="6.0%" and ui[14].chance.text=="0.5%","Horde slots")
	check(ui[15].chance.text=="50.0%" and ui[19].chance.text=="1.0%","Surf slots")
	check(ui[20].chance.text=="60.0%" and ui[22].chance.text=="5.0%","Old Rod slots")
	check(ui[23].weight.value==7 and ui[23].chance.text=="100.0%","Preserve incomplete tables")
	sample.world.horde_rate=0
	dialog._chances()
	check(ui[12].chance.text=="0.0%" and ui[0].chance.text=="10.0%","Disable mixed hordes")
	sample.world.adaptive=false
	dialog._chances()
	check(ui[0].chance.text=="5.0%" and ui[12].chance.text=="30.0%","Legacy shared pool")
	check(rows[0].weight==7,"Draft weights only until applied")
	dialog._dialog.hide()
	dialog.queue_free()

func run() -> void:
	var base := ProjectSettings.globalize_path("user://zones "+Crypto.new().generate_random_bytes(8).hex_encode())
	DirAccess.make_dir_recursive_absolute(base)
	var studio = Studio.instantiate()
	root.add_child(studio)
	studio.action = "standalone"
	studio._selected(base.path_join("Cedar Valley.mteproj"))
	studio._navigate("zones")
	var panel = studio.zones
	check(is_instance_valid(panel) and panel.current=="start","Zone Manager "+studio.status.text)
	studio._navigate("new_map")
	panel.fields.name.text = "Cedar Hall"
	panel.fields.width.value = 14
	panel.fields.height.value = 14
	panel.fields.indoor.button_pressed = true
	panel.fields.link.button_pressed = true
	panel.fields.ay.value = 8
	panel.fields.bx.value = 7
	panel.fields.by.value = 5
	studio._navigate("build")
	check(studio.zones==panel and panel.dirty and not studio.dialog.visible,"Protect changes")
	studio._navigate("save")
	check(panel.current!="start" and panel.page=="properties","Create and connect "+panel.info.text)
	var hall: String = panel.current
	var maps := Context.read_table("maps")
	check(maps.size()==2 and maps.start.events[0].map==hall and maps[hall].events[0].map=="start","Paired doors")
	var before := maps.duplicate(true)
	check(Z.connect_pair(maps,"start",Vector2i(2,3),hall,Vector2i(7,5))!="" and maps==before,"Reject half link")
	check(Z.connect_pair(maps,"start",Vector2i(1,17),hall,Vector2i(3,3))!="" and maps==before,"Require clear return space")
	check(Z.validate({"camera":4},maps)!="" and Z.validate({"landing":4},maps)!="" and Z.validate({"rate":101},maps)!="","Check options")
	verify_pools(maps.start)
	check(Z.encounter_word(Z.properties({"world":{"rate":26}},0))==26,"Fixed rates in existing maps")
	check(Z.encounter_word(Z.properties(maps.start,0))==(138 | (2<<11) | (4<<14)),"New project step pacing")
	check(Z.validate({"adaptive":1},maps)!="" and Z.validate({"horde_rate":101},maps)!="","Reject bad encounter mode and split")
	for k in ["grass_curve","cave_curve","surf_curve"]:
		check(Z.validate({k:5},maps)!="" and Z.validate({k:-1},maps)!="","Reject out-of-range curve")
	check(panel.fields.adaptive.button_pressed and not panel.fields.rate.get_parent().visible,"New map step pacing")
	panel.fields.adaptive.button_pressed=false
	check(panel.fields.rate.get_parent().visible and not panel.fields.horde_rate.get_parent().visible,"Fixed mode")
	panel.fields.entry.select(3)
	panel.save()
	check(panel.info.text.contains("message"),"Require entry text")
	panel.fields.entry_text.text = "Welcome to Cedar Hall!"
	panel.fields.exit.select(1)
	panel.fields.exit_text.text = "See you soon!"
	panel.fields.fly.button_pressed = true
	panel.fields.escape.button_pressed = true
	panel.fields.camera.select(1)
	panel.fields.landmark.select(2)
	panel.fields.rate.value = 42
	panel.save()
	check(not panel.dirty,"Save properties "+panel.info.text)
	studio._navigate("atlas")
	panel.fields.x.value = 74
	panel.fields.y.value = 68
	await process_frame
	panel.save()
	panel._follow("start")
	studio._navigate("properties")
	panel.fields.grass_curve.select(3)
	panel.fields.horde_rate.value=25
	panel.fields.weather.select(1)
	panel.fields.landing.button_pressed = true
	panel.fields.group.text = "Cedar Valley"
	panel.fields.x.value = 19
	panel.fields.y.value = 27
	panel.save()
	await process_frame
	await process_frame
	check(panel.size.x<=1280 and panel.size.y<=620,"Workspace fit "+str(panel.size))
	studio._navigate("maps")
	await process_frame
	var painter = studio.workspace
	check(painter.board.id=="start","Open selected terrain")
	var map: Dictionary = painter.board.map
	painter.doc.begin("start")
	map.encounters = [{"id":"moss","weight":100,"levels":[2,4]}]
	for i in [1,3,5,7,9,11,13,15,17,19,21,23]:
		for y in [0,16]:
			Brush.rectangle(map,"detail",Vector2i(i,y),Vector2i(i,y),"t")
	Brush.rectangle(map,"ground",Vector2i(0,7),Vector2i(23,9),"p")
	Brush.rectangle(map,"ground",Vector2i(4,0),Vector2i(6,17),"w")
	Brush.rectangle(map,"ground",Vector2i(4,7),Vector2i(6,9),"b")
	Brush.rectangle(map,"detail",Vector2i(15,3),Vector2i(20,5),"x")
	Brush.rectangle(map,"detail",Vector2i(13,11),Vector2i(19,13),"h")
	for code in Brush.TRAVEL:
		check(painter.tiles.has(code),"Standalone terrain palette includes "+code)
	Brush.line(map,"detail",Vector2i(4,7),Vector2i(6,7),"-",1)
	Brush.line(map,"detail",Vector2i(10,3),Vector2i(10,6),"^",1)
	painter.doc.finish()
	painter._preview()
	await process_frame
	await process_frame
	var preview = painter.preview
	check(preview.tile_count==432 and preview.groups.b.size()==9 and preview.groups.door.size()==1 and preview.groups.crown.size()==24,"3D unsaved tiles and events")
	check(preview.groups.beam.size()==3 and preview.groups.mud.size()==4 and preview.groups.arrow.size()==20,"3D rails, slopes and uphill arrows")
	check(preview.camera.size>3 and painter.doc.dirty(),"Preview stays read only")
	preview.queue_free()
	await process_frame
	check(painter.doc.validate()=="",painter.doc.validate())
	painter._save()
	studio._navigate("zones")
	panel = studio.zones
	check(panel.rows.start.grass_curve==3 and panel.rows.start.horde_rate==25,"Store per-habitat settings")
	check(not panel.rows[hall].adaptive and panel.rows[hall].rate==42,"Save fixed rate")
	check(panel.rows.size()==2 and panel.rows[hall].indoor and panel.rows[hall].x==74 and panel.rows[hall].landmark==2 and panel.rows[hall].entry==3,"Saved properties")
	studio._navigate("connections")
	panel.fields.ax.value = 9
	panel.fields.ay.value = 13
	panel.fields.bx.value = 4
	panel.fields.by.value = 9
	panel.save()
	check(Context.read_table("maps").start.events.size()==2,"Connect existing maps "+panel.info.text)
	var args := OS.get_cmdline_user_args()
	if args.size():
		var build := Build.new()
		check(build.build(args[0].path_join("world.cia")),build.error)
	studio.free()
	await process_frame
	print("World tools and painter 3D preview failures = ",failures)
	quit(1 if failures else 0)
