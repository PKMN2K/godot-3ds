extends RefCounted
## Shared value constraints for the authoring forms, checkpoint loader and card builder.
const STATS := ["hp","atk","def","spe","spa","spd"]
const LABELS := ["HP","Attack","Defense","Speed","Sp. Attack","Sp. Defense"]
const Battle = preload("battle_data.gd")
const TYPES := Battle.CARD_TYPES
const COLORS := ["Red","Blue","Yellow","Green","Black","Brown","Purple","Gray","White","Pink"]
const GROUPS := ["","Monster","Water 1","Bug","Flying","Field","Fairy","Grass","Human-Like","Water 3","Mineral","Amorphous","Water 2","Ditto","Dragon","Undiscovered"]
const GROWTH := ["Medium fast","Erratic","Fluctuating","Medium slow","Fast","Slow"]
const GENDER := {0:"Male only",31:"12.5% female",63:"25% female",127:"50% female",191:"75% female",225:"87.5% female",254:"Female only",255:"Genderless"}
# Method number in the Rev 2 table, display name and kind of the single method argument.
const METHODS := {
	4:["Level up","level"],8:["Use item","item"],5:["Trade",""],6:["Trade holding item","item"],
	1:["High friendship",""],2:["Friendship by day",""],3:["Friendship at night",""],
	32:["Level by day","level"],33:["Level at night","level"],31:["Level in rain","level"],
	19:["Hold item by day","item"],20:["Hold item at night","item"],
	21:["Know a move","move"],22:["Have species in party","species"],
	23:["Male at level","level"],24:["Female at level","level"],17:["Male using item","item"],18:["Female using item","item"],
	9:["Attack > Defense","level"],10:["Attack = Defense","level"],11:["Attack < Defense","level"],
	25:["Magnetic field",""],26:["Near Moss Rock",""],27:["Near Ice Rock",""],
	16:["Beauty threshold","beauty"],29:["Affection + move type","type"],30:["Dark type in party","level"],
	7:["Paired species trade",""],28:["Inverted system","level"],34:["Female to form 1","level"],
	12:["Personality branch A","level"],13:["Personality branch B","level"],14:["Nincada special","level"],
	35:["On a map","map"],36:["In weather","weather"],37:["Hold item anytime","item"],
	38:["Know a move type","type"],39:["Party has type","type"],40:["Win battles","wins"],
	41:["Defeat a species","species"],42:["Use a move repeatedly","uses"],43:["Reach a stat","stat"],
	44:["Trainer reputation","reputation"],45:["Complete an objective","objective"],46:["Story flag","flag"],
	47:["Linking Cord","item"],48:["Custom evolution","custom"]
}
const RANGES := {"catch_rate":[1,255],"yield":[1,9999],"friendship":[0,255],"hatch":[1,255],"growth":[0,5],"group1":[1,15],"group2":[1,15]}
const DEX_RANGES := {"height":[1,65535],"weight":[1,65535],"color":[0,9],"number":[0,9999]}
const DEX_TEXT := ["category","entry","alternate"]

static func whole(n, low: int, high: int) -> bool:
	return (n is int or n is float) and is_finite(n) and n==floor(n) and n>=low and n<=high

static func number_id(s, maximum: int) -> bool:
	return s is String and s.is_valid_int() and str(int(s))==s and int(s)>=1 and int(s)<=maximum

static func ref_valid(s, available: Dictionary, maximum: int, native: bool) -> bool:
	return number_id(s,maximum) if native else s is String and available.has(s)

static func check_dex(d, native: bool) -> String:
	if not d is Dictionary:
		return "Choose a Pokédex entry."
	for field in d:
		var v = d[field]
		if DEX_RANGES.has(field) and (not native or field!="number"):
			var limits: Array = DEX_RANGES[field]
			if not whole(v,limits[0],limits[1]):
				return "Check Pokédex " + field + "."
		elif field in DEX_TEXT:
			if not v is String or v.length()>(32 if field=="category" else 500) or (field=="category" and "\n" in v):
				return "Use up to 32 characters for classification and 500 for an entry."
			if native and (v.strip_edges().is_empty() or "[" in v or "\\" in v or v.count("\n")>3):
				return "Use one to four lines of plain text. Remove message codes and empty entries."
			for c in v:
				if (c.unicode_at(0)<32 and c!="\n") or (native and c.unicode_at(0)>65535):
					return "Remove unsupported characters from the entry."
		else:
			return "Unknown Pokédex field."
	return ""

