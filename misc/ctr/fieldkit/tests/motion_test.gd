extends SceneTree
## Project storage, menu routing, GLB bind weights, action sampling and build.
const Artwork = preload("res://mte/independent_editor.gd")
const Studio = preload("res://mte/studio.tscn")
const Store = preload("res://mte/project_store.gd")
const Context = preload("res://mte/context.gd")
const Project = preload("res://mte/independent.gd")
const Build = preload("res://mte/independent_build.gd")
const Motion = preload("res://mte/motion_data.gd")
const Rig = preload("res://mte/trainer_rig.gd")
const Catalog = preload("res://mte/asset_catalog.gd")
var failures := 0
var store := Store.new()

func _initialize() -> void:
	run.call_deferred()

func check(test: bool, reason: String) -> bool:
	if not test:
		failures+=1
		printerr("FAIL ",reason)
	return test

func triangle(file: String, actions := [], triangles := 1, bones := 2) -> void:
	var model := Node3D.new()
	var rig := Skeleton3D.new()
	rig.name="Rig"
	model.add_child(rig)
	rig.owner=model
	rig.add_bone("LHandEX")
	rig.add_bone("RHandEX")
	rig.set_bone_parent(1,0)
	rig.set_bone_rest(1,Transform3D(Basis.IDENTITY,Vector3.UP))
	for i in range(2,bones):
		rig.add_bone("Joint"+str(i))
		rig.set_bone_parent(i,0)
	rig.reset_bone_poses()
	var instance := MeshInstance3D.new()
	rig.add_child(instance)
	instance.owner=model
	instance.skeleton=NodePath("..")
	instance.skin=rig.create_skin_from_rest_transforms()
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX]=PackedVector3Array([Vector3.LEFT,Vector3.UP,Vector3.RIGHT])
	arrays[Mesh.ARRAY_BONES]=PackedInt32Array([0,0,0,0,1,0,0,0,0,bones-1,0,0])
	arrays[Mesh.ARRAY_WEIGHTS]=PackedFloat32Array([1,0,0,0,1,0,0,0,0.5,0.5,0,0])
	if triangles>1:
		var indices := PackedInt32Array()
		indices.resize(3*triangles)
		for i in indices.size(): indices[i]=i%3
		arrays[Mesh.ARRAY_INDEX]=indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
	instance.mesh=mesh
	if not actions.is_empty():
		var player := AnimationPlayer.new()
		model.add_child(player)
		player.owner = model
		var library := AnimationLibrary.new()
		for title in actions:
			var anim := Animation.new()
			anim.length = 0.1
			var track := anim.add_track(Animation.TYPE_POSITION_3D)
			anim.track_set_path(track,NodePath("Rig:RHandEX"))
			anim.position_track_insert_key(track,0,Vector3.UP)
			anim.position_track_insert_key(track,0.1,Vector3.UP+Vector3.RIGHT)
			library.add_animation(title,anim)
		player.add_animation_library("",library)
	var doc := GLTFDocument.new()
	var state := GLTFState.new()
	root.add_child(model)
	check(doc.append_from_scene(model,state)==OK and doc.write_to_filesystem(state,file)==OK,"Generate GLB")
	model.free()

func test_atlas() -> void:
	var surfaces: Array = []
	var keys: Array = []
	for n in 16:
		var material := StandardMaterial3D.new()
		keys.append(material)
		var arrays := []
		arrays.resize(Mesh.ARRAY_MAX)
		var indices := PackedInt32Array()
		indices.resize((n+1)*3)
		arrays[Mesh.ARRAY_INDEX]=indices
		surfaces.append({"mat":material,"arrays":arrays})
		var cells := Rig.Art._paint_cells(surfaces+[surfaces.back()])
		check(cells.size()==keys.size(),"Shared materials should reuse a region")
		var used: Array[Rect2i] = []
		for key in keys:
			var cell: Rect2i = cells[key]
			check(Rect2i(0,0,512,512).encloses(cell) and cell.size.x>=128,"Invalid painted atlas region")
			for prior in used: check(not prior.intersects(cell),"Overlapping painted regions")
			used.append(cell)
		if n==5: check(cells[material].size.x==256,"Largest surface lost detail")

