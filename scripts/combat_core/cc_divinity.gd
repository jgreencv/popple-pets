class_name CCDivinity
extends RefCounted
## Divinity: master-level field spells. One per kit, unlocked by clearing a region tower, charged in play.
## Both lanes cast through cast(): it picks up to `cap` targets (10 to 30) within `radius` of the caster,
## nearest first, resolves each hit with CCResolve and spends the meter. The action lane centres it on the
## hero in the world; the grid lane passes cell centres and gets the same targets.

const DATA := "res://data/combat_core/divinities.json"
static var _d: Dictionary = {}


static func data() -> Dictionary:
	if _d.is_empty():
		var v: Variant = JSON.parse_string(FileAccess.get_file_as_string(DATA))
		_d = v if v is Dictionary else {}
	return _d


static func get_def(id: String) -> Dictionary:
	var d: Dictionary = (data().get("divinities", {}) as Dictionary).get(id, {})
	var out := d.duplicate()
	if not out.is_empty():
		out["id"] = id
	return out


static func for_kit(kit_id: String) -> Dictionary:
	return get_def(String(CCKits.kit(kit_id).get("divinity", "")))


static func charge_rules(mode: StringName) -> Dictionary:
	return (data().get("charge", {}) as Dictionary).get(String(mode), {})


## ctx: {"towers_cleared": int} from the story / systems lane, or {"testing": true}.
static func unlocked(ctx: Dictionary) -> bool:
	if bool(ctx.get("testing", false)):
		return true
	var need := int((data().get("unlock", {}) as Dictionary).get("towers_cleared", 1))
	return int(ctx.get("towers_cleared", 0)) >= need


static func is_ready(caster: CCUnit, ctx: Dictionary) -> bool:
	return caster.divinity >= 1.0 and unlocked(ctx)


static func targets(div: Dictionary, caster: CCUnit, units: Array) -> Dictionary:
	var shape := {"type": "field", "size": float(div.get("radius", 12.0))}
	var cap := int(div.get("cap", 20))
	var foes := CCShapes.pick(shape, caster.pos, caster.facing, units, caster, cap, 6.0)
	var allies: Array = []
	if String(div.get("side", "foe")) in ["ally", "both"]:
		for u: CCUnit in units:
			if u.alive() and u.side == caster.side and Vector2(u.pos.x - caster.pos.x, u.pos.z - caster.pos.z).length() <= float(shape["size"]):
				allies.append(u)
	return {"foes": foes, "allies": allies}


## Casts it: returns {"foes": [{unit, result}], "allies": [{unit, healed}], "def": div}. Spends the meter.
static func cast(div: Dictionary, caster: CCUnit, units: Array, mode: StringName, rng: RandomNumberGenerator = null) -> Dictionary:
	var t := targets(div, caster, units)
	var out := {"def": div, "foes": [], "allies": []}
	var m := div.duplicate()
	m["tag"] = "divinity"
	for u: CCUnit in t["foes"]:
		var r := CCResolve.hit(m, caster, u, mode, {"scale": float(div.get("%s_scale" % mode, 1.0))}, rng)
		(out["foes"] as Array).append({"unit": u, "result": r})
	var heal := float(div.get("heal", 0.0))
	if heal > 0.0:
		for u: CCUnit in t["allies"]:
			(out["allies"] as Array).append({"unit": u, "healed": u.heal(int(round(u.max_hp * heal)))})
	caster.divinity = 0.0
	return out
