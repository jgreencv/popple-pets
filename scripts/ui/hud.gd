extends CanvasLayer
## World HUD: hero card (name, Lv, HP, XP), Essence, party, the 3 skill slots (Q / E / F) with cooldown rings,
## toasts, the Light Contract prompt, level-up cards and the controls hint bar.

const HINT := "J attack   K dodge   Q E F skills   R dash   M mount   L Popples   Tab Scroll   I bag   H controls"
const HINT_MIN := 12.0  ## the opening hint stays at least this long ...
const HINT_INPUTS := 6  ## ... and until this many field inputs, then fades over a second

var hero: Hero
var _root: Control
var _name: Label
var _lv: Label
var _bars: Control
var _party: Label
var _slots: Control
var _toast: Label
var _toast_t := 0.0
var _hint: Label
var _hint_t := HINT_MIN
var _hint_inputs := 0
var _prompt: Label
var _cards: Array = []
var _card: Control
var _card_t := 0.0
var _saved: Label
var _saved_t := 0.0
var _stage_card: Control
var _stage_t := 0.0
var _rain: Control
var _combo_text := ""
var _combo_t := 0.0
var _wheel: Control
var _portraits: Dictionary = {}
var _card_box: PanelContainer


func _ready() -> void:
	layer = 10
	add_to_group(&"hud")  # v0.6 nav: hint cards ask levelup_up() and wait while a level-up card shows
	_root = Control.new()
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.theme = UITheme.get_theme()
	add_child(_root)
	var card := PanelContainer.new()
	_card_box = card
	card.add_theme_stylebox_override("panel", UITheme.card(UITheme.LANTERN, 0.78))
	card.position = Vector2(4, 4)
	card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(card)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 1)
	card.add_child(v)
	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 6)
	v.add_child(top)
	_name = UITheme.label("", UITheme.GOLD)
	top.add_child(_name)
	_lv = UITheme.label("", UITheme.PAPER)
	top.add_child(_lv)
	_bars = Control.new()
	_bars.custom_minimum_size = Vector2(96, 17)
	_bars.draw.connect(_draw_bars)
	v.add_child(_bars)
	_party = UITheme.label("", UITheme.MUTED)
	_party.position = Vector2(6, 44)
	_root.add_child(_party)
	_slots = Control.new()
	_slots.position = Vector2(0, 0)
	_slots.size = Vector2(480, 270)
	_slots.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_slots.draw.connect(_draw_slots)
	_root.add_child(_slots)
	_toast = UITheme.label("", UITheme.GOLD)
	_toast.position = Vector2(0, 30)
	_toast.size = Vector2(480, 10)
	_toast.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_root.add_child(_toast)
	_prompt = UITheme.label("", Color("fff3c8"))
	_prompt.position = Vector2(0, 186)
	_prompt.size = Vector2(480, 10)
	_prompt.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_root.add_child(_prompt)
	_hint = UITheme.label(HINT, UITheme.PAPER)
	_hint.position = Vector2(4, 259)
	_hint.modulate.a = 0.85
	_root.add_child(_hint)
	# v0.7 clean UI: area title card + context key hints + combo panel (CleanHud) replace the long hint bar
	_root.add_child(CleanHud.new())
	_saved = UITheme.label("Saved", UITheme.HP)
	_saved.position = Vector2(430, 6)
	_saved.modulate.a = 0.0
	_root.add_child(_saved)
	_rain = Control.new()
	_rain.set_anchors_preset(Control.PRESET_FULL_RECT)
	_rain.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_rain.draw.connect(_draw_rain)
	_root.add_child(_rain)
	_root.move_child(_rain, 0)
	_wheel = Control.new()
	_wheel.set_anchors_preset(Control.PRESET_FULL_RECT)
	_wheel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_wheel.draw.connect(_draw_wheel)
	_root.add_child(_wheel)
	Events.combo.connect(func(_id: String, n: String) -> void:
		_combo_text = n + "!"
		_combo_t = 1.1)
	Events.resonance_stage_up.connect(_on_stage_up)
	Events.toast.connect(_on_toast)
	Events.levelups_ready.connect(_show_levelups)
	Events.saved.connect(func() -> void: _saved_t = 1.6)
	Layout.changed.connect(func(_m: String) -> void: _layout())
	Layout.touch_changed.connect(func(_on: bool) -> void: _layout())
	get_tree().root.size_changed.connect(_layout)
	_layout()


