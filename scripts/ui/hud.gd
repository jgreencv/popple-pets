extends CanvasLayer
## World HUD: hero HP, party list, toasts and a controls hint that fades out.

var hero: Hero
var _hp_label: Label
var _bar: ColorRect
var _bar_bg: ColorRect
var _toast: Label
var _toast_t := 0.0
var _hint: Label
var _hint_t := 9.0


func _ready() -> void:
	layer = 10
	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.theme = UITheme.get_theme()
	add_child(root)
	_hp_label = Label.new()
	_hp_label.position = Vector2(6, 3)
	root.add_child(_hp_label)
	_bar_bg = ColorRect.new()
	_bar_bg.color = UITheme.INK
	_bar_bg.position = Vector2(6, 15)
	_bar_bg.size = Vector2(52, 4)
	root.add_child(_bar_bg)
	_bar = ColorRect.new()
	_bar.color = Color("8fe08a")
	_bar.position = Vector2(7, 16)
	_bar.size = Vector2(50, 2)
	root.add_child(_bar)
	var party := Label.new()
	party.position = Vector2(6, 21)
	var names: PackedStringArray = []
	for p in Game.party.team:
		names.append("%s Lv%d" % [p.display_name(), p.level])
	party.text = "  ".join(names)
	party.modulate = Color(1, 1, 1, 0.85)
	root.add_child(party)
	_toast = Label.new()
	_toast.position = Vector2(140, 40)
	_toast.size = Vector2(200, 12)
	_toast.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_toast.add_theme_color_override("font_color", Color("ffe9b0"))
	root.add_child(_toast)
	_hint = Label.new()
	_hint.position = Vector2(0, 256)
	_hint.size = Vector2(480, 12)
	_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_hint.text = "MOVE WASD   RUN SHIFT   DODGE C/K   ATTACK SPACE   PETS F   DOJO: walk to the gate"
	_hint.add_theme_font_size_override("font_size", 7)
	root.add_child(_hint)
	Events.toast.connect(_on_toast)


func bind(h: Hero) -> void:
	hero = h
	var cls: String = HeroClass.CLASSES[HeroClass.for_hero(h.hero_id)]["name"]
	_hp_label.text = "%s  %s" % [h.hero_id.to_upper(), cls.to_upper()]


func _on_toast(text: String) -> void:
	_toast.text = text
	_toast_t = 2.2


func _process(delta: float) -> void:
	if hero:
		_bar.size.x = 50.0 * float(hero.hp) / float(maxi(1, hero.max_hp))
	_toast_t -= delta
	_toast.modulate.a = clampf(_toast_t / 0.4, 0.0, 1.0)
	_hint_t -= delta
	_hint.modulate.a = clampf(_hint_t / 1.0, 0.0, 0.9)
