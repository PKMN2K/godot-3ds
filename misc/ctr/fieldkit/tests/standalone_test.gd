extends SceneTree
const Studio = preload("res://tests/studio_fixture.gd")
const Context = preload("res://mte/context.gd")
const Store = preload("res://mte/project_store.gd")
const Build = preload("res://mte/independent_build.gd")
const Project = preload("res://mte/independent.gd")
const Tiles = preload("res://addons/map_painter/tiles.gd")
var failures := 0

func check(condition: bool, reason: String) -> void:
	if not condition:
		failures += 1
		printerr("FAIL ",reason)

func _initialize() -> void:
	_run.call_deferred()

func check_field_settings() -> void:
	var field := preload("res://mte/field_actions.gd").new()
	var info := {"assets":{},"field":{"maps":{"pier":[["bridge_ns",1,0,2]]},"rules":{"fly":"allow","cut":"deny"}}}
	var maps := {"pier":{}}
	var items := {"balance_badge":{},"old_rod":{}}
	check(field.setup(info,{"sharpedo":{}},items,maps).is_empty(),"Valid field bindings")
	check(field.rules[0]==1 and field.rules[1]==-1 and field.rules[2]==0 and field.rules[9]==2,"Badge, exception, locked and rod gates")
	check(field.mounts.sharpedo[0]==2 and not field.mounts.sharpedo[1],"Sharpedo uses its rider pose and disables casting")
	var cells := PackedByteArray([1,0,0,0,5,0,1,1,1,0,0,0,5,0,1,1])
	check(field.paint("pier",cells,2,2,maps).is_empty() and cells[6]==0 and cells[7]==3 and cells[15]==3,"Elevated path preserves water")
	cells[7] = 0
	check(not field.paint("pier",cells,2,2,maps).is_empty(),"Reject a bridge on dry ground")
	info.field.rules.surf = "missing"
	check(not field.setup(info,{},items,maps).is_empty(),"Reject unknown override")
	var moves := {"flash":{},"dig":{},"dive":{"serial":0},"custom":{"name":"Fly"}}
	preload("res://mte/move_profiles.gd").field_bindings(moves)
	check(moves.flash.serial==148 and moves.dig.serial==91 and moves.dive.serial==0 and not moves.custom.has("serial"),"Canonical moves and explicit overrides")
	var pair := {"pond":{"bounds":[0,0,3,1]},"floor":{"bounds":[0,0,3,1]}}
	var dive := {"assets":{},"field":{"maps":{"pond":[["dive",0,0,"floor",0,0]]}}}
	var pool := PackedByteArray([5,0,1,1,5,0,1,1,5,0,1,1])
	check(field.setup(dive,{},items,pair).is_empty() and not field.paint("floor",pool,3,1,pair).is_empty(),"Reject missing return")
	check(not field.paint("floor",pool,3,1,pair).is_empty(),"Repeat validation still rejects missing exit")
	dive.field.maps.floor=[["surface",2,0,"floor",0,0]]
	check(field.setup(dive,{},items,pair).is_empty() and not field.paint("floor",pool,3,1,pair).is_empty(),"A return loop is not an exit")
	pair.floor.events=[{"kind":"warp","at":[2,0],"map":"pond","layer":"deck"}]
	check(not field.paint("floor",pool,3,1,pair).is_empty(),"A deck warp cannot rescue a diver")
	pair.floor.events[0].layer="water"
	check(field.paint("floor",pool,3,1,pair).is_empty(),"An accessible alternate warp is valid")
	pair.floor.erase("events")
	dive.field.maps.floor=[["surface",2,0,"pond",0,0]]
	var blocked := pool.duplicate()
	blocked[7]=0
	check(field.setup(dive,{},items,pair).is_empty() and not field.paint("floor",blocked,3,1,pair).is_empty(),"Reject disconnected return")
	dive.field.zones={"floor":{"seaweed":[[1,0]]}}
	check(field.setup(dive,{},items,pair).is_empty() and field.paint("floor",pool,3,1,pair).is_empty() and pool[5]==11,"Connected Dive return and seaweed")
	dive.field.maps.erase("floor")
	dive.field.defaults={"protect_hms":false,"switch":false,"exp_share":"allow","badges":["balance_badge"]}
	dive.field.zones.floor={"scripted_exit":true}
	check(field.setup(dive,{},items,pair).is_empty() and field.options.mask==3 and field.options.gates[0]==-1 and field.paint("floor",blocked,3,1,pair).is_empty(),"Scripted exit and explicit defaults")
	dive.field.maps.pond.append(["rock_smash",1,0,"puzzle"])
	check(field.setup(dive,{},items,pair).is_empty() and field.pages.pond[1][3]==1,"Puzzle rocks skip map rewards")
	dive.field.zones.floor={"rock_items":["missing"]}
	check(not field.setup(dive,{},items,pair).is_empty(),"Reject invalid rock drops")
	items.heart_scale = {}
	items.plume_fossil = {}
	for zone in [18, 189, 0]:
		dive.field.zones.floor = {"rock_zone":zone}
		var flag := 0 if zone==18 else (32 if zone==189 else 64)
		check(field.setup(dive,{},items,pair).is_empty() and field.options.encoded.floor[0]==flag and field.options.encoded.floor[3]==50,"Select rock table by source zone")
	check(field.options.rewards[0]==-1 and field.options.rewards[1]==2 and field.options.rewards[14]==3,"Keep missing item slots and map named drops")
	for bad in [{"rock_zone":536},{"rock_table":-1},{"rock_table":1.5},{"rock_table":0,"rock_zone":18}]:
		dive.field.zones.floor=bad
		check(not field.setup(dive,{},items,pair).is_empty(),"Reject ambiguous or invalid rock table")
	dive.field.zones.floor={"hidden_chance":0,"rock_chance":100,"rock_items":[]}
	check(field.setup(dive,{},items,pair).is_empty() and field.options.encoded.floor==PackedInt32Array([152,100,20,0,0]),"Keep explicit percentages and an empty drop list")
	var native := preload("res://mte/native_program.gd")
	check(native.image(PackedByteArray([1,2,3])).is_empty(),"Reject non-ELF launchers")
	check(native.expand(PackedByteArray([1,2,3,4,5,6,7,8]),8).is_empty(),"Reject invalid compressed code")

