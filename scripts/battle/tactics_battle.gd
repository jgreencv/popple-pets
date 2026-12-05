extends Node2D
## Grid tactics battle (Tide Dojo): the hero + the Popples picked at the entrance (up to 6) vs trainer Kaito and a
## roster that scales with your party. Turn order by SPD (BattleRules), formulas from scripts/core.
##
## v0.2 presentation, fewer inputs (Jerome: "too many clicks before anything is cast"):
##  * the move range shows by itself at turn start: click / Enter a blue cell to move (no Move button)
##  * the side panel holds a portrait card (HP / SP) and a vertical action strip: Attack, the hero's 3 skills (or the
##    Popple's skill), Item, Wait, on keys 1-6. Picking an action lights the valid targets at once; clicking a target
##    executes it. Two inputs per action.
##  * hover / cursor over a target: damage %, hit %, flank bonus
##  * camera nudge to the acting unit, slide-in turn banner, element-coloured damage pops, hit-stop, victory card
## Keys: 1-6 actions, arrows / WASD cursor, Enter / Space / J confirm, Esc / K / right-click back.
## Dev: F2 (or Tab) toggles auto-battle; ?auto=1 starts with it on.

const COLS := 8
const ROWS := 4
const CELL := Vector2(40, 17)
const ORIGIN := Vector2(64, 196)  ## top-left of the grid on the 480x270 backdrop floor
const PANEL_X := 392
const PLAYER_CELLS := [Vector2i(1, 0), Vector2i(0, 1), Vector2i(0, 3), Vector2i(2, 1), Vector2i(2, 3), Vector2i(0, 2)]  ## spaced so everyone can step
const HERO_CELL := Vector2i(1, 2)
const ENEMY_CELLS := [Vector2i(5, 3), Vector2i(6, 0), Vector2i(6, 2), Vector2i(7, 1), Vector2i(7, 3)]
const RIVALS := [&"kindlit", &"ripplet", &"dipdot", &"koiloo", &"gillbub"]
const TRAINER_LEVEL := 6
const PETAL_REWARD := 10

enum Mode { BUSY, IDLE, TARGET, DONE }

var units: Array[BattleUnit] = []
var order: Array = []
var turn_index := -1
var current: BattleUnit
var mode := Mode.BUSY
var cursor := Vector2i.ZERO
var move_cells: Array[Vector2i] = []
var target_cells: Array[Vector2i] = []
var target_color := Color(1.0, 0.45, 0.4, 0.35)
var actions: Array = []  ## current unit's action strip
var pending: Dictionary = {}  ## the chosen action
var hover_cell := Vector2i(-1, -1)
var round_no := 0
var rng := RandomNumberGenerator.new()
var auto_play := false
var won := false
var _ko_xp := 0

var _cam: Camera2D
var _grid: Node2D
var _units_root: Node2D
var _ui: CanvasLayer
var _uiroot: Control
var _panel: Control
var _turn_bar: Control
var _banner: Control
var _banner_label: Label
var _log: Label
var _tip: Control
var _tip_text := ""
var _card: Control
var _card_wait := false
var _strip_hover := -1
var _portraits: Dictionary = {}
## v0.5 portrait: the grid sits on top (camera zoomed to fit 270 wide), the unit card and the action strip
## become a bottom sheet (2 columns of thumb-sized buttons), and targets are tapped on the grid.
var _cam_base := Vector2(240, 135)
var _banner_w := float(PANEL_X - 4)
var _help: Label
var _logbg: ColorRect
const GRID_CENTER := Vector2(224, 230)  ## world centre of the 8x4 grid


func _ready() -> void:
	rng.randomize()
	auto_play = Game.url_param("auto") == "1"
	Game.current_scene = Game.BATTLE_SCENE
	_build_backdrop()
	_grid = Node2D.new()
	_grid.draw.connect(_draw_grid)
	add_child(_grid)
	_units_root = Node2D.new()
	_units_root.y_sort_enabled = true
	add_child(_units_root)
	_cam = Camera2D.new()
	_cam.position = Vector2(240, 135)
	_cam.position_smoothing_enabled = true
	_cam.position_smoothing_speed = 5.0
	add_child(_cam)
	_cam.make_current()
	_build_ui()
	_apply_layout()
	Layout.changed.connect(func(_m: String) -> void: _apply_layout())
	_spawn_units()
	_refresh_turn_bar()
	# v0.6 lighting: shrine mood + lantern rig, lit units, grid overlay stays full bright (docs/lighting/PLAN.md)
	Lighting.attach(self, &"dojo_day", {"rig": "cloud_shrine", "camera": _cam})
	Lighting.light_actors(_units_root)
	Lighting.make_unlit(_grid)
	await get_tree().create_timer(0.4).timeout
	_say("Tide Dojo trial! Defeat Kaito's team.")
	_next_turn()


## The backdrop plus mirrored copies around it, so the camera nudge never shows an edge.
func _build_backdrop() -> void:
	var tex: Texture2D = load("res://assets/backdrops/cloud-shrine-480.png")
	for oy in [-1, 0, 1]:
		for ox in [-1, 0, 1]:
			var s := Sprite2D.new()
			s.texture = tex
			s.centered = false
			s.position = Vector2(ox * 480, oy * 270)
			s.flip_h = ox != 0
			s.flip_v = oy != 0
			add_child(s)


# ---------- setup ----------

func _spawn_units() -> void:
	var cd := Game.class_data()
	var hero := _add_unit(Game.hero_name(), 0, Game.hero_sheets(), Game.hero_stats(), Game.hero_level,
		[cd.element], Game.attack_move(), null, HERO_CELL, Game.hero_height())
	hero.is_hero = true
	hero.base_spd = cd.base_stats.spd
	hero.set_tint(Game.hero_visual())
	for i in 3:
		var sd := Game.skill(i)
		if sd:
			hero.skills.append(sd)
	var picked := _picked_popples()
	for i in picked.size():
		_add_popple_unit(picked[i], 0, PLAYER_CELLS[i])
	# Kaito + a roster that scales with how many Popples you bring (SYSTEMS.md 2: 4+ vs a pair was too easy)
	var trainer := _add_unit("Kaito", 1, Game.SHEETS["trainer"], HeroClass.base_stats("monk").at_level(TRAINER_LEVEL), TRAINER_LEVEL,
		[Elements.Type.NEUTRAL], HeroClass.move("monk", "attack"), HeroClass.move("monk", "skill"), Vector2i(5, 1), Game.HERO_HEIGHT)
	trainer.is_trainer = true
	trainer.base_spd = HeroClass.base_stats("monk").spd
	var avg := 0.0
	for p in picked:
		avg += p.level
	avg = avg / maxf(1.0, picked.size())
	var n := BattleRules.rival_count(picked.size())
	for i in n:
		var id: StringName = RIVALS[i % RIVALS.size()]
		if not Game.db.has(id):
			id = &"foxkit"
		var rp := Popple.create(Game.db.get_species(id), maxi(5, int(round(avg))))
		_add_popple_unit(rp, 1, ENEMY_CELLS[i])


func _picked_popples() -> Array[Popple]:
	var out: Array[Popple] = []
	for uid in Game.battle_pick:
		var p := Game.party.get_uid(uid)
		if p and not out.has(p):
			out.append(p)
	if out.is_empty():
		for p in Game.party.members:
			out.append(p)
	for p in out:
		p.hp = maxi(1, p.hp)
	return out.slice(0, 6)


func _add_popple_unit(p: Popple, team: int, c: Vector2i) -> BattleUnit:
	var sheet := p.species.sprite_sheet
	var tint := Color.WHITE
	if sheet == "":
		sheet = "res://assets/sprites/v6/foxkit.png"  # TODO(art)
		tint = Color(0.7, 0.85, 1.0)
	var basic: MoveData = p.species.basic_move if p.species.basic_move != null else p.species.combat_skill
	var u := _add_unit(p.display_name() if team == 0 else "Kaito's " + p.display_name(), team, sheet, p.stats(), p.level,
		Array(p.species.elements), basic, p.species.combat_skill, c, p.species.height_px, tint)
	u.popple = p
	PoppleLook.dress(u.sprite, p.species, u.sprite.material as ShaderMaterial)  # v0.6 systems: evolved forms' stand-in look
	u.move_base = SheetLoader.move_base(u.sprite.sprite_frames)
	u.play_idle()
	u.base_spd = p.species.base_stats.spd
	u.hp = clampi(p.hp, 1, u.max_hp) if team == 0 else u.max_hp
	return u


