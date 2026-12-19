class_name HD2DHud
extends Control
## The HD-2D slice's top-left HUD plate in the shared HD2DUI look. Line one: a sun, low sun or moon for the time of
## day, the hero's name, the clock. Line two: a pin and the place, and a small play mark while the day runs (T).
## Under a gold hairline: HP as a slim bar with the number, then the three Chain slots as framed pips that fill with
## the move's initial and colour as you chain. An EXP chip hangs under the plate when gear gives a bonus.

const W := 150.0
const H := 42.0
const MOVE_COLORS := {"S": Color("ff8a6e"), "L": Color("7cd0ff"), "C": Color("ffd27a")}

var text := ""  ## a plain-text copy of what the plate shows (tests and logs)
var _key := ""
var _hp := 1.0
var _links: Array = ["", "", ""]
var _tod_icon: TextureRect
var _name: Label
var _clock: Label
var _place: Label
var _play: TextureRect
var _hp_num: Label
var _pips: Array[Label] = []
var _exp: Control
var _exp_label: Label


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	position = Vector2(6, 6)
	size = Vector2(W, H)
	_tod_icon = HD2DUI.icon_rect("sun", HD2DUI.GOLD_HI, 1.0)
	_tod_icon.position = Vector2(6, 4)
	add_child(_tod_icon)
	_name = HD2DUI.label("", HD2DUI.CREAM, true)
	_name.position = Vector2(18, 3)
	add_child(_name)
	_clock = HD2DUI.label("", HD2DUI.GOLD_HI)
	_clock.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_clock.position = Vector2(W - 66, 3)
	_clock.size = Vector2(59, 11)
	add_child(_clock)
	var pin := HD2DUI.icon_rect("pin", HD2DUI.CORAL, 1.0)
	pin.position = Vector2(7, 15)
	add_child(pin)
	_place = HD2DUI.label("", HD2DUI.CREAM_DIM)
	_place.position = Vector2(18, 14)
	add_child(_place)
	_play = HD2DUI.icon_rect("play", HD2DUI.GOLD, HD2DUI.DOT)
	_play.position = Vector2(W - 10, 17)
	_play.visible = false
	add_child(_play)
	var hp := HD2DUI.label("HP", HD2DUI.GOLD, true)
	hp.position = Vector2(7, 28.5)
	add_child(hp)
	_hp_num = HD2DUI.label("", HD2DUI.CREAM)
	_hp_num.position = Vector2(71, 28.5)
	add_child(_hp_num)
	for i in 3:
		var l := HD2DUI.label("", HD2DUI.INK, true, false)
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		l.position = _pip_rect(i).position + Vector2(0, -1.0)
		l.size = Vector2(_pip_rect(i).size.x, 11)
		add_child(l)
		_pips.append(l)
	_exp = Control.new()
	_exp.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_exp.position = Vector2(0, H + 3)
	_exp.visible = false
	_exp.draw.connect(func() -> void: HD2DUI.frame(_exp, Rect2(Vector2.ZERO, _exp.size), HD2DUI.GOLD, 1.0, false))
	add_child(_exp)
	_exp_label = HD2DUI.label("", HD2DUI.GOLD_HI)
	_exp_label.position = Vector2(7, 2.5)
	_exp.add_child(_exp_label)


func _pip_rect(i: int) -> Rect2:
	return Rect2(W - 41.0 + i * 12.0, 29.5, 10.0, 9.0)


func _bar_rect() -> Rect2:
	return Rect2(20.0, 32.0, 48.0, 4.0)


