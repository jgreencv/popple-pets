class_name LightingRules
extends RefCounted
## v0.6 lighting: pure maths for the Lighting autoload (static, no nodes). docs/lighting/PLAN.md section 3.
## Preset loading with defaults, mood blending, hour to mood mix, budget pick, shadow vector, tier pick.

const DATA_PATH := "res://data/lighting.json"
const TIER_NAMES := ["low", "med", "high"]
const LOW := 0
const MED := 1
const HIGH := 2
const SHADOW_CAP := 35.0  ## world px, longest stretched blob / silhouette
## The darkest ambient any mood may use (the `night` floor, PLAN 2.5).
const NIGHT_FLOOR := Color(0.42, 0.44, 0.70)

const DEFAULT_MOOD := {
	"ambient": Color(0.502, 0.471, 0.741), "key_color": Color(1.0, 0.706, 0.4), "key_energy": 0.35,
	"key_dir": Vector2(0.55, 0.6), "key_z": 0.6, "lift": Vector3(1.2, 1.2, 1.1), "light_scale": 1.0,
	"shadow_dir": Vector2(-0.5, 0.3), "shadow_alpha": 0.3, "glow": false,
}
const DEFAULT_KIND := {
	"color": Color(1.0, 0.706, 0.4), "energy": 1.0, "radius": 48.0, "z": 20.0, "flicker": 0.0, "priority": 1,
	"tex": "pool", "life": -1.0, "halo": false, "emissive": false,
}
const DEFAULT_TIER := {"max_lights": 6, "key_light": false, "silhouette": false, "occluders": 0, "glow": false, "tick": 0.1}

## Hour keys for set_time_of_day: [hour, mood id]. Between two keys the moods blend linearly.
const HOUR_KEYS := [[0.0, "night"], [4.5, "night"], [7.5, "dawn"], [10.0, "day"], [15.5, "day"], [18.0, "dusk"],
	[20.5, "night"], [24.0, "night"]]

const ELEMENTS := ["fire", "frost", "lightning", "plant", "earth", "water", "wind", "light", "shadow"]
const ELEMENT_ALIASES := {"ice": "frost", "leaf": "plant", "ember": "fire", "tide": "water", "spark": "lightning",
	"grass": "plant", "electric": "lightning", "dark": "shadow", "stone": "earth", "gale": "wind"}


# ---------- loading ----------

static func load_data(path: String = DATA_PATH) -> Dictionary:
	var raw: Dictionary = {}
	if FileAccess.file_exists(path):
		var d: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
		if d is Dictionary:
			raw = d
	return normalize(raw)


## Every mood / kind / tier gets all keys with typed values (Color, Vector2, float ...).
static func normalize(raw: Dictionary) -> Dictionary:
	var out := {"moods": {}, "kinds": {}, "tiers": {}, "rigs": {}}
	var moods: Dictionary = raw.get("moods", {}) if raw.get("moods") is Dictionary else {}
	for id in moods:
		out["moods"][StringName(id)] = mood_from(moods[id] if moods[id] is Dictionary else {})
	if not out["moods"].has(&"dusk"):
		out["moods"][&"dusk"] = DEFAULT_MOOD.duplicate()
	var kinds: Dictionary = raw.get("kinds", {}) if raw.get("kinds") is Dictionary else {}
	for id in kinds:
		out["kinds"][StringName(id)] = kind_from(String(id), kinds[id] if kinds[id] is Dictionary else {})
	for e in ELEMENTS:  # every element has a spell kind even if the JSON leaves it out
		var k := StringName("spell_" + e)
		if not out["kinds"].has(k):
			out["kinds"][k] = kind_from(String(k), {})
	if not out["kinds"].has(&"hit"):
		out["kinds"][&"hit"] = kind_from("hit", {"life": 0.18, "tex": "spark", "energy": 1.6, "radius": 40, "z": 12, "color": "#fff4dc"})
	if not out["kinds"].has(&"lantern"):
		out["kinds"][&"lantern"] = kind_from("lantern", {})
	var tiers: Dictionary = raw.get("tiers", {}) if raw.get("tiers") is Dictionary else {}
	for i in TIER_NAMES.size():
		var t: Dictionary = tiers.get(TIER_NAMES[i], {}) if tiers.get(TIER_NAMES[i]) is Dictionary else {}
		out["tiers"][i] = tier_from(t, i)
	var rigs: Dictionary = raw.get("rigs", {}) if raw.get("rigs") is Dictionary else {}
	for id in rigs:
		var list: Array = []
		if rigs[id] is Array:
			for item in rigs[id]:
				if item is Dictionary:
					list.append(item)
		out["rigs"][String(id)] = list
	return out