func _add_unit(n: String, team: int, sheet: Variant, st: Stats, lvl: int, types: Array, atk: MoveData, skl: MoveData,
		c: Vector2i, h: int, tint: Color = Color.WHITE) -> BattleUnit:
	var u := BattleUnit.new()
	u.height_px = h
	_units_root.add_child(u)
	u.setup(n, team, sheet, st, lvl, types, atk, skl, tint)
	u.cell = c
	u.position = cell_pos(c)
	u.died.connect(_on_unit_died)
	units.append(u)
	return u


# ---------- UI ----------

func _build_ui() -> void:
	_ui = CanvasLayer.new()
	_ui.layer = 10
	add_child(_ui)
	_uiroot = Control.new()
	_uiroot.theme = UITheme.get_theme()
	_uiroot.set_anchors_preset(Control.PRESET_FULL_RECT)
	_uiroot.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ui.add_child(_uiroot)
	_turn_bar = Control.new()
	_turn_bar.position = Vector2(4, 4)
	_turn_bar.size = Vector2(380, 30)
	_turn_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_turn_bar.draw.connect(_draw_turn_bar)
	_uiroot.add_child(_turn_bar)
	_panel = Control.new()
	_panel.position = Vector2(PANEL_X, 4)
	_panel.size = Vector2(84, 200)
	_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	_panel.draw.connect(_draw_panel)
	_panel.gui_input.connect(_on_panel_input)
	_uiroot.add_child(_panel)
	_banner = Control.new()
	_banner.position = Vector2(-480, 96)
	_banner.size = Vector2(PANEL_X - 4, 26)
	_banner.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_banner.draw.connect(func() -> void:
		var col := UITheme.ALLY if current == null or current.team == 0 else UITheme.FOE
		var bw := _banner_w
		_banner.draw_rect(Rect2(0, 2, bw, 22), Color(UITheme.INK, 0.86))
		_banner.draw_rect(Rect2(0, 2, bw, 1), col)
		_banner.draw_rect(Rect2(0, 23, bw, 1), col))
	_uiroot.add_child(_banner)
	_banner_label = UITheme.label("", UITheme.GOLD, 2)
	_banner_label.size = Vector2(PANEL_X - 4, 20)
	_banner_label.position = Vector2(0, 5)
	_banner_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_banner.add_child(_banner_label)
	var logbg := ColorRect.new()
	_logbg = logbg
	logbg.color = Color(UITheme.INK, 0.72)
	logbg.position = Vector2(4, 36)
	logbg.size = Vector2(PANEL_X - 8, 12)
	logbg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_uiroot.add_child(logbg)
	_log = UITheme.label("", UITheme.PAPER)
	_log.position = Vector2(8, 37)
	_log.size = Vector2(PANEL_X - 16, 10)
	_uiroot.add_child(_log)
	_tip = Control.new()
	_tip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_tip.draw.connect(_draw_tip)
	_uiroot.add_child(_tip)
	var help := UITheme.label("1-6  action\nclick  target\nblue = move\nEsc  back\nF2   auto", UITheme.MUTED)
	help.position = Vector2(PANEL_X + 2, 196)
	help.modulate.a = 0.8
	_help = help
	_uiroot.add_child(help)
	if Game.wants_touch():
		help.text = "TAP ACTION\nTHEN TARGET\nBLUE = MOVE"


func _portrait(u: BattleUnit) -> Texture2D:
	if _portraits.has(u.uid):
		return _portraits[u.uid]
	var list: Array = u.sheet if u.sheet is Array else [u.sheet]
	var d := SheetLoader.load_sheets(list)
	var meta: Dictionary = d["metas"][0]
	var anim := ""
	for cand in ["idle_s", "idle-left", "idle", "walk-down"]:
		if meta["anims"].has(cand):
			anim = cand
			break
	if anim == "":
		anim = String(meta["anims"].keys()[0])
	var f: Dictionary = meta["frames"][int(meta["anims"][anim]["frames"][0])]
	var ax := float(meta["anchor"][0])
	var ay := float(meta["anchor"][1])
	var k := 1.0 / (u.sprite.scale.x if u.sprite and u.sprite.scale.x > 0.0 else SheetLoader.sheet_scale(meta))  # sheet px per world unit
	var hgt := minf(30.0, u.height_px + 3.0) * k
	var top := clampf(ay - (u.height_px + 2.0) * k, 0.0, float(meta["cell"][1]) - hgt)
	var at := AtlasTexture.new()
	at.atlas = load(list[0])
	at.region = Rect2(f["x"] + ax - 15.0 * k, f["y"] + top, 30.0 * k, hgt)
	at.set_meta(&"px_scale", 1.0 / k)
	_portraits[u.uid] = at
	return at


func _draw_turn_bar() -> void:
	var c := _turn_bar
	var list := _upcoming(8)
	var x := 0.0
	for j in list.size():
		var u: BattleUnit = list[j]
		var big := j == 0
		var w := 30.0 if big else 24.0
		var h := 28.0 if big else 22.0
		var col := UITheme.ALLY if u.team == 0 else UITheme.FOE
		c.draw_rect(Rect2(x, 0, w, h), Color(UITheme.INK, 0.9))
		c.draw_rect(Rect2(x + 1, 1, w - 2, h - 2), Color("2b2440"))
		var tex := _portrait(u)
		var ps := float(tex.get_meta(&"px_scale", 1.0))
		var ts := tex.get_size() * ps
		var dst := Vector2(minf(ts.x, w - 2), minf(ts.y, h - 4))
		var src := Rect2(Vector2((ts.x - dst.x) / 2.0, 0) / ps, dst / ps)
		c.draw_texture_rect_region(tex, Rect2(Vector2(x + 1, 1), dst), src, Color.WHITE, false)
		c.draw_rect(Rect2(x, h - 3, w, 3), col)
		if big:
			c.draw_rect(Rect2(x, 0, w, h), UITheme.GOLD, false, 1.0)
		x += w + 2
	c.draw_string(UITheme.font(), Vector2(x + 4, 16), "ROUND %d" % maxi(1, round_no), HORIZONTAL_ALIGNMENT_LEFT, -1, 9, UITheme.MUTED)


func _upcoming(n: int) -> Array:
	var up: Array = []
	for i in range(maxi(0, turn_index), order.size()):
		if (order[i] as BattleUnit).hp > 0:
			up.append(order[i])
	var nxt := BattleRules.turn_order(units.filter(func(u: BattleUnit) -> bool: return u.hp > 0))
	while up.size() < n and not nxt.is_empty():
		for u in nxt:
			if up.size() >= n:
				break
			up.append(u)
	return up


func _panel_unit() -> BattleUnit:
	if mode != Mode.TARGET and hover_cell != Vector2i(-1, -1):
		var u := unit_at(hover_cell)
		if u and u != current:
			return u
	return current


func _bar(c: CanvasItem, r: Rect2, v: float, mx: float, col: Color) -> void:
	c.draw_rect(r, UITheme.INK)
	c.draw_rect(r.grow(-1), Color("2b2440"))
	var fill := Rect2(r.position + Vector2(1, 1), Vector2((r.size.x - 2) * clampf(v / maxf(1.0, mx), 0.0, 1.0), r.size.y - 2))
	c.draw_rect(fill, col)
	c.draw_rect(Rect2(fill.position, Vector2(fill.size.x, 1)), col.lightened(0.4))


func _strip_rect(i: int) -> Rect2:
	if Layout.is_portrait():
		var cw := floorf((_panel.size.x - 88.0 - 2.0) / 2.0)
		return Rect2(88 + (i % 2) * (cw + 2), (i / 2) * 32, cw, 30)
	return Rect2(0, 64 + i * 19, 84, 17)


