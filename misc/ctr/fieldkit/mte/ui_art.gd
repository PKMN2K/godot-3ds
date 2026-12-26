extends RefCounted
## A theme stores assigned PNGs and ink choices. Keep source-derived themes private.
const Slots = preload("ui_slots.gd")
const FILE := "data/ui.mteui"
const MAX := 64 * 1024 * 1024
const MAX_PNG := 5 * 1024 * 1024
const MAGIC := 0x3149554d # MUI1
const OPAQUE := ["L8","L4","RGB565","RGB8","ETC1"]
const GROUPS := {
	0:"Party",2:"Party",4:"Battle",5:"Battle",11:"Field",15:"Options",19:"Keyboard",
	24:"Field",33:"Battle scenes",41:"Save",61:"Bag",67:"World Map",68:"World Map",
	69:"Title",70:"Save",94:"Dialog",98:"Field",103:"PC Storage",107:"Shop",
	109:"Trainer Card",142:"PC Storage",212:"Types and status",213:"Battle",
	235:"Pokédex",243:"Field",244:"Field",245:"Pokédex",246:"Field",247:"World Map",
	248:"Pokédex",249:"Field"
}
# Optional 3 x 4 lower-screen pages. Kept separate from cartridge texture IDs.
const FIELD_PAGES := "field-book.png"
const PAGE_SIZE := Vector2i(960,960)
# Only a reviewed project ARM build may extend the standalone layout table.
# Its bytes are input to makerom. The editor never executes a theme program.
const PROGRAM := "field.arm"
const PROGRAM_SHA256 := "3bc6690ae6a00fb6de176cedf429e5514ef539597597defdd56f5557f99a3c49"
var field_program := PackedByteArray()
var field_pages := PackedByteArray()
var edits := {}
var error := ""
var skipped := 0
var slots := Slots.profile()
var card := false

func _fail(why: String) -> bool:
	error = why
	return false

static func _marker(ctr: bool) -> String:
	return "MTE-UI-1.ctr" if ctr else "MTE-UI-1.own"

static func _key(key: String, ctr: bool) -> bool:
	if not ctr: key = key.trim_suffix("_s")
	var parts := key.split("_")
	if parts.size()!=5 or parts[0]!="or": return false
	for i in range(1,5):
		if parts[i].length()>5 or not parts[i].is_valid_int() or str(int(parts[i]))!=parts[i] or int(parts[i])<0 or int(parts[i])>[0,999,65535,31,65535][i]:
			return false
	return true

func catalog(tsv: String) -> bool:
	var table := {}
	var shared := Slots.profile()
	for line in tsv.split("\n",false):
		var s := line.split("\t")
		if s.size()!=6 or not _key(s[0],true) or table.has(s[0]):
			return _fail("Invalid UI catalog. Check your MapWorkshop installation.")
		var pieces := s[0].split("_")
		var group: String = GROUPS.get(int(pieces[1]),"Other layouts")
		var batch := "%03d / %s / %s" % [int(pieces[1]),pieces[2],pieces[3]]
		var label := s[2].capitalize()
		if shared.has(s[0]):
			label = shared[s[0]].label
			group = shared[s[0]].group
		if int(pieces[1])>=212 and pieces[3]=="2": label += " · EN"
		var dims := Vector2i(int(s[3]),int(s[4]))
		if shared.has(s[0]) and dims!=shared[s[0]].size:
			return _fail("Unexpected Rev 2 dimensions for "+s[2])
		table[s[0]] = {"group":group,"size":dims,"format":s[5],"label":label,
			"details":s[2]+".bclim   ·   "+batch+("   ·   "+s[1] if s[1] else "")}
	if table.is_empty(): return _fail("No supported layout textures found.")
	slots = table
	card = true
	return true

static func byte_size(png: PackedByteArray) -> Vector2i:
	if png.size()<33 or png.size()>MAX_PNG or png.slice(0,8).hex_encode()!="89504e470d0a1a0a" or png.slice(12,16).hex_encode()!="49484452":
		return Vector2i.ZERO
	return Vector2i(png.slice(16,20).hex_encode().hex_to_int(),png.slice(20,24).hex_encode().hex_to_int())

static func image(png: PackedByteArray) -> Image:
	var dims := byte_size(png)
	if dims.x<1 or dims.y<1 or dims.x>1024 or dims.y>1024: return null
	var im := Image.new()
	if im.load_png_from_buffer(png)!=OK or im.get_size()!=dims: return null
	im.convert(Image.FORMAT_RGBA8)
	return im

