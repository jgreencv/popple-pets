extends Node
## "Music" autoload (v0.6): the soundtrack. Tracks, areas, battles and events are looked up in
## data/audio/music.json (MusicMap), so other code only names what is happening:
##
##   Music.play("town_kiln")            a track by id, crossfaded ("" stops)
##   Music.play_for_area("hanyao")      the area's music (id, then its theme, then a fallback); remembered
##   Music.play_for_area(id, "market")  same, with the theme from the caller's own data as the fallback
##   Music.play_for_battle("dojo_floor")   field / dojo_floor / dojo_master / hollows
##   Music.play_event("hollows")        a story moment: a track until Music.resume(), or a jingle
##   Music.resume()                     back to the current area's music
##   Music.jingle("contract")           a short sting over the ducked music
##   Music.combat_ping()                "a field fight is going on": battle music now, the area's again after a pause
##
## It also follows scene changes by itself (the "scenes" table), so a scene with an entry needs no call at all;
## a scene that calls Music in its _ready wins over its table entry.
## Web: browsers block audio until the first tap or key, so nothing starts before the first input; the wanted
## track is remembered and starts then. Volume and mute are options (user://options.cfg), not save data.
## The players use stream playback on every platform: with the web default (sample playback) the tracks were
## silent in the no-threads export (measured by tests/web/music.js), and streams loop and fade the same everywhere.
## Fades run on buses (MusicA / MusicB under Music, plus Jingle).

signal track_changed(id: String)

const OPTIONS_PATH := "user://options.cfg"
const BUS := &"Music"
const BUS_JINGLE := &"Jingle"
const SLOT_BUSES: Array[StringName] = [&"MusicA", &"MusicB"]
const SILENT_DB := -70.0

var map: MusicMap
var volume := 0.8  ## the option, 0..1
var muted := false
var current := ""  ## the track that is playing, or wanted while audio is still locked
var area_id := ""  ## the last area asked for
var area_theme := ""

var _unlocked := true
var _players: Array[AudioStreamPlayer] = []
var _gain: Array[float] = [0.0, 0.0]
var _target: Array[float] = [0.0, 0.0]
var _rate: Array[float] = [1.0, 1.0]
var _active := 0
var _jingle: AudioStreamPlayer
var _jingle_left := 0.0
var _jingle_last := ""
var _jingle_at := -10.0
var _duck := 1.0
var _duck_target := 1.0
var _streams: Dictionary = {}
var _warned: Dictionary = {}
var _scene_id := 0
var _scene_entry: Dictionary = {}
var _explicit := false  ## a scene asked for music since the last frame (so its table entry is skipped)
var _combat_left := 0.0
var _in_combat := false
var _area_poll := 0.0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	map = MusicMap.load_map()
	_unlocked = not OS.has_feature("web")
	_ensure_bus(BUS, &"Master")
	_ensure_bus(BUS_JINGLE, &"Master")
	for i in 2:
		_ensure_bus(SLOT_BUSES[i], BUS)
		var p := AudioStreamPlayer.new()
		p.bus = SLOT_BUSES[i]
		p.playback_type = AudioServer.PLAYBACK_TYPE_STREAM  # see the note on the web above
		add_child(p)
		_players.append(p)
		_set_bus_db(SLOT_BUSES[i], SILENT_DB)
	_jingle = AudioStreamPlayer.new()
	_jingle.bus = BUS_JINGLE
	_jingle.playback_type = AudioServer.PLAYBACK_TYPE_STREAM
	add_child(_jingle)
	_load_options()
	_apply_volume()
	Events.player_hurt.connect(func(_amount: int) -> void: combat_ping())
	Events.enemy_defeated.connect(func(_id: StringName, _pos: Vector2) -> void: combat_ping())


# ---------- public ----------

## Crossfade to a track ("" fades the music out). Asking for the playing track does nothing.
func play(track_id: String, fade: float = 0.8) -> void:
	_explicit = true
	_in_combat = false
	_combat_left = 0.0
	_switch(track_id, fade)


func stop(fade: float = 0.8) -> void:
	play("", fade)


## The music of an area: suiren, town_2, kirimori ... or a road. `theme` (canal, tea_mist, mountain, market,
## kiln, capital, road ...) is used when the id has no entry of its own. Unknown ids still get music.
func play_for_area(id: String, theme: String = "", fade: float = 1.0) -> void:
	area_id = id
	area_theme = theme
	play(map.area_track(id, theme), fade)


## field, dojo_floor, dojo_master (boss), hollows.
func play_for_battle(type: String, fade: float = 0.4) -> void:
	play(map.battle_track(type), fade)


