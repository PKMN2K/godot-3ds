extends RefCounted
## ORAS Rev 2. Personal data stays in the card writer. Variable-sized entries are
## repacked by MapWorkshop together with saved map changes in the temporary image.
const Rules = preload("pokemon_rules.gd")
const Maps = preload("map_tools.gd")
const TM := [468,337,473,347,46,92,258,339,474,237,241,269,58,59,63,113,182,240,355,219,
	218,76,479,85,87,89,216,91,94,247,280,104,115,482,53,188,201,126,317,332,
	259,263,488,156,213,168,490,496,497,315,211,411,412,206,503,374,451,507,510,511,
	261,512,373,153,421,371,514,416,397,148,444,521,86,360,14,522,244,523,524,157,
	404,525,611,398,138,447,207,214,369,164,430,433,528,290,555,267,399,612,605,590]
const HM := [15,19,57,70,127,249,291]
const TUTOR := [520,519,518,338,307,308,434,620,
	450,343,162,530,324,442,402,529,340,67,441,253,9,7,8,
	277,335,414,492,356,393,334,387,276,527,196,401,399,428,406,304,231,
	20,173,282,235,257,272,215,366,143,220,202,409,355,264,351,352,
	380,388,180,495,270,271,478,472,283,200,278,289,446,214,285]
const MOVES := {"tm":TM,"hm":HM,"tutor":TUTOR}
const OFFSETS := {"catch_rate":8,"gender":18,"hatch":19,"friendship":20,"growth":21,"group1":22,"group2":23,"ability":24,"ability2":25,"hidden":26}
const COUNTS := {"names":721,"moves":621,"abilities":191,"ability_text":191,"types":18,"natures":25,"items":775,"category":721,"entry":721,"alternate":721,
	"egg":721,"learn":825,"evolutions":825}
var tables := {}
var species := {}
var forms := {}
var raw := PackedByteArray()

static func _temp() -> String:
	return ProjectSettings.globalize_path("user://pokemon-"+Crypto.new().generate_random_bytes(16).hex_encode()+".tmp")

func read(path: String, records: PackedByteArray) -> String:
	if records.size()!=826*160:
		return "Select the original image first."
	raw = records
	var output := _temp()
	var result := Maps.run("pokemon-read",[ProjectSettings.globalize_path(path), output])
	if not result.ok or not FileAccess.file_exists(output):
		DirAccess.remove_absolute(output)
		return "Cannot open Pokémon tables. Use the matching MapWorkshop. " + result.message
	var content := FileAccess.get_file_as_string(output)
	DirAccess.remove_absolute(output)
	for group in COUNTS:
		tables[group] = {}
	for line in content.split("\n",false):
		var parts := line.split("\t")
		if parts.size()!=3 or not COUNTS.has(parts[0]) or int(parts[1])>COUNTS[parts[0]]:
			continue
		if parts[0] in ["types","natures"] and int(parts[1])>=COUNTS[parts[0]]:
			continue
		if parts[0] in ["egg","learn","evolutions"]:
			tables[parts[0]][parts[1]] = parts[2].hex_decode()
		else:
			tables[parts[0]][parts[1]] = Marshalls.base64_to_utf8(parts[2])
	for group in COUNTS:
		if tables[group].size()!=COUNTS[group]:
			return "Incomplete Pokémon data for " + group
	for i in range(1,722):
		var key := str(i)
		species[key] = tables.names[key]
		var first := raw.decode_u16(i*80+28)
		if first>0:
			for variant in range(1,raw[i*80+32]):
				var idx := first + variant - 1
				if idx<722 or idx>825 or forms.has(str(idx)):
					return "Invalid alternate form table."
				forms[str(idx)] = key
				species[str(idx)] = tables.names[key]+"  ·  Form "+str(variant)
	if species.size()!=825:
		return "Unexpected number of form records."
	for key in species:
		var p := 80*int(key)
		var learn: PackedByteArray = tables.learn[key]
		var egg: PackedByteArray = tables.egg[forms.get(key,key)]
		if raw[p+6]>=18 or raw[p+7]>=18 or tables.evolutions[key].size()!=48 or learn.size()<8 or learn.size()%4 or learn.decode_u32(learn.size()-4)!=0xffffffff or egg.size()<2 or egg.decode_u16(0)*2+2!=egg.size():
			return "Damaged data for " + species[key]
		var issue := Rules.check_species(key,original(key,false),true)
		if issue:
			return species[key]+" • "+issue
	return ""

