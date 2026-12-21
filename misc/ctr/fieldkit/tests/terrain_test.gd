extends SceneTree
## Editor and packer tests. Optional arguments are a private MTB1 library
## and a comma-separated list of expected IDs for the 256 raw masks.
const Studio = preload("res://tests/studio_fixture.gd")
const Context = preload("res://mte/context.gd")
const Store = preload("res://mte/project_store.gd")
const Build = preload("res://mte/independent_build.gd")
const Brush = preload("res://addons/map_painter/brush.gd")
const Borders = preload("res://addons/map_painter/borders.gd")
const Terrain = Brush.Terrain
var failures := 0
var codes := {}
var painter
var board

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool, reason: String) -> void:
	if not ok:
		printerr("FAIL ",reason)
		failures += 1

# A small, generated MTB1 interchange fixture. Never boot it as gameplay.
static func fixture(path: String) -> void:
	var buf := StreamPeerBuffer.new()
	buf.big_endian = true
	buf.put_data("MTB1".to_ascii_buffer())
	var labels := ["00 Spring Grass"]
	for line in FileAccess.get_file_as_string(Borders.RULES).split("\n",false):
		labels.append(line.substr(4).strip_edges())
	labels.append_array(["Lake","Walkway","Scenery"])
	buf.put_u16(64)
	buf.put_u16(labels.size())
	var pixels := PackedByteArray()
	pixels.resize(64*64*4)
	pixels.fill(255)
	buf.put_data(pixels)
	# Reverse the file order. Names determine the rule and role determines movement.
	for i in range(labels.size()-1,-1,-1):
		buf.put_u16(labels[i].length())
		buf.put_data(labels[i].to_ascii_buffer())
		buf.put_u8({0:1,48:5,49:6,50:0}.get(i,2))
		for dimension in [1,1,0]: buf.put_u8(dimension)
		buf.put_u16(1)
		for value in [0,0,0,0.3,0.3, 1,0,0,0.44,0.3, 0,0,1,0.3,0.44, 1]:
			buf.put_float(value)
	var hash := HashingContext.new()
	hash.start(HashingContext.HASH_SHA256)
	hash.update(buf.data_array)
	var file := FileAccess.open(path,FileAccess.WRITE)
	file.store_buffer(buf.data_array)
	file.store_buffer(hash.finish())
	file.close()

func stroke(code: String, tool: String, a: Vector2i, b: Vector2i) -> void:
	painter._pick(code)
	painter._tool(tool)
	board.start_stroke(a,false)
	if tool == "brush" and a != b:
		var motion := InputEventMouseMotion.new()
		motion.position = board._rect(b).get_center()
		board._gui_input(motion)
	board.hover = b
	board.end_stroke()

func at(x: int,y: int) -> String:
	return Brush.read(board.map,"ground",Vector2i(x,y))