## A named moment from the "events" table: a track (stays until resume()) or a jingle.
func play_event(event_id: String, fade: float = 0.6) -> void:
	var e := map.event(event_id)
	if e.has("jingle"):
		jingle(String(e["jingle"]))
	elif e.has("track"):
		play(String(e["track"]), fade)


## Back to the music of the current area (after a story moment or a fight).
func resume(fade: float = 1.2) -> void:
	_in_combat = false
	_combat_left = 0.0
	if area_id != "":
		_switch(map.area_track(area_id, area_theme), fade)
	elif _scene_entry.has("track"):
		_switch(String(_scene_entry["track"]), fade)


## A short sting (contract, evolution, level_up). The music ducks under it and comes back.
func jingle(id: String) -> void:
	var now := Time.get_ticks_msec() / 1000.0
	if id == _jingle_last and now - _jingle_at < 1.0:
		return  # several level-up cards in one frame make one sound
	_jingle_last = id
	_jingle_at = now
	if not _unlocked or muted:
		return
	var s := _stream(id, false)
	if s == null:
		return
	_jingle.stream = s
	_jingle.play()
	_jingle_left = s.get_length()
	_duck_target = db_to_linear(map.jingle_duck_db(id))


## Called when the hero hits or is hit in the field. Switches to the field battle track in scenes that allow it
## and keeps it while pings keep coming; a few quiet seconds later the area's music returns.
func combat_ping() -> void:
	if not bool(_scene_entry.get("field_combat", false)):
		return
	var fc: Dictionary = map.data.get("field_combat", {})
	_combat_left = float(fc.get("hold_s", 6.0))
	if not _in_combat:
		_in_combat = true
		_switch(map.battle_track("field"), float(fc.get("fade_in_s", 0.35)))


func set_volume(v: float) -> void:
	volume = clampf(v, 0.0, 1.0)
	_apply_volume()
	_save_options()


## Options row: 100 > 80 > 60 > 40 > 20 > 100.
func cycle_volume() -> void:
	set_volume(MusicMap.next_volume(volume))


func set_muted(on: bool) -> void:
	muted = on
	_apply_volume()
	_save_options()


func toggle_muted() -> void:
	set_muted(not muted)


func volume_label() -> String:
	return "%d%%" % roundi(volume * 100.0)


func is_unlocked() -> bool:
	return _unlocked


## The track id that is audibly playing right now ("" when silent or still locked).
func playing_id() -> String:
	return current if _unlocked and _players[_active].playing else ""


# ---------- internals ----------

func _ensure_bus(bus: StringName, send: StringName) -> void:
	if AudioServer.get_bus_index(bus) >= 0:
		return
	AudioServer.add_bus()
	var i := AudioServer.bus_count - 1
	AudioServer.set_bus_name(i, bus)
	AudioServer.set_bus_send(i, send)


func _set_bus_db(bus: StringName, db: float) -> void:
	var i := AudioServer.get_bus_index(bus)
	if i >= 0:
		AudioServer.set_bus_volume_db(i, db)


func _apply_volume() -> void:
	var g := MusicMap.volume_gain(volume)
	_set_bus_db(BUS, linear_to_db(maxf(g * _duck, 0.0003)))
	_set_bus_db(BUS_JINGLE, linear_to_db(maxf(g, 0.0003)))
	for b in [BUS, BUS_JINGLE]:
		var i := AudioServer.get_bus_index(b)
		if i >= 0:
			AudioServer.set_bus_mute(i, muted)


func _stream(id: String, loop: bool) -> AudioStream:
	if _streams.has(id):
		return _streams[id]
	var path := map.file_of(id)
	var s: AudioStream = null
	if path != "" and ResourceLoader.exists(path):
		s = load(path) as AudioStream
	if s == null:
		if not _warned.has(id):
			_warned[id] = true
			push_warning("Music: no audio for '%s' (%s)" % [id, path])
		return null
	if s is AudioStreamOggVorbis:
		(s as AudioStreamOggVorbis).loop = loop
	_streams[id] = s
	return s


func _switch(track_id: String, fade: float) -> void:
	if track_id == current:
		return
	current = track_id
	track_changed.emit(track_id)
	if _unlocked:
		_start(fade)


