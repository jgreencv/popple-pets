class_name HD2DSprites
extends RefCounted
## The Dec 23 sprite set in fights (ALIGNMENT PP-S61): picks the new sheet for an old one, and says how much bigger
## its drawings are, so distances, effects, bars, bosses and the battle board can follow the body instead of the old
## 30 px measures. `on` is false with -- --sprites=old, and then every number here is what the fights used before.

const DATA := "res://data/combat/sprite_set.json"
const PS := 1.0 / 16.0
const OLD_TALL := 30.0 * PS     ## the hero the fights were tuned for
const OLD_HALF := 0.48          ## half its width, and about half a Popple's (15 px)
const SCALE := 44.0 / 30.0      ## people in the set against people before: the board and old drawings follow this

const ACTION_SIZE := 0.7        ## action fights draw the set 30% smaller against the world (Jerome, Dec 23, PP-S72)

static var on := true
static var size := 1.0          ## how big the open scene draws the set: 1 = a texel is 1/16 unit; action fights set ACTION_SIZE
static var _data: Dictionary = {}


## Size audit (-- --sizes): every drawn character in the scene with its height against the hero's, so proportions
## can be checked part by part instead of by eye. Prints one line per sprite and returns the worst ratio.
static func audit(root: Node, hero_sprite: PixelSprite3D, where: String) -> void:
	var base := hero_sprite.tall() * hero_sprite.global_transform.basis.get_scale().y if hero_sprite != null else 0.0
	var rows: Array = []
	for n in root.find_children("*", "PixelSprite3D", true, false):
		var s := n as PixelSprite3D
		if not s.is_visible_in_tree() or s.tall() <= 0.0:
			continue
		var h := s.tall() * s.global_transform.basis.get_scale().y
		var who := String(s.get_parent().name)
		var file := s.sheet_path
		rows.append("%-26s %-22s %5.2f u  x%4.2f of the hero" % [who.left(26), file.get_file().left(22), h, h / base if base > 0.0 else 0.0])
	print("SIZES at %s (hero %.2f u, %d sprites)" % [where, base, rows.size()])
	for r in rows:
		print("  " + r)


static func data() -> Dictionary:
	if _data.is_empty():
		var d: Variant = JSON.parse_string(FileAccess.get_file_as_string(DATA))
		_data = d if d is Dictionary else {"swap": {}}
	return _data


static func read_args(args: Dictionary) -> void:
	on = String(args.get("sprites", "new")) != "old"


static func sheet(name: String) -> String:
	return String(data().get("dir", "")) + name + ".json"


## The sheet a fight should draw for `path` (and for a named unit, when the set has that person).
static func fit(path: String, unit_id := "", tint := Color.WHITE) -> String:
	if not on or path.contains("/set1/"):
		return path
	var by: Dictionary = data().get("by_unit", {})
	if by.has(unit_id):
		return sheet(String(by[unit_id]))
	var key := path.get_file().get_basename()
	var swap: Dictionary = data().get("swap", {})
	return sheet(String(swap[key])) if swap.has(key) else path


static func in_set(sprite: PixelSprite3D) -> bool:
	return sprite != null and sprite.sheet.has("set")


## How much an old drawing grows beside the set (whole fights keep one scale of body).
static func old_scale(path: String) -> float:
	return SCALE * size if on and not path.contains("/set1/") else 1.0


## World units per texel for a sheet of the set (`path`) or an older one, in the open scene.
static func texel(path: String) -> float:
	return PS * size if on and path.contains("/set1/") else PS

