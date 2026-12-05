class_name BagView
extends RefCounted
## v0.6 nav (NAV-SPEC section 8): what the Bag page shows, as pure data so it can be tested without the menu.
## Filters: All, Items (Bag.ITEMS with cat "item"), Gear (carried Resonance Gear sets and unworn equipment
## pieces), Goods (the Harvest storehouse, read only here), Key (Bag.ITEMS with cat "key"; none yet).
## `equipment` is the hero's Equipment (or null before it exists): only `owned_for(slot)`, `equipped_id(slot)`
## and `item(id)` are called, through has_method, so this file does not depend on it.

const FILTERS := ["all", "items", "gear", "goods", "key"]
const FILTER_NAMES := ["All", "Items", "Gear", "Goods", "Key"]
const CAPACITY := 40  ## the "12 / 40" counter (display only; nothing is refused when it is passed)
const PIECE_SLOTS := ["weapon", "offhand", "head", "body", "legs", "feet", "charm"]
const GOOD_TRIM := [Color("c6cce2"), Color("84d28a"), Color("e8b84a")]  ## common, fine, rare


## Every entry for one filter, in a stable order: items, then gear sets, then pieces, then goods, then key items.
## Entry: {kind: "item" | "gear_set" | "piece" | "good", id, name, count, desc, cat, rarity (-1 = none), trim: Color,
## plus index (gear_set: position in gear_bag), slot (piece), good_rarity (good)}.
static func entries(bag: Bag, gear_bag: Array, equipment: Object, goods: Dictionary, filter: String) -> Array:
	var out: Array = []
	var f := filter if FILTERS.has(filter) else "all"
	if f == "all" or f == "items":
		out.append_array(_items(bag, "item"))
	if f == "all" or f == "gear":
		out.append_array(_gear_sets(gear_bag))
		out.append_array(_pieces(equipment))
	if f == "all" or f == "goods":
		out.append_array(_goods(goods))
	if f == "all" or f == "key":
		out.append_array(_items(bag, "key"))
	return out


static func _items(bag: Bag, cat: String) -> Array:
	var out: Array = []
	if bag == null:
		return out
	for id in Bag.ITEMS:
		var sid := String(id)
		if Bag.cat_of(sid) != cat or bag.count(sid) <= 0:
			continue
		var d: Dictionary = Bag.ITEMS[id]
		out.append({"kind": "item", "id": sid, "name": String(d.get("name", sid)), "count": bag.count(sid),
			"desc": String(d.get("desc", "")), "cat": cat, "rarity": -1, "trim": Color("c6cce2")})
	return out


static func _gear_sets(gear_bag: Array) -> Array:
	var out: Array = []
	for i in gear_bag.size():
		var g: GearSet = gear_bag[i]
		if g == null:
			continue
		out.append({"kind": "gear_set", "id": "set_%d" % i, "index": i, "name": g.display_name, "count": 1,
			"desc": "%s Resonance Gear set. Feed your worn set into it to switch." % g.rarity_name(), "cat": "gear",
			"rarity": g.rarity, "trim": g.trim()})
	return out


static func _pieces(equipment: Object) -> Array:
	var out: Array = []
	if equipment == null or not equipment.has_method(&"owned_for"):
		return out
	for slot in PIECE_SLOTS:
		var worn := String(equipment.call(&"equipped_id", slot)) if equipment.has_method(&"equipped_id") else ""
		for id in equipment.call(&"owned_for", slot):
			var sid := String((id as Dictionary).get("id", "")) if id is Dictionary else String(id)  # Equipment.owned_for gives item dicts
			if sid == worn:
				continue
			var it: Dictionary = equipment.call(&"item", sid) if equipment.has_method(&"item") else {}
			var r := int(it.get("rarity", 0))
			out.append({"kind": "piece", "id": sid, "slot": slot, "name": String(it.get("name", sid.capitalize())), "count": 1,
				"desc": "%s piece, item level %d. Not worn." % [String(slot).capitalize(), int(it.get("ilvl", 1))], "cat": "gear",
				"rarity": r, "trim": GearSet.RARITY_TRIM[clampi(r, 0, GearSet.RARITY_TRIM.size() - 1)], "tier": int(it.get("tier", 0))})
	return out


static func _goods(goods: Dictionary) -> Array:
	var out: Array = []
	var ids := goods.keys()
	ids.sort()
	for id in ids:
		var a: Array = goods[id]
		for r in mini(3, a.size()):
			var n := int(a[r])
			if n <= 0:
				continue
			var rn := HarvestRules.rarity_name(r)
			out.append({"kind": "good", "id": String(id), "good_rarity": r, "count": n,
				"name": HarvestRules.good_name(String(id)) if rn == "" or r == 0 else "%s %s" % [rn, HarvestRules.good_name(String(id))],
				"desc": "Harvest goods in your stall's storehouse. Sell them at the Harvest Market.", "cat": "goods",
				"rarity": r, "trim": GOOD_TRIM[r]})
	return out


## Who an item can be used on: the hero first, then each party member. Row: {name, hp, max, ok, gain, hero, popple}.
## A row is not ok (drawn disabled) when the bag has none left, the target is knocked out, or its HP is full.
static func targets(bag: Bag, item_id: String, hero_name: String, hero_hp: int, hero_max: int, members: Array) -> Array:
	var out: Array = [_target(bag, item_id, hero_name, hero_hp, hero_max, true, null)]
	for p in members:
		var pp: Popple = p
		out.append(_target(bag, item_id, pp.display_name(), pp.hp, pp.max_hp(), false, pp))
	return out


static func _target(bag: Bag, item_id: String, n: String, hp: int, mx: int, is_hero: bool, p: Popple) -> Dictionary:
	var ok := bag != null and bag.can_use_on(item_id, hp, mx)
	var heals: bool = (Bag.ITEMS.get(item_id, {}) as Dictionary).has("heal_frac")
	return {"name": n, "hp": hp, "max": mx, "ok": ok, "gain": Bag.heal_amount(item_id, hp, mx) if ok and heals else 0,
		"hero": is_hero, "popple": p}


## The counter under the grid: "3 / 40" (the cap grows with the contents, so it never reads 45 / 40).
static func count_line(n: int) -> String:
	return "%d / %d" % [n, maxi(CAPACITY, n)]