## Landscape: the v0.2 layout (side strip on the right). Portrait: grid on top, bottom sheet below.
func _apply_layout() -> void:
	var vs := Layout.size()
	var sa := Layout.safe()
	if Layout.is_portrait():
		var sheet_h := 100.0
		_panel.position = Vector2(sa.position.x + 4, sa.end.y - sheet_h - 18)
		_panel.size = Vector2(sa.size.x - 8, sheet_h)
		_banner_w = vs.x - 8
		var z := minf(1.0, (vs.x - 6.0) / 330.0)
		_cam.zoom = Vector2(z, z)
		var top_ui := sa.position.y + 52.0
		var ys := top_ui + (_panel.position.y - top_ui) * 0.5
		_cam_base = GRID_CENTER + Vector2(0, (vs.y / 2.0 - ys) / z)
		_turn_bar.position = sa.position + Vector2(4, 4)
		_logbg.position = Vector2(4, sa.position.y + 36)
		_banner.position.y = roundf(ys - 70)
		_help.position = Vector2(_panel.position.x + 2, _panel.position.y + 64)
		_help.text = "TAP AN ACTION,\nTHEN A TARGET" if Game.wants_touch() else "1-6 action\nEsc back"
	else:
		_panel.position = Vector2(PANEL_X, 4)
		_panel.size = Vector2(84, 200)
		_banner_w = float(PANEL_X - 4)
		_cam.zoom = Vector2.ONE
		_cam_base = Vector2(240, 135)
		_turn_bar.position = Vector2(4, 4)
		_logbg.position = Vector2(4, 36)
		_banner.position.y = 96
		_help.position = Vector2(PANEL_X + 2, 196)
		_help.text = "TAP ACTION\nTHEN TARGET\nBLUE = MOVE" if Game.wants_touch() else "1-6  action\nclick  target\nblue = move\nEsc  back\nF2   auto"
	_banner.size.x = _banner_w
	_banner_label.size.x = _banner_w
	_logbg.size.x = _banner_w - 4
	_log.position = _logbg.position + Vector2(4, 1)
	_log.size.x = _banner_w - 12
	_cam.position = _cam_base
	_cam.reset_smoothing()
	if _card:
		_card.custom_minimum_size.x = minf(296.0, vs.x - 12.0)
		_card.reset_size()
		_card.position = Vector2(roundf((vs.x - _card.size.x) / 2.0), sa.position.y + 24)
	_panel.queue_redraw()
	_banner.queue_redraw()


func _draw_panel() -> void:
	var c := _panel
	var u := _panel_unit()
	if u == null:
		return
	var f := UITheme.font()
	var col := UITheme.ALLY if u.team == 0 else UITheme.FOE
	# portrait card
	c.draw_style_box(UITheme.card(col, 0.94), Rect2(0, 0, 84, 60))
	c.draw_rect(Rect2(4, 6, 32, 32), Color("2b2440"))
	var tex := _portrait(u)
	var ts := SheetLoader.portrait_size(tex)
	c.draw_texture_rect(tex, Rect2(Vector2(4 + (32 - ts.x) / 2.0, 6 + (32 - ts.y)), ts), false, Color.WHITE)
	c.draw_rect(Rect2(4, 6, 32, 32), Color(col, 0.6), false, 1.0)
	var nm := u.display_name
	if UITheme.text_width(nm) > 44:
		nm = nm.split(" ")[-1] if nm.contains(" ") else nm.substr(0, 7)
	c.draw_string(f, Vector2(39, 14), nm, HORIZONTAL_ALIGNMENT_LEFT, -1, 9, UITheme.GOLD)
	c.draw_string(f, Vector2(39, 25), "Lv %d" % u.level, HORIZONTAL_ALIGNMENT_LEFT, -1, 9, UITheme.PAPER)
	var el := Elements.name_of(int(u.types[0])) if not u.types.is_empty() else ""
	c.draw_string(f, Vector2(39, 36), el.substr(0, 7), HORIZONTAL_ALIGNMENT_LEFT, -1, 9, Elements.COLORS.get(int(u.types[0]) if not u.types.is_empty() else 0, UITheme.MUTED))
	c.draw_string(f, Vector2(4, 48), "HP", HORIZONTAL_ALIGNMENT_LEFT, -1, 9, UITheme.MUTED)
	_bar(c, Rect2(18, 42, 62, 6), u.hp, u.max_hp, UITheme.HP)
	c.draw_string(f, Vector2(4, 58), "SP", HORIZONTAL_ALIGNMENT_LEFT, -1, 9, UITheme.MUTED)
	_bar(c, Rect2(18, 52, 62, 5), u.sp, BattleUnit.SP_MAX, UITheme.SP)
	# action strip (only for the active player unit)
	if u != current or current.team != 0 or auto_play or mode == Mode.DONE:
		return
	for i in actions.size():
		var a: Dictionary = actions[i]
		var r := _strip_rect(i)
		var ok: bool = a["ok"]
		var on: bool = not pending.is_empty() and pending["id"] == a["id"]
		var hov := i == _strip_hover
		var bg := Color(UITheme.INK, 0.9)
		if on:
			bg = Color("3a3270")
		elif hov and ok:
			bg = Color("2b2a55")
		c.draw_rect(r, bg)
		# v0.4 card style: element strip, key badge, icon, bold name, stage pips (hero skills), SP / CD note
		c.draw_rect(Rect2(r.position, Vector2(3, r.size.y)), a["color"] if ok else Color(UITheme.MUTED, 0.4))
		c.draw_rect(Rect2(r.position + Vector2(3, 0), Vector2(r.size.x - 3, 1)), Color(a["color"], 0.25) if ok else Color(0, 0, 0, 0))
		if on:
			c.draw_rect(r, UITheme.FOCUS, false, 1.0)
		elif hov and ok:
			c.draw_rect(r, Color(UITheme.HOVER, 0.5), false, 1.0)
		var dy := roundf((r.size.y - 17.0) / 2.0)  # portrait buttons are taller: centre the row
		var kb := Rect2(r.position + Vector2(5, 3 + dy), Vector2(10, 11))
		c.draw_rect(kb, UITheme.GOLD if ok else Color(UITheme.MUTED, 0.3))
		c.draw_string(UITheme.bold_ink(), Vector2(kb.position.x + 5 - UITheme.text_width(a["key"], UITheme.bold()) / 2.0, kb.position.y + 9), a["key"], HORIZONTAL_ALIGNMENT_LEFT, -1, 9, UITheme.INK)
		SkillIcon.draw(c, a["icon"], r.position + Vector2(23, 8.5 + dy), 6.0, a["color"] if ok else Color(a["color"], 0.35))
		var label: String = a["name"]
		if UITheme.text_width(label, UITheme.bold()) > 36:
			label = label.split(" ")[0].substr(0, 7)
		c.draw_string(UITheme.bold(), r.position + Vector2(31, 11 + dy), label, HORIZONTAL_ALIGNMENT_LEFT, -1, 9, UITheme.PAPER if ok else UITheme.MUTED)
		if a.has("skill"):
			var st := Game.skill_progress.get_stage((a["skill"] as SkillData).id)
			for k in SkillProgress.max_stage():
				c.draw_rect(Rect2(r.position.x + 31 + k * 5, r.end.y - 3, 4, 1), UITheme.GOLD if k < st else Color(UITheme.MUTED, 0.3))
		var note: String = a.get("note", "")
		if note != "":
			c.draw_string(f, r.position + Vector2(r.size.x - 3 - UITheme.text_width(note), 12 + dy), note, HORIZONTAL_ALIGNMENT_LEFT, -1, 9, UITheme.SP if ok else UITheme.MUTED)


