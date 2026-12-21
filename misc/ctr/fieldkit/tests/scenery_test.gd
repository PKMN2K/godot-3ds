extends SceneTree
## Editor and stream layout checks. Generated brushes are never used to run a game.
const Studio = preload("res://tests/studio_fixture.gd")
const Context = preload("res://mte/context.gd")
const Store = preload("res://mte/project_store.gd")
const Build = preload("res://mte/independent_build.gd")
const Brush = preload("res://addons/map_painter/brush.gd")
const Scenery = preload("res://addons/map_painter/scenery.gd")
const Document = preload("res://addons/map_painter/document.gd")
const Palette = preload("res://addons/map_painter/object_palette.gd")
const TerrainTest = preload("res://tests/terrain_test.gd")
var failures := 0

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool, reason: String) -> void:
	if not ok:
		printerr("FAIL ",reason)
		failures += 1

func boundaries() -> void:
	var library := {}
	var entries := []
	for i in 128: entries.append({"name":"Object %d" % i})
	for i in 32: Scenery.add(library,"%d.mtetiles" % i,entries)
	check(library.size()==4096 and library.has("prop:4095"),"Full project library")
	check("Already" in Scenery.add(library,"0.mtetiles",entries),"Reimport is idempotent")
	library.erase("prop:0003")
	check("exceeds" in Scenery.add(library,"extra.mtetiles",entries) and library.size()==4095,"All or none on overflow")
	Scenery.add(library,"extra.mtetiles",entries,31)
	check(library["prop:0003"].brush==31,"Reuse only a free ID")
	var row := {"bounds":[-16,-16,240,240],"events":[],"spawn":[10.5,10.5],"scenery_palette":{},"scenery":[]}
	for i in 256:
		row.scenery_palette[Scenery.key(3840+i)] = [1,1,false]
		row.scenery.append([239-i,239,3840+i])
	for i in 1024: row.events.append({"at":[i%32,i/32]})
	check(Scenery.validate(row,library)=="","Maximum palette and event count")
	var build := Build.new()
	build.object_ids = Scenery.used(row)
	for k in build.object_ids: build.object_sizes[k] = Vector3.ONE
	var bytes := build._objects(row,PackedByteArray(),256)
	check(bytes.decode_u32(0)==256 and bytes.decode_u32(4)==256 and bytes.decode_u32(8+8*256)==0xff00ff,"Sorted unsigned palette index 255 and row 255")
	row.events.append({"at":[50,50]})
	check("1,024" in Scenery.validate(row),"Event overflow")
	row.events.pop_back()
	row.scenery_palette["prop:0000"] = [1,1,true]
	check("256" in Scenery.validate(row),"Map palette overflow")
	row.scenery_palette.erase("prop:0000")
	row.scenery[1][2] = 4096
	check(Scenery.validate(row)!="","Reject invalid ID")
	row.scenery = [[0,0,4095]]
	row.scenery_palette["prop:4095"] = [2,2,true]
	check(Scenery.validate(row)!="","Protect event cells")
	row.scenery = [[10,10,4095]]
	check(Scenery.validate(row)!="","Protect spawn")
	row.scenery = [[239,239,4095]]
	check(Scenery.validate(row)!="","Protect map edges")
	row.scenery = [[50,50,4095],[51,51,4094]]
	check(Scenery.validate(row)!="","Reject overlapping footprints")

