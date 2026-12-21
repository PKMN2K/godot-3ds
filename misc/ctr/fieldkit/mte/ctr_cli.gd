extends SceneTree
## Headless entry point for both 3DS targets in Studio.
const NativeBuild = preload("independent_build.gd")
const Project = preload("independent.gd")
const Maps = preload("map_tools.gd")
const Card = preload("ctr_image.gd")
const Store = preload("project_store.gd")
const AssetBackup = preload("asset_backup.gd")
const Context = preload("context.gd")
var last := -10

func _progress(value: int, message: String) -> void:
	if value >= last + 10 or value == 100:
		print(value, "%  ", message)
		last = value

# A standalone copy has its own installation and project identities. Its data
# remains editable after the local cartridge and temporary checkpoint are removed.
func _sun_copy(args: PackedStringArray) -> String:
	var store := Store.new()
	if not store.activate(args[1]): return store.error
	if not store.is_independent(): return "Choose a standalone project as the template."
	var dest := ProjectSettings.globalize_path(args[3]).simplify_path()
	var original := Context.root
	var old_id := Context.project_id
	if dest.begins_with(original+"/") or dest==original: return "Choose a folder outside the template."
	var card := Card.new()
	var source := FileAccess.open(args[2],FileAccess.READ)
	if not source or not card._scan(source) or not card.sun:
		return "Choose a readable, complete Ultra Sun game card."
	var imported := preload("move_profiles.gd").from_sun(card)
	if imported.has("error"): return imported.error
	var species := Context.read_table("species")
	var moves := Context.read_table("moves")
	var cfg := Context.read_table("adventure")
	for key in imported:
		if moves.has(key):
			# JSON numbers may be floats. Do not silently link existing custom
			# IDs or Omega Ruby profiles to a different source record.
			if imported[key].has("z_bonus") and not moves[key].has("z_bonus"):
				moves[key].z_bonus = float(imported[key].z_bonus)
			if JSON.parse_string(JSON.stringify(imported[key])) != moves[key]:
				return "Conflicting move ID "+key+". Choose a template without conflicting moves."
	moves.merge(imported)
	if moves.size()>1024: return "This copy would exceed 1,024 moves."
	var seen := {}
	for pair in args.slice(4):
		var key := pair.get_slice("=",0)
		var number := pair.get_slice("=",1)
		if pair.count("=")!=1 or seen.has(key) or not species.has(key) or not preload("pokemon_rules.gd").number_id(number,807):
			return "Use each existing species ID once, such as starter=25."
		seen[key] = true
		var row := preload("pokemon_editor.gd").reference_row(card,int(number),true)
		if row.has("error"): return row.error
		species[key].merge(row,true)
	var stage := store._stage(dest)
	if stage.is_empty(): return store.error
	var pack := stage.path_join("copy.mtepack")
	var copy := stage.path_join("project")
	var issue := ""
	if not store.pack(pack) or not store.restore(pack,copy):
		issue = store.error
	else:
		var manifest := store._manifest(copy)
		manifest.id = "mte_"+Crypto.new().generate_random_bytes(16).hex_encode()
		issue = Project.prepare_sun_copy(cfg.standalone,copy)
		cfg.standalone.battle_generation = 7
		cfg.standalone.base_product = Card.Sun.PRODUCT
		if issue.is_empty(): issue = preload("ultra_terrain.gd").assign(cfg.standalone,args[2])
		var prior: String = cfg.standalone.uid
		while cfg.standalone.uid == prior:
			cfg.standalone.uid = Project.new_id()
		if issue.is_empty():
			if not store._json(copy.path_join(Store.MANIFEST),manifest) or not store._json(Context.table_path("adventure"),cfg) or not store._json(Context.table_path("moves"),moves) or not store._json(Context.table_path("species"),species):
				issue = "Could not save standalone data."
	Context.root = original
	Context.project_id = old_id
	if issue.is_empty() and not store._finish(copy,dest): issue=store.error
	store._clean(stage)
	if issue.is_empty():
		print("Created ",dest," with Ultra Sun rules, 11 terrain brushes, 728 move records and ",seen.size()," mapped species.")
	return issue

