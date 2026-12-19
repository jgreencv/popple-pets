extends Node3D
## Party screen v0.1 (3D build): roster -> Popple page / Hero page -> Artifact picker.
## The selected member turns slowly on a soft pedestal on the left; the clean UI sits on the right.
## Keys: arrows/WASD move, Enter select, Esc back, Q/E switch member. `-- --demo` runs a ~30 s autopilot.
## Data: three_d/party/party_data.json (real stats where they exist, placeholders marked _ph).

const INK := Color("4a3a52")
const INK_SOFT := Color("7a6a80")
const PAPER := Color(0.985, 0.965, 0.935, 0.92)
const GOLD := Color("d9b46a")
const HP_C := Color("6cc4a4")
const CORAL := Color("e07a6e")
const GREEN := Color("4fa77f")
const EL_COL := {"Water": Color("6aa8d8"), "Fire": Color("e88a5a"), "Neutral": Color("b3a6bd")}
const STAT_KEYS := ["hp", "pwr", "grd", "spr", "spd", "move", "jump"]
const STAT_NAMES := {"hp": "HP", "pwr": "POW", "grd": "GRD", "spr": "SPR", "spd": "SPD", "move": "Move", "jump": "Jump"}

static var SANS: SystemFont
static var SERIF: SystemFont

var data: Dictionary
var members: Array = []
var arts: Dictionary = {}  # id -> artifact
var screen := "roster"  # roster | page | picker
var roster_i := 0
var member_i := 0
var slot_i := 0  # artifact slot / gear row on the page
var tab_i := 0
var item_i := 1
var _ui: Control
var _content: Control
var _toast: Label
var _toast_t := 0.0
var _toast_panel: PanelContainer
var _pivot: Node3D
var _model: Node3D
var _shown := -2
var _demo := false
var _t := 0.0
var _steps: Array = []
var _cats: Array = []


func _ready() -> void:
	data = JSON.parse_string(FileAccess.get_file_as_string("res://three_d/party/party_data.json"))
	members = data["members"]
	for a in data["artifacts_ph"]:
		arts[a["id"]] = a
	_cats = ["All"] + Array(data["categories"])
	_demo = "--demo" in OS.get_cmdline_user_args()
	_build_world()
	_build_ui()
	_refresh()
	if _demo:
		_steps = [
			[1.5, KEY_DOWN], [3.0, KEY_DOWN], [4.2, KEY_DOWN], [5.4, KEY_UP], [6.0, KEY_UP],
			[7.2, KEY_ENTER], [9.6, KEY_DOWN], [10.6, KEY_ENTER], [11.8, KEY_RIGHT],
			[13.6, KEY_DOWN], [15.0, KEY_UP], [16.4, KEY_ENTER], [18.6, KEY_ESCAPE],
			[19.6, KEY_DOWN], [20.4, KEY_ENTER], [23.6, KEY_E], [25.4, KEY_DOWN], [26.4, KEY_DOWN],
			[28.4, KEY_ESCAPE], [30.5, -1]]


# ------------------------------------------------------------ 3D stage
func _build_world() -> void:
	var env := WorldEnvironment.new()
	var e := Environment.new()
	e.background_mode = Environment.BG_COLOR
	e.background_color = Color("eedbe6")
	e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	e.ambient_light_color = Color("e6dcf0")
	e.ambient_light_energy = 0.3
	e.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	e.fog_enabled = false  # GL Compatibility fog washes the frame out (see slice1)
	env.environment = e
	add_child(env)

	var sun := DirectionalLight3D.new()
	sun.light_color = Color("fff0dc")
	sun.light_energy = 0.9
	sun.shadow_enabled = true
	sun.shadow_blur = 2.0
	sun.directional_shadow_max_distance = 8.0
	sun.rotation = Vector3(deg_to_rad(-50), deg_to_rad(28), 0)
	add_child(sun)
	var warm := OmniLight3D.new()
	warm.light_color = Color("ffd9a8")
	warm.light_energy = 0.35
	warm.omni_range = 4.0
	warm.position = Vector3(0.9, 1.6, 1.4)
	add_child(warm)

	var floor_m := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(40, 40)
	floor_m.mesh = pm
	floor_m.material_override = PP3DToon.wmat(Color("bfaec6"), 0.0)
	floor_m.position.y = -0.2
	add_child(floor_m)
	# soft pedestal: a cream drum with a gold ring and a pale rug disc
	PP3DToon.add(self, PP3DToon.cyl(0.85, 0.85, 0.02, 48), Color("e2cfd2"), Vector3(0, -0.19, 0)).material_override = PP3DToon.wmat(Color("e2cfd2"), 0.0)
	var drum := PP3DToon.add(self, PP3DToon.cyl(0.5, 0.55, 0.2, 48), Color("fbf3e8"), Vector3(0, -0.1, 0))
	drum.material_override = PP3DToon.wmat(Color("fbf3e8"), 0.25)
	var ring := PP3DToon.add(self, PP3DToon.cyl(0.515, 0.515, 0.04, 64), GOLD, Vector3(0, -0.025, 0))
	ring.material_override = PP3DToon.wmat(GOLD, 0.3)
	var top := PP3DToon.add(self, PP3DToon.cyl(0.49, 0.49, 0.012, 64), Color("fdf8f0"), Vector3(0, 0.007, 0))
	top.material_override = PP3DToon.wmat(Color("fdf8f0"), 0.0)

	_pivot = Node3D.new()
	add_child(_pivot)
	var cam := Camera3D.new()
	cam.fov = 34.0
	add_child(cam)
	cam.look_at_from_position(Vector3(0, 1.0, 3.7), Vector3(0, 0.3, 0))
	cam.h_offset = 1.38


