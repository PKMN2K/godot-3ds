extends SceneTree
## Supply a new project directory after -- to keep the linked ARM test world.
const Store = preload("res://mte/project_store.gd")
const Context = preload("res://mte/context.gd")
const Build = preload("res://mte/independent_build.gd")
const Manager = preload("res://mte/zone_manager.gd")
const Z = preload("res://mte/zone_data.gd")
var failures := 0

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool, label: String) -> bool:
	if not ok:
		printerr("FAIL ",label)
		failures += 1
	return ok

func key(i: int) -> String:
	return "start" if i==0 else "room_"+str(i+1)

func door(i: int, x: int) -> Dictionary:
	return {"id":"door_"+str(i),"kind":"warp","name":"Gate","at":[x+0.5,4.5],
		"zone":[x,4,x+1,5],"map":key(i),"target":[4.5,4.5]}

func make_world() -> Dictionary:
	var maps := {}
	for i in Z.MAX_MAPS:
		if i==Z.MAX_MAPS-1:
			var last := Z.create(maps,"Last room",8,8,"",false)
			check(last!="","Create the final map")
			maps.erase(last)
		var events := [door((i+1)%Z.MAX_MAPS,5)]
		if i>0: events.append(door(i-1,3))
		maps[key(i)] = {"name":"Room "+str(i+1),"spawn":[4.5,4.5],"bounds":[0,0,8,8],
			"world":{"fly":true,"landing":i%8==0 or i==Z.MAX_MAPS-1,"group":"Block "+str(i/Z.PAGE_SIZE+1)},
			"events":events,"encounters":[]}
	check(Z.create(maps,"Extra room",8,8,"",false).is_empty(),"Reject map 4097")
	return maps

func check_history(doc) -> void:
	var last := "room_4096"
	doc.begin(last,[last])
	doc.maps[last].name = "Edited"
	check(doc.finish() and doc._undo.back().rows.size()==1,"Keep one room per brush stroke")
	doc.begin("start",["start",last])
	doc.maps.start.events[0].map=last
	doc.maps[last].events[0].map="room_2"
	check(doc.finish() and doc.undo()=="start" and doc.maps.start.events[0].map=="room_2" and doc.maps[last].events[0].map=="start","Undo changes to both doors")
	check(doc.undo()==last and not doc.dirty() and doc.redo()==last and doc.maps[last].name=="Edited","Undo and redo across sheets")
	check(doc.redo()=="start" and doc.maps.start.events[0].map==last,"Restore both doors")
	doc.undo()
	doc.undo()
	var existing: Dictionary = doc.maps[last]
	doc.maps.erase(last)
	doc.begin("start",[last])
	doc.maps[last]=existing
	check(doc.finish() and doc.undo()=="start" and not doc.maps.has(last) and doc.redo()==last and not doc.dirty(),"Redo appended room in order")

func check_pages() -> void:
	var panel := Manager.new()
	root.add_child(panel)
	var issue := panel.open([],"start","atlas",false)
	if check(issue.is_empty(),"Open atlas "+issue):
		check(panel.page_selector.max_value==64 and panel.results.size()==4096,"64 full pages")
		panel.page_selector.value=64
		check(panel.current=="room_4033" and panel._on_sheet("room_4096") and not panel._on_sheet("start"),"Last sheet")
		check(panel.rows.room_4096.y==panel.rows.room_64.y and panel.rows.room_4096.y<=100,"Local pin coordinates")
		panel.search.text="#4096"
		panel._tree()
		check(panel.results==["room_4096"],"Exact number search")
		panel.search.text="Block 32"
		panel._tree()
		check(panel.results.size()==64,"Search groups across all pages")
		panel._follow("start")
		panel.show_page("connections")
		if check(panel.choice_search.has("target"),"Destination filter"):
			panel.choice_search.target.text_changed.emit("#4096")
			var target: OptionButton = panel.fields.target
			check(target.item_count==2 and target.get_item_metadata(1)=="room_4096" and not panel.dirty,"Keep selection while searching")
		check_history(panel.doc)
	panel.free()

func run() -> void:
	var args := OS.get_cmdline_user_args()
	var base := ProjectSettings.globalize_path("user://capacity-"+Crypto.new().generate_random_bytes(8).hex_encode())
	DirAccess.make_dir_recursive_absolute(base)
	var store := Store.new()
	var dest := args[0] if args.size()>0 else base.path_join("linked")
	if not check(store.create_independent(dest,"Linked world"),store.error):
		quit(1)
		return
	var maps := make_world()
	var file := FileAccess.open(Context.table_path("maps"),FileAccess.WRITE)
	file.store_string(JSON.stringify(maps,"",false))
	file.close()
	check_pages()
	var compiler := Build.new()
	if check(compiler.measure(),"Compile full world "+compiler.error):
		var usage := compiler.usage
		check(usage.maps.size()==4096 and usage.bytes<=usage.limit,"Full directory fits resident budget")
		check(usage.maps.back().number==4096 and usage.maps.back().events>0,"Count decoded events")
		check(usage.peak==3*(usage.maps.back().page+usage.maps.back().events),"Three loaded pages with events")
	var pack := base.path_join("large.mtepack")
	var digest := FileAccess.get_sha256(Context.table_path("maps"))
	if check(store.pack(pack),"Pack world "+store.error) and check(store.restore(pack,base.path_join("restored")),"Restore world "+store.error):
		check(FileAccess.get_sha256(Context.table_path("maps"))==digest,"Preserve map order and content")
	check(Store._file_limit(Store.MAP_TABLE,true)==1024*1024*1024 and Store._file_limit(Store.MAP_TABLE,false)==Store.MAX_FILE and Store._file_limit("data/items.json",true)==Store.MAX_FILE,"Only standalone maps get the larger file allowance")
	print("Standalone map capacity failures = ", failures)
	quit(1 if failures else 0)
