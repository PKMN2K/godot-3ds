extends RefCounted
## IDs refer to editable library entries. Separate entries may reference the
## same immutable recording with different pitch, speed and loop settings.
const Codec = preload("audio_codec.gd")
const FILE := "data/audio.json"
const MAGIC := 0x3141554d
const KINDS := ["Music","Cry","Fanfare","Effect"]
const MAP := ["Default","Day","Night","Cycling","Surfing","Wild battle","Keep previous music"]
const TRAINER := ["Encounter","Battle","Victory","Defeat"]
const COMMAND := ["None","Play music","Stop music","Fade in","Fade out","Play fanfare","Pause","Resume","Restore map music","Play effect","Play cry","Start cycling","Start surfing","Walk"]
const NEED_TRACK := [1,3,5,9,10]
var root := ""
var error := ""
var tracks := {}
var links := {}
var stamp := ""
var codec := Codec.new()
var bytes := 0
var order := []

static func valid_file(path: String) -> bool:
	return path==FILE or (path.begins_with("audio/") and path.length()==74 and path.ends_with(".wav") and path.substr(6,64).is_valid_hex_number(false) and path.substr(6,64).hex_decode().size()==32)

func fail(message: String) -> bool:
	error = message
	return false

func open(dir: String) -> bool:
	root = dir
	var folder := DirAccess.open(dir)
	if not folder or folder.is_link("audio") or folder.is_link("data") or folder.is_link(FILE):
		return fail("Choose a local project without linked audio folders.")
	var path := root.path_join(FILE)
	if not FileAccess.file_exists(path):
		return true
	stamp = FileAccess.get_sha256(path)
	var data = JSON.parse_string(FileAccess.get_file_as_string(path))
	if not data is Dictionary or data.get("version")!=1 or not data.get("tracks") is Dictionary or not data.get("links") is Dictionary:
		return fail("Cannot read the audio library. Restore a checkpoint.")
	tracks = data.tracks
	links = data.links
	if tracks.size()>1024 or links.size()>20000:
		return fail("Audio project exceeds 1,024 clips or 20,000 assignments.")
	for id in tracks:
		if id.length()!=17 or not id.begins_with("a") or not id.substr(1).is_valid_hex_number(false) or not tracks[id] is Dictionary or not valid(tracks[id]):
			return fail("Check the recording and settings for "+str(id))
	for key in links:
		var row = links[key]
		if not row is Dictionary or not row.get("id") is String or not row.get("slot") is String or row.get("area") not in ["cry","map","trainer","event","card","zone"] or not row.get("track") is String or key!=address(row.area,row.id,row.slot) or (row.track!="" and not tracks.has(row.track)):
			return fail("Check the audio assignment for "+str(key))
	return true

static func valid(row: Dictionary) -> bool:
	if not row.get("file") is String or not valid_file(row.file) or row.file==FILE or not row.get("name") is String or row.name.strip_edges().is_empty() or row.name.length()>80 or row.get("kind") not in KINDS or not row.get("loop") is bool:
		return false
	for k in ["pitch","speed","volume","start","end","fade","seconds"]:
		if typeof(row.get(k)) not in [TYPE_FLOAT,TYPE_INT] or not is_finite(row[k]):
			return false
	return row.seconds>0 and row.seconds<=600 and abs(row.pitch)<=12 and row.speed>=0.5 and row.speed<=2 and row.seconds/row.speed<=600.001 and row.volume>=0 and row.volume<=200 and row.fade>=0 and row.fade<=10 and row.start>=0 and row.start<row.seconds/row.speed and (row.end==0 or (row.end>row.start and row.end<=row.seconds/row.speed+0.0001))

func save() -> bool:
	var path := root.path_join(FILE)
	if (FileAccess.get_sha256(path) if FileAccess.file_exists(path) else "")!=stamp:
		return fail("The audio library changed. Reopen Music to load the latest edits.")
	for row in tracks.values():
		if not valid(row):
			return fail("Check the name and loop points. Times use the edited duration.")
	var temp := path+".tmp-"+Crypto.new().generate_random_bytes(10).hex_encode()
	var file := FileAccess.open(temp,FileAccess.WRITE)
	if not file:
		return fail("Cannot write to the project.")
	var data := JSON.stringify({"version":1,"tracks":tracks,"links":links},"\t",true,true)
	file.store_string(data)
	file.close()
	if FileAccess.get_file_as_string(temp)!=data or DirAccess.rename_absolute(temp,path)!=OK:
		DirAccess.remove_absolute(temp)
		return fail("Could not save the audio library.")
	stamp = FileAccess.get_sha256(path)
	error = ""
	return true