## v0.5: anchors everything to the visible rect and the safe area (480x270 in landscape; 270 wide in portrait,
## where the HUD is a compact card at the top and the hint bar wraps).
func _layout() -> void:
	var s := Layout.safe()
	var w := Layout.size().x
	_card_box.position = s.position + Vector2(4, 4)
	_party.position.x = s.position.x + 6
	_slots.size = Layout.size()
	_toast.position = Vector2(0, s.position.y + (62 if Layout.is_portrait() else 30))
	_toast.size = Vector2(w, 10)
	_prompt.position = Vector2(0, s.position.y + s.size.y * (0.56 if Layout.is_portrait() else 0.69))
	_prompt.size = Vector2(w, 10)
	_hint.visible = false  # v0.7 clean UI: CleanHud draws context key hints bottom-right instead
	if Layout.is_portrait():
		_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_hint.size = Vector2(w - 8, 30)
		_hint.position = Vector2(4, s.end.y - 32)
	else:
		_hint.autowrap_mode = TextServer.AUTOWRAP_OFF
		_hint.size = Vector2(0, 0)
		_hint.position = Vector2(4, 259)
	_saved.position = Vector2(s.end.x - 50, s.position.y + (34 if Game.wants_touch() else 6))
	if _stage_card:
		_stage_card.position.x = roundf((w - _stage_card.size.x) / 2.0)
	if _card:
		_card.position.x = roundf((w - _card.size.x) / 2.0)


func _unhandled_input(event: InputEvent) -> void:
	if event.is_pressed() and not event.is_echo() and (event is InputEventKey or event is InputEventJoypadButton or event is InputEventScreenTouch):
		_hint_inputs += 1


func bind(h: Hero) -> void:
	hero = h
	_refresh_party()
	if Game.wants_touch():
		_hint.visible = false
	_layout()


func _refresh_party() -> void:
	var names: PackedStringArray = []
	for p in Game.party.team:
		names.append("%s %d" % [p.display_name(), p.level])
	_party.text = "  ".join(names)
	if hero:
		_name.text = Game.hero_name()
		_lv.text = ("Lv %d  %s" % [Game.hero_level, Game.class_name_str()]) if Game.race == "hunfolk" \
			else ("Lv %d  %s %s" % [Game.hero_level, Game.race_name(), Game.class_name_str()])


## v0.6 nav: true while a level-up card is on screen or queued (hint cards hold until it is gone).
func levelup_up() -> bool:
	return (_card != null and is_instance_valid(_card)) or not _cards.is_empty()


func _on_toast(text: String) -> void:
	_toast.text = text
	_toast_t = 2.4


func _show_levelups() -> void:
	_cards.append_array(Game.pending_levelups)
	Game.pending_levelups.clear()
	if hero:
		hero.refresh_stats_if_needed()
	_refresh_party()


