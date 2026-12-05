class_name GameMenu
extends CanvasLayer
## In-world menu that pauses the field (v0.6 navigation shell, farm/navigation/NAV-SPEC.md).
## One "lantern lacquer" frame: a ribbon of sections (Hero, Popples, Bag, Scroll, Harvest, System), a chapter strip
## for the sections that have chapters (Hero: Showcase / Resonance / Road; Scroll: Popple Log / Skills / Dojos /
## Journey), the current page (a NavPage) and a footer with Back, a hint or message, and Confirm (the page's verb).
## Esc opens the hub (six tiles, Resume, Save); Tab opens the Scroll at its last chapter; I opens the Bag.
## Pages live in scripts/ui/nav/ and are found through NavRegistry (other farms register sections, chapters,
## pages and rows there instead of editing this file).
## Keys: Q / E (pad LB / RB) cycle sections from anywhere; A / D cycle chapters when the page does not use
## left / right (pages that do: Up from the top row reaches the chapter strip); W A S D move; J / Space / Enter
## confirm; K / Esc back one step (page, then hub or close); Tab / I close; F = the page's third key (Showcase:
## turn the hero); 1 / 2 and pad LT reach the page (loadouts). Mouse and touch: single taps that act on release, a
## vertical swipe scrolls the body, the Skills board drags. Touch arrives as emulated mouse events only.

signal closed

## v0.5 tab names, kept for tests and old callers (_set_tab maps them to routes: NavRegistry.LEGACY_TABS).
const TABS := ["Hero", "Popples", "Bond", "Skills", "Gear", "Dojos", "Journey", "Harvest"]
const TAP_SLOP := 6.0  ## units of travel before a press is no longer a tap (a swipe scrolls instead)
const DRAG_SLOP := 4.0  ## mouse: units of travel with the button down before a drag starts
const HOLD_DRAG := 0.3  ## touch: seconds held still before a drag starts
const WHEEL_STEP := 18.0

var mode := ""  ## how the menu was opened: pause | scroll | bag | a route
var tab := 0  ## the legacy tab index last set with _set_tab
var route := ""  ## the current route: "hub", "hero/gear", "bag" ...

var _root: Control
var _panel: Control  ## the frame Control: shell chrome is drawn here, the page is its child at the body rect
var _overlay: Control  ## above the page: the message toast in portrait
var _page: NavPage
var _harvest: HarvestScreen  ## v0.5 Harvest Market screen (untouched), opened from the Harvest page
var _map: WorldMap  ## follow-up: the environment farm's travel map in its "view" mode (Scroll > Map), made on first use
var _lay: Dictionary = {}
var _sections: Array = []
var _chapters: Array = []
var _from_pause := false
var _last_chapter: Dictionary = {}  ## section -> last route
var _chip_focus := false  ## keyboard focus is on the chapter strip
var _msg := ""
var _msg_t := 0.0
var _rev := -1
var _geom_key := ""
# pointer: press / swipe / drag tracking (panel coordinates)
var _down := Vector2.INF
var _down_t := 0.0
var _down_scroll := 0.0
var _press_target := ""
var _swiping := false
var _drag := false
var _drag_ok := false
var _hover_target := ""

## Compatibility forwards (tests and older code read these on the menu).
var sel: int:
	get:
		return _page.sel if _page else 0
	set(v):
		if _page:
			_page.sel = v
			_page.queue_redraw()
var _rows: Array:
	get:
		return _page.rows if _page else []
var _scroll: float:
	get:
		return _page.scroll if _page else 0.0
	set(v):
		if _page:
			_page.scroll = clampf(v, 0.0, maxf(0.0, _page.content_height() - _page.size.y))
			_page.queue_redraw()
var _content: NavPage:
	get:
		return _page


## A list page whose rows come from a registered Callable (NavRegistry.register_section / register_chapter).
class RowsPage extends NavPage:
	var source: Callable

	func build() -> void:
		var got: Variant = source.call() if source.is_valid() else []
		rows = got if got is Array else []
		super.build()


# ---------- registration API (forwards to NavRegistry; NAV-SPEC section 6) ----------

static func register_section(id: String, title: String, build_rows: Callable, opts: Dictionary = {}) -> void:
	NavRegistry.register_section(id, title, build_rows, opts)


