extends Node2D
## Grid tactics battle: hero + 2 Popples vs a trainer + 1 Popple, on the cloud-shrine floor.
## Turn order by SPD (BattleRules), Move / Attack / Skill / End per unit, formulas from scripts/core.
## Controls: arrows/WASD or d-pad move the cursor, Enter/Space/A confirm, Esc/X/B cancel; mouse and touch work too.

const COLS := 8
const ROWS := 4
const CELL := Vector2(40, 17)
const ORIGIN := Vector2(80, 196)  ## top-left of the grid on the 480x270 backdrop floor
## HOOK: override the trainer sheet per encounter (default: Game.SHEETS["trainer"], the Phaser lane's 58 px Kaito).
const TRAINER_SHEET: Array = []
const TRAINER_LEVEL := 6
const RIVAL_LEVEL := 5

enum Mode { BUSY, MENU, PICK_MOVE, PICK_TARGET, DONE }

var units: Array[BattleUnit] = []
var order: Array = []
var turn_index := -1
var current: BattleUnit
var mode := Mode.BUSY
var cursor := Vector2i.ZERO
var highlight: Array[Vector2i] = []
var highlight_color := Color(0.4, 0.7, 1.0, 0.35)
var pending_move: MoveData
var round_no := 0
var rng := RandomNumberGenerator.new()
## Dev / test: ?auto=1 (web) or toggling with the Tab key lets the AI play the player's units too.
var auto_play := false

var _grid: Node2D
var _units_root: Node2D
var _ui: CanvasLayer
var _menu: VBoxContainer
var _buttons: Dictionary = {}
var _turn_bar: HBoxContainer
var _info: Label
var _banner: Label
var _log: Label


func _ready() -> void:
	rng.seed = 2026
	auto_play = Game.url_param("auto") == "1"
	var bg := Sprite2D.new()
	bg.texture = load("res://assets/backdrops/cloud-shrine-480.png")
	bg.centered = false
	add_child(bg)
	_grid = Node2D.new()
	_grid.draw.connect(_draw_grid)
	add_child(_grid)
	_units_root = Node2D.new()
	_units_root.y_sort_enabled = true
	add_child(_units_root)
	_build_ui()
	_spawn_units()
	await get_tree().create_timer(0.5).timeout
	_say("Dojo trial! Defeat the trainer's team.")
	_next_turn()


# ---------- setup ----------

func _spawn_units() -> void:
	var cls := Game.hero_class
	var hero := _add_unit(Game.hero.capitalize(), 0, Game.SHEETS[Game.hero], Game.hero_stats(), Game.hero_level,
		[HeroClass.CLASSES[cls]["element"]], HeroClass.move(cls, "attack"), HeroClass.move(cls, "skill"), Vector2i(1, 1), Game.HERO_HEIGHT)
	hero.is_hero = true
	hero.base_spd = HeroClass.base_stats(cls).spd
	var cells := [Vector2i(1, 2), Vector2i(0, 1)]
	var i := 0
	for p in Game.party.team:
		if i >= 2:
			break
		_add_popple_unit(p, 0, cells[i], Color.WHITE)
		i += 1
	# enemy: trainer Kaito (Phaser lane sheet + stats) + 1 Popple (Kindlit, popples-25 #6)
	var trainer := _add_unit("Trainer Kaito", 1, TRAINER_SHEET if not TRAINER_SHEET.is_empty() else Game.SHEETS["trainer"],
		HeroClass.base_stats("monk").at_level(TRAINER_LEVEL), TRAINER_LEVEL, [Elements.Type.NEUTRAL],
		HeroClass.move("monk", "attack"), HeroClass.move("monk", "skill"), Vector2i(6, 1), Game.HERO_HEIGHT)
	trainer.is_hero = true
	trainer.base_spd = HeroClass.base_stats("monk").spd
	var rival_id: StringName = &"kindlit" if Game.db.has(&"kindlit") else &"foxkit"
	if Game.db.has(rival_id):
		var rp := Popple.create(Game.db.get_species(rival_id), RIVAL_LEVEL)
		rp.nickname = "Kaito's " + rp.species.display_name
		_add_popple_unit(rp, 1, Vector2i(6, 2), Color.WHITE)


