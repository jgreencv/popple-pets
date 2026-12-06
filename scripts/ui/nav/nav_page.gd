class_name NavPage
extends Control
## One screen of the menu. The shell sets `shell`, `route`, position and size, then calls on_enter, build, relayout.
## v0.6 navigation (farm/navigation/NAV-SPEC.md section 5). The base class is a working list page: it draws `rows`
## (28 high, `sub` on a second line, a FOCUS bar on `sel`) and, when there is room, a detail pane on the right.
## A rows-only page needs only `build()`. Custom pages override `_draw()` and the input hooks.
## Touch rule (section 4): single taps everywhere. A tap on a row acts at once; only rows flagged `confirm`
## (Title screen, Load game) ask first: the first tap turns the sub into "Tap again to <verb>", a second tap acts.
enum Drag { BEGIN, MOVE, END, CANCEL }
var shell: GameMenu
var route := ""                # "bag", "scroll/skills"
var rows: Array = []           # [{text, sub, color: Color, act: Callable, confirm: bool, disabled: bool, icon: Texture2D, badge: String, verb: String}]
var sel := 0                   # focused row / cell
var scroll := 0.0              # body scroll in units, clamped by the shell to content_height() - size.y
var portrait := false

const ROW_H := 28.0            ## list row height (hit and drawn)
const ROW_PITCH := 30.0        ## row step: 2 units of air, so neighbouring hit rects never touch
const DETAIL_W := 168.0        ## landscape detail pane width (only when the page is wide enough)
var _touched := -1             ## a `confirm` row the last tap armed (a second tap on it acts; no timer)


func _init() -> void:
	clip_contents = true
	mouse_filter = Control.MOUSE_FILTER_IGNORE  # the shell reads the pointer and calls on_tap / on_hover / on_drag


func on_enter(_arg: String = "") -> void: pass      # arg: optional focus hint, e.g. a slot id or a Popple uid
func on_leave() -> void: pass                        # drop picks, pickers and drags


func build() -> void:                                # re-read Game into rows / the page model; idempotent
	sel = clampi(sel, 0, maxi(0, rows.size() - 1))
	queue_redraw()


func relayout(p_size: Vector2, p_portrait: bool) -> void:
	portrait = p_portrait
	size = p_size
	queue_redraw()


## actions: up down left right confirm cancel slot_1 slot_2 slot_3 aux_1 aux_2 aux_toggle. true = used.
## The base class moves `sel` over `rows` on up / down and calls activate(sel) on confirm.
func handle_action(action: StringName, _event: InputEvent = null) -> bool:
	if rows.is_empty():
		return false
	match action:
		&"up":
			sel = posmod(sel - 1, rows.size())
		&"down":
			sel = posmod(sel + 1, rows.size())
		&"confirm":
			activate(sel)
			return true
		_:
			return false
	_touched = -1
	keep_visible(row_rect(sel))
	queue_redraw()
	return true


## Page-local point of a finished single tap. Base: the row acts at once; a `confirm` row asks first (section 4).
func on_tap(pos: Vector2) -> bool:
	for i in rows.size():
		if row_rect(i).has_point(pos):
			var r: Dictionary = rows[i]
			if bool(r.get("confirm", false)) and not (i == sel and _touched == i) and not bool(r.get("disabled", false)):
				sel = i
				_touched = i  # armed: the sub now reads "Tap again to <verb>"
			else:
				sel = i
				_touched = -1
				activate(i)
			queue_redraw()
			return true
	return false


## The sub line of row i: a `confirm` row armed by a tap asks for the second tap.
func row_sub(i: int) -> String:
	if i < 0 or i >= rows.size():
		return ""
	var r: Dictionary = rows[i]
	if i == _touched and bool(r.get("confirm", false)):
		return "Tap again to %s" % String(r.get("verb", "select")).to_lower()
	return String(r.get("sub", ""))


func on_hover(_pos: Vector2) -> void: pass
func can_drag_at(_pos: Vector2) -> bool: return false
func on_drag(_phase: Drag, _pos: Vector2) -> void: pass
func on_back() -> bool: return false                 # true = the page used the cancel (left a picker)


func activate(i: int) -> void:                       # base: call rows[i].act when present and not disabled, then build()
	if i < 0 or i >= rows.size():
		return
	var r: Dictionary = rows[i]
	if bool(r.get("disabled", false)):
		return
	var act: Variant = r.get("act")
	if act is Callable and (act as Callable).is_valid():
		(act as Callable).call()
	if is_inside_tree():
		rebuild()


func confirm_label() -> String:                      # "" hides the Confirm button
	if sel < 0 or sel >= rows.size():
		return ""
	var r: Dictionary = rows[sel]
	if bool(r.get("disabled", false)) or not (r.get("act") is Callable):
		return ""
	return String(r.get("verb", "Select"))


func footer_hint(touch: bool) -> String:
	if touch:
		return "Tap a row" if not rows.is_empty() else ""
	return "W / S  move    J  select    Q / E  section    K  back"


func content_height() -> float:                      # taller than size.y = the shell scrolls the page
	return maxf(size.y, rows.size() * ROW_PITCH + 4.0)