func _show_model(i: int) -> void:
	if i == _shown:
		return
	_shown = i
	if _model:
		_model.queue_free()
		_model = null
	if i < 0 or i >= members.size():
		return
	var m: Dictionary = members[i]
	if m["model"] == "hero":
		var h := PP3DKit.make_hero()
		_pivot.add_child(h)
		h.scale = Vector3.ONE * 0.55 * PP3DHero.HEIGHT / PP3DKit.hero_height()
		_model = h
	else:
		var p := PP3DKit.make_popple()
		_pivot.add_child(p)
		p.build(m["model"])
		var ht: float = PP3DPopple.HEIGHTS.get(m["model"], 0.3)
		p.scale = Vector3.ONE * clampf(0.5 / ht, 1.0, 2.4)
		_model = p
	_pivot.rotation.y = PI - 0.5


func _process(delta: float) -> void:
	_pivot.rotation.y += delta * 0.45
	if _toast_t > 0.0:
		_toast_t -= delta
		_toast_panel.modulate.a = clampf(_toast_t * 2.0, 0.0, 1.0)
	if _demo:
		_t += delta
		while _steps.size() > 0 and _t >= _steps[0][0]:
			var k: int = _steps.pop_front()[1]
			if k < 0:
				get_tree().quit()
				return
			_press(k)


func _unhandled_input(ev: InputEvent) -> void:
	if ev is InputEventKey and ev.pressed and not ev.echo:
		_press(ev.keycode)


# ------------------------------------------------------------ input / state
func _press(k: int) -> void:
	var dy := 0
	var dx := 0
	match k:
		KEY_UP, KEY_W: dy = -1
		KEY_DOWN, KEY_S: dy = 1
		KEY_LEFT, KEY_A: dx = -1
		KEY_RIGHT, KEY_D: dx = 1
	match screen:
		"roster":
			if dy != 0:
				roster_i = wrapi(roster_i + dy, 0, members.size() + 1)
			elif k == KEY_ENTER or k == KEY_KP_ENTER or k == KEY_SPACE:
				if roster_i < members.size():
					member_i = roster_i
					slot_i = 0
					screen = "page"
				else:
					_say("Open slot: befriend a Popple to fill it.")
			elif k == KEY_Q or k == KEY_E:
				roster_i = wrapi(roster_i + (1 if k == KEY_E else -1), 0, members.size())
		"page":
			var m: Dictionary = members[member_i]
			var n: int = m["gear"].size() if m["kind"] == "hero" else 3
			if dy != 0:
				slot_i = wrapi(slot_i + dy, 0, n)
			elif k == KEY_ESCAPE or k == KEY_BACKSPACE:
				roster_i = member_i
				screen = "roster"
			elif k == KEY_Q or k == KEY_E:
				member_i = wrapi(member_i + (1 if k == KEY_E else -1), 0, members.size())
				slot_i = 0
			elif k == KEY_ENTER or k == KEY_KP_ENTER or k == KEY_SPACE:
				if m["kind"] == "hero":
					_say("Gear swaps open in the gear lane (CHAR-gear-progression).")
				else:
					screen = "picker"
					tab_i = 0
					item_i = 1
		"picker":
			if dx != 0:
				tab_i = wrapi(tab_i + dx, 0, _cats.size())
				item_i = 1 if _list().size() > 1 else 0
			elif dy != 0:
				item_i = wrapi(item_i + dy, 0, _list().size())
			elif k == KEY_ESCAPE or k == KEY_BACKSPACE:
				screen = "page"
			elif k == KEY_ENTER or k == KEY_KP_ENTER or k == KEY_SPACE:
				_equip()
	_refresh()


