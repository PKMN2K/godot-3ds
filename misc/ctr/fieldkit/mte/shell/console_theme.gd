@tool
extends RefCounted
## A shared theme for the desktop host. Game art and the external map window
## have separate renderers and never look up these resources.
# The portable editor ships its source assets beside the scripts. Loading them
# here also picks up replacement artwork after a restart, even with an old cache.
const ROOT := "res://mte/shell/"
static var cache := {}
static var BOLD := typeface("Nunito_700Bold.ttf")
static var REGULAR := typeface("Nunito_400Regular.ttf")

static func typeface(file: String) -> FontFile:
	var f := FontFile.new()
	f.data = FileAccess.get_file_as_bytes(ROOT+file)
	f.resource_name = file
	return f

static func picture(key: String) -> Texture2D:
	if not cache.has(key):
		var file := key+".png"
		var source := Image.new()
		if source.load_png_from_buffer(FileAccess.get_file_as_bytes(ROOT+file))!=OK:
			push_error("Missing editor graphic "+file)
			return null
		var graphic := ImageTexture.create_from_image(source)
		graphic.resource_name = file
		cache[key] = graphic
	return cache[key]

const INK := Color("213c57")
const GREEN := Color("006e64")
const PAPER := Color("f7fbff")
const RING := Color("02aa96")
const MINT := Color("b8f5e8")

static func surface(bg: Color, radius: int, edge: Color, x := 0, y := 0) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = bg
	s.set_corner_radius_all(radius)
	s.border_color = edge
	if edge.a > 0.0:
		s.set_border_width_all(1)
	s.content_margin_left = x
	s.content_margin_right = x
	s.content_margin_top = y
	s.content_margin_bottom = y
	s.corner_detail = 6
	return s

static func ring(tone := RING, radius := 8) -> StyleBoxFlat:
	var s := surface(Color.TRANSPARENT,radius,tone)
	s.draw_center = false
	s.set_border_width_all(2)
	s.set_expand_margin_all(1)
	return s

static func artwork(image: Texture2D, pad := 0) -> StyleBoxTexture:
	var s := StyleBoxTexture.new()
	s.texture = image
	s.set_content_margin_all(0)
	s.content_margin_left = pad
	s.content_margin_right = pad
	return s

static var CAP = picture("keycap")
static var LIT = picture("lit")
static var MINT_CAP = picture("pressed")
static var QUIET = picture("quiet")
const EDGE := Color("b3cadb")
const SUB := Color("45627d")
const DIM := Color("627c90")
const WARN := Color("99501c")

# The four key surfaces and window frame are Grease Pencil nine-slices.
static func cap(image: Texture2D, x := 8, y := 4) -> StyleBoxTexture:
	var s := artwork(image, x)
	s.set_texture_margin_all(9)
	s.content_margin_top = y
	s.content_margin_bottom = y
	return s

static func panel(x := 10, y := 10) -> StyleBoxFlat:
	var s := surface(Color("ffffffed"),12,Color("c1d5e4"),x,y)
	s.shadow_color = Color("486f9226")
	s.shadow_size = 3
	s.shadow_offset = Vector2(0,2)
	return s

static func popup() -> StyleBoxFlat:
	var s := panel(10,7)
	s.bg_color = Color("fafdff")
	s.border_color = Color("91b9d2")
	return s

static func frame() -> StyleBoxTexture:
	var s := artwork(picture("bezel"))
	s.texture_margin_left = 165
	s.texture_margin_right = 20
	s.texture_margin_top = 39
	s.texture_margin_bottom = 20
	s.expand_margin_left = 12
	s.expand_margin_right = 12
	s.expand_margin_top = 37
	s.expand_margin_bottom = 14
	s.content_margin_left = 7
	s.content_margin_right = 7
	s.content_margin_top = 36
	s.content_margin_bottom = 7
	return s