static func register_chapter(section_id: String, id: String, title: String, build_rows: Callable, opts: Dictionary = {}) -> void:
	NavRegistry.register_chapter(section_id, id, title, build_rows, opts)


static func register_page(p_route: String, title: String, make_page: Callable, opts: Dictionary = {}) -> void:
	NavRegistry.register_page(p_route, title, make_page, opts)


static func register_rows(p_route: String, build_rows: Callable, order: int = 100) -> void:
	NavRegistry.register_rows(p_route, build_rows, order)


static func unregister(p_route: String) -> void:
	NavRegistry.unregister(p_route)


static func refresh() -> void:
	NavRegistry.refresh()


# ---------- life cycle ----------

func _ready() -> void:
	layer = 40
	process_mode = Node.PROCESS_MODE_ALWAYS
	_root = Control.new()
	_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_root.theme = UITheme.get_theme()
	_root.visible = false
	add_child(_root)
	var dim := ColorRect.new()
	dim.color = Color(0.06, 0.04, 0.09, 0.62)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_STOP
	_root.add_child(dim)
	_panel = Control.new()
	_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	_panel.draw.connect(_draw_shell)
	_panel.gui_input.connect(_on_panel_input)
	_panel.mouse_exited.connect(func() -> void:
		_hover_target = ""
		_panel.queue_redraw())
	_root.add_child(_panel)
	_overlay = Control.new()
	_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_overlay.draw.connect(_draw_overlay)
	_panel.add_child(_overlay)
	Layout.changed.connect(func(_m: String) -> void: _relayout())
	get_tree().root.size_changed.connect(_relayout)
	_harvest = HarvestScreen.new()
	add_child(_harvest)
	_harvest.closed.connect(func() -> void:
		if is_open():
			if _page and _page.has_method(&"on_harvest_closed") and bool(_page.call(&"on_harvest_closed")):
				return  # a world harvest node opened it: back to the field
			_rebuild())


func is_open() -> bool:
	return _root != null and _root.visible


## pause = the hub; scroll = the Scroll at its last chapter; bag = the Bag; anything else is tried as a route.
func open(p_mode: String) -> void:
	mode = p_mode
	_from_pause = p_mode == "pause"
	var r := "hub"
	match p_mode:
		"pause":
			r = "hub"
		"scroll", "bag":
			r = p_mode
		_:
			r = p_mode if not NavRegistry.entry(p_mode).is_empty() else "hub"
	_show()
	goto(r)


func close() -> void:
	if map_open():
		_map.close()
	if _page:
		_page.on_leave()
		_page.queue_free()
		_page = null
	route = ""
	_drag = false
	_down = Vector2.INF
	_root.visible = false
	get_tree().paused = false
	closed.emit()


func _show() -> void:
	if is_open():
		return
	_root.visible = true
	get_tree().paused = true
	_geom_key = ""
	_apply_geometry()
	_panel.modulate.a = 0.0
	var tw := create_tween()
	tw.tween_property(_panel, "modulate:a", 1.0, 0.12)


## Opens `p_route` (and the menu, if needed). A section opens at its last chapter. Returns false for an unknown route.
func goto(p_route: String, arg: String = "") -> bool:
	var r := p_route
	if r != "hub":
		if NavRegistry.entry(r).is_empty():
			return false
		if not r.contains("/") and not NavRegistry.chapters(r).is_empty():
			r = String(_last_chapter.get(r, NavRegistry.first_route(r)))
	if not is_open():
		mode = r
		_show()
	_set_page(r, arg)
	return true


func current_page() -> NavPage:
	return _page


## Follow-up: a world harvest node (AreaRuntime) comes through the shell: the Harvest page focused on that site, the
## HarvestScreen on top when Harvest is open (closing it returns to the field), or the locked page naming the site.
func open_harvest_site(site_id: String) -> void:
	var was_open := is_open()
	goto("harvest", site_id)
	if not was_open:
		mode = "harvest_node"