func _list() -> Array:
	var out: Array = [""]  # "" = empty the slot
	for a in data["artifacts_ph"]:
		if tab_i == 0 or a["cat"] == _cats[tab_i]:
			out.append(a["id"])
	return out


func _in_use(id: String) -> int:
	var n := 0
	for m in members:
		if m.has("artifacts"):
			n += Array(m["artifacts"]).count(id)
	return n


func _equip() -> void:
	var m: Dictionary = members[member_i]
	var id: String = _list()[item_i]
	var cur: String = m["artifacts"][slot_i]
	if id != "" and id != cur and _in_use(id) >= int(arts[id]["owned"]):
		_say("All %s are in use." % arts[id]["name"])
		return
	m["artifacts"][slot_i] = id
	_say(("%s equipped on %s." % [arts[id]["name"], m["name"]]) if id != "" else "Slot emptied.")
	screen = "page"


func _say(t: String) -> void:
	_toast.text = t
	_toast_panel.reset_size()
	_toast_t = 2.2


## Final stats for a member with an optional artifact list override.
func _stats(m: Dictionary, art_ids = null) -> Dictionary:
	var s := {}
	if m["kind"] == "hero":
		s = m["stats_ph"].duplicate()
		return s
	var lean: Dictionary = data["natures_ph"][m["nature"]]["lean"]
	for k in m["base"]:
		s[k] = int(round(float(m["base"][k]) * (1.0 + float(lean.get(k, 0)) / 100.0)))
	s["move"] = m["move_ph"]
	s["jump"] = m["jump_ph"]
	for id in (m["artifacts"] if art_ids == null else art_ids):
		if id != "":
			for k in arts[id]["deltas"]:
				s[k] = int(s.get(k, 0)) + int(arts[id]["deltas"][k])
	return s


# ------------------------------------------------------------ UI scaffolding
func _clean_theme() -> Theme:
	SANS = SystemFont.new()
	SANS.font_names = PackedStringArray(["Avenir Next", "Helvetica Neue", "Segoe UI", "Noto Sans", "DejaVu Sans", "sans-serif"])
	SANS.font_weight = 500
	SANS.antialiasing = TextServer.FONT_ANTIALIASING_GRAY
	SERIF = SystemFont.new()
	SERIF.font_names = PackedStringArray(["Cormorant Garamond", "Georgia", "Noto Serif", "DejaVu Serif", "serif"])
	SERIF.antialiasing = TextServer.FONT_ANTIALIASING_GRAY
	var th := Theme.new()
	th.default_font = SANS
	th.default_font_size = 10
	return th


func _sb(a := 0.92, border := 0.7, bw := 1, r := 6) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = Color(PAPER, a)
	s.set_corner_radius_all(r)
	s.border_color = Color(GOLD, border)
	s.set_border_width_all(bw)
	s.content_margin_left = 7
	s.content_margin_right = 7
	s.content_margin_top = 4
	s.content_margin_bottom = 4
	s.shadow_color = Color(0.2, 0.1, 0.25, 0.12)
	s.shadow_size = 3
	return s


func _panel(parent: Control, rect: Rect2, sel := false) -> PanelContainer:
	var p := PanelContainer.new()
	p.position = rect.position
	p.size = rect.size
	p.custom_minimum_size = rect.size
	p.add_theme_stylebox_override("panel", _sb(0.96 if sel else 0.92, 1.0 if sel else 0.7, 2 if sel else 1))
	parent.add_child(p)
	return p


func _label(t: String, size := 9, col := INK, serif := false) -> Label:
	var l := Label.new()
	l.text = t
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", col)
	if serif:
		l.add_theme_font_override("font", SERIF)
	return l


func _vbox(parent: Control, sep := 2) -> VBoxContainer:
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", sep)
	parent.add_child(v)
	return v


func _hbox(parent: Control, sep := 4) -> HBoxContainer:
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", sep)
	parent.add_child(h)
	return h


func _spacer(parent: Control) -> void:
	var c := Control.new()
	c.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	parent.add_child(c)


