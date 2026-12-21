extends SceneTree
## No ROM needed. Press the actual controls rather than substituting a mock for Studio.
const Studio = preload("res://mte/studio.tscn")
var studio
var home
var checks := 0
var failed := 0
var drawables := []

func _initialize():
	run.call_deferred()

func check(ok: bool, detail: String):
	checks += 1
	if not ok:
		print("FAIL  ",detail)
		failed += 1

func tap(p: Vector2):
	var m := InputEventMouseMotion.new()
	m.position = p
	m.global_position = p
	root.push_input(m,true)
	await process_frame
	for down in [true,false]:
		var e := InputEventMouseButton.new()
		e.position = p
		e.global_position = p
		e.button_index = MOUSE_BUTTON_LEFT
		e.pressed = down
		root.push_input(e,true)
		await process_frame

func key(code: Key):
	for down in [true,false]:
		var e := InputEventKey.new()
		e.keycode = code
		e.pressed = down
		root.push_input(e)
		await process_frame

func pad(button: JoyButton):
	for down in [true,false]:
		var e := InputEventJoypadButton.new()
		e.button_index = button
		e.pressure = 1.0 if down else 0.0
		e.device = 0
		e.pressed = down
		root.push_input(e)
		await process_frame

func dump(node):
	if node is Window or not node is Control or not node.is_visible_in_tree():
		return
	var r = node.get_global_rect()
	var row := {"x":r.position.x,"y":r.position.y,"w":r.size.x,"h":r.size.y}
	if node is TextureRect and node.texture:
		row.tex = node.texture.resource_name
		drawables.append(row.duplicate())
	if node is MenuButton or node is Label:
		var fs := int(node.get_theme_font_size("font_size"))
		var f: Font = node.get_theme_font("font")
		var width := f.get_string_size(node.text,HORIZONTAL_ALIGNMENT_LEFT,-1,fs).x
		row.text = node.text
		row.width = width
		row.font = fs
		row.color = node.get_theme_color("font_color").to_html(false)
		drawables.append(row)
		check(width<=r.size.x+1,"Label fits "+node.text+"  "+str(width)+" of "+str(r.size.x))
	if node is PanelContainer or node is MenuButton:
		var sb=node.get_theme_stylebox("panel" if node is PanelContainer else "normal")
		if sb is StyleBoxTexture:
			var bg=row.duplicate()
			bg.tex=sb.texture.resource_name
			drawables.insert(drawables.size()-1 if node is MenuButton else drawables.size(),bg)
	for child in node.get_children(): dump(child)

