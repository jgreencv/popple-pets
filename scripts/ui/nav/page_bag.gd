extends NavPage
## v0.6 nav (NAV-SPEC section 8): the Bag. Filter tabs (All, Items, Gear, Goods, Key) over a grid of 34-unit cells,
## a fixed detail pane, and the Use flow: one tap on an item (or J) opens the target list in the pane (hero, then
## party, HP bars, refused targets disabled; "+20 HP" on the focused one), one tap on a target (or J) gives one and
## stays in the list while any are left. A tap on gear or goods shows the detail and its verb on Confirm. Back returns to the grid. Gear opens the Hero pages; Goods open the
## Harvest market (read only here). on_enter(arg): a Popple uid makes that Popple the preferred target.

const P := preload("res://scripts/ui/nav/scroll_paper.gd")

var filter := 0  ## index into BagView.FILTERS
var mode := "grid"  ## grid | targets
var entries: Array = []
var targets: Array = []
var _on_filters := false  ## keyboard focus is on the filter tabs (Up from the top row)
var _cell := 0  ## selected cell (kept while the target list is open)
var _top_row := 0  ## first visible grid row
var _item := ""  ## the item being used (targets mode)
var _pref_uid := -1
var _hover := -1
var _t_top := 0  ## first target row shown (landscape)
var _t_armed := -1  ## the target a tap or a key last moved to
var _armed := -1  ## the cell a tap or a key last moved to


func _ready() -> void:
	clip_contents = true


func on_enter(arg: String = "") -> void:
	mode = "grid"
	_on_filters = false
	_pref_uid = int(arg) if arg.is_valid_int() else -1
	if _pref_uid >= 0:
		filter = BagView.FILTERS.find("items")
		_cell = 0
		_top_row = 0


func on_leave() -> void:
	mode = "grid"
	_on_filters = false


func build() -> void:
	entries = BagView.entries(Game.bag, Game.gear_bag, Game.get("equipment") as Object, Game.harvest_state.goods if Game.harvest_state else {}, BagView.FILTERS[filter])
	_cell = clampi(_cell, 0, maxi(0, entries.size() - 1))
	if mode == "targets":
		targets = _make_targets()
		rows = []
		for i in targets.size():
			var t: Dictionary = targets[i]
			var ti: int = i
			rows.append({"text": String(t["name"]), "sub": "HP %d / %d" % [int(t["hp"]), int(t["max"])], "disabled": not bool(t["ok"]),
				"act": func() -> void: _give(ti)})
		sel = clampi(sel, 0, maxi(0, rows.size() - 1))
	else:
		rows = []
		for i in entries.size():
			var e: Dictionary = entries[i]
			var ei: int = i
			rows.append({"text": String(e["name"]), "sub": "x%d" % int(e["count"]), "act": func() -> void: _use_entry(ei)})
		sel = _cell
	_keep_visible()
	super.build()


func relayout(p_size: Vector2, p_portrait: bool) -> void:
	portrait = p_portrait
	size = p_size
	_keep_visible()
	queue_redraw()


# ---------- geometry (page-local units) ----------

func _cols() -> int:
	return 6 if portrait else 7


func _pitch() -> float:
	return 42.0 if portrait else 38.0


func _cell_size() -> float:
	return 38.0 if portrait else 34.0


func _vis_rows() -> int:
	return 4


func _scroll_off() -> float:
	return scroll if portrait else 0.0


func filter_rect(i: int) -> Rect2:
	if portrait:
		return Rect2(1 + i * 52, 0 - _scroll_off(), 50, 34)
	return Rect2(i * 56, 0, 54, 28)


func _filter_hit(i: int) -> Rect2:
	var r := filter_rect(i)
	if r.size.y < 34.0:
		r = r.grow_individual(0, (34.0 - r.size.y) / 2.0, 0, (34.0 - r.size.y) / 2.0)
	return r


func _grid_origin() -> Vector2:
	var gw := _cols() * _pitch() - (_pitch() - _cell_size())
	if portrait:
		return Vector2(floorf((size.x - gw) / 2.0), 38 - _scroll_off())
	return Vector2(floorf((280.0 - gw) / 2.0), 32)


