extends Window
## Project launcher for the companion's timeline and joint preview.
const Context = preload("context.gd")
const Maps = preload("map_tools.gd")
const Rig = preload("trainer_rig.gd")
const Motion = preload("motion_data.gd")
const Project = preload("independent.gd")
var source := ""
var target := OptionButton.new()
var entry := SpinBox.new()
var summary := Label.new()
var details := Label.new()
var status := Label.new()
var clips := ItemList.new()
var edit := Button.new()
var clear := Button.new()
var job: Thread
var folder := ""

static func launch(host: Node, path := ""):
	var window = load("res://mte/motion_editor.gd").new()
	window.source = path
	host.add_child(window)
	window.popup_centered()
	return window

func _label(parent: Control, widget: Label, value: String, height: int, accent := false) -> void:
	widget.text = value
	widget.custom_minimum_size.y = height
	widget.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	widget.add_theme_color_override("font_color",Color("00796d" if accent else "34536c"))
	parent.add_child(widget)

func _ready() -> void:
	title = "Trainer animations"
	size = Vector2i(800,528)
	min_size = Vector2i(680,490)
	transient = true
	exclusive = true
	close_requested.connect(func():
		if not job: queue_free()
		else: status.text = "Finish and close the Animation Studio window first.")
	var panel := PanelContainer.new()
	panel.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var style := StyleBoxFlat.new()
	style.bg_color = Color("eff7fc")
	style.set_content_margin_all(20)
	panel.add_theme_stylebox_override("panel",style)
	add_child(panel)
	var page := VBoxContainer.new()
	page.add_theme_constant_override("separation",10)
	panel.add_child(page)
	var heading := Label.new()
	heading.add_theme_font_size_override("font_size",22)
	_label(page,heading,"Trainer animations",30,true)
	var row := HBoxContainer.new()
	page.add_child(row)
	row.add_theme_constant_override("separation",10)
	row.add_child(target)
	target.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	if source:
		for key in ["field","battle"]:
			target.add_item("Overworld" if key=="field" else "Battle")
			target.set_item_metadata(target.item_count-1,key)
		row.add_child(Label.new())
		row.get_child(-1).text="Trainer entry"
		entry.max_value=65535
		entry.value=172
		entry.custom_minimum_size.x=122
		row.add_child(entry)
		entry.value_changed.connect(func(_id): _refresh())
	else:
		row.add_child(entry)
		entry.hide()
		target.add_item("Player")
		target.set_item_metadata(0,"hero")
		for actor in Project.ACTORS:
			target.add_item("NPC  /  "+actor.capitalize())
			target.set_item_metadata(target.item_count-1,"actor-"+actor)
	target.item_selected.connect(func(index):
		if source: entry.value = 172 if index==0 else 27
		_refresh())
	edit.text = "Open Animation Studio…"
	edit.custom_minimum_size.y = 38
	edit.pressed.connect(_open)
	row.add_child(edit)
	_label(page,details,"",72)
	_label(page,summary,"",22,true)
	clips.size_flags_vertical=Control.SIZE_EXPAND_FILL
	clips.item_selected.connect(func(_i): clear.disabled=job!=null)
	clips.item_activated.connect(func(_i): _open())
	page.add_child(clips)
	var tools := HBoxContainer.new()
	page.add_child(tools)
	clear.text="Clear selected assignment…"
	clear.pressed.connect(_confirm)
	tools.add_child(clear)
	var gap := Control.new()
	gap.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	tools.add_child(gap)
	var close := Button.new()
	close.text="Close"
	close.pressed.connect(func(): close_requested.emit())
	tools.add_child(close)
	_label(page,Label.new(),"Edit joints, import a matching .p3a or .blend, then choose Assign to project. Saved slots travel with checkpoints. Build the game to test playback.",48)
	_label(page,status,"",48,true)
	_refresh()

func _key() -> String:
	return target.get_selected_metadata()

