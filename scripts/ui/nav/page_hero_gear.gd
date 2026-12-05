extends NavPage
## v0.6 nav: Hero > Showcase, the equipment screen (NAV-SPEC section 7). The hero's full-body lockup in the middle
## (current look tier, tap or F to turn front / side / back), four slots on each side (head, body, legs, feet |
## weapon, off-hand, charm, the Resonance seal), stats with compare deltas, gear score, the Resonance set panel and
## the A / B / C tier strip. Slot first, then a short list of owned pieces (Best fit on top), then Equip.
## Single taps (NAV-SPEC section 4): a tap on a slot selects it and opens its piece list; a tap on a piece equips it
## and says the change ("Equipped X  Pow +4"); hover or key focus on a piece shows the compare deltas first.
## Lockups are pre-scaled by the designer and drawn 1:1 in screen pixels (140x316 px = 70x158 units), centred by
## their feet anchor; in portrait a lantern-glow plinth sits behind the figure.
##
## Focus (sel): 0-3 left slots, 4-7 right slots (7 = seal), 8 = set panel, 9-11 = tier thumbnails A, B, C.

const LEFT := ["head", "body", "legs", "feet"]
const RIGHT := ["weapon", "offhand", "charm", "seal"]
const SET_PANEL := 8
const TIER0 := 9
const STAT_NAMES := ["HP", "Pow", "Grd", "Spr", "Spd"]
const STAT_KEYS := ["hp", "pwr", "grd", "spr", "spd"]
const PX := 0.5  ## one lockup pixel in UI units (1 unit = 2 base pixels): drawn 1:1
## Where a slot's leader line meets the figure: [fraction of the figure height above the feet, x offset in units]
const ANCHORS := {"head": [0.9, 0.0], "body": [0.64, -4.0], "legs": [0.3, -5.0], "feet": [0.04, -7.0],
	"weapon": [0.52, 14.0], "offhand": [0.56, -14.0], "charm": [0.5, 6.0], "seal": [0.7, 4.0]}

static var _tex_cache: Dictionary = {}
static var _manifest: Dictionary = {}
static var _warned := false

var _view := 0  ## 0 front, 1 side, 2 back
var _picking := false  ## the piece list for the focused slot is open
var _pick: Array = []  ## [{text, id (or "" = Best fit)}]
var _pick_sel := 0
var _pick_top := 0
var _pick_touched := -1
var _hover := -1


func on_enter(arg: String = "") -> void:
	if arg != "":
		var i := _slot_index(arg)
		if i >= 0:
			sel = i


func on_leave() -> void:
	_picking = false


func build() -> void:
	Game.sync_equipment()  # creates the kit if needed and grants the Lv 36 / 60 pieces the hero has reached
	rows = []
	for i in 8:
		var slot := _slot_id(i)
		var it := _item(slot)
		rows.append({"text": String(it.get("name", "Resonance seal")) if slot != "seal" else "Resonance seal", "sub": _slot_name(slot), "slot": slot})
	rows.append({"text": Game.gear.display_name if Game.gear else "Resonance Gear", "sub": "Set panel"})
	for t in 3:
		rows.append({"text": HeroTier.tier_name(t), "sub": "Look tier %s" % HeroTier.tier_letter(t).to_upper()})
	sel = clampi(sel, 0, rows.size() - 1)
	if _picking:
		_build_pick()
	queue_redraw()


# ---------- model helpers ----------

func _slot_id(i: int) -> String:
	if i < 0 or i >= 8:
		return ""
	return LEFT[i] if i < 4 else RIGHT[i - 4]


func _slot_index(slot: String) -> int:
	var i := LEFT.find(slot)
	if i >= 0:
		return i
	i = RIGHT.find(slot)
	return i + 4 if i >= 0 else -1


static func _slot_name(slot: String) -> String:
	return "Resonance" if slot == "seal" else String(Equipment.SLOT_NAMES.get(slot, slot.capitalize()))


func _item(slot: String) -> Dictionary:
	return Game.equipment.equipped_item(slot) if Game.equipment and slot != "seal" else {}


func _tier() -> int:
	return HeroTier.look_tier(Game.hero_level)


## The tier shown on the lockup: a focused future / past thumbnail previews it.
func _shown_tier() -> int:
	if sel >= TIER0 and not _picking:
		return sel - TIER0
	return _tier()


func _previewing() -> bool:
	return _shown_tier() != _tier()


func _build_pick() -> void:
	var slot := _slot_id(sel)
	_pick = [{"text": "Best fit", "id": ""}]
	for it in Game.equipment.owned_for(slot):
		_pick.append({"text": String(it["name"]), "id": String(it["id"])})
	_pick_sel = clampi(_pick_sel, 0, _pick.size() - 1)


