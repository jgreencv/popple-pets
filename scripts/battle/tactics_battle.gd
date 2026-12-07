extends Node2D
## v0.6 dojo battle (DOJO-COMBAT-v0.6.md): one floor of a dojo on a layered map with heights and terrain.
## The stage comes from Game.dojo_run (data/dojos/<id>.json); with no run (tests, old entry points) a quick run of
## "tide" is made, which falls back to data/dojos/_sample.json while the designer's file is missing.
##
## Rules (scripts/core/tactics_rules.gd, numbers in data/dojos/_rules.json): 6 AP and 3-5 MP per turn spent in any
## order, Attack 3 AP, tackle, height (range, damage, hit), line of sight, terrain, glyphs, statuses, boss phases
## and summons, wild guests and the timed Light Contract (scripts/core/battle_contract.gd).
##
## Inputs (2 per action): the move range shows by itself; tap / click a blue cell to move. An action then a target,
## or tap an enemy twice (quick attack). END (E, pad Start) ends the turn. The gold CONTRACT button (C, pad X) shows
## while a wild guest's window is open. Keys 1-6 actions, arrows / WASD cursor, Enter / Space confirm,
## Esc / right-click back. Dev: F2 (or Tab) toggles auto-battle; ?auto=1 starts with it on.
##
## Presentation: the board is a tilted diorama (scripts/battle/battle_board.gd) with draw layers kept apart for the
## lighting farm; units walk cell by cell and hop on height changes, melee lunges and the target recoils, camera
## eases, a battle-enter and a floor-to-floor transition, a phase-change beat. No action blocks input for long.

const PANEL_X := 392
const BOARD_CENTER := Vector2(196, 200)  ## world centre of the board in the landscape layout
const TEAM_PLAYER := 0
const TEAM_ENEMY := 1
const TEAM_WILD := 2
const STEP_TIME := 0.075  ## per cell walked

enum Mode { BUSY, IDLE, TARGET, DONE }

var run: DojoRun
var stage: Dictionary = {}
var map: TacticsMap
var board: BattleBoard
var units: Array[BattleUnit] = []
var order: Array = []
var turn_index := -1
var current: BattleUnit
var mode := Mode.BUSY
var cursor := Vector2i.ZERO
var move_cells: Array[Vector2i] = []
var move_cost: Dictionary = {}
var target_cells: Array[Vector2i] = []
var sight_cells: Array[Vector2i] = []
var target_color := Color(1.0, 0.45, 0.4, 0.35)
var actions: Array = []  ## current unit's action strip (the last one is END)
var pending: Dictionary = {}  ## the chosen action
var hover_cell := Vector2i(-1, -1)
var round_no := 0
var rng := RandomNumberGenerator.new()
var auto_play := false
var won := false
var glyphs: Dictionary = {}  ## cell -> {kind, turns, team}
var hazards: Dictionary = {}  ## terrain code -> {every, first}
var phases: Array = []
var fired: Array = []
var boss: BattleUnit
var waiting: Array = []  ## unit defs that appear later ({"appears": {"round": n} | {"phase": n}})
var move_overrides: Dictionary = {}
var tutorial := false
var floor_result := ""  ## after a win: "next" or "done"
var new_badge := ""
var _ko_xp := 0
var _hero: BattleUnit
var _last_attacker: BattleUnit
var _pending_phase := -1
var _no_cells: Array[Vector2i] = []
var _time_scale := 1.0
var _hints: Array = []  ## data "hints" (the tutorial encounter)
var _no_enemy_stage := false  ## an encounter with only wild guests (the Froggle tutorial)

var _cam: Camera2D
var _cam_tw: Tween
var _units_root: Node2D
var _fx_root: Node2D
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
var _cam_base := Vector2(240, 135)
var _zoom := 1.0
var _banner_w := float(PANEL_X - 4)
var _help: Label
var _logbg: ColorRect
var _contract_btn: Control
var _title: Control
var _flash: ColorRect
var _lights: BattleLights  ## v0.6 lighting: the Lighting autoload calls live in battle_lights.gd
var _story_on := false  ## v0.6 story: a TownBeats dojo beat is playing


func _ready() -> void:
	rng.randomize()
	auto_play = Game.url_param("auto") == "1"
	Game.current_scene = Game.BATTLE_SCENE
	run = Game.ensure_dojo_run()
	stage = run.stage()
	tutorial = bool(run.data.get("tutorial", false))
	map = TacticsMap.parse(stage.get("map", {}))
	if map.size.x < 2 or map.size.y < 2:
		map = TacticsMap.flat(8, 4)
	_build_backdrop()
	board = BattleBoard.new()
	add_child(board)
	board.setup(map, BOARD_CENTER, Color(String(run.data.get("tint", "ff9a5a"))))
	board.glyphs = glyphs
	_units_root = Node2D.new()
	add_child(_units_root)
	_fx_root = Node2D.new()
	_fx_root.z_index = 400
	add_child(_fx_root)
	_cam = Camera2D.new()
	_cam.position = Vector2(240, 135)
	add_child(_cam)
	_cam.make_current()
	_build_ui()
	_apply_layout()
	Layout.changed.connect(func(_m: String) -> void: _apply_layout())
	if not run.is_boss():
		Music.play_for_battle("dojo_floor")  # v0.6 music: the scene default is the master theme
	phases = stage.get("phases", [])
	_setup_hazards()
	_spawn_units()
	_refresh_turn_bar()
	# v0.6 lighting: element mood, corner lanterns, lit units, unlit marks and FX (scripts/battle/battle_lights.gd)
	_lights = BattleLights.new()
	add_child(_lights)
	_lights.setup(self, board, _units_root, _fx_root, _cam, run.data.get("elements", []), run.is_boss() and not run.is_encounter())
	await _intro_transition()
	if run.is_boss() and not run.is_encounter() and not run.rematch:
		await _story_beat("pre")  # v0.6 story: the master's lines, once per save
	_say(String(stage.get("intro", "%s: defeat the team!" % run.display_name())))
	_hints = run.data.get("hints", [])
	if not _hints.is_empty():
		await get_tree().create_timer(1.2).timeout
		_say(String(_hints[0]))  # the tutorial encounter's first hint
		await get_tree().create_timer(1.2).timeout
	_next_turn()


## The backdrop plus mirrored copies around it (so the camera eases never show an edge), dimmed so the board pops.
func _build_backdrop() -> void:
	var path := String(run.data.get("backdrop", "res://assets/backdrops/cloud-shrine-480.png"))
	var tex: Texture2D = load(path) if ResourceLoader.exists(path) else load("res://assets/backdrops/cloud-shrine-480.png")
	# below the picture (portrait shows more height): the floor colour carried on down, darkening, instead of a
	# mirrored copy; above it, the sky colour
	var img := tex.get_image()
	var floor_col := img.get_pixel(img.get_width() / 2, img.get_height() - 2) if img else Color("8a8090")
	var sky_col := img.get_pixel(img.get_width() / 2, 1) if img else Color("2a3a6a")
	var under := Node2D.new()
	under.draw.connect(func() -> void:
		under.draw_rect(Rect2(-480, -540, 1440, 540), sky_col)
		for i in 12:
			under.draw_rect(Rect2(-480, 270 + i * 24, 1440, 24), floor_col.darkened(0.08 + i * 0.05)))
	add_child(under)
	for ox in [-1, 0, 1]:
		var s := Sprite2D.new()
		s.texture = tex
		s.centered = false
		s.position = Vector2(ox * 480, 0)
		s.flip_h = ox != 0
		add_child(s)
	var dim := Node2D.new()
	dim.z_index = 1
	dim.draw.connect(func() -> void:
		for i in 18:
			var y := -270.0 + i * 45.0
			dim.draw_rect(Rect2(-480, y, 1440, 45), Color(0.08, 0.05, 0.16, clampf(0.18 + (y - 60.0) / 900.0, 0.12, 0.5))))
	add_child(dim)


func _setup_hazards() -> void:
	var fx := TacticsRules.section("terrain_fx")
	if not map.cells_with("V").is_empty():
		var v: Dictionary = fx.get("vent", {})
		hazards["V"] = {"every": int(v.get("every", 3)), "first": int(v.get("first", 3))}
	if not map.cells_with("R").is_empty():
		var r: Dictionary = fx.get("rod", {})
		hazards["R"] = {"every": int(r.get("every", 2)), "first": int(r.get("first", 2))}
	var over: Dictionary = stage.get("hazards", {})
	for k in over:
		if hazards.has(k):
			hazards[k] = {"every": int(over[k].get("every", hazards[k]["every"])), "first": int(over[k].get("first", hazards[k]["first"])),
				"alternate": bool(over[k].get("alternate", false))}
		elif k == "S" and not map.cells_with("S").is_empty():
			hazards[k] = {"every": int(over[k].get("every", 3)), "first": int(over[k].get("first", 3))}  # timed rootstone rise


# ---------- setup ----------

func _spawn_units() -> void:
	var spawns: Array = stage.get("spawns", {}).get("player", [])
	var cells: Array[Vector2i] = []
	for s in spawns:
		cells.append(Vector2i(int(s[0]), int(s[1])))
	if cells.is_empty():
		cells = [Vector2i(1, 2), Vector2i(0, 1), Vector2i(0, 3), Vector2i(1, 0), Vector2i(1, 4)]
	var cd := Game.class_data()
	var hero := _add_unit(Game.hero_name(), TEAM_PLAYER, Game.hero_sheets(), Game.hero_stats(), Game.hero_level,
		[cd.element], Game.attack_move(), null, _free_cell(cells[0]), Game.hero_height())
	hero.is_hero = true
	hero.kind = "hero"
	hero.base_spd = cd.base_stats.spd
	hero.set_tint(Game.hero_visual())
	_hero = hero
	for i in 3:
		var sd := Game.skill(i)
		if sd:
			hero.skills.append(sd)
	if run.carried.has(-1):
		hero.hp = clampi(int(run.carried[-1]), 1, hero.max_hp)
	var picked := _picked_popples()
	for i in picked.size():
		_add_popple_unit(picked[i], TEAM_PLAYER, _free_cell(cells[mini(i + 1, cells.size() - 1)]))
	for def in stage.get("units", []):
		if def.has("appears"):
			waiting.append(def)
			continue
		_spawn_def(def)
	for u in units:
		_init_budget(u)
	_no_enemy_stage = not (stage.get("units", []) as Array).any(func(d: Dictionary) -> bool: return String(d.get("kind", "popple")) != "wild")


func _spawn_def(def: Dictionary, summoner: BattleUnit = null) -> BattleUnit:
	var kind := String(def.get("kind", "summon" if summoner else "popple"))
	var c := _free_cell(Vector2i(int(def.get("cell", [7, 2])[0]), int(def.get("cell", [7, 2])[1])))
	if c == Vector2i(-1, -1):
		return null
	var u: BattleUnit
	if kind == "trainer":
		var cls := String(def.get("class", "monk"))
		if not HeroClass.CLASSES.has(cls):
			cls = "monk"
		var lv := run.scaled_level(int(def.get("level", 5)))
		u = _add_unit(String(def.get("name", "Trainer")), TEAM_ENEMY, Game.SHEETS["trainer"], HeroClass.base_stats(cls).at_level(lv), lv,
			[Elements.Type.NEUTRAL], HeroClass.move(cls, "attack"), HeroClass.move(cls, "skill"), c, Game.HERO_HEIGHT)
		u.is_trainer = true
		u.kind = "trainer"
		u.base_spd = HeroClass.base_stats(cls).spd
		u.set_meta(&"master", bool(def.get("master", false)))
	else:
		var id := StringName(String(def.get("species", "foxkit")))
		if not Game.db.has(id):
			id = &"foxkit"
		var p := Popple.create(Game.db.get_species(id), run.scaled_level(int(def.get("level", 5))))
		var team := TEAM_WILD if kind == "wild" else TEAM_ENEMY
		u = _add_popple_unit(p, team, c, String(def.get("owner", "")))
		u.kind = kind
		u.species_id = id
		if kind == "boss":
			boss = u
			u.leash = true
		if kind == "wild":
			u.window = BattleContract.new_state()
			u.display_name = "Wild " + p.display_name()
			Game.knowledge.see(String(id), u.uid, Game.knowledge_mult())
			Game.mark_seen(String(id))
		if summoner:
			u.summoner = summoner
			u.kind = "summon"
	var mult := float(def.get("hp_mult", TacticsRules.num("boss", "hp_mult", 1.8) if kind == "boss" else (TacticsRules.num("boss", "master_hp_mult", 1.3) if def.get("master", false) else 1.0)))
	u.max_hp = maxi(1, int(round(u.max_hp * mult)))
	u.hp = u.max_hp
	if def.has("ap"):
		u.ap_max = int(def["ap"])
		u.set_meta(&"ap_set", true)
	if def.has("mp"):
		u.mp_max = int(def["mp"])
		u.set_meta(&"mp_set", true)
	if def.get("partner", false):
		u.set_meta(&"partner", true)
	if kind == "wild" and (def.has("start_hp") or def.has("hp_frac")):
		var frac := float(def.get("hp_frac", def.get("start_hp", 1.0)))
		if tutorial:
			frac = minf(frac, ContractWindow.weaken_at())  # the tutorial guest always arrives ready for the contract
		u.hp = maxi(1, int(floor(u.max_hp * frac)))
		if BattleContract.should_open(u.window, float(u.hp) / u.max_hp):
			BattleContract.open(u.window)  # it arrives already weakened (the tutorial encounter)
	u.refresh_bar()
	return u


func _init_budget(u: BattleUnit) -> void:
	if not u.has_meta(&"ap_set"):
		u.ap_max = TacticsRules.base_ap()
	if not u.has_meta(&"mp_set"):
		u.mp_max = TacticsRules.mp_for(u.base_spd) + (int(PoppleKit.bonus(u.popple.artifacts)["move"]) if u.popple != null else 0)  # v0.7 artifacts
	u.ap = u.ap_max
	u.mp = u.mp_max


## The cell itself when free and walkable, else the nearest free walkable cell.
func _free_cell(c: Vector2i) -> Vector2i:
	if map.walkable(c) and unit_at(c) == null:
		return c
	for r in range(1, 6):
		for y in range(-r, r + 1):
			for x in range(-r, r + 1):
				var n := c + Vector2i(x, y)
				if absi(x) + absi(y) == r and map.walkable(n) and unit_at(n) == null:
					return n
	return Vector2i(-1, -1)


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
	return out.slice(0, run.team_max())


func _add_popple_unit(p: Popple, team: int, c: Vector2i, owner := "") -> BattleUnit:
	var sheet := p.species.sprite_sheet
	var tint := Color.WHITE
	if sheet == "":
		sheet = "res://assets/sprites/v6/foxkit.png"  # TODO(art)
		tint = Color(0.7, 0.85, 1.0)
	var basic: MoveData = p.species.basic_move if p.species.basic_move != null else p.species.combat_skill
	var nm := p.display_name()
	if team == TEAM_ENEMY and owner != "":
		nm = owner.split(" ")[-1] + "'s " + nm
	var u := _add_unit(nm, team, sheet, p.stats(), p.level, Array(p.species.elements), basic, p.species.combat_skill, c, p.species.height_px, tint)
	u.popple = p
	u.species_id = p.species.id
	PoppleLook.dress(u.sprite, p.species, u.sprite.material as ShaderMaterial)  # v0.6 systems: evolved forms' stand-in look
	u.move_base = SheetLoader.move_base(u.sprite.sprite_frames)
	u.play_idle()
	u.base_spd = p.species.base_stats.spd
	u.hp = clampi(p.hp, 1, u.max_hp) if team == TEAM_PLAYER else u.max_hp
	u.owner_name = owner
	return u


