class_name EvolutionScene
extends CanvasLayer
## v0.5 lane C: the evolution animation. The field dims, the Popple stands in a pool of light and turns into a white
## silhouette that swaps between its old and new form, faster and faster (Ceremony.flash_schedule), then a burst of
## light, the new form in colour and "Froggle became Nimbuffle!". Pixel-crisp: whole-pixel sprite scale, hard rays.
## One tap, click or key skips to the reveal; another ends it (or it ends on its own after the hold).
## The evolution itself is applied before this plays (Game.evolve_popple), so skipping never loses it.
## Start it with EvolutionScene.run(tree, result): `result` is Game.evolve_popple()'s dictionary.

signal done

const SPRITE_ZOOM := 3.0  ## whole window pixels per sheet pixel at the 2x stretch (sheet scale x this)
const RAY := Color("fff3c8")
const POOL := Color("9fd8ff")

var _old: PoppleSpecies
var _new: PoppleSpecies
var _name_old := ""
var _name_new := ""
var _t := 0.0
var _sched := PackedFloat32Array()
var _marks: Dictionary = {}
var _running := false
var _was_paused := false
var _bg: Control
var _fg: Control
var _stage: Node2D
var _spr_old: AnimatedSprite2D
var _spr_new: AnimatedSprite2D
var _mat_old: ShaderMaterial
var _mat_new: ShaderMaterial


## Adds an EvolutionScene to the current scene, plays it and frees it. Returns when it is over.
static func run(tree: SceneTree, result: Dictionary, nickname: String = "") -> void:
	if not bool(result.get("ok", false)):
		return
	var e := EvolutionScene.new()
	tree.current_scene.add_child(e)
	await e.play(result["from"], result["to"], nickname)
	e.queue_free()


func _ready() -> void:
	layer = 45
	process_mode = Node.PROCESS_MODE_ALWAYS
	_bg = Control.new()
	_bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	_bg.mouse_filter = Control.MOUSE_FILTER_STOP  # the field and menus underneath get no taps
	_bg.draw.connect(_draw_bg)
	add_child(_bg)
	_stage = Node2D.new()
	add_child(_stage)
	_fg = Control.new()
	_fg.set_anchors_preset(Control.PRESET_FULL_RECT)
	_fg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_fg.draw.connect(_draw_fg)
	add_child(_fg)


func play(old_sp: PoppleSpecies, new_sp: PoppleSpecies, nickname: String = "") -> void:
	_old = old_sp
	_new = new_sp
	_name_old = nickname if nickname != "" else old_sp.display_name
	_name_new = nickname if nickname != "" else new_sp.display_name
	if nickname != "":
		_name_new = "%s (%s)" % [nickname, new_sp.display_name]
	_sched = Ceremony.flash_schedule()
	_marks = Ceremony.evo_marks()
	_t = 0.0
	_spr_old = _make_sprite(old_sp)
	_mat_old = _spr_old.material
	_spr_new = _make_sprite(new_sp)
	_mat_new = _spr_new.material
	_spr_new.visible = false
	_place()
	_was_paused = get_tree().paused
	get_tree().paused = true
	_running = true
	print("[popple] evolution %s -> %s" % [old_sp.id, new_sp.id])
	await done


func _make_sprite(sp: PoppleSpecies) -> AnimatedSprite2D:
	var s := AnimatedSprite2D.new()
	var sheet := sp.sprite_sheet
	var placeholder := sheet == ""
	if placeholder:
		sheet = "res://assets/sprites/v6/foxkit.png"  # TODO(art): forms without a sheet use the recoloured fox kit
	SheetLoader.apply_to(s, sheet)
	s.scale *= SPRITE_ZOOM
	s.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	var m := ShaderMaterial.new()
	m.shader = preload("res://assets/shaders/evo_silhouette.gdshader")
	if placeholder:
		# a saturated take on the element colour (pale pastel tints did not show in the xvfb renders)
		var el: int = sp.elements[0] if not sp.elements.is_empty() else Elements.Type.NEUTRAL
		var ec: Color = Elements.COLORS.get(el, Color(0.62, 0.84, 1.0))
		var tc := Color.from_hsv(ec.h, maxf(ec.s, 0.7), 0.95)
		m.set_shader_parameter(&"tint_amount", 0.85)
		m.set_shader_parameter(&"tint", Vector3(tc.r, tc.g, tc.b))
	s.material = m
	SheetLoader.play_dir(s, ["idle"], "s")
	_stage.add_child(s)
	return s


