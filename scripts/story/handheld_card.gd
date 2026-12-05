class_name HandheldCard
extends Control
## v0.6 story: a friend's handheld console held up to you in the home town. Shows the game "Popple" on its
## little screen: kind "popple" = a wild Popple on a lily pad, kind "contract" = a thread of light from a hand
## to the Popple. Data: act1.json opening.home.friends[].handheld {kind, species, caption}. Drawn in code; the
## Popple is its real field sheet. Never takes taps (the talk box behind it reads them).

var kind := "popple"
var caption := ""
var _spr: AnimatedSprite2D
var _cap: Label
var _t := 0.0

const W := 156.0
const H := 104.0


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	size = Vector2(W, H)
	_spr = AnimatedSprite2D.new()
	_spr.position = Vector2(W * 0.62, 62)
	add_child(_spr)
	_cap = UITheme.label("", UITheme.PAPER)
	_cap.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_cap.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_cap.add_theme_stylebox_override("normal", UITheme.box(Color(UITheme.INK, 0.85), Color(0, 0, 0, 0), 0, 3))
	_cap.position = Vector2(-22, H + 4)
	_cap.custom_minimum_size = Vector2(W + 44, 0)
	_cap.size = Vector2(W + 44, 10)
	add_child(_cap)


func show_for(hh: Dictionary) -> void:
	kind = String(hh.get("kind", "popple"))
	caption = String(hh.get("caption", ""))
	_cap.text = caption
	var sp := String(hh.get("species", "froggle"))
	var sheet := ""
	if Game.db and Game.db.has(StringName(sp)):
		sheet = Game.db.get_species(StringName(sp)).sprite_sheet
	if sheet != "" and ResourceLoader.exists(sheet):
		SheetLoader.apply_to(_spr, sheet)
		SheetLoader.play_dir(_spr, ["idle"], "sw")
		_spr.visible = true
	else:
		_spr.visible = false
	visible = true
	modulate.a = 0.0
	create_tween().tween_property(self, "modulate:a", 1.0, 0.25)


func place(vs: Vector2, safe: Rect2, port: bool) -> void:
	if port:
		position = Vector2(roundf((vs.x - W) / 2.0), roundf(safe.position.y + 64.0))
	else:  # beside the friends, not over their heads
		position = Vector2(roundf(safe.end.x - W - 30.0), roundf(safe.position.y + 40.0))


func _process(delta: float) -> void:
	if visible:
		_t += delta
		queue_redraw()


func _draw() -> void:
	# console body
	var body := Rect2(0, 0, W, H)
	draw_rect(body.grow(2), Color(UITheme.INK, 0.6))
	draw_rect(body, Color("e9a3b8") if kind == "popple" else Color("8fb0e0"))
	draw_rect(Rect2(0, 0, W, 2), Color(1, 1, 1, 0.35))
	# d-pad and buttons
	draw_rect(Rect2(8, 48, 14, 4), UITheme.INK)
	draw_rect(Rect2(13, 43, 4, 14), UITheme.INK)
	draw_circle(Vector2(W - 12, 46), 3, UITheme.INK)
	draw_circle(Vector2(W - 18, 54), 3, UITheme.INK)
	# screen
	var scr := Rect2(28, 8, W - 56, H - 22)
	draw_rect(scr.grow(2), UITheme.INK)
	for i in 10:
		var t := float(i) / 10.0
		draw_rect(Rect2(scr.position.x, scr.position.y + scr.size.y * t, scr.size.x, scr.size.y / 10.0 + 1), Color("9fd6e8").lerp(Color("4f9f88"), t))
	draw_string(UITheme.bold(), scr.position + Vector2(4, 10), "POPPLE", HORIZONTAL_ALIGNMENT_LEFT, -1, 9, Color("fff3c8"))
	var pad := Vector2(scr.position.x + scr.size.x * 0.62, scr.end.y - 14)
	draw_set_transform(pad, 0, Vector2(1, 0.35))
	draw_circle(Vector2.ZERO, 18, Color("3f8a52"))
	draw_set_transform(Vector2.ZERO, 0, Vector2.ONE)
	if kind == "contract":
		var hand := Vector2(scr.position.x + 14, scr.end.y - 16)
		draw_rect(Rect2(hand.x - 5, hand.y - 3, 10, 6), Color("f2c8a0"))
		var to := Vector2(_spr.position.x, _spr.position.y - 8)
		var grow := clampf(fmod(_t, 2.5) / 1.2, 0.0, 1.0)
		draw_line(hand, hand.lerp(to, grow), Color(1, 1, 1, 0.9), 1.0)
		draw_circle(hand.lerp(to, grow), 2.5, Color("dff4ff"))
	draw_string(UITheme.font(), Vector2(30, H - 4), "A", HORIZONTAL_ALIGNMENT_LEFT, -1, 9, Color(UITheme.INK, 0.6))