func _bar(col: Color, w: float, h: float, v: float) -> ProgressBar:
	var b := ProgressBar.new()
	b.show_percentage = false
	b.custom_minimum_size = Vector2(w, h)
	b.max_value = 1.0
	b.value = v
	var bg := StyleBoxFlat.new()
	bg.bg_color = Color(INK, 0.15)
	bg.set_corner_radius_all(int(h / 2))
	var fg := StyleBoxFlat.new()
	fg.bg_color = col
	fg.set_corner_radius_all(int(h / 2))
	b.add_theme_stylebox_override("background", bg)
	b.add_theme_stylebox_override("fill", fg)
	b.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	return b


func _chip(t: String, col: Color, size := 7) -> PanelContainer:
	var p := PanelContainer.new()
	var s := StyleBoxFlat.new()
	s.bg_color = col
	s.set_corner_radius_all(5)
	s.content_margin_left = 4
	s.content_margin_right = 4
	s.content_margin_top = 0
	s.content_margin_bottom = 1
	p.add_theme_stylebox_override("panel", s)
	p.add_child(_label(t, size, Color("fbf6ee")))
	p.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	return p


func _dot(col: Color, d: float, t := "", filled := true) -> PanelContainer:
	var p := PanelContainer.new()
	var s := StyleBoxFlat.new()
	s.bg_color = col if filled else Color(col, 0.0)
	s.border_color = col
	s.set_border_width_all(0 if filled else 1)
	s.set_corner_radius_all(int(d))
	p.add_theme_stylebox_override("panel", s)
	p.custom_minimum_size = Vector2(d, d)
	p.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	p.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	if t != "":
		var l := _label(t, int(d * 0.55), Color("fbf6ee"), true)
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		p.add_child(l)
	return p


func _key(k: String) -> PanelContainer:
	var p := PanelContainer.new()
	var s := StyleBoxFlat.new()
	s.bg_color = Color(INK, 0.88)
	s.set_corner_radius_all(3)
	s.content_margin_left = 4
	s.content_margin_right = 4
	s.content_margin_top = 0
	s.content_margin_bottom = 1
	p.add_theme_stylebox_override("panel", s)
	p.add_child(_label(k, 7, Color("fbf6ee")))
	return p


func _build_ui() -> void:
	var layer := CanvasLayer.new()
	layer.layer = 10
	add_child(layer)
	_ui = Control.new()
	_ui.theme = _clean_theme()
	_ui.set_anchors_preset(Control.PRESET_FULL_RECT)
	_ui.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(_ui)
	_content = Control.new()
	_content.set_anchors_preset(Control.PRESET_FULL_RECT)
	_content.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ui.add_child(_content)
	_toast_panel = PanelContainer.new()
	_toast_panel.add_theme_stylebox_override("panel", _sb(0.97, 1.0))
	_toast_panel.position = Vector2(250, 8)
	_toast_panel.modulate.a = 0.0
	_toast = _label("", 9, INK)
	_toast_panel.add_child(_toast)
	_ui.add_child(_toast_panel)

func _refresh() -> void:
	for c in _content.get_children():
		c.queue_free()
	var shown := roster_i if screen == "roster" else member_i
	_show_model(shown)
	# header
	var head := _hbox(_content, 6)
	head.position = Vector2(12, 8)
	var titles := {"roster": "Party", "page": "Party  ·  " + members[member_i]["name"], "picker": "Artifacts"}
	head.add_child(_label(titles[screen], 16, INK, true))
	var steps := ["Roster", "Page", "Artifacts"]
	var cur: int = {"roster": 0, "page": 1, "picker": 2}[screen]
	var crumbs := _hbox(head, 3)
	crumbs.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	for i in steps.size():
		if i > cur:
			break
		if i > 0:
			crumbs.add_child(_label(">", 7, INK_SOFT))
		crumbs.add_child(_label(steps[i], 8, INK if i == cur else INK_SOFT))
	_build_nameplate(shown)
	match screen:
		"roster": _build_roster()
		"page":
			if members[member_i]["kind"] == "hero":
				_build_hero_page()
			else:
				_build_popple_page()
		"picker": _build_picker()
	_build_hints()


func _build_nameplate(i: int) -> void:
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", _sb(0.9))
	p.position = Vector2(30, 222)
	p.custom_minimum_size = Vector2(110, 0)
	_content.add_child(p)
	var v := _vbox(p, 0)
	if i >= members.size():
		var l := _label("Open slot", 11, INK_SOFT, true)
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		v.add_child(l)
		return
	var m: Dictionary = members[i]
	var n := _label(m["name"], 12, INK, true)
	n.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(n)
	var sub := "Lv %d  ·  %s" % [m["level"], ("Hero" if m["kind"] == "hero" else m["element"] + " Popple")]
	var s := _label(sub, 7, INK_SOFT)
	s.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(s)


