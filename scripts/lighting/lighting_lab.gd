extends Node2D
## v0.6 Light Lab (docs/lighting/PLAN.md section 5): a small Suiren deck slice and a 6x4 dojo tile slice that show
## the dynamic lighting at a glance. Open it from the web build with `?scene=lightlab`.
##   1  before / after (Lighting.set_enabled)        2  mood cycle (dusk, night, day, dojo...)
##   3  cast a spell (cycles the elements)           4  quality tier (LOW / MED / HIGH)
##   5  time-of-day sweep (0..24 h, again to stop)
## Every key has a single-tap button (left column in landscape, a bottom row in portrait). The hero walks a loop by
## itself; WASD / arrows take over (and the loop resumes after 3 s). HUD: Lighting.stats() + FPS.

const TILE := 32
## Landscape: the content is 420 x 270 world px, drawn right of the 60-unit button column.
const CONTENT := Vector2(420, 270)
const GRID_ORIGIN := Vector2(90, 200)
const CELL := Vector2(40, 17)
const COLS := 6
const ROWS := 4
const ELEMENTS := [&"fire", &"frost", &"lightning", &"plant", &"water", &"earth", &"wind", &"light", &"shadow"]
const ELEMENT_TYPES := {
	&"fire": Elements.Type.FIRE, &"frost": Elements.Type.FROST, &"lightning": Elements.Type.LIGHTNING,
	&"plant": Elements.Type.PLANT, &"water": Elements.Type.WATER, &"earth": Elements.Type.EARTH,
	&"wind": Elements.Type.WIND, &"light": Elements.Type.LIGHT, &"shadow": Elements.Type.SHADOW,
}
## Atlas coords in suiren_tileset.tres (hunto-town1-tiles-32.json).
const T_WATER := [Vector2i(0, 0), Vector2i(1, 0), Vector2i(2, 0), Vector2i(3, 0)]
const T_BOARD := Vector2i(12, 1)
const T_DOCK_FRONT := Vector2i(14, 1)
const T_STONE := Vector2i(11, 1)
const T_LILY := Vector2i(15, 1)
const T_LOTUS := Vector2i(0, 2)
const T_REEDS := Vector2i(1, 2)
## Hero loop on the deck (world px): passes all three lanterns and the window.
const PATROL := [Vector2(110, 150), Vector2(160, 170), Vector2(226, 146), Vector2(290, 170), Vector2(330, 150),
	Vector2(280, 134), Vector2(226, 162), Vector2(150, 134)]
const BUTTONS := [
	{"key": "1", "id": "toggle", "label": "BEFORE/AFTER"},
	{"key": "2", "id": "mood", "label": "MOOD"},
	{"key": "3", "id": "cast", "label": "CAST"},
	{"key": "4", "id": "tier", "label": "QUALITY"},
	{"key": "5", "id": "time", "label": "TIME"},
]

var hero: Hero
var companions: Array[Companion] = []
var trail := Trail.new()
var units: Array[BattleUnit] = []
var lights: Array[PointLight2D] = []
var element_i := -1
var sweeping := false
var hour := 18.0
var last_element: StringName = &""

var _cam: Camera2D
var _actors: Node2D
var _props: Node2D
var _units_root: Node2D
var _grid: Node2D
var _ui_layer: CanvasLayer
var _ui: Control
var _hud: Label
var _btn_rects: Array[Rect2] = []
var _pressed_i := -1
var _pressed_t := 0.0
var _patrol_i := 0
var _manual_t := 0.0
var _hud_t := 0.0
var _casting := false
var _tiles_tex: Texture2D