## The drawn rect of grid cell `i` (entries index), or an empty rect when it is scrolled out of view.
func cell_rect(i: int) -> Rect2:
	var row := i / _cols()
	if row < _top_row or row >= _top_row + _vis_rows():
		return Rect2()
	return Rect2(_grid_origin() + Vector2((i % _cols()) * _pitch(), (row - _top_row) * _pitch()), Vector2.ONE * _cell_size())


func _detail_rect() -> Rect2:
	if portrait:
		return Rect2(0, 216 - _scroll_off(), size.x, maxf(size.y - 216, _detail_h()))
	return Rect2(288, 0, size.x - 288, size.y)


func _detail_h() -> float:
	if mode == "targets":
		return 28.0 + targets.size() * 30.0 + 6.0
	return 150.0


func _target_rect(i: int) -> Rect2:
	var d := _detail_rect()
	var k := i - _t_top
	if k < 0 or k >= _t_fit():
		return Rect2()
	return Rect2(d.position.x + 6, d.position.y + 24 + k * 30, d.size.x - 12, 28)


## Target rows that fit in the pane (landscape scrolls the list inside the pane; portrait scrolls the page).
func _t_fit() -> int:
	if portrait:
		return 99
	return int((_detail_rect().size.y - 28) / 30.0)


func row_rect(i: int) -> Rect2:
	return _target_rect(i) if mode == "targets" else cell_rect(i)


func content_height() -> float:
	if not portrait:
		return size.y
	return maxf(size.y, 216.0 + _detail_h())


func _keep_visible() -> void:
	var row := _cell / _cols()
	if row < _top_row:
		_top_row = row
	elif row >= _top_row + _vis_rows():
		_top_row = row - _vis_rows() + 1
	var max_top := maxi(0, (maxi(entries.size(), BagView.CAPACITY) - 1) / _cols() - _vis_rows() + 1)
	_top_row = clampi(_top_row, 0, max_top)
	if mode == "targets" and not portrait:
		_t_top = clampi(_t_top, maxi(0, sel - _t_fit() + 1), mini(sel, maxi(0, targets.size() - _t_fit())))
	if portrait and mode == "targets" and sel < targets.size():
		var r := Rect2(0, 216 + 24 + sel * 30, size.x, 28)
		if r.end.y - scroll > size.y:
			scroll = r.end.y - size.y + 4
		elif r.position.y - scroll < 0:
			scroll = maxf(0.0, r.position.y - 34)
	scroll = clampf(scroll, 0.0, maxf(0.0, content_height() - size.y))


# ---------- actions ----------

func _entry() -> Dictionary:
	return entries[_cell] if _cell >= 0 and _cell < entries.size() else {}


func _use_entry(i: int) -> void:
	if i < 0 or i >= entries.size():
		return
	_cell = i
	var e: Dictionary = entries[i]
	match String(e["kind"]):
		"item":
			if String(e.get("cat", "item")) == "key":
				say("Key items are used where they matter.")
				return
			_item = String(e["id"])
			mode = "targets"
			targets = _make_targets()
			sel = _first_target()
			_t_armed = -1
			_t_top = 0
		"gear_set":
			_go("hero/resonance", "")
		"piece":
			_go("hero/gear", String(e.get("slot", "")))
		"good":
			if not Game.harvest_unlocked():
				say(HarvestRules.unlock_text(Game.HARVEST_REGION, Game.dojos_beaten))
			elif shell and shell.get("_harvest") != null:
				(shell.get("_harvest") as Object).call(&"open", "market")
			else:
				say("Sell goods at the Harvest Market.")


func _first_target() -> int:
	for i in targets.size():
		var p: Popple = targets[i].get("popple")
		if p and p.uid == _pref_uid and bool(targets[i]["ok"]):
			return i
	for i in targets.size():
		if bool(targets[i]["ok"]):
			return i
	return 0


func _hero_node() -> Node:
	return get_tree().get_first_node_in_group(&"player") if is_inside_tree() else null


func _hero_hp() -> Vector2i:
	var h := _hero_node()
	if h and h.get("hp") != null:
		return Vector2i(int(h.get("hp")), int(h.get("max_hp")))
	var mx := Game.hero_max_hp()
	return Vector2i(mx if Game.hero_hp < 0 else mini(Game.hero_hp, mx), mx)


func _make_targets() -> Array:
	var hh := _hero_hp()
	return BagView.targets(Game.bag, _item, Game.hero_name(), hh.x, hh.y, Game.party.members)