func _add_unit(n: String, team: int, sheet: Variant, st: Stats, lvl: int, types: Array, atk: MoveData, skl: MoveData,
		c: Vector2i, h: int, tint: Color = Color.WHITE) -> BattleUnit:
	var u := BattleUnit.new()
	u.height_px = h
	_units_root.add_child(u)
	u.setup(n, team, sheet, st, lvl, types, atk, skl, tint)
	u.fx_parent = _fx_root
	u.cell = c
	u.position = cell_pos(c)
	u.z_index = board.unit_z(c)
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
		var col := UITheme.ALLY if current == null or current.team == TEAM_PLAYER else UITheme.FOE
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
	_logbg = ColorRect.new()
	_logbg.color = Color(UITheme.INK, 0.72)
	_logbg.position = Vector2(4, 36)
	_logbg.size = Vector2(PANEL_X - 8, 12)
	_logbg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_uiroot.add_child(_logbg)
	_log = UITheme.label("", UITheme.PAPER)
	_log.position = Vector2(8, 37)
	_log.size = Vector2(PANEL_X - 16, 10)
	_log.clip_text = true
	_uiroot.add_child(_log)
	_tip = Control.new()
	_tip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_tip.draw.connect(_draw_tip)
	_uiroot.add_child(_tip)
	_help = UITheme.label("", UITheme.MUTED)
	_help.modulate.a = 0.8
	_uiroot.add_child(_help)
	# the gold CONTRACT button (shown while a wild guest's window is open)
	_contract_btn = Control.new()
	_contract_btn.size = Vector2(128, 34)
	_contract_btn.visible = false
	_contract_btn.mouse_filter = Control.MOUSE_FILTER_STOP
	_contract_btn.draw.connect(_draw_contract_btn)
	_contract_btn.gui_input.connect(func(e: InputEvent) -> void:
		if e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_LEFT:  # touch arrives as emulated mouse
			_contract_btn.accept_event()
			_press_contract())
	_uiroot.add_child(_contract_btn)
	_title = Control.new()
	_title.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_title.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_title.modulate.a = 0.0
	_title.draw.connect(_draw_title)
	_uiroot.add_child(_title)
	_flash = ColorRect.new()
	_flash.color = Color(1, 1, 1, 0)
	_flash.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_flash.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_uiroot.add_child(_flash)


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
	var k := 1.0 / (u.sprite.scale.x if u.sprite and u.sprite.scale.x > 0.0 else SheetLoader.sheet_scale(meta))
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
	var maxw := _turn_bar.size.x - 52.0
	for j in list.size():
		var u: BattleUnit = list[j]
		var big := j == 0
		var w := 30.0 if big else 24.0
		var h := 28.0 if big else 22.0
		if x + w > maxw:
			break
		var col := UITheme.ALLY if u.team == TEAM_PLAYER else (UITheme.FOE if u.team == TEAM_ENEMY else UITheme.GOLD)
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
	c.draw_string(UITheme.font(), Vector2(x + 4, 12), "ROUND %d" % maxi(1, round_no), HORIZONTAL_ALIGNMENT_LEFT, -1, 9, UITheme.MUTED)
	c.draw_string(UITheme.font(), Vector2(x + 4, 23), "F%d/%d" % [run.floor_i + 1, run.stage_count()], HORIZONTAL_ALIGNMENT_LEFT, -1, 9, UITheme.GOLD)


func _upcoming(n: int) -> Array:
	var up: Array = []
	for i in range(maxi(0, turn_index), order.size()):
		var u: BattleUnit = order[i]
		if u.hp > 0 and u.appeared:
			up.append(u)
	var nxt := _round_order()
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


## Landscape: the strip down the right side, END at the bottom (thumb-sized). Portrait: two columns in the sheet.
func _strip_rect(i: int) -> Rect2:
	var last := i == actions.size() - 1 and actions.size() > 1
	if Layout.is_portrait():
		var cw := floorf((_panel.size.x - 88.0 - 2.0) / 2.0)
		return Rect2(88 + (i % 2) * (cw + 2), (i / 2) * 36, cw, 34)
	if last:
		return Rect2(0, 204 - Layout.TARGET, 84, Layout.TARGET)
	return Rect2(0, 74 + i * 19, 84, 17)


func _apply_layout() -> void:
	var vs := Layout.size()
	var sa := Layout.safe()
	var bs := board.board_size()
	var bc := board.center()
	if Layout.is_portrait():
		var sheet_h := 108.0
		_panel.position = Vector2(sa.position.x + 4, sa.end.y - sheet_h - 14)
		_panel.size = Vector2(sa.size.x - 8, sheet_h)
		_banner_w = vs.x - 8
		_zoom = minf(1.0, (sa.size.x - 6.0) / (bs.x + 14.0))
		var top_ui := sa.position.y + 52.0
		var ys := top_ui + (_panel.position.y - 44.0 - top_ui) * 0.72
		_cam_base = bc + Vector2(0, -10) + Vector2(0, (vs.y / 2.0 - ys) / _zoom)
		_turn_bar.position = sa.position + Vector2(4, 4)
		_turn_bar.size.x = sa.size.x - 8
		_logbg.position = Vector2(sa.position.x + 4, sa.position.y + 36)
		_banner.position.y = roundf(top_ui + 30)
		_help.position = Vector2(_panel.position.x + 2, _panel.position.y + 76)
		_help.text = "TAP AN ACTION,\nTHEN A TARGET" if Game.wants_touch() else "1-6 action\nE end  Esc back"
		_contract_btn.position = Vector2(sa.end.x - _contract_btn.size.x - 6, _panel.position.y - _contract_btn.size.y - 8)
	else:
		_panel.position = Vector2(PANEL_X, 4)
		_panel.size = Vector2(84, 204)
		_banner_w = float(PANEL_X - 4)
		_zoom = 1.0
		_cam_base = Vector2(240, 135) + (bc - BOARD_CENTER) * 0.0
		_turn_bar.position = Vector2(4, 4)
		_turn_bar.size.x = PANEL_X - 8
		_logbg.position = Vector2(4, 36)
		_banner.position.y = 96
		_help.position = Vector2(PANEL_X + 2, 212)
		_help.text = "TAP ACTION\nTHEN TARGET\nBLUE = MOVE" if Game.wants_touch() else "1-6 action\nclick target\nE end  C contract\nEsc back  F2 auto"
		_contract_btn.position = Vector2(roundf(PANEL_X / 2.0 - _contract_btn.size.x / 2.0), 52)
	_cam.zoom = Vector2(_zoom, _zoom)
	_banner.size.x = _banner_w
	_banner.position.x = -_banner_w - 8
	_banner_label.size.x = _banner_w
	_logbg.size.x = _banner_w - 4
	_log.position = _logbg.position + Vector2(4, 1)
	_log.size.x = _banner_w - 12
	_cam.position = _cam_base
	if _card:
		_card.custom_minimum_size.x = minf(296.0, vs.x - 12.0)
		_card.reset_size()
		_card.position = Vector2(roundf((vs.x - _card.size.x) / 2.0), sa.position.y + 24)
	_panel.queue_redraw()
	_banner.queue_redraw()
	_title.queue_redraw()


func _draw_panel() -> void:
	var c := _panel
	var u := _panel_unit()
	if u == null:
		return
	var f := UITheme.font()
	var col := UITheme.ALLY if u.team == TEAM_PLAYER else (UITheme.FOE if u.team == TEAM_ENEMY else UITheme.GOLD)
	c.draw_style_box(UITheme.card(col, 0.94), Rect2(0, 0, 84, 72))
	c.draw_rect(Rect2(4, 6, 32, 32), Color("2b2440"))
	var tex := _portrait(u)
	var ts := SheetLoader.portrait_size(tex)
	c.draw_texture_rect(tex, Rect2(Vector2(4 + (32 - ts.x) / 2.0, 6 + (32 - ts.y)), ts), false, Color.WHITE)
	c.draw_rect(Rect2(4, 6, 32, 32), Color(col, 0.6), false, 1.0)
	var nm := u.display_name
	if UITheme.text_width(nm) > 44:
		nm = nm.split(" ")[-1] if nm.contains(" ") else nm.substr(0, 7)
	c.draw_string(f, Vector2(39, 14), nm, HORIZONTAL_ALIGNMENT_LEFT, -1, 9, UITheme.GOLD)
	c.draw_string(f, Vector2(39, 25), "Lv %d  h%d" % [u.level, map.height(u.cell)], HORIZONTAL_ALIGNMENT_LEFT, -1, 9, UITheme.PAPER)
	var el := Elements.name_of(int(u.types[0])) if not u.types.is_empty() else ""
	var tag := el.substr(0, 7)
	if u.kind == "boss":
		tag = "BOSS"
	elif u.kind == "wild":
		tag = "WILD"
	c.draw_string(f, Vector2(39, 36), tag, HORIZONTAL_ALIGNMENT_LEFT, -1, 9, UITheme.GOLD if u.kind in ["boss", "wild"] else Elements.COLORS.get(int(u.types[0]) if not u.types.is_empty() else 0, UITheme.MUTED))
	c.draw_string(f, Vector2(4, 48), "HP", HORIZONTAL_ALIGNMENT_LEFT, -1, 9, UITheme.MUTED)
	_bar(c, Rect2(18, 42, 62, 6), u.hp, u.max_hp, UITheme.HP)
	# AP and MP pips
	c.draw_string(f, Vector2(4, 59), "AP", HORIZONTAL_ALIGNMENT_LEFT, -1, 9, UITheme.MUTED)
	var apn := maxi(u.ap_max + u.extra_ap, u.ap)
	for k in apn:
		var on := k < u.ap
		c.draw_rect(Rect2(18 + k * 7, 53, 6, 5), UITheme.GOLD if on else Color(UITheme.MUTED, 0.25))
	c.draw_string(f, Vector2(4, 69), "MP", HORIZONTAL_ALIGNMENT_LEFT, -1, 9, UITheme.MUTED)
	for k in maxi(u.mp_max, u.mp):
		c.draw_rect(Rect2(18 + k * 7, 63, 6, 5), UITheme.SP if k < u.mp else Color(UITheme.MUTED, 0.25))
	var sx := 18.0 + maxi(u.mp_max, u.mp) * 7.0 + 2.0
	for k in u.statuses:
		c.draw_rect(Rect2(sx, 63, 5, 5), BattleUnit.STATUS_COLORS.get(k, Color.WHITE))
		sx += 6.0
	if u.brace:
		c.draw_rect(Rect2(sx, 63, 5, 5), Color("8ad4ff"))
	if current == null or current.team != TEAM_PLAYER or auto_play or mode == Mode.DONE:
		return
	for i in actions.size():
		var a: Dictionary = actions[i]
		var r := _strip_rect(i)
		var ok: bool = a["ok"]
		var on: bool = not pending.is_empty() and pending["id"] == a["id"]
		var hov := i == _strip_hover
		var is_end: bool = a["id"] == "end"
		var bg := Color(UITheme.INK, 0.9)
		if is_end:
			bg = Color("4a2a24") if not hov else Color("6a3a2a")
		elif on:
			bg = Color("3a3270")
		elif hov and ok:
			bg = Color("2b2a55")
		c.draw_rect(r, bg)
		c.draw_rect(Rect2(r.position, Vector2(3, r.size.y)), a["color"] if ok else Color(UITheme.MUTED, 0.4))
		if on:
			c.draw_rect(r, UITheme.FOCUS, false, 1.0)
		elif hov and ok or is_end:
			c.draw_rect(r, Color(UITheme.HOVER, 0.5) if not is_end else Color(UITheme.LANTERN, 0.8), false, 1.0)
		var dy := roundf((r.size.y - 17.0) / 2.0)
		var kb := Rect2(r.position + Vector2(5, 3 + dy), Vector2(10, 11))
		c.draw_rect(kb, UITheme.GOLD if ok else Color(UITheme.MUTED, 0.3))
		c.draw_string(UITheme.bold_ink(), Vector2(kb.position.x + 5 - UITheme.text_width(a["key"], UITheme.bold()) / 2.0, kb.position.y + 9), a["key"], HORIZONTAL_ALIGNMENT_LEFT, -1, 9, UITheme.INK)
		SkillIcon.draw(c, a["icon"], r.position + Vector2(23, 8.5 + dy), 6.0, a["color"] if ok else Color(a["color"], 0.35))
		var label: String = a["name"]
		if UITheme.text_width(label, UITheme.bold()) > 36:
			label = label.split(" ")[0].substr(0, 7)
		c.draw_string(UITheme.bold(), r.position + Vector2(31, 11 + dy), label, HORIZONTAL_ALIGNMENT_LEFT, -1, 9, UITheme.PAPER if ok else UITheme.MUTED)
		var note: String = a.get("note", "")
		if note != "":
			c.draw_string(f, r.position + Vector2(r.size.x - 3 - UITheme.text_width(note), 12 + dy), note, HORIZONTAL_ALIGNMENT_LEFT, -1, 9, UITheme.GOLD if ok else UITheme.MUTED)


func _draw_tip() -> void:
	if _tip_text == "":
		return
	var lines := _tip_text.split("\n")
	var w := 0.0
	for l in lines:
		w = maxf(w, UITheme.text_width(l))
	var size := Vector2(w + 8, lines.size() * 10 + 4)
	_tip.draw_rect(Rect2(Vector2.ZERO, size), Color(UITheme.INK, 0.94))
	_tip.draw_rect(Rect2(Vector2.ZERO, Vector2(size.x, 1)), UITheme.FOE if mode == Mode.TARGET else UITheme.SP)
	for i in lines.size():
		_tip.draw_string(UITheme.font(), Vector2(4, 10 + i * 10), lines[i], HORIZONTAL_ALIGNMENT_LEFT, -1, 9, UITheme.PAPER if i > 0 else UITheme.GOLD)