func inspect_png(key: String, png: PackedByteArray, info: Dictionary) -> String:
	var actual := byte_size(png)
	if actual==Vector2i.ZERO: return "Choose a valid PNG up to 5 MiB."
	if not info.is_empty() and actual!=info.size:
		return "%s needs %d × %d px. This PNG is %d × %d px." % [info.label,info.size.x,info.size.y,actual.x,actual.y]
	var im := image(png)
	if not im: return "Unreadable PNG for "+key
	if not im.get_used_rect().has_area(): return "The PNG is completely transparent."
	var fmt: String = info.get("format","")
	if fmt in OPAQUE and im.detect_alpha()!=Image.ALPHA_NONE:
		return info.label+" uses "+fmt+". Flatten transparency before importing."
	return ""

func assign(key: String, png: PackedByteArray, ink := 0) -> bool:
	if not slots.has(key): return _fail("Choose a UI slot.")
	error = inspect_png(key,png,slots[key])
	if not error.is_empty(): return false
	edits[key] = {"png":png,"ink":0 if card else ink}
	return true

static func source_ink(id: int) -> int:
	return 3 if id in [2,4,6,20,21,22] else 0

# Stage the complete change before touching the user's draft. The six optional
# highlight variants already fall back to the base slot in the runtime.
func fill_from_ruby(archive: ZIPReader) -> bool:
	error=""
	if card or not archive: return _fail("Read a Ruby template archive in standalone first.")
	var catalog_art=get_script().new()
	if not catalog_art.catalog(archive.read_file("index.tsv",true).get_string_from_utf8()):
		return _fail(catalog_art.error)
	var draft:={}
	for key in slots:
		if key.ends_with("_s") or edits.has(key): continue
		var info: Dictionary=slots[key]
		if not catalog_art.slots.has(key) or catalog_art.slots[key].format!=info.format:
			return _fail("Missing or incompatible Ruby template for "+info.label)
		var png:=archive.read_file(key+".png",true)
		error=inspect_png(key,png,info)
		if error: return false
		draft[key]={"png":png,"ink":source_ink(info.id)}
	edits.merge(draft)
	return true

# Bound individual entries and total expansion before opening a theme.
static func _limits(path: String) -> bool:
	var f := FileAccess.open(path,FileAccess.READ)
	if not f or f.get_length()<22 or f.get_length()>MAX: return false
	var end := f.get_length()-22
	f.seek(end)
	if f.get_32()!=0x06054b50 or f.get_32()!=0: return false
	var n := f.get_16()
	if n<2 or n>8193 or f.get_16()!=n: return false
	var size := f.get_32()
	var pos := f.get_32()
	if f.get_16()!=0 or pos+size!=end: return false
	var total := 0
	for i in n:
		f.seek(pos)
		if pos+46>end or f.get_32()!=0x02014b50: return false
		f.seek(pos+24)
		var bytes := f.get_32()
		total += bytes
		if bytes<1 or bytes>MAX_PNG or total>MAX: return false
		pos += 46+f.get_16()+f.get_16()+f.get_16()
		if pos>end: return false
	return pos==end

static func approved_program(bytes: PackedByteArray) -> bool:
	if bytes.is_empty() or bytes.size()>MAX_PNG: return false
	var digest := HashingContext.new()
	return digest.start(HashingContext.HASH_SHA256)==OK and digest.update(bytes)==OK and digest.finish().hex_encode()==PROGRAM_SHA256

