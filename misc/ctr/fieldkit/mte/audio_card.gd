extends RefCounted
## This bridge passes numbered destinations and canonical PCM only. MapWorkshop
## derives cry and stream references again from the disposable build.
const Bank = preload("audio_bank.gd")
const Maps = preload("map_tools.gd")
const Pokemon = preload("pokemon_card.gd")
var tracks := {}
var cries := {}
var zones := {}
var places := {}
var names := {}
var path := ""
var image
var error := ""
var stage := ""

func catalog(card, source: String) -> bool:
	image = card
	path = source
	var output := Pokemon._temp()
	var report := Maps.run("audio-read",[ProjectSettings.globalize_path(path),output])
	if not report.ok or not FileAccess.file_exists(output):
		error = report.message
		DirAccess.remove_absolute(output)
		return false
	var data := FileAccess.get_file_as_string(output)
	DirAccess.remove_absolute(output)
	for line in data.split("\n",false):
		var parts := line.split("\t")
		match parts[0]:
			"track": tracks[parts[1]] = parts[2]
			"cry":
				cries[parts[1]] = int(parts[2])
				names[parts[1]] = parts[3]
			"zone":
				zones[parts[1]] = parts[2]
				places[parts[1]] = parts[3]+"  ·  Map "+parts[1]
	var index := root_index()
	if index:
		for row in index.split("\n",false):
			var fields := row.split("\t")
			if fields.size()>=2 and fields[0].is_valid_int() and not places.has(fields[0]):
				places[fields[0]] = fields[1]+"  ·  Map "+fields[0]
				zones[fields[0]] = ""
	return not tracks.is_empty()

func root_index() -> String:
	var dir := preload("context.gd").root
	var file := dir.path_join(Maps.INDEX)
	if FileAccess.file_exists(dir.path_join(Maps.DELTA)) and FileAccess.file_exists(file) and not DirAccess.open(dir).is_link("MapWork") and not DirAccess.open(dir).is_link(Maps.INDEX):
		return FileAccess.get_file_as_string(file)
	return ""

func original(cry: bool, id: String) -> PackedByteArray:
	var src := FileAccess.open(path,FileAccess.READ)
	var name: String = "a/1/0/0" if cry else tracks.get(id,"")
	if not src or not image.files.has(name):
		return PackedByteArray()
	var entry: Array = image.files[name]
	var base: int = image._data+entry[0]
	src.seek(base)
	if not cry:
		return src.get_buffer(mini(entry[1],67108864))
	if not cries.has(id):
		return PackedByteArray()
	src.seek(base+16)
	var offset := src.get_32()
	src.seek(base+52+4594*4+16*cries[id]+4)
	var pos := offset+src.get_32()+128
	src.seek(base+pos+12)
	var size := src.get_32()
	if size>1000000 or pos+size>entry[1]:
		return PackedByteArray()
	src.seek(base+pos)
	return src.get_buffer(size)

func prepare(root: String) -> bool:
	if root.is_empty() or not FileAccess.file_exists(root.path_join(Bank.FILE)):
		return true
	var bank := Bank.new()
	if not bank.open(root):
		error = bank.error
		return false
	if bank.links.is_empty():
		return true
	stage = Pokemon._temp()
	if DirAccess.make_dir_absolute(stage)!=OK:
		error = "Unable to stage the soundtrack."
		stage = ""
		return false
	var rows := PackedStringArray()
	for link in bank.links.values():
		if link.area=="zone":
			if not link.slot.is_valid_int() or not link.id.is_valid_int():
				error = "Select a valid map or music slot."
				return false
			rows.append("%s\t%s\t%s" % [link.area,link.id,link.slot])
			continue
		if not link.area in ["card","cry"] or not link.id.is_valid_int() or not bank.tracks.has(link.track):
			error = "Choose a recording for "+link.id
			return false
		var row: Dictionary = bank.tracks[link.track]
		var pcm := bank.samples(row)
		if pcm.is_empty():
			error = bank.error
			return false
		var file := FileAccess.open(stage.path_join(link.track+".pcm"),FileAccess.WRITE)
		if not file:
			error = "Cannot stage "+row.name
			return false
		file.store_buffer(pcm)
		file.close()
		var n := mini(pcm.size()/2,int(row.end*24000)) if row.loop and row.end else pcm.size()/2
		rows.append("%s\t%s\t%s\t%d\t%d\t%d" % [link.area,link.id,link.track,int(row.start*24000) if row.loop else -1,n,int(row.fade*24000)])
	var f := FileAccess.open(stage.path_join("audio.tsv"),FileAccess.WRITE)
	if not f:
		error = "Could not stage sound assignments."
		return false
	f.store_string("\n".join(rows))
	f.close()
	if FileAccess.get_file_as_string(stage.path_join("audio.tsv"))!="\n".join(rows):
		error = "Could not verify the staged audio plan."
		return false
	return true

func clear() -> void:
	if stage.is_empty():
		return
	var dir := DirAccess.open(stage)
	if dir:
		for name in dir.get_files():
			dir.remove(name)
	DirAccess.remove_absolute(stage)
	stage = ""