func _open_pick() -> void:
	_picking = true
	_pick_sel = 0
	_pick_top = 0
	_pick_touched = -1
	_build_pick()
	# start on the worn piece
	var cur := Game.equipment.equipped_id(_slot_id(sel))
	for k in _pick.size():
		if String(_pick[k]["id"]) == cur:
			_pick_sel = k
	if portrait:
		scroll = maxf(0.0, content_height() - size.y)  # show the whole list; the figure stays mostly in view
	_keep_pick_visible()
	queue_redraw()


func _close_pick() -> void:
	_picking = false
	scroll = 0.0
	queue_redraw()


func _equip_pick() -> void:
	if _pick_sel < 0 or _pick_sel >= _pick.size():
		return
	if Game.in_battle():
		say("Gear can only be changed out of combat.")
		return
	var id := String(_pick[_pick_sel]["id"])
	var slot := _slot_id(sel)
	var before := Game.hero_stats()
	if id == "":
		var n := Game.equipment.best_fit()
		say(("Best fit: %d piece%s changed%s" % [n, "" if n == 1 else "s", _delta_text(before, Game.hero_stats())]) if n > 0 else "Already wearing the best fit.")
	elif id == Game.equipment.equipped_id(slot):
		say("Already wearing %s." % String(Game.equipment.item(id)["name"]))
	elif Game.equipment.equip(slot, id):
		say("Equipped %s%s" % [String(Game.equipment.item(id)["name"]), _delta_text(before, Game.hero_stats())])
	Events.equipment_changed.emit()
	_picking = false
	scroll = 0.0
	build()


## "  Pow +4  Grd -2" for the stats that changed (the touch compare, in the footer message).
static func _delta_text(a: Stats, b: Stats) -> String:
	var out := ""
	for k in STAT_KEYS.size():
		var d := int(b.get(STAT_KEYS[k])) - int(a.get(STAT_KEYS[k]))
		if d != 0:
			out += "  %s %s%d" % [STAT_NAMES[k], "+" if d > 0 else "", d]
	return out if out != "" else "  (no stat change)"


func _turn() -> void:
	_view = (_view + 1) % 3
	queue_redraw()


func _act_focus() -> void:
	if sel < 7:
		_open_pick()
	elif sel == 7 or sel == SET_PANEL:
		shell.goto("hero/resonance")


# ---------- input ----------

func handle_action(action: StringName, _event: InputEvent = null) -> bool:
	if _picking:
		match action:
			&"up":
				_pick_sel = posmod(_pick_sel - 1, _pick.size())
			&"down":
				_pick_sel = posmod(_pick_sel + 1, _pick.size())
			&"confirm":
				_equip_pick()
				return true
			&"left", &"right":
				pass
			&"slot_3":
				_turn()
			_:
				return false
		_pick_touched = -1
		_keep_pick_visible()
		queue_redraw()
		return true
	match action:
		&"slot_3":
			_turn()
			return true
		&"confirm":
			_act_focus()
			return true
		&"up":
			if sel < 8:
				if sel % 4 == 0:
					return false  # the chapter strip
				sel -= 1
			elif sel == SET_PANEL:
				sel = 3
			else:
				sel = SET_PANEL
		&"down":
			if sel < 8:
				sel = sel + 1 if sel % 4 < 3 else SET_PANEL
			elif sel == SET_PANEL:
				sel = TIER0 + _tier()
		&"left", &"right":
			var d := -1 if action == &"left" else 1
			if sel < 8:
				sel = (sel + 4) % 8
			elif sel >= TIER0:
				sel = clampi(sel + d, TIER0, TIER0 + 2)
		_:
			return false
	_touched = -1
	keep_visible(row_rect(sel))
	queue_redraw()
	return true


func on_tap(pos: Vector2) -> bool:
	if _picking:
		for k in _pick.size():
			if pick_rect(k).has_point(pos):
				_pick_sel = k
				_pick_touched = k
				_equip_pick()  # one tap equips; the message carries the compare
				queue_redraw()
				return true
	for i in rows.size():
		if NavFrame.hit(row_rect(i)).has_point(pos) and not (_picking and i >= SET_PANEL):
			if i >= TIER0:
				_picking = false
				sel = i  # a thumbnail previews that tier
			elif _picking and i == sel:
				_close_pick()  # a tap on the open slot folds its list
			else:
				_picking = false
				sel = i
				_act_focus()  # a slot opens its piece list; the seal and the set panel open Resonance
			queue_redraw()
			return true
	if lockup_rect().has_point(pos):
		_turn()
		return true
	return false


func on_hover(pos: Vector2) -> void:
	if _picking:  # hovering a piece shows its compare deltas (a tap equips it)
		for k in _pick.size():
			if pick_rect(k).has_point(pos) and k != _pick_sel:
				_pick_sel = k
				queue_redraw()
	var h := -1
	for i in rows.size():
		if row_rect(i).has_point(pos):
			h = i
	if h != _hover:
		_hover = h
		queue_redraw()


func on_back() -> bool:
	if _picking:
		_close_pick()
		return true
	if sel >= TIER0 and _previewing():
		sel = TIER0 + _tier()
		queue_redraw()
		return true
	return false