# Extra authoring choices never go into cartridge records as numeric methods.
const WEATHER := ["Clear","Rain","Sun","Snow","Sandstorm","Fog"]
const LANDMARKS := ["No landmark","Magnetic field","Moss Rock","Ice Rock"]
const CART_EXTRA := [37,47,48]
const CART_ONLY := [5,6,7,14,16,28,29,34]
const TRIGGERS := ["Level up","Win a battle","Use an item","Complete an event"]
const CLAUSES := {4:"Minimum level",49:"Daytime",50:"Nighttime",51:"Male",52:"Female",
	37:"Holding item",35:"On a map",36:"Weather",1:"High friendship",21:"Knows move",38:"Knows move type",
	22:"Party has species",39:"Party has type",40:"Battles won",41:"Defeated species",42:"Move uses",
	43:"Minimum stat",44:"Trainer reputation",45:"Objective completed",46:"Story flag set",
	25:"Magnetic field",26:"Near Moss Rock",27:"Near Ice Rock"}
const CART_CLAUSES := [4,49,50,51,52,37,1,21,22,25,26,27,31,30,9,10,11]
const FIELD_NAMES := ["Max HP","Attack","Defense","Sp. Attack","Sp. Defense","Speed"]

static func events(maps: Dictionary, story: bool) -> Dictionary:
	var found := {}
	for map_id in maps:
		for event in maps[map_id].get("events",[]):
			if (story and event.kind=="talk") or (not story and event.kind in ["trainer","pickup"]):
				var event_id := str(map_id)+"/"+str(event.id)
				found[event_id] = str(maps[map_id].name)+" · "+str(event.get("name",event.id))+" ("+str(event.id)+")"
	return found

static func argument(kind: int) -> String:
	return METHODS[kind][1] if METHODS.has(kind) else ""

static func _argument_ok(kind: int, v, native: bool, context: Dictionary) -> bool:
	match argument(kind):
		"": return whole(v,0,0)
		"level": return whole(v,1,100)
		"beauty": return whole(v,1,255)
		"type":
			# Original methods store cartridge type numbers. New elements use their stable ID.
			return whole(v,0,17) or (not native and v is String and v not in TYPES and v in context.types)
		"weather": return whole(v,0,WEATHER.size()-1)
		"wins": return whole(v,1,65535)
		"reputation": return whole(v,1,512)
		"stat": return v is Array and v.size()==2 and whole(v[0],0,5) and whole(v[1],1,999)
		"uses":
			return v is Array and v.size()==2 and ref_valid(v[0],context.move,621,native) and whole(v[1],1,65535)
		"map": return v is String and context.map.has(v)
		"flag","objective": return v is String and events(context.map,kind==46).has(v)
		"species","move","item":
			var key := argument(kind)
			return ref_valid(v,context[key],{"move":621,"item":775,"species":721}[key],native)
	return false

# A custom argument is [trigger, used item or "", any (0/1), [[condition,value],...]].
# Reject unsupported combinations instead of removing conditions or writing unknown methods.
static func _native_all(clauses: Array, trigger: int, item: String) -> Array:
	var args := {}
	for c in clauses:
		var kind := int(c[0])
		if args.has(kind):
			return []
		args[kind] = c[1]
	if trigger==2:
		if args.size()==1 and (args.has(51) or args.has(52)):
			return [[17 if args.has(51) else 18,item]]
		return []
	if trigger!=0:
		return []
	if args.size()==1:
		var k := int(args.keys()[0])
		match k:
			37: return [[19,args[37]],[20,args[37]]]
			49,50: return [[32 if k==49 else 33,1]]
			51,52: return [[23 if k==51 else 24,1]]
			_: return [[k,args[k]]]
	if args.size()==2:
		for pair in [[49,32,2,19],[50,33,3,20]]:
			if args.has(pair[0]):
				if args.has(4): return [[pair[1],args[4]]]
				if args.has(1): return [[pair[2],0]]
				if args.has(37): return [[pair[3],args[37]]]
		if args.has(4) and (args.has(51) or args.has(52)):
			return [[23 if args.has(51) else 24,args[4]]]
	return []

static func native_paths(rows: Array) -> Array:
	var out := []
	for row in rows:
		var method := int(row[0])
		var arg = row[1]
		var list := []
		if method==48:
			if int(arg[2])==1:
				for c in arg[3]:
					var slot := _native_all([c],int(arg[0]),arg[1])
					if slot.is_empty(): return []
					list.append_array(slot)
			else:
				list = _native_all(arg[3],int(arg[0]),arg[1])
		elif method==37:
			list = [[19,arg],[20,arg]]
		elif method==47:
			list = [[8,arg]]
		elif method<35:
			list = [[method,arg]]
		if list.is_empty(): return []
		for op in list:
			out.append([op[0],op[1],row[2]])
	return out