func check_rides() -> void:
	const Field = preload("res://mte/field_actions.gd")
	const Motion = preload("res://mte/motion_data.gd")
	var field := Field.new()
	var rides := {"tauros":{"unlock":"allow","size":1.8,"seat":0.75},"lapras":{"unlock":"permit","paired":true}}
	var row := {"battle_generation":7,"assets":{},"field":{"rides":rides}}
	var species := {"kyogre":{"name":"Test"}}
	var items := {"balance_badge":{},"permit":{},"fishing_rod":{},"old_rod":{}}
	var maps := {"pier":{"bounds":[5,4,9,5],"events":[{"kind":"pickup","at":[5.5,4.5]}]}}
	check(field.setup(row,species,items,maps).is_empty(),"Ultra Sun ride gates")
	check(field.mounts.is_empty() and not field.rules[0] and field.rules[9]==3,"Only the Gen 7 rod")
	check(field.rides.tauros==[-1,750,1800,0,0,0] and field.rides.lapras==[2,550,1500,1,0,0],"Seat, size, item and paired settings")
	check(field.rides.charizard[0]==0,"Unconfigured rides start locked")
	var menu := Project.slots(species,true)
	check(menu.has("ride:lapras") and menu.has("gear:water") and menu.has("gear:land") and not menu.has("mount:kyogre"),"Separate ride artwork")
	check(not Project.slots(species).has("ride:lapras"),"Other profiles retain their own artwork")
	var titles := PackedStringArray(["Idle","Walk","Tauros Idle","Sharpedo Jet","Acro Bike","Dive"])
	check(Motion.player_clips(titles,false,{},true)=={1:"Idle",2:"Walk",5:"Tauros Idle",25:"Sharpedo Jet"},"Gen 7 animation names")
	var shared_gear := {"sun_clips":{26:"Charizard Glide"}}
	check(Motion.player_defaults("",{},shared_gear,"gear:water",true).is_empty() and Motion.player_defaults("",{},shared_gear,"gear:land",true).has(26),"Only land Ride Wear carries flight")
	var flight := PackedStringArray(["Glide","Action","Walk","Charizard Glide"])
	check(Motion.mount_clips(flight,true)=={4:"Glide",2:"Walk"} and Motion.mount_clips(flight)=={4:"Action",2:"Walk"},"Glide is specific to the flying mount")
	check(Motion.player_clips(flight,false,{},true)=={2:"Walk",26:"Charizard Glide"} and not Motion.player_clips(flight).has(26),"Gen 7 flight rider slot")
	check(not Motion.player_clips(PackedStringArray(["Charizard Glide","charizard_glide"]),false,{},true).has(26),"Reject ambiguous rider clips")
	for invalid in [{"unknown":{}},{"lapras":{"unlock":"unknown"}},{"tauros":{"size":-1}},{"machamp":{"paired":1}},{"tauros":{"seat":"low"}},{"mudsdale":{"other":1}}]:
		row.field.rides = invalid
		check(not field.setup(row,species,items,maps).is_empty(),"Reject invalid ride")
	row.field.rides = rides
	row.field.rules = {"surf":"allow"}
	check(not field.setup(row,species,items,maps).is_empty(),"Reject HM bypass")
	row.field.erase("rules")
	row.field.maps = {"pier":[["hidden_item",0,0],["rough",1,0],["jet_rock",2,0],["fishing_spot",3,0]]}
	var cells := PackedByteArray([1,0,0,0,1,0,0,0,5,0,1,1,5,0,1,1])
	check(field.setup(row,species,items,maps).is_empty() and field.paint("pier",cells,4,1,maps).is_empty(),"Ride features and local pickup coordinates")
	var bytes := StreamPeerBuffer.new()
	field.write(bytes,{"ride:tauros":15},species.keys(),maps.keys())
	check(bytes.data_array.decode_u32(0)==Field.PAGER and bytes.data_array.decode_s32(4)==-1 and bytes.data_array.decode_u32(8)==15 and bytes.data_array.decode_u32(200)==Field.MAGIC,"Ride field binary order")
	maps.pier.events.clear()
	check(not field.paint("pier",cells,4,1,maps).is_empty(),"Hidden pickup requires an item event")
	maps.pier.events.append({"kind":"pickup","at":[5.5,4.5]})
	cells[11] = 0
	check(not field.paint("pier",cells,4,1,maps).is_empty(),"Jet rocks require water")
	row.field.maps.pier=[["dive",0,0,"pier",2,0]]
	check(not field.setup(row,species,items,maps).is_empty(),"No Dive in Gen 7")
	row.battle_generation=6
	check(not field.setup(row,species,items,maps).is_empty(),"No Ride Pager in Gen 6")
	var root := ProjectSettings.globalize_path("user://sun-template-"+str(Time.get_ticks_usec()))
	DirAccess.make_dir_recursive_absolute(root+"/models")
	DirAccess.make_dir_recursive_absolute(root+"/"+Motion.FOLDER)
	var filename := "models/"+"a".repeat(64)+".glb"
	var clip := Motion.FOLDER+"/hero-5.p3a"
	DirAccess.make_dir_recursive_absolute(root+"/data")
	DirAccess.make_dir_recursive_absolute(root+"/opening")
	var logo := "opening/"+"b".repeat(64)+".png"
	var theme := preload("res://mte/ui_art.gd").FILE
	for path in [filename,clip,logo,theme]:
		var sample := FileAccess.open(root+"/"+path,FileAccess.WRITE)
		sample.close()
	var template := {"home_menu":{},"assets":{"icon":{"file":logo},"hero":{"file":filename},"actor:trainer":{"file":filename}},"field":{"rules":{"fly":"allow"}}}
	check(Project.prepare_sun_copy(template,root).is_empty() and template.assets.is_empty() and not template.has("field"),"Separate artwork and legacy gates in the new copy")
	check(not FileAccess.file_exists(root+"/"+filename) and not FileAccess.file_exists(root+"/"+clip),"Remove only staged character files")
	check(not template.has("home_menu") and not FileAccess.file_exists(root+"/"+logo) and not FileAccess.file_exists(root+"/"+theme),"No template icon or UI carried into Ultra Sun")
	for suffix in ["/models","/"+Motion.FOLDER,"/animations","/opening","/data",""]: DirAccess.remove_absolute(root+suffix)

