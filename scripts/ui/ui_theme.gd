class_name UITheme
extends RefCounted
## Shared pixel UI theme built in code (palette from the style bible: ink, plaster, lantern) with the 5x7 pixel
## font (assets/fonts/px.fnt, baked outline; tools/make_pixel_font.py). The font scales by whole steps only:
## font_size 9 = 1x, 18 = 2x, 27 = 3x, so text never blurs.

const INK := Color("1a1220")
const PANEL := Color("2b2a55")
const PANEL_HI := Color("424a8e")
const PAPER := Color("fff3dc")
const LANTERN := Color("ffb466")
const GOLD := Color("ffe2a8")
const MUTED := Color("b8a8c8")
const ALLY := Color("6fb7e6")
const FOE := Color("ff7a6a")
const HP := Color("8fe08a")
const SP := Color("8ac8ff")
const XP := Color("ffd27a")
const EDGE := Color("5c5f9a")
const FONT_PX := 9  ## 1x
const FONT_BIG := 18  ## 2x
const FONT_HUGE := 27  ## 3x

static var _theme: Theme
static var _font: FontFile
static var _ink: FontFile


static func font() -> FontFile:
	if _font == null:
		_font = _load("res://assets/fonts/px.fnt")
	return _font


## No outline: ink on paper (the Popple Scroll).
static func ink_font() -> FontFile:
	if _ink == null:
		_ink = _load("res://assets/fonts/px_ink.fnt")
	return _ink


static func _load(path: String) -> FontFile:
	var f: FontFile = load(path)
	f.fixed_size = 9
	f.fixed_size_scale_mode = TextServer.FIXED_SIZE_SCALE_INTEGER_ONLY
	f.antialiasing = TextServer.FONT_ANTIALIASING_NONE
	f.subpixel_positioning = TextServer.SUBPIXEL_POSITIONING_DISABLED
	return f


static func box(bg: Color, border: Color, bw: int = 1, pad: int = 3) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = bg
	s.border_color = border
	s.set_border_width_all(bw)
	s.set_content_margin_all(pad)
	s.anti_aliasing = false
	return s


## A dark panel with a lantern-gold top edge (premium card look).
static func card(accent: Color = LANTERN, alpha: float = 0.92) -> StyleBoxFlat:
	var s := box(Color(INK, alpha), Color(accent, 0.9), 1, 4)
	s.border_width_top = 2
	s.shadow_color = Color(0, 0, 0, 0.35)
	s.shadow_size = 0
	s.shadow_offset = Vector2(2, 2)
	return s


static func get_theme() -> Theme:
	if _theme != null:
		return _theme
	var t := Theme.new()
	t.default_font = font()
	t.default_font_size = FONT_PX
	t.set_stylebox("normal", "Button", box(Color(PANEL, 0.92), EDGE))
	t.set_stylebox("hover", "Button", box(PANEL_HI, LANTERN))
	t.set_stylebox("focus", "Button", box(Color(0, 0, 0, 0), LANTERN, 1))
	t.set_stylebox("pressed", "Button", box(Color("1c284d"), LANTERN))
	t.set_stylebox("disabled", "Button", box(Color(PANEL, 0.5), Color("374561")))
	t.set_color("font_color", "Button", PAPER)
	t.set_color("font_hover_color", "Button", GOLD)
	t.set_color("font_focus_color", "Button", GOLD)
	t.set_color("font_disabled_color", "Button", Color("7492ae"))
	t.set_stylebox("panel", "PanelContainer", box(Color(INK, 0.82), EDGE, 1, 4))
	t.set_color("font_color", "Label", PAPER)
	t.set_constant("outline_size", "Label", 0)
	t.set_constant("line_spacing", "Label", 1)
	_theme = t
	return t


## A Label in the pixel font. size: 1, 2 or 3 (x9 px).
static func label(text: String, color: Color = PAPER, scale: int = 1) -> Label:
	var l := Label.new()
	l.text = text.to_upper()
	l.add_theme_font_override("font", font())
	l.add_theme_font_size_override("font_size", FONT_PX * scale)
	l.add_theme_color_override("font_color", color)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l


## Pixel width of a string in the 5x7 font at scale 1 (glyph width + 1 spacing).
static func text_width(text: String) -> int:
	return int(font().get_string_size(text.to_upper(), HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_PX).x)