func _draw_tip() -> void:
	if _tip_text == "":
		return
	var lines := _tip_text.split("\n")
	var w := 0.0
	for l in lines:
		w = maxf(w, UITheme.text_width(l))
	var size := Vector2(w + 8, lines.size() * 10 + 4)
	_tip.draw_rect(Rect2(Vector2.ZERO, size), Color(UITheme.INK, 0.94))
	_tip.draw_rect(Rect2(Vector2.ZERO, Vector2(size.x, 1)), UITheme.FOE)
	for i in lines.size():
		_tip.draw_string(UITheme.font(), Vector2(4, 10 + i * 10), lines[i], HORIZONTAL_ALIGNMENT_LEFT, -1, 9, UITheme.PAPER if i > 0 else UITheme.GOLD)


# ---------- geometry ----------

func cell_pos(c: Vector2i) -> Vector2:
	return ORIGIN + Vector2(c.x * CELL.x + CELL.x / 2.0, c.y * CELL.y + CELL.y - 3.0)


func cell_rect(c: Vector2i) -> Rect2:
	return Rect2(ORIGIN + Vector2(c.x * CELL.x, c.y * CELL.y), CELL)


func pos_to_cell(p: Vector2) -> Vector2i:
	var local := p - ORIGIN
	return Vector2i(int(floor(local.x / CELL.x)), int(floor(local.y / CELL.y)))


## Screen (UI) position to a world position, through the nudged camera.
func screen_to_world(p: Vector2) -> Vector2:
	return get_viewport().get_canvas_transform().affine_inverse() * p


func in_grid(c: Vector2i) -> bool:
	return c.x >= 0 and c.y >= 0 and c.x < COLS and c.y < ROWS


func unit_at(c: Vector2i) -> BattleUnit:
	for u in units:
		if u.hp > 0 and u.cell == c:
			return u
	return null


func occupied(except: BattleUnit = null) -> Dictionary:
	var d := {}
	for u in units:
		if u.hp > 0 and u != except:
			d[u.cell] = true
	return d


func _draw_grid() -> void:
	for y in ROWS:
		for x in COLS:
			var r := cell_rect(Vector2i(x, y))
			_grid.draw_rect(r, Color(0.16, 0.14, 0.4, 0.10 if (x + y) % 2 else 0.05))
			_grid.draw_rect(r, Color(0.22, 0.2, 0.48, 0.35), false, 1.0)
	var t := Time.get_ticks_msec() / 1000.0
	var pulse := 0.8 + 0.2 * sin(t * 5.0)
	for c in move_cells:
		var r := cell_rect(c).grow(-1)
		_grid.draw_rect(r, Color(0.2, 0.5, 1.0, 0.42 * pulse))
		_grid.draw_rect(r, Color(0.1, 0.3, 0.85, 0.9), false, 1.0)
	for c in target_cells:
		var r := cell_rect(c).grow(-1)
		var has := unit_at(c) != null
		_grid.draw_rect(r, Color(target_color, (0.55 if has else 0.25) * pulse))
		_grid.draw_rect(r, Color(target_color.darkened(0.3), 0.95 if has else 0.5), false, 1.0)
	if current != null and current.hp > 0:
		var cr := cell_rect(current.cell).grow(-1)
		_grid.draw_rect(cr, Color(1.0, 0.85, 0.45, 0.22))
		_grid.draw_rect(cr, Color(1.0, 0.85, 0.45, 0.8), false, 1.0)
	if mode == Mode.IDLE or mode == Mode.TARGET:
		var k := cell_rect(cursor)
		_grid.draw_rect(k, Color("ffe9b0"), false, 1.0)
		_grid.draw_rect(k.grow(1), Color("1a1220", 0.8), false, 1.0)


func _process(_d: float) -> void:
	if not move_cells.is_empty() or not target_cells.is_empty():
		_grid.queue_redraw()


# ---------- turn flow ----------

func _alive(team: int) -> Array[BattleUnit]:
	var out: Array[BattleUnit] = []
	for u in units:
		if u.hp > 0 and u.team == team:
			out.append(u)
	return out


func _next_turn() -> void:
	if _check_end():
		return
	turn_index += 1
	if turn_index >= order.size():
		round_no += 1
		order = BattleRules.turn_order(units.filter(func(u: BattleUnit) -> bool: return u.hp > 0))
		turn_index = 0
	current = order[turn_index]
	if current.hp <= 0:
		_next_turn()
		return
	current.moved = current.rooted > 0
	if current.rooted > 0:
		current.rooted -= 1
	current.acted = false
	current.guard = false
	current.buff_turns = maxi(0, current.buff_turns - 1)
	current.sp = mini(BattleUnit.SP_MAX, current.sp + BattleUnit.SP_REGEN)
	for k in current.cds:
		current.cds[k] = maxi(0, int(current.cds[k]) - 1)
	current.refresh_bar()
	_refresh_turn_bar()
	_nudge_camera(current)
	await _turn_banner(current)
	if current.team == 0 and not auto_play:
		_begin_player_turn()
	else:
		mode = Mode.BUSY
		_clear_marks()
		await get_tree().create_timer(0.25).timeout
		await _ai_turn(current)
		_next_turn()


func _turn_banner(u: BattleUnit) -> void:
	_banner_label.text = ("%s's turn" % u.display_name)
	_banner_label.add_theme_color_override("font_color", UITheme.GOLD if u.team == 0 else Color("ffc8b8"))
	_banner.queue_redraw()
	_banner.position.x = -_banner_w - 8
	var tw := create_tween()
	tw.tween_property(_banner, "position:x", 0.0, 0.18).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tw.tween_interval(0.42)
	tw.tween_property(_banner, "modulate:a", 0.0, 0.16)
	tw.tween_callback(func() -> void:
		_banner.position.x = -_banner_w - 8
		_banner.modulate.a = 1.0)
	await get_tree().create_timer(0.45).timeout


func _nudge_camera(u: BattleUnit) -> void:
	var off := ((u.position + Vector2(0, -u.height_px / 2.0)) - _cam_base) * 0.08
	_cam.position = _cam_base + off.clamp(Vector2(-10, -6), Vector2(10, 6)).round()


func _check_end() -> bool:
	if mode == Mode.DONE:
		return true
	won = _alive(1).is_empty()
	var lost := _alive(0).is_empty() or _alive(0).filter(func(u: BattleUnit) -> bool: return u.is_hero).is_empty() and _alive(0).filter(func(u: BattleUnit) -> bool: return u.popple != null).is_empty()
	if not won and not lost:
		return false
	mode = Mode.DONE
	_clear_marks()
	_panel.queue_redraw()
	_finish.call_deferred()
	return true


func _finish() -> void:
	await get_tree().create_timer(0.7).timeout
	# rewards: KO XP to every Popple that fought and to the hero, + the dojo bonus and petals on a win
	var xp := _ko_xp if won else int(_ko_xp * 0.5)
	for u in units:
		if u.team == 0 and u.popple != null:
			u.popple.hp = maxi(1, u.hp)
			Game.award_popple_xp(u.popple, xp)
			u.popple.add_bond(3)
	Game.award_hero_xp(xp + (Progression.DOJO_WIN_BONUS if won else 0))
	if won:
		Game.bag.petals += PETAL_REWARD
		if not Game.dojos_beaten.has("tide"):
			Game.dojos_beaten.append("tide")
		Game.request_dream("dojo")  # v0.5: the Pale Keep opens when the world loads
	_show_result_card(xp)