## Follow-up: the Hunto map (WorldMap, view mode: no travel) above the shell. The shell hides its frame and ignores
## input while the map is up, so the two never overlap or both read a key; closing the map shows the page again.
func open_map() -> void:
	if not is_open():
		goto("scroll/map")
	if _map == null:
		_map = WorldMap.new()
		add_child(_map)
		_map.closed.connect(func() -> void:
			if _panel:
				_panel.visible = true
			if is_open():
				_rebuild())
	_panel.visible = false
	_map.open("view", Game.area)


func map_open() -> bool:
	return _map != null and _map.is_open()


## A screen of another farm is up over the shell (the Harvest screen or the map): it owns the input.
func _covered() -> bool:
	return (_harvest != null and _harvest.is_open()) or map_open()


## A 2-second message in the footer.
func say(text: String) -> void:
	_msg = text
	_msg_t = 2.0
	_panel.queue_redraw()
	_overlay.queue_redraw()


func _say(text: String) -> void:
	say(text)


func _set_page(r: String, arg: String) -> void:
	if _page:
		_page.on_leave()
		_panel.remove_child(_page)
		_page.queue_free()
		_page = null
	route = r
	_chip_focus = false
	_drag = false
	_down = Vector2.INF
	if r != "hub" and r.contains("/"):
		_last_chapter[NavRegistry.section_of(r)] = r
	_page = _make_page(r)
	_page.shell = self
	_page.route = r
	_panel.add_child(_page)
	_panel.move_child(_overlay, -1)
	_geom_key = ""
	_apply_geometry()
	_page.on_enter(arg)
	_page.rebuild()
	_rev = NavRegistry.revision
	_panel.queue_redraw()


func _make_page(r: String) -> NavPage:
	var path := NavRegistry.HUB_SCRIPT if r == "hub" else ""
	var e := NavRegistry.entry(r) if r != "hub" else {}
	var mk: Callable = e.get("make_page", Callable())
	if mk.is_valid():
		var got: Variant = mk.call()
		if got is NavPage:
			return got
	var br: Callable = e.get("build_rows", Callable())
	if br.is_valid():
		var rp := RowsPage.new()
		rp.source = br
		return rp
	if path == "":
		path = String(e.get("script", ""))
	if path != "" and ResourceLoader.exists(path):
		var sc: Variant = load(path)
		if sc is GDScript:
			var inst: Variant = (sc as GDScript).new()
			if inst is NavPage:
				return inst
	return _coming_soon(String(e.get("title", r)))


func _coming_soon(title: String) -> NavPage:
	var p := RowsPage.new()
	p.source = func() -> Array:
		return [{"text": "Coming soon", "sub": "%s is being built for this update." % title, "color": UITheme.MUTED}]
	return p


# ---------- geometry and rotation ----------

func _portrait() -> bool:
	return Layout.is_portrait()


func _in_hub() -> bool:
	return route == "hub"


func _apply_geometry() -> void:
	var port := _portrait()
	if port:
		var sa := Layout.safe()
		_panel.position = sa.position
		_panel.size = sa.size
	else:
		_panel.position = Vector2.ZERO
		_panel.size = Layout.size()
	_sections = NavRegistry.sections().slice(0, NavRegistry.MAX_RIBBON)
	_chapters = [] if _in_hub() or route == "" else NavRegistry.chapters(NavRegistry.section_of(route))
	_lay = NavFrame.layout(_panel.size, port, _chapters.size() if _chapters.size() > 1 else 0, _sections.size())
	_overlay.position = Vector2.ZERO
	_overlay.size = _panel.size
	if _page:
		var body: Rect2 = _lay["body"]
		if _in_hub():
			var fr: Rect2 = _lay["frame"]
			body = Rect2(fr.position + Vector2(4, 4), fr.size - Vector2(8, 8))
		var key := "%s|%s|%s" % [body, port, route]
		_page.position = body.position
		if key != _geom_key:
			_geom_key = key
			_page.relayout(body.size, port)
		_page.scroll = clampf(_page.scroll, 0.0, maxf(0.0, _page.content_height() - _page.size.y))
	_panel.queue_redraw()


## The phone rotated (or the window changed): re-flow live. Idempotent; the page keeps sel and its mode.
func _relayout() -> void:
	if _root == null:
		return
	if _drag and _page:
		_page.on_drag(NavPage.Drag.CANCEL, Vector2.ZERO)
	_drag = false
	_down = Vector2.INF
	_swiping = false
	_apply_geometry()
	if _page:
		_page.queue_redraw()