func _give(i: int) -> void:
	if i < 0 or i >= targets.size():
		return
	var t: Dictionary = targets[i]
	if not bool(t["ok"]):
		say("It would have no effect." if int(t["hp"]) > 0 else "%s is knocked out." % String(t["name"]))
		return
	var n := 0
	if bool(t["hero"]):
		var h := _hero_node()
		var hh := _hero_hp()
		n = Game.bag.use(_item, hh.x, hh.y)
		if h and h.get("hp") != null:
			h.set("hp", hh.x + n)
		else:
			Game.hero_hp = -1 if hh.x + n >= hh.y else hh.x + n
	else:
		var p: Popple = t["popple"]
		n = Game.bag.use(_item, p.hp, p.max_hp())
		p.hp += n
	say("%s recovers %d HP." % [String(t["name"]), n] if n > 0 else "It would have no effect.")
	if Game.bag.count(_item) <= 0:
		mode = "grid"
		sel = _cell


func _go(route: String, arg: String) -> void:
	if shell and shell.has_method(&"goto"):
		shell.call(&"goto", route, arg)
	else:
		say("Opens %s" % route)


func _set_filter(i: int) -> void:
	filter = posmod(i, BagView.FILTERS.size())
	_armed = -1
	mode = "grid"
	_cell = 0
	_top_row = 0
	build()


# ---------- NavPage ----------

func activate(i: int) -> void:
	if i >= 0 and i < rows.size() and rows[i].has("act") and not bool(rows[i].get("disabled", false)):
		(rows[i]["act"] as Callable).call()
	elif mode == "targets" and i >= 0 and i < targets.size():
		_give(i)  # says why it cannot be used
	build()


func handle_action(action: StringName, _event: InputEvent = null) -> bool:
	if mode == "targets":
		match action:
			&"up":
				sel = posmod(sel - 1, maxi(1, rows.size()))
			&"down":
				sel = posmod(sel + 1, maxi(1, rows.size()))
			&"confirm":
				activate(sel)
			&"left", &"right":
				pass
			_:
				return false
		_t_armed = sel
		_keep_visible()
		queue_redraw()
		return true
	if _on_filters:
		match action:
			&"left":
				_set_filter(filter - 1)
			&"right":
				_set_filter(filter + 1)
			&"down", &"confirm":
				_on_filters = false
			&"up":
				pass
			_:
				return false
		queue_redraw()
		return true
	var cols := _cols()
	var n := entries.size()
	match action:
		&"left":
			if n > 0:
				_cell = posmod(_cell - 1, n)
		&"right":
			if n > 0:
				_cell = posmod(_cell + 1, n)
		&"up":
			if _cell < cols or n == 0:
				_on_filters = true
			else:
				_cell -= cols
		&"down":
			if _cell + cols < n:
				_cell += cols
			elif _cell / cols < (n - 1) / cols:
				_cell = n - 1
		&"confirm":
			activate(_cell)
			return true
		_:
			return false
	sel = _cell
	_armed = _cell
	_keep_visible()
	queue_redraw()
	return true


func on_tap(pos: Vector2) -> bool:
	for i in BagView.FILTERS.size():
		if _filter_hit(i).has_point(pos):
			_on_filters = false
			_set_filter(i)
			return true
	if mode == "targets":
		for i in targets.size():
			if _target_rect(i).has_point(pos):
				sel = i
				_t_armed = i
				activate(i)  # one tap gives one (or says why it cannot)
				queue_redraw()
				return true
	for i in entries.size():
		var r := cell_rect(i)
		if r.size != Vector2.ZERO and r.grow((_pitch() - _cell_size()) / 2.0).has_point(pos):
			_on_filters = false
			mode = "grid"
			_armed = i
			_cell = i
			sel = i
			if _usable(entries[i]):
				activate(i)  # one tap: the target list opens
			else:
				build()  # one tap: the detail and its verb (Open, Sell) on the Confirm button
			queue_redraw()
			return true
	return false


## Items that are used on someone (the tap opens the target list); gear, goods and key items show their detail.
static func _usable(e: Dictionary) -> bool:
	return String(e.get("kind", "")) == "item" and String(e.get("cat", "item")) != "key"


func on_hover(pos: Vector2) -> void:
	var h := -1
	for i in entries.size():
		var r := cell_rect(i)
		if r.size != Vector2.ZERO and r.has_point(pos):
			h = i
	if h != _hover:
		_hover = h
		queue_redraw()


