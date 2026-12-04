extends Node
## "Layout" autoload (v0.5 mobile): picks the screen layout from the window shape and switches it live.
##   landscape: the v0.3 base, 960x540 with stretch scale 2 (480x270 UI units), aspect "keep" (desktop unchanged).
##   portrait:  a 540x960 base with the same scale 2 (270 UI units wide), aspect "expand", so tall phones get
##              more height (about 270x585 on a 19.5:9 phone). The camera shows a taller, narrower slice.
## Desktop keeps integer scaling; touch devices use fractional scaling so a phone in landscape fills the height.
## Also owns: whether the touch UI shows (touch seen / mobile, hidden again when a keyboard key is pressed),
## the safe-area insets in UI units, the orientation option (Auto / Portrait / Landscape) and its lock request,
## and fullscreen-on-first-tap on mobile web.
## Every portrait-aware UI script reads `Layout.size()` / `Layout.safe()` and listens to `changed`.

signal changed(mode: String)
signal touch_changed(on: bool)

const LANDSCAPE_BASE := Vector2i(960, 540)
const PORTRAIT_BASE := Vector2i(540, 960)
const STRETCH := 2.0
## Taller than wide by this much flips to portrait (and the reverse); near-square keeps the current mode.
const HYSTERESIS := 1.05
## Thumb targets in UI units (1 unit = 2 base pixels). 44 units = 88 px at the 2x base (Jerome's ask).
const TARGET_BIG := 44.0  ## ATK diameter
const TARGET := 34.0  ## dodge, skills, mount, Popples
const TARGET_SMALL := 28.0  ## Scroll, Bag, pause chips
const OPTIONS_PATH := "user://options.cfg"
const ORIENTATIONS := ["auto", "portrait", "landscape"]

var mode := "landscape"
var orientation := "auto"  ## the player's option
var touch_ui := false
var force_mode := ""  ## tests: "portrait" / "landscape" overrides the window shape
var force_touch := false  ## tests: show the touch UI regardless of the device
var debug_insets := Rect2()  ## tests: simulated notch insets in UI units (x=left, y=top, w=right, h=bottom)
var _applied := ""
var _last_win := Vector2i.ZERO


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_load_options()
	touch_ui = _detect_touch()
	get_tree().root.size_changed.connect(_on_size_changed)
	_on_size_changed()
	apply_orientation_lock()


# ---------- pure rules (tested in tests/core) ----------

## The layout for a window of `size` pixels. `current` is kept when the window is near square.
static func pick_mode(size: Vector2, current: String = "landscape") -> String:
	if size.x <= 0.0 or size.y <= 0.0:
		return current
	if size.y > size.x * HYSTERESIS:
		return "portrait"
	if size.x > size.y * HYSTERESIS:
		return "landscape"
	return current


## The stretch base for a mode.
static func base_for(m: String) -> Vector2i:
	return PORTRAIT_BASE if m == "portrait" else LANDSCAPE_BASE


## The UI-unit size a window of `win` pixels gets in mode `m` (what `size()` returns once applied).
## Portrait expands to fill; landscape keeps 480x270 (letterboxed). `integer` floors the scale (desktop).
static func ui_size_for(win: Vector2, m: String, integer: bool) -> Vector2:
	var base := Vector2(base_for(m))
	var s := minf(win.x / base.x, win.y / base.y)
	if integer:
		s = maxf(1.0, floorf(s))
	if m != "portrait":
		return base / STRETCH
	return (win / s / STRETCH).floor().max(base / STRETCH)


## Safe-area insets (left, top, right, bottom) in UI units from a safe rect inside a window, both in pixels.
static func insets_for(win: Vector2, safe_px: Rect2, ui: Vector2) -> Rect2:
	if win.x <= 0.0 or safe_px.size == Vector2.ZERO:
		return Rect2()
	var k := ui.x / win.x
	var l := maxf(0.0, safe_px.position.x) * k
	var t := maxf(0.0, safe_px.position.y) * k
	var r := maxf(0.0, win.x - safe_px.end.x) * k
	var b := maxf(0.0, win.y - safe_px.end.y) * k
	return Rect2(ceilf(l), ceilf(t), ceilf(r), ceilf(b))


## The next value of the orientation option (Auto > Portrait > Landscape > Auto).
static func next_orientation(o: String) -> String:
	var i := ORIENTATIONS.find(o)
	return ORIENTATIONS[(i + 1) % ORIENTATIONS.size()]


# ---------- runtime ----------

func is_portrait() -> bool:
	return mode == "portrait"


## The visible UI rect size in UI units (480x270 in landscape, 270 wide and 480+ tall in portrait).
func size() -> Vector2:
	return get_tree().root.get_visible_rect().size


## The safe rect in UI units: the screen minus notch / home-bar insets.
func safe() -> Rect2:
	var s := size()
	var ins := debug_insets
	if ins == Rect2() and (OS.has_feature("mobile") or OS.has_feature("web")):
		var win := Vector2(DisplayServer.window_get_size())
		var sa := Rect2(DisplayServer.get_display_safe_area())
		var scr := Rect2(Vector2(DisplayServer.screen_get_position()), Vector2(DisplayServer.screen_get_size()))
		if sa.size != Vector2.ZERO and scr.size != Vector2.ZERO and OS.has_feature("mobile"):
			ins = insets_for(win, Rect2(sa.position - scr.position, sa.size), s)
	return Rect2(ins.position, s - ins.position - ins.size)