func check_ultra_terrain() -> void:
	var field := preload("res://mte/ultra_terrain.gd")
	check(field.DIGESTS.size()==11 and field.ROLES.size()==11,"All field material slots")
	for key in Project.TERRAIN:
		check(field.DIGESTS.get(key,"").length()==64,"Field material identity "+key)
	check(field.verify({"assets":{}})!="","Reject absent terrain")
	check(field.verify({"assets":{},"ruby_terrain":true})!="","Reject mixed terrain flags")
	# Three literal bytes then a copy from the same output. Cover short,
	# medium and extended LZ11 lengths, including overlapping copies.
	for pair in [[9,[0x50,2]],[20,[0,0,2]],[276,[0x10,0,0,2]]]:
		var compressed := PackedByteArray([17,pair[0]&255,pair[0]>>8,0,16,65,66,67])
		compressed.append_array(PackedByteArray(pair[1]))
		check(field._unpack(compressed).get_string_from_ascii()=="ABC".repeat(92).left(pair[0]),"Field compression")
		check(field._unpack(compressed.slice(0,-1)).is_empty(),"Truncated back reference")
	check(field._unpack(PackedByteArray([17,3,0,0,128,32,0])).is_empty(),"Reject invalid distance")
	check(field._part(PackedByteArray([66,71,1,0,12,0,0,0,14,0,0,0,7,9]),0)==PackedByteArray([7,9]),"Read nested field pack")
	check(field._texture(PackedByteArray())==null,"Reject absent texture")
	# A synthetic, uniform ETC1A4 tile with one opaque pixel.
	var texture := PackedByteArray()
	texture.resize(192)
	texture.encode_u32(0,0x15041213)
	texture.encode_u16(104,8)
	texture.encode_u16(106,8)
	texture.encode_u16(108,43)
	texture[128]=15
	var image := field._texture(texture)
	check(image!=null and image.get_pixel(0,7).a8==255 and image.get_pixel(0,6).a8==0,"Field alpha tile orientation")
	check(field._texture(texture.slice(0,-1))==null,"Reject truncated field texture")