static func mood_from(m: Dictionary) -> Dictionary:
	var d := DEFAULT_MOOD.duplicate()
	d["ambient"] = color(m.get("ambient"), d["ambient"])
	var key: Dictionary = m.get("key", {}) if m.get("key") is Dictionary else {}
	d["key_color"] = color(key.get("color"), d["key_color"])
	d["key_energy"] = float(key.get("energy", d["key_energy"]))
	d["key_dir"] = vec2(key.get("dir"), d["key_dir"])
	d["key_z"] = clampf(float(key.get("z", d["key_z"])), 0.0, 1.0)
	var lift: Variant = m.get("lift")
	if lift is Array and (lift as Array).size() >= 3:
		d["lift"] = Vector3(float(lift[0]), float(lift[1]), float(lift[2]))
	elif lift is float or lift is int:
		d["lift"] = Vector3.ONE * float(lift)
	d["light_scale"] = float(m.get("light_scale", d["light_scale"]))
	var sh: Dictionary = m.get("shadow", {}) if m.get("shadow") is Dictionary else {}
	d["shadow_dir"] = vec2(sh.get("dir"), d["shadow_dir"])
	d["shadow_alpha"] = float(sh.get("alpha", d["shadow_alpha"]))
	d["glow"] = bool(m.get("glow", d["glow"]))
	return d


static func kind_from(id: String, k: Dictionary) -> Dictionary:
	var d := DEFAULT_KIND.duplicate()
	if id.begins_with("spell_"):
		d["color"] = element_color(id.trim_prefix("spell_"))
		d["energy"] = 1.3
		d["radius"] = 44.0
		d["z"] = 12.0
		d["flicker"] = 0.08
		d["priority"] = 4
		d["halo"] = true
	d["color"] = color(k.get("color"), d["color"])
	for f in ["energy", "radius", "z", "flicker", "life"]:
		d[f] = float(k.get(f, d[f]))
	d["priority"] = int(k.get("priority", d["priority"]))
	d["tex"] = String(k.get("tex", d["tex"]))
	if k.has("pool_tex"):
		d["pool_tex"] = String(k["pool_tex"])
	d["halo"] = bool(k.get("halo", d["halo"]))
	d["emissive"] = bool(k.get("emissive", d["emissive"]))
	return d


static func tier_from(t: Dictionary, index: int) -> Dictionary:
	var d := DEFAULT_TIER.duplicate()
	d["max_lights"] = clampi(int(t.get("max_lights", [6, 10, 14][index])), 3, 14)
	d["key_light"] = bool(t.get("key_light", index > LOW))
	d["silhouette"] = bool(t.get("silhouette", index > LOW))
	d["occluders"] = int(t.get("occluders", 2 if index == HIGH else 0))
	d["glow"] = bool(t.get("glow", index == HIGH))
	d["tick"] = maxf(0.0, float(t.get("tick", d["tick"])))
	return d


static func color(v: Variant, fallback: Color) -> Color:
	if v is Color:
		return v
	if v is String and Color.html_is_valid(v):
		return Color.html(v)
	if v is Array and (v as Array).size() >= 3:
		return Color(float(v[0]), float(v[1]), float(v[2]), float(v[3]) if (v as Array).size() > 3 else 1.0)
	return fallback


static func vec2(v: Variant, fallback: Vector2) -> Vector2:
	if v is Vector2:
		return v
	if v is Array and (v as Array).size() >= 2:
		return Vector2(float(v[0]), float(v[1]))
	return fallback


# ---------- moods ----------

static func blend_moods(a: Dictionary, b: Dictionary, t: float) -> Dictionary:
	t = clampf(t, 0.0, 1.0)
	var o := {}
	o["ambient"] = (a["ambient"] as Color).lerp(b["ambient"], t)
	o["key_color"] = (a["key_color"] as Color).lerp(b["key_color"], t)
	o["key_energy"] = lerpf(a["key_energy"], b["key_energy"], t)
	o["key_dir"] = (a["key_dir"] as Vector2).lerp(b["key_dir"], t)
	o["key_z"] = lerpf(a["key_z"], b["key_z"], t)
	o["lift"] = (a["lift"] as Vector3).lerp(b["lift"], t)
	o["light_scale"] = lerpf(a["light_scale"], b["light_scale"], t)
	o["shadow_dir"] = (a["shadow_dir"] as Vector2).lerp(b["shadow_dir"], t)
	o["shadow_alpha"] = lerpf(a["shadow_alpha"], b["shadow_alpha"], t)
	o["glow"] = b["glow"] if t >= 0.5 else a["glow"]
	return o


## {"a": mood id, "b": mood id, "t": 0..1} for an hour 0..24 (wraps).
static func hour_mix(hour: float) -> Dictionary:
	var h := fposmod(hour, 24.0) if hour != 24.0 else 24.0
	for i in HOUR_KEYS.size() - 1:
		var k0: Array = HOUR_KEYS[i]
		var k1: Array = HOUR_KEYS[i + 1]
		if h >= float(k0[0]) and h <= float(k1[0]):
			var span := float(k1[0]) - float(k0[0])
			var t := 0.0 if span <= 0.0 else (h - float(k0[0])) / span
			return {"a": StringName(k0[1]), "b": StringName(k1[1]), "t": t}
	return {"a": &"night", "b": &"night", "t": 0.0}


