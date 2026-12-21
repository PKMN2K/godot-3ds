extends SceneTree
## With an optional new output folder, exercise the actual host tools too.
const Studio = preload("res://tests/studio_fixture.gd")
const Store = preload("res://mte/project_store.gd")
const Context = preload("res://mte/context.gd")
const Build = preload("res://mte/independent_build.gd")
const Home = preload("res://mte/home_menu.gd")
const Art = Home.Art
var failures := 0
var checks := 0
var studio

func check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr("FAIL ",message)

func _initialize() -> void:
	run.call_deferred()

func _click(canvas: Control, pos: Vector2, button := MOUSE_BUTTON_LEFT) -> void:
	for pressed in [true,false]:
		var ev := InputEventMouseButton.new()
		ev.button_index = button
		ev.pressed = pressed
		ev.position = pos
		canvas.gui_input.emit(ev)

func _ornament(path: String) -> void:
	var source := Image.create(160,80,false,Image.FORMAT_RGBA8)
	source.fill(Color("ff0000"))
	source.fill_rect(Rect2i(80,0,80,80),Color("0000ff"))
	source.fill_rect(Rect2i(60,16,40,48),Color("00ff00"))
	source.fill_rect(Rect2i(71,29,18,22),Color.TRANSPARENT)
	check(source.save_png(path)==OK,"Create nonsquare fixture")

func _check_layout(editor) -> void:
	for i in 4: await process_frame
	var pane: Control = editor.get_child(0)
	print("HOME workspace ",editor.size,"   content ",pane.size)
	check(pane.size.x<=editor.size.x,"Horizontal overflow")
	check(pane.size.y<=editor.size.y,"Vertical overflow")
	check(editor.canvas.size==Vector2(288,288) and editor.banner.size==Vector2(512,256),"Integer preview scale")

