extends Control
## Tile picker for both halves of a connection. The workshop sends a cropped
## bit mask, so an exterior can share a large matrix with other locations.
const Scenery = preload("res://addons/map_painter/scenery.gd")
const Brush = preload("res://addons/map_painter/brush.gd")
const OPEN := Color("99d3b6")
const CLOSED := Color("477675")
const DOOR := Color("244799")
var origin := Vector2i.ZERO
var grid := Vector2i.ZERO
var texture: ImageTexture
var horizontal: SpinBox
var vertical: SpinBox
var exits := []

func setup(x: SpinBox, y: SpinBox) -> void:
	horizontal = x
	vertical = y
	custom_minimum_size = Vector2(166,198)
	size_flags_horizontal = SIZE_EXPAND_FILL
	mouse_default_cursor_shape = CURSOR_CROSS
	texture_filter = TEXTURE_FILTER_NEAREST
	horizontal.value_changed.connect(func(_v): queue_redraw())
	vertical.value_changed.connect(func(_v): queue_redraw())

func _limit() -> void:
	horizontal.min_value = origin.x
	horizontal.max_value = origin.x+grid.x-1
	vertical.min_value = origin.y
	vertical.max_value = origin.y+grid.y-1

func show_map(row: Dictionary, standalone: Dictionary, center: bool) -> void:
	grid = row.size
	origin = Vector2i.ZERO
	texture = null
	exits = row.doors
	var mask := PackedByteArray()
	if row.has("data"):
		var chunks = row.data[24].split(",")
		if chunks.size()!=5:
			visible = false
			horizontal.min_value = 0
			vertical.min_value = 0
			horizontal.max_value = 1819
			vertical.max_value = 1819
			return
		origin = Vector2i(int(chunks[0]),int(chunks[1]))
		grid = Vector2i(int(chunks[2]),int(chunks[3]))
		mask = Marshalls.base64_to_raw(chunks[4])
		if mask.size()<(grid.x*grid.y+7)/8: return
	if grid.x<1 or grid.y<1 or grid.x*grid.y>1048576: return
	visible = true
	_limit()
	var img := Image.create(grid.x,grid.y,false,Image.FORMAT_RGB8)
	img.fill(CLOSED)
	if not mask.is_empty():
		for bit in grid.x*grid.y:
			if mask[bit>>3] & (1<<(bit%8)):
				img.set_pixel(bit%grid.x,bit/grid.x,OPEN)
	elif standalone:
		var offset := Brush.bounds(standalone).position
		for y in grid.y:
			for x in grid.x:
				var p := Vector2i(x,y)+offset
				var g := Brush.Terrain.base(Brush.read(standalone,"ground",p))
				if standalone.has("rooms") and preload("res://addons/map_painter/room_plan.gd").solid(standalone.rooms,Vector2i(x,y)):
					continue
				if g=="w": img.set_pixel(x,y,Color("6fb8ea"))
				elif not Brush.read(standalone,"detail",p) in "trf" and Brush.read(standalone,"block",p)!="#":
					img.set_pixel(x,y,Color("f0cd93") if g in "psb" else OPEN)
		for item in standalone.get("scenery",[]):
			var dim: Array = standalone.scenery_palette[Scenery.key(int(item[2]))]
			for wall in Scenery.walls(dim):
				wall.position += Scenery.rect(item,dim).position-offset
				img.fill_rect(wall,CLOSED)
	else:
		img.fill(OPEN)
	texture = ImageTexture.create_from_image(img)
	if center:
		horizontal.value = origin.x+(grid.x>>1)
		vertical.value = origin.y+maxi(0,(grid.y>>1)-2)
	queue_redraw()

func _canvas() -> Rect2:
	var f := minf(size.x/grid.x,size.y/grid.y)
	var span := Vector2(grid)*f
	return Rect2((size-span)*0.5,span)

func _draw() -> void:
	if not texture: return
	var canvas := _canvas()
	draw_texture_rect(texture,canvas,false)
	var step := canvas.size.x/grid.x
	if step>=7:
		for i in grid.x:
			var x := canvas.position.x+i*step
			draw_line(Vector2(x,canvas.position.y),Vector2(x,canvas.end.y),Color(0,0,0,0.17))
		for i in grid.y:
			var y := canvas.position.y+i*step
			draw_line(Vector2(canvas.position.x,y),Vector2(canvas.end.x,y),Color(0,0,0,0.17))
	for d in exits:
		var parts = d.split(",")
		var pt := Vector2i(int(parts[0]),int(parts[1]))-origin
		if Rect2i(Vector2i.ZERO,grid).has_point(pt):
			draw_circle(canvas.position+(Vector2(pt)+Vector2(0.5,0.5))*step,maxf(2,step*0.46),DOOR)
	var top := canvas.position+(Vector2(horizontal.value,vertical.value)-Vector2(origin))*step
	draw_rect(Rect2(top,Vector2.ONE*step),Color("ffcd68"))
	draw_arc(top+Vector2.ONE*step*0.5,maxf(5,step*0.75),0,TAU,24,Color.WHITE,1.6,true)

func _gui_input(event: InputEvent) -> void:
	if not texture or not (event is InputEventMouseButton or event is InputEventMouseMotion): return
	var canvas := _canvas()
	if not canvas.has_point(event.position): return
	var xy := Vector2i((event.position-canvas.position)*Vector2(grid)/canvas.size)+origin
	tooltip_text = "Tile %d, %d"%[xy.x,xy.y]
	if event is InputEventMouseButton and event.button_index==MOUSE_BUTTON_LEFT and event.pressed:
		horizontal.value = xy.x
		vertical.value = xy.y
		accept_event()