static func slot_bit(field: String, slot: int) -> int:
	if field=="tm":
		return 40*8+slot
	if field=="hm":
		return 40*8+100+slot
	# The type tutors and four Battle Resort counters have individual bit sets.
	for start in [54,38,23,8,0]:
		if slot>=start:
			return {0:56,8:64,23:68,38:72,54:76}[start]*8+slot-start
	return -1

func original(key: String, dex: bool) -> Dictionary:
	var p := int(key)*80
	if dex:
		return {"height":raw.decode_u16(p+36),"weight":raw.decode_u16(p+38),"color":raw[p+33]&63,
			"category":tables.category[key],"entry":tables.entry[key],"alternate":tables.alternate[key]}
	var row := {"base":{},"ev":{},"types":[Rules.TYPES[raw[p+6]]],"wild":[],"learn":[],"evolutions":[]}
	if raw[p+7]!=raw[p+6]:
		row.types.append(Rules.TYPES[raw[p+7]])
	for i in 6:
		row.base[Rules.STATS[i]] = raw[p+i]
		row.ev[Rules.STATS[i]] = (raw.decode_u16(p+10)>>(i*2))&3
	for name in OFFSETS:
		var value := int(raw[p+OFFSETS[name]])
		row[name] = str(value) if name in ["ability","ability2","hidden"] else value
	row["yield"] = raw.decode_u16(p+34)
	for i in 3:
		var item := raw.decode_u16(p+12+2*i)
		row.wild.append(str(item) if item else "")
	for name in MOVES:
		row[name] = []
		for i in MOVES[name].size():
			var bit := slot_bit(name,i)
			if raw[p+(bit>>3)] & (1<<(bit&7)):
				row[name].append(i)
	var learn: PackedByteArray = tables.learn[key]
	for i in range(0,learn.size()-4,4):
		row.learn.append([learn.decode_u16(i+2),str(learn.decode_u16(i))])
	if not forms.has(key):
		row["name"] = tables.names[key]
		row["egg"] = []
		var egg: PackedByteArray = tables.egg[key]
		for i in range(2,egg.size(),2):
			row.egg.append(str(egg.decode_u16(i)))
	var evos: PackedByteArray = tables.evolutions[key]
	for i in range(0,48,6):
		var method := evos.decode_u16(i)
		if method:
			var arg := evos.decode_u16(i+2)
			row.evolutions.append([method,str(arg) if method in [6,8,17,18,19,20,21,22] else arg,str(evos.decode_u16(i+4))])
	return row

func family(key: String, plan: Dictionary) -> String:
	return plan.get("pokemon",{}).get(key,{}).get("regional",{}).get("base",forms.get(key,key))

func record(key: String, dex: bool, plan: Dictionary) -> Dictionary:
	var row := original(key,dex)
	if not dex and plan.species.has(key):
		var old: Array = plan.species[key]
		for i in 6:
			row.base[Rules.STATS[i]] = old[i]
		row.catch_rate = old[6]
	row.merge(plan.get("pokedex" if dex else "pokemon",{}).get(key,{}).duplicate(true),true)
	return row

func with_record(plan: Dictionary, key: String, dex: bool, row: Dictionary) -> Dictionary:
	var updated := plan.duplicate(true)
	var group := "pokedex" if dex else "pokemon"
	var base := original(key,dex)
	var diff := {}
	for field in row:
		if base.get(field)!=row[field]:
			diff[field] = row[field]
	if not dex:
		updated.species.erase(key)
	var edits: Dictionary = updated.get(group,{})
	if diff.is_empty():
		edits.erase(key)
	else:
		edits[key] = diff.duplicate(true)
	if edits.is_empty():
		updated.erase(group)
	else:
		updated[group] = edits
	return updated