func _refresh() -> void:
	clips.clear()
	clear.disabled = true
	var key := _key()
	var sun := source.is_empty() and Project.Battle.is_sun(Context.read_table("adventure").get("standalone",{}))
	var prefix := key+"-"+str(int(entry.value))+"-" if source else key+"-"
	if source:
		details.text = "Choose an existing trainer bank from the attached image. The male player uses overworld entry 172 (walk 3) and battle entry 27 (first send-out 7)."
	else:
		details.text = "Slots    •    "+"    /    ".join(Motion.NPC if key!="hero" else Motion.SUN_PLAYER if sun else Motion.PLAYER)
		details.text += "\nAssign a skinned GLB under Assets → Game artwork. Use up to 96 bones and 10 seconds per clip."
	for path in Motion.files(Context.root):
		if not path.get_file().begins_with(prefix): continue
		var slot := Motion.parse_path(path)
		if slot.is_empty(): continue
		if sun and key=="hero": slot.label = "Player  /  "+Motion.SUN_PLAYER[slot.id-1]
		var data := Motion.header(FileAccess.open(Context.root.path_join(path),FileAccess.READ),not source.is_empty())
		var note := "%s    ·    %d samples" % [data.name,data.frames] if data else "Invalid file"
		var n := clips.add_item("  "+slot.label+"    /    "+note)
		clips.set_item_metadata(n,path)
	summary.text = "Project assignments   ·   %d" % clips.item_count if clips.item_count else "No assignments yet   ·   Default actions are active"

func _confirm() -> void:
	if job or not clips.is_anything_selected(): return
	var path: String = clips.get_item_metadata(clips.get_selected_items()[0])
	var ask := ConfirmationDialog.new()
	ask.title = "Restore default motion?"
	ask.dialog_text = "Remove the saved animation for "+Motion.parse_path(path).label+"?"
	ask.ok_button_text = "Clear assignment"
	add_child(ask)
	ask.confirmed.connect(func():
		var root := DirAccess.open(Context.root)
		if not root or root.is_link("animations") or root.is_link(Motion.FOLDER) or root.is_link(path) or root.remove(path)!=OK:
			status.text = "Cannot clear this assignment."
		else:
			status.text = "Default motion restored. Rebuild the game to apply it."
		_refresh())
	ask.visibility_changed.connect(func():
		if not ask.visible: ask.queue_free())
	ask.popup_centered()

func _open() -> void:
	if job: return
	if FileAccess.file_exists(Context.root.path_join(Maps.PENDING)):
		status.text = Maps.FINISH
		return
	var args := [Context.root,source if source else "-"]
	if source:
		entry.apply()
		args.append_array([Context.read_table("cartridge").source_sha256,_key().to_upper(),str(int(entry.value))])
	else:
		var cfg := Context.read_table("adventure")
		var ref: Dictionary = cfg.standalone.assets.get(_key().replace("-",":"),{})
		folder = ProjectSettings.globalize_path("user://motion-"+Crypto.new().generate_random_bytes(12).hex_encode())
		if DirAccess.make_dir_absolute(folder)!=OK:
			status.text="Cannot prepare the model workspace."
			return
		var rig := Rig.new()
		if rig.load_model(ref,folder).is_empty():
			status.text=rig.error
			_clean()
			return
		args.append_array(["0".repeat(64),_key(),folder])
	job=Thread.new()
	if job.start(Maps.run.bind("motion",args))!=OK:
		job=null
		status.text="Cannot start the animation editor."
		_clean()
		return
	status.text="Opening the character in a separate window. Close Animation Studio to return here."
	edit.disabled=true
	clear.disabled=true
	target.disabled=true
	entry.editable=false

func _clean() -> void:
	if folder.is_empty(): return
	for f in DirAccess.get_files_at(folder): DirAccess.remove_absolute(folder.path_join(f))
	DirAccess.remove_absolute(folder)
	folder=""

func _process(_delta: float) -> void:
	if job and not job.is_alive():
		var result = job.wait_to_finish()
		job=null
		_clean()
		target.disabled=false
		edit.disabled=false
		entry.editable=true
		status.text=result.message if result is Dictionary else "Animation Studio stopped."
		_refresh()

func _exit_tree() -> void:
	if job: job.wait_to_finish()
	_clean()
