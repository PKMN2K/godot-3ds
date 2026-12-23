extends Window
## One plan editor for Studio maps and native MapWorkshop zones. The host owns
## the transaction. Canceling drops the private working copy and its history.
const Plan = preload("room_plan.gd")
const Bake = preload("room_bake.gd")
const Brush = preload("brush.gd")
const Preview = preload("res://mte/zone_preview.gd")
const Art = preload("res://mte/independent_art.gd")
const Context = preload("res://mte/context.gd")
const NONE := Vector2i(-1,-1)
const STEPS := ["−10%","−5%","Center","+5%","+10%"]
const MAX_HISTORY := 24
var board := Control.new()
var environment_picker := OptionButton.new()
var category := OptionButton.new()
var shape := OptionButton.new()
var palette := ItemList.new()
var rotation := OptionButton.new()
var sx := OptionButton.new()
var sz := OptionButton.new()
var furnished := CheckBox.new()
var lighting := {}
var checks := {}
var status := Label.new()
var coords := Label.new()
var base := OptionButton.new()
var review := ConfirmationDialog.new()
var discard := ConfirmationDialog.new()
var file := FileDialog.new()
var undo_button: Button
var redo_button: Button
var plan := {}
var original := {}
var source := {}
var dims := Vector2i.ZERO
var native := false
var zone := ""
var callback: Callable
var back := []
var forward := []
var anchor := NONE
var last := NONE
var hover := NONE
var picked := ""
var cell := 24.0
var pan := Vector2.ZERO
var erase := false
var selection := Rect2i()
var template := {}
var visited := {}
var modules := preload("room_mesh.gd").new()
var images := {}

func _button(row: Node, caption: String, call: Callable) -> Button:
	var b := Button.new()
	b.text = caption
	b.pressed.connect(call)
	row.add_child(b)
	return b

func _line(parent: Node) -> HBoxContainer:
	var h := HBoxContainer.new()
	parent.add_child(h)
	return h

func _label(where: Node, text: String) -> Label:
	var label := Label.new()
	label.text = text
	where.add_child(label)
	return label

func _choices(where: Node, box: OptionButton, list: Array, current := 0) -> void:
	for label in list: box.add_item(label)
	box.selected = current
	box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	where.add_child(box)