func on_back() -> bool:
	if mode == "targets":
		mode = "grid"
		sel = _cell
		build()
		return true
	if _on_filters:
		_on_filters = false
		queue_redraw()
		return true
	return false


func confirm_label() -> String:
	if mode == "targets":
		return "Give"
	if _on_filters:
		return ""
	var e := _entry()
	match String(e.get("kind", "")):
		"item":
			return "" if String(e.get("cat", "item")) == "key" else "Use"
		"gear_set", "piece":
			return "Open"
		"good":
			return "Sell"
	return ""


func footer_hint(touch: bool) -> String:
	if mode == "targets":
		return "Tap who gets one" if touch else "W / S  choose   J  give   K  back"
	return "Tap an item to use it" if touch else "Arrows  move   J  use   Up from the top row: filters"


# ---------- drawing ----------

func _draw() -> void:
	var name_col := UITheme.PAPER
	# filter tabs: paper slips, the active one paper with ink text and a seal dot
	for i in BagView.FILTERS.size():
		var r := filter_rect(i)
		var on := i == filter
		P.cut_rect(self, r, P.PAPER_DEEP if on else P.WOOD, 2.0)
		if not on:
			draw_rect(Rect2(r.position.x + 2, r.position.y, r.size.x - 4, 1), P.WOOD_HI)
		var t: String = BagView.FILTER_NAMES[i]
		var n := BagView.entries(Game.bag, Game.gear_bag, Game.get("equipment") as Object, Game.harvest_state.goods if Game.harvest_state else {}, BagView.FILTERS[i]).size()
		var label := t if n == 0 or i == 0 else "%s %d" % [t, n]
		P.text_c(self, r.get_center().x + (3 if on else 0), r.position.y + (r.size.y - 10.0) / 2.0, label, P.INK if on else UITheme.PAPER, on, on)
		if on:
			draw_circle(Vector2(r.position.x + 6, r.get_center().y).round(), 2, P.SEAL)
		if _on_filters and on:
			P.focus_ring(self, r)
	# grid: every slot up to the capacity, filled ones with icon, count and trim
	var cap := maxi(BagView.CAPACITY, entries.size())
	for i in cap:
		var r := cell_rect(i)
		if r.size == Vector2.ZERO:
			continue
		if i >= entries.size():
			P.cell(self, r, Color.WHITE, false, true)
			continue
		var e: Dictionary = entries[i]
		var on := i == _cell and not _on_filters
		P.cell(self, r, e["trim"], on and mode == "grid")
		if i == _hover and not on:
			P.cut_border(self, r, Color(UITheme.HOVER, 0.5), 2.0)
		P.item_icon(self, r.get_center() + Vector2(0, -1), e, 1.5)
		if int(e["count"]) > 1:
			var ct := "x%d" % int(e["count"])
			P.text(self, Vector2(r.end.x - P.width(ct) - 3, r.end.y - 11), ct, UITheme.PAPER)
		if mode == "targets" and i == _cell:
			P.focus_ring(self, r, Color(UITheme.FOCUS, 0.5))
	# scroll marks when the grid has more rows than it shows
	var o := _grid_origin()
	var rows_total := (cap - 1) / _cols() + 1
	if rows_total > _vis_rows():
		var gh := _vis_rows() * _pitch() - (_pitch() - _cell_size())
		var tx := o.x + _cols() * _pitch() - (_pitch() - _cell_size()) + 3
		draw_rect(Rect2(tx, o.y, 2, gh), Color(UITheme.EDGE, 0.35))
		var th := gh * _vis_rows() / float(rows_total)
		draw_rect(Rect2(tx, o.y + (gh - th) * _top_row / float(rows_total - _vis_rows()), 2, th), UITheme.GOLD)
	# counter and petals under the grid
	var cy := o.y + _vis_rows() * _pitch() - (_pitch() - _cell_size()) + 2
	P.text(self, Vector2(o.x, cy), BagView.count_line(BagView.entries(Game.bag, Game.gear_bag, Game.get("equipment") as Object, Game.harvest_state.goods if Game.harvest_state else {}, "all").size()), UITheme.MUTED)
	var pt := "%d" % Game.bag.petals
	var gx := o.x + _cols() * _pitch() - (_pitch() - _cell_size())
	P.text(self, Vector2(gx - P.width(pt, true), cy), pt, UITheme.XP, false, true)
	_petal(Vector2(gx - P.width(pt, true) - 8, cy + 5))
	# detail pane
	var d := _detail_rect()
	P.card(self, d, UITheme.LANTERN)
	if mode == "targets":
		_draw_targets(d)
	else:
		_draw_detail(d, name_col)


