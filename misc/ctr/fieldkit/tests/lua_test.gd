extends SceneTree
## Drive real Studio forms, then check the saved source and compiler packet.
const Studio = preload("res://mte/studio.tscn")
const Program = preload("res://mte/lua_program.gd")
const Context = preload("res://mte/context.gd")
const Document = preload("res://addons/map_painter/document.gd")
const Placements = preload("res://addons/map_painter/placements.gd")
const Builder = preload("res://mte/independent_build.gd")
var failed := 0
var checks := 0

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		printerr("FAIL ",label)
		failed += 1

func edit(tool: Node, scope: String) -> String:
	for b in tool.find_children("*","Button",true,false):
		if b.text.begins_with("Add Lua script") or b.text.begins_with("Edit Lua script") or b.text=="Lua":
			b.pressed.emit()
			var popup = b.get_child(-1)
			check(popup.visible and popup.scope==scope,"Open "+scope)
			popup._example()
			var text: String = popup.code.text
			popup.confirmed.emit()
			check(not popup.visible and not text.is_empty(),"Apply "+scope+" "+popup.status.text)
			return text
	check(false,"Missing "+scope)
	return ""

func run() -> void:
	var ui = Studio.instantiate()
	root.add_child(ui)
	var base := ProjectSettings.globalize_path("user://lua-"+Crypto.new().generate_random_bytes(10).hex_encode())
	if not ui.store.create_independent(base,"Lua tests"):
		printerr(ui.store.error)
		quit(1)
		return
	ui._opened_project("")
	var blank := Program.new()
	check(blank.check_project(false)=="" and blank.bytes.is_empty(),"No packet for unscripted projects")
	ui._navigate("lua_scripts")
	var popup = ui.workspace.get_child(-1)
	check(popup.visible and popup.multiple,"Global dialog")
	popup.title_edit.text = "Shared"
	popup._example()
	popup._add()
	popup.title_edit.text = "Draft"
	popup.code.text = "if then"
	popup._update()
	popup.confirmed.emit()
	check(popup.visible and "Draft" in popup.status.text,"Syntax error keeps the draft")
	popup.enabled.button_pressed = false
	popup._move(-1)
	popup.confirmed.emit()
	check(not popup.visible,"Save sections "+popup.status.text)
	await process_frame
	var sections: Array = Context.read_table("adventure").standalone.lua_globals
	check(not sections[0].enabled and sections[1].name=="Shared","Order and disabled state")
	ui._navigate("lua_scripts")
	popup = ui.workspace.get_child(-1)
	popup._remove()
	popup.hide()
	await process_frame
	check(Context.read_table("adventure").standalone.lua_globals==sections,"Cancel leaves disk untouched")
	for group in ["moves","items","trainers","pokemon","abilities","natures","types"]:
		ui._navigate(group)
		await process_frame
		var tool=ui.workspace
		var scope: String = "species" if group=="pokemon" else group
		var code := edit(tool,scope)
		if not code: continue
		check(tool.dirty(),"Dirty "+group)
		var db: bool = group in ["moves","items","trainers"]
		var id: String = tool._id() if db else tool.key
		tool._save()
		var rows: Dictionary = Context.read_table(scope) if db or group=="pokemon" else Context.read_table("adventure").standalone.battle[group]
		check(rows[id].get("lua","")==code and not tool.dirty(),"Saved "+group+"/"+id)
		await process_frame
	ui._navigate("properties")
	var map_source := edit(ui.zones.form,"maps")
	ui.zones.save()
	check(Context.read_table("maps").start.get("lua","")==map_source,"Map properties")
	var doc := Document.new(Context.table_path("maps"))
	check(doc.load_maps()=="","Load map")
	var form := Placements.new()
	root.add_child(form)
	form.applied.connect(func(id,changes):
		doc.begin(id)
		doc.maps[id]=changes[id]
		doc.finish()
	)
	form.place(doc.maps,"start",Vector2i(6,5),"talk")
	form._fields.text.text="Hello"
	var event := edit(form._dialog,"events")
	form._save_event()
	check(doc.maps.start.events.size()==1 and doc.maps.start.events[0].lua==event,"Event script")
	form.encounters(doc.maps,"start")
	if not form._rows: form._add_row()
	var encounter := edit(form._dialog,"encounters")
	form._save_rows()
	check(doc.maps.start.encounters.size()==1 and doc.maps.start.encounters[0].lua==encounter,"Wild script")
	check(doc.save()=="","Save map")
	check(ui.store.activate(base+"/project.mteproj"),ui.store.error)
	var program := Program.new()
	var error := program.check_project(false)
	check(not error and program.entries.size()==11,"All enabled scopes reach compiler "+error)
	var builder := Builder.new()
	check(builder.compile_world(),"Compile standalone "+builder.error)
	check(builder.buffer.data_array.decode_u32(0)==Program.MAGIC,"Scripted world header")
	var maps := Context.read_table("maps")
	check(maps.start.events[0].lua==event and maps.start.encounters[0].lua==encounter,"Map scripts reopened")
	# A project edited outside Studio must remain repairable. Both validation
	# and building should identify the broken local script without running it.
	var source := FileAccess.get_file_as_bytes(Context.table_path("maps"))
	maps.start.events[0].lua = "if then"
	var file := FileAccess.open(Context.table_path("maps"),FileAccess.WRITE)
	file.store_string(JSON.stringify(maps))
	file.close()
	check(ui.store.activate(base+"/project.mteproj"),"Reopen to repair invalid syntax")
	ui._validate()
	check("start/events/0" in ui.status.text,"Validate reports the offending event")
	builder = Builder.new()
	check(not builder.compile_world() and "start/events/0" in builder.error,"Block invalid Lua in builds")
	file = FileAccess.open(Context.table_path("maps"),FileAccess.WRITE)
	file.store_buffer(source)
	file.close()
	check(ui.store.pack(base+".mtepack"),"Save scripted checkpoint")
	check(ui.store.restore(base+".mtepack",base+"-copy"),"Restore scripted checkpoint")
	var restored := Program.new()
	check(not restored.check_project(false) and restored.bytes==program.bytes,"Same script packet after checkpoint restore")
	check(Program.check_code("while true do end")=="","Checking never runs Lua")
	check(Program.check_code("xx = ")!="","Syntax error")
	check(Program.source_error("é".repeat(8193))!="","UTF-8 budget")
	check(Program.validate({"lua_globals":[sections[0],sections[0]]})!="","Duplicate global names")
	var plan := {"lua_globals":[{"name":"Helpers","enabled":true,"code":"function title(s) return string.upper(s) end"}]}
	var args := {"map":36,"index":-1,"x":1,"y":4,"message":"Gate"}
	var native := Program.new()
	var msg := native.template_message(plan,'assert(not mte.give and mte.target=="cartridge") return title(ctx.message).." "..ctx.kind.." "..ctx.map',args)
	check(msg=="GATE sign 36","3DS template "+native.error)
	for code in ["return nil","return io.open('x')","while true do end","return 'a\\nb'"]:
		native = Program.new()
		check(native.template_message(plan,code,args)=="" and native.error!="","Rejected template "+code)
	print("Lua editor • ",checks," checks • failures = ",failed)
	quit(int(failed>0))
