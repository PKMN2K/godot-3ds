extends SceneTree
## Authoring and compiler checks only. Optional argument writes a fixture for
## mapwork/tests/RoomTest.java. No cartridge resources or game art are used.
const Plan = preload("res://addons/map_painter/room_plan.gd")
const Bake = preload("res://addons/map_painter/room_bake.gd")
const Editor = preload("res://addons/map_painter/room_editor.gd")
const Z = preload("res://mte/zone_data.gd")
const Store = preload("res://mte/project_store.gd")
const Context = preload("res://mte/context.gd")
const Build = preload("res://mte/independent_build.gd")
const Zones = preload("res://mte/zone_manager.gd")
const Doc = preload("res://addons/map_painter/document.gd")
var failures := 0

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool, message: String) -> void:
	if not ok:
		printerr("FAIL ",message)
		failures += 1

static func example(dims: Vector2i, kind: int) -> Dictionary:
	var plan := Plan.make(dims,kind)
	for y in range(4,13):
		for x in range(4,17):
			Plan.stroke(plan,Vector2i(x,y),"o" if kind==1 else "c")
	if kind==1:
		Plan.stroke(plan,Vector2i(5,3),"a")
		Plan.stroke(plan,Vector2i(5,3),"Window")
		Plan.stroke(plan,Vector2i(5,5),"Desk",1,-2,1)
		Plan.stroke(plan,Vector2i(13,8),"Lamp")
		Plan.stroke(plan,Vector2i(7,6),"u")
		Plan.stroke(plan,Vector2i(12,6),"u")
		Plan.stroke(plan,Vector2i(10,4),"#")
		Plan.stroke(plan,Vector2i(10,5),"#")
		Plan.stroke(plan,Vector2i(10,6),"g")
	else:
		Plan.stroke(plan,Vector2i(7,6),"v")
		Plan.stroke(plan,Vector2i(13,5),"l")
		Plan.stroke(plan,Vector2i(9,6),"Crystal")
		for x in range(4,17): Plan.stroke(plan,Vector2i(x,10),"b" if x==6 else "w")
		for y in range(12,16): Plan.stroke(plan,Vector2i(11,y),"d")
	return plan

func exercise_mesh() -> void:
	var bake := Bake.new()
	for group in Plan.COLLECTIONS.values():
		for item in group:
			for turn in 4:
				var key := bake.mesh.module("p" if item in Plan.MOUNTS else "*",false,3,[item,turn,-2,2])
				var entry: Dictionary = bake.mesh.entries[key]
				check(entry.faces.size()>0 and entry.faces.size()%16==0,key+" geometry")
				for i in entry.faces.size():
					var v: float = entry.faces[i]
					var limit := 24.0 if i%16 in [1,6,11] else 1.0
					if v<-.001 or v>limit+.001 or not is_finite(v):
						check(false,key+" coordinate "+str(i)+" = "+str(v))
						break

func exercise_native(folder: String) -> void:
	for sub in ["layouts","MapWork"]: DirAccess.make_dir_recursive_absolute(folder.path_join(sub))
	for i in [1,2]:
		var dims := Vector2i(80,40) if i==2 else Vector2i(40,40)
		var plan := example(dims,i)
		if i==2:
			for x in range(16,44): Plan.stroke(plan,Vector2i(x,6),"d")
		var id := str(i)
		check(not Bake.save_plan(folder,id,plan),"Write native plan")
		var restored := Bake.read_plan(folder,id,dims,i)
		check(Plan.validate(restored,dims)=="","Read native plan")
		var bake := Bake.new()
		check(not bake.stage(folder,id,restored,dims),"Write native packet")
		check(bake.mesh.entries.keys().any(func(key): return " low" in key),"Foreground cutaway")

func exercise_ui(row: Dictionary) -> void:
	var window := Editor.new()
	root.add_child(window)
	var applied := []
	window.open(row,row.rooms,func(plan,_compile): applied.append(plan); return "")
	await process_frame
	for i in window.category.item_count:
		window.category.select(i)
		window._category(i)
		check(window.palette.item_count>0,"Empty palette")
	window.category.select(0)
	window._category(0)
	window._setting(3,"ambient")
	window._history(window.back,window.forward)
	check(window.plan.ambient==2,"Undo lighting")
	window._history(window.forward,window.back)
	check(window.plan.ambient==3,"Redo lighting")
	window.shape.select(1)
	var down := InputEventMouseButton.new()
	down.button_index = MOUSE_BUTTON_LEFT
	down.position = window._box(Vector2i(1,1)).get_center()
	down.pressed = true
	window._input_board(down)
	var move := InputEventMouseMotion.new()
	move.position = window._box(Vector2i(3,2)).get_center()
	window._input_board(move)
	down.pressed = false
	window._input_board(down)
	check(window.plan.tiles[2][3]=="o","Rectangle input")
	window._history(window.back,window.forward)
	check(window.plan.tiles[2][3]==".","Undo whole rectangle")
	window._save(false)
	check(applied.size()==1 and row.rooms.ambient==2,"Apply a private draft")
	await process_frame