func run() -> void:
	var base := ProjectSettings.globalize_path("user://terrain-"+Crypto.new().generate_random_bytes(8).hex_encode())
	DirAccess.make_dir_recursive_absolute(base)
	var args := OS.get_cmdline_user_args()
	var source := base.path_join("tiles.mtetiles")
	if args.is_empty(): fixture(source)
	else: source = args[0]
	var studio = Studio.instantiate()
	root.add_child(studio)
	studio.action = "standalone"
	studio._selected(base.path_join("Paths.mteproj"))
	var form = studio.workspace
	form._choose("terrain")
	form.dialog.hide()
	form._selected(source)
	var count := 50 if args.is_empty() else 48
	var assets: Dictionary = form.cfg.standalone.assets
	check(assets.size() == count and not assets.has("tile:p"),"Add palette without overwriting defaults "+form.status.text)
	form._toggle_palette(true)
	check(assets.size() == count,"Duplicate import")
	if assets.size() != count or not form._save():
		printerr("FAIL save ",form.status.text)
		quit(1)
		return
	check(not form.dirty(),"Saved palette stays clean")
	var bad: Dictionary = form.cfg.duplicate(true)
	bad.standalone.assets["ground:g00"].brush = assets["ground:p00"].brush
	check(not Store.new().save_independent(bad,form.original),"Reject invalid role or duplicate bindings")
	studio._show_page("maps")
	await process_frame
	painter = studio.workspace
	board = painter.board
	check(painter.imported.size()==count and painter.auto_borders.visible,"Standalone palette")
	for code in painter.imported:
		var label: String = painter.imported[code]
		codes[label.left(2).to_int() if label.left(2).is_valid_int() else label] = code
		check(Terrain.from_slot(Terrain.slot(code))==code and painter.tiles.has(code),"Stable slot "+label)
	if not codes.has(1) or not board.borders.families.has(codes[1]):
		printerr("FAIL missing road rules")
		quit(1)
		return
	check(board.code == codes[1],"Default automatic brush")
	painter.filter.text = "lane"
	painter._filter_tiles()
	check(painter.tiles[codes[2]].visible and not painter.tiles[codes[1]].visible,"Search by full brush name")
	painter.filter.clear()
	painter._filter_tiles()
	var expected := PackedStringArray()
	if args.size()>1: expected = FileAccess.get_file_as_string(args[1]).strip_edges().split(",")
	var center := Vector2i(1,1)
	var seen := {}
	for mask in 256:
		var sample := {"bounds":[0,0,3,3]}
		Brush._write(sample,"ground",center,codes[1])
		for i in 8:
			if mask & (1<<i): Brush._write(sample,"ground",center+Borders.DIRECTIONS[i],codes[1])
		board.borders.touch(center)
		board.borders.apply(sample)
		var variant := Brush.read(sample,"ground",center)
		seen[variant] = true
		if not expected.is_empty():
			check(variant == codes[expected[mask].to_int()],"Mask %d" % mask)
	check(seen.size()==47,"All distinct road variants")
	var road: String = codes[1]
	stroke(road,"brush",Vector2i.ZERO,Vector2i(2,0))
	check(at(0,0)==codes[17] and at(1,0)==codes[3] and at(2,0)==codes[19],"End caps and lane at map edge")
	stroke(road,"brush",Vector2i(1,1),Vector2i(1,2))
	check(at(1,0)==codes[24] and at(1,1)==codes[2] and at(1,2)==codes[16],"T and vertical road")
	stroke(road,"erase",Vector2i(1,0),Vector2i(1,0))
	check(at(0,0)==codes[47] and at(2,0)==codes[47] and at(1,1)==codes[18],"Eraser reconnects neighbours")
	painter._history(false)
	check(at(1,0)==codes[24] and at(1,1)==codes[2],"Undo whole stroke")
	painter._history(true)
	check(at(0,0)==codes[47],"Redo whole stroke")
	stroke(road,"rect",Vector2i(2,2),Vector2i.ZERO)
	check(at(0,0)==codes[11] and at(0,1)==codes[7] and at(1,1)==road and at(2,1)==codes[5],"Broad road")
	stroke(codes[0],"brush",Vector2i.ZERO,Vector2i.ZERO)
	check(at(1,1)==codes[15],"Inner corner on diagonal repaint")
	stroke(codes[0],"fill",center,center)
	check(at(2,2)==codes[0] and at(3,0)==".","Fill crosses variants only")
	painter.auto_borders.button_pressed = false
	stroke(codes[12],"brush",center,center)
	check(at(1,1)==codes[12],"Manual variant")
	stroke("x","brush",center,center)
	check(at(1,1)==codes[12],"Detail layer independent")
	# Store all variants at once. Verify both native streaming configurations.
	for id in 48:
		var pt := Vector2i(id%16,4+id/16)
		stroke(codes[id],"brush",pt,pt)
	if args.is_empty():
		stroke(codes.Lake,"brush",Vector2i(8,8),Vector2i(8,8))
		stroke(codes.Walkway,"brush",Vector2i(9,8),Vector2i(9,8))
		check(not painter.doc.free_at(board.map,Vector2(8.5,8.5)) and painter.doc.free_at(board.map,Vector2(9.5,8.5)),"Water and bridge movement")
	painter._preview()
	await process_frame
	check(painter.preview.groups.has(road) and painter.preview.models.has(codes[47]),"3D preview uses custom meshes")
	painter.preview.queue_free()
	painter._save()
	check(not painter.doc.dirty(),"Save "+painter.status.text)
	var saved: Dictionary = board.map.duplicate(true)
	studio._show_page("standalone")
	form = studio.workspace
	form._toggle_palette()
	check(form.cfg.standalone.assets.size()==count and "still painted" in form.status.text,"No dangling placements")
	bad = form.cfg.duplicate(true)
	bad.standalone.assets.clear()
	check(not Store.new().save_independent(bad,form.original),"Reject removal of every painted assignment")
	studio.free()
	var store := Store.new()
	var pack := base.path_join("roundtrip.mtepack")
	check(store.pack(pack) and store.restore(pack,base.path_join("restored")),store.error)
	check(Context.read_table("maps").start == saved,"Checkpoint retains map")
	var build := Build.new()
	check(build.compile_world(),build.error)
	check(build.asset_ids.size()==count+11,"Reserved slots and unique variant IDs")
	build.buffer = StreamPeerBuffer.new()
	check(build._map(saved,[],[],[],"start",{"start":saved}),build.error)
	var packed := build.buffer.data_array
	var start: int = ((saved.name.to_ascii_buffer().size()+4)&~3)+16
	var width: int = saved.bounds[2]-saved.bounds[0]
	for id in 48:
		var offset: int = start+4*((4+id/16)*width+id%16)
		check(packed[offset]==build.asset_ids[Terrain.slot(codes[id])],"Compiled variant %d" % id)
	if args.is_empty():
		var water: int = start+4*(8*width+8)
		check(packed[water+2] == 1 and packed[water+3]==1 and packed[water+6]==0 and packed[water+7]==0,"Water and bridge flags")
	for inline in [true,false]:
		var stream := Build.Large.new()
		stream.inline_data = inline
		stream.counting = true
		check(build._compile_world(stream),build.error)
		check(build.usage.maps[0].ids.size()>=count and build.usage.maps[0].tex<524288,"Compact, independently resident surfaces")
	print("Terrain palette and 256 masks, ",count," imported surfaces, ",failures," failures")
	quit(int(failures>0))