func _petal(p: Vector2) -> void:
	var c := Color("ff9fb8")
	draw_rect(Rect2(p + Vector2(-1, -3), Vector2(3, 2)), c)
	draw_rect(Rect2(p + Vector2(-3, -1), Vector2(7, 2)), c)
	draw_rect(Rect2(p + Vector2(-1, 1), Vector2(3, 2)), c)
	draw_rect(Rect2(p + Vector2(0, -1), Vector2(1, 1)), UITheme.GOLD)


func _draw_detail(d: Rect2, _name_col: Color) -> void:
	var x := d.position.x + 8
	var y := d.position.y + 8
	var w := d.size.x - 16
	var e := _entry()
	if e.is_empty():
		P.text(self, Vector2(x, y), BagView.FILTER_NAMES[filter], UITheme.GOLD, false, true)
		var msg: String = {
			"all": "The bag is empty. Items, spare gear and Harvest goods show up here.",
			"items": "No items. Healing Tea and other supplies are kept here.",
			"gear": "No spare gear. Calm wild Popples to find Resonance Gear sets.",
			"goods": "No goods yet. Harvest crews bring goods to your stall's storehouse.",
			"key": "No key items yet. Story items will be kept here.",
		}.get(BagView.FILTERS[filter], "")
		P.wrap(self, Vector2(x, y + 16), w, msg, UITheme.MUTED, false, 6)
		return
	var icon_box := Rect2(x, y, 40, 40)
	P.cell(self, icon_box, e["trim"], false)
	P.item_icon(self, icon_box.get_center(), e, 2.0)
	var tx := x + 46
	var tw := w - 46
	var nl := P.wrap_lines(String(e["name"]), tw)
	var ny := y + 1
	for k in mini(2, nl.size()):
		P.text(self, Vector2(tx, ny), nl[k], UITheme.GOLD, false, true)
		ny += 10
	var kind_txt: String = {"item": "Item", "gear_set": "Resonance Gear", "piece": "Equipment", "good": "Harvest goods"}.get(String(e["kind"]), "")
	if String(e.get("cat", "")) == "key":
		kind_txt = "Key item"
	P.text(self, Vector2(tx, ny + 1), "%s   x%d" % [kind_txt, int(e["count"])], UITheme.MUTED)
	if int(e.get("rarity", -1)) >= 0:
		var rn := ""
		match String(e["kind"]):
			"good":
				rn = HarvestRules.rarity_name(int(e["good_rarity"]))
			_:
				rn = ["Common", "Uncommon", "Rare", "Epic", "Legendary", "Mythic"][clampi(int(e["rarity"]), 0, 5)]
		if rn != "":
			draw_rect(Rect2(tx, ny + 14, 6, 6), e["trim"])
			P.text(self, Vector2(tx + 9, ny + 11), rn, e["trim"])
	y += 48
	draw_rect(Rect2(x, y, w, 1), Color(UITheme.EDGE, 0.5))
	y = P.wrap(self, Vector2(x, y + 5), w, String(e["desc"]), UITheme.PAPER, false, 5) + 4
	match String(e["kind"]):
		"item":
			var def: Dictionary = Bag.ITEMS.get(String(e["id"]), {})
			if def.has("heal_frac"):
				P.text(self, Vector2(x, y), "Heals %d%% of max HP (at least %d)" % [int(round(float(def["heal_frac"]) * 100.0)), int(def.get("heal_min", 0))], P.GOOD)
				y += 10
				P.text(self, Vector2(x, y), "Hurt, not knocked out", UITheme.MUTED)
				y += 10
		"good":
			if Game.harvest_unlocked():
				var pr := HarvestRules.price(String(e["id"]), int(e["good_rarity"]), Game.HARVEST_REGION)
				P.text(self, Vector2(x, y), "Sells for about %d petals each" % pr, UITheme.XP)
				y += 10
		"gear_set":
			var g: GearSet = Game.gear_bag[int(e["index"])] if int(e["index"]) < Game.gear_bag.size() else null
			if g:
				P.text(self, Vector2(x, y), "Worn now: %s" % Game.gear.display_name, UITheme.MUTED)
				y += 10
	var verb := confirm_label()
	if verb != "":
		var hint: String = {"Use": "Use: choose who gets it", "Open": "Open: see it on your hero", "Sell": "Sell: opens the market stall"}.get(verb, "")
		P.text(self, Vector2(x, maxf(y + 4, d.end.y - 16) if not portrait else y + 4), hint, UITheme.LANTERN)


