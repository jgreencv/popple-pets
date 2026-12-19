class_name CreationPanel
extends Control
## Character creation, after the intro's hero pick: choose a race (all 5, with a one-line identity and the race's
## Popple bonus), then (v0.4b, Jerome's class memo) one of the three starting PATHS: Sword Master, Light Bearer or
## Beast Tamer, open to every race (strong ones marked). Sword Master then picks a main weapon (sword / spear / bow).
## A fourth row, "Branch classes (testing)", opens the old v0.3 class list (now branch classes under the paths) so
## every class stays testable until the branch unlocks are built.
## Keys: W / S (or arrows) move, Space / J / Enter confirm, K / Esc back. Mouse / touch: tap a row, tap again.

signal done(hero: String, race: String, class_id: String)
signal back

var hero := "boy"
var step := "race"  ## race | path | weapon | class (class = the branch list, testing)
var sel := 0
var _races: Array[RaceData] = []
var _classes: Array[String] = []
var _path := ""
const WEAPON_TAGS := {"sword": "CLOSE ARCS, LUNGES", "spear": "LONG REACH, VAULTS", "bow": "RANGED, PIERCING"}
var _race: RaceData
var _sprites: Array[AnimatedSprite2D] = []
var _big: AnimatedSprite2D
var _big_mat: ShaderMaterial
var _big_up := 100.0  # v0.6.1 races: the 2x preview's height above its feet (height_px * 2 + 12), for portrait placement
var _dw := 236.0  ## detail text width (left of the preview sprite in landscape)
var _dw2 := 266.0  ## full detail width
## v0.5: a guide line per step (the Pale Keep passes Lyra's lines, StoryAct1.GUIDE); it replaces the crumbs row.
var guides: Dictionary = {}
var backdrop := 0.55  ## the veil over the scene behind (the Pale Keep uses a lighter one)
var hero_label := ""  ## v06-story: the typed name (name step) shown in the crumbs; "" = Zeke / Mika


func _ready() -> void:
	# v0.5 fix: anchors AND offsets. set_anchors_preset alone left the panel 0x0, so taps on rows and NEXT
	# never reached it (keys worked, which hid it). This is the "stuck on the creation screen" bug on phones.
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	_races = RaceClassDB.races()
	gui_input.connect(_on_gui_input)
	Layout.changed.connect(func(_m: String) -> void:
		_place_big()
		queue_redraw())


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
	_place_big()
	_big.scale *= 2.0  # preview at 2x the field size (integer, nearest)
	_big_mat = _big.material as ShaderMaterial


## The 2x preview: bottom-right of the detail card in landscape; right of the list in portrait.
func _place_big() -> void:
	if _big == null:
		return
	if Layout.is_portrait():
		var last := _row_rect(maxi(0, _rows() - 1))
		# v0.6.1 races: 2 px more room on the right, and the feet low enough that a tall race's head stays below y 40
		var base := minf(last.end.y, 44 + 5 * 30) - 2
		_big.position = Vector2(Layout.size().x - 42, maxf(base, 40.0 + _big_up))
		# end v0.6.1 races
	else:
		_big.position = Vector2(432, 232)


func _detail_rect() -> Rect2:
	if Layout.is_portrait():
		var vs := Layout.size()
		var top := _row_rect(_rows() - 1).end.y + 8
		# v0.6.1 races: the card starts below the preview's feet when the preview was pushed down
		top = maxf(top, (_big.position.y + 2.0 + 8.0) if _big else 0.0)
		# end v0.6.1 races
		return Rect2(8, top, vs.x - 16, vs.y - top - 42)
	return Rect2(176, 44, 288, 196)


func _note(t: String, dp: Rect2, col: Color) -> void:
	if Layout.is_portrait():
		_wrap(t, Vector2(dp.position.x + 8, dp.end.y - 24), dp.size.x - 16, col, 2)
	else:
		_t(t, Vector2(dp.position.x + 8, dp.end.y - 14), col)


func _rows() -> int:
	match step:
		"race":
			return _races.size()
		"path":
			return RaceClassDB.PATH_ORDER.size() + 1
		"weapon":
			return (RaceClassDB.WEAPONS.get(_path, []) as Array).size()
	return _classes.size()