func _ready() -> void:
	_tiles_tex = load("res://assets/tiles/hunto-town1-tiles-32.png")
	if Game.hero == "":
		Game.choose_hero("girl")
	_build_ground()
	_actors = Node2D.new()
	_actors.name = "Actors"
	_actors.y_sort_enabled = true
	add_child(_actors)
	_props = Node2D.new()
	_props.name = "Props"
	_props.y_sort_enabled = true
	_actors.add_child(_props)  # same tree shape as suiren_docks.tscn (Actors/Props), so the lab tests that path
	_build_props()
	_build_battle_slice()
	_spawn_hero()
	_cam = Camera2D.new()
	_cam.name = "Camera"
	add_child(_cam)
	_cam.make_current()
	# lighting: the same calls the world and the battle make (world.gd / tactics_battle.gd hooks)
	Lighting.attach(self, &"dusk", {"camera": _cam})
	Lighting.set_quality(Lighting.auto_quality())
	_add_lights()
	Lighting.light_actors(_actors)
	Lighting.light_actors(_units_root)
	Lighting.make_unlit(_grid)
	_build_ui()
	_apply_layout()
	Layout.changed.connect(func(_m: String) -> void: _apply_layout())
	get_tree().root.size_changed.connect(_apply_layout.call_deferred)


# ---------- scene ----------

func _tile_layer(n: String) -> TileMapLayer:
	var t := TileMapLayer.new()
	t.name = n
	t.tile_set = load("res://assets/tiles/suiren_tileset.tres")
	add_child(t)
	return t


## Water everywhere (wide enough for portrait and a resized window), a boardwalk deck across the middle and a stone
## dojo pier below it for the battle-tile slice.
func _build_ground() -> void:
	var water := _tile_layer("Water")
	water.collision_enabled = false  # the lab has no walls: the hero is kept on the deck by a clamp
	for y in range(-8, 18):
		for x in range(-6, 20):
			water.set_cell(Vector2i(x, y), 0, T_WATER[(x & 1) + 2 * (y & 1)])
	var ground := _tile_layer("Ground")
	ground.collision_enabled = false
	for x in range(-6, 20):
		for y in range(2, 6):
			ground.set_cell(Vector2i(x, y), 0, T_BOARD)
		if x < 2 or x > 10:
			ground.set_cell(Vector2i(x, 6), 0, T_DOCK_FRONT)
	for x in range(2, 11):
		for y in range(6, 9):
			ground.set_cell(Vector2i(x, y), 0, T_STONE)
	var deco := _tile_layer("Deco")
	deco.collision_enabled = false
	for c in [Vector2i(-1, 7), Vector2i(0, 8), Vector2i(12, 7), Vector2i(11, 1), Vector2i(-2, 1), Vector2i(13, 8)]:
		deco.set_cell(c, 0, T_LILY)
	deco.set_cell(Vector2i(1, 8), 0, T_LOTUS)
	deco.set_cell(Vector2i(12, 8), 0, T_REEDS)
	deco.set_cell(Vector2i(-1, 1), 0, T_REEDS)


func _atlas(r: Rect2) -> AtlasTexture:
	var at := AtlasTexture.new()
	at.atlas = _tiles_tex
	at.region = r
	return at


## A prop like the ones in suiren_docks.tscn: a Node2D at the feet with a bottom-anchored sprite.
func _prop(n: String, region: Rect2, feet: Vector2, flip := false) -> Node2D:
	var p := Node2D.new()
	p.name = n
	p.position = feet
	var s := Sprite2D.new()
	s.name = "Sprite"
	s.texture = _atlas(region)
	s.centered = false
	s.offset = Vector2(-region.size.x / 2.0, -region.size.y)
	s.flip_h = flip
	p.add_child(s)
	_props.add_child(p)
	return p


func _build_props() -> void:
	_prop("HouseTeal", Rect2(128, 96, 128, 128), Vector2(78, 92))
	_prop("TreeCherry", Rect2(384, 96, 64, 96), Vector2(206, 84))
	_prop("HouseRed", Rect2(256, 96, 128, 128), Vector2(340, 92))
	_prop("Boat", Rect2(288, 64, 64, 32), Vector2(-28, 60))
	_prop("Bamboo", Rect2(64, 240, 32, 64), Vector2(160, 92))
	_prop("Bamboo2", Rect2(64, 240, 32, 64), Vector2(258, 92), true)
	for i in 3:
		_prop("LanternPost%d" % (i + 1), Rect2(0, 240, 32, 64), [Vector2(98, 178), Vector2(210, 122), Vector2(322, 178)][i])
	_prop("Torch", Rect2(32, 240, 32, 64), Vector2(342, 250))
	_prop("Crate", Rect2(64, 64, 32, 32), Vector2(30, 120))
	_prop("Crate2", Rect2(64, 64, 32, 32), Vector2(392, 124))