static func check_custom(v, native: bool, context: Dictionary) -> String:
	if not v is Array or v.size()!=4 or not whole(v[0],0,3) or not whole(v[2],0,1) or not v[3] is Array or v[3].size()<1 or v[3].size()>8:
		return "Choose a trigger and 1–8 conditions."
	if (v[0]==2 and not _argument_ok(8,v[1],native,context)) or (v[0]!=2 and v[1]!=""):
		return "Choose the item to use."
	var seen := {}
	var unique := {}
	for c in v[3]:
		if not c is Array or c.size()!=2 or not whole(c[0],1,52):
			return "Check each custom condition."
		var k := int(c[0])
		if not (k in CART_CLAUSES if native else CLAUSES.has(k)) or not _argument_ok(k,c[1],native,context):
			return "Choose a valid requirement for each custom condition."
		var signature := JSON.stringify(c)
		if seen.has(signature):
			return "Remove the repeated condition."
		seen[signature] = true
		if int(v[2])==0:
			var group := 49 if k==50 else (51 if k==52 else (25 if k in [26,27] else k))
			if group in [4,35,36,37,49,51,25] and unique.has(group):
				return "These conditions conflict. Keep one or choose Any."
			unique[group] = true
	return ""

static func check_evolutions(id: String, rows, native: bool, species: Dictionary, moves: Dictionary, items: Dictionary, maps := {}, types := TYPES) -> String:
	if not rows is Array or rows.size()>8:
		return "Each Pokémon can have up to eight evolution paths."
	var context := {"species":species,"move":moves,"item":items,"map":maps,"types":types}
	for path in rows:
		if not path is Array or path.size()!=3 or not whole(path[0],1,48) or not METHODS.has(int(path[0])):
			return "Choose an evolution method."
		if not ref_valid(path[2],species,721,native) or path[2]==id:
			return "Choose a different Pokémon as the evolution target."
		var method := int(path[0])
		if native and method>34 and not method in CART_EXTRA:
			return "This method is available in standalone projects only."
		if method==48:
			var issue := check_custom(path[1],native,context)
			if issue: return issue
		elif not _argument_ok(method,path[1],native,context):
			return "Check the requirement for "+METHODS[method][0]+"."
	var compiled: Array = native_paths(rows) if native else rows
	if not rows.is_empty() and compiled.is_empty():
		return "Omega Ruby cannot check that combination. Try level + time, level + gender, friendship + time or held item + time."
	if compiled.size()>8:
		return "This needs %d of 8 cartridge slots. Remove a path or simplify an Any rule." % compiled.size()
	var used := {}
	for path in compiled:
		var signature := str(8 if path[0]==47 else int(path[0]))+"/"+JSON.stringify(path[1])
		if used.has(signature):
			return "Two evolutions use the same condition. Change one method or requirement."
		used[signature] = true
	return ""