func footprints() -> void:
	var row := {"bounds":[-4,-2,60,62],"events":[],"spawn":[28.5,61.5],"scenery_palette":{},"scenery":[[-4,-2,4095]]}
	var slot := Scenery.key(4095)
	var build := Build.new()
	build.object_ids[slot] = 4095
	build.object_sizes[slot] = Vector3.ONE
	for w in [1,15,16,17,32,33,48,49,63,64]:
		for d in [1,16,17,32,33,48,49,64]:
			row.scenery_palette[slot] = [w,d,false]
			var encoded := build._objects(row,PackedByteArray(),64)
			var bits := encoded.decode_u32(8)
			check((bits&4095)==4095 and 1+((bits>>12)&15)+16*((bits>>21)&3)==w and 1+((bits>>16)&15)+16*((bits>>23)&3)==d,"Independent six-bit dimensions")
			if w<=16 and d<=16: check(bits==(4095|((w-1)<<12)|((d-1)<<16)),"Legacy brush encoding")
	var mask := ("#".repeat(32)+"."+"#".repeat(31)).repeat(64)
	var dim := [64,64,true,mask]
	row.scenery_palette[slot] = dim
	check(Scenery.validate(row)=="","Open entrance on the last row")
	check(Scenery.walls(dim)==[Rect2i(0,0,32,64),Rect2i(33,0,31,64)],"Merge wall sections")
	check(Scenery.hit(row,Vector2i(28,61),true)==-1 and Scenery.hit(row,Vector2i(28,61))==0,"Open tile is still part of this object")
	check(Document.free_at(row,Vector2(28.5,61.5)) and not Document.free_at(row,Vector2(29.5,61.5)),"Door and adjacent wall with negative origin")
	row.events = [{"at":[28.5,50.5]}]
	check(Scenery.validate(row)=="","Allow event in opening")
	row.events[0].at[0] += 1
	check(Scenery.validate(row)!="","Reject event in wall")
	row.events.clear()
	var cells := PackedByteArray()
	cells.resize(4*64*64)
	var offset := 4*(63*64+32)
	cells[offset+2] = 1
	cells[offset+3] = 1
	var encoded := build._objects(row,cells,64)
	check(encoded.decode_float(12)==64 and (encoded.decode_u32(8)>>25)==1,"Large mesh scale and mask bit")
	check(cells[offset+2]==1 and cells[offset+3]==1 and cells[offset-2]==1 and cells[offset+6]==1,"Keep water in openings, block both sides")
	check(cells[offset-256+2]==0,"Walkable passage")
	for bad in [[65,10,true],[1,65,false],[0,4,true],[2,1,true,"."],[1,1,true,"x"],[1,1,false,8]]:
		check(not Scenery.valid_size(bad),"Reject malformed footprint")
	check(Scenery.resized([2,2,true,".###"],3,2)==[3,2,true,".#####"],"Keep the upper left corner when resizing")

func drag(mask, start: Vector2i, end: Vector2i) -> void:
	var down := InputEventMouseButton.new()
	down.button_index = MOUSE_BUTTON_RIGHT
	down.position = (Vector2(start)+Vector2.ONE*0.5)*mask.step
	down.pressed = true
	mask._input_grid(down)
	var motion := InputEventMouseMotion.new()
	motion.position = (Vector2(end)+Vector2.ONE*0.5)*mask.step
	motion.button_mask = MOUSE_BUTTON_MASK_RIGHT
	mask._input_grid(motion)
	down.position = motion.position
	down.pressed = false
	mask._input_grid(down)

