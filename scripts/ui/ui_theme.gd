class_name UITheme
extends RefCounted
## Shared pixel UI theme built in code (palette from the style bible: ink, plaster, lantern).
## v0.4 type: the DotGothic16 pixel font (OFL, assets/fonts/OFL-DotGothic16.txt) baked by tools/make_ui_font.py
## on the 960x540 pixel grid. font_size 9 (FONT_PX) draws it at native 960x540 pixels: crisp mixed-case text
## with twice the detail of the old 5x7 font in the same line height. font_size 18 (FONT_BIG) is the same
## glyphs pixel-doubled, the chunky 1995 display size for titles. Regular, bold, outlined and ink variants.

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
const FONT_PX := 9  ## body: native 960x540 pixels
const FONT_BIG := 18  ## display: pixel-doubled
const FONT_HUGE := 27  ## (legacy name) maps to the display size
const FOCUS := Color("ffd27a")  ## keyboard / pad focus ring
const HOVER := Color("fff3dc")  ## mouse hover edge
## v0.6 nav: "lantern lacquer" palette (NAV-SPEC section 2; moved from the private constants in menus.gd).
const LACQUER := Color("1d1830")
const WOOD := Color("4a2620")
const WOOD_HI := Color("7a3a2a")
const PAPER_DEEP := Color("f3e2c0")
const INK_SOFT := Color("6a4a5a")
const SEAL := Color("b8443a")
const GOOD := Color("8fe08a")
const BAD := Color("ff7a6a")

static var _theme: Theme
static var _fonts: Dictionary = {}


static func font() -> FontFile:
	return _font_named("ui")


## No outline: ink on paper (the Popple Scroll).
static func ink_font() -> FontFile:
	return _font_named("ui_ink")


static func bold() -> FontFile:
	return _font_named("ui_bold")


static func bold_ink() -> FontFile:
	return _font_named("ui_bold_ink")


static func _font_named(n: String) -> FontFile:
	if not _fonts.has(n):
		_fonts[n] = _load("res://assets/fonts/%s.fnt" % n)
	return _fonts[n]


static func _load(path: String) -> FontFile:
	var f: FontFile = load(path)
	f.fixed_size = 18  ## the glyphs are 2x detail: font_size 9 = 0.5 scale = native 960x540 pixels
	f.fixed_size_scale_mode = TextServer.FIXED_SIZE_SCALE_ENABLED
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


## A Label in the pixel font. scale 1 = body, 2 = display (pixel-doubled). Mixed case (v0.4).
static func label(text: String, color: Color = PAPER, scale: int = 1, is_bold := false) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_override("font", bold() if is_bold else font())
	l.add_theme_font_size_override("font_size", FONT_PX * mini(scale, 2))
	l.add_theme_color_override("font_color", color)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l


## Width of a string at body size, in UI units (may be a half unit: one native pixel).
static func text_width(text: String, f: Font = null, size: int = FONT_PX) -> float:
	return (f if f else font()).get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
