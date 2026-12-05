class_name ContractPanel
extends CanvasLayer
## The Light Contract readout and cast (port of the Phaser v4.1 UI; rules in Contract / app/docs/SYSTEMS.md 7).
## Space near a downed wild Popple opens it: compatibility, Knowledge / Explored / Essence meters, the chance and
## advice. J / Space / Enter offers the contract (a circle of light glyphs draws for 1.8 s), K / Esc leaves.

signal finished(w: WildPopple, ok: bool, attempted: bool)

var _w: WildPopple
var _chk: Dictionary
var _root: Control
var _panel: PanelContainer
var _body: VBoxContainer
var _busy := false
var _open := false
var _casting := false
var _cast_t := 0.0
var _skip_cast := false
var _ceremony: ContractCeremony
## v0.6 systems lane: the one-step offer. `force_chance` >= 0 overrides the roll's chance (tests and shots only).
var force_chance := -1.0
var last_info: Dictionary = {}


func _ready() -> void:
	layer = 30
	process_mode = Node.PROCESS_MODE_ALWAYS
	_root = Control.new()
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.theme = UITheme.get_theme()
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_root)
	_panel = PanelContainer.new()
	_panel.add_theme_stylebox_override("panel", UITheme.card(UITheme.GOLD))
	_panel.position = Vector2(110, 52)
	_panel.custom_minimum_size = Vector2(260, 0)
	_root.add_child(_panel)
	_body = VBoxContainer.new()
	_body.add_theme_constant_override("separation", 3)
	_panel.add_child(_body)
	_panel.visible = false


func open(w: WildPopple) -> void:
	_w = w
	_open = true
	# v0.5: centred on the visible rect (portrait is 270 wide, so the 260 card nearly fills it)
	_panel.position = Vector2(roundf((Layout.size().x - 260.0) / 2.0), Layout.safe().position.y + (90.0 if Layout.is_portrait() else 52.0))
	_busy = false
	var nm := w.popple.display_name() if w.popple else String(w.species_id).capitalize()
	var sp: PoppleSpecies = w.popple.species if w.popple else Game.db.get_species(w.species_id)
	_chk = Contract.check(nm, Game.knowledge.get_k(String(w.species_id)), Game.exploration.frac(), Game.essence, Game.area_name().trim_suffix(" docks"), Game.compat_mult(sp))  # v0.6 environment: the area name
	for c in _body.get_children():
		c.queue_free()
	_body.add_child(UITheme.label("Light Contract", UITheme.GOLD))
	_body.add_child(UITheme.label("%s  Lv %d" % [nm, w.level], UITheme.PAPER))
	var lab := UITheme.label(_chk["label"], Color("bfe6ff"))
	lab.autowrap_mode = TextServer.AUTOWRAP_WORD
	lab.custom_minimum_size = Vector2(252, 0)
	_body.add_child(lab)
	_body.add_child(_meter("Knowledge", _chk["knowledge"], 100.0, Color("ffd27a")))
	_body.add_child(_meter("Explored", minf(100.0, _chk["explore_pct"] / 40.0 * 100.0), 100.0, Color("8fe08a"), "%d%%" % _chk["explore_pct"]))
	_body.add_child(_meter("Essence", _chk["essence"], 100.0, Color("b89cff"), "%d/%d" % [int(_chk["essence"]), int(Contract.ESSENCE["contract_cost"])]))
	var ch := UITheme.label("Chance %d%%" % int(round(_chk["chance"] * 100.0)), UITheme.GOLD, 2)
	_body.add_child(ch)
	for a in _chk["advice"]:
		var al := UITheme.label("- " + a, UITheme.MUTED)
		al.autowrap_mode = TextServer.AUTOWRAP_WORD
		al.custom_minimum_size = Vector2(252, 0)
		_body.add_child(al)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	_body.add_child(row)
	var offer := _button("Offer  [Space]", _offer)
	var leave := _button("Leave  [K]", _leave)
	row.add_child(offer)
	row.add_child(leave)
	_panel.visible = true
	_panel.modulate.a = 0.0
	create_tween().tween_property(_panel, "modulate:a", 1.0, 0.15)


## v0.6: one prompt, one step. Offers the contract right away with the chance the window shows
## (ContractWindow.chance via WildPopple.contract_info); no readout to confirm first.
func offer_now(w: WildPopple) -> void:
	if _busy or not is_instance_valid(w):
		return
	_w = w
	_open = false
	last_info = w.contract_info().duplicate()
	_chk = {"chance": force_chance if force_chance >= 0.0 else float(last_info["chance"])}
	print("[popple] contract offer %s chance %d%%" % [w.species_id, int(round(float(_chk["chance"]) * 100.0))])
	_offer()


func _button(t: String, cb: Callable) -> Button:
	var b := Button.new()
	b.text = t
	b.focus_mode = Control.FOCUS_NONE
	b.custom_minimum_size = Vector2(100, 15)
	b.pressed.connect(cb)
	return b


