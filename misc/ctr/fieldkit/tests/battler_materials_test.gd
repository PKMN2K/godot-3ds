extends SceneTree
## Synthetic packet checks. Optionally pass a private project root with
## regenerated GLBs in models/ to exercise both storage modes.
const Materials = preload("res://mte/battler_materials.gd")
const Build = preload("res://mte/independent_build.gd")
const Context = preload("res://mte/context.gd")
var failures := 0

func check(ok: bool, label: String) -> bool:
	if not ok:
		failures+=1
		printerr("FAIL ",label)
	return ok

func fixture() -> PackedByteArray:
	var b := PackedByteArray()
	b.resize(600)
	var header := [Materials.MAGIC,600,344,3,1,1,1,320]
	for i in header.size(): b.encode_u32(i*4,header[i])
	b.encode_u32(32,3)
	b.encode_u32(48,1)
	for bank in 2:
		var at := 248+16*bank
		b.encode_u32(at,8)
		b.encode_u32(at+4,8)
		b.encode_u32(at+8,4)
		b.encode_u32(at+12,128*bank)
	b.encode_u32(280,9)
	b.encode_u32(288,3)
	b.encode_float(304,0.5)
	return b

func synthetic() -> void:
	var counts := PackedInt32Array([3])
	var b := fixture()
	check(Materials.validate(b,counts)==128,"one active palette")
	check(Materials.extract(PackedByteArray(),{},[]).is_empty(),"legacy GLB")
	check(Materials.validate(b,PackedInt32Array([6]))<0,"mesh size mismatch")
	for at in [0,4,8,12,16,20,24,28,32,48,248,276,280,284,288,292,304]:
		var copy := b.duplicate()
		copy.encode_u32(at,0xffffffff)
		check(Materials.validate(copy,counts)<0,"bad packet at "+str(at))
	var animation := Animation.new()
	animation.length=2.0/30
	var actions := {9:{"animation":animation}}
	check(Materials.timing(b,actions),"matching action")
	animation.length=0.5
	check(not Materials.timing(b,actions),"mismatched action")
	check(not Materials.timing(b,{}),"missing action")
	b.encode_u32(280,8)
	check(Materials.timing(b,{}),"archived transformation")
	b.encode_u32(36,1)
	b.encode_u32(44,0xff78ff21)
	check(Materials.portrait_mask(b,0),"no stencil volume in portrait")
	b.encode_u32(128,7)
	check(Materials.validate(b,counts)<0,"invalid texture stage")

func compile_model(name: String, inline_data: bool) -> Dictionary:
	var key := "species:check"
	var data := {"assets":{key:{"file":"models/"+name,"animated":true}}}
	var build := Build.new()
	build.asset_ids[key]=12
	build.buffer=StreamPeerBuffer.new()
	build.large=Build.Large.new()
	build.large.inline_data=inline_data
	var folder := OS.get_user_data_dir().path_join("packet-"+str(OS.get_process_id()))
	DirAccess.make_dir_recursive_absolute(folder)
	if not check(build.large.begin(folder,"",Callable()),build.large.error): return {}
	var result := {}
	if check(build._partners(data,[key]),name+" "+build.error):
		var desc := build.buffer.data_array
		check(desc.decode_u32(20)==7 and desc.decode_u32(24)>=32 and desc.decode_u32(28)==12,name+" material descriptor")
		build.large.file.close()
		var stream := FileAccess.get_file_as_bytes(build.large.root.path_join("stream.bin"))
		if not inline_data: stream=stream.slice(20)
		check(stream.size()==build.large.size,name+" stream length")
		result={"descriptor":desc,"stream":stream}
	DirAccess.remove_absolute(build.large.root.path_join("stream.bin"))
	DirAccess.remove_absolute(build.large.root)
	DirAccess.remove_absolute(folder)
	return result

func _initialize() -> void:
	synthetic()
	var args := OS.get_cmdline_user_args()
	var total := 0
	var clips := 0
	var bytes := 0
	if not args.is_empty():
		Context.root=args[0]
		var names := DirAccess.get_files_at(Context.root.path_join("models"))
		var shard := int(args[1]) if args.size()>1 else 0
		var shards := maxi(1,int(args[2])) if args.size()>2 else 1
		for i in names.size():
			var name := names[i]
			if i%shards!=shard or name.get_extension().to_lower()!="glb": continue
			var standard := compile_model(name,true)
			if standard.is_empty(): continue
			check(standard==compile_model(name,false),name+" storage parity")
			total+=1
			clips+=standard.descriptor.decode_u32(36)
			bytes+=standard.stream.size()
		check(total>0,"no regenerated GLBs found")
	print("Battler materials • models = ",total," clips = ",clips," bytes = ",bytes," failures = ",failures)
	quit(1 if failures else 0)