func _process(delta: float) -> void:
	if hero:
		_bars.queue_redraw()
		_slots.queue_redraw()
		_wheel.queue_redraw()
		var w := get_tree().current_scene
		var near: Variant = w.call(&"downed_near") if w and w.has_method(&"downed_near") else null
		_prompt.text = ("ACT  Light Contract" if Game.wants_touch() else "Space  Light Contract") if near != null and not hero.input_locked else ""
		if w and w.get(&"contract_prompt") != null:
			_prompt.text = ""  # v0.6 systems: the timed-window prompt card (ContractPrompt) says it instead
		_party.position.y = _card_box.position.y + int((_bars.get_parent().get_parent() as Control).size.y) + 2
	_combo_t -= delta
	_toast_t -= delta
	_toast.modulate.a = clampf(_toast_t / 0.4, 0.0, 1.0)
	# v0.6 nav: a toast never sits on the level-up card; while a card is up the toast line moves just under it
	var s_top := Layout.safe().position.y
	var toast_y := s_top + (62 if Layout.is_portrait() else 30)
	if _card != null and is_instance_valid(_card) and _card.visible:
		var cr := Rect2(_card.position, _card.size)
		if cr.intersects(Rect2(0, toast_y - 1, Layout.size().x, 12)) or toast_y > cr.position.y:
			toast_y = cr.end.y + 4
	_toast.position.y = toast_y
	# end v0.6 nav
	_hint_t -= delta
	if _hint_inputs < HINT_INPUTS:
		_hint_t = maxf(_hint_t, 1.0)  # hold at full until enough inputs have been made
	_hint.modulate.a = clampf(_hint_t / 1.0, 0.0, 0.85)
	_saved_t -= delta
	_saved.modulate.a = clampf(_saved_t / 0.4, 0.0, 1.0)
	if _stage_card:
		_stage_t -= delta
		_stage_card.modulate.a = clampf(_stage_t / 0.4, 0.0, 1.0)
		if _stage_t <= 0.0:
			_stage_card.queue_free()
			_stage_card = null
	if Game.weather == "rain" or _rain.get_meta(&"on", false):
		_rain.set_meta(&"on", Game.weather == "rain")
		_rain.queue_redraw()
	# level-up cards, one at a time
	if _card == null and not _cards.is_empty() and not _story_talk_up():  # v06-story: wait for the story talk
		_card = LevelUpCard.make(_cards.pop_front())
		_root.add_child(_card)
		_card.position = Vector2(140, Layout.safe().position.y + (90 if Layout.is_portrait() else 70))
		_card.custom_minimum_size = Vector2(200, 0)
		_card.modulate.a = 0.0
		_card.scale = Vector2(1, 1)
		create_tween().tween_property(_card, "modulate:a", 1.0, 0.15)
		_card_t = 3.2
		(func() -> void:
			if is_instance_valid(_card):
				_card.reset_size()
				_card.position.x = roundf((Layout.size().x - _card.size.x) / 2.0)).call_deferred()
		_refresh_party()
	if _card != null:
		# v06-story: a card already up hides and holds while a story talk is on screen
		var talk := _story_talk_up()
		_card.visible = not talk
		if not talk:
			_card_t -= delta
		if _card_t <= 0.0:
			var c := _card
			_card = null
			var tw := create_tween()
			tw.tween_property(c, "modulate:a", 0.0, 0.25)
			tw.tween_callback(c.queue_free)


const STAGE_PASSIVE := ["", "+5%% %s skill power", "+10%% bond with %s Popples", "+10%% Light Contract with %s Popples"]


## Resonance stage-up: a small card under the toast line, in the element's colour.
func _on_stage_up(el: int, stage: int) -> void:
	if _stage_card:
		_stage_card.queue_free()
	var col: Color = Elements.COLORS.get(el, UITheme.GOLD)
	var en := Elements.name_of(el)
	var card := PanelContainer.new()
	card.add_theme_stylebox_override("panel", UITheme.box(Color(UITheme.INK, 0.92), col, 1, 5))
	card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 2)
	card.add_child(v)
	var t1 := UITheme.label("Resonance  %s stage %d" % [en, stage], col)
	t1.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(t1)
	var t2 := UITheme.label(Game.gear.display_name if Game.gear else "", UITheme.PAPER)
	t2.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(t2)
	var t3 := UITheme.label(STAGE_PASSIVE[clampi(stage, 0, 3)] % en, UITheme.GOLD)
	t3.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(t3)
	var pips := Control.new()
	pips.custom_minimum_size = Vector2(0, 6)
	pips.draw.connect(func() -> void:
		var w := pips.size.x
		for i in 3:
			var r := Rect2(w / 2.0 - 16 + i * 12, 1, 8, 4)
			pips.draw_rect(r, col if i < stage else Color(col, 0.2)))
	v.add_child(pips)
	_root.add_child(card)
	card.reset_size()
	card.position = Vector2(roundf((Layout.size().x - card.size.x) / 2.0), Layout.safe().position.y + (74 if Layout.is_portrait() else 34))
	_stage_card = card
	_stage_t = 3.2
	if hero:
		hero.refresh_stats_if_needed()