func _process(delta: float) -> void:
	if not is_open():
		return
	_panel.visible = not _covered()  # follow-up: the Harvest screen or the map is up: the shell steps aside
	if _rev != NavRegistry.revision and _page:
		_rev = NavRegistry.revision
		_geom_key = ""
		_apply_geometry()
		_page.rebuild()
	if _down != Vector2.INF:
		_down_t += delta
		if _press_target == "body" and _drag_ok and not _drag and not _swiping and _touch_mode() and _down_t >= HOLD_DRAG:
			_drag = true
			_page.on_drag(NavPage.Drag.BEGIN, _local(_down))
	if _msg_t > 0.0:
		_msg_t -= delta
		if _msg_t <= 0.0:
			_panel.queue_redraw()
			_overlay.queue_redraw()


func _touch_mode() -> bool:
	return Layout.touch_ui or _portrait()


# ---------- compatibility forwards (tests, older callers) ----------

func _set_tab(t: int) -> void:
	tab = posmod(t, TABS.size())
	goto(NavRegistry.legacy_route(tab))


func _rebuild() -> void:
	if _page:
		_page.rebuild()
	_panel.queue_redraw()


func _activate(i: int) -> void:
	if _page:
		_page.activate(i)
	if _panel:
		_panel.queue_redraw()


func _to_panel(r: Rect2) -> Rect2:
	if r.size == Vector2.ZERO or _page == null:
		return Rect2()
	return Rect2(r.position + _page.position, r.size)


func _row_rect(i: int) -> Rect2:
	return _to_panel(_page.row_rect(i)) if _page else Rect2()


func _card_rect(i: int) -> Rect2:
	return _to_panel(_page.call(&"card_rect", i)) if _page and _page.has_method(&"card_rect") else Rect2()


func _slot_rect(i: int) -> Rect2:
	return _to_panel(_page.call(&"slot_rect", i)) if _page and _page.has_method(&"slot_rect") else Rect2()


# ---------- navigation ----------

func _section_index() -> int:
	var s := NavRegistry.section_of(route)
	for i in _sections.size():
		if String(_sections[i]["route"]) == s:
			return i
	return -1


func _cycle_section(d: int) -> void:
	if _sections.is_empty():
		return
	var i := _section_index()
	if i < 0:
		i = -1 if d > 0 else 0
	goto(String(_sections[posmod(i + d, _sections.size())]["route"]))


func _chapter_index() -> int:
	for i in _chapters.size():
		if String(_chapters[i]["route"]) == route:
			return i
	return -1


func _cycle_chapter(d: int) -> void:
	if _chapters.size() < 2:
		return
	var keep := _chip_focus
	goto(String(_chapters[posmod(_chapter_index() + d, _chapters.size())]["route"]))
	_chip_focus = keep


## Back one step: the page first (a picker), then the hub (when opened with pause) or close.
func _back() -> void:
	if _page and _page.on_back():
		return
	if not _in_hub() and _from_pause:
		goto("hub")
	else:
		close()


# ---------- keys and pad ----------

func _action_of(event: InputEvent) -> StringName:
	if event is InputEventJoypadMotion:
		return &"aux_toggle" if event.axis == JOY_AXIS_TRIGGER_LEFT and event.axis_value > 0.6 else &""
	if event.is_action_pressed(&"move_up") or event.is_action_pressed(&"ui_up"):
		return &"up"
	if event.is_action_pressed(&"move_down") or event.is_action_pressed(&"ui_down"):
		return &"down"
	if event.is_action_pressed(&"move_left") or event.is_action_pressed(&"ui_left"):
		return &"left"
	if event.is_action_pressed(&"move_right") or event.is_action_pressed(&"ui_right"):
		return &"right"
	if event.is_action_pressed(&"skill_1"):
		return &"q"
	if event.is_action_pressed(&"skill_2"):
		return &"e"
	if event.is_action_pressed(&"skill_3"):
		return &"slot_3"
	if event.is_action_pressed(&"action_1"):
		return &"aux_1"
	if event.is_action_pressed(&"action_2"):
		return &"aux_2"
	if event.is_action_pressed(&"attack") or event.is_action_pressed(&"confirm"):
		return &"confirm"
	if event.is_action_pressed(&"dodge") or event.is_action_pressed(&"cancel") or event.is_action_pressed(&"pause"):
		return &"cancel"
	if event.is_action_pressed(&"scroll") or event.is_action_pressed(&"bag"):
		return &"close"
	return &""