func _show_result_card(xp: int) -> void:
	_log.get_parent().get_child(_log.get_index() - 1).visible = false
	_log.visible = false
	_card = PanelContainer.new()
	_card.add_theme_stylebox_override("panel", UITheme.card(UITheme.GOLD if won else UITheme.FOE, 0.96))
	_card.position = Vector2(92, 24)
	_card.custom_minimum_size = Vector2(minf(296.0, Layout.size().x - 12.0), 0)
	if Layout.is_portrait():
		_card.position = Vector2(6, Layout.safe().position.y + 24)
	_uiroot.add_child(_card)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 3)
	_card.add_child(v)
	var t := UITheme.label("Victory!" if won else "Defeated...", UITheme.GOLD if won else Color("ffc8b8"), 3)
	t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(t)
	var sub := UITheme.label("Tide Dojo seal earned   +%d petals" % PETAL_REWARD if won else "Kaito bows. Train and try again.", UITheme.PAPER)
	sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(sub)
	var xl := UITheme.label("+%d XP to the team" % xp, UITheme.XP)
	xl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(xl)
	var ups := Game.pending_levelups.duplicate()
	Game.pending_levelups.clear()
	if not ups.is_empty():
		var lu := UITheme.label("Level up!", UITheme.GOLD, 2)
		lu.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		v.add_child(lu)
	for e in ups.slice(0, 7):
		v.add_child(_levelup_row(e))
	if ups.size() > 7:
		v.add_child(UITheme.label("+%d more" % (ups.size() - 7), UITheme.MUTED))
	var any := UITheme.label("Press any key", UITheme.MUTED)
	any.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(any)
	_card.modulate.a = 0.0
	_card.scale = Vector2(1, 1)
	var tw := create_tween()
	tw.tween_property(_card, "modulate:a", 1.0, 0.25)
	await get_tree().create_timer(0.8).timeout
	_card_wait = true
	if auto_play:
		await get_tree().create_timer(2.5).timeout
		_leave()


## One compact line per level up: name, Lv a > b, then the stat gains.
func _levelup_row(e: Dictionary) -> Control:
	var row := Control.new()
	row.custom_minimum_size = Vector2(284, 11)
	row.draw.connect(func() -> void:
		var f := UITheme.font()
		row.draw_rect(Rect2(0, 0, 284, 11), Color(UITheme.GOLD, 0.08))
		var nm := String(e["name"])
		if UITheme.text_width(nm) > 58:
			nm = nm.substr(0, 9)
		row.draw_string(f, Vector2(3, 9), nm, HORIZONTAL_ALIGNMENT_LEFT, -1, 9, UITheme.PAPER)
		row.draw_string(f, Vector2(64, 9), "Lv %d>%d" % [e["from"], e["to"]], HORIZONTAL_ALIGNMENT_LEFT, -1, 9, UITheme.GOLD)
		var x := 112.0
		var gains: Dictionary = e["gains"]
		for k in ["HP", "POW", "GRD", "SPR", "SPD"]:
			var t := "%s+%d" % [k, int(gains.get(k, 0))]
			row.draw_string(f, Vector2(x, 9), t, HORIZONTAL_ALIGNMENT_LEFT, -1, 9, UITheme.HP if int(gains.get(k, 0)) > 0 else UITheme.MUTED)
			x += UITheme.text_width(t) + 5.0)
	return row


func _leave() -> void:
	if not _card_wait:
		return
	_card_wait = false
	Game.end_battle(won)


func _refresh_turn_bar() -> void:
	_turn_bar.queue_redraw()
	_panel.queue_redraw()


func _say(t: String) -> void:
	_log.text = t


# ---------- player turn ----------

func _begin_player_turn() -> void:
	mode = Mode.IDLE
	pending = {}
	_build_actions()
	_show_move_range()
	cursor = current.cell
	_say("%s: pick an action (1-%d) or a blue cell to move" % [current.display_name, actions.size()] if not current.moved else "%s: pick an action" % current.display_name)
	_panel.queue_redraw()


func _show_move_range() -> void:
	target_cells.clear()
	move_cells.clear()
	if not current.moved:
		move_cells = BattleRules.reachable(current.cell, BattleRules.move_range(current.base_spd), Vector2i(COLS, ROWS), occupied(current))
	_grid.queue_redraw()


func _clear_marks() -> void:
	move_cells.clear()
	target_cells.clear()
	_tip_text = ""
	_tip.queue_redraw()
	_grid.queue_redraw()


func _build_actions() -> void:
	actions.clear()
	var u := current
	var keyn := 1
	var atk := {"id": "attack", "name": "Attack", "icon": "attack_slash" if u.attack_move.range_cells <= 1 else "attack_orb",
		"color": Elements.COLORS.get(u.attack_move.element, UITheme.PAPER), "move": u.attack_move, "target": "enemy", "sp": 0, "cd": 0}
	actions.append(atk)
	if u.is_hero:
		for sd in u.skills:
			actions.append({"id": String(sd.id), "name": sd.display_name, "icon": sd.kind, "color": sd.icon_color, "move": Game.skill_move(sd, true),
				"skill": sd, "target": sd.battle_target, "sp": sd.sp_cost, "cd": sd.battle_cd})
	elif u.skill_move != null:
		actions.append({"id": "skill", "name": u.skill_move.display_name, "icon": "bolt" if u.skill_move.range_cells > 1 else "dash_slash",
			"color": Elements.COLORS.get(u.skill_move.element, UITheme.PAPER), "move": u.skill_move, "target": "enemy", "sp": 4, "cd": maxi(1, u.skill_move.cooldown)})
	actions.append({"id": "item", "name": "Item", "icon": "item", "color": Color("8fe08a"), "target": "ally_item", "sp": 0, "cd": 0})
	actions.append({"id": "wait", "name": "Wait", "icon": "wait", "color": UITheme.MUTED, "target": "none", "sp": 0, "cd": 0})
	for a in actions:
		a["key"] = str(keyn)
		keyn += 1
		_eval_action(a)


func _eval_action(a: Dictionary) -> void:
	var u := current
	var cd := int(u.cds.get(a["id"], 0))
	a["ok"] = true
	a["note"] = ""
	if a["id"] == "wait":
		return
	if u.acted:
		a["ok"] = false
	if cd > 0:
		a["ok"] = false
		a["note"] = "CD %d" % cd
	elif int(a["sp"]) > 0:
		a["note"] = "%d" % int(a["sp"])
		if u.sp < int(a["sp"]):
			a["ok"] = false
	if a["id"] == "item":
		a["note"] = "x%d" % Game.bag.count("tea")
		if Game.bag.count("tea") <= 0:
			a["ok"] = false
	if a["ok"] and _valid_targets(a).is_empty():
		a["ok"] = false
		a["why"] = "no target in range: move closer first" if not u.moved else "no target in range"


func _range_cells(u: BattleUnit, mv: MoveData) -> Array[Vector2i]:
	return BattleRules.cells_in_range(u.cell, mv.range_cells, Vector2i(COLS, ROWS), mv.min_range)


func _in_range(u: BattleUnit, mv: MoveData, c: Vector2i) -> bool:
	var d := BattleRules.manhattan(u.cell, c)
	return d >= maxi(1, mv.min_range) and d <= mv.range_cells


## Cells an action can be aimed at (the units / cells that light up).
func _valid_targets(a: Dictionary) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	var u := current
	match String(a["target"]):
		"enemy":
			for c in _range_cells(u, a["move"]):
				var t := unit_at(c)
				if t and t.team != u.team:
					out.append(c)
		"self":
			out.append(u.cell)
		"allies":
			for t in _alive(u.team):
				out.append(t.cell)
		"empty_cell":
			var sd: SkillData = a["skill"]
			for c in BattleRules.cells_in_range(u.cell, sd.range_max, Vector2i(COLS, ROWS), 1):
				if unit_at(c) == null:
					out.append(c)
		"ally_item":
			for t in _alive(u.team):
				if Game.bag.can_use_on("tea", t.hp, t.max_hp):
					out.append(t.cell)
	return out


func _choose_action(i: int) -> void:
	if mode != Mode.IDLE and mode != Mode.TARGET:
		return
	if i < 0 or i >= actions.size():
		return
	var a: Dictionary = actions[i]
	if a["id"] == "wait":
		_end_player_turn()
		return
	if not a["ok"]:
		_say("%s: %s" % [a["name"], a.get("why", "can't be used now")])
		return
	pending = a
	mode = Mode.TARGET
	move_cells.clear()
	target_cells = _valid_targets(a)
	match String(a["target"]):
		"enemy":
			target_color = Color(1.0, 0.45, 0.4)
		"empty_cell":
			target_color = Color(0.7, 0.85, 1.0)
		_:
			target_color = Color(0.55, 0.95, 0.6)
	cursor = target_cells[0] if not target_cells.is_empty() else current.cell
	_update_tip(cursor)
	_say("%s: pick a target" % a["name"] if a["target"] != "self" else "%s: click yourself to confirm" % a["name"])
	_panel.queue_redraw()
	_grid.queue_redraw()


