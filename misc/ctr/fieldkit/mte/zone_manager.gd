extends VBoxContainer
## One location browser for both project types. Only hold form values here.
## Native writes go through the same transaction as the 3DS map workshop.
signal job(operation: String, arguments: Array, keep: String, view: String)
signal route(command: String, key: String)
signal changed_view(view: String, key: String)
const TilePicker = preload("zone_tiles.gd")
const RoomEditor = preload("res://addons/map_painter/room_editor.gd")
const Bake = preload("res://addons/map_painter/room_bake.gd")
const Z = preload("zone_data.gd")
const Context = preload("context.gd")
const Nav = preload("navigation.gd")
const Evo = preload("pokemon_rules.gd")
const PAGES := {"zones":"Zone Manager","new_map":"New map","properties":"Map Properties","connections":"Map Connections","atlas":"World Map"}
const WEATHER := ["Clear","Rain","Thunderstorm","Fog","Volcanic ash","Sandstorm","Dark","Primordial rain","Primordial drought","Clear without sky"]
var native := false
var doc
var rows := {}
var fields := {}
var tabs := {}
var current := ""
var page := ""
var tree := Tree.new()
var search := LineEdit.new()
var results: Array = []
var page_selector: SpinBox
var pager: HBoxContainer
var page_total: Label
var choice_search := {}
var heading := Label.new()
var info := Label.new()
var scroll := ScrollContainer.new()
var form := VBoxContainer.new()
var save_button: Button
var reset: Button
var atlas: Control
var dirty := false
var building := false
var _locations := {}
var pickers := {}
var destination_hint := ""
var lua_map := {}
var template_button: Button
var card_editor
const LuaEditor = preload("lua_editor.gd")

func open(source: Array, key: String, view: String, cartridge: bool) -> String:
	native = cartridge
	if native:
		var f := FileAccess.open(Context.root.path_join("MapWork/world.tsv"),FileAccess.READ)
		if not f: return "Reopen maps to prepare the zone list."
		for z in source:
			var a := f.get_line().split("\t")
			if a.size()!=27 or a[0]!=z[0]:
				return "The zone list has changed. Sync map changes."
			var group := Marshalls.base64_to_utf8(a[15]) if a[15] else ""
			rows[a[0]] = {"name":z[1],"group":group,"indoor":a[18]=="1","x":int(a[16]),"y":int(a[17]),
				"size":Vector2i(int(a[21]),int(a[22])),"data":a,"matrix":z[2],"area":z[3],
				"doors":a[23].split(";",false),"cycle":a[6]=="1","fly":a[7]=="1","escape":a[8]=="1",
				"run":a[9]=="1","landmark":int(a[19]),"weather":int(a[4]),"surf":a[20]=="1"}
	else:
		doc = Z.Document.new(Context.table_path("maps"))
		var issue: String = doc.load_maps()
		if issue: return issue
		if doc.has_draft(): return "Open Maps & terrain and save or reload the recovered draft first."
		for id in doc.maps:
			var row: Dictionary = doc.maps[id]
			var error := Z.validate(row.get("world",{}),doc.maps)
			if error: return error
			if not Evo.whole(row.get("weather",0),0,Evo.WEATHER.size()-1) or not Evo.whole(row.get("landmark",0),0,3):
				return "Check the weather and landmark in Maps & terrain."
		_read_maps()
	if rows.is_empty(): return "No maps found."
	current = key if rows.has(key) else rows.keys()[0]
	_layout()
	show_page(view)
	return ""

func _read_maps() -> void:
	rows.clear()
	for id in doc.maps:
		var map: Dictionary = doc.maps[id]
		var r := Z.properties(map,rows.size())
		r.name = map.name
		r.number = rows.size()+1
		r.size = Z.Brush.bounds(map).size
		r.weather = int(map.get("weather",0))
		r.landmark = int(map.get("landmark",0))
		r.doors = []
		for e in map.events:
			if e.kind=="warp":
				r.doors.append("%d,%d,%s,0" % [floor(e.at[0])-map.bounds[0],floor(e.at[1])-map.bounds[1],e.map])
		rows[id] = r

func _label(parent: Node, caption: String, color := Nav.TEXT, px := 15) -> Label:
	var t := Label.new()
	t.text = caption
	t.add_theme_color_override("font_color",color)
	t.add_theme_font_size_override("font_size",px)
	parent.add_child(t)
	return t