func _unhandled_input(event: InputEvent) -> void:
	if _covered():
		return
	if not is_open() or not (event is InputEventKey or event is InputEventJoypadButton or event is InputEventJoypadMotion):
		return
	if not event.is_pressed() or event.is_echo():
		return
	var a := _action_of(event)
	if a == &"":
		return
	_do_action(a, event)
	get_viewport().set_input_as_handled()
	if _page:
		_page.queue_redraw()
	_panel.queue_redraw()


func _do_action(a: StringName, event: InputEvent = null) -> void:
	match a:
		&"q", &"e":
			if _page and _page.wants_slot_keys():
				_page.handle_action(&"slot_1" if a == &"q" else &"slot_2", event)
			else:
				_cycle_section(-1 if a == &"q" else 1)
		&"cancel":
			_back()
		&"close":
			close()
		&"up", &"down", &"left", &"right", &"confirm":
			if _chip_focus and not _in_hub():
				match a:
					&"left":
						_cycle_chapter(-1)
					&"right":
						_cycle_chapter(1)
					&"down", &"confirm":
						_chip_focus = false
				return
			var used := _page.handle_action(a, event) if _page else false
			if not used and not _in_hub() and _chapters.size() > 1:
				if a == &"left" or a == &"right":
					_cycle_chapter(-1 if a == &"left" else 1)
				elif a == &"up":
					_chip_focus = true
		_:
			if _page:
				_page.handle_action(a, event)


# ---------- pointer (mouse; touch arrives as emulated mouse events) ----------

func _local(p: Vector2) -> Vector2:
	return p - _page.position if _page else p


func _hit(r: Rect2) -> Rect2:
	return NavFrame.hit(r)


## What a panel point is over: close, tab:i, chip:i, back, confirm, body, or "".
func _target_at(p: Vector2) -> String:
	if _page == null:
		return ""
	if _in_hub():
		return "body" if Rect2(_page.position, _page.size).has_point(p) else ""
	if _hit(_lay["close"]).has_point(p):
		return "close"
	var tabs: Array = _lay["tabs"]
	for i in tabs.size():
		if _hit(tabs[i]).has_point(p):
			return "tab:%d" % i
	var chips: Array = _lay["chips"]
	for i in chips.size():
		if _hit(chips[i]).has_point(p):
			return "chip:%d" % i
	if _hit(_lay["back"]).has_point(p):
		return "back"
	if _page.confirm_label() != "" and _hit(_lay["confirm"]).has_point(p):
		return "confirm"
	if Rect2(_page.position, _page.size).has_point(p):
		return "body"
	return ""


func _on_panel_input(event: InputEvent) -> void:
	if _covered():
		return
	# Touch arrives as emulated mouse events (emulate_mouse_from_touch), so only mouse events are read here:
	# reading the touch events too counted one tap twice.
	if event is InputEventScreenTouch or event is InputEventScreenDrag or _page == null:
		return
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.pressed and (mb.button_index == MOUSE_BUTTON_WHEEL_UP or mb.button_index == MOUSE_BUTTON_WHEEL_DOWN):
			_scroll = _scroll + (-WHEEL_STEP if mb.button_index == MOUSE_BUTTON_WHEEL_UP else WHEEL_STEP)
			return
		if mb.button_index != MOUSE_BUTTON_LEFT:
			return
		if mb.pressed:
			_press(mb.position)
		else:
			_release(mb.position)
	elif event is InputEventMouseMotion:
		_motion(event as InputEventMouseMotion)


func _press(p: Vector2) -> void:
	_down = p
	_down_t = 0.0
	_down_scroll = _page.scroll
	_swiping = false
	_drag = false
	_press_target = _target_at(p)
	_drag_ok = _press_target == "body" and _page.can_drag_at(_local(p))


