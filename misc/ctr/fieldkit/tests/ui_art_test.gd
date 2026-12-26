extends SceneTree
## ROM-free editor, archive and build tests. Optional local image exercises the real catalog.
const Studio = preload("res://mte/studio.tscn")
const Art = preload("res://mte/ui_art.gd")
const Build = preload("res://mte/independent_build.gd")
const Context = preload("res://mte/context.gd")
const Store = preload("res://mte/project_store.gd")
const Editor = preload("res://mte/ui_editor.gd")
const FIGHT := "or_5_0_0_41"
var failures := 0

func check(value: bool, message: String) -> void:
	if not value:
		failures+=1
		printerr("FAIL ",message)

func _initialize() -> void:
	run.call_deferred()

func run() -> void:
	root.size=Vector2i(1280,720)
	var args:=OS.get_cmdline_user_args()
	var dir:=ProjectSettings.globalize_path("user://art-"+Crypto.new().generate_random_bytes(8).hex_encode())
	DirAccess.make_dir_recursive_absolute(dir)
	var store:=Store.new()
	var art:=Art.new()
	var half:=Art.guide(art.slots[FIGHT]).save_png_to_buffer()
	check(art.slots.size()==93,"Slot count")
	for id in art.slots:
		var d: Dictionary=art.slots[id]
		check(art.assign(id,Art.guide(d).save_png_to_buffer()),"Template "+id+" "+art.error)
	check(art.edits.size()==93,"All standalone slots importable")
	# An archive cannot supply its own executable or a layout the base ARM
	# program cannot parse. Failed merges must leave existing edits intact.
	var page:=Image.create(960,960,false,Image.FORMAT_RGBA8)
	page.fill(Color.WHITE)
	for bad in ["unpaired","wrong-size","unknown-arm"]:
		var special:=ZIPPacker.new()
		var field_path:String=dir+"/"+bad+".mteui"
		check(special.open(field_path)==OK,"Prepare extension test")
		Art.add_file(special,"MTE-UI-1.own","UI1".to_ascii_buffer())
		Art.add_file(special,FIGHT+".0.png",art.edits[FIGHT].png)
		Art.add_file(special,Art.FIELD_PAGES,art.edits[FIGHT].png if bad=="wrong-size" else page.save_png_to_buffer())
		if bad=="unknown-arm": Art.add_file(special,Art.PROGRAM,"untrusted".to_ascii_buffer())
		special.close()
		check(not art.read_theme(field_path,true) and art.edits.size()==93 and art.field_program.is_empty() and art.field_pages.is_empty(),"Reject "+bad)
		DirAccess.remove_absolute(field_path)
	check(not art.assign(FIGHT,"invalid".to_utf8_buffer()),"Reject invalid image")
	var empty:=Image.create(128,168,false,Image.FORMAT_RGBA8)
	check(not art.assign(FIGHT,empty.save_png_to_buffer()),"Reject transparent replacement")
	check(not art.assign("or_94_0_0_32",Art.guide(art.slots["or_5_0_0_41"]).save_png_to_buffer()),"Check tile dimensions")
	var tile:=Image.create(8,8,false,Image.FORMAT_RGBA8)
	tile.fill(Color(1,1,1,0.5))
	check(not art.assign("or_94_0_0_32",tile.save_png_to_buffer()),"Reject alpha on L8")
	var wrong:=Image.create(150,43,false,Image.FORMAT_RGBA8)
	wrong.fill(Color.WHITE)
	check(Art.text_ink(wrong,0)==2 and Art.text_ink(wrong,1)==1,"Automatic and forced lettering on white")
	check(Art.text_ink(empty,0)==0,"Transparent center retains game contrast")
	wrong.fill(Color.BLACK)
	check(Art.text_ink(wrong,0)==1 and Art.text_ink(wrong,3)==3,"Automatic and embedded lettering on black")
	var plate:=Image.create(128,32,false,Image.FORMAT_RGBA8)
	plate.fill(Color.WHITE)
	plate.fill_rect(Rect2i(0,7,128,7),Color.BLACK)
	check(Art.text_ink(plate,0,11)==1 and Art.text_ink(plate,2,11)==2,"Use the opponent name strip for auto ink")
	check(not art.assign(FIGHT,wrong.save_png_to_buffer()) and "128 × 168" in art.error and "150 × 43" in art.error,"Report both sizes")
	check(art.edits[FIGHT].png==half,"Bad image leaves the previous edit intact")
	var buffer:=StreamPeerBuffer.new()
	check(art.compile(buffer),art.error)
	buffer.seek(0)
	check(buffer.get_u32()==Art.MAGIC and buffer.get_u32()==93 and buffer.get_u32()==0 and buffer.get_u32()==128 and buffer.get_u32()==168,"ARM dimensions")
	var ui=Studio.instantiate()
	root.add_child(ui)
	check(not ui.nav.available("ui_art"),"Needs an open project")
	ui.action="standalone"
	ui._selected(dir.path_join("Sample.mteproj"))
	check(ui.nav.available("ui_art"),"Studio artwork menu")
	ui._navigate("ui_art")
	await process_frame
	var window=ui.get_child(-1)
	check(window is Window and window.ready_for_edits and window.list.item_count==93,"Open standalone artwork")
	check(window.key==FIGHT,"Default selection")
	for i in 4: await process_frame
	check(window.panel.size.x<=window.size.x and window.panel.size.y<=window.size.y,"Window fits Studio")
	window.pending="example"
	window._confirmed()
	check(window.dirty and window.art.edits.size()==9,"Stage example")
	window._jump(FIGHT)
	var png:=dir+"/art.png"
	check(window._single(png),"Export template")
	check(window._all(dir+"/slots.zip"),"Batch export")
	var files:=ZIPReader.new()
	check(files.open(dir+"/slots.zip")==OK,"Open template archive")
	var names:=files.get_files()
	check("index.tsv" in names,"Batch index")
	for id in art.slots:
		var file: String=art.slots[id].group+"/"+window._filename(id)
		check(file in names and Art.byte_size(files.read_file(file,true))==art.slots[id].size,file)
	files.close()
	var batch:=PackedStringArray([dir+"/"+window._filename(FIGHT),dir+"/"+window._filename(FIGHT+"_s")])
	check(store._write(batch[0],half) and store._write(batch[1],wrong.save_png_to_buffer()),"Prepare batch")
	var prior: Dictionary=window.art.edits.duplicate(true)
	window._drop(batch)
	check(window.art.edits==prior and "No changes" in window.status.text,"Reject the entire bad batch")
	check(store._write(batch[1],half),"Repair batch")
	window._drop(batch)
	check(window.art.edits[FIGHT+"_s"].png==half,"Batch by stable ID")
	window._drop(PackedStringArray([png]))
	window._lettering(1)
	window._save()
	check(not window.dirty and FileAccess.file_exists(Context.root.path_join(Art.FILE)),"Save artwork")
	var theme:=dir+"/shared.mteui"
	check(window.art.write_theme(theme),window.art.error)
	check(not window.art.write_theme(theme),"Never clobber export")
	var card:=Art.new()
	check(card.catalog(FIGHT+"\tbattle\tfight\t128\t168\tRGBA8\n"),card.error)
	check(card.read_theme(theme,true) and card.edits.size()==1 and card.skipped==8 and card.edits[FIGHT].ink==0,"Share the same PNG across modes")
	check(card.write_theme(dir+"/native.mteui"),card.error)
	check(art.read_theme(dir+"/native.mteui",true) and art.edits[FIGHT].png==half,"Import from a source theme")
	check(not art.read_theme(png,true) and art.edits[FIGHT].png==half,"Failed merge keeps prior edits")
	var builder:=Build.new()
	check(builder.measure() and builder.usage.resident.has("UI artwork"),"Measure artwork in CIA. "+builder.error)
	check(store.pack(dir+"/demo.mtepack"),store.error)
	window._reset()
	window._save()
	check(not window.art.edits.has(FIGHT) and not window.dirty,"Reset one")
	window.pending="reset"
	window._confirmed()
	window._save()
	check(not FileAccess.file_exists(Context.root.path_join(Art.FILE)),"Reset all")
	window.close_requested.emit()
	await process_frame
	ui.free()
	check(store.restore(dir+"/demo.mtepack",dir+"/restored"),store.error)
	check(art.open_project(Context.root,false) and art.edits.size()==9 and art.edits[FIGHT].png==half,"Checkpoint round trip")
	if args.size():
		# The caller supplies their own image. Never write source pixels to a project.
		var local=Editor.launch(root)
		local._scan(args[0])
		while local.job: await process_frame
		check(local.archive!=null and local.ready_for_edits,"Read templates. "+local.status.text)
		if local.archive:
			var native:=Art.new()
			check(native.catalog(local.archive.read_file("index.tsv").get_string_from_utf8()),native.error)
			for id in art.slots:
				var d: Dictionary=native.slots[id.trim_suffix("_s")]
				check(d.size==art.slots[id].size and d.format==art.slots[id].format and Art.byte_size(local._original(id))==d.size,"Ruby parity "+id)
			var existing: Dictionary=local.art.edits.duplicate(true)
			local.pending="fill"
			local._confirmed()
			check(local.dirty and local.art.edits.size()==91,"Fill only missing base slots. "+local.status.text)
			for id in existing: check(local.art.edits[id]==existing[id],"Keep assigned "+id)
			var full:=Art.new()
			check(full.fill_from_ruby(local.archive) and full.edits.size()==87,full.error)
			for id in full.edits:
				check(full.edits[id].png==local._original(id),"Unmodified PNG "+id)
				check(not id.ends_with("_s"),"Selected-state fallback "+id)
			for id in [10,11]:
				var native_png: PackedByteArray=full.edits[Art.Slots.SLOTS[id][0]].png
				check(Art.text_ink(Art.image(native_png),0,id)==1,"Readable Ruby HP plate "+str(id))
			check(full.edits[Art.Slots.SLOTS[4][0]].ink==3,"Embedded Party button label")
			print("Matched all 93 slots to ",native.slots.size()," native textures. Validated the staged Ruby fill.")
		var tmp: String=local.cache
		local.free()
		check(not FileAccess.file_exists(tmp),"Template cache removed")
	store._clean(dir)
	print("UI artwork tests • failures = ",failures)
	quit(int(failures>0))
