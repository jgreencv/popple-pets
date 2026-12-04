class_name CreationPanel
extends Control
## Character creation (v0.3), after the intro's hero pick: choose a race (all 5, with a one-line identity and the
## race's Popple bonus), then a starting class (the race's valid list, strong ones marked). Hunfolk are the story
## heroes and may take any class; the other races are locked to their affinity list (DECISIONS.md 1).
## Keys: W / S (or arrows) move, Space / J / Enter confirm, K / Esc back. Mouse / touch: tap a row, tap again.

signal done(hero: String, race: String, class_id: String)
signal back

var hero := "boy"
var step := "race"  ## race | class
var sel := 0
var _races: Array[RaceData] = []
var _classes: Array[String] = []
var _race: RaceData
var _sprites: Array[AnimatedSprite2D] = []
var _big: AnimatedSprite2D
var _big_mat: ShaderMaterial


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	_races = RaceClassDB.races()
	gui_input.connect(_on_gui_input)


func begin(p_hero: String) -> void:
	hero = p_hero
	step = "race"
	sel = 0
	visible = true
	_build_sprites()
	_refresh()


func _sheet_for(race_id: String, class_id: String = "") -> SpriteSet:
	return HeroVisual.resolve(hero, race_id, class_id)


func _make_sprite(sv: SpriteSet) -> AnimatedSprite2D:
	var s := AnimatedSprite2D.new()
	var m := ShaderMaterial.new()
	m.shader = preload("res://assets/shaders/flash.gdshader")
	s.material = m
	HeroVisual.apply_to(s, sv)
	SheetLoader.play_dir(s, ["idle"], "s")
	add_child(s)
	return s


func _build_sprites() -> void:
	for s in _sprites:
		s.queue_free()
	_sprites.clear()
	if _big:
		_big.queue_free()
		_big = null
	_big = _make_sprite(_sheet_for("hunfolk"))
	_big.position = Vector2(432, 232)
	_big.scale *= 2.0  # preview at 2x the field size (integer, nearest)
	_big_mat = _big.material as ShaderMaterial


func _rows() -> int:
	return _races.size() if step == "race" else _classes.size()


func _row_rect(i: int) -> Rect2:
	if step == "race":
		return Rect2(20, 46 + i * 34, 140, 30)
	return Rect2(20, 44 + i * 12, 150, 11)


func _refresh() -> void:
	sel = clampi(sel, 0, maxi(0, _rows() - 1))
	for i in _sprites.size():
		_sprites[i].visible = step == "race"
		SheetLoader.play_dir(_sprites[i], ["walk"] if (i == sel and step == "race") else ["idle"], "s")
	var rid := String(_races[sel].id) if step == "race" else String(_race.id)
	var cid := "" if step == "race" else _classes[sel]
	var sv := _sheet_for(rid, cid)
	HeroVisual.apply_tint(_big_mat, sv)
	SheetLoader.play_dir(_big, ["walk"], "s")
	queue_redraw()


func _confirm() -> void:
	if step == "race":
		_race = _races[sel]
		_classes = ClassRules.valid_classes(_race)
		step = "class"
		# start on the race's doc start class
		sel = maxi(0, _classes.find(String(_race.start_classes[0]) if not _race.start_classes.is_empty() else ""))
		if _race.flexible:
			sel = maxi(0, _classes.find(HeroClass.for_hero(hero)))
		_refresh()
	else:
		done.emit(hero, String(_race.id), _classes[sel])


func _back() -> void:
	if step == "class":
		step = "race"
		sel = maxi(0, _races.find(_race))
		_refresh()
	else:
		visible = false
		back.emit()


func _unhandled_input(event: InputEvent) -> void:
	if not visible or not event.is_pressed() or event.is_echo():
		return
	if not (event is InputEventKey or event is InputEventJoypadButton or event is InputEventJoypadMotion):
		return
	var handled := true
	if event.is_action_pressed(&"move_up") or event.is_action_pressed(&"ui_up"):
		sel = posmod(sel - 1, _rows())
		_refresh()
	elif event.is_action_pressed(&"move_down") or event.is_action_pressed(&"ui_down"):
		sel = posmod(sel + 1, _rows())
		_refresh()
	elif event.is_action_pressed(&"confirm") or event.is_action_pressed(&"attack") or event.is_action_pressed(&"ui_accept"):
		_confirm()
	elif event.is_action_pressed(&"dodge") or event.is_action_pressed(&"cancel") or event.is_action_pressed(&"ui_cancel"):
		_back()
	else:
		handled = false
	if handled:
		get_viewport().set_input_as_handled()


