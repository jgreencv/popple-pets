class_name HarvestScreen
extends CanvasLayer
## v0.5 Harvest Market v1 screen (docs/ROADMAP-v0.5.md step 10). Three views on one paper panel:
##   harvest: every site in the region as a card. Tap an idle site to pick a crew, tap a finished one to collect.
##   pick:    the Popples that can work, with their fit for the job. Tap to add or remove (up to 3), then Send.
##   market:  your Harvest Market stall. Each stack of goods sells for the regional price (scarce goods earn more).
## Opened from the Popple Scroll's Harvest tab for now; later from a market stall in town (open() pauses the game
## when nothing else has). Touch: single taps, the list drags to scroll. Keyboard / pad: W / S (or arrows) move,
## A / D switch Harvest and Market, J / Enter use, K / Esc back. Reflows for portrait and landscape via Layout.

signal closed

const PAPER := Color("f3e2c0")
const PAPER_HI := Color("fff3dc")
const INK := Color("2a1a2a")
const INK_SOFT := Color("6a4a5a")
const RED := Color("b8443a")
const GREEN := Color("4f7a3a")

var view := "harvest"  ## harvest | pick | market
var site_id := ""  ## pick: the site the crew goes to
var picked: Array[int] = []  ## pick: uids
var _paused_by_me := false
var _root: Control
var _panel: PanelContainer
var _list: Container
var _scroll: ScrollContainer
var _title: Label
var _petals: Label
var _foot: Label
var _msg := ""
var _focus_key := ""


func _ready() -> void:
	layer = 45
	process_mode = Node.PROCESS_MODE_ALWAYS
	_root = Control.new()
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.theme = UITheme.get_theme()
	_root.visible = false
	add_child(_root)
	var dim := ColorRect.new()
	dim.color = Color(0.1, 0.07, 0.125, 0.6)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_STOP
	_root.add_child(dim)
	Layout.changed.connect(func(_m: String) -> void: _rebuild())
	get_tree().root.size_changed.connect(func() -> void:
		if is_open():
			_rebuild())


func is_open() -> bool:
	return _root != null and _root.visible


## `p_view`: harvest | market.
func open(p_view: String = "harvest") -> void:
	view = p_view if p_view in ["harvest", "market"] else "harvest"
	picked.clear()
	_msg = ""
	_focus_key = ""
	_root.visible = true
	if not get_tree().paused:
		get_tree().paused = true
		_paused_by_me = true
	_rebuild()


func close() -> void:
	_root.visible = false
	if _paused_by_me:
		get_tree().paused = false
		_paused_by_me = false
	closed.emit()


func _portrait() -> bool:
	return Layout.is_portrait()


# ---------- styles ----------

func _box(bg: Color, border: Color, bw := 1, pad := 4) -> StyleBoxFlat:
	var s := UITheme.box(bg, border, bw, pad)
	return s


func _style_button(b: Button, accent := INK_SOFT) -> void:
	b.add_theme_stylebox_override("normal", _box(Color(INK, 0.07), Color(accent, 0.6)))
	b.add_theme_stylebox_override("hover", _box(Color(INK, 0.12), RED))
	b.add_theme_stylebox_override("pressed", _box(Color(INK, 0.2), RED))
	b.add_theme_stylebox_override("focus", _box(Color(0, 0, 0, 0), RED, 2))
	b.add_theme_stylebox_override("disabled", _box(Color(INK, 0.03), Color(INK, 0.2)))
	b.add_theme_font_override("font", UITheme.ink_font())
	b.add_theme_font_size_override("font_size", UITheme.FONT_PX)
	for k in ["font_color", "font_hover_color", "font_focus_color", "font_pressed_color", "font_hover_pressed_color"]:
		b.add_theme_color_override(k, INK)
	b.add_theme_color_override("font_disabled_color", Color(INK, 0.4))
	b.focus_mode = Control.FOCUS_ALL


func _button(text: String, key: String, act: Callable, min_h := 0.0, accent := INK_SOFT) -> Button:
	var b := Button.new()
	b.text = text
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	b.clip_text = true
	b.custom_minimum_size.y = min_h if min_h > 0.0 else (28.0 if _portrait() else 22.0)
	b.set_meta(&"key", key)
	_style_button(b, accent)
	b.pressed.connect(func() -> void:
		_focus_key = key
		act.call())
	return b


