class_name ContractCeremony
extends CanvasLayer
## v0.5 lane C: the Light Contract animation, drawn in code on the screen grid (hard pixels, no blur).
## Success: the Essence (a blue star) rises out of the Popple and spirals into the hero's hand, a ring of light
## opens at the hand, the Popple's name card slides in with a short sparkle, then slides out (about 2.3 s).
## Failure: the star rises, wobbles and fizzles into falling motes (about 1.5 s).
## One tap, click or key skips it (Ceremony.SKIP_GUARD ignores the tap that started it). Timings: Ceremony.

signal done

## The Essence star, 9 x 9: A edge (deep blue), B body (sky blue), W core (white).
const STAR := [
	"....A....",
	"....A....",
	"...ABA...",
	"..ABWBA..",
	"AABWWWBAA",
	"..ABWBA..",
	"...ABA...",
	"....A....",
	"....A....",
]
const STAR_COLORS := {"A": Color("2a6ad8"), "B": Color("7cd0ff"), "W": Color("f4fbff")}
const DIM_COLORS := {"A": Color("4a5a78"), "B": Color("8a9ab8"), "W": Color("c8d0e0")}
const RING := Color("fff3c8")
const RING_IN := Color("9fd8ff")

var _ok := true
var _t := 0.0
var _end := 2.0
var _running := false
var _w: Node2D
var _hero: Node2D
var _from := Vector2.ZERO  ## the Popple (world)
var _info: Dictionary = {}
var _portrait: Texture2D
var _trail: Array[Vector2] = []
var _c: Control
var _sparks: Array = []  ## [{p: Vector2 (card-relative or screen), at: float}]


func _ready() -> void:
	layer = 31
	process_mode = Node.PROCESS_MODE_ALWAYS
	_c = Control.new()
	_c.set_anchors_preset(Control.PRESET_FULL_RECT)
	_c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_c.draw.connect(_draw_all)
	add_child(_c)


## Plays the animation and returns when it ends or is skipped. info: {name, level, species: PoppleSpecies, where}.
func play(w: Node2D, hero: Node2D, ok: bool, info: Dictionary = {}) -> void:
	_w = w
	_hero = hero
	_ok = ok
	_info = info
	_t = 0.0
	_end = Ceremony.contract_total(ok)
	_from = w.global_position + Vector2(0, -8) if is_instance_valid(w) else hero.global_position
	_trail.clear()
	_portrait = null
	var sp: PoppleSpecies = info.get("species")
	if ok and sp:
		_portrait = SheetLoader.portrait(PoppleLook.sheet_for(sp), sp.height_px)
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	_sparks.clear()
	for i in 7:
		_sparks.append({"p": Vector2(rng.randf_range(-0.5, 0.5), rng.randf_range(-0.6, 0.6)), "at": rng.randf_range(0.0, 0.35), "k": i})
	_running = true
	if ok:
		Music.play_event("contract_success")  # v0.6 music: the Light Contract jingle
	print("[popple] contract ceremony %s" % ("success" if ok else "fizzle"))
	await done


func is_running() -> bool:
	return _running


func skip() -> void:
	if _running:
		_finish(true)


func _finish(skipped := false) -> void:
	_running = false
	_t = _end
	if is_instance_valid(_w) and _ok:
		_w.modulate = Color(1, 1, 1, 0.25)
	_c.queue_redraw()
	if skipped:
		print("[popple] contract ceremony skipped")
	done.emit()


func _process(delta: float) -> void:
	if not _running:
		return
	_t += delta
	if _t >= _end:
		_finish()
		return
	if _ok and is_instance_valid(_w):
		# the Popple brightens into light while its Essence leaves
		var m := Ceremony.contract_marks()
		var u := clampf(_t / float(m["arrive"]), 0.0, 1.0)
		_w.modulate = Color(1.0 + u * 1.2, 1.0 + u * 1.1, 1.0 + u * 1.4, 1.0 - u * 0.75)
	_c.queue_redraw()


func _input(event: InputEvent) -> void:
	if not _running or not Ceremony.can_skip(_t):
		return
	var press := false
	if event is InputEventKey:
		press = (event as InputEventKey).pressed and not (event as InputEventKey).echo
	elif event is InputEventMouseButton:
		press = (event as InputEventMouseButton).pressed
	elif event is InputEventScreenTouch:
		press = (event as InputEventScreenTouch).pressed
	elif event is InputEventJoypadButton:
		press = (event as InputEventJoypadButton).pressed
	if press:
		get_viewport().set_input_as_handled()
		skip()


# ---------- drawing ----------

