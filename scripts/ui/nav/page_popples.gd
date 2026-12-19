extends NavPage
## v0.6 nav (NAV-SPEC section 8): the Popples section (the old Bond tab). Party of six cards (sprite, name, level,
## HP bar, bond pips, an "Out" tag on the first three), the evolve banner, the reserve strip (Harvest list and
## mounts) and a detail pane (species, elements, role, level and XP, five stats, bond and mood, moves, the
## evolution line and what the next stage needs).
## `rows` order (tests rely on it): one "Evolve X into Y" row per ready evolution (the banner), one row per party
## member (act = Bring out), the test "ready an evolution" row, Harvest-list rows, mounts, and last one
## "Froggle > Nimbuffle > ..." line row per member with a line (the v0.6 systems lane's row, ported from the old
## Bond tab): it is drawn as the evolution strip in the detail pane of the focused Popple, and a tap on the strip
## (or its row) opens EvoLineCard.
## Single taps (NAV-SPEC section 4): a tap on a card selects it and opens its action list at once: Bring out,
## Evolve (when ready), Evolution line, Use item (opens the Bag with that Popple as the preferred target); a tap on
## an action does it. The banner evolves on one tap. Evolve closes the menu and plays EvolutionScene, as before.

const P := preload("res://scripts/ui/nav/scroll_paper.gd")

var mode := "list"  ## list | actions
var _list_sel := 0  ## the member the action list belongs to (list index)
var _list_rows: Array = []
var _specs: Array = []
var _hover := -1
var _pulse := 0.0


func _ready() -> void:
	clip_contents = true


func _process(delta: float) -> void:
	if visible and not _specs.is_empty() and String(_specs[0]["kind"]) == "evolve":
		_pulse += delta
		queue_redraw()


func on_enter(arg: String = "") -> void:
	mode = "list"
	if arg.is_valid_int():
		build()
		for i in _specs.size():
			var p: Popple = _specs[i]["popple"]
			if String(_specs[i]["kind"]) == "member" and p and p.uid == int(arg):
				sel = i


func on_leave() -> void:
	mode = "list"


func build() -> void:
	_specs = P.Model.row_specs(Game.party.members, Game.party.harvest, Game.stable, Game.db, Game.TEST_EVOLVE)
	_list_rows = []
	for s in _specs:
		var p: Popple = s["popple"]
		match String(s["kind"]):
			"evolve":
				var to: PoppleSpecies = s["to"]
				_list_rows.append({"text": "Evolve %s into %s" % [p.display_name(), to.display_name], "sub": "Ready! %s to evolve" % ("Tap" if Game.wants_touch() else "J"),
					"color": P.SEAL, "act": func() -> void: _evolve(p)})
			"member":
				var out := Game.party.is_out(p)
				_list_rows.append({"text": "%s  Lv %d  %s" % [p.display_name(), p.level, "Out" if out else "Resting"],
					"sub": "bond %d  %s   HP %d/%d" % [int(p.bond), Contract.mood_of(p.bond), p.hp, p.max_hp()], "bond": p.bond,
					"act": func() -> void: _bring_out(p)})
			"test":
				_list_rows.append({"text": "Test: ready an evolution", "sub": "Gives a Popple what its next form needs", "color": P.INK_SOFT,
					"act": func() -> void:
						var tp := Game.test_ready_evolution()
						say("%s can evolve now." % tp.display_name() if tp else "No Popple here has a next form yet.")})
			"harvest":
				_list_rows.append({"text": "%s  Lv %d  Harvest" % [p.display_name(), p.level], "color": P.INK_SOFT})
			"mount":
				var mid := String(p.species.id)
				var tag := "  (test)" if Game.test_mounts.has(mid) else ""
				_list_rows.append({"text": "%s  Lv %d  Mount%s" % [p.display_name(), p.level, tag],
					"sub": ("#%d  " % MountRules.num_of(mid) if MountRules.num_of(mid) > 0 else "") + "%s   M summons it" % MountRules.role_text(mid)})
	for s in _specs:  # v0.6 systems: the evolution line of each member, after the cards (spec rows keep their order)
		if String(s["kind"]) == "member":
			var lr := _line_row(s["popple"])
			if not lr.is_empty():
				_list_rows.append(lr)
	if mode == "actions":
		var p := _member_at(_list_sel)
		if p == null:
			mode = "list"
		else:
			rows = _action_rows(p)
	if mode == "list":
		rows = _list_rows
	sel = clampi(sel, 0, maxi(0, rows.size() - 1))
	super.build()


