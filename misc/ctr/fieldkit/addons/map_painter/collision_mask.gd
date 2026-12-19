@tool
extends ConfirmationDialog
## Edit a copy. A second Apply in the parent saves it to a library or map.
const Scenery = preload("scenery.gd")
const Art = preload("res://mte/independent_art.gd")
const NONE := Vector2i(-1,-1)
signal applied(dim: Array)

var original := []
var shape := Vector2i.ZERO
var cells := PackedByteArray()
var grid := Control.new()
var scroll := ScrollContainer.new()
var caption := Label.new()
var info := Label.new()
var brush := CheckButton.new()
var step := 12
var last := NONE
var hover := NONE
var ink := 0
var texture: Texture2D
var model_size := Vector2.ZERO
var validate_change: Callable

func _button(parent: Node, text: String, callback: Callable) -> void:
	var button := Button.new()
	button.text = text
	button.pressed.connect(callback)
	parent.add_child(button)

func open_mask(label: String, dim: Array, entry: Dictionary, validate: Callable) -> void:
	original = dim.duplicate()
	validate_change = validate
	shape = Vector2i(dim[0],dim[1])
	title = "Collision  •  %s  •  %d × %d" % [label,shape.x,shape.y]
	ok_button_text = "Use mask"
	dialog_hide_on_ok = false
	var root := VBoxContainer.new()
	root.custom_minimum_size = Vector2(550,340)
	add_child(root)
	var bar := HBoxContainer.new()
	root.add_child(bar)
	brush.text = "Paint open"
	brush.tooltip_text = "Turn on to clear cells with the left mouse button."
	bar.add_child(brush)
	_button(bar,"Open all",_fill.bind(false))
	_button(bar,"Block all",_fill.bind(true))
	_button(bar,"Reset",_reset)
	caption.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	caption.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	bar.add_child(caption)
	_button(bar,"−",_zoom.bind(-1))
	_button(bar,"+",_zoom.bind(1))
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	root.add_child(scroll)
	var center := CenterContainer.new()
	center.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	center.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.add_child(center)
	center.add_child(grid)
	grid.mouse_default_cursor_shape = Control.CURSOR_CROSS
	grid.draw.connect(_draw_grid)
	grid.gui_input.connect(_input_grid)
	grid.mouse_exited.connect(func():
		last = NONE
		hover = NONE
		_update())
	if entry.has("faces"):
		# Match the uniform scale and centered mesh of the F3 view.
		var size: Vector3 = entry.size
		var scale_by := Scenery.scale_for(size,dim)/maxf(0.00001,maxf(size.x,maxf(size.y,size.z)))
		model_size = Vector2(size.x,size.z)*scale_by
		texture = ImageTexture.create_from_image(Art.thumbnail(entry,true,384))
	info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	info.custom_minimum_size.y = 42
	root.add_child(info)
	step = clampi(mini(560/shape.x,340/shape.y),6,42)
	_zoom(0)
	_reset()
	confirmed.connect(_commit)
	canceled.connect(queue_free)
	close_requested.connect(queue_free)
	popup_centered_clamped(Vector2i(710,560),0.94)

func _zoom(delta: int) -> void:
	step = clampi(step+delta*4,6,62)
	grid.custom_minimum_size = Vector2(shape*step)
	grid.queue_redraw()

func _reset() -> void:
	cells = Scenery.mask_text(original).to_ascii_buffer()
	_update()

func _fill(block: bool) -> void:
	cells.fill(35 if block else 46)
	_update()

func _update() -> void:
	caption.text = "%d blocked" % cells.count(35)
	if hover!=NONE: caption.text = "%d, %d   •   " % [hover.x+1,hover.y+1]+caption.text
	info.text = "Red blocks movement. Green keeps the ground rules. Drag to paint or right-drag to open. Top left is tile 1, 1."
	grid.queue_redraw()

func _input_grid(event: InputEvent) -> void:
	if not (event is InputEventMouseButton or event is InputEventMouseMotion): return
	var p := Vector2i((event.position/float(step)).floor())
	if not Rect2i(Vector2i.ZERO,shape).has_point(p):
		last = NONE
		return
	hover = p
	caption.text = "%d, %d   •   %d blocked" % [p.x+1,p.y+1,cells.count(35)]
	grid.queue_redraw()
	if event is InputEventMouseButton:
		if event.button_index not in [MOUSE_BUTTON_LEFT,MOUSE_BUTTON_RIGHT]: return
		if not event.pressed:
			last = NONE
			return
		ink = 46 if event.button_index==MOUSE_BUTTON_RIGHT or brush.button_pressed else 35
		last = p
	elif last==NONE or not (event.button_mask & (MOUSE_BUTTON_MASK_LEFT|MOUSE_BUTTON_MASK_RIGHT)):
		return
	var delta := (p-last).abs()
	var count := maxi(1,maxi(delta.x,delta.y))
	for i in range(1,count+1):
		var q := Vector2i(Vector2(last).lerp(Vector2(p),float(i)/count).round())
		cells[q.y*shape.x+q.x] = ink
	last = p
	_update()
	grid.accept_event()

func _draw_grid() -> void:
	var rect := Rect2(Vector2.ZERO,Vector2(shape*step))
	grid.draw_rect(rect,Color("eef6fc"))
	if texture:
		var extent := model_size*step
		grid.draw_texture_rect(texture,Rect2((rect.size-extent)*0.5,extent),false)
	for z in shape.y:
		for x in shape.x:
			var cell := Rect2(x*step,z*step,step,step)
			grid.draw_rect(cell,Color("dc344aa6") if cells[z*shape.x+x]==35 else Color("22b78552"))
	for x in range(shape.x+1):
		grid.draw_line(Vector2(x*step,0),Vector2(x*step,shape.y*step),Color("14354e6e"),2 if x%8==0 else 1)
	for z in range(shape.y+1):
		grid.draw_line(Vector2(0,z*step),Vector2(shape.x*step,z*step),Color("14354e6e"),2 if z%8==0 else 1)
	if hover!=NONE: grid.draw_rect(Rect2(Vector2(hover*step),Vector2.ONE*step),Color.WHITE,false,2)

func _commit() -> void:
	var dim := Scenery.with_mask(original,cells.get_string_from_ascii())
	var error: String = validate_change.call(dim) if validate_change.is_valid() else ""
	if error:
		info.text = error
		return
	hide()
	applied.emit(dim)
	queue_free()