func _screen(world: Vector2) -> Vector2:
	if not is_instance_valid(_hero):
		return world
	return (_hero.get_viewport().get_canvas_transform() * world).round()


func _hand() -> Vector2:
	if not is_instance_valid(_hero):
		return Vector2.ZERO
	var hf := int(_hero.get("hface")) if _hero.get("hface") != null else 1
	return _screen(_hero.global_position + Vector2(6 * hf, -20))


func _draw_star(p: Vector2, px: float, palette: Dictionary, alpha: float = 1.0) -> void:
	var o := (p - Vector2(4.5, 4.5) * px).round()
	for y in STAR.size():
		var row: String = STAR[y]
		for x in row.length():
			var ch := row[x]
			if ch == ".":
				continue
			_c.draw_rect(Rect2(o + Vector2(x, y) * px, Vector2(px, px)), Color(palette[ch], alpha))


## A 4-point sparkle: a plus of `r` units with a bright centre (r 0 = a single dot).
func _draw_sparkle(p: Vector2, r: int, col: Color) -> void:
	p = p.round()
	_c.draw_rect(Rect2(p, Vector2(1, 1)), Color.WHITE)
	for i in range(1, r + 1):
		var c2 := Color(col, 1.0 if i < r else 0.6)
		for d in [Vector2(i, 0), Vector2(-i, 0), Vector2(0, i), Vector2(0, -i)]:
			_c.draw_rect(Rect2(p + d, Vector2(1, 1)), c2)


func _draw_all() -> void:
	if not _running:
		return
	if _ok:
		_draw_success()
	else:
		_draw_fizzle()


func _draw_success() -> void:
	var m := Ceremony.contract_marks()
	var from := _screen(_from)
	var hand := _hand()
	var t := _t
	# 1. rise: the star lifts out of the Popple, growing
	if t < m["arrive"]:
		var p: Vector2
		var px := 2.0
		if t < m["rise"]:
			var u: float = t / float(m["rise"])
			p = (from + Vector2(0, -10.0 * u)).round()
			px = 1.0 if u < 0.4 else 2.0
		else:
			var u2: float = (t - float(m["rise"])) / float(Ceremony.CONTRACT["spiral"])
			p = Ceremony.spiral_point(from + Vector2(0, -10), hand, u2)
			px = 2.0 if u2 < 0.55 else 1.0
		_trail.append(p)
		if _trail.size() > 10:
			_trail.pop_front()
		for i in _trail.size():
			var a := 0.25 + 0.5 * float(i) / float(_trail.size())
			_c.draw_rect(Rect2(_trail[i], Vector2(1, 1)), Color(STAR_COLORS["B"], snappedf(a, 0.25)))
		var twinkle := 1.0 if int(t * 20.0) % 2 == 0 else 0.85
		_draw_star(p, px, STAR_COLORS, twinkle)
	# 2. ring of light at the hand
	var ring_t: float = t - float(m["arrive"])
	if ring_t >= 0.0 and ring_t < float(Ceremony.CONTRACT["ring"]):
		var u3: float = ring_t / float(Ceremony.CONTRACT["ring"])
		var k := 1.0 - (1.0 - u3) * (1.0 - u3)
		var r := roundf(3.0 + 41.0 * k)
		var a3 := snappedf(1.0 - u3, 0.25)
		_c.draw_arc(hand, r, 0, TAU, 48, Color(RING, a3), 2.0, false)
		if r > 8.0:
			_c.draw_arc(hand, r - 5.0, 0, TAU, 40, Color(RING_IN, a3 * 0.75), 1.0, false)
		# eight light rays
		for i in 8:
			var d := Vector2.RIGHT.rotated(i * TAU / 8.0)
			_c.draw_rect(Rect2((hand + d * (r + 3.0)).round(), Vector2(1, 1)), Color(RING, a3))
		if u3 < 0.35:
			_c.draw_rect(Rect2(hand - Vector2(2, 2), Vector2(4, 4)), Color.WHITE)
	# the hand keeps a small glow after the star arrives
	if t >= m["arrive"] and t < m["leave"]:
		_draw_sparkle(hand, 1 + int(t * 8.0) % 2, STAR_COLORS["B"])
	# 3. the name card
	var s := Ceremony.card_slide(t)
	if s > 0.0:
		_draw_card(s, t - float(m["shown"]))


func _card_rect(s: float) -> Rect2:
	var vs := Layout.size()
	var sz := Vector2(176, 40)
	# portrait: under the toast line, clear of the touch cluster on the lower right; landscape: below the hero
	var y := roundf(Layout.safe().position.y + 84.0) if Layout.is_portrait() else roundf(vs.y * 0.66)
	var x_in := roundf((vs.x - sz.x) / 2.0)
	var x := roundf(lerpf(-sz.x - 4.0, x_in, s))
	return Rect2(Vector2(x, y), sz)