## The gold CONTRACT button: the chance and the window's countdown pips.
func _draw_contract_btn() -> void:
	var g := _open_guests()
	if g.is_empty():
		return
	var c := _contract_btn
	var s := c.size
	var pulse := 0.5 + 0.5 * sin(Time.get_ticks_msec() / 160.0)
	c.draw_rect(Rect2(Vector2(-2, -2), s + Vector2(4, 4)), Color(1.0, 0.85, 0.4, 0.25 + 0.25 * pulse))
	c.draw_rect(Rect2(Vector2.ZERO, s), Color("8a5a1a"))
	c.draw_rect(Rect2(Vector2(1, 1), s - Vector2(2, 2)), Color("e8b050"))
	c.draw_rect(Rect2(Vector2(1, 1), Vector2(s.x - 2, s.y * 0.45)), Color("ffd27a"))
	c.draw_rect(Rect2(Vector2.ZERO, s), Color("fff3c8"), false, 1.0)
	var w: BattleUnit = g[0]
	var txt := "CONTRACT %d%%" % int(round(_contract_chance(w) * 100.0))
	c.draw_string(UITheme.bold(), Vector2((s.x - UITheme.text_width(txt, UITheme.bold())) / 2.0, 14), txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 9, UITheme.INK)
	var turns := int(w.window.get("turns", 0))
	var sub := ("%s  %d TURN%s" % [w.display_name.trim_prefix("Wild ").to_upper(), turns, "" if turns == 1 else "S"]) if not tutorial else "TAKE YOUR TIME"
	c.draw_string(UITheme.font(), Vector2(22, 27), sub, HORIZONTAL_ALIGNMENT_LEFT, -1, 9, Color("3a2410"))
	for i in 2:
		c.draw_rect(Rect2(6 + i * 7, 20, 5, 8), Color("3a2410"))
		if i < turns:
			c.draw_rect(Rect2(7 + i * 7, 21, 3, 6), Color("fff3c8"))
	var key := "C" if not Game.wants_touch() else ""
	if key != "":
		c.draw_rect(Rect2(s.x - 13, 3, 10, 11), UITheme.INK)
		c.draw_string(UITheme.bold(), Vector2(s.x - 11, 12), key, HORIZONTAL_ALIGNMENT_LEFT, -1, 9, UITheme.GOLD)


## Title card for the battle-enter and floor transitions (dojo name, floor, stage name).
var _title_lines: Array = []


func _draw_title() -> void:
	if _title_lines.is_empty():
		return
	var vs := Layout.size()
	var y := roundf(vs.y * 0.3) if Layout.is_portrait() else 54.0  # under the log, clear of the turn banner
	_title.draw_rect(Rect2(0, y - 4, vs.x, 40), Color(UITheme.INK, 0.82))
	_title.draw_rect(Rect2(0, y - 4, vs.x, 1), UITheme.GOLD)
	_title.draw_rect(Rect2(0, y + 35, vs.x, 1), UITheme.GOLD)
	var a: String = _title_lines[0]
	var b: String = _title_lines[1]
	_title.draw_string(UITheme.font(), Vector2((vs.x - UITheme.text_width(a)) / 2.0, y + 8), a, HORIZONTAL_ALIGNMENT_LEFT, -1, 9, UITheme.MUTED)
	var bf := UITheme.bold()
	_title.draw_string(bf, Vector2((vs.x - UITheme.text_width(b, bf, 18)) / 2.0, y + 28), b, HORIZONTAL_ALIGNMENT_LEFT, -1, 18, UITheme.GOLD)


func _show_title(a: String, b: String, hold := 0.7) -> void:
	_title_lines = [a, b]
	_title.queue_redraw()
	var tw := create_tween()
	tw.tween_property(_title, "modulate:a", 1.0, 0.15)
	tw.tween_interval(hold)
	tw.tween_property(_title, "modulate:a", 0.0, 0.25)


# ---------- geometry ----------

func cell_pos(c: Vector2i) -> Vector2:
	return board.position + board.cell_pos(c)


func screen_to_world(p: Vector2) -> Vector2:
	return get_viewport().get_canvas_transform().affine_inverse() * p


func in_grid(c: Vector2i) -> bool:
	return map.in_bounds(c)


func unit_at(c: Vector2i) -> BattleUnit:
	for u in units:
		if u.hp > 0 and u.appeared and u.cell == c:
			return u
	return null


func occupied(except: BattleUnit = null) -> Dictionary:
	var d := {}
	for u in units:
		if u.hp > 0 and u.appeared and u != except:
			d[u.cell] = true
	return d


func _is_foe(u: BattleUnit, o: BattleUnit) -> bool:
	if o == u or o.hp <= 0 or not o.appeared:
		return false
	if u.team == TEAM_WILD or o.team == TEAM_WILD:
		return true
	return u.team != o.team


## Tackle map for a mover: {cell: weight} of adjacent-able enemies (a boss weighs 2), and the ally cells it may pass.
func _enemies_of(u: BattleUnit) -> Dictionary:
	var d := {}
	for o in units:
		if _is_foe(u, o):
			d[o.cell] = int(TacticsRules.num("move", "boss_tackle", 2)) if o.kind == "boss" else 1
	return d


func _allies_of(u: BattleUnit) -> Dictionary:
	var d := {}
	for o in units:
		if o != u and o.hp > 0 and o.appeared and not _is_foe(u, o):
			d[o.cell] = true
	return d


func _move_opts(u: BattleUnit) -> Dictionary:
	var o := {}
	if u.popple and u.popple.species.role == 1:
		o["ignore_one"] = true
	if u.types.has(Elements.Type.FROST):
		o["no_slide"] = true
	if u.popple:  # v0.7 artifacts: extra climb levels
		var j := int(PoppleKit.bonus(u.popple.artifacts)["jump"])
		if j > 0:
			o["jump"] = j
	return o


## The cell under a screen point: a lit unit's body first, then the board (lifted tops, front rows first),
## then tap snapping to a single lit cell within 10 UI units.
func _pick_at(screen_p: Vector2) -> Vector2i:
	var wp := screen_to_world(screen_p)
	var lit: Array = target_cells if mode == Mode.TARGET else move_cells
	var bodies := units.filter(func(u: BattleUnit) -> bool: return u.hp > 0 and u.appeared)
	bodies.sort_custom(func(a: BattleUnit, b: BattleUnit) -> bool: return a.cell.y > b.cell.y)
	for u in bodies:
		var r := Rect2(u.position + Vector2(-8, -u.height_px), Vector2(16, u.height_px))
		if r.has_point(wp) and (lit.has(u.cell) or (mode == Mode.IDLE and current and _is_foe(current, u))):
			return u.cell
	var lp := board.to_local(wp)
	var c := board.pick(lp)
	if c != Vector2i(-1, -1) and (lit.is_empty() or lit.has(c) or unit_at(c) != null):
		return c
	var s := board.snap(lp, lit, 10.0 / _zoom)
	return s if s != Vector2i(-1, -1) else c


func _sync_board() -> void:
	board.move_cells = move_cells
	board.target_cells = target_cells
	board.target_color = target_color
	board.sight_cells = sight_cells if mode == Mode.TARGET else _no_cells
	board.cursor = cursor
	board.show_cursor = mode == Mode.IDLE or mode == Mode.TARGET
	board.current_cell = current.cell if current and current.hp > 0 else Vector2i(-1, -1)
	var occ := {}
	for u in units:
		if u.hp > 0 and u.appeared:
			occ[u.cell] = u.team
	board.occupied = occ


func _process(_d: float) -> void:
	_sync_board()
	if _contract_btn.visible:
		_contract_btn.queue_redraw()
	for u in units:
		if u.hp > 0 and u.kind == "wild" and BattleContract.is_open(u.window) and Engine.get_process_frames() % 12 == 0:
			SkillFX.spawn(_fx_root, "ring", u.global_position, {"life": 0.5, "r0": 6.0, "r1": 16.0, "color": Color("ffe2a8")})


# ---------- presentation helpers ----------

## Battle-enter: the board rows drop into place front to back, units pop in, the camera eases out to its base.
func _intro_transition() -> void:
	var rows: Array = []
	for y in map.size.y:
		rows.append([board.row_node(y), board.get_child(1 + y * 2 + 1)])
	for y in rows.size():
		for n in rows[y]:
			var nd: Node2D = n
			nd.position.y = -28.0
			nd.modulate.a = 0.0
			var tw := create_tween()
			tw.tween_interval(0.035 * (rows.size() - 1 - y))
			tw.tween_property(nd, "position:y", 0.0, 0.26).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
			tw.parallel().tween_property(nd, "modulate:a", 1.0, 0.18)
	for u in units:
		u.modulate.a = 0.0
		u.scale = Vector2(0.7, 1.3)
		var tw2 := create_tween()
		tw2.tween_interval(0.25 + 0.03 * u.cell.x)
		tw2.tween_property(u, "modulate:a", 1.0, 0.12)
		tw2.parallel().tween_property(u, "scale", Vector2.ONE, 0.22).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_cam.zoom = Vector2(_zoom, _zoom) * 1.14
	_cam.position = _cam_base + Vector2(0, -6)
	_ease_cam(_cam_base, 1.0, 0.6)
	_show_title(run.display_name().to_upper() + "   " + run.floor_label().to_upper(), String(stage.get("name", "")).to_upper())
	await get_tree().create_timer(0.65).timeout


func _ease_cam(pos: Vector2, zmul := 1.0, dur := 0.35) -> void:
	if _cam_tw and _cam_tw.is_valid():
		_cam_tw.kill()
	_cam_tw = create_tween().set_parallel(true).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	_cam_tw.tween_property(_cam, "position", pos, dur)
	_cam_tw.tween_property(_cam, "zoom", Vector2(_zoom, _zoom) * zmul, dur)


## Ease toward the acting unit (a gentle nudge, never off the board).
func _focus(u: BattleUnit, dur := 0.35) -> void:
	var off := ((u.position + Vector2(0, -u.height_px / 2.0)) - _cam_base) * 0.12
	_ease_cam(_cam_base + off.clamp(Vector2(-14, -8), Vector2(14, 8)).round(), 1.0, dur)


func _screen_flash(a := 0.7, dur := 0.25) -> void:
	_flash.color = Color(1.0, 0.96, 0.85, a)
	create_tween().tween_property(_flash, "color:a", 0.0, dur)


# ---------- turn flow ----------

func _alive(team: int) -> Array[BattleUnit]:
	var out: Array[BattleUnit] = []
	for u in units:
		if u.hp > 0 and u.appeared and u.team == team:
			out.append(u)
	return out


## SPD order for a round; summons act right after their summoner.
func _round_order() -> Array:
	var list := BattleRules.turn_order(units.filter(func(u: BattleUnit) -> bool: return u.hp > 0 and u.appeared))
	var out: Array = []
	for u in list:
		if u.summoner and is_instance_valid(u.summoner) and u.summoner.hp > 0:
			continue
		out.append(u)
		for s in list:
			if s.summoner == u:
				out.append(s)
	for u in list:
		if not out.has(u):
			out.append(u)
	return out


func _new_round() -> void:
	round_no += 1
	if round_no > 1:
		TacticsRules.tick_glyphs(glyphs)
	for def in waiting.duplicate():
		if int(def.get("appears", {}).get("round", -1)) == round_no:
			waiting.erase(def)
			await _appear(def)
	await _hazards_fire()
	_update_warnings()
	order = _round_order()
	turn_index = 0


func _next_turn() -> void:
	if _pending_phase >= 0 and mode != Mode.DONE:
		# a phase fired outside an action (a partner fell to a hazard, a burn, a counter): play it before the next turn
		var pph := _pending_phase
		_pending_phase = -1
		await _phase_break(pph)
	if _check_end():
		return
	turn_index += 1
	if turn_index >= order.size() or order.is_empty():
		await _new_round()
		if _check_end():
			return
	current = order[turn_index]
	if current.hp <= 0 or not current.appeared:
		_next_turn()
		return
	if current.kind == "wild" and BattleContract.is_open(current.window):
		_say("%s cowers in the light." % current.display_name)
		await get_tree().create_timer(0.25).timeout
		_next_turn()
		return
	await _turn_start(current)
	if current.hp <= 0:
		_after_death_turn()
		return
	_refresh_turn_bar()
	_focus(current)
	await _turn_banner(current)
	if current.team == TEAM_PLAYER and not auto_play:
		_begin_player_turn()
	else:
		mode = Mode.BUSY
		_clear_marks()
		await get_tree().create_timer(0.15).timeout
		var me := current
		if me.get_meta(&"behavior", "") == "rod_hop":
			await _rod_hop(me)
		if auto_play and me.team == TEAM_PLAYER and _hero != null and _hero.hp > 0:
			for g in _open_guests():
				await _try_contract(g, false)  # auto mode offers the contract as soon as a window is open
		await _ai_turn(me)
		await _end_turn(me)


## Boss behaviour "rod_hop" (Storm Kiln Court phase 3): at the start of its turn it jumps to a free cell next to
## the storm rod farthest from the hero (a blink: tackle does not hold it), then acts.
func _rod_hop(u: BattleUnit) -> void:
	var rods := map.cells_with("R")
	if rods.is_empty() or u.hp <= 0 or _hero == null:
		return
	var far: Vector2i = rods[0]
	for r in rods:
		if TacticsRules.manhattan(r, _hero.cell) > TacticsRules.manhattan(far, _hero.cell):
			far = r
	if TacticsRules.manhattan(u.cell, far) == 1:
		return
	var best := Vector2i(-1, -1)
	for d in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN, Vector2i(-1, -1), Vector2i(1, -1), Vector2i(-1, 1), Vector2i(1, 1)]:
		var c: Vector2i = far + d
		if map.walkable(c) and unit_at(c) == null:
			if best == Vector2i(-1, -1) or TacticsRules.manhattan(c, _hero.cell) > TacticsRules.manhattan(best, _hero.cell):
				best = c
		if best != Vector2i(-1, -1) and absi(d.x) + absi(d.y) == 1 and d == Vector2i.DOWN:
			break  # an orthogonal neighbour was free: do not look at the diagonals
	if best == Vector2i(-1, -1):
		return
	_say("%s rides the charge to the far rod!" % u.display_name)
	SkillFX.spawn(_fx_root, "ring", u.global_position, {"life": 0.4, "r0": 4.0, "r1": 18.0, "color": Color("ffe36a")})
	var tw := create_tween()
	tw.tween_property(u, "modulate:a", 0.0, 0.1)
	await tw.finished
	u.cell = best
	u.position = cell_pos(best)
	u.z_index = board.unit_z(best)
	SkillFX.spawn(_fx_root, "ring", u.global_position, {"life": 0.4, "r0": 18.0, "r1": 4.0, "color": Color("ffe36a")})
	create_tween().tween_property(u, "modulate:a", 1.0, 0.12)
	var res := TacticsRules.on_enter(map, best, glyphs.get(best, {}), u.types, u.team)
	var ph := _apply_cell_effects(u, res)
	if res["consume"]:
		glyphs.erase(best)
	if ph >= 0:
		_pending_phase = ph
	await get_tree().create_timer(0.2).timeout


func _after_death_turn() -> void:
	if _check_end():
		return
	_next_turn()


## Turn start: Brace ends, statuses set the budget (Burn hurts), the ground acts (embers, moss, glyphs).
func _turn_start(u: BattleUnit) -> void:
	u.brace = false
	u.guard = false
	u.buff_turns = maxi(0, u.buff_turns - 1)
	for k in u.cds:
		u.cds[k] = maxi(0, int(u.cds[k]) - 1)
	var b := TacticsRules.turn_budget(u.statuses, u.ap_max + u.extra_ap, u.mp_max, u.kind == "boss")
	u.ap = int(b["ap"])
	u.mp = int(b["mp"])
	if u.has_meta(&"brace_every"):
		u.brace = true
	var phase := -1
	if float(b["dmg"]) > 0.0:
		phase = _pct_damage(u, float(b["dmg"]), Color("ff8a3a"))
		_say("%s is burning!" % u.display_name)
	if u.hp > 0:
		var res := TacticsRules.on_turn_start(map, u.cell, glyphs.get(u.cell, {}), u.types, u.team)
		var ph2 := _apply_cell_effects(u, res)
		phase = ph2 if phase < 0 else phase
	u.refresh_bar()
	if phase >= 0:
		await _phase_break(phase)


