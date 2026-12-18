extends RefCounted
## Only the trusted editor supplies the host executables. No path from
## project data is passed to either bannertool or makerom.
const Art = preload("home_art.gd")
const Audio = preload("audio_bank.gd")
const Images = preload("independent_art.gd")
const Store = preload("project_store.gd")
const Context = preload("context.gd")
const Project = preload("independent.gd")
const FILES := ["icon.smdh","banner.bnr"]
const MAX_SAMPLES := 60000 # 2.5 s at 24 kHz
var error := ""
var images := {}
var sources := {}
var backgrounds := {}

static func tools_dir() -> String:
	if OS.has_environment("MTE_CTR_HOME"):
		return OS.get_environment("MTE_CTR_HOME")
	return ProjectSettings.globalize_path("res://../ctr").simplify_path()

func fail(message: String) -> bool:
	error = message
	return false

func load_sources(cfg: Dictionary, art: Images) -> bool:
	sources.clear()
	backgrounds.clear()
	for key in Art.SIZES:
		var ref: Dictionary = cfg.standalone.assets.get(key,{})
		if ref.is_empty(): continue
		var entry := art.resolve(ref)
		if entry.is_empty(): return fail("HOME Menu • "+art.error)
		sources[key] = entry.tex
	return true

func compose(cfg: Dictionary) -> void:
	var options: Dictionary = cfg.standalone.get("home_menu",{})
	images = Art.icons(sources,options,backgrounds)
	var row: Dictionary = options.get("banner",{})
	if sources.has("banner") and backgrounds.has("banner") and backgrounds.banner.options==row:
		images.banner = backgrounds.banner.image
	else:
		images.banner = Art.banner(cfg.title,sources.get("banner"),images.icon,row)
		if sources.has("banner"): backgrounds.banner = {"options":row.duplicate(),"image":images.banner}

static func _morton(x: int, y: int) -> int:
	var out := 0
	for n in 3:
		out |= ((x>>n)&1)<<(2*n)
		out |= ((y>>n)&1)<<(2*n+1)
	return out

# Retain MTE's native SMDH encoder. This permits independent 24 px edits
# and keeps all UTF-16 titles and publisher strings off the command line.
func smdh(title: String, publisher: String) -> PackedByteArray:
	var bytes := PackedByteArray()
	bytes.resize(0x36c0)
	bytes.encode_u32(0,0x48444d53)
	var name := title.to_utf16_buffer()
	var author := publisher.to_utf16_buffer()
	for lang in 16:
		var off := 8+512*lang
		for j in name.size():
			bytes[off+j] = name[j]
			bytes[off+128+j] = name[j]
		for j in author.size():
			bytes[off+384+j] = author[j]
	bytes.encode_u32(0x2018,0x7fffffff)
	bytes.encode_u32(0x2028,1)
	for edge in [24,48]:
		var img: Image = images.icon_small if edge==24 else images.icon
		var offset := 0x2040 if edge==24 else 0x24c0
		for y in edge:
			for x in edge:
				var pixel: int = ((y>>3)*(edge>>3)+(x>>3))*64+_morton(x,y)
				var c := img.get_pixel(x,y)
				bytes.encode_u16(offset+2*pixel,((c.r8>>3)<<11)|((c.g8>>2)<<5)|(c.b8>>3))
	return bytes

func sound(bank: Audio, id: String) -> PackedByteArray:
	var pcm := PackedByteArray()
	if id=="":
		pcm.resize(4800)
	elif not bank.tracks.has(id):
		fail("Select another sound or Silence in Presentation → HOME Menu banner & icon.")
	else:
		pcm = bank.samples(bank.tracks[id])
		if pcm.is_empty():
			fail(bank.error)
		elif pcm.size()>2*MAX_SAMPLES:
			pcm.resize(2*MAX_SAMPLES)
			for i in 1200:
				var offset := pcm.size()-2*(1+i)
				pcm.encode_s16(offset,roundi(pcm.decode_s16(offset)*i/1200.0))
	return pcm

