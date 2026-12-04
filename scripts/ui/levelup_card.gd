class_name LevelUpCard
extends PanelContainer
## "LEVEL UP!" card: name, Lv from > to, stat gains, with a gold flash and sparkles.
## Used by the field HUD (after a wild Popple goes down) and the dojo victory card.

var entry: Dictionary
var _t := 0.0


static func make(p_entry: Dictionary) -> LevelUpCard:
	var c := LevelUpCard.new()
	c.entry = p_entry
	return c


func _ready() -> void:
	add_theme_stylebox_override("panel", UITheme.card(UITheme.GOLD, 0.95))
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 2)
	add_child(v)
	var title := UITheme.label("Level up!", UITheme.GOLD, 2)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(title)
	var nm := UITheme.label("%s   Lv %d > %d" % [entry["name"], entry["from"], entry["to"]], UITheme.PAPER)
	nm.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(nm)
	var grid := GridContainer.new()
	grid.columns = 5
	grid.add_theme_constant_override("h_separation", 8)
	v.add_child(grid)
	var gains: Dictionary = entry["gains"]
	for k in ["HP", "POW", "GRD", "SPR", "SPD"]:
		var cell := VBoxContainer.new()
		cell.add_theme_constant_override("separation", 0)
		var a := UITheme.label(k, UITheme.MUTED)
		a.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		cell.add_child(a)
		var b := UITheme.label("+%d" % int(gains.get(k, 0)), UITheme.HP if int(gains.get(k, 0)) > 0 else UITheme.MUTED)
		b.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		cell.add_child(b)
		grid.add_child(cell)


func _process(delta: float) -> void:
	_t += delta
	queue_redraw()


func _draw() -> void:
	# sparkles orbiting the card edge for the first second
	if _t > 1.2:
		return
	var a := 1.0 - _t / 1.2
	for i in 8:
		var ang := _t * 3.0 + i * TAU / 8.0
		var p := size / 2.0 + Vector2(cos(ang) * (size.x / 2.0 + 4.0), sin(ang) * (size.y / 2.0 + 4.0))
		draw_rect(Rect2(p.round(), Vector2(2, 2)), Color(1.0, 0.9, 0.6, a))