func _end_turn(u: BattleUnit) -> void:
	if u.hp > 0:
		if TacticsRules.brace_earned(u.ap):
			u.brace = true
		TacticsRules.tick_statuses(u.statuses)
		u.refresh_bar()
	if _hero != null and _hero.hp <= 0:
		# the hero is down: nobody can offer a contract, so open windows close (the guest must not cower forever)
		for w in units:
			if w.kind == "wild" and w.hp > 0 and BattleContract.is_open(w.window):
				BattleContract.close_missed(w.window)
				w.hp = BattleContract.recover_hp(w.hp, w.max_hp)
				w.refresh_bar()
	elif u.is_hero:
		for w in units:
			if w.kind == "wild" and w.window.get("skip_tick", false):
				w.window.erase("skip_tick")  # the window opened during this hero turn: it does not count
			elif w.kind == "wild" and w.hp > 0 and BattleContract.tick_hero_turn(w.window, tutorial):
				w.hp = BattleContract.recover_hp(w.hp, w.max_hp)
				w.refresh_bar()
				_say("The light fades. %s recovers and fights on." % w.display_name)
			elif w.kind == "wild":
				w.refresh_bar()
	_refresh_contract_btn()
	_next_turn()


func _turn_banner(u: BattleUnit) -> void:
	_banner_label.text = ("%s's turn" % u.display_name)
	_banner_label.add_theme_color_override("font_color", UITheme.GOLD if u.team == TEAM_PLAYER else Color("ffc8b8"))
	_banner.queue_redraw()
	_banner.position.x = -_banner_w - 8
	_banner.modulate.a = 1.0
	var tw := create_tween()
	tw.tween_property(_banner, "position:x", 0.0, 0.16).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tw.tween_interval(0.38)
	tw.tween_property(_banner, "modulate:a", 0.0, 0.16)
	tw.tween_callback(func() -> void:
		_banner.position.x = -_banner_w - 8
		_banner.modulate.a = 1.0)
	await get_tree().create_timer(0.3).timeout


func _check_end() -> bool:
	if mode == Mode.DONE:
		return true
	var enemies_left := _alive(TEAM_ENEMY).size() + waiting.filter(func(d: Dictionary) -> bool: return String(d.get("kind", "")) != "wild" and d.get("appears", {}).has("round")).size()
	won = enemies_left == 0
	if _no_enemy_stage:
		won = _alive(TEAM_WILD).is_empty() and waiting.is_empty()  # an encounter: over when the guest joined or fled
	var team := _alive(TEAM_PLAYER)
	var lost := team.is_empty() or (team.filter(func(u: BattleUnit) -> bool: return u.is_hero).is_empty() and team.filter(func(u: BattleUnit) -> bool: return u.popple != null).is_empty())
	if not won and not lost:
		return false
	if lost:
		won = false
	mode = Mode.DONE
	_clear_marks()
	_contract_btn.visible = false
	_panel.queue_redraw()
	_finish.call_deferred()
	return true


func _finish() -> void:
	await get_tree().create_timer(0.6).timeout
	var petals := 0
	var tea := 0
	var bonus := 0
	var floor_first := false
	if won:
		var scale := run.reward_scale(Game.flags, Game.dojos_beaten)
		var rew := run.stage_reward()
		petals = int(round(float(rew.get("petals", 0)) * scale))
		# v0.6 systems: the floor XP comes from Progression (Game.award_dojo_floor_xp), paid on the first clear;
		# the data's xp_bonus is no longer used
		floor_first = scale >= 1.0 and not run.is_encounter()
		tea = int(round(float(rew.get("items", {}).get("tea", 0)) * scale))
		Game.bag.petals += petals
		if tea > 0:
			Game.bag.items["tea"] = Game.bag.count("tea") + tea
		var flag := run.flag_for(run.floor_i)
		if not run.is_encounter() and not Game.flags.has(flag):
			Game.flags.append(flag)
		floor_result = run.on_floor_won()
		if floor_result == "done":
			var badge := run.badge()
			if badge != "" and not run.is_encounter() and not Game.dojos_beaten.has(badge):
				Game.dojos_beaten.append(badge)
				var art := String((PoppleKit.artifact_data().get("dojo_rewards", {}) as Dictionary).get(badge, ""))  # v0.7: a first clear gives an artifact
				if art != "":
					Game.add_artifact(art)
				new_badge = badge
			if not run.is_encounter():
				Game.request_dream("dojo")  # v0.5: the Pale Keep opens when the world loads
	var xp := _ko_xp if won else int(_ko_xp * 0.5)
	for u in units:
		if u.team == TEAM_PLAYER and u.popple != null:
			u.popple.hp = maxi(1, u.hp)
			Game.award_popple_xp(u.popple, xp)
			u.popple.add_bond(3)
	Game.award_hero_xp(xp)
	if floor_first:
		bonus = Game.award_dojo_floor_xp(maxi(1, Progression.town_index(String(run.data.get("town", "")))), run.is_boss())
	if won and floor_result == "done" and not run.is_encounter():
		await _story_beat("post")  # v0.6 story: once per save, before the seal card, the dream and the return
	if won and not run.is_encounter():
		Game.save_game()  # the floor flag (and the badge) are saved the moment the floor is cleared
	_show_result_card(xp + bonus, petals, tea)


## v0.6 story: the story farm's dojo beat (TownBeats.play_dojo: once per save, calls back at once if seen). The
## talk box takes one tap / key per line and has its own SKIP (Esc on desktop); ?auto=1 skips it after a beat.
func _story_beat(which: String) -> void:
	var st := {"done": false}
	_story_on = true
	TownBeats.play_dojo(self, run.dojo_id, which, func() -> void: st["done"] = true)
	var t := 0.0
	while not st["done"]:
		await get_tree().process_frame
		t += get_process_delta_time()
		if Game.url_param("auto") == "1" and t > 1.4:  # the web smoke run only: a player on AUTO still reads it
			for c in get_children():
				if c is StoryTalk:
					(c as StoryTalk).skip()
	_story_on = false


func _show_result_card(xp: int, petals: int, tea: int) -> void:
	_logbg.visible = false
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
	var head := "Victory!" if won else "Defeated..."
	if won and floor_result == "done" and new_badge != "":
		head = "Seal earned!"
	var t := UITheme.label(head, UITheme.GOLD if won else Color("ffc8b8"), 3)
	t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(t)
	var sub := ""
	var lines: Dictionary = run.master().get("lines", {})
	if run.is_encounter():
		sub = "The hall is quiet again." if won else "You wake outside, shaken but whole."
	elif won and floor_result == "done":
		var post: Array = lines.get("win", [])
		sub = "%s: %s" % [run.master().get("name", "Master"), post[0] if not post.is_empty() else "Well fought."]
	elif won:
		sub = "%s cleared. Next: %s" % [stage.get("name", "Floor"), run.stages()[mini(run.floor_i + 1, run.stage_count() - 1)].get("name", "")]
	else:
		var lose: Array = lines.get("lose", [])
		sub = "%s: %s" % [run.master().get("name", "Master"), lose[0] if not lose.is_empty() else "Train and try again."]
	var sl := UITheme.label(sub, UITheme.PAPER)
	sl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	sl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	v.add_child(sl)
	var rw := "+%d XP to the team" % xp
	if petals > 0:
		rw += "   +%d petals" % petals
	if tea > 0:
		rw += "   +%d tea" % tea
	if won and floor_result == "done" and new_badge != "":
		rw += "   %s seal" % run.display_name()
	var xl := UITheme.label(rw, UITheme.XP)
	xl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(xl)
	var ups := Game.pending_levelups.duplicate()
	Game.pending_levelups.clear()
	if not ups.is_empty():
		var lu := UITheme.label("Level up!", UITheme.GOLD, 2)
		lu.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		v.add_child(lu)
	for e in ups.slice(0, 6):
		v.add_child(_levelup_row(e))
	if ups.size() > 6:
		v.add_child(UITheme.label("+%d more" % (ups.size() - 6), UITheme.MUTED))
	# the buttons: Next floor (default) / Rest outside, or Leave
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 8)
	v.add_child(row)
	if won and floor_result == "next":
		row.add_child(_card_button("NEXT FLOOR", func() -> void: _leave("next"), true))
		row.add_child(_card_button("REST OUTSIDE", func() -> void: _leave("rest")))
	else:
		row.add_child(_card_button("LEAVE", func() -> void: _leave("leave"), true))
	var any := UITheme.label(("Any key: next floor   Esc: rest" if won and floor_result == "next" else "Any key: leave") if not Game.wants_touch() else "", UITheme.MUTED)
	any.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	if any.text != "":
		v.add_child(any)
	_card.modulate.a = 0.0
	_card.scale = Vector2(0.96, 0.96)
	_card.pivot_offset = _card.custom_minimum_size / 2.0
	var tw := create_tween().set_parallel(true)
	tw.tween_property(_card, "modulate:a", 1.0, 0.2)
	tw.tween_property(_card, "scale", Vector2.ONE, 0.2).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	await get_tree().create_timer(0.5).timeout
	_card_wait = true
	if auto_play:
		await get_tree().create_timer(2.5).timeout
		_leave()


func _card_button(text: String, cb: Callable, primary := false) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(110, Layout.TARGET)
	b.focus_mode = Control.FOCUS_NONE
	var sb := UITheme.box(Color("6a3a2a") if primary else Color(UITheme.INK, 0.9), UITheme.GOLD if primary else UITheme.EDGE, 1, 3)
	b.add_theme_stylebox_override("normal", sb)
	b.add_theme_stylebox_override("hover", UITheme.box(Color("8a4a32") if primary else Color("2b2a55"), UITheme.GOLD, 1, 3))
	b.add_theme_stylebox_override("pressed", sb)
	b.add_theme_color_override("font_color", UITheme.GOLD if primary else UITheme.PAPER)
	b.pressed.connect(func() -> void:
		if _card_wait:
			cb.call())
	return b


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


## Leave the result card: "next" (heal 30%, the next floor), "rest" (back outside, floors stay cleared) or "leave".
func _leave(choice := "") -> void:
	if not _card_wait:
		return
	_card_wait = false
	if choice == "":
		choice = "next" if won and floor_result == "next" else "leave"
	if choice == "next":
		for u in units:
			if u.team == TEAM_PLAYER and u.popple != null:
				u.popple.hp = run.rest_between(u.hp, u.max_hp)
		if _hero:
			run.carried[-1] = run.rest_between(_hero.hp, _hero.max_hp)
		run.advance()
		Game.battle_pick = Game.battle_pick.duplicate()
		await _floor_transition()
		Game.goto_scene(Game.BATTLE_SCENE, false)
		return
	var mname := String(run.master().get("name", "The master"))
	if won and floor_result == "done":
		Game.battle_toast = "%s seal earned!" % run.display_name() if new_badge != "" else "%s: %s cleared." % [mname, run.display_name()]
	elif won:
		Game.battle_toast = "%s cleared. The next floor waits." % stage.get("name", "Floor")
	else:
		Game.battle_toast = "%s bows. Train and try again." % mname
	Game.dojo_run = null
	Game.end_battle(won)


## Floor to floor: the board sinks and fades, the next floor's title shows, then the scene reloads.
func _floor_transition() -> void:
	_card.visible = false
	for i in board.get_child_count():
		var n := board.get_child(i) as Node2D
		var tw := create_tween()
		tw.tween_interval(0.02 * i)
		tw.tween_property(n, "position:y", 24.0, 0.25).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_IN)
		tw.parallel().tween_property(n, "modulate:a", 0.0, 0.25)
	for u in units:
		create_tween().tween_property(u, "modulate:a", 0.0, 0.2)
	var nxt: Dictionary = run.stage()
	_show_title(run.display_name().to_upper() + "   " + run.floor_label().to_upper(), String(nxt.get("name", "")).to_upper(), 0.5)
	await get_tree().create_timer(0.55).timeout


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
	_refresh_contract_btn()
	var can_act := actions.any(func(a: Dictionary) -> bool: return a["ok"] and a["id"] != "end")
	if not can_act and move_cells.is_empty() and _open_guests().is_empty():
		_say("%s: nothing left to do" % current.display_name)
		mode = Mode.BUSY
		await get_tree().create_timer(0.25).timeout
		_end_player_turn()
		return
	if _hints.size() > 1 and not _open_guests().is_empty():
		_say(String(_hints[1]))  # the tutorial encounter's second hint: the CONTRACT button is showing
	elif board.lock_cell == Vector2i(-1, -1):
		_say("%s: AP %d  MP %d  pick an action or a blue cell" % [current.display_name, current.ap, current.mp])
	_panel.queue_redraw()


func _show_move_range() -> void:
	target_cells.clear()
	sight_cells.clear()
	move_cells.clear()
	move_cost.clear()
	board.path.clear()
	board.lock_cell = Vector2i(-1, -1)
	if current.mp > 0:
		move_cost = TacticsRules.reachable(map, current.cell, current.mp, _enemies_of(current), _allies_of(current), _move_opts(current))
		for c in move_cost:
			move_cells.append(c)
		var tackle := TacticsRules.tackle_cost(current.cell, _enemies_of(current), _move_opts(current).get("ignore_one", false))
		if move_cells.is_empty() and tackle > 0:
			board.lock_cell = current.cell
			_say("%s is tackled: leaving costs +%d MP" % [current.display_name, tackle])


func _clear_marks() -> void:
	board.lock_cell = Vector2i(-1, -1)
	move_cells.clear()
	target_cells.clear()
	sight_cells.clear()
	board.path.clear()
	_tip_text = ""
	_tip.queue_redraw()


func _cost_of(u: BattleUnit, a: Dictionary) -> int:
	match String(a["id"]):
		"attack":
			return TacticsRules.ap_cost("attack")
		"item":
			return TacticsRules.ap_cost("item")
		"end", "contract":
			return 0
		"skill":
			return TacticsRules.ap_cost("popple_skill")
	if a.has("skill"):
		return TacticsRules.ap_cost("hero_skill", (a["skill"] as SkillData).sp_cost)
	return TacticsRules.ap_cost("attack")


