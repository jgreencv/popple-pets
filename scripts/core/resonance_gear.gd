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
##    level: 0..20, resonance: 0.0 (bonus chance from failed attempts), stats: {hp, pwr, grd, spr, spd, ap, mp}}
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
		"owner_kind": owner_kind, "set": set_id, "version": version, "level": 0, "resonance": 0.0, "stats": stats}


## Stats of an item at its level: base stats grow by a share per level; Echo levels add AP and MP.
static func item_stats(item: Dictionary) -> Dictionary:
	var lv: Dictionary = data().get("levels", {})
	var level := int(item.get("level", 0))
	var g := 1.0 + float(lv.get("stat_growth_per_level", 0.06)) * level
	var out := _zero()
	var base: Dictionary = item.get("stats", {})
	for k in stat_keys():
		if k == "ap" or k == "mp":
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
	var level := int(item.get("level", 0))
	if level >= int(lv.get("max", 20)):
		return 0.0
	var table: Array = lv.get("chance", [])
	var base := float(table[level]) if level < table.size() else 0.0
	return clampf(base + float(item.get("resonance", 0.0)), 0.0, 1.0)


## Shards one attempt costs, and which kind.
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
	var pay := cost(item)
	var have := int(bag.get(pay["kind"], 0))
	if c <= 0.0 or have < int(pay["count"]):
		return {"ok": false, "paid": false, "level": int(item.get("level", 0)), "chance": c}
	bag[pay["kind"]] = have - int(pay["count"])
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
