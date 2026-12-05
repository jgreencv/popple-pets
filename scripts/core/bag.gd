class_name Bag
extends RefCounted
## Bag and items (port of the Phaser v4.1 core, app/src/core/items.ts; numbers in app/docs/SYSTEMS.md 1).
## Petals are money only. Healing Tea heals max(20, round(max_hp * 0.5)), capped at the missing HP,
## and only targets a unit that is hurt but not knocked out.

const ITEMS := {
	"tea": {"name": "Healing Tea", "desc": "Warm blossom tea. Restores half of max HP.", "heal_frac": 0.5, "heal_min": 20, "cat": "item"},
}
## v0.6 nav: an item's Bag filter category ("item" or "key"); items without a "cat" key are "item".
const CATS := ["item", "key"]
const START_ITEMS := {"tea": 3}

var items: Dictionary = {}
var petals: int = 0


func _init(start: Dictionary = START_ITEMS, p_petals: int = 0) -> void:
	items = {"tea": 0}
	items.merge(start, true)
	petals = p_petals


func count(id: String) -> int:
	return int(items.get(id, 0))


func list() -> Array:
	var out: Array = []
	for id in ITEMS:
		if count(id) > 0:
			out.append({"id": id, "def": ITEMS[id], "count": count(id)})
	return out


## v0.6 nav: the Bag filter category of an item id ("item" when the def has no "cat" key or the id is unknown).
static func cat_of(id: String) -> String:
	var d: Dictionary = ITEMS.get(id, {})
	return String(d.get("cat", "item"))


static func heal_amount(id: String, hp: int, max_hp: int) -> int:
	var d: Dictionary = ITEMS[id]
	return mini(max_hp - hp, maxi(int(d["heal_min"]), int(round(max_hp * float(d["heal_frac"])))))


func can_use_on(id: String, hp: int, max_hp: int) -> bool:
	return count(id) > 0 and hp > 0 and hp < max_hp


## Uses one item. Returns HP restored (0 = nothing used); the caller applies it.
func use(id: String, hp: int, max_hp: int) -> int:
	if not can_use_on(id, hp, max_hp):
		return 0
	items[id] = count(id) - 1
	return heal_amount(id, hp, max_hp)


func to_dict() -> Dictionary:
	return {"items": items.duplicate(), "petals": petals}


static func from_dict(d: Dictionary) -> Bag:
	var b := Bag.new({}, int(d.get("petals", 0)))
	var it: Dictionary = d.get("items", {})
	for k in it:
		b.items[String(k)] = int(it[k])
	return b