func _motion(mm: InputEventMouseMotion) -> void:
	var p := mm.position
	if _down != Vector2.INF and (mm.button_mask & MOUSE_BUTTON_MASK_LEFT):
		var d := p - _down
		if _drag:
			_page.on_drag(NavPage.Drag.MOVE, _local(p))
			return
		if _press_target == "body":
			if _drag_ok and not _touch_mode() and d.length() > DRAG_SLOP:
				_drag = true
				_page.on_drag(NavPage.Drag.BEGIN, _local(_down))
				_page.on_drag(NavPage.Drag.MOVE, _local(p))
				return
			if not _swiping and (absf(d.y) > TAP_SLOP or d.length() > TAP_SLOP * 1.5):
				_swiping = true
			if _swiping:
				_scroll = _down_scroll - d.y
		elif d.length() > TAP_SLOP:
			_press_target = ""
		return
	var t := _target_at(p)
	if t != _hover_target:
		_hover_target = t
		_panel.queue_redraw()
	if t == "body":
		_page.on_hover(_local(p))


func _release(p: Vector2) -> void:
	if _down == Vector2.INF:
		return
	var target := _press_target
	var was_drag := _drag
	var was_swipe := _swiping
	_down = Vector2.INF
	_drag = false
	_swiping = false
	_press_target = ""
	if was_drag:
		_page.on_drag(NavPage.Drag.END, _local(p))
		_panel.queue_redraw()
		return
	if was_swipe or target == "" or _target_at(p) != target:
		return
	_tap(target, p)


## A finished single tap on a shell target.
func _tap(target: String, p: Vector2) -> void:
	if target == "close":
		close()
		return
	if target == "back":
		_back()
	elif target == "confirm":
		_page.handle_action(&"confirm")
	elif target.begins_with("tab:"):
		var i := int(target.get_slice(":", 1))
		if i < _sections.size():
			goto(String(_sections[i]["route"]))
	elif target.begins_with("chip:"):
		var i2 := int(target.get_slice(":", 1))
		if i2 < _chapters.size():
			goto(String(_chapters[i2]["route"]))
	elif target == "body":
		_chip_focus = false
		_page.on_tap(_local(p))
	if is_open():
		_panel.queue_redraw()
		if _page:
			_page.queue_redraw()


# ---------- drawing: frame, ribbon, chapters, footer ----------