func _label(text: String, col := INK, is_bold := false) -> Label:
	var l := UITheme.label(text, col, 1, is_bold)
	l.add_theme_font_override("font", UITheme.bold_ink() if is_bold else UITheme.ink_font())
	return l


# ---------- build ----------

func _rebuild() -> void:
	if not is_open():
		return
	if _panel:
		_panel.queue_free()
	_panel = PanelContainer.new()
	var ps := _box(PAPER, INK, 1, 6)
	ps.border_width_top = 3
	ps.border_color = Color("4a2620")
	_panel.add_theme_stylebox_override("panel", ps)
	if _portrait():
		var sa := Layout.safe()
		_panel.position = sa.position + Vector2(8, 10)
		_panel.size = sa.size - Vector2(16, 20)
	else:
		var vs := Layout.size()
		_panel.size = Vector2(440, 250)
		_panel.position = ((vs - _panel.size) / 2.0).round()
	_root.add_child(_panel)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 4)
	_panel.add_child(v)
	# header: title, petals, close
	var head := HBoxContainer.new()
	v.add_child(head)
	_title = _label("", INK, true)
	_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(_title)
	_petals = _label("Petals %d" % Game.bag.petals, RED)
	head.add_child(_petals)
	var x := _button("Close", "close", close, 0.0, RED)
	x.alignment = HORIZONTAL_ALIGNMENT_CENTER
	x.custom_minimum_size.x = 44.0 if _portrait() else 36.0
	x.custom_minimum_size.y = 24.0 if _portrait() else 16.0
	head.add_child(x)
	if not Game.harvest_unlocked():
		_title.text = "Harvest"
		_build_locked(v)
		_finish(v)
		return
	# view tabs: Harvest | Market (the pick view sits under Harvest)
	var tabs := HBoxContainer.new()
	tabs.add_theme_constant_override("separation", 4)
	v.add_child(tabs)
	for t in [["harvest", "Harvest sites"], ["market", "Market stall"]]:
		var id: String = t[0]
		var on := view == id or (view == "pick" and id == "harvest")
		var b := _button(t[1], "tab_" + id, func() -> void: _set_view(id), 24.0 if _portrait() else 18.0, RED if on else INK_SOFT)
		b.alignment = HORIZONTAL_ALIGNMENT_CENTER
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		if on:
			b.add_theme_stylebox_override("normal", _box(Color(INK, 0.85), INK))
			b.add_theme_color_override("font_color", PAPER_HI)
			b.add_theme_color_override("font_focus_color", PAPER_HI)
			b.add_theme_color_override("font_hover_color", PAPER_HI)
		tabs.add_child(b)
	_scroll = ScrollContainer.new()
	_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_scroll.follow_focus = true
	v.add_child(_scroll)
	match view:
		"pick":
			_build_pick(v)
		"market":
			_build_market(v)
		_:
			_build_sites()
	_finish(v)


func _finish(v: VBoxContainer) -> void:
	_foot = _label(_msg if _msg != "" else _hint(), RED if _msg != "" else INK_SOFT)
	_foot.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_foot.custom_minimum_size.x = _panel.size.x - 14.0
	v.add_child(_foot)
	_restore_focus.call_deferred()


func _hint() -> String:
	if Game.wants_touch():
		return {"pick": "Tap Popples to add or remove, then Send.", "market": "Tap a stack to sell one. Sell all sells the stack."}.get(view, "Tap a site to send a crew or collect. Crews work while you explore.")
	return {"pick": "W / S pick   J add or remove   K back", "market": "W / S pick   J sell one   D sell all   A / D tabs"}.get(view, "W / S pick   J send or collect   A / D tabs   K close")


func _new_list(cols: int) -> Container:
	var holder := MarginContainer.new()
	holder.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	holder.add_theme_constant_override("margin_right", 6)
	holder.add_theme_constant_override("margin_left", 2)
	holder.add_theme_constant_override("margin_top", 2)
	_scroll.add_child(holder)
	var c: Container
	if cols > 1:
		var g := GridContainer.new()
		g.columns = cols
		g.add_theme_constant_override("h_separation", 4)
		g.add_theme_constant_override("v_separation", 4)
		c = g
	else:
		var vb := VBoxContainer.new()
		vb.add_theme_constant_override("separation", 4)
		c = vb
	c.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	holder.add_child(c)
	_list = c
	return c