func _build_hints() -> void:
	var h := _hbox(_content, 3)
	h.position = Vector2(176, 254)
	var rows := {
		"roster": [["Up/Dn", "choose"], ["Enter", "open page"], ["Q/E", "switch"]],
		"page": [["Up/Dn", "slot"], ["Enter", "equip"], ["Q/E", "member"], ["Esc", "back"]],
		"picker": [["L/R", "category"], ["Up/Dn", "artifact"], ["Enter", "equip"], ["Esc", "back"]]}
	for r in rows[screen]:
		h.add_child(_key(r[0]))
		h.add_child(_label(r[1] + "  ", 8, INK))


# ------------------------------------------------------------ roster
func _portrait(m: Dictionary, d: float) -> PanelContainer:
	return _dot(EL_COL.get(m["element"], INK_SOFT), d, String(m["name"]).substr(0, 1))


func _build_roster() -> void:
	for i in members.size() + 1:
		var sel := i == roster_i
		var x := 172.0 if sel else 180.0
		var card := _panel(_content, Rect2(x, 32 + i * 54, 292, 48), sel)
		var row := _hbox(card, 7)
		if i >= members.size():
			row.add_child(_dot(Color(INK_SOFT, 0.5), 32, "", false))
			var v0 := _vbox(row, 1)
			v0.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			v0.add_child(_label("Open slot", 11, INK_SOFT, true))
			v0.add_child(_label("Befriend a Popple in the wild to fill it.", 8, INK_SOFT))
			continue
		var m: Dictionary = members[i]
		row.add_child(_portrait(m, 32))
		var v := _vbox(row, 1)
		v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var top := _hbox(v, 5)
		top.add_child(_label(m["name"], 12, INK, true))
		var lv := _label("Lv %d" % m["level"], 8, INK_SOFT)
		lv.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		top.add_child(lv)
		_spacer(top)
		top.add_child(_chip("Hero" if m["kind"] == "hero" else m["element"], EL_COL.get(m["element"], INK_SOFT)))
		var hp: Array = m["hp"]
		var hb := _hbox(v, 4)
		var hl := _label("HP", 7, INK_SOFT)
		hb.add_child(hl)
		hb.add_child(_bar(HP_C if float(hp[0]) / hp[1] > 0.5 else CORAL, 150, 5, float(hp[0]) / hp[1]))
		hb.add_child(_label("%d / %d" % [hp[0], hp[1]], 7, INK_SOFT))
		var q := _label(m["quip_ph"], 8, Color("6a4f6e"), true)
		q.add_theme_font_size_override("font_size", 9)
		v.add_child(q)


# ------------------------------------------------------------ pages
func _page_header(m: Dictionary, line2: String) -> void:
	var hp := _panel(_content, Rect2(176, 30, 296, 34))
	var row := _hbox(hp, 6)
	row.add_child(_portrait(m, 24))
	var v := _vbox(row, 0)
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var top := _hbox(v, 5)
	top.add_child(_label(m["name"], 13, INK, true))
	var lv := _label("Lv %d" % m["level"], 8, INK_SOFT)
	lv.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	top.add_child(lv)
	v.add_child(_label(line2, 7, INK_SOFT))
	var right := _vbox(row, 2)
	right.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	right.add_child(_chip(m["element"], EL_COL.get(m["element"], INK_SOFT)))
	if m.has("bond"):
		var bh := _hbox(right, 1)
		bh.add_child(_label("Bond", 7, INK_SOFT))
		for b in 5:
			bh.add_child(_dot(CORAL, 5, "", b < int(m["bond"])))


func _stat_panel(rect: Rect2, m: Dictionary, preview = null, title := "Stats") -> void:
	var p := _panel(_content, rect)
	var v := _vbox(p, 1)
	var th := _hbox(v)
	th.add_child(_label(title, 8, INK_SOFT))
	var cur := _stats(m)
	var nxt: Dictionary = _stats(m, preview) if preview != null else cur
	var lean: Dictionary = data["natures_ph"][m["nature"]]["lean"] if m.has("nature") else {}
	for k in STAT_KEYS:
		var r := _hbox(v, 3)
		var nl := _label(STAT_NAMES[k], 8, INK_SOFT)
		nl.custom_minimum_size.x = 24
		r.add_child(nl)
		var val := int(nxt.get(k, 0))
		var vl := _label(str(val), 9, INK)
		vl.custom_minimum_size.x = 15
		vl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		r.add_child(vl)
		if k in ["move", "jump"]:
			r.add_child(_spacer_fixed(rect.size.x - 81))
		else:
			r.add_child(_bar(Color(INK, 0.45), rect.size.x - 81, 3, clampf(val / 80.0, 0.0, 1.0)))
		var d := val - int(cur.get(k, 0))
		var dl := _label("", 8, INK_SOFT)
		dl.custom_minimum_size.x = 13
		if d != 0:
			dl.text = ("+%d" % d) if d > 0 else str(d)
			dl.add_theme_color_override("font_color", GREEN if d > 0 else CORAL)
		elif lean.get(k, 0) != 0 and preview == null:
			dl.text = "^" if lean[k] > 0 else "v"
			dl.add_theme_color_override("font_color", Color(GREEN if lean[k] > 0 else CORAL, 0.8))
		r.add_child(dl)