# Recolor theme glyphs only. Never tint a user asset or a game texture.
static func _system_icons(t: Theme) -> void:
	if DisplayServer.get_name()=="headless": return
	var base := ThemeDB.get_default_theme()
	for kind in ["FileDialog","Tree","OptionButton","PopupMenu","CheckBox","CheckButton","TabContainer","TabBar","SpinBox","LineEdit","HSlider","VSlider"]:
		for key in base.get_icon_list(kind):
			if key=="scroll_hint": continue
			var src: Texture2D = base.get_icon(key,kind)
			if src == null or src.get_width()<1: continue
			var data := src.get_image()
			if data==null or data.is_empty(): continue
			var ink := Color("496a87")
			if key.contains("disabled"): ink = Color("7390a5")
			elif key.begins_with("checked") or key.begins_with("radio_checked") or key.begins_with("grabber"): ink = Color("008d80")
			elif key=="folder": ink = Color("df9216")
			var pixels := Image.create(data.get_width(),data.get_height(),false,Image.FORMAT_RGBA8)
			pixels.fill(ink)
			for y in data.get_height():
				for x in data.get_width():
					var px := data.get_pixel(x,y)
					pixels.set_pixel(x,y,Color(ink,px.a))
			t.set_icon(key,kind,ImageTexture.create_from_image(pixels))