func _build_locked(v: VBoxContainer) -> void:
	var box := VBoxContainer.new()
	box.size_flags_vertical = Control.SIZE_EXPAND_FILL
	box.add_theme_constant_override("separation", 6)
	v.add_child(box)
	box.add_child(_label("Harvest and the Harvest Market are locked.", RED, true))
	var lines := [HarvestRules.unlock_text(Game.HARVEST_REGION, Game.dojos_beaten),
		"Then your Popples can go to mines, tea terraces, fish weirs, berry patches and legal forests, bring the goods back, and you sell them at your stall."]
	for t in lines:
		var l := _label(t, INK)
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		l.custom_minimum_size.x = _panel.size.x - 20.0
		box.add_child(l)


static func _clock(sec: float) -> String:
	var s := int(ceil(sec))
	return "%d:%02d" % [s / 60, s % 60]


func _town(id: String) -> String:
	return id.capitalize() if not id.begins_with("town_") else "Town %s" % id.trim_prefix("town_")


func _build_sites() -> void:
	var st := Game.harvest_state
	var now := Game.play_time
	_title.text = "Harvest   crews %d / %d" % [st.expeditions.size(), Game.harvest_slots()]
	var list := _new_list(1 if _portrait() else 2)
	if Game.harvest_ready_count() > 1:
		var all := _button("Collect every crew that is back (%d)" % Game.harvest_ready_count(), "collect_all", func() -> void:
			var n := Game.harvest_collect_all()
			_msg = "%d crews came home. The goods are at your stall." % n
			_rebuild(), 0.0, GREEN)
		list.add_child(all)
		if list is GridContainer:
			list.add_child(Control.new())
	for s in HarvestRules.sites(Game.HARVEST_REGION):
		var id := String(s["id"])
		var j := HarvestRules.job(String(s["job"]))
		var i := st.expedition_at(id)
		var dist := int(s.get("distance", 0))
		var line2 := "%s   %s   %s" % [_town(String(s["town"])), String(j.get("name", "")),
			"at the market" if dist <= 0 else ("%d town%s away" % [dist, "" if dist == 1 else "s"])]
		var status := ""
		var col := INK_SOFT
		var act: Callable
		if i < 0:
			status = "Free. Tap to send a crew"
			act = func() -> void: _start_pick(id)
		elif st.is_done(i, now):
			status = "Back! Tap to collect"
			col = GREEN
			act = func() -> void: _collect(i)
		else:
			var names: Array = (st.expeditions[i]["workers"] as Array).map(func(p: Popple) -> String: return p.display_name())
			status = "%s   back in %s" % [", ".join(names), _clock(st.remaining(i, now))]
			act = func() -> void:
				_msg = "%s are still working. Back in %s." % [", ".join(names), _clock(st.remaining(i, Game.play_time))]
				_rebuild()
		var b := _button("%s\n%s\n%s" % [String(s["name"]), line2, status], "site_" + id, act, 40.0 if not _portrait() else 44.0, GREEN if col == GREEN else INK_SOFT)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.add_theme_constant_override("line_spacing", 0)
		if col == GREEN:
			b.add_theme_color_override("font_color", GREEN)
		if i >= 0:
			var bar := ColorRect.new()
			bar.color = Color(GREEN if col == GREEN else RED, 0.55)
			bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
			bar.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
			bar.anchor_right = st.progress(i, now)
			bar.offset_top = -3
			bar.offset_bottom = -1
			bar.offset_left = 1
			b.add_child(bar)
		list.add_child(b)


func _collect(i: int) -> void:
	var r := Game.harvest_collect(i)
	if r.is_empty():
		_msg = "Not back yet."
	else:
		var parts: PackedStringArray = []
		for g in r["goods"]:
			parts.append("%s x%d" % [HarvestRules.good_name(g), int(r["goods"][g][0]) + int(r["goods"][g][1]) + int(r["goods"][g][2])])
		_msg = "Back from %s: %s" % [String(HarvestRules.site(String(r["site"])).get("name", "")), ", ".join(parts)]
	_rebuild()


func _start_pick(id: String) -> void:
	site_id = id
	picked.clear()
	view = "pick"
	_focus_key = ""
	_msg = ""
	_rebuild()


func _set_view(v: String) -> void:
	view = v
	_msg = ""
	_focus_key = "tab_" + v
	_rebuild()