func check_ultra_moves() -> void:
	var profiles := preload("res://mte/move_profiles.gd")
	var data := PackedByteArray()
	data.resize(40)
	data[2] = 1
	data[3] = 60
	data[4] = 100
	data[5] = 12
	data.encode_u16(16,419)
	data.encode_u16(30,622)
	data[32] = 101
	data.encode_u16(36,64)
	var move := profiles.decode(data,728,"Test")
	check(profiles.valid(move) and not move.contact and move.flags==64 and move.z_power==101,"Gen 7 flags follow the Z fields")
	var ruby := profiles.decode(data.slice(0,36),1,"Test")
	check(ruby.contact and not ruby.has("z_power"),"Gen 6 flags keep their original offset")
	data[2] = 0
	check(not profiles.decode(data,1,"Test").has("z_power"),"No damaging Z-Power for status moves")
	data[33] = 3
	data[34] = 255
	var splash := profiles.decode(data,150,"Status")
	check(splash.z_bonus==3 and profiles.valid(splash),"Read only the Gen 7 status bonus byte")
	check(not profiles.decode(data,702,"Signature").has("z_bonus"),"Exclude the powered status result")
	check(not profiles.decode(data.slice(0,36),150,"Status").has("z_bonus"),"Keep Gen 6 status moves unchanged")
	for value in [-1,31,1.5,true,"1"]:
		check(not profiles.valid({"z_bonus":value,"category":"status"}),"Invalid Z bonus "+str(value))
	check(not profiles.valid({"z_bonus":1,"category":"physical"}),"Status bonuses cannot modify attacks")
	var z := preload("res://mte/z_moves.gd")
	var items := z.templates()
	check(items.size()==35 and z.SIGNATURE.size()==17 and z.BONUS.size()==31,"Z-Crystal and status catalogs")
	check(items.crystal_electric.name=="Electrium Z" and items.signature_794.name=="Pikanium Z","Crystal name mapping")
	for item in items.values(): check(z.item_issue(item)=="","Valid crystal "+item.name)
	var invalid_item: Dictionary = items.signature_794.duplicate()
	invalid_item.element="electric"
	check(z.item_issue(invalid_item)!="","Signature crystals cannot fall back to typed attacks")
	for code in z.SIGNATURE:
		var party := {"custom":{"name":"Custom","z_signature":code}}
		var entries := {"first":{"serial":z.SIGNATURE[code][0]},"second":{"serial":z.SIGNATURE[code][1]}}
		check(z.resolve(party,entries).get(code)==2,"Find result by serial for "+code)
		entries.extra=entries.second
		check(z.resolve(party,entries).has("error"),"Reject ambiguous output for "+code)
		entries.clear()
		check(z.resolve(party,entries).has("error"),"Reject missing output for "+code)
	for invalid in [{"z_power":256},{"z_power":-1},{"z_power":2.5},{"serial":729},{"routine":420}]:
		check(not profiles.valid(invalid),"Reject move "+str(invalid))