# The project library uses mono PCM. HOME Menu banners require two
# channels, including for the silent cue. Preserve the original pitch
# and duration by putting each 16-bit sample in both channels.
static func stereo_wave(pcm: PackedByteArray) -> AudioStreamWAV:
	var stereo := PackedByteArray()
	stereo.resize(pcm.size()*2)
	for i in range(0,pcm.size(),2):
		var sample := pcm.decode_u16(i)
		stereo.encode_u32(2*i,sample|(sample<<16))
	var clip := Audio.Codec.wave(stereo)
	clip.stereo = true
	return clip

# Check the uncompressed model size and both audio channels. A CIA can
# install and run in an emulator even when its HOME Menu asset is unusable.
func check_banner(bnr: String, pcm: PackedByteArray) -> bool:
	var file := FileAccess.open(bnr,FileAccess.READ)
	if not file or file.get_length()<0x100 or file.get_length()>0x80000 or file.get_32()!=0x444d4243:
		return fail("Invalid or oversized HOME Menu banner.")
	file.seek(8)
	var model := file.get_32()
	file.seek(0x84)
	var wave := file.get_32()
	if model!=0x88 or wave<=model+4 or wave+64>file.get_length():
		return fail("Missing HOME Menu model or sound.")
	file.seek(model)
	var lz := file.get_32()
	if (lz&255)!=0x11 or (lz>>8)<0x10000 or (lz>>8)>0x80000: return fail("Invalid banner graphics.")
	file.seek(wave)
	var w := file.get_buffer(file.get_length()-wave)
	if w.decode_u32(0)!=0x56415743 or w.decode_u32(12)!=w.size():
		return fail("Incomplete HOME Menu sound.")
	var info := w.decode_u32(24)
	var data := w.decode_u32(36)
	if info<44 or info+48>data or data+8>w.size() or w.decode_u32(info)!=0x4f464e49 or w.decode_u32(data)!=0x41544144:
		return fail("Invalid HOME Menu sound blocks.")
	var count := w.decode_u32(info+20)
	if w[info+8]!=1 or w[info+9]!=0 or w.decode_u32(info+12)!=Audio.Codec.RATE or count<1 or count>MAX_SAMPLES or count*2!=pcm.size():
		return fail("Invalid HOME Menu sound format or duration.")
	var table := info+28
	if w.decode_u32(table)!=2: return fail("The HOME Menu sound must have two channels.")
	var previous_end := data+8
	for channel in 2:
		var ref := table+w.decode_u32(table+8+8*channel)
		if ref<table+20 or ref+8>data: return fail("Invalid HOME Menu channel record.")
		var start := data+8+w.decode_u32(ref+4)
		if start<previous_end or start+pcm.size()>w.size() or w.slice(start,start+pcm.size())!=pcm:
			return fail("The packaged HOME Menu sound differs from the selected clip.")
		previous_end = start+pcm.size()
	return true

func stage(folder: String, cfg: Dictionary, art: Images, bank: Audio) -> bool:
	error = ""
	var tool := tools_dir().path_join("bannertool.exe" if OS.has_feature("windows") else "bannertool")
	if not FileAccess.file_exists(tool):
		return fail("Missing ctr/bannertool. Extract the complete MTE-OR editor and keep its ctr folder beside fieldkit.")
	if not Project.label(cfg.title,63) or not Project.label(cfg.standalone.publisher,63):
		return fail("Give the game a title and publisher of 1–63 UTF-16 characters.")
	var options: Dictionary = cfg.standalone.get("home_menu",{})
	var issue := Art.validate(options)
	if issue: return fail(issue)
	if not load_sources(cfg,art): return false
	compose(cfg)
	var pcm := sound(bank,options.get("sound",""))
	if pcm.is_empty(): return false
	var picture := folder.path_join("banner.png")
	var audio := folder.path_join("sound.wav")
	var bnr := folder.path_join("banner.bnr")
	if images.banner.save_png(picture)!=OK or stereo_wave(pcm).save_to_wav(audio)!=OK:
		return fail("Could not write the HOME Menu picture or sound.")
	if not Store.new()._write(folder.path_join("icon.smdh"),smdh(cfg.title,cfg.standalone.publisher)):
		return fail("Could not write the HOME Menu icon.")
	var log := []
	var rc := OS.execute(tool,["makebanner","-i",picture,"-a",audio,"-o",bnr],log,true)
	if rc!=0 or not FileAccess.file_exists(bnr):
		return fail("bannertool failed (%d). %s" % [rc,"\n".join(log).right(450)])
	return check_banner(bnr,pcm)