## v0.6 systems lane (ported from the old menus.gd `_evo_line_row`): the line and what the next form needs.
func _line_row(p: Popple) -> Dictionary:
	var forms: Array = p.species.evolution
	if forms.size() < 2:
		return {}
	var names: PackedStringArray = []
	for es in forms:
		names.append((es as EvolutionStage).display_name if Game.db.has((es as EvolutionStage).species_id) else "?")
	return {"text": "  " + " > ".join(names), "sub": "  " + _line_sub(p), "color": P.INK_SOFT, "line": true, "popple": p,
		"verb": "Line", "act": func() -> void: _show_line(p)}


static func _line_sub(p: Popple) -> String:
	var nxt := p.species.next_stage()
	if nxt == null:
		return "Final form"
	if not Game.db.has(nxt.species_id):
		return "Later forms are not designed yet"
	return "Next %s: %s" % [nxt.display_name, EvoRules.summary(EvoRules.requirements(p, Game.evo_ctx())).to_lower()]


func _show_line(p: Popple) -> void:
	EvoLineCard.show_for(shell if shell else self, p)


func _is_line(i: int) -> bool:
	return mode == "list" and i >= _specs.size() and i < rows.size() and bool(rows[i].get("line", false))


func _member_at(i: int) -> Popple:
	if i < 0 or i >= _specs.size() or String(_specs[i]["kind"]) != "member":
		return null
	return _specs[i]["popple"]


func _focused_popple() -> Popple:
	var i := _list_sel if mode == "actions" else sel
	if _is_line(i):
		return rows[i]["popple"]
	return _specs[i]["popple"] if i >= 0 and i < _specs.size() else null


func _action_rows(p: Popple) -> Array:
	var out: Array = [{"text": "Bring out", "sub": "Out with you, in front", "act": func() -> void: _bring_out(p)}]
	var to := p.evolve_target(Game.db)
	if to != null:
		out.append({"text": "Evolve into %s" % to.display_name, "sub": "Plays the evolution", "color": P.SEAL, "act": func() -> void: _evolve(p)})
	if p.species.evolution.size() >= 2:
		out.append({"text": "Evolution line", "sub": _line_sub(p), "act": func() -> void: _show_line(p)})
	out.append({"text": "Use item", "sub": "Opens the Bag for %s" % p.display_name(), "act": func() -> void: _use_item(p)})
	out.append({"text": "Sheet and artifacts", "sub": "Nature, skills chart, 3 artifact slots", "act": func() -> void: shell.goto("popples/party", str(p.uid))})  # v0.7
	return out


func _bring_out(p: Popple) -> void:
	Game.party.promote(p)
	say("%s is out with you." % p.display_name())
	mode = "list"
	var i := 0
	for k in _specs.size():
		if String(_specs[k]["kind"]) == "evolve":
			i += 1
	sel = i  # the promoted Popple is now the first member card


func _use_item(p: Popple) -> void:
	mode = "list"
	if shell and shell.has_method(&"goto"):
		shell.call(&"goto", "bag", str(p.uid))
	else:
		say("Opens the Bag for %s" % p.display_name())


func _evolve(p: Popple) -> void:
	var tree := get_tree()
	mode = "list"
	if shell:
		shell.close()
	_run_evolution(tree, p)


static func _run_evolution(tree: SceneTree, p: Popple) -> void:
	var r := Game.evolve_popple(p)
	if tree == null:
		return
	await EvolutionScene.run(tree, r, p.nickname)
	var w := tree.current_scene
	if w and w.has_method(&"respawn_companions"):
		w.call(&"respawn_companions")


# ---------- geometry ----------

func _off() -> float:
	return scroll if portrait else 0.0


func _n_evolve() -> int:
	var n := 0
	for s in _specs:
		if String(s["kind"]) == "evolve":
			n += 1
	return n


func _banner_rect() -> Rect2:
	return Rect2(0, -_off(), size.x if portrait else 232.0, 34.0 if portrait else 24.0)


func card_rect(slot_i: int) -> Rect2:
	if portrait:
		var w := minf(129.0, floorf((size.x - 4.0) / 2.0))  # two columns inside the page width
		return Rect2((slot_i % 2) * (w + 4), 38 + (slot_i / 2) * 50 - _off(), w, 46)
	return Rect2((slot_i % 2) * 118, 28 + (slot_i / 2) * 44, 114, 40)


