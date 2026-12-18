extends SceneTree
## A small playable route. Pass output checkpoint and CIA paths to build it.
const Zone = preload("res://mte/zone_data.gd")
const FieldRules = preload("res://mte/field_rules.gd")
const AbilityRules = preload("res://mte/ability_rules.gd")
const Brush = preload("res://addons/map_painter/brush.gd")
const Tiles = preload("res://addons/map_painter/tiles.gd")
const Store = preload("res://mte/project_store.gd")
const Context = preload("res://mte/context.gd")
const Build = preload("res://mte/independent_build.gd")
const Editor = preload("res://mte/pokemon_editor.gd")
const Records = preload("res://addons/field_guide/records.gd")
var store := Store.new()
var failures := 0

func _initialize() -> void:
	run.call_deferred()

func check(test: bool, label: String) -> bool:
	if not test:
		failures+=1
		printerr("FAIL ",label)
	return test

func write(key: String, value: Dictionary) -> void:
	check(store._json(Context.table_path(key),value),"Write "+key)

func paced_route() -> void:
	var maps := Context.read_table("maps")
	var field: Dictionary = maps.start
	field.name="Fernbank Trail"
	field.world={"adaptive":true,"battle":1,"horde_rate":10}
	field.events=[]
	Brush.rectangle(field,"detail",Vector2i(1,1),Vector2i(22,16),".")
	Brush.rectangle(field,"ground",Vector2i(1,1),Vector2i(22,16),"g")
	Brush.rectangle(field,"detail",Vector2i(1,4),Vector2i(11,14),"h")
	Brush.rectangle(field,"detail",Vector2i(14,4),Vector2i(22,9),"h")
	Brush.rectangle(field,"ground",Vector2i(12,3),Vector2i(13,9),"p")
	Brush.rectangle(field,"ground",Vector2i(12,10),Vector2i(22,15),"w")
	for x in [2,4,6,8,10,11,14,15,17,20]:
		Brush.line(field,"detail",Vector2i(x,2),Vector2i(x,2),"t",1)
	for x in [2,5,10,19,21]:
		Brush.line(field,"detail",Vector2i(x,15),Vector2i(x,15),"r",1)
	field.encounters=[]
	for key in ["grass","grass_horde","surf","fish","good_rod","super_rod"]:
		var weights := FieldRules.slot_weights(key)
		for i in weights.size():
			var horde: bool = key=="grass_horde"
			var level := 2 if horde else (3+i%3)
			var row := {"id":"moss" if i%3==0 else "dew","levels":[level,level+1],"weight":weights[i],"method":"grass" if horde else key}
			if horde:
				row.formation="horde"
				if i==1: row.guest="moss"
			field.encounters.append(row)
	var cave := Zone.create(maps,"Echo Cavern",24,18,"Fernbank",true)
	var room: Dictionary = maps[cave]
	room.world.light=3
	room.world.battle=2
	room.world.escape=true
	room.encounters=[{"id":"moss","levels":[4,6],"weight":3,"method":"cave"},{"id":"dew","levels":[3,5],"weight":1,"method":"cave"}]
	for x in [2,5,7,17,20]:
		Brush.rectangle(room,"detail",Vector2i(x,4),Vector2i(x+1,6),"r")
		Brush.rectangle(room,"detail",Vector2i(x,11),Vector2i(x+1,12),"r")
	check(Zone.connect_pair(maps,"start",Vector2i(12,3),cave,Vector2i(12,2)).is_empty(),"Connect trail to cavern")
	write("maps",maps)
	var config := Context.read_table("adventure")
	var book: Dictionary = config.standalone.battle
	book.abilities.Ripple.rules=AbilityRules.parse(AbilityRules.PRESETS["Illuminate / Arena Trap / No Guard"],book.types).rules
	book.abilities.Ripple.description="Doubles the chance of a wild encounter."
	book.abilities.Canopy.rules=AbilityRules.parse(AbilityRules.PRESETS["Stench / White Smoke / Quick Feet"],book.types).rules
	book.abilities.Canopy.description="Halves the chance of a wild encounter."
	var items := Context.read_table("items")
	items.charm={"name":"Trail charm","price":150,"description":"Hold to reduce random encounters.","effect":"hold","held":"cleanse"}
	config.inventory.charm=1
	write("items",items)
	write("adventure",config)

