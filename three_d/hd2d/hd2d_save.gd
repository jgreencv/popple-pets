class_name HD2DSave
extends RefCounted
## HD-2D save file (user://hd2d_save.json), apart from the 2D game's save.json until the two games merge.
## Holds the character (HD2DLook), where you stand and the time of day, the Popples out and at home, knowledge,
## and which wilds you have contracted. The slice autosaves on its own (see HD2DSlice.autosave).
## `boot` carries the choice from the start menu or the creator into the slice scene.

const PATH := "user://hd2d_save.json"
const VERSION := 1

## Set by the start menu or the creator before the slice opens: {mode: "new" | "continue" | "open", look: HD2DLook}.
static var boot: Dictionary = {}
static var pending_name := ""  ## the name signed in the opening (HD2DAwaken), for the creator's card
## First-hour demo (Dec 23): a dojo fight started from the world, {dojo, fight, level}, and how it ended, {fight, won}.
static var battle: Dictionary = {}
static var battle_result: Dictionary = {}
static var newgame_started := false  ## recordings (-- --newgame): the new game starts once, not on every return
static var hero := "sora"  ## who you play: "sora" or "mika" (Jerome, Dec 24: pick between Sora and Mika)
static var resume := ""  ## a story step to pick up when the slice opens again (login night hands back "login_done")


static func exists() -> bool:
	return FileAccess.file_exists(PATH)


static func read() -> Dictionary:
	if not exists():
		return {}
	var d: Variant = JSON.parse_string(FileAccess.get_file_as_string(PATH))
	return d if d is Dictionary and int((d as Dictionary).get("v", 0)) == VERSION else {}


static func write(d: Dictionary) -> bool:
	d["v"] = VERSION
	d["saved_at"] = Time.get_datetime_string_from_system()
	var tmp := PATH + ".tmp"
	var f := FileAccess.open(tmp, FileAccess.WRITE)
	if f == null:
		return false
	f.store_string(JSON.stringify(d, " "))
	f.close()
	return DirAccess.rename_absolute(ProjectSettings.globalize_path(tmp), ProjectSettings.globalize_path(PATH)) == OK


static func erase() -> void:
	if exists():
		DirAccess.remove_absolute(ProjectSettings.globalize_path(PATH))


## A one-line summary for the start menu's Continue.
static func summary() -> String:
	var d := read()
	if d.is_empty():
		return ""
	var look: Dictionary = d.get("look", {})
	var out: Array = d.get("party", [])
	return "%s, %s, %d Popple%s out" % [String(look.get("name", "?")), HD2DLook.PATH_NAMES.get(String(look.get("path", "")), ""),
		out.size(), "" if out.size() == 1 else "s"]