func test_model_limits(dir: String) -> void:
	var path := dir.path_join("limits.glb")
	# Cover the previous boundary, large ORAS rigs and the unsigned byte limit.
	for example in [[9186,112,true],[12288,128,true],[1,129,true],[7712,165,true],
			[1,228,true],[12288,256,true],[12289,256,false],[1,257,false]]:
		var faces: int = example[0]
		var joints: int = example[1]
		triangle(path,["01_Idle_A"],faces,joints)
		var data := FileAccess.get_file_as_bytes(path)
		var art := Rig.Art.new()
		var rig := Rig.new()
		rig.battle=true
		var model := art.glb_bytes(data,rig,"",true)
		var label := "%d faces and %d bones" % [faces,joints]
		if not example[2]:
			check(model.is_empty() and ("triangles" if faces>12288 else "bones") in art.error,label)
			if faces>12288: check(art.glb_bytes(data).is_empty(),"Static triangle limit")
			continue
		if not check(not model.is_empty(),label+" "+art.error): continue
		check(model.faces.size()==faces*16 and rig.names.size()==joints,label)
		check(rig.influences.size()==faces*24 and joints-1 in [rig.influences[1],rig.influences[9],rig.influences[17]],"Last joint index")
		var packet := StreamPeerBuffer.new()
		if check(rig.write(packet,model,1,[]),rig.error):
			var block := packet.data_array
			check(block.decode_u32(4)==joints and block.decode_u32(8)==1,"Full rig count in "+label)
			var offset := 12+faces*24
			var samples := block.decode_u32(offset+4)
			check(samples==4 and block.size()==offset+8+samples*joints*48,"Full matrix stride in "+label)
	DirAccess.remove_absolute(path)

