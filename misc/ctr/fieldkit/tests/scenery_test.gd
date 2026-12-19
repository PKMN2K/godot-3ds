extends SceneTree
## Editor and stream layout checks. Generated brushes are never used to run a game.
const Studio = preload("res://mte/studio.tscn")
const Context = preload("res://mte/context.gd")
const Store = preload("res://mte/project_store.gd")
const Build = preload("res://mte/independent_build.gd")
const Brush = preload("res://addons/map_painter/brush.gd")
const Scenery = preload("res://addons/map_painter/scenery.gd")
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

func run() -> void:
	boundaries()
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
	picker.hide()
	picker.queue_free()
	painter._preview()
	await process_frame
	check(painter.preview.groups.has(slot) and painter.preview.models.has(slot),"Object in 3D preview")
	painter.preview.queue_free()
	painter._save()
	check(not painter.doc.dirty(),"Save "+painter.status.text)
	var saved: Dictionary = Context.read_table("maps").start
	check(saved.has("scenery") and int(saved.scenery[0][2])==0 and saved.scenery_palette[slot][2],"Saved placements and solid footprints")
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
		check(cells[2]==1 and cells[4*33+2]==1 and cells[4*34+2]==0,"Full 2 × 3 collision mask")
	print("Scenery, map palette, event capacity and both streamed builds: ",failures," failures")
	quit(int(failures>0))