func open(row: Dictionary, value: Dictionary, accept: Callable, native_id := "") -> void:
	zone = native_id
	native = not zone.is_empty()
	source = row
	dims = Brush.bounds(source).size
	plan = value.duplicate(true)
	original = plan.duplicate(true)
	callback = accept
	title = row.name+"   ·   Rooms & caves"
	transient = true
	exclusive = true
	min_size = Vector2i(790,540)
	var shell := VBoxContainer.new()
	add_child(shell)
	shell.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var toolbar := _line(shell)
	_choices(toolbar,environment_picker,["Indoor","Cave / Dungeon"],int(plan.mode)-1)
	environment_picker.item_selected.connect(_environment)
	_choices(toolbar,shape,["Brush","Rectangle","Select area","Stamp template"])
	shape.item_selected.connect(func(_i): _end(); board.queue_redraw())
	undo_button = _button(toolbar,"Undo",_history.bind(back,forward))
	redo_button = _button(toolbar,"Redo",_history.bind(forward,back))
	_button(toolbar,"Fit",_fit)
	_button(toolbar,"3D view",_preview)
	_button(toolbar,"Close",_close)
	var body := _line(shell)
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var side := ScrollContainer.new()
	side.custom_minimum_size.x = 264
	side.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	body.add_child(side)
	var stack := VBoxContainer.new()
	stack.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	side.add_child(stack)
	_choices(stack,category,["Floors & passages","Walls & wallpaper"]+Plan.COLLECTIONS.keys())
	category.item_selected.connect(_category)
	palette.custom_minimum_size.y = 192
	palette.fixed_icon_size = Vector2i(30,30)
	palette.item_selected.connect(_choose)
	stack.add_child(palette)
	_choices(stack,rotation,["Face south","Face west","Face north","Face east"])
	var fine := _line(stack)
	_label(fine,"X")
	_choices(fine,sx,STEPS,2)
	_label(fine,"Z")
	_choices(fine,sz,STEPS,2)
	for key in ["auto","cut"]:
		if key=="cut" and not native: continue
		var toggle := CheckBox.new()
		toggle.text = "Auto walls & corners" if key=="auto" else "Lower foreground walls"
		toggle.toggled.connect(_setting.bind(key))
		stack.add_child(toggle)
		checks[key] = toggle
	for key in ["ambient","lamps","sun"]:
		var line := _line(stack)
		_label(line,{"ambient":"Ambient","lamps":"Lamps","sun":"Window light"}[key])
		var box := OptionButton.new()
		_choices(line,box,Plan.LIGHTS if key=="ambient" else ["Off","Low","Medium","High"])
		box.item_selected.connect(_setting.bind(key))
		lighting[key] = box
	furnished.text = "Include furniture in template"
	furnished.button_pressed = true
	stack.add_child(furnished)
	var controls := _line(stack)
	_button(controls,"Save area…",_template_file.bind(true))
	_button(controls,"Load…",_template_file.bind(false))
	board.clip_contents = true
	board.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	board.size_flags_vertical = Control.SIZE_EXPAND_FILL
	board.mouse_default_cursor_shape = Control.CURSOR_CROSS
	board.draw.connect(_draw)
	board.gui_input.connect(_input_board)
	body.add_child(board)
	var footer := _line(shell)
	coords.custom_minimum_size.x = 86
	footer.add_child(coords)
	status.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	status.custom_minimum_size.y = 46
	footer.add_child(status)
	if native:
		var line := _line(shell)
		_label(line,"Base layout")
		_choices(line,base,["Blank region"])
		base.set_item_metadata(0,"-")
		base.fit_to_longest_item = false
		base.clip_text = true
		for name in DirAccess.get_files_at(Context.root.path_join("layouts")):
			if name.ends_with(".p3l") and name.to_lower()!="rooms-"+zone+".p3l":
				base.add_item(name)
				base.set_item_metadata(base.item_count-1,name)
				if name==plan.get("base",""): base.select(base.item_count-1)
		base.item_selected.connect(func(i): _setting(base.get_item_metadata(i),"base"))
		if base.get_item_metadata(base.selected)!=plan.get("base","-"):
			base.add_item("Missing base · "+plan.base)
			base.set_item_metadata(base.item_count-1,plan.base)
			base.select(base.item_count-1)
		_button(line,"Save plan",_save.bind(false))
		_button(line,"Compile to zone…",_confirm)
		review.confirmed.connect(_save.bind(true))
		add_child(review)
	else:
		base.free()
		review.free()
		_button(footer,"Apply to map",_save.bind(false))
	discard.dialog_text = "Discard the unsaved room edits?"
	discard.confirmed.connect(queue_free)
	add_child(discard)
	close_requested.connect(_close)
	file.access = FileDialog.ACCESS_FILESYSTEM
	file.filters = PackedStringArray(["*.mteroom ; Room template"])
	file.file_selected.connect(_template_selected)
	add_child(file)
	_sync()
	_category(0)
	popup_centered_clamped(Vector2i(1110,740),.95)
	_fit.call_deferred()

func _sync() -> void:
	environment_picker.select(int(plan.mode)-1)
	for key in checks: checks[key].set_pressed_no_signal(plan[key])
	for key in lighting: lighting[key].select(int(plan[key]))
	if native:
		for i in base.item_count:
			if base.get_item_metadata(i)==plan.get("base","-"): base.select(i)
	undo_button.disabled = back.is_empty()
	redo_button.disabled = forward.is_empty()
	board.queue_redraw()

func _checkpoint() -> void:
	back.append(plan.duplicate(true))
	if back.size()>MAX_HISTORY: back.pop_front()

func _commit() -> void:
	if not back.is_empty() and back.back()==plan: back.pop_back()
	else: forward.clear()
	_sync()

func _history(from: Array, to: Array) -> void:
	_end()
	if from.is_empty(): return
	to.append(plan)
	plan = from.pop_back()
	_sync()

func _setting(value, key: String) -> void:
	_end()
	_checkpoint()
	plan[key] = value
	_commit()