func _draw_rain() -> void:
	if Game.weather != "rain":
		return
	var t := Time.get_ticks_msec() / 1000.0
	var vs := Layout.size()
	for i in 70:
		var x := fposmod(i * 37.7 + t * 40.0, vs.x)
		var y := fposmod(i * 53.3 + t * 260.0, vs.y)
		_rain.draw_rect(Rect2(round(x), round(y), 1, 4), Color(0.75, 0.88, 1.0, 0.35))


func _draw_bars() -> void:
	if hero == null:
		return
	var c := _bars
	# HP
	c.draw_rect(Rect2(0, 1, 96, 6), UITheme.INK)
	c.draw_rect(Rect2(1, 2, 94, 4), Color("2b2440"))
	c.draw_rect(Rect2(1, 2, 94.0 * hero.hp / maxf(1, hero.max_hp), 4), UITheme.HP)
	c.draw_rect(Rect2(1, 2, 94.0 * hero.hp / maxf(1, hero.max_hp), 1), UITheme.HP.lightened(0.4))
	# XP
	var need := Game.hero_xp_to_next()
	c.draw_rect(Rect2(0, 9, 96, 4), UITheme.INK)
	c.draw_rect(Rect2(1, 10, 94.0 * Game.hero_xp / maxf(1, need), 2), UITheme.XP)
	# Essence pips
	var e := int(Game.essence / 10.0)
	for i in 10:
		c.draw_rect(Rect2(1 + i * 6, 14, 4, 2), Color("b89cff") if i < e else Color("3a3050"))


const TILE := 22.0
const TILE_GAP := 5.0


## The Q / E / F strip, bottom right: square tiles in the skill's element colour, a radial cooldown sweep,
## the key on a corner badge and the evolution stage as pips (gold and pulsing when it can evolve).
## While mounted the strip dims and a mount chip shows above it.
func _draw_slots() -> void:
	if hero == null:
		return
	var touch := Game.wants_touch()  # the touch overlay draws its own skill buttons; only the chips show here
	var c := _slots
	var keys := ["Q", "E", "F"]
	var mounted := hero.is_mounted()
	var se := Layout.safe().end
	var x0 := se.x - 6.0 - (TILE * 3 + TILE_GAP * 2)
	var y0 := se.y - 8.0 - TILE - 5.0 - (34.0 if Layout.is_portrait() else 0.0)
	if touch:
		y0 = Layout.safe().position.y + 62.0  # under the Scroll / Bag / pause chips
	var f := UITheme.font()
	var pulse := 0.5 + 0.5 * sin(Time.get_ticks_msec() / 160.0)
	# backing plate
	if not touch:
		_draw_tiles(c, x0, y0, keys, mounted, f, pulse)
		_draw_dash_tile(c, Vector2(x0 - 10.0 - DASH_TILE, y0 + TILE - DASH_TILE), mounted, f)  # v0.6 live-combat
	if mounted:
		_draw_mount_chip(c, se, y0, f)
	elif _combo_t > 0.0:
		var w2 := UITheme.text_width(_combo_text, UITheme.bold())
		var a := clampf(_combo_t / 0.3, 0.0, 1.0)
		c.draw_string(UITheme.bold(), Vector2(se.x - 8 - w2, y0 - 9 - (1.1 - _combo_t) * 6.0), _combo_text, HORIZONTAL_ALIGNMENT_LEFT, -1, 9, Color(UITheme.XP, a))
	if Game.pet_buff_t > 0.0:
		c.draw_string(f, Vector2(x0 - 4, y0 - 22), "Banner %d" % int(ceil(Game.pet_buff_t)), HORIZONTAL_ALIGNMENT_LEFT, -1, 9, UITheme.LANTERN)
	if Game.skill_buff_t > 0.0:
		c.draw_string(f, Vector2(x0 + 40, y0 - 22), "Power up %d" % int(ceil(Game.skill_buff_t)), HORIZONTAL_ALIGNMENT_LEFT, -1, 9, UITheme.XP)