func _reserve_y() -> float:
	return (188.0 if portrait else 160.0) - _off()


func _reserve_h() -> float:
	return 34.0 if portrait else 30.0


func _detail_rect() -> Rect2:
	if portrait:
		return Rect2(0, 228 - _off(), size.x, maxf(232.0, size.y - 228))
	return Rect2(240, 0, size.x - 240, size.y)


## The drawn rect of list row i (spec index), in page coordinates.
func _list_rect(i: int) -> Rect2:
	if i < 0 or i >= _specs.size():
		return Rect2()
	var kind := String(_specs[i]["kind"])
	var ne := _n_evolve()
	match kind:
		"evolve":
			var b := _banner_rect()
			var w := floorf(b.size.x / ne)
			return Rect2(b.position.x + i * w, b.position.y, w - (2 if i < ne - 1 else 0), b.size.y)
		"member":
			return card_rect(i - ne)
	# reserve strip: the test chip, then one chip per Harvest Popple and mount
	var x := 0.0
	var y := _reserve_y()
	var h := _reserve_h()
	for k in range(ne + Game.party.members.size(), _specs.size()):
		var w2 := 66.0 if String(_specs[k]["kind"]) == "test" else (40.0 if portrait else 34.0)
		if k == i:
			return Rect2(x, y, w2, h)
		x += w2 + 3
	return Rect2()


func row_rect(i: int) -> Rect2:
	if mode == "actions":
		return _action_rect(i)
	if _is_line(i):
		return _line_rect() if rows[i]["popple"] == _focused_popple() else Rect2()
	return _list_rect(i)


## The evolution strip in the detail pane (the focused Popple's line; a tap opens the line card).
func _line_rect() -> Rect2:
	var d := _detail_rect()
	return Rect2(d.position.x + 4, d.position.y + 149, d.size.x - 8, 39 if not portrait else 48)


func _hit_rect(i: int) -> Rect2:
	var r := row_rect(i)
	if mode == "list" and i < _n_evolve():
		return r.grow_individual(0, maxf(0.0, 34.0 - r.size.y), 0, 0)  # grow up, never into the cards
	return P.hit(r)


func _action_rect(i: int) -> Rect2:
	var d := _detail_rect()
	var top := d.position.y + 76 if not portrait else d.position.y + 134
	var pitch := 28.0 if not portrait and rows.size() >= 4 else 30.0  # four actions fit the 190-unit pane
	return Rect2(d.position.x + 6, top + i * pitch, d.size.x - 12, pitch - 2)


func content_height() -> float:
	if not portrait:
		return size.y
	return maxf(size.y, 228.0 + (134.0 + rows.size() * 30.0 + 6.0 if mode == "actions" else 232.0))


func _keep_visible() -> void:
	if not portrait:
		return
	var r := row_rect(sel)
	if r.size == Vector2.ZERO:
		return
	var top := r.position.y + scroll
	if r.end.y > size.y:
		scroll = top + r.size.y - size.y + 6
	elif r.position.y < 0:
		scroll = maxf(0.0, top - 6)
	scroll = clampf(scroll, 0.0, maxf(0.0, content_height() - size.y))


# ---------- NavPage ----------

func handle_action(action: StringName, _event: InputEvent = null) -> bool:
	if mode == "actions":
		match action:
			&"up":
				sel = posmod(sel - 1, rows.size())
			&"down":
				sel = posmod(sel + 1, rows.size())
			&"confirm":
				activate(sel)
			&"left", &"right":
				pass
			_:
				return false
		_keep_visible()
		queue_redraw()
		return true
	var dirs := {&"up": Vector2.UP, &"down": Vector2.DOWN, &"left": Vector2.LEFT, &"right": Vector2.RIGHT}
	if dirs.has(action):
		var rects: Array = []
		for i in rows.size():
			rects.append(_list_rect(i))  # line rows are not on the grid (J on a card has "Evolution line")
		if sel >= _specs.size():
			sel = _focused_index()
		sel = P.nearest(rects, sel, dirs[action])
		_keep_visible()
		queue_redraw()
		return true
	if action == &"confirm":
		_confirm(sel)
		return true
	return false


## The spec index of the focused Popple's card (for a line row: its member card).
func _focused_index() -> int:
	var p := _focused_popple()
	for k in _specs.size():
		if String(_specs[k]["kind"]) == "member" and _specs[k]["popple"] == p:
			return k
	return 0


