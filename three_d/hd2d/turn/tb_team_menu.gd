class_name TBTeamMenu
extends Control
## Turn-based HD-2D team menu, FFTA style: the team down the left, the chosen member's page on the right with
## Equip, Skills and Status tabs. Gear sets AP, MP and Jump (Dofus rule), so the page shows them change as you equip.
## Keys: W/S or arrows row, A/D change the item, Q/E member, Tab next tab, Esc close. Read-only during a fight.
## Drawn in the shared HD2DUI look (navy plates, gold hairlines, the fine type), as the battle HUD.

signal closed()
signal changed(u: CombatUnit)

const H = preload("res://three_d/hd2d/turn/tb_hud.gd")
const TABS := ["Equip", "Skills", "Status"]
const STAT_KEYS := ["hp", "pwr", "grd", "spr", "spd"]
const STAT_NAMES := {"hp": "HP", "pwr": "POW", "grd": "GRD", "spr": "SPR", "spd": "SPD"}

var units: Array = []
var bag: Array = []          ## item ids not equipped by anyone
var editable := true
var member := 0
var tab := 0
var row := 0
var _list: VBoxContainer
var _page: VBoxContainer
var _tabs_row: HBoxContainer
var _flash := {}             ## stat key -> +n / -n to show after a change


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	visible = false
	var dim := ColorRect.new()
	dim.color = Color(0.03, 0.02, 0.06, 0.55)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(dim)
	var outer := HBoxContainer.new()
	outer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	outer.offset_left = 14
	outer.offset_right = -14
	outer.offset_top = 14
	outer.offset_bottom = -14
	outer.add_theme_constant_override(&"separation", 6)
	add_child(outer)
	var left := HD2DUI.Plate.new(HD2DUI.GOLD, 5.0)
	left.custom_minimum_size.x = 120
	outer.add_child(left)
	var lv := VBoxContainer.new()
	left.add_child(lv)
	lv.add_theme_constant_override(&"separation", 3)
	lv.add_child(_l("TEAM", H.FS, HD2DUI.GOLD_HI, true, true))
	_list = VBoxContainer.new()
	_list.add_theme_constant_override(&"separation", 2)
	lv.add_child(_list)
	var right := HD2DUI.Plate.new(HD2DUI.GOLD, 7.0)
	right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	outer.add_child(right)
	var rv := VBoxContainer.new()
	rv.add_theme_constant_override(&"separation", 4)
	right.add_child(rv)
	_tabs_row = HBoxContainer.new()
	_tabs_row.add_theme_constant_override(&"separation", 4)
	rv.add_child(_tabs_row)
	_page = VBoxContainer.new()
	_page.add_theme_constant_override(&"separation", 2)
	rv.add_child(_page)


func _l(t: String, size: int, c: Color, _shadow := true, is_bold := false) -> Label:
	return HD2DUI.label(t, c, is_bold, true, false, size)


func open(p_units: Array, p_bag: Array, p_editable: bool) -> void:
	units = p_units.filter(func(u: CombatUnit) -> bool: return u.side == 0)
	bag = p_bag
	editable = p_editable
	member = clampi(member, 0, maxi(0, units.size() - 1))
	visible = true
	refresh()


func close() -> void:
	visible = false
	closed.emit()


func current() -> CombatUnit:
	return units[member] if member < units.size() else null


func select_member(i: int) -> void:
	member = posmod(i, units.size())
	row = 0
	_flash.clear()
	refresh()


func set_tab(t: int) -> void:
	tab = posmod(t, TABS.size())
	row = 0
	refresh()


func select_row(r: int) -> void:
	var n := _rows()
	row = posmod(r, maxi(1, n))
	refresh()


func _rows() -> int:
	var u := current()
	if u == null:
		return 0
	match tab:
		0: return CombatGear.slots(u.kind).size()
		1: return u.skills.size()
	return 0


## Equip the next or previous item that fits the selected slot (from the bag; "none" is one of the choices).
func cycle(dir: int) -> void:
	var u := current()
	if u == null or tab != 0 or not editable:
		return
	var slot := String(CombatGear.slots(u.kind)[row])
	var cur := String(u.gear.get(slot, ""))
	var pool := bag.duplicate()
	if cur != "":
		pool.append(cur)
	var opts: Array = CombatGear.fitting(pool, slot, u.kind, u.class_id)
	opts.sort()  # a stable order, so A / D walk the same list every time
	opts.push_front("")
	var i := posmod(opts.find(cur) + dir, opts.size())
	var nxt := String(opts[i])
	if nxt == cur:
		return
	var before := _snapshot(u)
	if cur != "":
		bag.append(cur)
	if nxt != "":
		bag.erase(nxt)
	u.equip(slot, nxt)
	var after := _snapshot(u)
	_flash.clear()
	for k in after:
		if int(after[k]) != int(before[k]):
			_flash[k] = int(after[k]) - int(before[k])
	changed.emit(u)
	refresh()