## v0.5 mobile fix: a big NEXT button, so moving on never depends on a second tap (iOS can swallow a quick
## second tap as a double-tap gesture, which left players stuck on this screen).
func _next_rect() -> Rect2:
	var vs := Layout.size()
	return Rect2(vs.x - 92, vs.y - 28, 80, 22)


func _row_rect(i: int) -> Rect2:
	if Layout.is_portrait():
		var w := Layout.size().x - 24 - 76  # the preview sprite stands to the right (v0.6.1 races: 76, was 64, for wide races)
		if step == "class":
			return Rect2(20, 46 + i * 16, w - 8, 15)
		return Rect2(12, 44 + i * 30, w, 27)
	if step == "race":
		return Rect2(20, 46 + i * 34, 140, 30)
	if step == "path" or step == "weapon":
		return Rect2(20, 46 + i * 34, 140, 30)
	return Rect2(20, 44 + i * 12, 150, 11)


## The class id the current row stands for ("" on the race step and the branch row).
func _row_class(i: int) -> String:
	match step:
		"path":
			if i >= RaceClassDB.PATH_ORDER.size():
				return ""
			return String(RaceClassDB.PATH_START[RaceClassDB.PATH_ORDER[i]])
		"weapon":
			return String((RaceClassDB.WEAPONS[_path] as Array)[i][1])
		"class":
			return _classes[i]
	return ""


func _refresh() -> void:
	sel = clampi(sel, 0, maxi(0, _rows() - 1))
	# v0.6.1 races: load the row's sheet before placing the preview (its height decides the portrait spot)
	var rid0 := String(_races[sel].id) if step == "race" else String(_race.id)
	var sv0 := _sheet_for(rid0, _row_class(sel))
	if sv0 != null:
		_big_up = float(sv0.height_px) * 2.0 + 12.0
	if sv0 != null and _big != null and _big.get_meta(&"sheets", PackedStringArray()) != sv0.sheets:
		HeroVisual.apply_to(_big, sv0)
		_big.scale *= 2.0
		_big.set_meta(&"sheets", sv0.sheets)
	# end v0.6.1 races
	_place_big()
	for i in _sprites.size():
		_sprites[i].visible = step == "race"
		SheetLoader.play_dir(_sprites[i], ["walk"] if (i == sel and step == "race") else ["idle"], "s")
	var rid := String(_races[sel].id) if step == "race" else String(_race.id)
	var cid := _row_class(sel)
	var sv := _sheet_for(rid, cid)
	HeroVisual.apply_tint(_big_mat, sv)
	SheetLoader.play_dir(_big, ["walk"], "s")
	queue_redraw()


func _confirm() -> void:
	match step:
		"race":
			_race = _races[sel]
			step = "path"
			sel = 0
			# start on the race's strongest path
			# v0.6.3 race lock: land on the first path this race can take, the strong one if there is one
			for i in RaceClassDB.PATH_ORDER.size():
				if ClassRules.path_open(_race, RaceClassDB.PATH_ORDER[i]):
					sel = i
					break
			for i in RaceClassDB.PATH_ORDER.size():
				if ClassRules.path_open(_race, RaceClassDB.PATH_ORDER[i]) and ClassRules.path_affinity(_race, RaceClassDB.PATH_ORDER[i]) == "strong":
					sel = i
					break
			_refresh()
		"path":
			if sel >= RaceClassDB.PATH_ORDER.size():
				_classes = ClassRules.valid_classes(_race).filter(func(id: String) -> bool: return RaceClassDB.cls(id).tier != "path")
				step = "class"
				sel = maxi(0, _classes.find(String(_race.start_classes[0]) if not _race.start_classes.is_empty() else ""))
				if _race.flexible:
					sel = maxi(0, _classes.find(HeroClass.for_hero(hero)))
				_refresh()
				return
			if not ClassRules.path_open(_race, RaceClassDB.PATH_ORDER[sel]):  # v0.6.3 race lock
				return
			_path = RaceClassDB.PATH_ORDER[sel]
			if RaceClassDB.WEAPONS.has(_path):
				step = "weapon"
				sel = 0
				_refresh()
			else:
				done.emit(hero, String(_race.id), String(RaceClassDB.PATH_START[_path]))
		"weapon", "class":
			done.emit(hero, String(_race.id), _row_class(sel))