func _build_actions() -> void:
	actions.clear()
	var u := current
	actions.append({"id": "attack", "name": "Attack", "icon": "attack_slash" if u.attack_move.range_cells <= 1 else "attack_orb",
		"color": Elements.COLORS.get(u.attack_move.element, UITheme.PAPER), "move": u.attack_move, "target": "enemy", "cd": 0})
	if u.is_hero:
		for sd in u.skills:
			actions.append({"id": String(sd.id), "name": sd.display_name, "icon": sd.kind, "color": sd.icon_color, "move": Game.skill_move(sd, true),
				"skill": sd, "target": sd.battle_target, "cd": sd.battle_cd})
	elif u.skill_move != null:
		actions.append({"id": "skill", "name": u.skill_move.display_name, "icon": "bolt" if u.skill_move.range_cells > 1 else "dash_slash",
			"color": Elements.COLORS.get(u.skill_move.element, UITheme.PAPER), "move": u.skill_move, "target": "enemy", "cd": maxi(1, u.skill_move.cooldown)})
	actions.append({"id": "item", "name": "Item", "icon": "item", "color": Color("8fe08a"), "target": "ally_item", "cd": 0})
	actions.append({"id": "end", "name": "END", "icon": "wait", "color": UITheme.LANTERN, "target": "none", "cd": 0})
	var keyn := 1
	for a in actions:
		a["key"] = str(keyn) if a["id"] != "end" or keyn <= 6 else "E"
		keyn += 1
		a["ap"] = _cost_of(u, a)
		_eval_action(a)


func _eval_action(a: Dictionary) -> void:
	var u := current
	var cd := int(u.cds.get(a["id"], 0))
	a["ok"] = true
	a["note"] = ""
	if a["id"] == "end":
		return
	if cd > 0:
		a["ok"] = false
		a["note"] = "CD%d" % cd
	else:
		a["note"] = "%d" % int(a["ap"])
		if u.ap < int(a["ap"]):
			a["ok"] = false
			a["why"] = "needs %d AP (%d left)" % [int(a["ap"]), u.ap]
	if a["id"] == "item":
		a["note"] = "x%d" % Game.bag.count("tea")
		if Game.bag.count("tea") <= 0:
			a["ok"] = false
	if a["ok"] and _valid_targets(a).is_empty():
		a["ok"] = false
		a["why"] = "no target in range: move closer first" if u.mp > 0 else "no target in range"


## A move's reach with the phase overrides (move_effect "range_bonus").
func _range_of(mv: MoveData) -> int:
	return mv.range_cells + int(TacticsRules.move_effect(String(mv.id), move_overrides).get("range_bonus", 0))


## Cells a line-shaped move covers past its target ("line": n, or "shape": "line" + "length": n).
func _line_cells(eff: Dictionary, from: Vector2i, target: Vector2i) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	var n := int(eff.get("line", 0))
	if String(eff.get("shape", "")) == "line":
		n = maxi(n, int(eff.get("length", 3)))
	var d := target - from
	var dir := Vector2i(signi(d.x), 0) if absi(d.x) >= absi(d.y) else Vector2i(0, signi(d.y))
	for k in range(1, n):
		var c := target + dir * k
		if not map.in_bounds(c) or map.blocks_sight(c):
			break
		out.append(c)
	return out


func _arc(mv: MoveData, kind: String = "") -> bool:
	return kind == "ember_orb" or bool(TacticsRules.move_effect(String(mv.id), move_overrides).get("arc", false))


## Cells an action can be aimed at. Sets sight_cells to the in-range, out-of-sight cells (drawn hatched).
func _valid_targets(a: Dictionary, from: Vector2i = Vector2i(-99, -99)) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	var u := current
	var at := u.cell if from == Vector2i(-99, -99) else from
	sight_cells.clear()
	match String(a["target"]):
		"enemy":
			var mv: MoveData = a["move"]
			var arc := _arc(mv, _battle_kind(a))
			var aims := TacticsRules.aim_cells(map, at, mv.min_range, _range_of(mv), arc)
			for c in aims:
				var r: int = aims[c]
				var t := unit_at(c)
				var is_target := (t != null and _is_foe(u, t)) or map.terrain(c) == "P"
				if r == TacticsRules.Aim.OK and is_target:
					out.append(c)
				elif r == TacticsRules.Aim.SIGHT:
					sight_cells.append(c)
		"self":
			out.append(at)
		"allies":
			for t in _alive(u.team):
				out.append(t.cell)
		"empty_cell":
			var sd: SkillData = a["skill"]
			for c in BattleRules.cells_in_range(at, sd.range_max, map.size, 1):
				if unit_at(c) == null and map.walkable(c):
					out.append(c)
		"ally_item":
			for t in _alive(u.team):
				if Game.bag.can_use_on("tea", t.hp, t.max_hp):
					out.append(t.cell)
		"guest":
			for g in _open_guests():
				out.append(g.cell)
	return out


func _choose_action(i: int) -> void:
	if mode != Mode.IDLE and mode != Mode.TARGET:
		return
	if i < 0 or i >= actions.size():
		return
	var a: Dictionary = actions[i]
	if a["id"] == "end":
		_end_player_turn()
		return
	if not pending.is_empty() and pending["id"] == a["id"]:
		_cancel()  # tap the armed action again: back
		return
	if not a["ok"]:
		_say("%s: %s" % [a["name"], a.get("why", "can't be used now")])
		return
	pending = a
	mode = Mode.TARGET
	move_cells.clear()
	board.path.clear()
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
	_say("%s (%d AP): pick a target" % [a["name"], int(a["ap"])] if a["target"] != "self" else "%s: tap yourself to confirm" % a["name"])
	_panel.queue_redraw()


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
	_contract_btn.visible = false
	_panel.queue_redraw()
	_end_turn(current)


func _confirm(c: Vector2i) -> void:
	if mode == Mode.IDLE:
		if move_cells.has(c):
			await _move_current(c)
			return
		# quick attack: the first tap on an enemy Attack can reach arms Attack, the second confirms
		var t := unit_at(c)
		if t and _is_foe(current, t) and not actions.is_empty() and actions[0]["ok"] and _valid_targets(actions[0]).has(c):
			_choose_action(0)
			cursor = c
			_update_tip(c)
		return
	if mode != Mode.TARGET:
		return
	if not target_cells.has(c):
		_cancel()
		return
	var a := pending
	mode = Mode.BUSY
	_clear_marks()
	_contract_btn.visible = false
	_panel.queue_redraw()
	if a["id"] == "contract":
		var g := unit_at(c)
		pending = {}
		if g:
			await _try_contract(g)
		return
	await _execute(current, a, c)
	pending = {}
	_after_action()


func _move_current(c: Vector2i) -> void:
	var u := current
	mode = Mode.BUSY
	var cost := int(move_cost.get(c, 1))
	var p := TacticsRules.path(map, u.cell, c, u.mp, _enemies_of(u), _allies_of(u), _move_opts(u))
	_clear_marks()
	u.mp = maxi(0, u.mp - cost)
	await _walk(u, p)
	_after_action()


func _after_action() -> void:
	if _check_end():
		return
	if _pending_phase >= 0:
		var ph := _pending_phase
		_pending_phase = -1
		await _phase_break(ph)
	if current.hp <= 0:
		_end_player_turn()
		return
	if auto_play:
		# auto-battle was switched on while this action played: the AI finishes the turn (IDLE would ignore input)
		mode = Mode.BUSY
		_clear_marks()
		await _ai_turn(current)
		await _end_turn(current)
		return
	_begin_player_turn()


# ---------- input ----------

func _unhandled_input(event: InputEvent) -> void:
	if _story_on:
		return
	if _card_wait:
		var press: bool = (event is InputEventKey and event.pressed and not event.echo) or (event is InputEventMouseButton and event.pressed) or (event is InputEventJoypadButton and event.pressed)
		if press:
			get_viewport().set_input_as_handled()
			var back: bool = event.is_action_pressed(&"cancel") or (event is InputEventKey and event.physical_keycode == KEY_ESCAPE) or (event is InputEventJoypadButton and event.button_index == JOY_BUTTON_B)
			_leave("rest" if back and won and floor_result == "next" else "")
		return
	if event is InputEventKey and event.pressed and not event.echo and (event.physical_keycode == KEY_F2 or event.physical_keycode == KEY_TAB):
		_toggle_auto()
		return
	if mode != Mode.IDLE and mode != Mode.TARGET:
		return
	if current == null or current.team != TEAM_PLAYER or auto_play:
		return
	if event is InputEventJoypadButton and event.pressed:
		if (event.button_index == JOY_BUTTON_LEFT_SHOULDER or event.button_index == JOY_BUTTON_RIGHT_SHOULDER) and not actions.is_empty():
			var step := -1 if event.button_index == JOY_BUTTON_LEFT_SHOULDER else 1
			_strip_hover = posmod((_strip_hover if _strip_hover >= 0 else (0 if step > 0 else 1)) + step, actions.size())
			_panel.queue_redraw()
			get_viewport().set_input_as_handled()
			return
		if event.button_index == JOY_BUTTON_Y:
			_choose_action(_strip_hover if _strip_hover >= 0 else 0)
			get_viewport().set_input_as_handled()
			return
		if event.button_index == JOY_BUTTON_X:
			if _contract_btn.visible:
				_press_contract()
			else:
				_end_player_turn()
			get_viewport().set_input_as_handled()
			return
		if event.button_index == JOY_BUTTON_START:
			_end_player_turn()
			get_viewport().set_input_as_handled()
			return
	if event is InputEventKey and event.pressed and not event.echo:
		if event.physical_keycode == KEY_E:
			_end_player_turn()
			get_viewport().set_input_as_handled()
			return
		if event.physical_keycode == KEY_C and _contract_btn.visible:
			_press_contract()
			get_viewport().set_input_as_handled()
			return
	for i in 6:
		if (i < 5 and event.is_action_pressed(StringName("action_%d" % (i + 1)))) or (i == 5 and event is InputEventKey and event.pressed and not event.echo and event.physical_keycode == KEY_6):
			_choose_action(i)
			get_viewport().set_input_as_handled()
			return
	if event is InputEventMouseMotion:
		var c := _pick_at(event.position)
		hover_cell = c if in_grid(c) else Vector2i(-1, -1)
		if in_grid(c) and c != cursor:
			cursor = c
			_update_tip(c)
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
			_panel.queue_redraw()
		get_viewport().set_input_as_handled()
		return
	if event.is_action_pressed(&"confirm") or event.is_action_pressed(&"attack"):
		_confirm(cursor)
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed(&"cancel") or event.is_action_pressed(&"dodge") or (event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_RIGHT):
		_cancel()
		get_viewport().set_input_as_handled()
	elif event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		# touch arrives as an emulated mouse click too (emulate_mouse_from_touch): reading both counted one tap twice
		var c := _pick_at(event.position)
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
	var pressed: bool = event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT  # touch: emulated mouse
	if pressed and current and current.team == TEAM_PLAYER and not auto_play:
		for i in actions.size():
			if _strip_rect(i).has_point(event.position):
				_choose_action(i)
				return


func _toggle_auto() -> void:
	auto_play = not auto_play
	_say("Auto battle " + ("ON" if auto_play else "OFF"))
	_contract_btn.visible = false
	if auto_play and (mode == Mode.IDLE or mode == Mode.TARGET):
		mode = Mode.BUSY
		pending = {}
		_clear_marks()
		await _ai_turn(current)
		await _end_turn(current)


# ---------- preview (hover / cursor) ----------

func _flank(attacker: BattleUnit, target: BattleUnit) -> String:
	var dx := attacker.cell.x - target.cell.x
	if dx == 0:
		return "side"
	return "front" if signi(dx) == target.facing else "rear"


func _hit_chance(a: BattleUnit, t: BattleUnit) -> int:
	return TacticsRules.hit_chance(TacticsRules.manhattan(a.cell, t.cell), TacticsRules.height_diff(map, a.cell, t.cell), _flank(a, t) == "rear",
		-10 if a.statuses.has("lowhit") else 0)


func _dmg_opts(a: BattleUnit, t: BattleUnit, mv: MoveData, mult := 1.0) -> Dictionary:
	return {"flank": _flank(a, t), "height_diff": TacticsRules.height_diff(map, a.cell, t.cell),
		"terrain": TacticsRules.terrain_mult(map, t.cell, a.cell, mv.element, mv.range_cells > 1, a.types),
		"power_scale": _power_scale(a) * mult, "bond_tier": a.popple.bond_tier() if a.popple else 1}


func _preview(a: BattleUnit, t: BattleUnit, mv: MoveData) -> Dictionary:
	var res := Damage.compute(mv, a.stats, a.level, t.stats, t.types, _dmg_opts(a, t, mv), null)
	var dmg := res.amount
	if t.guard:
		dmg = int(dmg * 0.5)
	if t.brace:
		dmg = int(dmg * TacticsRules.num("turn", "brace_mult", 0.75))
	return {"dmg": dmg, "pct": int(round(100.0 * dmg / maxf(1, t.hp))), "hit": _hit_chance(a, t), "flank": _flank(a, t), "type": res.type_mult,
		"dh": TacticsRules.height_diff(map, a.cell, t.cell)}


func _update_tip(c: Vector2i) -> void:
	_tip_text = ""
	board.path.clear()
	var anchor := Vector2.ZERO
	if mode == Mode.TARGET and not pending.is_empty() and target_cells.has(c) and pending["target"] == "enemy":
		var t := unit_at(c)
		if t:
			var p := _preview(current, t, pending["move"])
			var extra := ""
			if p["dh"] > 0:
				extra += "  HIGH +%d%%" % int(round((TacticsRules.height_mult(p["dh"]) - 1.0) * 100.0))
			elif p["dh"] < 0:
				extra += "  LOW %d%%" % int(round((TacticsRules.height_mult(p["dh"]) - 1.0) * 100.0))
			extra += {"front": "", "side": "  FLANK", "rear": "  REAR"}[p["flank"]]
			if p["type"] > 1.01:
				extra += "  SUPER!"
			elif p["type"] < 0.99:
				extra += "  WEAK"
			var l2 := "DMG %d%%  HIT %d%%" % [mini(100, p["pct"]), p["hit"]]
			_tip_text = "%s\n%s%s" % [t.display_name, l2, ("\n" + extra.strip_edges()) if extra != "" else ""]
			if t.kind == "wild" and BattleContract.is_open(t.window):
				_tip_text += "\nCONTRACT OPEN: do not KO!"
			anchor = t.position + Vector2(-20, -t.height_px - 40)
		elif map.terrain(c) == "P":
			_tip_text = "Frozen pillar\nFire breaks it at once"
			anchor = cell_pos(c) + Vector2(-20, -40)
	elif mode == Mode.IDLE and move_cells.has(c):
		board.path = TacticsRules.path(map, current.cell, c, current.mp, _enemies_of(current), _allies_of(current), _move_opts(current))
		var code := map.terrain(c)
		var note := ""
		if "eVt".contains(code) or glyphs.has(c):
			note = "\n! " + String(TacticsRules.section("terrain_names").get(code, "")) if not glyphs.has(c) else "\n! %s glyph" % String(glyphs[c]["kind"]).capitalize()
		_tip_text = "MOVE  h%d\nMP %d of %d%s" % [map.height(c), int(move_cost.get(c, 0)), current.mp, note]
		anchor = cell_pos(c) + Vector2(-20, -44)
	elif mode == Mode.IDLE and in_grid(c) and unit_at(c) and current and _is_foe(current, unit_at(c)) and not actions.is_empty() and actions[0]["ok"] and _valid_targets(actions[0]).has(c):
		_tip_text = "%s\nTAP AGAIN: ATTACK" % unit_at(c).display_name if Game.wants_touch() else "%s\nCLICK: ATTACK" % unit_at(c).display_name
		anchor = unit_at(c).position + Vector2(-20, -unit_at(c).height_px - 30)
	if _tip_text != "":
		var sp := get_viewport().get_canvas_transform() * anchor
		var vs := Layout.size()
		var lim := Vector2(vs.x - 130, _panel.position.y - 44) if Layout.is_portrait() else Vector2(PANEL_X - 130, 220)
		_tip.position = sp.round().clamp(Vector2(2, 52), lim)
	_tip.queue_redraw()


