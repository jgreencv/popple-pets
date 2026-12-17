class_name ResonanceGear
extends RefCounted
## Resonance gear: levelling gear with shards, tower set-piece boxes, and slot totals for both combat lanes.
## Pure rules, no autoloads; data in data/gear/resonance.json; spec in docs/hd2d/RESONANCE-GEAR.md.
##
## This sits beside the older GearSet (element attunement) and Equipment (the seven worn pieces). It does not change
## them: Equipment's seven slots are the first seven master slots here, and its item stats (hp, pwr, grd, spr, spd)
## are the same keys, with ap and mp added for the turn-based grid.
##
## Item (a Dictionary, saved as is):
##   {id, name, slot, owner_kind: "master" | "popple", set: "" | set id, version: "" | boss id,
##    level: 0..20, resonance: 0.0 (bonus chance from failed attempts), stats: {hp, pwr, grd, spr, spd, ap, mp, exp},
##    look: "" | a look id the sprite can wear (crowns), no_levels: bool}
## Popples wear armband, backpack and small crown: forged from tower blueprints and upgraded with dungeon materials
## (forge, popple_cost, enhance), not shards.
## exp is percent more experience while worn; levels do not raise it. Fashion items (slots fashion_*) only change
## the look of their slot and carry no stats.
## Loadout: {slot: item} for one master or one Popple. totals(loadout) is what combat reads.

const DATA_PATH := "res://data/gear/resonance.json"

static var _data: Dictionary = {}


static func data() -> Dictionary:
	if _data.is_empty():
		var v: Variant = JSON.parse_string(FileAccess.get_file_as_string(DATA_PATH)) if FileAccess.file_exists(DATA_PATH) else null
		_data = v if v is Dictionary else {}
	return _data


static func stat_keys() -> Array:
	return data().get("stats", ["hp", "pwr", "grd", "spr", "spd", "ap", "mp"])


static func slots_for(owner_kind: String) -> Array:
	return (data().get("slots", {}) as Dictionary).get(owner_kind, [])


static func level_name(level: int) -> String:
	var names: Dictionary = (data().get("levels", {}) as Dictionary).get("names", {})
	if names.has(str(level)):
		return String(names[str(level)])
	return "+%d" % level if level > 0 else ""


## A set piece from a set, in a boss's version (or "" for the plain piece).
static func set_piece(set_id: String, slot: String, owner_kind: String, version := "") -> Dictionary:
	var st: Dictionary = (data().get("sets", {}) as Dictionary).get(set_id, {})
	var pc: Dictionary = (st.get("pieces", {}) as Dictionary).get(slot, {})
	if pc.is_empty() or not (pc.get("for", []) as Array).has(owner_kind):
		return {}
	var stats := _zero()
	_add(stats, pc.get("stats", {}))
	var nm := String(pc.get("name", slot))
	if version != "":
		var b: Dictionary = (data().get("bosses", {}) as Dictionary).get(version, {})
		_add(stats, b.get("version", {}))
		nm = "%s's %s" % [String(b.get("name", version.capitalize())), nm]
	return {"id": "%s_%s_%s" % [set_id, slot, version if version != "" else "base"], "name": nm, "slot": slot,
		"owner_kind": owner_kind, "set": set_id, "version": version, "level": 0, "resonance": 0.0, "stats": stats,
		"look": String(pc.get("look", ""))}


## A unique item from the items table (the Make Believe crown), ready to wear.
static func unique_item(item_id: String) -> Dictionary:
	var it: Dictionary = (data().get("items", {}) as Dictionary).get(item_id, {})
	if it.is_empty():
		return {}
	var stats := _zero()
	_add(stats, it.get("stats", {}))
	return {"id": item_id, "name": String(it.get("name", item_id)), "slot": String(it.get("slot", "")),
		"owner_kind": String(it.get("owner_kind", "master")), "set": "", "version": "", "level": 0, "resonance": 0.0,
		"stats": stats, "look": String(it.get("look", "")), "no_levels": bool(it.get("no_levels", false))}


## What every new player starts with: [{item, equip, given_at}].
static func starting_inventory() -> Array:
	var out := []
	for s in data().get("starting_inventory", []):
		var it := unique_item(String(s["item"]))
		if not it.is_empty():
			out.append({"item": it, "equip": bool(s.get("equip", false)), "given_at": String(s.get("given_at", ""))})
	return out


## The look a slot shows: a fashion item in fashion_<slot> wins over the worn item's own look.
static func shown_look(loadout: Dictionary, slot: String) -> String:
	var f: Variant = loadout.get("fashion_" + slot)
	if f is Dictionary and String((f as Dictionary).get("look", "")) != "":
		return String(f["look"])
	var it: Variant = loadout.get(slot)
	return String((it as Dictionary).get("look", "")) if it is Dictionary else ""