func check_ultra_battles() -> void:
	var battles := preload("res://mte/battle_data.gd")
	var rules := preload("res://mte/pokemon_rules.gd")
	var z := preload("res://mte/z_moves.gd")
	var cfg := {"standalone":{"battle_generation":7}}
	var rows := {"base":{"ability":"Water Bubble"},"alt":{"ability":"sun_233"}}
	var book: Dictionary = battles.local(cfg,rows)
	check(battles.validate(book)=="" and book.abilities.size()==42,"All Gen 7 presets resolve exactly once")
	check(book.abilities["Water Bubble"].argument=="199" and book.abilities.sun_233.argument=="233","Legacy names and stable preset IDs")
	book.abilities.sun_233.name="Edited display name"
	cfg.standalone.battle=book
	var restored: Dictionary=battles.local(JSON.parse_string(JSON.stringify(cfg)),rows)
	check(restored.abilities.sun_233.argument=="233" and restored.abilities.sun_233.name=="Edited display name","Preserve edited presets after reload")
	check(battles.local({"standalone":{}},rows).abilities.size()==2,"Ruby has no additional presets")
	var settings := {"call_rate":9,"sos_mode":1,"sos_ally":"base","sos_rare":"alt","ultra_form":"alt","ability_form":"alt"}
	check(rules.check_species("base",settings,false,rows)=="","Valid form and SOS links")
	for invalid in [{"call_rate":256},{"call_rate":-1},{"call_rate":0.5},{"sos_mode":3},{"ultra_form":"base"},{"ability_form":"missing"},{"sos_ally":"missing"}]:
		check(rules.check_species("base",invalid,false,rows)!="","Reject invalid battle settings "+str(invalid))
	check(z.battle_items().adrenaline_orb.effect=="orb" and not z.templates().has("adrenaline_orb"),"Orb is separate from the crystal list")
	check(z.item_issue({"held":"memory","effect":"hold"})!="","RKS memory needs a type")

