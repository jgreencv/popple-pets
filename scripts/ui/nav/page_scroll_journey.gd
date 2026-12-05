extends NavPage
## v0.6 nav (NAV-SPEC section 8): Scroll > Journey, on parchment. Left page: the story (Act 1 scene 1 goal and its
## steps, each stamped when done). Right page (below, in portrait): the ledger of counters (region explored,
## Popples calmed, contracts, Essence, petals, play time). Rows other farms add with
## register_rows("scroll/journey", ...) join the ledger.

const P := preload("res://scripts/ui/nav/scroll_paper.gd")
const LEDGER_ROW_H := 28.0

var _n_story := 0


func _ready() -> void:
	clip_contents = true


func build() -> void:
	var t := int(Game.region_time)
	rows = P.Model.story_rows(Game.flags, Game.contracted.size(), Game.dojos_beaten)
	_n_story = rows.size()
	rows += [
		{"text": Game.area_name(), "sub": "%d%% explored   %d:%02d in the region" % [Game.exploration.percent(), t / 60, t % 60], "label": Game.area_name(), "value": "%d%%" % Game.exploration.percent()},
		{"text": "Popples calmed  %d" % Game.calmed, "label": "Popples calmed", "value": str(Game.calmed)},
		{"text": "Contracts  %d" % Game.contracted.size(), "label": "Contracts", "value": str(Game.contracted.size())},
		{"text": "Essence  %d / %d" % [int(Game.essence), int(Contract.ESSENCE["max"])], "label": "Essence", "value": "%d / %d" % [int(Game.essence), int(Contract.ESSENCE["max"])]},
		{"text": "Petals  %d" % Game.bag.petals, "label": "Petals", "value": str(Game.bag.petals)},
		{"text": "Play time  %d:%02d" % [int(Game.play_time) / 60, int(Game.play_time) % 60], "label": "Play time", "value": "%d:%02d" % [int(Game.play_time) / 60, int(Game.play_time) % 60]},
	]
	sel = clampi(sel, 0, maxi(0, rows.size() - 1))
	super.build()
	sel = clampi(sel, 0, maxi(0, rows.size() - 1))


func _story_h() -> float:
	return 26.0 + 24.0 + StoryAct1.STEPS.size() * 14.0 + 6.0


func _ledger_origin() -> Vector2:
	if portrait:
		return Vector2(8, _story_h() + 24)
	return Vector2(floorf(size.x / 2.0) + 10, 20)


func _ledger_w() -> float:
	return size.x - 16 if portrait else floorf(size.x / 2.0) - 20


## Story rows are the goal block and the steps list (left page); the rest are ledger lines.
func row_rect(i: int) -> Rect2:
	var lw := size.x - 16 if portrait else floorf(size.x / 2.0) - 16
	var ss := scroll if portrait else 0.0  # landscape: only the ledger page scrolls
	if i < _n_story:
		if i == 0:
			return Rect2(8, 18 - ss, lw, 34)
		return Rect2(8, 54 - ss, lw, StoryAct1.STEPS.size() * 14.0 + 4)
	var o := _ledger_origin()
	var k := i - _n_story
	return Rect2(o.x, o.y + k * LEDGER_ROW_H - scroll, _ledger_w(), LEDGER_ROW_H - 2)


func content_height() -> float:
	var last := row_rect(rows.size() - 1).end.y + scroll if not rows.is_empty() else 0.0
	return maxf(size.y, last + 8)


func handle_action(action: StringName, _event: InputEvent = null) -> bool:
	match action:
		&"up":
			sel = posmod(sel - 1, maxi(1, rows.size()))
		&"down":
			sel = posmod(sel + 1, maxi(1, rows.size()))
		&"confirm":
			activate(sel)
		_:
			return false
	var r := row_rect(sel)
	if r.end.y > size.y:
		scroll += r.end.y - size.y + 4
	elif r.position.y < 0:
		scroll = maxf(0.0, scroll + r.position.y - 4)
	scroll = clampf(scroll, 0.0, maxf(0.0, content_height() - size.y))
	queue_redraw()
	return true


