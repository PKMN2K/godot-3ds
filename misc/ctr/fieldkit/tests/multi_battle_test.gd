extends SceneTree
## A small playable route. Pass output checkpoint and CIA paths to build it.
const Store = preload("res://mte/project_store.gd")
const Context = preload("res://mte/context.gd")
const Build = preload("res://mte/independent_build.gd")
const Profiles = preload("res://mte/move_profiles.gd")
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

# Optional, read-only comparison with the local Rev 2 reference. The standard
# fixture and editor tests do not require a commercial game image.
func check_camera_source(path: String) -> void:
	var src := FileAccess.open(path, FileAccess.READ)
	var reader := preload("res://mte/ctr_image.gd").new()
	if not check(src != null and reader._scan(src), "Open local camera reference"):
		return
	var samples := {
		"DllField.cro": {0x77c98:4.5, 0x77ca0:18.0, 0x77cac:18.0/7.0},
		"DllBattle.cro": {0x3d150:PI/6.0, 0x3d170:386.0, 0x3d174:79.0, 0x3d178:155.0,
			0x3d1c4:42.0, 0x3d1c8:-47.0, 0x3d630:729.0, 0x3d634:420.0, 0x3d638:276.0},
	}
	for name in samples:
		if not check(reader.files.has(name), "Camera reference "+name):
			continue
		var entry: Array = reader.files[name]
		for offset in samples[name]:
			if not check(offset+4 <= entry[1], "Truncated reference "+name):
				continue
			src.seek(reader._data+entry[0]+offset)
			check(is_equal_approx(src.get_float(), samples[name][offset]), "%s at 0x%x" % [name,offset])
	src.close()

func route(image: String) -> void:
	var maps := Context.read_table("maps")
	var field: Dictionary = maps.start
	field.name="Sundrop Reef"
	field.world={"rate":100,"battle":1}
	field.events=[{"kind":"trainer","name":"Scout","id":"scout","at":[13.5,9.5],"actor":"trainer"}]
	field.encounters=[{"id":"dew","levels":[2,2],"weight":5,"formation":"horde","guest":"moss"},
		{"id":"dew","levels":[5,6],"weight":3,"method":"surf","formation":"double"},
		{"id":"dew","levels":[3,4],"weight":2,"method":"fish"},
		{"id":"dew","levels":[5,5],"weight":1,"method":"super_rod","formation":"double","guest":"moss"}]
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
	field.encounters[0].formation="unknown"
	check(not Records.validate("maps",field).is_empty(),"Unknown formation rejected")
	field.encounters[0].formation="horde"
	write("maps",maps)
	var trainers := Context.read_table("trainers")
	trainers.scout.double=true
	trainers.scout.party.append_array([{"id":"dew","level":4,"held":"cord"},{"id":"moss","level":4}])
	trainers.scout.ai=2
	check(not Records.validate("trainers",trainers.scout).is_empty(),"Unsupported AI rejected")
	trainers.scout.ai=7
	for invalid in [["prism"],["missing"],["tonic","","","","tonic"],"tonic"]:
		trainers.scout.bag=invalid
		check(not Records.validate("trainers",trainers.scout).is_empty(),"Invalid trainer items rejected")
	trainers.scout.bag=["tonic","","tonic"]
	check(Records.validate("trainers",trainers.scout).is_empty(),"Sparse bag and duplicate items")
	write("trainers",trainers)
	var moves := Context.read_table("moves")
	moves.wave={"name":"Echo wave","type":"normal","category":"special","power":180,"pp":12,"accuracy":100,"aim":"opponents"}
	moves.ward={"name":"Team guard","type":"normal","category":"status","power":0,"pp":10,"accuracy":100,"aim":"side","routine":278,"priority":3}
	moves.aid={"name":"Encourage","type":"normal","category":"status","power":0,"pp":16,"accuracy":100,"aim":"ally","routine":176,"priority":5}
	moves.splash.aim="foe"
	moves.splash.accuracy=100
	moves.splash.power=95
	check(not Profiles.valid({"changes":[[9,1,10]]}),"Out of range stat rejected")
	check(not Profiles.valid({"aim":"nowhere"}),"Invalid aim rejected")
	write("moves",moves)
	var database:=preload("res://mte/database.gd").new()
	root.add_child(database)
	database._load_table("wave")
	check(database.import_moves.visible and database.fields.inputs.has("Target"),"Standalone move controls")
	database.code.text+=" "
	check(not database.append_moves({}).is_empty(),"Unsaved edits prevent import")
	database._load_table("wave")
	var rows:={"wave":moves.ward}
	if image:
		check_camera_source(image)
		rows=Profiles.from_image(image)
		if not check(rows.size()==621,"Local move import — "+str(rows.get("error","unexpected count"))):
			database.free()
			return
		for id in rows:
			check(Records.validate("moves",rows[id],preload("res://mte/battle_data.gd").TYPES).is_empty(),"Profile "+id)
		check(rows.move_057.aim=="nearby" and rows.move_182.routine==111 and rows.move_504.routine==308,"Local effect decoding")
	check(database.append_moves(rows).is_empty(),"Append move records")
	database._load_table("wave")
	check(database.append_moves(rows).is_empty(),"Repeat import")
	check(Context.read_table("moves").wave.name=="Echo wave","Keep edited moves")
	database.table.select(1)
	database._load_table("scout")
	check(not database.import_moves.visible and database.fields.inputs.has("Held item"),"Trainer form")
	var style: OptionButton = database.fields.inputs["Trainer AI"]
	var bag: OptionButton = database.fields.inputs["Bag slot 3"]
	check(style.get_selected_metadata()=="7" and bag.get_selected_metadata()=="tonic","Read trainer tactics")
	style.item_selected.emit(0)
	bag.item_selected.emit(0)
	check(not database.fields.row.has("ai") and database.fields.row.bag==["tonic"],"Clear optional trainer tactics")
	style.item_selected.emit(1)
	bag.item_selected.emit(1)
	check(database.fields.row.ai==0 and database.fields.row.bag==["tonic","","tonic"],"Set random AI and sparse bag")
	database.free()
	var species := Context.read_table("species")
	species.dew.learn=[[1,"wave"],[3,"splash"],[4,"ward"],[5,"aid"]]
	species.surge=species.dew.duplicate(true)
	species.surge.name="Mega Dewling"
	species.surge.types=["water","electric"]
	species.surge.base.spa=145
	species.surge.base.spe=110
	species.dew.mega="surge"
	species.dew.mega_move="splash"
	species.dew.song_form="surge"
	species.dew.egg=["aid"]
	species.moss.types=["grass","ghost"]
	species.moss.learn=[[1,"splash"],[2,"aid"]]
	species.moss.wild=["fruit","fruit","fruit"]
	write("species",species)
	var items := Context.read_table("items")
	items.prism.ball="master"
	items.fruit={"name":"Trail fruit","price":50,"description":"Held HP recovery.","effect":"hold","held":"oran"}
	items.cord.element="fire"
	write("items",items)
	var cfg := Context.read_table("adventure")
	cfg.standalone.pokedex={"moss":{"number":2,"category":"Marsh runner","entry":"Its ghostly coat protects it from sound waves on the reef."}}
	write("adventure",cfg)

