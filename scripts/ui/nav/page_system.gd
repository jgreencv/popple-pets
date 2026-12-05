extends NavPage
## v0.6 nav: System (the old pause list): Resume, Save, Load, Controls, Screen orientation, Music volume and mute
## (the v0.6 music lane's rows, ported from the old menus.gd), Title screen. Every row acts on one tap; Load and
## Title screen ask for a second tap ("confirm" rows, NAV-SPEC section 4).
## Rows: other farms can add more with GameMenu.register_rows("system", ...).


func build() -> void:
	rows = [
		{"text": "Resume", "sub": "Back to the field", "verb": "Resume", "act": func() -> void: shell.close()},
		{"text": "Save game", "sub": _saved_line(), "verb": "Save", "act": save_now},
		{"text": "Load game", "sub": "Last save" if Game.has_save() else "No save yet", "verb": "Load", "disabled": not Game.has_save(), "confirm": true,
			"act": func() -> void:
				shell.close()
				Game.load_game()},
		{"text": "Controls", "sub": "Keys, pad and touch  (H)", "verb": "Show", "act": func() -> void: Help.toggle()},
		{"text": "Screen: %s" % String(Layout.orientation).capitalize(), "sub": "Auto follows rotation", "verb": "Change",
			"act": func() -> void:
				Layout.set_orientation(Layout.next_orientation(Layout.orientation))
				say("Screen: %s%s" % [String(Layout.orientation).capitalize(), "" if Layout.orientation == "auto" else " (locks on phones)"])},
		# --- v0.6 music lane: volume and mute (saved in user://options.cfg, not the save file) ---
		{"text": "Music: %s" % ("Off" if Music.muted else Music.volume_label()), "sub": "Tap to change the volume" if touch() else "J changes the volume",
			"verb": "Change", "act": func() -> void:
				if Music.muted:
					Music.set_muted(false)
				else:
					Music.cycle_volume()
				say("Music volume %s" % Music.volume_label())},
		{"text": "Mute music: %s" % ("On" if Music.muted else "Off"), "sub": "Sound effects stay on", "verb": "Unmute" if Music.muted else "Mute",
			"act": func() -> void:
				Music.toggle_muted()
				say("Music muted." if Music.muted else "Music on.")},
		# --- end v0.6 music lane ---
		{"text": "Title screen", "sub": "Unsaved progress is lost", "verb": "Leave", "confirm": true, "act": func() -> void:
			shell.close()
			Game.goto_scene(Game.TITLE_SCENE, false)},
	]
	super.build()


func save_now() -> void:
	var ok := Game.save_game()
	say("Saved." if ok else "Could not save.")
	if ok and Game.request_dream("save"):
		Game.enter_dream()


static func _saved_line() -> String:
	if not Game.has_save():
		return "Not saved yet"
	var t := FileAccess.get_modified_time(Game.SAVE_PATH)
	var ago := int(Time.get_unix_time_from_system()) - int(t)
	if ago < 60:
		return "Saved just now"
	if ago < 3600:
		return "Saved %d min ago" % (ago / 60)
	return "Saved %d h ago" % (ago / 3600)
