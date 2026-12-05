class_name Equipment
extends RefCounted
## v0.6 nav: the hero's worn equipment (NAV-SPEC section 7). Pure, no autoloads; additive to the save.
## Seven item slots. Ring order on the showcase: left column head, body, legs, feet; right column weapon, offhand,
## charm (then the Resonance seal, which is not an item). ClassData.starter_pieces lists exactly seven names in
## PIECE_ORDER. Tier A pieces come from those names (id "<class>_<slot>", ilvl 1, no stats, so the numbers of a
## v0.5 hero do not move). data/equipment.json holds the tier B / C pieces per path, granted at Lv 36 and Lv 60
## (HeroTier) and equipped only if the slot still holds a lower tier.
## Item: {id, name, slot, path, tier (0-2), ilvl, rarity (0-5), stats: {hp, pwr, grd, spr, spd}}.

const SLOTS := ["head", "body", "legs", "feet", "weapon", "offhand", "charm"]
const PIECE_ORDER := ["weapon", "offhand", "head", "body", "legs", "feet", "charm"]
const SLOT_NAMES := {"head": "Head", "body": "Body", "legs": "Legs", "feet": "Feet", "weapon": "Weapon", "offhand": "Off-hand", "charm": "Charm"}
const STAT_KEYS := ["hp", "pwr", "grd", "spr", "spd"]
const DATA_PATH := "res://data/equipment.json"
const TIER_KEYS := ["b", "c"]

static var _data: Dictionary = {}

var class_id := ""
var path := ""
var items: Dictionary = {}  ## id -> item (owned pieces)
var equipped: Dictionary = {}  ## slot -> id
var granted: PackedStringArray = PackedStringArray()  ## "<path>_<tier key>" grants already given


static func data() -> Dictionary:
	if _data.is_empty():
		var v: Variant = JSON.parse_string(FileAccess.get_file_as_string(DATA_PATH)) if FileAccess.file_exists(DATA_PATH) else null
		_data = v if v is Dictionary else {"tiers": {}, "paths": {}}
	return _data


## "Pauldron Gambeson (teal lacquer pauldron + quilted vest)" -> "Pauldron Gambeson"; "(none: twin blades)" -> "Twin blades".
static func clean_name(s: String) -> String:
	var t := s.strip_edges()
	if t.begins_with("("):
		t = t.trim_prefix("(").trim_suffix(")").trim_prefix("none:").strip_edges()
		return t.left(1).to_upper() + t.substr(1)
	var i := t.find(" (")
	return t.left(i) if i > 0 else t


static func path_of(cd: ClassData) -> String:
	return cd.path if cd != null and cd.path != "" else "sword_master"


static func _item(id: String, p_name: String, slot: String, p_path: String, tier: int, ilvl: int, rarity: int, stats: Dictionary) -> Dictionary:
	var st := {}
	for k in STAT_KEYS:
		st[k] = int(stats.get(k, 0))
	return {"id": id, "name": p_name, "slot": slot, "path": p_path, "tier": tier, "ilvl": ilvl, "rarity": rarity, "stats": st}


static func _norm(it: Dictionary) -> Dictionary:
	return _item(String(it.get("id", "")), String(it.get("name", "")), String(it.get("slot", "")), String(it.get("path", "")),
		int(it.get("tier", 0)), int(it.get("ilvl", 1)), int(it.get("rarity", 0)), it.get("stats", {}) if it.get("stats") is Dictionary else {})


## The tier A kit of a class at `level`, plus any tier B / C pieces the level has earned (granted silently).
static func starter_state(cd: ClassData, level: int) -> Equipment:
	var e := Equipment.new()
	e.class_id = String(cd.id) if cd else "hero"
	e.path = path_of(cd)
	var pieces: PackedStringArray = cd.starter_pieces if cd else PackedStringArray()
	for i in PIECE_ORDER.size():
		var slot: String = PIECE_ORDER[i]
		var nm := clean_name(pieces[i]) if i < pieces.size() else "Plain %s" % String(SLOT_NAMES[slot]).to_lower()
		var it := _item("%s_%s" % [e.class_id, slot], nm, slot, e.path, 0, 1, 0, {})
		e.items[it["id"]] = it
		e.equipped[slot] = it["id"]
	e.grant_for_level(cd, level)
	return e


func item(id: String) -> Dictionary:
	return items.get(id, {})


## Owned pieces for a slot: best tier first, then item level.
func owned_for(slot: String) -> Array:
	var out: Array = []
	for id in items:
		if String(items[id]["slot"]) == slot:
			out.append(items[id])
	out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		if int(a["tier"]) != int(b["tier"]):
			return int(a["tier"]) > int(b["tier"])
		if int(a["ilvl"]) != int(b["ilvl"]):
			return int(a["ilvl"]) > int(b["ilvl"])
		return String(a["id"]) < String(b["id"]))
	return out


func equipped_id(slot: String) -> String:
	return String(equipped.get(slot, ""))


func equipped_item(slot: String) -> Dictionary:
	return item(equipped_id(slot))


## Wears an owned piece in its own slot. Refuses unknown pieces and the wrong slot.
func equip(slot: String, id: String) -> bool:
	if not slot in SLOTS or not items.has(id) or String(items[id]["slot"]) != slot:
		return false
	equipped[slot] = id
	return true