## Confirm in the list: a member opens its action list; the banner and the test row act at once.
func _confirm(i: int) -> void:
	if mode == "list" and _member_at(i) != null:
		_list_sel = i
		mode = "actions"
		build()
		sel = rows.size() - 1
		_keep_visible()  # bring the whole list into view, then focus its first line
		sel = 0
		_keep_visible()
		queue_redraw()
		return
	activate(i)


func activate(i: int) -> void:
	if i >= 0 and i < rows.size() and rows[i].has("act") and not bool(rows[i].get("disabled", false)):
		var was_actions := mode == "actions"
		(rows[i]["act"] as Callable).call()
		if was_actions and mode == "actions":
			mode = "list"
			sel = _list_sel
	build()


## Single taps: an action acts, a card opens its actions, the banner and the test chip act, the evolution strip
## opens the line card, a Harvest or mount chip shows its detail.
func on_tap(pos: Vector2) -> bool:
	if mode == "actions":
		for i in rows.size():
			if _action_rect(i).has_point(pos):
				sel = i
				activate(i)
				queue_redraw()
				return true
	elif _line_rect().has_point(pos):
		var p := _focused_popple()
		for i in range(_specs.size(), rows.size()):
			if bool(rows[i].get("line", false)) and rows[i]["popple"] == p:
				activate(i)
				return true
	for i in _specs.size():
		if _list_hit(i).has_point(pos):
			if mode == "actions":
				mode = "list"
				rows = _list_rows
			sel = i
			match String(_specs[i]["kind"]):
				"member":
					_confirm(i)
				"evolve", "test":
					activate(i)
			queue_redraw()
			return true
	return false


func _list_hit(i: int) -> Rect2:
	var r := _list_rect(i)
	if i < _n_evolve():
		return r.grow_individual(0, maxf(0.0, 34.0 - r.size.y), 0, 0)
	return P.hit(r)


func on_hover(pos: Vector2) -> void:
	var h := -1
	for i in _specs.size():
		if _list_rect(i).has_point(pos):
			h = i
	if h != _hover:
		_hover = h
		queue_redraw()


func on_back() -> bool:
	if mode == "actions":
		mode = "list"
		build()
		sel = _list_sel
		queue_redraw()
		return true
	return false


func confirm_label() -> String:
	if mode == "actions":
		var t := String(rows[sel].get("text", "")) if sel < rows.size() else ""
		return "Evolve" if t.begins_with("Evolve") else t
	if _is_line(sel):
		return "Line"
	if sel >= _specs.size():
		return ""
	match String(_specs[sel]["kind"]):
		"evolve":
			return "Evolve"
		"member":
			return "Actions"
		"test":
			return "Ready one"
	return ""


func footer_hint(touch: bool) -> String:
	if mode == "actions":
		return "Tap an action" if touch else "W / S  choose   J  do it   K  back"
	return "Tap a Popple for its actions" if touch else "Arrows  move   J  actions   K  back"


# ---------- drawing ----------

func _draw() -> void:
	var ne := _n_evolve()
	var b := _banner_rect()
	if ne == 0:
		var t := "Party  %d / %d" % [Game.party.members.size(), Party.PARTY_MAX]
		P.text(self, b.position + Vector2(2, (b.size.y - 10) / 2.0), t, UITheme.GOLD, false, true)
		var es := "Essence %d / %d" % [int(Game.essence), int(Contract.ESSENCE["max"])]
		P.text_r(self, b.end.x - 2, b.position.y + (b.size.y - 10) / 2.0, es, UITheme.MUTED)
		draw_rect(Rect2(b.position.x, b.end.y - 2, b.size.x, 1), Color(UITheme.GOLD, 0.25))
	for i in _specs.size():
		var kind := String(_specs[i]["kind"])
		var r := _list_rect(i)
		var on: bool = (mode == "list" and (i == sel or (kind == "member" and _is_line(sel) and _specs[i]["popple"] == rows[sel]["popple"]))) \
			or (mode == "actions" and i == _list_sel)
		match kind:
			"evolve":
				_draw_banner(r, _specs[i], on)
			"member":
				_draw_card(r, _specs[i]["popple"], i - ne, on)
			_:
				_draw_chip(r, _specs[i], on)
		if i == _hover and not on and r.size != Vector2.ZERO:
			P.cut_border(self, r, Color(UITheme.HOVER, 0.45), 2.0)
	for k in range(Game.party.members.size(), Party.PARTY_MAX):
		var er := card_rect(k)
		P.cut_border(self, er, Color(UITheme.EDGE, 0.35), 2.0)
		P.text_c(self, er.get_center().x, er.get_center().y - 5, "Empty", Color(UITheme.MUTED, 0.45))
	_draw_detail(_detail_rect())