# Verify the finished application itself, after possible large-CIA assembly.
# Seek directly to ExeFS without reading game data or secondary contents.
func verify(file: FileAccess, content: int, folder: String) -> bool:
	file.seek(content+0x1a0)
	var base := content+file.get_32()*512
	var length := file.get_32()*512
	if length<512 or base+length>file.get_length(): return fail("Incomplete ExeFS.")
	# makerom also stores the icon after the 0x400-byte CIA metadata header.
	file.seek(20)
	if file.get_32()!=0x3ac0: return fail("Missing CIA icon metadata.")
	file.seek_end(-0x36c0)
	if file.get_buffer(0x36c0)!=FileAccess.get_file_as_bytes(folder.path_join("icon.smdh")):
		return fail("The installer's icon does not match the application.")
	var expected := {"icon":"icon.smdh","banner":"banner.bnr"}
	for i in 10:
		file.seek(base+16*i)
		var name := file.get_buffer(8).get_string_from_ascii()
		if not expected.has(name): continue
		var offset := 512+file.get_32()
		var count := file.get_32()
		var data := FileAccess.get_file_as_bytes(folder.path_join(expected[name]))
		if count==0 or count!=data.size() or offset+count>length: return fail("Invalid packaged "+name+".")
		file.seek(base+offset)
		if file.get_buffer(count)!=data: return fail("Packaged "+name+" does not match the preview.")
		expected.erase(name)
	return expected.is_empty() or fail("HOME Menu artwork is missing from the CIA.")

func export_zip(path: String, cfg: Dictionary) -> bool:
	if path.get_extension().to_lower()!="zip" or FileAccess.file_exists(path) or DirAccess.dir_exists_absolute(path):
		return fail("Choose a new .zip filename. Existing files are kept.")
	var folder := path+".work-"+Crypto.new().generate_random_bytes(8).hex_encode()
	if DirAccess.make_dir_absolute(folder)!=OK: return fail("Choose a writable folder.")
	var bank := Audio.new()
	var ok := bank.open(Context.root)
	if not ok: fail(bank.error)
	if ok: ok = stage(folder,cfg,Images.new(),bank)
	if ok: ok = _archive(folder,path)
	Store.new()._clean(folder)
	return ok

func _archive(folder: String, path: String) -> bool:
	var zip := ZIPPacker.new()
	var output := folder.path_join("art.zip")
	if zip.open(output)!=OK: return fail("Could not start the HOME Menu ZIP.")
	var files := {"icon-48.png":images.icon.save_png_to_buffer(),"icon-24.png":images.icon_small.save_png_to_buffer()}
	for name in FILES+["banner.png","sound.wav"]:
		files[name] = FileAccess.get_file_as_bytes(folder.path_join(name))
	for name in files:
		if files[name].is_empty() or zip.start_file(name)!=OK or zip.write_file(files[name])!=OK or zip.close_file()!=OK:
			zip.close()
			return fail("Could not add "+name+" to the ZIP.")
	if zip.close()!=OK or FileAccess.file_exists(path) or DirAccess.rename_absolute(output,path)!=OK:
		return fail("Could not finish the ZIP. Choose a new, writable destination.")
	return true