func _snapshot(u: CombatUnit) -> Dictionary:
	var s := u.stats()
	return {"hp": u.max_hp(), "pwr": s.pwr, "grd": s.grd, "spr": s.spr, "spd": s.spd, "ap": u.max_ap(), "mp": u.max_mp(), "jump": u.jump()}


func refresh() -> void:
	for c in _list.get_children():
		c.queue_free()
	for i in units.size():
		var u: CombatUnit = units[i]
		var p := HD2DUI.Well.new(Color(HD2DUI.GOLD, 0.35), 2.0)
		p.lit = i == member
		var r := HBoxContainer.new()
		r.add_theme_constant_override(&"separation", 3)
		p.add_child(r)
		var pic := TextureRect.new()
		pic.texture = TBHud.portrait_of(u.sheet)
		pic.custom_minimum_size = Vector2(18, 18)
		pic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		pic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		pic.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		pic.modulate = u.tint
		r.add_child(pic)
		var v := VBoxContainer.new()
		v.add_theme_constant_override(&"separation", -2)
		r.add_child(v)
		v.add_child(_l(u.name, H.FS, HD2DUI.CREAM, true, true))
		v.add_child(_l("Lv %d %s" % [u.level, _cls(u)], H.FS, HD2DUI.CREAM_DIM))
		_list.add_child(p)
	for c in _tabs_row.get_children():
		c.queue_free()
	for i in TABS.size():
		var tp: Control
		if i == tab:
			var pl := HD2DUI.Plate.new(HD2DUI.GOLD_HI, 2.5, false)
			pl.top = HD2DUI.GOLD.darkened(0.35)
			tp = pl
		else:
			tp = HD2DUI.Well.new(Color(HD2DUI.GOLD, 0.35), 2.5)
		var tl := _l(TABS[i], H.FS, HD2DUI.CREAM if i == tab else HD2DUI.MUTED, false, i == tab)
		tl.custom_minimum_size.x = 36
		tl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		tp.add_child(tl)
		_tabs_row.add_child(tp)
	if not editable:
		_tabs_row.add_child(_l("  (fight in progress: gear locked)", H.FS, HD2DUI.MUTED, false))
	for c in _page.get_children():
		c.queue_free()
	var u := current()
	if u == null:
		return
	_page.add_child(_header(u))
	match tab:
		0: _equip_page(u)
		1: _skills_page(u)
		2: _status_page(u)


func _cls(u: CombatUnit) -> String:
	return {"warrior": "Warrior", "light_bearer": "Light Bearer", "beast_tamer": "Beast Tamer"}.get(u.class_id, "Popple")


func _header(u: CombatUnit) -> Control:
	var r := HBoxContainer.new()
	r.add_theme_constant_override(&"separation", 6)
	var pw := HD2DUI.Well.new(Color(HD2DUI.GOLD, 0.5), 1.0)
	pw.lit = true
	var pic := TextureRect.new()
	pic.texture = TBHud.portrait_of(u.sheet)
	pic.custom_minimum_size = Vector2(32, 32)
	pic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	pic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	pic.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	pic.modulate = u.tint
	pw.add_child(pic)
	r.add_child(pw)
	var v := VBoxContainer.new()
	v.add_theme_constant_override(&"separation", 0)
	r.add_child(v)
	v.add_child(_l("%s   Lv %d %s" % [u.name, u.level, _cls(u)], H.FS * 2, HD2DUI.GOLD_HI, false, true))
	var ink := HD2DUI.CREAM
	var line := HBoxContainer.new()
	line.add_theme_constant_override(&"separation", 8)
	v.add_child(line)
	for pair in [["AP", u.max_ap(), "ap", H.AP_C], ["MP", u.max_mp(), "mp", H.MP_C], ["Jump", u.jump(), "jump", ink]]:
		var t := "%s %d" % [pair[0], pair[1]]
		if _flash.has(pair[2]):
			t += " (%+d)" % int(_flash[pair[2]])
		line.add_child(_l(t, H.FS, pair[3] if not _flash.has(pair[2]) else HD2DUI.HP_HI, false))
	return r


func _row_box(sel: bool) -> PanelContainer:
	if sel:  # the selected row: a lit gold well, as the menus' cursor
		var w := HD2DUI.Well.new(Color(HD2DUI.GOLD, 0.6), 2.0)
		w.lit = true
		return w
	var p := PanelContainer.new()
	var e := StyleBoxEmpty.new()
	e.set_content_margin_all(2)
	p.add_theme_stylebox_override(&"panel", e)
	return p