func _draw_banner(r: Rect2, s: Dictionary, on: bool) -> void:
	var p: Popple = s["popple"]
	var to: PoppleSpecies = s["to"]
	var glow := 0.5 + 0.5 * sin(_pulse * 4.0)
	P.cut_rect(self, r, P.SEAL.darkened(0.25), 2.0)
	draw_rect(Rect2(r.position.x + 2, r.position.y, r.size.x - 4, 1), UITheme.XP.lerp(UITheme.PAPER, glow))
	P.cut_border(self, r, Color(UITheme.XP, 0.4 + 0.4 * glow), 2.0)
	var face := Rect2(r.position + Vector2(3, 1), Vector2(22, r.size.y - 2))
	P.draw_popple(self, p.species, face, 0.5)
	var tx := r.position.x + 28
	var t := "Evolve %s into %s" % [p.display_name(), to.display_name]
	var ty := r.position.y + (r.size.y - 10) / 2.0
	if portrait:
		ty = r.position.y + 4
	P.text(self, Vector2(tx, ty), P.fit(t, r.size.x - 34 - (0 if portrait else 40)), UITheme.PAPER, false, true)
	var hint := "Tap" if Game.wants_touch() else "J"
	if portrait:
		P.text(self, Vector2(tx, ty + 11), "Ready!  %s to evolve" % hint, UITheme.GOLD)
	else:
		P.text_r(self, r.end.x - 5, ty, "Ready!", UITheme.GOLD)
	if on:
		P.focus_ring(self, r)


func _draw_card(r: Rect2, p: Popple, slot_i: int, on: bool) -> void:
	var out := slot_i < Party.FOLLOW_MAX
	var ko := p.is_fainted()
	P.card(self, r, UITheme.LANTERN if out else UITheme.EDGE, P.LACQUER if not on else P.LACQUER_HI)
	var face := Rect2(r.position + Vector2(3, 3), Vector2(30 if not portrait else 34, r.size.y - 6))
	draw_rect(face, P.LACQUER_LO)
	draw_rect(Rect2(face.position.x, face.end.y - 6, face.size.x, 6), Color(UITheme.EDGE, 0.18))
	P.draw_popple(self, p.species, face.grow(-1), 1.0 if portrait else 0.5, false, 0.45 if ko else 1.0)
	if out:
		P.badge(self, Rect2(face.position.x, face.position.y, 19, 10), "Out", UITheme.LANTERN, P.INK)
	var x := face.end.x + 4
	var w := r.end.x - x - 4
	var lv := "Lv %d" % p.level
	P.text(self, Vector2(x, r.position.y + 3), P.fit(p.display_name(), w - P.width(lv) - 4), UITheme.PAPER if not ko else UITheme.MUTED, false, true)
	P.text_r(self, r.end.x - 4, r.position.y + 3, lv, UITheme.GOLD)
	var frac := float(p.hp) / maxf(1.0, p.max_hp())
	var by := r.position.y + (16 if not portrait else 18)
	P.bar(self, Rect2(x, by, w, 5), frac, P.hp_col(frac))
	if ko:
		P.text_r(self, r.end.x - 4, by + 7, "KO", P.BAD, false, true)
	else:
		P.text_r(self, r.end.x - 4, by + 7, "%d/%d" % [p.hp, p.max_hp()], UITheme.MUTED)
	var pink := Color("e87a9a")
	P.pips(self, Vector2(x, by + 10), 6, p.bond_tier(), pink, Color(pink, 0.18), 3.0)
	if portrait:
		P.text(self, Vector2(x, by + 15), Contract.mood_of(p.bond), Color(UITheme.MUTED, 0.85))
	if on:
		P.focus_ring(self, r)