func _add_popple_unit(p: Popple, team: int, c: Vector2i, tint: Color) -> BattleUnit:
	var sheet := p.species.sprite_sheet
	if sheet == "":
		sheet = "res://assets/sprites/v4/foxkit.png"  # TODO(art)
		tint = Color(0.7, 0.85, 1.0)
	var basic: MoveData = p.species.basic_move if p.species.basic_move != null else p.species.combat_skill
	var u := _add_unit(p.display_name(), team, sheet, p.stats(), p.level, Array(p.species.elements),
		basic, p.species.combat_skill, c, p.species.height_px, tint)
	u.popple = p
	u.base_spd = p.species.base_stats.spd
	u.hp = mini(u.max_hp, p.hp) if team == 0 else u.max_hp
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


func _build_ui() -> void:
	_ui = CanvasLayer.new()
	_ui.layer = 10
	add_child(_ui)
	var root := Control.new()
	root.theme = UITheme.get_theme()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ui.add_child(root)
	var bar_panel := PanelContainer.new()
	bar_panel.position = Vector2(6, 5)
	root.add_child(bar_panel)
	_turn_bar = HBoxContainer.new()
	_turn_bar.add_theme_constant_override("separation", 2)
	bar_panel.add_child(_turn_bar)
	_info = Label.new()
	_info.position = Vector2(6, 40)
	_info.size = Vector2(200, 30)
	_info.add_theme_font_size_override("font_size", 7)
	root.add_child(_info)
	var menu_panel := PanelContainer.new()
	menu_panel.position = Vector2(404, 60)
	menu_panel.name = "MenuPanel"
	root.add_child(menu_panel)
	_menu = VBoxContainer.new()
	_menu.add_theme_constant_override("separation", 2)
	menu_panel.add_child(_menu)
	for key in ["Move", "Attack", "Skill", "End"]:
		var b := Button.new()
		b.text = key
		b.custom_minimum_size = Vector2(62, 14)
		b.add_theme_font_size_override("font_size", 8)
		b.pressed.connect(_on_menu.bind(key))
		_menu.add_child(b)
		_buttons[key] = b
	menu_panel.visible = false
	_banner = Label.new()
	_banner.position = Vector2(0, 110)
	_banner.size = Vector2(480, 30)
	_banner.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_banner.add_theme_font_size_override("font_size", 20)
	_banner.add_theme_color_override("font_color", Color("ffe9b0"))
	_banner.add_theme_constant_override("outline_size", 6)
	_banner.visible = false
	root.add_child(_banner)
	_log = Label.new()
	_log.position = Vector2(0, 176)
	_log.size = Vector2(480, 12)
	_log.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_log.add_theme_font_size_override("font_size", 7)
	root.add_child(_log)
	var help := Label.new()
	help.text = "ARROWS move cursor   ENTER confirm   ESC back"
	help.add_theme_font_size_override("font_size", 6)
	help.position = Vector2(0, 6)
	help.size = Vector2(474, 10)
	help.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	help.modulate = Color(1, 1, 1, 0.7)
	root.add_child(help)


# ---------- geometry ----------

func cell_pos(c: Vector2i) -> Vector2:
	return ORIGIN + Vector2(c.x * CELL.x + CELL.x / 2.0, c.y * CELL.y + CELL.y - 3.0)


func cell_rect(c: Vector2i) -> Rect2:
	return Rect2(ORIGIN + Vector2(c.x * CELL.x, c.y * CELL.y), CELL)


func pos_to_cell(p: Vector2) -> Vector2i:
	var local := p - ORIGIN
	return Vector2i(int(floor(local.x / CELL.x)), int(floor(local.y / CELL.y)))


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
			_grid.draw_rect(r, Color(1, 1, 1, 0.05))
			_grid.draw_rect(r, Color(1, 1, 1, 0.16), false, 1.0)
	for c in highlight:
		var r := cell_rect(c).grow(-1)
		_grid.draw_rect(r, highlight_color)
	if current != null and current.hp > 0:
		var cr := cell_rect(current.cell).grow(-1)
		_grid.draw_rect(cr, Color(1.0, 0.85, 0.45, 0.25))
	if mode == Mode.PICK_MOVE or mode == Mode.PICK_TARGET:
		var k := cell_rect(cursor)
		_grid.draw_rect(k, Color("ffe9b0"), false, 1.0)
		_grid.draw_rect(k.grow(1), Color("1a1220"), false, 1.0)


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
	current.moved = false
	current.acted = false
	current.skill_cd = maxi(0, current.skill_cd - 1)
	_refresh_turn_bar()
	_update_info(current)
	if current.team == 0 and not auto_play:
		_open_menu()
	else:
		mode = Mode.BUSY
		_hide_menu()
		await get_tree().create_timer(0.45).timeout
		await _ai_turn(current)
		_next_turn()