func test_partners(dir: String) -> void:
	test_atlas()
	test_model_limits(dir)
	for example in [["00__01  Idle A",1],["Battle_009   •   Physical",9],["10_Double_Swipe",10],
			["Special C",15],["Hit",17],["Faint",18],["RESET",0],["Amie_001_Idle",0],["26_Extra",0]]:
		check(Motion.battle_slot(example[0])==example[1],"Battle action "+example[0])
	var glb := dir.path_join("partner.glb")
	triangle(glb,["01_Idle_A","09_Pounce","13_Charge","18_Faint","Other"])
	var asset := Project.add_asset(glb)
	if not check(asset.has("path"),str(asset)): return
	var ref := {"file":asset.path}
	var panel := Artwork.new()
	root.add_child(panel)
	var key := "species:dew"
	for i in panel.slot.item_count:
		if panel.slot.get_item_metadata(i)==key: panel.slot.select(i)
	panel._bind(ref)
	check(panel.watercolor.visible and panel.watercolor.button_pressed and not ref.has("watercolor"),"New GLBs inherit watercolor")
	for slot in ["hero","actor:trainer",key]:
		var preview := panel.art.resolve(ref,slot)
		check(preview.get("ink",[]).size()==3,"Default character preview "+slot)
	check(panel.art.resolve(ref,"tile:t").ink.is_empty(),"Sharing a file with terrain must not paint the terrain")
	check(panel.animate.visible and panel.animate.button_pressed and "Pounce" in panel.animate.tooltip_text,"Recognize embedded partner actions")
	panel.animate.button_pressed = false
	check(not ref.has("animated") and panel._save(),"Keep a static GLB assignment")
	var build := Build.new()
	check(build.compile_world(),build.error)
	var old := build.buffer.data_array
	check(old.decode_u32(0)==0x3745544d,"Static partner preserves MTE7 ability rules")
	panel.animate.button_pressed = true
	check(panel._save(),panel.status.text)
	check(not Context.read_table("adventure").standalone.assets[key].has("watercolor"),"Keep unmarked assignments intact")
	var painted := Rig.new()
	var art := painted.load_model(ref,"",true)
	if not check(not art.is_empty(),painted.error): return
	check(art.ink.size()==3 and art.faces[15]==1.0,"Normals and painted brightness")
	var packet := Build.new()
	check(packet._sprite(art,false,false,true),packet.error)
	var wire := packet.buffer.data_array
	check(wire.decode_u32(12)==5 and wire.decode_u16(wire.size()-2)==256,"Paint tag and lighting")
	for vertex in 3:
		var offset := wire.size()-32+10*vertex
		var u := wire.decode_u16(offset+6)
		var v := wire.decode_u16(offset+8)
		check((u>>9 | (v>>9)<<7)==art.ink[vertex],"Normal did not survive UV packing")
		check((u&511)==int(512*art.faces[vertex*5+3]) and (v&511)==int(512*art.faces[vertex*5+4]),"Changed UV")
	check(build.compile_world(),build.error)
	var inherited := build.buffer.data_array
	panel.watercolor.button_pressed=false
	check(panel._save() and Context.read_table("adventure").standalone.assets[key].get("watercolor",true)==false,"Save lighting override")
	check(build.compile_world() and build.buffer.data_array!=inherited,"Standard lighting changes the build")
	var standard := build.buffer.data_array
	panel._load_form()
	for i in panel.slot.item_count:
		if panel.slot.get_item_metadata(i)==key: panel.slot.select(i)
	panel._preview()
	check(not panel.watercolor.button_pressed and not panel.dirty(),"Reload the lighting override")
	panel._bind({"file":asset.path})
	check(not panel.watercolor.button_pressed and panel._save(),"Replacement GLB keeps standard lighting")
	var unpainted := Rig.new().load_model(panel.cfg.standalone.assets[key],"",true)
	check(unpainted.ink.is_empty() and panel.art.resolve(panel.cfg.standalone.assets[key],key).ink.is_empty(),"Respect the override on both paths")
	check(build.compile_world() and build.buffer.data_array==standard,"Replacement preserves the lighting override")
	panel.watercolor.button_pressed=true
	panel._bind({"file":asset.path})
	check(panel.watercolor.button_pressed and panel._save() and Context.read_table("adventure").standalone.assets[key].watercolor,"Persist painted appearance")
	check(build.compile_world() and build.buffer.data_array==inherited,"Inherited style matches explicit watercolor")
	panel.free()
	var rig := Rig.new()
	var model := rig.load_model(ref,"",true)
	if not check(not model.is_empty(),rig.error): return
	var result := StreamPeerBuffer.new()
	if not check(rig.write(result,model,1,[]),rig.error): return
	var bytes := result.data_array
	var start := 12+rig.influences.size()
	check(bytes.decode_u32(8)==4,"Only four battle actions")
	for id in [1,9,13,18]:
		if not check(bytes.size()>=start+8 and bytes.decode_u32(start)==id,"No trainer socket flags on slot "+str(id)): return
		var frames := bytes.decode_u32(start+4)
		var stride := rig.names.size()*48
		var x := start+8+48+12
		check(frames==4 and is_equal_approx(bytes.decode_float(x+(frames-1)*stride)-bytes.decode_float(x),0.5),"Animated child translation normalized to mesh size")
		start += 8+frames*stride
	check(start==bytes.size(),"No extra grip data on partner")
	check(build.compile_world() and build.buffer.data_array.decode_u32(0)==0x3845544d,"Partner-only animation block")
	var animated := build.buffer.data_array
	var pack := dir.path_join("partners.mtepack")
	check(store.pack(pack),store.error)
	if not check(store.restore(pack,dir.path_join("restored-partners")),store.error): return
	check(build.compile_world() and animated==build.buffer.data_array,"Partner motion survives a checkpoint")
	var cfg := Context.read_table("adventure")
	cfg.standalone.assets[key].erase("animated")
	check(store._json(Context.table_path("adventure"),cfg) and build.compile_world() and old==build.buffer.data_array,"Disabling restores the original world")
	cfg.standalone.assets.hero={"file":asset.path,"animated":true}
	check(store._json(Context.table_path("adventure"),cfg) and not build.compile_world(),"Partner-only property")
	cfg.standalone.assets.erase("hero")
	cfg.standalone.assets["tile:g"]={"file":asset.path,"watercolor":true}
	check(store._json(Context.table_path("adventure"),cfg) and not build.compile_world(),"Reject painted terrain assignments")
	cfg.standalone.assets.clear()
	check(store._json(Context.table_path("adventure"),cfg),"Reset partner test")
	for titles in [["09_Pounce"],["01_Idle","Idle"]]:
		triangle(glb,titles)
		asset=Project.add_asset(glb)
		var bad := Rig.new()
		check(bad.load_model({"file":asset.path},"",true).is_empty() and "Idle" in bad.error,"Reject missing or ambiguous idle")

