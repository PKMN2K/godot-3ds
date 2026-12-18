extends SceneTree
## Run with -- <empty output folder> to create a dual-screen stress test CIA.
## The four highest slots are audible on the starting map and in battle.
const Bank = preload("res://mte/audio_bank.gd")
const Store = preload("res://mte/project_store.gd")
const Context = preload("res://mte/context.gd")
const Build = preload("res://mte/independent_build.gd")
const TONES := {"Music":440,"Cry":2000,"Effect":1200,"Fanfare":1600}
const ACTIONS := {"Music":"Play music","Cry":"Play cry","Effect":"Play effect","Fanfare":"Play fanfare"}
var failures := 0
var store := Store.new()
var bank := Bank.new()

func check(ok: bool, reason: String) -> void:
	if not ok:
		failures += 1
		printerr("FAIL ",reason)

func _initialize() -> void:
	_run.call_deferred()

func _tone(path: String, hz: int) -> PackedByteArray:
	var pcm := PackedByteArray()
	pcm.resize(144000)
	for i in 72000:
		# A short intro and an unreachable coda make bad loop seeks audible.
		var freq := hz if hz!=440 or i<7200 else (660 if i<24000 else 880)
		pcm.encode_s16(2*i,roundi(4200*sin(TAU*i*freq/24000)))
	check(Bank.Codec.wave(pcm).save_to_wav(path)==OK,"Prepare tone")
	return FileAccess.get_file_as_bytes(path)

func _unique(row: Dictionary, number: int) -> bool:
	var pcm := PackedByteArray()
	pcm.resize(240)
	pcm.encode_s16(0,number)
	var hash := HashingContext.new()
	hash.start(HashingContext.HASH_SHA256)
	hash.update(pcm)
	row.file = "audio/"+hash.finish().hex_encode()+".wav"
	row.seconds = 0.005
	return Bank.Codec.wave(pcm).save_to_wav(Context.root.path_join(row.file))==OK

func _link(area: String, id: String, slot: String, sound: String) -> void:
	bank.links[Bank.address(area,id,slot)] = {"area":area,"id":id,"slot":slot,"track":sound}

func _fixture(base: String, unique: bool) -> bool:
	if not store.create_independent(base.path_join("banks"),"Sound banks") or not bank.open(Context.root):
		return false
	var last := {}
	var masters := {}
	for kind in TONES:
		var id := bank.add(kind,kind,_tone(base.path_join("tone.wav"),TONES[kind]),"wav")
		if id.is_empty():
			return false
		last[kind] = id
		masters[kind] = bank.tracks[id]
		masters[kind].erase("slot")
		bank.tracks.erase(id)
	masters.Music.start = 0.307
	masters.Music.end = 0.987
	var maps := Context.read_table("maps")
	maps.start.events = [
		{"kind":"talk","id":"bell","name":"Bell","text":"Ring!","at":[12.5,10.5]},
		{"kind":"trainer","id":"scout","name":"Scout","at":[13.5,9.5]}]
	var counter := 0
	for kind in TONES:
		for i in Bank.LIMITS[kind]-1:
			var row: Dictionary = masters[kind].duplicate()
			row.start = 0
			row.end = 0
			if unique and not _unique(row,counter+1):
				return false
			var id := "a%016x" % counter
			bank.tracks[id] = row
			var key := "test%d" % (counter/256)
			if not maps.has(key):
				maps[key] = {"name":key,"bounds":[0,0,18,18],"spawn":[17.5,17.5],"events":[],"encounters":[]}
			maps[key].events.append({"kind":"talk","id":id,"at":[counter%16+0.5,(counter/16)%16+0.5]})
			_link("event",JSON.stringify([key,id,1]),ACTIONS[kind],id)
			counter += 1
		bank.tracks[last[kind]] = masters[kind]
	_link("map","start","Default",last.Music)
	_link("map","test0","Keep previous music","")
	_link("event",JSON.stringify(["start","bell",1]),"Play effect",last.Effect)
	_link("event",JSON.stringify(["start","scout",1]),"Play fanfare",last.Fanfare)
	_link("cry","moss","",last.Cry)
	if not store._json(Context.table_path("maps"),maps) or not bank.save():
		return false
	var slots := {}
	for row in bank.tracks.values():
		slots[Bank.clip_id(row)] = true
	check(slots.size()==11264 and slots.has(1) and slots.has(11264) and not slots.has(0),"Distinct runtime slots")
	for kind in TONES:
		check(masters[kind].slot==Bank.LIMITS[kind],"Last "+kind+" slot")
		check(bank.add("Extra",kind,PackedByteArray(),"wav")=="" and "full" in bank.error,"Overflow "+kind)
		check(not bank.remove_unused(last[kind]),"Protect assigned "+kind)
	return true

func _run() -> void:
	var args := OS.get_cmdline_user_args()
	var base := ProjectSettings.globalize_path("user://banks-"+Crypto.new().generate_random_bytes(8).hex_encode())
	DirAccess.make_dir_recursive_absolute(base)
	for n in [1,2,3,1016,1017,1018,2034,2035]:
		var data := PackedByteArray()
		data.resize(n*2)
		var encoded := Bank.Codec.compress_ima(data)
		check(encoded.size()==Bank.Codec.compressed_size(n) and encoded.count(0)==encoded.size(),"Tail at "+str(n))
	if _fixture(base,not args.is_empty()):
		var builder := Build.new()
		if args:
			var pack := base.path_join("banks.mtepack")
			check(store.pack(pack),store.error)
			check(store.restore(pack,base.path_join("copy")),store.error)
			check(builder.build(args[0].path_join("banks.cia")),builder.error)
			check(builder.audio.order.size()==Bank.TOTAL,"All recordings included")
		else:
			check(builder.compile_world(),builder.error)
			check(builder.audio.order.size()==4,"Aliases share four compressed streams")
			check(builder.audio.bytes==4*Bank.Codec.compressed_size(72000),"Compressed byte budget")
		check(builder.audio.tracks.size()==Bank.TOTAL and builder.audio.usage==Bank.LIMITS,"Reload all banks")
		print("Sound slots ",builder.audio.tracks.size()," streams ",builder.audio.order.size()," compressed bytes ",builder.audio.bytes)
	else:
		check(false,"Full fixture "+bank.error+" "+store.error)
	Context.root = ""
	Context.project_id = ""
	store._clean(base)
	print("Sound bank tests ",failures," failures")
	quit(int(failures>0))