func _check_end() -> bool:
	if mode == Mode.DONE:
		return true
	var won := _alive(1).is_empty()
	var lost := _alive(0).is_empty()
	if not won and not lost:
		return false
	mode = Mode.DONE
	_hide_menu()
	highlight.clear()
	_grid.queue_redraw()
	_banner.text = "VICTORY!" if won else "DEFEATED..."
	_banner.visible = true
	if won:
		for u in units:
			if u.team == 0 and u.popple != null:
				var gained := u.popple.add_xp(Stats.xp_for_ko(4, true) * 2)
				u.popple.add_bond(3)
				u.popple.hp = u.hp
				if gained > 0:
					_say("%s grew to Lv %d!" % [u.popple.display_name(), u.popple.level])
	_finish.call_deferred(won)
	return true


func _finish(won: bool) -> void:
	await get_tree().create_timer(1.8).timeout
	Game.end_battle(won)


func _refresh_turn_bar() -> void:
	for c in _turn_bar.get_children():
		c.queue_free()
	var upcoming: Array = []
	for i in range(turn_index, order.size()):
		if (order[i] as BattleUnit).hp > 0:
			upcoming.append(order[i])
	var nxt := BattleRules.turn_order(units.filter(func(u: BattleUnit) -> bool: return u.hp > 0))
	for u in nxt:
		if upcoming.size() >= 6:
			break
		upcoming.append(u)
	for j in upcoming.size():
		var u: BattleUnit = upcoming[j]
		var box := PanelContainer.new()
		var border := UITheme.LANTERN if j == 0 else (UITheme.ALLY if u.team == 0 else UITheme.FOE)
		box.add_theme_stylebox_override("panel", UITheme.box(Color("1a1220", 0.9), border, 1, 1))
		var tr := TextureRect.new()
		tr.texture = _portrait(u)
		tr.custom_minimum_size = Vector2(22, 20)
		tr.stretch_mode = TextureRect.STRETCH_KEEP_CENTERED
		tr.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		tr.flip_h = u.team == 1
		box.add_child(tr)
		_turn_bar.add_child(box)


func _portrait(u: BattleUnit) -> Texture2D:
	return SheetLoader.portrait(u.sheet, u.height_px)


func _update_info(u: BattleUnit) -> void:
	var el := " / ".join(u.types.map(func(t: int) -> String: return Elements.name_of(t)))
	_info.text = "%s  Lv%d  [%s]\nHP %d/%d  SPD %d  MOVE %d" % [u.display_name, u.level, el, u.hp, u.max_hp, u.spd, BattleRules.move_range(u.base_spd)]


func _say(t: String) -> void:
	_log.text = t


# ---------- player input ----------

func _open_menu() -> void:
	mode = Mode.MENU
	highlight.clear()
	_grid.queue_redraw()
	var panel := _menu.get_parent() as Control
	panel.visible = true
	var size := Vector2i(COLS, ROWS)
	var can_attack := not _targets_in(_range_cells(current, current.attack_move), 1 - current.team).is_empty()
	var can_skill := not _targets_in(_range_cells(current, current.skill_move), 1 - current.team).is_empty()
	_buttons["Move"].disabled = current.moved
	_buttons["Attack"].disabled = current.acted or not can_attack
	_buttons["Skill"].disabled = current.acted or current.skill_cd > 0 or not can_skill
	_buttons["Skill"].text = "Skill" if current.skill_cd <= 0 else "Skill (%d)" % current.skill_cd
	for k in ["Move", "Attack", "Skill", "End"]:
		if not _buttons[k].disabled:
			_buttons[k].grab_focus()
			break
	_say("%s's turn: %s" % [current.display_name, "Move, Attack, Skill or End"])