# v0.6 live-combat (v0.6.1): the dash key's own tile, smaller than the skills, left of the strip.
const DASH_TILE := 16.0


func _draw_dash_tile(c: Control, pos: Vector2, mounted: bool, f: Font) -> void:
	var sd := Game.skill(DashSlot.SLOT)
	if sd == null or hero.skill_cd.size() <= DashSlot.SLOT:
		return
	var r := Rect2(pos, Vector2(DASH_TILE, DASH_TILE))
	var cd: float = hero.skill_cd[DashSlot.SLOT]
	var ready := cd <= 0.0 and not mounted
	c.draw_rect(r.grow(3.0), Color(UITheme.INK, 0.72))
	c.draw_rect(r, Color("2b2a55") if ready else Color("1c1830"))
	SkillIcon.draw(c, sd.kind, r.get_center(), 5.0, sd.icon_color if ready else Color(sd.icon_color, 0.4))
	if cd > 0.0:
		_draw_sweep(c, r, clampf(cd / maxf(0.01, Game.dash_cooldown(sd)), 0.0, 1.0))
	c.draw_rect(r, Color(UITheme.SP, 0.9) if ready else Color(UITheme.SP, 0.4), false, 1.0)
	var kb := Rect2(r.position + Vector2(-3, -3), Vector2(8, 8))
	c.draw_rect(kb, UITheme.INK)
	c.draw_rect(kb, Color(UITheme.GOLD, 0.8), false, 1.0)
	c.draw_string(f, kb.position + Vector2(4.0 - UITheme.text_width("R") / 2.0, 7), "R", HORIZONTAL_ALIGNMENT_LEFT, -1, 9, UITheme.GOLD)


func _draw_mount_chip(c: Control, se: Vector2, y0: float, f: Font) -> void:
	var m := MountRules.display_name(hero.mount_id)
	var t := ("Riding %s   M to get off" % m) if not Game.wants_touch() else ("Riding %s   M: off" % m)
	var w := UITheme.text_width(t)
	c.draw_rect(Rect2(se.x - 10 - w, y0 - 17, w + 6, 11), Color(UITheme.INK, 0.8))
	c.draw_string(f, Vector2(se.x - 7 - w, y0 - 9), t, HORIZONTAL_ALIGNMENT_LEFT, -1, 9, UITheme.SP)


