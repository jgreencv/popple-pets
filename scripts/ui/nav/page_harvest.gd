extends NavPage
## v0.6 nav: Harvest (the old Scroll tab, same rows): locked note, or the sites and the market stall (they open the
## v0.5 HarvestScreen, unchanged) and one row per crew. Other farms can add rows: register_rows("harvest", ...).
## Follow-up: the 14 world harvest nodes come here too (AreaRuntime -> GameMenu.open_harvest_site(site_id), which is
## goto("harvest", site_id)). The site's row comes first and is focused; when Harvest is open the HarvestScreen opens
## straight on that site (its crew picker, or the crew already out there), so one tap / key at the node reaches it,
## and closing it returns to the field. While Harvest is locked the page says why, naming the site.

var site := ""  ## the site a world node opened this page for ("" = opened from the menu)
var _site_opened := false


func on_enter(arg: String = "") -> void:
	site = arg if not HarvestRules.site(arg).is_empty() else ""
	_site_opened = false


func build() -> void:
	rows = []
	var sd := HarvestRules.site(site) if site != "" else {}
	var sname := String(sd.get("name", site.capitalize()))
	if not Game.harvest_unlocked():
		var why := HarvestRules.unlock_text(Game.HARVEST_REGION, Game.dojos_beaten)
		if site != "":
			rows.append({"text": "%s  (locked)" % sname, "sub": why, "color": UITheme.MUTED, "site": site})
		else:
			rows.append({"text": "Harvest  (locked)", "sub": why, "color": UITheme.MUTED})
		rows.append({"text": "Popples gather goods in towns", "sub": "Mines, tea, fish, berries, wood. You sell them at your stall.", "color": UITheme.MUTED})
		super.build()
		return
	var st := Game.harvest_state
	var ready := Game.harvest_ready_count()
	if site != "":
		var out := st.expedition_at(site) >= 0
		rows.append({"text": sname, "verb": "Open", "site": site, "badge": "crew out" if out else "",
			"sub": "Your crew is out here. Open to see it." if out else "Send a crew of Popples to work here.",
			"act": func() -> void: _open_site()})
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
	if site != "" and not _site_opened:
		_site_opened = true
		sel = 0
		_open_site.call_deferred()


## The HarvestScreen on this page's site: the crew picker, or the site's crew row when a crew is already out there.
func _open_site() -> void:
	if site == "" or shell == null or shell._harvest == null or not Game.harvest_unlocked():
		return
	var hs: HarvestScreen = shell._harvest
	hs.open("harvest")
	if Game.harvest_state.expedition_at(site) < 0:
		hs._start_pick(site)
	else:
		hs._focus_key = "site_" + site
		hs._rebuild()
	print("[popple] harvest site via the menu ", site)


## The shell calls this when the HarvestScreen closes: a page a world node opened hands back to the field.
func on_harvest_closed() -> bool:
	if site != "" and shell != null and shell.mode == "harvest_node":
		shell.close()
		return true
	return false


func footer_hint(touch: bool) -> String:
	if touch:
		return "Tap a row, then Open"
	return "W / S  move    J  open    Q / E  section    K  back"
