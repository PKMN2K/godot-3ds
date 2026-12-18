extends RefCounted
## Compose HOME assets on the CPU. The headless packer and editor use the
## same pixels, including the RGB565 and RGBA4444 previews.
const Tiles = preload("res://addons/map_painter/tiles.gd")
const SIZES := {"icon":Vector2i(48,48),"icon_small":Vector2i(24,24),"banner":Vector2i(256,128)}
const MATTE := "173940"
const SKY := "243866"

static func _color(s) -> bool:
	return s is String and s.length()==6 and not s.begins_with("-") and not s.begins_with("+") and s.is_valid_hex_number(false)

static func validate(options) -> String:
	if not options is Dictionary:
		return "Invalid HOME Menu settings."
	for slot in options:
		var row = options[slot]
		if slot=="sound":
			if not row is String or (row!="" and (row.length()!=17 or not row.begins_with("a") or not row.substr(1).is_valid_hex_number(false))):
				return "Choose a HOME Menu sound from the music library."
			continue
		if not SIZES.has(slot) or not row is Dictionary:
			return "Unknown HOME Menu artwork."
		if not row.get("fill",true) is bool or not row.get("transparent",true) is bool or not _color(row.get("matte",MATTE)):
			return "Check the HOME Menu background and framing."
		for field in ["x","y","zoom"]:
			var value = row.get(field,100 if field=="zoom" else 50)
			if not (value is int or value is float) or not is_finite(value) or value<(100 if field=="zoom" else 0) or value>(400 if field=="zoom" else 100):
				return "HOME Menu zoom must be 100–400% and position must be 0–100%."
		var pixels = row.get("pixels",{})
		if not pixels is Dictionary or (slot=="banner" and not pixels.is_empty()):
			return "Invalid HOME icon paint layer."
		var limit: int = SIZES[slot].x*SIZES[slot].y
		for i in pixels:
			if not i is String or i.length()>4 or str(int(i))!=i or int(i)<0 or int(i)>=limit or not _color(pixels[i]):
				return "Invalid painted pixel in the HOME icon."
	return ""

# Crop before resampling. A very thin source at 400% zoom must never
# allocate a giant intermediate bitmap just to fill a 48 px square.
static func frame(source: Image, size: Vector2i, row: Dictionary, matte: Color) -> Image:
	var target := Image.create(size.x,size.y,false,Image.FORMAT_RGBA8)
	target.fill(matte)
	var ratio := Vector2(size)/Vector2(source.get_size())
	var scale: float = (maxf(ratio.x,ratio.y) if row.get("fill",true) else minf(ratio.x,ratio.y))*row.get("zoom",100)/100.0
	var focus := Vector2(row.get("x",50),row.get("y",50))/100.0
	var extent := Vector2i((Vector2(size)/scale).round()).max(Vector2i.ONE).min(source.get_size())
	var origin := Vector2i((Vector2(source.get_size()-extent)*focus).round())
	var piece := source.get_region(Rect2i(origin,extent))
	piece.convert(Image.FORMAT_RGBA8)
	var dest := Vector2i((Vector2(source.get_size())*scale).round()).max(Vector2i.ONE).min(size)
	if piece.get_size()!=dest:
		if piece.detect_alpha()!=Image.ALPHA_NONE: piece.fix_alpha_edges()
		piece.resize(dest.x,dest.y,Image.INTERPOLATE_NEAREST if scale>=2 and scale==floor(scale) else Image.INTERPOLATE_LANCZOS)
	var offset := Vector2i((Vector2(size-dest)*focus).round())
	target.blend_rect(piece,Rect2i(Vector2i.ZERO,dest),offset)
	return target

static func _paint(image: Image, row: Dictionary) -> void:
	var pixels: Dictionary = row.get("pixels",{})
	var side := image.get_width()
	for key in pixels:
		image.set_pixel(int(key)%side,int(key)/side,Color(pixels[key]))