func confirm_label() -> String:
	if _picking:
		return "Best fit" if _pick_sel == 0 else "Equip"
	if sel < 7:
		return "Change"
	if sel == 7:
		return "Resonance"
	if sel == SET_PANEL:
		return "Attune"
	return ""


func footer_hint(touch: bool) -> String:
	if _picking:
		return "Tap a piece to equip it" if touch else "W / S  compare    J  equip    K  back"
	if touch:
		return "Tap a slot to change it. Tap the hero to turn."
	return "WASD  move    J  change    F  turn    Q / E  section    K  back"


# ---------- geometry (page-local, scrolled) ----------

func _sy() -> float:
	return -scroll


func slot_rect(i: int) -> Rect2:
	if i < 0 or i >= 8:
		return Rect2()
	var col := i / 4
	var r := i % 4
	if portrait:
		return Rect2(2 if col == 0 else size.x - 36, 4 + 42 * r + _sy(), 34, 34)
	return Rect2(0 if col == 0 else 170, 4 + 38 * r, 34, 34)


func lockup_rect() -> Rect2:
	if portrait:
		return Rect2(40, _sy(), size.x - 80, 236)
	return Rect2(38, 0, 128, size.y)


## Where the lockup's feet stand (page-local).
func _feet() -> Vector2:
	var lr := lockup_rect()
	if portrait:
		return Vector2(roundf(lr.get_center().x), lr.position.y + 202)
	return Vector2(roundf(lr.get_center().x), lr.position.y + size.y - 5.0)


func _panel_x() -> float:
	return 212.0


func _stats_rect() -> Rect2:
	if portrait:
		return Rect2(2, (240.0 if _picking else 278.0) + _sy(), size.x - 4, 28)
	return Rect2(_panel_x(), 24, size.x - _panel_x(), 26)


func _set_rect() -> Rect2:
	if portrait:
		return Rect2(2, 310 + _sy(), size.x - 4, 34)
	return Rect2(_panel_x(), 53, size.x - _panel_x(), 30)


func _thumb_rect(t: int) -> Rect2:
	if portrait:
		return Rect2(2 + t * 36, 242 + _sy(), 30, 30)
	return Rect2(_panel_x() + 3 + t * 36, 89, 28, 28)


func _detail_rect() -> Rect2:
	if portrait:
		return Rect2(2, 348 + _sy(), size.x - 4, 56)
	return Rect2(_panel_x(), 121, size.x - _panel_x(), size.y - 121)


func _pick_area() -> Rect2:
	if portrait:
		return Rect2(2, 274 + _sy(), size.x - 4, _pick.size() * ROW_PITCH)
	return Rect2(_panel_x(), 53, size.x - _panel_x(), size.y - 53)


func _pick_visible() -> int:
	return _pick.size() if portrait else int(floorf((size.y - 53.0) / ROW_PITCH))


func pick_rect(k: int) -> Rect2:
	if k < 0 or k >= _pick.size():
		return Rect2()
	var a := _pick_area()
	var kk := k - (0 if portrait else _pick_top)
	if not portrait and (kk < 0 or kk >= _pick_visible()):
		return Rect2()
	return Rect2(a.position.x, a.position.y + kk * ROW_PITCH, a.size.x, ROW_H)


func _keep_pick_visible() -> void:
	if portrait:
		keep_visible(pick_rect(_pick_sel))
		return
	var n := _pick_visible()
	if _pick_sel < _pick_top:
		_pick_top = _pick_sel
	elif _pick_sel >= _pick_top + n:
		_pick_top = _pick_sel - n + 1
	_pick_top = clampi(_pick_top, 0, maxi(0, _pick.size() - n))


func row_rect(i: int) -> Rect2:
	if i < 0 or i >= rows.size():
		return Rect2()
	if i < 8:
		return slot_rect(i)
	if _picking:
		return Rect2()
	if i == SET_PANEL:
		return _set_rect()
	return _thumb_rect(i - TIER0)


func content_height() -> float:
	if not portrait:
		return size.y
	if _picking:
		return 274.0 + _pick.size() * ROW_PITCH + 6.0
	return 408.0


# ---------- textures ----------

static func _tex(path: String) -> Texture2D:
	if _tex_cache.has(path):
		return _tex_cache[path]
	var t: Texture2D = load(path) if ResourceLoader.exists(path) else null
	_tex_cache[path] = t
	return t


func _lockup(tier: int, view: int) -> Texture2D:
	var t := _tex(HeroTier.lockup_path(Game.hero, tier, HeroTier.VIEWS[view]))
	if t == null:
		t = _tex(HeroTier.lockup_path(Game.hero, tier, "front"))
		if not _warned:
			_warned = true
			push_warning("[popple] showcase: lockup missing for %s tier %s %s" % [Game.hero, HeroTier.tier_letter(tier), HeroTier.VIEWS[view]])
	return t