func _build_pick(v: VBoxContainer) -> void:
	var s := HarvestRules.site(site_id)
	var j := HarvestRules.job(String(s.get("job", "")))
	_title.text = "%s   crew %d / %d" % [String(s.get("name", "")), picked.size(), HarvestRules.max_workers()]
	var list := _new_list(1 if _portrait() else 2)
	var cands := Game.harvest_candidates()
	cands.sort_custom(func(a: Popple, b: Popple) -> bool:
		return HarvestRules.affinity(a.species, String(s["job"])) > HarvestRules.affinity(b.species, String(s["job"])))
	if cands.is_empty():
		list.add_child(_label("No Popple can work. Mounts and fliers stay mounts.", INK_SOFT))
	for p in cands:
		var a := HarvestRules.affinity(p.species, String(s["job"]))
		var on := picked.has(p.uid)
		var where := "out" if Game.party.is_out(p) else ("party" if Game.party.members.has(p) else "Harvest list")
		var uid := p.uid
		var b := _button("%s %s  Lv %d   %s\n%s for %s   bond %d   %s" % ["[x]" if on else "[ ]", p.display_name(), p.level, p.species.element_names(),
			HarvestRules.affinity_label(a).capitalize(), String(j.get("name", "")).to_lower(), int(p.bond), where],
			"pop_%d" % uid, func() -> void: _toggle(uid), 30.0 if not _portrait() else 34.0, GREEN if on else INK_SOFT)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		if on:
			b.add_theme_stylebox_override("normal", _box(Color(GREEN, 0.18), GREEN))
		list.add_child(b)
	# bottom bar: preview + Send / Back
	var bar := HBoxContainer.new()
	bar.add_theme_constant_override("separation", 4)
	v.add_child(bar)
	var crew := _crew()
	var preview := "Pick up to %d Popples." % HarvestRules.max_workers()
	if not crew.is_empty():
		var snaps: Array = crew.map(func(p: Popple) -> Dictionary: return HarvestRules.snapshot(p, Game.knowledge.get_k(String(p.species.id))))
		var n := 0
		for w in snaps:
			n += HarvestRules.worker_yield(s, w)
		preview = "Trip %s   about %d goods" % [_clock(HarvestRules.duration(s, snaps)), n]
	var send := _button("Send  (%s)" % preview, "send", _send, 24.0, GREEN)
	send.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	send.disabled = crew.is_empty()
	bar.add_child(send)
	var back := _button("Back", "back", func() -> void: _set_view("harvest"), 24.0)
	back.alignment = HORIZONTAL_ALIGNMENT_CENTER
	back.custom_minimum_size.x = 48.0
	bar.add_child(back)


func _crew() -> Array:
	var out: Array = []
	for u in picked:
		var p := Game.party.get_uid(u)
		if p:
			out.append(p)
	return out


func _toggle(uid: int) -> void:
	if picked.has(uid):
		picked.erase(uid)
	elif picked.size() >= HarvestRules.max_workers():
		_msg = "Up to %d Popples per site." % HarvestRules.max_workers()
	else:
		picked.append(uid)
		_msg = ""
	_rebuild()


func _send() -> void:
	var err := Game.harvest_dispatch(site_id, picked)
	if err != "":
		_msg = err
		_rebuild()
		return
	var st := Game.harvest_state
	_msg = "The crew set off for %s. Back in %s." % [String(HarvestRules.site(site_id).get("name", "")), _clock(st.remaining(st.expeditions.size() - 1, Game.play_time))]
	picked.clear()
	view = "harvest"
	_focus_key = "site_" + site_id
	_rebuild()


