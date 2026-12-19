class_name HD2DNotice
extends CanvasLayer
## HD-2D notification banners on the 480x270 UI grid, in the shared HD2DUI look: a framed navy banner slides in at
## the top right with a medallion icon, a title and one line, a thin timer line drains along its foot, then it slides
## out. Banners queue, one at a time. `toast` is the small pill at the bottom right ("Saved").
## Kinds pick the accent: contract (sky, linked rings), summon (gold, Essence star), fail (slate, cross),
## info (cream, leaf).

const W := 156.0
const H := 30.0
const HOLD := 1.9
const TOP := 8.0  ## the HUD plate sits top left, so banners can sit high on the right
const KINDS := {
	"contract": Color("7cd0ff"),
	"summon": Color("ffe39e"),
	"fail": Color("8a9ab8"),
	"info": Color("f4e8d0"),
}
const ICONS := {"contract": "seal", "summon": "star", "fail": "cross", "info": "leaf"}

var shown: Array = []  ## every card shown, for tests and films: [title, line, kind]
var _queue: Array = []
var _busy := false
var _toast: Control
var _toast_label: Label
var _toast_tw: Tween


func _ready() -> void:
	layer = 7
	_toast = Control.new()
	_toast.name = "Toast"
	_toast.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_toast.modulate.a = 0.0
	_toast.draw.connect(func() -> void:
		HD2DUI.frame(_toast, Rect2(Vector2.ZERO, _toast.size), HD2DUI.GOLD, 1.0, false))
	add_child(_toast)
	var tick := HD2DUI.icon_rect("check", HD2DUI.HP_HI)
	tick.position = Vector2(7, 4.5)
	_toast.add_child(tick)
	_toast_label = HD2DUI.label("", HD2DUI.CREAM)
	_toast_label.position = Vector2(15, 2.5)
	_toast.add_child(_toast_label)


func card(title: String, line: String, kind := "info") -> void:
	shown.append([title, line, kind])
	_queue.append([title, line, kind])
	if not _busy:
		_next()


func toast(text: String) -> void:
	_toast_label.text = text
	var tw := HD2DUI.font().get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, HD2DUI.FONT_SIZE).x
	_toast.size = Vector2(ceilf(tw) + 23.0, 16.0)
	_toast.queue_redraw()
	var vs := get_viewport().get_visible_rect().size
	_toast.position = Vector2(vs.x - _toast.size.x - 6.0, vs.y - _toast.size.y - 6.0)
	if _toast_tw:
		_toast_tw.kill()
	_toast_tw = _toast.create_tween()
	_toast_tw.tween_property(_toast, "modulate:a", 1.0, 0.15)
	_toast_tw.tween_interval(1.2)
	_toast_tw.tween_property(_toast, "modulate:a", 0.0, 0.4)


## One banner: draws its frame, accent stripe, medallion and timer line; `left` (1 to 0) is the hold time left.
class Banner extends Control:
	var edge := Color.WHITE
	var left := 1.0:
		set(v):
			left = v
			queue_redraw()

	func _draw() -> void:
		var r := Rect2(Vector2.ZERO, size)
		HD2DUI.frame(self, r, edge.lerp(HD2DUI.GOLD, 0.35), 1.0, true)
		draw_rect(Rect2(2.5, 3.0, 1.0, size.y - 6.0), Color(edge, 0.9))  # accent stripe inside the hairline
		var m := Rect2(6.0, (size.y - 20.0) / 2.0, 20.0, 20.0)  # the medallion behind the icon
		HD2DUI.fill_round(self, m, Color(HD2DUI.INK, 0.9), Color(HD2DUI.INK, 0.9), 2.0)
		HD2DUI.fill_round(self, m.grow(-HD2DUI.DOT), Color(edge, 0.22).blend(Color(HD2DUI.PANEL_TOP, 0.6)), Color(HD2DUI.WELL, 0.95), 2.0)
		HD2DUI.hairline(self, m.grow(-1.0), Color(edge, 0.7))
		var tl := Rect2(30.0, size.y - 3.5, size.x - 34.0, HD2DUI.DOT)  # the timer line drains to the left
		draw_rect(tl, Color(HD2DUI.INK, 0.6))
		draw_rect(Rect2(tl.position, Vector2(roundf(tl.size.x * left * 2.0) / 2.0, tl.size.y)), Color(edge, 0.75))


func _next() -> void:
	if _queue.is_empty():
		_busy = false
		return
	_busy = true
	var c: Array = _queue.pop_front()
	var kind := String(c[2])
	var edge: Color = KINDS.get(kind, KINDS["info"])
	var panel := Banner.new()
	panel.edge = edge
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var icon := HD2DUI.icon_rect(ICONS.get(kind, "leaf"), edge if kind != "info" else HD2DUI.GOLD_HI, 1.0)
	icon.position = Vector2(16.0 - icon.size.x / 2.0, H / 2.0 - icon.size.y / 2.0).floor()
	panel.add_child(icon)
	var t := HD2DUI.label(String(c[0]), edge.lerp(HD2DUI.CREAM, 0.3), true)
	t.position = Vector2(31.0, 3.5)
	panel.add_child(t)
	var l := HD2DUI.label(String(c[1]), HD2DUI.CREAM_DIM)
	l.position = Vector2(31.0, 14.0)
	panel.add_child(l)
	var fnt := HD2DUI.font()
	var text_w := maxf(HD2DUI.bold().get_string_size(String(c[0]), HORIZONTAL_ALIGNMENT_LEFT, -1, HD2DUI.FONT_SIZE).x,
		fnt.get_string_size(String(c[1]), HORIZONTAL_ALIGNMENT_LEFT, -1, HD2DUI.FONT_SIZE).x)
	var w := maxf(W, ceilf(text_w) + 41.0)
	panel.size = Vector2(w, H)
	var vs := get_viewport().get_visible_rect().size
	var shown_x := vs.x - w - 6.0
	panel.position = Vector2(vs.x + 4.0, TOP)
	panel.modulate.a = 0.0
	add_child(panel)
	var hold := HOLD if _queue.is_empty() else 1.0
	var tw := panel.create_tween()
	tw.set_parallel(true)
	tw.tween_property(panel, "position:x", shown_x, 0.28).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_property(panel, "modulate:a", 1.0, 0.15)
	tw.chain().tween_property(panel, "left", 0.0, hold)
	tw.chain().tween_property(panel, "position:x", vs.x + 4.0, 0.2).set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_QUAD)
	tw.tween_property(panel, "modulate:a", 0.0, 0.2)
	tw.chain().tween_callback(panel.queue_free)
	tw.tween_callback(_next)
