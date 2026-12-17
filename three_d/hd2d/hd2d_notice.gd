class_name HD2DNotice
extends CanvasLayer
## HD-2D notification cards on the 480x270 UI grid: a card slides in at the top right with the Essence star, a title
## and one line, holds, and slides out. Cards queue, one at a time. `toast` is the small line at the bottom right
## ("Saved"). Kinds pick the edge colour: contract (sky), summon (gold), fail (slate), info (cream).

const W := 196.0
const H := 36.0
const HOLD := 1.9
const TOP := 42.0  ## below the HUD's two lines
const KINDS := {
	"contract": Color("7cd0ff"),
	"summon": Color("ffe39e"),
	"fail": Color("8a9ab8"),
	"info": Color("f4e8d0"),
}

var shown: Array = []  ## every card shown, for tests and films: [title, line, kind]
var _queue: Array = []
var _busy := false
var _toast: Label


func _ready() -> void:
	layer = 7
	_toast = Label.new()
	_toast.add_theme_color_override(&"font_color", Color(1, 0.96, 0.88))
	_toast.add_theme_color_override(&"font_shadow_color", Color(0, 0, 0, 0.7))
	_toast.modulate.a = 0.0
	add_child(_toast)


func card(title: String, line: String, kind := "info") -> void:
	shown.append([title, line, kind])
	_queue.append([title, line, kind])
	if not _busy:
		_next()


func toast(text: String) -> void:
	_toast.text = text
	_toast.reset_size()
	var vs := get_viewport().get_visible_rect().size
	_toast.position = Vector2(vs.x - _toast.size.x - 8, vs.y - _toast.size.y - 6)
	var tw := _toast.create_tween()
	tw.tween_property(_toast, "modulate:a", 1.0, 0.15)
	tw.tween_interval(1.2)
	tw.tween_property(_toast, "modulate:a", 0.0, 0.4)


func _next() -> void:
	if _queue.is_empty():
		_busy = false
		return
	_busy = true
	var c: Array = _queue.pop_front()
	var edge: Color = KINDS.get(String(c[2]), KINDS["info"])
	var panel := PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.07, 0.08, 0.16, 0.92)
	sb.border_color = edge
	sb.set_border_width_all(1)
	sb.border_width_left = 3
	sb.set_corner_radius_all(2)
	sb.content_margin_left = 6
	sb.content_margin_right = 8
	sb.content_margin_top = 3
	sb.content_margin_bottom = 3
	panel.add_theme_stylebox_override(&"panel", sb)
	panel.custom_minimum_size = Vector2(W, H)
	var row := HBoxContainer.new()
	row.add_theme_constant_override(&"separation", 6)
	panel.add_child(row)
	var icon := TextureRect.new()
	icon.texture = HD2DLight.star_texture()
	icon.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	icon.custom_minimum_size = Vector2(18, 18)
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	if String(c[2]) == "fail":
		icon.modulate = Color(0.6, 0.65, 0.8)
	row.add_child(icon)
	var col := VBoxContainer.new()
	col.add_theme_constant_override(&"separation", 0)
	row.add_child(col)
	var t := Label.new()
	t.text = String(c[0])
	t.add_theme_color_override(&"font_color", edge)
	col.add_child(t)
	var l := Label.new()
	l.text = String(c[1])
	l.add_theme_color_override(&"font_color", Color(1, 0.97, 0.9))
	col.add_child(l)
	panel.position = Vector2(10000, TOP)
	add_child(panel)
	await get_tree().process_frame  # let the labels size the card first
	var vs := get_viewport().get_visible_rect().size
	panel.reset_size()
	var w := maxf(W, panel.size.x)
	var shown_x := vs.x - w - 6
	panel.position = Vector2(vs.x + 4, TOP)
	var tw := panel.create_tween()
	tw.tween_property(panel, "position:x", shown_x, 0.25).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_interval(HOLD if _queue.is_empty() else 1.0)
	tw.tween_property(panel, "position:x", vs.x + 4, 0.2).set_ease(Tween.EASE_IN)
	tw.tween_callback(panel.queue_free)
	tw.tween_callback(_next)