func run() -> void:
	var base := ProjectSettings.globalize_path("user://rooms-"+Crypto.new().generate_random_bytes(8).hex_encode())
	var store := Store.new()
	check(store.create_independent(base,"Rooms"),store.error)
	var doc := Doc.new(Context.table_path("maps"))
	check(not doc.load_maps(),"Open standalone project")
	var row: Dictionary = doc.maps.start
	Z.set_environment(row,1)
	var dims := Z.Brush.bounds(row).size
	row.rooms = example(dims,1)
	var cave := Z.create(doc.maps,"Tunnel",dims.x,dims.y,"Town",false,2)
	doc.maps[cave].rooms = example(dims,2)
	check(doc.maps[cave].world.surf and doc.maps[cave].world.escape and doc.maps[cave].world.battle==2,"Cave defaults")
	check(Plan.surface(row.rooms,Vector2i(3,3))=="p","Automatic corners")
	check(Plan.surface(row.rooms,Vector2i(5,3))=="a","Independent wallpaper")
	check(Plan.stroke(row.rooms,Vector2i(4,5),"Shelf")!="","Mount must snap to wall")
	check(not Doc.free_at(row,Vector2(5.5,5.5)) and Doc.free_at(row,Vector2(10.5,6.5)),"Furniture and doorway")
	check(not Doc.free_at(doc.maps[cave],Vector2(5.5,10.5)) and Doc.free_at(doc.maps[cave],Vector2(6.5,10.5)),"Cave water and bridge")
	var empty := Plan.snapshot(row.rooms,Rect2i(3,3,14,11),false)
	check(empty.items.is_empty(),"Unfurnished template")
	var copy := Plan.snapshot(row.rooms,Rect2i(3,3,15,11),true)
	var other := Plan.make(dims,1)
	check(Plan.stamp(other,copy,Vector2i(1,1))=="" and Plan.solid(other,Vector2i(3,3)),"Furnished template")
	check(not Plan.stamp(other,copy,dims).is_empty(),"Reject clipped stamp")
	var bad: Dictionary = row.rooms.duplicate(true)
	bad.items["0"] = ["Unknown",0,0,0]
	check(Plan.validate(bad,dims)!="","Reject unknown assets")
	check(Bake.illumination(row.rooms).get(Vector2i(13,9))==3,"Local lighting")
	check(doc.save()=="","Save room layers")
	var manager := Zones.new()
	root.add_child(manager)
	check(not manager.open([],"start","connections",false),"Open floor manager")
	manager._match_stairs()
	check(manager.fields.ax.value==7 and manager.fields.by.value==6,"Find opposite stairs")
	manager.save()
	check(not manager.dirty and manager.doc.maps.start.events.size()==1,"Pair both stair events "+manager.info.text)
	manager._add_floor()
	check(manager.page=="new_map" and manager.fields.ax.value==12,"Find unused stairs")
	manager.save()
	var added: Dictionary = manager.doc.maps[manager.current]
	check(manager.current!="start" and added.events.size()==1 and manager.doc.maps.start.events.size()==2,"Add linked floor "+manager.info.text)
	check(Plan.tile(added.rooms,Vector2i(12,6))=="v" and not Plan.solid(added.rooms,Vector2i(12,7)),"Return landing")
	manager.free()
	check(not doc.load_maps(true),"Reopen linked floors")
	var compiler := Build.new()
	check(compiler.measure(),"Compile map pages "+compiler.error)
	check(compiler.object_ids.size()>5 and compiler.room_models.size()>compiler.object_ids.size(),"Model and floor bindings")
	check(Context.read_table("adventure").standalone.assets.is_empty(),"No generated IDs persisted")
	var preview := preload("res://mte/zone_preview.gd").new()
	root.add_child(preview)
	preview.open(row)
	check(preview.room_models and preview.tile_count==dims.x*dims.y,"3D preview")
	preview.queue_free()
	await process_frame
	await exercise_ui(row)
	exercise_mesh()
	var args := OS.get_cmdline_user_args()
	exercise_native(args[0] if args else base.path_join("fixture"))
	print("Room, cave, template, layout, preview and compiler checks. Failures = ",failures)
	quit(1 if failures else 0)