func test_player_defaults(dir: String) -> void:
	var match_set := Motion.player_clips(PackedStringArray(["A001  Stand","A003  Walk","A005 Run","Mach_Bike","Bicycle","Acro hop","Battle 009","Faint","A003f Fatigued walk"]))
	check(match_set=={1:"A001  Stand",2:"A003  Walk",3:"A005 Run",5:"Mach_Bike",6:"Bicycle",8:"Acro hop"},"Specific bike wins and battle names cannot fill walking slots")
	check(Motion.player_clips(PackedStringArray(["Walk","Walking","Catch","Idle A"])).is_empty(),"Ambiguous and unrelated actions stay unassigned")
	var water := PackedStringArray(["A015  Acro Bike - hop","A177  Fish on land - cast","A178  Fish on land - wait","A179  Fish on land - tug","A182  Fish on Surf - cast","A183  Fish on Surf - wait","A184  Fish on Surf - tug"])
	var automatic := Motion.player_clips(water)
	for i in water.size(): check(automatic.get(i+8)==water[i],"Original action "+water[i])
	var duplicates := {}
	check(Motion.player_clips(PackedStringArray(["Walk","A003 Walk"]),false,duplicates).is_empty() and duplicates.has(2),"Flag conflicting automatic clips")
	var npc := Motion.player_clips(PackedStringArray(["A001 Stand","Walk","Talk","Battle entrance"]),true)
	check(npc=={1:"A001 Stand",2:"Talk",3:"Battle entrance",4:"Walk"},"NPC defaults use their own numbering")
	var file := dir.path_join("player.glb")
	triangle(file,["Idle","Walk","Run","Bike"])
	var added := Project.add_asset(file)
	if not check(added.has("path"),str(added)): return
	var panel := Artwork.new()
	root.add_child(panel)
	for i in panel.slot.item_count:
		if panel.slot.get_item_metadata(i)=="hero": panel.slot.select(i)
	var ref := {"file":added.path}
	panel._bind(ref)
	check(panel.animate.visible and panel.animate.button_pressed and "Idle and Walk ready" in panel.assigned.text,"Enable player actions by default")
	check(panel._save(),panel.status.text)
	var build := Build.new()
	if not check(build.compile_world(),build.error):
		panel.free()
		return
	var original := build.buffer.data_array
	check(original.decode_u32(0)==0x3845544d and Motion.files(Context.root).is_empty(),"Embedded actions compile without adding project files")
	check(build.measure() and build.usage.motion>0,"Account for automatic player poses in streamed builds")
	var entry := panel.art.resolve(ref,"hero")
	var role := "actor:guide"
	panel.cfg.standalone.assets[role] = ref.duplicate()
	check(panel._save() and build.measure() and build.compile_world() and build.buffer.data_array.size()>original.size(),"A shared GLB emits player and NPC rigs")
	panel.cfg.standalone.assets.erase(role)
	check(panel._save(),"Remove guide assignment")
	var defaults := Motion.player_defaults(Context.root,ref,entry)
	check(defaults.size()==5 and defaults[5]=="Bike" and defaults[6]=="Bike","Share one pedal cycle across both bikes")
	panel.animate.button_pressed = false
	check(ref.get("field_clips",true)==false and panel._save() and build.compile_world() and build.buffer.data_array.size()<original.size(),"Player opt-out restores the static path")
	panel.animate.button_pressed = true
	check(not ref.has("field_clips") and panel._save(),"Restore automatic motion")
	var rig := Rig.new()
	var temp := dir.path_join("override")
	DirAccess.make_dir_absolute(temp)
	check(not rig.load_model(ref,temp).is_empty(),rig.error)
	var path := Context.root.path_join(Motion.FOLDER+"/hero-2.p3a")
	check(store._write(path,FileAccess.get_file_as_bytes(temp.path_join("rest.p3a"))),"Assign an explicit walk override")
	defaults = Motion.player_defaults(Context.root,ref,entry)
	check(not defaults.has(2) and defaults.size()==4 and build.compile_world() and build.buffer.data_array!=original,"Only override the named field slot")
	check(DirAccess.remove_absolute(path)==OK and build.compile_world() and build.buffer.data_array==original,"Clearing the override restores the embedded action")
	panel._reset_slot()
	check(panel._save(),panel.status.text)
	panel.free()