static func _quantize(image: Image, alpha: bool) -> void:
	var bytes := image.get_data()
	for i in range(0,bytes.size(),4):
		if alpha:
			for j in 4: bytes[i+j] = (bytes[i+j]>>4)*17
		else:
			bytes[i] = (bytes[i]&248)|(bytes[i]>>5)
			bytes[i+1] = (bytes[i+1]&252)|(bytes[i+1]>>6)
			bytes[i+2] = (bytes[i+2]&248)|(bytes[i+2]>>5)
			bytes[i+3] = 255
	image.set_data(image.get_width(),image.get_height(),false,Image.FORMAT_RGBA8,bytes)

# Cache only the small framed backgrounds, never painted pixels. Large source
# images should be resampled once per framing change, not once per stroke.
static func icons(sources: Dictionary, settings: Dictionary, cache := {}) -> Dictionary:
	var result := {}
	for slot in ["icon","icon_small"]:
		var row: Dictionary = settings.get(slot,{})
		var linked: bool = slot=="icon_small" and not sources.has(slot)
		var image: Image
		var options := row.duplicate()
		options.erase("pixels")
		if not linked and cache.has(slot) and cache[slot].options==options:
			image = cache[slot].image.duplicate()
		else:
			var src: Image = sources.get(slot)
			if not src:
				src = result.icon if linked else Tiles._build("x",0).get_image()
			image = frame(src,SIZES[slot],row,Color(row.get("matte",MATTE)))
			if not linked:
				cache[slot] = {"options":options,"image":image.duplicate()}
		_paint(image,row)
		_quantize(image,false)
		result[slot] = image
	return result

static func banner(title: String, source: Image, icon: Image, row: Dictionary) -> Image:
	var image: Image
	if source:
		var bg := Color.TRANSPARENT if row.get("transparent",true) else Color(row.get("matte",SKY))
		image = frame(source,SIZES.banner,row,bg)
	else:
		image = _landscape(title,icon,Color(row.get("matte",SKY)))
	_quantize(image,true)
	return image

# MTE's five-column bitmap alphabet, ASCII 32–95. Use it instead of a
# viewport or a system font so command-line and threaded builds agree.
const GLYPHS := [
	[0,0,0,0,0],[0,0,95,0,0],[0,7,0,7,0],[20,127,20,127,20],
	[36,42,127,42,18],[35,19,8,100,98],[54,73,85,34,80],[0,0,7,0,0],
	[0,28,34,65,0],[0,65,34,28,0],[20,8,62,8,20],[8,8,62,8,8],
	[0,64,48,0,0],[8,8,8,8,8],[0,96,96,0,0],[32,16,8,4,2],
	[62,81,73,69,62],[0,66,127,64,0],[98,81,73,73,70],[34,65,73,73,54],
	[24,20,18,127,16],[39,69,69,69,57],[60,74,73,73,49],[1,113,9,5,3],
	[54,73,73,73,54],[70,73,73,41,30],[0,54,54,0,0],[0,86,54,0,0],
	[8,20,34,65,0],[20,20,20,20,20],[0,65,34,20,8],[2,1,81,9,6],
	[62,65,93,85,30],[126,9,9,9,126],[127,73,73,73,54],[62,65,65,65,34],
	[127,65,65,34,28],[127,73,73,73,65],[127,9,9,9,1],[62,65,73,73,122],
	[127,8,8,8,127],[0,65,127,65,0],[32,64,65,63,1],[127,8,20,34,65],
	[127,64,64,64,64],[127,2,12,2,127],[127,4,8,16,127],[62,65,65,65,62],
	[127,9,9,9,6],[62,65,81,33,94],[127,9,25,41,70],[38,73,73,73,50],
	[1,1,127,1,1],[63,64,64,64,63],[31,32,64,32,31],[127,32,24,32,127],
	[99,20,8,20,99],[7,8,112,8,7],[97,81,73,69,67],[0,127,65,65,0],
	[2,4,8,16,32],[0,65,65,127,0],[4,2,1,2,4],[64,64,64,64,64],
]