## Light sources: three lantern posts (bulb ground point = the post's feet), a torch on the pier, a window glow in
## front of the teal house, the carried lantern on the hero.
func _add_lights() -> void:
	for i in 3:
		var post := _props.get_node("LanternPost%d" % (i + 1)) as Node2D
		lights.append(Lighting.add_light(post, &"lantern", {"offset": Vector2(4, 0)}))
	lights.append(Lighting.add_light(_props.get_node("Torch") as Node2D, &"torch", {"offset": Vector2(0, 0)}))
	lights.append(Lighting.add_light(_props.get_node("HouseTeal") as Node2D, &"window", {"offset": Vector2(16, 10)}))
	lights.append(Lighting.add_light(hero, &"carry", {}))


func _spawn_hero() -> void:
	hero = Hero.new()
	hero.name = "Hero"
	hero.hero_id = Game.hero
	hero.position = PATROL[0]
	_actors.add_child(hero)
	trail.reset(hero.position)
	var ids := [&"froggle", &"kindlit", &"ripplet", &"dipdot", &"foxkit"]
	var picked: Array = []
	for id in ids:
		if Game.db.has(id) and picked.size() < 3 and not picked.has(id):
			picked.append(id)
	for i in 3:
		var c := Companion.new()
		if i < picked.size():
			c.popple = Popple.create(Game.db.get_species(picked[i]), 5)
			c.species_id = picked[i]
		c.trail = trail
		c.trail_distance = [30.0, 54.0, 78.0][i]
		c.position = hero.position + Vector2(-c.trail_distance, 0)
		_actors.add_child(c)
		companions.append(c)


func _build_battle_slice() -> void:
	_grid = Node2D.new()
	_grid.name = "Grid"
	_grid.draw.connect(_draw_grid)
	add_child(_grid)
	_units_root = Node2D.new()
	_units_root.name = "Units"
	_units_root.y_sort_enabled = true
	add_child(_units_root)
	var monk := HeroClass.base_stats("monk").at_level(6)
	var hit := HeroClass.move("monk", "attack")
	_add_unit("Zeke", 0, Game.hero_sheets("boy"), monk, hit, Vector2i(1, 2), Game.HERO_HEIGHT)
	units[0].set_tint(Game.hero_visual("boy"))  # sheet pixel scale, as tactics_battle.gd does for the hero
	_add_unit("Kaito", 1, Game.SHEETS["trainer"], monk, hit, Vector2i(4, 1), Game.HERO_HEIGHT)
	var mine := [&"ripplet", &"dipdot"]
	var theirs := [&"kindlit", &"gillbub"]
	_add_popple("ally", mine, Vector2i(0, 0), 0)
	_add_popple("foe", theirs, Vector2i(5, 3), 1)


func _add_popple(_tag: String, ids: Array, c: Vector2i, team: int) -> void:
	for id in ids:
		if Game.db.has(id):
			var p := Popple.create(Game.db.get_species(id), 5)
			var sheet := p.species.sprite_sheet if p.species.sprite_sheet != "" else "res://assets/sprites/v6/foxkit.png"
			var mv: MoveData = p.species.basic_move if p.species.basic_move != null else p.species.combat_skill
			_add_unit(p.display_name(), team, sheet, p.stats(), mv, c, p.species.height_px)
			return


func _add_unit(n: String, team: int, sheet: Variant, st: Stats, mv: MoveData, c: Vector2i, h: int) -> void:
	var u := BattleUnit.new()
	u.height_px = h
	_units_root.add_child(u)
	u.setup(n, team, sheet, st, 5, [Elements.Type.NEUTRAL], mv, mv)
	u.cell = c
	u.position = cell_pos(c)
	units.append(u)


func cell_pos(c: Vector2i) -> Vector2:
	return GRID_ORIGIN + Vector2(c.x * CELL.x + CELL.x / 2.0, c.y * CELL.y + CELL.y - 3.0)