func _spacer_fixed(w: float) -> Control:
	var c := Control.new()
	c.custom_minimum_size = Vector2(w, 3)
	return c


func _skills_chart(rect: Rect2, m: Dictionary) -> void:
	var p := _panel(_content, rect)
	var v := _vbox(p, 1)
	var th := _hbox(v)
	th.add_child(_label("Skills & abilities", 8, INK_SOFT))
	_spacer(th)
	th.add_child(_dot(INK_SOFT, 5))
	th.add_child(_label("learned", 6, INK_SOFT))
	th.add_child(_dot(INK_SOFT, 5, "", false))
	th.add_child(_label("locked", 6, INK_SOFT))
	var bands: Array = m["bands"]
	var cw := floorf((rect.size.x - 14 - 70) / bands.size())
	var g := GridContainer.new()
	g.columns = bands.size() + 1
	g.add_theme_constant_override("h_separation", 0)
	g.add_theme_constant_override("v_separation", 2)
	v.add_child(g)
	g.add_child(_cell(_label("", 7), 70))
	for b in bands:
		var bv := VBoxContainer.new()
		bv.add_theme_constant_override("separation", -2)
		var s := _label(b["stage"], 7, INK, true)
		s.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		s.clip_text = true
		bv.add_child(s)
		var l := _label(b["label"], 6, INK_SOFT)
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		bv.add_child(l)
		var mark := Color(GOLD, 0.0)
		if int(m["level"]) >= int(b["from"]):
			mark = Color(GOLD, 0.25)
		g.add_child(_cell(bv, cw, mark))
	var bond := int(m.get("bond", 5))
	for sk in m["skills"]:
		var nh := HBoxContainer.new()
		nh.add_theme_constant_override("separation", 3)
		var ec: Color = EL_COL.get(sk["el"], INK_SOFT)
		nh.add_child(_dot(ec, 6))
		var learned := int(m["level"]) >= int(sk["lv"]) and bond >= int(sk["bond"])
		nh.add_child(_label(sk["name"], 8, INK if learned else INK_SOFT))
		g.add_child(_cell(nh, 70))
		var col_of := 0
		for bi in bands.size():
			if int(sk["lv"]) >= int(bands[bi]["from"]):
				col_of = bi
		for bi in bands.size():
			var c: Control
			if bi == col_of:
				var ch := HBoxContainer.new()
				ch.alignment = BoxContainer.ALIGNMENT_CENTER
				ch.add_theme_constant_override("separation", 2)
				if learned:
					ch.add_child(_dot(ec, 8))
				else:
					ch.add_child(_dot(Color(INK_SOFT, 0.6), 7, "", false))
					var req := "Lv%d" % sk["lv"] + (" B%d" % sk["bond"] if int(sk["bond"]) > 0 else "")
					var rl := _label(req, 6, INK_SOFT)
					rl.custom_minimum_size.x = cw - 12
					ch.add_child(rl)
				c = ch
			elif bi > col_of:
				c = _bar(Color(ec, 0.7) if learned else Color(INK, 0.12), cw - 6, 2, 1.0)
				c.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
			else:
				c = _label("", 6)
			g.add_child(_cell(c, cw))


func _cell(c: Control, w: float, bg := Color(0, 0, 0, 0)) -> PanelContainer:
	var p := PanelContainer.new()
	var s := StyleBoxFlat.new()
	s.bg_color = bg
	s.set_corner_radius_all(3)
	p.add_theme_stylebox_override("panel", s)
	p.custom_minimum_size = Vector2(w, 12)
	p.add_child(c)
	return p