func _back() -> void:
	match step:
		"weapon":
			step = "path"
			sel = maxi(0, RaceClassDB.PATH_ORDER.find(_path))
			_refresh()
		"class":
			step = "path"
			sel = RaceClassDB.PATH_ORDER.size()
			_refresh()
		"path":
			step = "race"
			sel = maxi(0, _races.find(_race))
			_refresh()
		_:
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
	# touch = emulated mouse. v0.5: act on the release, so the last step (which hides the panel) never leaves
	# the GUI's mouse focus on a hidden control (later taps were dropped).
	var pressed: bool = event is InputEventMouseButton and not event.pressed and event.button_index == MOUSE_BUTTON_LEFT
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
	if Rect2(12, Layout.size().y - 26, 70, 22).has_point(event.position):
		_back()
	elif _next_rect().has_point(event.position):
		_confirm()


func _t(t: String, p: Vector2, col: Color, scale: int = 1) -> void:
	draw_string(UITheme.font(), p + Vector2(0, 8 * scale), t, HORIZONTAL_ALIGNMENT_LEFT, -1, 9 * scale, col)


func _wrap(t: String, p: Vector2, w: float, col: Color, max_lines := 6) -> float:
	var words := t.split(" ")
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
	var vs := Layout.size()
	var port := Layout.is_portrait()
	draw_rect(Rect2(Vector2.ZERO, vs), Color(UITheme.INK, backdrop))
	var title: String = {"race": "CHOOSE YOUR RACE", "path": "CHOOSE YOUR PATH", "weapon": "CHOOSE A MAIN WEAPON"}.get(step, "BRANCH CLASSES (TESTING)")
	var ts := 2 if UITheme.text_width(title) * 2 <= vs.x - 16 else 1
	_t(title, Vector2(roundf((vs.x - UITheme.text_width(title) * ts) / 2.0), 22 if ts == 2 else 28), UITheme.GOLD, ts)
	var crumbs := "%s  >  %s" % [hero_label.to_upper() if hero_label != "" else Game.HERO_NAMES.get(hero, hero), "RACE" if step == "race" else _race.display_name]
	if step == "weapon":
		crumbs += "  >  " + RaceClassDB.path_name(_path)
	var guide := String(guides.get(step, ""))
	if guide != "":
		var gw := UITheme.text_width(guide)
		draw_rect(Rect2(0, 4, vs.x, 15), Color(UITheme.INK, 0.8))
		_t(guide, Vector2(maxf(4.0, roundf((vs.x - gw) / 2.0)), 7), UITheme.LANTERN)
	else:
		_t(crumbs, Vector2(20, 8), UITheme.MUTED)
	# detail panel
	var dp := _detail_rect()
	_dw = dp.size.x - (16 if port else 52)
	_dw2 = dp.size.x - 22
	draw_style_box(UITheme.card(UITheme.LANTERN, 0.9), dp)
	if step == "race":
		_draw_race_list()
		_draw_race_detail(_races[sel], dp)
	elif step == "path" or step == "weapon":
		_draw_path_list()
		if _row_class(sel) == "":
			_draw_branch_detail(dp)
		else:
			_draw_class_detail(RaceClassDB.cls(_row_class(sel)), dp)
	else:
		_draw_class_list()
		_draw_class_detail(RaceClassDB.cls(_classes[sel]), dp)
	var help := "W / S  CHOOSE    SPACE  NEXT    K  BACK" if not Game.wants_touch() else "TAP TO CHOOSE, THEN NEXT"
	if port:
		_t(help, Vector2(roundf((vs.x - UITheme.text_width(help)) / 2.0), vs.y - 34), UITheme.MUTED)
		draw_rect(Rect2(12, vs.y - 24, 70, 18), Color(UITheme.INK, 0.6))
		_t("< BACK", Vector2(20, vs.y - 20), UITheme.MUTED)
	else:
		_t(help, Vector2(roundf((480 - UITheme.text_width(help)) / 2.0), 250), UITheme.MUTED)
		_t("< BACK", Vector2(20, 250), UITheme.MUTED)
	var nr := _next_rect()
	draw_style_box(UITheme.box(Color(UITheme.INK, 0.92), UITheme.LANTERN, 1, 2), nr)
	var nt := "BEGIN >" if step == "weapon" or step == "class" else "NEXT >"
	_t(nt, nr.position + Vector2(roundf((nr.size.x - UITheme.text_width(nt)) / 2.0), 7), UITheme.GOLD)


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
		var tag: String = "ANY CLASS" if rd.flexible else {"sagiri": "SWORD MASTER", "rillkin": "BEAST TAMER, MECHANIC", "iwabe": "LIGHT BEARER", "yomayu": "LIGHT BEARER"}.get(String(rd.id), "%d CLASSES" % rd.class_affinities.size())  # v0.6.3 race lock
		_t(tag, r.position + Vector2(30, 16), UITheme.MUTED)