static func luminance(c: Color) -> float:
	return c.r * 0.299 + c.g * 0.587 + c.b * 0.114


# ---------- lights ----------

## Light kind for an element id (lowercase Elements names + aliases); unknown or empty -> &"hit".
static func element_kind(element: StringName) -> StringName:
	var e := String(element).to_lower().strip_edges()
	e = String(ELEMENT_ALIASES.get(e, e))
	if e in ELEMENTS:
		return StringName("spell_" + e)
	return &"hit"


static func element_color(element: String) -> Color:
	var e := String(ELEMENT_ALIASES.get(element.to_lower(), element.to_lower()))
	for t in Elements.NAMES:
		if String(Elements.NAMES[t]).to_lower() == e:
			return Elements.COLORS[t]
	return Color(1.0, 0.96, 0.86)


## Indices of the lights to keep on: highest priority first, then nearest; never more than max_n.
## candidates: [{"priority": int, "dist": float}, ...]
## Priority a light loses for each light of its own kind already picked (budget balance).
const KIND_SHARE := 0.75


static func pick_budget(candidates: Array, max_n: int) -> PackedInt32Array:
	var idx: Array = range(candidates.size())
	idx.sort_custom(func(i: int, j: int) -> bool:
		var a: Dictionary = candidates[i]
		var b: Dictionary = candidates[j]
		var pa := int(a.get("priority", 0))
		var pb := int(b.get("priority", 0))
		if pa != pb:
			return pa > pb
		var da := float(a.get("dist", 0.0))
		var db := float(b.get("dist", 0.0))
		if da != db:
			return da < db
		return i < j)
	var out := PackedInt32Array()
	var n := mini(maxi(max_n, 0), idx.size())
	# Balance (candidates that carry "kind"): every light of a kind already picked costs the next one of that kind
	# KIND_SHARE priority, so one numerous kind (street lamps) cannot crowd out the rest (windows) on LOW.
	var taken: Dictionary = {}
	var left: Array = idx.duplicate()
	while out.size() < n and not left.is_empty():
		var best := 0
		var best_score := -INF
		for k in left.size():
			var c: Dictionary = candidates[left[k]]
			var score := float(c.get("priority", 0)) - KIND_SHARE * float(taken.get(c.get("kind", null), 0)) if c.has("kind") else float(c.get("priority", 0))
			if score > best_score + 0.0001:
				best_score = score
				best = k
		var pick: int = left[best]
		left.remove_at(best)
		out.append(pick)
		var cd: Dictionary = candidates[pick]
		if cd.has("kind"):
			taken[cd["kind"]] = int(taken.get(cd["kind"], 0)) + 1
	return out


## How strongly a light reaches a point (same falloff as the baked pool, soft cutoff at the radius).
static func light_weight(dist: float, radius: float, energy: float) -> float:
	if radius <= 0.0:
		return 0.0
	var d := dist / radius
	if d >= 1.0:
		return 0.0
	return energy / (1.0 + (d / 0.5) * (d / 0.5)) * pow(1.0 - d * d, 1.5)


## Ground vector of an actor's cast shadow (similar triangles from the light's height), capped.
static func shadow_vector(actor_pos: Vector2, light_pos: Vector2, light_z: float, height_px: float, cap: float = SHADOW_CAP) -> Vector2:
	var away := actor_pos - light_pos
	var dist := away.length()
	if dist < 0.001:
		return Vector2.ZERO
	var len := height_px * dist / maxf(light_z, 1.0)
	return away / dist * clampf(len, 0.0, cap)


# ---------- quality ----------

## LOW on touch or a mobile device/browser, MED on desktop web, HIGH on native desktop.
static func tier_for(touch: bool, mobile: bool, web: bool) -> int:
	if touch or mobile:
		return LOW
	if web:
		return MED
	return HIGH


static func tier_from_name(name: String, fallback: int) -> int:
	var i := TIER_NAMES.find(name.to_lower().strip_edges())
	return i if i >= 0 else fallback


## Mood ambient blended toward a scene tint: the tint's hue at the ambient's own luminance (so brightness and the
## night floor hold), mixed by `mix`.
static func tint_ambient(amb: Color, tint: Color, mix: float) -> Color:
	if mix <= 0.0:
		return amb
	var la := amb.r * 0.299 + amb.g * 0.587 + amb.b * 0.114
	var lt := maxf(tint.r * 0.299 + tint.g * 0.587 + tint.b * 0.114, 0.01)
	var target := Color(tint.r * la / lt, tint.g * la / lt, tint.b * la / lt, 1.0)
	target = Color(clampf(target.r, 0.0, 1.0), clampf(target.g, 0.0, 1.0), clampf(target.b, 0.0, 1.0), 1.0)
	var out := amb.lerp(target, clampf(mix, 0.0, 1.0))
	out.a = 1.0
	return out
