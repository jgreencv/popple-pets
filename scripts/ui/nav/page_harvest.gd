extends NavPage
## v0.6 nav: Harvest (the old Scroll tab, same rows): locked note, or the sites and the market stall (they open the
## v0.5 HarvestScreen, unchanged) and one row per crew. Other farms can add rows: register_rows("harvest", ...).


func build() -> void:
	rows = []
	if not Game.harvest_unlocked():
		rows = [{"text": "Harvest  (locked)", "sub": HarvestRules.unlock_text(Game.HARVEST_REGION, Game.dojos_beaten), "color": UITheme.MUTED},
			{"text": "Popples gather goods in towns", "sub": "Mines, tea, fish, berries, wood. You sell them at your stall.", "color": UITheme.MUTED}]
		super.build()
		return
	var st := Game.harvest_state
	var ready := Game.harvest_ready_count()
	rows.append({"text": "Harvest sites", "verb": "Open", "badge": ("%d back" % ready) if ready > 0 else "",
		"sub": "Crews %d / %d out   %s" % [st.expeditions.size(), Game.harvest_slots(), ("%d back!" % ready) if ready > 0 else "send Popples to work"],
		"act": func() -> void: shell._harvest.open("harvest")})
	rows.append({"text": "Harvest Market stall", "verb": "Open",
		"sub": "%d goods, worth %d petals   Petals %d" % [st.total_items(), st.value(Game.HARVEST_REGION), Game.bag.petals],
		"act": func() -> void: shell._harvest.open("market")})
	for i in st.expeditions.size():
		var e: Dictionary = st.expeditions[i]
		var ii: int = i
		var done := st.is_done(i, Game.play_time)
		var t := int(ceil(st.remaining(i, Game.play_time)))
		rows.append({"text": String(HarvestRules.site(String(e["site"])).get("name", "")), "verb": "Collect",
			"sub": ("Back! Collect the goods" if done else "Back in %d:%02d   %d Popples" % [t / 60, t % 60, (e["workers"] as Array).size()]),
			"color": UITheme.GOOD if done else UITheme.PAPER, "act": func() -> void:
				var r := Game.harvest_collect(ii)
				say("The crew is home. Goods at your stall." if not r.is_empty() else "Not back yet.")})
	super.build()


func footer_hint(touch: bool) -> String:
	if touch:
		return "Tap a row, then Open"
	return "W / S  move    J  open    Q / E  section    K  back"