func _draw_race_detail(rd: RaceData, dp: Rect2) -> void:
	var x := dp.position.x + 8
	var y := dp.position.y + 8
	_t(rd.display_name, Vector2(x, y), UITheme.GOLD, 2)
	y += 22
	y = _wrap(rd.one_line, Vector2(x, y), _dw, UITheme.PAPER, 2) + 4
	_t("POPPLES: " + rd.popple_headline.get_slice(":", 0), Vector2(x, y), Color("bfe6ff"))
	y += 11
	y = _wrap(rd.popple_short, Vector2(x, y), _dw, UITheme.PAPER, 2) + 4
	_t("LEAN: " + rd.stat_summary, Vector2(x, y), UITheme.MUTED)
	y += 11
	var names: PackedStringArray = []
	if rd.flexible:
		names.append("ANY CLASS (HOME: " + ", ".join(rd.class_affinities.keys().filter(func(k: String) -> bool: return rd.class_affinities[k] == "strong").map(func(k: String) -> String: return RaceClassDB.class_name_of(k))) + ")")
	else:
		for id in ClassRules.valid_classes(rd):
			names.append(RaceClassDB.class_name_of(id) + (" (S)" if rd.affinity(id) == "strong" else ""))
	# v0.6.3 race lock: the card names the starting classes this race can take
	names = PackedStringArray()
	for p in RaceClassDB.PATH_ORDER:
		if ClassRules.path_open(rd, p):
			names.append(RaceClassDB.path_name(p))
	if rd.id == &"rillkin":
		names.append("Mechanic (coming)")
	y = _wrap("CLASSES: " + ", ".join(names), Vector2(x, y), _dw, UITheme.PAPER, 3) + 4
	var fast: PackedStringArray = []
	if rd.resonance_first_contract:
		fast.append("FIRST CONTRACT'S ELEMENT")
	for e in rd.resonance_fast:
		fast.append(Elements.name_of(e))
	_wrap("RESONATES FAST: " + ", ".join(fast), Vector2(x, y), _dw, UITheme.MUTED, 2)
	if rd.flexible:
		_note("STORY HEROES: ANY CLASS, LOWER BASE OUTPUT", dp, UITheme.LANTERN)
	elif rd.tint_strength > 0.0 and not _sheet_for(String(rd.id)).traits_baked:  # v0.6.1 races: no note on a race's own sheet
		_note("PLACEHOLDER LOOK: RECOLOURED HERO", dp, UITheme.MUTED)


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
	if Layout.is_portrait():
		ly = 8
		_pip(Vector2(Layout.size().x - 80, ly + 4))
		_t("STRONG", Vector2(Layout.size().x - 72, ly), UITheme.LANTERN)
		return
	_pip(Vector2(24, ly + 4))
	_t("STRONG AFFINITY", Vector2(32, ly), UITheme.LANTERN)