func _draw_tiles(c: Control, x0: float, y0: float, keys: Array, mounted: bool, f: Font, pulse: float) -> void:
	c.draw_rect(Rect2(x0 - 4, y0 - 4, TILE * 3 + TILE_GAP * 2 + 8, TILE + 14), Color(UITheme.INK, 0.72))
	c.draw_rect(Rect2(x0 - 4, y0 - 4, TILE * 3 + TILE_GAP * 2 + 8, 1), Color(UITheme.LANTERN, 0.7))
	for i in 3:
		var sd := Game.skill(i)
		var r := Rect2(x0 + i * (TILE + TILE_GAP), y0, TILE, TILE)
		var center := r.get_center()
		if sd == null:
			c.draw_rect(r, Color("1c1830", 0.8))
			c.draw_rect(r, Color(UITheme.EDGE, 0.6), false, 1.0)
			continue
		var el: Color = Elements.COLORS.get(sd.element, sd.icon_color)
		var cd: float = hero.skill_cd[i]
		var full := Game.skill_cooldown(sd)
		var ready := cd <= 0.0 and not mounted
		c.draw_rect(r, Color("2b2a55") if ready else Color("1c1830"))
		c.draw_rect(Rect2(r.position + Vector2(1, 1), Vector2(TILE - 2, 1)), Color(el, 0.35))
		SkillIcon.draw(c, sd.kind, center, 7.0, sd.icon_color if ready else Color(sd.icon_color, 0.4))
		if cd > 0.0:
			_draw_sweep(c, r, clampf(cd / maxf(0.01, full), 0.0, 1.0))
			var s := str(int(ceil(cd)))
			c.draw_string(UITheme.bold(), Vector2(center.x - UITheme.text_width(s, UITheme.bold()) / 2.0, center.y + 3), s, HORIZONTAL_ALIGNMENT_LEFT, -1, 9, UITheme.PAPER)
		c.draw_rect(r, el if ready else Color(el, 0.45), false, 1.0)
		# key badge
		var kb := Rect2(r.position + Vector2(-3, -3), Vector2(8, 8))
		c.draw_rect(kb, UITheme.INK)
		c.draw_rect(kb, Color(UITheme.GOLD, 0.8), false, 1.0)
		c.draw_string(f, kb.position + Vector2(4.0 - UITheme.text_width(keys[i]) / 2.0, 7), keys[i], HORIZONTAL_ALIGNMENT_LEFT, -1, 9, UITheme.GOLD)
		# stage pips
		var stage := Game.skill_progress.get_stage(sd.id)
		var evo := Game.skill_progress.can_evolve(sd.id, Game.hero_level)
		for k in SkillProgress.max_stage():
			var pr := Rect2(center.x - 7.5 + k * 5.5, r.end.y + 2.5, 4, 2)
			var on := k < stage
			var pc := UITheme.GOLD if on else Color(UITheme.MUTED, 0.3)
			if evo and k == stage:
				pc = Color(UITheme.XP, 0.4 + 0.6 * pulse)
			c.draw_rect(pr, pc)


## A clock sweep over a tile: `frac` of the tile (from 12 o'clock, clockwise) is still cooling down.
static func _draw_sweep(c: CanvasItem, r: Rect2, frac: float) -> void:
	if frac <= 0.0:
		return
	var center := r.get_center()
	var pts := PackedVector2Array([center])
	var steps := maxi(2, int(ceil(frac * 32.0)))
	var start := -PI / 2.0 + TAU * (1.0 - frac)
	for k in steps + 1:
		var a := start + TAU * frac * k / steps
		var d := Vector2(cos(a), sin(a))
		var m := maxf(absf(d.x), absf(d.y))
		pts.append(center + d / m * (r.size.x / 2.0))  # project onto the square
	c.draw_colored_polygon(pts, Color(0.04, 0.02, 0.08, 0.62))


## The hold-M mount wheel: owned mounts in a ring around the hero; greyed when the spot does not fit.
func _draw_wheel() -> void:
	if hero == null or not hero.wheel_open or hero.wheel_items.is_empty():
		return
	var c := _wheel
	var center := _wheel_center()
	var n := hero.wheel_items.size()
	c.draw_circle(center, 44, Color(UITheme.INK, 0.55))
	c.draw_arc(center, 44, 0, TAU, 48, Color(UITheme.LANTERN, 0.5), 1.0)
	var f := UITheme.font()
	for i in n:
		var it: Dictionary = hero.wheel_items[i]
		var id := String(it["id"])
		var ok := bool(it["ok"])
		var p := _wheel_slot(i)
		var sel := i == hero.wheel_sel
		c.draw_circle(p, 15.0, Color("2b2a55") if sel else Color("1c1830"))
		c.draw_arc(p, 15.0, 0, TAU, 24, UITheme.FOCUS if sel else Color(UITheme.EDGE, 0.8), 1.0 if not sel else 1.5)
		var tex := _mount_portrait(id)
		if tex:
			var sz := SheetLoader.portrait_size(tex)
			c.draw_texture_rect(tex, Rect2((p - sz / 2.0).round(), sz), false, Color(1, 1, 1, 1.0 if ok else 0.35))
		var nm := MountRules.display_name(id)
		var col := UITheme.GOLD if sel else UITheme.PAPER
		if not ok:
			col = UITheme.MUTED
		var tw := UITheme.text_width(nm)
		c.draw_rect(Rect2(p.x - tw / 2.0 - 2, p.y + 15, tw + 4, 10), Color(UITheme.INK, 0.85))
		c.draw_string(f, Vector2(p.x - tw / 2.0, p.y + 23), nm, HORIZONTAL_ALIGNMENT_LEFT, -1, 9, col)
	var hint := MountRules.wheel_hint(Game.wants_touch())
	var hw := UITheme.text_width(hint)
	c.draw_rect(Rect2(center.x - hw / 2.0 - 3, center.y + 60, hw + 6, 11), Color(UITheme.INK, 0.85))
	c.draw_string(f, Vector2(center.x - hw / 2.0, center.y + 68), hint, HORIZONTAL_ALIGNMENT_LEFT, -1, 9, UITheme.PAPER)