func _cancel() -> void:
	if mode == Mode.TARGET:
		mode = Mode.IDLE
		pending = {}
		_tip_text = ""
		_tip.queue_redraw()
		_show_move_range()
		_say("%s: pick an action" % current.display_name)
		_panel.queue_redraw()


func _end_player_turn() -> void:
	mode = Mode.BUSY
	pending = {}
	_clear_marks()
	_panel.queue_redraw()
	_next_turn()


func _confirm(c: Vector2i) -> void:
	if mode == Mode.IDLE:
		if move_cells.has(c):
			mode = Mode.BUSY
			_clear_marks()
			await _walk(current, c)
			current.moved = true
			_after_action()
		return
	if mode != Mode.TARGET or not target_cells.has(c):
		return
	var a := pending
	mode = Mode.BUSY
	_clear_marks()
	_panel.queue_redraw()
	await _execute(current, a, c)
	current.acted = true
	pending = {}
	_after_action()


func _after_action() -> void:
	if _check_end():
		return
	if current.moved and current.acted:
		await get_tree().create_timer(0.2).timeout
		_end_player_turn()
	else:
		_begin_player_turn()


# ---------- input ----------

func _unhandled_input(event: InputEvent) -> void:
	if _card_wait:
		if (event is InputEventKey and event.pressed and not event.echo) or (event is InputEventMouseButton and event.pressed) or (event is InputEventScreenTouch and event.pressed) or (event is InputEventJoypadButton and event.pressed):
			get_viewport().set_input_as_handled()
			_leave()
		return
	if event is InputEventKey and event.pressed and not event.echo and (event.physical_keycode == KEY_F2 or event.physical_keycode == KEY_TAB):
		_toggle_auto()
		return
	if mode != Mode.IDLE and mode != Mode.TARGET:
		return
	# Gamepad: LB / RB move through the action strip, Y picks the highlighted action.
	if event is InputEventJoypadButton and event.pressed and not actions.is_empty():
		if event.button_index == JOY_BUTTON_LEFT_SHOULDER or event.button_index == JOY_BUTTON_RIGHT_SHOULDER:
			var step := -1 if event.button_index == JOY_BUTTON_LEFT_SHOULDER else 1
			_strip_hover = posmod((_strip_hover if _strip_hover >= 0 else (0 if step > 0 else 1)) + step, actions.size())
			_panel.queue_redraw()
			get_viewport().set_input_as_handled()
			return
		if event.button_index == JOY_BUTTON_Y:
			_choose_action(_strip_hover if _strip_hover >= 0 else 0)
			get_viewport().set_input_as_handled()
			return
	for i in 6:
		if (i < 5 and event.is_action_pressed(StringName("action_%d" % (i + 1)))) or (i == 5 and event is InputEventKey and event.pressed and not event.echo and event.physical_keycode == KEY_6):
			_choose_action(i)
			get_viewport().set_input_as_handled()
			return
	if event is InputEventMouseMotion:
		var c := pos_to_cell(screen_to_world(event.position))
		hover_cell = c if in_grid(c) else Vector2i(-1, -1)
		if in_grid(c) and c != cursor:
			cursor = c
			_update_tip(c)
			_grid.queue_redraw()
		_panel.queue_redraw()
		return
	var d := Vector2i.ZERO
	if event.is_action_pressed(&"ui_left") or event.is_action_pressed(&"move_left"):
		d = Vector2i.LEFT
	elif event.is_action_pressed(&"ui_right") or event.is_action_pressed(&"move_right"):
		d = Vector2i.RIGHT
	elif event.is_action_pressed(&"ui_up") or event.is_action_pressed(&"move_up"):
		d = Vector2i.UP
	elif event.is_action_pressed(&"ui_down") or event.is_action_pressed(&"move_down"):
		d = Vector2i.DOWN
	if d != Vector2i.ZERO:
		var n := cursor + d
		if in_grid(n):
			cursor = n
			hover_cell = n
			_update_tip(n)
			_grid.queue_redraw()
			_panel.queue_redraw()
		get_viewport().set_input_as_handled()
		return
	if event.is_action_pressed(&"confirm") or event.is_action_pressed(&"attack"):
		_confirm(cursor)
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed(&"cancel") or event.is_action_pressed(&"dodge") or (event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_RIGHT):
		_cancel()
		get_viewport().set_input_as_handled()
	elif (event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT) or (event is InputEventScreenTouch and event.pressed):
		var c := pos_to_cell(screen_to_world(event.position))
		if in_grid(c):
			cursor = c
			_confirm(c)
		get_viewport().set_input_as_handled()


func _on_panel_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion:
		var h := -1
		for i in actions.size():
			if _strip_rect(i).has_point(event.position):
				h = i
		if h != _strip_hover:
			_strip_hover = h
			_panel.queue_redraw()
	var pressed: bool = (event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT) or (event is InputEventScreenTouch and event.pressed)
	if pressed and current and current.team == 0 and not auto_play:
		for i in actions.size():
			if _strip_rect(i).has_point(event.position):
				_choose_action(i)
				return


func _toggle_auto() -> void:
	auto_play = not auto_play
	_say("Auto battle " + ("ON" if auto_play else "OFF"))
	if auto_play and (mode == Mode.IDLE or mode == Mode.TARGET):
		mode = Mode.BUSY
		_clear_marks()
		await _ai_turn(current)
		_next_turn()


# ---------- preview (hover / cursor on a target) ----------

func _hit_chance(a: BattleUnit, t: BattleUnit) -> int:
	var dist := BattleRules.manhattan(a.cell, t.cell)
	var h := 95 - 4 * maxi(0, dist - 1)
	if _flank(a, t) == "rear":
		h += 5
	return clampi(h, 50, 100)


func _preview(a: BattleUnit, t: BattleUnit, mv: MoveData) -> Dictionary:
	var flank := _flank(a, t)
	var res := Damage.compute(mv, a.stats, a.level, t.stats, t.types, {"flank": flank, "power_scale": _power_scale(a)}, null)
	var dmg := res.amount
	if t.guard:
		dmg = int(dmg * 0.5)
	return {"dmg": dmg, "pct": int(round(100.0 * dmg / maxf(1, t.hp))), "hit": _hit_chance(a, t), "flank": flank, "type": res.type_mult}


func _update_tip(c: Vector2i) -> void:
	_tip_text = ""
	if mode == Mode.TARGET and not pending.is_empty() and target_cells.has(c) and pending["target"] == "enemy":
		var t := unit_at(c)
		if t:
			var p := _preview(current, t, pending["move"])
			var fl: String = {"front": "", "side": "  FLANK +10%", "rear": "  FLANK +25%"}[p["flank"]]
			var eff := "  SUPER!" if p["type"] > 1.01 else ("  WEAK" if p["type"] < 0.99 else "")
			_tip_text = "%s\nDMG %d%%  HIT %d%%%s%s" % [t.display_name, mini(100, p["pct"]), p["hit"], fl, eff]
			var sp := get_viewport().get_canvas_transform() * (t.position + Vector2(-20, -t.height_px - 34))
			var vs := Layout.size()
			_tip.position = sp.round().clamp(Vector2(2, 34), Vector2(vs.x - 150, _panel.position.y - 30) if Layout.is_portrait() else Vector2(300, 170))
	_tip.queue_redraw()


# ---------- actions ----------

func _walk(u: BattleUnit, to: Vector2i) -> void:
	var path := _path(u.cell, to, occupied(u))
	for step in path:
		var dir := Vector2(step - u.cell)
		if dir.x != 0:
			u.facing = 1 if dir.x > 0 else -1
		u.play_walk(dir)
		var tw := create_tween()
		tw.tween_property(u, "position", cell_pos(step), 0.11)
		await tw.finished
		u.cell = step
	u.facing = 1 if u.team == 0 else -1
	u.play_idle()
	_grid.queue_redraw()