func _hide_menu() -> void:
	(_menu.get_parent() as Control).visible = false
	for b in _buttons.values():
		(b as Button).release_focus()


func _on_menu(key: String) -> void:
	if mode != Mode.MENU:
		return
	match key:
		"Move":
			highlight = BattleRules.reachable(current.cell, BattleRules.move_range(current.base_spd), Vector2i(COLS, ROWS), occupied(current))
			highlight_color = Color(0.4, 0.7, 1.0, 0.35)
			cursor = highlight[0] if not highlight.is_empty() else current.cell
			mode = Mode.PICK_MOVE
			_say("Pick a cell to move to")
		"Attack", "Skill":
			pending_move = current.attack_move if key == "Attack" else current.skill_move
			highlight = _range_cells(current, pending_move)
			highlight_color = Color(1.0, 0.45, 0.4, 0.33)
			var targets := _targets_in(highlight, 1)
			cursor = targets[0].cell if not targets.is_empty() else current.cell
			mode = Mode.PICK_TARGET
			_say("%s: pick a target (range %d)" % [pending_move.display_name, pending_move.range_cells] if not targets.is_empty() else "No target in range. Esc to go back.")
		"End":
			_hide_menu()
			mode = Mode.BUSY
			_next_turn()
			return
	_hide_menu()
	_grid.queue_redraw()


func _range_cells(u: BattleUnit, mv: MoveData) -> Array[Vector2i]:
	return BattleRules.cells_in_range(u.cell, mv.range_cells, Vector2i(COLS, ROWS), mv.min_range)


func _in_range(u: BattleUnit, mv: MoveData, c: Vector2i) -> bool:
	var d := BattleRules.manhattan(u.cell, c)
	return d >= maxi(1, mv.min_range) and d <= mv.range_cells


func _targets_in(cells: Array[Vector2i], team: int) -> Array[BattleUnit]:
	var out: Array[BattleUnit] = []
	for u in units:
		if u.hp > 0 and u.team == team and cells.has(u.cell):
			out.append(u)
	return out


func _unhandled_input(event: InputEvent) -> void:
	if mode != Mode.PICK_MOVE and mode != Mode.PICK_TARGET:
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
			_grid.queue_redraw()
			var u := unit_at(cursor)
			if u:
				_update_info(u)
		get_viewport().set_input_as_handled()
		return
	if event.is_action_pressed(&"confirm") or event.is_action_pressed(&"ui_accept"):
		_confirm(cursor)
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed(&"cancel") or event.is_action_pressed(&"ui_cancel"):
		_open_menu()
		get_viewport().set_input_as_handled()
	elif (event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT) or (event is InputEventScreenTouch and event.pressed):
		var c := pos_to_cell(event.position)
		if in_grid(c):
			cursor = c
			_confirm(c)
		get_viewport().set_input_as_handled()


func _confirm(c: Vector2i) -> void:
	if mode == Mode.PICK_MOVE:
		if not highlight.has(c):
			return
		mode = Mode.BUSY
		highlight.clear()
		await _walk(current, c)
		current.moved = true
		_after_action()
	elif mode == Mode.PICK_TARGET:
		var t := unit_at(c)
		if t == null or t.team == current.team or not highlight.has(c):
			return
		mode = Mode.BUSY
		highlight.clear()
		_grid.queue_redraw()
		await _perform(current, t, pending_move)
		if pending_move == current.skill_move:
			current.skill_cd = maxi(1, pending_move.cooldown)
		current.acted = true
		_after_action()


func _after_action() -> void:
	if _check_end():
		return
	if current.moved and current.acted:
		await get_tree().create_timer(0.25).timeout
		_next_turn()
	else:
		_open_menu()


# ---------- actions ----------

func _walk(u: BattleUnit, to: Vector2i) -> void:
	var path := _path(u.cell, to, occupied(u))
	for step in path:
		var dir := Vector2(step - u.cell)
		if dir.x != 0:
			u.facing = 1 if dir.x > 0 else -1
		u.play_walk(dir)
		var tw := create_tween()
		tw.tween_property(u, "position", cell_pos(step), 0.13)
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