func test_model(dir: String, args: PackedStringArray) -> void:
	var sample := not args.is_empty()
	var model := dir.path_join("test.glb") if not sample else args[0]
	if not sample: triangle(model)
	var added := Project.add_asset(model)
	if not check(added.has("path"),str(added)): return
	var cfg := Context.read_table("adventure")
	var ref := {"file":added.path}
	cfg.standalone.assets.hero=ref
	if sample: cfg.standalone.assets["actor:trainer"]=ref
	check(store._json(Context.table_path("adventure"),cfg),"Assign GLB")
	var rig := Rig.new()
	var temp := dir.path_join("studio")
	DirAccess.make_dir_absolute(temp)
	var obj := rig.load_model(ref,temp)
	if not check(not obj.is_empty(),rig.error): return
	check(obj.ink.size()==obj.faces.size()/16*3,"Trainer rigs inherit watercolor")
	check(rig.influences.size()==obj.faces.size()/16*24,"Four bones and four weights per corner")
	var rest := temp.path_join("rest.p3a")
	var clip := Motion.read_clip(rest,rig.names)
	check(clip.size()==rig.names.size()*2,"Bind pose action")
	if not sample:
		check(rig.names.size()==2 and rig.parents[1]==0,"Bone hierarchy")
		check(rig.influences.has(127) or rig.influences.has(128),"Both weights retained")
	var path := Context.root.path_join(Motion.FOLDER+"/hero-1.p3a")
	var ride := Context.root.path_join(Motion.FOLDER+"/hero-5.p3a")
	var walk := Context.root.path_join(Motion.FOLDER+"/hero-2.p3a")
	check(store._write(ride,FileAccess.get_file_as_bytes(rest)),"Save bike slot")
	check(Motion.player_walk_status(Context.root).begins_with("Static pose"),"Riding clips do not count as walking")
	check(DirAccess.remove_absolute(ride)==OK,"Clear bike slot")
	check(store._write(path,FileAccess.get_file_as_bytes(rest)),"Save project clip")
	check(Motion.player_walk_status(Context.root)=="No Walk, uses Idle","Expose the idle fallback")
	check(store._write(walk,FileAccess.get_file_as_bytes(rest)),"Save walking slot")
	check(Motion.player_walk_status(Context.root)=="Idle and Walk ready","Show both on-foot assignments")
	check(DirAccess.remove_absolute(walk)==OK,"Clear walking slot")
	var build := Build.new()
	check(build.compile_world(),build.error)
	check(build.buffer.data_array.decode_u32(0)==0x3845544d,"MTE8 world")
	var items := Context.read_table("items")
	items.prism.ball="quick"
	check(store._json(Context.table_path("items"),items),"Add a capture effect")
	check(build.compile_world() and build.buffer.data_array.decode_u32(0)==0x3945544d,"MTE9 with trainer motion")
	items.prism.erase("ball")
	check(store._json(Context.table_path("items"),items),"Restore basic item")
	var bad := FileAccess.get_file_as_string(rest).replace(rig.names[0]+"\t0\t","Unknown\t0\t")
	check(store._write(path,bad.to_utf8_buffer()) and not build.compile_world(),"Wrong joint rejected")
	check(store._write(path,"P3A\t1\t2\t30\tBroken\n".to_utf8_buffer()) and not build.compile_world(),"Missing samples rejected")
	check(store._write(path,FileAccess.get_file_as_bytes(rest)),"Restore valid action")
	if sample:
		var titles := {"Stand":["hero-1","actor-trainer-1"],"Stride":["hero-2"],"Sprint":["hero-3"],"Greeting":["hero-4","actor-trainer-2","actor-trainer-3"]}
		for file in DirAccess.get_files_at(temp):
			if not file.begins_with("clip-"): continue
			var src := temp.path_join(file)
			var meta := Motion.header(FileAccess.open(src,FileAccess.READ),false)
			print("GLB clip ",meta)
			for assignment in titles.get(meta.name,[]):
				check(store._write(Context.root.path_join(Motion.FOLDER+"/"+assignment+".p3a"),FileAccess.get_file_as_bytes(src)),assignment)
		check(Motion.files(Context.root).size()==7,"All player and NPC actions assigned")
		var maps := Context.read_table("maps")
		maps.start.events=[{"kind":"trainer","name":"Scout","id":"scout","at":[13.5,9.5],"actor":"trainer"}]
		check(store._json(Context.table_path("maps"),maps),"Add trainer")
		print("Rig workspace ",temp)
	if not sample:
		for id in range(5,Motion.PLAYER.size()+1):
			var target := Motion.FOLDER+"/hero-%d.p3a"%id
			check(Store.allowed(target) and store._write(Context.root.path_join(target),FileAccess.get_file_as_bytes(rest)),"Assign "+Motion.PLAYER[id-1])
		check(Motion.files(Context.root).size()==Motion.PLAYER.size()-3,"Idle and all travel actions")
		var result := StreamPeerBuffer.new()
		var assignments := [Motion.FOLDER+"/hero-8.p3a",Motion.FOLDER+"/hero-13.p3a"]
		check(rig.write(result,obj,1,assignments),rig.error)
		var block := result.data_array
		var start := 12+rig.influences.size()
		var clip_bytes := 8+2*rig.names.size()*48
		var water := start+clip_bytes
		var hands := water+clip_bytes
		check(block.size()==hands+24 and block.decode_u32(start)==8 and block.decode_u32(water)==(Rig.ROD_TRACK|13),"Only the fishing clip has hand samples")
		# Rest hand positions for this fixture are 0 and 0.5 in normalized units.
		for frame in 2:
			var matrix := start+8+frame*rig.names.size()*48
			var shift := Vector3(block.decode_float(matrix+12),block.decode_float(matrix+28),block.decode_float(matrix+44))
			check((shift+Vector3.UP*0.25).is_equal_approx(Rig.BIKE_CENTER),"Rider meets the handlebars")
			check(is_zero_approx(block.decode_float(hands+frame*12+4)),"Rod follows the first hand")
		rig.names[0]="Base"
		rig.names[1]="Tip"
		var plain := FileAccess.get_file_as_string(rest).replace("LHandEX","Base").replace("RHandEX","Tip")
		var file := Context.root.path_join(assignments[1])
		var legacy := StreamPeerBuffer.new()
		check(store._write(file,plain.to_utf8_buffer()) and rig.write(legacy,obj,1,[assignments[1]]),"No attachment joints")
		check(legacy.get_size()==start+clip_bytes and legacy.data_array.decode_u32(start)==13,"Unflagged clip without a grip")
		check(store._write(file,FileAccess.get_file_as_bytes(rest)),"Restore rig action")
	var reader := Catalog.new()
	check(reader.collect(Context.root,PackedStringArray(),Callable()),reader.error)
	check(reader.files.any(func(item): return item.path.ends_with("hero-1.p3a") and item.entry.begins_with("Animation/")),"Animation in asset backup")
	check(build.compile_world(),build.error)
	var bytes := build.buffer.data_array
	var pack := args[1] if sample else dir.path_join("sample.mtepack")
	check(store.pack(pack),store.error)
	if not check(store.restore(pack,dir.path_join("restored")),store.error): return
	check(build.compile_world() and bytes==build.buffer.data_array,"Same game data after checkpoint")
	if sample and failures==0: check(build.build(args[2]),build.error)
	if not sample:
		var draft := {"version":1,"product":Store.Card.PRODUCT,"source_sha256":"a".repeat(64),"english_title":"","species":{}}
		if not check(store.create_card(dir.path_join("card"),draft),store.error): return
		var slot := Motion.FOLDER+"/field-172-3.p3a"
		var data := FileAccess.get_file_as_bytes(rest)
		check(store._write(Context.root.path_join(slot),data),"Store a cartridge assignment")
		var snapshot := dir.path_join("card.mtepack")
		check(store.pack(snapshot),store.error)
		check(store.restore(snapshot,dir.path_join("restored-card")),store.error)
		check(FileAccess.get_file_as_bytes(Context.root.path_join(slot))==data,"Cartridge assignment survived restore")