## Same look as the tactics grid (tactics_battle.gd _draw_grid), plus a move-range and a target highlight so the
## lab shows that overlays stay full bright under any mood.
func _draw_grid() -> void:
	for y in ROWS:
		for x in COLS:
			var r := Rect2(GRID_ORIGIN + Vector2(x * CELL.x, y * CELL.y), CELL)
			_grid.draw_rect(r, Color(0.16, 0.14, 0.4, 0.10 if (x + y) % 2 else 0.05))
			_grid.draw_rect(r, Color(0.22, 0.2, 0.48, 0.35), false, 1.0)
	for c in [Vector2i(1, 1), Vector2i(2, 2), Vector2i(1, 3), Vector2i(2, 1)]:
		var r := Rect2(GRID_ORIGIN + Vector2(c.x * CELL.x, c.y * CELL.y), CELL).grow(-1)
		_grid.draw_rect(r, Color(0.2, 0.5, 1.0, 0.36))
		_grid.draw_rect(r, Color(0.1, 0.3, 0.85, 0.9), false, 1.0)
	var t := Rect2(GRID_ORIGIN + Vector2(4 * CELL.x, 1 * CELL.y), CELL).grow(-1)
	_grid.draw_rect(t, Color(1.0, 0.45, 0.4, 0.4))
	_grid.draw_rect(t, Color(1.0, 0.45, 0.4).darkened(0.3), false, 1.0)


# ---------- UI ----------

func _build_ui() -> void:
	_ui_layer = CanvasLayer.new()
	_ui_layer.layer = 10
	add_child(_ui_layer)
	_ui = Control.new()
	_ui.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ui.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_ui.draw.connect(_draw_ui)
	_ui_layer.add_child(_ui)
	_hud = UITheme.label("", UITheme.PAPER)
	_hud.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ui.add_child(_hud)


func _apply_layout() -> void:
	if not is_inside_tree() or _cam == null:
		return
	var vs := Layout.size()
	var s := Layout.safe()
	_btn_rects.clear()
	if Layout.is_portrait():
		# a row of five thumb buttons at the bottom; the middle 270 px of the scene fill the width at native scale
		var bw := floorf((s.size.x - 8.0 - 4.0 * 4.0) / 5.0)
		var bh := 40.0
		var y := s.end.y - bh - 10.0
		for i in BUTTONS.size():
			_btn_rects.append(Rect2(s.position.x + 4.0 + i * (bw + 4.0), y, bw, bh))
		var z := clampf(vs.x / 270.0, 0.5, 1.0)
		_cam.zoom = Vector2(z, z)
		# content centred between the HUD (34 units) and the button row; the pier ends about 300 px down
		var top := s.position.y + 34.0
		top += maxf(0.0, ((y - 8.0) - top - 300.0 * z) / 2.0)
		_cam.position = Vector2(CONTENT.x / 2.0, (vs.y / 2.0 - top) / z).round()
		_hud.position = Vector2(s.position.x + 6.0, s.position.y + 4.0)
	else:
		var bw := 56.0
		var bh := 34.0
		var gap := 6.0
		var y0 := s.position.y + 44.0
		for i in BUTTONS.size():
			_btn_rects.append(Rect2(s.position.x + 4.0, y0 + i * (bh + gap), bw, bh))
		_cam.zoom = Vector2.ONE
		# content 0..420 sits right of the 60-unit button column
		_cam.position = Vector2(CONTENT.x / 2.0 - 30.0, CONTENT.y / 2.0)
		_hud.position = Vector2(s.position.x + 6.0, s.position.y + 4.0)
	_cam.reset_smoothing()
	_ui.queue_redraw()


func button_pos(i: int) -> Vector2:
	return _btn_rects[i].get_center() if i < _btn_rects.size() else Vector2.ZERO


func _btn_state(i: int) -> String:
	match BUTTONS[i]["id"]:
		"toggle":
			return "ON" if Lighting.is_enabled() else "OFF"
		"mood":
			return String(Lighting.mood()).replace("_", " ")
		"cast":
			return String(last_element) if last_element != &"" else String(ELEMENTS[(element_i + 1) % ELEMENTS.size()])
		"tier":
			return ["LOW", "MED", "HIGH"][clampi(Lighting.quality(), 0, 2)]
		"time":
			return "%02d:%02d" % [int(hour), int(fmod(hour, 1.0) * 60.0)] if sweeping else "sweep"
	return ""