func _environment(i: int) -> void:
	_end()
	_checkpoint()
	plan.mode = i+1
	plan.ambient = 1 if i else 2
	_commit()
	category.select(0)
	_category(0)

func _swatch(ch: String) -> Texture2D:
	if not images.has(ch):
		var name := ""
		if ch in Plan.FLOORS and ch not in ["u","v","g"]: name = modules.module(ch,true,3)
		elif ch in Plan.FINISH or ch in ["u","v","g","l"]: name = modules.module(ch,false,3)
		elif ch=="#": name = modules.module("p",false,3)
		elif ch in Plan.MOUNTS: name = modules.module("p",false,3,[ch,0,0,0])
		elif ch!="-": name = modules.module("*",false,3,[ch,0,0,0])
		if not name: return null
		var entry: Dictionary = modules.entries[name]
		images[ch] = ImageTexture.create_from_image(Art.thumbnail(entry,entry.role!=0,48))
	return images[ch]

func _category(i: int) -> void:
	palette.clear()
	var list := {}
	if i==0:
		if plan.mode==2:
			list = {"d":"Tunnel","c":"Cave floor","l":"Rock ledge"}
		list.merge(Plan.FLOORS)
	elif i==1:
		list = {"#":"Partition","-":"Open gap","l":"Rock ledge"}
		list.merge(Plan.FINISH)
	else:
		for title_text in Plan.COLLECTIONS[category.get_item_text(i)]: list[title_text] = title_text
	for ch in list:
		var id := palette.add_item(list[ch],_swatch(ch))
		palette.set_item_metadata(id,ch)
	palette.select(0)
	_choose(0)

func _choose(i: int) -> void:
	picked = palette.get_item_metadata(i)
	if shape.selected>=2: shape.select(0)
	var prop := category.selected>1 and picked not in Plan.MOUNTS
	for box in [sx,sz,rotation]: box.disabled = not prop
	status.text = "Draw a floor plan. Right-click erases, wheel zooms, middle drag pans."
	if prop: status.text = "Rotate and adjust the offset before placing. Alt-click to sample."
	if picked in Plan.MOUNTS: status.text = "Click a wall. The fitting faces the room."
	if picked in Plan.FINISH: status.text = "Paint individual walls. Right-click removes the finish."
	if picked in ["u","v"]: status.text = "Leave the next tile south clear. Pair stairs in Map Connections."
	board.queue_redraw()

func _fit() -> void:
	cell = clampf(minf((board.size.x-18)/dims.x,(board.size.y-18)/dims.y),1,48)
	pan = (board.size-Vector2(dims)*cell)*.5
	board.queue_redraw()

func _at(pos: Vector2) -> Vector2i:
	return Vector2i(((pos-pan)/cell).floor())

func _box(p: Vector2i, span := Vector2i.ONE) -> Rect2:
	return Rect2(pan+Vector2(p)*cell,Vector2(span)*cell)

func _area() -> Rect2i:
	return Rect2i(anchor.min(last),(anchor-last).abs()+Vector2i.ONE)