static func _height_px(hero: String, tier: int, view: String) -> float:
	if _manifest.is_empty():
		var v: Variant = JSON.parse_string(FileAccess.get_file_as_string(HeroTier.LOCKUP_DIR + "lockups.json")) if FileAccess.file_exists(HeroTier.LOCKUP_DIR + "lockups.json") else null
		_manifest = v if v is Dictionary else {"heroes": {}}
	var h: Dictionary = (_manifest.get("heroes", {}) as Dictionary).get(HeroTier.lockup_hero(hero), {})
	var t: Dictionary = h.get(HeroTier.tier_letter(tier), {})
	return float((t.get("height_px", {}) as Dictionary).get(view, 280.0))


# ---------- drawing ----------

func _draw() -> void:
	if Game.equipment == null:
		return
	_draw_stage()
	for i in 8:
		_draw_slot(i)
	if sel < 8 and not (portrait and slot_rect(sel).end.y < 0.0):
		_draw_leader(sel)
	_draw_header()
	_draw_stats()
	if _picking:
		_draw_pick()
	else:
		_draw_set_panel()
		_draw_tiers()
		_draw_detail()


## The lockup on its lacquer stage: backdrop, lantern glow, plinth, the figure 1:1, and the preview banner.
func _draw_stage() -> void:
	var lr := lockup_rect()
	var feet := _feet()
	var tier := _shown_tier()
	var tex := _lockup(tier, _view)
	# backdrop: a darker niche with a gold hairline arch
	var niche := Rect2(lr.position + Vector2(4, 2), lr.size - Vector2(8, 4))
	draw_rect(niche, Color(UITheme.LACQUER, 0.85))
	draw_rect(Rect2(niche.position.x, niche.position.y, niche.size.x, 1), Color(UITheme.GOLD, 0.35))
	draw_rect(Rect2(niche.position.x, niche.position.y, 1, niche.size.y), Color(UITheme.GOLD, 0.15))
	draw_rect(Rect2(niche.end.x - 1, niche.position.y, 1, niche.size.y), Color(UITheme.GOLD, 0.15))
	# lantern glow behind the figure: stepped ellipses (stronger and wider in portrait)
	var h := _height_px(Game.hero, tier, HeroTier.VIEWS[_view]) * PX
	var gc := feet - Vector2(0, h * 0.52)
	var steps := 7 if portrait else 5
	var rad := (88.0 if portrait else 56.0)
	draw_set_transform(gc, 0.0, Vector2(1.0, 1.45))
	for k in steps:
		var rr := rad * (1.0 - float(k) / steps)
		draw_circle(Vector2.ZERO, rr, Color(UITheme.LANTERN, 0.035 if not portrait else 0.045))
	draw_set_transform(Vector2.ZERO)
	if portrait:
		# a hanging lantern above, with its cord and light rays
		var top := lr.position.y + 6
		draw_rect(Rect2(feet.x - 0.5, top, 1, 14), Color(UITheme.GOLD, 0.5))
		var lan := Rect2(feet.x - 5, top + 14, 10, 12)
		draw_rect(lan, UITheme.SEAL)
		draw_rect(Rect2(lan.position + Vector2(2, 2), Vector2(6, 8)), UITheme.LANTERN)
		draw_rect(Rect2(lan.position + Vector2(-1, -1), Vector2(12, 2)), UITheme.WOOD)
		draw_rect(Rect2(lan.position + Vector2(-1, 11), Vector2(12, 2)), UITheme.WOOD)
		for k in 3:
			var a := Color(UITheme.LANTERN, 0.07 - k * 0.02)
			draw_colored_polygon(PackedVector2Array([lan.get_center() + Vector2(-3, 6), lan.get_center() + Vector2(3, 6),
				Vector2(feet.x + 34 + k * 10, feet.y), Vector2(feet.x - 34 - k * 10, feet.y)]), a)
	# plinth under the feet
	var pw := 64.0 if portrait else 50.0
	draw_set_transform(feet + Vector2(0, 1), 0.0, Vector2(1.0, 0.24 if portrait else 0.15))
	draw_circle(Vector2.ZERO, pw / 2.0 + 4.0, Color(UITheme.LANTERN, 0.18))
	draw_circle(Vector2.ZERO, pw / 2.0, Color(UITheme.INK, 0.9))
	draw_arc(Vector2.ZERO, pw / 2.0, 0.0, TAU, 40, UITheme.GOLD, 2.0)
	draw_circle(Vector2.ZERO, pw / 2.0 - 8.0, Color(UITheme.WOOD, 0.9))
	draw_set_transform(Vector2.ZERO)
	if portrait:
		draw_rect(Rect2(feet.x - pw / 2.0, feet.y + 9, pw, 6), Color(UITheme.INK, 0.9))
		draw_rect(Rect2(feet.x - pw / 2.0, feet.y + 9, pw, 1), Color(UITheme.GOLD, 0.6))
	# the figure, 1:1 in screen pixels, centred by its feet anchor
	if tex:
		var origin := (feet - HeroTier.FEET * PX).round()
		draw_texture_rect(tex, Rect2(origin, HeroTier.CANVAS * PX), false)
	else:
		draw_rect(Rect2(feet - Vector2(14, h), Vector2(28, h)), Color(UITheme.MUTED, 0.3))
	# turn glyph and the view name
	var gp := Vector2(lr.end.x - 18, lr.position.y + (lr.size.y - 18.0 if not portrait else 196.0))
	_turn_glyph(gp)
	var vname := String(HeroTier.VIEWS[_view]).capitalize()
	NavFrame.text(self, Vector2(gp.x + 12 - UITheme.text_width(vname), gp.y - 11), vname, Color(UITheme.MUTED, 0.8))
	if _previewing():
		var t := "Preview: %s" % HeroTier.tier_name(tier) if portrait else "Preview"
		var bw := UITheme.text_width(t, UITheme.bold()) + 12.0
		var br := Rect2(roundf(feet.x - bw / 2.0), lr.position.y + 40.0, bw, 14)
		if not portrait:
			br.position = Vector2(lr.position.x + 6, lr.end.y - 18)
		draw_rect(br, UITheme.SEAL)
		draw_rect(br, UITheme.GOLD, false, 1.0)
		draw_string(UITheme.bold(), br.position + Vector2(6, 10), t, HORIZONTAL_ALIGNMENT_LEFT, -1, UITheme.FONT_PX, UITheme.PAPER)