func run() -> void:
	boundaries()
	footprints()
	var base := ProjectSettings.globalize_path("user://objects-"+Crypto.new().generate_random_bytes(8).hex_encode())
	DirAccess.make_dir_recursive_absolute(base)
	var source := base.path_join("objects.mtetiles")
	TerrainTest.fixture(source)
	var studio = Studio.instantiate()
	root.add_child(studio)
	studio.action = "standalone"
	studio._selected(base.path_join("Garden.mteproj"))
	var form = studio.workspace
	form._choose("objects")
	form.dialog.hide()
	form._selected(source)
	var assets: Dictionary = form.cfg.standalone.assets
	var slot := Scenery.key(0)
	check(assets.size()==1 and assets.has(slot),"Import only object brushes "+form.status.text)
	if not assets.has(slot) or not form._save():
		printerr("FAIL save ",form.status.text)
		quit(1)
		return
	check(not form.dirty(),"Clean project after saving footprints")
	studio._show_page("maps")
	await process_frame
	var painter = studio.workspace
	var board = painter.board
	painter._set_tab(false,true)
	painter._choose_objects()
	var picker = painter.get_child(-1)
	check(picker is Palette and picker.selected==slot,"Object browser")
	picker._toggle()
	picker.width_field.value = 64
	picker.depth_field.value = 64
	picker.solid.button_pressed = true
	picker._edit_mask()
	var grid = picker.get_child(-1)
	await process_frame
	drag(grid,Vector2i(32,0),Vector2i(32,63))
	grid._commit()
	await process_frame
	check(picker.picked[slot].size()==4 and Scenery.walls(picker.picked[slot]).size()==2,"64 × 64 collision painter")
	picker.depth_field.value = 33
	picker._edit_mask()
	grid = picker.get_child(-1)
	await process_frame
	check(grid.shape==Vector2i(64,33) and grid.model_size.is_equal_approx(Vector2(33,33)),"Fit a square mesh within a rectangular mask")
	grid._reset()
	grid._commit()
	await process_frame
	picker.width_field.value = 2
	picker.depth_field.value = 3
	picker.solid.button_pressed = true
	picker.hide()
	picker._commit()
	check(board.code==slot and board.map.scenery_palette[slot]==[2,3,true],"Map palette defaults")
	board.start_stroke(Vector2i(0,0),false)
	board.end_stroke()
	check(Scenery.hit(board.map,Vector2i(1,2))==0 and not painter.doc.free_at(board.map,Vector2(1.5,2.5)),"Whole footprint blocks")
	check(Scenery.stamp(board.map,slot,Vector2i(1,1))!="","Block overlap")
	painter._set_tab(false)
	painter._pick("p")
	board.start_stroke(Vector2i.ZERO,false)
	board.end_stroke()
	if not board.map.has("scenery"):
		quit(1)
		return
	check(board.map.scenery.size()==1 and Brush.read(board.map,"ground",Vector2i.ZERO)=="p","Repaint terrain under objects")
	painter._set_tab(false,true)
	board.start_stroke(Vector2i(1,2),true)
	board.end_stroke()
	check(not board.map.has("scenery") and Brush.read(board.map,"ground",Vector2i.ZERO)=="p","Erase from any tile without touching ground")
	painter._history(false)
	check(board.map.scenery.size()==1,"Undo object eraser")
	painter._history(true)
	check(not board.map.has("scenery"),"Redo object eraser")
	painter._history(false)
	painter._choose_objects()
	picker = painter.get_child(-1)
	check(picker.toggle.disabled and not picker.width_field.editable,"Protect placed objects")
	picker._edit_mask()
	grid = picker.get_child(-1)
	await process_frame
	drag(grid,Vector2i(1,0),Vector2i(1,1))
	grid._commit()
	await process_frame
	picker.hide()
	picker._commit()
	check(painter.doc.free_at(board.map,Vector2(1.5,1.5)) and not painter.doc.free_at(board.map,Vector2(1.5,2.5)),"Open the first two tiles of one column")
	painter._history(false)
	check(not painter.doc.free_at(board.map,Vector2(1.5,1.5)),"Undo mask edit")
	painter._history(true)
	check(painter.doc.free_at(board.map,Vector2(1.5,1.5)),"Redo mask edit")
	painter._preview()
	await process_frame
	check(painter.preview.groups.has(slot) and painter.preview.models.has(slot),"Object in 3D preview")
	painter.preview.queue_free()
	painter._save()
	check(not painter.doc.dirty(),"Save "+painter.status.text)
	var saved: Dictionary = Context.read_table("maps").start
	check(saved.has("scenery") and int(saved.scenery[0][2])==0 and saved.scenery_palette[slot][3]=="#.#.##","Saved placements and custom footprints")
	studio.free()
	var store := Store.new()
	var pack := base.path_join("scenery.mtepack")
	check(store.pack(pack) and store.restore(pack,base.path_join("restored")),store.error)
	check(Context.read_table("maps").start==saved,"Reopen checkpoint")
	var build := Build.new()
	for inline in [true,false]:
		var stream := Build.Large.new()
		stream.inline_data = inline
		stream.counting = true
		check(build._compile_world(stream),build.error)
		check(build.object_ids.size()==1 and build.usage.maps[0].ids.has(slot),"Active map memory accounting")
		var cells := PackedByteArray()
		cells.resize(4*16*16)
		build._objects(saved,cells,16)
		check(cells[2]==1 and cells[4*33+2]==1 and cells[4*34+2]==0 and cells[6]==0 and cells[4*17+2]==0,"Custom 2 × 3 collision mask")
	print("Scenery, map palette, event capacity and both streamed builds: ",failures," failures")
	quit(int(failures>0))
