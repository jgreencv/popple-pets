extends CanvasLayer
## World HUD: hero card (name, Lv, HP, XP), Essence, party, the 3 skill slots (Q / E / F) with cooldown rings,
## toasts, the Light Contract prompt, level-up cards and the controls hint bar.

const HINT := "J ATK  K DODGE  QEF SKILLS  L POPPLES  TAB SCROLL  I BAG  ESC MENU  H CONTROLS"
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


func _ready() -> void:
	layer = 10
	_root = Control.new()
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.theme = UITheme.get_theme()
	add_child(_root)
	var card := PanelContainer.new()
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
	Events.resonance_stage_up.connect(_on_stage_up)
	Events.toast.connect(_on_toast)
	Events.levelups_ready.connect(_show_levelups)
	Events.saved.connect(func() -> void: _saved_t = 1.6)


func _unhandled_input(event: InputEvent) -> void:
	if event.is_pressed() and not event.is_echo() and (event is InputEventKey or event is InputEventJoypadButton or event is InputEventScreenTouch):
		_hint_inputs += 1


func bind(h: Hero) -> void:
	hero = h
	_refresh_party()
	if Game.wants_touch():
		_hint.visible = false


func _refresh_party() -> void:
	var names: PackedStringArray = []
	for p in Game.party.team:
		names.append("%s %d" % [p.display_name(), p.level])
	_party.text = "  ".join(names).to_upper()
	if hero:
		_name.text = Game.hero_name().to_upper()
		_lv.text = ("LV %d  %s" % [Game.hero_level, Game.class_name_str()]).to_upper() if Game.race == "hunfolk" \
			else ("LV %d  %s %s" % [Game.hero_level, Game.race_name(), Game.class_name_str()]).to_upper()


func _on_toast(text: String) -> void:
	_toast.text = text.to_upper()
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
		var w := get_tree().current_scene
		var near: Variant = w.call(&"downed_near") if w and w.has_method(&"downed_near") else null
		_prompt.text = "SPACE  LIGHT CONTRACT" if near != null and not hero.input_locked else ""
		_party.position.y = 4 + int((_bars.get_parent().get_parent() as Control).size.y) + 2
	_toast_t -= delta
	_toast.modulate.a = clampf(_toast_t / 0.4, 0.0, 1.0)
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
	if _card == null and not _cards.is_empty():
		_card = LevelUpCard.make(_cards.pop_front())
		_root.add_child(_card)
		_card.position = Vector2(140, 70)
		_card.custom_minimum_size = Vector2(200, 0)
		_card.modulate.a = 0.0
		_card.scale = Vector2(1, 1)
		create_tween().tween_property(_card, "modulate:a", 1.0, 0.15)
		_card_t = 2.6
		_refresh_party()
	if _card != null:
		_card_t -= delta
		if _card_t <= 0.0:
			var c := _card
			_card = null
			var tw := create_tween()
			tw.tween_property(c, "modulate:a", 0.0, 0.25)
			tw.tween_callback(c.queue_free)


const STAGE_PASSIVE := ["", "+5%% %s SKILL POWER", "+10%% BOND WITH %s POPPLES", "+10%% LIGHT CONTRACT WITH %s POPPLES"]


## Resonance stage-up: a small card under the toast line, in the element's colour.
func _on_stage_up(el: int, stage: int) -> void:
	if _stage_card:
		_stage_card.queue_free()
	var col: Color = Elements.COLORS.get(el, UITheme.GOLD)
	var en := Elements.name_of(el).to_upper()
	var card := PanelContainer.new()
	card.add_theme_stylebox_override("panel", UITheme.box(Color(UITheme.INK, 0.92), col, 1, 5))
	card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 2)
	card.add_child(v)
	var t1 := UITheme.label("RESONANCE  %s STAGE %d" % [en, stage], col)
	t1.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(t1)
	var t2 := UITheme.label(Game.gear.display_name.to_upper() if Game.gear else "", UITheme.PAPER)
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
	card.position = Vector2(roundf((480 - card.size.x) / 2.0), 44)
	_stage_card = card
	_stage_t = 3.2
	if hero:
		hero.refresh_stats_if_needed()


func _draw_rain() -> void:
	if Game.weather != "rain":
		return
	var t := Time.get_ticks_msec() / 1000.0
	for i in 70:
		var x := fposmod(i * 37.7 + t * 40.0, 480.0)
		var y := fposmod(i * 53.3 + t * 260.0, 270.0)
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
	var need := Stats.xp_to_next(Game.hero_level)
	c.draw_rect(Rect2(0, 9, 96, 4), UITheme.INK)
	c.draw_rect(Rect2(1, 10, 94.0 * Game.hero_xp / maxf(1, need), 2), UITheme.XP)
	# Essence pips
	var e := int(Game.essence / 10.0)
	for i in 10:
		c.draw_rect(Rect2(1 + i * 6, 14, 4, 2), Color("b89cff") if i < e else Color("3a3050"))


## Three round slots, bottom right, with key hints and a sweeping cooldown ring.
func _draw_slots() -> void:
	if hero == null:
		return
	var c := _slots
	var keys := ["Q", "E", "F"]
	var touch := Game.wants_touch()
	if touch:
		return  # the touch overlay draws its own skill buttons with cooldown rings
	for i in 3:
		var sd := Game.skill(i)
		if sd == null:
			continue
		var center := Vector2(392 + i * 30, 236) if not touch else Vector2(28 + i * 26, 70)
		var r := 11.0
		var cd := hero.skill_cd[i]
		var ready := cd <= 0.0
		c.draw_circle(center, r + 2, Color(UITheme.INK, 0.85))
		c.draw_circle(center, r, Color("2b2a55", 0.9) if ready else Color("1c1830", 0.9))
		SkillIcon.draw(c, sd.kind, center, 7.0, sd.icon_color if ready else Color(sd.icon_color, 0.35))
		if ready:
			c.draw_arc(center, r + 1, 0, TAU, 24, Color(sd.icon_color, 0.9), 1.0)
		else:
			var frac := 1.0 - cd / maxf(0.01, sd.cooldown)
			c.draw_arc(center, r + 1, -PI / 2.0, -PI / 2.0 + TAU * frac, 24, UITheme.PAPER, 2.0)
			var s := str(int(ceil(cd)))
			c.draw_string(UITheme.font(), center + Vector2(-UITheme.text_width(s) / 2.0, 3), s, HORIZONTAL_ALIGNMENT_LEFT, -1, 9, UITheme.PAPER)
		if not touch:
			c.draw_string(UITheme.font(), center + Vector2(-3, r + 11), keys[i], HORIZONTAL_ALIGNMENT_LEFT, -1, 9, UITheme.GOLD)
	if Game.pet_buff_t > 0.0:
		c.draw_string(UITheme.font(), Vector2(372, 214), "BANNER %d" % int(ceil(Game.pet_buff_t)), HORIZONTAL_ALIGNMENT_LEFT, -1, 9, UITheme.LANTERN)