## A small "turn" glyph: two arcs with arrow heads (tap the hero to turn).
func _turn_glyph(p: Vector2) -> void:
	var c := p + Vector2(6, 6)
	draw_arc(c, 5.0, PI * 1.1, PI * 1.9, 8, Color(UITheme.GOLD, 0.8), 1.0)
	draw_arc(c, 5.0, PI * 0.1, PI * 0.9, 8, Color(UITheme.GOLD, 0.8), 1.0)
	draw_rect(Rect2(c + Vector2(3, -6), Vector2(2, 2)), UITheme.GOLD)
	draw_rect(Rect2(c + Vector2(-5, 4), Vector2(2, 2)), UITheme.GOLD)


func _draw_slot(i: int) -> void:
	var r := slot_rect(i)
	if portrait and (r.end.y < -2.0 or r.position.y > size.y):
		return
	var slot := _slot_id(i)
	var it := _item(slot)
	var trim := Color(0, 0, 0, 0)
	var badge := ""
	var icon_col := UITheme.MUTED
	if slot == "seal":
		var g := Game.gear
		trim = g.trim() if g else trim
		var el := g.active_element() if g else GearSet.AUTO
		icon_col = Elements.COLORS[el] if el != GearSet.AUTO else UITheme.GOLD
		badge = str(g.active_stage()) if g and g.active_stage() > 0 else ""
	elif not it.is_empty():
		trim = GearSet.RARITY_TRIM[clampi(int(it["rarity"]), 0, 5)]
		badge = HeroTier.tier_letter(int(it["tier"])).to_upper()
		icon_col = [Color("c8b89a"), Color("9ad0e8"), UITheme.GOLD][clampi(int(it["tier"]), 0, 2)]
	var on := i == sel
	NavFrame.slot(self, r, null, trim, on, "")
	NavIcons.draw(self, slot, r.position + Vector2(5, 5), 2.0, icon_col)
	if badge != "":
		var bw := UITheme.text_width(badge, UITheme.bold()) + 4.0
		var br := Rect2(r.end - Vector2(bw + 1, 11), Vector2(bw, 10))
		draw_rect(br, UITheme.INK)
		draw_rect(br, trim if trim.a > 0.0 else UITheme.EDGE, false, 1.0)
		draw_string(UITheme.bold(), br.position + Vector2(2, 8), badge, HORIZONTAL_ALIGNMENT_LEFT, -1, UITheme.FONT_PX, UITheme.GOLD)
	if i == _hover and not on:
		draw_rect(r.grow(1), Color(UITheme.HOVER, 0.5), false, 1.0)


## A thin gold leader line from the selected slot to the part of the figure it dresses.
func _draw_leader(i: int) -> void:
	var r := slot_rect(i)
	var slot := _slot_id(i)
	var feet := _feet()
	var h := _height_px(Game.hero, _shown_tier(), HeroTier.VIEWS[_view]) * PX
	var an: Array = ANCHORS.get(slot, [0.5, 0.0])
	var xo := float(an[1]) * (-1.0 if _view == 2 else 1.0) * (0.5 if _view == 1 else 1.0)
	var target := (feet + Vector2(xo, -h * float(an[0]))).round()
	var left := i < 4
	var start := Vector2(r.end.x + 1 if left else r.position.x - 1, roundf(r.get_center().y))
	var elbow := Vector2(start.x + (5.0 if left else -5.0), start.y)
	var col := Color(UITheme.GOLD, 0.9)
	draw_line(start, elbow, col, 1.0)
	draw_line(elbow, target, col, 1.0)
	draw_rect(Rect2(target - Vector2(1, 1), Vector2(3, 3)), UITheme.GOLD)
	draw_rect(Rect2(target - Vector2(3, 3), Vector2(7, 7)), Color(UITheme.GOLD, 0.45), false, 1.0)


