extends RefCounted
## Private integration run. Supply a trainer battle project with your own assets.
## Inspect both resulting CIAs on a dual-screen 3DS or in Azahar before sign-off.
const Art = preload("res://mte/ui_art.gd")
const Builder = preload("res://mte/independent_build.gd")
const Context = preload("res://mte/context.gd")
const Maps = preload("res://mte/map_tools.gd")
const Store = preload("res://mte/project_store.gd")

func _check_battle() -> String:
	var adventure:=Context.read_table("adventure")
	var assets: Dictionary=adventure.standalone.assets
	var trainers:=Context.read_table("trainers")
	var required:=["hero"]
	for id in adventure.starters: required.append("species:"+str(id))
	var found:=false
	for map in Context.read_table("maps").values():
		for event in map.events:
			if event.kind!="trainer": continue
			found=true
			required.append("actor:"+str(event.get("actor","")))
			for member in trainers[event.id].party: required.append("species:"+str(member.id))
	if not found: return "Supply a trainer battle with assigned artwork."
	for slot in required:
		if not assets.has(slot) or not FileAccess.file_exists(Context.root.path_join(assets[slot].file)):
			return "Assign your original or custom artwork for "+slot
	return ""

func _fill(art: Art, image: String, cache: String) -> String:
	var scan:=Maps.run("ui-index",[image,cache])
	var error: String=""
	var archive:=ZIPReader.new()
	if not scan.ok: error=scan.message
	elif archive.open(cache)!=OK: error="Cannot read local templates."
	else:
		if not art.fill_from_ruby(archive): error=art.error
		archive.close()
	if FileAccess.file_exists(cache): DirAccess.remove_absolute(cache)
	return error

func run(args: PackedStringArray) -> String:
	if args.size() not in [2,3]:
		return "Pass the full paths to project.mteproj, a new private output folder and optionally your Ruby .3ds."
	var store:=Store.new()
	if not store.activate(args[0]): return store.error
	if not store.is_independent(): return "Choose a standalone project."
	var sun := Builder.Project.Battle.is_sun(Context.read_table("adventure").standalone)
	if sun and args.size()==3: return "Ultra Sun checks use the project’s assigned artwork. Omit the Ruby image."
	var error:=_check_battle()
	if error: return error
	var hero: Dictionary=Context.read_table("adventure").standalone.assets.hero
	if sun and not hero.has("watercolor"): hero.watercolor=false
	if hero.file.ends_with(".glb"):
		var player:=Builder.Art.new().resolve(hero,"hero")
		var defaults:=Builder.Motion.player_defaults(Context.root,hero,player,"hero",sun)
		print("Player on foot • ",Builder.Motion.player_walk_status(Context.root,defaults))
		for id in defaults:
			print("Player GLB • ",(Builder.Motion.SUN_PLAYER if sun else Builder.Motion.PLAYER)[id-1]," • ",defaults[id])
	var dest:=args[1].simplify_path()
	if not dest.is_absolute_path() or dest.begins_with(Context.root+"/") or DirAccess.make_dir_absolute(dest)!=OK:
		return "Use a new absolute output folder outside the project."
	var checkpoint:=dest.path_join("input.mtepack")
	if not store.pack(checkpoint) or not store.restore(checkpoint,dest.path_join("test")): return store.error
	DirAccess.remove_absolute(checkpoint)
	var image:="" if sun else (args[2] if args.size()==3 else OS.get_environment("MTE_OR_RUBY_IMAGE"))
	var field: Dictionary = Context.read_table("adventure").standalone
	if field.get("ultra_terrain",false):
		error=preload("ultra_terrain.gd").verify(field)
		if error.is_empty(): print("Verified all 11 Ultra Sun terrain brushes in the private copy.")
	elif sun:
		return "Import Ultra Sun terrain in Game Settings before the Gen 7 gameplay check."
	else:
		error=preload("ruby_terrain.gd").prepare(store,image,dest.path_join("terrain"))
	if error: return error
	var art:=Art.new()
	if not art.open_project(Context.root,false): return art.error
	var prior:=art.edits.duplicate(true)
	if not image.is_empty():
		error=_fill(art,image,dest.path_join("templates.zip"))
		if error: return error
	for key in prior:
		if art.edits.get(key)!=prior[key]: return "Artwork unexpectedly replaced for "+key
	# A clean Ultra Sun project uses the native text controls. Never require a
	# theme from a different game to make a field or battle check runnable.
	var required := [0,2,4,6,10,11,16,18,63,64,67,68,69,70,79]
	if sun and prior.is_empty():
		required.clear()
		print("Ultra Sun • built-in controls, no UI image overrides.")
	for id in required:
		var key: String=Art.Slots.SLOTS[id][0]
		if not art.edits.has(key): return "Supply your own "+art.slots[key].label+("." if sun else " or a Ruby image.")
	for key in art.edits:
		if art.edits[key].png==Art.guide(art.slots[key]).save_png_to_buffer():
			return "Replace the example with your own art for "+key
	if not art.write_theme(Context.root.path_join(Art.FILE),true): return art.error
	var saved:=Art.new()
	if not saved.open_project(Context.root,false) or saved.edits!=art.edits: return "Saved UI differs from the draft."
	print("Verified ",saved.edits.size()," UI images, including ",prior.size()," prior assignments.")
	for large in [false,true]:
		var build:=Builder.new()
		var output:=dest.path_join("large.cia" if large else "standard.cia")
		if not build.build(output,large): return build.error
		if build.digest.is_empty() or build.digest!=FileAccess.get_sha256(output):
			return "Could not verify "+output
		print(output,"  ",build.digest)
	print("Both builds verified. Gameplay still requires a dual-screen check.")
	return ""