static func _lines(title: String) -> Array[String]:
	var text := title.strip_edges().to_upper().replace("É","E").replace("’","'").replace("–","-")
	var lines: Array[String] = []
	var split := text.find(": ")
	if split>0 and split<=16 and text.length()-split-2<=16:
		lines.append(text.left(split))
		lines.append(text.substr(split+2))
		return lines
	var width := 16 if text.length()<=31 else 32
	if text.length()>width:
		var cut := width
		for i in range(maxi(1,text.length()-width),mini(text.length(),width+1)):
			if text[i]==" " and abs(2*i-text.length())<=abs(2*cut-text.length()):
				cut = i
		lines.append(text.left(cut).strip_edges())
		text = text.substr(cut).strip_edges()
	lines.append(text)
	return lines

static func _line(image: Image, text: String, y: int, scale: int, color: Color, dx := 0) -> void:
	var x := dx+128-(text.length()*6-1)*scale/2
	for ch in text:
		var index := ch.unicode_at(0)-32
		var glyph: Array = GLYPHS[index if index>=0 and index<GLYPHS.size() else 31]
		for col in 5:
			for bit in 7:
				if glyph[col] & (1<<bit):
					image.fill_rect(Rect2i(x+col*scale,y+bit*scale,scale,scale),color)
		x += 6*scale

static func _landscape(title: String, icon: Image, tint: Color) -> Image:
	var img := Image.create(256,128,false,Image.FORMAT_RGBA8)
	var sky := tint.darkened(0.32)
	var horizon := tint.lerp(Color("f9bd98"),0.78)
	var ink := tint.darkened(0.68)
	for y in 128:
		img.fill_rect(Rect2i(0,y,256,1),sky.lerp(horizon,pow(y/128.0,1.7)))
	var gold := Color("ffda88")
	for pos in [Vector2i(37,23),Vector2i(72,43),Vector2i(175,26),Vector2i(204,42),Vector2i(230,19)]:
		img.fill_rect(Rect2i(pos-Vector2i(0,3),Vector2i(1,7)),gold)
		img.fill_rect(Rect2i(pos-Vector2i(2,0),Vector2i(5,1)),gold)
	for x in 256:
		var hill := roundi(91-0.0027*(x-128)*(x-128)+8*sin(x*0.084)+3*sin(x*0.21))
		img.fill_rect(Rect2i(x,hill,1,128-hill),tint.lerp(horizon,0.28))
		hill = roundi(101-0.0022*(x-128)*(x-128)+7*sin(x*0.098+0.8)+2*cos(x*0.3))
		img.fill_rect(Rect2i(x,hill,1,128-hill),tint.darkened(0.18))
		hill = roundi(115-0.0016*(x-128)*(x-128)+3*sin(x*0.14))
		img.fill_rect(Rect2i(x,hill,1,128-hill),ink)
	for side in [0,1]:
		for i in 8:
			var cx := 5+8*i if side==0 else 250-8*i
			var base := 104+i*3
			for dy in range(37-3*i):
				var half := (dy%9+dy/3)/3
				img.fill_rect(Rect2i(cx-half,base-37+3*i+dy,half*2+1,1),ink)
	var badge := icon.duplicate() as Image
	badge.resize(40,40,Image.INTERPOLATE_NEAREST)
	img.fill_rect(Rect2i(105,12,46,46),ink)
	img.fill_rect(Rect2i(106,13,44,44),gold)
	img.blit_rect(badge,Rect2i(0,0,40,40),Vector2i(108,15))
	for x in [75,155]:
		img.fill_rect(Rect2i(x,34,26,1),gold)
	var lines := _lines(title)
	var scale := 2
	for line in lines:
		if line.length()>16: scale = 1
	if lines.size()==1 and title.length()<=10: scale = 3
	var y := 83-(lines.size()*10-3)*scale/2
	for line in lines:
		for offset in [Vector2i.LEFT,Vector2i.RIGHT,Vector2i.UP,Vector2i.DOWN,Vector2i(0,2)]:
			# Keep the text legible over both ridges.
			_line(img,line,y+offset.y,scale,ink,offset.x)
		_line(img,line,y,scale,Color("fff4cd"))
		y += 10*scale
	img.fill_rect(Rect2i(94,108,68,1),gold)
	img.fill_rect(Rect2i(126,106,5,5),gold)
	return img