func _center() -> Vector2:
	var vs := Layout.size()
	return Vector2(roundf(vs.x / 2.0), roundf(vs.y * (0.46 if Layout.is_portrait() else 0.5)))


## The Popple's feet sit on the light pool, a little below the centre.
func _feet() -> Vector2:
	return _center() + Vector2(0, 26)


func _place() -> void:
	for s in [_spr_old, _spr_new]:
		if s:
			s.position = _feet()


func is_running() -> bool:
	return _running


## Skip: before the reveal jump to it (the new name still shows); during the reveal end it.
func skip() -> void:
	if not _running:
		return
	var to := Ceremony.evo_skip_to(_t)
	print("[popple] evolution skipped to %.2f" % to)
	if to >= float(_marks["end"]):
		_finish()
	else:
		_t = to


func _finish() -> void:
	if not _running:
		return
	_running = false
	get_tree().paused = _was_paused
	done.emit()


func _process(delta: float) -> void:
	if not _running:
		return
	_t += delta
	_place()
	if _t >= float(_marks["end"]):
		_finish()
		return
	var m := _marks
	var white := 0.0
	var show_new := false
	if _t < m["whiten"]:
		white = 0.0
	elif _t < m["swap"]:
		white = snappedf((_t - float(m["whiten"])) / float(Ceremony.EVO["whiten"]), 0.25)
	elif _t < m["burst"]:
		white = 1.0
		show_new = Ceremony.shows_new(_t - float(m["swap"]), _sched)
	elif _t < m["reveal"]:
		white = 1.0
		show_new = true
	else:
		show_new = true
		white = snappedf(clampf(1.0 - (_t - float(m["reveal"])) / 0.4, 0.0, 1.0), 0.25)
	_spr_old.visible = not show_new
	_spr_new.visible = show_new
	_mat_old.set_shader_parameter(&"white", white)
	_mat_new.set_shader_parameter(&"white", white)
	# a small hop on the reveal
	if _t >= m["reveal"] and _t < float(m["reveal"]) + 0.3:
		_spr_new.position.y -= roundf(sin((_t - float(m["reveal"])) / 0.3 * PI) * 4.0)
	_bg.queue_redraw()
	_fg.queue_redraw()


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

func _draw_bg() -> void:
	if not _running:
		return
	var vs := Layout.size()
	var a := snappedf(clampf(_t / 0.3, 0.0, 1.0) * 0.88, 0.04)
	_bg.draw_rect(Rect2(Vector2.ZERO, vs), Color(UITheme.INK, a))
	# the pool of light under the Popple: stacked flat ellipses in hard bands
	var f := _feet()
	var pulse := 1.0 + (0.15 if int(_t * 6.0) % 2 == 0 else 0.0)
	var heat := 0.0
	if _t >= _marks["swap"] and _t < _marks["burst"]:
		heat = (_t - float(_marks["swap"])) / float(Ceremony.EVO["swap"])
	for i in 3:
		var rw := (34.0 - i * 9.0) * pulse + heat * 6.0
		var rh := roundf(rw * 0.3)
		_ellipse(_bg, f, roundf(rw), rh, Color(POOL, (0.18 + i * 0.12) * minf(1.0, _t / 0.4)))
	# rising motes while it changes
	if _t >= _marks["whiten"] and _t < _marks["reveal"]:
		for i in 10:
			var ph := fmod(_t * (0.6 + heat) + i * 0.137, 1.0)
			var x := f.x + roundf(sin(i * 2.3) * 26.0)
			var y := f.y - roundf(ph * 70.0)
			_bg.draw_rect(Rect2(Vector2(x, y), Vector2(1, 1)), Color(RAY if i % 2 == 0 else POOL, snappedf(1.0 - ph, 0.25)))