func _draw_targets(d: Rect2) -> void:
	var x := d.position.x + 8
	var def: Dictionary = Bag.ITEMS.get(_item, {})
	P.item_icon(self, Vector2(x + 6, d.position.y + 12), {"kind": "item", "id": _item}, 1.0)
	P.text(self, Vector2(x + 16, d.position.y + 6), P.fit("Use %s on" % String(def.get("name", _item)), d.size.x - 60), UITheme.GOLD, false, true)
	P.text_r(self, d.end.x - 8, d.position.y + 6, "x%d" % Game.bag.count(_item), UITheme.PAPER)
	if _t_top > 0:
		P.text_c(self, d.get_center().x, d.position.y + 15, "more above", Color(UITheme.MUTED, 0.7))
	if _t_top + _t_fit() < targets.size():
		P.text_c(self, d.get_center().x, d.end.y - 11, "more below", Color(UITheme.MUTED, 0.7))
	for i in targets.size():
		var t: Dictionary = targets[i]
		var r := _target_rect(i)
		if r.size == Vector2.ZERO:
			continue
		var on := i == sel
		var ok := bool(t["ok"])
		var hp := int(t["hp"])
		var mx := maxi(1, int(t["max"]))
		if on:
			draw_rect(r, Color(UITheme.LANTERN, 0.14))
			P.focus_ring(self, r)
		var col := UITheme.PAPER if ok else Color(UITheme.MUTED, 0.7)
		var p: Popple = t.get("popple")
		var face := Rect2(r.position + Vector2(2, 1), Vector2(24, 26))
		if p:
			P.draw_popple(self, p.species, face, 0.5, false, 1.0 if ok else 0.45)
		else:
			_hero_face(face, ok)
		P.text(self, r.position + Vector2(30, 3), P.fit(String(t["name"]), r.size.x - 100), col, false, true)
		var status := ""
		if hp <= 0:
			status = "Knocked out"
		elif hp >= mx:
			status = "HP full"
		var bw := r.size.x - 36 - 64
		var br := Rect2(r.position + Vector2(30, 16), Vector2(bw, 5))
		P.bar(self, br, float(hp) / mx, P.hp_col(float(hp) / mx) if ok or hp > 0 else Color(UITheme.MUTED, 0.5))
		if on and ok and int(t["gain"]) > 0:
			var gx := br.position.x + 1 + floorf((bw - 2) * float(hp) / mx)
			var gw := floorf((bw - 2) * float(int(t["gain"])) / mx)
			draw_rect(Rect2(gx, br.position.y + 1, gw, 3), Color(P.GOOD, 0.55))
		P.text_r(self, r.end.x - 4, r.position.y + 3, "%d / %d" % [hp, mx], col)
		if on and ok and int(t["gain"]) > 0:
			P.text_r(self, r.end.x - 4, r.position.y + 14, "+%d HP" % int(t["gain"]), P.GOOD, false, true)
		elif status != "":
			P.text_r(self, r.end.x - 4, r.position.y + 14, status, Color(UITheme.MUTED, 0.9))


static var _hero_tex: Texture2D
static var _hero_key := ""


## The hero's head-and-shoulders crop from the field sheet (the same crop the turn bar uses).
func _hero_face(box: Rect2, ok: bool) -> void:
	var sheets: Array = Game.hero_sheets()
	var key := ",".join(sheets)
	if key != _hero_key:
		_hero_key = key
		_hero_tex = SheetLoader.portrait(sheets, Game.hero_height()) if not sheets.is_empty() else null
	if _hero_tex == null:
		return
	var sz := SheetLoader.portrait_size(_hero_tex)
	var k := 1.0
	while k > 0.5 and (sz.x * k > box.size.x or sz.y * k > box.size.y):
		k -= 0.5
	var ds := sz * k
	draw_texture_rect(_hero_tex, Rect2((box.get_center() - ds / 2.0).round(), ds), false, Color(1, 1, 1, 1.0 if ok else 0.45))