func _path(from: Vector2i, to: Vector2i, blocked: Dictionary) -> Array[Vector2i]:
	var prev := {from: from}
	var q: Array[Vector2i] = [from]
	while not q.is_empty():
		var c: Vector2i = q.pop_front()
		if c == to:
			break
		for d in [Vector2i.RIGHT, Vector2i.LEFT, Vector2i.UP, Vector2i.DOWN]:
			var n: Vector2i = c + d
			if in_grid(n) and not prev.has(n) and not blocked.has(n):
				prev[n] = c
				q.append(n)
	var out: Array[Vector2i] = []
	if not prev.has(to):
		return out
	var cur := to
	while cur != from:
		out.push_front(cur)
		cur = prev[cur]
	return out


func _flank(attacker: BattleUnit, target: BattleUnit) -> String:
	var dx := attacker.cell.x - target.cell.x
	if dx == 0:
		return "side"
	return "front" if signi(dx) == target.facing else "rear"


func _power_scale(a: BattleUnit) -> float:
	return 1.3 if a.buff_turns > 0 else 1.0


func _spend(u: BattleUnit, a: Dictionary) -> void:
	u.sp = maxi(0, u.sp - int(a.get("sp", 0)))
	if int(a.get("cd", 0)) > 0:
		u.cds[a["id"]] = int(a["cd"])


func _execute(u: BattleUnit, a: Dictionary, c: Vector2i) -> void:
	_spend(u, a)
	if u.is_hero and a.has("skill"):
		Game.on_skill_used(a["skill"])  # v0.4: battle uses count toward evolution too
	var t := unit_at(c)
	var kind: String = _battle_kind(a)
	match String(a["target"]):
		"enemy":
			await _perform(u, t, a["move"], kind)
		"self":
			if kind == "focus":
				u.focus = true
			else:
				u.guard = true
			u.refresh_bar()
			u.play_attack(Vector2(u.facing, 0))
			SkillFX.spawn(_units_root, "ring", u.global_position, {"life": 0.5, "r0": 6.0, "r1": 20.0, "color": a["color"]})
			if kind == "focus":
				_say("%s: %s! Next hit is a sure critical" % [u.display_name, a["name"]])
			else:
				_say("%s: %s! (half damage + counter)" % [u.display_name, a["name"]])
			await get_tree().create_timer(0.5).timeout
		"allies":
			var eff: String = a["skill"].battle_effect if a.has("skill") else "buff"
			match eff:
				"heal":
					_say("%s: %s! Allies heal %d%%" % [u.display_name, a["name"], a["skill"].battle_power])
				"guard_all":
					_say("%s: %s! Allies guard (half damage)" % [u.display_name, a["name"]])
				_:
					_say("%s: %s! Allies hit 30%% harder" % [u.display_name, a["name"]])
			SkillFX.spawn(_units_root, "banner", u.global_position, {"life": 1.0, "color": a["color"]})
			for ally in _alive(u.team):
				match eff:
					"heal":
						var n := int(round(ally.max_hp * a["skill"].battle_power / 100.0))
						ally.heal(n)
						if ally.popple:
							ally.popple.hp = ally.hp
						FX.damage_number(self, ally.global_position + Vector2(0, -ally.height_px - 6), n, UITheme.HP)
					"guard_all":
						ally.guard = true
					_:
						ally.buff_turns = 2
				ally.refresh_bar()
				SkillFX.spawn(_units_root, "ring", ally.global_position, {"life": 0.5, "r0": 4.0, "r1": 16.0, "color": a["color"]})
			await get_tree().create_timer(0.7).timeout
		"empty_cell":
			_say("%s: %s" % [u.display_name, a["name"]])
			SkillFX.spawn(_units_root, "mist", u.global_position, {"life": 0.5, "color": a["color"]})
			u.modulate.a = 0.0
			await get_tree().create_timer(0.15).timeout
			u.cell = c
			u.position = cell_pos(c)
			SkillFX.spawn(_units_root, "mist", u.global_position, {"life": 0.5, "color": a["color"]})
			create_tween().tween_property(u, "modulate:a", 1.0, 0.2)
			await get_tree().create_timer(0.35).timeout
		"ally_item":
			var n := Game.bag.use("tea", t.hp, t.max_hp)
			t.heal(n)
			if t.popple:
				t.popple.hp = t.hp
			FX.damage_number(self, t.global_position + Vector2(0, -t.height_px - 6), n, UITheme.HP)
			SkillFX.spawn(_units_root, "ring", t.global_position, {"life": 0.5, "r0": 4.0, "r1": 16.0, "color": UITheme.HP})
			_say("%s drinks Healing Tea: +%d HP" % [t.display_name, n])
			await get_tree().create_timer(0.6).timeout
	_panel.queue_redraw()


## Battle presentation for a skill: its battle_fx (v0.3 class skills reuse v0.2 battle effects), else its kind.
func _battle_kind(a: Dictionary) -> String:
	if not a.has("skill"):
		return ""
	var sd: SkillData = a["skill"]
	return sd.battle_fx if sd.battle_fx != "" else sd.kind


func _perform(a: BattleUnit, t: BattleUnit, mv: MoveData, kind: String = "") -> void:
	var dir := Vector2(t.cell - a.cell)
	a.facing = 1 if t.cell.x >= a.cell.x else -1
	var dur := a.play_attack(dir if a.is_hero else Vector2.ZERO)
	_say("%s used %s!" % [a.display_name, mv.display_name])
	_nudge_camera(t)
	if kind == "dash_slash":
		var back := a.position
		var tw := create_tween()
		tw.tween_property(a, "position", t.position - Vector2(a.facing * 14, 0), 0.12)
		await tw.finished
		SkillFX.spawn(_units_root, "crescent", t.global_position + Vector2(0, -t.height_px * 0.6), {"dir": Vector2(a.facing, -0.4), "life": 0.3, "r0": 10.0, "r1": 20.0, "color": Color("ffd27a")})
		await _strike(a, t, mv, kind)
		var tw2 := create_tween()
		tw2.tween_property(a, "position", back, 0.16)
		await tw2.finished
		await get_tree().create_timer(0.2).timeout
		a.facing = 1 if a.team == 0 else -1
		a.play_idle()
		return
	await get_tree().create_timer(dur * 0.5).timeout
	if mv.range_cells > 1:
		await _shoot(a, t, mv, kind)
	await _strike(a, t, mv, kind)
	# splash / extra effects
	if kind == "ember_orb" or kind == "spin_slash":
		for o in _alive(t.team):
			if o != t and BattleRules.manhattan(o.cell, (t.cell if kind == "ember_orb" else a.cell)) == 1:
				await _strike(a, o, mv, kind, 0.5 if kind == "ember_orb" else 1.0)
	if kind == "bind" and t.hp > 0:
		t.rooted = 1
		t.refresh_bar()
		SkillFX.spawn(_units_root, "root", t.global_position, {"life": 1.2, "r1": 10.0, "color": Color("b89cff"), "add": false})
		_say("%s is bound by ink!" % t.display_name)
	await get_tree().create_timer(maxf(0.3, dur * 0.4)).timeout
	a.facing = 1 if a.team == 0 else -1
	if a.hp > 0:
		a.play_idle()
	_panel.queue_redraw()


