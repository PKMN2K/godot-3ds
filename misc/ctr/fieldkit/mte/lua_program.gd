@tool
extends RefCounted
## UTF-8 source only. Runtime ordinals follow the existing table and page order.
const MAGIC := 0x314c544d
const MAX_CODE := 16384
const MAX_PACKET := 1024*1024
const GROUPS := ["globals","maps","moves","items","trainers","species","abilities","natures","types","events","encounters","door"]
var entries := []
var error := ""
var bytes := PackedByteArray()

static func source_error(value) -> String:
	if not value is String or value.to_utf8_buffer().size()>MAX_CODE:
		return "Use up to 16 KiB of Lua source per script."
	return ""

static func validate(data: Dictionary) -> String:
	var sections = data.get("lua_globals",[])
	if not sections is Array or sections.size()>64:
		return "Use up to 64 global Lua scripts."
	var names := {}
	for row in sections:
		if not row is Dictionary or not row.get("name") is String or not row.get("enabled") is bool:
			return "Each global Lua script needs a name, enabled switch and source."
		var key: String = row.name.strip_edges().to_lower()
		if not key or names.has(key) or row.name.length()>64 or row.name.contains("\n") or row.name.contains("\r"):
			return "Give each global Lua script a unique name of up to 64 characters."
		names[key] = true
		var problem := source_error(row.get("code"))
		if problem: return row.name+" • "+problem
	return ""

static func _string(out: StreamPeerBuffer, value: String) -> void:
	var text := value.to_utf8_buffer()
	out.put_u32(text.size())
	out.put_data(text)
	out.put_u8(0)

func _add(scope: int, index: int, label: String, code) -> void:
	if error: return
	var problem := source_error(code)
	if problem:
		error = label+" • "+problem
	elif not code.strip_edges().is_empty():
		if entries.size()>=1024 or label.to_utf8_buffer().size()>512:
			error = "Use up to 1,024 active scripts and shorter Lua record IDs."
			return
		entries.append([scope,index,"@"+label.left(120),code])

func globals(data: Dictionary) -> void:
	error = validate(data)
	if error: return
	for row in data.get("lua_globals",[]):
		if row.enabled: _add(0,entries.size(),row.name,row.code)

func collect(data: Dictionary, maps: Dictionary, moves: Dictionary, items: Dictionary, trainers: Dictionary, species: Dictionary, battle: Dictionary, types: Array) -> void:
	globals(data)
	var tables := [{},maps,moves,items,trainers,species,battle.abilities,battle.natures,battle.types]
	var ids := []
	for i in range(1,9):
		var keys: Array = tables[i].keys()
		if i==7:
			keys = range(keys.size()).map(func(j): return str(j))
		if i==8: keys = types
		ids.append(keys)
		for index in keys.size():
			var key: String = keys[index]
			var row: Dictionary = tables[i][key]
			if row.has("lua"): _add(i,index,GROUPS[i]+"/"+key,row.lua)
	for scope in [9,10]:
		for index in ids[0].size():
			var key: String = ids[0][index]
			var rows: Array = maps[key].get(GROUPS[scope],[])
			for j in rows.size():
				if rows[j].has("lua"):
					_add(scope,index*1024+j,"%s/%s/%d"%[key,GROUPS[scope],j],rows[j].lua)
	encode(ids)

func encode(ids := []) -> void:
	if error or entries.is_empty(): return
	var out := StreamPeerBuffer.new()
	for i in 8:
		var keys: Array = ids[i] if ids else []
		out.put_u32(keys.size())
		for key in keys:
			if key.to_utf8_buffer().size()>512:
				error = "Lua record IDs must fit in 512 bytes."
				return
			_string(out,key)
	out.put_u32(entries.size())
	for row in entries:
		out.put_u32(row[0])
		out.put_u32(row[1])
		_string(out,row[2])
		_string(out,row[3])
		if out.get_size()>MAX_PACKET:
			error = "Lua scripts and ID tables exceed 1 MiB."
			return
	bytes = out.data_array

func _tool(door := {}) -> String:
	if error or bytes.is_empty(): return ""
	var home := OS.get_environment("MTE_CTR_HOME")
	if not home: home = ProjectSettings.globalize_path("res://../ctr").simplify_path()
	var exe := home.path_join("mte-lua.exe" if OS.has_feature("windows") else "mte-lua")
	if not FileAccess.file_exists(exe):
		error = "Install the matching MTE-OR editor with ctr/mte-lua, or set MTE_CTR_HOME to the built tools."
		return ""
	var path := ProjectSettings.globalize_path("user://mte-lua-"+Crypto.new().generate_random_bytes(16).hex_encode())
	var file := FileAccess.open(path,FileAccess.WRITE)
	if not file:
		error = "Cannot create the temporary Lua input."
		return ""
	if door:
		var args := StreamPeerBuffer.new()
		for key in ["map","index","x","y"]: args.put_u32(door[key])
		_string(args,door.message)
		file.store_buffer(args.data_array)
	file.store_buffer(bytes)
	file.close()
	var output := []
	var result := OS.execute(exe,["door" if door else "check",path],output,true)
	DirAccess.remove_absolute(path)
	var text := "".join(output).strip_edges()
	if result!=0:
		error = text if text else "The Lua checker could not finish."
	return text

func check_project(cartridge: bool) -> String:
	const Context = preload("context.gd")
	const Battle = preload("battle_data.gd")
	if cartridge:
		var plan := Context.read_table("cartridge")
		globals(plan)
		# Compile templates without evaluating any of the project code.
		for key in plan.get("lua_templates",{}):
			_add(11,entries.size(),"message/"+key,plan.lua_templates[key])
		encode()
	else:
		var cfg := Context.read_table("adventure")
		var species := Context.read_table("species")
		var battle := Battle.local(cfg,species)
		var types := Battle.TYPES.duplicate()
		for type in battle.types:
			if type not in types: types.append(type)
		collect(cfg.standalone,Context.read_table("maps"),Context.read_table("moves"),Context.read_table("items"),Context.read_table("trainers"),species,battle,types)
	return check()

func check() -> String:
	_tool()
	return error

static func check_code(code: String) -> String:
	var program := new()
	program._add(0,0,"Script",code)
	program.encode()
	return program.check()

func template_message(plan: Dictionary, code: String, args: Dictionary) -> String:
	globals(plan)
	_add(11,0,"Message",code)
	encode()
	var hex := _tool(args)
	if error: return ""
	var result := hex.hex_decode().get_string_from_utf8().strip_edges()
	if result.is_empty() or result.to_utf16_buffer().size()>480 or result.contains("\n") or result.contains("\r"):
		error = "Return a single message of 1–240 characters."
		return ""
	return result