func add(name: String, kind: String, data: PackedByteArray, ext: String) -> String:
	if tracks.size()>=1024 or not kind in KINDS:
		fail("This library supports 1,024 tracks.")
		return ""
	var pcm := codec.decode(data,ext)
	if pcm.is_empty() or pcm.size()%2:
		fail(codec.error)
		return ""
	var hash := HashingContext.new()
	hash.start(HashingContext.HASH_SHA256)
	hash.update(pcm)
	var rel := "audio/"+hash.finish().hex_encode()+".wav"
	var path := root.path_join(rel)
	if DirAccess.make_dir_recursive_absolute(path.get_base_dir())!=OK or DirAccess.open(root).is_link(rel):
		fail("Cannot create a local audio folder.")
		return ""
	if not FileAccess.file_exists(path) and Codec.wave(pcm).save_to_wav(path)!=OK:
		fail("Unable to copy this recording into the project.")
		return ""
	var id := "a"+Crypto.new().generate_random_bytes(8).hex_encode()
	tracks[id] = {"name":name.strip_edges().left(80),"file":rel,"kind":kind,"pitch":0,"speed":1.0,"volume":100,"fade":0.0,"loop":kind=="Music","start":codec.loop_start,"end":codec.loop_end,"seconds":pcm.size()/48000.0}
	if not save():
		tracks.erase(id)
		return ""
	return id

func samples(row: Dictionary) -> PackedByteArray:
	if valid(row) and not DirAccess.open(root).is_link(row.file):
		var f := FileAccess.open(root.path_join(row.file),FileAccess.READ)
		if f and f.get_length()<=30000000:
			var pcm := codec.decode(f.get_buffer(f.get_length()),"wav")
			if not pcm.is_empty() and pcm.size()==roundi(row.seconds*24000)*2:
				var hash := HashingContext.new()
				hash.start(HashingContext.HASH_SHA256)
				hash.update(pcm)
				if hash.finish().hex_encode()==row.file.substr(6,64):
					return Codec.render(pcm,row)
	fail("Missing or damaged recording. Restore "+row.name+" from a checkpoint.")
	return PackedByteArray()

static func address(area: String, id: String, slot: String) -> String:
	return JSON.stringify([area,id,"" if area in ["event","zone"] else slot])

func assign(area: String, id: String, slot: String, track: String, restore := false) -> bool:
	var key := address(area,id,slot)
	var prior := links.duplicate(true)
	if restore:
		links.erase(key)
	elif track=="" or tracks.has(track):
		links[key] = {"area":area,"id":id,"slot":slot,"track":track}
	else:
		return fail("Select an existing sound.")
	if save():
		return true
	links = prior
	return false

static func events(maps: Dictionary) -> Dictionary:
	var result := {}
	for key in maps:
		var seen := {}
		var list: Array = maps[key].events
		for i in list.size():
			var event: Dictionary = list[i]
			var id: String = event.id
			seen[id] = seen.get(id,0)+1
			result[JSON.stringify([key,id,seen[id]])] = [maps.keys().find(key),i,maps[key].name+"  /  "+str(event.get("name",id))+"  "+str(event.at)]
	return result

func compile(out: StreamPeerBuffer, species: Dictionary, maps: Dictionary, trainers: Dictionary) -> bool:
	bytes = 0
	order.clear()
	if links.is_empty():
		return true
	var all_events := events(maps)
	var rules := []
	for r in links.values():
		var who := -1
		var sub := -1
		var kind := ["cry","map","trainer","event"].find(r.area)
		if r.track and not order.has(r.track):
			order.append(r.track)
		var index := order.find(r.track)+1
		match kind:
			0:
				who = species.keys().find(r.id)
				sub = 0
			1:
				who = maps.keys().find(r.id)
				sub = MAP.find(r.slot)
				if sub==6:
					index = 1
			2:
				who = trainers.keys().find(r.id)
				sub = TRAINER.find(r.slot)
			3:
				if all_events.has(r.id) and COMMAND.has(r.slot):
					who = all_events[r.id][0]
					sub = 16*all_events[r.id][1]+COMMAND.find(r.slot)
					if sub%16 not in NEED_TRACK:
						index = 0
		if who<0 or sub<0 or (index==0 and (kind!=3 or sub%16 in NEED_TRACK)):
			return fail("Remove or reassign the missing audio target "+r.id+" in Music.")
		rules.append([kind,who,sub,index])
	if order.is_empty():
		return true
	out.put_u32(MAGIC)
	out.put_u32(order.size())
	for id in order:
		var r: Dictionary = tracks[id]
		var n := roundi(roundi(r.seconds*24000)/float(r.speed))
		var start := int(r.start*24000) if r.loop else 0
		var end := mini(n,int(r.end*24000)) if r.loop and r.end else n
		if start>=end or n<1:
			return fail("Invalid loop in "+r.name)
		for v in [n,start,end,roundi(r.fade*24000),int(r.loop)]:
			out.put_u32(v)
		bytes += n*2
	if bytes>256*1024*1024:
		return fail("Assigned audio exceeds 256 MiB. Trim longer tracks.")
	out.put_u32(rules.size())
	for rule in rules:
		for value in rule:
			out.put_u32(value)
	return true

func append_to(path: String) -> bool:
	if not bytes:
		return true
	var f := FileAccess.open(path,FileAccess.READ_WRITE)
	if not f:
		return fail("Cannot stage audio.")
	f.seek_end()
	var base := f.get_position()
	for id in order:
		var pcm := samples(tracks[id])
		if pcm.is_empty():
			return false
		f.store_buffer(pcm)
	f.store_32(base)
	f.store_32(MAGIC)
	f.flush()
	return (f.get_error()==OK and f.get_length()==base+bytes+8) or fail("Could not finish writing the soundtrack.")
