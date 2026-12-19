class_name NavRegistry
extends RefCounted
## v0.6 navigation: which sections, chapters and pages the menu shell shows (NAV-SPEC sections 6 and 9).
## Stable API for other farms (forwarded on GameMenu): register a section, a chapter, a custom page, or extra rows
## on an open list page, instead of editing menus.gd or our pages. Static, so it is safe to call before any menu
## exists and across scene changes; entries whose Callable died (its object was freed) are dropped.
## Pure: no autoloads and no page types here, so tests/core can check it.
##
## Built-in pages are listed by script path and loaded only if the file exists; a missing one shows a
## "Coming soon" page, so each developer worker can run alone.

const PAGE_DIR := "res://scripts/ui/nav/"
const BUILTIN := [
	{"route": "hero", "title": "Hero", "order": 10},
	{"route": "hero/gear", "title": "Showcase", "order": 10, "script": PAGE_DIR + "page_hero_gear.gd"},
	{"route": "hero/resonance", "title": "Resonance", "order": 20, "script": PAGE_DIR + "page_hero_resonance.gd"},
	{"route": "hero/road", "title": "Road", "order": 30, "script": PAGE_DIR + "page_hero_road.gd"},
	{"route": "hero/class", "title": "Class", "order": 40, "script": PAGE_DIR + "page_hero_class.gd"},
	{"route": "popples", "title": "Popples", "order": 20, "script": PAGE_DIR + "page_popples.gd"},
	{"route": "popples/party", "title": "Party", "order": 10, "script": PAGE_DIR + "page_party.gd", "hidden": true},  # v0.7: opened from a Popple's actions
	{"route": "bag", "title": "Bag", "order": 30, "script": PAGE_DIR + "page_bag.gd"},
	{"route": "scroll", "title": "Scroll", "order": 40},
	{"route": "scroll/log", "title": "Popple Log", "order": 10, "script": PAGE_DIR + "page_scroll_log.gd"},
	{"route": "scroll/skills", "title": "Skills", "order": 20, "script": PAGE_DIR + "page_scroll_skills.gd"},
	{"route": "scroll/dojos", "title": "Dojos", "order": 30, "script": PAGE_DIR + "page_scroll_dojos.gd"},
	{"route": "scroll/journey", "title": "Journey", "order": 40, "script": PAGE_DIR + "page_scroll_journey.gd"},
	{"route": "scroll/map", "title": "Map", "order": 50, "script": PAGE_DIR + "page_scroll_map.gd"},  # follow-up: opens WorldMap (view)
	{"route": "harvest", "title": "Harvest", "order": 50, "script": PAGE_DIR + "page_harvest.gd"},
	{"route": "system", "title": "System", "order": 60, "script": PAGE_DIR + "page_system.gd"},
]
const HUB_SCRIPT := PAGE_DIR + "page_hub.gd"
## The old Scroll tab index (GameMenu.TABS) to its new route, for _set_tab (tests and old callers).
const LEGACY_TABS := ["hero/road", "scroll/log", "popples", "scroll/skills", "hero/resonance", "scroll/dojos", "scroll/journey", "harvest"]
const MAX_RIBBON := 8
const DEFAULT_ORDER := 100

## route -> {route, title, order, build_rows: Callable, make_page: Callable, opts: Dictionary}
static var _entries: Dictionary = {}
## route -> [{build: Callable, order: int}]
static var _rows: Dictionary = {}
static var _hidden: Dictionary = {}  ## built-in routes taken out with unregister
## Bumped on every change and by refresh(); open menus rebuild when it moves.
static var revision := 0


# ---------- registration ----------

static func register_section(id: String, title: String, build_rows: Callable, opts: Dictionary = {}) -> void:
	_put(id, title, build_rows, Callable(), opts)


static func register_chapter(section_id: String, id: String, title: String, build_rows: Callable, opts: Dictionary = {}) -> void:
	_put("%s/%s" % [section_id, id], title, build_rows, Callable(), opts)


static func register_page(route: String, title: String, make_page: Callable, opts: Dictionary = {}) -> void:
	_put(route, title, Callable(), make_page, opts)