func _on_gui_input(event: InputEvent) -> void:
	var pressed: bool = (event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT) or (event is InputEventScreenTouch and event.pressed)
	if not pressed:
		return
	for i in _rows():
		if _row_rect(i).has_point(event.position):
			if i == sel:
				_confirm()
			else:
				sel = i
				_refresh()
			return
	if Rect2(20, 246, 60, 14).has_point(event.position):
		_back()


func _t(t: String, p: Vector2, col: Color, scale: int = 1) -> void:
	draw_string(UITheme.font(), p + Vector2(0, 8 * scale), t.to_upper(), HORIZONTAL_ALIGNMENT_LEFT, -1, 9 * scale, col)


func _wrap(t: String, p: Vector2, w: float, col: Color, max_lines := 6) -> float:
	var words := t.to_upper().split(" ")
	var line := ""
	var y := p.y
	var n := 0
	for wd in words:
		if line != "" and UITheme.text_width(line + " " + wd) > w:
			_t(line, Vector2(p.x, y), col)
			y += 10
			n += 1
			line = wd
			if n >= max_lines:
				return y
		else:
			line = wd if line == "" else line + " " + wd
	if line != "":
		_t(line, Vector2(p.x, y), col)
		y += 10
	return y


func _draw() -> void:
	draw_rect(Rect2(0, 0, 480, 270), Color(UITheme.INK, 0.55))
	var title := "CHOOSE YOUR RACE" if step == "race" else "CHOOSE A STARTING CLASS"
	_t(title, Vector2(roundf((480 - UITheme.text_width(title) * 2) / 2.0), 22), UITheme.GOLD, 2)
	var crumbs := "%s  >  %s" % [Game.HERO_NAMES.get(hero, hero), "RACE" if step == "race" else _race.display_name]
	_t(crumbs, Vector2(20, 8), UITheme.MUTED)
	# detail panel
	var dp := Rect2(176, 44, 288, 196)
	draw_style_box(UITheme.card(UITheme.LANTERN, 0.9), dp)
	if step == "race":
		_draw_race_list()
		_draw_race_detail(_races[sel], dp)
	else:
		_draw_class_list()
		_draw_class_detail(RaceClassDB.cls(_classes[sel]), dp)
	var help := "W / S  CHOOSE    SPACE  NEXT    K  BACK" if not Game.wants_touch() else "TAP TO CHOOSE, TAP AGAIN FOR NEXT"
	_t(help, Vector2(roundf((480 - UITheme.text_width(help)) / 2.0), 250), UITheme.MUTED)
	_t("< BACK", Vector2(20, 250), UITheme.MUTED)


func _draw_race_list() -> void:
	for i in _races.size():
		var r := _row_rect(i)
		var on := i == sel
		draw_style_box(UITheme.box(Color(UITheme.INK, 0.9 if on else 0.6), UITheme.LANTERN if on else UITheme.EDGE, 1, 2), r)
		var rd := _races[i]
		# swatch: the race's placeholder tint (Hunfolk: the approved palette's madder red)
		var sw := rd.tint if rd.tint_strength > 0.0 else Color("b8443a")
		draw_rect(Rect2(r.position + Vector2(6, 7), Vector2(16, 16)), UITheme.INK)
		draw_rect(Rect2(r.position + Vector2(7, 8), Vector2(14, 14)), sw)
		draw_rect(Rect2(r.position + Vector2(7, 8), Vector2(14, 2)), sw.lightened(0.35))
		_t(rd.display_name, r.position + Vector2(30, 5), UITheme.GOLD if on else UITheme.PAPER)
		var tag := "ANY CLASS" if rd.flexible else "%d CLASSES" % rd.class_affinities.size()
		_t(tag, r.position + Vector2(30, 16), UITheme.MUTED)