func _draw_shell() -> void:
	if _lay.is_empty() or _page == null:
		return
	var c := _panel
	NavFrame.frame(c, _lay["frame"])
	if _in_hub():
		return
	var port := _portrait()
	var touch := Layout.touch_ui
	# ribbon
	var rib: Rect2 = _lay["ribbon"]
	c.draw_rect(Rect2(rib.position + Vector2(3, 2), Vector2(rib.size.x - 6, 1)), Color(UITheme.GOLD, 0.35))
	var cur := _section_index()
	var tabs: Array = _lay["tabs"]
	for i in mini(tabs.size(), _sections.size()):
		var tr: Rect2 = tabs[i]
		NavFrame.tag(c, tr, String(_sections[i]["title"]), i == cur)
		if _hover_target == "tab:%d" % i and i != cur:
			c.draw_rect(tr, Color(UITheme.HOVER, 0.5), false, 1.0)
		var b := NavRegistry.badge(_sections[i])
		if b != "":
			var bw := UITheme.text_width(b) + 4.0
			var br := Rect2(tr.end.x - bw, tr.position.y, bw, 10)
			c.draw_rect(br, UITheme.SEAL)
			c.draw_string(UITheme.font(), br.position + Vector2(2, 8), b, HORIZONTAL_ALIGNMENT_LEFT, -1, UITheme.FONT_PX, UITheme.PAPER)
	if not port and not touch and not tabs.is_empty():
		_key_cap(Vector2(rib.position.x + 6, rib.position.y + 12), "Q")
		var last: Rect2 = tabs[mini(tabs.size(), _sections.size()) - 1]
		_key_cap(Vector2(last.end.x + 6, rib.position.y + 12), "E")
	var cl: Rect2 = _lay["close"]
	c.draw_rect(cl, Color(UITheme.SEAL, 0.25) if _hover_target != "close" else Color(UITheme.SEAL, 0.5))
	c.draw_rect(cl, UITheme.SEAL, false, 1.0)
	var cc := cl.get_center().floor()
	for k in 9:
		c.draw_rect(Rect2(cc + Vector2(-4 + k, -4 + k), Vector2(1, 1)), UITheme.PAPER)
		c.draw_rect(Rect2(cc + Vector2(4 - k, -4 + k), Vector2(1, 1)), UITheme.PAPER)
	# chapters
	var chips: Array = _lay["chips"]
	if not chips.is_empty():
		var ci := _chapter_index()
		for i in mini(chips.size(), _chapters.size()):
			var r: Rect2 = chips[i]
			NavFrame.chip(c, r, String(_chapters[i]["title"]), i == ci)
			if _chip_focus and i == ci:
				c.draw_rect(r.grow(1), UITheme.FOCUS, false, 1.0)
			elif _hover_target == "chip:%d" % i and i != ci:
				c.draw_rect(r, Color(UITheme.HOVER, 0.5), false, 1.0)
		if not port and not touch and _chip_focus:
			var lastc: Rect2 = chips[chips.size() - 1]
			NavFrame.text(c, Vector2(lastc.end.x + 10, lastc.position.y + 9), "A / D  chapter    S  back to the page", UITheme.MUTED)
	# footer
	var ft: Rect2 = _lay["footer"]
	c.draw_rect(Rect2(ft.position.x + 3, ft.position.y, ft.size.x - 6, 1), Color(UITheme.GOLD, 0.35))
	var bk: Rect2 = _lay["back"]
	NavFrame.button(c, bk, "Back", _hover_target == "back", UITheme.EDGE)
	var cl2 := _page.confirm_label()
	var cf: Rect2 = _lay["confirm"]
	if cl2 != "":
		NavFrame.button(c, cf, cl2, true, UITheme.LANTERN)
		if not touch and not port:
			_key_cap(Vector2(cf.position.x + 6, cf.get_center().y - 5), "J")
	var mid := Rect2(bk.end.x + 8, ft.position.y, (cf.position.x if cl2 != "" else ft.end.x) - bk.end.x - 16, ft.size.y)
	if _msg_t > 0.0 and not port:
		NavFrame.text(c, Vector2(mid.position.x, mid.get_center().y - 5), NavPage._fit(_msg, mid.size.x), UITheme.GOLD)
	elif not port:  # portrait: the footer middle is too narrow for a hint; the verb on Confirm says it
		var h := _page.footer_hint(touch)
		if h != "":
			var lines := 1 if not port else 3
			var y0 := mid.get_center().y - 5.0 * lines
			NavFrame.wrap(c, Vector2(mid.position.x, maxf(mid.position.y + 3, y0)), mid.size.x, h, UITheme.MUTED, lines)


func _key_cap(p: Vector2, k: String) -> void:
	var r := Rect2(p, Vector2(11, 11))
	_panel.draw_rect(r, UITheme.INK)
	_panel.draw_rect(r, Color(UITheme.GOLD, 0.6), false, 1.0)
	_panel.draw_string(UITheme.bold(), Vector2(r.get_center().x - UITheme.text_width(k, UITheme.bold()) / 2.0, r.position.y + 9), k,
		HORIZONTAL_ALIGNMENT_LEFT, -1, UITheme.FONT_PX, UITheme.GOLD)


## Portrait (and the hub): the message as a toast above the footer, over the page.
func _draw_overlay() -> void:
	if _msg_t <= 0.0 or _lay.is_empty():
		return
	if not (_portrait() or _in_hub()):
		return
	var w := minf(UITheme.text_width(_msg) + 16.0, _panel.size.x - 24.0)
	var y: float = (_lay["footer"] as Rect2).position.y - 22.0
	if _in_hub():
		y = (_lay["frame"] as Rect2).end.y - (110.0 if _portrait() else 60.0)
	var r := Rect2(roundf((_panel.size.x - w) / 2.0), y, w, 16)
	_overlay.draw_rect(r, Color(UITheme.INK, 0.94))
	_overlay.draw_rect(r, UITheme.GOLD, false, 1.0)
	_overlay.draw_string(UITheme.font(), r.position + Vector2(8, 11), NavPage._fit(_msg, w - 16.0), HORIZONTAL_ALIGNMENT_LEFT, -1, UITheme.FONT_PX, UITheme.GOLD)