func generation_route() -> void:
	# A controlled encounter for verifying the generated partner after capture.
	paced_route()
	var maps := Context.read_table("maps")
	maps.start.name="Willow Trail"
	maps.start.world={"rate":100,"battle":1}
	maps.start.encounters=[
		{"id":"dew","levels":[3,3],"weight":99},
		{"id":"moss","levels":[4,9],"weight":1},
		{"id":"dew","levels":[3,5],"weight":1,"method":"surf"},
		{"id":"moss","levels":[3,5],"weight":1,"method":"fish"}]
	for id in maps:
		if id!="start":
			maps[id].encounters.append({"id":"moss","levels":[2,4],"weight":1,"method":"cave","formation":"horde"})
	write("maps",maps)
	var species := Context.read_table("species")
	species.dew.nature="13"
	species.moss.nature=""
	species.moss.wild=["fruit","fruit",""]
	write("species",species)
	var config := Context.read_table("adventure")
	config.title="Willow Trail"
	var book: Dictionary = config.standalone.battle
	var script := "on wild 100 every all\ndo attract grass\ndo high_level\ndo synchronize"
	book.abilities.Ripple.rules=AbilityRules.parse(script,book.types).rules
	book.abilities.Ripple.description="Prefers Grass types, raises levels and passes on its nature."
	write("adventure",config)

# Optional local GLBs let the same battle test model framing and contact points.
func tactics_route(models: Array) -> void:
	var maps := Context.read_table("maps")
	maps.start.name="Scout Point"
	maps.start.world.rate=0
	write("maps",maps)
	var trainers := Context.read_table("trainers")
	trainers.scout.ai=7
	trainers.scout.bag=["tonic"]
	trainers.scout.party=[{"id":"moss","level":4},{"id":"brook","level":4}]
	trainers.scout.before="Watch how I switch and heal!"
	var moves := Context.read_table("moves")
	moves.gentle.power=240
	moves.splash.accuracy=100
	moves.splash.power=130
	moves.bash=moves.nudge.duplicate()
	moves.bash.name="Bash"
	moves.bash.power=55
	moves.leaf=moves.splash.duplicate()
	moves.leaf.name="Leaf shot"
	moves.leaf.type="grass"
	moves.leaf.power=30
	write("moves",moves)
	var species := Context.read_table("species")
	species.dew.types=["water","ghost"]
	species.dew.learn=[[1,"gentle"],[2,"splash"],[3,"ward"]]
	species.moss.learn=[[1,"nudge"],[2,"bash"]]
	species.brook=species.moss.duplicate(true)
	species.brook.name="Brookit"
	species.brook.types=["normal"]
	species.brook.learn=[[1,"nudge"],[2,"leaf"]]
	var cfg := Context.read_table("adventure")
	if not models.is_empty():
		if not check(models.size() in [2,4],"Supply two GLBs and optionally two hit images"): return
		for i in models.size():
			var entry := preload("res://mte/independent.gd").add_asset(models[i])
			if not check(entry.has("path"),entry.get("error","Missing test asset")): return
			if i>=2:
				var slot: String = preload("res://mte/independent.gd").IMPACTS[i-2]
				cfg.standalone.assets[slot]={"file":entry.path}
				continue
			for id in (["dew"] if i==0 else ["moss","brook"]):
				species[id].battle_size=i
				cfg.standalone.assets["species:"+id]={"file":entry.path}
	write("species",species)
	write("trainers",trainers)
	write("adventure",cfg)