func _button(parent: Node, text: String, callback: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.pressed.connect(callback)
	b.custom_minimum_size.y = 32
	parent.add_child(b)
	return b

func _row(parent: Node, caption := "") -> HBoxContainer:
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation",8)
	parent.add_child(h)
	if caption:
		_label(h,caption,Nav.MUTED).custom_minimum_size.x = 174
	return h

func _layout() -> void:
	size_flags_vertical = SIZE_EXPAND_FILL
	var strip := _row(self)
	for key in PAGES:
		var b := _button(strip,PAGES[key],show_page.bind(key))
		b.size_flags_horizontal = SIZE_EXPAND_FILL
		b.toggle_mode = true
		tabs[key] = b
	var main := _row(self)
	main.size_flags_vertical = SIZE_EXPAND_FILL
	var side := VBoxContainer.new()
	side.custom_minimum_size.x = 270
	main.add_child(side)
	search.placeholder_text = "Find a map, group or #ID"
	search.clear_button_enabled = true
	search.text_changed.connect(func(_s): _tree())
	side.add_child(search)
	if not native:
		search.placeholder_text = "Find a map, group or #ID"
		page_selector = SpinBox.new()
		pager = HBoxContainer.new()
		page_total = Label.new()
		side.add_child(pager)
		_button(pager,"‹",func(): page_selector.value -= 1)
		page_selector.min_value = 1
		page_selector.prefix = "Page"
		page_selector.size_flags_horizontal = SIZE_EXPAND_FILL
		page_selector.value_changed.connect(_change_page)
		pager.add_child(page_selector)
		pager.add_child(page_total)
		_button(pager,"›",func(): page_selector.value += 1)
	tree.hide_root = true
	tree.size_flags_vertical = SIZE_EXPAND_FILL
	tree.item_selected.connect(_picked)
	side.add_child(tree)
	var right := VBoxContainer.new()
	right.size_flags_horizontal = SIZE_EXPAND_FILL
	main.add_child(right)
	heading.add_theme_color_override("font_color",Nav.ACCENT)
	heading.add_theme_font_size_override("font_size",21)
	heading.clip_text = true
	right.add_child(heading)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.size_flags_vertical = SIZE_EXPAND_FILL
	right.add_child(scroll)
	form.size_flags_horizontal = SIZE_EXPAND_FILL
	form.add_theme_constant_override("separation",8)
	scroll.add_child(form)
	var bottom := _row(right)
	info.size_flags_horizontal = SIZE_EXPAND_FILL
	info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	info.add_theme_font_size_override("font_size",14)
	bottom.add_child(info)
	reset = _button(bottom,"Revert",_revert)
	save_button = _button(bottom,"Save",save)

func _title(key: String) -> String:
	if not rows.has(key): return "Missing map "+key
	if not native and rows.size()>Z.PAGE_SIZE: return "#%d  %s" % [rows[key].number,rows[key].name]
	return rows[key].name+("  #"+key if native else "")

func _change_page(value: float) -> void:
	if building: return
	if page=="atlas" and search.text.is_empty():
		if dirty:
			page_selector.set_value_no_signal(1+(rows[current].number-1)/Z.PAGE_SIZE)
			info.text = "Save or revert the pin before changing pages."
			return
		current = results[(int(value)-1)*Z.PAGE_SIZE]
		show_page(page)
	else:
		_tree(false)

func _tree(focus := true) -> void:
	building = true
	tree.clear()
	var root := tree.create_item()
	var group_nodes := {}
	var query := search.text.to_lower().strip_edges()
	var selected: TreeItem
	_locations.clear()
	results.clear()
	for id in rows:
		var r: Dictionary = rows[id]
		var g: String = r.group if r.group else r.name
		_locations[g] = true
		if query.begins_with("#"):
			if "#"+id!=query and (native or "#"+str(r.number)!=query): continue
		elif query and not query in (g+" "+_title(id)+" "+id).to_lower():
			continue
		results.append(id)
	var start := 0
	var stop := results.size()
	if not native:
		var count := maxi(1,(results.size()+Z.PAGE_SIZE-1)/Z.PAGE_SIZE)
		pager.visible = rows.size()>Z.PAGE_SIZE
		page_selector.max_value = count
		if focus: page_selector.set_value_no_signal(1+maxi(0,results.find(current))/Z.PAGE_SIZE)
		start = (int(page_selector.value)-1)*Z.PAGE_SIZE
		stop = mini(stop,start+Z.PAGE_SIZE)
		page_total.text = "/ %d" % count
		page_total.tooltip_text = "%d matches across %d maps" % [results.size(),rows.size()]
		if not stop:
			var empty := tree.create_item(root)
			empty.set_text(0,"No matching maps")
			empty.set_selectable(0,false)
	for i in range(start,stop):
		var id: String = results[i]
		var r: Dictionary = rows[id]
		var g: String = r.group if r.group else r.name
		if not group_nodes.has(g):
			var parent := tree.create_item(root)
			parent.set_text(0,g)
			parent.set_custom_color(0,Nav.ACCENT)
			parent.set_selectable(0,false)
			parent.collapsed = native and query.is_empty()
			group_nodes[g] = parent
		var item := tree.create_item(group_nodes[g])
		item.set_text(0,("Inside   " if r.indoor else "Outside   ")+_title(id))
		item.set_metadata(0,id)
		item.set_tooltip_text(0,_title(id)+"  ·  %d × %d"%[r.size.x,r.size.y])
		if id==current:
			group_nodes[g].collapsed = false
			selected = item
	if selected:
		selected.select(0)
		tree.scroll_to_item(selected)
	building = false

func _picked() -> void:
	if building or not tree.get_selected(): return
	var key = tree.get_selected().get_metadata(0)
	if key!=null and key!=current:
		if dirty:
			info.text = "Save or revert your changes before switching maps."
			_tree.call_deferred()
		else:
			current = key
			show_page(page,false)

func _revert() -> void:
	dirty = false
	show_page(page)

func _edit(_value = null) -> void:
	if building: return
	dirty = true
	reset.disabled = false
	info.text = "Unsaved changes"
	if is_instance_valid(atlas): atlas.queue_redraw()

func _hint(text: String) -> void:
	var t := _label(form,text,Nav.MUTED,14)
	t.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART

func _section(text: String) -> void:
	_label(form,text,Nav.ACCENT,17)

func _text(key: String, caption: String, value: String, limit := 63) -> LineEdit:
	var box := LineEdit.new()
	box.max_length = limit
	box.text = value
	box.size_flags_horizontal = SIZE_EXPAND_FILL
	box.text_changed.connect(_edit)
	_row(form,caption).add_child(box)
	fields[key] = box
	return box

func _spin(parent: Node, key: String, caption: String, value: int, hi: int, lo := 0) -> void:
	if caption: _label(parent,caption,Nav.MUTED)
	var box := SpinBox.new()
	box.max_value = hi
	box.min_value = lo
	box.value = value
	box.update_on_text_changed = true
	box.value_changed.connect(_edit)
	parent.add_child(box)
	fields[key] = box

func _check(parent: Node, key: String, caption: String, value: bool) -> CheckBox:
	var box := CheckBox.new()
	box.text = caption
	box.button_pressed = value
	box.toggled.connect(_edit)
	parent.add_child(box)
	fields[key] = box
	return box

# Keep the saved selection above matching results. Typing a filter alone must
# never silently reassign a door, location group or Escape Rope destination.
func _filter_choices(text: String, box: OptionButton, choices: Dictionary) -> void:
	var keep = box.get_item_metadata(box.selected)
	var query := text.strip_edges().to_lower()
	box.clear()
	box.add_item(choices[keep])
	box.set_item_metadata(0,keep)
	box.select(0)
	for key in choices:
		if key==keep: continue
		if query.begins_with("#") and rows.has(key):
			if query!="#"+str(rows[key].number) and query!="#"+key: continue
		elif query and not query in (str(key)+" "+choices[key]).to_lower(): continue
		box.add_item(choices[key])
		box.set_item_metadata(box.item_count-1,key)
		if box.item_count>Z.PAGE_SIZE: break

func _choice(key: String, caption: String, choices, selected) -> OptionButton:
	var box := OptionButton.new()
	box.fit_to_longest_item = false
	box.clip_text = true
	box.size_flags_horizontal = SIZE_EXPAND_FILL
	if not native and choices is Dictionary and choices.size()>Z.PAGE_SIZE and choices.has(selected):
		var filter := LineEdit.new()
		filter.placeholder_text = "Filter by group name" if key=="folder" else "Filter by map name, ID or #number"
		filter.clear_button_enabled = true
		filter.size_flags_horizontal = SIZE_EXPAND_FILL
		_row(form,"Search").add_child(filter)
		choice_search[key]=filter
		box.add_item(choices[selected])
		box.set_item_metadata(0,selected)
		box.select(0)
		filter.text_changed.connect(_filter_choices.bind(box,choices))
		_filter_choices("",box,choices)
		box.tooltip_text = "Current selection and up to 64 matches. Type to narrow the list."
	else:
		for index in choices:
			var k = index if choices is Dictionary else box.item_count
			box.add_item(choices[k])
			box.set_item_metadata(box.item_count-1,k)
			if k==selected: box.select(box.item_count-1)
	box.item_selected.connect(_edit)
	_row(form,caption).add_child(box)
	fields[key] = box
	return box

func _get_value(key: String):
	var field = fields[key]
	if field is OptionButton:
		return field.get_item_metadata(field.selected)
	if field is SpinBox: return int(field.value)
	if field is LineEdit: return field.text.strip_edges()
	return field.button_pressed

func _go(cmd: String, key: String) -> void:
	if dirty:
		info.text = "Save or revert first."
		return
	route.emit(cmd,key)

func _room_plan(id: String) -> Dictionary:
	var dims: Vector2i = rows[id].size
	if native: return Bake.read_plan(Context.root,id,dims,1)
	return doc.maps[id].get("rooms",{})

func _rooms() -> void:
	if dirty:
		info.text = "Save or revert the map settings first."
		return
	var size_in_tiles: Vector2i = rows[current].size
	if size_in_tiles.x<1 or size_in_tiles.y<1 or size_in_tiles.x>320 or size_in_tiles.y>320:
		info.text = "Select a map up to 8 × 8 regions."
		return
	var plan := _room_plan(current)
	var row: Dictionary
	if native:
		if not plan:
			info.text = "This room plan is invalid or the layout size has changed."
			return
		row = Z.Brush.make_map(rows[current].name,size_in_tiles.x,size_in_tiles.y,0,[])
		row.spawn = [-1,-1]
		for link in rows[current].doors:
			var pos = link.split(",")
			row.events.append({"kind":"warp","at":[int(pos[0])+.5,int(pos[1])+.5]})
	else:
		row = doc.maps[current]
		if not plan: plan = Z.Rooms.make(size_in_tiles,1)
	var editor := RoomEditor.new()
	add_child(editor)
	editor.open(row,plan,_apply_rooms,current if native else "")

func _apply_rooms(plan: Dictionary, compile: bool) -> String:
	var bake := Bake.new()
	if native:
		var issue := Bake.save_plan(Context.root,current,plan)
		if issue or not compile: return issue
		issue = bake.stage(Context.root,current,plan,rows[current].size)
		if issue: return issue
		_send("rooms",[current,rows[current].data[1],plan.get("base","-")],current)
		return ""
	var before: Dictionary = doc.maps[current]
	var candidate := before.duplicate(true)
	candidate.rooms = plan
	var assets: Dictionary = Context.read_table("adventure").standalone.assets.duplicate()
	var problem := bake.expand(candidate.duplicate(true),assets)
	if problem: return problem
	doc.maps[current] = candidate
	problem = doc.save()
	if problem:
		doc.maps[current] = before
		return problem
	_read_maps()
	info.text = "Room plan saved."
	return ""

func _tools() -> void:
	var links := _row(form)
	for pair in [["maps","Terrain & 3D"],["encounters","Wild encounters"],["events","Events"],["map_music","Music"],["tiles","Tilesets & objects"]]:
		_button(links,pair[1],_go.bind(pair[0],current))
	var room_tools := _row(form)
	_button(room_tools,"Rooms & caves…",_rooms)
	_button(room_tools,"Add linked floor…",_add_floor)
	if native:
		_hint("In Design map, press F3 for a 3D preview. Save and close the workshop to sync edits.")

func show_page(view: String, rebuild := true) -> void:
	if dirty:
		for key in tabs: tabs[key].set_pressed_no_signal(key==page)
		info.text = "Save or revert first."
		return
	page = view
	for key in tabs: tabs[key].set_pressed_no_signal(key==view)
	if rebuild: _tree()
	building = true
	atlas = null
	for item in form.get_children():
		form.remove_child(item)
		item.queue_free()
	fields.clear()
	choice_search.clear()
	pickers.clear()
	info.text = ""
	reset.disabled = true
	reset.visible = view!="zones"
	save_button.visible = view!="zones"
	scroll.scroll_vertical = 0
	var r: Dictionary = rows[current]
	heading.text = _title(current)+"    ·    %d × %d tiles"%[r.size.x,r.size.y]
	match page:
		"zones":
			_section("Location")
			_hint((r.group if r.group else r.name)+"   ·   "+("Indoor" if r.indoor else "Outdoor")+"   ·   "+str(r.doors.size())+" exits")
			if native:
				_hint("Map layout "+r.matrix+"   ·   Environment "+r.area+"   ·   World map group "+r.data[3])
			else:
				_hint("%d events   ·   %d wild encounter entries   ·   %s"%[doc.maps[current].events.size(),doc.maps[current].get("encounters",[]).size(),Evo.WEATHER[r.weather]])
			_tools()
			_section("Connected maps")
			_doors(r)
		"properties":
			save_button.text = "Save properties"
			_properties(r)
		"connections":
			save_button.text = "Connect both ways"
			_connections(r)
		"atlas":
			save_button.text = "Save pin"
			_atlas(r)
		"new_map":
			save_button.text = "Create map"
			_new(r)
	building = false
	changed_view.emit(page,current)

func _group(r: Dictionary) -> void:
	var cell := _text("group","Location group",r.group)
	cell.placeholder_text = "Enter a name to group interiors with their town"
	var choices := {"":"Choose an existing group…"}
	for g in _locations: choices[g] = g
	var box := _choice("folder","",choices,"")
	box.item_selected.connect(func(i): cell.text = box.get_item_metadata(i))

func _pin(r: Dictionary) -> void:
	var line := _row(form,"World map pin (%)")
	_spin(line,"x","X",r.x,100)
	_spin(line,"y","Y",r.y,100)
	if native:
		_hint("Pins and folders organize the editor. AreaNav uses the game's town map group.")

func _donors(index: int, selected: int) -> Dictionary:
	var options := {}
	for id in rows:
		var n := int(rows[id].data[index])
		if not options.has(n) or id==current: options[n] = _title(id)+"  ·  "+str(n)
	if not options.has(selected): options[selected] = "Keep "+str(selected)
	return options

func _maps(except := "") -> Dictionary:
	var choices := {}
	for id in rows:
		if id!=except: choices[id] = _title(id)
	return choices

func _show_pacing(enabled: bool) -> void:
	fields.rate.get_parent().visible = not enabled
	for k in ["grass_curve","cave_curve","surf_curve","horde_rate"]:
		fields[k].get_parent().visible = enabled

func _properties(r: Dictionary) -> void:
	_tools()
	_section("Location")
	_text("name","Location name",r.name)
	_group(r)
	_check(_row(form),"indoor","Indoor",r.indoor)
	_pin(r)
	if native:
		_choice("town","Town map group",_donors(3,int(r.data[3])),int(r.data[3]))
	_section("Environment")
	var weather: Array = WEATHER.duplicate() if native else Evo.WEATHER.duplicate()
	while weather.size()<=r.weather and weather.size()<32:
		weather.append("Original setting "+str(weather.size()))
	_choice("weather","Weather",weather,int(r.weather))
	if native:
		var sources := {"-1":"Keep current settings"}
		sources.merge(_maps(current))
		_choice("light","Lighting from",sources,"-1")
		_choice("camera","Camera from",sources,"-1")
		_choice("battle","Battle scene like",_donors(5,int(r.data[5])),int(r.data[5]))
		_choice("transition","Transition like",_donors(13,int(r.data[13])),int(r.data[13]))
		_hint("Indoor hides the sky. Lighting copies the selected environment to this map only.")
	else:
		_choice("light","Lighting",Z.LIGHT,int(r.light))
		_choice("camera","Camera",Z.CAMERA,int(r.camera))
		_choice("battle","Battle background",Z.BATTLE,int(r.battle))
	_choice("landmark","Evolution landmark",Evo.LANDMARKS,int(r.landmark))
	if native:
		_hint("A landmark tag organizes your project. To use a built-in evolution site, connect a door to its original area. The game's evolution checks stay in place.")
		var links := _row(form)
		for key in ["82","139","128"]:
			if rows.has(key) and key!=current:
				_button(links,"Link to "+_title(key),_landmark_link.bind(key))
	else:
		_section("Wild encounters")
		var adaptive := _check(_row(form),"adaptive","Raise the encounter chance with each step",r.adaptive)
		_spin(_row(form,"Fixed chance"),"rate","% per wild step",r.rate,100)
		_choice("grass_curve","Tall grass",Z.CURVES,int(r.grass_curve))
		_choice("cave_curve","Cave floor",Z.CURVES,int(r.cave_curve))
		_choice("surf_curve","Open water",Z.CURVES,int(r.surf_curve))
		_spin(_row(form,"Horde chance"),"horde_rate","% of mixed land encounters",r.horde_rate,100)
		adaptive.toggled.connect(_show_pacing)
		_show_pacing(r.adaptive)
		_hint("Step-based odds start at 1% before movement and ability effects. Safe steps apply after battle. Rods use separate bite rolls.")
	_section("Travel")
	var permissions := _row(form)
	for k in ["cycle","run","surf","fly","escape"]:
		_check(permissions,k,{"cycle":"Bicycle","run":"Run","surf":"Surf","fly":"Fly from","escape":"Escape Rope"}[k],r[k])
	if native:
		_hint("Surf changes existing water collision. Reapply after painting water. Original story and item requirements still apply.")
	else:
		_check(_row(form),"landing","Allow Fly here after a visit",r.landing)
		var exits := {"":"Starting map"}
		exits.merge(_maps())
		_choice("return_map","Escape Rope goes to",exits,r.return_map)
	_section("Arrival and departure")
	if native:
		_hint("Add a doorway message or interactive sign in Map Connections. For more complex events, open Events.")
		_button(form,"Edit doorway events",show_page.bind("connections"))
	else:
		for k in ["entry","exit"]:
			_choice(k,"On arrival" if k=="entry" else "On departure",Z.ACTION,int(r[k]))
			_text(k+"_text","Message",r[k+"_text"],240)
		lua_map = {"lua":doc.maps[current].get("lua","")}
		form.add_child(LuaEditor.button(lua_map,"maps",_edit))

func _landmark_link(key: String) -> void:
	if not dirty: destination_hint = key
	show_page("connections")

func _doors(r: Dictionary) -> void:
	if r.doors.is_empty(): _hint("No doors yet. Use Map Connections to link two maps.")
	for link in r.doors:
		var parts = link.split(",")
		if parts.size()<3: continue
		var line := _row(form)
		_label(line,"(%s, %s)  →  "%[parts[0],parts[1]])
		if rows.has(parts[2]):
			_button(line,_title(parts[2]),_follow.bind(parts[2]))
		else:
			_label(line,"Special destination "+parts[2])

func _follow(id: String) -> void:
	if dirty:
		info.text = "Save or revert first."
		return
	current = id
	search.clear()
	show_page(page)

func _coords(target: String, creating: bool) -> void:
	_hint("Count tiles from zero at the top left. Leave the tile immediately south of each door free.")
	for k in ["a","b"]:
		var line := _row(form,"This door" if k=="a" else "Other door")
		var dims := Vector2i(40,40) if not target else Vector2i(rows[target].size)
		if k=="a": dims = rows[current].size
		_spin(line,k+"x","X",dims.x/2,1819 if native else 255)
		_spin(line,k+"y","Y",maxi(0,dims.y/2-2),1819 if native else 255)
		if native and not creating: _spin(line,k+"z","Height",0,32767,-32768)

	_hint("Click the left and right plans to choose the doors. Green areas are open terrain, cyan dots are existing doors and gold marks your selections.")
	var group := _row(form)
	for k in ["a","b"]:
		var picker := TilePicker.new()
		group.add_child(picker)
		picker.setup(fields[k+"x"],fields[k+"y"])
		pickers[k] = picker
	pickers.a.show_map(rows[current],{} if native else doc.maps[current],true)
	if creating:
		fields.width.value_changed.connect(_destination)
		fields.height.value_changed.connect(_destination)
	else:
		fields.target.item_selected.connect(_destination)
	_destination()

func _destination(_arg = null) -> void:
	if fields.has("target"):
		var key: String = _get_value("target")
		pickers.b.show_map(rows[key],{} if native else doc.maps[key],true)
	else:
		var dims := Vector2i(_get_value("width"),_get_value("height"))*(40 if native else 1)
		pickers.b.show_map({"size":dims,"doors":[]},{},true)

func _new(r: Dictionary) -> void:
	if native:
		_hint("Use the selected map as a template. Each region is 40 × 40 tiles. The workshop assigns the zone, layout, text and game resources.")
	else:
		_hint("Start with a blank map. Your project assigns the map and door IDs automatically.")
	_text("name","New map name","")
	var line := _row(form,"Regions" if native else "Tiles")
	for k in ["width","height"]:
		_spin(line,k,k.capitalize(),1 if native else 40,8 if native else 256,1 if native else 4)
	_choice("environment","Environment",Z.Rooms.MODES,0)
	if not native:
		_group({"group":r.group if r.group else r.name})
	var link := _check(_row(form),"link","Add a two-way door from the selected map",false)
	var start := form.get_child_count()
	_coords("",true)
	for i in range(start,form.get_child_count()):
		var item := form.get_child(i)
		item.hide()
		link.toggled.connect(item.set_visible)

func _unlinked(id: String, value: Dictionary, direction: String) -> Array:
	var exits := {}
	for door in rows[id].doors:
		var fields_at = door.split(",")
		exits[Vector2i(int(fields_at[0]),int(fields_at[1]))] = true
	var points := []
	for p in Z.Rooms.stairs(value):
		if Z.Rooms.tile(value,p)!=direction or exits.has(p): continue
		var below: Vector2i = p+Vector2i.DOWN
		if Z.Rooms.inside(value,below) and not Z.Rooms.solid(value,below) and not exits.has(below):
			points.append(p)
	return points

func _add_floor() -> void:
	if dirty:
		info.text = "Save or revert first."
		return
	var plan := _room_plan(current)
	if plan:
		for direction in ["u","v"]:
			var points := _unlinked(current,plan,direction)
			if not points: continue
			var p: Vector2i = points[0]
			var dims: Vector2i = rows[current].size
			show_page("new_map")
			fields.environment.select(int(plan.mode))
			fields.name.text = rows[current].name.left(50)+(" Upper" if direction=="u" else " Lower")
			fields.width.value = dims.x/40 if native else dims.x
			fields.height.value = dims.y/40 if native else dims.y
			fields.link.button_pressed = true
			for k in ["a","b"]:
				fields[k+"x"].value = p.x
				fields[k+"y"].value = p.y
			_edit()
			info.text = "Stairs at %s. Rename the new floor as needed. Create map adds the return stairs and both exits."%p
			return
	info.text = "Paint an unused staircase with a clear tile below it, then save the plan."

func _return_stair() -> String:
	if not _get_value("link") or not _get_value("environment"): return ""
	var plan := _room_plan(current)
	if not plan: return ""
	var code := Z.Rooms.tile(plan,Vector2i(_get_value("ax"),_get_value("ay")))
	return {"u":"v","v":"u"}.get(code,"")

func _match_stairs() -> void:
	var other: String = _get_value("target")
	var first := _room_plan(current)
	var second := _room_plan(other)
	if first and second:
		for pair in [["u","v"],["v","u"]]:
			var a := _unlinked(current,first,pair[0])
			var b := _unlinked(other,second,pair[1])
			if a and b:
				for key in ["a","b"]:
					var p: Vector2i = a[0] if key=="a" else b[0]
					fields[key+"x"].value = p.x
					fields[key+"y"].value = p.y
					if native: fields[key+"z"].value = 0
				info.text = "Matched stairs at %s and %s. Check the selection and connect both ways."%[a[0],b[0]]
				return
	info.text = "Paint an up stair on one floor and a down stair on the other. Keep the next tile south clear."

func _connections(r: Dictionary) -> void:
	if rows.size()>1:
		_section("Link two doors")
		var choices := _maps(current)
		var target: String = destination_hint if choices.has(destination_hint) else choices.keys()[0]
		destination_hint = ""
		_choice("target","Destination",choices,target)
		_coords(target,false)
		_button(_row(form),"Match unlinked stairs",_match_stairs)
		_hint("Choose a floor as the destination. Match up and down stairs, then save both directions together.")
	else:
		save_button.hide()
		_hint("Create another map to connect it here.")
	if native and (card_editor or r.doors.size()):
		_section("Native message event")
		var doors := {}
		for d in r.doors:
			var a = d.split(",")
			doors[doors.size()] = "(%s, %s)   →   "%[a[0],a[1]]+_title(a[2])
		if card_editor: doors[-1] = "Interactive sign at custom tile"
		_choice("door","Event",doors,0 if r.doors.size() else -1)
		_choice("side","Doorway tile",["Approach from inside","Arrival tile","Custom nearby tile"],0)
		var parts = r.doors[0].split(",") if r.doors.size() else ["0","0"]
		var line := _row(form,"Custom tile")
		_spin(line,"tx","X",int(parts[0]),1819)
		_spin(line,"ty","Y",int(parts[1])+2,1819)
		_text("message","Message or input","",240)
		if card_editor:
			template_button = _button(form,"Lua template…",_edit_template)
			fields.door.item_selected.disconnect(_edit)
			fields.door.item_selected.connect(_refresh_template)
			_refresh_template()
			_hint("Templates are saved per door or per map for signs. Add message runs Lua once and writes a native 3DS event. Use Events to change a compiled event.")
		_hint("Doorway messages fire when stepping onto a nearby tile. An interactive sign uses the custom tile and has no visible model.")
		_button(form,"Add message",_trigger)
	_section("Existing doors")
	_doors(r)

func _template_key() -> String:
	return current+"/"+str(_get_value("door"))

func _template_source() -> String:
	return card_editor.plan.get("lua_templates",{}).get(_template_key(),"") if card_editor else ""

func _refresh_template(_i := 0) -> void:
	fields.side.disabled = _get_value("door")==-1
	template_button.text = "Edit Lua template…  •" if _template_source() else "Add Lua template…"

func _edit_template() -> void:
	var popup := LuaEditor.new()
	var key := _template_key()
	popup.open(self,"door",[{"name":"Message","enabled":true,"code":_template_source()}],func(scripts: Array) -> String:
		var code: String = scripts[0].code
		var before: Dictionary = card_editor.plan.duplicate(true)
		if not card_editor.plan.has("lua_templates"): card_editor.plan.lua_templates = {}
		if code.strip_edges(): card_editor.plan.lua_templates[key] = code
		else: card_editor.plan.lua_templates.erase(key)
		if card_editor.plan.lua_templates.is_empty(): card_editor.plan.erase("lua_templates")
		if not card_editor._save():
			card_editor.plan = before
			return card_editor.status.text
		_refresh_template()
		info.text = "Lua template saved. Add message to compile a native event."
		return ""
	)

func _trigger() -> void:
	var door := int(_get_value("door"))
	var x := int(_get_value("tx"))
	var y := int(_get_value("ty"))
	var side := int(_get_value("side"))
	if door>=0 and side!=2:
		var parts = rows[current].doors[door].split(",")
		x = int(parts[0])
		y = int(parts[1])+2-side
	var message: String = _get_value("message")
	var code := _template_source()
	if code:
		var program := preload("lua_program.gd").new()
		message = program.template_message(card_editor.plan,code,{"map":int(current),"index":door,"x":x,"y":y,"message":message})
		if program.error:
			info.text = program.error
			return
	if not message:
		info.text = "Enter a message."
		return
	_send("zone-sign" if door<0 else "zone-trigger",[current,rows[current].data[1],door,x,y,Marshalls.utf8_to_base64(message)],current)

func _atlas(r: Dictionary) -> void:
	_pin(r)
	if not native and rows.size()>Z.PAGE_SIZE:
		_hint("World Map page %d of %d. Each page shows up to 64 maps in game order. Search across pages to find another map." % [1+(r.number-1)/Z.PAGE_SIZE,(rows.size()+Z.PAGE_SIZE-1)/Z.PAGE_SIZE])
	_hint("Click to place this map. Lines show doors to other maps. Use the list to switch maps.")
	atlas = Control.new()
	atlas.custom_minimum_size.y = 299
	atlas.mouse_default_cursor_shape = CURSOR_CROSS
	atlas.draw.connect(_draw_atlas)
	atlas.gui_input.connect(_pin_input)
	form.add_child(atlas)

func _pin_input(e: InputEvent) -> void:
	if e is InputEventMouseButton and e.button_index==MOUSE_BUTTON_LEFT and e.pressed:
		var xy: Vector2 = (e.position-Vector2(16,16))/(atlas.size-Vector2(32,32))*100.0
		fields.x.value = roundi(xy.x)
		fields.y.value = roundi(xy.y)

func _pos(id: String) -> Vector2:
	var point := Vector2(_get_value("x"),_get_value("y")) if id==current else Vector2(rows[id].x,rows[id].y)
	return Vector2(16,16)+(atlas.size-Vector2(32,32))*point/100.0

func _on_sheet(id: String) -> bool:
	return native or (rows[id].number-1)/Z.PAGE_SIZE==(rows[current].number-1)/Z.PAGE_SIZE

func _draw_atlas() -> void:
	var face := Nav.ConsoleArt.surface(Color("f7fcff"),9,Color("afcddd"))
	atlas.draw_style_box(face,Rect2(Vector2.ZERO,atlas.size))
	for i in range(1,10):
		var q := atlas.size*i/10.0
		atlas.draw_line(Vector2(q.x,1),Vector2(q.x,atlas.size.y-1),Color("d1e6f4"))
		atlas.draw_line(Vector2(1,q.y),Vector2(atlas.size.x-1,q.y),Color("d1e6f4"))
	var p := _pos(current)
	var visible_ids := []
	for id in rows:
		if _on_sheet(id):
			visible_ids.append(id)
	for d in rows[current].doors:
		var key = d.split(",")[2]
		if rows.has(key) and _on_sheet(key):
			atlas.draw_line(p,_pos(key),Color("f4bd78"),4,true)
			atlas.draw_line(p,_pos(key),Color("dc7825"),1.5,true)
	var blocked := []
	for id in visible_ids:
		var anchor := _pos(id)
		atlas.draw_circle(anchor,7,Color.WHITE,true,-1,true)
		atlas.draw_circle(anchor,5,Nav.MUTED if rows[id].indoor else Nav.ACCENT,true,-1,true)
		if visible_ids.size()<=24:
			blocked.append(Rect2(anchor-Vector2(10,10),Vector2(20,20)))
	atlas.draw_circle(p,12,Color.WHITE,true,-1,true)
	atlas.draw_circle(p,10,Color("e78129"),true,-1,true)
	atlas.draw_circle(p,5,Color.WHITE,true,-1,true)
	# Keep the selected pin readable on dense map sheets.
	_pin_label(current,blocked)
	if visible_ids.size()<=24:
		for id in visible_ids:
			if id!=current: _pin_label(id,blocked)

func _pin_label(id: String, blocked: Array) -> void:
	var focus := id==current
	var font := Nav.ConsoleArt.BOLD
	var label := _title(id)
	var size_px := 15 if focus else 14
	var width := minf(atlas.size.x-12,font.get_string_size(label,HORIZONTAL_ALIGNMENT_LEFT,-1,size_px).x+18)
	var pin := _pos(id)
	var x := clampf(pin.x-width*0.5,5,atlas.size.x-width-5)
	for y in [pin.y-41,pin.y+15]:
		if y<3 or y+26>atlas.size.y-3: continue
		var box := Rect2(x,y,width,26)
		var free_space := true
		if not focus:
			for r in blocked:
				if box.grow(2).intersects(r):
					free_space = false
					break
		if not free_space: continue
		var background := Color("b9f5e6") if focus else Color("fffffffa")
		var edge := Color("3dbead") if focus else Color("bcd4e6")
		atlas.draw_style_box(Nav.ConsoleArt.surface(background,7,edge),box)
		atlas.draw_string(font,box.position+Vector2(9,18),label,HORIZONTAL_ALIGNMENT_LEFT,width-18,size_px,Nav.TEXT)
		blocked.append(box)
		break

func _send(op: String, args: Array, focus: String) -> void:
	var strings := []
	for v in args: strings.append(str(v))
	dirty = false
	job.emit(op,strings,focus,"properties" if op=="new" else page)

func _native_save() -> void:
	var r: Dictionary = rows[current]
	var a: PackedStringArray = r.data
	if page=="connections":
		if fields.has("message") and _get_value("message"):
			info.text = "Use Add message or clear the message before linking doors."
			return
		var args := [current,a[1],_get_value("target")]
		for key in ["ax","ay","az","bx","by","bz"]: args.append(_get_value(key))
		_send("zone-connect",args,current)
	elif page=="new_map":
		var args := [current,_get_value("name"),_get_value("width"),_get_value("height")]
		if _get_value("link"):
			for key in ["ax","ay","bx","by"]: args.append(_get_value(key))
		if _get_value("environment"):
			var stair := _return_stair()
			args.append(str(_get_value("environment"))+(":"+stair if stair else ""))
		_send("new",args,str(rows.size()))
	else:
		var v := r.duplicate()
		v.merge({"town":a[3],"battle":a[5],"transition":a[13],"camera":-1,"light":-1})
		for k in fields: v[k] = _get_value(k)
		_send("zone-set",[current,a[1],Marshalls.utf8_to_base64(v.name),Marshalls.utf8_to_base64(v.group) if v.group else "-",
			v.x,v.y,int(v.indoor),v.weather,v.battle,int(v.cycle),int(v.fly),int(v.escape),int(v.run),v.town,v.camera,v.light,int(v.surf),v.landmark,v.transition],current)

func save() -> void:
	if not save_button.visible: return
	if fields.has("name") and not _get_value("name"):
		info.text = "Enter a location name."
		return
	if native:
		_native_save()
		return
	var next := current
	var before: Dictionary = doc.maps.duplicate()
	doc.maps[current] = before[current].duplicate(true)
	if page=="connections":
		var other: String = _get_value("target")
		doc.maps[other] = before[other].duplicate(true)
	var err := ""
	if page in ["properties","atlas"]:
		var row: Dictionary = doc.maps[current]
		row.world = Z.properties(row,doc.maps.keys().find(current))
		for k in fields:
			if k in Z.DEFAULT: row.world[k] = _get_value(k)
			if k in ["name","landmark","weather"]: row[k] = _get_value(k)
		if page=="properties":
			if lua_map.get("lua",""): row.lua = lua_map.lua
			else: row.erase("lua")
		err = Z.validate(row.world,doc.maps)
	else:
		var target := ""
		if page=="new_map":
			target = Z.create(doc.maps,_get_value("name"),_get_value("width"),_get_value("height"),_get_value("group"),false,_get_value("environment"))
			if not target: err = "This project has reached the 4,096 map limit." if doc.maps.size()>=Z.MAX_MAPS else "Choose a valid map name and size."
			else:
				next = target
				var stair := _return_stair()
				if stair:
					var at := Vector2i(_get_value("bx"),_get_value("by"))
					err = Z.Rooms.landing(doc.maps[target].rooms,at,stair)
					doc.maps[target].spawn = [at.x+.5,at.y+1.5]
		else: target = _get_value("target")
		if not err and (page=="connections" or _get_value("link")):
			err = Z.connect_pair(doc.maps,current,Vector2i(_get_value("ax"),_get_value("ay")),target,Vector2i(_get_value("bx"),_get_value("by")))
	if not err: err = doc.save()
	if err:
		doc.maps = before
		info.text = err
		return
	dirty = false
	current = next
	_read_maps()
	search.clear()
	show_page("properties" if page=="new_map" else page)
	info.text = "Saved to project."