## Update the plate; cheap when nothing changed. `links` holds up to three chained move names.
func show_state(hero_name: String, place: String, clock: String, tod: float, playing: bool, hp: float, max_hp: float,
		links: Array, exp_bonus := 0) -> void:
	var names := ["", "", ""]
	for i in mini(links.size(), 3):
		names[i] = String(links[i])
	var key := "%s|%s|%s|%.2f|%s|%d/%d|%s|%d" % [hero_name, place, clock, tod, playing, int(hp), int(max_hp), ",".join(names), exp_bonus]
	if key == _key:
		return
	_key = key
	_name.text = hero_name
	_clock.text = clock
	_place.text = place
	_play.visible = playing
	var ic := "sun" if tod < 0.55 else ("dusk" if tod < 0.86 else "moon")
	_tod_icon.texture = HD2DUI.icon(ic, HD2DUI.GOLD_HI if ic != "moon" else Color("cfe0ff"))
	_hp = clampf(hp / maxf(max_hp, 1.0), 0.0, 1.0)
	_hp_num.text = "%d/%d" % [int(hp), int(max_hp)]
	_links = names
	for i in 3:
		_pips[i].text = names[i].substr(0, 1).to_upper()
	_exp.visible = exp_bonus > 0
	if exp_bonus > 0:
		_exp_label.text = "EXP +%d%%" % exp_bonus
		var tw := HD2DUI.font().get_string_size(_exp_label.text, HORIZONTAL_ALIGNMENT_LEFT, -1, HD2DUI.FONT_SIZE).x
		_exp.size = Vector2(ceilf(tw) + 14.0, 15.0)
		_exp.queue_redraw()
	text = "%s  %s  %s%s\nHP %d/%d   Chain %s" % [hero_name, place, clock, "  (T: playing)" if playing else "",
		int(hp), int(max_hp), " ".join(names.map(func(n: String) -> String: return "[%s]" % (n if n != "" else "   ")))]
	if exp_bonus > 0:
		text += "   EXP +%d%%" % exp_bonus
	queue_redraw()


func _draw() -> void:
	HD2DUI.frame(self, Rect2(Vector2.ZERO, size))
	draw_rect(Rect2(6.0, 26.0, W - 12.0, HD2DUI.DOT), Color(HD2DUI.GOLD, 0.28))  # divider
	# HP bar: an inset track, a two-tone fill (amber then red when low), a bright top edge
	var b := _bar_rect()
	HD2DUI.well(self, b.grow(1.0), Color(HD2DUI.GOLD, 0.3))
	var fw := roundf(b.size.x * _hp * 2.0) / 2.0
	if fw > 0.0:
		var hi := HD2DUI.HP_HI
		var lo := HD2DUI.HP_LO
		if _hp < 0.25:
			hi = Color("ff8a6e")
			lo = Color("a83a3a")
		elif _hp < 0.5:
			hi = Color("ffd27a")
			lo = Color("b07a2a")
		HD2DUI.fill_round(self, Rect2(b.position, Vector2(fw, b.size.y)), hi, lo, HD2DUI.DOT)
		draw_rect(Rect2(b.position.x + HD2DUI.DOT, b.position.y, maxf(fw - 1.0, 0.0), HD2DUI.DOT), Color(1, 1, 1, 0.35))
	# Chain pips with small links between them
	for i in 3:
		var r := _pip_rect(i)
		if i > 0:
			draw_rect(Rect2(r.position.x - 2.0, r.position.y + r.size.y / 2.0 - HD2DUI.DOT, 2.0, 1.0), Color(HD2DUI.GOLD, 0.45))
		var n: String = _links[i]
		if n == "":
			HD2DUI.well(self, r, Color(HD2DUI.GOLD, 0.45))
		else:
			var c: Color = MOVE_COLORS.get(n.substr(0, 1).to_upper(), HD2DUI.ROSE)
			HD2DUI.fill_round(self, r, Color(HD2DUI.INK, 0.95), Color(HD2DUI.INK, 0.95), 1.0)
			HD2DUI.fill_round(self, r.grow(-HD2DUI.DOT), c.lightened(0.25), c.darkened(0.2), 1.0)
			draw_rect(Rect2(r.position.x + 1.5, r.position.y + 1.0, r.size.x - 3.0, HD2DUI.DOT), Color(1, 1, 1, 0.45))