static func _score(it: Dictionary) -> int:
	var s := 0
	for k in STAT_KEYS:
		s += int(it["stats"].get(k, 0))
	return int(it["tier"]) * 10000 + int(it["ilvl"]) * 20 + int(it["rarity"]) * 10 + s


## Equips the best owned piece in every slot ("Recommended gear"). Returns the number of slots changed.
func best_fit() -> int:
	var n := 0
	for slot in SLOTS:
		var best := ""
		var bs := -1
		for it in owned_for(slot):
			var sc := _score(it)
			if sc > bs:
				bs = sc
				best = String(it["id"])
		if best != "" and best != equipped_id(slot):
			equipped[slot] = best
			n += 1
	return n


## The stat bonus of everything worn (tier A adds nothing).
func bonus() -> Stats:
	var s := Stats.make(0, 0, 0, 0, 0)
	for slot in SLOTS:
		var it := equipped_item(slot)
		if it.is_empty():
			continue
		var st: Dictionary = it["stats"]
		s.hp += int(st.get("hp", 0))
		s.pwr += int(st.get("pwr", 0))
		s.grd += int(st.get("grd", 0))
		s.spr += int(st.get("spr", 0))
		s.spd += int(st.get("spd", 0))
	return s


## Adds `b` into `s` (in place) and returns `s`.
static func add_stats(s: Stats, b: Stats) -> Stats:
	s.hp += b.hp
	s.pwr += b.pwr
	s.grd += b.grd
	s.spr += b.spr
	s.spd += b.spd
	return s


## Stat deltas of wearing `id` instead of what the slot holds now: {hp, pwr, grd, spr, spd} (+ = better).
func compare(slot: String, id: String) -> Dictionary:
	var out := {}
	var cur := equipped_item(slot)
	var nw := item(id)
	for k in STAT_KEYS:
		var a := int(cur["stats"].get(k, 0)) if not cur.is_empty() else 0
		var b := int(nw["stats"].get(k, 0)) if not nw.is_empty() else 0
		out[k] = b - a
	return out


## One number for the hero's kit: per worn piece ilvl + 4 * rarity, plus 12 * the Resonance set's active stage,
## plus 2 * the sum of all element stages.
func gear_score(gear: GearSet) -> int:
	var s := 0
	for slot in SLOTS:
		var it := equipped_item(slot)
		if not it.is_empty():
			s += int(it["ilvl"]) + 4 * int(it["rarity"])
	if gear != null:
		s += 12 * gear.active_stage()
		for el in gear.progress:
			s += 2 * gear.stage(int(el))
	return s


## Grants the tier B / C pieces of the hero's path that `level` has reached (once each). A new piece is worn only
## when its slot still holds a lower tier. Returns the new ids.
func grant_for_level(cd: ClassData, level: int) -> Array:
	var got: Array = []
	var p := path_of(cd) if cd else path
	var d := data()
	var tiers: Dictionary = d.get("tiers", {})
	var paths: Dictionary = d.get("paths", {})
	var set_d: Dictionary = paths.get(p, paths.get("sword_master", {}))
	for tk in TIER_KEYS:
		var tdef: Dictionary = tiers.get(tk, {})
		if tdef.is_empty() or level < int(tdef.get("level", 999)):
			continue
		var key := "%s_%s" % [p, tk]
		if granted.has(key):
			continue
		granted.append(key)
		var pieces: Dictionary = set_d.get(tk, {})
		for slot in SLOTS:
			if not pieces.has(slot):
				continue
			var pd: Dictionary = pieces[slot]
			var id := "%s_%s_%s" % [p, tk, slot]
			if items.has(id):
				continue
			var it := _item(id, String(pd.get("name", id)), slot, p, int(tdef.get("tier", 1)), int(tdef.get("ilvl", 1)), int(tdef.get("rarity", 0)), pd.get("stats", {}))
			items[id] = it
			got.append(id)
			var cur := equipped_item(slot)
			if cur.is_empty() or int(cur["tier"]) < int(it["tier"]):
				equipped[slot] = id
	return got


func to_dict() -> Dictionary:
	var its: Array = []
	for id in items:
		its.append((items[id] as Dictionary).duplicate(true))
	return {"class": class_id, "path": path, "items": its, "equipped": equipped.duplicate(), "granted": Array(granted)}


## A save's "equipment" block. A missing or empty block gives the starter kit for the class and level (old saves
## at Lv 36+ also get their tier B / C pieces). Saved pieces and choices are kept on top of that.
static func from_dict(d: Dictionary, cd: ClassData, level: int) -> Equipment:
	var e := starter_state(cd, level)
	if d.is_empty():
		return e
	for v in d.get("items", []):
		if v is Dictionary and String(v.get("id", "")) != "" and String(v.get("slot", "")) in SLOTS:
			var it := _norm(v)
			e.items[it["id"]] = it
	for g in d.get("granted", []):
		if not e.granted.has(String(g)):
			e.granted.append(String(g))
	var eq: Variant = d.get("equipped", {})
	if eq is Dictionary:
		for slot in eq:
			e.equip(String(slot), String(eq[slot]))
	return e
