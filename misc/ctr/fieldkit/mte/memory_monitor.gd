extends Window
## This window reads the compiler's measured byte counts for the saved project.
const Nav = preload("navigation.gd")
const Large = preload("large_cia.gd")
const WARN := Color("935212")
const OVER := Color("b72a42")
const DIM := Color("4c6278")
var report: Dictionary
var maps: Tree
var tabs := TabContainer.new()

static func _bytes(n: int) -> String:
	if n<1024: return str(n)+" B"
	if n<1048576: return "%.1f KiB" % (n/1024.0)
	if n<1073741824: return "%.2f MiB" % (n/1048576.0)
	return "%.2f GiB" % (n/1073741824.0)

func _text(parent: Control, value: String, size: int, tint: Color = Nav.TEXT) -> Label:
	var label := Label.new()
	label.text = value
	label.add_theme_color_override("font_color",tint)
	label.add_theme_font_size_override("font_size",size)
	parent.add_child(label)
	return label

func _table(parent: Control, headings: Array) -> Tree:
	var t := Tree.new()
	t.columns = headings.size()
	t.hide_root = true
	t.column_titles_visible = true
	t.select_mode = Tree.SELECT_ROW
	t.allow_reselect = true
	t.set_column_expand_ratio(0,2)
	t.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	t.size_flags_vertical = Control.SIZE_EXPAND_FILL
	for i in headings.size():
		t.set_column_title(i,headings[i])
		t.set_column_title_alignment(i,HORIZONTAL_ALIGNMENT_LEFT if not i else HORIZONTAL_ALIGNMENT_RIGHT)
	t.add_theme_stylebox_override("panel",Nav.box(Nav.INK,5,8))
	t.add_theme_color_override("font_color",Nav.TEXT)
	t.add_theme_font_size_override("font_size",14)
	t.add_theme_constant_override("v_separation",8)
	t.create_item()
	parent.add_child(t)
	return t

func _row(table: Tree, label: String, values: Array, tint: Color = Nav.TEXT) -> void:
	var item := table.create_item(table.get_root())
	item.set_text(0,label)
	item.set_custom_color(0,tint)
	for i in values.size():
		var n = values[i]
		item.set_text(i+1,_bytes(n) if n is int else str(n))
		if n is int: item.set_tooltip_text(i+1,str(n)+" bytes")
		item.set_custom_color(i+1,tint)
		item.set_text_alignment(i+1,HORIZONTAL_ALIGNMENT_RIGHT)

func _page(caption: String, note: String) -> VBoxContainer:
	var page := VBoxContainer.new()
	page.name = caption
	page.add_theme_constant_override("separation",10)
	tabs.add_child(page)
	var help := _text(page,note,14,Nav.MUTED)
	help.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	return page