## Forge a Popple item from a blueprint, paying its materials from `bag`. Returns the item, or {} if short.
static func forge(blueprint_id: String, bag: Dictionary) -> Dictionary:
	var bp: Dictionary = ((data().get("popple_gear", {}) as Dictionary).get("blueprints", {}) as Dictionary).get(blueprint_id, {})
	if bp.is_empty():
		return {}
	var need: Dictionary = bp.get("forge", {})
	for m in need:
		if int(bag.get(m, 0)) < int(need[m]):
			return {}
	for m in need:
		bag[m] = int(bag[m]) - int(need[m])
	var stats := _zero()
	_add(stats, bp.get("stats", {}))
	return {"id": blueprint_id, "name": String(bp.get("name", blueprint_id)), "slot": String(bp.get("slot", "")),
		"owner_kind": "popple", "set": String(bp.get("set", "")), "version": "", "level": 0, "resonance": 0.0, "stats": stats,
		"look": String(bp.get("look", ""))}


## Stats of an item at its level: base stats grow by a share per level; Echo levels add AP and MP.
static func item_stats(item: Dictionary) -> Dictionary:
	var lv: Dictionary = data().get("levels", {})
	if String(item.get("owner_kind", "")) == "popple":
		lv = (data().get("popple_gear", {}) as Dictionary).get("upgrade", {})
	var level := int(item.get("level", 0))
	var g := 1.0 + float(lv.get("stat_growth_per_level", 0.06)) * level
	var out := _zero()
	var base: Dictionary = item.get("stats", {})
	for k in stat_keys():
		if k == "ap" or k == "mp" or k == "exp" or bool(item.get("no_levels", false)):
			out[k] = int(base.get(k, 0))
		else:
			out[k] = int(round(float(base.get(k, 0)) * g))
	if level >= int(lv.get("echo_ap_at", 18)):
		out["ap"] = int(out["ap"]) + 1
	if level >= int(lv.get("echo_mp_at", 20)):
		out["mp"] = int(out["mp"]) + 1
	return out


## The chance to raise an item one level now (its resonance from failures included).
static func chance(item: Dictionary) -> float:
	var lv: Dictionary = data().get("levels", {})
	if String(item.get("owner_kind", "")) == "popple":
		lv = (data().get("popple_gear", {}) as Dictionary).get("upgrade", {})
	var level := int(item.get("level", 0))
	if level >= int(lv.get("max", 20)) or bool(item.get("no_levels", false)):
		return 0.0
	var table: Array = lv.get("chance", [])
	var base := float(table[level]) if level < table.size() else 0.0
	return clampf(base + float(item.get("resonance", 0.0)), 0.0, 1.0)


## What one attempt costs: {kind: count}. Master gear pays shards; Popple gear pays dungeon materials.
static func price(item: Dictionary) -> Dictionary:
	if String(item.get("owner_kind", "")) == "popple":
		var up: Dictionary = (data().get("popple_gear", {}) as Dictionary).get("upgrade", {})
		var mats: Array = up.get("materials", [])
		var lvl := int(item.get("level", 0))
		return (mats[lvl] as Dictionary).duplicate() if lvl < mats.size() else {}
	var c := cost(item)
	return {c["kind"]: c["count"]}


## Shards one attempt costs, and which kind (master gear).
static func cost(item: Dictionary) -> Dictionary:
	var lv: Dictionary = data().get("levels", {})
	var level := int(item.get("level", 0))
	var table: Array = lv.get("shards", [])
	var n := int(table[level]) if level < table.size() else 0
	var kind := "tower_shard" if level >= int(lv.get("shard_kind_from", 16)) else "resonance_shard"
	return {"kind": kind, "count": n}


## One attempt. Pays the shards from `bag` ({kind: count}); on success the level rises and resonance resets; on a
## failure nothing is lost but the shards, and resonance builds toward the next try (capped). Returns
## {ok, paid, level, chance}. ok is false and paid false when the bag is short or the item is at max.
static func enhance(item: Dictionary, bag: Dictionary, roll: float) -> Dictionary:
	var c := chance(item)
	var pay := price(item)
	var short := pay.is_empty()
	for k in pay:
		if int(bag.get(k, 0)) < int(pay[k]):
			short = true
	if c <= 0.0 or short:
		return {"ok": false, "paid": false, "level": int(item.get("level", 0)), "chance": c}
	for k in pay:
		bag[k] = int(bag[k]) - int(pay[k])
	var lv: Dictionary = data().get("levels", {})
	if roll < c:
		item["level"] = int(item.get("level", 0)) + 1
		item["resonance"] = 0.0
		return {"ok": true, "paid": true, "level": item["level"], "chance": c}
	item["resonance"] = minf(float(lv.get("resonance_cap", 0.5)), float(item.get("resonance", 0.0)) + float(lv.get("resonance_per_fail", 0.02)))
	return {"ok": false, "paid": true, "level": int(item.get("level", 0)), "chance": c}


