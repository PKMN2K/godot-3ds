extends SceneTree
## Optional integration test against a user-provided unencrypted Rev 2 image.
## Arguments: source image, empty output directory. Never commits game data.
const Store = preload("res://mte/project_store.gd")
const Context = preload("res://mte/context.gd")
const Editor = preload("res://mte/audio_editor.gd")
const Card = preload("res://mte/ctr_image.gd")
var errors := 0

func check(value: bool, message: String) -> void:
	if not value:
		errors += 1
		printerr("FAIL ",message)

func _initialize() -> void:
	run.call_deferred()

func run() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size()!=2:
		quit(2)
		return
	var card := Card.new()
	var store := Store.new()
	var plan := card.inspect(args[0])
	var home := args[1]
	if plan.is_empty() or not store.create_card(home.path_join("test"),plan):
		printerr(card.error,store.error)
		quit(1)
		return
	var panel = Editor.launch(root,"cry","66",card,args[0])
	await process_frame
	print("Catalog ",panel.cart.names.size()," cries, ",panel._extras().size()," additional music slots")
	check(panel._extras().size()==27 and panel.cart.names.size()==824,"Rev 2 sound catalog")
	check(not panel._extras().has("2") and not panel._extras().has("192"),"Protected silence slots")
	var sd: String = home.path_join("sdmc")
	DirAccess.make_dir_absolute(sd)
	panel._install_sd(sd)
	check(FileAccess.file_exists(sd.path_join("3ds/dspfirm.cdc")),"DSP setup")
	check(panel._value(panel.target)=="66","Machop not selected")
	panel._listen()
	check(panel.player.stream!=null and panel.player.stream.get_length()>0.05,"Original cry preview")
	panel._stock(true)
	check(panel.bank.tracks.size()==1,"Editable copy of cry")
	panel.page.select(0)
	panel._page()
	panel.copy_filter.text = "Gym"
	panel._sources()
	panel._stock(true)
	check(panel.bank.tracks.size()==2,"Editable copy of music")
	for row in [["cry","66",1325],["card","102",880],["zone","428",543]]:
		panel.page.select(panel.pages.find(row[0]))
		panel.preferred = row[1]
		panel._page()
		check(panel._value(panel.target)==row[1],"Select "+row[1])
		var n := 17000 if row[0]=="cry" else 48000
		var pcm := PackedByteArray()
		pcm.resize(2*n)
		for i in n:
			pcm.encode_s16(i*2,roundi(9000*sin(TAU*i*row[2]/24000.0)))
		var path: String = home.path_join(str(row[2])+".wav")
		check(Editor.Bank.Codec.wave(pcm).save_to_wav(path)==OK,"Generate waveform")
		panel.dialog.set_meta("kind","Cry" if row[0]=="cry" else "Music")
		panel._import(path)
		panel._assign(false)
		print(row[0]," ",panel.line.text)
		check(panel.assigned==panel.track and not panel.track.is_empty(),"Assign "+row[0])
		panel._listen()
	var zip: String = home.path_join("source.mtepack")
	check(store.pack(zip),store.error)
	check(store.restore(zip,home.path_join("restored")),store.error)
	var links: Dictionary = panel.bank.links
	panel._close()
	await create_timer(0.2).timeout
	print("Assignments ",links.size())
	if not errors:
		var builder := Card.new()
		var path: String = home.path_join("sound.3ds")
		check(builder.build(args[0],path,plan,Callable(),Context.root),builder.error)
		check(builder.files.has("sound/mte193.bcstm"),"Added stream")
		check(FileAccess.get_sha256(args[0])==plan.source_sha256,"Original intact")
	print("Audio card test failures ",errors)
	quit(int(errors>0))