func _draw() -> void:
	board.draw_rect(Rect2(Vector2.ZERO,board.size),Color("213447"))
	board.draw_rect(_box(Vector2i.ZERO,dims),Color("506478"))
	var lo := _at(Vector2.ZERO).max(Vector2i.ZERO)
	var hi := (_at(board.size)+Vector2i.ONE).min(dims)
	var start := Brush.bounds(source).position
	var paint: Dictionary = source.get("paint",{})
	for y in range(lo.y,hi.y):
		for x in range(lo.x,hi.x):
			var p := Vector2i(x,y)
			var rect := _box(p)
			if paint.has("ground"):
				var g := Brush.Terrain.base(paint.ground[y][x])
				board.draw_rect(rect,Color({"w":"386787","c":"687380","p":"9b8461","g":"517967","s":"aa9765","b":"906949"}.get(g,"547664")))
			Plan.draw_cell(board,plan,p,rect)
			if cell>=9: board.draw_rect(rect,Color("10293b35"),false,1)
			if paint.has("block") and paint.block[y][x]=="#":
				board.draw_line(rect.position,rect.end,Color("fa8171"),2)
	for item in source.get("scenery",[]):
		var slot := Plan.Scenery.key(int(item[2]))
		var footprint := Plan.Scenery.rect(item,source.scenery_palette[slot])
		board.draw_rect(_box(footprint.position-start,footprint.size),Color("926db4dd"))
	for event in source.events:
		var pos := Vector2i(floori(event.at[0]),floori(event.at[1]))-start
		board.draw_circle(_box(pos).get_center(),cell*.27,Color("51f2eb") if event.kind=="warp" else Color("ff815a"))
	if not native:
		var spawn := Vector2i(floori(source.spawn[0]),floori(source.spawn[1]))-start
		board.draw_circle(_box(spawn).get_center(),cell*.26,Color("fff2af"))
	if selection.has_area(): board.draw_rect(_box(selection.position,selection.size),Color("66e5ed"),false,2)
	if Plan.inside(plan,hover):
		var preview := _box(hover)
		if anchor!=NONE and shape.selected in [1,2]: preview = _box(_area().position,_area().size)
		elif shape.selected==3 and template: preview = _box(hover,Plan.dimensions(template))
		board.draw_rect(preview,Color("ffdf7840"))
		board.draw_rect(preview,Color("ffdf78"),false,2)

func _sample(p: Vector2i) -> void:
	var item: Array = plan.items.get(Plan.index(plan,p),[])
	var code: String = item[0] if item else Plan.surface(plan,p)
	var i := 1 if code in Plan.FINISH or code in ["-","l"] else 0
	if item:
		for group in Plan.COLLECTIONS:
			if code in Plan.COLLECTIONS[group]:
				i = Plan.COLLECTIONS.keys().find(group)+2
				break
		rotation.select(int(item[1]))
		sx.select(int(item[2])+2)
		sz.select(int(item[3])+2)
	if code==".": return
	category.select(i)
	_category(i)
	for n in palette.item_count:
		if palette.get_item_metadata(n)==code:
			palette.select(n)
			_choose(n)
			break

func _stroke(p: Vector2i) -> void:
	if visited.has(p): return
	visited[p] = true
	var issue := Plan.stroke(plan,p,"erase" if erase else picked,rotation.selected,sx.selected-2,sz.selected-2)
	if issue: status.text = issue

func _input_board(event: InputEvent) -> void:
	if event is InputEventMouseMotion:
		if event.button_mask&MOUSE_BUTTON_MASK_MIDDLE: pan += event.relative
		hover = _at(event.position)
		coords.text = "%d, %d"%[hover.x,hover.y] if Plan.inside(plan,hover) else ""
		if anchor!=NONE:
			var to := hover.clamp(Vector2i.ZERO,dims-Vector2i.ONE)
			if shape.selected==0 or erase:
				var count := maxi(absi(to.x-last.x),absi(to.y-last.y))
				for step in range(1,count+1):
					var p := Vector2i(Vector2(last).lerp(Vector2(to),float(step)/count).round())
					_stroke(p)
			last = to
	elif event is InputEventMouseButton:
		if event.button_index in [MOUSE_BUTTON_WHEEL_DOWN,MOUSE_BUTTON_WHEEL_UP] and event.pressed:
			var next := clampf(cell*(1.18 if event.button_index==MOUSE_BUTTON_WHEEL_UP else 1/1.18),1,88)
			pan = event.position-(event.position-pan)*next/cell
			cell = next
		if event.button_index in [MOUSE_BUTTON_LEFT,MOUSE_BUTTON_RIGHT]:
			if not event.pressed: _end()
			else:
				hover = _at(event.position)
				if not Plan.inside(plan,hover): return
				_end()
				if event.alt_pressed:
					_sample(hover)
					return
				anchor = hover
				last = hover
				erase = event.button_index==MOUSE_BUTTON_RIGHT
				visited.clear()
				if shape.selected!=2 or erase: _checkpoint()
				if shape.selected==0 or erase: _stroke(anchor)
				elif shape.selected==3:
					status.text = Plan.stamp(plan,template,hover) if template else "Load a template first."
					_end()
	board.queue_redraw()