static func patch_personal(plan: Dictionary, raw_data: PackedByteArray, position: int, chunk_size: int, patches: Dictionary) -> void:
	var changed := plan.get("pokemon",{}).duplicate(true) as Dictionary
	for key in plan.get("pokedex",{}):
		if not changed.has(key):
			changed[key] = {}
		changed[key].merge(plan.pokedex[key])
	for key in changed:
		var p := int(key)*80
		var b := raw_data.slice(p,p+80)
		var row: Dictionary = changed[key]
		for field in row:
			var v = row[field]
			if OFFSETS.has(field):
				b[OFFSETS[field]] = int(v)
			elif field=="base":
				for i in 6:
					b[i] = v[Rules.STATS[i]]
			elif field=="ev":
				var ev := b.decode_u16(10)&0xf000
				for i in 6:
					ev |= int(v[Rules.STATS[i]])<<(i*2)
				b.encode_u16(10,ev)
			elif field=="types":
				b[6] = Rules.TYPES.find(v[0])
				b[7] = Rules.TYPES.find(v.back())
			elif field=="wild":
				for i in 3:
					b.encode_u16(12+i*2,int(v[i]))
			elif field=="color":
				b[33] = (b[33]&0xc0)|int(v)
			elif field in ["yield","height","weight"]:
				b.encode_u16({"yield":34,"height":36,"weight":38}[field],int(v))
			elif MOVES.has(field):
				for i in MOVES[field].size():
					var bit := slot_bit(field,i)
					var mask := 1<<(bit&7)
					if v.has(i):
						b[bit>>3] |= mask
					else:
						b[bit>>3] &= ~mask
		for i in 80:
			if b[i]==raw_data[p+i]:
				continue
			for start in [position,position+826*80]:
				var offset: int = start+p+i
				var chunk := offset-offset%chunk_size
				if not patches.has(chunk):
					patches[chunk] = []
				patches[chunk].append([offset%chunk_size,b[i]])

static func build_rows(plan: Dictionary) -> String:
	var lines := preload("battle_data.gd").card_rows(plan.get("battle",{}))
	for id in plan.get("pokemon",{}):
		var row: Dictionary = plan.pokemon[id]
		if row.has("regional"):
			lines.append_array(preload("regional_card.gd").lines(int(id),row.regional))
		if row.has("name"):
			lines.append("names\t"+id+"\t"+Marshalls.utf8_to_base64(row.name))
		for field in ["learn","egg","evolutions"]:
			if not row.has(field):
				continue
			var bytes := PackedByteArray()
			var v: Array = row[field]
			if field=="learn":
				bytes.resize(4*v.size()+4)
				for i in v.size():
					bytes.encode_u16(4*i,int(v[i][1]))
					bytes.encode_u16(4*i+2,int(v[i][0]))
				bytes.encode_u32(4*v.size(),0xffffffff)
			elif field=="egg":
				bytes.resize(2*v.size()+2)
				bytes.encode_u16(0,v.size())
				for i in v.size():
					bytes.encode_u16(2+2*i,int(v[i]))
			else:
				v = Rules.native_paths(v)
				bytes.resize(48)
				for i in v.size():
					for j in 3:
						bytes.encode_u16(i*6+j*2,int(v[i][j]))
			lines.append(field+"\t"+id+"\t"+bytes.hex_encode())
	for id in plan.get("pokedex",{}):
		var d: Dictionary = plan.pokedex[id]
		for field in Rules.DEX_TEXT+["height","weight"]:
			if not d.has(field):
				continue
			var value: String
			if field=="height":
				var inches := roundi(float(d.height)/2.54)
				value = "%d'%02d\"" % [floori(inches/12.0),inches%12]
			elif field=="weight":
				value = "%.1f lbs." % (float(d.weight)*0.220462262)
			else:
				value = d[field]
			lines.append(field+"\t"+id+"\t"+Marshalls.utf8_to_base64(value))
	return "\n".join(lines)

static func repack(target: String, plan: Dictionary, project: String, has_maps: bool, edits: String, audio := "") -> Dictionary:
	var args := [project,target,plan.source_sha256] if has_maps else [target]
	var stage := ""
	if not edits.is_empty():
		stage = _temp()
		var f := FileAccess.open(stage,FileAccess.WRITE)
		if not f:
			return {"ok":false,"message":"Unable to stage Pokémon records."}
		f.store_string(edits)
		f.close()
		if FileAccess.get_file_as_string(stage)!=edits:
			DirAccess.remove_absolute(stage)
			return {"ok":false,"message":"Cannot verify Pokémon edits."}
		args.append(stage)
	var mode := "build" if has_maps else "pokemon-build"
	if has_maps and stage:
		mode = "build-with-pokemon"
	if audio:
		if not stage:
			args.append("-")
		args.append(audio)
		mode = "build-audio" if has_maps else "audio-build"
	var result := Maps.run(mode,args)
	if stage:
		DirAccess.remove_absolute(stage)
	return result