func _draw_chip(r: Rect2, s: Dictionary, on: bool) -> void:
	if r.size == Vector2.ZERO:
		return
	var kind := String(s["kind"])
	if kind == "test":
		draw_rect(r, Color(P.LACQUER, 0.6))
		for k in range(0, int(r.size.x), 4):
			draw_rect(Rect2(r.position.x + k, r.position.y, 2, 1), Color(UITheme.MUTED, 0.5))
			draw_rect(Rect2(r.position.x + k, r.end.y - 1, 2, 1), Color(UITheme.MUTED, 0.5))
		P.text_c(self, r.get_center().x, r.position.y + r.size.y / 2.0 - 10, "Test: ready", UITheme.MUTED)
		P.text_c(self, r.get_center().x, r.position.y + r.size.y / 2.0, "an evolution", UITheme.MUTED)
	else:
		var p: Popple = s["popple"]
		P.card(self, r, Color("6fbf73") if kind == "harvest" else UITheme.ALLY)
		P.draw_popple(self, p.species, r.grow(-3), 0.5)
		P.badge(self, Rect2(r.end.x - 9, r.position.y + 1, 8, 9), "H" if kind == "harvest" else "M", Color("3a6a3e") if kind == "harvest" else Color("2a4a6a"), UITheme.PAPER)
	if on:
		P.focus_ring(self, r)


