extends Control
## A single focusable grid keeps the row and column names visible even for 64 types.
signal selected(attack: String, defense: String)
signal changed
const Battle = preload("battle_data.gd")
const LEFT := 148
const TOP := 32
const ROW := 26
const COL := 58
const MARKS := ["0×","½×","1×","2×"]
const COLORS := [Color("fbe3ed"),Color("fff0cd"),Color("f8fcff"),Color("b7f1e3")]
const INKS := [Color("9d2151"),Color("854b08"),Color("587188"),Color("005749")]
const FOCUS := Color("00776e")
var book := {}
var ids := []
var cell := Vector2i.ZERO
var scroller: ScrollContainer

func _ready() -> void:
	ids = book.types.keys()
	custom_minimum_size = Vector2(LEFT+COL*ids.size(),TOP+ROW*ids.size())
	focus_mode = FOCUS_ALL
	mouse_default_cursor_shape = CURSOR_POINTING_HAND
	scroller = get_parent()
	scroller.resized.connect(queue_redraw)
	queue_redraw.call_deferred()
	scroller.get_h_scroll_bar().value_changed.connect(func(_v): queue_redraw())
	scroller.get_v_scroll_bar().value_changed.connect(func(_v): queue_redraw())

func multiplier(pos: Vector2i) -> float:
	return book.chart[ids[pos.y]].get(ids[pos.x],1.0)

func set_multiplier(value: float) -> void:
	if value not in Battle.MULTIPLIERS or value==multiplier(cell): return
	var row: Dictionary = book.chart[ids[cell.y]]
	if value==1:
		row.erase(ids[cell.x])
	else:
		row[ids[cell.x]] = value
	changed.emit()
	queue_redraw()

func select(attack: String, defense: String) -> void:
	cell = Vector2i(ids.find(defense),ids.find(attack))
	var right := LEFT+(cell.x+1)*COL
	var bottom := TOP+(cell.y+1)*ROW
	scroller.scroll_horizontal = clampi(scroller.scroll_horizontal,right-int(scroller.size.x)+18,cell.x*COL)
	scroller.scroll_vertical = clampi(scroller.scroll_vertical,bottom-int(scroller.size.y)+18,cell.y*ROW)
	selected.emit(attack,defense)
	queue_redraw()

func _cell_at(point: Vector2) -> Vector2i:
	if point.x<LEFT+scroller.scroll_horizontal or point.y<TOP+scroller.scroll_vertical:
		return Vector2i(-1,-1)
	return Vector2i(int(point.x-LEFT)/COL,int(point.y-TOP)/ROW)

func _get_tooltip(point: Vector2) -> String:
	var pos := _cell_at(point)
	if pos.x<0 or pos.x>=ids.size() or pos.y>=ids.size(): return ""
	return "%s → %s    %s" % [book.types[ids[pos.y]].name,book.types[ids[pos.x]].name,MARKS[Battle.MULTIPLIERS.find(multiplier(pos))]]

func _gui_input(event: InputEvent) -> void:
	var pos := cell
	var cycle := false
	if event is InputEventMouseButton and event.pressed and event.button_index==MOUSE_BUTTON_LEFT:
		pos = _cell_at(event.position)
		if pos.x<0 or pos.x>=ids.size() or pos.y>=ids.size(): return
		grab_focus()
		cycle = event.double_click
	elif event is InputEventKey and event.pressed:
		match event.keycode:
			KEY_UP: pos.y -= 1
			KEY_DOWN: pos.y += 1
			KEY_LEFT: pos.x -= 1
			KEY_RIGHT: pos.x += 1
			KEY_SPACE,KEY_ENTER: cycle = true
			_: return
		pos = pos.clampi(0,ids.size()-1)
	else: return
	accept_event()
	select(ids[pos.y],ids[pos.x])
	if cycle:
		set_multiplier(Battle.MULTIPLIERS[(Battle.MULTIPLIERS.find(multiplier(cell))+1)%4])

func _draw() -> void:
	var font := get_theme_default_font()
	var x0 := scroller.scroll_horizontal
	var y0 := scroller.scroll_vertical
	var columns := range(x0/COL,mini(ids.size(),1+int(x0+scroller.size.x-LEFT)/COL))
	var rows := range(y0/ROW,mini(ids.size(),1+int(y0+scroller.size.y-TOP)/ROW))
	for y in rows:
		for x in columns:
			var pos := Vector2i(x,y)
			var index := Battle.MULTIPLIERS.find(multiplier(pos))
			var box := Rect2(LEFT+x*COL,TOP+y*ROW,COL-1,ROW-1)
			draw_rect(box,COLORS[index])
			if pos==cell: draw_rect(box,FOCUS,false,2)
			draw_string(font,box.position+Vector2(0,18),MARKS[index],HORIZONTAL_ALIGNMENT_CENTER,COL,15,INKS[index])
	var bg := Color("dcebf7")
	draw_rect(Rect2(x0,y0,LEFT,scroller.size.y),bg)
	for y in rows:
		draw_string(font,Vector2(x0+8,TOP+y*ROW+18),book.types[ids[y]].name,HORIZONTAL_ALIGNMENT_LEFT,LEFT-14,15,FOCUS if cell.y==y else Color("193953"))
	draw_rect(Rect2(x0,y0,scroller.size.x,TOP),bg)
	for x in columns:
		var name_text: String = book.types[ids[x]].name
		if name_text.length()>7: name_text = name_text.left(6)+"…"
		draw_string(font,Vector2(LEFT+x*COL,y0+21),name_text,HORIZONTAL_ALIGNMENT_CENTER,COL-1,13,FOCUS if cell.x==x else Color("193953"))
	draw_rect(Rect2(x0,y0,LEFT,TOP),bg)
	draw_string(font,Vector2(x0+8,y0+21),"Atk ↓    Def →",HORIZONTAL_ALIGNMENT_LEFT,LEFT-10,14,FOCUS)