func _draw_header() -> void:
	var gs := Game.equipment.gear_score(Game.gear)
	if portrait:
		# name plate under the plinth
		var lr := lockup_rect()
		var y := lr.position.y + 222
		var nm := "%s  Lv %d" % [Game.hero_name(), Game.hero_level]
		draw_string(UITheme.bold(), Vector2(roundf(_feet().x - UITheme.text_width(nm, UITheme.bold()) / 2.0), y + 8), nm, HORIZONTAL_ALIGNMENT_LEFT, -1, UITheme.FONT_PX, UITheme.GOLD)
		return
	var x := _panel_x()
	var w := size.x - x
	draw_string(UITheme.bold(), Vector2(x, 9), Game.hero_name(), HORIZONTAL_ALIGNMENT_LEFT, -1, UITheme.FONT_PX, UITheme.GOLD)
	var lv := "Lv %d" % Game.hero_level
	NavFrame.text(self, Vector2(x + 4 + UITheme.text_width(Game.hero_name(), UITheme.bold()), 1), lv, UITheme.PAPER)
	NavFrame.text(self, Vector2(x, 12), NavPage._fit("%s %s" % [Game.race_name(), Game.class_name_str()], w - 70), UITheme.MUTED)
	# gear score plaque
	var gt := "Gear %d" % gs
	var gw := UITheme.text_width(gt, UITheme.bold()) + 12.0
	var gr := Rect2(x + w - gw, 2, gw, 18)
	draw_rect(gr, Color(UITheme.INK, 0.9))
	draw_rect(gr, UITheme.GOLD, false, 1.0)
	draw_rect(Rect2(gr.position, Vector2(gr.size.x, 2)), UITheme.LANTERN)
	draw_string(UITheme.bold(), gr.position + Vector2(6, 13), gt, HORIZONTAL_ALIGNMENT_LEFT, -1, UITheme.FONT_PX, UITheme.GOLD)


func _draw_stats() -> void:
	var r := _stats_rect()
	if portrait and (r.end.y < 0.0 or r.position.y > size.y):
		return
	var s := Game.hero_stats()
	var vals := [s.hp, s.pwr, s.grd, s.spr, s.spd]
	var deltas := {}
	if _picking and _pick_sel > 0 and _pick_sel < _pick.size():
		deltas = Game.equipment.compare(_slot_id(sel), String(_pick[_pick_sel]["id"]))
	var n := 5
	var extra := 46.0 if portrait else 0.0
	var bw := floorf((r.size.x - extra - 3.0 * (n - 1 + (1 if portrait else 0))) / n)
	for k in n:
		var b := Rect2(r.position.x + k * (bw + 3.0), r.position.y, bw, r.size.y)
		draw_rect(b, Color(UITheme.PANEL, 0.75))
		draw_rect(Rect2(b.position, Vector2(b.size.x, 1)), Color(UITheme.EDGE, 0.9))
		NavFrame.text(self, b.position + Vector2(4, 1), STAT_NAMES[k], UITheme.MUTED)
		var v := str(vals[k])
		var dv := int(deltas.get(STAT_KEYS[k], 0))
		draw_string(UITheme.bold(), b.position + Vector2(4, 22), v, HORIZONTAL_ALIGNMENT_LEFT, -1, UITheme.FONT_PX, UITheme.PAPER)
		if dv != 0:
			var ds := ("+%d" % dv) if dv > 0 else str(dv)
			NavFrame.text(self, Vector2(b.end.x - 3 - UITheme.text_width(ds), b.position.y + 14), ds, UITheme.GOOD if dv > 0 else UITheme.BAD)
			draw_rect(Rect2(b.position.x, b.end.y - 2, b.size.x, 2), UITheme.GOOD if dv > 0 else UITheme.BAD)
	if portrait:
		var gb := Rect2(r.end.x - extra, r.position.y, extra, r.size.y)
		draw_rect(gb, Color(UITheme.INK, 0.9))
		draw_rect(gb, UITheme.GOLD, false, 1.0)
		draw_rect(Rect2(gb.position, Vector2(gb.size.x, 2)), UITheme.LANTERN)
		NavFrame.text(self, gb.position + Vector2(5, 3), "Gear", UITheme.MUTED)
		draw_string(UITheme.bold(), gb.position + Vector2(5, 23), str(Game.equipment.gear_score(Game.gear)), HORIZONTAL_ALIGNMENT_LEFT, -1, UITheme.FONT_PX, UITheme.GOLD)