## One hit (or miss): damage pop in the element colour, hit-stop, guard counter.
func _strike(a: BattleUnit, t: BattleUnit, mv: MoveData, kind: String = "", mult: float = 1.0) -> void:
	if t.hp <= 0:
		return
	var top := t.global_position + Vector2(0, -t.height_px * 0.6)
	if rng.randi_range(1, 100) > _hit_chance(a, t):
		_pop(top + Vector2(0, -8), "MISS", UITheme.MUTED)
		return
	var flank := _flank(a, t)
	var res := Damage.compute(mv, a.stats, a.level, t.stats, t.types,
		{"flank": flank, "bond_tier": a.popple.bond_tier() if a.popple else 1, "power_scale": _power_scale(a) * mult, "force_crit": a.focus}, rng)
	a.focus = false  # Still Water is spent on the first landed hit
	var amount := res.amount
	if t.guard:
		amount = maxi(1, int(amount * 0.5))
	t.hit(amount)
	if a.team == 0 and a.popple != null:
		Game.on_popple_hit(a.popple)  # Resonance Gear: battle hits count too
	var col: Color = Elements.COLORS.get(mv.element, Color("fff0b0"))
	if res.type_mult > 1.01:
		col = Color("ffe36a")
	elif res.type_mult < 0.99:
		col = Color("b6b0a3")
	FX.hit_sparks(_units_root, top, _spark_kind(mv.element))
	Lighting.hit_flash(top, StringName(String(Elements.NAMES.get(mv.element, "")).to_lower()))  # v0.6 lighting
	FX.damage_number(self, top + Vector2(0, -8), amount, col, res.crit)
	if res.type_mult > 1.01:
		_say("%s used %s! It's super effective!" % [a.display_name, mv.display_name])
	elif flank == "rear":
		_say("%s used %s from behind!" % [a.display_name, mv.display_name])
	await _hit_stop(CombatTuning.feel("battle_hit_stop", "crit" if res.crit else "normal", 0.07))
	if t.hp <= 0 and t.team == 1:
		_ko_xp += Stats.xp_for_ko(t.level, true)
		if a.popple != null:
			Game.add_resonance(PoppleAffinity.primary_element(a.popple.species), Game.RES["battle_ko"], "battle KO")
	if t.guard and t.hp > 0 and BattleRules.manhattan(a.cell, t.cell) == 1:
		var counter := Damage.compute(t.attack_move, t.stats, t.level, a.stats, a.types, {"power_scale": 0.5}, null)
		await get_tree().create_timer(0.15).timeout
		t.play_attack(Vector2(a.cell - t.cell))
		a.hit(counter.amount)
		FX.damage_number(self, a.global_position + Vector2(0, -a.height_px * 0.6 - 8), counter.amount, Color("8ad4ff"))
		_say("%s counters!" % t.display_name)
		if a.hp <= 0 and a.team == 1:
			_ko_xp += Stats.xp_for_ko(a.level, true)


func _spark_kind(el: int) -> String:
	match el:
		Elements.Type.FIRE:
			return "fire"
		Elements.Type.WATER, Elements.Type.FROST:
			return "water"
		Elements.Type.LIGHT, Elements.Type.LIGHTNING, Elements.Type.SHADOW, Elements.Type.WIND:
			return "orb"
	return "slash"


func _hit_stop(sec: float) -> void:
	Engine.time_scale = CombatTuning.feel("hit_stop", "time_scale", 0.05)
	var px := CombatTuning.feel("battle_hit_stop", "shake_px", 2.0)
	var shake := create_tween()
	shake.tween_property(_cam, "offset", Vector2(px, 0), 0.02)
	shake.tween_property(_cam, "offset", Vector2(-px, px * 0.5), 0.02)
	shake.tween_property(_cam, "offset", Vector2.ZERO, 0.02)
	await get_tree().create_timer(sec, true, false, true).timeout
	Engine.time_scale = 1.0


func _pop(pos: Vector2, text: String, col: Color) -> void:
	var l := UITheme.label(text, col)
	l.position = pos + Vector2(-12, -6)
	l.z_index = 60
	add_child(l)
	var tw := l.create_tween()
	tw.tween_property(l, "position:y", l.position.y - 10.0, 0.5)
	tw.tween_property(l, "modulate:a", 0.0, 0.2)
	tw.tween_callback(l.queue_free)


func _shoot(a: BattleUnit, t: BattleUnit, mv: MoveData, kind: String) -> void:
	var dot := Node2D.new()
	var col: Color = Elements.COLORS.get(mv.element, Color.WHITE)
	var big := kind == "ember_orb"
	dot.draw.connect(func() -> void:
		dot.draw_circle(Vector2.ZERO, 7.0 if big else 5.0, Color(col, 0.3))
		dot.draw_circle(Vector2.ZERO, 3.5 if big else 2.5, col.lightened(0.5)))
	dot.z_index = 30
	add_child(dot)
	var from := a.global_position + Vector2(a.facing * 8, -a.height_px * 0.55)
	var to := t.global_position + Vector2(0, -t.height_px * 0.55)
	dot.position = from
	var arc := 26.0 if big else 10.0
	var tw := create_tween()
	tw.tween_method(func(u: float) -> void:
		dot.position = from.lerp(to, u) + Vector2(0, -sin(u * PI) * arc), 0.0, 1.0, 0.34 if big else 0.26)
	await tw.finished
	dot.queue_free()
	if kind == "ember_orb":
		SkillFX.spawn(_units_root, "burst", to, {"life": 0.4, "r0": 4.0, "r1": 22.0, "color": Color("ff8a3a")})
	elif kind == "bind":
		SkillFX.spawn(_units_root, "ink_chain", from, {"life": 0.4, "to": to - from, "color": Color("b89cff"), "add": false})


func _on_unit_died(u: BattleUnit) -> void:
	_say("%s is out of the fight!" % u.display_name)
	_grid.queue_redraw()
	_turn_bar.queue_redraw()


# ---------- AI (enemies, and the player's units in auto mode) ----------

func _ai_turn(u: BattleUnit) -> void:
	var foes := _alive(1 - u.team)
	if foes.is_empty():
		return
	foes.sort_custom(func(x: BattleUnit, y: BattleUnit) -> bool:
		return BattleRules.manhattan(u.cell, x.cell) < BattleRules.manhattan(u.cell, y.cell))
	var target: BattleUnit = foes[0]
	var a := {"id": "attack", "move": u.attack_move, "target": "enemy", "sp": 0, "cd": 0}
	var skill_ok := u.skill_move != null and int(u.cds.get("skill", 0)) <= 0 and u.sp >= 4
	if u.is_hero and not u.skills.is_empty():
		var dmg_skills := u.skills.filter(func(s: SkillData) -> bool: return s.battle_target == "enemy" and int(u.cds.get(String(s.id), 0)) <= 0 and u.sp >= s.sp_cost)
		if not dmg_skills.is_empty() and rng.randf() < 0.6:
			var sd: SkillData = dmg_skills[0]
			a = {"id": String(sd.id), "move": Game.skill_move(sd, true), "skill": sd, "target": "enemy", "sp": sd.sp_cost, "cd": sd.battle_cd}
	elif skill_ok and rng.randf() < 0.5:
		a = {"id": "skill", "move": u.skill_move, "target": "enemy", "sp": 4, "cd": maxi(1, u.skill_move.cooldown)}
	var mv: MoveData = a["move"]
	if not _in_range(u, mv, target.cell) and not u.moved:
		var options := BattleRules.reachable(u.cell, BattleRules.move_range(u.base_spd), Vector2i(COLS, ROWS), occupied(u))
		var best := u.cell
		var best_score := 999
		for c in options:
			var dist := BattleRules.manhattan(c, target.cell)
			var ok := dist >= maxi(1, mv.min_range) and dist <= mv.range_cells
			var score := (0 if ok else 10) + absi(dist - mv.range_cells)
			if score < best_score:
				best_score = score
				best = c
		if best != u.cell:
			move_cells = [best]
			_grid.queue_redraw()
			await _walk(u, best)
			move_cells.clear()
	if not _in_range(u, mv, target.cell):
		# try the closest foe actually in range of the basic attack
		for f in foes:
			if _in_range(u, u.attack_move, f.cell):
				target = f
				a = {"id": "attack", "move": u.attack_move, "target": "enemy", "sp": 0, "cd": 0}
				break
	mv = a["move"]
	if _in_range(u, mv, target.cell) and target.hp > 0:
		await get_tree().create_timer(0.15).timeout
		_spend(u, a)
		await _perform(u, target, mv, _battle_kind(a))
	else:
		_say("%s holds position." % u.display_name)
		await get_tree().create_timer(0.35).timeout