func route() -> void:
	var maps := Context.read_table("maps")
	var field: Dictionary = maps.start
	field.name="Tidepool Trail"
	field.world={"rate":100,"battle":1}
	field.events=[{"kind":"trainer","name":"Scout","id":"scout","at":[13.5,9.5],"actor":"trainer"}]
	field.encounters=[{"id":"moss","levels":[4,4],"weight":5},
		{"id":"dew","levels":[5,6],"weight":3,"method":"surf"},
		{"id":"dew","levels":[3,4],"weight":2,"method":"fish"}]
	field.paint={"ground":[],"detail":[]}
	for z in 18:
		var ground := ""
		var detail := ""
		for x in 24:
			var water := z>=10 and z<=15 and x>=10 and x<=17
			ground+="w" if water else ("p" if z in [8,9] and x>=12 else "g")
			if z in [0,17] or x in [0,23] or (z==6 and x in [6,7,11,14,15,18]):
				detail+="t"
			elif z>=7 and z<=9 and x>=6 and x<=11:
				detail+="h"
			else:
				detail+="x" if z==7 and x in [12,13,17] else "."
		field.paint.ground.append(ground)
		field.paint.detail.append(detail)
	for z in [8,9]:
		Brush.line(field,"detail",Vector2i(4,z),Vector2i(10,z),"-",1)
	Brush.line(field,"detail",Vector2i(4,3),Vector2i(4,7),"|",1)
	Brush.line(field,"detail",Vector2i(12,3),Vector2i(12,5),"^",1)
	Brush.line(field,"detail",Vector2i(14,3),Vector2i(14,4),"v",1)
	Brush.line(field,"detail",Vector2i(17,3),Vector2i(19,3),"<",1)
	Brush.line(field,"detail",Vector2i(17,4),Vector2i(19,4),">",1)
	for brush in Brush.TRAVEL:
		check(Brush.layer(brush)=="detail" and Tiles._build(brush,0).get_width()==16,"Travel brush "+brush)
	check(FieldRules.habitat_code("fish")==3 and FieldRules.habitat_code("good_rod")==65539 and FieldRules.habitat_code("super_rod")==131075,"Independent rod and formation bits")
	field.encounters[2].method="missing"
	check(not Records.validate("maps",field).is_empty(),"Invalid habitat rejected")
	field.encounters[2].method="fish"
	write("maps",maps)
	var trainers := Context.read_table("trainers")
	trainers.scout.party.append({"id":"dew","level":4})
	write("trainers",trainers)
	var moves := Context.read_table("moves")
	moves.ward={"name":"Shell guard","category":"status","type":"water","power":0,"accuracy":100,"pp":10,"skill":"guard"}
	moves.gentle={"name":"Soft tap","category":"physical","type":"normal","power":60,"accuracy":100,"pp":30,"skill":"mercy"}
	moves.volley={"name":"Bubble rush","category":"special","type":"water","power":20,"accuracy":100,"pp":15,"skill":"barrage"}
	var invalid: Dictionary = moves.ward.duplicate()
	invalid.skill="barrage"
	check(not Records.validate("moves",invalid,["water"]).is_empty(),"Damaging skill on status move rejected")
	write("moves",moves)
	var species := Context.read_table("species")
	species.dew.learn.append_array([[4,"ward"],[5,"gentle"],[6,"volley"]])
	species.moss.ev={"hp":0,"atk":1,"def":0,"spa":0,"spd":0,"spe":0}
	species.moss.growth=4
	species.moss.catch_rate=200
	species.moss["yield"]=168
	species.moss.wild=["fruit","fruit","fruit"]
	write("species",species)
	var items := Context.read_table("items")
	items.flash={"name":"Flash orb","price":200,"description":"Best on turn one.","effect":"catch","ball":"quick"}
	items.ace={"name":"Ace orb","price":800,"description":"Always catches.","effect":"catch","ball":"master"}
	items.fruit={"name":"Trail fruit","price":50,"description":"Held HP recovery.","effect":"hold","held":"oran"}
	items.spray={"name":"Sea spray","price":40,"description":"Repels weaker wildlife.","effect":"repel","amount":100}
	items.remedy={"name":"Remedy","price":50,"description":"Clears status.","effect":"cure","cure":"any"}
	items.revive={"name":"Revive","price":100,"description":"Restores half HP.","effect":"revive","amount":50}
	items.flash.ball="unknown"
	check(not Records.validate("items",items.flash).is_empty(),"Invalid ball rejected")
	items.flash.ball="quick"
	write("items",items)
	var cfg := Context.read_table("adventure")
	cfg.inventory.merge({"flash":4,"ace":2,"spray":3,"remedy":2,"revive":2})
	cfg.standalone.pokedex={"moss":{"number":2,"category":"Marsh runner","entry":"It gathers soft reeds to build a nest above the high tide line."}}
	write("adventure",cfg)