# ---------- actions ----------

## Cell by cell along the path; a hop arc on height changes; a slide is one straight glide. The ground acts on
## every cell entered (embers, thorns, glyphs, traps); a trap that roots or a fall that KOs stops the walk.
func _walk(u: BattleUnit, steps: Array[Vector2i]) -> void:
	for step in steps:
		if u.hp <= 0:
			break
		var from_c := u.cell
		var dist := TacticsRules.manhattan(from_c, step)
		var dirv := Vector2(step - from_c).sign()
		if dirv.x != 0:
			u.facing = 1 if dirv.x > 0 else -1
		var dh := map.height(step) - map.height(from_c)
		var sliding := dist > 1 or map.terrain(step) == "i"
		if not sliding:
			u.play_walk(dirv)
		u.z_index = board.unit_z(Vector2i(0, maxi(from_c.y, step.y)))
		var a := u.position
		var b := cell_pos(step)
		var hop := 0.0 if sliding else (1.5 if dh == 0 else 5.0 + 3.0 * absi(dh))
		var dur := STEP_TIME * (1.0 if not sliding else maxf(1.0, dist * 0.8)) * (1.25 if dh != 0 else 1.0)
		var tw := create_tween()
		tw.tween_method(func(k: float) -> void:
			u.position = a.lerp(b, k) + Vector2(0, -sin(k * PI) * hop), 0.0, 1.0, dur)
		await tw.finished
		u.cell = step
		u.z_index = board.unit_z(step)
		if dh < 0 or sliding:
			FX.dust_puff(_fx_root, b)
		var res := TacticsRules.on_enter(map, step, glyphs.get(step, {}), u.types, u.team)
		var ph := _apply_cell_effects(u, res)
		if res["consume"]:
			glyphs.erase(step)
		if ph >= 0:
			_pending_phase = ph
		if u.statuses.has("root") or u.statuses.has("frozen"):
			u.mp = 0
			break
	u.facing = 1 if u.team == TEAM_PLAYER else -1
	if u.hp > 0:
		u.play_idle()


## Ground / glyph results on a unit (statuses, % damage, % heal). Returns a phase index fired (or -1).
func _apply_cell_effects(u: BattleUnit, res: Dictionary) -> int:
	var phase := -1
	for st in res["status"]:
		if st == "shock" and map.terrain(u.cell) == "u":
			continue
		TacticsRules.apply_status(u.statuses, st, int(res["status"][st]), u.kind == "boss")
		_pop(u.position + Vector2(0, -u.height_px - 12), st.to_upper(), BattleUnit.STATUS_COLORS.get(st, Color.WHITE))
	if float(res["dmg"]) > 0.0:
		phase = _pct_damage(u, float(res["dmg"]), Color("c8a878"))
	if float(res["heal"]) > 0.0 and u.hp > 0 and u.hp < u.max_hp:
		var n := maxi(1, int(round(u.max_hp * float(res["heal"]))))
		u.heal(n)
		FX.damage_number(_fx_root, u.global_position + Vector2(0, -u.height_px - 6), n, UITheme.HP)
	u.refresh_bar()
	return phase


func _pct_damage(u: BattleUnit, pct: float, col: Color) -> int:
	return _deal(u, maxi(1, int(round(u.max_hp * pct))), col)


## Every HP loss goes through here: the boss phase guard (a hit stops at the line), the number, wild windows.
## Returns the index of a phase that this damage fired (the caller plays the phase beat), or -1.
func _deal(u: BattleUnit, amount: int, col: Color, crit := false) -> int:
	if u.hp <= 0:
		return -1
	var phase := -1
	if u == boss and not phases.is_empty():
		var pc := TacticsRules.phase_crossed(u.hp, u.hp - amount, u.max_hp, phases, fired)
		if int(pc["phase"]) >= 0:
			phase = int(pc["phase"])
			fired.append(phase)
			amount = u.hp - int(pc["hp"])
	u.hit(maxi(0, amount))
	FX.damage_number(_fx_root, u.global_position + Vector2(0, -u.height_px * 0.6 - 8), amount, col, crit)
	if u.kind == "wild" and u.hp > 0:
		Game.knowledge.fight(String(u.species_id), u.uid, Game.knowledge_mult())
		if BattleContract.should_open(u.window, float(u.hp) / u.max_hp):
			BattleContract.open(u.window)
			if current and current.is_hero:
				u.window["skip_tick"] = true
			_say("%s is weakened! The light answers: CONTRACT now (%d turns)." % [u.display_name, int(u.window["turns"])])
			SkillFX.spawn(_fx_root, "ring", u.global_position, {"life": 0.8, "r0": 4.0, "r1": 26.0, "color": Color("ffe2a8")})
			_refresh_contract_btn()
	return phase


func _flank_power(a: BattleUnit) -> float:
	return _power_scale(a)


func _power_scale(a: BattleUnit) -> float:
	return (1.3 if a.buff_turns > 0 else 1.0) * a.power_mult


func _execute(u: BattleUnit, a: Dictionary, c: Vector2i) -> void:
	u.ap = maxi(0, u.ap - int(a.get("ap", _cost_of(u, a))))
	if int(a.get("cd", 0)) > 0:
		u.cds[a["id"]] = int(a["cd"])
	if u.is_hero and a.has("skill"):
		Game.on_skill_used(a["skill"])
	var t := unit_at(c)
	var kind: String = _battle_kind(a)
	match String(a["target"]):
		"enemy":
			if t == null and map.terrain(c) == "P":
				await _hit_pillar(u, c, a["move"])
			elif t:
				await _perform(u, t, a["move"], kind)
		"self":
			if kind == "focus":
				u.focus = true
			else:
				u.guard = true
			u.refresh_bar()
			u.play_attack(Vector2(u.facing, 0))
			SkillFX.spawn(_fx_root, "ring", u.global_position, {"life": 0.5, "r0": 6.0, "r1": 20.0, "color": a["color"]})
			_say("%s: %s! %s" % [u.display_name, a["name"], "Next hit is a sure critical" if kind == "focus" else "(half damage + counter)"])
			await get_tree().create_timer(0.3).timeout
		"allies":
			var eff: String = a["skill"].battle_effect if a.has("skill") else "buff"
			_say("%s: %s!" % [u.display_name, a["name"]])
			SkillFX.spawn(_fx_root, "banner", u.global_position, {"life": 1.0, "color": a["color"]})
			for ally in _alive(u.team):
				match eff:
					"heal":
						var n := int(round(ally.max_hp * a["skill"].battle_power / 100.0))
						ally.heal(n)
						if ally.popple:
							ally.popple.hp = ally.hp
						FX.damage_number(_fx_root, ally.global_position + Vector2(0, -ally.height_px - 6), n, UITheme.HP)
					"guard_all":
						ally.guard = true
					_:
						ally.buff_turns = 2
				ally.refresh_bar()
				SkillFX.spawn(_fx_root, "ring", ally.global_position, {"life": 0.5, "r0": 4.0, "r1": 16.0, "color": a["color"]})
			await get_tree().create_timer(0.4).timeout
		"empty_cell":
			_say("%s: %s" % [u.display_name, a["name"]])
			SkillFX.spawn(_fx_root, "mist", u.global_position, {"life": 0.5, "color": a["color"]})
			var tw := create_tween()
			tw.tween_property(u, "modulate:a", 0.0, 0.1)
			await tw.finished
			u.cell = c
			u.position = cell_pos(c)
			u.z_index = board.unit_z(c)
			SkillFX.spawn(_fx_root, "mist", u.global_position, {"life": 0.5, "color": a["color"]})
			create_tween().tween_property(u, "modulate:a", 1.0, 0.15)
			var res := TacticsRules.on_enter(map, c, glyphs.get(c, {}), u.types, u.team)
			var ph := _apply_cell_effects(u, res)
			if res["consume"]:
				glyphs.erase(c)
			if ph >= 0:
				_pending_phase = ph
			await get_tree().create_timer(0.2).timeout
		"ally_item":
			var n := Game.bag.use("tea", t.hp, t.max_hp)
			t.heal(n)
			if t.popple:
				t.popple.hp = t.hp
			FX.damage_number(_fx_root, t.global_position + Vector2(0, -t.height_px - 6), n, UITheme.HP)
			SkillFX.spawn(_fx_root, "ring", t.global_position, {"life": 0.5, "r0": 4.0, "r1": 16.0, "color": UITheme.HP})
			_say("%s drinks Healing Tea: +%d HP" % [t.display_name, n])
			await get_tree().create_timer(0.35).timeout
	_panel.queue_redraw()


func _battle_kind(a: Dictionary) -> String:
	if not a.has("skill"):
		return ""
	var sd: SkillData = a["skill"]
	return sd.battle_fx if sd.battle_fx != "" else sd.kind


## Attack presentation: melee lunges in and back, ranged recoils and shoots; then the hit(s) and effects.
func _perform(a: BattleUnit, t: BattleUnit, mv: MoveData, kind: String = "") -> void:
	var dir := Vector2(t.cell - a.cell)
	a.facing = 1 if t.cell.x >= a.cell.x else -1
	var dur := a.play_attack(dir if a.is_hero else Vector2.ZERO)
	_say("%s used %s!" % [a.display_name, mv.display_name])
	_focus(t, 0.3)
	_last_attacker = a
	var back := a.position
	var ranged := mv.range_cells > 1 and TacticsRules.manhattan(a.cell, t.cell) > 1
	if not ranged:
		# lunge: 40% of the way (a full dash for dash_slash), then the hit, then back
		var reach := 0.75 if kind == "dash_slash" else 0.4
		a.z_index = maxi(a.z_index, t.z_index) + 1
		var tw := create_tween()
		tw.tween_property(a, "position", back.lerp(t.position, reach), 0.08).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		await tw.finished
		if kind == "dash_slash":
			SkillFX.spawn(_fx_root, "crescent", t.global_position + Vector2(0, -t.height_px * 0.6), {"dir": Vector2(a.facing, -0.4), "life": 0.3, "r0": 10.0, "r1": 20.0, "color": Color("ffd27a")})
		await _strike(a, t, mv, kind)
		var tw2 := create_tween()
		tw2.tween_property(a, "position", back, 0.12).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN_OUT)
		await tw2.finished
		a.z_index = board.unit_z(a.cell)
	else:
		var tw3 := create_tween()
		tw3.tween_property(a, "position", back - Vector2(a.facing * 2.0, 0), 0.05)
		tw3.tween_property(a, "position", back, 0.08)
		await get_tree().create_timer(minf(0.12, dur * 0.3)).timeout
		await _shoot(a, t, mv, kind)
		await _strike(a, t, mv, kind)
	if kind == "ember_orb" or kind == "spin_slash":
		for o in units.duplicate():
			if o != t and o.hp > 0 and _is_foe(a, o) and TacticsRules.manhattan(o.cell, (t.cell if kind == "ember_orb" else a.cell)) == 1:
				await _strike(a, o, mv, kind, 0.5 if kind == "ember_orb" else 1.0)
	var eff := TacticsRules.move_effect(String(mv.id), move_overrides)
	for lc in _line_cells(eff, a.cell, t.cell):
		var lo := unit_at(lc)
		if lo and lo.hp > 0 and _is_foe(a, lo):
			await _strike(a, lo, mv, kind)
		elif String(eff.get("glyph", "")) != "" and map.walkable(lc):
			_place_glyph(lc, String(eff["glyph"]), a.team)
	if int(eff.get("splash", 0)) > 0:
		for o in units.duplicate():
			if o != t and o.hp > 0 and _is_foe(a, o) and TacticsRules.manhattan(o.cell, a.cell) == 1:
				_add_status(o, String(eff.get("status", "burn")))
	if kind == "bind" and t.hp > 0:
		_add_status(t, "root")
		SkillFX.spawn(_fx_root, "root", t.global_position, {"life": 1.2, "r1": 10.0, "color": Color("b89cff"), "add": false})
		_say("%s is bound by ink!" % t.display_name)
	await get_tree().create_timer(0.14).timeout
	a.facing = 1 if a.team == TEAM_PLAYER else -1
	if a.hp > 0:
		a.play_idle()
	_panel.queue_redraw()


func _add_status(u: BattleUnit, st: String) -> void:
	if u.hp <= 0 or st == "":
		return
	if st == "shock" and map.terrain(u.cell) == "u":
		return
	TacticsRules.apply_status(u.statuses, st, -1, u.kind == "boss")
	_pop(u.position + Vector2(0, -u.height_px - 12), st.to_upper(), BattleUnit.STATUS_COLORS.get(st, Color.WHITE))
	u.refresh_bar()