func _draw_detail(d: Rect2) -> void:
	P.card(self, d, UITheme.LANTERN)
	var p := _focused_popple()
	var x := d.position.x + 7
	var y := d.position.y + 6
	var w := d.size.x - 14
	if p == null:
		P.text(self, Vector2(x, y), "Test: ready an evolution", UITheme.GOLD, false, true)
		P.wrap(self, Vector2(x, y + 14), w, "Gives the first Popple with a next form the level, bond and flags it needs, so the evolution can be tried now. A test option for this build.", UITheme.MUTED, false, 6)
		return
	var sp := p.species
	var sb := Rect2(x, y, 56, 56)
	P.cut_rect(self, sb, P.LACQUER_LO, 2.0)
	draw_rect(Rect2(sb.position.x + 2, sb.end.y - 10, sb.size.x - 4, 8), Color(UITheme.EDGE, 0.16))
	P.draw_popple(self, sp, sb.grow(-3), 1.5)
	var tx := sb.end.x + 7
	var tw := d.end.x - 7 - tx
	if P.width(p.display_name(), false, true) <= tw:
		P.text(self, Vector2(tx, y - 2), p.display_name(), UITheme.GOLD, false, false, true)
	else:
		P.text(self, Vector2(tx, y + 2), P.fit(p.display_name(), tw, true), UITheme.GOLD, false, true)
	var role: String = ["Front", "Flank", "Support", "Caster", "Siege"][clampi(sp.role, 0, 4)]
	var where := "Out with you" if Game.party.is_out(p) else ("Harvest list" if Game.party.harvest.has(p) else ("Mount" if Game.stable.has(p) else "Resting"))
	P.text(self, Vector2(tx, y + 16), P.fit("%s%s  %s" % [(sp.display_name + "  ") if p.nickname != "" else "", role, where], tw), UITheme.MUTED)
	var ex := tx
	for el in sp.elements:
		ex += P.el_tag(self, Vector2(ex, y + 28), el) + 3
	var need := Stats.xp_to_next(p.level)
	P.text(self, Vector2(tx, y + 41), "Lv %d" % p.level, UITheme.PAPER, false, true)
	P.bar(self, Rect2(tx + 30, y + 44, tw - 30, 5), float(p.xp) / maxf(1.0, need), UITheme.XP)
	if mode == "actions" and not portrait:
		_draw_actions(d)
		return
	# stats
	y = sb.end.y + 6
	var s := p.stats()
	var names := ["HP", "Pow", "Grd", "Spr", "Spd"]
	var vals := [p.max_hp(), s.pwr, s.grd, s.spr, s.spd]
	var bw := floorf((w - 8) / 5.0)
	for k in 5:
		var br := Rect2(x + k * (bw + 2), y, bw, 22)
		draw_rect(br, Color(UITheme.PANEL, 0.75))
		draw_rect(Rect2(br.position, Vector2(br.size.x, 1)), Color(UITheme.EDGE, 0.8))
		P.text_c(self, br.get_center().x, br.position.y + 1, names[k], UITheme.MUTED)
		P.text_c(self, br.get_center().x, br.position.y + 11, str(vals[k]), UITheme.PAPER, false, true)
	y += 26
	# HP and bond
	var frac := float(p.hp) / maxf(1.0, p.max_hp())
	P.text(self, Vector2(x, y), "HP", UITheme.MUTED)
	P.bar(self, Rect2(x + 30, y + 2, w - 30 - 50, 5), frac, P.hp_col(frac))
	P.text_r(self, d.end.x - 7, y, "%d / %d" % [p.hp, p.max_hp()] if p.hp > 0 else "Knocked out", UITheme.PAPER if p.hp > 0 else P.BAD)
	y += 10
	var pink := Color("e87a9a")
	P.text(self, Vector2(x, y), "Bond", UITheme.MUTED)
	P.bar(self, Rect2(x + 30, y + 2, w - 30 - 50, 5), p.bond / 100.0, pink if p.bond >= Contract.BOND["low"] else Color("8a7a8a"))
	P.text_r(self, d.end.x - 7, y, Contract.mood_of(p.bond), pink.lightened(0.3))
	y += 13
	if mode == "actions":
		_draw_actions(d)
		return
	# moves
	var moves := [["Basic", sp.basic_move.display_name if sp.basic_move else "-"],
		["Skill", sp.combat_skill.display_name if sp.combat_skill else "-"],
		["Field", sp.field_skill.display_name if sp.field_skill else "-"]]
	for m in moves:
		P.text(self, Vector2(x, y), m[0], UITheme.MUTED)
		P.text(self, Vector2(x + 30, y), P.fit(String(m[1]), w - 30), UITheme.PAPER)
		y += 10
	# evolution line and what the next stage needs: a strip; one tap (or J on "Evolution line") opens the card
	var lr := _line_rect()
	var has_line := sp.evolution.size() > 1
	P.cut_rect(self, lr, P.LACQUER_LO, 2.0)
	if has_line:
		P.cut_border(self, lr, Color(UITheme.GOLD, 0.45 if not (_is_line(sel)) else 0.9), 2.0)
	x = lr.position.x + 5
	w = lr.size.x - 10
	y = lr.position.y + 3
	var cur := sp.stage_index()
	var lx := x
	var tag_w := P.width("Line >") + 4 if has_line else 0.0
	for k in sp.evolution.size():
		var st: EvolutionStage = sp.evolution[k]
		var nm := st.display_name if Game.db.has(st.species_id) else "?"
		var part := ("" if k == 0 else "> ") + nm
		var col := UITheme.GOLD if k == cur else (UITheme.PAPER if k < cur else Color(UITheme.MUTED, 0.8))
		if lx + P.width(part, k == cur) > x + w - tag_w:
			break
		P.text(self, Vector2(lx, y), part, col, false, k == cur)
		lx += P.width(part, k == cur) + 4
	if has_line:
		P.text_r(self, lr.end.x - 5, y, "Line >", UITheme.LANTERN)
	y += 11
	var need_txt := ""
	var nxt := sp.next_stage()
	if nxt == null:
		need_txt = "Final form" if has_line else "Does not evolve"
	elif p.evolve_target(Game.db) != null:
		need_txt = "Ready to evolve!"
	elif not Game.db.has(nxt.species_id):
		need_txt = "Later forms are not designed yet"
	else:
		var reqs := EvoRules.requirements(p, Game.evo_ctx())
		var todo: PackedStringArray = []
		for r in reqs:
			if not bool(r["done"]):
				todo.append(String(r["text"]))
		need_txt = "Next %s (%s): %s" % [nxt.display_name, EvoRules.summary(reqs).to_lower(), ", ".join(todo)]
	P.wrap(self, Vector2(x, y), w, need_txt, P.SEAL.lightened(0.35) if need_txt.begins_with("Ready") else UITheme.MUTED, false, 2 if not portrait else 3)


func _draw_actions(d: Rect2) -> void:
	var top := _action_rect(0).position.y
	P.text(self, Vector2(d.position.x + 7, top - 12), "Choose", UITheme.GOLD, false, true)
	for i in rows.size():
		var r := _action_rect(i)
		var on := i == sel
		P.cut_rect(self, r, P.LACQUER_HI if on else P.LACQUER_LO, 2.0)
		var col: Color = rows[i].get("color", UITheme.PAPER)
		if col == P.SEAL:
			col = Color("ff9a8a")
		P.text(self, r.position + Vector2(8, 4), String(rows[i]["text"]), col, false, true)
		P.text(self, r.position + Vector2(8, 15), P.fit(String(rows[i].get("sub", "")), r.size.x - 16), UITheme.MUTED)
		if on:
			P.focus_ring(self, r)
