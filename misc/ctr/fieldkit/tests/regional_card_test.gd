extends SceneTree
## Private integration test. Supply an original Rev 2 .3ds and a fresh output.
const Card = preload("res://mte/ctr_image.gd")
const Data = preload("res://mte/pokemon_card.gd")
const Editor = preload("res://mte/pokemon_editor.gd")
const Store = preload("res://mte/project_store.gd")
const Context = preload("res://mte/context.gd")

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size()!=2:
		printerr("Pass the original image and a new private .3ds destination.")
		quit(2)
		return
	var store := Store.new()
	var image := Card.new()
	var plan := image.inspect(args[0])
	assert(plan.size(),image.error)
	var catalog := Data.new()
	var error := catalog.read(args[0],image._records)
	assert(error=="",error)
	var root_dir := ProjectSettings.globalize_path("user://regional-"+Crypto.new().generate_random_bytes(12).hex_encode())
	assert(store.create_card(root_dir,plan),store.error)
	var editor := Editor.new()
	editor.plan = plan
	editor.card = catalog
	root.add_child(editor)
	editor._load("738")
	editor._show_tab(8)
	var f := {"base":"37","index":1,"origin":"Mountain","model":"38","wild":[[23,1]],"trainer":[[1,1],[552,2]]}
	for slot in range(2,13): f.wild.append([23,slot])
	editor.row = catalog.record("37",false,plan)
	editor.row.erase("name")
	editor.row.erase("egg")
	editor.row.regional = f
	editor.row.types=["ice"]
	editor.row.ability="81"
	editor.row.base.hp=67
	editor.row.learn=[[1,"33"],[5,"45"]]
	editor.row.evolutions=[[8,"82","38"]]
	editor._show_tab(8)
	assert(editor._save(),editor.info.text)
	assert(editor.species["738"].contains("Mountain"))
	plan=Context.read_table("cartridge")
	assert(plan.pokemon["738"].regional==f)
	editor.free()
	# Exercise both a whole group transfer and all four splits in one build.
	for pair in [[724,16],[726,21],[790,23],[793,27]]:
		plan.pokemon[str(pair[0])] = {"regional":{"base":str(pair[1]),"index":1,"origin":"Mountain","model":"","wild":[],"trainer":[]}}
	print("Building private regional card")
	assert(image.build(args[0],args[1],plan,Callable(),Context.root),image.error)
	var check := Card.new()
	assert(check._scan(FileAccess.open(args[1],FileAccess.READ)),check.error)
	_verify_output(FileAccess.open(args[1],FileAccess.READ),check)
	assert(check._records.decode_u16(37*80+28)==738 and check._records[37*80+32]==2)
	assert(check._records[550*80+32]==1 and check._records.decode_u16(550*80+28)==0)
	var rebuilt := Data.new()
	error=rebuilt.read(args[1],check._records)
	assert(error=="",error)
	var row := rebuilt.original("738",false)
	assert(rebuilt.forms["738"]=="37" and row.types==["ice"] and row.base.hp==67 and row.ability=="81")
	assert(row.learn==[[1,"33"],[5,"45"]] and row.evolutions==[[8,"82","38"]])
	store._clean(root_dir)
	print("Regional card round trip passed.")
	quit()

# Check the final image independently of the assignment writer. These offsets
# describe the unmodified Rev 2 layouts used by this test fixture.
func _member(file: FileAccess, card: Card, name: String, index: int) -> int:
	var start: int = card._data + card.files[name][0]
	file.seek(start+16)
	var data := file.get_32()
	file.seek(start+36)
	var count := file.get_16()
	assert(index>=0 and index<count)
	file.seek(start+52+4*count+16*index+4)
	return start+data+file.get_32()

func _verify_output(file: FileAccess, card: Card) -> void:
	var cry := card._exe+512+0x48dfec-20-4
	assert(card._prefix.decode_u32(cry+20*37)==788 and card._prefix.decode_u32(cry+20*550)==0)
	# The six native lookups must agree on all the contiguous form bits.
	var code := card._exe+512
	var table := 0x4eba14
	for ref in [0x367664,0x3678d4,0x3eae94,0x3eb104,0x3eb1dc,0x3eb7f0]:
		assert(card._prefix.decode_u32(code+ref)==0x100000+table)
	var widths := {}
	var bits := 0
	for i in 86:
		var at := code+table+i*6
		var id := card._prefix.decode_u16(at)
		assert(id>0 and id<=721 and not widths.has(id))
		widths[id] = card._prefix.decode_u16(at+2)
		bits+=widths[id]
		if id in [16,21,23,27,37]:
			assert(card._prefix.decode_u16(at+4)==0)
	assert(card._prefix.decode_u16(code+table+86*6)==0 and bits==275)
	for id in [16,21,23,27,37]:
		assert(widths[id]==2)
	assert(not widths.has(550) and widths[386]==3 and widths[413]==2 and widths[710]==3 and widths[711]==3)
	assert(widths[201]==28 and widths[25]==7 and widths[676]==10)
	var nav := _member(file,card,"a/0/1/3",537)
	file.seek(nav+4+4*23)
	var first := nav+file.get_32()+14
	file.seek(first)
	for i in 12:
		assert(file.get_32()==0x02020825,"Unexpected DexNav record in zone 23.")
	for trainer in [1,552]:
		var party := _member(file,card,"a/0/3/8",trainer)
		file.seek(party+4+(18 if trainer==552 else 0))
		assert(file.get_16()==37 and file.get_16()==1,"Unexpected trainer form.")
	var models := _member(file,card,"a/0/0/8",0)
	file.seek(models+4*36)
	var variant := file.get_16()+1
	assert(file.get_8()==2)
	file.seek(models+4*37)
	var source := file.get_16()
	for part in 8:
		assert(_member(file,card,"a/0/0/8",3+8*variant+part)==_member(file,card,"a/0/0/8",3+8*source+part))