func _build_market(v: VBoxContainer) -> void:
	var st := Game.harvest_state
	var region := Game.HARVEST_REGION
	var m := HarvestRules.market(region)
	_title.text = String(m.get("name", "Harvest Market"))
	var list := _new_list(1)
	if st.goods.is_empty():
		var l := _label("Your stall is empty. Send crews from Harvest sites; their goods come here.", INK_SOFT)
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		l.custom_minimum_size.x = _panel.size.x - 30.0
		list.add_child(l)
	var ids: Array = st.goods.keys()
	ids.sort()
	for id in ids:
		for r in [2, 1, 0]:
			var n := st.count(id, r)
			if n <= 0:
				continue
			var gid: String = id
			var rr: int = r
			var price := HarvestRules.price(gid, rr, region)
			var bonus := HarvestRules.scarcity_bonus(gid, region)
			var row := HBoxContainer.new()
			row.add_theme_constant_override("separation", 4)
			list.add_child(row)
			var tag := ("   scarce here +%d%%" % int(round(bonus * 100.0))) if bonus > 0.0 else ""
			var b := _button("%s%s  x%d\n%d petals each%s" % [HarvestRules.good_name(gid), "" if rr == 0 else "  (%s)" % HarvestRules.rarity_name(rr), n, price, tag],
				"sell_%s_%d" % [gid, rr], func() -> void: _sell(gid, rr, 1), 30.0 if not _portrait() else 34.0, RED if rr == 2 else (GREEN if rr == 1 else INK_SOFT))
			b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			row.add_child(b)
			var all := _button("Sell all\n%d" % (price * n), "sellall_%s_%d" % [gid, rr], func() -> void: _sell(gid, rr, 9999), b.custom_minimum_size.y)
			all.alignment = HORIZONTAL_ALIGNMENT_CENTER
			all.custom_minimum_size.x = 56.0
			row.add_child(all)
	var info := _label("Stock worth %d petals   sold %d for %d" % [st.value(region), st.sold, st.earned], INK_SOFT)
	v.add_child(info)


func _sell(id: String, r: int, n: int) -> void:
	var have := Game.harvest_state.count(id, r)
	var pet := Game.harvest_sell(id, r, n)
	_msg = "Sold %d %s for %d petals." % [mini(n, have), HarvestRules.good_name(id), pet] if pet > 0 else "Nothing to sell."
	if Game.harvest_state.count(id, r) <= 0:
		_focus_key = ""
	_rebuild()


# ---------- focus and input ----------

func _buttons(n: Node, out: Array) -> void:
	for c in n.get_children():
		if c is Button and not (c as Button).disabled:
			out.append(c)
		_buttons(c, out)


func _restore_focus() -> void:
	if not is_open() or _panel == null:
		return
	var bs: Array = []
	_buttons(_panel, bs)
	if bs.is_empty():
		return
	var pick: Button = null
	for b in bs:
		if String((b as Button).get_meta(&"key", "")) == _focus_key:
			pick = b
	if pick == null:
		# first list entry, else the first button (Close)
		for b in bs:
			if _list != null and _list.is_ancestor_of(b):
				pick = b
				break
	if pick == null:
		pick = bs[0]
	pick.grab_focus()


func _move_focus(d: int) -> void:
	var bs: Array = []
	_buttons(_panel, bs)
	if bs.is_empty():
		return
	var cur := _root.get_viewport().gui_get_focus_owner()
	var i := bs.find(cur)
	var nb: Button = bs[posmod(i + d, bs.size())] if i >= 0 else bs[0]
	nb.grab_focus()
	_focus_key = String(nb.get_meta(&"key", ""))


func _input(event: InputEvent) -> void:
	if not is_open():
		return
	if not (event is InputEventKey or event is InputEventJoypadButton or event is InputEventJoypadMotion):
		return
	if not event.is_pressed() or event.is_echo():
		if event is InputEventKey or event is InputEventJoypadButton:
			get_viewport().set_input_as_handled()  # releases too: nothing under the screen reacts
		return
	var handled := true
	if event.is_action_pressed(&"move_up") or event.is_action_pressed(&"ui_up"):
		_move_focus(-1)
	elif event.is_action_pressed(&"move_down") or event.is_action_pressed(&"ui_down"):
		_move_focus(1)
	elif event.is_action_pressed(&"move_left") or event.is_action_pressed(&"ui_left"):
		if view == "market":
			_set_view("harvest")
		else:
			_move_focus(-1)
	elif event.is_action_pressed(&"move_right") or event.is_action_pressed(&"ui_right"):
		if view == "harvest":
			_set_view("market")
		else:
			_move_focus(1)
	elif event.is_action_pressed(&"attack") or event.is_action_pressed(&"confirm") or event.is_action_pressed(&"ui_accept"):
		var f := _root.get_viewport().gui_get_focus_owner() as Button
		if f and is_ancestor_of(f) and not f.disabled:
			f.pressed.emit()
	elif event.is_action_pressed(&"dodge") or event.is_action_pressed(&"cancel") or event.is_action_pressed(&"ui_cancel") or event.is_action_pressed(&"scroll"):
		if view == "pick":
			_set_view("harvest")
		else:
			close()
	else:
		handled = false  # debug keys (F6 / F7) and anything else pass through
	if handled:
		get_viewport().set_input_as_handled()
