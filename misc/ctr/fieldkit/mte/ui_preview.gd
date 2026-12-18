extends Control
## Static composition guide. Draw on the same two pixel grids used by the ARM runtime.
const Slots = preload("ui_slots.gd")
const NAVY := Color("10233a")
const DARK := Color("091828")
const PAPER := Color("e5f1fb")
const MINT := Color("80e2ca")
const GOLD := Color("ffcd80")
var current := -1
var fetch: Callable
var textures := {}
var inks := {}
var hits := []
var group := ""
signal picked(key: String)

func _ready() -> void:
	custom_minimum_size=Vector2(400,492)
	texture_filter=CanvasItem.TEXTURE_FILTER_NEAREST
	mouse_default_cursor_shape=Control.CURSOR_POINTING_HAND

func show_slot(info: Dictionary, provider: Callable) -> void:
	current=info.get("id",-1)
	group=info.group
	fetch=provider
	inks.clear()
	textures.clear()
	queue_redraw()

func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index==MOUSE_BUTTON_LEFT:
		for i in range(hits.size()-1,-1,-1):
			if hits[i][0].has_point(event.position):
				picked.emit(Slots.SLOTS[hits[i][1]][0])
				accept_event()
				return

func _text(x: int, y: int, value: String, color := PAPER, height := 13, width := 0) -> void:
	draw_string(ThemeDB.fallback_font,Vector2(x,y),value,HORIZONTAL_ALIGNMENT_CENTER if width else HORIZONTAL_ALIGNMENT_LEFT,width if width else -1,height,color)

func _stamp(id: int, x: int, y: int, w := 0, h := 0, mirror := false, tile := false) -> bool:
	if not textures.has(id):
		var data: Dictionary=fetch.call(id)
		textures[id]=data.get("texture")
		inks[id]=data.get("ink",0)
	var bounds:=Rect2(x,y,w if w else Slots.SLOTS[id][3],h if h else Slots.SLOTS[id][4])
	var area:=bounds.intersection(Rect2(40,252,320,240) if y>=252 else Rect2(0,0,400,240))
	hits.append([area,id])
	var tex: Texture2D=textures[id]
	if tex:
		if tile:
			draw_texture_rect(tex,area,true)
		else:
			var region:=Rect2((area.position-bounds.position)/bounds.size*Vector2(tex.get_size()),area.size/bounds.size*Vector2(tex.get_size()))
			if mirror: region.size.x*=-1
			draw_texture_rect_region(tex,area,region)
	if id==current: draw_rect(area.grow(-0.5),MINT,false,1)
	return tex!=null

func _ink(id: int, fallback: Color) -> Color:
	return Color.WHITE if inks.get(id)==1 else DARK if inks.get(id)==2 else fallback

func _plate(ally: bool) -> void:
	var id:=10 if ally else 11
	var x:=262 if ally else 10
	var y:=198 if ally else 10
	var name_text:="Partner" if ally else "Opponent"
	if _stamp(id,x,y):
		var baseline:=y+(10 if ally else 15)
		_text(x+(8 if ally else 13),baseline,name_text,_ink(id,PAPER),9)
		_text(x+(88 if ally else 94),baseline,"5",_ink(id,PAPER),9)
		draw_rect(Rect2(x+(53 if ally else 63),y+(13 if ally else 18),39,4),MINT)
		if ally:
			_text(x+60,y+27,"17 / 21",_ink(id,PAPER),9,54)
			draw_rect(Rect2(x+18,y+29,34,2),Color("68b7ff"))
		if current in range(23,28): _stamp(current,x+6,y+(19 if ally else 30))
	else:
		if ally:
			x=216
			y=179
		draw_rect(Rect2(x,y,174,51 if ally else 44),NAVY)
		_text(x+9,y+15,name_text+"     Lv 5",PAPER,12)
		draw_rect(Rect2(x+26,y+21,110,6),MINT)
		if ally: _text(x+102,y+41,"17 / 21",PAPER,10)
		if current in range(23,28): _stamp(current,x+9,y+32)

func _battle() -> void:
	_plate(false)
	_plate(true)
	_stamp(9,40,252)
	_stamp(9,200,252,160,32,true)
	_text(49,263,"Turn 01",MINT,11)
	_text(40,263,"Practice battle",GOLD,11,320)
	_text(40,276,"Choose an action",PAPER,10,320)
	if current in range(16,23) or current in range(28,46) or current in [65,66]:
		var base:=18 if current in [18,19] else 65 if current in [65,66] else 16
		for i in 4:
			var x:=47+i%2*156
			var y:=308+i/2*48
			var variant:=base+1 if i==0 and current==base+1 else base
			var tint:=DARK if i==0 else PAPER
			if not _stamp(variant,x,y,150,43): draw_rect(Rect2(x,y,150,43),MINT if i==0 else NAVY)
			_text(x,y+16,["Splash","Tackle","Growl","Guard"][i] if base==16 else "Partner" if base==65 else "Item",_ink(variant,tint),12,150)
			if base==16: _stamp(current if current in range(28,46) else 30,x+12,y+20)
			_text(x+75,y+34,"PP  8/10" if base==16 else "12 / 15",PAPER if base==16 and textures[variant] else _ink(variant,tint),11)
		_stamp(21 if current==21 else 20,47,457,184,29)
		_stamp(22,246,455,100,34)
		return
	for i in 4:
		var id:=i*2
		if current==id+1: id+=1
		var x: int=[72,18,254,150][i]
		var y: int=[272,428,428,442][i]
		var middle: int=[200,93,307,200][i]
		if not _stamp(id,x,y):
			if i==0:
				draw_set_transform(Vector2(200,351),0,Vector2(2,1))
				draw_circle(Vector2.ZERO,60,Color("ec7869"))
				draw_set_transform(Vector2.ZERO)
			else:
				draw_rect(Rect2(middle-44,y+5,88,40),NAVY)
		elif i==0: _stamp(id,200,272,128,168,true)
		if (i or not _stamp(8,160,327)) and inks[id]!=3:
			_text(middle-47,360 if i==0 else y+32,["Fight","Bag","Party","Run"][i],_ink(id,DARK if i==0 else PAPER),21 if i==0 else 15,94)
	_stamp(12,119,344)
	for i in 3: _stamp(13+i,46,318+17*i)
	_text(46,291,"Clear",MINT,10)
	_text(320,291,"Lawn",MINT,10)

