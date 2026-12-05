extends NavPage
## v0.6 nav: Hero > Class, a lacquer list page for the class paths lane's branch change (Game.open_branches(),
## Game.change_class(id), docs/CHANGES-v0.6-classes-races.md). Rows (ClassChangeView): the current class, each
## open branch (name, path, role, first line of its field text, a "Strong" badge when the race has the strong
## affinity), then the locked next steps with what they still need (disabled). One tap or J on an open branch
## changes class at once (level, gear and skill stages are kept); refused in battle with a message.


func build() -> void:
	var ctx := Game.class_ctx()
	var model := ClassChangeView.rows(Game.hero_class, Game.open_branches(), ClassPaths.next_steps(ctx), Game.race_data())
	rows = []
	for m in model:
		var id := String(m["id"])
		var kind := String(m["kind"])
		var bits: PackedStringArray = []
		for k in ["path", "role"]:
			if String(m[k]) != "":
				bits.append(String(m[k]))
		var head := "  ".join(bits)
		var row := {"text": String(m["name"]), "class_id": id, "kind": kind, "desc": String(m["desc"])}
		match kind:
			"current":
				row["sub"] = "%s   You are this class" % head if head != "" else "You are this class"
				row["badge"] = "Now"
				row["color"] = UITheme.GOLD
			"open":
				row["sub"] = ("%s   %s" % [head, "Tap to change" if touch() else "J to change"]) if head != "" else "Open"
				row["verb"] = "Change"
				row["act"] = func() -> void: _change(id)
				if bool(m["strong"]):
					row["badge"] = "Strong"
			"locked":
				row["sub"] = String(m["missing"])
				row["disabled"] = true
				row["color"] = UITheme.MUTED
				row["desc"] = "Locked. %s" % String(m["desc"])
		rows.append(row)
	if rows.size() == 1:
		rows.append({"text": "No branch open yet", "sub": "Levels, seals and Popples open new classes", "disabled": true, "color": UITheme.MUTED})
	super.build()


func _change(id: String) -> void:
	if Game.in_battle():
		say("Class can only be changed out of combat.")
		return
	if Game.change_class(id):
		say(ClassChangeView.now_text(RaceClassDB.class_name_of(id)))
		sel = 0  # the new class is the top row now
	else:
		say("%s is not open yet." % RaceClassDB.class_name_of(id))


func footer_hint(touch_ui: bool) -> String:
	if touch_ui:
		return "Tap an open class to change to it"
	return "W / S  move    J  change class    A / D  chapter    K  back"


## The detail pane: name, path and role, the field text line, and the strong mark or what is missing.
func draw_detail(r: Rect2) -> void:
	draw_rect(r, Color(UITheme.LACQUER, 0.7))
	draw_rect(Rect2(r.position, Vector2(r.size.x, 1)), UITheme.GOLD)
	if sel < 0 or sel >= rows.size():
		return
	var row: Dictionary = rows[sel]
	var x := r.position.x + 8
	var w := r.size.x - 16
	var y := NavFrame.wrap(self, Vector2(x, r.position.y + 8), w, String(row.get("text", "")), UITheme.GOLD, 2)
	var c := RaceClassDB.cls(String(row.get("class_id", "")))
	if c == null:
		NavFrame.wrap(self, Vector2(x, y + 4), w, String(row.get("sub", "")), UITheme.PAPER, 6)
		return
	var kind := String(row.get("kind", ""))
	var state: String = {"current": "Your class", "open": "Open: one tap changes", "locked": "Locked"}.get(kind, "")
	NavFrame.text(self, Vector2(x, y + 2), state, UITheme.GOOD if kind == "open" else UITheme.MUTED)
	y += 16
	y = NavFrame.wrap(self, Vector2(x, y), w, c.field_text, UITheme.PAPER, 5)
	if kind == "locked":
		NavFrame.wrap(self, Vector2(x, y + 4), w, "Needs: " + String(row.get("sub", "")), UITheme.SEAL.lightened(0.3), 3)
	elif String(row.get("badge", "")) == "Strong":
		NavFrame.wrap(self, Vector2(x, y + 4), w, "Strong affinity for your race", UITheme.GOOD, 2)