func _perform(a: BattleUnit, t: BattleUnit, mv: MoveData) -> void:
	a.facing = 1 if t.cell.x >= a.cell.x else -1
	var dur := a.play_attack()
	_say("%s used %s!" % [a.display_name, mv.display_name])
	await get_tree().create_timer(dur * 0.55).timeout
	if mv.range_cells > 1:
		await _shoot(a, t, mv)
	var flank := _flank(a, t)
	var res := Damage.compute(mv, a.stats, a.level, t.stats, t.types, {"flank": flank, "bond_tier": a.popple.bond_tier() if a.popple else 1}, rng)
	t.hit(res.amount)
	var kind := "slash"
	match mv.element:
		Elements.Type.FIRE:
			kind = "fire"
		Elements.Type.WATER, Elements.Type.FROST:
			kind = "water"
		Elements.Type.LIGHT, Elements.Type.LIGHTNING, Elements.Type.SHADOW, Elements.Type.WIND:
			kind = "orb"
	var top := t.global_position + Vector2(0, -t.height_px * 0.6)
	FX.hit_sparks(_units_root, top, kind)
	var col := Color("fff0b0")
	if res.type_mult > 1.01:
		col = Color("ffe36a")
		_say("%s used %s! It's super effective!" % [a.display_name, mv.display_name])
	elif res.type_mult < 0.99:
		col = Color("b6b0a3")
	FX.damage_number(self, top + Vector2(0, -8), res.amount, col, res.crit)
	if flank == "rear":
		_say(_log.text + " (from behind!)")
	await get_tree().create_timer(maxf(0.35, dur * 0.45)).timeout
	a.facing = 1 if a.team == 0 else -1
	if a.hp > 0:
		a.play_idle()
	_update_info(current)


func _shoot(a: BattleUnit, t: BattleUnit, mv: MoveData) -> void:
	var dot := Node2D.new()
	var col: Color = Elements.COLORS.get(mv.element, Color.WHITE)
	dot.draw.connect(func() -> void:
		dot.draw_circle(Vector2.ZERO, 5.0, Color(col, 0.3))
		dot.draw_circle(Vector2.ZERO, 2.5, col.lightened(0.5)))
	dot.z_index = 30
	add_child(dot)
	var from := a.global_position + Vector2(a.facing * 10, -a.height_px * 0.55)
	var to := t.global_position + Vector2(0, -t.height_px * 0.55)
	dot.position = from
	var tw := create_tween()
	tw.tween_method(func(u: float) -> void:
		dot.position = from.lerp(to, u) + Vector2(0, -sin(u * PI) * 10.0), 0.0, 1.0, 0.28)
	await tw.finished
	dot.queue_free()


func _on_unit_died(u: BattleUnit) -> void:
	_say("%s is out of the fight!" % u.display_name)
	_grid.queue_redraw()


func _input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo and event.physical_keycode == KEY_TAB:
		auto_play = not auto_play
		_say("Auto battle " + ("ON" if auto_play else "OFF"))
		if auto_play and mode == Mode.MENU:
			_hide_menu()
			mode = Mode.BUSY
			await _ai_turn(current)
			_next_turn()


# ---------- AI (enemies, and the player's units in auto mode) ----------

func _ai_turn(u: BattleUnit) -> void:
	var foes := _alive(1 - u.team)
	if foes.is_empty():
		return
	foes.sort_custom(func(x: BattleUnit, y: BattleUnit) -> bool:
		return BattleRules.manhattan(u.cell, x.cell) < BattleRules.manhattan(u.cell, y.cell))
	var target: BattleUnit = foes[0]
	var mv := u.skill_move if u.skill_cd <= 0 and rng.randf() < 0.5 else u.attack_move
	if not _in_range(u, mv, target.cell):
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
			highlight = [best]
			highlight_color = Color(1.0, 0.45, 0.4, 0.3)
			_grid.queue_redraw()
			await _walk(u, best)
			highlight.clear()
	if not _in_range(u, mv, target.cell) and _in_range(u, u.attack_move, target.cell):
		mv = u.attack_move
	if _in_range(u, mv, target.cell) and target.hp > 0:
		await get_tree().create_timer(0.2).timeout
		await _perform(u, target, mv)
		if mv == u.skill_move:
			u.skill_cd = maxi(1, mv.cooldown)
	else:
		_say("%s holds position." % u.display_name)
		await get_tree().create_timer(0.4).timeout