func _draw_set_panel() -> void:
	var r := _set_rect()
	var g := Game.gear
	if g == null or (portrait and (r.end.y < 0.0 or r.position.y > size.y)):
		return
	var on := sel == SET_PANEL
	draw_rect(r, UITheme.PANEL if on else Color(UITheme.LACQUER, 0.95))
	draw_rect(Rect2(r.position, Vector2(3, r.size.y)), g.trim())
	draw_rect(r, UITheme.FOCUS if on else UITheme.EDGE, false, 1.0)
	var x := r.position.x + 8
	var y := r.position.y + (2.0 if not portrait else 4.0)
	draw_string(UITheme.bold(), Vector2(x, y + 8), g.display_name, HORIZONTAL_ALIGNMENT_LEFT, r.size.x * 0.6, UITheme.FONT_PX, UITheme.PAPER)
	NavFrame.text(self, Vector2(x + 4 + minf(UITheme.text_width(g.display_name, UITheme.bold()), r.size.x * 0.6), y), g.rarity_name(), g.trim())
	var el := g.active_element()
	var line := "Not attuned yet" if el == GearSet.AUTO else "%s  stage %d" % [Elements.name_of(el), g.stage(el)]
	var col: Color = UITheme.MUTED if el == GearSet.AUTO else Elements.COLORS[el]
	NavFrame.text(self, Vector2(x, y + (12.0 if not portrait else 14.0)), line, col)
	if el != GearSet.AUTO:
		NavFrame.pips(self, Vector2(x + UITheme.text_width(line) + 6, y + (14.0 if not portrait else 16.0)), 3, g.stage(el), col)
	var at := "Attune >"
	NavFrame.text(self, Vector2(r.end.x - UITheme.text_width(at) - 6, r.get_center().y - 5), at, UITheme.GOLD if on else Color(UITheme.GOLD, 0.6))


func _draw_tiers() -> void:
	var cur := _tier()
	var shown := _shown_tier()
	var r0 := _thumb_rect(0)
	if portrait and (r0.end.y < 0.0 or r0.position.y > size.y):
		return
	for t in 3:
		var r := _thumb_rect(t)
		draw_rect(r, Color(UITheme.INK, 0.9))
		var tex := _tex(HeroTier.thumb_path(Game.hero, t))
		if tex:
			var hp := _height_px(Game.hero, t, "front") * (0.05393 / 0.22472)
			var top := clampf(HeroTier.THUMB_FEET.y - hp - 1.0, 0.0, 40.0)
			var src := Rect2(0, top, 44, minf(r.size.y * 2.0 - 4.0, 52.0))
			var dst := Rect2(r.position + Vector2(roundf((r.size.x - 22.0) / 2.0), 1), src.size * PX)
			var mod := Color.WHITE if t <= cur else Color(0.38, 0.36, 0.5, 1.0)
			draw_texture_rect_region(tex, dst, src, mod)
		var locked := t > cur
		if locked:
			NavIcons.draw(self, "lock", r.position + Vector2(r.size.x - 13, r.size.y - 13), 1.0, UITheme.MUTED)
		var ring := UITheme.GOLD if t == cur else UITheme.EDGE
		draw_rect(r, ring, false, 1.0)
		if t == cur:
			draw_rect(r.grow(1), Color(UITheme.GOLD, 0.5), false, 1.0)
		if sel == TIER0 + t:
			draw_rect(r.grow(2), UITheme.FOCUS, false, 1.0)
		var lt := HeroTier.tier_letter(t).to_upper()
		draw_rect(Rect2(r.position + Vector2(1, 1), Vector2(8, 9)), UITheme.INK)
		draw_string(UITheme.bold(), r.position + Vector2(2, 9), lt, HORIZONTAL_ALIGNMENT_LEFT, -1, UITheme.FONT_PX, UITheme.GOLD if t <= cur else UITheme.MUTED)
	var cx := _thumb_rect(2).end.x + 8
	var cy := r0.position.y + (2.0 if not portrait else 4.0)
	var head := ("Preview: %s" % HeroTier.tier_name(shown)) if shown != cur else "Look: %s" % HeroTier.tier_name(cur)
	draw_string(UITheme.bold(), Vector2(cx, cy + 8), head, HORIZONTAL_ALIGNMENT_LEFT, size.x - cx - 2, UITheme.FONT_PX, UITheme.GOLD)
	NavFrame.text(self, Vector2(cx, cy + 12), HeroTier.caption(Game.hero_level), UITheme.PAPER if cur < 2 else UITheme.GOOD)