func read_theme(path: String, importing := false) -> bool:
	error = ""
	skipped = 0
	var z := ZIPReader.new()
	if not _limits(path) or z.open(path)!=OK: return _fail("Invalid or oversized MTE-OR UI theme.")
	var names := z.get_files()
	var source := names.has(_marker(true))
	var marker := _marker(source)
	if not names.has(marker) or (not importing and source!=card) or z.read_file(marker,true).get_string_from_utf8()!="UI1":
		z.close()
		return _fail("Wrong theme format or project target.")
	var seen := {}
	var draft := {}
	var pages := PackedByteArray()
	var arm := PackedByteArray()
	var pixels := 0
	var standalone := Slots.profile()
	for name in names:
		if name==marker and not seen.has(marker):
			seen[marker] = true
			continue
		if name==PROGRAM and not source and not seen.has(name):
			seen[name] = true
			arm = z.read_file(name,true)
			if not approved_program(arm):
				z.close()
				return _fail("Unknown or damaged field page program.")
			continue
		if name==FIELD_PAGES and not source and not seen.has(name):
			seen[name] = true
			pages = z.read_file(name,true)
			if byte_size(pages)!=PAGE_SIZE or not image(pages):
				z.close()
				return _fail("Invalid field page atlas.")
			pixels += PAGE_SIZE.x*PAGE_SIZE.y
			if card: skipped += 1
			continue
		var part := name.split(".")
		var key := part[0]
		if part.size()!=3 or not _key(key,source) or seen.has(key) or part[2]!="png" or part[1] not in ["0","1","2","3"] or (source and part[1]!="0") or (not source and not standalone.has(key)):
			z.close()
			return _fail("Unexpected or duplicate texture in the theme.")
		seen[key] = true
		if source!=card and not slots.has(key):
			skipped += 1
			continue
		if not slots.has(key) and not (card and slots.is_empty()):
			z.close()
			return _fail("Missing Rev 2 UI texture "+key)
		var bytes := z.read_file(name,true)
		var dims := byte_size(bytes)
		pixels += dims.x*dims.y
		if pixels>64*1024*1024:
			z.close()
			return _fail("Too many decoded pixels in one theme.")
		error = inspect_png(key,bytes,slots.get(key,{}))
		if error:
			z.close()
			return false
		var ink := 0 if card else int(part[1])
		if source and not card: ink=source_ink(slots[key].id)
		draft[key] = {"png":bytes,"ink":ink}
	z.close()
	if draft.is_empty(): return _fail("This theme contains no compatible slots.")
	if pages.is_empty()!=arm.is_empty(): return _fail("The field page extension is incomplete.")
	if not card and (not importing or not pages.is_empty()):
		field_pages = pages
		field_program = arm
	if importing: edits.merge(draft,true)
	else: edits = draft
	return true

func open_project(root: String, ctr: bool) -> bool:
	card = ctr
	edits.clear()
	field_program = PackedByteArray()
	field_pages = PackedByteArray()
	if root.is_empty(): return true
	var dir := DirAccess.open(root)
	if not dir or dir.is_link("data") or dir.is_link(FILE): return _fail("Use an unlinked UI theme.")
	var path := root.path_join(FILE)
	if card and not slots.is_empty() and slots.values()[0].has("id"): slots = {}
	if not card: slots=Slots.profile()
	return not FileAccess.file_exists(path) or read_theme(path)

static func add_file(z: ZIPPacker, name: String, data: PackedByteArray) -> bool:
	return z.start_file(name)==OK and z.write_file(data)==OK and z.close_file()==OK

func write_theme(path: String, project := false) -> bool:
	error = ""
	if not project and FileAccess.file_exists(path): return _fail("Choose a new filename.")
	if edits.is_empty():
		if not project: return _fail("Assign some artwork before exporting a theme.")
		return not FileAccess.file_exists(path) or DirAccess.remove_absolute(path)==OK or _fail("Cannot clear the project theme.")
	var tmp := path+".tmp-"+Crypto.new().generate_random_bytes(8).hex_encode()
	var z := ZIPPacker.new()
	if z.open(tmp)!=OK: return _fail("Cannot create the theme file.")
	var ok := add_file(z,_marker(card),"UI1".to_ascii_buffer())
	if ok and not card and not field_pages.is_empty():
		ok = add_file(z,FIELD_PAGES,field_pages) and add_file(z,PROGRAM,field_program)
	for key in edits:
		var d: Dictionary = edits[key]
		if not ok: break
		ok = add_file(z,key+"."+str(d.ink)+".png",d.png)
	ok = z.close()==OK and ok
	var verify = get_script().new()
	verify.card = card
	verify.slots = slots
	if not ok or not verify.read_theme(tmp) or verify.edits!=edits or verify.field_pages!=field_pages or verify.field_program!=field_program or (not project and FileAccess.file_exists(path)):
		DirAccess.remove_absolute(tmp)
		return _fail("Could not verify the saved theme. "+verify.error)
	var previous := tmp+".previous"
	var prior := project and FileAccess.file_exists(path)
	if prior and DirAccess.rename_absolute(path,previous)!=OK:
		DirAccess.remove_absolute(tmp)
		return _fail("Cannot back up the previous UI theme.")
	if DirAccess.rename_absolute(tmp,path)!=OK:
		if prior: DirAccess.rename_absolute(previous,path)
		DirAccess.remove_absolute(tmp)
		return _fail("Cannot finalize the UI theme.")
	if prior: DirAccess.remove_absolute(previous)
	return true