func _wheel_center() -> Vector2:
	return hero.get_global_transform_with_canvas().origin + Vector2(0, -16)


## Wheel slot i's centre (UI units): the slots sit on a ring of radius 32 starting at the top.
func _wheel_slot(i: int) -> Vector2:
	var a := -PI / 2.0 + TAU * i / maxi(1, hero.wheel_items.size())
	return _wheel_center() + Vector2(cos(a), sin(a)) * 32.0


## v0.5 lane C: a tap or click on a wheel slot picks that mount (single tap; touch keeps the wheel open for it).
func _input(event: InputEvent) -> void:
	if hero == null or not hero.wheel_open:
		return
	var p := Vector2.INF
	if event is InputEventScreenTouch and (event as InputEventScreenTouch).pressed:
		p = (event as InputEventScreenTouch).position
	elif event is InputEventMouseButton and (event as InputEventMouseButton).pressed and (event as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT:
		p = (event as InputEventMouseButton).position
	if p == Vector2.INF:
		return
	# input positions arrive in UI units (the root stretch is undone before _input), like touch_controls._to_ui
	for i in hero.wheel_items.size():
		if p.distance_to(_wheel_slot(i)) <= 17.0:
			get_viewport().set_input_as_handled()
			hero.choose_wheel(i)
			return


## A small side-view icon of a mount for the wheel: its idle_e frame cropped to the art and scaled to fit 26 x 26
## UI units at native 960x540 pixels (texture meta px_scale 0.5).
func _mount_portrait(id: String) -> Texture2D:
	if _portraits.has(id):
		return _portraits[id]
	var path := String(MountRules.info(id).get("sheet", ""))
	var tex: Texture2D = null
	if path != "":
		var meta: Dictionary = SheetLoader.load_sheet(path)["metas"][0]
		var anims: Dictionary = meta["anims"]
		var anim := "idle_e" if anims.has("idle_e") else String(anims.keys()[0])
		var f: Dictionary = meta["frames"][int(anims[anim]["frames"][0])]
		var img := (load(path) as Texture2D).get_image()
		var cell := img.get_region(Rect2i(int(f["x"]), int(f["y"]), int(f["w"]), int(f["h"])))
		var used := cell.get_used_rect()
		if used.size.x > 0:
			cell = cell.get_region(used)
		var k := 52.0 / float(maxi(cell.get_width(), cell.get_height()))
		cell.resize(maxi(1, int(cell.get_width() * k)), maxi(1, int(cell.get_height() * k)), Image.INTERPOLATE_BILINEAR)
		tex = ImageTexture.create_from_image(cell)
		tex.set_meta(&"px_scale", 0.5)
	_portraits[id] = tex
	return tex


# v06-story: level-up cards wait while a story talk or beat card is on screen (it would sit on top of it on phones).
func _story_talk_up() -> bool:
	var w := get_tree().current_scene
	var st: Object = w.get(&"story") if w else null
	return st != null and st.has_method(&"mode") and String(st.call(&"mode")) != ""


## v06-story: the story talk pauses the tree (so _process stops): StoryDirector calls this when a talk opens.
func story_hold() -> void:
	if _card != null:
		_card.visible = false