func check_frame_rate(page, store) -> void:
	check_rides()
	check_ultra_battles()
	check_ultra_moves()
	check_ultra_terrain()
	var initial := Context.read_table("adventure")
	var rate: OptionButton = page.fields.render_fps
	check(rate.get_selected_id()==60 and not page.dirty(),"Existing projects use full refresh")
	for value in [0,30,40.5,61,"40",true,null]:
		var invalid := initial.duplicate(true)
		invalid.standalone.render_fps = value
		check(not store.save_independent(invalid,initial),"Accepted invalid frame rate "+str(value))
	check(page.fields.battle_generation is Label and page.fields.battle_generation.text.ends_with("Gen 6"),"Legacy projects keep Gen 6 rules")
	for value in [0,5,6.5,8,"7",true,null]:
		var invalid := initial.duplicate(true)
		invalid.standalone.battle_generation = value
		check(not store.save_independent(invalid,initial),"Accepted invalid generation "+str(value))
	for fps in [40,60]:
		rate = page.fields.render_fps
		rate.select(rate.get_item_index(fps))
		rate.item_selected.emit(rate.selected)
		check(page.dirty() and page._save() and not page.dirty(),"Save frame rate")
		page._load_form()
		check(page.fields.render_fps.get_selected_id()==fps,"Reload frame rate")
		for inline_data in [true,false]:
			var stream := Build.Large.new()
			stream.counting = true
			stream.inline_data = inline_data
			var build := Build.new()
			check(build._compile_world(stream),build.error)
			var bytes := build.buffer.data_array
			check(bytes.decode_u32(32)==int(not inline_data),"Preserve CIA storage mode")
			check((bytes.decode_u32(36)==0x3034544d)==(fps==40),"MT40 tag in both CIA modes")
			check(bytes.decode_u32(40 if fps==40 else 36)==0x3745544d,"World version after frame rate")
		# Build a separate Ultra Sun fixture. No project can change its ROM profile on save.
		var settings := Context.read_table("adventure")
		var sun := settings.duplicate(true)
		sun.standalone.battle_generation = 7
		sun.standalone.base_product = "CTR-P-A2AA"
		check(not page._import_gear("user://missing-gear.json").is_empty(),"No Ultra Sun gear in Omega Ruby")
		check(not store.save_independent(sun,settings),"Cannot change the active project's source game")
		check(store._json(Context.table_path("adventure"),sun),"Write Ultra Sun fixture")
		page._load_form()
		check(page.fields.battle_generation.text.ends_with("Gen 7"),"Ultra Sun always shows Gen 7")
		var pager: ConfirmationDialog = page._ride_settings()
		pager.confirmed.emit()
		check(page.cfg.standalone.get("field",{}).get("rides",{}).size()==7,"All seven pager rows apply from the editor")
		var before_kit: Dictionary = page.cfg.duplicate(true)
		var missing := "user://missing-gear-"+str(Time.get_ticks_usec())+".json"
		var kit_rows := {}
		for id in page.cfg.standalone.field.rides:
			kit_rows[id] = {"size":2.0,"forward":0.1,"lift":-0.1,"seat":0}
		check(store._json(missing,{"format":"mte-ride-gear-1","rides":kit_rows}),"Create incomplete kit")
		check(page._import_gear(missing).contains("land.glb") and page.cfg==before_kit,"Incomplete kit leaves assignments intact")
		kit_rows.tauros.unlock = "allow"
		check(store._json(missing,{"format":"mte-ride-gear-1","rides":kit_rows}),"Create invalid kit")
		check(page._import_gear(missing).contains("tauros") and page.cfg==before_kit,"Kits cannot change unlocks")
		DirAccess.remove_absolute(ProjectSettings.globalize_path(missing))
		check(not store.save_independent(settings,sun),"Cannot save a Gen 6 profile over Ultra Sun")
		for inline_data in [true,false]:
			var stream := Build.Large.new()
			stream.counting = true
			stream.inline_data = inline_data
			var build := Build.new()
			check(build._compile_world(stream),build.error)
			var bytes := build.buffer.data_array
			var offset := 40 if fps==40 else 36
			check(bytes.decode_u32(32)==int(not inline_data),"Battle rules preserve CIA mode")
			check(bytes.decode_u32(offset)==0x3753544d and bytes.decode_u32(offset+4)==Build.GEN7_MAGIC and bytes.decode_u32(offset+8)==0x4145544d,"MTS7, MTG7 and advanced combat header")
			var invalid := sun.duplicate(true)
			invalid.standalone.erase("battle_generation")
			check(store._json(Context.table_path("adventure"),invalid) and not Build.new()._compile_world(stream),"No fallback when Ultra Sun generation is missing")
			invalid.standalone.battle_generation = 6
			check(store._json(Context.table_path("adventure"),invalid) and not Build.new()._compile_world(stream),"No Gen 6 export from Ultra Sun")
			check(store._json(Context.table_path("adventure"),sun),"Restore Ultra Sun fixture")
		check(store._json(Context.table_path("adventure"),settings),"Restore frame rate fixture")
		page._load_form()
	check(page.cfg.standalone.uid==initial.standalone.uid,"Changing frame rate preserves installation ID")