func _equip_page(u: CombatUnit) -> void:
	var ink := HD2DUI.CREAM
	var slots := CombatGear.slots(u.kind)
	# two columns, so the 13 master slots fit on one page
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override(&"h_separation", 6)
	grid.add_theme_constant_override(&"v_separation", 0)
	_page.add_child(grid)
	for i in slots.size():
		var slot := String(slots[i])
		var p := _row_box(i == row)
		p.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var v := VBoxContainer.new()
		v.add_theme_constant_override(&"separation", -3)
		p.add_child(v)
		var r := HBoxContainer.new()
		v.add_child(r)
		var sl := _l(String(ResonanceGear.data().get("slot_names", {}).get(slot, slot.capitalize())), H.FS, HD2DUI.MUTED, false)
		sl.custom_minimum_size.x = 46
		r.add_child(sl)
		var it := CombatGear.resolve(u.gear.get(slot, ""))
		var shown := String(it.get("name", "-")) if not it.is_empty() else "-"
		r.add_child(_l(("< %s >" if i == row and editable else "%s") % shown, H.FS, ink, false))
		var st := PackedStringArray()
		for k in it.get("stats", {}):
			st.append("%s %+d" % [String(k).to_upper(), int(it["stats"][k])])
		if not st.is_empty():
			var sv := _l("      " + "  ".join(st), H.FS, HD2DUI.CREAM_DIM, false)
			v.add_child(sv)
		grid.add_child(p)
	_page.add_child(_stats_line(u))


func _stats_line(u: CombatUnit) -> Control:
	var s := u.stats()
	var line := HBoxContainer.new()
	line.add_theme_constant_override(&"separation", 8)
	var vals := {"hp": u.max_hp(), "pwr": s.pwr, "grd": s.grd, "spr": s.spr, "spd": s.spd}
	for k in STAT_KEYS:
		var t := "%s %d" % [STAT_NAMES[k], vals[k]]
		if _flash.has(k):
			t += " (%+d)" % int(_flash[k])
		line.add_child(_l(t, H.FS, HD2DUI.HP_HI if _flash.has(k) else HD2DUI.CREAM, false))
	return line


func _skills_page(u: CombatUnit) -> void:
	var ink := HD2DUI.CREAM
	for i in u.skills.size():
		var sk := CombatSkills.get_skill(String(u.skills[i]))
		var p := _row_box(i == row)
		var r := HBoxContainer.new()
		p.add_child(r)
		var nl := _l(String(sk.get("name", u.skills[i])), H.FS, ink, false)
		nl.custom_minimum_size.x = 70
		r.add_child(nl)
		var rg: Array = sk.get("range", [1, 1])
		var info := "%d AP   range %d-%d   %s   %s" % [int(sk.get("ap", 2)), int(rg[0]), int(rg[1]),
			String(sk.get("element", "neutral")).capitalize(), ("power %d" % int(sk.get("power", 0))) if int(sk.get("power", 0)) > 0 else String(sk.get("kind", "")).capitalize()]
		r.add_child(_l(info, H.FS, HD2DUI.CREAM_DIM, false))
		_page.add_child(p)
	var fus := CombatSkills.open_fusions([], u.skills)
	if not fus.is_empty():
		_page.add_child(_l("Fusions (chain 3 in this order)", H.FS, HD2DUI.MUTED, false))
		for f: Dictionary in fus:
			var names := PackedStringArray()
			for l in f["links"]:
				names.append(String(CombatSkills.get_skill(String(l)).get("name", l)))
			_page.add_child(_l("%s:  %s" % [f["name"], " > ".join(names)], H.FS, HD2DUI.GOLD, false))


func _status_page(u: CombatUnit) -> void:
	_page.add_child(_stats_line(u))
	var types := PackedStringArray()
	for t in u.types:
		types.append(Elements.name_of(int(t)))
	_page.add_child(_l("Element %s   HP %d/%d" % [" / ".join(types), u.hp, u.max_hp()], H.FS, HD2DUI.CREAM, false))
	if u.owner_id != "":
		_page.add_child(_l("Bonded to %s" % u.owner_id.capitalize(), H.FS, HD2DUI.CREAM_DIM, false))


func _unhandled_input(e: InputEvent) -> void:
	if not visible or not (e is InputEventKey) or not e.pressed or e.echo:
		return
	var k := (e as InputEventKey).physical_keycode
	match k:
		KEY_ESCAPE, KEY_I:
			close()
		KEY_TAB:
			set_tab(tab + 1)
		KEY_Q:
			select_member(member - 1)
		KEY_E:
			select_member(member + 1)
		KEY_W, KEY_UP:
			select_row(row - 1)
		KEY_S, KEY_DOWN:
			select_row(row + 1)
		KEY_A, KEY_LEFT:
			cycle(-1)
		KEY_D, KEY_RIGHT:
			cycle(1)
		_:
			return
	get_viewport().set_input_as_handled()