func _draw() -> void:
	hits.clear()
	draw_rect(Rect2(0,0,400,240),Color("234056"))
	draw_rect(Rect2(0,116,400,124),Color("33594e"))
	draw_rect(Rect2(40,252,320,240),DARK)
	if not fetch.is_valid(): return
	if current<0:
		_text(0,113,"Native layout",PAPER,16,400)
		_text(0,139,"Inspect the selected texture at left.",PAPER,13,400)
		_text(40,375,"Placement is controlled by the game.",PAPER,13,320)
	elif current<46 or current in [65,66]:
		_battle()
	elif group=="Party" or current in [67,68]:
		_stamp(64,0,0)
		_stamp(63,40,252)
		draw_rect(Rect2(32,190,336,34),NAVY)
		_text(32,212,"Partner    Lv 5",PAPER,16,336)
		draw_rect(Rect2(47,255,306,48),DARK)
		draw_rect(Rect2(47,306,306,149),NAVY)
		draw_rect(Rect2(47,457,306,32),DARK)
		_text(40,273,"Party     /     1 of 3",MINT,13,320)
		_text(40,295,"Partner",PAPER,16,320)
		_text(40,357,"Lv 5     HP 17 / 21",PAPER,12,320)
		if _stamp(67,160,363): draw_rect(Rect2(174,367,52,3),MINT)
		if _stamp(68,150,415): draw_rect(Rect2(168,419,32,3),MINT)
		_text(40,438,"XP 36 / 90",MINT,12,320)
	elif group=="Bag":
		_stamp(69,0,0)
		_stamp(70,40,282)
		draw_rect(Rect2(45,115,316,46),DARK)
		_text(94,138,"Selected item",PAPER,14)
		draw_rect(Rect2(48,449,304,39),DARK)
		_stamp(current if current in [73,74,75] else 73,56,258)
		_text(40,276,"Bag",GOLD,16,320)
		for i in 6:
			var row:=72 if i==0 else 71
			_stamp(row,52,298+i*25,296,22)
			_text(64,314+i*25,"Item "+str(i+1),_ink(row,PAPER),12)
	elif group=="Trainer Card":
		_stamp(79,40,252,320,240,false,true)
		draw_rect(Rect2(48,256,304,56),DARK)
		draw_rect(Rect2(48,462,304,24),DARK)
		_text(40,283,"Trainer Card",GOLD,17,320)
		for i in 8: _stamp(80+i,52+(i%4)*76,310+(i/4)*76)
	elif group=="PC Storage":
		_stamp(89,40,252,320,240,false,true)
		_stamp(88,110,262)
		_stamp(90,44,315)
		_text(40,287,"Storage",GOLD,16,320)
	elif group=="Pokédex":
		_stamp(77,47,286,306,178)
		if not _stamp(76,47,258,128,26): _text(54,276,"Field guide",MINT,12)
		_text(181,276,"001",MINT,11)
		draw_rect(Rect2(143,289,202,61),DARK)
		_stamp(78,82,312)
		_text(148,314,"Partner",PAPER,15)
	elif group=="Title":
		_text(0,113,"Game title",PAPER,24,400)
		for i in 2:
			_stamp(91+i,40+160*i,431)
			if inks[91+i]!=3:
				_text(40+160*i,451,"Load" if i else "Start",_ink(91+i,PAPER),14,160)
	else:
		if group=="Dialog":
			draw_rect(Rect2(11,170,378,62),NAVY)
			var pieces:=[[19,178,362,46],[19,224,362,8],[11,224,8,8],[381,224,8,8],[11,178,8,46],[381,178,8,46],[19,170,362,8],[11,170,8,8],[381,170,8,8]]
			for i in pieces.size():
				var p: Array=pieces[i]
				_stamp(52+i,p[0],p[1],p[2],p[3],false,true)
			_stamp(61,6,143)
			_text(32,163,"Trainer",GOLD,14)
			_stamp(62,366,210)
			_text(24,198,"Ready to practice?",_ink(52,PAPER),14)
		_stamp(46,40,252)
		_stamp(47,40,252)
		_stamp(47,200,252,160,30,true)
		_text(40,273,"World map",MINT,14,320)
		draw_rect(Rect2(47,282,306,151),NAVY)
		draw_rect(Rect2(196,282,8,151),DARK)
		for i in 4:
			if not _stamp(48+i,66+i*79,446):
				_text(40+i*79,467,["Party","Bag","Save","Load"][i],PAPER,13,79)