func run() -> void:
	var args := OS.get_cmdline_user_args()
	var dir := ProjectSettings.globalize_path("user://reef-"+Crypto.new().generate_random_bytes(8).hex_encode())
	DirAccess.make_dir_recursive_absolute(dir)
	if not check(store.create_independent(dir.path_join("project"),"Sundrop Reef"),store.error):
		quit(1)
		return
	route(args[2] if args.size()>2 else "")
	if failures:
		store._clean(dir)
		quit(1)
		return
	var build := Build.new()
	if check(build.compile_world(),build.error):
		var bytes := build.buffer.data_array
		check(bytes.decode_u32(0)==0x4145544d,"Multi battle format")
		var sized := Context.read_table("species")
		sized.moss.battle_size=3
		write("species",sized)
		check(not build.compile_world(),"Invalid camera class rejected")
		sized.moss.battle_size=1
		sized.surge.battle_size=2
		write("species",sized)
		check(build.compile_world(),build.error)
		bytes=build.buffer.data_array
		check(bytes.decode_u32(0)==0x4245544d and bytes.decode_u32(4)==0x4145544d,"Battle size preserves multi format")
		sized.moss.surf_pace=1
		write("species",sized)
		check(build.compile_world(),build.error)
		bytes=build.buffer.data_array
		check(bytes.decode_u32(0)==0x4345544d and bytes.decode_u32(4)==0x4245544d and bytes.decode_u32(8)==0x4145544d,"Surf pace stacks with camera and multi data")
		var path := args[0] if args.size()>=2 else dir.path_join("reef.mtepack")
		if check(store.pack(path),store.error) and check(store.restore(path,dir.path_join("restored")),store.error):
			check(build.compile_world() and bytes==build.buffer.data_array,"Checkpoint preserves gameplay data")
			if args.size()>=2 and not failures: check(build.build(args[1]),build.error)
		var species := Context.read_table("species")
		species.dew.mega="dew"
		write("species",species)
		check(not build.compile_world(),"Recursive Mega form rejected")
	check(Profiles.from_image(dir.path_join("missing.3ds")).has("error"),"Missing local reference")
	store._clean(dir)
	print("Standalone double, horde, Mega and profile tests | failures = ",failures)
	quit(int(failures>0))