func run() -> void:
	var args := OS.get_cmdline_user_args()
	var dir := ProjectSettings.globalize_path("user://trail-"+Crypto.new().generate_random_bytes(8).hex_encode())
	DirAccess.make_dir_recursive_absolute(dir)
	if not check(store.create_independent(dir.path_join("project"),"Tidepool Trail"),store.error):
		quit(1)
		return
	route()
	var build := Build.new()
	if check(build.compile_world(),build.error):
		var bytes := build.buffer.data_array
		check(bytes.decode_u32(0)==0x3945544d,"Field data format")
		var originals := Context.read_table("maps")
		for value in ["w","#","|","v"]:
			var conflict: Dictionary = originals.duplicate(true)
			var tile := Vector2i(4,5) if value in "w#" else Vector2i(12,6)
			Brush.line(conflict.start,Brush.layer(value),tile,tile,value,1)
			write("maps",conflict)
			check(not build.compile_world(),"Reject blocked track or landing "+value)
		var disabled: Dictionary = originals.duplicate(true)
		disabled.start.world.cycle=false
		write("maps",disabled)
		check(not build.compile_world(),"No rails on cycling-disabled maps")
		var blocked: Dictionary = originals.duplicate(true)
		blocked.start.spawn=[4.5,5.5]
		write("maps",blocked)
		check(not build.compile_world(),"No spawn on rail")
		write("maps",originals)
		var paced := Context.read_table("species")
		paced.moss.surf_pace=4
		write("species",paced)
		check(not build.compile_world(),"Invalid Surf pace rejected")
		paced.moss.surf_pace=3
		write("species",paced)
		if "--pacing" in args:
			paced_route()
		if "--trainer-ai" in args:
			tactics_route(args.slice(args.find("--trainer-ai")+1))
		if "--generation" in args:
			generation_route()
		if "--fishing" in args:
			var pond := Context.read_table("maps")
			pond.start.name="Reedwater Pier"
			pond.start.world.rate=0
			pond.start.events=[]
			pond.start.encounters.append_array([
				{"id":"moss","levels":[4,5],"weight":1,"method":"good_rod"},
				{"id":"moss","levels":[6,7],"weight":3,"method":"super_rod"},
				{"id":"dew","levels":[7,8],"weight":1,"method":"super_rod"}])
			Brush.rectangle(pond.start,"detail",Vector2i(11,11),Vector2i(11,11),"r")
			Brush.rectangle(pond.start,"detail",Vector2i(16,14),Vector2i(16,14),"r")
			Brush.rectangle(pond.start,"ground",Vector2i(10,8),Vector2i(17,9),"b")
			Brush.rectangle(pond.start,"detail",Vector2i(10,8),Vector2i(11,9),".")
			write("maps",pond)
			var config := Context.read_table("adventure")
			var book: Dictionary = config.standalone.battle
			book.abilities.Ripple.rules=AbilityRules.parse(AbilityRules.PRESETS["Suction Cups / Sticky Hold"],book.types).rules
			book.abilities.Ripple.description="Doubles the chance of a bite while fishing."
			write("adventure",config)
		if "--travel" in args or "--terrain" in args:
			var demo := Context.read_table("maps")
			demo.start.world.rate=0
			if "--terrain" in args:
				Brush.line(demo.start,"detail",Vector2i(12,6),Vector2i(12,8),"^",1)
				demo.start.events=[]
				demo.start.encounters[2].id="moss"
			write("maps",demo)
		check(build.compile_world(),build.error)
		bytes=build.buffer.data_array
		var offset := 4
		if "--trainer-ai" in args and args.size()>3:
			check(bytes.decode_u32(offset)==0x4245544d,"GLB size classes")
			offset+=4
		check(bytes.decode_u32(0)==0x4345544d and bytes.decode_u32(offset)==(0x4145544d if "--pacing" in args or "--generation" in args or "--trainer-ai" in args else 0x3945544d),"Surf pace preserves battle format")
		var path := args[0] if args.size()>=2 else dir.path_join("trail.mtepack")
		if check(store.pack(path),store.error) and check(store.restore(path,dir.path_join("restored")),store.error):
			check(build.compile_world() and bytes==build.buffer.data_array,"Checkpoint preserves gameplay data")
			if args.size()>=2 and not failures: check(build.build(args[1]),build.error)
		var maps := Context.read_table("maps")
		for row in maps.start.encounters:
			if row.get("method","grass")=="grass": row.method="cave"
		write("maps",maps)
		check(not build.compile_world(),"Cave table cannot fill painted grass")
		maps.start.encounters.append({"id":"moss","levels":[4,5],"weight":1})
		write("maps",maps)
		check(build.compile_world(),"Four compatible habitats")
	check(Editor.reference_stats(dir.path_join("missing.3ds"),1).has("error"),"Missing reference file")
	for number in [319,320,382,261]:
		check(Editor.reference_surf_pace(number)==(3 if number==319 else 0),"Default Surf pace for #"+str(number))
	if args.size()>2 and not args[2].begins_with("--"):
		for number in [319,320,382]:
			var copied := Editor.reference_stats(args[2],number)
			check(copied.get("surf_pace")==Editor.reference_surf_pace(number),"Copy Surf pace for #"+str(number))
		var stats := Editor.reference_stats(args[2],261)
		check(stats.get("catch_rate")==255 and stats.get("yield")==56 and stats.base.hp==35 and stats.ev.atk==1,"Read local reference stats")
	store._clean(dir)
	print("Standalone field and battle tests • failures = ",failures)
	quit(int(failures>0))
