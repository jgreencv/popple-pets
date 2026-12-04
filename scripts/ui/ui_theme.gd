class_name UITheme
extends RefCounted
## Shared pixel-ish UI theme built in code (palette from the style bible: ink, plaster, lantern).

const INK := Color("1a1220")
const PANEL := Color("2b2a55")
const PANEL_HI := Color("424a8e")
const PAPER := Color("fff3dc")
const LANTERN := Color("ffb466")
const ALLY := Color("6fb7e6")
const FOE := Color("ff7a6a")

static var _theme: Theme


static func box(bg: Color, border: Color, bw: int = 1, pad: int = 3) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = bg
	s.border_color = border
	s.set_border_width_all(bw)
	s.set_content_margin_all(pad)
	s.anti_aliasing = false
	return s


static func get_theme() -> Theme:
	if _theme != null:
		return _theme
	var t := Theme.new()
	t.default_font_size = 8
	t.set_stylebox("normal", "Button", box(Color(PANEL, 0.92), Color("5c5f9a")))
	t.set_stylebox("hover", "Button", box(PANEL_HI, LANTERN))
	t.set_stylebox("focus", "Button", box(Color(0, 0, 0, 0), LANTERN, 1))
	t.set_stylebox("pressed", "Button", box(Color("1c284d"), LANTERN))
	t.set_stylebox("disabled", "Button", box(Color(PANEL, 0.5), Color("374561")))
	t.set_color("font_color", "Button", PAPER)
	t.set_color("font_hover_color", "Button", Color("ffe9b0"))
	t.set_color("font_focus_color", "Button", Color("ffe9b0"))
	t.set_color("font_disabled_color", "Button", Color("7492ae"))
	t.set_stylebox("panel", "PanelContainer", box(Color(INK, 0.82), Color("5c5f9a"), 1, 4))
	t.set_color("font_color", "Label", PAPER)
	t.set_color("font_outline_color", "Label", INK)
	t.set_constant("outline_size", "Label", 2)
	_theme = t
	return t