func _draw_ui() -> void:
	# HUD card behind the label
	var hs := _hud.get_minimum_size()
	_ui.draw_style_box(UITheme.card(UITheme.LANTERN, 0.8), Rect2(_hud.position - Vector2(4, 3), hs + Vector2(8, 5)))
	var f := UITheme.font()
	for i in _btn_rects.size():
		var r := _btn_rects[i]
		var down := i == _pressed_i
		var bg := UITheme.PANEL.lerp(UITheme.LANTERN, 0.55) if down else UITheme.PANEL
		_ui.draw_style_box(UITheme.box(Color(bg, 0.9), UITheme.LANTERN if down else UITheme.EDGE, 1, 2), r)
		var key_s: String = BUTTONS[i]["key"]
		_ui.draw_string(f, r.position + Vector2(4, 10), key_s, HORIZONTAL_ALIGNMENT_LEFT, -1, UITheme.FONT_PX, UITheme.GOLD)
		var lab: String = BUTTONS[i]["label"]
		if r.size.x < 56.0 and lab == "BEFORE/AFTER":
			lab = "A/B"
		_ui.draw_string(f, Vector2(r.position.x, r.position.y + r.size.y * 0.5 + 2.0), lab, HORIZONTAL_ALIGNMENT_CENTER, r.size.x, UITheme.FONT_PX, UITheme.PAPER)
		_ui.draw_string(f, Vector2(r.position.x, r.end.y - 4.0), _btn_state(i), HORIZONTAL_ALIGNMENT_CENTER, r.size.x, UITheme.FONT_PX, UITheme.MUTED)


func _hud_text() -> String:
	var st := Lighting.stats()
	var tier: int = clampi(int(st.get("tier", Lighting.quality())), 0, 2)
	return "LIGHT LAB  %s\nmood %s   tier %s\nlights %d/%d   %d fps" % [
		"lit" if Lighting.is_enabled() else "legacy (before)",
		String(st.get("mood", Lighting.mood())).replace("_", " "), ["LOW", "MED", "HIGH"][tier],
		int(st.get("active", 0)), int(st.get("lights", 0)), Engine.get_frames_per_second()]


func _hit_button(p: Vector2) -> int:
	for i in _btn_rects.size():
		if _btn_rects[i].grow(3).has_point(p):
			return i
	return -1


func _input(event: InputEvent) -> void:
	var p := Vector2.INF
	if event is InputEventScreenTouch and event.pressed:
		p = event.position
	elif event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT \
			and event.device != InputEvent.DEVICE_ID_EMULATION:
		p = event.position
	if p != Vector2.INF:
		var i := _hit_button(_ui.get_global_transform_with_canvas().affine_inverse() * p)
		if i >= 0:
			get_viewport().set_input_as_handled()
			do_action(i)
		return
	for i in BUTTONS.size():
		if event.is_action_pressed(StringName("action_%d" % (i + 1))):
			get_viewport().set_input_as_handled()
			do_action(i)
			return


# ---------- actions ----------

## 0 before/after, 1 mood, 2 cast, 3 quality, 4 time sweep (keys 1-5, or a tap on a button).
func do_action(i: int) -> void:
	_pressed_i = i
	_pressed_t = 0.15
	match i:
		0:
			Lighting.set_enabled(not Lighting.is_enabled())
		1:
			var ids := mood_cycle()
			var at := ids.find(String(Lighting.mood()))
			sweeping = false
			Lighting.set_mood(StringName(ids[(at + 1) % ids.size()]), 0.6)
		2:
			cast()
		3:
			Lighting.set_quality((Lighting.quality() + 1) % 3)
		4:
			sweeping = not sweeping
			if sweeping:
				hour = 0.0
	_refresh_ui()


func mood_cycle() -> PackedStringArray:
	var out := PackedStringArray()
	for m in Lighting.mood_ids():
		if m != "battle_spell":
			out.append(m)
	if out.is_empty():
		out.append("dusk")
	return out


