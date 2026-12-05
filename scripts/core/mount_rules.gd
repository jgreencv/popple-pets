class_name MountRules
extends RefCounted
## v0.4 mount rules (farm/mounts/MOUNTS.md, data/mounts.json "game"). Pure data and decisions, no nodes.
## - M summons the mount that fits the spot: on a launch tile -> Kazetsuru, beside / facing water -> Whalesy,
##   anywhere else -> Akarima (only mounts you own). Hold M for the mount wheel.
## - Speeds are multipliers of the hero's walk speed: ride 1.8, swim 1.5 (water tiles only), fly 1.2 walking and
##   1.6 gliding. No attacks while mounted. A battle trigger dismounts first; a hit knocks you off.
## - Kazetsuru glides on stamina: 100 max, takeoff 20, 14 / s gliding, refills 35 / s on the ground.

const PATH := "res://data/mounts.json"
const WALK := 75.0  ## Hero.WALK_SPEED (core stays node-free)

static var _data: Dictionary = {}


static func data() -> Dictionary:
	if _data.is_empty():
		var d: Variant = JSON.parse_string(FileAccess.get_file_as_string(PATH))
		_data = (d as Dictionary).get("game", {}) if d is Dictionary else {}
	return _data


static func ids() -> Array:
	return (data().get("mounts", {}) as Dictionary).keys()


static func info(id: String) -> Dictionary:
	return (data().get("mounts", {}) as Dictionary).get(id, {})


static func num(key: String, fallback: float) -> float:
	return float(data().get(key, fallback))


## Where a save puts the hero (review fix, v0.5): mounted (swimming on Whalesy, gliding, or mid-hop) the hero stands
## over water or props, so the save keeps the last walkable ground the hero stood on instead. `last_ground` is
## Vector2.INF when none is known yet (then the current spot is the best there is).
static func save_position(mounted: bool, pos: Vector2, last_ground: Vector2) -> Vector2:
	if mounted and last_ground != Vector2.INF:
		return last_ground
	return pos


## True when a terrain kind (World.terrain_at) is safe ground to stand on unmounted.
static func is_ground(terrain: String) -> bool:
	return terrain == "land" or terrain == "bridge"


static func display_name(id: String) -> String:
	return String(info(id).get("name", id.capitalize()))


## Popple dex number (#27 Akarima, #26 Whalesy), 0 when not numbered yet.
static func num_of(id: String) -> int:
	return int(info(id).get("number", 0))


static func role_text(id: String) -> String:
	return {"ride": "rides x%.1f", "swim": "swims x%.1f on water", "fly": "glides on stamina, x%.1f"}.get(role(id), "x%.1f") % speed_mult(id, role(id) == "fly")


static func role(id: String) -> String:
	return String(info(id).get("role", "ride"))


## Speed multiplier of WALK: Kazetsuru uses its glide speed while airborne.
static func speed_mult(id: String, airborne := false) -> float:
	var i := info(id)
	if airborne and i.has("glide_speed"):
		return float(i["glide_speed"])
	return float(i.get("speed", 1.0))


static func speed(id: String, airborne := false) -> float:
	return WALK * speed_mult(id, airborne)


## Can `id` be on this terrain ("land" or "water")? Gliding crosses anything.
static func terrain_ok(id: String, terrain: String, airborne := false) -> bool:
	if airborne and role(id) == "fly":
		return true
	return String(info(id).get("terrain", "land")) == terrain


## No attacks, casts or skills while mounted.
static func can_attack(mounted: bool) -> bool:
	return not mounted


## The context pick for a tap of M. ctx: {launch: bool, water: bool (beside / facing water), owned: Array}.
## Returns "" when nothing owned fits.
static func pick(ctx: Dictionary) -> String:
	var owned: Array = ctx.get("owned", [])
	if bool(ctx.get("launch", false)) and owned.has("kazetsuru"):
		return "kazetsuru"
	if bool(ctx.get("water", false)) and owned.has("whalesy"):
		return "whalesy"
	if owned.has("akarima"):
		return "akarima"
	for id in ["kazetsuru"]:
		if owned.has(id):
			return id
	return ""


## The hold-M wheel: every owned mount, with whether its terrain fits here. [{id, ok}]
static func wheel(ctx: Dictionary) -> Array:
	var out: Array = []
	for id in ["akarima", "whalesy", "kazetsuru"]:
		if not (ctx.get("owned", []) as Array).has(id):
			continue
		var ok := bool(ctx.get("water", false)) if id == "whalesy" else true
		out.append({"id": id, "ok": ok})
	return out


## v0.5 lane C: every mount the test build hands out (test_save owned + test_only), in wheel order.
static func test_mount_ids() -> Array:
	var ts: Dictionary = data().get("test_save", {})
	return (ts.get("owned", []) as Array) + (ts.get("test_only", []) as Array)


## Test-build mounts a save is missing (an older save made before a mount was added), so all three stay testable.
static func missing_test_mounts(owned: Array) -> Array:
	return test_mount_ids().filter(func(id: Variant) -> bool: return not owned.has(String(id)))


## The first-time mount hint (shown once per save, when a mount is available). Touch wording names the M button.
static func hint_lines(owned: Array, touch: bool) -> PackedStringArray:
	var out := PackedStringArray()
	var m := "tap M" if touch else "M"
	if owned.has("akarima"):
		out.append("%s: ride Akarima on land" % m.capitalize() if touch else "M: ride Akarima on land")
	if owned.has("whalesy"):
		out.append("Face water, %s: swim on Whalesy" % m)
	if owned.has("kazetsuru"):
		out.append("Launch deck, %s: fly Kazetsuru (%s lifts off)" % [m, "ACT" if touch else "Space"])
	if out.size() > 1:
		out.append("Hold M for the wheel" + (", then tap a mount" if touch else ""))
	return out


static func launch_hint(touch: bool) -> String:
	return "Launch deck: %s for Kazetsuru, %s lifts off" % ["tap M" if touch else "M", "ACT" if touch else "Space"]


## The mount wheel's footer line.
static func wheel_hint(touch: bool) -> String:
	return "Tap a mount   tap M to close" if touch else "A / D or click   release M to summon"


## Kazetsuru's glide stamina.
class Stamina:
	extends RefCounted
	var max_value := 100.0
	var takeoff_cost := 20.0
	var glide_cost := 14.0
	var regen := 35.0
	var value := 100.0

	static func for_mount(id: String) -> Stamina:
		var s := Stamina.new()
		var d: Dictionary = MountRules.info(id).get("stamina", {})
		s.max_value = float(d.get("max", 100.0))
		s.takeoff_cost = float(d.get("takeoff_cost", 20.0))
		s.glide_cost = float(d.get("glide_cost_per_s", 14.0))
		s.regen = float(d.get("regen_per_s_grounded", 35.0))
		s.value = s.max_value
		return s

	func can_takeoff() -> bool:
		return value >= takeoff_cost

	func takeoff() -> bool:
		if not can_takeoff():
			return false
		value -= takeoff_cost
		return true

	## Ticks the bar. Returns true when gliding ran it dry (the crane must land).
	func tick(dt: float, airborne: bool) -> bool:
		if airborne:
			value = maxf(0.0, value - glide_cost * dt)
			return value <= 0.0
		value = minf(max_value, value + regen * dt)
		return false

	## Seconds of glide a full bar gives after takeoff.
	func full_glide_time() -> float:
		return (max_value - takeoff_cost) / glide_cost