func wants_slot_keys() -> bool: return false


func row_rect(i: int) -> Rect2:                      # page-local, already scrolled; used for taps and by tests
	if i < 0 or i >= rows.size():
		return Rect2()
	return Rect2(0, 2 + i * ROW_PITCH - scroll, _list_w(), ROW_H)


func say(text: String) -> void:                      # 2-second message in the footer
	if shell:
		shell.say(text)


# ---------- helpers for subclasses ----------

## build() plus the rows other farms registered for this route (NavRegistry.register_rows). The shell calls this.
func rebuild() -> void:
	build()
	var extra := NavRegistry.extra_rows(route)
	if not extra.is_empty():
		rows.append_array(extra)
		sel = clampi(sel, 0, maxi(0, rows.size() - 1))
		queue_redraw()


## Scrolls so that page-local rect `r` (already scrolled) is fully visible.
func keep_visible(r: Rect2) -> void:
	if r.size == Vector2.ZERO:
		return
	var top := r.position.y + scroll
	if r.position.y < 0.0:
		scroll = maxf(0.0, top - 2.0)
	elif r.end.y > size.y:
		scroll = top + r.size.y - size.y + 2.0
	scroll = clampf(scroll, 0.0, maxf(0.0, content_height() - size.y))


func touch() -> bool:
	return Layout.touch_ui


func _has_detail() -> bool:
	return not portrait and size.x >= 360.0


func _list_w() -> float:
	return size.x - DETAIL_W - 8.0 if _has_detail() else size.x


# ---------- base drawing: lacquer list + detail pane ----------

func _draw() -> void:
	draw_rows()
	if _has_detail():
		draw_detail(Rect2(_list_w() + 8.0, 0, DETAIL_W, size.y))


func draw_rows() -> void:
	for i in rows.size():
		var rr := row_rect(i)
		if rr.end.y < 0.0 or rr.position.y > size.y:
			continue
		draw_row(rr, rows[i], i == sel, row_sub(i))


func draw_row(rr: Rect2, r: Dictionary, on: bool, sub_text: Variant = null) -> void:
	var dis := bool(r.get("disabled", false))
	draw_rect(rr, Color(UITheme.LACQUER, 0.9) if not on else Color(UITheme.PANEL, 0.95))
	draw_rect(Rect2(rr.position, Vector2(rr.size.x, 1)), Color(UITheme.EDGE, 0.5))
	if on:
		draw_rect(Rect2(rr.position, Vector2(3, rr.size.y)), UITheme.FOCUS)
		draw_rect(rr, Color(UITheme.FOCUS, 0.8), false, 1.0)
	var x := rr.position.x + 8.0
	var ic: Variant = r.get("icon")
	if ic is Texture2D:
		var t := ic as Texture2D
		var s := minf(20.0 / maxf(1.0, t.get_height()), 1.0)
		draw_texture_rect(t, Rect2(Vector2(x, rr.position.y + 4), t.get_size() * s), false)
		x += 24.0
	var col: Color = r.get("color", UITheme.PAPER)
	if dis:
		col = Color(col, 0.45)
	var sub := String(r.get("sub", "")) if sub_text == null else String(sub_text)
	var armed := sub_text != null and sub != String(r.get("sub", ""))
	var ty := rr.position.y + (3.0 if sub != "" else 9.0)
	NavFrame.text(self, Vector2(x, ty), String(r.get("text", "")), col)
	if sub != "":
		NavFrame.text(self, Vector2(x, ty + 12), _fit(sub, rr.end.x - x - 6.0), UITheme.GOLD if armed else Color(UITheme.MUTED, 0.5 if dis else 1.0))
	var badge := String(r.get("badge", ""))
	if badge != "":
		var bw := UITheme.text_width(badge) + 8.0
		var br := Rect2(rr.end.x - bw - 6.0, rr.position.y + 7, bw, 13)
		draw_rect(br, Color(UITheme.SEAL, 0.9))
		NavFrame.text(self, br.position + Vector2(4, 1), badge, UITheme.PAPER)


## The detail pane of the selected row (landscape list pages).
func draw_detail(r: Rect2) -> void:
	draw_rect(r, Color(UITheme.LACQUER, 0.7))
	draw_rect(Rect2(r.position, Vector2(r.size.x, 1)), UITheme.GOLD)
	if sel < 0 or sel >= rows.size():
		return
	var row: Dictionary = rows[sel]
	var y := r.position.y + 8.0
	y = NavFrame.wrap(self, Vector2(r.position.x + 8, y), r.size.x - 16, String(row.get("text", "")), UITheme.GOLD, 3)
	var sub := row_sub(sel)
	if sub != "":
		NavFrame.wrap(self, Vector2(r.position.x + 8, y + 4), r.size.x - 16, sub, UITheme.PAPER, 8)


## Cuts `s` with an ellipsis to fit `w` units.
static func _fit(s: String, w: float) -> String:
	if UITheme.text_width(s) <= w:
		return s
	var t := s
	while t.length() > 1 and UITheme.text_width(t + "..") > w:
		t = t.left(t.length() - 1)
	return t + ".."