func _run() -> void:
	check_field_settings()
	var base := ProjectSettings.globalize_path("user://standalone "+Crypto.new().generate_random_bytes(10).hex_encode())
	DirAccess.make_dir_recursive_absolute(base)
	var studio = Studio.instantiate()
	root.add_child(studio)
	var store := Store.new()
	studio.action = "standalone"
	studio._selected(base.path_join("Quiet Bay.mteproj"))
	check(store.is_independent() and studio.active_page == "standalone",studio.status.text)
	check(studio.nav.available("settings") and studio.nav.available("models") and not studio.nav.available("link"),"Wrong toolbar")
	var page = studio.workspace
	check(not page.dirty(),"Dirty on open")
	check_frame_rate(page,store)
	var uid: String = page.cfg.standalone.uid
	check(Project.title_id(uid).begins_with("000400000E") and Project.product(uid).length()==10,"Identity")
	var before := Context.read_table("adventure")
	page.cfg.standalone.uid = "011C4"
	check(not page._save(),"Accepted retail ID")
	page.cfg.standalone.uid = uid
	page.cfg.title = "Blue Bay"
	page.cfg.players.hero = "Ari"
	page.cfg.funds = 72
	check(not studio._can_leave(),"Settings lost")
	var image := Image.create(16,16,false,Image.FORMAT_RGBA8)
	image.fill(Color("32bbac"))
	# A thumbnail may be flat. The build must preserve relief and UVs.
	var mesh := Build.new()
	var tri := PackedFloat32Array([0,0,0,0,0, 1,0.25,0,1,0, 0,0,1,0,1, 1])
	var slope := {"tex":image,"size":Vector3(1,0.25,1),"faces":tri}
	check(mesh._sprite(slope,true,false,true),mesh.error)
	var payload := mesh.buffer.data_array
	var offset := 16+16*16*2
	check(payload.size()==offset+32 and payload.decode_u32(8)==1 and payload.decode_u32(12)==1,"Terrain mesh lost")
	check(payload.decode_s16(offset+12)==256 and payload.decode_u16(offset+16)==15,"Elevation or UV lost")
	mesh.world_triangles = 100000
	check(not mesh._sprite(slope,true,false,true),"Accepted oversized mesh library")
	# Format checks only. Never boot a fixture as gameplay evidence.
	var terrain := preload("res://mte/ruby_terrain.gd")
	check(terrain.DIGESTS.size()==Project.TERRAIN.length(),"Incomplete Ruby terrain manifest")
	for code in Project.TERRAIN:
		check(terrain.DIGESTS.get(code,"").length()==64,"Missing terrain digest "+code)
	check(not before.standalone.has("ruby_terrain"),"New authored games opted into private test terrain")
	check(not terrain.verify(before.standalone).is_empty(),"Accepted sample terrain as Ruby terrain")
	var private_cfg := before.duplicate(true)
	private_cfg.standalone.ruby_terrain=true
	check(store.save_independent(private_cfg,before),store.error)
	var private_build := Build.new()
	check(not private_build.measure() and private_build.error.contains("Omega Ruby Lawn"),"Fell back to sample brushes")
	check(store.save_independent(before,private_cfg),store.error)
	var tagged := Build.new()
	check(tagged._sprite(slope,true,false,true,-1,true),tagged.error)
	check(tagged.buffer.data_array.decode_u32(12)==4,"Lost terrain tag")
	tagged.field_terrain=true
	tagged.usage={"pages":0,"maps":[]}
	for id in range(1,12): tagged.field_cost[id]={"bytes":4,"tex":2,"tri":1}
	tagged._map_cost({"name":"Sparse map","events":[]},PackedByteArray([1,0,0,0]),4)
	check(tagged.usage.maps[0].tri==11 and tagged.usage.maps[0].tex==22,"Streaming budget omitted terrain used by battles")
	var particle := Build.new()
	var stamp := Image.create(1,1,false,Image.FORMAT_RGBA8)
	stamp.fill(Color("ee448877"))
	for category in 2:
		check(particle._sprite({"tex":stamp},false,false,true,category),particle.error)
		var start := category*20
		check(particle.buffer.data_array.decode_u32(start+12)==2+category,"Impact category")
		check(particle.buffer.data_array.decode_u16(start+16)==0xe487,"Impact alpha or RGB lost")
	var rules := Build.new()
	rules._moves({"test":{"name":"A","type":"fire","category":"special","power":45,"accuracy":95,
		"pp":35,"priority":-2,"status":"burn","chance":25,"stage":"spe","change":-1,"recoil":0.25}})
	var wire := rules.buffer.data_array
	var at := 0
	for i in 18:
		while wire[at] != 0:
			at += 1
		at = (at+4)&~3
		if i==0:
			check(wire[at+13]==0,"Immunity lost")
		if i==1:
			check(wire[at+2]==1 and wire[at+4]==4,"Resistance or weakness lost")
		at += 20
	check(wire.decode_u32(at)==1,"Move count")
	at += 8
	var expected := [45,95,35,1,1,-2,4,25,5,-1,0,1024,0]
	for i in expected.size():
		check(wire.decode_s32(at+4*i)==expected[i],"Move field %d lost in the native build" % i)
	var art := base.path_join("test.png")
	check(image.save_png(art) == OK,"Fixture")
	page.action = "asset"
	page._selected(art)
	check(page.cfg.standalone.assets.has("icon"),page.status.text)
	page.slot.select(3)
	page._selected(art)
	check(page.cfg.standalone.assets.has("tile:g"),page.status.text)
	for key in Project.IMPACTS:
		var index := Project.slots(Context.read_table("species")).keys().find(key)
		page.slot.select(index)
		page._selected(art)
		check(page.cfg.standalone.assets.has(key) and Project.image_only(key),"Missing impact slot")
	check(page._save(),page.status.text)
	check(not page.dirty(),"Save did not clear edited flag")
	check(not store.save_independent(before,before),"Stale settings overwritten")
	var bad := before.duplicate(true)
	bad.standalone.assets["tile:p"] = {"file":"../makerom.exe"}
	check(not store.save_independent(bad,Context.read_table("adventure")),"Accepted executable asset")
	studio._show_page("maps")
	check(studio.active_page == "maps" and Tiles.overrides.has("g"),"Painter failed to load terrain")
	check(studio.workspace.doc.maps.has("start"),"Missing starting map")
	studio._show_page("pokemon")
	var pokemon = studio.workspace
	var hp: SpinBox = pokemon.controls["HP"]
	hp.value = 63
	check(pokemon.dirty() and not studio._can_leave(),"Unsaved record")
	pokemon._show_tab(2)
	pokemon._show_tab(0)
	check(pokemon.controls["HP"].value==63,"Changing tabs lost edits")
	check(pokemon._save(),"Save Pokémon")
	check(Context.read_table("species").dew.base.hp == 63,"Stat was not saved")
	studio._show_page("database")
	var database = studio.workspace
	for i in [0,1,2]:
		database.table.select(i)
		database._load_table()
		check(database.fields.inputs.has(["Power","Reward","Price"][i]),"Missing fields")
		if i == 0:
			check(database.fields.inputs.has("Priority") and database.fields.inputs.has("Condition"),"Missing battle fields")
			database.fields.inputs["Power"].value = 57
			database._switch_view()
			check(database.code.visible and JSON.parse_string(database.code.text).power == 57,"Advanced view lost edits")
			database._switch_view()
			database._save()
	database._duplicate()
	database.copy_id.text = "stone"
	var item: LineEdit = database.fields.inputs["Name"]
	item.text = "Smooth Stone"
	item.text_changed.emit(item.text)
	database._save()
	check(Context.read_table("items").has("stone"),"New item missing")
	studio._show_page("standalone")
	check(studio.workspace.cfg.title == "Blue Bay","Settings on reopen")
	studio.free()
	var native := Build.new()
	check(native.compile_world(),native.error)
	var bytes := native.buffer.data_array
	check(bytes.size() > 100 and bytes.decode_u32(0)==0x3745544d and bytes.decode_u32(4)==uid.hex_to_int(),"World header")
	var backup := base.path_join("test.mtepack")
	check(store.pack(backup),store.error)
	check(store.create_independent(base.path_join("second"),"New project"),store.error)
	check(Context.read_table("adventure").standalone.assets.is_empty(),"Assets shared")
	check(store.restore(backup,base.path_join("restored")),store.error)
	check(Context.read_table("adventure").standalone.uid == uid,"Identity lost")
	check(native.compile_world() and native.buffer.data_array == bytes,"World changed on restore")
	check(not native.build(base.path_join("demo.exe")),"Non-CIA output accepted")
	store._clean(base)
	print("Standalone editor, identity, project assets and native data: ",failures," failures")
	quit(int(failures!=0))