## Appends rows (from `build_rows`, called on every build) to a list page: scroll/journey, scroll/dojos, harvest,
## system, and every registered section or chapter. Lower `order` comes first.
static func register_rows(route: String, build_rows: Callable, order: int = 100) -> void:
	var a: Array = _rows.get(route, [])
	a.append({"build": build_rows, "order": order})
	a.sort_custom(func(x: Dictionary, y: Dictionary) -> bool: return int(x["order"]) < int(y["order"]))
	_rows[route] = a
	revision += 1


static func unregister(route: String) -> void:
	_entries.erase(route)
	_rows.erase(route)
	for e in BUILTIN:
		if String(e["route"]) == route:
			_hidden[route] = true
	revision += 1


static func refresh() -> void:
	revision += 1


## Tests: back to the built-ins only.
static func reset() -> void:
	_entries.clear()
	_rows.clear()
	_hidden.clear()
	revision += 1


static func _put(route: String, title: String, build_rows: Callable, make_page: Callable, opts: Dictionary) -> void:
	_hidden.erase(route)
	_entries[route] = {"route": route, "title": title, "order": int(opts.get("order", DEFAULT_ORDER)),
		"build_rows": build_rows, "make_page": make_page, "opts": opts}
	revision += 1


# ---------- queries (used by the shell) ----------

static func _alive(e: Dictionary) -> bool:
	var b: Callable = e.get("build_rows", Callable())
	var m: Callable = e.get("make_page", Callable())
	if b.is_null() and m.is_null():
		return true
	return (not b.is_null() and b.is_valid()) or (not m.is_null() and m.is_valid())


static func _visible(e: Dictionary) -> bool:
	if bool(e.get("hidden", false)):  # a page with a route but no tab or chip
		return false
	var v: Variant = (e.get("opts", {}) as Dictionary).get("visible")
	if v is Callable and (v as Callable).is_valid():
		return bool((v as Callable).call())
	return true


## Every live entry (built-ins merged with registered ones; a registered route replaces a built-in one).
static func all() -> Dictionary:
	var out := {}
	for e in BUILTIN:
		if not _hidden.has(e["route"]):
			out[e["route"]] = (e as Dictionary).duplicate()
	for r in _entries.keys():
		var e: Dictionary = _entries[r]
		if not _alive(e):
			_entries.erase(r)  # its owner was freed
			continue
		out[r] = e
	return out


static func entry(route: String) -> Dictionary:
	return all().get(route, {})


static func _sorted(a: Array) -> Array:
	a.sort_custom(func(x: Dictionary, y: Dictionary) -> bool:
		if int(x["order"]) != int(y["order"]):
			return int(x["order"]) < int(y["order"])
		return String(x["route"]) < String(y["route"]))
	return a


## Visible sections in ribbon order: [{route, title, order, ...}]. The ribbon shows the first MAX_RIBBON.
static func sections() -> Array:
	var out: Array = []
	var all_e := all()
	for r in all_e:
		if not String(r).contains("/") and _visible(all_e[r]):
			out.append(all_e[r])
	return _sorted(out)


## Visible chapters of a section, in order.
static func chapters(section_id: String) -> Array:
	var out: Array = []
	var all_e := all()
	for r in all_e:
		if String(r).get_slice("/", 0) == section_id and String(r).contains("/") and _visible(all_e[r]):
			out.append(all_e[r])
	return _sorted(out)


static func section_of(route: String) -> String:
	return route.get_slice("/", 0)


## The route a section opens at: its first chapter, or the section itself.
static func first_route(section_id: String) -> String:
	var ch := chapters(section_id)
	return String(ch[0]["route"]) if not ch.is_empty() else section_id


## The extra rows other farms registered for a route (dead Callables dropped).
static func extra_rows(route: String) -> Array:
	var out: Array = []
	var a: Array = _rows.get(route, [])
	for x in a.duplicate():
		var c: Callable = x["build"]
		if not c.is_valid():
			a.erase(x)
			continue
		var got: Variant = c.call()
		if got is Array:
			out.append_array(got)
	return out


static func legacy_route(i: int) -> String:
	return LEGACY_TABS[posmod(i, LEGACY_TABS.size())]


## A short badge for a section tab (opts.badge), or "".
static func badge(e: Dictionary) -> String:
	var b: Variant = (e.get("opts", {}) as Dictionary).get("badge")
	if b is Callable and (b as Callable).is_valid():
		return String((b as Callable).call())
	return ""