static func check_species(id: String, row, native: bool, species := {}, moves := {}, items := {}, maps := {}, battle := {}) -> String:
	var types: Array = TYPES if native or battle.is_empty() else battle.types.keys()
	if not row is Dictionary:
		return "Missing Pokémon record."
	for field in row:
		var v = row[field]
		if not native and field=="z_signature":
			if not v is String or (v!="" and not preload("z_moves.gd").SIGNATURE.has(v)):
				return "Select a signature Z-Crystal or None."
		elif not native and field=="battle_size":
			if not whole(v,0,2): return "Select a battle size from Small to Large."
		elif not native and field=="surf_pace":
			if not whole(v,0,3): return "Select a Surf pace from Standard to Fast."
		elif not native and field=="sos_mode":
			if not whole(v,0,2): return "Choose wild, Totem or repeat SOS rules."
		elif not native and field=="call_rate":
			if not whole(v,0,255): return "Use a whole SOS call rate between 0 and 255."
		elif not native and field in ["sos_ally","sos_rare"]:
			if not v is String or (v!="" and not species.has(v)): return "Select an existing SOS ally."
		elif not native and field in ["song_form","ultra_form","ability_form"]:
			if not v is String or (v!="" and (not species.has(v) or v==id)): return "Choose a different species record for the alternate form."
		elif not native and field in ["mega","stone","key_stone","mega_move"]:
			if not v is String: return "Choose a Mega Evolution requirement."
			if v!="":
				if field=="mega" and (not species.has(v) or v==id): return "Choose a different species record for the Mega form."
				if field=="mega_move" and not moves.has(v): return "Unknown required move."
				if field in ["stone","key_stone"] and not items.has(v): return "Unknown Mega Evolution item."
				if row.get("mega","")=="": return "Choose a Mega form first."
				if row.get("stone","")=="" and row.get("mega_move","")=="": return "Select a held stone or a required move."
		elif RANGES.has(field):
			if not whole(v,RANGES[field][0],RANGES[field][1]):
				return "Check " + field + "."
		elif field in ["base","ev"]:
			if not v is Dictionary or v.size()!=6:
				return "Supply all six stats."
			for k in STATS:
				if not whole(v.get(k),1 if field=="base" else 0,255 if field=="base" else 3):
					return "Check " + k.to_upper() + "."
		elif field=="name" and native:
			if int(id)>721 or not v is String or v.strip_edges().is_empty() or v.to_utf16_buffer().size()>24 or "[" in v or "\\" in v or "\n" in v or "\r" in v:
				return "Use a plain English name up to 12 characters on the base species."
		elif field=="types":
			if not v is Array or v.size()<1 or v.size()>2 or (v.size()==2 and v[0]==v[1]):
				return "Choose one or two different types."
			for t in v:
				if not t is String or t not in types:
					return "Unknown Pokémon type."
		elif field=="gender":
			if not whole(v,0,255) or not GENDER.has(int(v)):
				return "Select a gender ratio."
		elif field in ["ability","ability2","hidden"]:
			if native and not number_id(v,191):
				return "Select an existing ability."
			if not native and (not v is String or v.length()>100 or (field=="ability" and v.strip_edges().is_empty())):
				return "Enter a primary ability. Ability names can have up to 100 characters."
			if not native and not battle.is_empty() and v!="" and not battle.abilities.has(v):
				return "Select an ability from Database → Abilities."
		elif field=="nature" and not native:
			if not v is String or (v!="" and not battle.get("natures",{}).has(v)):
				return "Select a nature or choose Random."
		elif field=="ability_slot" and not native:
			if not whole(v,0,3) or (int(v) in [1,2] and not row.get(Battle.SLOTS[int(v)],"")):
				return "Assign the selected ability slot first."
		elif field=="wild":
			if not v is Array or v.size()!=3:
				return "Check the three held item slots."
			for item in v:
				if item!="" and not ref_valid(item,items,775,native):
					return "Choose a valid held item."
		elif field=="learn":
			if not v is Array or v.is_empty() or v.size()>64:
				return "Use 1–64 level-up moves."
			var prev := 0
			var seen := {}
			for pair in v:
				if not pair is Array or pair.size()!=2 or not whole(pair[0],1,100) or not ref_valid(pair[1],moves,621,native):
					return "Check the move and level for each row."
				if pair[0]<prev or (prev==0 and pair[0]!=1):
					return "Start at level 1. Later moves must be in level order."
				prev = int(pair[0])
				var key: String = str(prev)+"/"+pair[1]
				if seen.has(key):
					return "The same move appears twice at level %d." % prev
				seen[key] = true
		elif field in ["egg","tm","hm","tutor"]:
			if not v is Array or v.size()>(64 if field=="egg" else 1024):
				return "Check the move list length."
			if native and field=="egg" and int(id)>721:
				return "Egg moves are shared. Edit the base species."
			var seen := {}
			for move in v:
				if native and field!="egg":
					if not whole(move,0,{"tm":99,"hm":6,"tutor":70}[field]):
						return "Invalid compatibility slot."
				elif not ref_valid(move,moves,621,native):
					return "Unknown move in " + field + "."
				# Two original species contain repeated egg moves. Preserve them during unrelated edits.
				if seen.has(move) and not (native and field=="egg"):
					return "Remove duplicate move entries."
				seen[move] = true
		elif field=="evolutions":
			var problem := check_evolutions(id,v,native,species,moves,items,maps,types)
			if problem:
				return problem
		elif native:
			return "Unsupported species property."
	return ""

static func check_plan(plan: Dictionary) -> String:
	for bucket in ["pokemon","pokedex"]:
		var edits = plan.get(bucket,{})
		if not edits is Dictionary or edits.size()>825:
			return "Invalid Pokémon edits."
		for id in edits:
			if bucket=="pokemon" and plan.species.has(id):
				return "Two sets of stats for the same Pokémon."
			if not number_id(id,721 if bucket=="pokedex" else 825):
				return "Invalid Pokémon number."
			var issue := check_dex(edits[id],true) if bucket=="pokedex" else check_species(id,edits[id],true)
			if issue:
				return "#%s • %s" % [id,issue]
	return ""