func run():
	studio = Studio.instantiate()
	root.add_child(studio)
	for i in 4: await process_frame
	home = studio.body.get_child(0)
	check(home.buttons.size()==1 and home.buttons[0].has_focus(),"Start on Choose ROM")
	check(not studio.nav.groups.Project.visible and studio.nav.steps.visible,"Hide editor menus before verification")
	check(studio.workspace==null and studio.mode.is_empty(),"No workspace on launch")
	for command in ["standalone","card_folder","open","restore","backups","maps","build"]:
		check(not studio.nav.available(command),"No ROM blocks "+command)
		studio._navigate(command)
		check(not studio.dialog.visible and not studio.assets.visible and studio.workspace==null,"No shortcut to "+command)
	studio._choose("open")
	studio._show_page("standalone",true)
	check(not studio.dialog.visible and not studio.workspace,"No bypass through file picker or page switch")
	dump(studio)
	await key(KEY_ENTER)
	check(studio.dialog.visible and studio.action=="source","Enter opens ROM picker")
	studio.dialog.hide()
	await process_frame
	studio._dropped(PackedStringArray(["res://project.godot"]))
	while studio.large_job.is_started(): await process_frame
	check(not studio.rom.valid() and studio.workspace==null and not studio.status.text.is_empty(),"Invalid drop stays on ROM picker")
	studio.free()
	studio = preload("res://tests/studio_fixture.gd").instantiate()
	root.add_child(studio)
	for i in 4: await process_frame
	home = studio.body.get_child(0)
	check(home.buttons.size()==5 and home.choice==0,"Standalone by default")
	check(home.game=="Omega Ruby Rev 2" and home.change.visible,"Display detected title and change control")
	home.change.pressed.emit()
	check(studio.dialog.visible and studio.action=="source","Change ROM opens picker")
	studio.dialog.hide()
	home.buttons[2].grab_focus()
	await process_frame
	check(home.get_global_rect()==Rect2(0,50,1280,670),"Menu bounds "+str(home.get_global_rect()))
	check(studio.nav.context_panel.visible==false and not studio.status.visible,"No duplicate project label")
	check(home.buttons[2].has_focus(),"Default focus")
	check(root.title=="Monster Tamer Essentials 3DS","App title")
	check(root.theme==studio.theme and studio.dialog.theme==studio.theme,"File picker inherits the branding")
	check(studio.assets.theme==studio.theme,"Backup window shares the skin")
	check(studio.dialog.get_theme_stylebox("embedded_border","Window") is StyleBoxTexture,"Branded frame")
	check(studio.nav.groups.Database.get_popup().theme==studio.theme,"Database dropdown matches")
	dump(studio)
	if OS.has_environment("MTE_LAYOUT_DUMP"):
		var target := FileAccess.open(OS.get_environment("MTE_LAYOUT_DUMP"), FileAccess.WRITE)
		target.store_string(JSON.stringify(drawables,"  "))
		target.close()
	await key(KEY_RIGHT)
	check(home.choice==3 and home.buttons[3].has_focus(),"Right selects Restore")
	await key(KEY_LEFT)
	check(home.choice==2 and home.buttons[2].has_focus(),"Left selects Open")
	await key(KEY_ENTER)
	check(studio.dialog.visible and studio.action=="open","Enter activates selected action")
	studio.dialog.hide()
	await process_frame
	home.buttons[2].grab_focus()
	await pad(JOY_BUTTON_DPAD_LEFT)
	check(home.choice==1,"D-pad selects cartridge")
	await pad(JOY_BUTTON_A)
	check(studio.dialog.visible and studio.action=="card_folder","Controller A starts ROM hack")
	studio.dialog.hide()
	await process_frame
	for i in 5:
		var button: Button = home.buttons[i]
		check(Rect2(0,0,1280,720).encloses(button.get_global_rect()),"Hit area in bounds")
		await tap(button.get_global_rect().get_center())
		check(home.choice==i and home.message.text==home.HELP[i],"Description "+str(i))
		if i!=4:
			check(studio.dialog.visible and studio.action==home.IDS[i],"File action "+home.IDS[i])
			studio.dialog.hide()
		else:
			check(studio.assets.visible and studio.assets.tabs.current_tab==1,"Backups opens on Restore")
			studio.assets.hide()
		await process_frame
	await tap(Vector2(988,689))
	check(home.choice==0,"Right wraps to New")
	await tap(Vector2(954,689))
	check(home.choice==4,"Left wraps to Backups")
	await tap(Vector2(640,689))
	check(home.choice==0,"HOME button")
	await tap(Vector2(1177,689))
	check(studio.dialog.visible and studio.action=="standalone","Confirm button")
	studio.dialog.hide()
	await process_frame
	await tap(Vector2(98,689))
	var guide = studio.get_child(-1)
	check(guide is AcceptDialog and guide.visible and guide.title=="Playtest in Azahar","Guide")
	if guide is AcceptDialog: guide.hide()
	await process_frame
	studio.status.text = "Example of project feedback"
	await process_frame
	await process_frame
	check(home.message.text==studio.status.text,"Show errors in place")
	studio.status.text=""
	await process_frame
	await process_frame
	check(home.message.text==home.HELP[home.choice],"Show helper after errors")
	await tap(home.buttons[0].get_global_rect().get_center())
	studio.dialog.hide()
	var path := ProjectSettings.globalize_path("user://console-"+Crypto.new().generate_random_bytes(8).hex_encode())
	DirAccess.make_dir_recursive_absolute(path)
	studio._selected(path.path_join("Coral Point.mteproj"))
	for i in 4: await process_frame
	check(studio.mode=="standalone" and studio.nav.context_panel.visible and studio.status.visible,"Working layout")
	check(studio.body.get_global_rect().position==Vector2(10,94),"Editor insets")
	check(studio.nav.project.text=="Coral Point","Project name")
	check(studio.workspace.watercolor!=null,"Watercolor control present")
	check(studio.workspace.preview.texture!=null,"Default launcher image is visible")
	studio._navigate("maps")
	for i in 3: await process_frame
	var forms=studio.workspace.forms
	forms.place(studio.workspace.doc.maps,"start",Vector2i(3,3),"talk",-1)
	for i in 2: await process_frame
	check(forms._dialog.visible and forms._dialog.theme==studio.theme,"Map dialog receives the editor theme")
	check(forms._dialog.size.x>=340 and forms._dialog.size.x<=1270,"Map dialog has logo space")
	forms._dialog.hide()
	await process_frame
	studio._navigate("close")
	for i in 4: await process_frame
	check(studio.body.get_child(0).choice==0 and studio.body.get_child(0).buttons[0].has_focus(),"Return to launcher")
	studio.store._clean(path)
	studio.free()
	print("3DS project menu • ",checks," checks • failures = ",failed)
	quit(int(failed>0))