func run() -> void:
	var args := OS.get_cmdline_user_args()
	var dir := ProjectSettings.globalize_path("user://trainer-"+Crypto.new().generate_random_bytes(8).hex_encode())
	DirAccess.make_dir_recursive_absolute(dir)
	for path in ["animations/mte/hero-1.p3a","animations/mte/hero-15.p3a","animations/mte/field-172-3.p3a","animations/mte/battle-27-7.p3a","animations/mte/actor-guide-2.p3a","animations/mte/actor-guide-4.p3a","animations/mte/hero-25.p3a"]:
		check(Store.allowed(path),"Checkpoint accepts "+path)
	for path in ["animations/mte/../hero-1.p3a","animations/mte/actor-guide-5.p3a","animations/mte/field-1-0.p3a","animations/mte/hero-26.p3a","animations/mte/field-01-1.p3a","animations/mte/file.blend","animations/mte/hero-1-1.p3a"]:
		check(not Store.allowed(path),"Checkpoint rejects "+path)
	var ui = Studio.instantiate()
	root.add_child(ui)
	check(not ui.nav.available("motion"),"No project")
	ui.action="standalone"
	ui._selected(dir.path_join("Wind Courier.mteproj"))
	check(ui.nav.available("motion"),"Standalone menu")
	ui._navigate("motion")
	await process_frame
	var panel = ui.get_child(-1)
	check(panel is Window and panel.title.contains("Trainer animations"),"Open animation tool")
	panel._open()
	check("GLB" in panel.status.text,"Missing model guidance")
	panel.close_requested.emit()
	await process_frame
	ui.free()
	if args.is_empty():
		test_partners(dir)
		test_player_defaults(dir)
	test_model(dir,args)
	if args.is_empty(): store._clean(dir)
	print("Trainer motion tests • failures = ",failures)
	quit(int(failures>0))