func run() -> void:
	# The 4.4 headless driver starts at 64 × 64, distorting font metrics.
	root.size = Vector2i(1280,720)
	var args := OS.get_cmdline_user_args()
	var base := ProjectSettings.globalize_path("user://home-"+Crypto.new().generate_random_bytes(10).hex_encode()) if args.is_empty() else args[0]
	if DirAccess.make_dir_recursive_absolute(base)!=OK:
		quit(1)
		return
	studio = Studio.instantiate()
	root.add_child(studio)
	var store := Store.new()
	studio.action = "standalone"
	studio._selected(base.path_join("Quiet Bay.mteproj"))
	var page = studio.workspace
	var compiler := Build.new()
	check(compiler.compile_world(),compiler.error)
	var raw := compiler.buffer.data_array
	var uid: String = page.cfg.standalone.uid
	var item: Dictionary = studio.nav.entries.icon
	item.menu.id_pressed.emit(item.index)
	var editor = page.home
	check(editor.visible and not page.pane.visible and not page.dirty(),"Opening the HOME tool changed the project")
	check(editor.home.images.icon.get_size()==Vector2i(48,48) and editor.home.images.icon_small.get_size()==Vector2i(24,24),"Icon sizes")
	check(editor.home.images.banner.get_size()==Vector2i(256,128),"Banner size")
	await _check_layout(editor)
	var file := base.path_join("new art.png")
	_ornament(file)
	editor.action = "icon"
	editor._selected(file)
	check(not studio._can_leave() and page.dirty(),"Unsaved import was not protected")
	editor.framing.icon.x.value = 0
	await process_frame
	check(editor.home.images.icon.get_pixel(45,2)==Color.RED,"Left crop")
	editor.framing.icon.x.value = 100
	await process_frame
	check(editor.home.images.icon.get_pixel(1,2)==Color.BLUE,"Right crop")
	editor.framing.icon.mode.item_selected.emit(1)
	editor._edit("icon","matte","ffffff")
	await process_frame
	check(editor.home.images.icon.get_pixel(0,0)==Color.WHITE and editor.home.images.icon.get_pixel(23,23)==Color.WHITE,"Letterbox and alpha")
	editor.picker.color = Color("ffff00")
	_click(editor.canvas,Vector2(3,3))
	await process_frame
	check(editor.home.images.icon.get_pixel(0,0)==Color.YELLOW,"Paint 48")
	editor._history(false)
	await process_frame
	check(editor.home.images.icon.get_pixel(0,0)==Color.WHITE,"Undo")
	editor._history(true)
	await process_frame
	_click(editor.canvas,Vector2(3,3),MOUSE_BUTTON_RIGHT)
	check(editor.picker.color==Color.YELLOW,"Sample painted pixel")
	editor._select_size(1)
	editor.picker.color = Color("ff00ff")
	_click(editor.canvas,Vector2(6,6))
	await process_frame
	check(editor.home.images.icon_small.get_pixel(0,0)==Color.MAGENTA,"Independent small correction")
	var metadata: PackedByteArray = editor.home.smdh("Café","Sail")
	check(metadata.size()==0x36c0 and metadata.decode_u16(0x2040)==0xf81f and metadata.decode_u16(0x24c0)==0xffe0,"SMDH offsets")
	check(metadata.slice(520,528).get_string_from_utf16()=="Café","SMDH title encoding")
	editor.action = "banner"
	editor._selected(file)
	await _check_layout(editor)
	check(editor.home.images.banner.get_pixel(128,64).a8==0,"Transparent banner")
	editor.framing.banner.alpha.button_pressed = false
	editor.framing.banner.matte.color_changed.emit(Color("112233"))
	await process_frame
	check(editor.home.images.banner.get_pixel(128,64).to_html(false)=="112233","Banner background")
	check(page._save() and not page.dirty(),"Save artwork "+page.status.text)
	check(compiler.compile_world() and compiler.buffer.data_array==raw,"HOME artwork changed the in-game world")
	var invalid := page.cfg.duplicate(true) as Dictionary
	invalid.standalone.home_menu.icon.pixels["2304"]="012345"
	check(not store.save_independent(invalid,page.original),"Invalid pixel accepted")
	invalid = page.cfg.duplicate(true)
	invalid.standalone.home_menu.banner.zoom = 900
	check(not store.save_independent(invalid,page.original),"Invalid zoom accepted")
	check(not Art.validate({"banner":{"fill":"yes"}}).is_empty(),"Invalid fit mode accepted")
	var bank := Home.Audio.new()
	check(bank.open(Context.root),bank.error)
	var pcm := PackedByteArray()
	pcm.resize(144000)
	for i in 72000:
		pcm.encode_s16(i*2,roundi(1400*sin(TAU*i*440/24000.0)))
	var wav := base.path_join("tone.wav")
	check(Home.Audio.Codec.wave(pcm).save_to_wav(wav)==OK,"Create test clip")
	var id := bank.add("Test tone","Fanfare",FileAccess.get_file_as_bytes(wav),"wav")
	check(id!="",bank.error)
	page._load_form()
	check(editor.visible and editor.sound.item_count==2,"Sound picker")
	editor.sound.select(1)
	editor.sound.item_selected.emit(1)
	var trimmed: PackedByteArray = editor.home.sound(bank,id)
	check(trimmed.size()==120000 and trimmed.decode_s16(119998)==0,"Limit HOME sound with fade")
	var silent := Home.stereo_wave(editor.home.sound(bank,""))
	check(silent.stereo and silent.data.size()==9600 and silent.get_length()>0,"Silent stereo cue")
	var sample := Home.stereo_wave(trimmed)
	check(sample.stereo and is_equal_approx(sample.get_length(),2.5) and sample.mix_rate==24000,"Stereo cue timing")
	check(sample.data.decode_s16(244)==trimmed.decode_s16(122) and sample.data.decode_s16(246)==trimmed.decode_s16(122),"Left/right PCM")
	check(page._save() and not page.dirty(),"Save HOME sound")
	check(not bank.remove_unused(id),"Deleted a sound assigned to the banner")
	var pack := base.path_join("home.mtepack")
	check(store.pack(pack),store.error)
	check(store.restore(pack,base.path_join("Restored")),store.error)
	check(Context.read_table("adventure").standalone.uid==uid and Context.read_table("adventure").standalone.home_menu.sound==id,"Restored identity and sound")
	studio._opened_project("")
	studio._navigate("icon")
	page = studio.workspace
	editor = page.home
	check(page.cfg.standalone.assets.has("banner") and editor.home.images.icon_small.get_pixel(0,0)==Color.MAGENTA,"Restore HOME artwork")
	if not args.is_empty():
		var zip := base.path_join("HOME kit.zip")
		check(editor.home.export_zip(zip,page.cfg),editor.home.error)
		check(not editor.home.export_zip(zip,page.cfg),"Overwrote exported artwork")
		var reader := ZIPReader.new()
		check(reader.open(zip)==OK,"Open exported ZIP")
		var banner := reader.read_file("banner.bnr")
		var wave := reader.read_file("sound.wav")
		reader.close()
		check(wave.decode_u16(22)==2 and wave.decode_u32(24)==24000 and wave.slice(44)==sample.data,"Exported stereo PCM")
		var offset := banner.decode_u32(0x84)
		var info := offset+banner.decode_u32(offset+24)
		check(banner.decode_u32(info+28)==2 and banner.decode_u32(info+20)==60000,"Banner channels and frame count")
		banner.encode_u32(info+28,1)
		var broken := base.path_join("mono.bnr")
		check(store._write(broken,banner) and not editor.home.check_banner(broken,trimmed),"Mono banner rejected")
		DirAccess.remove_absolute(broken)
		for big in [false,true]:
			var dest := base.path_join("large.cia" if big else "standard.cia")
			await studio._build_native(dest,big)
			check(studio.last_build==dest and FileAccess.file_exists(dest),studio.status.text)
			print(studio.status.text)
	studio.free()
	if args.is_empty(): store._clean(base)
	print("HOME Menu • ",checks," checks • ",failures," failures")
	quit(int(failures!=0))