func _build_popple_page() -> void:
	var m: Dictionary = members[member_i]
	var stage: String = m["bands"][0]["stage"]
	for b in m["bands"]:
		if int(m["level"]) >= int(b["from"]):
			stage = b["stage"]
	_page_header(m, "%s Popple  ·  Stage: %s  ·  HP %d/%d" % [m["element"], stage, m["hp"][0], m["hp"][1]])
	_stat_panel(Rect2(176, 68, 100, 112), m)
	_skills_chart(Rect2(280, 68, 192, 112), m)
	# nature card
	var nat: Dictionary = data["natures_ph"][m["nature"]]
	var np := _panel(_content, Rect2(176, 184, 100, 64))
	var nv := _vbox(np, 1)
	var nh := _hbox(nv)
	nh.add_child(_label("Nature", 8, INK_SOFT))
	_spacer(nh)
	nh.add_child(_label(m["nature"], 10, INK, true))
	var leans := []
	for k in nat["lean"]:
		leans.append("%s %+d%%" % [STAT_NAMES[k], nat["lean"][k]])
	nv.add_child(_label("  ".join(leans), 7, Color("8a6a4a")))
	var line := _label(nat["line"], 7, Color("6a4f6e"), true)
	line.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	line.custom_minimum_size.x = 86
	nv.add_child(line)
	# artifacts
	var ap := _panel(_content, Rect2(280, 184, 192, 64))
	var av := _vbox(ap, 1)
	var ah := _hbox(av)
	ah.add_child(_label("Artifacts", 8, INK_SOFT))
	_spacer(ah)
	ah.add_child(_label("3 slots", 7, INK_SOFT))
	for i in 3:
		var id: String = m["artifacts"][i]
		var sel := i == slot_i
		var rp := PanelContainer.new()
		var rs := StyleBoxFlat.new()
		rs.bg_color = Color(GOLD, 0.28) if sel else Color(INK, 0.05)
		rs.set_corner_radius_all(3)
		rs.content_margin_left = 4
		rs.content_margin_right = 4
		rp.add_theme_stylebox_override("panel", rs)
		av.add_child(rp)
		var r := _hbox(rp, 4)
		r.add_child(_label(str(i + 1), 7, INK_SOFT))
		if id == "":
			r.add_child(_label("- empty -", 8, INK_SOFT))
		else:
			r.add_child(_label(arts[id]["name"], 8, INK))
			_spacer(r)
			r.add_child(_delta_row(arts[id]["deltas"]))
		if sel:
			if id == "":
				_spacer(r)
			r.add_child(_label("<", 8, Color("b08a3e")))


func _delta_row(d: Dictionary) -> HBoxContainer:
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 4)
	h.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	for k in d:
		h.add_child(_label("%s %+d" % [STAT_NAMES[k], d[k]], 7, GREEN if int(d[k]) > 0 else CORAL))
	return h


func _delta_text(d: Dictionary) -> String:
	var parts := []
	for k in d:
		parts.append("%s %+d" % [STAT_NAMES[k], d[k]])
	return "  ".join(parts)


func _build_hero_page() -> void:
	var m: Dictionary = members[member_i]
	_page_header(m, m["sub"] + "  ·  HP %d/%d" % [m["hp"][0], m["hp"][1]])
	_stat_panel(Rect2(176, 68, 100, 112), m)
	_skills_chart(Rect2(280, 68, 192, 112), m)
	var cp := _panel(_content, Rect2(176, 184, 100, 64))
	var cv := _vbox(cp, 1)
	cv.add_child(_label("Class path", 8, INK_SOFT))
	cv.add_child(_label(m["path_name"], 9, INK, true))
	var steps: PackedStringArray = String(m["class_path"]).split("  >  ")
	for i in steps.size():
		var r := _hbox(cv, 3)
		r.add_child(_dot(GOLD if i == 0 else Color(INK_SOFT, 0.6), 5, "", i == 0))
		r.add_child(_label(steps[i], 7, INK if i == 0 else INK_SOFT))
	var gp := _panel(_content, Rect2(280, 184, 192, 64))
	var gv := _vbox(gp, 1)
	var gh := _hbox(gv)
	gh.add_child(_label("Gear  ·  tier A", 8, INK_SOFT))
	_spacer(gh)
	gh.add_child(_label(m["gear"][slot_i][0] + ": " + m["gear"][slot_i][1], 7, INK))
	var g := GridContainer.new()
	g.columns = 2
	g.add_theme_constant_override("h_separation", 4)
	g.add_theme_constant_override("v_separation", 0)
	gv.add_child(g)
	var gear: Array = m["gear"]
	for i in gear.size():
		var rp := PanelContainer.new()
		var rs := StyleBoxFlat.new()
		rs.bg_color = Color(GOLD, 0.28) if i == slot_i else Color(0, 0, 0, 0)
		rs.set_corner_radius_all(3)
		rs.content_margin_left = 2
		rp.add_theme_stylebox_override("panel", rs)
		rp.custom_minimum_size.x = 86
		var r := _hbox(rp, 3)
		var sl := _label(gear[i][0], 6, INK_SOFT)
		sl.custom_minimum_size.x = 24
		r.add_child(sl)
		var nm := _label(gear[i][1], 7, INK)
		nm.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		nm.custom_minimum_size.x = 56
		r.add_child(nm)
		g.add_child(rp)