## Starts `current` on the idle slot and fades the other one out.
func _start(fade: float) -> void:
	var rate := 1.0 / maxf(fade, 0.02)
	var old := _active
	_target[old] = 0.0
	_rate[old] = rate
	if current == "":
		return
	var s := _stream(current, true)
	if s == null:
		return
	var slot := 1 - old
	if _players[slot].playing:  # a fast A > B > A: the idle slot is still fading out, restart it
		_players[slot].stop()
	_players[slot].stream = s
	_gain[slot] = 0.0 if _players[old].playing else 1.0
	_target[slot] = 1.0
	_rate[slot] = rate
	_set_bus_db(SLOT_BUSES[slot], linear_to_db(maxf(_gain[slot], 0.0003)))
	_players[slot].play()
	_active = slot
	print("[popple] music ", current)


func _input(event: InputEvent) -> void:
	if _unlocked:
		return
	var press := false
	if event is InputEventKey:
		press = (event as InputEventKey).pressed
	elif event is InputEventMouseButton:
		press = (event as InputEventMouseButton).pressed
	elif event is InputEventScreenTouch:
		press = (event as InputEventScreenTouch).pressed
	elif event is InputEventJoypadButton:
		press = (event as InputEventJoypadButton).pressed
	if press:
		_unlocked = true
		print("[popple] music unlocked by the first input")
		if current != "":
			_start(0.6)


func _process(delta: float) -> void:
	delta = minf(delta, 0.1)
	_watch_scene(delta)
	# crossfade
	for i in 2:
		if not is_equal_approx(_gain[i], _target[i]):
			_gain[i] = move_toward(_gain[i], _target[i], _rate[i] * delta)
			# equal-power curve so the middle of a crossfade does not dip
			_set_bus_db(SLOT_BUSES[i], linear_to_db(maxf(sin(_gain[i] * PI / 2.0), 0.0003)))
		elif _gain[i] <= 0.0 and _players[i].playing:
			_players[i].stop()
	# jingle ducking
	if _jingle_left > 0.0:
		_jingle_left -= delta
		if _jingle_left <= 0.35:
			_duck_target = 1.0
	if not is_equal_approx(_duck, _duck_target):
		_duck = move_toward(_duck, _duck_target, delta * (6.0 if _duck_target < _duck else 1.4))
		_apply_volume()
	# field combat cools down
	if _in_combat:
		_combat_left -= delta
		if _combat_left <= 0.0:
			var fc: Dictionary = map.data.get("field_combat", {})
			resume(float(fc.get("fade_out_s", 1.6)))
	_explicit = false


## Follows scene changes (and an area id on Game, when the world keeps one) so scenes need no music code.
func _watch_scene(delta: float) -> void:
	var scene := get_tree().current_scene
	if scene == null:
		return
	if scene.get_instance_id() != _scene_id:
		_scene_id = scene.get_instance_id()
		_scene_entry = map.scene(scene.scene_file_path)
		_in_combat = false
		_combat_left = 0.0
		if _explicit:
			return  # the scene chose its own music in _ready
		if _scene_entry.has("track"):
			area_id = ""
			_switch(String(_scene_entry["track"]), 0.8)
		elif _scene_entry.has("battle"):
			_switch(map.battle_track(String(_scene_entry["battle"])), 0.5)
		elif _scene_entry.has("area"):
			var id := _game_area()
			if id == "":
				id = area_id if area_id != "" else String(_scene_entry["area"])
			area_id = id
			_switch(map.area_track(id, area_theme), 1.0)
		return
	if _scene_entry.has("area") and not _in_combat:
		_area_poll -= delta
		if _area_poll <= 0.0:
			_area_poll = 0.5
			var id := _game_area()
			if id != "" and id != area_id:
				area_id = id
				area_theme = ""
				_switch(map.area_track(id), 1.0)


func _game_area() -> String:
	var game := get_node_or_null("/root/Game")
	if game == null:
		return ""
	for prop: String in map.data.get("area_props", []):
		var v: Variant = game.get(prop)
		if (v is String or v is StringName) and String(v) != "":
			return String(v)
	return ""


func _load_options() -> void:
	var cfg := ConfigFile.new()
	if cfg.load(OPTIONS_PATH) == OK:
		volume = clampf(float(cfg.get_value("audio", "music_volume", volume)), 0.0, 1.0)
		muted = bool(cfg.get_value("audio", "music_muted", false))


func _save_options() -> void:
	var cfg := ConfigFile.new()
	cfg.load(OPTIONS_PATH)
	cfg.set_value("audio", "music_volume", volume)
	cfg.set_value("audio", "music_muted", muted)
	cfg.save(OPTIONS_PATH)


func _exit_tree() -> void:
	# let go of the streams so nothing is still in use when the game quits
	for p in _players:
		p.stop()
		p.stream = null
	_jingle.stop()
	_jingle.stream = null
	_streams.clear()
