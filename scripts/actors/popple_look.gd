class_name PoppleLook
extends Node2D
## v0.6 systems lane: how a Popple form is drawn, and the stand-in for forms that have no sheet of their own yet
## (68 of the first 75; the list for the design team is farm/art-style/v06/MISSING-EVOLUTION-SHEETS.md).
##
## Stand-in (Jerome's rule: the real animal, 5-7% deviation, ONE trait): the nearest drawn sheet (the line's own
## stage 1 sheet, else the Fox Kit), scaled per stage, lightly tinted toward the element, plus the line's one trait
## drawn in code as hard pixels (this node, a child of the sprite, so it follows the sprite's scale and facing).
## Numbers and the trait per line: data/evolutions.json ("look", lines[].trait). A real sheet at
## assets/sprites/v6/pNN-<form>.png (or listed under "sheets") replaces the stand-in with no code change.
##
## Use: PoppleLook.dress(sprite, species, flash_material) right where SheetLoader.apply_to(sprite, sheet) was.

var kind := ""
var color := Color.WHITE
var anchor := "back"
var stage := 0  ## 0 baby, 1 juvenile, 2 adult: the trait grows with it
var body_h := 22.0  ## body height in sheet pixels
var body_w := 26.0
var _t := 0.0
var _step := -1


## A form's own sheet when it exists, else "".
static func own_sheet(sp: PoppleSpecies) -> String:
	if sp == null:
		return ""
	if sp.sprite_sheet != "":
		return sp.sprite_sheet
	var p := EvoRules.sheet_path(String(sp.id))
	return p if p != "" and ResourceLoader.exists(p) else ""


## The first form of the line that has a sheet (searching down from this form), or null.
static func _drawn_relative(sp: PoppleSpecies) -> PoppleSpecies:
	var forms: Array = EvoRules.line(String(sp.id)).get("forms", [])
	var i := forms.find(String(sp.id))
	while i > 0:
		i -= 1
		var r: PoppleSpecies = Game.db.get_species(StringName(String(forms[i])))
		if r != null and own_sheet(r) != "":
			return r
	return null


## {sheet, scale, tint (0..1), tint_color, stand_in, body_h (sheet px), trait: {kind, color, anchor}, stage}.
static func resolve(sp: PoppleSpecies) -> Dictionary:
	var rules := EvoRules.look_rules()
	var fallback := String(rules.get("fallback_sheet", "res://assets/sprites/v6/foxkit.png"))
	var out := {"sheet": fallback, "scale": 1.0, "tint": 0.0, "tint_color": Color.WHITE, "stand_in": false, "body_h": 36.0,
		"trait": {}, "stage": 0}
	if sp == null:
		return out
	var el: int = sp.elements[0] if not sp.elements.is_empty() else Elements.Type.NEUTRAL
	var ec: Color = Elements.COLORS.get(el, Color(0.62, 0.84, 1.0))
	out["tint_color"] = Color.from_hsv(ec.h, clampf(ec.s * 1.6, 0.35, 0.8), 0.95)
	var own := own_sheet(sp)
	if own != "":
		out["sheet"] = own
		out["body_h"] = sp.height_px * 2.0
		return out
	var lk := EvoRules.look(String(sp.id))
	out["stand_in"] = true
	out["stage"] = int(lk.get("stage", 0))
	out["trait"] = lk.get("trait", {})
	var rel := _drawn_relative(sp)
	if rel != null:
		# the line's own younger form, grown: same pixels, bigger, a touch more of the element
		var rel_stage := maxi(0, EvoRules.stage_index(String(rel.id)))
		var sc: Array = rules.get("stage_scale", [1.0, 1.5, 2.0])
		out["sheet"] = own_sheet(rel)
		out["scale"] = float(lk.get("scale", 1.0)) / maxf(0.01, float(sc[mini(rel_stage, sc.size() - 1)]))
		out["tint"] = float(lk.get("tint", 0.0))
		out["body_h"] = rel.height_px * 2.0
	else:
		out["scale"] = float(lk.get("scale", 1.0))
		out["tint"] = float(rules.get("no_sheet_tint", 0.55)) if not lk.is_empty() else 0.85
	return out


static func sheet_for(sp: PoppleSpecies) -> String:
	return String(resolve(sp)["sheet"])