func _meter(name: String, v: float, mx: float, col: Color, txt: String = "") -> Control:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 4)
	var l := UITheme.label(name, UITheme.PAPER)
	l.custom_minimum_size = Vector2(70, 9)
	row.add_child(l)
	var bar := Control.new()
	bar.custom_minimum_size = Vector2(120, 9)
	bar.draw.connect(func() -> void:
		bar.draw_rect(Rect2(0, 2, 120, 6), UITheme.INK)
		bar.draw_rect(Rect2(1, 3, 118, 4), Color("2b2440"))
		bar.draw_rect(Rect2(1, 3, 118.0 * clampf(v / mx, 0.0, 1.0), 4), col)
		bar.draw_rect(Rect2(1, 3, 118.0 * clampf(v / mx, 0.0, 1.0), 1), col.lightened(0.4)))
	row.add_child(bar)
	row.add_child(UITheme.label(txt if txt != "" else str(int(v)), UITheme.MUTED))
	return row


func _unhandled_input(event: InputEvent) -> void:
	if not _open or _busy:
		return
	if event.is_action_pressed(&"interact") or event.is_action_pressed(&"attack") or event.is_action_pressed(&"confirm"):
		get_viewport().set_input_as_handled()
		_offer()
	elif event.is_action_pressed(&"dodge") or event.is_action_pressed(&"cancel"):
		get_viewport().set_input_as_handled()
		_leave()


func _leave() -> void:
	if _busy:
		return
	_close()
	finished.emit(_w, false, false)


func _close() -> void:
	_open = false
	_panel.visible = false


## The roll is taken at cast time; the glyph circle draws for 1.8 s, then it holds or breaks free.
## v0.5 lane C: then the contract animation plays (ContractCeremony: the Essence spiral, the ring of light and the
## name card, or a gentle fizzle). A tap or key skips the circle and the animation; the result is applied first.
func _offer() -> void:
	if _busy or not is_instance_valid(_w):
		return
	_busy = true
	_panel.visible = false
	var ok := Game.rng.randf() < float(_chk["chance"])
	var t: float = Contract.CAPTURE["contract_time"]
	var fx: Array = [
		SkillFX.spawn(_w.get_parent(), "root", _w.global_position, {"life": t, "r1": 18.0, "color": Color("ffe2a8"), "add": true, "z": 1}),
		SkillFX.spawn(_w.get_parent(), "ring", _w.global_position, {"life": t, "r0": 28.0, "r1": 12.0, "color": Color("fff3c8")}),
	]
	Events.toast.emit("The light draws a contract circle...")
	_casting = true
	_cast_t = 0.0
	_skip_cast = false
	while _cast_t < t and not _skip_cast and is_instance_valid(_w):
		await get_tree().process_frame
		_cast_t += get_process_delta_time()
	_casting = false
	if _skip_cast:
		for f in fx:
			if is_instance_valid(f):
				f.queue_free()
	if not is_instance_valid(_w):
		_busy = false  # v0.6 systems: offer_now() skips open(), so the offer clears its own busy flag
		_close()
		finished.emit(null, false, false)  # the world unlocks the hero
		return
	var nm := _w.popple.display_name() if _w.popple else "Popple"
	var where := ""
	if ok:
		Game.add_essence(-Contract.ESSENCE["contract_cost"])
		var p := Popple.create(Game.db.get_species(_w.species_id), _w.level)
		p.hp = maxi(1, int(round(p.max_hp() * Contract.CAPTURE["join_hp"])))
		p.bond = Contract.BOND["contracted"]
		where = Game.party.add(p)
		var first := not Game.contracted.has(String(_w.species_id))
		if first:
			Game.contracted.append(String(_w.species_id))
		Game.award_contract_xp(_w.level, first)  # v0.6 systems: contracts pay XP (more for a new species)
		Events.toast.emit("The contract holds! %s joins %s" % [nm, "your party" if where == "party" else "the Harvest"])
	else:
		Game.add_essence(-Contract.ESSENCE["fail_cost"])
		Events.toast.emit("%s breaks free!" % nm)
	var hero := get_tree().get_first_node_in_group(&"player") as Node2D
	if hero and not _skip_cast:
		if _ceremony == null:
			_ceremony = ContractCeremony.new()
			add_child(_ceremony)
		await _ceremony.play(_w, hero, ok, {"name": nm, "level": _w.level, "species": Game.db.get_species(_w.species_id), "where": where})
	if ok and is_instance_valid(_w):
		SkillFX.spawn(_w.get_parent(), "burst", _w.global_position + Vector2(0, -6), {"life": 0.6, "r0": 4.0, "r1": 30.0, "color": Color("ffe2a8")})
	_busy = false  # v0.6 systems (see above): the next calm Popple can be offered a contract
	_close()
	finished.emit(_w, ok, true)


## A tap or key during the glyph circle skips the circle and the animation.
func _input(event: InputEvent) -> void:
	if not _casting or _cast_t < Ceremony.SKIP_GUARD:
		return
	var press := (event is InputEventKey and (event as InputEventKey).pressed and not (event as InputEventKey).echo) \
		or (event is InputEventMouseButton and (event as InputEventMouseButton).pressed) \
		or (event is InputEventScreenTouch and (event as InputEventScreenTouch).pressed) \
		or (event is InputEventJoypadButton and (event as InputEventJoypadButton).pressed)
	if press:
		get_viewport().set_input_as_handled()
		_skip_cast = true
		print("[popple] contract circle skipped")
