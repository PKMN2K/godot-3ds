extends SceneTree
## Compare unscaled dual-screen emulator screenshots against the private Ruby
## PNGs actually packed in the project. Capture the idle menu with Fight selected.
const Art = preload("res://mte/ui_art.gd")
# Slot, on-screen origin in a 400 x 480 capture, opaque region in source space.
# Avoid live stats, cursors and counters. Include the former weather overlap
# and both sides of the Fight seam, plus the lettering on the side commands.
const CHECKS := [
	[0,Vector2i(72,260),Rect2i(0,135,128,19),false],
	[0,Vector2i(200,260),Rect2i(0,135,128,19),true],
	[8,Vector2i(160,315),Rect2i(0,0,80,50),false],
	[2,Vector2i(18,416),Rect2i(22,22,106,42),false],
	[4,Vector2i(254,416),Rect2i(0,22,106,42),false],
	[6,Vector2i(150,430),Rect2i(0,18,100,32),false],
]
const CLASSIC_PLATES := [
	[10,Vector2i(262,198),Rect2i(37,12,15,6),false],
	[11,Vector2i(10,10),Rect2i(47,17,15,6),false],
]
# Single battles drawn by arena_stats use the opposite corners.
const ARENA_PLATES := [
	[10,Vector2i(21,197),Rect2i(37,12,15,6),false],
	[11,Vector2i(248,6),Rect2i(47,17,15,6),false],
]
var art:=Art.new()

func _compare(screen: Image, id: int, origin: Vector2i, rect: Rect2i, mirror: bool) -> bool:
	var slot: Array=Art.Slots.SLOTS[id]
	var key: String=slot[0]
	if id==0 and art.edits.has(key+"_s"): key+="_s"
	if not art.edits.has(key):
		printerr("Missing source for ",slot[2])
		return false
	var png:=Art.image(art.edits[key].png)
	var count:=0
	var mismatches:=0
	for y in range(rect.position.y,rect.end.y):
		for x in range(rect.position.x,rect.end.x):
			var c:=png.get_pixel(x,y)
			if c.a8<250: continue
			var dx:=png.get_width()-1-x if mirror else x
			var actual:=screen.get_pixel(origin.x+dx,origin.y+y)
			# Account for RGBA5551, RGB565 and the last few alpha levels.
			if maxi(abs(c.r8-actual.r8),maxi(abs(c.g8-actual.g8),abs(c.b8-actual.b8)))>15:
				mismatches+=1
			count+=1
	print(slot[2],"  ",count," pixels, ",mismatches," mismatches")
	return count>=32 and mismatches==0

func _run(args: PackedStringArray) -> bool:
	var arena := not args.is_empty() and args[0]=="--arena"
	if arena: args=args.slice(1)
	if args.size()<2 or not art.read_theme(args[0]):
		printerr("Pass a local .mteui with the original battle artwork followed by one or more captures. ",art.error)
		return false
	var ok:=true
	var checks := CHECKS + (ARENA_PLATES if arena else CLASSIC_PLATES)
	for path in args.slice(1):
		var screen:=Image.load_from_file(path)
		if not screen or screen.get_size()!=Vector2i(400,480):
			printerr("Expected a native 400 x 480 stacked capture.")
			return false
		print(path.get_file())
		for check in checks:
			if not _compare(screen,check[0],check[1],check[2],check[3]): ok=false
	return ok

func _initialize() -> void:
	quit(int(not _run(OS.get_cmdline_user_args())))