## v0.4b: the path rows (or the Sword Master weapon rows), as big cards like the race list.
func _draw_path_list() -> void:
	for i in _rows():
		var r := _row_rect(i)
		var on := i == sel
		var cid := _row_class(i)
		draw_style_box(UITheme.box(Color(UITheme.INK, 0.9 if on else 0.6), UITheme.LANTERN if on else UITheme.EDGE, 1, 2), r)
		if cid == "":
			_t("Branch classes", r.position + Vector2(10, 5), UITheme.GOLD if on else UITheme.MUTED)
			_t("ALL %d, FOR TESTING" % ClassRules.valid_classes(_race).filter(func(id: String) -> bool: return RaceClassDB.cls(id).tier != "path").size(), r.position + Vector2(10, 16), UITheme.MUTED)
			continue
		var cd := RaceClassDB.cls(cid)
		var sw := cd.color
		draw_rect(Rect2(r.position + Vector2(6, 7), Vector2(16, 16)), UITheme.INK)
		draw_rect(Rect2(r.position + Vector2(7, 8), Vector2(14, 14)), sw)
		var label := RaceClassDB.path_name(cd.path) if step == "path" else cd.weapon.capitalize()
		_t(label, r.position + Vector2(30, 5), UITheme.GOLD if on else UITheme.PAPER)
		var aff := ClassRules.path_affinity(_race, cd.path)
		var sub := "%d BRANCHES" % (RaceClassDB.classes_in_path(cd.path).size() - (3 if cd.path == "sword_master" else 1)) if step == "path" else String(WEAPON_TAGS.get(cd.weapon, ""))
		if step == "path" and not ClassRules.path_open(_race, cd.path):  # v0.6.3 race lock
			sub = "NOT FOR %s" % _race.display_name.to_upper()
		_t(sub, r.position + Vector2(30, 16), UITheme.MUTED)
		if aff == "strong":
			_pip(r.position + Vector2(r.size.x - 10, 15))


func _draw_branch_detail(dp: Rect2) -> void:
	var x := dp.position.x + 8
	var y := dp.position.y + 8
	_t("Branch classes", Vector2(x, y), UITheme.GOLD, 2)
	y += 22
	y = _wrap("Every class from v0.3 now sits under one of the three paths as a branch you will grow into, plus the new Blade Master and Lumen Lancer. Branch unlocks are not built yet, so they are open here for testing.", Vector2(x, y), _dw2, UITheme.PAPER, 5) + 6
	for p in RaceClassDB.PATH_ORDER:
		var names: PackedStringArray = []
		for id in RaceClassDB.classes_in_path(p):
			var cd := RaceClassDB.cls(id)
			if cd.tier != "path":
				names.append(cd.display_name)
		y = _wrap(RaceClassDB.path_name(p).to_upper() + ": " + ", ".join(names), Vector2(x, y), _dw2, UITheme.MUTED, 3) + 4


## A small lantern diamond: the strong-affinity mark.
func _pip(c: Vector2) -> void:
	draw_rect(Rect2(c + Vector2(-1, -3), Vector2(2, 6)), UITheme.LANTERN)
	draw_rect(Rect2(c + Vector2(-3, -1), Vector2(6, 2)), UITheme.LANTERN)
	draw_rect(Rect2(c + Vector2(-1, -1), Vector2(2, 2)), UITheme.GOLD)


func _draw_class_detail(cd: ClassData, dp: Rect2) -> void:
	var x := dp.position.x + 8
	var y := dp.position.y + 8
	_t(RaceClassDB.class_name_of(String(cd.id)), Vector2(x, y), UITheme.GOLD, 2)
	y += 20
	var aff := ClassRules.affinity(_race, String(cd.id))
	var out := ClassRules.base_output(_race, String(cd.id))
	var lab := "%s  OUTPUT %d%%" % [aff.replace("FLEX", "ANY CLASS"), int(round(out * 100.0))]
	_t(lab, Vector2(x, y), UITheme.LANTERN if aff == "strong" else (UITheme.MUTED if aff == "flex" else UITheme.PAPER))
	y += 11
	if aff == "flex":
		_t("CATCHES UP WITH GEAR RESONANCE + POPPLE BOND", Vector2(x, y), UITheme.MUTED)
		y += 11
	y = _wrap(cd.field_text, Vector2(x, y + 2), _dw, UITheme.PAPER, 3) + 4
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
	_wrap("POPPLES: " + cd.popples_fight, Vector2(x, y), _dw, UITheme.MUTED, 3)
	if cd.tier == "advanced" or cd.tier == "branch":
		_note("%s BRANCH: UNLOCKS NOT BUILT YET, OPEN FOR TESTING" % RaceClassDB.path_name(cd.path).to_upper(), dp, UITheme.MUTED)