## One hit (or miss): height, terrain, Brace, the phase guard, the recoil, then the move's effects.
func _strike(a: BattleUnit, t: BattleUnit, mv: MoveData, kind: String = "", mult: float = 1.0, chained := false) -> void:
	if t.hp <= 0:
		return
	var top := t.global_position + Vector2(0, -t.height_px * 0.6)
	if not chained and rng.randi_range(1, 100) > _hit_chance(a, t):
		_pop(top + Vector2(0, -8), "MISS", UITheme.MUTED)
		var dodge := create_tween()
		dodge.tween_property(t, "position:x", t.position.x - signf(a.position.x - t.position.x) * 5.0, 0.07)
		dodge.tween_property(t, "position:x", cell_pos(t.cell).x, 0.1)
		return
	var opts := _dmg_opts(a, t, mv, mult)
	opts["force_crit"] = a.focus and not chained
	var res := Damage.compute(mv, a.stats, a.level, t.stats, t.types, opts, rng)
	a.focus = false
	var eff := TacticsRules.move_effect(String(mv.id), move_overrides)
	var amount := res.amount
	if t.guard and not eff.get("guard_break", false):
		amount = maxi(1, int(amount * 0.5))
	if t.brace:
		amount = maxi(1, int(amount * TacticsRules.num("turn", "brace_mult", 0.75)))
	if t.statuses.has("frozen") and mv.element == Elements.Type.FIRE:
		t.statuses.erase("frozen")
	var col: Color = Elements.COLORS.get(mv.element, Color("fff0b0"))
	if res.type_mult > 1.01:
		col = Color("ffe36a")
	elif res.type_mult < 0.99:
		col = Color("b6b0a3")
	_last_attacker = a
	var phase := _deal(t, amount, col, res.crit)
	if a.team == TEAM_PLAYER and a.popple != null:
		Game.on_popple_hit(a.popple)
	# recoil: a short knockback slide away from the attacker
	var away := (t.position - a.position).normalized() * (4.0 if not res.crit else 7.0)
	var home := cell_pos(t.cell)
	var kb := create_tween()
	kb.tween_property(t, "position", home + away, 0.05).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	kb.tween_property(t, "position", home, 0.12)
	FX.hit_sparks(_fx_root, top, _spark_kind(mv.element))
	_lights.hit(top, mv.element, res.crit)  # v0.6 lighting
	if res.type_mult > 1.01:
		_say("%s used %s! It's super effective!" % [a.display_name, mv.display_name])
	elif TacticsRules.height_diff(map, a.cell, t.cell) > 0 and not chained:
		_say("%s used %s from the high ground!" % [a.display_name, mv.display_name])
	await _hit_stop(CombatTuning.feel("battle_hit_stop", "crit" if res.crit else "normal", 0.07))
	# effects
	if t.hp > 0:
		_add_status(t, String(eff.get("status", "")))
		if int(eff.get("push", 0)) > 0 and not _unpushable(t):
			await _push(t, Vector2i(signi(t.cell.x - a.cell.x), signi(t.cell.y - a.cell.y)) if (t.cell.x == a.cell.x or t.cell.y == a.cell.y) else Vector2i(signi(t.cell.x - a.cell.x), 0))
	if String(eff.get("glyph", "")) != "":
		_place_glyph(t.cell, String(eff["glyph"]), a.team)
	var self_st := String(eff.get("self_status", ""))
	if self_st == "brace":
		a.brace = true
	elif self_st != "":
		a.statuses[self_st] = 2
	if float(eff.get("self_heal", 0.0)) > 0.0:
		a.heal(int(round(a.max_hp * float(eff["self_heal"]))))
	a.refresh_bar()
	# spiky (Spark Burr): melee attackers get Shock
	if t.statuses.has("spiky") and TacticsRules.manhattan(a.cell, t.cell) == 1:
		_add_status(a, "shock")
	# lightning on a plate chains to the rest of the plate group at 50%
	if (mv.element == Elements.Type.LIGHTNING or eff.get("chain_plates", false)) and not chained and map.terrain(t.cell) == "c":
		for c in TacticsRules.chain_cells(map, t.cell):
			var o := unit_at(c)
			if o and o != a and o.hp > 0:
				SkillFX.spawn(_fx_root, "ink_chain", t.global_position + Vector2(0, -6), {"life": 0.3, "to": o.global_position - t.global_position, "color": Color("ffe36a"), "add": true})
				await _strike(a, o, mv, kind, TacticsRules.num("terrain_fx", "chain", 0.5), true)
	if t.guard and t.hp > 0 and TacticsRules.manhattan(a.cell, t.cell) == 1 and not chained:
		var counter := Damage.compute(t.attack_move, t.stats, t.level, a.stats, a.types, {"power_scale": 0.5}, null)
		await get_tree().create_timer(0.1).timeout
		t.play_attack(Vector2(a.cell - t.cell))
		_say("%s counters!" % t.display_name)
		var ph2 := _deal(a, counter.amount, Color("8ad4ff"))
		if ph2 >= 0 and phase < 0:
			phase = ph2
	if phase >= 0:
		await _phase_break(phase)


func _unpushable(u: BattleUnit) -> bool:
	if u.kind == "boss" and u.leash:
		return true
	for mv in [u.attack_move, u.skill_move]:
		if mv and TacticsRules.move_effect(String(mv.id)).get("unpushable", false):
			return true
	return false


func _push(u: BattleUnit, dir: Vector2i) -> void:
	if dir == Vector2i.ZERO:
		return
	var r := TacticsRules.push(map, u.cell, dir, occupied(u))
	var to: Vector2i = r["to"]
	var moved := to != u.cell
	if moved:
		var a := u.position
		var b := cell_pos(to)
		u.z_index = board.unit_z(Vector2i(0, maxi(u.cell.y, to.y)))
		var tw := create_tween()
		tw.tween_property(u, "position", b, 0.14).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		await tw.finished
		u.cell = to
		u.z_index = board.unit_z(to)
		FX.dust_puff(_fx_root, b)
	else:
		var bump := create_tween()
		bump.tween_property(u, "position", u.position + Vector2(dir) * 4.0, 0.05)
		bump.tween_property(u, "position", cell_pos(u.cell), 0.08)
	if float(r["pct"]) > 0.0:
		_say("%s %s!" % [u.display_name, {"fall": "falls", "wall": "slams into the wall", "gap": "nearly falls in", "lava": "touches the lava"}.get(r["kind"], "is pushed")])
		var ph := _pct_damage(u, float(r["pct"]), Color("ffffff"))
		if ph >= 0:
			_pending_phase = ph
	if u.hp > 0 and moved:
		var res := TacticsRules.on_enter(map, u.cell, glyphs.get(u.cell, {}), u.types, u.team)
		_apply_cell_effects(u, res)
		if res["consume"]:
			glyphs.erase(u.cell)


func _hit_pillar(a: BattleUnit, c: Vector2i, mv: MoveData) -> void:
	a.play_attack(Vector2(c - a.cell))
	var p := cell_pos(c) + Vector2(0, -18)
	if mv.range_cells > 1:
		var dot := Node2D.new()
		dot.draw.connect(func() -> void: dot.draw_circle(Vector2.ZERO, 3.0, Elements.COLORS.get(mv.element, Color.WHITE)))
		_fx_root.add_child(dot)
		dot.position = a.global_position + Vector2(0, -a.height_px * 0.5)
		var tw := create_tween()
		tw.tween_property(dot, "position", p, 0.18)
		await tw.finished
		dot.queue_free()
	FX.hit_sparks(_fx_root, p, "water")
	if TacticsRules.pillar_hit(map, c, mv.element == Elements.Type.FIRE):
		_say("The frozen pillar shatters!")
		SkillFX.spawn(_fx_root, "burst", p, {"life": 0.4, "r0": 4.0, "r1": 24.0, "color": Color("bfe8ff")})
		for d in TacticsMap.DIRS:
			var o := unit_at(c + d)
			if o:
				_add_status(o, "chill")
		board.redraw_ground()
	else:
		_say("The frozen pillar cracks.")
	await _hit_stop(0.05)


func _place_glyph(c: Vector2i, kind: String, team: int) -> void:
	if not map.in_bounds(c):
		return
	glyphs[c] = {"kind": kind, "turns": TacticsRules.glyph_turns(kind), "team": team}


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
	if Engine.time_scale > 0.5:
		_time_scale = Engine.time_scale  # the pace to come back to (1.0; a test run may fast-forward)
	Engine.time_scale = CombatTuning.feel("hit_stop", "time_scale", 0.05)
	var px := CombatTuning.feel("battle_hit_stop", "shake_px", 2.0)
	var shake := create_tween()
	shake.tween_property(_cam, "offset", Vector2(px, 0), 0.02)
	shake.tween_property(_cam, "offset", Vector2(-px, px * 0.5), 0.02)
	shake.tween_property(_cam, "offset", Vector2.ZERO, 0.02)
	await get_tree().create_timer(sec, true, false, true).timeout
	Engine.time_scale = _time_scale


func _pop(pos: Vector2, text: String, col: Color) -> void:
	var l := UITheme.label(text, col)
	l.position = pos + Vector2(-12, -6)
	l.z_index = 60
	_fx_root.add_child(l)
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
	_fx_root.add_child(dot)
	_lights.follow(dot, mv.element)  # v0.6 lighting: the shot carries its own light
	var from := a.global_position + Vector2(a.facing * 8, -a.height_px * 0.55)
	var to := t.global_position + Vector2(0, -t.height_px * 0.55)
	dot.position = from
	var arc := 26.0 if big or _arc(mv, kind) else 8.0 + 4.0 * maxi(0, TacticsRules.height_diff(map, a.cell, t.cell))
	var tw := create_tween()
	tw.tween_method(func(u: float) -> void:
		dot.position = from.lerp(to, u) + Vector2(0, -sin(u * PI) * arc), 0.0, 1.0, 0.24 if big else 0.18)
	await tw.finished
	dot.queue_free()
	if kind == "ember_orb":
		SkillFX.spawn(_fx_root, "burst", to, {"life": 0.4, "r0": 4.0, "r1": 22.0, "color": Color("ff8a3a")})
	elif kind == "bind":
		SkillFX.spawn(_fx_root, "ink_chain", from, {"life": 0.4, "to": to - from, "color": Color("b89cff"), "add": false})


func _on_unit_died(u: BattleUnit) -> void:
	if u.kind == "wild":
		_say("%s flees the hall!" % u.display_name)
	else:
		_say("%s is out of the fight!" % u.display_name)
	if u.team != TEAM_PLAYER:
		var xp := Stats.xp_for_ko(u.level, true)
		if u.kind == "summon":
			xp = int(xp / 2.0)
		_ko_xp += xp
		if _last_attacker and _last_attacker.popple != null and _last_attacker.team == TEAM_PLAYER:
			Game.add_resonance(PoppleAffinity.primary_element(_last_attacker.popple.species), Game.RES["battle_ko"], "battle KO")
	# the "or partner_down" phase trigger
	var marked := units.any(func(o: BattleUnit) -> bool: return o.get_meta(&"partner", false))
	if boss and boss.hp > 0 and u.team == TEAM_ENEMY and u != boss and (u.get_meta(&"partner", false) if marked else u.kind == "popple") and _pending_phase < 0:
		for i in phases.size():
			if not fired.has(i):
				if String(phases[i].get("or", "")) == "partner_down":
					fired.append(i)
					_pending_phase = i
				break
	_turn_bar.queue_redraw()


# ---------- rounds: arrivals, hazards ----------

func _appear(def: Dictionary) -> void:
	var u := _spawn_def(def)
	if u == null:
		return
	_init_budget(u)
	u.modulate.a = 0.0
	u.position.y -= 18.0
	var tw := create_tween().set_parallel(true)
	tw.tween_property(u, "modulate:a", 1.0, 0.18)
	tw.tween_property(u, "position:y", cell_pos(u.cell).y, 0.22).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	FX.dust_puff(_fx_root, cell_pos(u.cell))
	if u.kind == "wild":
		_say("%s runs in, frightened! Weaken it, don't KO it, and the light may answer." % u.display_name)
	else:
		_say("%s joins the fight!" % u.display_name)
	await get_tree().create_timer(0.3).timeout


## Cells a hazard hits on round `at_round`. Rods with "alternate" take turns: the 1st, 3rd, ... charge fires the
## rods in the back half of the map, the 2nd, 4th, ... the rods in the front half.
func _hazard_cells(code: String, at_round: int = -1) -> Array[Vector2i]:
	if code == "R":
		var out: Array[Vector2i] = []
		var h: Dictionary = hazards.get("R", {})
		var rods := map.cells_with("R")
		if h.get("alternate", false) and at_round >= 0:
			var n := (at_round - int(h["first"])) / maxi(1, int(h["every"]))
			var top := rods.filter(func(c: Vector2i) -> bool: return c.y * 2 < map.size.y)
			var bottom := rods.filter(func(c: Vector2i) -> bool: return c.y * 2 >= map.size.y)
			if not top.is_empty() and not bottom.is_empty():
				# a rod that takes turns only reaches the plates on its own half of the floor, so a ring of plates
				# joined to both rods (the Charging Floor) still alternates back half / front half
				var back := n % 2 == 0
				for rod in (top if back else bottom):
					for p in map.rod_plates(rod):
						if (p.y * 2 < map.size.y) == back and not out.has(p):
							out.append(p)
				return out
		for rod in rods:
			for p in map.rod_plates(rod):
				if not out.has(p):
					out.append(p)
		return out
	return map.cells_with(code)


func _update_warnings() -> void:
	var w: Array[Vector2i] = []
	for code in hazards:
		var h: Dictionary = hazards[code]
		if TacticsRules.hazard_state(round_no + 1, int(h["every"]), int(h["first"])) == "erupt":
			w.append_array(_hazard_cells(code, round_no + 1))
	board.warn_cells = w


func _hazards_fire() -> void:
	for code in hazards:
		var h: Dictionary = hazards[code]
		if TacticsRules.hazard_state(round_no, int(h["every"]), int(h["first"])) != "erupt":
			continue
		var fx := TacticsRules.section("terrain_fx")
		if code == "V":
			_say("The vents erupt!")
			for v in map.cells_with("V"):
				SkillFX.spawn(_fx_root, "burst", cell_pos(v) + Vector2(0, -6), {"life": 0.45, "r0": 4.0, "r1": 20.0, "color": Color("ff8a3a")})
				_lights.burst(cell_pos(v), &"fire", 1.4)
				var o := unit_at(v)
				if o:
					var ph := _pct_damage(o, float(fx.get("vent", {}).get("dmg", 0.12)), Color("ff8a3a"))
					if ph >= 0:
						await _phase_break(ph)
				for d in TacticsMap.DIRS:
					var n := unit_at(v + d)
					if n and not n.types.has(Elements.Type.FIRE):
						_add_status(n, "burn")
		elif code == "R":
			_say("The storm rods charge the plates!")
			_lights.rod_discharge(_hazard_cells("R", round_no).map(func(c: Vector2i) -> Vector2: return cell_pos(c)))
			for c in _hazard_cells("R", round_no):
				SkillFX.spawn(_fx_root, "ring", cell_pos(c), {"life": 0.35, "r0": 3.0, "r1": 12.0, "color": Color("ffe36a")})
				var o := unit_at(c)
				if o and not o.types.has(Elements.Type.EARTH):
					var ph2 := _pct_damage(o, float(fx.get("rod", {}).get("dmg", 0.10)), Color("ffe36a"))
					_add_status(o, "shock")
					if ph2 >= 0:
						await _phase_break(ph2)
		elif code == "S":
			_say("The rootstones rise!")
			await _run_event({"type": "raise", "terrain": "S", "by": 1})
		await _hit_stop(0.05)
		await get_tree().create_timer(0.25).timeout


# ---------- boss phases ----------

## The phase-change beat (a brief zoom on the boss, a flash, the banner), then the phase events.
func _phase_break(i: int) -> void:
	if i < 0 or i >= phases.size():
		return
	var ph: Dictionary = phases[i]
	var prev_mode := mode
	mode = Mode.BUSY if mode != Mode.DONE else mode
	if boss and boss.hp > 0:
		boss.statuses.clear()
		boss.leash = false
		boss.refresh_bar()
		_ease_cam(boss.position + Vector2(0, -boss.height_px * 0.5), 1.18, 0.15)
	_screen_flash(0.6, 0.3)
	_lights.phase_beat(boss.position if boss else board.center())
	_show_title("PHASE %d" % (i + 2), String(ph.get("name", "")).to_upper(), 0.45)
	_say(String(ph.get("say", "")))
	await get_tree().create_timer(0.3).timeout
	for ev in ph.get("events", []):
		await _run_event(ev)
	for def in waiting.duplicate():
		if int(def.get("appears", {}).get("phase", -1)) == i + 2:
			waiting.erase(def)
			await _appear(def)
	board.redraw_ground()
	_update_warnings()
	await get_tree().create_timer(0.15).timeout
	_ease_cam(_cam_base, 1.0, 0.3)
	if mode != Mode.DONE:
		mode = prev_mode if prev_mode != Mode.IDLE and prev_mode != Mode.TARGET else Mode.BUSY
	_check_end()