static func theme_for_studio() -> Theme:
	var t := Theme.new()
	t.default_font = REGULAR
	t.default_font_size = 16
	var normal := cap(CAP)
	var hot := cap(LIT)
	var active := cap(MINT_CAP)
	var quiet := cap(QUIET)
	var white := surface(Color.WHITE,7,EDGE,7,4)
	var muted := surface(Color("ebf2f8"),7,Color("ccdde8"),7,4)
	var selected := surface(Color("baf5e9"),6,Color("63cdbd"))
	var hover := surface(Color("def6f6"),6,Color("abdbdf"))
	var plain := surface(Color("f5faff"),0,Color.TRANSPARENT,10,9)
	var separator := StyleBoxLine.new()
	separator.color = Color("b6cfdf")
	separator.thickness = 1
	t.set_stylebox("separator","HSeparator",separator)
	t.set_stylebox("panel","PanelContainer",panel(4,4))
	t.set_stylebox("panel","Panel",panel(4,4))
	t.set_stylebox("panel","AcceptDialog",plain)
	t.set_stylebox("panel","PopupPanel",popup())
	t.set_stylebox("panel","TooltipPanel",popup())
	t.set_color("font_color","TooltipLabel",INK)
	t.set_color("font_color","Label",INK)
	t.set_color("default_color","RichTextLabel",INK)
	t.set_color("selection_color","RichTextLabel",MINT)
	t.set_font("normal_font","RichTextLabel",REGULAR)
	t.set_font("bold_font","RichTextLabel",BOLD)
	for k in ["Window","AcceptDialog","FileDialog","ConfirmationDialog"]:
		t.set_stylebox("embedded_border",k,frame())
		t.set_stylebox("embedded_unfocused_border",k,frame())
		t.set_color("title_color",k,INK)
		t.set_constant("title_height",k,36)
		t.set_font("title_font",k,BOLD)
		t.set_font_size("title_font_size",k,15)
		t.set_constant("close_h_offset",k,23)
		t.set_constant("close_v_offset",k,29)
		t.set_icon("close",k,picture("dismiss"))
		t.set_icon("close_pressed",k,picture("dismiss"))
	for kind in ["Button","OptionButton","CheckBox","CheckButton","TabBar","TabContainer","Tree","ItemList","PopupMenu","MenuButton","LinkButton","ColorPickerButton"]:
		t.set_font("font",kind,BOLD)
		for key in ["font_color","font_unselected_color","font_accelerator_color","title_button_color"]:
			t.set_color(key,kind,INK)
		for key in ["font_disabled_color","font_disabled_hovered_color","font_hovered_dimmed_color","font_separator_color"]:
			t.set_color(key,kind,DIM)
		for key in ["font_hover_color","font_pressed_color","font_focus_color","font_selected_color","font_hover_pressed_color","font_hovered_color","font_hovered_selected_color"]:
			t.set_color(key,kind,Color("025c57"))
		t.set_stylebox("focus",kind,ring())
	for kind in ["Button","OptionButton","ColorPickerButton"]:
		for suffix in ["","_mirrored"]:
			t.set_stylebox("normal"+suffix,kind,normal)
			t.set_stylebox("hover"+suffix,kind,hot)
			t.set_stylebox("pressed"+suffix,kind,active)
			t.set_stylebox("hover_pressed"+suffix,kind,active)
			t.set_stylebox("disabled"+suffix,kind,quiet)
	for kind in ["LineEdit","TextEdit","CodeEdit"]:
		t.set_stylebox("normal",kind,white)
		t.set_stylebox("focus",kind,ring())
		t.set_stylebox("read_only",kind,muted)
		t.set_color("font_color",kind,INK)
		t.set_color("font_placeholder_color",kind,DIM)
		t.set_color("font_readonly_color",kind,SUB)
		t.set_color("font_uneditable_color",kind,SUB)
		t.set_color("font_selected_color",kind,INK)
		t.set_color("caret_color",kind,GREEN)
		t.set_color("selection_color",kind,MINT)
		t.set_color("current_line_color",kind,Color("d5f8f988"))
	for kind in ["Tree","ItemList"]:
		t.set_stylebox("panel",kind,white)
		t.set_color("guide_color",kind,Color("d9e6f0"))
		t.set_stylebox("cursor",kind,ring(Color("16ae98"),6))
		t.set_stylebox("cursor_unfocused",kind,StyleBoxEmpty.new())
		t.set_stylebox("hovered",kind,hover)
		t.set_stylebox("hovered_dimmed",kind,hover)
		for state in ["selected","selected_focus","selected_unfocused","selected_hovered","selected_hovered_dimmed","hovered_selected","hovered_selected_focus"]:
			t.set_stylebox(state,kind,selected)
	t.set_stylebox("title_button_normal","Tree",normal)
	t.set_stylebox("title_button_pressed","Tree",active)
	t.set_stylebox("title_button_hover","Tree",hot)
	t.set_font("title_button_font","Tree",BOLD)
	t.set_stylebox("panel","PopupMenu",popup())
	t.set_stylebox("hover","PopupMenu",selected)
	t.set_stylebox("separator","PopupMenu",separator)
	t.set_color("folder_icon_color","FileDialog",Color.WHITE)
	t.set_color("file_icon_color","FileDialog",Color.WHITE)
	t.set_color("file_disabled_color","FileDialog",DIM)
	for kind in ["TabContainer","TabBar"]:
		t.set_stylebox("tab_selected",kind,active)
		t.set_stylebox("tab_unselected",kind,normal)
		t.set_stylebox("tab_hovered",kind,hot)
		t.set_stylebox("tab_disabled",kind,quiet)
		t.set_stylebox("tab_focus",kind,ring())
	t.set_stylebox("panel","TabContainer",panel(6,6))
	t.set_stylebox("background","ProgressBar",surface(Color("dbe9f2"),5,Color.TRANSPARENT))
	t.set_stylebox("fill","ProgressBar",surface(Color("0ab096"),5,Color.TRANSPARENT))
	t.set_color("font_color","ProgressBar",INK)
	for kind in ["HScrollBar","VScrollBar"]:
		var rail := surface(Color("d9e7f1"),6,Color.TRANSPARENT,5,5)
		for key in ["scroll","scroll_focus"]:t.set_stylebox(key,kind,rail)
		t.set_stylebox("grabber",kind,surface(Color("87a9c2"),6,Color("e4f2fa"),5,5))
		t.set_stylebox("grabber_highlight",kind,surface(Color("48b7b3"),6,Color("e4f2fa"),5,5))
		t.set_stylebox("grabber_pressed",kind,surface(Color("119f93"),6,Color("e4f2fa"),5,5))
	for kind in ["HSlider","VSlider"]:
		t.set_stylebox("slider",kind,surface(Color("d2e1ec"),4,Color.TRANSPARENT,3,3))
		t.set_stylebox("grabber_area",kind,surface(Color("49c4b2"),4,Color.TRANSPARENT,3,3))
		t.set_stylebox("grabber_area_highlight",kind,surface(Color("03a899"),4,Color.TRANSPARENT,3,3))
	_system_icons(t)
	return t