func _ellipse(c: Control, center: Vector2, rw: float, rh: float, col: Color) -> void:
	var pts := PackedVector2Array()
	for k in 24:
		var a := TAU * k / 24.0
		pts.append((center + Vector2(cos(a) * rw, sin(a) * rh)).round())
	c.draw_colored_polygon(pts, col)


func _draw_fg() -> void:
	if not _running:
		return
	var vs := Layout.size()
	var m := _marks
	var c := _center()
	var f := UITheme.font()
	var fb := UITheme.bold()
	# the burst: a white frame, then hard light rays and sparkles spreading out
	if _t >= m["burst"]:
		var bt := _t - float(m["burst"])
		if bt < 0.12:
			_fg.draw_rect(Rect2(Vector2.ZERO, vs), Color(1, 1, 1, 0.85 if bt < 0.06 else 0.45))
		if bt < 0.9:
			var u := bt / 0.9
			var a := snappedf(1.0 - u, 0.25)
			for i in 12:
				var d := Vector2.RIGHT.rotated(i * TAU / 12.0 + 0.13)
				var r0 := 10.0 + 60.0 * u
				var r1 := r0 + 10.0 + 14.0 * (1.0 - u)
				_fg.draw_line((c + d * r0).round(), (c + d * r1).round(), Color(RAY, a), 1.0, false)
			_fg.draw_arc(c, roundf(8.0 + 70.0 * u), 0, TAU, 56, Color(RAY, a), 2.0, false)
			for i in 8:
				var d2 := Vector2.RIGHT.rotated(i * TAU / 8.0)
				_sparkle((c + d2 * (24.0 + 46.0 * u)).round(), 2 if u < 0.5 else 1, UITheme.GOLD if i % 2 == 0 else POOL)
	# the line: "Froggle is evolving..." then "Froggle became Nimbuffle!"
	var line := Ceremony.evolving_line(_name_old) if _t < m["reveal"] else Ceremony.evolve_line(_name_old, _name_new)
	var big: bool = _t >= float(m["reveal"])
	var fnt: Font = fb if big else f
	var tw := UITheme.text_width(line, fnt)
	var box_w := maxf(tw + 16.0, 150.0)
	var by := roundf(c.y + 46.0)
	var box := Rect2(Vector2(roundf((vs.x - box_w) / 2.0), by), Vector2(box_w, 18))
	if box.size.x > vs.x - 8.0:
		box.position.x = 4.0
		box.size.x = vs.x - 8.0
	_fg.draw_rect(box, Color(UITheme.INK, 0.94))
	_fg.draw_rect(Rect2(box.position, Vector2(box.size.x, 1)), UITheme.GOLD if big else UITheme.EDGE)
	_fg.draw_rect(box, Color(UITheme.EDGE, 0.9), false, 1.0)
	_fg.draw_string(fnt, Vector2(roundf(box.get_center().x - tw / 2.0), box.position.y + 12), line, HORIZONTAL_ALIGNMENT_LEFT, -1, 9, UITheme.GOLD if big else UITheme.PAPER)
	var hint := "tap to continue" if Layout.touch_ui else "any key to continue"
	if _t < m["reveal"]:
		hint = "tap to skip" if Layout.touch_ui else "any key to skip"
	var hw := UITheme.text_width(hint)
	_fg.draw_string(f, Vector2(roundf((vs.x - hw) / 2.0), box.end.y + 12), hint, HORIZONTAL_ALIGNMENT_LEFT, -1, 9, Color(UITheme.MUTED, 0.8))


func _sparkle(p: Vector2, r: int, col: Color) -> void:
	_fg.draw_rect(Rect2(p, Vector2(1, 1)), Color.WHITE)
	for i in range(1, r + 1):
		for d in [Vector2(i, 0), Vector2(-i, 0), Vector2(0, i), Vector2(0, -i)]:
			_fg.draw_rect(Rect2(p + d, Vector2(1, 1)), col)