func _run(args: PackedStringArray) -> String:
	if args.size()>=4 and args[0]=="sun-copy":
		return _sun_copy(args)
	if not args.is_empty() and args[0]=="gameplay-check":
		return preload("gameplay_check.gd").new().run(args.slice(1))
	var card := Card.new()
	var store := Store.new()
	if args.size() >= 3 and args[0] == "asset-backup":
		if not store.activate(args[1]):
			return store.error
		if args.size() > 3 and not args[3].is_valid_int():
			return "Pass the ZIP limit in MB first, then optional source files or folders."
		var backup := AssetBackup.new()
		var mb := int(args[3]) if args.size() > 3 else 200
		if not backup.export_set(args[2],mb,args.slice(4),_progress):
			return backup.error
		print(backup.summary())
		return ""
	if args.size() == 3 and args[0] == "asset-restore":
		var restore := AssetBackup.new()
		if not restore.unpack(args[1],args[2],_progress) or not restore.finish_restore():
			return restore.error
		print(restore.summary(),"  ",Context.root)
		return ""
	if args.size() == 3 and args[0] == "new":
		if not store.create_independent(args[1],args[2]):
			return store.error
		print("Created ",Context.root,"  ",Project.title_id(Context.read_table("adventure").standalone.uid))
		return ""
	if args.size() == 2 and args[0] == "memory":
		if not store.activate(args[1]): return store.error
		var compiler := NativeBuild.new()
		if not compiler.measure(): return compiler.error
		print(JSON.stringify(compiler.usage))
		return ""
	if args.size() == 3 and args[0] in ["cia","large-cia"]:
		if not store.activate(args[1]):
			return store.error
		var native := NativeBuild.new()
		if not native.build(args[2],args[0]=="large-cia",func(message): print(message)):
			return native.error
		print("Built ",args[2],"  ",Project.title_id(Context.read_table("adventure").standalone.uid),"  SHA-256 ",native.digest)
		return ""
	if args.size() == 2 and args[0] == "inspect":
		var result := card.inspect(args[1],_progress)
		if result.is_empty(): return card.error
		var summary := {"product":card.product,"card_bytes":card.card_size,"files":card.files.size(),"species":card.max_species,"record_bytes":card.stride}
		if card.sun:
			summary["form_records"] = Card.Sun.ROWS-Card.Sun.SPECIES-1
			summary["moves"] = card.sun.tables.rows.moves.size()
			summary["items"] = card.sun.tables.rows.items.size()
			summary["party_slots"] = card.sun.tables.rows.trainers.size()
		print(JSON.stringify(summary))
		return ""
	if args.size() in [3, 4] and args[0] == "import":
		var plan := card.inspect(args[1], _progress)
		if plan.is_empty():
			return card.error
		if args.size() == 4:
			plan.english_title = args[3]
		if not store.create_card(args[2], plan):
			return store.error
		print("Created ", Context.root, " (", card.product, ") with ", card.files.size(), " RomFS files in the source.")
		return ""
	if args.size() == 3 and args[0] == "restore":
		return "" if store.restore(args[1], args[2]) else store.error
	if args.size() == 3 and args[0] == "unpack":
		var unpacked := Maps.run("unpack", [args[1], args[2]])
		return "" if unpacked.ok else unpacked.message
	if args.size() >= 4 and args[0] == "maps":
		var mode := args[1]
		if not ((mode in ["prepare", "sync"] and args.size() == 4) or (mode == "edit" and args.size() == 5) or (mode == "new" and args.size() in [8, 12]) or (mode in ["compile", "import-tiles"] and args.size() == 6)):
			return "Use maps prepare|sync|edit|new|compile|import-tiles PROJECT SOURCE with the arguments in the guide."
		if not store.activate(args[2]):
			return store.error
		if not store.is_card():
			return "Select a 3DS source project."
		var plan := Context.read_table("cartridge")
		if plan.product != Card.PRODUCT:
			return "The map companion currently supports Omega Ruby only."
		var params := [Context.root, args[3], plan.source_sha256]
		params.append_array(Array(args.slice(4)))
		var report := Maps.run(mode, params)
		if not report.ok:
			return report.message
		print(report.message)
		return ""
	if (args.size() == 4 and args[0] == "build") or (args.size() == 3 and args[0] == "checkpoint"):
		if not store.activate(args[1]):
			return store.error
		if args[0] == "checkpoint":
			return "" if store.pack(args[2]) else store.error
		if not store.is_card():
			return "Select a 3DS source project."
		if not card.build(args[2], args[3], Context.read_table("cartridge"), _progress, Context.root):
			return card.error
		print("Built ", args[3], "  SHA-256 ", card.digest)
		return ""
	return "Use absolute paths after -- with sun-copy PROJECT ULTRA.3ds NEW_FOLDER [species_id=NUMBER ...] or gameplay-check PROJECT NEW_FOLDER [RUBY.3ds] or asset-backup PROJECT NEW_FOLDER [MB [SOURCE...]] or asset-restore ZIP NEW_FOLDER or new NEW_DIRECTORY TITLE or memory project.mteproj or cia|large-cia project.mteproj NEW_FILE.cia or inspect SOURCE.3ds or import SOURCE.3ds NEW_DIRECTORY [ENGLISH_TITLE] or build project.mteproj SOURCE.3ds NEW_OUTPUT.3ds or checkpoint project.mteproj NEW_FILE.mtepack or restore CHECKPOINT NEW_DIRECTORY or maps MODE PROJECT SOURCE [OPTIONS] or unpack ZIP NEW_OUTPUT.3ds"

func _initialize() -> void:
	print(ProjectSettings.get_setting("application/config/name"), " (", Context.EDITION, ")")
	var error := _run(OS.get_cmdline_user_args())
	if not error.is_empty():
		printerr(error)
	quit(0 if error.is_empty() else 1)