func _draw_card(s: float, since_shown: float) -> void:
	var r := _card_rect(s)
	var f := UITheme.font()
	var fb := UITheme.bold()
	_c.draw_rect(Rect2(r.position + Vector2(2, 2), r.size), Color(0, 0, 0, 0.35))
	_c.draw_rect(r, Color(UITheme.INK, 0.94))
	_c.draw_rect(Rect2(r.position, Vector2(r.size.x, 2)), UITheme.GOLD)
	_c.draw_rect(r, Color(UITheme.EDGE, 0.9), false, 1.0)
	# the portrait in a small light frame
	var pf := Rect2(r.position + Vector2(5, 6), Vector2(28, 28))
	_c.draw_rect(pf, Color("2b2440"))
	_c.draw_rect(pf, Color(RING_IN, 0.8), false, 1.0)
	if _portrait:
		var ps := SheetLoader.portrait_size(_portrait)
		_c.draw_texture_rect(_portrait, Rect2((pf.get_center() - ps / 2.0).round(), ps), false)
	var nm := String(_info.get("name", "Popple"))
	var lv := int(_info.get("level", 0))
	var x := r.position.x + 40.0
	_c.draw_string(f, Vector2(x, r.position.y + 12), "Light Contract!", HORIZONTAL_ALIGNMENT_LEFT, -1, 9, UITheme.GOLD)
	_c.draw_string(fb, Vector2(x, r.position.y + 23), nm + ("  Lv %d" % lv if lv > 0 else ""), HORIZONTAL_ALIGNMENT_LEFT, -1, 9, UITheme.PAPER)
	var where := "joins your party" if String(_info.get("where", "party")) == "party" else "joins the Harvest"
	_c.draw_string(f, Vector2(x, r.position.y + 34), where, HORIZONTAL_ALIGNMENT_LEFT, -1, 9, Color("bfe6ff"))
	# a short sparkle once the card has landed
	if since_shown >= 0.0 and since_shown < float(Ceremony.CONTRACT["sparkle"]) + 0.35:
		for sp in _sparks:
			var local: float = since_shown - float(sp["at"])
			if local < 0.0 or local > 0.35:
				continue
			var size := 3 if local < 0.1 else (2 if local < 0.2 else (1 if local < 0.3 else 0))
			var off: Vector2 = sp["p"]
			var p := r.get_center() + Vector2(off.x * (r.size.x + 18.0), off.y * (r.size.y + 14.0))
			_draw_sparkle(p, size, UITheme.GOLD if int(sp["k"]) % 2 == 0 else STAR_COLORS["B"])


func _draw_fizzle() -> void:
	var from := _screen(_from) + Vector2(0, -2)
	var t := _t
	var rise: float = Ceremony.FIZZLE["rise"]
	var wob: float = Ceremony.FIZZLE["wobble"]
	var fiz: float = Ceremony.FIZZLE["fizzle"]
	var top := from + Vector2(0, -16)
	if t < rise + wob:
		var p: Vector2
		var flick := 1.0
		var pal := STAR_COLORS
		if t < rise:
			p = from.lerp(top, t / rise).round()
		else:
			var u := (t - rise) / wob
			p = (top + Vector2(roundf(sin(u * TAU * 3.0) * 2.0 * (1.0 - u * 0.5)), 0)).round()
			flick = 1.0 if int(t * 24.0) % 3 != 0 else 0.4
			if u > 0.5:
				pal = DIM_COLORS
		_draw_star(p, 1.0, pal, flick)
		return
	# fizzle: eight motes drift out and fall, fading in steps; a tiny grey puff ring
	var u2 := clampf((t - rise - wob) / fiz, 0.0, 1.0)
	var a := snappedf(1.0 - u2, 0.25)
	for i in 8:
		var d := Vector2.RIGHT.rotated(i * TAU / 8.0 + 0.3)
		var p2 := top + d * (3.0 + 9.0 * u2) + Vector2(0, 14.0 * u2 * u2)
		_c.draw_rect(Rect2(p2.round(), Vector2(1, 1)), Color(DIM_COLORS["B"] if i % 2 == 0 else STAR_COLORS["A"], a))
	if u2 < 0.4:
		_c.draw_arc(top, roundf(2.0 + 8.0 * u2 / 0.4), 0, TAU, 20, Color(DIM_COLORS["W"], snappedf(0.8 - u2 * 2.0, 0.25)), 1.0, false)