## Loads the form's sheet (or its stand-in) into `sprite`; `mat` is its flash.gdshader material (or null).
## Returns the trait node when a stand-in trait was added, else null.
static func dress(sprite: AnimatedSprite2D, sp: PoppleSpecies, mat: ShaderMaterial = null) -> PoppleLook:
	var r := resolve(sp)
	SheetLoader.apply_to(sprite, String(r["sheet"]))
	sprite.scale *= float(r["scale"])
	if mat != null and float(r["tint"]) > 0.0:
		mat.set_shader_parameter(&"recolor", float(r["tint"]))
		mat.set_shader_parameter(&"recolor_color", r["tint_color"])
	for c in sprite.get_children():
		if c is PoppleLook:
			c.queue_free()
	var tr: Dictionary = r["trait"]
	if not bool(r["stand_in"]) or tr.is_empty():
		return null
	var t := PoppleLook.new()
	t.kind = String(tr.get("kind", ""))
	t.color = Color(String(tr.get("color", "#ffffff")))
	t.anchor = String(tr.get("anchor", "back"))
	t.stage = int(r["stage"])
	t.body_h = float(r["body_h"])
	t.body_w = t.body_h * 1.15
	t.process_mode = Node.PROCESS_MODE_ALWAYS
	sprite.add_child(t)
	return t


func _process(delta: float) -> void:
	_t += delta
	var s := int(_t * 8.0)  # 8 steps a second: the trait animates in whole-pixel steps
	if s != _step:
		_step = s
		queue_redraw()


## Facing from the parent sprite's animation: +1 east, -1 west, 0 toward or away from the camera.
func _facing() -> int:
	var spr := get_parent() as AnimatedSprite2D
	if spr == null:
		return 0
	var a := String(spr.animation)
	var d := a.substr(maxi(a.rfind("_"), a.rfind("-")) + 1)
	if d in ["e", "se", "ne", "right", "downright", "upright"]:
		return -1 if spr.flip_h else 1
	if d in ["w", "sw", "nw", "left", "downleft", "upleft"]:
		return 1 if spr.flip_h else -1
	return 0


func _away() -> bool:
	var spr := get_parent() as AnimatedSprite2D
	var a := String(spr.animation) if spr else ""
	return a.ends_with("_n") or a.ends_with("-up")


func _anchor_pos(f: int) -> Vector2:
	var h := body_h
	var w := body_w
	match anchor:
		"tail":
			return Vector2(-0.5 * w * f, -0.55 * h) if f != 0 else Vector2(0.42 * w, -0.5 * h)
		"head":
			return Vector2(0.42 * w * f, -0.8 * h) if f != 0 else Vector2(0, -h - 1.0)
		"under":
			return Vector2(0, -2)
		"body":
			return Vector2(0, -0.5 * h)
	return Vector2(-0.12 * w * f, -h + 1.0)  # back


func _px(p: Vector2, s: Vector2, c: Color) -> void:
	draw_rect(Rect2(p.round(), s), c)


