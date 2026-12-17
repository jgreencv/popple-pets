class_name CCUnit
extends RefCounted
## Shared combat core: one fighter, the same object in real-time action combat and on the turn-based grid.
## Position is in world units (1 unit = 1 grid cell): the grid lane reads cell() and pos.y as height, the
## action lane writes pos from its scene node every frame. The core never touches scene nodes; `node` is a
## free slot each lane uses to find its actor.

var id: StringName = &""
var name := ""
var side: StringName = &"foe"      ## ally or foe
var kind: StringName = &"wild"     ## master, popple or wild
var kit := ""                      ## class kit (warrior, light_bearer, beast_tamer) for masters
var class_id := ""                 ## ClassData id, when there is one
var species := ""                  ## PoppleSpecies id, when there is one
var level := 1
var stats: Stats                   ## at level, gear included
var types: Array = []              ## Elements.Type values
var element: int = Elements.Type.NEUTRAL
var max_hp := 1
var hp := 1
var mp := 3                        ## turn-based movement points (CCPoints)
var ap := 6                        ## turn-based action points (CCPoints)
var shield := 0.0                  ## 0..1, cuts the next hits (Light Ward)
var divinity := 0.0                ## 0..1 meter
var marks := 0                     ## Bond Stack marks
var pos := Vector3.ZERO
var facing := Vector3(0, 0, 1)
var airborne := false
var node: Object = null


static func make(p_id: StringName, p_name: String, p_side: StringName, p_kind: StringName, base: Stats, p_level: int,
		p_types: Array = []) -> CCUnit:
	var u := CCUnit.new()
	u.id = p_id
	u.name = p_name
	u.side = p_side
	u.kind = p_kind
	u.level = p_level
	u.stats = base.at_level(p_level) if base else Stats.make(40, 40, 40, 40, 50).at_level(p_level)
	u.types = p_types if not p_types.is_empty() else [Elements.Type.NEUTRAL]
	u.max_hp = u.stats.hp
	u.hp = u.max_hp
	var pts := CCPoints.for_kind(p_kind, {})
	u.mp = pts["mp"]
	u.ap = pts["ap"]
	return u


## A master from a ClassData resource id (data/classes/<id>.tres) and its kit.
static func master(class_id_: String, p_level: int, p_name := "Hero", p_side: StringName = &"ally") -> CCUnit:
	var path := "res://data/classes/%s.tres" % class_id_
	var cd: ClassData = load(path) as ClassData if ResourceLoader.exists(path) else null
	var u := make(StringName(p_name.to_snake_case()), p_name, p_side, &"master", cd.base_stats if cd else null, p_level,
		[cd.element] if cd else [])
	u.class_id = class_id_
	u.kit = CCKits.kit_for_class(class_id_)
	u.element = cd.element if cd else Elements.Type.NEUTRAL
	return u


## A Popple (yours, or a wild one) from data/species/<id>.tres.
static func popple(species_id: String, p_level: int, p_side: StringName = &"foe", p_kind: StringName = &"wild") -> CCUnit:
	var path := "res://data/species/%s.tres" % species_id
	var sp: PoppleSpecies = load(path) as PoppleSpecies if ResourceLoader.exists(path) else null
	var types: Array = []
	if sp:
		for t in sp.elements:
			types.append(int(t))
	var u := make(StringName("%s_%d" % [species_id, randi() % 100000]), sp.display_name if sp else species_id.capitalize(),
		p_side, p_kind, sp.base_stats if sp else null, p_level, types)
	u.species = species_id
	u.element = int(types[0]) if not types.is_empty() else Elements.Type.NEUTRAL
	return u


## Resonance gear totals from the systems lane, ResonanceGear.totals(equipped):
## {hp, pwr, grd, spr, spd, ap, mp, exp}. Set bonuses already folded in there. Stats add on top of the level curve;
## AP and MP add to the kind's base (CCPoints) up to its caps. exp is not a combat stat and is ignored here.
func apply_gear(t: Dictionary) -> void:
	stats.hp += int(t.get("hp", 0))
	stats.pwr += int(t.get("pwr", 0))
	stats.grd += int(t.get("grd", 0))
	stats.spr += int(t.get("spr", 0))
	stats.spd += int(t.get("spd", 0))
	var ratio := hp_ratio()
	max_hp = stats.hp
	hp = maxi(1, int(round(max_hp * ratio)))
	var cap: Dictionary = CCPoints.data().get("cap", {"mp": 6, "ap": 10})
	mp = mini(mp + int(t.get("mp", 0)), int(cap.get("mp", 6)))
	ap = mini(ap + int(t.get("ap", 0)), int(cap.get("ap", 10)))


func alive() -> bool:
	return hp > 0


func cell() -> Vector2i:
	return Vector2i(floori(pos.x), floori(pos.z))


func hp_ratio() -> float:
	return clampf(float(hp) / float(maxi(1, max_hp)), 0.0, 1.0)


## Takes damage after the shield. Returns what was taken.
func take(amount: int) -> int:
	var a := maxi(1, int(round(amount * (1.0 - clampf(shield, 0.0, 0.9)))))
	if shield > 0.0:
		shield = maxf(0.0, shield - 0.15)
	hp = maxi(0, hp - a)
	return a


func heal(amount: int) -> int:
	var before := hp
	hp = mini(max_hp, hp + amount)
	return hp - before


func charge(v: float) -> void:
	divinity = clampf(divinity + v, 0.0, 1.0)


func is_enemy_of(o: CCUnit) -> bool:
	return o != null and o.side != side