func _end() -> void:
	if anchor==NONE: return
	if shape.selected==1 and not erase:
		var area := _area()
		for y in range(area.position.y,area.end.y):
			for x in range(area.position.x,area.end.x): _stroke(Vector2i(x,y))
	if shape.selected==2 and not erase:
		selection = _area()
		status.text = "Selected %d × %d. Save area to reuse this layout."%[selection.size.x,selection.size.y]
	else:
		_commit()
	anchor = NONE
	board.queue_redraw()

func _unhandled_key_input(event: InputEvent) -> void:
	if not event is InputEventKey or not event.pressed or event.echo: return
	if event.keycode==KEY_ESCAPE: _close()
	elif event.keycode==KEY_F3: _preview()
	elif event.keycode==KEY_R: rotation.select((rotation.selected+1)%4)
	elif event.ctrl_pressed and event.keycode==KEY_Z:
		if event.shift_pressed: _history(forward,back)
		else: _history(back,forward)
	else: return
	get_viewport().set_input_as_handled()

func _template_file(saving: bool) -> void:
	_end()
	file.file_mode = FileDialog.FILE_MODE_SAVE_FILE if saving else FileDialog.FILE_MODE_OPEN_FILE
	file.title = "Save room template" if saving else "Load room template"
	if saving: file.current_file = "Room.mteroom"
	file.popup_centered_clamped(Vector2i(740,480),.85)

func _template_selected(path: String) -> void:
	if file.file_mode==FileDialog.FILE_MODE_SAVE_FILE:
		if not path.ends_with(".mteroom"): path += ".mteroom"
		var area := selection if selection.has_area() else Rect2i(Vector2i.ZERO,dims)
		var copy := Plan.snapshot(plan,area,furnished.button_pressed)
		var issue := Plan.validate(copy,area.size)
		if not issue: issue = Bake.write_file(path.get_base_dir(),path.get_file(),JSON.stringify(copy).to_utf8_buffer())
		status.text = issue if issue else "Template saved. Load it on another map to stamp a copy."
		return
	var f := FileAccess.open(path,FileAccess.READ)
	if not f or f.get_length()>8388608:
		status.text = "Choose a room template under 8 MiB."
		return
	var value = JSON.parse_string(f.get_as_text())
	if not value is Dictionary or not value.get("tiles") is Array or value.tiles.is_empty() or not value.tiles[0] is String:
		status.text = "Invalid room template."
		return
	var issue := Plan.validate(value,Plan.dimensions(value))
	if issue:
		status.text = issue
		return
	template = value
	shape.select(3)
	status.text = "Click the top left tile to place this template."

func _close() -> void:
	_end()
	if plan!=original: discard.popup_centered()
	else: queue_free()

func _preview() -> void:
	_end()
	var row := source.duplicate(true)
	row.rooms = plan
	var assets: Dictionary = {} if native else Context.read_table("adventure").get("standalone",{}).get("assets",{}).duplicate()
	var issue := Bake.new().expand(row.duplicate(true),assets,native)
	if issue:
		status.text = issue
		return
	var preview := Preview.new()
	add_child(preview)
	preview.open(row,native)

func _confirm() -> void:
	_end()
	if base.get_item_metadata(base.selected)!="-" and not FileAccess.file_exists(Context.root.path_join("layouts").path_join(base.get_item_metadata(base.selected))):
		status.text = "Restore the base layout or select another before compiling."
		return
	review.dialog_text = "Replace the whole terrain and scenery of zone #"+zone+" using "+base.get_item_text(base.selected)+"? Events stay in the zone. The derived Rooms-"+zone+".p3l file will be regenerated. Save manual edits under another name first."
	review.ok_button_text = "Compile to zone"
	review.popup_centered_clamped(Vector2i(530,220))

func _save(compile: bool) -> void:
	_end()
	var issue := Plan.validate(plan,dims)
	if not issue: issue = callback.call(plan.duplicate(true),compile)
	if issue:
		status.text = issue
		return
	original = plan.duplicate(true)
	if native and not compile: status.text = "Plan saved. Compile to zone to update the game."
	else: queue_free()