func _draw_detail() -> void:
	var r := _detail_rect()
	if portrait and (r.end.y < 0.0 or r.position.y > size.y):
		return
	draw_rect(Rect2(r.position, Vector2(r.size.x, 1)), Color(UITheme.GOLD, 0.4))
	var x := r.position.x + 2
	var y := r.position.y + 4
	if sel >= 8:
		var txt := "Your Resonance Gear set. Attune it to an element for free." if sel == SET_PANEL else \
			("Tap a thumbnail to preview a look." if touch() else "A / D preview the looks. Your look changes with your level.")
		NavFrame.wrap(self, Vector2(x, y), r.size.x - 4, txt, UITheme.MUTED, 3)
		return
	var slot := _slot_id(sel)
	if slot == "seal":
		NavFrame.text(self, Vector2(x, y), "Resonance seal", UITheme.GOLD)
		NavFrame.wrap(self, Vector2(x, y + 12), r.size.x - 4, "Opens Resonance: attune your set and feed carried sets into it.", UITheme.MUTED, 2)
		return
	var it := _item(slot)
	if it.is_empty():
		NavFrame.text(self, Vector2(x, y), "%s: empty" % _slot_name(slot), UITheme.MUTED)
		return
	draw_string(UITheme.bold(), Vector2(x, y + 8), String(it["name"]), HORIZONTAL_ALIGNMENT_LEFT, r.size.x - 4, UITheme.FONT_PX, UITheme.GOLD)
	var rar := clampi(int(it["rarity"]), 0, 5)
	var meta := "%s   Tier %s   iLv %d   %s" % [_slot_name(slot), HeroTier.tier_letter(int(it["tier"])).to_upper(), int(it["ilvl"]), GearSet.RARITIES[rar]]
	NavFrame.text(self, Vector2(x, y + 11), NavPage._fit(meta, r.size.x - 4), GearSet.RARITY_TRIM[rar])
	var parts: PackedStringArray = []
	for k in 5:
		var v := int(it["stats"].get(STAT_KEYS[k], 0))
		if v != 0:
			parts.append("+%d %s" % [v, STAT_NAMES[k]])
	NavFrame.text(self, Vector2(x, y + 22), "  ".join(parts) if not parts.is_empty() else "No stat bonus (starter piece)", UITheme.GOOD if not parts.is_empty() else UITheme.MUTED)
	var owned := Game.equipment.owned_for(slot).size()
	if portrait or r.size.y > 40.0:
		NavFrame.text(self, Vector2(x, y + 33), "%d piece%s owned for this slot" % [owned, "" if owned == 1 else "s"], UITheme.MUTED)


func _draw_pick() -> void:
	var a := _pick_area()
	var slot := _slot_id(sel)
	if not portrait:
		NavFrame.text(self, Vector2(a.position.x, a.position.y - 1), "", UITheme.MUTED)
	for k in _pick.size():
		var rr := pick_rect(k)
		if rr.size == Vector2.ZERO or rr.end.y < 0.0 or rr.position.y > size.y:
			continue
		var on := k == _pick_sel
		var id := String(_pick[k]["id"])
		draw_rect(rr, UITheme.PANEL if on else Color(UITheme.LACQUER, 0.95))
		draw_rect(Rect2(rr.position, Vector2(rr.size.x, 1)), Color(UITheme.EDGE, 0.6))
		if on:
			draw_rect(Rect2(rr.position, Vector2(3, rr.size.y)), UITheme.FOCUS)
			draw_rect(rr, Color(UITheme.FOCUS, 0.8), false, 1.0)
		if id == "":
			NavIcons.draw(self, "seal", rr.position + Vector2(8, 8), 1.0, UITheme.GOLD)
			draw_string(UITheme.bold(), rr.position + Vector2(26, 12), "Best fit", HORIZONTAL_ALIGNMENT_LEFT, -1, UITheme.FONT_PX, UITheme.GOLD)
			NavFrame.text(self, rr.position + Vector2(26, 15), "Wear the best piece in every slot", UITheme.MUTED)
			continue
		var it := Game.equipment.item(id)
		var rar := clampi(int(it["rarity"]), 0, 5)
		var cell := Rect2(rr.position + Vector2(6, 3), Vector2(22, 22))
		draw_rect(cell, UITheme.INK)
		draw_rect(cell, GearSet.RARITY_TRIM[rar], false, 1.0)
		NavIcons.draw(self, slot, cell.position + Vector2(5, 5), 1.0, [Color("c8b89a"), Color("9ad0e8"), UITheme.GOLD][clampi(int(it["tier"]), 0, 2)])
		var worn := Game.equipment.equipped_id(slot) == id
		draw_string(UITheme.bold(), rr.position + Vector2(34, 12), String(it["name"]), HORIZONTAL_ALIGNMENT_LEFT, rr.size.x - 80, UITheme.FONT_PX, UITheme.PAPER)
		NavFrame.text(self, rr.position + Vector2(34, 15), "Tier %s  iLv %d  %s" % [HeroTier.tier_letter(int(it["tier"])).to_upper(), int(it["ilvl"]), GearSet.RARITIES[rar]], GearSet.RARITY_TRIM[rar])
		if worn:
			var br := Rect2(rr.end.x - 40, rr.position.y + 7, 34, 13)
			draw_rect(br, UITheme.SEAL)
			NavFrame.text(self, br.position + Vector2(4, 2), "Worn", UITheme.PAPER)
	if not portrait:
		if _pick_top > 0:
			NavFrame.text(self, Vector2(size.x - 40, a.position.y - 11), "^ more", UITheme.GOLD)
		if _pick_top + _pick_visible() < _pick.size():
			NavFrame.text(self, Vector2(size.x - 40, size.y - 10), "v more", UITheme.GOLD)