## Fallback for screens without a portrait layout (dojo entrance cutscene, the H controls overlay): in portrait
## the 480x270 design is scaled down to the screen width and centred vertically (letterboxed); in landscape the
## layer is reset. `cam` (optional) gets the matching zoom for a world drawn at 0..480 x 0..270.
func fit_landscape(layer: CanvasLayer, cam: Camera2D = null) -> void:
	var vs := size()
	if is_portrait():
		var z := vs.x / 480.0
		layer.transform = Transform2D(0.0, Vector2(z, z), 0.0, Vector2(0, roundf((vs.y - 270.0 * z) / 2.0)))
		if cam:
			cam.zoom = Vector2(z, z)
			cam.position = Vector2(240, 135)
			cam.enabled = true
			cam.make_current()
	else:
		layer.transform = Transform2D.IDENTITY
		if cam:
			cam.zoom = Vector2.ONE
			cam.position = Vector2(240, 135)


func set_force_mode(m: String) -> void:
	force_mode = m
	_on_size_changed()


func set_touch(on: bool) -> void:
	if on == touch_ui:
		return
	touch_ui = on
	touch_changed.emit(on)


func set_orientation(o: String) -> void:
	orientation = o if o in ORIENTATIONS else "auto"
	_save_options()
	apply_orientation_lock()


## Asks the OS / browser to lock the screen when the player picked Portrait or Landscape; Auto follows the sensor.
func apply_orientation_lock() -> void:
	if OS.has_feature("mobile"):
		var o := DisplayServer.SCREEN_SENSOR
		if orientation == "portrait":
			o = DisplayServer.SCREEN_SENSOR_PORTRAIT
		elif orientation == "landscape":
			o = DisplayServer.SCREEN_SENSOR_LANDSCAPE
		DisplayServer.screen_set_orientation(o)
	elif OS.has_feature("web"):
		# Browsers only lock in fullscreen, and iOS Safari not at all; failures are ignored.
		var js := "try{var o=screen.orientation;if(o){if('%s'==='auto'){o.unlock&&o.unlock();}else{o.lock&&o.lock('%s').catch(function(){});}}}catch(e){}" % [orientation, orientation]
		JavaScriptBridge.eval(js, true)
		JavaScriptBridge.eval("window.poppleOrientation='%s';" % orientation, true)


## size_changed is not always emitted for a window resize (seen under X11 when the content scale changes in the
## same frame), so the window size is also polled once a frame. Cheap: one Vector2i compare.
func _process(_d: float) -> void:
	if get_tree().root.size != _last_win:
		_on_size_changed()


func _on_size_changed() -> void:
	_last_win = get_tree().root.size
	var win := Vector2(get_tree().root.size)
	var m := force_mode if force_mode != "" else pick_mode(win, mode)
	var integer := not (touch_ui or OS.has_feature("mobile"))
	var key := "%s/%s" % [m, integer]
	if key == _applied:
		return
	_applied = key
	var root := get_tree().root
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_CANVAS_ITEMS
	root.content_scale_factor = STRETCH
	root.content_scale_stretch = Window.CONTENT_SCALE_STRETCH_INTEGER if integer else Window.CONTENT_SCALE_STRETCH_FRACTIONAL
	root.content_scale_size = base_for(m)
	root.content_scale_aspect = Window.CONTENT_SCALE_ASPECT_EXPAND if m == "portrait" else Window.CONTENT_SCALE_ASPECT_KEEP
	if m != mode:
		mode = m
		print("[popple] layout %s %s" % [m, size()])
		changed.emit(m)


func _input(event: InputEvent) -> void:
	if event is InputEventScreenTouch and event.pressed:
		if not touch_ui:
			set_touch(true)
			_applied = ""
			_on_size_changed()
	elif event is InputEventKey and event.pressed and not event.echo and touch_ui and not force_touch:
		# a physical keyboard: hide the touch UI until the screen is touched again
		if not OS.has_feature("mobile"):
			set_touch(false)


func _detect_touch() -> bool:
	if force_touch:
		return true
	if OS.has_feature("mobile"):
		return true
	if OS.has_feature("web"):
		var q: Variant = JavaScriptBridge.eval("window.location.search", true)
		if q != null and String(q).contains("touch=1"):
			return true
		# a phone or tablet browser: a coarse pointer and touch points (desktop touch laptops keep the keyboard UI)
		var coarse: Variant = JavaScriptBridge.eval("(navigator.maxTouchPoints>0 && window.matchMedia && matchMedia('(pointer: coarse)').matches) ? 1 : 0", true)
		return coarse != null and int(coarse) == 1
	return false


func _load_options() -> void:
	var cfg := ConfigFile.new()
	if cfg.load(OPTIONS_PATH) == OK:
		orientation = String(cfg.get_value("display", "orientation", "auto"))
		if not orientation in ORIENTATIONS:
			orientation = "auto"


func _save_options() -> void:
	var cfg := ConfigFile.new()
	cfg.load(OPTIONS_PATH)
	cfg.set_value("display", "orientation", orientation)
	cfg.save(OPTIONS_PATH)