## Everything a loadout ({slot: item}) adds: item stats at their levels plus set bonuses by pieces worn.
static func totals(loadout: Dictionary) -> Dictionary:
	var out := _zero()
	var per_set := {}
	for slot in loadout:
		if String(slot).begins_with("fashion_"):
			continue  # fashion is look only
		var it: Dictionary = loadout[slot]
		_add(out, item_stats(it))
		var sid := String(it.get("set", ""))
		if sid != "":
			per_set[sid] = int(per_set.get(sid, 0)) + 1
	for sid in per_set:
		var bonus: Dictionary = ((data().get("sets", {}) as Dictionary).get(sid, {}) as Dictionary).get("bonus", {})
		for need in bonus:
			if int(per_set[sid]) >= int(need):
				_add(out, bonus[need])
	return out


## Whether an item may go in a slot for this kind of owner (Popples have three slots; sub-weapons are master only).
static func fits(item: Dictionary, slot: String, owner_kind: String) -> bool:
	var s := String(item.get("slot", ""))
	var same := s == slot or (s.begins_with("ring") and slot.begins_with("ring")) or (s.begins_with("earring") and slot.begins_with("earring"))
	return same and slots_for(owner_kind).has(slot) and String(item.get("owner_kind", owner_kind)) == owner_kind


## Towers: after `boss_after` Popples are beaten inside, the boss appears (the cutscene lines come from the data).
static func boss_due(tower_id: String, beaten: int) -> bool:
	var t: Dictionary = (data().get("towers", {}) as Dictionary).get(tower_id, {})
	return not t.is_empty() and beaten >= int(t.get("boss_after", 30))


static func boss_lines(tower_id: String) -> PackedStringArray:
	var t: Dictionary = (data().get("towers", {}) as Dictionary).get(tower_id, {})
	var b: Dictionary = (data().get("bosses", {}) as Dictionary).get(String(t.get("boss", "")), {})
	var out := PackedStringArray()
	for l in data().get("boss_cutscene", []):
		out.append(String(l).replace("{boss}", String(b.get("name", "Something"))))
	return out


## A Popple blueprint drop: tower bosses often, tower Popples sometimes, the field rarely. Returns an id or "".
static func blueprint_drop(source: String, roll: float, pick: float) -> String:
	var pg: Dictionary = data().get("popple_gear", {})
	if roll >= float((pg.get("drop", {}) as Dictionary).get(source, 0.0)):
		return ""
	var ids: Array = (pg.get("blueprints", {}) as Dictionary).keys()
	return String(ids[mini(ids.size() - 1, int(pick * ids.size()))]) if not ids.is_empty() else ""


## A beaten tower boss: maybe a set-piece box (the boss's own version of the tower's piece), always tower shards.
## Returns {box: {} or {set, slot, version}, shards: {kind: count}}.
static func boss_drop(tower_id: String, set_id: String, roll: float) -> Dictionary:
	var t: Dictionary = (data().get("towers", {}) as Dictionary).get(tower_id, {})
	var boss := String(t.get("boss", ""))
	var b: Dictionary = (data().get("bosses", {}) as Dictionary).get(boss, {})
	var box := {}
	if roll < float(b.get("box_chance", 0.0)):
		box = {"set": set_id, "slot": String(t.get("piece", "")), "version": boss}
	return {"box": box, "shards": {"tower_shard": 3, "resonance_shard": 5}}


## Opening a box for a master or a Popple gives the piece in the boss's version, if that owner can wear it.
static func open_box(box: Dictionary, owner_kind: String) -> Dictionary:
	if box.is_empty():
		return {}
	return set_piece(String(box["set"]), String(box["slot"]), owner_kind, String(box.get("version", "")))


static func _zero() -> Dictionary:
	var z := {}
	for k in stat_keys():
		z[k] = 0
	return z


static func _add(to: Dictionary, add: Variant) -> void:
	if not (add is Dictionary):
		return
	for k in (add as Dictionary):
		to[k] = int(to.get(k, 0)) + int(add[k])



## Pieces per set in a loadout (fashion left out).
static func set_counts(loadout: Dictionary) -> Dictionary:
	var out := {}
	for slot in loadout:
		if String(slot).begins_with("fashion_"):
			continue
		var sid := String((loadout[slot] as Dictionary).get("set", ""))
		if sid != "":
			out[sid] = int(out.get(sid, 0)) + 1
	return out


## Matching-set Resonance: how many of the Popples out wear the same set as the master (Jerome, Dec 17).
static func matching_popples(master_loadout: Dictionary, popple_loadouts: Array) -> int:
	var r: Dictionary = data().get("set_resonance", {})
	var mine := set_counts(master_loadout)
	var n := 0
	for pl in popple_loadouts:
		var theirs := set_counts(pl)
		for sid in theirs:
			if int(mine.get(sid, 0)) >= int(r.get("master_min", 2)) and int(theirs[sid]) >= int(r.get("popple_min", 1)):
				n += 1
				break
	return mini(n, int(r.get("max_matching", 3)))


## Multiplier on Light gained from matching sets: 1 + per_matching_popple x matching Popples.
static func resonance_mult(master_loadout: Dictionary, popple_loadouts: Array) -> float:
	var r: Dictionary = data().get("set_resonance", {})
	return 1.0 + float(r.get("per_matching_popple", 0.15)) * matching_popples(master_loadout, popple_loadouts)