func footer_hint(touch: bool) -> String:
	return "Swipe to read on" if touch else "W / S  read   A / D  chapter"


func _draw() -> void:
	P.spread(self, Rect2(Vector2.ZERO, size), not portrait)
	if not portrait:
		P.ribbon(self, size.x - 26, 0)
	var lw := size.x - 16 if portrait else floorf(size.x / 2.0) - 16
	var y := 6.0 - (scroll if portrait else 0.0)
	P.heading(self, Vector2(8, y), lw, "The story")
	# goal block
	if _n_story > 0:
		var r0 := row_rect(0)
		if sel == 0:
			P.paper_focus(self, r0)
		P.text(self, r0.position + Vector2(6, 2), P.fit(String(rows[0]["text"]), r0.size.x - 12, true), P.INK, true, true)
		P.wrap(self, r0.position + Vector2(6, 13), r0.size.x - 12, String(rows[0].get("sub", "")), P.SEAL, true, 2)
	if _n_story > 1:
		var r1 := row_rect(1)
		if sel == 1:
			P.paper_focus(self, r1)
		var sy := r1.position.y + 3
		for st in StoryAct1.STEPS:
			var done := StoryAct1.step_done(String(st["id"]), Game.flags, Game.contracted.size(), Game.dojos_beaten)
			var cur := StoryAct1.current(Game.flags, Game.contracted.size(), Game.dojos_beaten) == String(st["id"])
			if done:
				P.seal(self, Vector2(r1.position.x + 12, sy + 5), true, 5.0)
			else:
				P.cut_border(self, Rect2(r1.position.x + 8, sy + 1, 9, 9), Color(P.INK, 0.45 if cur else 0.25), 1.0)
			P.text(self, Vector2(r1.position.x + 22, sy), String(st["short"]), P.INK if (done or cur) else P.INK_SOFT, true, cur)
			if cur:
				P.text_r(self, r1.end.x - 6, sy, "now", P.SEAL, true)
			sy += 14
	# ledger
	var o := _ledger_origin()
	P.heading(self, Vector2(o.x, o.y - 14 - scroll), _ledger_w(), "Ledger")
	for i in range(_n_story, rows.size()):
		var rr := row_rect(i)
		if rr.end.y < 0 or rr.position.y > size.y:
			continue
		var r: Dictionary = rows[i]
		if i == sel:
			P.paper_focus(self, rr)
		var label := String(r.get("label", r.get("text", "")))
		var value := String(r.get("value", ""))
		var ty := rr.position.y + (rr.size.y - 10) / 2.0
		P.text(self, Vector2(rr.position.x + 6, ty), label, r.get("color", P.INK), true)
		if value != "":
			P.text_r(self, rr.end.x - 6, ty, value, P.INK, true, true)
			var lx := rr.position.x + 10 + P.width(label)
			var rx := rr.end.x - 10 - P.width(value, true)
			var dx := lx
			while dx < rx:
				draw_rect(Rect2(dx, ty + 8, 1, 1), Color(P.INK, 0.3))
				dx += 3
		elif r.has("sub"):
			P.text_r(self, rr.end.x - 6, ty, P.fit(String(r["sub"]), rr.size.x * 0.55), P.INK_SOFT, true)
	var over := content_height() - size.y
	if over > 0:
		var th := maxf(14.0, size.y * size.y / content_height())
		draw_rect(Rect2(size.x - 5, (size.y - th) * scroll / over, 2, th), Color(P.INK, 0.3))
	if not portrait:
		var by := size.y - 16
		draw_rect(Rect2(8, by - 4, lw, 1), Color(P.INK, 0.12))
		P.text(self, Vector2(8, by), "Region time  %d:%02d" % [int(Game.region_time) / 60, int(Game.region_time) % 60], P.INK_SOFT, true)