func _cells(list: Array) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	for v in list:
		if v is Array and v.size() >= 2:
			out.append(Vector2i(int(v[0]), int(v[1])))
	return out


func _run_event(ev: Dictionary) -> void:
	match String(ev.get("type", "")):
		"set_terrain":
			for c in _cells(ev.get("cells", [])):
				map.set_terrain(c, String(ev.get("to", ".")))
				SkillFX.spawn(_fx_root, "burst", cell_pos(c), {"life": 0.35, "r0": 2.0, "r1": 12.0, "color": BattleBoard.TERRAIN_TOP.get(String(ev.get("to", ".")), Color.WHITE)})
			board.redraw_ground()
		"raise":
			var cells := _cells(ev.get("cells", []))
			if ev.has("terrain"):
				cells.append_array(map.cells_with(String(ev["terrain"])))
			for c in cells:
				map.raise(c, int(ev.get("by", 1)))
				FX.dust_puff(_fx_root, cell_pos(c))
			board.redraw_ground()
			for u in units:
				if u.hp > 0 and cells.has(u.cell):
					create_tween().tween_property(u, "position", cell_pos(u.cell), 0.2).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
			await _hit_stop(0.06)
		"glyph":
			for c in _cells(ev.get("cells", [])):
				glyphs[c] = {"kind": String(ev.get("kind", "ember")), "turns": int(ev.get("turns", TacticsRules.glyph_turns(String(ev.get("kind", "ember"))))), "team": TEAM_ENEMY}
		"summon":
			var alive := units.filter(func(u: BattleUnit) -> bool: return u.hp > 0 and u.kind == "summon").size()
			var defs: Array = ev.get("units", [])
			var n := TacticsRules.summon_slots(alive, defs.size())
			for k in n:
				var d: Dictionary = defs[k].duplicate()
				d["kind"] = "summon"
				var su := _spawn_def(d, boss)
				if su:
					_init_budget(su)
					su.modulate.a = 0.0
					create_tween().tween_property(su, "modulate:a", 1.0, 0.2)
					SkillFX.spawn(_fx_root, "ring", su.global_position, {"life": 0.5, "r0": 4.0, "r1": 18.0, "color": Color("ff8a3a")})
			if n > 0:
				await get_tree().create_timer(0.2).timeout
		"hazard":
			var code := String(ev.get("terrain", "V"))
			hazards[code] = {"every": int(ev.get("every", 2)), "first": round_no + 1, "alternate": bool(ev.get("alternate", false))}
		"buff":
			var who := String(ev.get("target", "boss"))
			for u in units:
				if u.hp <= 0 or u.team != TEAM_ENEMY:
					continue
				if who == "all" or (who == "boss" and u == boss) or (who == "master" and u.get_meta(&"master", false)) \
						or (who == "partners" and (u == boss or u.get_meta(&"partner", false))):
					u.extra_ap += int(ev.get("ap", 0))
					u.mp_max += int(ev.get("mp", 0))
					u.power_mult *= 1.0 + float(ev.get("power", 0.0))
					if ev.get("brace", false):
						u.set_meta(&"brace_every", true)
					if ev.has("leash"):
						u.leash = bool(ev["leash"])
					SkillFX.spawn(_fx_root, "ring", u.global_position, {"life": 0.5, "r0": 6.0, "r1": 22.0, "color": Color("ffb466")})
		"behavior":
			var tgt := String(ev.get("target", "boss"))
			for u in units:
				if u.hp > 0 and u.team == TEAM_ENEMY and ((tgt == "boss" and u == boss) or (tgt == "partners" and (u == boss or u.get_meta(&"partner", false)))):
					u.set_meta(&"behavior", String(ev.get("behavior", "")))
		"move_effect":
			var mid := String(ev.get("move", ""))
			var d2: Dictionary = ev.duplicate()
			d2.erase("type")
			d2.erase("move")
			move_overrides[mid] = d2


# ---------- the Light Contract ----------

func _open_guests() -> Array:
	return units.filter(func(u: BattleUnit) -> bool: return u.kind == "wild" and u.hp > 0 and BattleContract.is_open(u.window))


## The offer's chance and the lines that explain it (ContractWindow.chance through BattleContract).
func _contract_info(w: BattleUnit) -> Dictionary:
	var sp := Game.db.get_species(w.species_id)
	var chk := Contract.check(sp.display_name if sp else "Popple", Game.knowledge.get_k(String(w.species_id)), Game.exploration.frac(), Game.essence, "Suiren", Game.compat_mult(sp) if sp else 1.0)
	return BattleContract.chance(w.window, int(chk["compat"]), Game.contracted.size(), Game.essence, tutorial)


func _contract_chance(w: BattleUnit) -> float:
	return float(_contract_info(w)["chance"])


func _refresh_contract_btn() -> void:
	var show := not _open_guests().is_empty() and _hero != null and _hero.hp > 0 and current != null and current.team == TEAM_PLAYER \
		and not auto_play and (mode == Mode.IDLE or mode == Mode.TARGET)
	_contract_btn.visible = show
	_contract_btn.queue_redraw()


func _press_contract() -> void:
	if mode != Mode.IDLE and mode != Mode.TARGET:
		return
	var g := _open_guests()
	if g.is_empty() or _hero == null or _hero.hp <= 0:
		return
	if g.size() == 1:
		mode = Mode.BUSY
		_clear_marks()
		_contract_btn.visible = false
		await _try_contract(g[0])
		return
	pending = {"id": "contract", "name": "Contract", "target": "guest", "ap": 0}
	mode = Mode.TARGET
	move_cells.clear()
	target_cells = _valid_targets(pending)
	target_color = Color(1.0, 0.88, 0.5)
	_say("Contract: tap the Popple")


## One roll (chance from Contract.check plus the low-HP bonus). Success: the guest joins (party or Harvest) and
## leaves the grid; failure: it bolts and the window closes. The ceremony is the field one (skippable).
func _try_contract(w: BattleUnit, resume := true) -> void:
	mode = Mode.BUSY
	var sp := Game.db.get_species(w.species_id)
	var info := _contract_info(w)
	var ch := float(info["chance"])
	var ok := rng.randf() < ch
	var where := BattleContract.apply_result(Game, w.species_id, w.level, ok)
	BattleContract.tried(w.window, ok)
	_say("The light draws a contract circle... %d%%  (%s)" % [int(round(ch * 100.0)), ", ".join(info["lines"] as PackedStringArray)])
	SkillFX.spawn(_fx_root, "root", w.global_position, {"life": 0.6, "r1": 18.0, "color": Color("ffe2a8"), "add": true})
	var cer := ContractCeremony.new()
	add_child(cer)
	await cer.play(w, _hero, ok, {"name": w.display_name.trim_prefix("Wild "), "level": w.level, "species": sp, "where": where})
	cer.queue_free()
	if ok:
		_say("The contract holds! %s joins %s." % [w.display_name.trim_prefix("Wild "), "your party" if where == "party" else "the Harvest"])
		w.hp = 0
		w.refresh_bar()
		var tw := create_tween().set_parallel(true)
		tw.tween_property(w, "modulate:a", 0.0, 0.3)
		tw.tween_property(w, "position:y", w.position.y - 14.0, 0.3)
		SkillFX.spawn(_fx_root, "burst", w.global_position + Vector2(0, -6), {"life": 0.6, "r0": 4.0, "r1": 30.0, "color": Color("ffe2a8")})
	else:
		w.hp = BattleContract.recover_hp(w.hp, w.max_hp, true)
		_say("%s breaks free and bolts! Weaken it again for another chance." % w.display_name)
		var bolt := create_tween()
		bolt.tween_property(w, "position:x", w.position.x + 6.0, 0.06)
		bolt.tween_property(w, "position:x", cell_pos(w.cell).x, 0.1)
	w.refresh_bar()
	_refresh_turn_bar()
	mode = Mode.BUSY
	if resume:
		_after_action()  # back to the acting unit (or the AI, when auto-battle is on)


# ---------- AI (enemies, wild guests, and the player's units in auto mode) ----------

func _ai_actions(u: BattleUnit) -> Array:
	var out: Array = []
	if u.is_hero:
		for sd in u.skills:
			if sd.battle_target == "enemy" and int(u.cds.get(String(sd.id), 0)) <= 0:
				out.append({"id": String(sd.id), "move": Game.skill_move(sd, true), "skill": sd, "target": "enemy", "cd": sd.battle_cd, "ap": TacticsRules.ap_cost("hero_skill", sd.sp_cost)})
	elif u.skill_move != null and u.kind != "wild" and int(u.cds.get("skill", 0)) <= 0:
		out.append({"id": "skill", "move": u.skill_move, "target": "enemy", "cd": maxi(1, u.skill_move.cooldown), "ap": TacticsRules.ap_cost("popple_skill")})
	if not out.is_empty() and rng.randf() < 0.4:
		out.shuffle()
	out.append({"id": "attack", "move": u.attack_move, "target": "enemy", "cd": 0, "ap": TacticsRules.ap_cost("attack")})
	return out.filter(func(a: Dictionary) -> bool: return u.ap >= int(a["ap"]))


func _ai_foes(u: BattleUnit) -> Array[BattleUnit]:
	var out: Array[BattleUnit] = []
	for o in units:
		if not _is_foe(u, o):
			continue
		if u.team == TEAM_ENEMY and o.team == TEAM_WILD:
			continue  # trainers leave the frightened wild ones alone
		if u.team == TEAM_PLAYER and o.team == TEAM_WILD and auto_play and BattleContract.is_open(o.window):
			continue  # auto mode does not knock out a guest whose window is open
		out.append(o)
	return out


func _aim_ok(u: BattleUnit, a: Dictionary, from: Vector2i, t: BattleUnit) -> bool:
	var mv: MoveData = a["move"]
	return TacticsRules.aim(map, from, t.cell, mv.min_range, _range_of(mv), _arc(mv, _battle_kind(a))) == TacticsRules.Aim.OK


## Greedy but AP-aware: act with what can hit from here (twice if AP allows), else move to the best cell first.
## Avoids ending on hazards, likes high ground for ranged moves; a leashed boss keeps to its dais.
func _ai_turn(u: BattleUnit) -> void:
	var moved := false
	# greed (data/dojos/_rules.json "ai"): a trainer's unit goes for the weakest target it can reach only `enemy_focus`
	# of its turns, else the nearest one; the player's auto-battle always focuses and drinks tea when someone is low
	var focus := u.team != TEAM_ENEMY or rng.randf() < TacticsRules.num("ai", "enemy_focus", 1.0)
	for step in 6:
		if u.hp <= 0 or mode == Mode.DONE:
			return
		var foes := _ai_foes(u)
		if foes.is_empty():
			break
		if u.team == TEAM_PLAYER and await _ai_tea(u):
			continue
		var acts := _ai_actions(u)
		var best: Dictionary = {}
		var best_t: BattleUnit = null
		for a in acts:
			for t in foes:
				if not _aim_ok(u, a, u.cell, t):
					continue
				if best_t == null or (t.hp < best_t.hp if focus else TacticsRules.manhattan(u.cell, t.cell) < TacticsRules.manhattan(u.cell, best_t.cell)):
					best = a
					best_t = t
			if best_t:
				break
		if best_t:
			await get_tree().create_timer(0.1).timeout
			u.ap -= int(best["ap"])
			if int(best.get("cd", 0)) > 0:
				u.cds[best["id"]] = int(best["cd"])
			await _perform(u, best_t, best["move"], _battle_kind(best))
			if _pending_phase >= 0:
				var ph := _pending_phase
				_pending_phase = -1
				await _phase_break(ph)
			if _check_end():
				return
			continue
		if moved or u.mp <= 0 or acts.is_empty():
			break
		moved = true
		var dest := _ai_best_cell(u, acts, foes)
		if dest == u.cell:
			break
		var reach := TacticsRules.reachable(map, u.cell, u.mp, _enemies_of(u), _allies_of(u), _move_opts(u))
		var p := TacticsRules.path(map, u.cell, dest, u.mp, _enemies_of(u), _allies_of(u), _move_opts(u))
		u.mp = maxi(0, u.mp - int(reach.get(dest, u.mp)))
		move_cells.clear()
		move_cells.append(dest)
		await _walk(u, p)
		move_cells.clear()
		if _pending_phase >= 0:
			var ph2 := _pending_phase
			_pending_phase = -1
			await _phase_break(ph2)
		if _check_end():
			return
	if u.hp > 0 and u.ap >= TacticsRules.base_ap() and not moved:
		_say("%s holds position." % u.display_name)
		await get_tree().create_timer(0.2).timeout


## Auto-battle: Healing Tea for the ally in the most danger (under `auto_tea_below` of its HP), if there is tea and AP.
func _ai_tea(u: BattleUnit) -> bool:
	var cost := TacticsRules.ap_cost("item")
	if u.ap < cost or Game.bag.count("tea") <= 0:
		return false
	var low: BattleUnit = null
	for t in _alive(TEAM_PLAYER):
		if float(t.hp) / t.max_hp < TacticsRules.num("ai", "auto_tea_below", 0.35) and Game.bag.can_use_on("tea", t.hp, t.max_hp) \
				and (low == null or float(t.hp) / t.max_hp < float(low.hp) / low.max_hp):
			low = t
	if low == null:
		return false
	await get_tree().create_timer(0.1).timeout
	await _execute(u, {"id": "item", "target": "ally_item", "ap": cost}, low.cell)
	return true


func _ai_best_cell(u: BattleUnit, acts: Array, foes: Array[BattleUnit]) -> Vector2i:
	var reach := TacticsRules.reachable(map, u.cell, u.mp, _enemies_of(u), _allies_of(u), _move_opts(u))
	var best := u.cell
	var best_score := _ai_score(u, u.cell, acts, foes)
	for c in reach:
		if u.leash and map.height(c) < map.height(u.cell):
			continue
		var s := _ai_score(u, c, acts, foes) + int(reach[c]) * 0.05
		if s < best_score:
			best_score = s
			best = c
	return best


func _ai_score(u: BattleUnit, c: Vector2i, acts: Array, foes: Array[BattleUnit]) -> float:
	var nearest := 99
	var can_hit := false
	for t in foes:
		nearest = mini(nearest, TacticsRules.manhattan(c, t.cell))
		for a in acts:
			if _aim_ok(u, a, c, t):
				can_hit = true
	var s := (0.0 if can_hit else 10.0 + nearest)
	var code := map.terrain(c)
	if ("eV".contains(code) and not u.types.has(Elements.Type.FIRE)) or code == "t" or glyphs.has(c):
		s += 3.0
	if board.warn_cells.has(c):
		s += 4.0
	if code == "m":
		s -= 1.0
	var ranged: bool = u.attack_move.range_cells > 1
	if ranged:
		s -= 0.5 * map.height(c)
	return s


func _exit_tree() -> void:
	if Engine.time_scale < 0.5:
		Engine.time_scale = _time_scale  # never leave the scene inside a hit-stop