# ------------------------------------------------------------ artifact picker
func _build_picker() -> void:
	var m: Dictionary = members[member_i]
	var hp := _panel(_content, Rect2(176, 30, 296, 34))
	var hv := _vbox(hp, 2)
	var top := _hbox(hv, 5)
	top.add_child(_label("%s  ·  slot %d" % [m["name"], slot_i + 1], 11, INK, true))
	_spacer(top)
	var cur_id: String = m["artifacts"][slot_i]
	top.add_child(_label("now: " + (arts[cur_id]["name"] if cur_id != "" else "empty"), 7, INK_SOFT))
	var tabs := _hbox(hv, 3)
	for i in _cats.size():
		var c := PanelContainer.new()
		var s := StyleBoxFlat.new()
		s.bg_color = INK if i == tab_i else Color(INK, 0.08)
		s.set_corner_radius_all(4)
		s.content_margin_left = 5
		s.content_margin_right = 5
		c.add_theme_stylebox_override("panel", s)
		c.add_child(_label(_cats[i], 7, Color("fbf6ee") if i == tab_i else INK))
		tabs.add_child(c)
	# list
	var lp := _panel(_content, Rect2(176, 68, 168, 128))
	var lv := _vbox(lp, 1)
	var lh := _hbox(lv)
	lh.add_child(_label("Artifact", 7, INK_SOFT))
	_spacer(lh)
	lh.add_child(_label("in use / owned", 7, INK_SOFT))
	var lst := _list()
	var first := clampi(item_i - 6, 0, maxi(0, lst.size() - 8))
	for i in range(first, mini(lst.size(), first + 8)):
		var id: String = lst[i]
		var rp := PanelContainer.new()
		var rs := StyleBoxFlat.new()
		rs.bg_color = Color(GOLD, 0.3) if i == item_i else Color(0, 0, 0, 0)
		rs.set_corner_radius_all(3)
		rs.content_margin_left = 3
		rs.content_margin_right = 3
		rp.add_theme_stylebox_override("panel", rs)
		lv.add_child(rp)
		var r := _hbox(rp, 4)
		if id == "":
			r.add_child(_label("- leave empty -", 8, INK_SOFT))
			continue
		var a: Dictionary = arts[id]
		var full := _in_use(id) >= int(a["owned"]) and id != cur_id
		r.add_child(_dot(_cat_col(a["cat"]), 5))
		r.add_child(_label(a["name"], 8, INK_SOFT if full else INK))
		if id in m["artifacts"]:
			r.add_child(_label("E", 6, Color("b08a3e")))
		_spacer(r)
		r.add_child(_label("%d / %d" % [_in_use(id), a["owned"]], 8, CORAL if full else INK))
	# preview
	var pick: String = lst[item_i]
	var arr: Array = Array(m["artifacts"]).duplicate()
	arr[slot_i] = pick
	_stat_panel(Rect2(348, 68, 124, 128), m, arr, "Preview")
	# help box
	var hb := _panel(_content, Rect2(176, 200, 296, 48))
	var hbv := _vbox(hb, 1)
	if pick == "":
		hbv.add_child(_label("Leave empty", 10, INK, true))
		hbv.add_child(_label("Take the artifact off and keep the slot open.", 8, INK_SOFT))
	else:
		var a: Dictionary = arts[pick]
		var h := _hbox(hbv, 5)
		h.add_child(_label(a["name"], 11, INK, true))
		h.add_child(_chip(a["cat"], _cat_col(a["cat"])))
		_spacer(h)
		h.add_child(_delta_row(a["deltas"]))
		var d := _label(a["help"], 8, Color("6a4f6e"))
		d.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		d.custom_minimum_size.x = 280
		hbv.add_child(d)


func _cat_col(c: String) -> Color:
	return {"Charm": Color("8fbf7a"), "Bead": Color("e88a5a"), "Knot": Color("6aa8d8"),
		"Ward": Color("a69a8a"), "Locket": Color("d79ac0")}.get(c, INK_SOFT)