func present(parent: Node, usage: Dictionary) -> void:
	report = usage
	title = "Memory Usage Monitor"
	name = "MemoryMonitor"
	exclusive = true
	transient = true
	min_size = Vector2i(880,540)
	close_requested.connect(queue_free)
	wrap_controls = false
	parent.add_child(self)
	var panel := PanelContainer.new()
	add_child(panel)
	panel.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var style := Nav.box(Nav.INK,0,22)
	style.content_margin_top = 16
	style.content_margin_bottom = 16
	panel.add_theme_stylebox_override("panel",style)
	var box := VBoxContainer.new()
	panel.add_child(box)
	box.add_theme_constant_override("separation",10)
	var heading := HBoxContainer.new()
	box.add_child(heading)
	_text(heading,"Resident world",23).size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var fraction: float = float(usage.bytes)/usage.limit
	var tint := OVER if fraction>1.0 else (WARN if fraction>=0.85 else Nav.ACCENT)
	var used := _text(heading,"%s  /  20 MiB     ·     %.2f%%" % [_bytes(usage.bytes),fraction*100],20,tint)
	used.tooltip_text = str(usage.bytes)+" bytes compiled"
	var bar := ProgressBar.new()
	bar.custom_minimum_size.y = 10
	bar.show_percentage = false
	bar.add_theme_stylebox_override("background",Nav.box(Color("d5e3ee"),5))
	bar.add_theme_stylebox_override("fill",Nav.box(tint,5))
	bar.max_value = usage.limit
	bar.value = usage.bytes
	box.add_child(bar)
	var room: int = usage.limit-usage.bytes
	var areas := "1 map" if usage.maps.size()==1 else "%d maps" % usage.maps.size()
	var summary := "%s %s    ·    %s    ·    Largest map cache %s" % [_bytes(absi(room)),"free" if room>=0 else "over budget",areas,_bytes(usage.peak)]
	_text(box,summary,15,Nav.MUTED)
	tabs.size_flags_vertical = Control.SIZE_EXPAND_FILL
	tabs.add_theme_stylebox_override("panel",Nav.box(Nav.SURFACE,6,12))
	box.add_child(tabs)
	var overview := _page("Overview","Resident data stays in memory. Streamed data loads on demand and uses separate caches. Hover over a size to see exact bytes.")
	var split := HBoxContainer.new()
	split.size_flags_vertical = Control.SIZE_EXPAND_FILL
	split.add_theme_constant_override("separation",12)
	overview.add_child(split)
	var resident := _table(split,["Resident data","Size"])
	for key in usage.resident:
		_row(resident,key,[usage.resident[key]])
	_row(resident,"Total",[usage.bytes],Nav.ACCENT)
	var assets := _table(split,["Streamed data","Size"])
	for row in [["Map pages",usage.pages],["Scenery and effects",usage.scenery],["Player and NPC art",usage.actors],["Trainer actions and weights",usage.motion],["Partners and poses",usage.partners],["Title artwork",usage.title]]:
		_row(assets,row[0],[row[1]])
	_row(assets,"Total before audio",[usage.data],Nav.ACCENT)
	var by_map := _page("Maps","Cache includes decoded events for this map and up to two linked pages. Art is the compiled size for this map. Textures and skin weights show active field usage. Battle partners can add up to %s of textures and %d triangles. The combined limit is 100,000 triangles." % [_bytes(usage.textures),usage.triangles])
	maps = _table(by_map,["Area","Page","Cache","Art","Textures","Weights","Triangles"])
	var sorted: Array = usage.maps.duplicate()
	sorted.sort_custom(func(a,b): return a.cache>b.cache)
	for m in sorted:
		_row(maps,"#%d  %s" % [m.number,m.name],[m.page,m.cache,m.art,m.tex,m.weights,str(m.tri)],OVER if m.tri+usage.triangles>100000 else Nav.TEXT)
	var storage := _page("Build sizes","Both modes stream the same maps, actors and partners. Estimates exclude the program, icon, archive headers and alignment. Audio sizes use the assigned tracks and edits.")
	var sizes := _table(storage,["Compiled payload","Standard CIA","Large CIA"])
	_row(sizes,"Resident world",[usage.bytes,usage.bytes])
	_row(sizes,"Assets before audio",[usage.data,usage.data])
	_row(sizes,"Assigned sound (IMA / PCM)",[usage.ima,usage.pcm])
	_row(sizes,"Streamed total",[usage.data+usage.ima,usage.data+usage.pcm])
	_row(sizes,"Total payload",[usage.bytes+usage.data+usage.ima,usage.bytes+usage.data+usage.pcm],Nav.ACCENT)
	_row(sizes,"Stream limit",[Large.INLINE_LIMIT,Large.LIMIT])
	_text(storage,"The standard build also has a 1 GiB limit on compressed audio. The large build stores 16-bit PCM.",14,DIM)
	var feedback := "Compiled from the saved project. Cache and texture sizes are separate from the 20 MiB limit."
	if not usage.warnings.is_empty(): feedback = usage.warnings[0]
	elif usage.ima>(1<<30) or usage.data+usage.ima>Large.INLINE_LIMIT: feedback = "Use Build large .cia to fit the assigned assets and audio."
	var foot := HBoxContainer.new()
	box.add_child(foot)
	var label := _text(foot,feedback,14,WARN if not usage.warnings.is_empty() or feedback.begins_with("Use ") else Nav.MUTED)
	label.tooltip_text = "\n".join(usage.warnings)
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var close := Button.new()
	close.text = "Close"
	close.custom_minimum_size.x = 100
	close.pressed.connect(queue_free)
	foot.add_child(close)
	popup_centered(Vector2i(1000,604))
	close.grab_focus()

func _unhandled_key_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"): queue_free()