func _draw() -> void:
	if kind == "":
		return
	var f := _facing()
	var at := _anchor_pos(f).round()
	var ink := color.darkened(0.6)
	var hi := color.lightened(0.45)
	var g := stage + 1  # 1, 2, 3
	var tick := _step
	match kind:
		"puff":
			# a cluster of soft blobs: one, then three, then a full cloud
			var blobs := [[Vector2(-2, -3), Vector2(5, 4)]]
			if g >= 2:
				blobs.append([Vector2(-5, -2), Vector2(4, 3)])
				blobs.append([Vector2(2, -2), Vector2(4, 3)])
			if g >= 3:
				blobs.append([Vector2(-3, -6), Vector2(6, 4)])
				blobs.append([Vector2(-7, -4), Vector2(4, 3)])
				blobs.append([Vector2(4, -4), Vector2(4, 3)])
			var bob := Vector2(0, -1 if tick % 8 < 4 else 0)
			for b in blobs:
				_px(at + b[0] + bob - Vector2(1, 1), b[1] + Vector2(2, 2), ink)
			for b in blobs:
				_px(at + b[0] + bob, b[1], color)
				_px(at + b[0] + bob, Vector2(b[1].x - 1, 1), hi)
			if g >= 3 and kind == "puff":
				for i in 3:  # a few drops / motes under the full cloud
					_px(at + Vector2(-5 + i * 4, 2 + (tick + i * 3) % 5), Vector2(1, 2), color)
		"flame":
			var rows := 3 + g * 2
			var lean := 1 if tick % 4 < 2 else 0
			for i in rows:
				var k := float(i) / float(rows - 1)
				var wd := int(round((1.0 - absf(k - 0.35) * 1.6) * (1.5 + g))) + 1
				var x := -wd / 2 + (lean if i > rows / 2 else 0)
				_px(at + Vector2(x - 1, -i), Vector2(wd + 2, 1), ink)
			for i in rows:
				var k2 := float(i) / float(rows - 1)
				var wd2 := int(round((1.0 - absf(k2 - 0.35) * 1.6) * (1.5 + g))) + 1
				var x2 := -wd2 / 2 + (lean if i > rows / 2 else 0)
				_px(at + Vector2(x2, -i), Vector2(wd2, 1), color if k2 > 0.3 else hi)
			if g >= 3:
				_px(at + Vector2(-3 + (tick % 6), -rows - 2 - (tick % 3)), Vector2(1, 1), hi)
		"orbit":
			# a ribbon of dots circling the anchor
			var n := 3 + g * 2
			var rx := 4.0 + g * 2.0
			for i in n:
				var a := tick * 0.5 + i * 0.45
				var p := at + Vector2(cos(a) * rx, sin(a) * rx * 0.45)
				var sz := Vector2(2, 2) if i >= n - 2 else Vector2(1, 1)
				_px(p - Vector2(1, 1), sz + Vector2(2, 2), ink)
			for i in n:
				var a2 := tick * 0.5 + i * 0.45
				var p2 := at + Vector2(cos(a2) * rx, sin(a2) * rx * 0.45)
				_px(p2, Vector2(2, 2) if i >= n - 2 else Vector2(1, 1), hi if i >= n - 2 else color)
		"ridge", "spark":
			var n2 := 2 + g * 2
			var span := body_w * (0.25 + 0.12 * g)
			var along := Vector2(1 if f == 0 else f, 0)
			if anchor != "back":
				span = 3.0 + g * 2.0
			for i in n2:
				var u := (float(i) / float(maxi(1, n2 - 1)) - 0.5) * span
				var tall := 2 + (g if i % 2 == 0 else g - 1)
				var p3 := at + along * u + Vector2(-1, -tall + 1)
				_px(p3 - Vector2(1, 1), Vector2(4, tall + 2), ink)
			for i in n2:
				var u2 := (float(i) / float(maxi(1, n2 - 1)) - 0.5) * span
				var tall2 := 2 + (g if i % 2 == 0 else g - 1)
				var p4 := at + along * u2 + Vector2(-1, -tall2 + 1)
				_px(p4, Vector2(2, tall2), color)
				_px(p4, Vector2(1, 1), hi)
				if kind == "spark" and (tick + i) % 5 == 0:
					_px(p4 + Vector2(0, -2), Vector2(1, 2), hi)
					_px(p4 + Vector2(1, -3), Vector2(1, 1), hi)
		"glow":
			var n3 := 3 + g * 2
			for i in n3:
				var a3 := i * 2.4
				var p5 := at + Vector2(cos(a3) * body_w * 0.3, sin(a3 * 1.7) * body_h * 0.28)
				var on := (tick / 2 + i) % 4 != 0
				_px(p5, Vector2(2, 2) if on else Vector2(1, 1), hi if on else color)
				if on and g >= 2:
					_px(p5 + Vector2(-1, 0), Vector2(4, 2), Color(color, 0.45))
					_px(p5 + Vector2(0, -1), Vector2(2, 4), Color(color, 0.45))
		"sprout":
			var stem := 2 + g * 2
			_px(at + Vector2(-1, -stem), Vector2(3, stem + 1), ink)
			_px(at + Vector2(0, -stem), Vector2(1, stem), color.darkened(0.25))
			var sway := 1 if tick % 8 < 4 else 0
			for i in g:
				var y := -stem + i * 2
				for sd in [-1, 1]:
					var lp := at + Vector2(sd * (2 + (i % 2)) + (sway if i == 0 else 0) - (1 if sd < 0 else 0), y - 1)
					_px(lp - Vector2(1, 1), Vector2(5, 4), ink)
			for i in g:
				var y2 := -stem + i * 2
				for sd in [-1, 1]:
					var lp2 := at + Vector2(sd * (2 + (i % 2)) + (sway if i == 0 else 0) - (1 if sd < 0 else 0), y2 - 1)
					_px(lp2, Vector2(3, 2), color)
					_px(lp2, Vector2(1, 1), hi)
			if g >= 3:
				_px(at + Vector2(-1, -stem - 3), Vector2(3, 3), ink)
				_px(at + Vector2(0, -stem - 2), Vector2(1, 1), Color("ffd0e0"))
		"lance":
			var ln := 3 + g * 3
			var dir := Vector2(f, 0) if f != 0 else Vector2(0, -1 if _away() else 1)
			if f == 0 and not _away():
				at = Vector2(0, -body_h * 0.45)
			for i in ln:
				_px(at + dir * i - Vector2(1, 1), Vector2(3, 3), ink)
			for i in ln:
				_px(at + dir * i, Vector2(1, 1), hi if i >= ln - 2 or (tick + i) % 4 == 0 else color)
			_px(at + dir * (ln - 1) + Vector2(dir.y, dir.x), Vector2(1, 1), hi)
