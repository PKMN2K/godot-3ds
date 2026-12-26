extends RefCounted
## Rev 2 has a fixed combined personal table. Only explicitly selected
## permanent slots can change owner. No Mega, Primal or timed forms.
const Forms = preload("regional_forms.gd")
const Rules = preload("pokemon_rules.gd")
const GROUPS := {386:[722,3],413:[725,2],550:[738,1],710:[788,3],711:[791,3]}
const MODELS := "a/0/0/8"
const MEMBERS := 8067
const DATA := 64+20*MEMBERS
const FAT := 52+4*MEMBERS
const LOOKUP := 4904
const FLAGS := 722*4

static func owner(slot: int) -> int:
	for id in GROUPS:
		var group: Array = GROUPS[id]
		if slot>=group[0] and slot<group[0]+group[1]: return id
	return 0

static func variant(slot: int) -> int:
	return slot-int(GROUPS[owner(slot)][0])+1

static func check(plan: Dictionary) -> String:
	var used := {}
	var bases := {}
	for id in plan.get("pokemon",{}):
		var row: Dictionary = plan.pokemon[id]
		if not row.has("regional"): continue
		var slot := int(id)
		var donor := owner(slot)
		var f = row.regional
		var problem := Forms.check_identity(f)
		if problem: return problem
		if not donor or not Rules.number_id(f.base,721) or (f.get("model")!="" and not Rules.number_id(f.get("model"),721)) or f.size()!=6:
			return "Choose a supported permanent slot, base and model."
		var base := int(f.base)
		if base==donor:
			if f.index!=variant(slot): return "The form number must match its native slot."
		else:
			if GROUPS.has(base) or variant(slot)!=GROUPS[donor][1] or f.index!=1 or bases.has(base):
				return "Only the last permanent slot can move to a species without other forms."
			bases[base] = true
		for field in ["wild","trainer"]:
			var rows = f.get(field)
			if not rows is Array or rows.size()>1024: return "Invalid regional placements."
			for pair in rows:
				var wild: bool = field=="wild"
				if not pair is Array or pair.size()!=2 or not Rules.whole(pair[0],0 if wild else 1,1019 if wild else 949) or not Rules.whole(pair[1],1,61 if wild else 6):
					return "Check the zone, trainer and slot numbers."
				var key := "%s/%d/%d" % [field,pair[0],pair[1]]
				if used.has(key): return "Two regional placements use "+key+"."
				used[key] = true
	return ""

static func lines(slot: int, f: Dictionary) -> Array:
	var result := []
	if owner(slot)!=int(f.base):
		result.append("regional_cry\t%d\t%s" % [slot,f.base])
	for field in ["wild","trainer"]:
		for pair in f[field]:
			result.append("%s_form\t%d\t%d" % [field,int(pair[0])*64+int(pair[1])-1,int(f.base)|(int(f.index)<<11)])
	return result

static func _byte(patches: Dictionary, position: int, value: int, size: int) -> void:
	var chunk := position-position%size
	if not patches.has(chunk): patches[chunk] = []
	patches[chunk].append([position%size,value&255])

static func _personal(patches: Dictionary, position: int, size: int, id: int, first: int, icon: int, count: int) -> void:
	for start in [position,position+826*80]:
		for value in [first,first>>8,icon,icon>>8,count]:
			_byte(patches,start+id*80+28,value,size)
			start+=1

# Rebuild only the table of offsets. The eight files for a model travel
# together, including both textures and all motions. The source is read once.
static func patch(plan: Dictionary, raw: PackedByteArray, src: FileAccess, files: Dictionary, data: int, position: int, size: int, patches: Dictionary) -> String:
	var slots := {}
	for id in plan.get("pokemon",{}):
		if plan.pokemon[id].has("regional"):
			slots[int(id)] = plan.pokemon[id].regional
	if slots.is_empty(): return ""
	if not files.has(MODELS) or files[MODELS][1]<DATA+LOOKUP: return "Missing native battler catalog."
	var offset: int = files[MODELS][0]
	src.seek(data+offset)
	var original := src.get_buffer(DATA+LOOKUP)
	if original.size()!=DATA+LOOKUP or original.decode_u32(0)!=0x47415243 or original.decode_u32(16)!=DATA or original.decode_u16(36)!=MEMBERS or original.decode_u32(FAT+12)!=LOOKUP:
		return "Unsupported native battler layout."
	var next := original.duplicate()
	var groups := {}
	var total := 0
	for id in range(1,723):
		var at := DATA+(id-1)*4
		var count := int(original[at+2])
		if count==0 or original.decode_u16(at)!=total or total+count>1008:
			return "Invalid native model group."
		groups[id] = range(total,total+count)
		total+=count
	if total!=1008: return "Incomplete native model catalog."
	for slot in slots:
		var f: Dictionary = slots[slot]
		var donor := owner(slot)
		var base := int(f.base)
		var index := variant(slot)
		var start := raw.decode_u16(donor*80+28)
		var sprite := raw.decode_u16(donor*80+30)
		if start+index-1!=slot or raw[donor*80+32]!=GROUPS[donor][1]+1 or original[DATA+(donor-1)*4+3]!=5:
			return "This form does not match the original permanent slot."
		if base!=donor:
			if raw[base*80+32]!=1 or raw.decode_u16(base*80+28)!=0 or groups[base].size()!=1 or original[DATA+(base-1)*4+3]!=1:
				return "Choose a base without alternate or gender-specific models."
			_personal(patches,position,size,donor,start if index>1 else 0,sprite if index>1 else 0,index)
			_personal(patches,position,size,base,slot,sprite+index-1,2)
			# Alternate records mirror their owner's form count in both tables.
			for table in [position,position+826*80]:
				for alt in range(start,slot):
					_byte(patches,table+alt*80+32,index,size)
				_byte(patches,table+slot*80+32,2,size)
			groups[base].append(groups[donor].pop_back())
			if index==1: next[DATA+(donor-1)*4+3] = 1
			next[DATA+(base-1)*4+3] = 5
		# 0 is never a valid species ID. The requested source always
		# refers to its original base model, even across multiple edits.
		if f.model!="": groups[base][int(f.index)] = original.decode_u16(DATA+(int(f.model)-1)*4)
	var dest := 0
	for id in range(1,723):
		var at := DATA+(id-1)*4
		next.encode_u16(at,dest)
		next[at+2] = groups[id].size()
		for model in groups[id]:
			if model!=dest:
				next.encode_u16(DATA+FLAGS+2*dest,original.decode_u16(DATA+FLAGS+2*model))
				for part in 8:
					var src_id: int = 3+model*8+part
					var dst_id := 3+dest*8+part
					var p := FAT+16*src_id
					if original.decode_u32(40+src_id*4)!=16*src_id or original.decode_u32(p)!=1 or original.decode_u32(p+8)>files[MODELS][1]-DATA:
						return "Invalid native battler member."
					for k in 16: next[FAT+16*dst_id+k]=original[p+k]
			dest+=1
	for i in next.size():
		if next[i]!=original[i]: _byte(patches,offset+i,next[i],size)
	return ""
