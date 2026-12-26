extends RefCounted
## Persistent forms are full species records. Only the family identity and
## number are shared. Nothing here is a temporary battle transformation.
const Rules = preload("pokemon_rules.gd")
const MAX_SPECIES := 1200
const MAGIC := 0x4645544d # MTEF, immediately before the world version

static func family(id: String, species: Dictionary) -> String:
	return species[id].get("regional",{}).get("base",id)

static func check_identity(form) -> String:
	if not form is Dictionary or not form.get("base") is String or form.base.is_empty() or not Rules.whole(form.get("index"),1,31):
		return "Choose a base species and a form number from 1 to 31."
	var origin = form.get("origin")
	if not origin is String or origin.strip_edges()!=origin or origin.is_empty() or origin.length()>24:
		return "Enter a region or form label of 1–24 characters."
	for c in origin:
		if c.unicode_at(0)<32: return "Use one line for the form label."
	return ""

static func validate(species: Dictionary, dex: Dictionary, items: Dictionary) -> String:
	if species.size()>MAX_SPECIES: return "A standalone game supports up to 1,200 species and form records."
	var pairs := {}
	var temporary := {}
	for id in species:
		var row = species[id]
		if not row is Dictionary: return "Invalid species record."
		for field in ["mega","song_form"]:
			if row.get(field,"") is String and row.get(field,"")!="":
				temporary[row[field]] = true
	for id in species:
		var row: Dictionary = species[id]
		if row.has("regional"):
			var form = row.regional
			var problem := check_identity(form)
			if problem: return str(id)+" • "+problem
			if form.size()!=3 or not species.has(form.base) or species[form.base].has("regional"):
				return "A regional form needs a separate, unlinked base species."
			if temporary.has(id) or temporary.has(form.base):
				return "A temporary battle form cannot be a permanent regional form or its base."
			var pair := str(form.base)+"/"+str(int(form.index))
			if pairs.has(pair): return "This form number is already used for "+str(form.base)+"."
			pairs[pair] = id
			var entry = dex.get(id,{})
			if not entry is Dictionary or entry.get("number",0)!=0:
				return "Set the form’s own regional number to 0 before linking. The base supplies its number."
		if row.has("offspring"):
			var rule = row.offspring
			if not rule is Dictionary or rule.size()!=2 or not rule.get("child") is String or not species.has(rule.child) or temporary.has(rule.child):
				return "Choose the Pokémon that hatches from this parent."
			if not rule.get("item") is String or (rule.item!="" and not items.has(rule.item)):
				return "Choose an existing held item for form inheritance."
	for row in species.values():
		if row.has("offspring") and row.offspring.item!="" and not species[row.offspring.child].has("regional"):
			return "Item-based inheritance needs a regional hatchling."
	return ""

static func enabled(species: Dictionary) -> bool:
	return species.values().any(func(s): return s.has("regional") or s.has("offspring"))

static func entry(id: String, species: Dictionary, dex: Dictionary) -> Dictionary:
	var root := family(id,species)
	var data: Dictionary = dex.get(root,{}).duplicate()
	data.merge(dex.get(id,{}),true)
	data.number = dex.get(root,{}).get("number",0)
	return data

static func write(out: StreamPeerBuffer, species: Dictionary, items: Dictionary, put_text: Callable) -> void:
	var ids := species.keys()
	var keys := items.keys()
	for id in ids:
		var row: Dictionary = species[id]
		var form: Dictionary = row.get("regional",{})
		var birth: Dictionary = row.get("offspring",{})
		for value in [ids.find(family(id,species)),form.get("index",0),ids.find(birth.get("child",id)),keys.find(birth.get("item",""))+1,row.get("group1",1),row.get("group2",1)]:
			out.put_32(int(value))
		put_text.call(form.get("origin",""))