func _draw_race_detail(rd: RaceData, dp: Rect2) -> void:
	var x := dp.position.x + 8
	var y := dp.position.y + 8
	_t(rd.display_name, Vector2(x, y), UITheme.GOLD, 2)
	y += 22
	y = _wrap(rd.one_line, Vector2(x, y), 236, UITheme.PAPER, 2) + 4
	_t("POPPLES: " + rd.popple_headline.get_slice(":", 0), Vector2(x, y), Color("bfe6ff"))
	y += 11
	y = _wrap(rd.popple_short, Vector2(x, y), 236, UITheme.PAPER, 2) + 4
	_t("LEAN: " + rd.stat_summary, Vector2(x, y), UITheme.MUTED)
	y += 11
	var names: PackedStringArray = []
	if rd.flexible:
		names.append("ANY CLASS (HOME: " + ", ".join(rd.class_affinities.keys().filter(func(k: String) -> bool: return rd.class_affinities[k] == "strong").map(func(k: String) -> String: return RaceClassDB.class_name_of(k))) + ")")
	else:
		for id in ClassRules.valid_classes(rd):
			names.append(RaceClassDB.class_name_of(id) + (" (S)" if rd.affinity(id) == "strong" else ""))
	y = _wrap("CLASSES: " + ", ".join(names), Vector2(x, y), 236, UITheme.PAPER, 3) + 4
	var fast: PackedStringArray = []
	if rd.resonance_first_contract:
		fast.append("FIRST CONTRACT'S ELEMENT")
	for e in rd.resonance_fast:
		fast.append(Elements.name_of(e))
	_wrap("RESONATES FAST: " + ", ".join(fast), Vector2(x, y), 236, UITheme.MUTED, 2)
	if rd.flexible:
		_t("STORY HEROES: ANY CLASS, LOWER BASE OUTPUT", Vector2(x, dp.end.y - 14), UITheme.LANTERN)
	elif rd.tint_strength > 0.0:
		_t("PLACEHOLDER LOOK: RECOLOURED HERO", Vector2(x, dp.end.y - 14), UITheme.MUTED)


func _draw_class_list() -> void:
	for i in _classes.size():
		var r := _row_rect(i)
		var on := i == sel
		var id := _classes[i]
		var aff := ClassRules.affinity(_race, id)
		if on:
			draw_rect(r, Color(UITheme.LANTERN, 0.25))
			_t(">", r.position + Vector2(-8, 1), UITheme.GOLD)
		var cd := RaceClassDB.cls(id)
		var col := UITheme.GOLD if on else (UITheme.PAPER if aff != "flex" else UITheme.MUTED)
		_t(cd.display_name, r.position + Vector2(4, 1), col)
		if aff == "strong":
			_pip(r.position + Vector2(r.size.x - 8, 5))
		if cd.tier == "advanced":
			_t("ADV", r.position + Vector2(r.size.x - 34, 1), Color(UITheme.MUTED, 0.8))
	var ly := 44 + _classes.size() * 12 + 6
	_pip(Vector2(24, ly + 4))
	_t("STRONG AFFINITY", Vector2(32, ly), UITheme.LANTERN)


## A small lantern diamond: the strong-affinity mark.
func _pip(c: Vector2) -> void:
	draw_rect(Rect2(c + Vector2(-1, -3), Vector2(2, 6)), UITheme.LANTERN)
	draw_rect(Rect2(c + Vector2(-3, -1), Vector2(6, 2)), UITheme.LANTERN)
	draw_rect(Rect2(c + Vector2(-1, -1), Vector2(2, 2)), UITheme.GOLD)


func _draw_class_detail(cd: ClassData, dp: Rect2) -> void:
	var x := dp.position.x + 8
	var y := dp.position.y + 8
	_t(cd.display_name, Vector2(x, y), UITheme.GOLD, 2)
	y += 20
	var aff := ClassRules.affinity(_race, String(cd.id))
	var out := ClassRules.base_output(_race, String(cd.id))
	var lab := "%s  OUTPUT %d%%" % [aff.to_upper().replace("FLEX", "ANY CLASS"), int(round(out * 100.0))]
	_t(lab, Vector2(x, y), UITheme.LANTERN if aff == "strong" else (UITheme.MUTED if aff == "flex" else UITheme.PAPER))
	y += 11
	if aff == "flex":
		_t("CATCHES UP WITH GEAR RESONANCE + POPPLE BOND", Vector2(x, y), UITheme.MUTED)
		y += 11
	y = _wrap(cd.field_text, Vector2(x, y + 2), 236, UITheme.PAPER, 3) + 4
	var keys := ["Q", "E", "F"]
	for i in cd.skill_ids.size():
		var sd := SkillDB.get_skill(cd.skill_ids[i])
		if sd == null:
			continue
		draw_circle(Vector2(x + 6, y + 5), 6, Color("2b2a55"))
		SkillIcon.draw(self, sd.kind, Vector2(x + 6, y + 5), 4.0, sd.icon_color)
		_t("%s  %s" % [keys[i], sd.display_name], Vector2(x + 16, y + 1), UITheme.PAPER)
		y += 14
	y += 2
	_t("GEAR: " + cd.starter_set_name, Vector2(x, y), Color("bfe6ff"))
	y += 11
	_wrap("POPPLES: " + cd.popples_fight, Vector2(x, y), 236, UITheme.MUTED, 3)
	if cd.tier == "advanced":
		_t("ADVANCED CLASS: UNLOCKS NOT BUILT YET, OPEN FOR TESTING", Vector2(x, dp.end.y - 14), UITheme.MUTED)