func set_mood_now(id: StringName) -> void:
	sweeping = false
	Lighting.set_mood(id, 0.0)
	_refresh_ui()


## A bolt from the ally hero unit to Kaito: the projectile carries a spell light, the hit flashes in the element
## colour. Every cast picks the next element.
func cast() -> void:
	if _casting or units.size() < 2:
		return
	_casting = true
	element_i = (element_i + 1) % ELEMENTS.size()
	var el: StringName = ELEMENTS[element_i]
	last_element = el
	var col: Color = Elements.COLORS.get(ELEMENT_TYPES.get(el, Elements.Type.NEUTRAL), Color.WHITE)
	var caster := units[0]
	var target := units[1]
	caster.play_attack(Vector2.RIGHT)
	var from := caster.global_position + Vector2(10, -caster.height_px * 0.6)
	var to := target.global_position + Vector2(0, -target.height_px * 0.6)
	var bolt := SpellBolt.new()
	bolt.color = col
	bolt.position = from
	add_child(bolt)
	Lighting.make_unlit(bolt)
	var fly_h := caster.height_px * 0.6
	Lighting.spell_light(bolt, el, {"offset": Vector2(0, fly_h), "z": fly_h})  # ground point under the bolt
	var tw := bolt.create_tween()
	tw.tween_property(bolt, "position", to, 0.42).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN)
	await tw.finished
	Lighting.hit_flash(to, el)
	FX.hit_sparks(_units_root, to, "fire" if el == &"fire" else ("water" if el in [&"water", &"frost"] else "orb"))
	target.hit(1)
	target.heal(target.max_hp)
	bolt.queue_free()
	await get_tree().create_timer(0.25).timeout
	caster.play_idle()
	_casting = false


func _refresh_ui() -> void:
	if _hud:
		_hud.text = _hud_text()
	if _ui:
		_ui.queue_redraw()


# ---------- loop ----------

func _physics_process(delta: float) -> void:
	if hero == null:
		return
	trail.push(hero.global_position)
	var keys := Input.get_vector(&"move_left", &"move_right", &"move_up", &"move_down")
	if keys != Vector2.ZERO:
		_manual_t = 3.0
		hero.touch_vector = Vector2.ZERO
	elif _manual_t > 0.0:
		_manual_t -= delta
		hero.touch_vector = Vector2.ZERO
	else:
		var goal: Vector2 = PATROL[_patrol_i]
		var to := goal - hero.global_position
		if to.length() < 6.0:
			_patrol_i = (_patrol_i + 1) % PATROL.size()
		hero.touch_vector = to.normalized() * 0.55  # walk pace (below the run threshold)
	# stay on the deck
	hero.global_position = hero.global_position.clamp(Vector2(90, 104), Vector2(400, 186))


func _process(delta: float) -> void:
	if sweeping:
		hour = fmod(hour + delta * 2.0, 24.0)  # a full day in 12 s
		Lighting.set_time_of_day(hour)
	if _pressed_t > 0.0:
		_pressed_t -= delta
		if _pressed_t <= 0.0:
			_pressed_i = -1
			_ui.queue_redraw()
	_hud_t -= delta
	if _hud_t <= 0.0:
		_hud_t = 0.25
		_refresh_ui()


## The spell projectile: a bright core with an element-coloured halo and a short trail (drawn unlit).
class SpellBolt extends Node2D:
	var color := Color.WHITE
	var _trail: PackedVector2Array = []

	func _process(_d: float) -> void:
		_trail.insert(0, global_position)
		if _trail.size() > 7:
			_trail.resize(7)
		queue_redraw()

	func _draw() -> void:
		for i in range(_trail.size() - 1, 0, -1):
			var p := _trail[i] - global_position
			draw_circle(p, 4.0 - i * 0.45, Color(color, 0.5 - i * 0.06))
		draw_circle(Vector2.ZERO, 6.0, Color(color, 0.35))
		draw_circle(Vector2.ZERO, 4.0, color)
		draw_circle(Vector2.ZERO, 2.0, Color(1, 1, 1, 0.95))