func compile(buffer: StreamPeerBuffer) -> bool:
	if edits.is_empty(): return true
	buffer.put_u32(MAGIC)
	buffer.put_u32(edits.size()+int(not field_pages.is_empty()))
	for key in edits:
		var d: Dictionary = edits[key]
		var im := image(d.png)
		if not im or not slots.has(key) or im.get_size()!=slots[key].size: return _fail("Invalid UI artwork for "+key)
		buffer.put_u32(slots[key].id)
		buffer.put_u32(im.get_width())
		buffer.put_u32(im.get_height())
		buffer.put_u32(text_ink(im,d.ink,slots[key].id))
		buffer.put_data(im.get_data())
	if not field_pages.is_empty():
		var pages := image(field_pages)
		if not approved_program(field_program) or not pages or pages.get_size()!=PAGE_SIZE: return _fail("Invalid field page atlas.")
		buffer.put_u32(Slots.SLOTS.size())
		buffer.put_u32(PAGE_SIZE.x)
		buffer.put_u32(PAGE_SIZE.y)
		buffer.put_u32(0)
		buffer.put_data(pages.get_data())
	return true

# Resolve automatic text once at build or preview time. If the text area is
# mostly transparent, the game's panel underneath still determines the color.
static func text_ink(im: Image, requested: int, id := -1) -> int:
	if requested: return requested
	var weight:=0.0
	var light:=0.0
	# HP plates have a bright gauge across the middle. Sample the name strip.
	var rows: Array=[0.3,0.5,0.7]
	if id==10: rows=[0.10,0.18,0.25]
	elif id==11: rows=[0.25,0.32,0.40]
	for y in rows:
		for x in [0.2,0.35,0.5,0.65,0.8]:
			var c:=im.get_pixel(int(im.get_width()*x),int(im.get_height()*y))
			light+=c.srgb_to_linear().get_luminance()*c.a
			weight+=c.a
	if weight<7.5: return 0
	return 2 if light/weight>=0.2 else 1

# Original, editable guides. Keep the left half flush against the mirror seam.
# Real source pixels are only available from the user's optional read-only scan.
static func guide(info: Dictionary) -> Image:
	var dims: Vector2i = info.size
	var id: int = info.id
	var im := Image.create(dims.x,dims.y,false,Image.FORMAT_RGBA8)
	var colors := [Color("ce4554"),Color("eeb25e"),Color("46ad96"),Color("5188c8")]
	var bg := Color("20374e")
	var edge := Color("7cabc2")
	if id<8:
		var color: Color = colors[id/2]
		var selected := id%2==1
		var center := Vector2(127.5,79) if id<2 else Vector2(75,32) if id<4 else Vector2(52,32) if id<6 else Vector2(49.5,25)
		var radius := Vector2(121,61) if id<2 else Vector2(47,29) if id<6 else Vector2(48,22)
		for y in dims.y:
			for x in dims.x:
				var p := (Vector2(x,y)-center)/radius
				var d := p.length() if id<2 else pow(pow(absf(p.x),4)+pow(absf(p.y),4),0.25)
				if d>1.0: continue
				var paint := color if selected else bg.lerp(color,0.18)
				paint = paint.lightened(0.06) if p.y<0 else paint.darkened(0.04)
				if d>0.90: paint=Color("fff3d9") if selected else color
				if d>0.97: paint=bg
				im.set_pixel(x,y,paint)
	elif id==8:
		# Simple sample lettering leaves the button beneath it visible.
		var letters:=[[31,16,16,30,16,16,16],[31,4,4,4,4,4,31],[15,16,16,23,17,17,15],[17,17,17,31,17,17,17],[31,4,4,4,4,4,4]]
		for i in letters.size():
			for y in 7:
				for x in 5:
					if letters[i][y] & (16>>x):
						im.fill_rect(Rect2i(4+i*15+x*2,15+y*3,2,3),Color.WHITE)
	elif id in range(52,61):
		im.fill(Color("f1eedf") if id==52 else Color("47738d"))
	elif id==12 or (id>=13 and id<=15):
		var center := dims/2
		im.fill(Color.TRANSPARENT)
		for y in dims.y:
			for x in dims.x:
				var radius := Vector2i(x,y).distance_to(center)
				if radius<=center.x-1: im.set_pixel(x,y,Color.WHITE if radius<=center.x-3 else bg)
	else:
		im.fill(bg)
		var border := mini(2,mini(dims.x,dims.y)/4)
		if border:
			im.fill_rect(Rect2i(Vector2i.ZERO,dims),edge)
			im.fill_rect(Rect2i(Vector2i.ONE*border,dims-Vector2i.ONE*border*2),bg)
	return im
